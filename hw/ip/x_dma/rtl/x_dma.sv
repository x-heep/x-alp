
//import xalp_fifo_pkg::*;
//TODO this needs to be checked: is the .core already including this?
module x_dma #(
    parameter type reg_req_t = logic,
    parameter type reg_rsp_t = logic
) (
    input logic clk_i,
    input logic rst_ni,

    output core_v_mcu_pkg::axi_mst_req_t midend_bus_req_o_r,
    input  core_v_mcu_pkg::axi_mst_rsp_t midend_bus_rsp_i_r,

    input  reg_req_t reg_req_i,
    output reg_rsp_t reg_rsp_o
);
    xalp_fifo_pkg::fifo_req_t     read_buffer_req_i;
    xalp_fifo_pkg::fifo_rsp_t     read_buffer_resp_o;

    core_v_mcu_pkg::axi_mst_req_t bus_req_backend_r;
    core_v_mcu_pkg::axi_mst_rsp_t bus_rsp_backend_r;

    assign midend_bus_req_o_r = bus_req_backend_r;
    assign bus_rsp_backend_r  = midend_bus_rsp_i_r;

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
            read_buffer_req_i.flush = 1'b0;
            read_buffer_req_i.data.src_addr = {
                32'b0, reg_req_i.wdata[31:0]
            };  // Example field in idma_req_t
            read_buffer_req_i.data.dst_addr = {
                32'b0, reg_req_i.wdata[31:0]
            };  // Example field in idma_req_t

                // Assign transfer length
            read_buffer_req_i.data.length = 64'd0000003;  // Example: 64-bit transfer length

            // Assign AXI options
            read_buffer_req_i.data.opt.src.burst = 2'b01;  // Burst type (e.g., INCR)
            read_buffer_req_i.data.opt.src.lock = 1'b0;  // Lock type
            read_buffer_req_i.data.opt.src.cache = 4'b0011;  // Cacheable and bufferable
            read_buffer_req_i.data.opt.src.prot = 3'b000;  // Normal, non-secure, data access
            read_buffer_req_i.data.opt.src.qos = 4'b0000;  // No QoS
            read_buffer_req_i.data.opt.src.region = 4'b0000;  // No region

            // Assign AXI ID
            read_buffer_req_i.data.opt.axi_id = 4'b0001;  // AXI transaction ID

            //read_buffer_req_i.data.opt.src.size = 3'b011;
            // read_buffer_req_i.data.length = {
            //     32'b1, reg_req_i.wdata[31:0]
            // };  // Example field in idma_req_t

            read_buffer_req_i.push = 1'b1;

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


    dma_read_unit_axi #(
        .AxiDataWidth(64),
        .AxiAddrWidth(32),
        .AxiIdWidth  (4),
        .axi_req_t   (xalp_fifo_pkg::idma_req_t),
        .axi_rsp_t   (xalp_fifo_pkg::idma_rsp_t),
        .idma_req_t  (xalp_fifo_pkg::idma_req_t),
        .idma_rsp_t  (xalp_fifo_pkg::idma_rsp_t)
    ) dma_read_unit_axi_i (
        .clk_i (clk_i),
        .rst_ni(rst_ni),

        // AXI bus interface (Master Read)
        .bus_req_o_r(bus_req_backend_r),  //this is a master read!
        .bus_rsp_i_r(bus_rsp_backend_r),

        //to mid-end: using IDMA data structs
        .read_buffer_req_o (read_buffer_req_i),  //request a new entry from the read fifo
        .read_buffer_resp_i(read_buffer_resp_o), //buffer response

        .rd_rsp('0), //to write unit: this is the data read from the memory, to be written to the destination address
        .rd_rsp_valid('0),  //valid signal for write unit
        .rd_rsp_ready('0),

        .memory_rdata('0)
    );

    //     module dma_read_unit_axi
    //     import x_dma_reg_pkg::*;
    //     import axi_pkg::*;
    //     import xalp_fifo_pkg::*;
    // #(
    //     parameter int unsigned AxiDataWidth = 64,
    //     parameter int unsigned AxiAddrWidth = 32,
    //     parameter int unsigned AxiIdWidth   = 4,
    //     parameter type         axi_req_t    = logic,
    //     parameter type         axi_rsp_t    = logic,
    //     parameter type         idma_req_t   = logic,
    //     parameter type         idma_rsp_t   = logic
    // ) (
    //     input logic clk_i,
    //     input logic rst_ni,

    //     //------------------------------------------------------------------------
    //     // AXI bus interface (Master Read)
    //     //------------------------------------------------------------------------
    //     // AXI bus Request Master Read
    //     output core_v_mcu_pkg::axi_mst_req_t bus_req_o_r,  //this is a master read!
    //     // AXI bus response Master Read
    //     input  core_v_mcu_pkg::axi_mst_rsp_t bus_rsp_i_r,

    //     //to mid-end: using IDMA data structs
    //     // ------------------------------------------------------------------------
    //     // Read Unit: receives 1D read request (idma_req_t), returns 1D read response (idma_rsp_t)
    //     // ------------------------------------------------------------------------
    //     // input idma_req_t              rd_req;
    //     // input logic                   rd_req_valid;
    //     // input logic                   rd_req_ready;

    //     output fifo_req_t read_buffer_req_o,  //request a new entry from the read fifo

    //     input fifo_resp_t read_buffer_resp_i,  //buffer response

    //     output idma_rsp_t              rd_rsp, //to write unit: this is the data read from the memory, to be written to the destination address
    //     output logic rd_rsp_valid,  //valid signal for write unit
    //     output logic rd_rsp_ready,

    //     output logic [63:0] memory_rdata

    // );

endmodule
;
