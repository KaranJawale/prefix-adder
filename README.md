# Parameterized Parallel-Prefix (Sklansky) Adder

A synthesizable, parameterized N-bit carry-propagate adder built as a Sklansky
parallel-prefix network. Written in SystemVerilog (lowRISC coding style),
lint-clean under Verilator `-Wall`, and verified exhaustively at small widths
and with a directed + randomized campaign at 32 bits.

Project 03 of a digital-design portfolio. Reference: Harris & Harris,
*Digital Design and Computer Architecture* (ARM Edition), §5.2.1, Figure 5.7,
Equations 5.7–5.11.

---

## Project Overview

An N-bit adder computing `{cout, sum} = a + b + cin`. Rather than let synthesis
infer an adder from the `+` operator, the carry network is built explicitly as a
**Sklansky prefix tree**: carries are computed in `log2(N)` levels of a single
reusable prefix cell, giving delay that grows logarithmically with width instead
of linearly (as a ripple-carry adder would).

The design generalizes the exact 16-bit network of Figure 5.7 to any power-of-two
width, defaulting to 32 bits to match a RISC-V datapath.

## Design Objectives

- Implement the reference Figure 5.7 prefix network as clean, parameterized RTL.
- Make the `log2(N)` tree depth explicit and countable in the source.
- Build one reusable prefix cell and instantiate it structurally (regularity).
- Verify exhaustively where feasible and with corners + random at the target width.
- Document every architectural decision with its rationale.

## Features

- **Parameterized width** `N` (any power of two ≥ 2); default 32. Lint-clean and
  functionally verified at N = 2, 4, 8, 16, 32, 64.
- **Sklansky topology** — `log2(N)` levels, `N/2` cells per level, minimum depth.
- **Single reusable primitive** — `prefix_black_cell`, instantiated
  `(N/2)·log2(N)` times via a closed-form `generate` rule.
- **Reference-literal precompute** — `g = a&b`, `p = a|b`, half-sum `a^b`.
- **Purely combinational** — no clock, no reset; drops into a datapath stage.
- **Elaboration-time guard** rejecting non-power-of-two `N`.
- **Self-checking testbenches** with live assertions (`--assert`).

## Block Diagram

```
        a_i[N-1:0]  b_i[N-1:0]        cin_i
            │           │               │
            ▼           ▼               │
     ┌───────────────────────┐          │   g_pre  = a & b
     │ STAGE 1  PRECOMPUTE    │          │   p_pre  = a | b   (reference-literal)
     │ g_pre, p_pre, half_sum │          │   half_sum = a ^ b
     └───────────────────────┘          │
       g_pre     p_pre   half_sum        │
         │         │        │            ▼
         ▼         ▼        │      seed col 0 with cin_i:
     ┌──────────────────────────────────────┐   G_0:-1 = g0 | (p0 & cin)
     │ STAGE 2  PREFIX TREE (Sklansky)       │
     │ log2(N) levels of prefix_black_cell   │   per cell (Eqs. 5.9-5.10):
     │  G_i:j = G_i:k | (P_i:k & G_k-1:j)    │     g_o = g_up | (p_up & g_lo)
     │  P_i:j = P_i:k & P_k-1:j              │     p_o = p_up & p_lo
     │ output at col i = G_i:-1 (carry out)  │
     └──────────────────────────────────────┘
         g_tree[Levels]  (group generate per column)
                    │                            │
                    ▼                            ▼
     ┌──────────────────────────────────────┐
     │ STAGE 3  SUM                          │   carry_into[0]   = cin_i
     │ sum_o[i] = half_sum[i] ^ carry_into[i]│   carry_into[i>0] = G_(i-1):-1
     │ cout_o   = G_(N-1):-1                 │
     └──────────────────────────────────────┘
              │                    │
              ▼                    ▼
          sum_o[N-1:0]          cout_o
```

## Module Hierarchy

```
prefix_adder            (top, parameter N; three combinational stages)
   └── prefix_black_cell (reusable prefix operator; instantiated (N/2)*log2(N) times)
```

Two modules total — see `docs/Architecture.md` and `docs/module_descriptions.md`.

## Directory Layout

```
prefix-adder/
├── rtl/
│   ├── prefix_black_cell.sv
│   └── prefix_adder.sv
├── tb/
│   ├── tb_prefix_black_cell.sv
│   └── tb_prefix_adder.sv
├── docs/
│   ├── Architecture.md
│   ├── module_descriptions.md
│   ├── verification_report.md
│   ├── DesignQA.md
│   └── project_summary.md
├── sim/                (Verilator build artifacts)
├── waveforms/
├── flist.f
├── Makefile
├── README.md
├── CHANGELOG.md
├── PROJECT_PROGRESS.md
└── SESSION_LOG.md
```

Design documentation lives in `docs/`: `Architecture.md` (architecture, datapath,
timing, design decisions), `module_descriptions.md` (per-module contracts),
`verification_report.md` (strategy, coverage, results), `project_summary.md`, and
`DesignQA.md` — design rationale and tradeoffs in Q&A form.

## Simulation Instructions

Requires Verilator (developed on 5.050; validated on 5.020). Assertions are
enabled on every simulation target — Verilator does not evaluate SystemVerilog
assertions without `--assert`.

```sh
make lint                    # -Wall lint of the full RTL (must be clean)
make sim-cell                # exhaustive black-cell unit test (16 vectors)
make sim-adder-exhaustive    # exhaustive adder at N=4 and N=8
make sim-adder               # N=32 directed corners + 200k random (default)
make sim-adder N=64          # any power-of-two width
make sim-all                 # everything
make clean
```

## Results

| Test | Width | Vectors | Method | Result |
|------|-------|---------|--------|--------|
| `prefix_black_cell` | — | 16 | Exhaustive | PASS (0 err) |
| `prefix_adder` | 4 | 512 | Exhaustive | PASS (0 err) |
| `prefix_adder` | 8 | 131,072 | Exhaustive | PASS (0 err) |
| `prefix_adder` | 32 | 200,010 | 10 corners + 200k random | PASS (0 err) |
| Power-of-2 guard | 12 | — | Negative test | PASS (fatal fires) |

Lint: `-Wall` clean at N = 2, 4, 8, 16, 32, 64. Assertions: live under `--assert`,
zero violations.

Approximate resource/delay at N = 32 (2-input-gate model): 80 black cells,
~288 gate-equivalents, critical path ≈ 12 gate-delays
(`t_pg + log2(N)·t_pg_prefix + t_xor`).

## Future Improvements

- **Gray-cell optimization** (Ex. 5.5): replace cells on carry-output nodes with
  generate-only "gray cells", trimming the unused top-level propagate logic.
- **Pipelined variant** (Ex. 5.45d): register between prefix-tree levels for
  higher throughput.
- **Alternative topologies**: Brent-Kung (fewer cells, more levels) and
  Kogge-Stone (lower fanout, more cells) as build-time-selectable variants.
- **`prim_assert` macros**: swap raw `assert` for the lowRISC assertion macros.
- **Subtraction/ALU wrapper**: `cin` + operand inversion gives A − B (§5.2.2).

## References

Harris, S. L. & Harris, D. M. *Digital Design and Computer Architecture*
(ARM Edition), Morgan Kaufmann, 2016 — §5.2.1, Figure 5.7, Eqs. 5.7–5.11.
