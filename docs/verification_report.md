# Verification Report — Parallel-Prefix Adder

---

## 1. Strategy

Verification combines exhaustive proof where the input space is small enough and
directed + randomized testing at the target width, against an independent golden
reference.

| Level | Target | Method | Vectors |
|-------|--------|--------|---------|
| Unit | `prefix_black_cell` | Exhaustive | 16 |
| Block | `prefix_adder` N=4 | Exhaustive | 512 |
| Block | `prefix_adder` N=8 | Exhaustive | 131,072 |
| Block | `prefix_adder` N=32 | Directed corners + random | 10 + 200,000 |
| Negative | Power-of-2 guard | Illegal N=12 | 1 |

**Golden reference.** The testbench oracle is the language `+` operator computed
with one extra bit of width (`{cout,sum} = a + b + cin`). Using `+` as the oracle
is sound precisely because it is a trusted, independent behavioural model; the
design under test computes the same function by an entirely different structure,
so the check is not circular. (The `+` operator is deliberately *not* used in the
RTL — that is the whole point of building the prefix network.)

**Assertions.** Immediate assertions in the cell and the top module, plus a
settled equivalence assertion in the testbench, are all enabled with `--assert`
on every simulation target. Verilator does not evaluate SystemVerilog assertions
without this flag.

## 2. Exhaustive Coverage (small N)

For a regular structure like a prefix tree, exhaustive coverage at a small width
exercises every g/p/carry interaction the topology can produce. N = 8 sweeps all
`2^8 · 2^8 · 2 = 131,072` input combinations. Because the generation rule is
closed-form and width-independent, correctness at N = 4 and N = 8 combined with a
large random campaign at N = 32 gives high confidence across widths. (The class
of bug this could still miss is one that manifests only at a specific larger
width — mitigated by the multi-width lint sweep and the N=32 campaign.)

## 3. Directed Corner Cases (N = 32)

Each corner targets a specific structural failure mode:

| Case | A, B, Cin | Targets |
|------|-----------|---------|
| all-zeros + 0 | 0, 0, 0 | Identity; stuck-at-1 on sum |
| all-zeros + Cin | 0, 0, 1 | `cin` must reach `sum[0]`; dropped carry-in |
| all-ones + 0 | 0xFFFFFFFF, 0, 0 | Full propagate path, no false generate |
| **all-ones + Cin** | 0xFFFFFFFF, 0, 1 | **Worst-case full-width carry chain; any broken propagate link** |
| max + max | 0xFFFFFFFF, 0xFFFFFFFF, 0 | `cout` generation; sum = 0xFFFFFFFE |
| max + max + Cin | 0xFFFFFFFF, 0xFFFFFFFF, 1 | Overflow-of-overflow wrap |
| **alt 0x5.. + 0xA.. + Cin** | 0x55555555, 0xAAAAAAAA, 1 | **Pure propagate: p=1 g=0 every column; `cin` rides a 32-bit propagate chain** |
| single low-bit | 1, 1, 0 | Generate at col 0, propagate up one |
| single high-bit (MSB) | 0x80000000, 0x80000000, 0 | MSB generate → `cout`, lower sum clean |
| **carry to MSB / seam** | 0x7FFFFFFF + 1 | **Carry crossing a Sklansky sub-block boundary** |

The two most topology-critical are the worst-case carry chain (exposes any broken
propagate link) and the sub-block seam crossings (expose a wrong generate index
rule). The random campaign then covers the interior distribution.

## 4. Results

All campaigns pass with assertions live and zero violations:

```
prefix_black_cell:            16 checks, 0 errors — PASS
prefix_adder N=4  (exhaust):  512 checks, 0 errors — PASS
prefix_adder N=8  (exhaust):  131,072 checks, 0 errors — PASS
prefix_adder N=32 (corn+rnd): 200,010 checks, 0 errors — PASS
power-of-2 guard (N=12):      fatal assertion fires — PASS
```

Lint: `-Wall` clean at N = 2, 4, 8, 16, 32, 64.

## 5. Bugs Found

All defects found during verification were in **verification infrastructure**,
not in the design. Finding them is what verification is for.

### Bug 1 — Assertions silently inert without `--assert`

Every assertion in the project (cell SVA, power-of-2 guard, testbench
equivalence) did nothing until `--assert` was added to the Verilator command. The
design passed regardless because the plain-`if` checker — not an assertion — is
what validated correctness. **Fix:** `--assert` baked into every Makefile
simulation target; a negative test added to prove the guard *can* fire.
**Lesson:** an assertion never observed to fail is not evidence it works.

### Bug 2 — Power-of-2 guard untested

The guard existed in RTL from implementation but had never been exercised. The
illegal-width test (N = 12) exposed that it was not firing (a consequence of
Bug 1). Now proven to fire.

### Bug 3 — Free-running combinational assertion races zero-delay stimulus

The first equivalence assertion was an `always_comb` that sampled continuously
and fired on transient mismatches during combinational propagation, before the
stimulus settled — reporting failures on inputs that were actually correct. The
design was correct; the assertion sampled at the wrong instant. **Fix:** the
assertion was moved into the checker task, sampling after the settle delay, at
the same defined instant as the functional check. **Lesson:** a concurrent
assertion needs a defined sampling point (a clock edge, or the settled instant in
a combinational testbench).

### Bonus observation

The adder computes correctly even at non-power-of-two N = 12. This robustness is
not relied upon — the power-of-2 constraint is enforced, since correctness is not
guaranteed for all non-power-of-two widths.

## 6. Coverage Gaps and Future Work

- No functional coverage model (cross-coverage of g/p patterns per column) — the
  exhaustive small-N sweeps subsume it for this structure, but a coverage model
  would be the formal next step.
- No formal property proof — the design is a good candidate for formal
  equivalence against `a + b + cin`, which would replace the random campaign with
  a proof.
