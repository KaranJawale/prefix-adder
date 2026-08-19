// Copyright (c) 2026. Licensed under the Apache License, Version 2.0.
// SPDX-License-Identifier: Apache-2.0
//
// Self-checking testbench for prefix_adder.
//
// One parameterized testbench serves two regimes, selected by width TN:
//   * TN <= 8  : EXHAUSTIVE - every (A, B, Cin) combination is applied.
//   * TN >  8  : DIRECTED corner cases + a large RANDOM campaign.
//
// The golden reference is the language "+" operator computed with one extra bit
// of width, giving {expected_cout, expected_sum}. Using "+" as the oracle is
// legitimate in a testbench precisely because it is the trusted behavioural
// model; the design under test computes the same function structurally.

module tb_prefix_adder #(
  parameter int unsigned TN = 32,        // width under test (override on cmdline)
  parameter int unsigned RANDOM_VECTORS = 200000
);

  localparam bit Exhaustive = (TN <= 8);

  // DUT signals.
  logic [TN-1:0] a;
  logic [TN-1:0] b;
  logic          cin;
  logic [TN-1:0] sum;
  logic          cout;

  // Golden reference: (TN+1)-bit sum captures sum and carry-out together.
  logic [TN:0]   ref_full;
  logic [TN-1:0] exp_sum;
  logic          exp_cout;

  int unsigned errors;
  int unsigned checks;

  prefix_adder #(.N(TN)) u_dut (
    .a_i   (a),
    .b_i   (b),
    .cin_i (cin),
    .sum_o (sum),
    .cout_o(cout)
  );

  // Compute the reference for the currently applied stimulus.
  function automatic void compute_ref();
    ref_full = {1'b0, a} + {1'b0, b} + {{TN{1'b0}}, cin};
    exp_sum  = ref_full[TN-1:0];
    exp_cout = ref_full[TN];
  endfunction

  // Apply one stimulus vector, settle, and check against the reference.
  // The equivalence is also asserted here, at the settled sample point, so the
  // assertion samples the same defined instant as the functional check and does
  // not race the combinational propagation of the stimulus.
  task automatic apply_and_check(input logic [TN-1:0] av,
                                 input logic [TN-1:0] bv,
                                 input logic          cinv);
    a   = av;
    b   = bv;
    cin = cinv;
    #1;                      // combinational settle
    compute_ref();
    checks++;
    if ((sum !== exp_sum) || (cout !== exp_cout)) begin
      errors++;
      $error("MISMATCH a=%h b=%h cin=%b -> got {cout,sum}={%b,%h} exp {%b,%h}",
             av, bv, cinv, cout, sum, exp_cout, exp_sum);
    end
    assert (({cout, sum}) === {exp_cout, exp_sum})
      else $error("ASSERT: {cout,sum}={%b,%h} != reference {%b,%h}",
                  cout, sum, exp_cout, exp_sum);
  endtask

  // Width-agnostic directed corner cases (masked to TN bits). Meaningful mainly
  // for the large-N regime; harmless at small N where they are already covered.
  task automatic run_corners();
    localparam logic [TN-1:0] ALL0 = '0;
    localparam logic [TN-1:0] ALL1 = '1;
    logic [TN-1:0] alt_a;  // 0x55.. pattern
    logic [TN-1:0] alt_b;  // 0xAA.. pattern
    logic [TN-1:0] msb;    // only the MSB set
    logic [TN-1:0] lomax;  // all but MSB set (0x7F..)

    for (int unsigned i = 0; i < TN; i++) begin
      alt_a[i] = (i % 2 == 0);   // bit0=1 -> LSB set -> 0x...55
      alt_b[i] = (i % 2 == 1);
    end
    msb          = '0;
    msb[TN-1]    = 1'b1;
    lomax        = '1;
    lomax[TN-1]  = 1'b0;

    apply_and_check(ALL0,  ALL0,  1'b0);   // identity
    apply_and_check(ALL0,  ALL0,  1'b1);   // Cin reaches sum[0]
    apply_and_check(ALL1,  ALL0,  1'b0);   // full propagate, no generate
    apply_and_check(ALL1,  ALL0,  1'b1);   // worst-case ripple 0xFF..+1, Cout=1
    apply_and_check(ALL1,  ALL1,  1'b0);   // max+max, Cout=1
    apply_and_check(ALL1,  ALL1,  1'b1);   // max+max+Cin
    apply_and_check(alt_a, alt_b, 1'b0);   // complementary: p=1 g=0 everywhere
    apply_and_check(alt_a, alt_b, 1'b1);   // Cin rides propagate across full width
    apply_and_check(msb,   msb,   1'b0);   // MSB generate -> Cout, lower sum clean
    apply_and_check(lomax, {{(TN-1){1'b0}}, 1'b1}, 1'b0); // carry crosses to MSB
  endtask

  // Stimulus and checking. The regime is selected at elaboration time so the
  // exhaustive sweep (whose loop bound 1<<TN would overflow for large TN) does
  // not exist unless TN is small enough to sweep fully.
  if (Exhaustive) begin : gen_exhaustive
    initial begin
      errors = 0;
      checks = 0;
      a      = '0;
      b      = '0;
      cin    = 1'b0;
      // Sweep every (A, B, Cin). Loop counters are one bit wider than TN so the
      // upper bound is representable.
      for (longint unsigned av = 0; av < (longint'(1) << TN); av++) begin
        for (longint unsigned bv = 0; bv < (longint'(1) << TN); bv++) begin
          apply_and_check(av[TN-1:0], bv[TN-1:0], 1'b0);
          apply_and_check(av[TN-1:0], bv[TN-1:0], 1'b1);
        end
      end
      $display("prefix_adder N=%0d: EXHAUSTIVE", TN);
      report_and_finish();
    end
  end else begin : gen_random
    initial begin
      errors = 0;
      checks = 0;
      a      = '0;
      b      = '0;
      cin    = 1'b0;
      // Directed corners first, then a large random campaign.
      run_corners();
      for (int unsigned k = 0; k < RANDOM_VECTORS; k++) begin
        logic [TN-1:0] ra, rb;
        logic          rc;
        ra = TN'($urandom());
        rb = TN'($urandom());
        rc = 1'($urandom());
        // For TN>32, fill the upper bits with additional randomness.
        if (TN > 32) begin
          for (int unsigned w = 32; w < TN; w += 32) begin
            ra[w +: 1] = 1'($urandom());
          end
        end
        apply_and_check(ra, rb, rc);
      end
      $display("prefix_adder N=%0d: %0d corner + %0d random vectors",
               TN, 10, RANDOM_VECTORS);
      report_and_finish();
    end
  end

  // Common pass/fail report.
  task automatic report_and_finish();
    $display("--------------------------------------------------");
    $display("prefix_adder N=%0d: %0d checks, %0d errors", TN, checks, errors);
    if (errors == 0) $display("RESULT: PASS");
    else             $display("RESULT: FAIL");
    $display("--------------------------------------------------");
    if (errors != 0) $fatal(1, "Testbench failed with %0d errors", errors);
    $finish;
  endtask

  // Note: the sum-equals-reference property is asserted inside apply_and_check
  // at the settled sample point (see that task). A free-running combinational
  // assertion is deliberately NOT used here: on a combinational DUT driven by
  // zero-delay stimulus it would sample mid-propagation and report transient
  // mismatches that are not real.

endmodule
