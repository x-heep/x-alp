// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

module sl_pipe_bridge #(
    parameter string TX_PIPE = "/tmp/sl_alp2heep",
    parameter string RX_PIPE = "/tmp/sl_heep2alp",
    parameter int FIRST = 1
) (
    input logic clk_i,
    input logic ddr_clk_o_i,
    input logic [3:0] ddr_o_i,
    output logic ddr_clk_i_o,
    output logic [3:0] ddr_i_o
);

import "DPI-C" function int sl_bridge_init(input string tx, input string rx, input int first);
import "DPI-C" function int sl_bridge_xchg(input int tx);

initial if (sl_bridge_init(TX_PIPE, RX_PIPE, FIRST) != 0) $fatal(1, "sl_bridge: open failed");

always @(posedge clk_i) begin
    automatic int r = sl_bridge_xchg({27'b0, ddr_clk_o_i, ddr_o_i});
    if (r < 0) $finish;
    {ddr_clk_i_o, ddr_i_o} <= r[4:0];

end

endmodule
