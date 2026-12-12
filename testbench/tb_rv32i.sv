// -----------------------------------------------------------------------------
// tb_rv32i.sv -- Self-checking program-level testbench for rv32i_soc
//
// Loads a program image (+HEX) into IMEM and DMEM, runs until the core halts,
// and checks:
//   * retirement-order invariant: every retired instruction's PC equals the
//     previous instruction's architectural next-PC (no skipped / duplicated /
//     wrong-path instructions committed across stalls and flushes)
//   * no X on any retirement field, nothing retires after the halt
//   * pass criterion selected with +MODE:
//       riscvtest : halt cause == ECALL and gp(x3) == 1   (riscv-tests convention)
//       trap      : halt cause == +EXPECT_CAUSE at PC == +EXPECT_PC
//       demo      : TOHOST == 1 (C runtime reports main() == 0) and ECALL halt
// Outputs (for the Python golden-model comparison and coverage merge):
//   +TRACE=<f>  retirement trace (same format as verification/rv32i_iss.py)
//   +REGS=<f>   final architectural registers    +DMEM=<f>  final data memory
//   +COV=<f>    functional-coverage counters      +UART=<f>  decoded UART output
// Other plusargs: +MAX_CYCLES=<n> +RESET_AT=<cycle> (power-on style reset in the
//   middle of the run; trace restarts and must still match the ISS) +vcd
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none
module tb_rv32i;
    localparam int CPB = 16;                       // UART clocks per bit in simulation

    logic clk = 1'b0, rst_n = 1'b0;
    always #5 clk = ~clk;

    wire [3:0]  led;
    wire        uart_tx, halted, tohost_written;
    wire [2:0]  trap_cause;
    wire [31:0] tohost;

    rv32i_soc #(.IMEM_WORDS(4096), .DMEM_WORDS(4096), .INIT_FILE(""), .CLKS_PER_BIT(CPB)) dut (
        .clk(clk), .rst_n(rst_n), .led(led), .uart_tx(uart_tx), .halted(halted),
        .trap_cause(trap_cause), .tohost(tohost), .tohost_written(tohost_written));

    // ------------------------------------------------------------ plusargs
    string hexfile, tracefile, regsfile, dmemfile, covfile, uartfile, mode;
    int    max_cycles = 200000, reset_at = -1, expect_cause = 1;
    logic [31:0] expect_pc = 0;
    int    fd_tr, fd_uart, fd_pipe = 0;
    string pipefile;

    // ------------------------------------------------------------ state
    int    cycles = 0, run_cycles = 0, instret = 0, errors = 0;
    int    n_load_use = 0, n_redirect = 0, n_fwd_a_mem = 0, n_fwd_a_wb = 0;
    int    n_fwd_b_mem = 0, n_fwd_b_wb = 0, n_fwd_prio = 0, n_rf_bypass = 0;
    int    n_br_taken = 0, n_br_not_taken = 0, n_jal = 0, n_jalr = 0, n_x0_write = 0;
    int    n_ld_after_st = 0;
    int    insn_cnt [0:40];
    logic        have_prev = 1'b0;
    logic [31:0] prev_pc_next;
    logic        halted_seen = 1'b0;
    logic [31:0] last_store_addr = 32'hFFFF_FFFF;
    logic        last_was_store = 1'b0;
    string       uart_text = "";

    function automatic int classify(input logic [31:0] i);
        logic [6:0] op; logic [2:0] f3; logic [6:0] f7;
        op = i[6:0]; f3 = i[14:12]; f7 = i[31:25];
        case (op)
            7'b0110111: return 0;   7'b0010111: return 1;   7'b1101111: return 2;
            7'b1100111: return (f3 == 3'd0) ? 3 : 40;
            7'b1100011: case (f3) 3'd0: return 4; 3'd1: return 5; 3'd4: return 6; 3'd5: return 7;
                                  3'd6: return 8; 3'd7: return 9; default: return 40; endcase
            7'b0000011: case (f3) 3'd0: return 10; 3'd1: return 11; 3'd2: return 12; 3'd4: return 13;
                                  3'd5: return 14; default: return 40; endcase
            7'b0100011: case (f3) 3'd0: return 15; 3'd1: return 16; 3'd2: return 17; default: return 40; endcase
            7'b0010011: if ((f3 == 3'd1 && f7 != 7'd0) || (f3 == 3'd5 && f7 != 7'd0 && f7 != 7'h20)) return 40;
                        else case (f3) 3'd0: return 18; 3'd2: return 19; 3'd3: return 20; 3'd4: return 21;
                                  3'd6: return 22; 3'd7: return 23; 3'd1: return 24;
                                  default: return f7[5] ? 26 : 25; endcase
            7'b0110011: if (!(f7 == 7'd0 || (f7 == 7'h20 && (f3 == 3'd0 || f3 == 3'd5)))) return 40;
                        else case (f3) 3'd0: return f7[5] ? 28 : 27; 3'd1: return 29; 3'd2: return 30;
                                  3'd3: return 31; 3'd4: return 32; 3'd5: return f7[5] ? 34 : 33;
                                  3'd6: return 35; default: return 36; endcase
            7'b0001111: return (f3 == 3'd0) ? 37 : 40;
            7'b1110011: return (i == 32'h73) ? 38 : (i == 32'h0010_0073) ? 39 : 40;
            default:    return 40;
        endcase
    endfunction
    function automatic string mnem(input int k);
        case (k)
            0: return "lui";   1: return "auipc"; 2: return "jal";   3: return "jalr";
            4: return "beq";   5: return "bne";   6: return "blt";   7: return "bge";
            8: return "bltu";  9: return "bgeu"; 10: return "lb";   11: return "lh";
           12: return "lw";   13: return "lbu";  14: return "lhu";  15: return "sb";
           16: return "sh";   17: return "sw";   18: return "addi"; 19: return "slti";
           20: return "sltiu";21: return "xori"; 22: return "ori";  23: return "andi";
           24: return "slli"; 25: return "srli"; 26: return "srai"; 27: return "add";
           28: return "sub";  29: return "sll";  30: return "slt";  31: return "sltu";
           32: return "xor";  33: return "srl";  34: return "sra";  35: return "or";
           36: return "and";  37: return "fence";38: return "ecall";39: return "ebreak";
           default: return "illegal";
        endcase
    endfunction

    task automatic fail(input string msg);
        errors++;
        if (errors <= 20) $display("FAIL cycle=%0d: %s", cycles, msg);
    endtask

    task automatic load_image();
        $readmemh(hexfile, dut.u_imem.mem);
        $readmemh(hexfile, dut.u_dmem.mem);
    endtask

    // ------------------------------------------------------- retirement monitor
    always @(posedge clk) begin
        if (rst_n) begin
            cycles++;
            if (fd_pipe != 0 && !halted)
                $fdisplay(fd_pipe, "%0d %08x %0d %08x %0d %08x %0d %08x %0d %08x %0d %0d", cycles,
                          dut.u_core.pc_f, dut.u_core.d_valid, dut.u_core.d_pc, dut.u_core.e_valid, dut.u_core.e_pc,
                          dut.u_core.m_valid, dut.u_core.m_pc, dut.u_core.w_valid, dut.u_core.w_pc,
                          dut.u_core.stall_d, dut.u_core.flush_d);
            if (!halted) run_cycles++;
            if (dut.u_core.rvfi_valid) begin
                logic [31:0] pcn;
                if (halted_seen) fail("instruction retired after halt");
                // NOTE: Icarus 12 returns 1 for $isunknown() of a concatenation even when
                // no bit is X/Z, so X-detection uses reduction-XOR (=== 1'bx) instead.
                if ((^{dut.u_core.rvfi_pc, dut.u_core.rvfi_insn, dut.u_core.rvfi_rd,
                       dut.u_core.rvfi_rd_wdata, dut.u_core.rvfi_mem_addr,
                       dut.u_core.rvfi_mem_wmask, dut.u_core.rvfi_trap}) === 1'bx)
                    fail($sformatf("X in retirement record at pc=%08x", dut.u_core.rvfi_pc));
                if (have_prev && dut.u_core.rvfi_pc !== prev_pc_next)
                    fail($sformatf("retirement order broken: pc=%08x expected %08x (skip/dup/wrong-path)",
                                   dut.u_core.rvfi_pc, prev_pc_next));
                pcn = dut.u_core.rvfi_trap ? 32'd0 : dut.u_core.rvfi_pc_next;
                $fdisplay(fd_tr, "%08x %08x %08x %0d %02d %08x %08x %x %x %08x",
                          dut.u_core.rvfi_pc, dut.u_core.rvfi_insn, pcn, dut.u_core.rvfi_trap,
                          dut.u_core.rvfi_rd, dut.u_core.rvfi_rd_wdata, dut.u_core.rvfi_mem_addr,
                          dut.u_core.rvfi_mem_rmask, dut.u_core.rvfi_mem_wmask, dut.u_core.rvfi_mem_wdata);
                have_prev    = !dut.u_core.rvfi_trap;
                prev_pc_next = dut.u_core.rvfi_pc_next;
                instret++;
                insn_cnt[classify(dut.u_core.rvfi_insn)]++;
                if (dut.u_core.rvfi_insn[11:7] == 5'd0 && dut.u_core.rvfi_insn != 32'h13 &&
                    (dut.u_core.rvfi_insn[6:0] == 7'b0110111 || dut.u_core.rvfi_insn[6:0] == 7'b0010111 ||
                     dut.u_core.rvfi_insn[6:0] == 7'b0000011 || dut.u_core.rvfi_insn[6:0] == 7'b0010011 ||
                     dut.u_core.rvfi_insn[6:0] == 7'b0110011))
                    n_x0_write++;
                // load immediately after a store to the same word (memory RAW)
                if (dut.u_core.rvfi_mem_rmask != 0 && last_was_store &&
                    dut.u_core.rvfi_mem_addr[31:2] == last_store_addr[31:2])
                    n_ld_after_st++;
                last_was_store  = (dut.u_core.rvfi_mem_wmask != 0);
                last_store_addr = dut.u_core.rvfi_mem_addr;
            end
            if (halted) halted_seen = 1'b1;
            // ---- hazard / control coverage (EX-stage events)
            if (dut.u_core.ev_load_use) n_load_use++;
            if (dut.u_core.ev_redirect) begin
                n_redirect++;
                if (dut.u_core.e_is_branch) n_br_taken++;
                if (dut.u_core.e_is_jal)    n_jal++;
                if (dut.u_core.e_is_jalr)   n_jalr++;
            end
            if (dut.u_core.e_valid && dut.u_core.e_is_branch && !dut.u_core.ev_redirect &&
                !dut.u_core.halt_pending) n_br_not_taken++;
            if (dut.u_core.ev_fwd_a == 2'd1) n_fwd_a_mem++;
            if (dut.u_core.ev_fwd_a == 2'd2) n_fwd_a_wb++;
            if (dut.u_core.ev_fwd_b == 2'd1) n_fwd_b_mem++;
            if (dut.u_core.ev_fwd_b == 2'd2) n_fwd_b_wb++;
            if (dut.u_core.e_valid &&
                ((dut.u_core.e_uses_rs1 && dut.u_core.u_fwd.m_hit1 && dut.u_core.u_fwd.w_hit1) ||
                 (dut.u_core.e_uses_rs2 && dut.u_core.u_fwd.m_hit2 && dut.u_core.u_fwd.w_hit2)))
                n_fwd_prio++;
            if (dut.u_core.d_valid && dut.u_core.w_rf_we &&
                ((dut.u_core.d_uses_rs1 && dut.u_core.d_rs1 == dut.u_core.w_rd) ||
                 (dut.u_core.d_uses_rs2 && dut.u_core.d_rs2 == dut.u_core.w_rd)))
                n_rf_bypass++;
        end
    end

    // ------------------------------------------------------------ UART monitor
    initial begin : uart_rx
        logic [7:0] ch;
        forever begin
            @(negedge uart_tx);
            repeat (CPB/2) @(posedge clk);
            if (uart_tx == 1'b0) begin
                for (int b = 0; b < 8; b++) begin
                    repeat (CPB) @(posedge clk);
                    ch[b] = uart_tx;
                end
                repeat (CPB) @(posedge clk);
                if (uart_tx !== 1'b1) fail("UART stop bit missing");
                uart_text = {uart_text, string'(ch)};
                if (fd_uart) $fwrite(fd_uart, "%c", ch);
            end
        end
    end

    // ------------------------------------------------------------ main
    initial begin
        if (!$value$plusargs("HEX=%s", hexfile))   begin $display("TEST tb_rv32i: FAIL (no +HEX)"); $finish; end
        if (!$value$plusargs("TRACE=%s", tracefile)) tracefile = "rtl.trace";
        if (!$value$plusargs("MODE=%s", mode))       mode = "riscvtest";
        void'($value$plusargs("REGS=%s", regsfile));
        void'($value$plusargs("DMEM=%s", dmemfile));
        void'($value$plusargs("COV=%s", covfile));
        void'($value$plusargs("UART=%s", uartfile));
        void'($value$plusargs("MAX_CYCLES=%d", max_cycles));
        void'($value$plusargs("RESET_AT=%d", reset_at));
        void'($value$plusargs("EXPECT_CAUSE=%d", expect_cause));
        void'($value$plusargs("EXPECT_PC=%h", expect_pc));
        if ($value$plusargs("PIPE=%s", pipefile)) begin
            fd_pipe = $fopen(pipefile, "w");
            $fdisplay(fd_pipe, "cycle if_pc id_v id_pc ex_v ex_pc mem_v mem_pc wb_v wb_pc stall flush");
        end
        if ($test$plusargs("vcd")) begin $dumpfile("tb_rv32i.vcd"); $dumpvars(0, tb_rv32i); end
        foreach (insn_cnt[k]) insn_cnt[k] = 0;
        fd_tr   = $fopen(tracefile, "w");
        fd_uart = (uartfile != "") ? $fopen(uartfile, "w") : 0;

        #1 load_image();
        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        while (!halted && cycles < max_cycles) begin
            @(negedge clk);
            if (reset_at > 0 && cycles == reset_at) begin
                // power-on style reset: core reset + DMEM image restored
                rst_n = 1'b0;
                repeat (3) @(negedge clk);
                load_image();
                $fclose(fd_tr); fd_tr = $fopen(tracefile, "w");
                have_prev = 1'b0; halted_seen = 1'b0; instret = 0; run_cycles = 0;
                @(negedge clk);
                if (dut.u_core.pc_f !== 32'h0 || dut.u_core.d_valid || dut.u_core.e_valid ||
                    dut.u_core.m_valid || dut.u_core.w_valid)
                    fail("pipeline not cleared by reset");
                rst_n = 1'b1;
                reset_at = -1;
                $display("  reset applied mid-run; restarting from pc=0");
            end
        end
        repeat (5) @(negedge clk);                 // drain: nothing may retire after halt
        $fclose(fd_tr);
        if (fd_uart) $fclose(fd_uart);
        if (fd_pipe) $fclose(fd_pipe);

        if (regsfile != "") begin
            int fr; fr = $fopen(regsfile, "w");
            for (int r = 1; r < 32; r++) $fdisplay(fr, "x%02d %08x", r, dut.u_core.u_rf.regs[r]);
            $fclose(fr);
        end
        if (dmemfile != "") begin
            int fm; fm = $fopen(dmemfile, "w");
            for (int w = 0; w < 4096; w++) $fdisplay(fm, "%08x", dut.u_dmem.mem[w]);
            $fclose(fm);
        end
        if (covfile != "") begin
            int fc; fc = $fopen(covfile, "w");
            for (int k = 0; k <= 40; k++) $fdisplay(fc, "insn_%s=%0d", mnem(k), insn_cnt[k]);
            $fdisplay(fc, "haz_load_use_stall=%0d", n_load_use);
            $fdisplay(fc, "haz_fwd_rs1_from_mem=%0d", n_fwd_a_mem);
            $fdisplay(fc, "haz_fwd_rs1_from_wb=%0d", n_fwd_a_wb);
            $fdisplay(fc, "haz_fwd_rs2_from_mem=%0d", n_fwd_b_mem);
            $fdisplay(fc, "haz_fwd_rs2_from_wb=%0d", n_fwd_b_wb);
            $fdisplay(fc, "haz_fwd_priority_double_write=%0d", n_fwd_prio);
            $fdisplay(fc, "haz_regfile_wb_id_bypass=%0d", n_rf_bypass);
            $fdisplay(fc, "ctl_branch_taken_flush=%0d", n_br_taken);
            $fdisplay(fc, "ctl_branch_not_taken=%0d", n_br_not_taken);
            $fdisplay(fc, "ctl_jal_flush=%0d", n_jal);
            $fdisplay(fc, "ctl_jalr_flush=%0d", n_jalr);
            $fdisplay(fc, "mem_load_after_store_same_word=%0d", n_ld_after_st);
            $fdisplay(fc, "arch_x0_write_attempt=%0d", n_x0_write);
            $fdisplay(fc, "trap_cause_%0d=%0d", trap_cause, halted);
            $fclose(fc);
        end

        // ---------------------------------------------------------- verdict
        if (!halted) fail($sformatf("timeout after %0d cycles (no halt)", max_cycles));
        else if (mode == "riscvtest") begin
            if (trap_cause != 3'd1) fail($sformatf("halt cause %0d, expected ECALL (pc=%08x insn=%08x)",
                                               trap_cause, dut.u_core.trap_pc, dut.u_core.trap_instr));
            else if (dut.u_core.u_rf.regs[3] != 32'd1)
                fail($sformatf("riscv-test reported failure in test case %0d (gp=%0d)",
                               dut.u_core.u_rf.regs[3] >> 1, dut.u_core.u_rf.regs[3]));
        end else if (mode == "trap") begin
            if (trap_cause != expect_cause[2:0] || dut.u_core.trap_pc != expect_pc)
                fail($sformatf("trap cause=%0d pc=%08x, expected cause=%0d pc=%08x",
                               trap_cause, dut.u_core.trap_pc, expect_cause, expect_pc));
        end else if (mode == "demo") begin
            if (!(tohost_written && tohost == 32'd1)) fail($sformatf("demo tohost=%0d", tohost));
            if (trap_cause != 3'd1) fail("demo did not end with ECALL");
        end

        $display("  cycles=%0d instret=%0d CPI=%0.3f load_use=%0d redirects=%0d fwd(rs1 mem/wb)=%0d/%0d fwd(rs2 mem/wb)=%0d/%0d",
                 run_cycles, instret, (instret > 0) ? real'(run_cycles) / real'(instret) : 0.0,
                 n_load_use, n_redirect, n_fwd_a_mem, n_fwd_a_wb, n_fwd_b_mem, n_fwd_b_wb);
        if (uart_text != "") $display("  uart: \"%s\"", uart_text);
        if (errors == 0) $display("TEST tb_rv32i %s: PASS", hexfile);
        else             $display("TEST tb_rv32i %s: FAIL (%0d errors)", hexfile, errors);
        $finish;
    end
endmodule
`default_nettype wire
