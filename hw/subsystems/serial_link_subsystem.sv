// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.
//
// Serial link subsystem: core_v_mcu_pkg::NumSerialLinks serial links, all with
// the same link parameters. Link i bridges a TX window (AXI slave of the bus)
// and an RX master (AXI master of the bus) to its DDR pins:
//   TX: a transaction to SL_TX_BASE[i] + x leaves on the link with address x.
//   RX: a transaction received with address x is issued at SL_RX_BASE[i] + x.
// Inspired by X-HEEP wrapper (serial_link_xheep_wrapper.sv)

`include "axi/typedef.svh"
`include "axi/assign.svh"

module serial_link_subsystem (
    input logic [core_v_mcu_pkg::NumSerialLinks-1:0] clk_i,
    input logic [core_v_mcu_pkg::NumSerialLinks-1:0] rst_ni,
    input logic                                      testmode_i,

    // TX windows (bus slaves), RX masters and configuration registers
    input  core_v_mcu_pkg::axi_slv_req_t [core_v_mcu_pkg::NumSerialLinks-1:0] axi_slv_req_i,
    output core_v_mcu_pkg::axi_slv_rsp_t [core_v_mcu_pkg::NumSerialLinks-1:0] axi_slv_rsp_o,
    output core_v_mcu_pkg::axi_mst_req_t [core_v_mcu_pkg::NumSerialLinks-1:0] axi_mst_req_o,
    input  core_v_mcu_pkg::axi_mst_rsp_t [core_v_mcu_pkg::NumSerialLinks-1:0] axi_mst_rsp_i,
    input  core_v_mcu_pkg::reg_req_t     [core_v_mcu_pkg::NumSerialLinks-1:0] reg_req_i,
    output core_v_mcu_pkg::reg_rsp_t     [core_v_mcu_pkg::NumSerialLinks-1:0] reg_rsp_o,

    // DDR pins
    input  logic [core_v_mcu_pkg::NumSerialLinks-1:0][core_v_mcu_pkg::SlNumChannels-1:0] ddr_rcv_clk_i,
    output logic [core_v_mcu_pkg::NumSerialLinks-1:0][core_v_mcu_pkg::SlNumChannels-1:0] ddr_rcv_clk_o,
    input  logic [core_v_mcu_pkg::NumSerialLinks-1:0][core_v_mcu_pkg::SlNumChannels-1:0][core_v_mcu_pkg::SlNumLanes-1:0] ddr_i,
    output logic [core_v_mcu_pkg::NumSerialLinks-1:0][core_v_mcu_pkg::SlNumChannels-1:0][core_v_mcu_pkg::SlNumLanes-1:0] ddr_o
);

    for (genvar i = 0; i < core_v_mcu_pkg::NumSerialLinks; i++) begin : gen_serial_link

        // ---------------------------------------------
        // TX: bus slave -> 32-bit, 1-ID-bit AXI of the link
        // ---------------------------------------------

        core_v_mcu_pkg::axi_slv_req_t atop_filter_mst_req;
        core_v_mcu_pkg::axi_slv_rsp_t atop_filter_mst_rsp;

        axi_atop_filter #(
            .AxiIdWidth     (core_v_mcu_pkg::AxiSlvIdWidth),
            .AxiMaxWriteTxns(4),
            .axi_req_t      (core_v_mcu_pkg::axi_slv_req_t),
            .axi_resp_t     (core_v_mcu_pkg::axi_slv_rsp_t)
        ) i_axi_atop_filter (
            .clk_i     (clk_i[i]),
            .rst_ni    (rst_ni[i]),
            .slv_req_i (axi_slv_req_i[i]),
            .slv_resp_o(axi_slv_rsp_o[i]),
            .mst_req_o (atop_filter_mst_req),
            .mst_resp_i(atop_filter_mst_rsp)
        );

        core_v_mcu_pkg::axi_reg_req_t tx_dw_conv_mst_req;
        core_v_mcu_pkg::axi_reg_rsp_t tx_dw_conv_mst_rsp;

        axi_dw_converter #(
            .AxiMaxReads        (4),
            .AxiSlvPortDataWidth(core_v_mcu_pkg::AxiDataWidth),
            .AxiMstPortDataWidth(core_v_mcu_pkg::SlAxiDataWidth),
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
            .clk_i     (clk_i[i]),
            .rst_ni    (rst_ni[i]),
            .slv_req_i (atop_filter_mst_req),
            .slv_resp_o(atop_filter_mst_rsp),
            .mst_req_o (tx_dw_conv_mst_req),
            .mst_resp_i(tx_dw_conv_mst_rsp)
        );

        `AXI_TYPEDEF_ALL(iw_tx, core_v_mcu_pkg::addr_t, core_v_mcu_pkg::sl_axi_id_t,
                         core_v_mcu_pkg::axi_reg_data_t, core_v_mcu_pkg::axi_reg_strb_t,
                         core_v_mcu_pkg::axi_user_t)

        iw_tx_req_t  tx_iw_conv_mst_req;
        iw_tx_resp_t tx_iw_conv_mst_rsp;

        axi_iw_converter #(
            .AxiSlvPortIdWidth     (core_v_mcu_pkg::AxiSlvIdWidth),
            .AxiMstPortIdWidth     (core_v_mcu_pkg::SlAxiIdWidth),
            .AxiSlvPortMaxUniqIds  (4),
            .AxiSlvPortMaxTxnsPerId(2),
            .AxiSlvPortMaxTxns     (4),
            .AxiMstPortMaxUniqIds  (2),
            .AxiMstPortMaxTxnsPerId(4),
            .AxiAddrWidth          (core_v_mcu_pkg::AxiAddrWidth),
            .AxiDataWidth          (core_v_mcu_pkg::SlAxiDataWidth),
            .AxiUserWidth          (core_v_mcu_pkg::AxiUserWidth),
            .slv_req_t             (core_v_mcu_pkg::axi_reg_req_t),
            .slv_resp_t            (core_v_mcu_pkg::axi_reg_rsp_t),
            .mst_req_t             (iw_tx_req_t),
            .mst_resp_t            (iw_tx_resp_t)
        ) i_tx_axi_iw_converter (
            .clk_i     (clk_i[i]),
            .rst_ni    (rst_ni[i]),
            .slv_req_i (tx_dw_conv_mst_req),
            .slv_resp_o(tx_dw_conv_mst_rsp),
            .mst_req_o (tx_iw_conv_mst_req),
            .mst_resp_i(tx_iw_conv_mst_rsp)
        );

        core_v_mcu_pkg::sl_axi_req_t tx_remap_req;
        core_v_mcu_pkg::sl_axi_rsp_t tx_remap_rsp;

        // TX address remap: the offset in the window goes on the link
        always_comb begin
            `AXI_SET_REQ_STRUCT(tx_remap_req, tx_iw_conv_mst_req)
            tx_remap_req.aw.addr = core_v_mcu_pkg::sl_axi_addr_t'(tx_iw_conv_mst_req.aw.addr
                                                                  - core_v_mcu_pkg::SL_TX_BASE[i]);
            tx_remap_req.ar.addr = core_v_mcu_pkg::sl_axi_addr_t'(tx_iw_conv_mst_req.ar.addr
                                                                  - core_v_mcu_pkg::SL_TX_BASE[i]);
            tx_remap_req.aw.user = '0;
            tx_remap_req.w.user = '0;
            tx_remap_req.ar.user = '0;
        end

        always_comb begin
            `AXI_SET_RESP_STRUCT(tx_iw_conv_mst_rsp, tx_remap_rsp)
        end

        // ---------------------------------------------
        // Serial link with clock gate, reset and isolation
        // ---------------------------------------------

        logic clk_ena, clk_sl;
        logic [1:0] isolate, isolated;
        core_v_mcu_pkg::sl_axi_req_t tx_sl_req;
        core_v_mcu_pkg::sl_axi_rsp_t tx_sl_rsp;

        tc_clk_gating #(
            .IS_FUNCTIONAL(1'b0)
        ) i_sl_cg (
            .clk_i    (clk_i[i]),
            .en_i     (clk_ena | ~rst_ni[i]),
            .test_en_i(testmode_i),
            .clk_o    (clk_sl)
        );

        axi_isolate #(
            .NumPending          (8),
            .TerminateTransaction(1'b1),
            .AtopSupport         (1'b0),
            .AxiAddrWidth        (core_v_mcu_pkg::SlAxiAddrWidth),
            .AxiDataWidth        (core_v_mcu_pkg::SlAxiDataWidth),
            .AxiIdWidth          (core_v_mcu_pkg::SlAxiIdWidth),
            .AxiUserWidth        (core_v_mcu_pkg::SlAxiUserWidth),
            .axi_req_t           (core_v_mcu_pkg::sl_axi_req_t),
            .axi_resp_t          (core_v_mcu_pkg::sl_axi_rsp_t)
        ) i_iso_tx (
            .clk_i     (clk_i[i]),
            .rst_ni    (rst_ni[i]),
            .slv_req_i (tx_remap_req),
            .slv_resp_o(tx_remap_rsp),
            .mst_req_o (tx_sl_req),
            .mst_resp_i(tx_sl_rsp),
            .isolate_i (isolate[0]),
            .isolated_o(isolated[0])
        );

        logic reset_n, rst_sl_n;

        tc_clk_mux2 i_tc_reset_mux (
            .clk0_i   (reset_n & rst_ni[i]),
            .clk1_i   (rst_ni[i]),
            .clk_sel_i(testmode_i),
            .clk_o    (rst_sl_n)
        );

        core_v_mcu_pkg::sl_axi_req_t rx_sl_req;
        core_v_mcu_pkg::sl_axi_rsp_t rx_sl_rsp;

        serial_link #(
            .axi_req_t        (core_v_mcu_pkg::sl_axi_req_t),
            .axi_rsp_t        (core_v_mcu_pkg::sl_axi_rsp_t),
            .aw_chan_t        (core_v_mcu_pkg::sl_axi_aw_chan_t),
            .w_chan_t         (core_v_mcu_pkg::sl_axi_w_chan_t),
            .b_chan_t         (core_v_mcu_pkg::sl_axi_b_chan_t),
            .ar_chan_t        (core_v_mcu_pkg::sl_axi_ar_chan_t),
            .r_chan_t         (core_v_mcu_pkg::sl_axi_r_chan_t),
            .cfg_req_t        (core_v_mcu_pkg::reg_req_t),
            .cfg_rsp_t        (core_v_mcu_pkg::reg_rsp_t),
            .NumChannels      (core_v_mcu_pkg::SlNumChannels),
            .NumLanes         (core_v_mcu_pkg::SlNumLanes),
            .MaxClkDiv        (core_v_mcu_pkg::SlMaxClkDiv),
            .NumCredits       (core_v_mcu_pkg::SlNumCredits),
            .RawModeFifoDepth (core_v_mcu_pkg::SlRawModeFifoDepth),
            .FlushCounterWidth(core_v_mcu_pkg::SlFlushCounterWidth),
            .NoRegCdc         (1'b1)
        ) i_serial_link (
            .clk_i        (clk_i[i]),
            .rst_ni       (rst_ni[i]),
            .clk_sl_i     (clk_sl),
            .rst_sl_ni    (rst_sl_n),
            .clk_reg_i    (clk_i[i]),
            .rst_reg_ni   (rst_ni[i]),
            .testmode_i   (1'b0),
            .axi_in_req_i (tx_sl_req),
            .axi_in_rsp_o (tx_sl_rsp),
            .axi_out_req_o(rx_sl_req),
            .axi_out_rsp_i(rx_sl_rsp),
            .cfg_req_i    (reg_req_i[i]),
            .cfg_rsp_o    (reg_rsp_o[i]),
            .ddr_rcv_clk_i(ddr_rcv_clk_i[i]),
            .ddr_rcv_clk_o(ddr_rcv_clk_o[i]),
            .ddr_i        (ddr_i[i]),
            .ddr_o        (ddr_o[i]),
            .isolated_i   (isolated),
            .isolate_o    (isolate),
            .clk_ena_o    (clk_ena),
            .reset_no     (reset_n)
        );

        // ---------------------------------------------
        // RX: AXI of the link -> bus master
        // ---------------------------------------------

        core_v_mcu_pkg::sl_axi_req_t rx_iso_req;
        core_v_mcu_pkg::sl_axi_rsp_t rx_iso_rsp;

        axi_isolate #(
            .NumPending          (8),
            .TerminateTransaction(1'b1),
            .AtopSupport         (1'b0),
            .AxiAddrWidth        (core_v_mcu_pkg::SlAxiAddrWidth),
            .AxiDataWidth        (core_v_mcu_pkg::SlAxiDataWidth),
            .AxiIdWidth          (core_v_mcu_pkg::SlAxiIdWidth),
            .AxiUserWidth        (core_v_mcu_pkg::SlAxiUserWidth),
            .axi_req_t           (core_v_mcu_pkg::sl_axi_req_t),
            .axi_resp_t          (core_v_mcu_pkg::sl_axi_rsp_t)
        ) i_iso_rx (
            .clk_i     (clk_i[i]),
            .rst_ni    (rst_ni[i]),
            .slv_req_i (rx_sl_req),
            .slv_resp_o(rx_sl_rsp),
            .mst_req_o (rx_iso_req),
            .mst_resp_i(rx_iso_rsp),
            .isolate_i (isolate[1]),
            .isolated_o(isolated[1])
        );

        `AXI_TYPEDEF_ALL(iw_rx, core_v_mcu_pkg::addr_t, core_v_mcu_pkg::axi_mst_id_t,
                         core_v_mcu_pkg::axi_reg_data_t, core_v_mcu_pkg::axi_reg_strb_t,
                         core_v_mcu_pkg::axi_user_t)

        iw_rx_req_t  rx_remap_req;
        iw_rx_resp_t rx_remap_rsp;

        // RX address remap. The ID widening (1 to AxiMstIdWidth bits) is done here too
        always_comb begin
            `AXI_SET_REQ_STRUCT(rx_remap_req, rx_iso_req)
            rx_remap_req.aw.addr = rx_iso_req.aw.addr + core_v_mcu_pkg::SL_RX_BASE[i];
            rx_remap_req.ar.addr = rx_iso_req.ar.addr + core_v_mcu_pkg::SL_RX_BASE[i];
            rx_remap_req.aw.user = '0;
            rx_remap_req.w.user  = '0;
            rx_remap_req.ar.user = '0;
        end

        always_comb begin
            `AXI_SET_RESP_STRUCT(rx_iso_rsp, rx_remap_rsp)
        end

        axi_dw_converter #(
            .AxiMaxReads        (4),
            .AxiSlvPortDataWidth(core_v_mcu_pkg::SlAxiDataWidth),
            .AxiMstPortDataWidth(core_v_mcu_pkg::AxiDataWidth),
            .AxiAddrWidth       (core_v_mcu_pkg::AxiAddrWidth),
            .AxiIdWidth         (core_v_mcu_pkg::AxiMstIdWidth),
            .aw_chan_t          (core_v_mcu_pkg::axi_mst_aw_chan_t),
            .mst_w_chan_t       (core_v_mcu_pkg::axi_mst_w_chan_t),
            .slv_w_chan_t       (iw_rx_w_chan_t),
            .b_chan_t           (core_v_mcu_pkg::axi_mst_b_chan_t),
            .ar_chan_t          (core_v_mcu_pkg::axi_mst_ar_chan_t),
            .mst_r_chan_t       (core_v_mcu_pkg::axi_mst_r_chan_t),
            .slv_r_chan_t       (iw_rx_r_chan_t),
            .axi_slv_req_t      (iw_rx_req_t),
            .axi_slv_resp_t     (iw_rx_resp_t),
            .axi_mst_req_t      (core_v_mcu_pkg::axi_mst_req_t),
            .axi_mst_resp_t     (core_v_mcu_pkg::axi_mst_rsp_t)
        ) i_rx_axi_dw_converter (
            .clk_i     (clk_i[i]),
            .rst_ni    (rst_ni[i]),
            .slv_req_i (rx_remap_req),
            .slv_resp_o(rx_remap_rsp),
            .mst_req_o (axi_mst_req_o[i]),
            .mst_resp_i(axi_mst_rsp_i[i])
        );

    end

endmodule
