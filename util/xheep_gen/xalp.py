# Copyright 2026 Politecnico di Torino
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Author(s): Luigi Giuffrida
# Description: X-ALP system class

from copy import deepcopy

from bus.bus import AxiMaster, Bus, AxiSlave
from cpu.cpu import CPU
from memory_ss.memory_ss import MemorySS
from peripherals.peripheral_domain import PeripheralDomain
from peripherals.base_peripherals.llc import LLC
from peripherals.base_peripherals.Power_manager import Power_manager
from peripherals.user_peripherals.serial_link import SerialLink
from interrupts.interrupts import Interrupts
from system import System
from bus_type import BusType


class XAlp(System):
    """
    Represents the whole X-ALP system.

    An instance of this class is passed to the mako templates.

    Inherits the generic system infrastructure from :class:`System`. The
    configuration is address-map centric: the configuration script declares
    the top-level :class:`AddressMap` regions and connects the components
    (CPU, debug subsystem, memory subsystem, domains). The AXI bus is not
    written by hand, it is derived from that configuration when
    :meth:`build` is called. Each domain is an independent bus node and can
    be grouped with others in power and clock-gating domains (see
    :class:`PeripheralDomain`).

    :param str platform_name: The name of the platform.
    """

    AVAILABLE_CPUS = ["cva6"]
    """Constant list of CPU names available for X-ALP."""

    AVAILABLE_PERIPHERALS = [
        "bootrom",
        "ext_peripheral",
        "pad_control",
        "soc_ctrl",
        "uart",
        "axi_llc",
        "power_manager",
        "rv_plic",
        "rv_timer",
        "serial_link",
    ]
    """Constant list of peripheral names available for X-ALP."""

    MINIMUM_PERIPHERALS = [
        "soc_ctrl",
        "bootrom",
    ]
    """Constant list of peripheral names that must be present in X-ALP."""

    def __init__(self, platform_name: str):
        super().__init__()
        self._platform_name = platform_name
        self._bus = None
        self._interrupts = None

    def platform_name(self) -> str:
        """
        :return: the name of the platform
        :rtype: str
        """
        return self._platform_name

    def bus(self) -> Bus:
        """
        :return: the bus derived from the configuration, `None` before :meth:`build` is called.
        :rtype: Bus
        """
        return self._bus

    def build(self):
        """
        Makes the system ready to be used and derives the bus from the
        configured address map and components.
        """
        super().build()
        self._bus = self._derive_bus()
        if self._interrupts:
            self._interrupts.build()
        # Resolve on the original objects: get_peripherals() returns deep copies.
        originals = [p for d in self._domains for p in d._peripherals]
        for pm in [p for p in originals if isinstance(p, Power_manager)]:
            pm.build([self.cpu()] if self.cpu() else [], originals)

    def validate(self):
        """
        Does the generic checks, requires interrupts when a PLIC is present and
        checks the serial links: numbered 0 to N-1, with the same link
        parameters, since the RTL generates them in a loop.
        """
        super().validate()
        if "rv_plic" in self.get_configured_peripheral_names() and not self._interrupts:
            raise RuntimeError("[MCU-GEN] ERROR: rv_plic requires interrupts to be configured")

        links = self.get_serial_links()
        indexes = [sl.get_index() for sl in links]
        if indexes != list(range(len(links))):
            raise RuntimeError(
                f"[MCU-GEN] ERROR: serial links should be numbered 0 to {len(links) - 1}, got {indexes}"
            )

        def link_params(sl):
            return (
                sl.get_num_channels(),
                sl.get_num_lanes(),
                sl.get_max_clk_div(),
                sl.get_raw_mode_fifo_depth(),
                sl.get_num_credits(),
                sl.get_flush_counter_width(),
            )

        for sl in links[1:]:
            if link_params(sl) != link_params(links[0]):
                raise RuntimeError(
                    f"[MCU-GEN] ERROR: {sl.get_name()} should have the same channels, lanes, "
                    f"clock division, FIFO depth, credits and flush counter width as {links[0].get_name()}"
                )
        return True

    def _validate_peripheral_availability(self):
        """
        Does the generic check, counting the numbered serial links
        (``serial_link_<i>``) as the ``serial_link`` peripheral.

        :raise RuntimeError: when a peripheral is not available or a minimum one is missing.
        """
        names = [
            "serial_link" if isinstance(p, SerialLink) else p.get_name()
            for p in self.get_peripherals()
        ]
        unsupported = sorted(set(names) - set(self.AVAILABLE_PERIPHERALS))
        if unsupported:
            raise RuntimeError(
                f"[MCU-GEN] ERROR: Unsupported peripherals for XAlp: {', '.join(unsupported)}"
            )
        missing = sorted(set(self.MINIMUM_PERIPHERALS) - set(names))
        if missing:
            raise RuntimeError(
                f"[MCU-GEN] ERROR: Missing minimum peripherals for XAlp: {', '.join(missing)}"
            )

    def get_serial_links(self):
        """
        :return: the serial links of the system, sorted by index (copies).
        :rtype: list[SerialLink]
        """
        return sorted(
            (p for p in self.get_peripherals() if isinstance(p, SerialLink)),
            key=lambda sl: sl.get_index(),
        )

    # ------------------------------------------------------------
    # Interrupts
    # ------------------------------------------------------------

    def set_interrupts(self, interrupts: Interrupts):
        """
        Sets the interrupts of the system (PLIC sources).

        :param Interrupts interrupts: The interrupts to set.
        :raise TypeError: when interrupts is of incorrect type.
        """
        if not isinstance(interrupts, Interrupts):
            raise TypeError(
                f"XAlp.interrupts should be of type Interrupts not {type(interrupts)}"
            )
        self._interrupts = interrupts

    def get_interrupts(self) -> Interrupts:
        """
        :return: the configured interrupts, `None` when not set.
        :rtype: Interrupts
        """
        return self._interrupts

    def get_power_manager(self) -> Power_manager:
        """
        :return: the power manager, `None` when not configured.
        :rtype: Power_manager
        """
        pms = [p for p in self.get_peripherals() if isinstance(p, Power_manager)]
        return pms[0] if pms else None

    # ------------------------------------------------------------
    # Bus derivation
    # ------------------------------------------------------------

    def _derive_bus(self) -> Bus:
        """
        Builds the AXI bus out of the configured components and address map.

        Masters follow the connected components: a CPU master when a CPU is
        connected, a debug module master when a debug subsystem is set, and
        one master per master port of every peripheral that masters the bus.
        The external master port always exists and is tied off when unused.

        Slaves are the memory subsystem (when one is connected), the TX
        window of every serial link, plus one node per address map region,
        keeping the region name. A region that covers
        a connected domain is added as that domain, so its register-interface
        peripherals become REG slaves nested in it. A memory subsystem that
        answers more than one region (the LLC: its scratchpad and its cached
        region) gets the extra ones as decoder rules onto its port.

        :return: The derived bus.
        :rtype: Bus
        """
        bus = Bus(self.bus_type())

        if self.cpu() is not None:
            bus.add_master(AxiMaster("cpu"))
        if self.debug_ss() is not None:
            bus.add_master(AxiMaster("debug_module"))
        for peripheral in self.get_peripherals():
            for i in range(peripheral.get_num_master_ports()):
                bus.add_master(AxiMaster(f"{peripheral.get_name()}_{i}"))
        bus.add_master(AxiMaster("ext_master"))

        slaves = []
        # Regions the memory subsystem answers on its port besides the region
        # of its slave, as ``(name, base, size)``. They become extra decoder
        # rules once the slave is on the bus.
        memory_regions = []
        memory_ss = self.memory_ss()
        if memory_ss is not None:
            if memory_ss.ram_numbanks():
                # RAM banks answer one contiguous region; the linker sections
                # only carve that region up for the linker.
                memory_slave = AxiSlave(
                    "mem",
                    memory_ss.ram_start_address(),
                    memory_ss.ram_size_address(),
                )
            else:
                # Without banks the subsystem places its own regions, one
                # linker section each (the LLC: its scratchpad and its cached
                # region). They share a single port, so the lowest one is the
                # region of the slave and the rest are decoded onto it.
                sections = sorted(
                    memory_ss.iter_linker_sections(), key=lambda s: s.start
                )
                memory_slave = AxiSlave(
                    sections[0].name, sections[0].start, sections[0].size
                )
                memory_regions = [
                    (section.name, section.start, section.size)
                    for section in sections[1:]
                ]
            slaves.append(memory_slave)

        for peripheral in self.get_peripherals():
            if isinstance(peripheral, SerialLink):
                slaves.append(
                    AxiSlave(
                        peripheral.get_slave_name(),
                        peripheral.get_slave_start(),
                        peripheral.get_slave_size(),
                    )
                )

        domains = {domain.get_start_address(): domain for domain in self._domains}
        address_map = self.address_map()
        for region in address_map.get_regions() if address_map else []:
            domain = domains.get(region.get_start_address())
            if domain is not None:
                slaves.append(domain)
            else:
                slaves.append(
                    AxiSlave(
                        region.get_name(),
                        region.get_start_address(),
                        region.get_length(),
                    )
                )

        # Slaves are placed in the order they are added, so feed them to the
        # bus sorted by address.
        for slave in sorted(slaves, key=lambda slave: slave.get_start_address()):
            bus.add_slave(slave)
        for name, base, size in memory_regions:
            bus.add_addr_rule(name, base, size, memory_slave)
        bus.build_address_map()

        return bus

    # ------------------------------------------------------------
    # Component connections
    # ------------------------------------------------------------

    def set_cpu(self, cpu: CPU):
        """
        Sets the CPU of the system. X-ALP accepts a single CPU.

        :param CPU cpu: The CPU to set.
        :raise TypeError: when cpu is of incorrect type.
        :raise ValueError: when a CPU is already set.
        """
        if self._cpu is not None:
            raise ValueError(
                f"CPU {self._cpu.get_name()} is already connected to the bus. Only one CPU can be connected."
            )
        super().set_cpu(cpu)

    def get_cache(self) -> LLC:
        """
        :return: the last-level cache when the memory subsystem is one, `None` otherwise.
        :rtype: LLC
        """
        memory_ss = self.memory_ss()
        return memory_ss if isinstance(memory_ss, LLC) else None

    # ------------------------------------------------------------
    # Power / Clock-Gating Domains
    # ------------------------------------------------------------

    def get_power_domains(self):
        """
        Groups the connected domains by power domain.

        :return: A dictionary mapping each power domain name to the list of domains belonging to it. Always-on domains (no power domain) are not included.
        :rtype: dict[str, list[PeripheralDomain]]
        """
        power_domains = {}
        for d in self._domains:
            if d.has_power_domain():
                power_domains.setdefault(d.get_power_domain(), []).append(deepcopy(d))
        return power_domains

    def get_always_on_domains(self):
        """
        :return: A deepcopy of the list of always-on domains (no switchable power domain).
        :rtype: list[PeripheralDomain]
        """
        return [deepcopy(d) for d in self._domains if d.is_always_on()]

    def get_clock_gated_domains(self):
        """
        :return: A deepcopy of the list of domains that support clock gating.
        :rtype: list[PeripheralDomain]
        """
        return [deepcopy(d) for d in self._domains if d.has_clock_gating()]
