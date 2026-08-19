# Project Progress — Parallel-Prefix Adder

**Status: COMPLETE** (all seven phases). Last updated: 2026-08-19.

## Phase Status

| Phase | Description | Status |
|-------|-------------|--------|
| 1 | Specification analysis | ✅ Complete |
| 2 | Architecture | ✅ Complete |
| 3 | Design planning | ✅ Complete |
| 4 | RTL implementation | ✅ Complete |
| 5 | Verification | ✅ Complete |
| 6 | RTL review | ✅ Complete |
| 7 | Documentation | ✅ Complete |

## Modules

| Module | RTL | Lint | Verified | Notes |
|--------|-----|------|----------|-------|
| `prefix_black_cell` | ✅ | ✅ `-Wall` | ✅ 16/16 exhaustive | Leaf primitive, in-module SVA |
| `prefix_adder` | ✅ | ✅ `-Wall` N=2..64 | ✅ N=4,8 exhaustive; N=32 corners+200k random | Sklansky tree, power-of-2 guard |

## Verification Status

- Unit (cell): 16/16 exhaustive — PASS
- N=4 exhaustive: 512/512 — PASS
- N=8 exhaustive: 131,072/131,072 — PASS
- N=32 directed + random: 200,010/200,010 — PASS
- Power-of-2 guard negative test (N=12): fatal fires — PASS
- Assertions live under `--assert`: 0 violations

## Known Issues

None open. All defects found during verification were infrastructure-level and
are fixed (see `docs/verification_report.md` §5).

## Future Improvements

- Gray-cell optimization (Ex. 5.5) — trim unused top-level propagate.
- Pipelined variant (Ex. 5.45d) — registers between tree levels.
- Selectable Brent-Kung / Kogge-Stone topologies.
- `prim_assert` macros in place of raw `assert`.
- Functional coverage model; formal equivalence proof vs. `a+b+cin`.
- Subtraction / ALU wrapper (§5.2.2).

## Current / Next Milestone

Project complete. Next: optionally implement one of the topology variants or the
pipelined version as a follow-on, or begin Project 04.
