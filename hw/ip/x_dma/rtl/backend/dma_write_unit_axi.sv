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
    parameter type         idma_rsp_t   = logic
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

    output logic wr_done_o,  // pulse when the last burst of a 1D request got its B response
    output logic wr_err_o    // valid with wr_done_o: a burst got SLVERR/DECERR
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

    //fifo: either we have a valid beat, or all 0s: in case of valid beat, check whenever that one is r.last or no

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


                // if(!read_data_buffer_output.last && bus_rsp_i_w.b_valid) begin //this also handles the case where
                //     //the data_buffer is full: stay here until the writes free up data
                //     if (bus_rsp_i_w.w_ready) begin
                //         dma_write_unit_n_state = DMA_WRITE_UNIT_WAIT_FOR_COMPLETION;
                //     end
                // end else begin
                //     //transaction is done. last is asserted, and next state is either
                //     //idle if no transaction are pending or accepted if 
                //     if (!isUnitStall) begin
                //         dma_write_unit_n_state = DMA_WRITE_UNIT_ON_ACCEPTED;
                //     end else begin
                //         dma_write_unit_n_state = DMA_WRITE_UNIT_IDLE;
                //     end
                //     ;
                // end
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
            // bus_req_o_r.ar.id = read_buffer_output.opt.axi_id;  // AXI ID from idma_req_t
            // bus_req_o_r.ar.addr = read_buffer_output.src_addr;  // Source address from idma_req_t

            // bus_req_o_r.ar.len = read_buffer_output.length[7:0];  // Burst length from idma_req_t. How many beats to TRANSFER?
            // bus_req_o_r.ar.size = 3'b011;  // HOW MANY BYTES PER BURST? //TODO Not hard-wire this

            // bus_req_o_r.ar.burst = read_buffer_output.opt.src.burst;  // Burst type from idma_req_t
            // bus_req_o_r.ar.lock = read_buffer_output.opt.src.lock;  // Lock type from idma_req_t
            // bus_req_o_r.ar.cache = read_buffer_output.opt.src.cache;  // Cacheable and bufferable
            // bus_req_o_r.ar.prot = read_buffer_output.opt.src.prot; // Normal, non-secure, data access
            // bus_req_o_r.ar.qos = read_buffer_output.opt.src.qos;  // No QoS
            // bus_req_o_r.ar.region = read_buffer_output.opt.src.region;  // No region
            // bus_req_o_r.ar.user = read_buffer_output.user;  // No user-defined signal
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


    // // NOTE: isUnitStall removed. A full write FIFO is a reason to POP, not to stall:
    // // stalling here would block the pop and the read unit (which stops on a full FIFO)
    // // would never be released.

    // // ------------------------------------------------------------------
    // // Burst splitter: one 1D request -> legal INCR bursts (4KB, max beats)
    // // ------------------------------------------------------------------
    // function automatic len_t min3(input len_t a, input len_t b, input len_t c);
    //     min3 = a;
    //     if (b < min3) min3 = b;
    //     if (c < min3) min3 = c;
    // endfunction

    // logic                    busy_q;  // request partly sent: use saved address/remainder
    // logic [AxiAddrWidth-1:0] cur_addr_q;
    // len_t                    rem_q;

    // logic [AxiAddrWidth-1:0] burst_addr;
    // len_t rem, burst_bytes, to_4k, to_max;
    // logic [8:0] burst_beats;  // 1..256
    // logic last_burst, zero_len;

    // assign burst_addr  = busy_q ? cur_addr_q : write_buffer_output.dst_addr;
    // assign rem         = busy_q ? rem_q : len_t'(write_buffer_output.length);
    // assign to_4k       = len_t'(4096) - len_t'(burst_addr[11:0]);
    // assign to_max      = len_t'(MaxAXIBURST * BusBytes);
    // assign burst_bytes = min3(rem, to_4k, to_max);
    // assign burst_beats = 9'(burst_bytes >> SizeW);
    // assign last_burst  = (burst_bytes == rem);
    // assign zero_len    = (rem == '0);


    // // Per-burst bookkeeping
    // logic [8:0] beats_left_q;
    // logic       w_done_q;  // all W beats of the burst sent, waiting for B
    // logic       last_burst_q;  // current burst is the last of its request
    // logic       req_err_q;  // an earlier burst of this request got an error

    // logic aw_hs, w_hs, b_hs, b_err;

    // assign aw_hs = (dma_write_unit_state == DMA_WRITE_UNIT_ON_ACCEPTED)
    //                && bus_req_o_w.aw_valid && bus_rsp_i_w.aw_ready;
    // assign w_hs = bus_req_o_w.w_valid && bus_rsp_i_w.w_ready;
    // assign b_hs  = (dma_write_unit_state == DMA_WRITE_UNIT_WAIT_FOR_COMPLETION)
    //                && w_done_q && bus_rsp_i_w.b_valid && bus_req_o_w.b_ready;
    // assign b_err = bus_rsp_i_w.b.resp[1];  // SLVERR (2) or DECERR (3)

    // // FSM state update
    // always_ff @(posedge clk_i or negedge rst_ni) begin
    //     if (!rst_ni) begin
    //         dma_write_unit_state <= DMA_WRITE_UNIT_IDLE;
    //     end else begin
    //         dma_write_unit_state <= dma_write_unit_n_state;
    //     end
    // end

    // // Burst bookkeeping update
    // always_ff @(posedge clk_i or negedge rst_ni) begin
    //     if (!rst_ni) begin
    //         busy_q       <= 1'b0;
    //         cur_addr_q   <= '0;
    //         rem_q        <= '0;
    //         beats_left_q <= '0;
    //         w_done_q     <= 1'b0;
    //         last_burst_q <= 1'b0;
    //         req_err_q    <= 1'b0;
    //     end else begin
    //         if (aw_hs) begin  // burst address accepted: save the rest
    //             busy_q       <= ~last_burst;
    //             cur_addr_q   <= burst_addr + AxiAddrWidth'(burst_bytes);
    //             rem_q        <= rem - burst_bytes;
    //             beats_left_q <= burst_beats;
    //             w_done_q     <= 1'b0;
    //             last_burst_q <= last_burst;
    //         end
    //         if (w_hs) begin  // one beat transferred
    //             beats_left_q <= beats_left_q - 9'd1;
    //             if (bus_req_o_w.w.last) w_done_q <= 1'b1;
    //         end
    //         if (b_hs) begin  // burst response
    //             req_err_q <= last_burst_q ? 1'b0 : (req_err_q | b_err);
    //         end
    //     end
    // end

    // // FSM next state and output logic
    // always_comb begin
    //     dma_write_unit_n_state = dma_write_unit_state;

    //     // Default AXI write request signals
    //     bus_req_o_w = '0;  // clears every field not listed below
    //     bus_req_o_w.aw_valid = 1'b0;
    //     bus_req_o_w.aw.id = '0;
    //     bus_req_o_w.aw.addr = '0;
    //     bus_req_o_w.aw.len = '0;
    //     bus_req_o_w.aw.size = 3'(SizeW);  // bytes per beat (3'b011 for a 64-bit bus)
    //     bus_req_o_w.aw.burst = 2'b01;  // INCR burst (splitter assumes INCR)
    //     bus_req_o_w.aw.lock = 1'b0;
    //     bus_req_o_w.aw.cache = 4'b0011;
    //     bus_req_o_w.aw.prot = 3'b000;
    //     bus_req_o_w.aw.qos = 4'b0000;
    //     bus_req_o_w.aw.region = 4'b0000;
    //     bus_req_o_w.aw.user = '0;

    //     bus_req_o_w.w_valid = 1'b0;
    //     bus_req_o_w.w.data = '0;
    //     bus_req_o_w.w.strb = {AxiDataWidth / 8{1'b1}};  // All bytes valid
    //     bus_req_o_w.w.last = 1'b0;

    //     bus_req_o_w.b_ready = 1'b1;  // Always ready to accept write responses

    //     // Default write buffer and read-stream signals
    //     write_buffer_req_o = '0;  // pop/push/flush all 0 (push/data are driven by the read unit)
    //     rd_rsp_ready = 1'b0;
    //     wr_done_o = 1'b0;
    //     wr_err_o = 1'b0;

    //     case (dma_write_unit_state)
    //         // Idle state: wait for a descriptor AND the first beat of data
    //         DMA_WRITE_UNIT_IDLE: begin
    //             if (!write_buffer_empty) begin
    //                 if (zero_len) begin
    //                     write_buffer_req_o.pop = 1'b1;  // empty descriptor: drop it
    //                     wr_done_o              = 1'b1;
    //                 end else if (read_unit_valid) begin
    //                     dma_write_unit_n_state = DMA_WRITE_UNIT_ON_ACCEPTED;
    //                 end
    //             end
    //         end

    //         // Write address phase: Issue the AXI write address of the current burst
    //         DMA_WRITE_UNIT_ON_ACCEPTED: begin
    //             if (!write_buffer_empty) begin
    //                 bus_req_o_w.aw_valid = 1'b1;
    //                 bus_req_o_w.aw.addr  = burst_addr;  // Destination address (burst)
    //                 bus_req_o_w.aw.len   = 8'(burst_beats - 9'd1);  // beats - 1

    //                 if (bus_rsp_i_w.aw_ready) begin
    //                     if (last_burst) begin
    //                         write_buffer_req_o.pop = 1'b1;  // whole request addressed: release descriptor
    //                     end
    //                     dma_write_unit_n_state = DMA_WRITE_UNIT_WAIT_FOR_COMPLETION;
    //                 end
    //             end
    //         end

    //         // Write data phase + response: stream the beats, then wait for B
    //         DMA_WRITE_UNIT_WAIT_FOR_COMPLETION: begin
    //             if (!w_done_q) begin
    //                 bus_req_o_w.w_valid = read_unit_valid;  // valid follows the read stream only
    //                 bus_req_o_w.w.data = memory_rdata;  // Data from the read unit
    //                 bus_req_o_w.w.last = (beats_left_q == 9'd1);  // last beat of this burst
    //                 rd_rsp_ready = bus_rsp_i_w.w_ready;  // the beat moves only if W accepts it
    //             end else if (bus_rsp_i_w.b_valid) begin
    //                 wr_done_o              = last_burst_q;
    //                 wr_err_o               = last_burst_q & (req_err_q | b_err);
    //                 dma_write_unit_n_state = DMA_WRITE_UNIT_IDLE;  // next burst or next request
    //             end
    //         end

    //         default: begin
    //             dma_write_unit_n_state = DMA_WRITE_UNIT_IDLE;
    //         end
    //     endcase
    // end

    // //     // ------------------------------------------------------------------
    // //     // Simulation-only checks (excluded from synthesis)
    // //     // ------------------------------------------------------------------
    // // `ifndef SYNTHESIS
    // //     // Width checks: the bus struct and the descriptor must match the 64-bit parameters
    // //     initial begin
    // //         if ($bits(bus_req_o_w.aw.addr) != AxiAddrWidth)
    // //             $error(
    // //                 "AxiAddrWidth (%0d) != AXI aw.addr width (%0d)",
    // //                 AxiAddrWidth,
    // //                 $bits(
    // //                     bus_req_o_w.aw.addr
    // //                 )
    // //             );
    // //         if ($bits(write_buffer_output.length) > AxiAddrWidth)
    // //             $error("descriptor length is wider than AxiAddrWidth");
    // //     end

    // //     // AW and W payload stable until accepted
    // //     assert property (@(posedge clk_i) disable iff (!rst_ni)
    // //         bus_req_o_w.aw_valid && !bus_rsp_i_w.aw_ready |=>
    // //         bus_req_o_w.aw_valid && $stable(
    // //         bus_req_o_w.aw
    // //     ));
    // //     assert property (@(posedge clk_i) disable iff (!rst_ni)
    // //         bus_req_o_w.w_valid && !bus_rsp_i_w.w_ready |=>
    // //         bus_req_o_w.w_valid && $stable(
    // //         bus_req_o_w.w
    // //     ));
    // //     // no burst crosses a 4KB boundary
    // //     assert property (@(posedge clk_i) disable iff (!rst_ni)
    // //         bus_req_o_w.aw_valid |-> (len_t'(burst_addr[11:0]) + burst_bytes) <= len_t'(4096));
    // //     // alignment assumption: dst aligned and length multiple of the bus width
    // //     assert property (@(posedge clk_i) disable iff (!rst_ni)
    // //         bus_req_o_w.aw_valid |-> (burst_addr[SizeW-1:0] == '0) && (rem[SizeW-1:0] == '0));
    // //     // the slave must not answer before the last W beat
    // //     assert property (@(posedge clk_i) disable iff (!rst_ni)
    // //         bus_rsp_i_w.b_valid |-> (dma_write_unit_state == DMA_WRITE_UNIT_WAIT_FOR_COMPLETION) && w_done_q);
    // // `endif

endmodule
