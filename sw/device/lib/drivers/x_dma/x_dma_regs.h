// Generated register defines for x_dma

#ifndef _X_DMA_REG_DEFS_
#define _X_DMA_REG_DEFS_

#ifdef __cplusplus
extern "C" {
#endif
// Register width
#define X_DMA_PARAM_REG_WIDTH 32

// Input data pointer (word aligned)
#define X_DMA_SRC_PTR_REG_OFFSET 0x0

// Output data pointer (word aligned)
#define X_DMA_DST_PTR_REG_OFFSET 0x4

// Number of elements to copy from, defined with respect to the first
// dimension - Once a value is written, the copy starts
#define X_DMA_SIZE_D1_REG_OFFSET 0x8
#define X_DMA_SIZE_D1_SIZE_MASK 0xffff
#define X_DMA_SIZE_D1_SIZE_OFFSET 0
#define X_DMA_SIZE_D1_SIZE_FIELD                                                                                       \
  ((bitfield_field32_t){.mask = X_DMA_SIZE_D1_SIZE_MASK, .index = X_DMA_SIZE_D1_SIZE_OFFSET})

// Number of elements to copy from, defined with respect to the second
// dimension
#define X_DMA_SIZE_D2_REG_OFFSET 0xc
#define X_DMA_SIZE_D2_SIZE_MASK 0xffff
#define X_DMA_SIZE_D2_SIZE_OFFSET 0
#define X_DMA_SIZE_D2_SIZE_FIELD                                                                                       \
  ((bitfield_field32_t){.mask = X_DMA_SIZE_D2_SIZE_MASK, .index = X_DMA_SIZE_D2_SIZE_OFFSET})

// Status bits are set to one if a given event occurred
#define X_DMA_STATUS_REG_OFFSET 0x10
#define X_DMA_STATUS_READY_BIT 0
#define X_DMA_STATUS_TRANSFER_DONE_BIT 1

// Increment the D1 source pointer every time a word is copied
#define X_DMA_SRC_PTR_INC_D1_REG_OFFSET 0x14
#define X_DMA_SRC_PTR_INC_D1_INC_MASK 0x3f
#define X_DMA_SRC_PTR_INC_D1_INC_OFFSET 0
#define X_DMA_SRC_PTR_INC_D1_INC_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_SRC_PTR_INC_D1_INC_MASK, .index = X_DMA_SRC_PTR_INC_D1_INC_OFFSET})

// Increment the D2 source pointer every time a word is copied
#define X_DMA_SRC_PTR_INC_D2_REG_OFFSET 0x18
#define X_DMA_SRC_PTR_INC_D2_INC_MASK 0x7fffff
#define X_DMA_SRC_PTR_INC_D2_INC_OFFSET 0
#define X_DMA_SRC_PTR_INC_D2_INC_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_SRC_PTR_INC_D2_INC_MASK, .index = X_DMA_SRC_PTR_INC_D2_INC_OFFSET})

// Increment the D1 destination pointer every time a word is copied
#define X_DMA_DST_PTR_INC_D1_REG_OFFSET 0x1c
#define X_DMA_DST_PTR_INC_D1_INC_MASK 0x3f
#define X_DMA_DST_PTR_INC_D1_INC_OFFSET 0
#define X_DMA_DST_PTR_INC_D1_INC_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_DST_PTR_INC_D1_INC_MASK, .index = X_DMA_DST_PTR_INC_D1_INC_OFFSET})

// Increment the D2 destination pointer every time a word is copied
#define X_DMA_DST_PTR_INC_D2_REG_OFFSET 0x20
#define X_DMA_DST_PTR_INC_D2_INC_MASK 0x7fffff
#define X_DMA_DST_PTR_INC_D2_INC_OFFSET 0
#define X_DMA_DST_PTR_INC_D2_INC_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_DST_PTR_INC_D2_INC_MASK, .index = X_DMA_DST_PTR_INC_D2_INC_OFFSET})

// Width/type of the source data to transfer
#define X_DMA_SRC_DATA_TYPE_REG_OFFSET 0x24
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_MASK 0x3
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_OFFSET 0
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_FIELD                                                                            \
  ((bitfield_field32_t){.mask = X_DMA_SRC_DATA_TYPE_DATA_TYPE_MASK, .index = X_DMA_SRC_DATA_TYPE_DATA_TYPE_OFFSET})
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_VALUE_DMA_32BIT_WORD 0x0
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_VALUE_DMA_16BIT_WORD 0x1
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_VALUE_DMA_8BIT_WORD 0x2
#define X_DMA_SRC_DATA_TYPE_DATA_TYPE_VALUE_DMA_8BIT_WORD_2 0x3

// Channel control for the DMA: each bit is a channel, start/(not)stop chanel
// transfer
#define X_DMA_DMA_CHANNEL_CONTROL_REG_OFFSET 0x28
#define X_DMA_DMA_CHANNEL_CONTROL_CHAN_0_CNTRL_BIT 0
#define X_DMA_DMA_CHANNEL_CONTROL_CHAN_1_CNTRL_BIT 1

// AXI_options, read only for HW, read write SW:
#define X_DMA_AXI_OPTIONS_REG_OFFSET 0x2c
#define X_DMA_AXI_OPTIONS_BURST_TYPE_MASK 0x3
#define X_DMA_AXI_OPTIONS_BURST_TYPE_OFFSET 0
#define X_DMA_AXI_OPTIONS_BURST_TYPE_FIELD                                                                             \
  ((bitfield_field32_t){.mask = X_DMA_AXI_OPTIONS_BURST_TYPE_MASK, .index = X_DMA_AXI_OPTIONS_BURST_TYPE_OFFSET})
#define X_DMA_AXI_OPTIONS_BURST_TYPE_VALUE_FIXED 0x0
#define X_DMA_AXI_OPTIONS_BURST_TYPE_VALUE_INCR 0x1
#define X_DMA_AXI_OPTIONS_BURST_TYPE_VALUE_WRAP 0x2

// Source AXI transfer options, AXI ID, and additional pure-AXI attributes
#define X_DMA_SRC_AXI_OPT_REG_OFFSET 0x30
#define X_DMA_SRC_AXI_OPT_BURST_MASK 0x3
#define X_DMA_SRC_AXI_OPT_BURST_OFFSET 0
#define X_DMA_SRC_AXI_OPT_BURST_FIELD                                                                                  \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_BURST_MASK, .index = X_DMA_SRC_AXI_OPT_BURST_OFFSET})
#define X_DMA_SRC_AXI_OPT_BURST_VALUE_FIXED 0x0
#define X_DMA_SRC_AXI_OPT_BURST_VALUE_INCR 0x1
#define X_DMA_SRC_AXI_OPT_BURST_VALUE_WRAP 0x2
#define X_DMA_SRC_AXI_OPT_LOCK_BIT 2
#define X_DMA_SRC_AXI_OPT_CACHE_MASK 0xf
#define X_DMA_SRC_AXI_OPT_CACHE_OFFSET 3
#define X_DMA_SRC_AXI_OPT_CACHE_FIELD                                                                                  \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_CACHE_MASK, .index = X_DMA_SRC_AXI_OPT_CACHE_OFFSET})
#define X_DMA_SRC_AXI_OPT_PROT_MASK 0x7
#define X_DMA_SRC_AXI_OPT_PROT_OFFSET 7
#define X_DMA_SRC_AXI_OPT_PROT_FIELD                                                                                   \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_PROT_MASK, .index = X_DMA_SRC_AXI_OPT_PROT_OFFSET})
#define X_DMA_SRC_AXI_OPT_QOS_MASK 0xf
#define X_DMA_SRC_AXI_OPT_QOS_OFFSET 10
#define X_DMA_SRC_AXI_OPT_QOS_FIELD                                                                                    \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_QOS_MASK, .index = X_DMA_SRC_AXI_OPT_QOS_OFFSET})
#define X_DMA_SRC_AXI_OPT_REGION_MASK 0xf
#define X_DMA_SRC_AXI_OPT_REGION_OFFSET 14
#define X_DMA_SRC_AXI_OPT_REGION_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_REGION_MASK, .index = X_DMA_SRC_AXI_OPT_REGION_OFFSET})
#define X_DMA_SRC_AXI_OPT_AXI_ID_MASK 0xf
#define X_DMA_SRC_AXI_OPT_AXI_ID_OFFSET 18
#define X_DMA_SRC_AXI_OPT_AXI_ID_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_AXI_ID_MASK, .index = X_DMA_SRC_AXI_OPT_AXI_ID_OFFSET})
#define X_DMA_SRC_AXI_OPT_SIZE_MASK 0x7
#define X_DMA_SRC_AXI_OPT_SIZE_OFFSET 22
#define X_DMA_SRC_AXI_OPT_SIZE_FIELD                                                                                   \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_SIZE_MASK, .index = X_DMA_SRC_AXI_OPT_SIZE_OFFSET})
#define X_DMA_SRC_AXI_OPT_DOMAIN_MASK 0x3
#define X_DMA_SRC_AXI_OPT_DOMAIN_OFFSET 25
#define X_DMA_SRC_AXI_OPT_DOMAIN_FIELD                                                                                 \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_DOMAIN_MASK, .index = X_DMA_SRC_AXI_OPT_DOMAIN_OFFSET})
#define X_DMA_SRC_AXI_OPT_USER_MASK 0x1f
#define X_DMA_SRC_AXI_OPT_USER_OFFSET 27
#define X_DMA_SRC_AXI_OPT_USER_FIELD                                                                                   \
  ((bitfield_field32_t){.mask = X_DMA_SRC_AXI_OPT_USER_MASK, .index = X_DMA_SRC_AXI_OPT_USER_OFFSET})

// Width/type of the destination data to transfer
#define X_DMA_DST_DATA_TYPE_REG_OFFSET 0x34
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_MASK 0x3
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_OFFSET 0
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_FIELD                                                                            \
  ((bitfield_field32_t){.mask = X_DMA_DST_DATA_TYPE_DATA_TYPE_MASK, .index = X_DMA_DST_DATA_TYPE_DATA_TYPE_OFFSET})
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_VALUE_DMA_32BIT_WORD 0x0
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_VALUE_DMA_16BIT_WORD 0x1
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_VALUE_DMA_8BIT_WORD 0x2
#define X_DMA_DST_DATA_TYPE_DATA_TYPE_VALUE_DMA_8BIT_WORD_2 0x3

// Is the data to be sign extended? (Checked only if the dst data type is
// wider than the src data type)
#define X_DMA_SIGN_EXT_REG_OFFSET 0x38
#define X_DMA_SIGN_EXT_SIGNED_BIT 0

// Set the operational mode of the DMA
#define X_DMA_MODE_REG_OFFSET 0x3c
#define X_DMA_MODE_MODE_MASK 0x3
#define X_DMA_MODE_MODE_OFFSET 0
#define X_DMA_MODE_MODE_FIELD ((bitfield_field32_t){.mask = X_DMA_MODE_MODE_MASK, .index = X_DMA_MODE_MODE_OFFSET})
#define X_DMA_MODE_MODE_VALUE_LINEAR_MODE 0x0
#define X_DMA_MODE_MODE_VALUE_CIRCULAR_MODE 0x1
#define X_DMA_MODE_MODE_VALUE_ADDRESS_MODE 0x2
#define X_DMA_MODE_MODE_VALUE_SUBADDRESS_MODE 0x3

// Set the dimensionality of the DMA
#define X_DMA_DIM_CONFIG_REG_OFFSET 0x40
#define X_DMA_DIM_CONFIG_DMA_DIM_BIT 0

// DMA dimensionality inversion selector
#define X_DMA_DIM_INV_REG_OFFSET 0x44
#define X_DMA_DIM_INV_SEL_BIT 0

// Set the top padding
#define X_DMA_PAD_TOP_REG_OFFSET 0x48
#define X_DMA_PAD_TOP_PAD_MASK 0x3f
#define X_DMA_PAD_TOP_PAD_OFFSET 0
#define X_DMA_PAD_TOP_PAD_FIELD                                                                                        \
  ((bitfield_field32_t){.mask = X_DMA_PAD_TOP_PAD_MASK, .index = X_DMA_PAD_TOP_PAD_OFFSET})

// Set the bottom padding
#define X_DMA_PAD_BOTTOM_REG_OFFSET 0x4c
#define X_DMA_PAD_BOTTOM_PAD_MASK 0x3f
#define X_DMA_PAD_BOTTOM_PAD_OFFSET 0
#define X_DMA_PAD_BOTTOM_PAD_FIELD                                                                                     \
  ((bitfield_field32_t){.mask = X_DMA_PAD_BOTTOM_PAD_MASK, .index = X_DMA_PAD_BOTTOM_PAD_OFFSET})

// Set the right padding
#define X_DMA_PAD_RIGHT_REG_OFFSET 0x50
#define X_DMA_PAD_RIGHT_PAD_MASK 0x3f
#define X_DMA_PAD_RIGHT_PAD_OFFSET 0
#define X_DMA_PAD_RIGHT_PAD_FIELD                                                                                      \
  ((bitfield_field32_t){.mask = X_DMA_PAD_RIGHT_PAD_MASK, .index = X_DMA_PAD_RIGHT_PAD_OFFSET})

// Set the left padding
#define X_DMA_PAD_LEFT_REG_OFFSET 0x54
#define X_DMA_PAD_LEFT_PAD_MASK 0x3f
#define X_DMA_PAD_LEFT_PAD_OFFSET 0
#define X_DMA_PAD_LEFT_PAD_FIELD                                                                                       \
  ((bitfield_field32_t){.mask = X_DMA_PAD_LEFT_PAD_MASK, .index = X_DMA_PAD_LEFT_PAD_OFFSET})

// Will trigger a every "WINDOW_SIZE" writes
#define X_DMA_WINDOW_SIZE_REG_OFFSET 0x58
#define X_DMA_WINDOW_SIZE_WINDOW_SIZE_MASK 0x1fff
#define X_DMA_WINDOW_SIZE_WINDOW_SIZE_OFFSET 0
#define X_DMA_WINDOW_SIZE_WINDOW_SIZE_FIELD                                                                            \
  ((bitfield_field32_t){.mask = X_DMA_WINDOW_SIZE_WINDOW_SIZE_MASK, .index = X_DMA_WINDOW_SIZE_WINDOW_SIZE_OFFSET})

// Number of times the end of the window was reached since the beginning.
#define X_DMA_WINDOW_COUNT_REG_OFFSET 0x5c
#define X_DMA_WINDOW_COUNT_WINDOW_COUNT_MASK 0xff
#define X_DMA_WINDOW_COUNT_WINDOW_COUNT_OFFSET 0
#define X_DMA_WINDOW_COUNT_WINDOW_COUNT_FIELD                                                                          \
  ((bitfield_field32_t){.mask = X_DMA_WINDOW_COUNT_WINDOW_COUNT_MASK, .index = X_DMA_WINDOW_COUNT_WINDOW_COUNT_OFFSET})

// Interrupt Enable Register
#define X_DMA_INTERRUPT_EN_REG_OFFSET 0x60
#define X_DMA_INTERRUPT_EN_TRANSACTION_DONE_BIT 0
#define X_DMA_INTERRUPT_EN_WINDOW_DONE_BIT 1

// Interrupt Flag Register for transactions
#define X_DMA_TRANSACTION_IFR_REG_OFFSET 0x64
#define X_DMA_TRANSACTION_IFR_FLAG_BIT 0

// Interrupt Flag Register for windows
#define X_DMA_WINDOW_IFR_REG_OFFSET 0x68
#define X_DMA_WINDOW_IFR_FLAG_BIT 0

#ifdef __cplusplus
} // extern "C"
#endif
#endif // _X_DMA_REG_DEFS_
       // End generated register defines for x_dma