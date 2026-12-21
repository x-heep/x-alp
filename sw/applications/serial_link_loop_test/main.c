// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

// This test work only if wrapper is connected in a loop, 
// so the serial link RX/TX in the same x-alp memory

#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include "printf.h"
#include "core_v_mcu.h"


#define NWORDS 8
#define TIMEOUT 50000

#define SL_CTRL ((volatile uint32_t *) (EXT_PERIPHERAL_BASE_ADDRESS))

#define SL_CLK_ENA  (1u << 0)
#define SL_RST_N    (1u << 1)
#define SL_ISOLATED ((volatile uint32_t *)(EXT_PERIPHERAL_BASE_ADDRESS + 0x4))

int main() {
    asm volatile("csrwi 0x7C1, 0" ::: "memory");

    *SL_CTRL = SL_CLK_ENA;
    *SL_CTRL = SL_CLK_ENA | SL_RST_N;
    while (*SL_ISOLATED != 0) ; 

    volatile uint32_t *tx = (volatile uint32_t *)(EXT_SLAVES_BASE_ADDRESS + 0x20000UL);
    volatile uint32_t *rx = (volatile uint32_t *)(0x10000000UL + 0x20000UL);

    printf("0\n");

    for(int i = 0; i < NWORDS; i++) rx[i] = 0;
    printf("1\n");

    for(int i = 0; i < NWORDS; i++) tx[i] = 0xACAB0000 + i;
    printf("2\n");

    int t = 0;
    while(rx[NWORDS - 1] != 0xACAB0000 + (NWORDS - 1)) {
        if(++t > TIMEOUT) {
            printf("Write timeout\n");
            for (int i = 0; i < NWORDS; i++)
                printf("rx[%d] = 0x%x\n", i, rx[i]);
            return EXIT_FAILURE;
        }
    }

    for(int i = 0; i < NWORDS; i++) {
        uint32_t expected = 0xACAB0000 + i;
        if (rx[i] != expected) {
            printf("Error [%d]: expected 0x%x, read 0x%x\n", i, expected, rx[i]);
            return EXIT_FAILURE;
        }
    }

    for(int i = 0; i < NWORDS; i++) printf("rx[%d] = 0x%x\n", i, rx[i]);
    

    return EXIT_SUCCESS;
}
