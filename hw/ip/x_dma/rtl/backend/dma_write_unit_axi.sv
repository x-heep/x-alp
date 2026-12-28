//This file proposes a write_unit that leverages
//AXI capabilities to perform write requests.
//
//Consumes:
//  - idma_req_t descriptors from the write FIFO (pushed once per 1D request by the read unit)
//  - the beat stream of the read unit (read_unit_valid / rd_rsp_ready / memory_rdata)
//Produces AXI AW / W / B traffic.
//
//ASSUMPTIONS:
//  1. 64-bit architecture: AxiDataWidth = 64, AxiAddrWidth = 64.
//  2. dst_addr is aligned to the bus width and length is a multiple of the bus width
//     (wstrb is always all ones). Partial first/last beats are NOT handled yet.
//  3. The read unit delivers exactly length/BusBytes beats per descriptor, in descriptor
//     order (fills included, as zero beats).
//  4. One descriptor is pushed per 1D request (not per read burst).

module dma_write_unit_axi
    import x_dma_reg_pkg::*;
    import axi_pkg::*;
    import xalp_fifo_pkg::*;
#(
    parameter int unsigned AxiDataWidth = 64,
    parameter int unsigned AxiAddrWidth = 64,
    parameter int unsigned AxiIdWidth   = 4,
    parameter int unsigned MaxAXIBURST  = 256,    // max beats of an INCR burst (AXI4)
    parameter type         axi_req_t    = logic,
    parameter type         axi_rsp_t    = logic,
    parameter type         idma_req_t   = logic,
    parameter type         idma_rsp_t   = logic,
    parameter int unsigned FIFO_DEPTH   = 16
) (
    input logic clk_i,
    input logic rst_ni,

    input logic enable_i,  // DMA write unit enabled (otherwise it ignores descriptors and data)

    output fifo_req_t write_buffer_req_o,  // Request a new entry from the write FIFO
    input  fifo_rsp_t write_buffer_resp_i, // Write buffer response

    input fifo_rsp_t read_buffer_resp_i,  // Read buffer response

    output fifo_data_req_t read_data_buffer_req_o,  // Request a new entry from the read data FIFO
    input  fifo_data_rsp_t read_data_buffer_resp_i, // Read data buffer response


    output core_v_mcu_pkg::axi_mst_req_t bus_req_o_w,  // AXI write request
    input  core_v_mcu_pkg::axi_mst_rsp_t bus_rsp_i_w,  // AXI write response

    input  logic                    read_unit_valid,  // Valid beat from the read unit
    output logic                    rd_rsp_ready,     // Write unit accepts the beat (backpressure)
    input  logic [AxiDataWidth-1:0] memory_rdata,     // Data from the read unit

    output logic wr_busy_o,  // high when write unit is STALLED (Either BURST is inflight or not)
    output logic wr_busy_burst_o,  // high when write unit is STALLED wqiting for a BURST WHICH IS LONGER THAN READ DATA BUFFER DEPTH
    output logic wr_done_o,  // pulse when the last burst of a 1D request got its B response
    output logic wr_err_o  // valid with wr_done_o: a burst got SLVERR/DECERR
);

    // ------------------------------------------------------------------
    // FSM states (same as before)
    // ------------------------------------------------------------------
    enum logic [1:0] {
        DMA_WRITE_UNIT_IDLE,
        DMA_WRITE_UNIT_ON_ACCEPTED,         // AW phase
        DMA_WRITE_UNIT_WAIT_FOR_COMPLETION  // W beats, then B
    }
        dma_write_unit_state, dma_write_unit_n_state;


    // localparam int unsigned BusBytes = AxiDataWidth / 8;
    // localparam int unsigned SizeW = $clog2(BusBytes);

    // // Length arithmetic is as wide as the address (64 bit), never a hard-coded 32
    // typedef logic [AxiAddrWidth-1:0] len_t;

    // Internal signals
    idma_req_t write_buffer_output;  // descriptor at the head of the write FIFO (FWFT)
    burst_rsp  read_data_buffer_output;  // data beat at the head of the read data FIFO (FWFT)

    logic      write_buffer_empty;
    logic      write_buffer_full;
    logic      write_buffer_alm_full;

    logic      read_buffer_empty;
    logic      read_buffer_full;
    logic      read_buffer_alm_full;

    logic      read_data_buffer_empty;
    logic      read_data_buffer_full;
    logic      read_data_buffer_alm_full;

    logic      isUnitStall;  // the write unit is stalled (cannot accept a new descriptor)

    logic      inflight;  // a transaction is inflight (AW accepted, waiting for W/B)

    assign read_data_buffer_output = read_data_buffer_resp_i.data;  //<-- this is the head of the 

    assign inflight = (dma_write_unit_state == DMA_WRITE_UNIT_WAIT_FOR_COMPLETION && !bus_rsp_i_w.b_valid);

    assign wr_done_o = (dma_write_unit_state == DMA_WRITE_UNIT_WAIT_FOR_COMPLETION && bus_rsp_i_w.b_valid);


    assign write_buffer_empty = write_buffer_resp_i.empty;
    assign write_buffer_full = write_buffer_resp_i.full;
    assign write_buffer_alm_full = write_buffer_resp_i.alm_full;
    assign write_buffer_output = write_buffer_resp_i.data;  //current fifo head

    assign read_buffer_empty = read_buffer_resp_i.empty;
    assign read_buffer_full = read_buffer_resp_i.full;
    assign read_buffer_alm_full = read_buffer_resp_i.alm_full;

    assign read_data_buffer_empty = read_data_buffer_resp_i.empty;
    assign read_data_buffer_full = read_data_buffer_resp_i.full;
    assign read_data_buffer_alm_full = read_data_buffer_resp_i.alm_full;

    assign isUnitStall = write_buffer_empty || read_data_buffer_empty;
    //main idea: write unit is stalled if the write buffer is full or if the read data buffer is empty (no data to write)

    assign wr_busy_o = inflight;

    assign wr_busy_burst_o = inflight && write_buffer_output.opt.dst.burst == 2'b01 && write_buffer_output.length >= {32'b0,FIFO_DEPTH};
    //this is a burst, potentially 
    //longer than the read data buffer, so we need to stall until the B response is received

    //fifo: either we have a valid beat, or all 0s: in case of valid beat, check whenever that one is r.last or no


    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            dma_write_unit_state <= DMA_WRITE_UNIT_IDLE;
        end else begin
            dma_write_unit_state <= dma_write_unit_n_state;
        end
    end
    ;

    always_comb begin
        dma_write_unit_n_state = dma_write_unit_state;
        if (!enable_i) begin
            dma_write_unit_n_state = DMA_WRITE_UNIT_IDLE;
        end
        ;
        case (dma_write_unit_state)
            DMA_WRITE_UNIT_IDLE: begin
                if (!isUnitStall) begin
                    dma_write_unit_n_state = DMA_WRITE_UNIT_ON_ACCEPTED;
                end
            end
            DMA_WRITE_UNIT_ON_ACCEPTED: begin
                //start handshake
                if (bus_rsp_i_w.aw_ready) begin
                    dma_write_unit_n_state = DMA_WRITE_UNIT_WAIT_FOR_COMPLETION;
                end
            end
            DMA_WRITE_UNIT_WAIT_FOR_COMPLETION: begin
                //TODO this needs to be cleaned
                //stay here until the last beat is sent and the B response is received
                //if the fsm reached here, the write buffer is !empty. The data buffer may be.
                if (read_data_buffer_empty && inflight) begin
                    //case where i have a request inflight, need ackoledge
                    dma_write_unit_n_state = DMA_WRITE_UNIT_WAIT_FOR_COMPLETION;  //stay here u
                    //until data has been pushed from the read unit
                end else if (!inflight) begin
                    if (read_data_buffer_empty) begin
                        //case where the read data buffer is empty and the transaction is done: assert last, and check that the write is accepted and the B response is received
                        dma_write_unit_n_state = DMA_WRITE_UNIT_IDLE;
                    end else begin
                        //Stay here until we popped data from the read data queue
                        dma_write_unit_n_state = DMA_WRITE_UNIT_ON_ACCEPTED;
                    end
                    //transaction is done: assert last, and check that the write is accepted and the B response is received
                end else begin
                    //Stay here until we popped data from the read data queue
                    dma_write_unit_n_state = DMA_WRITE_UNIT_WAIT_FOR_COMPLETION;
                end
            end
            default: begin
                dma_write_unit_n_state = DMA_WRITE_UNIT_IDLE;
            end
        endcase
    end
    ;

    //procedure to consume data buffer
    always_comb begin
        read_data_buffer_req_o = '0;
        if (dma_write_unit_state == DMA_WRITE_UNIT_WAIT_FOR_COMPLETION) begin
            if (!read_data_buffer_empty && bus_req_o_w.w_valid && bus_rsp_i_w.w_ready) begin
                read_data_buffer_req_o.pop = 1'b1;  //pop only when data  
            end
        end
    end
    ;

    //procedure to consume write buffer
    always_comb begin
        write_buffer_req_o = '0;
        if(!write_buffer_empty && read_data_buffer_output.last) begin //TODO Write request was popped when when in DMA_WRITE_ON_ACCEPTED. Should it go back?
            write_buffer_req_o.pop = 1'b1;  //pop the write buffer when the last beat is sent
        end
    end
    ;

    //AXI HANDSHAKE logic

    always_comb begin
        bus_req_o_w = '0;
        if (dma_write_unit_state == DMA_WRITE_UNIT_ON_ACCEPTED) begin
            bus_req_o_w.aw.id = write_buffer_output.opt.axi_id;  // AXI ID from idma_req_t
            bus_req_o_w.aw.addr = write_buffer_output.dst_addr;  // Destination address from idma_req_t
            bus_req_o_w.aw.len = write_buffer_output.length[7:0];  // Burst length from idma_req_t. How many beats to TRANSFER?
            bus_req_o_w.aw.size = 3'b011;  // HOW MANY BYTES PER BURST? //TODO Not hard-wire this
            bus_req_o_w.aw.burst = write_buffer_output.opt.dst.burst;  // Burst type from idma_req_t
            bus_req_o_w.aw.lock = write_buffer_output.opt.dst.lock;  // Lock type from idma_req_t
            bus_req_o_w.aw.cache = write_buffer_output.opt.dst.cache;  // Cacheable and bufferable
            bus_req_o_w.aw.prot = write_buffer_output.opt.dst.prot; // Normal, non-secure, data access
            bus_req_o_w.aw.qos = write_buffer_output.opt.dst.qos;  // No QoS
            bus_req_o_w.aw.region = write_buffer_output.opt.dst.region;  // No region
            bus_req_o_w.aw.user = write_buffer_output.user;  // No user-defined signal

            bus_req_o_w.aw_valid = 1'b1;  //assert valid when in the ON_ACCEPTED state
        end
        ;
        if (dma_write_unit_state == DMA_WRITE_UNIT_WAIT_FOR_COMPLETION) begin
            if (!read_data_buffer_empty) begin
                bus_req_o_w.w_valid = 1'b1;
                bus_req_o_w.w.strb = '1;  //all bytes are valid
                bus_req_o_w.w.data = read_data_buffer_output.data;  //data from the read data buffer
                bus_req_o_w.w.last = read_data_buffer_output.last;  //assert last when
            end else begin
                bus_req_o_w.w_valid = 1'b0;  //assert valid when in the WAIT_FOR_COMPLETION state and the read data buffer is not empty
                bus_req_o_w.w.strb = '0;  //all bytes are valid
                bus_req_o_w.w.data = '0;  //data from the read data buffer
                bus_req_o_w.w.last = 1'b0;  //assert last when
            end

            //FIXME case where we need to interrupt the transactions: pull w_valid or b_ready low
            bus_req_o_w.b_ready = 1'b1;  //always ready to accept Burst responses
            //need to take into account end of transaction: if w_ready goes down (or b_valid foes down(fifo full)) need
            //a way to resume transactions-

        end
        ;

    end
    ;

endmodule
