// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

module sl_pipe_bridge #(
    parameter string TX_PIPE = "/tmp/sl_alp2heep",
    parameter string RX_PIPE = "/tmp/sl_heep2alp",
    parameter int FIRST = 1
) (
    input  logic       clk_i,
    input  logic       ddr_clk_o_i,
    input  logic [3:0] ddr_o_i,
    output logic       ddr_clk_i_o,
    output logic [3:0] ddr_i_o
);

    import "DPI-C" function int sl_bridge_init(
        input string tx,
        input string rx,
        input int    first
    );
    import "DPI-C" function int sl_bridge_xchg(input int tx);

    // The parameters are the defaults (X-ALP <-> X-HEEP). The plusargs override
    // them at run time, so one build can run as either side of the link, e.g.
    // two X-ALP
    string tx_pipe = TX_PIPE;
    string rx_pipe = RX_PIPE;
    int    first = FIRST;

    initial begin
        void'($value$plusargs("SL_TX_PIPE=%s", tx_pipe));
        void'($value$plusargs("SL_RX_PIPE=%s", rx_pipe));
        void'($value$plusargs("SL_FIRST=%d", first));
        $display("[sl_bridge] tx=%s rx=%s first=%0d", tx_pipe, rx_pipe, first);
        if (sl_bridge_init(tx_pipe, rx_pipe, first) != 0) $fatal(1, "sl_bridge: open failed");
    end

    always @(posedge clk_i) begin
        automatic int r = sl_bridge_xchg({27'b0, ddr_clk_o_i, ddr_o_i});
        if (r < 0) $finish;
        {ddr_clk_i_o, ddr_i_o} <= r[4:0];

    end

endmodule
