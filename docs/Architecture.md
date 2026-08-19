# Architecture — Parallel-Prefix (Sklansky) Adder

Reference: Harris & Harris, *Digital Design and Computer Architecture*
(ARM Edition), §5.2.1, Figure 5.7, Equations 5.7–5.11.

---

## 1. Overall Architecture

The adder is a **carry-propagate adder (CPA)**: the same black-box contract as a
ripple-carry or carry-lookahead adder — inputs `a`, `b`, `cin`; outputs `sum`,
`cout` — implemented as a parallel-prefix network for logarithmic delay.

The core insight (Eq. 5.8) is that the sum bit is trivial once the carry into
that column is known:

```
sum[i] = (a[i] ^ b[i]) ^ G_(i-1):-1
```

where `G_(i-1):-1` is the group-generate signal spanning all columns below `i`
(down to a phantom carry-in column −1). The whole design therefore reduces to
**computing every group-generate prefix as fast as possible**, which the Sklansky
tree does in `log2(N)` levels.

Three purely combinational stages, strictly feed-forward:

```
a, b, cin ──▶ [Stage 1: precompute] ──▶ [Stage 2: prefix tree] ──▶ [Stage 3: sum] ──▶ sum, cout
```

## 2. Datapath

### Stage 1 — Precompute (bitwise)

Per column, using the reference-literal definitions:

```
g_pre[i]    = a[i] & b[i]     // generate  (Eq. 5.2)
p_pre[i]    = a[i] | b[i]     // propagate (Eq. 5.2, OR form)
half_sum[i] = a[i] ^ b[i]     // carried to Stage 3
```

The propagate uses OR (`a|b`) exactly as the reference defines it. The half-sum
is a separate XOR. (An alternative shares one XOR for both propagate and
half-sum; see §5, Design Decisions.)

### Stage 2 — Prefix tree (Sklansky)

Group prefixes are held in two staged arrays indexed `[level][column]`:

```
g_tree[0..Levels][N-1:0]
p_tree[0..Levels][N-1:0]      Levels = log2(N)
```

**Seed row (level 0):** copy the bit-level g/p, then absorb `cin` at column 0 so
that column 0's prefix already spans down to the phantom −1 column:

```
g_tree[0][0] = g_pre[0] | (p_pre[0] & cin)   // = G_0:-1
p_tree[0][0] = 0                             // P_-1 = 0
g_tree[0][i>0] = g_pre[i],  p_tree[0][i>0] = p_pre[i]
```

**Cell levels 1..Levels:** each level combines group prefixes using the black
cell (Eqs. 5.9–5.10):

```
G_i:j = G_i:k | (P_i:k & G_k-1:j)
P_i:j = P_i:k & P_k-1:j
```

The output at column `i` after the final level is `G_i:-1`, the carry **out** of
column `i`.

### Stage 3 — Sum and carry-out

```
carry_into[0]   = cin
carry_into[i>0] = g_tree[Levels][i-1]    // = G_(i-1):-1
sum[i]          = half_sum[i] ^ carry_into[i]
cout            = g_tree[Levels][N-1]    // = G_(N-1):-1
```

`cout` is **not** computed separately — it is already present in the tree as the
top-level group generate.

## 3. Control Logic

**None.** This is a purely combinational function unit — no FSM, no sequencing,
no enables. A CPA has no state. This is the correct design: the block presents a
combinational function to whatever clocked datapath instantiates it.

## 4. Clocking and Reset

**None** in the baseline. No state to clock or reset. When instantiated in a
pipeline (e.g. a RISC-V EX stage), the surrounding stage owns the clock and the
adder sits between pipeline registers as combinational logic.

If throughput ever requires it, a pipelined variant would insert registers
between prefix-tree levels (Ex. 5.45d); those registers would use the standard
synchronous-reset convention.

## 5. Sklansky Topology and the Cell Schedule

Figure 5.7 is a **Sklansky (divide-and-conquer) network**, not Brent-Kung: it has
`log2(N)` cell-levels with `N/2` cells per level. (Brent-Kung uses `2·log2(N)−1`
levels with roughly `2N` cells; the reference's "`log2 N` levels" claim in
Eq. 5.11 only holds for Sklansky.)

**Generation rule.** At level `L` (1-indexed), block size = `2^L`. Within each
block based at `base`, the lower-boundary source column is
`k = base + 2^(L-1) − 1`, and every column `c` in
`[base + 2^(L-1) .. base + 2^L − 1]` instantiates a cell combining upper = `c`
with lower = `k`. This closed-form rule generalizes the exact Figure 5.7 network
to any power-of-two width.

Verified schedule for N = 16 (`target <- source`):

```
L1 (blk= 2):  1<-0  3<-2  5<-4  7<-6  9<-8  11<-10 13<-12 15<-14
L2 (blk= 4):  2<-1  3<-1  6<-5  7<-5  10<-9 11<-9  14<-13 15<-13
L3 (blk= 8):  4<-3  5<-3  6<-3  7<-3  12<-11 13<-11 14<-11 15<-11
L4 (blk=16):  8<-7  9<-7  10<-7 11<-7 12<-7  13<-7  14<-7  15<-7
```

## 6. Timing Considerations

Combinational delay (Eq. 5.11):

```
t_PA = t_pg + log2(N)·t_pg_prefix + t_xor
```

with `t_pg_prefix ≈ 2` gate-delays (the AND-OR in each black cell). For N = 32 at
100 ps/gate the ideal model gives ~1.2 ns — about 3× faster than carry-lookahead
and 8× faster than ripple-carry.

**Real-silicon caveat — fanout.** Sklansky achieves minimum depth *and* minimum
cell count, but its lower-boundary nodes drive up to `N/2` loads at the final
level. This high fanout requires buffering that the ideal gate-count model
ignores, so measured delay exceeds the log-depth prediction. This is Sklansky's
defining weakness and the reason Kogge-Stone (same depth, fanout of 2, more
cells) is often preferred on aggressive timing paths.

## 7. Important Design Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Width | Parameterized `N`, default 32 | Portfolio-reusable; matches RISC-V datapath |
| Topology | Sklansky (Figure 5.7) | Faithful to the reference; min depth + min cells |
| Propagate form | OR (`a\|b`), reference-literal | Matches the reference definition exactly |
| Cell as submodule | Yes (`prefix_black_cell`) | Regularity; independently unit-testable |
| Tree as staged arrays | `[level][column]`, feed-forward | Makes `log2(N)` depth explicit and acyclic |
| No `+` in RTL | Built the network by hand | The learning objective; `+` would let synthesis pick its own adder |
| Non-power-of-2 | Rejected at elaboration | Sklansky level count assumes power-of-two width |

### Why not just `assign {cout,sum} = a + b + cin;`?

In production that is the correct answer — synthesis selects an adder meeting the
timing constraint. Here the objective is to build and understand the prefix
network explicitly, so the operator is deliberately avoided in the design (it is
used only as the testbench's golden reference, where an independent oracle is
exactly what is wanted).

### Verilator UNOPTFLAT on the tree arrays

The staged arrays appear on both sides of level assignments (`g_tree[l]` from
`g_tree[l-1]`). Verilator analyses dependencies at whole-array granularity and
cannot prove per-element acyclicity, so it reports a false "circular
combinational logic" warning. The network is provably feed-forward (level `l`
reads only level `l-1`); the warning is waived with a scoped, justified pragma
rather than by restructuring the RTL.
