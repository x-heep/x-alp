# Patches for `xheep_fpga_support`

`util/vendor.py` applies these patches, in name order, on top of
[x-heep-fpga-support](https://github.com/x-heep/x-heep-fpga-support) every time
the vendor is updated (`patch_dir` in `../../xheep_fpga_support.vendor.hjson`).
If a patch no longer applies after a `rev` bump, update it or drop it if the fix
is upstream.

## 0001-zcu104-ddr4-1rx16-sodimm.patch

Fixes the ZCU104 board files (`board_files/esl_epfl_zcu104_board_files`) for the
DDR4 SODIMM actually installed on the PL side of our ZCU104 boards.

**Supported DRAM:** Micron **MTA4ATF51264HZ-2G6E1**: 4 GB DDR4-2666 SODIMM,
single rank, x16 devices (1Rx16).

Upstream describes the **MTA8ATF51264HZ-2G1** (x8 devices, two bank-group pins).
An x16 DDR4 device has only one bank-group pin, so with the upstream files the
MIG DDR4 controller is generated for the wrong memory and does not calibrate.

Changes:

- `preset.xml`: `CONFIG.C0.DDR4_MemoryPart` set to `MTA4ATF51264HZ-2G6`.
- `board.xml`: the `BG` port of the DDR4 interface keeps only `c0_ddr4_bg0`
  (`c0_ddr4_bg1`, pin AB16, is not connected on a 1Rx16 module).

If your board has the original x8 SODIMM (MTA8ATF51264HZ), delete this patch and
run `make vendor` again.
