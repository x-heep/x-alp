# Copyright 2026 X-HEEP contibutors
# Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Sourced by FuseSoC/Edalize during project setup.
# X-ALP version of xheep_fpga_support/scripts/vivado/set_tcl_hooks.tcl: same
# PS_ENABLE switch, X-ALP board list, no SPI flash ECO (X-ALP has no flash).

set here [file dirname [info script]]
set supported_boards [dict create \
    "aup-zu3-8gb" "../../xheep_fpga_support/scripts/aup-zu3/xilinx_generate_ps_wizard.tcl" \
    "zcu104"      "../zcu10x/xilinx_generate_ps_wizard.tcl" \
    "zcu106"      "../zcu10x/xilinx_generate_ps_wizard.tcl" \
]

set board [current_board]
set vlog_defines [get_property verilog_define [current_fileset]]

if {[lsearch -exact $vlog_defines "PS_ENABLE=1"] >= 0} {
    puts "INFO: PS_ENABLE is active..."
    set ps_script_path ""
    dict for {board_key rel_path} $supported_boards {
        if {[string match -nocase "*$board_key*" $board]} {
            set ps_script_path [file normalize [file join $here $rel_path]]
            break
        }
    }
    if {$ps_script_path == "" || ![file exists $ps_script_path]} {
        error "PS_ENABLE: no PS wizard for board '$board'"
    }
    source $ps_script_path
}
