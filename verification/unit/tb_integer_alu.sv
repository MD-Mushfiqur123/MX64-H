`timescale 1ns/1ps
module tb_integer_alu;
  import mx64_pkg::*;
  logic [63:0] a, b, result;
  logic [4:0] op;
  logic zero, signed_lt, unsigned_lt;
  integer checks = 0;

  integer_alu dut(.a, .b, .op, .result, .zero, .signed_lt, .unsigned_lt);

  task automatic check(input logic [4:0] test_op,
                       input logic [63:0] lhs,
                       input logic [63:0] rhs,
                       input logic [63:0] expected,
                       input string label);
    op = test_op; a = lhs; b = rhs; #1;
    if (result !== expected)
      $fatal(1, "ALU %s failed: got %h expected %h", label, result, expected);
    if (zero !== (expected == 0))
      $fatal(1, "ALU zero flag failed for %s", label);
    checks++;
  endtask

  initial begin
    a='0; b='0; op='0; #1;
    check(ALU_ADD, 64'd7, 64'd9, 64'd16, "add");
    check(ALU_ADD, 64'hffff_ffff_ffff_ffff, 64'd1, 64'd0, "add-wrap");
    check(ALU_SUB, 64'd3, 64'd5, 64'hffff_ffff_ffff_fffe, "sub-wrap");
    check(ALU_AND, 64'hf0f0, 64'h0ff0, 64'h00f0, "and");
    check(ALU_OR,  64'hf000, 64'h000f, 64'hf00f, "or");
    check(ALU_XOR, 64'hffff, 64'h0ff0, 64'hf00f, "xor");
    check(ALU_NOT, 64'h0, 64'h0, 64'hffff_ffff_ffff_ffff, "not");
    check(ALU_SLL, 64'd1, 64'd63, 64'h8000_0000_0000_0000, "sll");
    check(ALU_SRL, 64'h8000_0000_0000_0000, 64'd63, 64'd1, "srl");
    check(ALU_SRA, 64'h8000_0000_0000_0000, 64'd63, 64'hffff_ffff_ffff_ffff, "sra");
    check(ALU_SLT, 64'hffff_ffff_ffff_ffff, 64'd1, 64'd1, "slt-negative");
    check(ALU_SLTU, 64'hffff_ffff_ffff_ffff, 64'd1, 64'd0, "sltu");
    check(ALU_PASS, 64'h1234_5678_9abc_def0, 64'd0, 64'h1234_5678_9abc_def0, "pass");
    check(5'd31, 64'd1, 64'd2, 64'd0, "illegal-op-default");
    a=64'hffff_ffff_ffff_ffff; b=64'd1; #1;
    if (signed_lt !== 1'b1 || unsigned_lt !== 1'b0)
      $fatal(1, "signed/unsigned comparison flags are incorrect");
    checks++;
    $display("PASS tb_integer_alu: %0d directed checks", checks);
    $finish;
  end
endmodule
