//This is the backend for a AXI read unit.
//One channel contains both a READ unit, a WRITE unit, and a processing unit
//the read unit is responsibile for reading data from the axi bus
//after the configuration signal is provided

//TODO add single byte override control

module dma_read_unit_axi
    import x_dma_reg_pkg::*;
    import axi_pkg::*;
    import xalp_fifo_pkg::*;
#(
    parameter int unsigned AxiDataWidth = 64,
    parameter int unsigned AxiAddrWidth = 32,
    parameter int unsigned AxiIdWidth   = 4,
    parameter type         axi_req_t    = logic,
    parameter type         axi_rsp_t    = logic,
    parameter type         idma_req_t   = logic,
    parameter type         idma_rsp_t   = logic
) (
    input logic clk_i,
    input logic rst_ni,

    //------------------------------------------------------------------------
    // AXI bus interface (Master Read)
    //------------------------------------------------------------------------
    // AXI bus Request Master Read
    output core_v_mcu_pkg::axi_mst_req_t bus_req_o_r,  //this is a master read!
    // AXI bus response Master Read
    input  core_v_mcu_pkg::axi_mst_rsp_t bus_rsp_i_r,

    //to mid-end: using IDMA data structs
    // ------------------------------------------------------------------------
    // Read Unit: receives 1D read request (idma_req_t), returns 1D read response (idma_rsp_t)
    // ------------------------------------------------------------------------
    // input idma_req_t              rd_req;
    // input logic                   rd_req_valid;
    // input logic                   rd_req_ready;

    output fifo_req_t read_buffer_req_o,  //request a new entry from the read fifo

    input fifo_rsp_t read_buffer_resp_i,  //buffer response

    output fifo_req_t write_buffer_req_o,  //request a new entry from the write fifo

    input fifo_rsp_t write_buffer_resp_i,  //buffer response

    output fifo_data_req_t read_data_buffer_req_o,  //puts new data burst to the data fifo

    input fifo_data_rsp_t read_data_buffer_resp_i,  //buffer response

    output idma_rsp_t              rd_rsp, //to write unit: this is the data read from the memory, to be written to the destination address
    output logic rd_rsp_valid,  //valid signal for write unit
    output logic rd_rsp_ready,
    output logic [63:0] memory_rdata
);

    logic inflight;  //request has been issued, 
    idma_req_t read_buffer_output; //current idma request being processed. This is obtained from the read_buffer_resp_i.data
    logic read_buffer_full;
    logic read_buffer_empty;
    logic read_buffer_alm_full;

    logic read_buffer_pop;
    logic read_buffer_push;  //FIXME, unused

    logic write_buffer_full;
    logic write_buffer_empty;
    logic write_buffer_alm_full;

    logic write_buffer_pop;  //FIXME, unused
    logic write_buffer_push;

    logic isUnitStall;

    logic data_buffer_full;
    logic data_buffer_empty;
    logic data_buffer_alm_full;

    logic data_buffer_pop;  //FIXME, unused  
    logic data_buffer_push;

    assign read_buffer_empty = read_buffer_resp_i.empty;  //no data in fifo. Stay idle
    assign read_buffer_full = read_buffer_resp_i.full; //signal to indicate the fifo is full, so that we can stop pushing new requests into it
    assign read_buffer_alm_full = read_buffer_resp_i.alm_full; //next push will make the fifo full, so that we can stop pushing new requests into it

    assign write_buffer_empty = write_buffer_resp_i.empty;  //no data in fifo. Stay idle
    assign write_buffer_full = write_buffer_resp_i.full;  //signal to indicate the fifo is
    assign write_buffer_alm_full = write_buffer_resp_i.alm_full; //next push will make the fifo full, so that we can stop pushing new requests into it

    assign data_buffer_empty = read_data_buffer_resp_i.empty;  //no data in fifo. Stay idle
    assign data_buffer_full = read_data_buffer_resp_i.full;  //signal to indicate the data_buffer_ fifo is full
    assign data_buffer_alm_full = read_data_buffer_resp_i.alm_full; //next push will make the fifo full, so that we can stop pushing new requests into it

    assign isUnitStall = read_buffer_empty || write_buffer_full || data_buffer_full || data_buffer_alm_full;  //stall if there is no data to process or if the write buffer is full
    //TODO check why alm_full works but full does not
    //FSM state definition. Either read or IDLE. Idea is to send forward
    //memory response via idma_rsp_t as soon as it gets back from memory, without caring for the order. Mid-end will re-order/ 
    //mantain track of the reordering logic.
    enum logic [1:0] {
        DMA_READ_UNIT_IDLE,
        DMA_READ_UNIT_ON_PENDING,
        DMA_READ_UNIT_WAIT_FOR_RESPONSE
    }
        dma_read_unit_state, dma_read_unit_n_state;

    // FSM state update
    always_ff @(posedge clk_i or negedge rst_ni) begin : proc_fsm_state
        if (~rst_ni) begin
            dma_read_unit_state <= DMA_READ_UNIT_IDLE;
        end else begin
            dma_read_unit_state <= dma_read_unit_n_state;
        end
    end

    always_comb begin : proc_fsm_next_state_and_output_logic
        dma_read_unit_n_state = dma_read_unit_state;
        case (dma_read_unit_state)
            DMA_READ_UNIT_IDLE: begin
                if (!isUnitStall) begin  //FIFO not empty: at least one entry, and write ditto
                    dma_read_unit_n_state = DMA_READ_UNIT_ON_PENDING;
                    //pop data from the fifo
                    //read_buffer_req_o.pop = 1'b1; //pop data from the fifo
                end
            end
            DMA_READ_UNIT_ON_PENDING: begin //I issued a channel request (RID = x), still waiting for the
                //response. Ideally;i can either have N_Read unit(one for channel) that process transactions, 
                //or a single one. -> go for N_read units
                //since it allows for more parallelilsm
                if (bus_rsp_i_r.ar_ready) begin
                    //if the response is valid, then we can move to the next state
                    dma_read_unit_n_state = DMA_READ_UNIT_WAIT_FOR_RESPONSE;
                end else begin
                    //if the response is not valid, then we stay in the same state
                    dma_read_unit_n_state = DMA_READ_UNIT_ON_PENDING;
                end
            end

            DMA_READ_UNIT_WAIT_FOR_RESPONSE: begin
                if (bus_rsp_i_r.r_valid && bus_rsp_i_r.r.last) begin
                    if (!isUnitStall) begin
                        dma_read_unit_n_state = DMA_READ_UNIT_ON_PENDING;  //process next request
                    end else begin
                        dma_read_unit_n_state = DMA_READ_UNIT_IDLE;
                    end
                end
            end

            default: begin
                dma_read_unit_n_state = DMA_READ_UNIT_IDLE;
            end
        endcase
    end

    //read_buffer_resp_i.data is always accessible, and points to the 
    //head of fifo-> pop and push update on the next cc

    assign read_buffer_output = !read_buffer_empty ? read_buffer_resp_i.data : '0;

    assign rd_rsp_valid = bus_rsp_i_r.r_valid && inflight && bus_req_o_r.r_ready;  //added check for bus_req_o_r.r_valid : case where we have filled the data
    //buffer and the transaction is stopped

    assign memory_rdata = rd_rsp_valid ? bus_rsp_i_r.r.data : '0;

    //main idea: not consume any more idma_req_t from the read_buffer_resp_i until
    //the current request is completed -> this is to wait for r.last signal
    //to be asserted 

    //always_comb


    assign inflight = (dma_read_unit_state == DMA_READ_UNIT_WAIT_FOR_RESPONSE);  //inflight is true when we are waiting for a response and the last signal is not asserted

    always_comb begin : proc_read_write_buffer_req


        if (dma_read_unit_state == DMA_READ_UNIT_ON_PENDING && !isUnitStall && bus_rsp_i_r.ar_ready) begin  //syncrhonys update: the empty flag is reset on cc
            read_buffer_req_o.push = 1'b0;  //Consume data
            read_buffer_req_o.pop = 1'b1;  //Consume data, this will move the pointer in 1 cc
            read_buffer_req_o.flush = 1'b0;

            write_buffer_req_o.data = read_buffer_output;  //push data to the write buffer
            write_buffer_req_o.push = 1'b1;  //push data to the write buffer

            read_data_buffer_req_o.data.data = '0;  //no data to push to the data buffer yet
            read_data_buffer_req_o.data.last = 1'b0;  //no data to push
            read_data_buffer_req_o.push = 1'b0;  //no data to push

        end else begin  //either we have a new request or we don't: stop consuming
            read_buffer_req_o.push           = 1'b0;
            read_buffer_req_o.pop            = 1'b0;
            read_buffer_req_o.flush          = 1'b0;

            write_buffer_req_o.data          = '0;
            write_buffer_req_o.push          = 1'b0;

            read_data_buffer_req_o.data.data = '0;
            read_data_buffer_req_o.data.last = 1'b0;
            read_data_buffer_req_o.push      = 1'b0;
        end
        if (dma_read_unit_state == DMA_READ_UNIT_WAIT_FOR_RESPONSE && (!data_buffer_full)) begin
            read_data_buffer_req_o.data.data = bus_rsp_i_r.r.data;  //push data to the data buffer
            read_data_buffer_req_o.data.last = bus_rsp_i_r.r.last;  //push data to the data buffer
            read_data_buffer_req_o.push      = rd_rsp_valid;  //push data
        end
        ;
    end

    always_comb begin : proc_AXI_read_req
        // Default values for the AXI master request struct
        bus_req_o_r.ar_valid  = 1'b0;  // Default: AR channel not valid
        bus_req_o_r.ar.id     = '0;
        bus_req_o_r.ar.addr   = '0;
        bus_req_o_r.ar.len    = '0;
        bus_req_o_r.ar.size   = '0;
        bus_req_o_r.ar.burst  = '0;
        bus_req_o_r.ar.lock   = 1'b0;
        bus_req_o_r.ar.cache  = 4'b0011;  // Default: Cacheable and bufferable
        bus_req_o_r.ar.prot   = 3'b000;  // Default: Normal, non-secure, data access
        bus_req_o_r.ar.qos    = 4'b0000;  // Default: No QoS
        bus_req_o_r.ar.region = 4'b0000;  // Default: No region
        bus_req_o_r.ar.user   = '0;  // Default: No user-defined signal
        bus_req_o_r.r_ready   = 1'b0;  // Default: Not ready to accept data

        // Tie unused write-related signals to default values
        bus_req_o_r.aw_valid  = 1'b0;
        bus_req_o_r.w_valid   = 1'b0;
        bus_req_o_r.b_ready   = 1'b0;
        // Generate AXI read request when in the ON_PENDING state
        if (dma_read_unit_state == DMA_READ_UNIT_ON_PENDING) begin
            bus_req_o_r.ar.id = read_buffer_output.opt.axi_id;  // AXI ID from idma_req_t
            bus_req_o_r.ar.addr = read_buffer_output.src_addr;  // Source address from idma_req_t

            bus_req_o_r.ar.len = read_buffer_output.length[7:0];  // Burst length from idma_req_t. How many beats to TRANSFER?
            bus_req_o_r.ar.size = 3'b011;  // HOW MANY BYTES PER BURST? //TODO Not hard-wire this

            bus_req_o_r.ar.burst = read_buffer_output.opt.src.burst;  // Burst type from idma_req_t
            bus_req_o_r.ar.lock = read_buffer_output.opt.src.lock;  // Lock type from idma_req_t
            bus_req_o_r.ar.cache = read_buffer_output.opt.src.cache;  // Cacheable and bufferable
            bus_req_o_r.ar.prot = read_buffer_output.opt.src.prot; // Normal, non-secure, data access
            bus_req_o_r.ar.qos = read_buffer_output.opt.src.qos;  // No QoS
            bus_req_o_r.ar.region = read_buffer_output.opt.src.region;  // No region
            bus_req_o_r.ar.user = read_buffer_output.user;  // No user-defined signal

            bus_req_o_r.ar_valid = 1'b1;  // AR channel valid, MASTER-> SLAVE
            bus_req_o_r.r_ready = 1'b1;  // Ready to accept data 

            //TODO this block is problematic. Why? 
            // Handle AXI read response
            // if (bus_rsp_i_r.r_valid) begin
            //     //bus_req_o_r.r_ready = 1'b1;  // Ready to accept data

            //     //rd_rsp_valid = 1'b1;  // Send valid data to the write unit
            //     //rd_rsp_ready = 1'b1;  // Read unit is ready to accept data
            //     //memory_rdata = bus_rsp_i_r.r.data;  // Pass the data to the mid-end
            //     //rd_rsp       = read_buffer_output;  // Forward the request data
            // end else begin
            //     //rd_rsp_valid = 1'b0;
            //     //rd_rsp_ready = 1'b0;
            //     // memory_rdata = '0;
            //     // rd_rsp       = '0;
            // end
        end
        if (dma_read_unit_state == DMA_READ_UNIT_WAIT_FOR_RESPONSE) begin
            //Handle the case where both read data fifo or write data fifo are full.
            //we need to stall the read unit until fifos are empty
            if ((!data_buffer_full) && !write_buffer_full) begin
                bus_req_o_r.r_ready = 1'b1;  // Ready to accept data
            end else begin
                bus_req_o_r.r_ready = 1'b0;  // Not ready to accept data
            end

            //bus_req_o_r.r_ready = 1'b1;  // Ready to accept data



        end else begin
            //rd_rsp_valid = 1'b0;
            //rd_rsp_ready = 1'b0;
            //memory_rdata = '0;
            //rd_rsp       = '0;
        end
        ;

    end


    //Error handling logic:
    // always_comb begin : proc_error_handling
    //     // Default values for error handling signals





endmodule
;


