# Design Q&A — Parallel-Prefix Adder

Design rationale and tradeoffs for this project, in question-and-answer form. Each
item captures a decision or property of the design and the reasoning behind it.

---

## Core Concepts to Own

**Why prefix adders exist.** A ripple-carry adder's delay grows linearly with
width because the carry propagates through every bit. A prefix adder computes all
carries in `log2(N)` levels using a prefix tree, so delay grows logarithmically.
The sum is then a trivial XOR (Eq. 5.8): `sum[i] = (a[i]^b[i]) ^ carry_into[i]`.

**Generate and propagate.** Column `i` *generates* a carry if `a[i]&b[i]`
(guaranteed carry out regardless of carry in). It *propagates* a carry if
`a[i]|b[i]` (passes an incoming carry through). Group signals extend this to
blocks; the black cell combines two adjacent groups (Eqs. 5.9–5.10).

**The phantom column −1.** `cin` enters the network as a generate signal at a
virtual column −1 (`G_-1 = cin`, `P_-1 = 0`). The carry into column `i` is then
`G_(i-1):-1`, and `cout` is `G_(N-1):-1`. This is why seeding column 0 as
`G_0:-1 = g0 | (p0 & cin)` is sufficient to make every downstream carry correct.

## Topology: Sklansky vs. Brent-Kung vs. Kogge-Stone

All three are `log2(N)`-class prefix networks; they trade depth, cell count, and
fanout:

| Network | Levels | Cells | Max fanout | Character |
|---------|--------|-------|-----------|-----------|
| **Sklansky** (this design, Fig. 5.7) | `log2(N)` | `(N/2)·log2(N)` | up to N/2 | min depth, min cells, **worst fanout** |
| Brent-Kung | `2·log2(N)−1` | ~`2N` | 2 | min cells/area, **most levels** |
| Kogge-Stone | `log2(N)` | `N·log2(N)−N+1` | 2 | min depth **and** fanout, **most cells/wiring** |

**Key point:** Figure 5.7 is Sklansky (log-depth, N/2 cells/level), *not*
Brent-Kung. The book's "log2 N levels" claim only holds for Sklansky. Sklansky
achieves minimum depth and minimum cell count, yet is often not fastest in
silicon because its high-fanout broadcast nodes need buffering that a gate-count
model ignores. That single fact is the most common follow-up question.

## Delay Model

```
t_PA = t_pg + log2(N)·t_pg_prefix + t_xor
```

`t_pg_prefix ≈ 2` gate-delays (the AND-OR in the black cell). For N=32 at
100 ps/gate: ~1.2 ns, ~3× faster than carry-lookahead, ~8× faster than
ripple-carry — in the ideal model. Real speedup is less due to fanout and wire
load.

## Common Mistakes (and how this design avoids them)

- **Dropping the `cin` / phantom −1.** Low-order sums are wrong when `cin=1`.
  Avoided by seeding column 0 with `cin`.
- **Swapping the black cell's upper/lower inputs.** The generate equation is not
  symmetric. Avoided by `_upper`/`_lower` port naming.
- **Using `+` in the RTL.** Lets synthesis pick its own adder, defeating the
  exercise. `+` is used only as the testbench oracle.
- **Default-then-override across generate instances.** Creates multiple drivers.
  Avoided by an elaboration-time cell-target test so each node has exactly one
  driver.
- **Trusting a green regression with inert assertions.** See verification report,
  Bug 1 — assertions did nothing without `--assert`.
- **Free-running combinational assertions.** Race zero-delay stimulus; must
  sample at a defined instant.

## Synthesis / RTL Talking Points

- **Pass-throughs cost nothing.** `assign g_tree[l][c] = g_tree[l-1][c]` is net
  renaming — it synthesizes away and does not inflate gate depth. Only cell
  levels add delay.
- **Unused top-level propagate.** `p_tree[Levels]` has no consumer in a CPA;
  synthesis trims it as dead logic. Kept in RTL for structural uniformity;
  gray-cell optimization (Ex. 5.5) would remove it in source.
- **UNOPTFLAT is a false positive here.** Verilator's whole-array dependency
  analysis can't prove per-element acyclicity in a staged 2D array; the network
  is provably feed-forward. Correct fix is a scoped, justified waiver, not an RTL
  contortion.
- **The `initial` guard is not synthesizable** and is fenced in
  `ifndef SYNTHESIS`; synthesis ignores `initial` blocks regardless.

## Design Review Questions

Questions a reviewer might ask about this design, each answerable from the sections
above.

1. A prefix adder and a ripple-carry adder have the identical port list and
   function. If synthesis can pick either from `+`, why hand-design a prefix
   adder?
2. In `sum[i] = (a[i]^b[i]) ^ G_(i-1):-1`, what does the `−1` mean and what breaks
   if you drop it?
3. Why is `t_pg_prefix` two gate-delays, not one? What is inside a black cell?
4. Where does `cout` come from — computed separately, or already in the network?
   Name the signal.
5. Fig. 5.7 has 4 cell-levels; Brent-Kung on 16 bits has 7. Both are log-depth —
   what does the extra Brent-Kung depth buy, and when would you pick it?
6. Sklansky has min depth *and* min cells, yet is often not fastest in silicon.
   What single physical property explains this, and which nodes suffer worst?
7. Prove the XOR-propagate variant is correct — in which input case do OR and XOR
   differ, and why is `p` don't-care there?
8. Why is using `+` as the golden reference sound when we forbade `+` in the RTL?
9. Your design passed 131,072 exhaustive vectors, yet three assertions in it did
   nothing. How can both be true, and what one flag changed it?
10. A combinational assertion fired on inputs that were actually correct. Explain
    the race and give two ways to fix an assertion's sampling instant.
11. The seed row writes every column then overrides column 0 — the exact pattern
    we called dangerous in the cell levels. Why is it safe here but a bug there?
12. A reviewer says "won't hit timing at 2 GHz." Without changing topology, what's
    your first move and where do the registers go?
