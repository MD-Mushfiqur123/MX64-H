`timescale 1ns/1ps
module tb_branch_checkpoint_manager;
  localparam int ARCH=4, PHYS=8, PHYS_W=3, TAG_W=8, SEQ_W=8;
  localparam int WIDTH=2, CPS=4, ID_W=2, COUNT_W=3;
  logic clk=0, rst_n=0, flush_all=0;
  logic capture_valid=0, capture_ready;
  logic [ID_W-1:0] capture_id;
  logic [TAG_W-1:0] capture_rob_tag=0;
  logic [SEQ_W-1:0] capture_seq=0;
  logic [ARCH-1:0][PHYS_W-1:0] capture_rat='0;
  logic [PHYS-1:0] capture_free_bitmap='0;
  logic [WIDTH-1:0] commit_free_valid='0;
  logic [WIDTH-1:0][PHYS_W-1:0] commit_free_tag='0;
  logic [PHYS-1:0] reclaim_bitmap='0;
  logic resolve_valid=0;
  logic [TAG_W-1:0] resolve_rob_tag=0;
  logic resolve_mispredict=0, resolve_tag_live=0, resolve_found;
  logic recover_valid;
  logic [TAG_W-1:0] recover_rob_tag;
  logic [SEQ_W-1:0] recover_seq;
  logic [ARCH-1:0][PHYS_W-1:0] restore_rat;
  logic [PHYS-1:0] restore_free_bitmap;
  logic [COUNT_W-1:0] checkpoint_count;
  integer checks=0;

  always #5 clk=~clk;
  branch_checkpoint_manager #(.ARCH_REGS(ARCH),.PHYS_REGS(PHYS),
    .PHYS_W(PHYS_W),.ROB_TAG_W(TAG_W),.SEQ_W(SEQ_W),.WIDTH(WIDTH),
    .NUM_CHECKPOINTS(CPS),.ID_W(ID_W),.COUNT_W(COUNT_W)) dut(.*);

  task automatic tick; @(posedge clk); #1; endtask
  task automatic capture(input logic [TAG_W-1:0] tag,
                         input logic [SEQ_W-1:0] seq,
                         input logic [ARCH-1:0][PHYS_W-1:0] rat,
                         input logic [PHYS-1:0] free_map);
    capture_valid=1; capture_rob_tag=tag; capture_seq=seq;
    capture_rat=rat; capture_free_bitmap=free_map; #1;
    if (!capture_ready) $fatal(1,"checkpoint capture not ready");
    tick(); capture_valid=0;
  endtask

  initial begin
    repeat(2) tick(); rst_n=1; #1;
    if (checkpoint_count != 0) $fatal(1,"checkpoint reset count incorrect");
    checks++;

    capture(8'h11,8'h21,{3'd3,3'd2,3'd1,3'd0},8'b0000_0010);
    if (checkpoint_count != 1) $fatal(1,"first checkpoint capture count");
    checks++;
    capture(8'h22,8'h42,{3'd7,3'd6,3'd5,3'd4},8'b0000_1000);
    if (checkpoint_count != 2) $fatal(1,"second checkpoint capture count");
    checks++;

    // A correct resolution removes only the matching checkpoint. The younger
    // checkpoint remains live and retains its original snapshot.
    resolve_valid=1; resolve_rob_tag=8'h11;
    resolve_mispredict=0; resolve_tag_live=1; #1;
    if (!resolve_found || recover_valid) $fatal(1,"correct resolution handshake");
    tick(); resolve_valid=0; resolve_tag_live=0;
    if (checkpoint_count != 1) $fatal(1,"correct resolution removed wrong count");
    checks++;

    // Capture a younger branch and merge a retirement reclaim into all
    // snapshots. Recovery of the older remaining branch must preserve it.
    capture(8'h33,8'h63,{3'd2,3'd4,3'd6,3'd1},8'b0000_0001);
    reclaim_bitmap=8'b0010_0000; tick(); reclaim_bitmap='0;
    resolve_valid=1; resolve_rob_tag=8'h22;
    resolve_mispredict=1; resolve_tag_live=1; #1;
    if (!resolve_found || !recover_valid) $fatal(1,"mispredict recovery not asserted");
    if (recover_rob_tag != 8'h22 || recover_seq != 8'h42)
      $fatal(1,"recovery identity/sequence mismatch");
    if (restore_rat !== {3'd7,3'd6,3'd5,3'd4})
      $fatal(1,"recovery RAT snapshot mismatch");
    if (!restore_free_bitmap[5] || !restore_free_bitmap[3])
      $fatal(1,"reclaim merge or original free bitmap lost");
    checks++;
    tick(); resolve_valid=0; resolve_tag_live=0;
    if (checkpoint_count != 0) $fatal(1,"mispredict did not discard branch and younger checkpoints");
    checks++;

    // A stale/non-live resolution must not trigger recovery or alter state.
    resolve_valid=1; resolve_rob_tag=8'h22;
    resolve_mispredict=1; resolve_tag_live=0; #1;
    if (recover_valid) $fatal(1,"stale ROB tag incorrectly triggered recovery");
    tick(); resolve_valid=0;
    if (checkpoint_count != 0) $fatal(1,"stale resolution changed checkpoint count");
    checks++;

    // Global flush clears all remaining checkpoints.
    capture(8'h44,8'h74,{3'd0,3'd1,3'd2,3'd3},8'b0000_0100);
    flush_all=1; tick(); flush_all=0;
    if (checkpoint_count != 0) $fatal(1,"flush_all did not clear checkpoints");
    checks++;

    $display("PASS tb_branch_checkpoint_manager: %0d directed checks",checks);
    $finish;
  end
endmodule
