#include "core_v_mcu.h"
#include "mmio.h"
#include "printf.h"
#include "serial_link_regs.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define OFF 0x20000

int32_t A[16] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15};

int64_t B[16];

int main(int argc, char *argv[]) {

  /* bring up the serial link, looped back in the testbench */

  const uint32_t iso = (1u << SERIAL_LINK_CTRL_AXI_IN_ISOLATE_BIT) | (1u << SERIAL_LINK_CTRL_AXI_OUT_ISOLATE_BIT);
  const uint32_t run = (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | (1u << SERIAL_LINK_CTRL_RESET_N_BIT);

  mmio_region_t sl = mmio_region_from_addr(SERIAL_LINK_REG_START_ADDRESS);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, (1u << SERIAL_LINK_CTRL_CLK_ENA_BIT) | iso);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run | iso);
  mmio_region_write32(sl, SERIAL_LINK_CTRL_REG_OFFSET, run);
  while (mmio_region_read32(sl, SERIAL_LINK_ISOLATED_REG_OFFSET) != 0)
    ;

  /* write something to the external slave interface */

  volatile int64_t *external_slave_address = (volatile int64_t *)(EXT_SLAVES_START_ADDRESS + OFF);

  for (int i = 0; i < 16; i += 2) { external_slave_address[i / 2] = ((int64_t)A[i] << 32) | (int64_t)A[i + 1]; }

  /* reads can overtake writes on the link */

  asm volatile("fence" ::: "memory");

  /* read it back */

  for (int i = 0; i < 16; i += 2) {
    int64_t val = external_slave_address[i / 2];
    B[i] = (val >> 32) & 0xFFFFFFFF;
    B[i + 1] = val & 0xFFFFFFFF;
  }

  /* check results */

  for (int i = 0; i < 16; i++) {
    if (A[i] != B[i]) {
      printf("[%d] w %d, r %d\n", i, A[i], B[i]);
      return EXIT_FAILURE;
    }
  }

  return EXIT_SUCCESS;
}