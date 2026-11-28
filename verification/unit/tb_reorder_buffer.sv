`timescale 1ns/1ps
module tb_reorder_buffer;
  localparam int DEPTH=8, WIDTH=2, TAG_W=$clog2(DEPTH), GEN_W=16, FULL_TAG_W=TAG_W+GEN_W;
  logic clk=0, rst_n=0, flush=0;
  logic tag_query_valid=0;
  logic [FULL_TAG_W-1:0] tag_query_tag='0;
  logic tag_query_found;
  logic recover_valid=0;
  logic [FULL_TAG_W-1:0] recover_tag='0;
  logic recover_found;
  logic [WIDTH-1:0] alloc_valid='0, alloc_ready;
  logic [WIDTH-1:0][FULL_TAG_W-1:0] alloc_tag;
  logic [WIDTH-1:0][63:0] alloc_pc='0;
  logic [WIDTH-1:0][4:0] alloc_rd='0;
  logic [WIDTH-1:0][6:0] alloc_kind='0, alloc_prd='0, alloc_old_prd='0;
  logic [WIDTH-1:0] alloc_exception='0;
  logic [WIDTH-1:0][3:0] alloc_exception_code='0;
  logic [WIDTH-1:0][63:0] alloc_exception_value='0;
  logic [WIDTH-1:0] complete_valid='0;
  logic [WIDTH-1:0][FULL_TAG_W-1:0] complete_tag='0;
  logic [WIDTH-1:0][63:0] complete_value='0;
  logic [WIDTH-1:0] complete_exception='0;
  logic [WIDTH-1:0][3:0] complete_exception_code='0;
  logic [WIDTH-1:0][63:0] complete_exception_value='0;
  logic [WIDTH-1:0] retire_valid, retire_ready='0;
  logic [WIDTH-1:0][FULL_TAG_W-1:0] retire_tag;
  logic [WIDTH-1:0][63:0] retire_pc;
  logic [WIDTH-1:0][4:0] retire_rd;
  logic [WIDTH-1:0][6:0] retire_kind, retire_prd, retire_old_prd;
  logic [WIDTH-1:0][63:0] retire_value;
  logic [WIDTH-1:0] retire_exception;
  logic [WIDTH-1:0][3:0] retire_exception_code;
  logic [WIDTH-1:0][63:0] retire_exception_value;
  logic full, empty;
  logic [$clog2(DEPTH+1)-1:0] occupancy;
  logic [FULL_TAG_W-1:0] tag0, tag1, tag2;
  integer checks=0;

  always #5 clk=~clk;
  reorder_buffer #(.DEPTH(DEPTH),.WIDTH(WIDTH),.COMPLETE_WIDTH(WIDTH),
    .TAG_W(TAG_W),.GEN_W(GEN_W),.FULL_TAG_W(FULL_TAG_W)) dut(.*);

  task automatic tick; @(posedge clk); #1; endtask
  task automatic clear_completion;
    complete_valid='0; complete_tag='0; complete_value='0;
    complete_exception='0; complete_exception_code='0; complete_exception_value='0;
  endtask

  initial begin
    repeat(2) tick();
    rst_n=1; #1;
    if (!empty || occupancy != 0) $fatal(1,"ROB reset state incorrect");
    checks++;

    // Allocate two instructions in one cycle and retain their full epoch tags.
    alloc_valid=2'b11;
    alloc_pc[0]=64'h1000; alloc_pc[1]=64'h1004;
    alloc_rd[0]=5'd1; alloc_rd[1]=5'd2;
    #1;
    if (alloc_ready !== 2'b11) $fatal(1,"ROB failed dual allocation ready");
    tag0=alloc_tag[0]; tag1=alloc_tag[1];
    tick(); alloc_valid='0;
    if (occupancy != 2) $fatal(1,"ROB occupancy after dual allocation");
    checks++;

    // Allocate a younger third instruction.
    alloc_valid=2'b01; alloc_pc[0]=64'h1008; alloc_rd[0]=5'd3; #1;
    if (!alloc_ready[0]) $fatal(1,"ROB failed single allocation");
    tag2=alloc_tag[0]; tick(); alloc_valid='0;
    if (occupancy != 3) $fatal(1,"ROB occupancy after third allocation");
    checks++;

    // Query and selectively recover at the second instruction. First and
    // branch entries survive; only the younger third entry is invalidated.
    tag_query_valid=1; tag_query_tag=tag1; #1;
    if (!tag_query_found) $fatal(1,"ROB full-tag query failed for live branch");
    checks++;
    tag_query_tag=tag2; #1;
    if (!tag_query_found) $fatal(1,"ROB full-tag query failed for younger entry");
    recover_valid=1; recover_tag=tag1; #1;
    if (!recover_found) $fatal(1,"ROB did not find recovery tag");
    tick(); recover_valid=0; tag_query_valid=0;
    if (occupancy != 2) $fatal(1,"ROB recovery did not preserve older+branch entries");
    checks++;

    // Complete the two survivors. A stale completion for killed tag2 is
    // presented simultaneously and must not recreate the removed entry.
    complete_valid=2'b11;
    complete_tag[0]=tag0; complete_value[0]=64'hA0;
    complete_tag[1]=tag1; complete_value[1]=64'hB1;
    tick(); clear_completion();
    complete_valid=2'b01; complete_tag[0]=tag2; complete_value[0]=64'hDEAD;
    tick(); clear_completion();
    if (occupancy != 2) $fatal(1,"stale completion changed ROB occupancy");
    checks++;

    // Retirement is in order and carries the completion values.
    retire_ready=2'b11; #1;
    if (retire_valid !== 2'b11 || retire_tag[0] !== tag0 || retire_tag[1] !== tag1)
      $fatal(1,"ROB did not expose surviving entries in program order");
    if (retire_value[0] !== 64'hA0 || retire_value[1] !== 64'hB1)
      $fatal(1,"ROB completion data mismatch at retirement");
    tick(); retire_ready='0;
    if (!empty || occupancy != 0) $fatal(1,"ROB did not retire both surviving entries");
    checks++;

    $display("PASS tb_reorder_buffer: %0d directed checks",checks);
    $finish;
  end
endmodule
