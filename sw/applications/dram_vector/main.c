// DRAM round trip through the LLC. Needs LINKER=dram (with spm every LLC way is scratchpad and DRAM
// accesses stall), so the app test suite only simulates the dram build. To run it by hand:
//   make app PROJECT=dram_vector LINKER=dram
//   make verilator-opt BINARY=$(pwd)/sw/build/main.dram.elf

#include "axi_llc_regs.h"
#include "core_v_mcu.h"
#include "printf.h"
#include "x-alp.h"

#include <stdint.h>
#include <stdlib.h>

#define PRINTF_IN_FPGA 1
#define PRINTF_IN_SIM 0

#if TARGET_SIM && PRINTF_IN_SIM
#define PRINTF(fmt, ...) printf(fmt, ##__VA_ARGS__)
#elif PRINTF_IN_FPGA && !TARGET_SIM
#define PRINTF(fmt, ...) printf(fmt, ##__VA_ARGS__)
#else
#define PRINTF(...)
#endif

/* Code sits at the DRAM base and the stack at its top (dram.ld). */
#if TARGET_SIM
/* 4 KiB vector: the LLC flush between passes already forces every word through DRAM, keep the CI fast.
 * The testbench DRAM is 64 KiB and wraps, so park the vector 32 KiB in, between code and stack. */
#define N (1u << 10)
#define VEC_OFFSET 0x8000
#else
/* 4 MiB vector: 16x bigger than the 256 KiB LLC, so every pass streams from external DRAM. Park it 16 MiB in. */
#define N (1u << 20)
#define VEC_OFFSET 0x01000000
#endif

#define REG32(addr) (*(volatile uint32_t *)(addr))

/* Drain the stores, then write back and invalidate every LLC cache way: the next loads refill from DRAM.
 * The CVA6 D$ is write-through and does not allocate on store misses, so it holds no copy of the vector. */
static void llc_flush(void) {
  asm volatile("fence" ::: "memory");
  uint32_t ways = (1u << REG32(AXI_LLC_BASE_ADDRESS + AXI_LLC_SET_ASSO_LOW_REG_OFFSET)) - 1;
  ways &= ~REG32(AXI_LLC_BASE_ADDRESS + AXI_LLC_CFG_SPM_LOW_REG_OFFSET);
  REG32(AXI_LLC_BASE_ADDRESS + AXI_LLC_CFG_FLUSH_LOW_REG_OFFSET) = ways;
  REG32(AXI_LLC_BASE_ADDRESS + AXI_LLC_COMMIT_CFG_REG_OFFSET) = 1;
  while (REG32(AXI_LLC_BASE_ADDRESS + AXI_LLC_CFG_FLUSH_LOW_REG_OFFSET) != 0) {}
}

int main(int argc, char *argv[]) {
  volatile uint32_t *v = (volatile uint32_t *)(DRAM_START_ADDRESS + VEC_OFFSET);

  PRINTF("dram_vector: %u words (%u KiB) at %x\n", (unsigned)N, (unsigned)(N * 4 / 1024), (unsigned)(uintptr_t)v);

  /* pass 1: init v[i] = i */
  for (uint32_t i = 0; i < N; i++) v[i] = i;
  llc_flush();

  PRINTF("pass 1 done: init\n");

  /* pass 2: in-place v[i] = 3*v[i] + 1, every load is a DRAM refill of what pass 1 wrote back */
  uint32_t errors = 0;
  for (uint32_t i = 0; i < N; i++) {
    uint32_t x = v[i];
    errors += x != i;
    v[i] = 3 * x + 1;
  }
  llc_flush();

  if (errors) {
    PRINTF("FAIL: %u words did not survive the DRAM round trip\n", (unsigned)errors);
    return EXIT_FAILURE;
  }

  PRINTF("pass 2 done: v[i] = 3*v[i]+1\n");

  /* pass 3: reduce */
  uint64_t sum = 0;
  for (uint32_t i = 0; i < N; i++) sum += v[i];

  PRINTF("pass 3 done: sum hi %x lo %x\n", (unsigned)(sum >> 32), (unsigned)sum);

  /* closed form: 3*N*(N-1)/2 + N */
  uint64_t expected = 3ull * N * (N - 1) / 2 + N;

  if (sum != expected) {
    PRINTF("FAIL: sum hi %x lo %x, expected hi %x lo %x\n", (unsigned)(sum >> 32), (unsigned)sum,
           (unsigned)(expected >> 32), (unsigned)expected);
    return EXIT_FAILURE;
  }

  PRINTF("dram_vector OK\n");
  return EXIT_SUCCESS;
}
