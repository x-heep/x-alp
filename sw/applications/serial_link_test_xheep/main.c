// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

// See sl_test.md in util/serial_link_xheep_bridge

#include "core_v_mcu.h"
#include "mmio.h"
#include "printf.h"
#include "serial_link_regs.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define NWORDS 4
#define TIMEOUT 50000
#define TX_OFF 0xFE00UL
#define RX_OFF 0x20000UL

int main(void) {
  asm volatile("csrwi 0x7C1, 0" ::: "memory");

  const uint32_t iso = (1u << SERIAL_LINK_CTRL_AXI_IN_ISOLATE_BIT) | (1u << SERIAL_LINK_CTRL_AXI_OUT_ISOLATE_BIT);
  const uint32_t run = (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | (1u << SERIAL_LINK_CTRL_RESET_N_BIT);

  mmio_region_t sl = mmio_region_from_addr(SERIAL_LINK_REG_START_ADDRESS);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | iso);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run | iso);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run);
  while (mmio_region_read32(sl, SERIAL_LINK_ISOLATED_REG_OFFSET) != 0)
    ;

  volatile uint32_t *tx = (volatile uint32_t *)(EXT_SLAVES_BASE_ADDRESS + TX_OFF);
  volatile uint32_t *rx = (volatile uint32_t *)(0x10000000UL + RX_OFF);

  for (int i = 0; i < NWORDS; i++) rx[i] = 0;

  printf("x-alp: sending\n");
  for (int i = 0; i < NWORDS; i++) tx[i] = 0xDEADBEEFu + i;

  printf("x-alp: waiting data\n");
  int t = 0;
  while (rx[NWORDS - 1] != 0xCAFEBABEu + (NWORDS - 1)) {
    if (++t > TIMEOUT) {
      printf("x-alp: timeout\n");
      for (int i = 0; i < NWORDS; i++) printf("rx[%d] = 0x%x\n", i, rx[i]);
      return EXIT_FAILURE;
    }
  }

  for (int i = 0; i < NWORDS; i++) {
    if (rx[i] != 0xCAFEBABEu + i) {
      printf("x-alp: error [%d]: exp 0x%x, got 0x%x\n", i, 0xCAFEBABEu + i, rx[i]);
      return EXIT_FAILURE;
    }
  }

  for (int i = 0; i < NWORDS; i++) printf("rx[%d] = 0x%x\n", i, rx[i]);

  printf("x-alp: data exchanged successfully\n");
  return EXIT_SUCCESS;
}