// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

#include "core_v_mcu.h"
#include "mmio.h"
#include "printf.h"
#include "serial_link_regs.h"
#include "x-alp.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define NWORDS 4
#define READY 0x1010
#define DONE 0x2020
#define TX_PATTERN 0xDEADBEEFu
#define RX_PATTERN 0xCAFEBABEu
#define TX_OFF 0xFE00UL
#define RX_OFF 0x20000UL
#define TIMEOUT 1000000
#define LINGER 5000

#define PRINTF_IN_FPGA 1
#define PRINTF_IN_SIM 0

#if TARGET_SIM && PRINTF_IN_SIM
#define PRINTF(fmt, ...) printf(fmt, ##__VA_ARGS__)
#elif PRINTF_IN_FPGA && !TARGET_SIM
#define PRINTF(fmt, ...) printf(fmt, ##__VA_ARGS__)
#else
#define PRINTF(...)
#endif

int main(void) {
  asm volatile("csrwi 0x7C1, 0" ::: "memory");

  const uint32_t iso = (1u << SERIAL_LINK_CTRL_AXI_IN_ISOLATE_BIT) | (1u << SERIAL_LINK_CTRL_AXI_OUT_ISOLATE_BIT);
  const uint32_t run = (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | (1u << SERIAL_LINK_CTRL_RESET_N_BIT);

  mmio_region_t sl = mmio_region_from_addr(SERIAL_LINK_0_BASE_ADDRESS);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | iso);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run | iso);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run);
  while (mmio_region_read32(sl, SERIAL_LINK_ISOLATED_REG_OFFSET) != 0);

  volatile uint32_t *tx = (volatile uint32_t *)(SERIAL_LINK_0_TX_START_ADDRESS + TX_OFF);
  volatile uint32_t *rx = (volatile uint32_t *)(LLC_START_ADDRESS + RX_OFF);

  PRINTF("x-alp: configuration complete\n");

  for (int i = 0; i <= NWORDS + 1; i++) rx[i] = 0;

  int t = 0;
  while (rx[0] != READY) {
    if (++t > TIMEOUT) {
      PRINTF("x-alp: ready timeout\n");
      return EXIT_FAILURE;
    }
    tx[0] = READY;
  }
  tx[0] = READY;
  PRINTF("x-alp: ready received\n");

  for (int i = 1; i <= NWORDS; i++) tx[i] = TX_PATTERN + i;
  asm volatile("fence" ::: "memory");
  tx[NWORDS + 1] = DONE;
  asm volatile("fence" ::: "memory");

  t = 0;
  while (rx[NWORDS + 1] != DONE) {
    if (++t > TIMEOUT) {
      PRINTF("x-alp: done timeout\n");
      return EXIT_FAILURE;
    }
  }

  for (int i = 1; i <= NWORDS; i++) {
    if (rx[i] != RX_PATTERN + i) {
      PRINTF("x-alp: error [%d]: expected 0x%x, read 0x%x\n", i, RX_PATTERN + i, rx[i]);
      return EXIT_FAILURE;
    }
  }

  PRINTF("x-alp: data exchanged successfully\n");
  for (volatile int d = 0; d < LINGER; d++);
  return EXIT_SUCCESS;
}
