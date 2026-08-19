# Module Descriptions

---

## `prefix_black_cell`

**File:** `rtl/prefix_black_cell.sv`

**Purpose.** The reusable prefix operator — the "black cell" of Figure 5.7.
Combines two adjacent group generate/propagate prefixes into one. This single
primitive is the only building block of the prefix tree.

**Interface.**

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| `g_upper_i` | in | 1 | `G_i:k` — generate of the upper (more-significant) sub-block |
| `p_upper_i` | in | 1 | `P_i:k` — propagate of the upper sub-block |
| `g_lower_i` | in | 1 | `G_k-1:j` — generate of the lower (less-significant) sub-block |
| `p_lower_i` | in | 1 | `P_k-1:j` — propagate of the lower sub-block |
| `g_o` | out | 1 | `G_i:j` — generate of the combined block |
| `p_o` | out | 1 | `P_i:j` — propagate of the combined block |

**Internal functionality.** Two gates, no state (Eqs. 5.9–5.10):

```
g_o = g_upper_i | (p_upper_i & g_lower_i);
p_o = p_upper_i & p_lower_i;
```

The AND-OR forming `g_o` is the 2-gate-delay critical path (`t_pg_prefix`).

**Non-symmetry.** The cell is not symmetric in its two sub-blocks: the generate
equation depends on which input is upper vs. lower. Swapping them silently
produces wrong results. Port names (`_upper` / `_lower`) encode this so correct
wiring is self-evident.

**Dependencies.** None (leaf module).

**Verification.** Exhaustive — all 16 input combinations in
`tb_prefix_black_cell.sv`, checked against an independently recomputed reference.
Two immediate assertions inside the module assert Eqs. 5.9 and 5.10 hold; they
are simulation-only (`ifndef SYNTHESIS`) and live under `--assert`. Result:
16/16 pass, 0 assertion violations.

---

## `prefix_adder`

**File:** `rtl/prefix_adder.sv`

**Purpose.** The complete N-bit parallel-prefix carry-propagate adder. Precomputes
bit-level generate/propagate/half-sum, wires the Sklansky tree from
`prefix_black_cell` instances, and produces sum and carry-out.

**Parameters.**

| Parameter | Default | Constraint | Meaning |
|-----------|---------|------------|---------|
| `N` | 32 | power of two, ≥ 2 | Operand width |
| `Levels` (local) | `$clog2(N)` | derived | Number of prefix-tree levels |

**Interface.**

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| `a_i` | in | N | Operand A |
| `b_i` | in | N | Operand B |
| `cin_i` | in | 1 | Carry in |
| `sum_o` | out | N | Sum |
| `cout_o` | out | 1 | Carry out (`G_(N-1):-1`) |

**Internal functionality.** Three stages (see `Architecture.md` §2):

1. **Precompute** — `g_pre = a&b`, `p_pre = a|b`, `half_sum = a^b` (continuous
   `assign`).
2. **Prefix tree** — seed row absorbs `cin` at column 0; then `Levels` nested
   `generate` levels, each column either instantiating a `prefix_black_cell`
   (if it is a cell target under the Sklansky rule) or passing its prefix
   through. Each tree node is driven exactly once.
3. **Sum** — `carry_into[i]` selects `cin` for column 0 and `G_(i-1):-1`
   otherwise; `sum_o = half_sum ^ carry_into`; `cout_o` is the top-level group
   generate.

**Dependencies.** `prefix_black_cell`.

**Key implementation points.**

- The tree arrays are packed 2D (`[Levels:0][N-1:0]`) with a scoped, justified
  Verilator waiver for the false UNOPTFLAT and the intentionally-unused
  top-level propagate.
- Cell-target selection is an elaboration-time `localparam` test
  (`IsTarget = Pos >= Half`), so each generated node has exactly one driver
  (cell or pass-through) — never a default-then-override across instances.
- The seed row's write-all-then-override-column-0 is safe because it is inside a
  single `always_comb` (atomic, last-write-wins, no latch, one driver) — unlike
  a cross-instance default+override, which would be a multiple-driver error.
- An `initial` assertion (simulation-only) rejects non-power-of-two `N`.

**Verification.** Exhaustive at N = 4 (512) and N = 8 (131,072); directed corners
+ 200k random at N = 32; negative test confirming the power-of-2 guard fires at
N = 12. Lint-clean `-Wall` at N = 2…64. Result: all pass, 0 errors, 0 assertion
violations. See `verification_report.md`.
