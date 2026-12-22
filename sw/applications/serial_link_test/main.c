// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

// Test for two x-alp instances or loopback

#include "core_v_mcu.h"
#include "mmio.h"
#include "printf.h"
#include "serial_link_regs.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define NWORDS 4
#define READY 0x1010
#define DONE 0x2020
#define OFF 0x20000
#define TIMEOUT 1000000
#define LINGER 5000

int main() {
  asm volatile("csrwi 0x7C1, 0" ::: "memory");

  mmio_region_t sl = mmio_region_from_addr(SERIAL_LINK_REG_START_ADDRESS);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, 1u << SERIAL_LINK_CTRL_CLK_ENA_BIT);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET,
                      (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | (1u << SERIAL_LINK_CTRL_RESET_N_BIT));
  while (mmio_region_read32(sl, SERIAL_LINK_ISOLATED_REG_OFFSET) != 0)
    ;

  volatile uint32_t *tx = (volatile uint32_t *)(EXT_SLAVES_BASE_ADDRESS + OFF);
  volatile uint32_t *rx = (volatile uint32_t *)(LLC_START_ADDRESS + OFF);

  printf("Configuration complete\n");

  for (int i = 0; i <= NWORDS + 1; i++) rx[i] = 0;
  printf("Memory zeroised\n");

  int t = 0;
  while (rx[0] != READY) {
    if (++t > TIMEOUT) {
      printf("Ready timeout\n");
      return EXIT_FAILURE;
    }
    tx[0] = READY;
  }
  printf("Ready received\n");
  tx[0] = READY;

  for (int i = 1; i <= NWORDS; i++) tx[i] = 0xDEADBEEF + i;
  asm volatile("fence" ::: "memory");
  tx[NWORDS + 1] = DONE;
  asm volatile("fence" ::: "memory");

  t = 0;
  while (rx[NWORDS + 1] != DONE) {
    if (++t > TIMEOUT) {
      printf("Done timeout\n");
      return EXIT_FAILURE;
    }
  }

  for (int i = 1; i <= NWORDS; i++) {
    if (rx[i] != 0xDEADBEEF + i) {
      printf("Error [%d]: expected 0x%x, read 0x%x\n", i, 0xDEADBEEF + i, rx[i]);
      return EXIT_FAILURE;
    }
  }

  printf("Data sent/received succesfully\n");
  for (volatile int d = 0; d < LINGER; d++)
    ;
  return EXIT_SUCCESS;
}
