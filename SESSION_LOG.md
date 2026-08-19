# Session Log — Parallel-Prefix Adder

## Session 1 — 2026-08-19

Full project build, specification through documentation.

### Completed work
- **Phase 1–3:** Analyzed the reference (Harris & Harris §5.2.1, Fig. 5.7).
  Reconstructed the exact Figure 5.7 node set and identified the network as
  **Sklansky** (log-depth, N/2 cells per level), correcting an initial
  Brent-Kung mislabel. Derived and pre-validated (in a golden model, exhaustive
  N=4/8) the closed-form generation rule. Locked scope: parameterized N (default
  32), Sklansky topology, SystemVerilog + lowRISC + Verilator, reference-literal
  OR propagate.
- **Phase 4:** Implemented `prefix_black_cell` (exhaustively unit-tested) and
  `prefix_adder` (staged 2D prefix tree via `generate`). Resolved a Verilator
  UNOPTFLAT false positive with a scoped, justified waiver. `-Wall` clean at
  N=2..64.
- **Phase 5:** Built the parameterized self-checking testbench. Ran exhaustive
  N=4 (512) and N=8 (131,072), directed corners + 200k random at N=32. Found and
  fixed three verification-infrastructure bugs (inert assertions without
  `--assert`; untested power-of-2 guard; a racing combinational assertion).
- **Phase 6:** Reviewed the RTL across readability, synthesizability, timing,
  resources, and lowRISC style. Added two documenting comments (Sklansky fanout;
  safe-vs-hazardous override). Re-ran full regression — all green.
- **Phase 7:** Generated the full documentation set.

### Files created
- `rtl/prefix_black_cell.sv`, `rtl/prefix_adder.sv`
- `tb/tb_prefix_black_cell.sv`, `tb/tb_prefix_adder.sv`
- `Makefile`, `flist.f`
- `README.md`, `CHANGELOG.md`, `PROJECT_PROGRESS.md`, `SESSION_LOG.md`
- `docs/Architecture.md`, `docs/module_descriptions.md`,
  `docs/verification_report.md`, `docs/DesignQA.md`,
  `docs/project_summary.md`

### Test results
All PASS, 0 errors, 0 assertion violations. `-Wall` clean at six widths.

### Key learnings
- Figure 5.7 is Sklansky, not Brent-Kung — the "log2 N levels" claim only holds
  for Sklansky.
- Verilator ignores SystemVerilog assertions without `--assert`; a green
  regression with inert assertions proves nothing about the assertions.
- A free-running combinational assertion races zero-delay stimulus and must be
  sampled at a defined instant.
- Verilator UNOPTFLAT on a staged 2D array is a false positive (whole-array
  dependency analysis); the correct fix is a scoped, justified waiver.

### Next step
Project complete. Optional follow-on: a topology variant (Kogge-Stone/Brent-Kung)
or the pipelined version, or start Project 04.
