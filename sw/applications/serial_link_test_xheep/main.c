// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

// Serial link test with X-HEEP on link 0 (X-HEEP runs serial_link_test_xalp).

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
#define FIN 0x3030
#define TX_PATTERN 0xDEADBEEFu
#define RX_PATTERN 0xCAFEBABEu
#define TX_PATTERN64 0x0123456789ABCDEFull
#define OFF 0x20000 // receive buffer in the SPM, away from code and stack
#define TIMEOUT 1000000
#define LINGER 5000

// Addresses on X-HEEP, reached through the TX window
#define XHEEP_RX_ADDR 0x0000FE00u      // receive buffer in its RAM
#define XHEEP_SL_CTRL_ADDR 0x300A0000u // CTRL of its serial link

#define PRINTF_IN_FPGA 0
#define PRINTF_IN_SIM 1

#if TARGET_SIM && PRINTF_IN_SIM
#define PRINTF(fmt, ...) printf(fmt, ##__VA_ARGS__)
#elif PRINTF_IN_FPGA && !TARGET_SIM
#define PRINTF(fmt, ...) printf(fmt, ##__VA_ARGS__)
#else
#define PRINTF(...)
#endif

int main() {
  asm volatile("csrwi 0x7C1, 0" ::: "memory");

  const uint32_t run = (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | (1u << SERIAL_LINK_CTRL_RESET_N_BIT);
  mmio_region_t sl = mmio_region_from_addr(SERIAL_LINK_0_BASE_ADDRESS);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, 1u << SERIAL_LINK_CTRL_CLK_ENA_BIT);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run);
  while (mmio_region_read32(sl, SERIAL_LINK_ISOLATED_REG_OFFSET) != 0) {}
  PRINTF("x-alp: configured\n");

  volatile uint32_t *rx = (volatile uint32_t *)(LLC_START_ADDRESS + OFF);
  volatile uint32_t *tx = (volatile uint32_t *)(SERIAL_LINK_0_TX_START_ADDRESS + XHEEP_RX_ADDR);
  volatile uint64_t *tx64 = (volatile uint64_t *)(tx + NWORDS + 2);

  for (int i = 0; i < NWORDS + 5; i++) rx[i] = 0;
  asm volatile("fence" ::: "memory");

  // X-HEEP answers only after it has received READY: its link is up before this one
  int t = 0;
  while (rx[0] != READY) {
    if (++t > TIMEOUT) {
      PRINTF("x-alp: ready timeout\n");
      return EXIT_FAILURE;
    }
    tx[0] = READY;
    asm volatile("fence" ::: "memory");
  }
  tx[0] = READY;

  for (int i = 1; i <= NWORDS; i++) tx[i] = TX_PATTERN + i;
  *tx64 = TX_PATTERN64;
  asm volatile("fence" ::: "memory");
  tx[NWORDS + 1] = DONE;
  asm volatile("fence" ::: "memory");

  t = 0;
  while (rx[NWORDS + 1] != DONE) {
    if (++t > TIMEOUT) {
      PRINTF("x-alp: done timeout\n");
      return EXIT_FAILURE;
    }
    asm volatile("fence" ::: "memory");
  }

  for (int i = 1; i <= NWORDS; i++) {
    if (rx[i] != RX_PATTERN + i) {
      PRINTF("x-alp: rx[%d] expected 0x%x, read 0x%x\n", i, RX_PATTERN + i, rx[i]);
      return EXIT_FAILURE;
    }
  }

  for (int i = 1; i <= NWORDS; i++) {
    if (tx[i] != TX_PATTERN + i) {
      PRINTF("x-alp: remote read [%d] expected 0x%x, read 0x%x\n", i, TX_PATTERN + i, tx[i]);
      return EXIT_FAILURE;
    }
  }
  if (*tx64 != TX_PATTERN64) {
    PRINTF("x-alp: 64-bit remote read wrong\n");
    return EXIT_FAILURE;
  }

  volatile uint32_t *remote_ctrl = (volatile uint32_t *)(SERIAL_LINK_0_TX_START_ADDRESS + XHEEP_SL_CTRL_ADDR);
  if (*remote_ctrl != run) {
    PRINTF("x-alp: remote CTRL expected 0x%x, read 0x%x\n", run, *remote_ctrl);
    return EXIT_FAILURE;
  }

  // Neither side ends before the other has finished its remote reads
  tx[NWORDS + 4] = FIN;
  asm volatile("fence" ::: "memory");
  t = 0;
  while (rx[NWORDS + 4] != FIN) {
    if (++t > TIMEOUT) {
      PRINTF("x-alp: fin timeout\n");
      return EXIT_FAILURE;
    }
    asm volatile("fence" ::: "memory");
  }

  PRINTF("x-alp: data sent/received succesfully\n");
  for (volatile int d = 0; d < LINGER; d++) {}
  return EXIT_SUCCESS;
}
