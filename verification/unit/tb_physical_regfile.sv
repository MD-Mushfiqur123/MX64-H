`timescale 1ns/1ps
module tb_physical_regfile;
  localparam int DEPTH=8, ARCH=4, TAG_W=3, READS=2, WRITES=2;
  logic clk=0, rst_n=0;
  logic [READS-1:0][TAG_W-1:0] raddr;
  logic [READS-1:0][63:0] rdata;
  logic [READS-1:0] rvalid;
  logic [WRITES-1:0] wen;
  logic [WRITES-1:0][TAG_W-1:0] waddr;
  logic [WRITES-1:0][63:0] wdata;
  integer checks=0;

  always #5 clk=~clk;
  physical_regfile #(.DEPTH(DEPTH), .ARCH_REGS(ARCH), .TAG_W(TAG_W),
    .READ_PORTS(READS), .WRITE_PORTS(WRITES)) dut(.*);

  task automatic tick;
    @(posedge clk); #1;
  endtask

  initial begin
    raddr='0; wen='0; waddr='0; wdata='0;
    repeat (2) tick();
    rst_n=1'b1; #1;
    raddr[0]=3'd0; raddr[1]=3'd3; #1;
    if (rvalid !== 2'b11 || rdata[0] !== 64'd0 || rdata[1] !== 64'd0)
      $fatal(1, "architectural registers must be valid and reset to zero");
    checks++;

    raddr[0]=3'd5; #1;
    if (rvalid[0] !== 1'b0) $fatal(1, "unallocated physical register must be invalid");
    checks++;

    // Two independent writes, with same-cycle forwarding to read ports.
    wen=2'b11; waddr[0]=3'd4; wdata[0]=64'h1111;
    waddr[1]=3'd5; wdata[1]=64'h2222;
    raddr[0]=3'd4; raddr[1]=3'd5; #1;
    if (rvalid !== 2'b11 || rdata[0] !== 64'h1111 || rdata[1] !== 64'h2222)
      $fatal(1, "same-cycle write-to-read forwarding failed");
    checks++;
    tick(); wen='0; #1;
    if (rvalid !== 2'b11 || rdata[0] !== 64'h1111 || rdata[1] !== 64'h2222)
      $fatal(1, "written values were not retained after clock edge");
    checks++;

    // A write to an architectural register updates its stored value.
    wen=2'b01; waddr[0]=3'd1; wdata[0]=64'hfeed_face_cafe_beef;
    raddr[0]=3'd1; #1;
    if (rdata[0] !== 64'hfeed_face_cafe_beef || !rvalid[0])
      $fatal(1, "architectural-register write forwarding failed");
    tick(); wen='0; #1;
    if (rdata[0] !== 64'hfeed_face_cafe_beef)
      $fatal(1, "architectural-register write did not persist");
    checks++;

    $display("PASS tb_physical_regfile: %0d directed checks", checks);
    $finish;
  end
endmodule
