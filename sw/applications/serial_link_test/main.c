// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

// Serial link test, run on every link of the system, one at a time.

#include "axi_llc_regs.h"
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
#define OFF 0x20000    // receive buffer in the SPM, away from code and stack
#define LINK_OFF 0x100 // a separate buffer per link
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

static const uintptr_t sl_regs[] = {
    SERIAL_LINK_0_BASE_ADDRESS,
#ifdef SERIAL_LINK_1_BASE_ADDRESS
    SERIAL_LINK_1_BASE_ADDRESS,
#endif
};

static const uintptr_t sl_windows[] = {
    SERIAL_LINK_0_TX_START_ADDRESS,
#ifdef SERIAL_LINK_1_TX_START_ADDRESS
    SERIAL_LINK_1_TX_START_ADDRESS,
#endif
};

#define NUM_LINKS (sizeof(sl_regs) / sizeof(sl_regs[0]))

#ifndef SPM
// Only a program linked into the SPM boots with every LLC way as scratchpad. Otherwise they are all
// cache and accesses to the SPM get an error: reserve the way that holds the receive buffers.
static void reserve_spm_way(void) {
  mmio_region_t llc = mmio_region_from_addr(AXI_LLC_BASE_ADDRESS);
  const uint32_t way_size = LLC_SIZE / mmio_region_read32(llc, AXI_LLC_SET_ASSO_LOW_REG_OFFSET);
  const uint32_t ways = mmio_region_read32(llc, AXI_LLC_CFG_SPM_LOW_REG_OFFSET) | (1u << (OFF / way_size));

  asm volatile("fence" ::: "memory");
  mmio_region_write32(llc, AXI_LLC_CFG_SPM_LOW_REG_OFFSET, ways);
  mmio_region_write32(llc, AXI_LLC_COMMIT_CFG_REG_OFFSET, 1u << AXI_LLC_COMMIT_CFG_COMMIT_BIT);
  // The way is usable once the LLC has flushed it
  while (mmio_region_read32(llc, AXI_LLC_FLUSHED_LOW_REG_OFFSET) != ways)
    ;
}
#endif

static int test_link(unsigned l) {
  const uint32_t run = (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | (1u << SERIAL_LINK_CTRL_RESET_N_BIT);
  mmio_region_t sl = mmio_region_from_addr(sl_regs[l]);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, 1u << SERIAL_LINK_CTRL_CLK_ENA_BIT);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run);
  while (mmio_region_read32(sl, SERIAL_LINK_ISOLATED_REG_OFFSET) != 0)
    ;
  PRINTF("link %u: configured\n", l);

  const uintptr_t buf = LLC_START_ADDRESS + OFF + l * LINK_OFF;
  volatile uint32_t *rx = (volatile uint32_t *)buf;
  volatile uint32_t *tx = (volatile uint32_t *)(sl_windows[l] + buf);
  volatile uint64_t *rx64 = (volatile uint64_t *)(rx + NWORDS + 2);
  volatile uint64_t *tx64 = (volatile uint64_t *)(tx + NWORDS + 2);

  for (int i = 0; i < NWORDS + 4; i++) rx[i] = 0;
  asm volatile("fence" ::: "memory");

  int t = 0;
  while (rx[0] != READY) {
    if (++t > TIMEOUT) {
      PRINTF("link %u: ready timeout\n", l);
      return EXIT_FAILURE;
    }
    tx[0] = READY;
    asm volatile("fence" ::: "memory");
  }
  tx[0] = READY;

  for (int i = 1; i <= NWORDS; i++) tx[i] = 0xDEADBEEF + i + (l << 8);
  *tx64 = 0x0123456789ABCDEFull + l;
  asm volatile("fence" ::: "memory");
  tx[NWORDS + 1] = DONE;
  asm volatile("fence" ::: "memory");

  t = 0;
  while (rx[NWORDS + 1] != DONE) {
    if (++t > TIMEOUT) {
      PRINTF("link %u: done timeout\n", l);
      return EXIT_FAILURE;
    }
    asm volatile("fence" ::: "memory");
  }

  // Received here, written by the other side
  for (int i = 1; i <= NWORDS; i++) {
    if (rx[i] != 0xDEADBEEF + i + (l << 8)) {
      PRINTF("link %u: rx[%d] expected 0x%x, read 0x%x\n", l, i, 0xDEADBEEF + i + (l << 8), rx[i]);
      return EXIT_FAILURE;
    }
  }
  if (*rx64 != 0x0123456789ABCDEFull + l) {
    PRINTF("link %u: 64-bit word received wrong\n", l);
    return EXIT_FAILURE;
  }

  // Read back through the link what this side wrote over there
  for (int i = 1; i <= NWORDS; i++) {
    if (tx[i] != 0xDEADBEEF + i + (l << 8)) {
      PRINTF("link %u: remote read [%d] expected 0x%x, read 0x%x\n", l, i, 0xDEADBEEF + i + (l << 8), tx[i]);
      return EXIT_FAILURE;
    }
  }
  if (*tx64 != 0x0123456789ABCDEFull + l) {
    PRINTF("link %u: 64-bit remote read wrong\n", l);
    return EXIT_FAILURE;
  }

  // A register of the other side: its CTRL, set by the same sequence as here
  volatile uint32_t *remote_ctrl = (volatile uint32_t *)(sl_windows[l] + sl_regs[l] + SERIAL_LINK_CTRL_REG_OFFSET);
  if (*remote_ctrl != run) {
    PRINTF("link %u: remote CTRL expected 0x%x, read 0x%x\n", l, run, *remote_ctrl);
    return EXIT_FAILURE;
  }

  PRINTF("link %u: data sent/received succesfully\n", l);
  return EXIT_SUCCESS;
}

int main() {
  asm volatile("csrwi 0x7C1, 0" ::: "memory");

#ifndef SPM
  reserve_spm_way();
#endif

  PRINTF("Testing %u serial link(s)\n", (unsigned)NUM_LINKS);
  for (unsigned l = 0; l < NUM_LINKS; l++) {
    if (test_link(l) != EXIT_SUCCESS) return EXIT_FAILURE;
  }

  for (volatile int d = 0; d < LINGER; d++)
    ;
  return EXIT_SUCCESS;
}
