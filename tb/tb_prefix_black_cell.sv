// Copyright (c) 2026. Licensed under the Apache License, Version 2.0.
// SPDX-License-Identifier: Apache-2.0
//
// Exhaustive self-checking testbench for prefix_black_cell.
//
// The cell has four 1-bit inputs, so all 2^4 = 16 input combinations are
// swept exhaustively and checked against an independently computed reference.

module tb_prefix_black_cell;

  // DUT signals.
  logic g_upper, p_upper, g_lower, p_lower;
  logic g_out, p_out;

  // Reference (recomputed here, independent of the DUT's own expressions).
  logic exp_g, exp_p;

  int   errors;
  int   checks;

  prefix_black_cell u_dut (
    .g_upper_i(g_upper),
    .p_upper_i(p_upper),
    .g_lower_i(g_lower),
    .p_lower_i(p_lower),
    .g_o      (g_out),
    .p_o      (p_out)
  );

  // Check the current combinational outputs against the reference.
  task automatic check_outputs();
    exp_g = g_upper | (p_upper & g_lower);
    exp_p = p_upper & p_lower;
    checks++;
    if (g_out !== exp_g) begin
      errors++;
      $error("g_o mismatch: gu=%b pu=%b gl=%b pl=%b -> got %b exp %b",
             g_upper, p_upper, g_lower, p_lower, g_out, exp_g);
    end
    if (p_out !== exp_p) begin
      errors++;
      $error("p_o mismatch: gu=%b pu=%b gl=%b pl=%b -> got %b exp %b",
             g_upper, p_upper, g_lower, p_lower, p_out, exp_p);
    end
  endtask

  initial begin
    errors = 0;
    checks = 0;

    // Exhaustive sweep of all 16 input combinations.
    for (int v = 0; v < 16; v++) begin
      {g_upper, p_upper, g_lower, p_lower} = v[3:0];
      #1;  // allow combinational settle
      check_outputs();
    end

    $display("--------------------------------------------------");
    $display("prefix_black_cell: %0d checks, %0d errors", checks, errors);
    if (errors == 0) $display("RESULT: PASS");
    else             $display("RESULT: FAIL");
    $display("--------------------------------------------------");
    if (errors != 0) $fatal(1, "Testbench failed with %0d errors", errors);
    $finish;
  end

endmodule
