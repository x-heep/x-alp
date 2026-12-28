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

    x_dma_reg_pkg::x_dma_reg2hw_t reg2hw;  //software to hardware register interface
    x_dma_reg_pkg::x_dma_hw2reg_t hw2reg;  //hardware to software register interface

    logic rd_rsp_valid;
    logic rd_rsp_ready;  // write unit -> read unit
    logic [63:0] memory_rdata_o;

    logic wr_busy_o;  // high when write unit is STALLED (Either BURST is inflight or not)
    logic wr_busy_burst_o;  // high when write unit is STALLED and the burst is inflight (write unit is waiting for B response)

    logic wr_done_o;
    logic channel_0_start;

    assign midend_bus_req_o_r = bus_req_backend_r;
    assign bus_rsp_backend_r  = midend_bus_rsp_i_r;

    logic [31:0] src_addr;  // Source address
    logic [31:0] dst_addr;  // Destination address
    logic [31:0] transfer_length;  // Transfer length in bytes
    logic [ 1:0] src_burst;  // Burst type
    logic        src_lock;  // Lock type
    logic [ 3:0] src_cache;  // Cacheable and bufferable attributes
    logic [ 2:0] src_prot;  // Protection type
    logic [ 3:0] src_qos;  // Quality of Service
    logic [ 3:0] src_region;  // Region
    logic [ 3:0] axi_id;  // AXI transaction ID
    logic [ 2:0] axi_size;  // AXI beat size
    logic [ 1:0] axi_domain;  // AXI shareability domain
    logic [ 4:0] axi_user;  // AXI user-defined sideband signals

    // Connect AXI options to hardware-facing signals using .q
    assign src_burst = reg2hw.src_axi_opt.burst.q;  // 2 bits: AXI burst type
    assign src_lock = reg2hw.src_axi_opt.lock.q;  // 1 bit: AXI exclusive access lock
    assign src_cache = reg2hw.src_axi_opt.cache.q;  // 4 bits: AXI cacheable/bufferable attributes
    assign src_prot = reg2hw.src_axi_opt.prot.q;  // 3 bits: AXI access permissions
    assign src_qos = reg2hw.src_axi_opt.qos.q;  // 4 bits: AXI quality of service
    assign src_region = reg2hw.src_axi_opt.region.q;  // 4 bits: AXI address region identifier
    assign axi_id = reg2hw.src_axi_opt.axi_id.q;  // 4 bits: AXI transaction ID
    assign axi_size = reg2hw.src_axi_opt.size.q;  // 3 bits: AXI beat size
    assign axi_domain = reg2hw.src_axi_opt.domain.q;  // 2 bits: AXI shareability domain
    assign axi_user = reg2hw.src_axi_opt.user.q;  // 5 bits: AXI user-defined sideband signals

    assign src_addr = reg2hw.src_ptr.q;  // Source address from software register interface
    assign dst_addr = reg2hw.dst_ptr.q;  // Destination address from software register interface
    assign transfer_length = {
        16'b0, reg2hw.size_d1.q
    };  // Transfer length from software register interface
    assign hw2reg.status.transfer_done.d = wr_done_o;  //write unit -> software register interface
    assign channel_0_start = reg2hw.dma_channel_control.chan_0_cntrl.q; //software register interface -> hardware


    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            //reg_rsp_o <= '0;
        end else begin
        end
    end

    //Simulate the push/pop of idma_requests from the backend
    always_comb begin
        //SV reads signal and function called here and adds them automatically to sensitivity list
        if (!read_buffer_resp_o.full && channel_0_start) begin
            read_buffer_req_i.flush = 1'b0;
            read_buffer_req_i.data.src_addr = {32'b0, src_addr};  // Example source address
            read_buffer_req_i.data.dst_addr = {32'b0, dst_addr};  //
            // Assign transfer length
            read_buffer_req_i.data.length = {
                32'b0, transfer_length
            };  // Example: 64-bit transfer length
            // Assign AXI options
            read_buffer_req_i.data.opt.src.burst = src_burst;  // Burst type (e.g., INCR)
            read_buffer_req_i.data.opt.src.lock = src_lock;  // Lock type
            read_buffer_req_i.data.opt.src.cache = src_cache;  // Cacheable and bufferable
            read_buffer_req_i.data.opt.src.prot = src_prot;  // Normal, non-secure, data access
            read_buffer_req_i.data.opt.src.qos = src_qos;  // No QoS
            read_buffer_req_i.data.opt.src.region = src_region;  // No region

            // Assign AXI ID
            read_buffer_req_i.data.opt.axi_id = axi_id;  // AXI transaction ID

            read_buffer_req_i.data.opt.dst.burst = src_burst;  // Burst type (e.g., INCR)
            read_buffer_req_i.data.opt.dst.lock = src_lock;  // Lock type
            read_buffer_req_i.data.opt.dst.cache = src_cache;  // Cacheable and buffer
            read_buffer_req_i.data.opt.dst.prot = src_prot;  // Normal, non-secure, data access
            read_buffer_req_i.data.opt.dst.qos = src_qos;  // No Qo
            read_buffer_req_i.data.opt.dst.region = src_region;  // No region

            read_buffer_req_i.push = 1'b1;

            hw2reg.dma_channel_control.chan_0_cntrl.de = 1'b1;  // Enable write to the channel control signal
            hw2reg.dma_channel_control.chan_0_cntrl.d = 1'b0;  // Reset the channel control signal after pushing the request

        end else begin
            read_buffer_req_i.push = 1'b0;
            read_buffer_req_i.flush = 1'b0;
            read_buffer_req_i.data = '0;

            hw2reg.dma_channel_control.chan_0_cntrl.de = 1'b0;  // Enable write to the channel control signal
            hw2reg.dma_channel_control.chan_0_cntrl.d = 1'b0;  // Reset the channel control signal after pushing the request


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
        .FIFO_DEPTH     (16), //FIXME: check whenever 4 -> 16 fifo depth increase can optimize burst handling
        .fifo_req_t(xalp_fifo_pkg::fifo_req_t),
        .fifo_rsp_t(xalp_fifo_pkg::fifo_rsp_t),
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

        .wr_busy_i(wr_busy_o),  //write unit tending to a request
        .wr_busy_burst_i(wr_busy_burst_o),  //FIXME ATTENTION! THIS IS AN IMPORTANT CASE, deadlock happens here when read unit receives subsequent data that fills up
        //the read data fifo. No solution has been implemented so far        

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

        .wr_busy_o(wr_busy_o),  // high when write unit is STALLED (Either BURST is inflight or not)
        .wr_busy_burst_o(wr_busy_burst_o),  // high when write

        .read_unit_valid(rd_rsp_valid),  // Valid beat from the read unit
        .rd_rsp_ready(rd_rsp_ready),  // Write unit accepts the beat (backpressure
        .memory_rdata(memory_rdata_o),  // Data from the read unit
        .wr_done_o(wr_done_o),  // pulse when the last burst of a 1D request got its B response
        .wr_err_o()  // valid with wr_done_o: a burst got SLV
    );

    x_dma_reg_top #(
        .reg_req_t(reg_req_t),
        .reg_rsp_t(reg_rsp_t)
    ) x_dma_reg_top_i (
        .clk_i    (clk_i),
        .rst_ni   (rst_ni),
        .reg_req_i(reg_req_i),
        .reg_rsp_o(reg_rsp_o),
        .reg2hw   (reg2hw),
        .hw2reg   (hw2reg),
        .devmode_i(1'b1)
    );

endmodule
;
