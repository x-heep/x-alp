// Copyright 2026 X-HEEP Contributors
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// Top-level module for the X-ALP SoC FPGA wrapper.
// Author: Christian Conti, Luigi Giuffrida <{christian.conti, luigi.giuffrida}@polito.it>

// ZCU104 and ZCU106 share the 300 MHz reference and the PL DDR4 MIG.
`ifdef FPGA_ZCU104
`define FPGA_PL_DDR4
`elsif FPGA_ZCU106
`define FPGA_PL_DDR4
`endif

module xilinx_core_v_mcu_wrapper #(
    parameter CLK_LED_COUNT_LENGTH = 27
) (
`ifdef FPGA_AUP_ZU3
    input logic clk_100mhz_n,
    input logic clk_100mhz_p,
`elsif FPGA_PL_DDR4
    input logic clk_300mhz_n,
    input logic clk_300mhz_p,

    output logic        ddr4_sdram_act_n,
    output logic [16:0] ddr4_sdram_adr,
    output logic [ 1:0] ddr4_sdram_ba,
    output logic        ddr4_sdram_bg,       // x16 SODIMM: one bank-group pin
    output logic        ddr4_sdram_ck_c,
    output logic        ddr4_sdram_ck_t,
    output logic        ddr4_sdram_cke,
    output logic        ddr4_sdram_cs_n,
    inout  wire  [ 7:0] ddr4_sdram_dm_n,
    inout  wire  [63:0] ddr4_sdram_dq,
    inout  wire  [ 7:0] ddr4_sdram_dqs_c,
    inout  wire  [ 7:0] ddr4_sdram_dqs_t,
    output logic        ddr4_sdram_odt,
    output logic        ddr4_sdram_reset_n,
`else
    input  logic        clk_i,
`endif

    inout logic rst_i,

    output logic rst_led_o,
    output logic clk_led_o,

`ifndef PS_ENABLE
    inout logic jtag_tck_i,
    inout logic jtag_tms_i,
    inout logic jtag_trst_ni,
    inout logic jtag_tdi_i,
    inout logic jtag_tdo_o,

    inout logic uart_rx_i,
    inout logic uart_tx_o,
`endif

    output logic exit_value_o,
    inout  logic exit_valid_o
);

    import core_v_mcu_pkg::*;

    wire clk_gen;
    wire rst_n;
`ifdef FPGA_PL_DDR4
    wire          ddr4_ref_clk;
    // MIG-side AXI: the LLC directly, or the PS SmartConnect output (LLC + PS).
    axi_llc_req_t ddr_req;
    axi_llc_rsp_t ddr_rsp;
`endif
    logic         [                      31:0] exit_value;
    logic         [CLK_LED_COUNT_LENGTH - 1:0] clk_count;

    axi_llc_req_t                              llc_req;
    axi_llc_rsp_t                              llc_rsp;
    axi_mst_rsp_t                              ext_mst_rsp_unused;

    // Active-low SoC and AXI reset; active-high DDR controller reset.
    assign rst_n     = !rst_i;
    assign rst_led_o = rst_n;
    assign clk_led_o = clk_count[CLK_LED_COUNT_LENGTH-1];

    always_ff @(posedge clk_gen or negedge rst_n) begin : clk_count_process
        if (!rst_n) begin
            clk_count <= '0;
        end else begin
            clk_count <= clk_count + 1'b1;
        end
    end

`ifdef FPGA_PL_DDR4
    xilinx_clk_wizard_wrapper xilinx_clk_wizard_wrapper_i (
        .CLK_IN1_D_0_clk_n(clk_300mhz_n),
        .CLK_IN1_D_0_clk_p(clk_300mhz_p),
        .clk_out1_0       (clk_gen),
        .ddr4_ref_clk     (ddr4_ref_clk)
    );
`elsif FPGA_AUP_ZU3
    xilinx_clk_wizard_wrapper xilinx_clk_wizard_wrapper_i (
        .CLK_IN1_D_0_clk_n(clk_100mhz_n),
        .CLK_IN1_D_0_clk_p(clk_100mhz_p),
        .clk_out1_0       (clk_gen)
    );
`else
    assign clk_gen = clk_i;
`endif

`ifdef PS_ENABLE
    // PS control path (same GPIO map as X-HEEP):
    //   ps_gpio_o[0] = rst_ni, [3] = jtag_trst_ni ([1], [2], [4] unused on X-ALP)
    //   ps_gpio_i[0] = exit_valid, [1] = exit_value[0]
    wire [1:0] ps_gpio_i;
    wire [4:0] ps_gpio_o;
    wire ps_tck, ps_tms, ps_tdi, ps_tdo;
    wire ps_uart_rx, ps_uart_tx;
    wire soc_rst_n = rst_n & ps_gpio_o[0];
    wire jtag_tck_i = ps_tck;
    wire jtag_tms_i = ps_tms;
    wire jtag_tdi_i = ps_tdi;
    wire jtag_trst_ni = ps_gpio_o[3];
    wire jtag_tdo_o;
    wire uart_rx_i = ps_uart_tx;
    wire uart_tx_o;
    assign ps_tdo     = jtag_tdo_o;
    assign ps_uart_rx = uart_tx_o;
    assign ps_gpio_i  = {exit_value[0], exit_valid_o};

    xilinx_ps_wizard_wrapper xilinx_ps_wizard_wrapper_i (
        .ps_gpio_i   (ps_gpio_i),
        .ps_gpio_o   (ps_gpio_o),
        .ps_tck_o    (ps_tck),
        .ps_tdi_o    (ps_tdi),
        .ps_tdo_i    (ps_tdo),
        .ps_tms_o    (ps_tms),
        .ps_uart_rx_i(ps_uart_rx),
        .ps_uart_tx_o(ps_uart_tx),

        // DRAM SmartConnect (SoC clock domain): LLC + PS HPM0_LPD -> MIG
        .soc_clk_i (clk_gen),
        .soc_rst_ni(rst_n),

        .S_AXI_LLC_awaddr (llc_req.aw.addr),
        .S_AXI_LLC_awid   (llc_req.aw.id),
        .S_AXI_LLC_awlen  (llc_req.aw.len),
        .S_AXI_LLC_awsize (llc_req.aw.size),
        .S_AXI_LLC_awburst(llc_req.aw.burst),
        .S_AXI_LLC_awlock (llc_req.aw.lock),
        .S_AXI_LLC_awcache(llc_req.aw.cache),
        .S_AXI_LLC_awprot (llc_req.aw.prot),
        .S_AXI_LLC_awqos  (llc_req.aw.qos),
        .S_AXI_LLC_awvalid(llc_req.aw_valid),
        .S_AXI_LLC_awready(llc_rsp.aw_ready),
        .S_AXI_LLC_wdata  (llc_req.w.data),
        .S_AXI_LLC_wstrb  (llc_req.w.strb),
        .S_AXI_LLC_wlast  (llc_req.w.last),
        .S_AXI_LLC_wvalid (llc_req.w_valid),
        .S_AXI_LLC_wready (llc_rsp.w_ready),
        .S_AXI_LLC_bid    (llc_rsp.b.id),
        .S_AXI_LLC_bresp  (llc_rsp.b.resp),
        .S_AXI_LLC_bvalid (llc_rsp.b_valid),
        .S_AXI_LLC_bready (llc_req.b_ready),
        .S_AXI_LLC_araddr (llc_req.ar.addr),
        .S_AXI_LLC_arid   (llc_req.ar.id),
        .S_AXI_LLC_arlen  (llc_req.ar.len),
        .S_AXI_LLC_arsize (llc_req.ar.size),
        .S_AXI_LLC_arburst(llc_req.ar.burst),
        .S_AXI_LLC_arlock (llc_req.ar.lock),
        .S_AXI_LLC_arcache(llc_req.ar.cache),
        .S_AXI_LLC_arprot (llc_req.ar.prot),
        .S_AXI_LLC_arqos  (llc_req.ar.qos),
        .S_AXI_LLC_arvalid(llc_req.ar_valid),
        .S_AXI_LLC_arready(llc_rsp.ar_ready),
        .S_AXI_LLC_rid    (llc_rsp.r.id),
        .S_AXI_LLC_rdata  (llc_rsp.r.data),
        .S_AXI_LLC_rresp  (llc_rsp.r.resp),
        .S_AXI_LLC_rlast  (llc_rsp.r.last),
        .S_AXI_LLC_rvalid (llc_rsp.r_valid),
        .S_AXI_LLC_rready (llc_req.r_ready),

        // M_AXI_DDR has no ID/region ports (SmartConnect drops them): tied below.
        .M_AXI_DDR_awaddr (ddr_req.aw.addr),
        .M_AXI_DDR_awlen  (ddr_req.aw.len),
        .M_AXI_DDR_awsize (ddr_req.aw.size),
        .M_AXI_DDR_awburst(ddr_req.aw.burst),
        .M_AXI_DDR_awlock (ddr_req.aw.lock),
        .M_AXI_DDR_awcache(ddr_req.aw.cache),
        .M_AXI_DDR_awprot (ddr_req.aw.prot),
        .M_AXI_DDR_awqos  (ddr_req.aw.qos),
        .M_AXI_DDR_awvalid(ddr_req.aw_valid),
        .M_AXI_DDR_awready(ddr_rsp.aw_ready),
        .M_AXI_DDR_wdata  (ddr_req.w.data),
        .M_AXI_DDR_wstrb  (ddr_req.w.strb),
        .M_AXI_DDR_wlast  (ddr_req.w.last),
        .M_AXI_DDR_wvalid (ddr_req.w_valid),
        .M_AXI_DDR_wready (ddr_rsp.w_ready),
        .M_AXI_DDR_bresp  (ddr_rsp.b.resp),
        .M_AXI_DDR_bvalid (ddr_rsp.b_valid),
        .M_AXI_DDR_bready (ddr_req.b_ready),
        .M_AXI_DDR_araddr (ddr_req.ar.addr),
        .M_AXI_DDR_arlen  (ddr_req.ar.len),
        .M_AXI_DDR_arsize (ddr_req.ar.size),
        .M_AXI_DDR_arburst(ddr_req.ar.burst),
        .M_AXI_DDR_arlock (ddr_req.ar.lock),
        .M_AXI_DDR_arcache(ddr_req.ar.cache),
        .M_AXI_DDR_arprot (ddr_req.ar.prot),
        .M_AXI_DDR_arqos  (ddr_req.ar.qos),
        .M_AXI_DDR_arvalid(ddr_req.ar_valid),
        .M_AXI_DDR_arready(ddr_rsp.ar_ready),
        .M_AXI_DDR_rdata  (ddr_rsp.r.data),
        .M_AXI_DDR_rresp  (ddr_rsp.r.resp),
        .M_AXI_DDR_rlast  (ddr_rsp.r.last),
        .M_AXI_DDR_rvalid (ddr_rsp.r_valid),
        .M_AXI_DDR_rready (ddr_req.r_ready)
    );
`else
    wire soc_rst_n = rst_n;
`endif

`ifdef FPGA_PL_DDR4
`ifndef PS_ENABLE
    assign ddr_req = llc_req;
    assign llc_rsp = ddr_rsp;
`else
    // SmartConnect master has no ID: MIG sees ID 0, responses return in order.
    assign ddr_req.aw.id     = '0;
    assign ddr_req.ar.id     = '0;
    assign ddr_req.aw.region = '0;
    assign ddr_req.ar.region = '0;
`endif
`endif

    // External power domains: ideal power switches, the ack follows the switch
    power_manager_pkg::power_manager_out_t [core_v_mcu_pkg::NUM_EXT_PD_RND-1:0] pwr_ctrl;
    power_manager_pkg::power_manager_in_t  [core_v_mcu_pkg::NUM_EXT_PD_RND-1:0] pwr_ack;

    for (genvar i = 0; i < core_v_mcu_pkg::NUM_EXT_PD_RND; i++) begin : gen_pwr_ack
        assign pwr_ack[i].pwrgate_ack_n = pwr_ctrl[i].pwrgate_en_n;
    end

    x_alp x_alp_system_i (
        .clk_i         (clk_gen),
        .rst_ni        (soc_rst_n),
        .jtag_tck_i    (jtag_tck_i),
        .jtag_tms_i    (jtag_tms_i),
        .jtag_trst_ni  (jtag_trst_ni),
        .jtag_tdi_i    (jtag_tdi_i),
        .jtag_tdo_o    (jtag_tdo_o),
        .jtag_tdo_oe_o (),
        .uart_rx_i     (uart_rx_i),
        .uart_tx_o     (uart_tx_o),
        .exit_valid_o  (exit_valid_o),
        .exit_value_o  (exit_value),
        .ext_slv_req_o (),
        .ext_slv_rsp_i ('0),
        .ext_mst_req_i ('0),
        .ext_mst_rsp_o (ext_mst_rsp_unused),
        .ext_llc_req_o (llc_req),
        .ext_llc_rsp_i (llc_rsp),
        .ext_reg_req_o (),
        .ext_reg_rsp_i ('0),
        .test_mode_i   (1'b0),
        .ext_intr_i    ('0),
        .ext_pwr_ctrl_o(pwr_ctrl),
        .ext_pwr_ack_i (pwr_ack)
    );

    assign exit_value_o = exit_value[0];

`ifdef FPGA_PL_DDR4
    xilinx_ddr4_ctrl_wizard ddr4_ctrl_i (
        .ddr4_sdram_act_n  (ddr4_sdram_act_n),
        .ddr4_sdram_adr    (ddr4_sdram_adr),
        .ddr4_sdram_ba     (ddr4_sdram_ba),
        .ddr4_sdram_bg     (ddr4_sdram_bg),
        .ddr4_sdram_ck_c   (ddr4_sdram_ck_c),
        .ddr4_sdram_ck_t   (ddr4_sdram_ck_t),
        .ddr4_sdram_cke    (ddr4_sdram_cke),
        .ddr4_sdram_cs_n   (ddr4_sdram_cs_n),
        .ddr4_sdram_dm_n   (ddr4_sdram_dm_n),
        .ddr4_sdram_dq     (ddr4_sdram_dq),
        .ddr4_sdram_dqs_c  (ddr4_sdram_dqs_c),
        .ddr4_sdram_dqs_t  (ddr4_sdram_dqs_t),
        .ddr4_sdram_odt    (ddr4_sdram_odt),
        .ddr4_sdram_reset_n(ddr4_sdram_reset_n),

        .c0_sys_clk_i(ddr4_ref_clk),

        .S_AXI_awaddr  (ddr_req.aw.addr),
        .S_AXI_awid    (ddr_req.aw.id),
        .S_AXI_awlen   (ddr_req.aw.len),
        .S_AXI_awsize  (ddr_req.aw.size),
        .S_AXI_awburst (ddr_req.aw.burst),
        .S_AXI_awlock  (ddr_req.aw.lock),
        .S_AXI_awcache (ddr_req.aw.cache),
        .S_AXI_awprot  (ddr_req.aw.prot),
        .S_AXI_awregion(ddr_req.aw.region),
        .S_AXI_awqos   (ddr_req.aw.qos),
        .S_AXI_awvalid (ddr_req.aw_valid),
        .S_AXI_awready (ddr_rsp.aw_ready),

        .S_AXI_wdata (ddr_req.w.data),
        .S_AXI_wstrb (ddr_req.w.strb),
        .S_AXI_wlast (ddr_req.w.last),
        .S_AXI_wvalid(ddr_req.w_valid),
        .S_AXI_wready(ddr_rsp.w_ready),

        .S_AXI_bid   (ddr_rsp.b.id),
        .S_AXI_bresp (ddr_rsp.b.resp),
        .S_AXI_bvalid(ddr_rsp.b_valid),
        .S_AXI_bready(ddr_req.b_ready),

        .S_AXI_araddr  (ddr_req.ar.addr),
        .S_AXI_arid    (ddr_req.ar.id),
        .S_AXI_arlen   (ddr_req.ar.len),
        .S_AXI_arsize  (ddr_req.ar.size),
        .S_AXI_arburst (ddr_req.ar.burst),
        .S_AXI_arlock  (ddr_req.ar.lock),
        .S_AXI_arcache (ddr_req.ar.cache),
        .S_AXI_arprot  (ddr_req.ar.prot),
        .S_AXI_arregion(ddr_req.ar.region),
        .S_AXI_arqos   (ddr_req.ar.qos),
        .S_AXI_arvalid (ddr_req.ar_valid),
        .S_AXI_arready (ddr_rsp.ar_ready),

        .S_AXI_rid   (ddr_rsp.r.id),
        .S_AXI_rdata (ddr_rsp.r.data),
        .S_AXI_rresp (ddr_rsp.r.resp),
        .S_AXI_rlast (ddr_rsp.r.last),
        .S_AXI_rvalid(ddr_rsp.r_valid),
        .S_AXI_rready(ddr_req.r_ready),

        .s_axi_aclk   (clk_gen),
        .s_axi_aresetn(rst_n),
        .sys_rst      (rst_i)
    );
`else
    assign llc_rsp = '0;
`endif

endmodule
