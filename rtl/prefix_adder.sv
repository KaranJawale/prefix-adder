// Copyright (c) 2026. Licensed under the Apache License, Version 2.0.
// SPDX-License-Identifier: Apache-2.0
//
// Parameterized parallel-prefix (carry-propagate) adder.
//
// Computes  {cout_o, sum_o} = a_i + b_i + cin_i  for N-bit operands, where N is
// a power of two. The carry network is a Sklansky (divide-and-conquer) prefix
// tree with log2(N) levels, giving delay that grows logarithmically with N.
//
// Reference: Harris & Harris, "Digital Design and Computer Architecture"
// (ARM Edition), Section 5.2.1, Figure 5.7, Equations 5.7-5.11. The topology of
// Figure 5.7 is the Sklansky network (log2(N) levels, N/2 cells per level); this
// module generalizes that exact structure to any power-of-two N.
//
// Structure (three purely combinational stages, no clock, no reset):
//
//   Stage 1  Precompute per-bit generate/propagate and half-sum:
//              g[i]  = a[i] & b[i]                       (Eq. 5.2 generate)
//              p[i]  = a[i] | b[i]   (reference-literal)  (Eq. 5.2 propagate)
//              hs[i] = a[i] ^ b[i]                        (half-sum for Stage 3)
//
//   Stage 2  Prefix tree: seed column 0 with cin_i, then combine group
//            prefixes through log2(N) levels of prefix_black_cell instances
//            (Eqs. 5.9-5.10). The result at column i is the group generate
//            G_i:-1, which is exactly the carry OUT of column i.
//
//   Stage 3  Sum:  sum_o[i] = hs[i] ^ carry_into_i          (Eq. 5.8)
//            where carry_into_0 = cin_i and carry_into_i = G_(i-1):-1.
//            cout_o = G_(N-1):-1.
//
// -----------------------------------------------------------------------------
// Sklansky cell schedule (target_column <- lower_boundary_source), N=16 example.
// At level L (1-indexed): block size = 2^L, and within each block based at
// 'base' the lower-boundary source is k = base + 2^(L-1) - 1; every column c in
// [base + 2^(L-1) .. base + 2^L - 1] instantiates a cell combining upper=c with
// lower=k. Verified by exhaustive (N<=8) and random (N=16,32) simulation.
//
//   L1 (blk= 2):  1<-0  3<-2  5<-4  7<-6  9<-8  11<-10 13<-12 15<-14
//   L2 (blk= 4):  2<-1  3<-1  6<-5  7<-5  10<-9 11<-9  14<-13 15<-13
//   L3 (blk= 8):  4<-3  5<-3  6<-3  7<-3  12<-11 13<-11 14<-11 15<-11
//   L4 (blk=16):  8<-7  9<-7  10<-7 11<-7 12<-7  13<-7  14<-7  15<-7
// -----------------------------------------------------------------------------

module prefix_adder #(
  parameter int unsigned N = 32
) (
  input  logic [N-1:0] a_i,
  input  logic [N-1:0] b_i,
  input  logic         cin_i,
  output logic [N-1:0] sum_o,
  output logic         cout_o
);

  // Number of prefix-tree levels.
  localparam int unsigned Levels = $clog2(N);

  // ---------------------------------------------------------------------------
  // Stage 1: bitwise precompute.
  // ---------------------------------------------------------------------------
  logic [N-1:0] g_pre;    // bit-level generate  g[i] = a[i] & b[i]
  logic [N-1:0] p_pre;    // bit-level propagate p[i] = a[i] | b[i]
  logic [N-1:0] half_sum; // half-sum            hs[i] = a[i] ^ b[i]

  assign g_pre    = a_i & b_i;
  assign p_pre    = a_i | b_i;
  assign half_sum = a_i ^ b_i;

  // ---------------------------------------------------------------------------
  // Stage 2: prefix tree.
  // g_tree[l][c] / p_tree[l][c] hold the group generate/propagate at column c
  // after level l. Row 0 is the seed row; rows 1..Levels are the cell levels.
  // ---------------------------------------------------------------------------
  // The prefix tree is strictly feed-forward: level l is a function of level
  // l-1 only, so the network is acyclic by construction. Verilator's scheduler
  // analyses dependencies at whole-array granularity and cannot prove this per
  // element, raising a false UNOPTFLAT "circular logic" warning; it is waived
  // here. The top-level group propagate p_tree[Levels] has no consumer in a
  // carry-propagate adder (only the group generate feeds the carries), so its
  // MSB slice is intentionally unused; the uniform cell structure is retained
  // to match Figure 5.7 exactly.
  /* verilator lint_off UNOPTFLAT */
  /* verilator lint_off UNUSEDSIGNAL */
  logic [Levels:0][N-1:0] g_tree;
  logic [Levels:0][N-1:0] p_tree;
  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNOPTFLAT */

  // Seed row (level 0). Column 0 absorbs cin_i so that its prefix already spans
  // down to the phantom carry-in column (-1): G_0:-1 = g0 | (p0 & cin).
  // The propagate across the -1 boundary is 0 (P_-1 = 0), so p_tree[0][0] = 0.
  //
  // Writing every column and then overriding column 0 is safe here because it
  // all happens inside a SINGLE always_comb: the block executes atomically with
  // last-write-wins, every element is assigned on every pass (so no latch), and
  // there is exactly one driver for the row. This is NOT the same as the
  // "default-then-override" hazard avoided in the cell levels below, where a
  // default assign plus a separate generate-instance driver on the same net
  // would create two structural drivers (a multiple-driver error).
  always_comb begin
    for (int unsigned c = 0; c < N; c++) begin
      g_tree[0][c] = g_pre[c];
      p_tree[0][c] = p_pre[c];
    end
    g_tree[0][0] = g_pre[0] | (p_pre[0] & cin_i);
    p_tree[0][0] = 1'b0;
  end

  // Cell levels 1..Levels. For each level and column, decide at elaboration time
  // whether the column is a cell target; if so instantiate a black cell, else
  // pass the previous level's prefix through. Each node is driven exactly once.
  for (genvar l = 1; l <= int'(Levels); l++) begin : gen_level
    localparam int unsigned Blk  = (1 << l);        // block size at this level
    localparam int unsigned Half = (1 << (l - 1));  // lower-half width

    for (genvar c = 0; c < int'(N); c++) begin : gen_col
      // Position of column c within its block, and the block's lower-boundary
      // source column k = base + Half - 1.
      localparam int unsigned Base  = (c / Blk) * Blk;
      localparam int unsigned Pos   = c - Base;
      localparam int unsigned KSrc  = Base + Half - 1;
      // Column c is a cell target iff it lies in the upper half of its block.
      localparam bit IsTarget = (Pos >= Half);

      if (IsTarget) begin : gen_cell
        // In a Sklansky network the lower-boundary node KSrc drives every column
        // in the upper half of its block, so its fanout grows up to N/2 at the
        // final level. This high fanout is the network's main weakness and is the
        // reason real-silicon delay exceeds the ideal log2(N) model of Eq. 5.11
        // (buffering the high-fanout nets adds delay a gate-count model ignores).
        prefix_black_cell u_cell (
          .g_upper_i(g_tree[l-1][c]),      // upper sub-block = column c
          .p_upper_i(p_tree[l-1][c]),
          .g_lower_i(g_tree[l-1][KSrc]),   // lower sub-block = boundary source k
          .p_lower_i(p_tree[l-1][KSrc]),
          .g_o      (g_tree[l][c]),
          .p_o      (p_tree[l][c])
        );
      end else begin : gen_pass
        // Pass-through: prefix unchanged at this level.
        assign g_tree[l][c] = g_tree[l-1][c];
        assign p_tree[l][c] = p_tree[l-1][c];
      end
    end
  end

  // ---------------------------------------------------------------------------
  // Stage 3: sum and carry-out.
  // carry_into[i] is the carry entering column i: cin_i for i==0, else the group
  // generate of columns (i-1):-1, i.e. the final-level prefix at column i-1.
  // ---------------------------------------------------------------------------
  logic [N-1:0] carry_into;

  always_comb begin
    carry_into[0] = cin_i;
    for (int unsigned i = 1; i < N; i++) begin
      carry_into[i] = g_tree[Levels][i-1];
    end
  end

  assign sum_o  = half_sum ^ carry_into;
  assign cout_o = g_tree[Levels][N-1];

`ifndef SYNTHESIS
  // Elaboration-time guard: N must be a power of two for the Sklansky structure
  // (and the log2(N) level count) to be correct.
  initial begin
    assert ((N >= 2) && ((N & (N - 1)) == 0))
      else $fatal(1, "prefix_adder: N (%0d) must be a power of two >= 2", N);
  end
`endif

endmodule
