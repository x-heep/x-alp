// Copyright 2025 EPFL and Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: vcd.h
// Description: Let the firmware open and close waveform dump windows in RTL
// simulation (Verilator and QuestaSim, run with vcd_mode=2). Verilator writes
// one waveform-<n>.fst per vcd_enable()/vcd_disable() pair; QuestaSim a single
// waveform.vcd, with the dump off between pairs.
//
// The trigger is a testbench register behind the external slave port: on
// silicon or FPGA these writes land wherever that port is connected, so keep
// the calls out of code that runs there.

#ifndef SIM_VCD_H_
#define SIM_VCD_H_

#include <stdint.h>

#include "core_v_mcu.h"

// Keep in step with VcdTriggerOffset in tb/src/testharness.sv.
#define VCD_TRIGGER_OFFSET 0x7F8
#define VCD_TRIGGER_ADDRESS (EXT_SLAVES_START_ADDRESS + VCD_TRIGGER_OFFSET)

static inline void vcd_set(uint32_t on) {
  *(volatile uint64_t *)VCD_TRIGGER_ADDRESS = on ? 1 : 0;
  // Make sure the write has reached the testbench before going on.
  asm volatile("fence" ::: "memory");
}

// Start dumping waveforms (opens a new waveform-<n> file)
static inline void vcd_enable(void) {
  vcd_set(1);
}

// Stop dumping waveforms (closes the current file)
static inline void vcd_disable(void) {
  vcd_set(0);
}

#endif // SIM_VCD_H_
