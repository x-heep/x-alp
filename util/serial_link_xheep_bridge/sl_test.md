The files in this folder describe a bridge to make x-alp and x-heep communicate trough serial link between two different simulations.

The serial link wrapper is always instantiated in `tb/src/testharness.sv`. By default its DDR
outputs are looped back on its inputs (used by `serial_link_loop_test`). The pipe bridge replaces
the loopback when the `SL_PIPE_BRIDGE` FuseSoC parameter is set (`SL_MODE=bridge` in the Makefile).

To make the test work:
- build the simulation with the bridge: `make verilator-build SL_MODE=bridge`
- compile the test app (`serial_link_test_xheep`)
- follow the same steps on the x-heep folder
- launch the two simulations and look at the log
