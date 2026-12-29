# Simulate

X-ALP is simulated with [Verilator](https://www.veripool.org/verilator/). The simulation is driven by [FuseSoC](https://github.com/olofk/fusesoc) through the `sim` target of `xalp.core`; the `fusesoc` commands are wrapped by the targets of the top-level Makefile.

## Simulating with Verilator

First, build the Verilator model:

```bash
make verilator-build
```

This regenerates the platform files if a configuration or template changed, then compiles the RTL. The build log is written to `buildsim.log`, and the model to `build/x-heep_x-alp_x-alp_0.0.1/sim-verilator/`.

Then, run the compiled application:

```bash
make verilator-run
```

`verilator-run` dumps the waveforms. To run faster, without waveforms, use:

```bash
make verilator-opt
```

At the end of the simulation, the Makefile prints the UART output, saved in `build/x-heep_x-alp_x-alp_0.0.1/sim-verilator/uart0.log`. The testbench also prints the value returned by `main()` (`Exit code: <value>`).

You can view the waveform of the last simulation with GTKWave:

```bash
make verilator-waves
```

It opens `build/x-heep_x-alp_x-alp_0.0.1/sim-verilator/waveform.fst` with the signal list saved in `util/wave.gtkw`.

## Simulation parameters

The following parameters can be passed to `make verilator-run` and `make verilator-opt`:

| Parameter | Default | Description |
|-----------|---------|-------------|
| `BINARY` | `sw/build/main.spm.elf` | ELF file to load. The suffix before `.elf` (`spm` or `dram`) selects the memory to preload |
| `BOOTMODE` | `force` | `force`: preload the program and boot it. `jtag`: preload the program and wait for a debugger (see [Debug](./Debug.md)) |
| `MAX_CYCLES` | `1000000` | Maximum number of simulated clock cycles. Ignored with `BOOTMODE=jtag`, which runs until the program exits |
| `LOG_LEVEL` | `LOG_DEBUG` | Testbench verbosity: `LOG_NONE`, `LOG_LOW`, `LOG_MEDIUM`, `LOG_HIGH`, `LOG_FULL` or `LOG_DEBUG` |
| `FUSESOC_ARGS` | | Extra arguments for FuseSoC |

For example:

```bash
make verilator-run BINARY=$(pwd)/sw/build/main.dram.elf MAX_CYCLES=5000000 LOG_LEVEL=LOG_LOW
```

```{note}
`BINARY` should be an absolute path: FuseSoC runs the simulation from the build folder.
```

## How a program is loaded

With `BOOTMODE=force`, the Verilator testbench (`tb/src/verilator/tb_sim_ctrl.cpp`):

1. reads the ELF file and writes each section into the LLC scratchpad or into the DRAM model, depending on the `BINARY` suffix;
2. writes the ELF entry point into the `BOOT_ADDRESS` register of the SoC controller and releases the boot ROM wait loop;
3. runs until the SoC controller raises `exit_valid`, or until `MAX_CYCLES` is reached.

The CPU starts from the boot ROM (`hw/ip/bootrom/bootrom.S`). The boot ROM waits for the testbench, and, if the boot address is in the scratchpad, waits for the LLC built-in self-test and locks every cache way as scratchpad. Then it jumps to the program. When `main()` returns, the return value is written to the `EXIT_VALUE` register and `EXIT_VALID` is set, which ends the simulation.

```{note}
In simulation, the DRAM behind the LLC is modeled by a 64 KiB memory in `tb/src/testharness.sv`, so programs linked into `dram` must fit in 64 KiB.
```

## Simulating the UART DPI

To simulate the UART, X-ALP uses the lowRISC OpenTitan [UART DPI](https://github.com/lowRISC/opentitan/tree/master/hw/dv/dpi/uartdpi). Its output is written to `uart0.log` in the simulation folder, which is printed on the console when the simulation completes.

## Simulating the serial link

The DDR pins of the [serial links](../Peripherals/index.md#serial-link-serial_link_i) are connected in the testbench in one of two ways, chosen at build time with `SL_MODE`:

| `SL_MODE` | Connection |
|-----------|------------|
| `loopback` (default) | The outputs of every link are looped back on its inputs: X-ALP talks to itself |
| `bridge` | The pins of link 0 are connected to a pipe bridge (`util/serial_link_xheep_bridge`), which links the simulation to another one through two named pipes. The other links stay looped back. The bridge carries one channel of four lanes |

`SL_MODE=bridge` sets the `SL_PIPE_BRIDGE` FuseSoC parameter, which instantiates the bridge instead of the loopback. The two variants share the build folder, so rebuild with `make verilator-build` when you switch.

The bridge exchanges the pin values with the other simulation once per clock cycle, so the two simulations advance in lockstep. Each one waits for the other at startup, and ends when the other one ends. By default it is the X-ALP side of a link with X-HEEP: it sends on `/tmp/sl_alp2heep`, receives on `/tmp/sl_heep2alp` and opens its pipes first. These defaults can be changed at run time with the `+SL_TX_PIPE=<path>`, `+SL_RX_PIPE=<path>` and `+SL_FIRST=<0|1>` plusargs. The two sides must use crossed pipes and different `SL_FIRST` values.

### Loopback

```bash
make verilator-build
make app PROJECT=serial_link_test
make verilator-opt MAX_CYCLES=3000000
```

`serial_link_test` tests the links one at a time. For each one it writes 32-bit and 64-bit words through the TX window into the scratchpad of the other side, checks them there, reads them back through the link, and reads a register of the other side through the link. A link that is not enabled yet answers with an error, so a link wired to the bus ports of another one makes the test fail.

The CI configuration, `configs/ci.py`, is the default one with a second serial link. CI simulates every app with both configurations; to do the same locally:

```bash
make mcu-gen X_ALP_CFG=configs/ci.py
make verilator-build
make app PROJECT=serial_link_test
make verilator-opt MAX_CYCLES=3000000
```

### Two X-ALP instances

```bash
make verilator-build SL_MODE=bridge
make app PROJECT=serial_link_test
make verilator-run-pair MAX_CYCLES=3000000
```

`verilator-run-pair` runs two instances of the same model and program, with crossed pipes, in `build/sl_pair/a` and `build/sl_pair/b`. At the end it prints the UART output of both and their exit codes, and fails if either is not zero. The full logs are in `build/sl_pair/{a,b}/sim.log`. To dump the waveforms of both instances, add `SL_PAIR_TRACE=true`. `BINARY`, `BOOTMODE`, `MAX_CYCLES` and `LOG_LEVEL` work as for `verilator-run`.

### X-ALP and X-HEEP

The X-HEEP side is in the X-HEEP repository: its testbench instantiates the same bridge, with the X-HEEP defaults, when `USE_SL` is not defined.

In X-ALP:

```bash
make verilator-build SL_MODE=bridge
make app PROJECT=serial_link_test_xheep
```

In X-HEEP:

```bash
make verilator-build
make app PROJECT=serial_link_test_xalp
```

Then launch the two simulations in two terminals, in any order: `make verilator-opt MAX_CYCLES=3000000` in X-ALP and `make verilator-run` in X-HEEP. Each prints its UART output at the end.

```{note}
A packet sent while the serial link of the other side is still in reset is lost, and the write that sent it never completes. X-HEEP boots faster than X-ALP, so in the test X-HEEP only answers after it has received the READY flag of X-ALP. On two boards with independent resets, start the side that sends first last.
```
