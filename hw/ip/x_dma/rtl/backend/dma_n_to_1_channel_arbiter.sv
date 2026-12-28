//this implements a simple N-to-1 channel arbiter for the DMA channels.
//Main idea is to have a round-robin arbiter that selects one of the N channels to be serviced 
//start with [N_channel-1:0] master_read_ports

module N_to_1_arbiter #(
    parameter N_CHANNELS = 4,
    parameter axi_req_t = logic,
    parameter axi_rsp_t = logic,
    parameter axi_burst_data_t = logic,
    
)(
    input axi_req_t [N_CHANNELS-1:0] master_req_read_ports_i,
    output axi_rsp_t [N_CHANNELS-1:0] master_rsp_read_ports_i,

    output axi_req_t master_req_read_port_o, //bus, single X_DMA read req port
    input axi_rsp_t master_rsp_read_port_i //bus, single X_DMA read rsp port

);
    integer  current_port = 0;
    logic isCurrentChannelHandshaking = 0;
    logic isCurrentChannelWaiting = 0;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            current_port <= 0;
            isCurrentChannelHandshaking <= 0;
            isCurrentChannelWaiting <= 0;
        end else begin
            isCurrentChannelHandshaking <= isCurrentChannelHandshaking;
            isCurrentChannelWaiting <= isCurrentChannelWaiting;
            //override descriptor
            if(master_req_read_port_o.ar_valid && master_req_read_port_o.ar_ready) begin
                isCurrentChannelHandshaking <= 1;
            end else if (isCurrentChannelHandshaking) begin
                if(master_rsp_read_port_i.r_valid && master_rsp_read_port_i.r.last) begin
                    isCurrentChannelHandshaking <= 0;
                    isCurrentChannelWaiting <= 0;
                end else begin
                    isCurrentChannelWaiting <= 1;
                end
            end
        end
    end;

    //on port[i].ar_valid, assign the first valid port 
    //pass ar_ready only to the selected port
    always_comb begin
        master_req_read_port_o = '0; //init port to all 0s
        //iterate through all channel to find the one that has asserted ar_valid
        for (int i = 0; i < N_CHANNELS; i++) begin
            if (master_req_read_ports_i[i].ar_valid && (!isCurrentChannelHandshaking && !isCurrentChannelWaiting)) begin
                master_req_read_port_o = master_req_read_ports_i[i];
                master_rsp_read_ports_i[i] = master_rsp_read_port_o;
                current_port = i; //AXI transaction id
                break; //exit loop after finding the first valid port
            end
        end
    end;



endmodule;