`timescale 1ns/1ps
module tb_issue_queue;
  import mx64_pkg::*;
  localparam int D=8, W=2, WW=2;
  logic clk=0, rst_n=0, flush=0, recover_valid=0;
  logic [31:0] recover_seq=0;
  logic [W-1:0] enq_valid, enq_ready;
  issue_uop_t enq_uop [0:W-1];
  logic [WW-1:0] wakeup_valid;
  logic [WW-1:0][6:0] wakeup_tag;
  logic [WW-1:0][63:0] wakeup_data;
  logic [W-1:0] issue_valid, issue_ready;
  issue_uop_t issue_uop [0:W-1];
  logic [2*W-1:0] ref_acquire_valid;
  logic [2*W-1:0][6:0] ref_acquire_tag;
  logic [2*D-1:0] ref_release_valid;
  logic [2*D-1:0][6:0] ref_release_tag;
  logic [$clog2(D+1)-1:0] occupancy;
  logic full, empty;
  int checks=0;

  always #5 clk=~clk;
  issue_queue #(.DEPTH(D),.WIDTH(W),.WAKEUP_WIDTH(WW)) dut(.*);

  task automatic check(input logic cond, input string msg);
    if (!cond) $fatal(1,"FAIL: %s",msg);
    checks++;
  endtask

  task automatic clear_inputs;
    enq_valid='0; issue_ready='0; wakeup_valid='0;
    wakeup_tag='0; wakeup_data='0;
    for (int k=0;k<W;k++) enq_uop[k]='0;
  endtask

  task automatic make_uop(input int slot, input logic [31:0] seq,
                          input logic r1, input logic r2,
                          input logic [6:0] t1, input logic [6:0] t2);
    enq_uop[slot]='0;
    enq_uop[slot].valid=1'b1;
    enq_uop[slot].seq_num=seq;
    enq_uop[slot].src1_ready=r1;
    enq_uop[slot].src2_ready=r2;
    enq_uop[slot].src1_tag=t1;
    enq_uop[slot].src2_tag=t2;
    enq_uop[slot].src1_value=64'(seq);
    enq_uop[slot].src2_value=64'(seq+1);
  endtask

  initial begin
    clear_inputs();
    repeat(2) @(posedge clk);
    #1 rst_n=1;
    #1;
    check(empty && occupancy==0 && !full,"reset starts empty");

    // Two ready operations enter together and preserve age order.
    enq_valid=2'b11;
    make_uop(0,32'd10,1,1,7'd1,7'd2);
    make_uop(1,32'd20,1,1,7'd3,7'd4);
    #1;
    check(enq_ready==2'b11,"dual enqueue ready");
    check(ref_acquire_valid==0,"ready operands do not acquire references");
    @(posedge clk); #1; clear_inputs();
    check(occupancy==2 && !empty,"dual enqueue updates occupancy");

    issue_ready=2'b11; #1;
    check(issue_valid==2'b11,"two ready entries issue together");
    check(issue_uop[0].seq_num==10 && issue_uop[1].seq_num==20,
          "dual issue selects oldest entries in order");
    @(posedge clk); #1; clear_inputs();
    check(empty && occupancy==0,"dual issue removes both entries");

    // Unresolved operand is reference-counted and wakes up in the same cycle.
    enq_valid=2'b01;
    make_uop(0,32'd30,0,1,7'd9,7'd2);
    #1;
    check(ref_acquire_valid[0] && ref_acquire_tag[0]==7'd9,
          "enqueue acquires unresolved source reference");
    @(posedge clk); #1; clear_inputs();
    check(occupancy==1,"single enqueue occupies one entry");

    wakeup_valid=2'b01; wakeup_tag[0]=7'd9;
    wakeup_data[0]=64'h1234_5678;
    issue_ready=2'b01; #1;
    check(issue_valid[0] && issue_uop[0].src1_ready &&
          issue_uop[0].src1_value==64'h1234_5678,
          "same-cycle wakeup makes operand issuable with broadcast value");
    check(ref_release_valid[0] && ref_release_tag[0]==7'd9,
          "wakeup releases unresolved source reference");
    @(posedge clk); #1; clear_inputs();
    check(empty,"woken entry issues and is removed");

    // Recovery retains the resolving branch/older entry and kills younger work.
    enq_valid=2'b11;
    make_uop(0,32'd40,1,1,7'd1,7'd2);
    make_uop(1,32'd50,1,1,7'd3,7'd4);
    @(posedge clk); #1; clear_inputs();
    check(occupancy==2,"recovery scenario enqueued");
    recover_valid=1; recover_seq=32'd40; #1;
    check(ref_release_valid==0,"ready operands need no recovery reference release");
    @(posedge clk); #1; recover_valid=0;
    check(occupancy==1,"recovery removes only younger entry");
    issue_ready=2'b01; #1;
    check(issue_valid[0] && issue_uop[0].seq_num==40,
          "older surviving entry remains issuable after recovery");
    @(posedge clk); #1; clear_inputs();
    check(empty,"surviving entry retires from issue queue");

    // Full flush clears all resident entries.
    enq_valid=2'b11;
    make_uop(0,32'd60,1,1,7'd1,7'd2);
    make_uop(1,32'd70,1,1,7'd3,7'd4);
    @(posedge clk); #1; clear_inputs();
    check(occupancy==2,"flush scenario enqueued");
    flush=1; #1;
    check(!issue_valid[0] && !issue_valid[1],"flush suppresses issue");
    @(posedge clk); #1; flush=0;
    check(empty && occupancy==0,"flush clears queue occupancy");
    $display("PASS tb_issue_queue: %0d directed checks",checks);
    $finish;
  end
endmodule
