# Project Summary — Parallel-Prefix (Sklansky) Adder

**What it is.** A synthesizable, parameterized N-bit carry-propagate adder
implemented as a Sklansky parallel-prefix network. Default width 32 bits; verified
across N = 2…64.

**Why it matters.** Demonstrates the parallel-prefix technique — computing all
carries in `log2(N)` levels instead of rippling — using a single reusable cell and
a closed-form generation rule. The design is built by hand rather than inferred
from `+`, which is the entire learning objective.

**Reference.** Harris & Harris, *Digital Design and Computer Architecture*
(ARM Edition), §5.2.1, Figure 5.7, Eqs. 5.7–5.11. The Figure 5.7 network is
identified as Sklansky (log-depth, N/2 cells per level) and generalized to any
power-of-two width.

**Architecture.** Three purely combinational stages: bitwise precompute
(g/p/half-sum) → Sklansky prefix tree of `prefix_black_cell` instances → sum XOR.
No clock, no reset, no FSM. `cin` enters via a phantom column −1; `cout` is the
top-level group generate.

**Implementation.** Two SystemVerilog modules, lowRISC style, ~226 lines of RTL.
The tree is staged 2D arrays with each node driven exactly once (cell or
pass-through). An elaboration-time guard rejects non-power-of-two widths.

**Verification.** Exhaustive at N = 4 (512) and N = 8 (131,072); directed corners
+ 200k random at N = 32; negative test on the width guard. Golden reference is the
`+` operator (independent oracle). `-Wall` clean at six widths; assertions live
under `--assert`, zero violations. Three infrastructure bugs found and fixed
(inert assertions, untested guard, racing combinational assertion) — none in the
design.

**Key results.** N = 32: 80 black cells, ~288 gate-equivalents, critical path
≈ 12 gate-delays; ideal delay ~3× faster than carry-lookahead, ~8× faster than
ripple-carry.

**Documented future work.** Gray-cell propagate trimming (Ex. 5.5), pipelined
variant (Ex. 5.45d), selectable Brent-Kung / Kogge-Stone topologies,
`prim_assert` macros, subtraction/ALU wrapper.
