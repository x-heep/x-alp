# Copyright 2026 Politecnico di Torino
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Description: Serial link (pulp-platform serial_link) for X-ALP.

from ..abstractions import UserPeripheral


class SerialLink(UserPeripheral):
    """
    The serial link, a bridge that carries AXI transactions to another chip
    over a DDR serial interface.

    It takes three places in the system:

    * a *register interface* in its peripheral domain, the configuration
      registers of ``serial_link.hjson``. Their region is exactly as long as
      the register file the parameters generate, not the 64KB default.
    * an *AXI slave* on the system bus, the TX window: a transaction to
      ``slave_start + x`` leaves on the link with address ``x``.
    * an *AXI master* on the system bus, the RX side: a transaction received
      with address ``x`` is issued at ``rx_base + x``.

    By default the TX window of link ``i`` is the 4GB at ``(i + 1) * 4GB`` and
    ``rx_base`` is 0, so each chip sees the whole 32-bit map of the other one at
    ``slave_start + address``. Software decides at runtime which LLC way is
    kept as scratchpad to receive data.

    A system may have several serial links, numbered from 0 by ``index``: the
    names of their registers, TX window and master carry the number
    (``serial_link_<i>``, ``serial_link_<i>_tx``, ``serial_link_<i>_0``). The
    RTL generates them in a loop, so every link of a system shares the link
    parameters (channels, lanes, clock division, FIFO depth, credits).

    :param int index: Number of the link in the system, from 0.
    :param int offset: Offset of the register region in its domain. `None` places it automatically.
    :param int slave_start: Base address of the TX window on the system bus (TX_BASE). `None` takes ``(index + 1) * 4GB``.
    :param int slave_size: Size of the TX window in bytes.
    :param int rx_base: Address that received transactions are remapped onto (RX_BASE).
    :param int num_channels: Number of channels (NumChannels).
    :param int num_lanes: Number of DDR lanes per channel (NumLanes).
    :param int max_clk_div: Maximum division of the link clock (MaxClkDiv), a power of two.
    :param int raw_mode_fifo_depth: Depth of the raw mode TX FIFO (RawModeFifoDepth), a power of two.
    :param int num_credits: Outstanding transactions for flow control (NumCredits).
    :param int flush_counter_width: Width of the channel allocator auto-flush counters (FlushCounterWidth).
    """

    def __init__(
        self,
        index: int = 0,
        offset: int = None,
        slave_start: int = None,
        slave_size: int = 0x100000000,
        rx_base: int = 0x00000000,
        num_channels: int = 1,
        num_lanes: int = 4,
        max_clk_div: int = 1024,
        raw_mode_fifo_depth: int = 8,
        num_credits: int = 8,
        flush_counter_width: int = 8,
    ):
        if type(index) is not int or index < 0:
            raise ValueError("SerialLink.index should be a positive integer")
        if slave_start is None:
            slave_start = (index + 1) << 32
        for name, value in (
            ("slave_size", slave_size),
            ("num_channels", num_channels),
            ("num_lanes", num_lanes),
            ("max_clk_div", max_clk_div),
            ("raw_mode_fifo_depth", raw_mode_fifo_depth),
            ("num_credits", num_credits),
            ("flush_counter_width", flush_counter_width),
        ):
            if type(value) is not int or value <= 0:
                raise ValueError(
                    f"SerialLink.{name} should be a strictly positive integer"
                )
        for name, value in (("slave_start", slave_start), ("rx_base", rx_base)):
            if type(value) is not int or value < 0:
                raise ValueError(f"SerialLink.{name} should be a positive integer")
        for name, value in (
            ("max_clk_div", max_clk_div),
            ("raw_mode_fifo_depth", raw_mode_fifo_depth),
        ):
            if value & (value - 1) != 0:
                raise ValueError(f"SerialLink.{name} should be a power of two")
        # The link carries 32-bit addresses: offsets in the TX window must fit.
        if slave_size > 1 << 32:
            raise ValueError("SerialLink.slave_size should not exceed 4GB")
        # Limits of the register fields in serial_link.hjson (32-bit registers).
        if 2 * num_lanes > 32:
            raise ValueError("SerialLink.num_lanes should be at most 16")
        if max_clk_div.bit_length() - 1 > 31:
            raise ValueError("SerialLink.max_clk_div should be at most 2**31")
        if raw_mode_fifo_depth.bit_length() - 1 > 23:
            raise ValueError("SerialLink.raw_mode_fifo_depth should be at most 2**23")
        if flush_counter_width > 8:
            raise ValueError("SerialLink.flush_counter_width should be at most 8")

        self._name = f"serial_link_{index}"
        self._index = index
        self._slave_start = slave_start
        self._slave_size = slave_size
        self._rx_base = rx_base
        self._num_channels = num_channels
        self._num_lanes = num_lanes
        self._max_clk_div = max_clk_div
        self._raw_mode_fifo_depth = raw_mode_fifo_depth
        self._num_credits = num_credits
        self._flush_counter_width = flush_counter_width

        super().__init__(
            offset=offset, length=self._register_file_size(), num_master_ports=1
        )

    def _register_file_size(self) -> int:
        """
        Size of the register file, computed as regtool does (BlockAw): the 32-bit
        registers of serial_link.hjson.tpl rounded up to a power of two. Keep in
        step with that template.

        :return: the size in bytes.
        """
        n = self._num_channels
        # 1-bit fields per channel, 32 per register (compact multiregs)
        per_channel = -(-n // 32)
        # CTRL, ISOLATED, TX_PHY_CLK_DIV/START/END, RAW_MODE_EN, RAW_MODE_IN_CH_SEL,
        # RAW_MODE_IN_DATA_VALID, RAW_MODE_IN_DATA, RAW_MODE_OUT_CH_MASK,
        # RAW_MODE_OUT_DATA_FIFO, RAW_MODE_OUT_DATA_FIFO_CTRL, RAW_MODE_OUT_EN,
        # FLOW_CONTROL_FIFO_CLEAR
        words = 9 + 3 * n + 2 * per_channel
        if n > 1:
            # CHANNEL_ALLOC_TX_CFG/TX_CTRL/RX_CFG/RX_CTRL, CHANNEL_ALLOC_TX/RX_CH_EN
            words += 4 + 2 * per_channel
        return 1 << (words * 4 - 1).bit_length()

    def get_index(self) -> int:
        """:return: the number of the link in the system."""
        return self._index

    # ------------------------------------------------------------
    # Bus
    # ------------------------------------------------------------

    def get_slave_name(self) -> str:
        """
        :return: the name of the TX window slave on the system bus. It differs
            from the peripheral name, which already names the register region.
        """
        return f"{self._name}_tx"

    def get_slave_start(self) -> int:
        """:return: the base address of the TX window (TX_BASE)."""
        return self._slave_start

    def get_slave_size(self) -> int:
        """:return: the size of the TX window in bytes."""
        return self._slave_size

    def get_rx_base(self) -> int:
        """:return: the address received transactions are remapped onto (RX_BASE)."""
        return self._rx_base

    # ------------------------------------------------------------
    # Link parameters
    # ------------------------------------------------------------

    def get_num_channels(self) -> int:
        """:return: the number of channels (NumChannels)."""
        return self._num_channels

    def get_log2_num_channels(self) -> int:
        """:return: the bits to select a channel (Log2NumChannels), at least 1."""
        return max(1, (self._num_channels - 1).bit_length())

    def get_num_lanes(self) -> int:
        """:return: the number of lanes per channel (NumLanes)."""
        return self._num_lanes

    def get_num_bits(self) -> int:
        """:return: the bits sent per clock cycle on a channel (NumBits, 2 * NumLanes)."""
        return 2 * self._num_lanes

    def get_max_clk_div(self) -> int:
        """:return: the maximum clock division (MaxClkDiv)."""
        return self._max_clk_div

    def get_log2_max_clk_div(self) -> int:
        """:return: log2 of the maximum clock division (Log2MaxClkDiv)."""
        return self._max_clk_div.bit_length() - 1

    def get_raw_mode_fifo_depth(self) -> int:
        """:return: the depth of the raw mode TX FIFO (RawModeFifoDepth)."""
        return self._raw_mode_fifo_depth

    def get_log2_raw_mode_fifo_depth(self) -> int:
        """:return: log2 of the raw mode TX FIFO depth (Log2RawModeTXFifoDepth)."""
        return self._raw_mode_fifo_depth.bit_length() - 1

    def get_num_credits(self) -> int:
        """:return: the outstanding transactions for flow control (NumCredits)."""
        return self._num_credits

    def get_flush_counter_width(self) -> int:
        """:return: the width of the auto-flush counters (FlushCounterWidth)."""
        return self._flush_counter_width
