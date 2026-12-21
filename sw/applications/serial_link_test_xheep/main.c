// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

//See sl_test.md in util/serial_link_xheep_bridge 

#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include "printf.h"
#include "core_v_mcu.h"

#define NWORDS   4
#define TIMEOUT  50000
#define TX_OFF   0xFE00UL    
#define RX_OFF   0x20000UL    

#define SL_CTRL    ((volatile uint32_t *)(EXT_PERIPHERAL_BASE_ADDRESS))
#define SL_CLK_ENA (1u << 0)
#define SL_RST_N   (1u << 1)
#define SL_ISO_IN  (1u << 8)
#define SL_ISO_OUT (1u << 9)
#define SL_ISOLATED ((volatile uint32_t *)(EXT_PERIPHERAL_BASE_ADDRESS + 0x4))

int main(void) {
    asm volatile("csrwi 0x7C1, 0" ::: "memory");          

    *SL_CTRL = SL_CLK_ENA | SL_ISO_IN | SL_ISO_OUT;
    *SL_CTRL = SL_CLK_ENA | SL_RST_N | SL_ISO_IN | SL_ISO_OUT;                
    *SL_CTRL = SL_CLK_ENA | SL_RST_N;      
    while (*SL_ISOLATED != 0) ;            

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

    for(int i = 0; i < NWORDS; i++) printf("rx[%d] = 0x%x\n", i, rx[i]);

    printf("x-alp: data exchanged successfully\n");
    return EXIT_SUCCESS;
}