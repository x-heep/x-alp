// Copyright 2026 X-HEEP Contributors
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// Package file for core_v_mcu parameters and type definitions.
// Author: Luigi Giuffrida <luigi.giuffrida@polito.it>
//

`include "axi/typedef.svh"
`include "register_interface/typedef.svh"

package core_v_mcu_pkg;

    //-----------
    // BUS Config
    //-----------
    localparam int unsigned NumAxiMasters = ${len(xalp.bus().get_axi_masters())};
    // localparam int unsigned NumExtAxiMasters = 1;

    localparam int unsigned totalAxiMasters = NumAxiMasters;

    localparam int unsigned NumAxiSlaves = ${len(xalp.bus().get_axi_slaves())};
    // localparam int unsigned NumExtAxiSlaves = 1;

    localparam int unsigned totalAxiSlaves = NumAxiSlaves;

    localparam int unsigned NumRegSlaves = ${len(xalp.bus().get_reg_slaves())};
    // localparam int unsigned NumExtRegSlaves = 1;

    localparam int unsigned totalRegSlaves = NumRegSlaves;

    // AXI configuration parameters
    localparam int unsigned AxiMstIdWidth = 4;
    localparam int unsigned AxiSlvIdWidth = AxiMstIdWidth + $clog2(totalAxiMasters);
    // The LLC bypass mux prepends one bit to the ID on its master port.
    localparam int unsigned AxiLlcIdWidth = AxiSlvIdWidth + 1;
    localparam int unsigned AxiAddrWidth = 64;
    localparam int unsigned AxiDataWidth = 64;
    localparam int unsigned AxiUserWidth = 64;

    // AXI type definitions

    localparam type addr_t = logic [AxiAddrWidth-1:0];
    localparam type axi_data_t = logic [AxiDataWidth   -1:0];
    localparam type axi_strb_t = logic [AxiDataWidth/8 -1:0];
    localparam type axi_user_t = logic [AxiUserWidth   -1:0];
    localparam type axi_mst_id_t = logic [AxiMstIdWidth  -1:0];
    localparam type axi_slv_id_t = logic [AxiSlvIdWidth  -1:0];
    localparam type axi_llc_id_t = logic [AxiLlcIdWidth  -1:0];

    `AXI_TYPEDEF_ALL_CT(axi_mst, axi_mst_req_t, axi_mst_rsp_t, addr_t, axi_mst_id_t, axi_data_t,
                        axi_strb_t, axi_user_t)
    `AXI_TYPEDEF_ALL_CT(axi_slv, axi_slv_req_t, axi_slv_rsp_t, addr_t, axi_slv_id_t, axi_data_t,
                        axi_strb_t, axi_user_t)
    `AXI_TYPEDEF_ALL_CT(axi_llc, axi_llc_req_t, axi_llc_rsp_t, addr_t, axi_llc_id_t, axi_data_t,
                        axi_strb_t, axi_user_t)
    // 32-bit AXI in front of the 32-bit register bus
    localparam type axi_reg_data_t = logic [31:0];
    localparam type axi_reg_strb_t = logic [3:0];
    `AXI_TYPEDEF_ALL_CT(axi_reg, axi_reg_req_t, axi_reg_rsp_t, addr_t, axi_slv_id_t, axi_reg_data_t,
                        axi_reg_strb_t, axi_user_t)

    `REG_BUS_TYPEDEF_ALL(reg, addr_t, logic [31:0], logic [3:0])

    typedef struct packed {
        int unsigned idx;
        addr_t start_addr;
        addr_t end_addr;
    } rule_t;

    localparam JTAG_IDCODE = 32'h10001C05;

    // Master indexes
% for m in xalp.bus().get_axi_masters():
    localparam int unsigned ${m["macro"]}_M_BUS_IDX = ${m["idx"]};
% endfor

    // Slave indexes
% for s in xalp.bus().get_axi_slaves():
    localparam int unsigned ${s["macro"]}_S_BUS_IDX = ${s["idx"]};
% endfor

    // Slave addresses (one entry per decoded window; a slave owning several
    // windows, such as the LLC with its SPM and cached regions, appears once
    // per window but always decodes to the same port index)
% for s in xalp.bus().get_axi_addr_rules():
    localparam addr_t ${s["macro"]}_BUS_BASE_ADDR = 64'h${f'{s["base"]:016X}'};
    localparam addr_t ${s["macro"]}_BUS_SIZE = 64'h${f'{s["size"]:016X}'};
    localparam addr_t ${s["macro"]}_BUS_END_ADDR = ${s["macro"]}_BUS_BASE_ADDR + ${s["macro"]}_BUS_SIZE;
% endfor

    // Memory zones (cacheable), one per linker section
% for section in xalp.memory_ss().iter_linker_sections() if xalp.memory_ss() else []:
    localparam addr_t ${section.name.upper()}_ZONE_BASE_ADDR = 64'h${f'{section.start:016X}'};
    localparam addr_t ${section.name.upper()}_ZONE_SIZE = 64'h${f'{section.end - section.start:016X}'};
    localparam addr_t ${section.name.upper()}_ZONE_END_ADDR = ${section.name.upper()}_ZONE_BASE_ADDR + ${section.name.upper()}_ZONE_SIZE;
% endfor

    // Register indexes
% for r in xalp.bus().get_reg_slaves():
    localparam int unsigned ${r["macro"]}_REG_IDX = ${r["idx"]};
% endfor

    // Register addresses
% for r in xalp.bus().get_reg_slaves():
    localparam addr_t ${r["macro"]}_REG_BASE_ADDR = 64'h${f'{r["base"]:016X}'};
    localparam addr_t ${r["macro"]}_REG_SIZE = 64'h${f'{r["size"]:016X}'};
    localparam addr_t ${r["macro"]}_REG_END_ADDR = ${r["macro"]}_REG_BASE_ADDR + ${r["macro"]}_REG_SIZE;
% endfor

    // LLC geometry (the SPM window above is exactly this much storage)
<%
    llc = xalp.get_cache()
%>\
    localparam int unsigned LLC_SET_ASSOC = ${llc.get_set_assoc()};
    localparam int unsigned LLC_NUM_LINES = ${llc.get_num_lines()};
    localparam int unsigned LLC_NUM_BLOCKS = ${llc.get_num_blocks()};

    // Serial links. They share the link parameters, so the RTL generates them
    // in a loop; the index arrays give the bus ports of link i.
<%
    sls = xalp.get_serial_links()
%>\
    localparam int unsigned NumSerialLinks = ${len(sls)};
    localparam int unsigned NUM_SL_RND = NumSerialLinks == 0 ? 1 : NumSerialLinks;
    localparam int unsigned SlNumChannels = ${sls[0].get_num_channels() if sls else 1};
    localparam int unsigned SlNumLanes = ${sls[0].get_num_lanes() if sls else 1};
    localparam int unsigned SlMaxClkDiv = ${sls[0].get_max_clk_div() if sls else 1024};
    localparam int unsigned SlRawModeFifoDepth = ${sls[0].get_raw_mode_fifo_depth() if sls else 8};
    localparam int unsigned SlNumCredits = ${sls[0].get_num_credits() if sls else 8};
    localparam int unsigned SlFlushCounterWidth = ${sls[0].get_flush_counter_width() if sls else 8};
<%
    def sl_list(fmt):
        # One entry per link; a single unused one when there are none (NUM_SL_RND).
        return ", ".join(fmt(sl) for sl in sls) if sls else "'0"
%>\
    localparam int unsigned SL_TX_S_BUS_IDX[NUM_SL_RND] = '{${sl_list(lambda sl: f"{sl.get_slave_name().upper()}_S_BUS_IDX")}};
    localparam int unsigned SL_M_BUS_IDX[NUM_SL_RND] = '{${sl_list(lambda sl: f"{sl.get_name().upper()}_0_M_BUS_IDX")}};
    localparam int unsigned SL_REG_IDX[NUM_SL_RND] = '{${sl_list(lambda sl: f"{sl.get_name().upper()}_REG_IDX")}};
    localparam addr_t SL_TX_BASE[NUM_SL_RND] = '{${sl_list(lambda sl: f"{sl.get_slave_name().upper()}_BUS_BASE_ADDR")}};
    localparam addr_t SL_RX_BASE[NUM_SL_RND] = '{${sl_list(lambda sl: f"64'h{sl.get_rx_base():016X}")}};

    // AXI of the link itself: 32-bit, one ID bit
    localparam int unsigned SlAxiAddrWidth = 32;
    localparam int unsigned SlAxiDataWidth = 32;
    localparam int unsigned SlAxiIdWidth = 1;
    localparam int unsigned SlAxiUserWidth = 1;
    localparam type sl_axi_addr_t = logic [SlAxiAddrWidth-1:0];
    localparam type sl_axi_data_t = logic [SlAxiDataWidth-1:0];
    localparam type sl_axi_strb_t = logic [SlAxiDataWidth/8-1:0];
    localparam type sl_axi_id_t = logic [SlAxiIdWidth-1:0];
    localparam type sl_axi_user_t = logic [SlAxiUserWidth-1:0];
    `AXI_TYPEDEF_ALL_CT(sl_axi, sl_axi_req_t, sl_axi_rsp_t, sl_axi_addr_t, sl_axi_id_t, sl_axi_data_t,
                        sl_axi_strb_t, sl_axi_user_t)

    // Address mapping rules
    localparam int unsigned NumAddrRules = ${len(xalp.bus().get_axi_addr_rules())};

    localparam rule_t [NumAddrRules-1:0] addr_rules = '{
% for s in xalp.bus().get_axi_addr_rules():
        '{idx : ${s["port"]}_S_BUS_IDX, start_addr : ${s["macro"]}_BUS_BASE_ADDR, end_addr : ${s["macro"]}_BUS_END_ADDR}${"" if loop.last else ","}
% endfor
    };

    localparam rule_t [totalRegSlaves-1:0] RegMap = '{
% for r in xalp.bus().get_reg_slaves():
        '{idx : ${r["macro"]}_REG_IDX, start_addr : ${r["macro"]}_REG_BASE_ADDR, end_addr : ${r["macro"]}_REG_END_ADDR}${"" if loop.last else ","}
% endfor
    };


    localparam axi_pkg::xbar_cfg_t AxiXbarCfg = '{
        NoSlvPorts        : totalAxiMasters,
        NoMstPorts        : totalAxiSlaves,
        MaxMstTrans       : 16,
        MaxSlvTrans       : 16,
        FallThrough       : 1'b1,
        LatencyMode       : 10'b0000001111,  // Low latency
        PipelineStages    : 1,
        AxiIdWidthSlvPorts: AxiMstIdWidth,
        AxiIdUsedSlvPorts : AxiMstIdWidth,
        UniqueIds         : 1'b1,
        AxiAddrWidth     : AxiAddrWidth,
        AxiDataWidth     : AxiDataWidth,
        NoAddrRules      : NumAddrRules
    };

    // Boot address
    localparam addr_t BOOT_ADDR = BOOTROM_REG_BASE_ADDR;

    //-----------------------
    // Interrupts (PLIC)
    //-----------------------
<%
    interrupts = xalp.get_interrupts()
%>\
    localparam int unsigned PLIC_NINT = 64;
    // Sources defined by the configuration, the others are external (ext_intr_i)
    localparam int unsigned PLIC_USED_NINT = ${interrupts.get_num_used_interrupts() if interrupts else 64};
    localparam int unsigned NEXT_INT = PLIC_NINT - PLIC_USED_NINT;
    localparam int unsigned NEXT_INT_RND = NEXT_INT == 0 ? 1 : NEXT_INT;

    //-----------------------
    // Power manager
    //-----------------------
<%
    pm = xalp.get_power_manager()
    pds = pm.get_power_domains() if pm else []
    cgs = pm.get_clock_gates() if pm else []
%>\
    localparam int unsigned NUM_CORES = ${max(pm.num_cores(), 1) if pm else 1};
    localparam int unsigned NUM_PD = ${len(pds)};
    localparam int unsigned NUM_PD_RND = NUM_PD == 0 ? 1 : NUM_PD;
    localparam int unsigned NUM_CG = ${len(cgs)};
    localparam int unsigned NUM_CG_RND = NUM_CG == 0 ? 1 : NUM_CG;
% for i, pd in enumerate(pds):
    localparam int unsigned PD_${pd.name.upper()}_IDX = ${i};
% endfor
    // External power domains (no block inside the chip) leave on the top ports
    localparam int unsigned NUM_EXT_PD = ${len([pd for pd in pds if not pd.blocks])};
    localparam int unsigned NUM_EXT_PD_RND = NUM_EXT_PD == 0 ? 1 : NUM_EXT_PD;
% for i, cg in enumerate(cgs):
    localparam int unsigned CG_${cg.upper()}_IDX = ${i};
% endfor

    //----------
    // PAD Ring
    //----------

% for pad in xheep.get_padring().pad_list:
  % if pad.global_index is not None:
    localparam PAD_${pad.name.upper()} = ${pad.global_index};
  % endif
% endfor

    localparam NUM_PAD = ${len(xalp.get_padring().pad_list)};

    localparam int unsigned NUM_PAD_PORT_SEL_WIDTH = NUM_PAD > 1 ? $clog2(NUM_PAD) : 32'd1;


endpackage : core_v_mcu_pkg
