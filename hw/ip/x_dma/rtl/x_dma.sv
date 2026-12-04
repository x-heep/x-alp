
//import xalp_fifo_pkg::*;
//TODO this needs to be checked: is the .core already including this?
module x_dma #(
    parameter type reg_req_t = logic,
    parameter type reg_rsp_t = logic
) (
    input logic clk_i,
    input logic rst_ni,

    input  reg_req_t reg_req_i,
    output reg_rsp_t reg_rsp_o
);

    xalp_fifo_pkg::fifo_req_t read_buffer_req_i;
    xalp_fifo_pkg::fifo_rsp_t read_buffer_resp_o;

    // x_dma_reg2hw_t reg2hw; //software to hardware register interface
    // x_dma_hw2reg_t hw2reg; //hardware to software register interface
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            //reg_rsp_o <= '0;
        end else begin
        end
    end
    assign reg_rsp_o.ready = '1;  //ready signal for software to hardware register interface
    //assign reg_rsp_o.valid = '1;  //valid signal for software to hardware register interface
    //assign reg_rsp_o.addr = reg_req_i.addr; //addr signal for software to hardware register interface
    assign reg_rsp_o.rdata = reg_req_i.wdata; //data signal for software to hardware register interface

    //Simulate the push/pop of idma_requests from the backend
    always_comb begin
        //SV reads signal and function called here and adds them automatically to sensitivity list
        if (reg_req_i.valid && !read_buffer_resp_o.full) begin
            read_buffer_req_i.push = 1'b1;
            read_buffer_req_i.flush = 1'b0;
            read_buffer_req_i.data.src_addr = {
                32'b1, reg_req_i.wdata[31:0]
            };  // Example field in idma_req_t
            read_buffer_req_i.data.dst_addr = {
                32'b1, reg_req_i.wdata[31:0]
            };  // Example field in idma_req_t
            read_buffer_req_i.data.length = {
                32'b1, reg_req_i.wdata[31:0]
            };  // Example field in idma_req_t
        end else begin
            read_buffer_req_i.push  = 1'b0;
            read_buffer_req_i.flush = 1'b0;
            read_buffer_req_i.data  = '0;
        end
    end
    ;


    dma_buffer_unit #(
        .FIFO_DEPTH (4),
        .fifo_req_t (xalp_fifo_pkg::fifo_req_t),
        .fifo_resp_t(xalp_fifo_pkg::fifo_rsp_t)
    ) dma_buffer_unit_i (
        .clk_i                  (clk_i),
        .rst_ni                 (rst_ni),
        .dma_start_i            (1'b1),
        .reg2hw_i               ('0),
        .read_buffer_req_i      (read_buffer_req_i),
        .read_addr_buffer_req_i ('0),
        .write_buffer_req_i     ('0),
        .read_buffer_resp_o     (read_buffer_resp_o),
        .read_addr_buffer_resp_o('0),
        .write_buffer_resp_o    ('0),
        .hw_fifo_resp_i         ('0),
        .hw_fifo_req_o          ('0)
    );

endmodule
;
