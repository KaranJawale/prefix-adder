# Changelog

All notable changes to this project. Format loosely follows Keep a Changelog.

## [1.0.0] — 2026-08-19

Initial complete implementation of the parameterized Sklansky parallel-prefix
adder, taken through the full specification → verification → documentation flow.

### Added
- `rtl/prefix_black_cell.sv` — reusable prefix operator (Eqs. 5.9–5.10) with
  in-module assertions.
- `rtl/prefix_adder.sv` — parameterized N-bit Sklansky prefix adder: bitwise
  precompute, staged prefix tree via `generate`, sum stage, elaboration-time
  power-of-two guard, in-RTL cell schedule table.
- `tb/tb_prefix_black_cell.sv` — exhaustive self-checking unit testbench
  (16 vectors).
- `tb/tb_prefix_adder.sv` — parameterized self-checking testbench; exhaustive for
  small widths, directed corners + random campaign for large widths.
- `Makefile` — lint and per-module/per-width simulation targets; `--assert`
  enabled on all simulation targets.
- `flist.f` — RTL source list.
- Documentation: `README.md`, `docs/Architecture.md`,
  `docs/module_descriptions.md`, `docs/verification_report.md`,
  `docs/DesignQA.md`, `docs/project_summary.md`,
  `PROJECT_PROGRESS.md`, `SESSION_LOG.md`.

### Design decisions
- Topology: Sklansky (Figure 5.7), identified as log-depth / N-2-cells-per-level,
  generalized to any power-of-two width via a closed-form rule.
- Propagate: reference-literal OR (`a|b`); separate half-sum XOR.
- Width: parameterized `N`, default 32.
- Black cell kept as an instantiated submodule for regularity and unit testing.

### Fixed (verification infrastructure)
- Enabled `--assert` on all simulation targets — SystemVerilog assertions were
  otherwise silently inert under Verilator.
- Added a negative test proving the power-of-two guard fires (N = 12).
- Replaced a free-running combinational equivalence assertion (which raced
  zero-delay stimulus and reported transient false mismatches) with a settled
  assertion sampled at the checker instant.

### Changed
- Renamed `docs/interview_notes.md` to `docs/DesignQA.md` and reframed it as
  design-rationale documentation (Q&A form) rather than interview prep, so it
  reads as engineering documentation in a portfolio. Updated all references in
  `README.md`, `CHANGELOG.md`, and the session/progress logs, and added a doc
  pointer to the README.
- `Makefile`: sim targets now create the `sim/` output directory via an
  order-only prerequisite, so a fresh checkout (with no `sim/`) builds and runs
  without a manual `mkdir`.

### Lint / waivers
- `-Wall` clean at N = 2, 4, 8, 16, 32, 64.
- Scoped, justified Verilator waivers on the tree arrays: UNOPTFLAT (false
  circular-logic on whole-array analysis of a feed-forward network) and
  UNUSEDSIGNAL (intentionally-unused top-level group propagate).
