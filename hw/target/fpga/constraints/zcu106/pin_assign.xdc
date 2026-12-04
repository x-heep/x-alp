# Copyright 2026 X-HEEP contibutors
# Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# PL DDR4 pins come from the MIG board interface (ddr4_sdram_075).
# JTAG/UART on the PMOD headers, same pinout as ZCU104 (unused with PS_ENABLE).

# CLOCK (USER_SI570, 300 MHz)
set_property -dict {PACKAGE_PIN AH12 IOSTANDARD DIFF_SSTL12} [get_ports clk_300mhz_p]
set_property -dict {PACKAGE_PIN AJ12 IOSTANDARD DIFF_SSTL12} [get_ports clk_300mhz_n]

# RESET (CPU_RESET push button, active high)
set_property -dict {PACKAGE_PIN G13 IOSTANDARD LVCMOS18} [get_ports rst_i]
set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets rst_i]

# LEDS (GPIO_LED_0..3)
set_property -dict {PACKAGE_PIN AL11 IOSTANDARD LVCMOS12} [get_ports rst_led_o]
set_property -dict {PACKAGE_PIN AL13 IOSTANDARD LVCMOS12} [get_ports clk_led_o]
set_property -dict {PACKAGE_PIN AK13 IOSTANDARD LVCMOS12} [get_ports exit_valid_o]
set_property -dict {PACKAGE_PIN AE15 IOSTANDARD LVCMOS12} [get_ports exit_value_o]

# UART
set_property -dict {PACKAGE_PIN G8 IOSTANDARD LVCMOS33} [get_ports uart_tx_o]
set_property -dict {PACKAGE_PIN G6 IOSTANDARD LVCMOS33} [get_ports uart_rx_i]

# JTAG
set_property -dict {PACKAGE_PIN H8 IOSTANDARD LVCMOS33} [get_ports jtag_tdi_i]
set_property -dict {PACKAGE_PIN J6 IOSTANDARD LVCMOS33} [get_ports jtag_tdo_o]
set_property -dict {PACKAGE_PIN G7 IOSTANDARD LVCMOS33} [get_ports jtag_tms_i]
set_property -dict {PACKAGE_PIN H6 IOSTANDARD LVCMOS33} [get_ports jtag_tck_i]
set_property -dict {PACKAGE_PIN M9 IOSTANDARD LVCMOS33} [get_ports jtag_trst_ni]
set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets jtag_tck_i]
