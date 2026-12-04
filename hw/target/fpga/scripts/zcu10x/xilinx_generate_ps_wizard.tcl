# Copyright 2026 X-HEEP contibutors
# Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# File: xilinx_generate_ps_wizard.tcl
# Author: Christian Conti {christian.conti@polito.it}
#
# PS block design for ZCU104/ZCU106 (board part taken from the project).
# Same control path as the X-HEEP aup-zu3 design (HPM0_FPD -> JTAG/UART/GPIO),
# plus a SmartConnect in front of the PL DDR4 MIG so both the X-ALP LLC and the
# PS (HPM0_LPD) reach the external DRAM: the PS preloads it for boot from DRAM.

# Must match core_v_mcu_pkg::DRAM_BUS_BASE_ADDR/SIZE and AxiLlcIdWidth, and the
# Clock Wizard output (SoC clock).
set DRAM_BASE   0x80000000
set DRAM_RANGE  0x10000000
set LLC_ID_W    7
set SOC_CLK_HZ  15000000

set design_name xilinx_ps_wizard
create_bd_design $design_name
current_bd_design $design_name
current_bd_instance /

# Ports: control path
set ps_uart_rx_i [ create_bd_port -dir I ps_uart_rx_i ]
set ps_uart_tx_o [ create_bd_port -dir O ps_uart_tx_o ]
set ps_tdi_o [ create_bd_port -dir O ps_tdi_o ]
set ps_tms_o [ create_bd_port -dir O ps_tms_o ]
set ps_tck_o [ create_bd_port -dir O ps_tck_o ]
set ps_tdo_i [ create_bd_port -dir I ps_tdo_i ]
set ps_gpio_i [ create_bd_port -dir I -from 1 -to 0 ps_gpio_i ]
set ps_gpio_o [ create_bd_port -dir O -from 4 -to 0 ps_gpio_o ]

# Ports: DRAM path (SoC clock domain)
set soc_clk_i [ create_bd_port -dir I -type clk -freq_hz $SOC_CLK_HZ soc_clk_i ]
set soc_rst_ni [ create_bd_port -dir I -type rst soc_rst_ni ]
set_property CONFIG.POLARITY {ACTIVE_LOW} $soc_rst_ni

set S_AXI_LLC [ create_bd_intf_port -mode Slave -vlnv xilinx.com:interface:aximm_rtl:1.0 S_AXI_LLC ]
set_property -dict [list \
  CONFIG.PROTOCOL {AXI4} \
  CONFIG.ADDR_WIDTH {32} \
  CONFIG.DATA_WIDTH {64} \
  CONFIG.ID_WIDTH $LLC_ID_W \
  CONFIG.HAS_QOS {1} \
  CONFIG.MAX_BURST_LENGTH {256} \
  CONFIG.SUPPORTS_NARROW_BURST {1} \
] $S_AXI_LLC

set M_AXI_DDR [ create_bd_intf_port -mode Master -vlnv xilinx.com:interface:aximm_rtl:1.0 M_AXI_DDR ]
set_property -dict [list \
  CONFIG.PROTOCOL {AXI4} \
  CONFIG.ADDR_WIDTH {32} \
  CONFIG.DATA_WIDTH {64} \
  CONFIG.HAS_QOS {1} \
] $M_AXI_DDR

set_property CONFIG.ASSOCIATED_BUSIF {S_AXI_LLC:M_AXI_DDR} $soc_clk_i
set_property CONFIG.ASSOCIATED_RESET {soc_rst_ni} $soc_clk_i

# PS: board preset (PS DDR, MIO, clocks), then HPM0_FPD (control) + HPM0_LPD (DRAM)
set zynq_ultra_ps [ create_bd_cell -type ip -vlnv xilinx.com:ip:zynq_ultra_ps_e:3.5 zynq_ultra_ps ]
apply_bd_automation -rule xilinx.com:bd_rule:zynq_ultra_ps_e -config {apply_board_preset "1"} $zynq_ultra_ps
set_property -dict [list \
   CONFIG.PSU__USE__IRQ0 {1} \
   CONFIG.PSU__USE__M_AXI_GP0 {1} \
   CONFIG.PSU__USE__M_AXI_GP1 {0} \
   CONFIG.PSU__USE__M_AXI_GP2 {1} \
   CONFIG.PSU__MAXIGP2__DATA_WIDTH {64} \
] $zynq_ultra_ps

set axi_jtag [ create_bd_cell -type ip -vlnv xilinx.com:ip:axi_jtag:1.0 axi_jtag ]
set axi_uartlite [ create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite ]

set axi_gpio [ create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio ]
set_property -dict [list \
   CONFIG.C_ALL_INPUTS_2 {1} \
   CONFIG.C_ALL_OUTPUTS {1} \
   CONFIG.C_GPIO2_WIDTH {2} \
   CONFIG.C_GPIO_WIDTH {5} \
   CONFIG.C_IS_DUAL {1} \
] $axi_gpio

set axi_smc [ create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 axi_smc ]
set_property -dict [list CONFIG.NUM_MI {3} CONFIG.NUM_SI {1}] $axi_smc

# DRAM crossbar: S00 = X-ALP LLC (SoC clock), S01 = PS HPM0_LPD (pl_clk0)
set axi_smc_ddr [ create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 axi_smc_ddr ]
set_property -dict [list CONFIG.NUM_MI {1} CONFIG.NUM_SI {2} CONFIG.NUM_CLKS {2}] $axi_smc_ddr

set rst_ps8_0 [ create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_ps8_0 ]

# Keep the X-HEEP IRQ layout: In0 = const, In1 = UART
set xlconcat_0 [ create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 xlconcat_0 ]
set_property CONFIG.NUM_PORTS {2} $xlconcat_0
set xlconstant_0 [ create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 xlconstant_0 ]

# Interface connections
connect_bd_intf_net [get_bd_intf_pins zynq_ultra_ps/M_AXI_HPM0_FPD] [get_bd_intf_pins axi_smc/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_smc/M00_AXI] [get_bd_intf_pins axi_jtag/s_axi]
connect_bd_intf_net [get_bd_intf_pins axi_smc/M01_AXI] [get_bd_intf_pins axi_uartlite/S_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_smc/M02_AXI] [get_bd_intf_pins axi_gpio/S_AXI]

connect_bd_intf_net [get_bd_intf_ports S_AXI_LLC] [get_bd_intf_pins axi_smc_ddr/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins zynq_ultra_ps/M_AXI_HPM0_LPD] [get_bd_intf_pins axi_smc_ddr/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_smc_ddr/M00_AXI] [get_bd_intf_ports M_AXI_DDR]

# Port connections
connect_bd_net [get_bd_pins axi_gpio/gpio_io_o] [get_bd_ports ps_gpio_o]
connect_bd_net [get_bd_ports ps_gpio_i] [get_bd_pins axi_gpio/gpio2_io_i]
connect_bd_net [get_bd_pins axi_jtag/tck] [get_bd_ports ps_tck_o]
connect_bd_net [get_bd_pins axi_jtag/tdi] [get_bd_ports ps_tdi_o]
connect_bd_net [get_bd_pins axi_jtag/tms] [get_bd_ports ps_tms_o]
connect_bd_net [get_bd_ports ps_tdo_i] [get_bd_pins axi_jtag/tdo]
connect_bd_net [get_bd_pins axi_uartlite/tx] [get_bd_ports ps_uart_tx_o]
connect_bd_net [get_bd_ports ps_uart_rx_i] [get_bd_pins axi_uartlite/rx]

connect_bd_net [get_bd_pins xlconstant_0/dout] [get_bd_pins xlconcat_0/In0]
connect_bd_net [get_bd_pins axi_uartlite/interrupt] [get_bd_pins xlconcat_0/In1]
connect_bd_net [get_bd_pins xlconcat_0/dout] [get_bd_pins zynq_ultra_ps/pl_ps_irq0]

connect_bd_net [get_bd_pins zynq_ultra_ps/pl_clk0] \
  [get_bd_pins zynq_ultra_ps/maxihpm0_fpd_aclk] \
  [get_bd_pins zynq_ultra_ps/maxihpm0_lpd_aclk] \
  [get_bd_pins rst_ps8_0/slowest_sync_clk] \
  [get_bd_pins axi_smc/aclk] \
  [get_bd_pins axi_jtag/s_axi_aclk] \
  [get_bd_pins axi_uartlite/s_axi_aclk] \
  [get_bd_pins axi_gpio/s_axi_aclk] \
  [get_bd_pins axi_smc_ddr/aclk]
connect_bd_net [get_bd_ports soc_clk_i] [get_bd_pins axi_smc_ddr/aclk1]

connect_bd_net [get_bd_pins zynq_ultra_ps/pl_resetn0] [get_bd_pins rst_ps8_0/ext_reset_in]
connect_bd_net [get_bd_pins rst_ps8_0/peripheral_aresetn] \
  [get_bd_pins axi_smc/aresetn] \
  [get_bd_pins axi_jtag/s_axi_aresetn] \
  [get_bd_pins axi_uartlite/s_axi_aresetn] \
  [get_bd_pins axi_gpio/s_axi_aresetn] \
  [get_bd_pins axi_smc_ddr/aresetn]

# Address map: control IPs as on aup-zu3 (driver finds them via the .hwh).
assign_bd_address -offset 0xA0000000 -range 0x00010000 -target_address_space [get_bd_addr_spaces zynq_ultra_ps/Data] [get_bd_addr_segs axi_jtag/s_axi/reg0] -force
assign_bd_address -offset 0xA0010000 -range 0x00010000 -target_address_space [get_bd_addr_spaces zynq_ultra_ps/Data] [get_bd_addr_segs axi_uartlite/S_AXI/Reg] -force
assign_bd_address -offset 0xA0020000 -range 0x00010000 -target_address_space [get_bd_addr_spaces zynq_ultra_ps/Data] [get_bd_addr_segs axi_gpio/S_AXI/Reg] -force
# DRAM at the same address for both masters (HPM0_LPD window starts at 0x80000000),
# so the MIG sees exactly what the LLC alone would send.
assign_bd_address -offset $DRAM_BASE -range $DRAM_RANGE -target_address_space [get_bd_addr_spaces zynq_ultra_ps/Data] [get_bd_addr_segs M_AXI_DDR/Reg] -force
assign_bd_address -offset $DRAM_BASE -range $DRAM_RANGE -target_address_space [get_bd_addr_spaces S_AXI_LLC] [get_bd_addr_segs M_AXI_DDR/Reg] -force

validate_bd_design
save_bd_design

set wrapper_path [ make_wrapper -fileset sources_1 -files [ get_files -norecurse xilinx_ps_wizard.bd ] -top ]
add_files -norecurse -fileset sources_1 $wrapper_path
