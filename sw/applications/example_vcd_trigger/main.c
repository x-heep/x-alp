// Copyright 2025 EPFL and Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// Dump only the regions of interest: run with vcd_mode=2 (make ... VCD_MODE=2)
// and get waveform-0 and waveform-1, one per vcd_enable()/vcd_disable() pair.

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "printf.h"
#include "vcd.h"

static volatile uint64_t sink;

static void work(unsigned n) {
  for (unsigned i = 0; i < n; i++) { sink += i; }
}

int main(int argc, char *argv[]) {
  printf("VCD trigger example\n");

  work(200); // not dumped

  vcd_enable(); // waveform-0
  work(100);
  vcd_disable();

  work(200); // not dumped

  vcd_enable(); // waveform-1
  work(100);
  vcd_disable();

  printf("done\n");
  return EXIT_SUCCESS;
}
