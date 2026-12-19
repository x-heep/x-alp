// Copyright 2025 EPFL and Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: xalp_fifo_pkg.sv
// Author: Alessio Naclerio
// Date: 17/02/2025
// Description: Package for FIFOs in the DMA subsystem
//TODO this should be moved to the DMA pkg, and only instantiate the fifo_req_t and fifo_rsp_t structs here, but for now we keep it here to avoid circular dependencies
`include "idma_typedef.svh"
package xalp_fifo_pkg;
    localparam int unsigned TFLenWidth = core_v_mcu_pkg::AxiDataWidth;
    typedef logic [TFLenWidth-1:0]  tf_len_t; //this is the max transfer lenght size, in bytes. . For now, the maximum is 2^64. This needs to be changed

    `IDMA_TYPEDEF_OPTIONS_T(options_t, core_v_mcu_pkg::axi_mst_id_t);
    `IDMA_TYPEDEF_REQ_T(idma_req_t, tf_len_t, core_v_mcu_pkg::addr_t, options_t,
                        core_v_mcu_pkg::axi_user_t);
    // `IDMA_TYPEDEF_FULL_REQ_T(idma_req_t, core_v_mcu_pkg::axi_mst_id_t, core_v_mcu_pkg::addr_t,
    //                          tf_len_t);

    `IDMA_TYPEDEF_FULL_RSP_T(idma_rsp_t, core_v_mcu_pkg::addr_t);
    typedef struct packed {
        logic pop;
        logic push;
        logic flush;
        idma_req_t data;
    } fifo_req_t;

    typedef struct packed {
        logic empty;
        logic full;
        logic alm_full;
        idma_req_t data;
    } fifo_rsp_t;

    typedef struct packed {
        logic [core_v_mcu_pkg::AxiDataWidth-1:0] data;
        logic last;
    } burst_rsp;

    typedef struct packed {
        logic pop;
        logic push;
        logic flush;
        burst_rsp data;
    } fifo_data_req_t;

    typedef struct packed {
        logic empty;
        logic full;
        logic alm_full;
        burst_rsp data;
    } fifo_data_rsp_t;
endpackage
