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

    output core_v_mcu_pkg::axi_mst_req_t midend_bus_req_o_w,
    input  core_v_mcu_pkg::axi_mst_rsp_t midend_bus_rsp_i_w,

    input  reg_req_t reg_req_i,
    output reg_rsp_t reg_rsp_o
);
    xalp_fifo_pkg::fifo_req_t read_buffer_req_i;
    xalp_fifo_pkg::fifo_rsp_t read_buffer_resp_o;

    xalp_fifo_pkg::fifo_req_t write_buffer_req_i;
    xalp_fifo_pkg::fifo_rsp_t write_buffer_resp_o;

    // Each FIFO request has two producers: they get their own nets and are merged below
    xalp_fifo_pkg::fifo_req_t read_buffer_req_unit;  // from read unit: pop only
    xalp_fifo_pkg::fifo_req_t read_buffer_req_fifo;  // merged request to the read FIFO
    xalp_fifo_pkg::fifo_req_t write_buffer_req_rd;  // from read unit: push, data
    xalp_fifo_pkg::fifo_req_t write_buffer_req_wr;  // from write unit: pop

    xalp_fifo_pkg::fifo_data_req_t write_buffer_req_i_data;  //from write unit to read address 
    xalp_fifo_pkg::fifo_data_rsp_t write_buffer_resp_o_data;  //from write unit to read address fifo

    xalp_fifo_pkg::fifo_data_req_t read_buffer_req_i_data;  // merged request to the read data FIFO
    xalp_fifo_pkg::fifo_data_rsp_t read_buffer_resp_o_data;

    xalp_fifo_pkg::fifo_data_req_t read_data_req_rd;  // from read unit: push, data (data + last)
    xalp_fifo_pkg::fifo_data_req_t read_data_req_wr;  // from write unit: pop

    core_v_mcu_pkg::axi_mst_req_t bus_req_backend_r;
    core_v_mcu_pkg::axi_mst_rsp_t bus_rsp_backend_r;

    logic rd_rsp_valid;
    logic rd_rsp_ready;  // write unit -> read unit
    logic [63:0] memory_rdata_o;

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
        if (reg_req_i.valid && !read_buffer_resp_o.full && reg_req_i.write) begin
            read_buffer_req_i.flush = 1'b0;
            read_buffer_req_i.data.src_addr = {32'b0, 32'h1003FFA0};  // Example source address
            read_buffer_req_i.data.dst_addr = {32'b0, 32'h1003FF80};  //
            // read_buffer_req_i.data.src_addr = {
            //     32'b0, reg_req_i.wdata[31:0]
            // };  // Example field in idma_req_t
            // read_buffer_req_i.data.dst_addr = {
            //     32'b0, reg_req_i.wdata[31:0]
            // };  // Example field in idma_req_t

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

    // Merge the two producers of each FIFO request, field by field
    always_comb begin
        // read FIFO: push/data/flush from the register logic above, pop from the read unit
        read_buffer_req_fifo        = '0;
        read_buffer_req_fifo.push   = read_buffer_req_i.push;
        read_buffer_req_fifo.data   = read_buffer_req_i.data;
        read_buffer_req_fifo.flush  = read_buffer_req_i.flush;
        read_buffer_req_fifo.pop    = read_buffer_req_unit.pop;

        // write FIFO: push/data from the read unit, pop from the write unit
        write_buffer_req_i          = '0;
        write_buffer_req_i.push     = write_buffer_req_rd.push;
        write_buffer_req_i.data     = write_buffer_req_rd.data;
        write_buffer_req_i.pop      = write_buffer_req_wr.pop;
        write_buffer_req_i.flush    = write_buffer_req_wr.flush;

        // read data FIFO: push/data (data + last) from the read unit, pop from the write unit.
        // Any other field of fifo_data_req_t stays 0.
        read_buffer_req_i_data      = '0;
        read_buffer_req_i_data.push = read_data_req_rd.push;
        read_buffer_req_i_data.data = read_data_req_rd.data;
        read_buffer_req_i_data.pop  = read_data_req_wr.pop;
    end


    dma_buffer_unit #(
        .FIFO_DEPTH     (4),
        .fifo_req_t     (xalp_fifo_pkg::fifo_req_t),
        .fifo_rsp_t     (xalp_fifo_pkg::fifo_rsp_t),
        .fifo_data_req_t(xalp_fifo_pkg::fifo_data_req_t),
        .fifo_data_rsp_t(xalp_fifo_pkg::fifo_data_rsp_t)
    ) dma_buffer_unit_i (
        .clk_i                  (clk_i),
        .rst_ni                 (rst_ni),
        .dma_start_i            (1'b1),
        .reg2hw_i               ('0),
        .read_buffer_req_i      (read_buffer_req_fifo),
        .read_addr_buffer_req_i (read_buffer_req_i_data),   //TODO: needs to refractor naming
        .write_buffer_req_i     (write_buffer_req_i),
        .read_buffer_resp_o     (read_buffer_resp_o),
        .read_addr_buffer_resp_o(read_buffer_resp_o_data),
        .write_buffer_resp_o    (write_buffer_resp_o),
        .hw_fifo_resp_i         ('0),
        .hw_fifo_req_o          ('0)
    );


    dma_read_unit_axi #(
        .AxiDataWidth(64),
        .AxiAddrWidth(64),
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
        .read_buffer_req_o (read_buffer_req_unit),  //request a new entry from the read fifo
        .read_buffer_resp_i(read_buffer_resp_o),    //buffer response

        .write_buffer_req_o (write_buffer_req_rd),  //request a new entry from the write fifo
        .write_buffer_resp_i(write_buffer_resp_o),  //buffer response

        .read_data_buffer_req_o(read_data_req_rd),  //push of the beats into the read data fifo
        .read_data_buffer_resp_i(read_buffer_resp_o_data),  //buffer response

        .rd_rsp('0), //to write unit: this is the data read from the memory, to be written to the destination address
        .rd_rsp_valid(rd_rsp_valid),  //valid signal for write unit
        .rd_rsp_ready(rd_rsp_ready),

        .memory_rdata(memory_rdata_o)
    );


    dma_write_unit_axi #(
        .AxiDataWidth(64),
        .AxiAddrWidth(64),
        .AxiIdWidth  (4),
        .axi_req_t   (xalp_fifo_pkg::idma_req_t),
        .axi_rsp_t   (xalp_fifo_pkg::idma_rsp_t),
        .idma_req_t  (xalp_fifo_pkg::idma_req_t),
        .idma_rsp_t  (xalp_fifo_pkg::idma_rsp_t)
    ) dma_write_unit_axi_i (

        .clk_i (clk_i),
        .rst_ni(rst_ni),

        .enable_i(1'b1),  // DMA write unit enabled (otherwise it ignores descriptors and data)

        .write_buffer_req_o (write_buffer_req_wr),  // Request a new entry from the write FIFO
        .write_buffer_resp_i(write_buffer_resp_o),  // Write buffer response

        .read_buffer_resp_i(read_buffer_resp_o),  // Read buffer response

        .read_data_buffer_req_o (read_data_req_wr),        // pop of the read data FIFO
        .read_data_buffer_resp_i(read_buffer_resp_o_data), // Read data buffer response    

        .bus_req_o_w(midend_bus_req_o_w),  // AXI write request
        .bus_rsp_i_w(midend_bus_rsp_i_w),  // AXI write response

        .read_unit_valid(rd_rsp_valid),  // Valid beat from the read unit
        .rd_rsp_ready(rd_rsp_ready),  // Write unit accepts the beat (backpressure
        .memory_rdata(memory_rdata_o),  // Data from the read unit
        .wr_done_o(),  // pulse when the last burst of a 1D request got its B response
        .wr_err_o()  // valid with wr_done_o: a burst got SLV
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
