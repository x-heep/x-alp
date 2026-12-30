// Copyright 2025 EPFL and Politecnico di Torino.
// Copyright and related rights are licensed under the Solderpad Hardware
// License, Version 2.0 (the "License"); you may not use this file except in
// compliance with the License. You may obtain a copy of the License at
// http://solderpad.org/licenses/SHL-2.0. Unless required by applicable law
// or agreed to in writing, software, hardware and materials distributed under
// this License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR
// CONDITIONS OF ANY KIND, either express or implied. See the License for the
// specific language governing permissions and limitations under the License.
//
// File: tb_top.sv
// Description: QuestaSim top-level testbench for X-ALP. It plays the role
// that tb_sim_ctrl.cpp plays for Verilator: clock/reset generation, firmware
// preload, force boot and end-of-simulation checks around the shared
// testharness.
//
// Plusargs:
//   +BINARY=<file>       Firmware ELF, named like the Verilator TB expects:
//                        main.spm.elf or main.dram.elf. The part before .elf
//                        selects the memory it is preloaded into. Read through
//                        the same ELF loader as Verilator (tb_elf_dpi.cpp).
//   +BOOTMODE=force|jtag force (default): preload the image and release the
//                        boot ROM. jtag: preload (if BINARY is given) and wait
//                        for OpenOCD/GDB on the remote bitbang port 4567.
//   +ENTRY=<hex>         Boot address in force mode. Default: base address of
//                        the selected memory, as in the Verilator TB.
//   +MAX_CYCLES=<n>      Abort after n clock cycles. Unlimited if absent.
//   +verbose             Print more progress info.
//   +vcd_mode=<n>        Waveform dump: 0 never (default), 1 the whole run
//                        (waveform.vcd), 2 only while the firmware asks for
//                        it with vcd_enable()/vcd_disable() from
//                        sw/device/lib/sim/vcd.h: one waveform.vcd, signals
//                        at x outside the windows.

module tb_top;

    timeunit 1ns; timeprecision 1ps;

    // ----------
    // Parameters
    // ----------
    localparam int unsigned CLK_FREQUENCY_KHZ = 100_000;
    localparam time CLK_PERIOD = 1s / (CLK_FREQUENCY_KHZ * 1000);  // 10 ns
    localparam time RTC_PERIOD = CLK_PERIOD * 100;  // Same ratio as the Verilator TB
    localparam int unsigned RESET_CYCLES = 20;
    localparam int unsigned POST_RESET_CYCLES = 5;

    localparam int unsigned BOOT_MODE_FORCE = 0;
    localparam int unsigned BOOT_MODE_JTAG = 1;

    localparam bit MEM_DRAM = 1'b0;
    localparam bit MEM_SPM = 1'b1;


    // -------
    // Signals
    // -------
    logic                   clk;
    logic                   rst_n;
    logic                   rtc;
    logic            [ 1:0] boot_mode;
    logic                   sim_jtag_enable;
    logic                   jtag_tdo;
    logic            [31:0] exit_value;
    logic                   exit_valid;
    logic                   vcd_trigger;

    longint unsigned        cycle_cnt;
    longint unsigned        max_cycles;
    bit                     run_all;
    bit                     verbose;

    // ---------------
    // Clock and reset
    // ---------------
    initial begin : clock_gen
        clk = 1'b0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    initial begin : rtc_gen
        rtc = 1'b0;
        forever #(RTC_PERIOD / 2) rtc = ~rtc;
    end

    initial begin : reset_gen
        rst_n = 1'b0;
        repeat (RESET_CYCLES) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        if (verbose) $display("[TB] %t: reset released", $time);
    end

    initial begin : timing_format
        $timeformat(-9, 0, " ns", 12);
    end

    // -------------
    // Waveform dump
    // -------------
    localparam int unsigned VCD_MODE_OFF = 0;  // never
    localparam int unsigned VCD_MODE_ON = 1;  // whole simulation
    localparam int unsigned VCD_MODE_TRIG = 2;  // while the firmware sets the trigger

    int unsigned vcd_mode;
    int unsigned vcd_seq;
    bit          vcd_dumping;

    initial begin : dump_cfg
        vcd_mode    = VCD_MODE_OFF;
        vcd_seq     = 0;
        vcd_dumping = 1'b0;
        void'($value$plusargs("vcd_mode=%d", vcd_mode));
        case (vcd_mode)
            VCD_MODE_OFF:  $display("[TB] waveform dump: off");
            VCD_MODE_ON: begin
                $display("[TB] waveform dump: whole run -> waveform.vcd");
                $dumpfile("waveform.vcd");
                $dumpvars(0, u_testharness);
            end
            VCD_MODE_TRIG: $display("[TB] waveform dump: triggered by the firmware");
            default:       $fatal(1, "[TB] vcd_mode must be 0, 1 or 2, got %0d", vcd_mode);
        endcase
    end

    // Triggered mode writes a single waveform.vcd: QuestaSim rejects a run-time
    // file name in $fdumpvars, so one file per window (as Verilator does) is not
    // possible. Outside the windows $dumpoff leaves every signal at x.
    always @(posedge clk) begin : dump_trig
        if (vcd_mode == VCD_MODE_TRIG && rst_n) begin
            if (vcd_trigger && !vcd_dumping) begin
                vcd_dumping = 1'b1;
                if (vcd_seq == 0) begin
                    $dumpfile("waveform.vcd");
                    $dumpvars(0, u_testharness);
                end else begin
                    $dumpon;
                end
                $display("[TB] %t: waveform dump on (window %0d) -> waveform.vcd", $time, vcd_seq);
                vcd_seq++;
            end else if (!vcd_trigger && vcd_dumping) begin
                vcd_dumping = 1'b0;
                $dumpoff;
                $dumpflush;
                $display("[TB] %t: waveform dump off", $time);
            end
        end
    end

    // ---
    // DUT
    // ---
    testharness #(
        .CLK_FREQUENCY(CLK_FREQUENCY_KHZ)
    ) u_testharness (
        .clk_i            (clk),
        .rst_ni           (rst_n),
        .boot_mode_i      (boot_mode),
        .rtc_i            (rtc),
        .sim_jtag_enable_i(sim_jtag_enable),
        .jtag_tck_i       (1'b0),
        .jtag_tms_i       (1'b0),
        .jtag_trst_ni     (1'b0),
        .jtag_tdi_i       (1'b0),
        .jtag_tdo_o       (jtag_tdo),
        .exit_value_o     (exit_value),
        .exit_valid_o     (exit_valid),
        .vcd_trigger_o    (vcd_trigger)
    );

    // ---------------
    // Firmware loader
    // ---------------
    import "DPI-C" function int tb_elf_read(input string filename);
    import "DPI-C" function int tb_elf_next_section(
        output longint addr,
        output longint len
    );
    import "DPI-C" function int tb_elf_read_chunk(
        input  longint base,
        input  longint offset,
        output byte    data  [],
        input  longint len
    );

    // Must match SectionChunkLength in tb_util.svh (tb_loadChunk's array size).
    localparam int unsigned CHUNK_LEN = 256;

    // Memory type from the file name, as TbUtils::extract_memory_type():
    // main.spm.elf -> SPM, main.dram.elf -> DRAM.
    function automatic bit mem_type_of(input string binary);
        int    n = binary.len();
        int    dot;
        string kind;
        if (n < 5 || binary.substr(n - 4, n - 1) != ".elf")
            $fatal(1, "[TB] BINARY must be an .elf file, got '%s'", binary);
        dot = -1;
        for (int i = n - 5; i >= 0; i--) begin
            if (binary[i] == "/") break;
            if (binary[i] == ".") begin
                dot = i;
                break;
            end
        end
        kind = (dot < 0) ? "" : binary.substr(dot + 1, n - 5);
        if (kind == "spm") return MEM_SPM;
        if (kind == "dram") return MEM_DRAM;
        $fatal(1,
               "[TB] cannot tell the memory from '%s': name it <name>.spm.elf or <name>.dram.elf",
               binary);
    endfunction

    // Same flow as TbSimCtrl::PreExec(): every loadable section, in chunks,
    // through the testharness' tb_loadChunk.
    task automatic preload(input string file, input bit mem_type);
        longint          sec_addr;
        longint          sec_len;
        longint          chunk_len;
        byte             chunk        [CHUNK_LEN];
        longint unsigned tb_chunk_len;
        int unsigned     n_bytes;

        u_testharness.tb_get_section_chunk_length(tb_chunk_len);
        if (tb_chunk_len != CHUNK_LEN)
            $fatal(
                1,
                "[TB] CHUNK_LEN %0d != SectionChunkLength %0d in tb_util.svh",
                CHUNK_LEN,
                tb_chunk_len
            );

        if (tb_elf_read(file) != 0) $fatal(1, "[TB] cannot read ELF '%s'", file);

        n_bytes = 0;
        while (tb_elf_next_section(
            sec_addr, sec_len
        )) begin
            if (verbose) $display("[TB] loading section @ 0x%0h, %0d bytes", sec_addr, sec_len);
            for (longint i = 0; i < sec_len; i += CHUNK_LEN) begin
                chunk_len = (sec_len - i < CHUNK_LEN) ? sec_len - i : CHUNK_LEN;
                foreach (chunk[j]) chunk[j] = 8'h00;  // a short last chunk is zero-padded
                if (tb_elf_read_chunk(sec_addr, i, chunk, chunk_len) != 0)
                    $fatal(1, "[TB] cannot read section @ 0x%0h of '%s'", sec_addr, file);
                u_testharness.tb_loadChunk(mem_type, 32'(sec_addr + i), chunk, 32'(chunk_len));
            end
            n_bytes += sec_len;
        end

        $display("[TB] %t: loaded '%s' into %s (%0d bytes)", $time, file,
                 mem_type == MEM_SPM ? string'("SPM") : string'("DRAM"), n_bytes);
    endtask

    // ---------
    // Boot flow
    // ---------
    initial begin : boot
        string           binary;
        string           boot_arg;
        bit              mem_type;
        longint unsigned entry;
        longint unsigned entry_arg;
        bit              have_binary;

        verbose         = $test$plusargs("verbose");
        sim_jtag_enable = 1'b0;

        // FuseSoC passes "0" for parameters left unset.
        have_binary     = $value$plusargs("BINARY=%s", binary) && binary != "0" && binary != "";

        boot_mode       = BOOT_MODE_FORCE;
        if ($value$plusargs("BOOTMODE=%s", boot_arg)) begin
            if (boot_arg == "jtag") boot_mode = BOOT_MODE_JTAG;
            else if (boot_arg != "force" && boot_arg != "0")
                $warning("[TB] unknown BOOTMODE '%s', using force", boot_arg);
        end
        $display("[TB] boot mode: %s", boot_mode == BOOT_MODE_JTAG ? "jtag" : "force");

        if (!have_binary && boot_mode == BOOT_MODE_FORCE)
            $fatal(1, "[TB] force boot needs +BINARY=<main.spm.elf|main.dram.elf>");

        // The SRAM models clear their contents on reset: load after it.
        wait (rst_n === 1'b1);
        repeat (POST_RESET_CYCLES) @(posedge clk);

        if (have_binary) begin
            mem_type = mem_type_of(binary);
            preload(binary, mem_type);
        end

        if (boot_mode == BOOT_MODE_FORCE) begin
            u_testharness.tb_get_entry_address(mem_type, entry);
            if ($value$plusargs("ENTRY=%h", entry_arg)) entry = entry_arg;
            // Point the boot ROM at the image, then release it from its wait loop.
            u_testharness.tb_write_entry_address(entry);
            @(posedge clk);
            u_testharness.tb_preload_force();
            $display("[TB] %t: force boot @ 0x%0h", $time, entry);
        end else begin
            sim_jtag_enable = 1'b1;
            $display(
                "[TB] %t: waiting for OpenOCD on port 4567 (tb/core-v-mcu-xheep-programmer.cfg)",
                $time);
        end
    end

    // -----------------
    // End of simulation
    // -----------------
    initial begin : cycles_cfg
        run_all = !$value$plusargs("MAX_CYCLES=%d", max_cycles);
        // In jtag mode run until exit_valid, like the Verilator TB.
        if ($test$plusargs("BOOTMODE=jtag")) run_all = 1'b1;
        if (run_all) $display("[TB] max cycles: unlimited");
        else $display("[TB] max cycles: %0d", max_cycles);
    end

    always_ff @(posedge clk or negedge rst_n) begin : cycle_counter
        if (!rst_n) begin
            cycle_cnt <= '0;
        end else begin
            cycle_cnt <= cycle_cnt + 1;
            if (!run_all && cycle_cnt >= max_cycles) begin
                $display("[TB] %t: timeout after %0d cycles without exit", $time, cycle_cnt);
                $finish(1);
            end
        end
    end

    always @(posedge clk) begin : exit_check
        if (rst_n && exit_valid) begin
            if (exit_value == 0)
                $display("[TB] %t: EXIT SUCCESS after %0d cycles", $time, cycle_cnt);
            else $error("[TB] %t: EXIT FAILURE, exit code %0d", $time, exit_value);
            $finish(1);
        end
    end

endmodule
