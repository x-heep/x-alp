#include "core_v_mcu.h"
#include "printf.h"
#include "x_dma_regs.h"
#include "x_dma_structs.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define DMA_BASE_ADDRESS 0x0000000020060000
#define DMA_START_ADDRESS DMA_BASE_ADDRESS
#define DMA_SIZE 0x0000000000010000
#define DMA_END_ADDRESS (DMA_BASE_ADDRESS + DMA_SIZE)
#define DMA_REG_ADDR(base, offset) ((volatile uint64_t *)((base) + (offset)))
#define TRANSFER_LENGHT_BENCHMARK 12

// Function to setup the DMA transfer
void setup_dma_transfer(uint64_t src_addr, uint64_t dst_addr, uint64_t transfer_length, uint64_t axi_burst,
                        uint64_t axi_lock, uint64_t axi_cache, uint64_t axi_prot, uint64_t axi_qos, uint64_t axi_region,
                        uint64_t axi_id, uint64_t axi_size, uint64_t axi_domain, uint64_t axi_user) {
  // Program the DMA registers
  *DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_SRC_PTR_REG_OFFSET) = src_addr;
  *DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_DST_PTR_REG_OFFSET) = dst_addr;
  *DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_SIZE_D1_REG_OFFSET) = transfer_length;

  // Program AXI options
  uint64_t axi_options = (axi_user << X_DMA_SRC_AXI_OPT_USER_OFFSET) | (axi_domain << X_DMA_SRC_AXI_OPT_DOMAIN_OFFSET) |
                         (axi_size << X_DMA_SRC_AXI_OPT_SIZE_OFFSET) | (axi_id << X_DMA_SRC_AXI_OPT_AXI_ID_OFFSET) |
                         (axi_region << X_DMA_SRC_AXI_OPT_REGION_OFFSET) | (axi_qos << X_DMA_SRC_AXI_OPT_QOS_OFFSET) |
                         (axi_prot << X_DMA_SRC_AXI_OPT_PROT_OFFSET) | (axi_cache << X_DMA_SRC_AXI_OPT_CACHE_OFFSET) |
                         (axi_lock << X_DMA_SRC_AXI_OPT_LOCK_BIT) | (axi_burst << X_DMA_SRC_AXI_OPT_BURST_OFFSET);

  *DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_SRC_AXI_OPT_REG_OFFSET) = axi_options;
}

static inline uint64_t get_cpu_cycles(void) {
  uint64_t cycles;
  // csrr: control and status read (DST,SRC): %0 is substituded
  // with the firs operand after the colon. %0 is expected to be a register:
  // so after : "= -> write only, %0 can overwrite cycles, r -> pick any free general purtpose register"
  // map %0 to the first, write only available register and link it to cycles
  asm volatile("csrr %0, mcycle" : "=r"(cycles));
  return cycles;
}

typedef struct dma_descriptor {

  uint64_t src_addr; /*!< Source address for the DMA transfer */

  uint64_t dst_addr; /*!< Destination address for the DMA transfer */

  uint64_t next_desc_addr; /*!< Address of the next descriptor in the chain */

  uint64_t flags; /*!< Flags for controlling the DMA transfer */

} dma_descriptor;

int main(int argc, char *argv[]) {

  /* write something to the external slave interface */

  volatile int64_t *dma_start_address = (int64_t *)DMA_START_ADDRESS;

  // volatile int64_t *external_slave_address = (int64_t *)EXT_SLAVES_START_ADDRESS;

  // for (int i = 0; i < 16; i += 2) { external_slave_address[i / 2] = ((int64_t)A[i] << 32) | (int64_t)A[i + 1]; }

  // /* read it back */

  // for (int i = 0; i < 16; i += 2) {
  //   int64_t val = external_slave_address[i / 2];
  //   B[i] = (val >> 32) & 0xFFFFFFFF;
  //   B[i + 1] = val & 0xFFFFFFFF;
  // }

  // /* check results */

  // for (int i = 0; i < 16; i++) {
  //   if (A[i] != B[i]) {
  //     printf("[%d] w %d, r %d\n", i, A[i], B[i]);
  //     return EXIT_FAILURE;
  //   }
  // }

  // printf("Starting DMA Test peripheral:\n");
  // printf("DMA Start Address: 0x%lx\n", DMA_START_ADDRESS);

  // dma_descriptor first = {
  //     .src_addr = 0x11111111,
  //     .dst_addr = 0x22222222,
  //     .next_desc_addr = 0x33333333, // no next descriptor
  //     .flags = 0x44444444           // start the transfer
  // };
  // // ADDRESS IS: 0x1003ffa0
  // dma_descriptor second = {
  //     .src_addr = 0x55555555,
  //     .dst_addr = 0x66666666,
  //     .next_desc_addr = 0x77777777, // no next descriptor
  //     .flags = 0x88888888           // start the transfer
  // };
  // // ADDRESS IS: 0x1003f800
  // printf("First descriptor address: 0x%lx\n", (int64_t)&first);
  // printf("Second descriptor address: 0x%lx\n", (int64_t)&second);
  uint64_t start_cycles;
  uint64_t end_cycles;
  // setup_dma_transfer(first.src_addr, first.dst_addr, 4, 0b01ULL, 0ULL, 0x3ULL, 0ULL, 0ULL, 0ULL, 1ULL, 0ULL, 0ULL,
  //                    0ULL);

  // start_cycles = get_cpu_cycles();
  // *DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_DMA_CHANNEL_CONTROL_REG_OFFSET) = 0x1; // start the DMA transfer
  // // resetting flag is done hw-side.
  // //*DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_DMA_CHANNEL_CONTROL_REG_OFFSET) = 0x0; // STOP the DMA transfer

  // while (*DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_STATUS_REG_OFFSET) == 0) {
  //   // DO NOTHING, WAIT FOR DMA TO FINISH
  // }
  // end_cycles = get_cpu_cycles();
  // printf("DMA transfer took %lu cycles\n", end_cycles - start_cycles);
  // // now do it with the cpu
  // start_cycles = get_cpu_cycles();
  // second.dst_addr = first.dst_addr;
  // second.src_addr = first.src_addr;
  // second.next_desc_addr = first.next_desc_addr;
  // second.flags = first.flags;
  // end_cycles = get_cpu_cycles();
  // printf("CPU single transfer took %lu cycles\n", end_cycles - start_cycles);

  ///-----------SWAPPING ARRAYS WITH CPU AND DMA-------------------

  uint32_t src_array[TRANSFER_LENGHT_BENCHMARK] = {0x11111111, 0x22222222, 0x33333333, 0x44444444,
                                                   0x55555555, 0x66666666, 0x77777777, 0x88888888,
                                                   0x99999999, 0xAAAAAAAA, 0xBBBBBBBB, 0xCCCCCCCC};
  uint32_t dst_array[TRANSFER_LENGHT_BENCHMARK] = {0};

  printf("Starting DMA array swap back:\n");
  setup_dma_transfer((uint64_t)src_array,                                    // src_addr
                     (uint64_t)dst_array,                                    // dst_addr
                     (uint64_t)TRANSFER_LENGHT_BENCHMARK * sizeof(uint32_t), // transfer_length
                     0b01ULL,                                                // axi_burst (INCR)
                     0ULL,                                                   // axi_lock
                     0x3ULL, // axi_cache (matches RTL 4'b0011; use 0 if non-cacheable)
                     0ULL,   // axi_prot
                     0ULL,   // axi_qos
                     0ULL,   // axi_region
                     1ULL,   // axi_id (matches RTL 4'b0001; use 0 if needed)
                     0ULL,   // axi_size IS Hardwired in hw.
                     0ULL,   // axi_domain
                     0ULL    // axi_user
  );
  start_cycles = get_cpu_cycles();
  *DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_DMA_CHANNEL_CONTROL_REG_OFFSET) = 0x1; // start the DMA transfer
  while (*DMA_REG_ADDR(DMA_BASE_ADDRESS, X_DMA_STATUS_REG_OFFSET) == 0) {
    // DO NOTHING, WAIT FOR DMA TO FINISH
  }
  end_cycles = get_cpu_cycles();
  printf("DMA array swap took %lu cycles\n", end_cycles - start_cycles);

  // verify DMA swap
  for (int i = 0; i < TRANSFER_LENGHT_BENCHMARK; i++) {
    if (dst_array[i] != (0x11111111 + i * 0x11111111)) {
      printf("DMA swap verification failed at index %d: dst[%d] = 0x%x\n", i, i, dst_array[i]);
    }
  }
  printf("DMA swap verified successfully.\n");

  printf("Starting CPU array swap:\n");

  // Barrier before CPU operation
  asm volatile("fence rw, rw" ::: "memory");

  // CPU swap logic
  start_cycles = get_cpu_cycles();
  for (int i = 0; i < TRANSFER_LENGHT_BENCHMARK; i++) {
    uint32_t temp = src_array[i];
    src_array[i] = dst_array[i];
    dst_array[i] = temp;
  }
  end_cycles = get_cpu_cycles();

  // Barrier after CPU operation
  asm volatile("fence rw, rw" ::: "memory");

  printf("CPU array swap took %lu cycles\n", end_cycles - start_cycles);

  // Verify CPU swap
  for (int i = 0; i < TRANSFER_LENGHT_BENCHMARK; i++) {
    if (dst_array[i] != (0x11111111 + i * 0x11111111)) {
      printf("CPU swap verification failed at index %d: dst[%d] = 0x%x\n", i, i, dst_array[i]);
    }
  }
  printf("CPU swap verified successfully.\n");

  return EXIT_SUCCESS;
}