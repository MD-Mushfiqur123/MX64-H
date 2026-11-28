`timescale 1ns/1ps
module tb_rename_unit;
  localparam int A=32, P=80, W=2, AW=5, PW=7;
  logic clk=0, rst_n=0, flush=0, recover=0;
  logic [A-1:0][PW-1:0] restore_rat;
  logic [P-1:0] restore_free_bitmap, reclaim_bitmap;
  logic [W-1:0] in_valid, in_ready, in_writes_rd, out_valid, out_ready;
  logic [W-1:0][AW-1:0] in_rs1, in_rs2, in_rd;
  logic [W-1:0][PW-1:0] out_prs1, out_prs2, out_prd, out_old_prd;
  logic [W-1:0][A-1:0][PW-1:0] out_rat_snapshot;
  logic [W-1:0][P-1:0] out_free_snapshot;
  logic [W-1:0] commit_free_valid, commit_map_valid;
  logic [W-1:0][PW-1:0] commit_free_tag, commit_map_new_prd;
  logic [W-1:0][AW-1:0] commit_map_arch_rd;
  logic [A-1:0][PW-1:0] rat_debug, committed_rat_debug;
  logic [P-1:0] free_debug, committed_free_bitmap_debug;
  int checks=0;
  always #5 clk=~clk;

  rename_unit #(.ARCH_REGS(A),.PHYS_REGS(P),.WIDTH(W)) dut(.*);

  task automatic check(input logic cond, input string msg);
    if (!cond) $fatal(1,"FAIL: %s",msg);
    checks++;
  endtask

  initial begin
    restore_rat='0; restore_free_bitmap='0; reclaim_bitmap='0;
    in_valid='0; in_rs1='0; in_rs2='0; in_rd='0; in_writes_rd='0; out_ready='0;
    commit_free_valid='0; commit_free_tag='0; commit_map_valid='0;
    commit_map_arch_rd='0; commit_map_new_prd='0;
    repeat(2) @(posedge clk); #1; rst_n=1;
    #1;
    check(rat_debug[5]==7'd5,"reset RAT identity mapping");
    check(free_debug[32] && !free_debug[31] && !free_debug[0],"reset free bitmap reserves architectural mappings and p0");

    // Dual-wide rename: lane 1 must observe lane 0's new mapping.
    in_valid=2'b11; in_rs1[0]=0; in_rs2[0]=0; in_rd[0]=5; in_writes_rd[0]=1;
    in_rs1[1]=5; in_rs2[1]=0; in_rd[1]=6; in_writes_rd[1]=1;
    out_ready=2'b11; #1;
    check(out_valid==2'b11 && in_ready==2'b11,"dual rename handshakes");
    check(out_prd[0]==7'd32 && out_prd[1]==7'd33,"oldest-first physical allocation");
    check(out_prs1[1]==7'd32,"same-cycle intra-bundle dependency forwarding");
    check(out_old_prd[0]==7'd5 && out_old_prd[1]==7'd6,"old physical destinations captured");
    @(posedge clk); #1;
    check(rat_debug[5]==7'd32 && rat_debug[6]==7'd33,"RAT updated after accepted dual rename");
    check(!free_debug[32] && !free_debug[33],"allocated tags removed from free list");

    // Commit mapping is distinct from speculative RAT.
    commit_map_valid=2'b01; commit_map_arch_rd[0]=5; commit_map_new_prd[0]=32;
    @(posedge clk); #1; commit_map_valid='0;
    check(committed_rat_debug[5]==7'd32,"committed RAT advances on commit map");

    // Restore checkpoint state and ensure x0 remains immutable.
    for (int r=0;r<A;r++) restore_rat[r]=PW'(r);
    restore_rat[5]=7'd40; restore_rat[0]=7'd9;
    restore_free_bitmap='0; restore_free_bitmap[40]=1'b0;
    restore_free_bitmap[41]=1'b1;
    recover=1; @(posedge clk); #1; recover=0;
    check(rat_debug[5]==7'd40 && rat_debug[0]==0,"recovery restores RAT and hardwires x0");
    check(free_debug[41] && !free_debug[0],"recovery restores free bitmap");

    // x0 destination must not allocate a physical register.
    in_valid=2'b01; in_rd[0]=0; in_writes_rd[0]=1; out_ready=2'b01;
    #1; check(out_valid[0] && out_prd[0]==0,"writes to x0 are treated as non-allocating");
    @(posedge clk); #1;
    check(rat_debug[0]==0,"x0 remains zero after rename");
    $display("PASS tb_rename_unit: %0d directed checks",checks);
    $finish;
  end
endmodule
