#include "core_v_mcu.h"
// #include "dma_structs.h"
#include "printf.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define DMA_BASE_ADDRESS 0x0000000020060000
#define DMA_START_ADDRESS DMA_BASE_ADDRESS
#define DMA_SIZE 0x0000000000010000
#define DMA_END_ADDRESS (DMA_BASE_ADDRESS + DMA_SIZE)

// FIXME this needs to be removed, dma_structs.h
// cannot be imported for some reason.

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

int32_t A[16] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15};

int64_t B[16];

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

  printf("Starting DMA Test peripheral:\n");
  printf("DMA Start Address: 0x%lx\n", DMA_START_ADDRESS);

  // This is to get system cycles:

  dma_descriptor first = {
      .src_addr = 0x11111111,
      .dst_addr = 0x22222222,
      .next_desc_addr = 0x33333333, // no next descriptor
      .flags = 0x44444444           // start the transfer
  };
  // ADDRESS IS: 0x1003ffa0
  dma_descriptor second = {
      .src_addr = 0x55555555,
      .dst_addr = 0x66666666,
      .next_desc_addr = 0x77777777, // no next descriptor
      .flags = 0x88888888           // start the transfer
  };
  // ADDRESS IS: 0x1003f800
  printf("First descriptor address: 0x%lx\n", (int64_t)&first);
  printf("Second descriptor address: 0x%lx\n", (int64_t)&second);

  uint64_t start_cycles = get_cpu_cycles(); 
  *dma_start_address = (int64_t)&first; // start the DMA transfer
  while (second.dst_addr == 0x66666666 && second.src_addr == 0x55555555 && second.next_desc_addr == 0x77777777 &&
         second.flags == 0x88888888) {
    // do nothing from the cpu side
  }
  uint64_t end_cycles = get_cpu_cycles();
  printf("DMA transfer took %lu cycles\n", end_cycles - start_cycles);
  // now do it with the cpu
  start_cycles = get_cpu_cycles();
  second.dst_addr = first.dst_addr;
  second.src_addr = first.src_addr;
  second.next_desc_addr = first.next_desc_addr;
  second.flags = first.flags;
  end_cycles = get_cpu_cycles();
  printf("CPU transfer took %lu cycles\n", end_cycles - start_cycles);

  // printf("Sent descriptor address to DMA: 0x%lx\n", *dma_start_address);
  // printf("Sending second descriptor address to DMA: 0x%lx\n", (int64_t)&second);
  // *dma_start_address = (int64_t)&second; // start the DMA transfer

  return EXIT_SUCCESS;
}