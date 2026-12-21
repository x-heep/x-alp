// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.
// Inspired by X-HEEP wrapper (serial_link_xheep_wrapper.sv)

`include "axi/typedef.svh"
`include "axi/assign.svh"

module serial_link_xalp_wrapper
#(
    parameter logic [63:0] TX_BASE = 64'hF000_0000,
    parameter logic [63:0] RX_BASE = 64'h8000_0000,
    parameter int MaxClkDiv = 1024 
) (
    input logic clk_i,
    input logic rst_ni,
    input logic testmode_i,

    input core_v_mcu_pkg::axi_slv_req_t ext_slv_req_i,
    output core_v_mcu_pkg::axi_slv_rsp_t ext_slv_rsp_o,
    output  core_v_mcu_pkg::axi_mst_req_t ext_mst_req_o,
    input core_v_mcu_pkg::axi_mst_rsp_t ext_mst_rsp_i,
    input core_v_mcu_pkg::reg_req_t ext_reg_req_i,
    output  core_v_mcu_pkg::reg_rsp_t ext_reg_rsp_o,

    input  logic [serial_link_minimum_axi_pkg::NumChannels-1:0]                                     ddr_rcv_clk_i,
    output logic [serial_link_minimum_axi_pkg::NumChannels-1:0]                                     ddr_rcv_clk_o,
    input  logic [serial_link_minimum_axi_pkg::NumChannels-1:0][serial_link_minimum_axi_pkg::NumLanes-1:0] ddr_i,
    output logic [serial_link_minimum_axi_pkg::NumChannels-1:0][serial_link_minimum_axi_pkg::NumLanes-1:0] ddr_o

);

core_v_mcu_pkg::axi_slv_req_t atop_filter_mst_req_o;
core_v_mcu_pkg::axi_slv_rsp_t atop_filter_mst_rsp_i;

axi_atop_filter #(
    .AxiIdWidth(core_v_mcu_pkg::AxiSlvIdWidth),
    .AxiMaxWriteTxns(4),
    .axi_req_t(core_v_mcu_pkg::axi_slv_req_t),
    .axi_resp_t(core_v_mcu_pkg::axi_slv_rsp_t)
) i_axi_atop_filter (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .slv_req_i(ext_slv_req_i),
    .slv_resp_o(ext_slv_rsp_o),
    .mst_req_o(atop_filter_mst_req_o),
    .mst_resp_i(atop_filter_mst_rsp_i)
);

core_v_mcu_pkg::axi_reg_rsp_t tx_dw_conv_mst_rsp_i;
core_v_mcu_pkg::axi_reg_req_t tx_dw_conv_mst_req_o;

axi_dw_converter #(
    .AxiMaxReads        (4),
    .AxiSlvPortDataWidth(core_v_mcu_pkg::AxiDataWidth),   
    .AxiMstPortDataWidth(32),
    .AxiAddrWidth       (core_v_mcu_pkg::AxiAddrWidth),
    .AxiIdWidth         (core_v_mcu_pkg::AxiSlvIdWidth),  
    .aw_chan_t          (core_v_mcu_pkg::axi_slv_aw_chan_t),
    .mst_w_chan_t       (core_v_mcu_pkg::axi_reg_w_chan_t),  
    .slv_w_chan_t       (core_v_mcu_pkg::axi_slv_w_chan_t),  
    .b_chan_t           (core_v_mcu_pkg::axi_slv_b_chan_t),
    .ar_chan_t          (core_v_mcu_pkg::axi_slv_ar_chan_t),
    .mst_r_chan_t       (core_v_mcu_pkg::axi_reg_r_chan_t),  
    .slv_r_chan_t       (core_v_mcu_pkg::axi_slv_r_chan_t),  
    .axi_mst_req_t      (core_v_mcu_pkg::axi_reg_req_t),
    .axi_mst_resp_t     (core_v_mcu_pkg::axi_reg_rsp_t),
    .axi_slv_req_t      (core_v_mcu_pkg::axi_slv_req_t),
    .axi_slv_resp_t     (core_v_mcu_pkg::axi_slv_rsp_t)
) i_tx_axi_dw_converter (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .slv_req_i(atop_filter_mst_req_o),
    .slv_resp_o(atop_filter_mst_rsp_i),
    .mst_req_o(tx_dw_conv_mst_req_o),
    .mst_resp_i(tx_dw_conv_mst_rsp_i)
);

typedef logic [serial_link_minimum_axi_pkg::AXI_ID_WIDTH-1:0] sl_id_t;
`AXI_TYPEDEF_ALL(iw_tx, core_v_mcu_pkg::addr_t, sl_id_t, core_v_mcu_pkg::axi_reg_data_t, core_v_mcu_pkg::axi_reg_strb_t, core_v_mcu_pkg::axi_user_t)       


iw_tx_resp_t tx_iw_conv_mst_rsp_i;
iw_tx_req_t tx_iw_conv_mst_req_o;


axi_iw_converter #(
    .AxiSlvPortIdWidth     (core_v_mcu_pkg::AxiSlvIdWidth),            
    .AxiMstPortIdWidth     (serial_link_minimum_axi_pkg::AXI_ID_WIDTH), 
    .AxiSlvPortMaxUniqIds  (4),
    .AxiSlvPortMaxTxnsPerId(2),
    .AxiSlvPortMaxTxns     (4),
    .AxiMstPortMaxUniqIds  (2),   
    .AxiMstPortMaxTxnsPerId(4),
    .AxiAddrWidth          (core_v_mcu_pkg::AxiAddrWidth),
    .AxiDataWidth          (32),  
    .AxiUserWidth          (core_v_mcu_pkg::AxiUserWidth),
    .slv_req_t             (core_v_mcu_pkg::axi_reg_req_t),
    .slv_resp_t            (core_v_mcu_pkg::axi_reg_rsp_t),
    .mst_req_t             (iw_tx_req_t),
    .mst_resp_t            (iw_tx_resp_t)
) i_tx_axi_iw_converter (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .slv_req_i(tx_dw_conv_mst_req_o),
    .slv_resp_o(tx_dw_conv_mst_rsp_i),
    .mst_req_o(tx_iw_conv_mst_req_o),
    .mst_resp_i(tx_iw_conv_mst_rsp_i)
);


serial_link_minimum_axi_pkg::axi_req_t tx_remap_req;
serial_link_minimum_axi_pkg::axi_resp_t tx_remap_resp;

// TX AXI addr remap 
always_comb begin
    `AXI_SET_REQ_STRUCT(tx_remap_req, tx_iw_conv_mst_req_o)
    tx_remap_req.aw.addr = 32'(tx_iw_conv_mst_req_o.aw.addr - TX_BASE);
    tx_remap_req.ar.addr = 32'(tx_iw_conv_mst_req_o.ar.addr - TX_BASE);
    tx_remap_req.aw.user = '0;
    tx_remap_req.w.user  = '0;
    tx_remap_req.ar.user = '0;
end

always_comb begin
    `AXI_SET_RESP_STRUCT(tx_iw_conv_mst_rsp_i, tx_remap_resp)
end

logic clk_ena, clk_sl_i;
logic [1:0] isolate, isolated;
serial_link_minimum_axi_pkg::axi_req_t tx_sl_req;
serial_link_minimum_axi_pkg::axi_resp_t tx_sl_resp;

tc_clk_gating #(
		.IS_FUNCTIONAL(1'b0)
	) i_sl_cg (
    .clk_i(clk_i), 
		.en_i(clk_ena | ~rst_ni),
		.test_en_i(testmode_i), 
		.clk_o(clk_sl_i)
);

axi_isolate #(
    .NumPending(8), 
		.TerminateTransaction(1'b1), 
		.AtopSupport(1'b0),
    .AxiAddrWidth(32), 
		.AxiDataWidth(32), 
		.AxiIdWidth(1), 
		.AxiUserWidth(1),
    .axi_req_t(serial_link_minimum_axi_pkg::axi_req_t), 
		.axi_resp_t(serial_link_minimum_axi_pkg::axi_resp_t)
) i_iso_tx (
    .clk_i(clk_i), 
		.rst_ni(rst_ni),
    .slv_req_i(tx_remap_req), 
		.slv_resp_o(tx_remap_resp),
    .mst_req_o(tx_sl_req),    
		.mst_resp_i(tx_sl_resp),
    .isolate_i(isolate[0]),   
		.isolated_o(isolated[0])
);



logic reset_n, rst_sl_ni;

  tc_clk_mux2 i_tc_reset_mux (
      .clk0_i(reset_n & rst_ni),
      .clk1_i(rst_ni),
      .clk_sel_i(testmode_i),
      .clk_o(rst_sl_ni)
  );

	serial_link_minimum_axi_pkg::axi_req_t rx_sl_req;
  serial_link_minimum_axi_pkg::axi_resp_t rx_sl_resp;

  if (serial_link_minimum_axi_pkg::NumChannels > 1) begin : gen_multi_channel_serial_link // If used, regenerate channels registers with reggen 
    serial_link #(
        .axi_req_t  (serial_link_minimum_axi_pkg::axi_req_t),
        .axi_rsp_t  (serial_link_minimum_axi_pkg::axi_resp_t),
        .aw_chan_t  (serial_link_minimum_axi_pkg::axi_aw_t),
        .w_chan_t   (serial_link_minimum_axi_pkg::axi_w_t),
        .b_chan_t   (serial_link_minimum_axi_pkg::axi_b_t),
        .ar_chan_t  (serial_link_minimum_axi_pkg::axi_ar_t),
        .r_chan_t   (serial_link_minimum_axi_pkg::axi_r_t),
        .cfg_req_t  (core_v_mcu_pkg::reg_req_t),
        .cfg_rsp_t  (core_v_mcu_pkg::reg_rsp_t),
        .hw2reg_t   (serial_link_reg_pkg::serial_link_hw2reg_t),
        .reg2hw_t   (serial_link_reg_pkg::serial_link_reg2hw_t),
        .NumChannels(serial_link_minimum_axi_pkg::NumChannels),
        .NumLanes   (serial_link_minimum_axi_pkg::NumLanes),
        .MaxClkDiv  (MaxClkDiv),
        .NoRegCdc   (1'b1)
    ) i_serial_link (
        .clk_i        (clk_i),
        .rst_ni       (rst_ni),
        .clk_sl_i     (clk_sl_i),
        .rst_sl_ni    (rst_sl_ni),
        .clk_reg_i    (clk_i),
        .rst_reg_ni   (rst_ni),
        .testmode_i   (1'b0),
        .axi_in_req_i (tx_sl_req),
        .axi_in_rsp_o (tx_sl_resp),
        .axi_out_req_o(rx_sl_req),
        .axi_out_rsp_i(rx_sl_resp),
        .cfg_req_i    (ext_reg_req_i),
        .cfg_rsp_o    (ext_reg_rsp_o),
        .ddr_rcv_clk_i(ddr_rcv_clk_i),
        .ddr_rcv_clk_o(ddr_rcv_clk_o),
        .ddr_i        (ddr_i),
        .ddr_o        (ddr_o),
        .isolated_i   (isolated),
        .isolate_o    (isolate),
        .clk_ena_o    (clk_ena),
        .reset_no     (reset_n)
    );
  end else begin : gen_single_channel_serial_link
    serial_link #(
        .axi_req_t  (serial_link_minimum_axi_pkg::axi_req_t),
        .axi_rsp_t  (serial_link_minimum_axi_pkg::axi_resp_t),
        .aw_chan_t  (serial_link_minimum_axi_pkg::axi_aw_t),
        .w_chan_t   (serial_link_minimum_axi_pkg::axi_w_t),
        .b_chan_t   (serial_link_minimum_axi_pkg::axi_b_t),
        .ar_chan_t  (serial_link_minimum_axi_pkg::axi_ar_t),
        .r_chan_t   (serial_link_minimum_axi_pkg::axi_r_t),
        .cfg_req_t  (core_v_mcu_pkg::reg_req_t),
        .cfg_rsp_t  (core_v_mcu_pkg::reg_rsp_t),
        .hw2reg_t   (serial_link_single_channel_reg_pkg::serial_link_single_channel_hw2reg_t),
        .reg2hw_t   (serial_link_single_channel_reg_pkg::serial_link_single_channel_reg2hw_t),
        .NumChannels(serial_link_minimum_axi_pkg::NumChannels),
        .NumLanes   (serial_link_minimum_axi_pkg::NumLanes),
        .MaxClkDiv  (MaxClkDiv),
        .NoRegCdc   (1'b1)
    ) i_serial_link (
        .clk_i        (clk_i),
        .rst_ni       (rst_ni),
        .clk_sl_i     (clk_sl_i),
        .rst_sl_ni    (rst_sl_ni),
        .clk_reg_i    (clk_i),
        .rst_reg_ni   (rst_ni),
        .testmode_i   (1'b0),
        .axi_in_req_i (tx_sl_req),
        .axi_in_rsp_o (tx_sl_resp),
        .axi_out_req_o(rx_sl_req),
        .axi_out_rsp_i(rx_sl_resp),
        .cfg_req_i    (ext_reg_req_i),
        .cfg_rsp_o    (ext_reg_rsp_o),
        .ddr_rcv_clk_i(ddr_rcv_clk_i),
        .ddr_rcv_clk_o(ddr_rcv_clk_o),
        .ddr_i        (ddr_i),
        .ddr_o        (ddr_o),
        .isolated_i   (isolated),
        .isolate_o    (isolate),
        .clk_ena_o    (clk_ena),
        .reset_no     (reset_n)
    );
  end



serial_link_minimum_axi_pkg::axi_req_t rx_iso_req;
serial_link_minimum_axi_pkg::axi_resp_t rx_iso_resp;

axi_isolate #(
    .NumPending(8), 
		.TerminateTransaction(1'b1), 
		.AtopSupport(1'b0),
    .AxiAddrWidth(32), 
		.AxiDataWidth(32), 
		.AxiIdWidth(1), 
		.AxiUserWidth(1),
    .axi_req_t(serial_link_minimum_axi_pkg::axi_req_t), 
		.axi_resp_t(serial_link_minimum_axi_pkg::axi_resp_t)
) i_iso_rx (
    .clk_i(clk_i), 
		.rst_ni(rst_ni),
    .slv_req_i(rx_sl_req), 
		.slv_resp_o(rx_sl_resp),
    .mst_req_o(rx_iso_req),    
		.mst_resp_i(rx_iso_resp),
    .isolate_i(isolate[1]),   
		.isolated_o(isolated[1])
);

`AXI_TYPEDEF_ALL(iw_rx, core_v_mcu_pkg::addr_t, core_v_mcu_pkg::axi_mst_id_t, core_v_mcu_pkg::axi_reg_data_t, core_v_mcu_pkg::axi_reg_strb_t, core_v_mcu_pkg::axi_user_t)       

iw_rx_req_t rx_remap_req;
iw_rx_resp_t rx_remap_resp;

// RX AXI addr remap. iw conversion made by remap (ID 1 to 4)
always_comb begin
    `AXI_SET_REQ_STRUCT(rx_remap_req, rx_iso_req)
    rx_remap_req.aw.addr = rx_iso_req.aw.addr + RX_BASE;
    rx_remap_req.ar.addr = rx_iso_req.ar.addr + RX_BASE;
    rx_remap_req.aw.user = '0;
    rx_remap_req.w.user  = '0;
    rx_remap_req.ar.user = '0;
end

always_comb begin
    `AXI_SET_RESP_STRUCT(rx_iso_resp, rx_remap_resp)
end


axi_dw_converter #(
    .AxiMaxReads(4),
    .AxiSlvPortDataWidth(32),
    .AxiMstPortDataWidth(core_v_mcu_pkg::AxiDataWidth),
    .AxiAddrWidth(core_v_mcu_pkg::AxiAddrWidth),
    .AxiIdWidth(core_v_mcu_pkg::AxiMstIdWidth),
    .aw_chan_t(core_v_mcu_pkg::axi_mst_aw_chan_t),
    .mst_w_chan_t(core_v_mcu_pkg::axi_mst_w_chan_t),
    .slv_w_chan_t(iw_rx_w_chan_t),
    .b_chan_t(core_v_mcu_pkg::axi_mst_b_chan_t),
    .ar_chan_t(core_v_mcu_pkg::axi_mst_ar_chan_t),
    .mst_r_chan_t(core_v_mcu_pkg::axi_mst_r_chan_t),
    .slv_r_chan_t(iw_rx_r_chan_t),
    .axi_slv_req_t(iw_rx_req_t),
    .axi_slv_resp_t(iw_rx_resp_t),
    .axi_mst_req_t(core_v_mcu_pkg::axi_mst_req_t),
    .axi_mst_resp_t(core_v_mcu_pkg::axi_mst_rsp_t)
) i_rx_axi_dw_converter (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .slv_req_i(rx_remap_req),
    .slv_resp_o(rx_remap_resp),
    .mst_req_o(ext_mst_req_o),
    .mst_resp_i(ext_mst_rsp_i)
);





endmodule
