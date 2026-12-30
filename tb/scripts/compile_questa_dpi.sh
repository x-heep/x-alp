#!/bin/sh
# Build the DPI-C shared libraries the QuestaSim testbench loads with -sv_lib:
# the UART DPI (uartdpi.so), the JTAG remote bitbang server (librbs.so) and
# the ELF loader shared with the Verilator TB (tb_elf.so).
# FuseSoC runs it as a pre_build hook from the simulation work directory, so
# the libraries land next to the Questa work library.
#
# Usage: compile_questa_dpi.sh [repo_root] [out_dir]
set -e

ROOT=${1:-../../..}
OUT=${2:-.}
CC=${CC:-gcc}
CXX=${CXX:-g++}

VSIM=$(command -v vsim) || {
    echo "[ERROR] vsim not found in PATH: source the QuestaSim setup script first" >&2
    exit 1
}
QUESTA_INC="$(dirname "$VSIM")/../include"

UARTDPI="$ROOT/hw/vendor/x-heep/lowrisc/opentitan/hw/dv/dpi/uartdpi"
RBB="$ROOT/tb/src/remote_bitbang"
TB_VLT="$ROOT/tb/src/verilator"
TB_QS="$ROOT/tb/src/questasim"

mkdir -p "$OUT"

echo "[INFO] Building $OUT/uartdpi.so"
$CC -shared -fPIC -O2 -std=gnu11 -I"$QUESTA_INC" -I"$UARTDPI" \
    "$UARTDPI/uartdpi.c" -o "$OUT/uartdpi.so" -lutil

echo "[INFO] Building $OUT/librbs.so"
$CC -shared -fPIC -O2 -std=gnu11 -fno-strict-aliasing -I"$QUESTA_INC" -I"$RBB" \
    "$RBB/remote_bitbang.c" "$RBB/sim_jtag.c" -o "$OUT/librbs.so"

echo "[INFO] Building $OUT/tb_elf.so"
$CXX -shared -fPIC -O2 -std=c++14 -I"$QUESTA_INC" -I"$TB_VLT" \
    "$TB_QS/tb_elf_dpi.cpp" "$TB_VLT/tb_elfloader.cpp" -o "$OUT/tb_elf.so"
