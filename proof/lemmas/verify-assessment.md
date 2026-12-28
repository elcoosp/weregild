# `pkg/verify` assessment (LANE L3)

Toolchain: Blood `0.0.25`. Source of API facts:
`~/.blood/toolchains/v0.0.25/share/skill/pkg.sig` (the `verify.*` block, around line
18319) and the skill docs. The package is not a proof kernel.

## What the API provides

- **Verdict type:** `verify.Proof<A>` = `Proved { stats } | Bounded { states, edges,
  depth, reason } | Sampled { accepted, rejected, masked } | Violated { .. } |
  Unknown { .. }`.
- **Bounded trials:** `verify.check`, `verify.property`, `verify.check_compare` run a
  fixed number of deterministic trials (`TrialOptions { seed, trials, shrink_replays,
  replay, regress, name }`) and return `Sampled` on success.
- **Finite-state exploration:** `verify.spec(model)` + `Spec.try_explore` explores a
  finite graph defined by `verify.Model<S, A>` (`init`, `actions`, `step`, `check`) up
  to `ExploreOptions { max_states, max_depth, deadlock }`. It returns `Proved` only if
  the reachable graph is exhausted; otherwise `Bounded`.
- **Model-based conformance/refinement and linearizability:**
  `Spec.conform`, `Spec.refine`, `Spec.try_linearizable` compare a system under test
  against a finite model.
- **Mutation gate:** `verify.breaks` / `verify.all_break`.
- **Temporal/liveness:** `verify.Temporal`, `verify.Property`, `Spec.try_liveness`
  over finite state graphs.

## What it does not provide

No proof-term language, no induction or refinement-type kernel, no symbolic arithmetic
solver over `Z`/bitvectors, no lemma database or checkable certificate. A `Proved`
verdict is an exhaustive enumeration fact about a finite state graph, not an unbounded
theorem. In particular the WER-01/05/06/07/12 lemmas (all-quantified over integers and
SHA-256 reductions) cannot be expressed as a finite state graph.

## Probe (scratch package outside this repository; no repo file changed)

`package.blood`:

```blood
Package {
    name: "vprobe"
    deps: [Dep { name: "verify", source: .Blood }]
}
```

- `verify.check_compare(TrialOptions { trials: 16, name: "probe" }, gen, fast, full)`
  checked and ran: the returned variant was `Proof.Sampled { accepted: 16, .. }`, so
  `Proof.assert_proved` is not applicable. `verify` library code compiled in a pure
  package with no `needs`/caps on these entry points.
- A 9-state `verify.Model` explored with `Spec.try_explore` returned
  `Proof.Proved { stats }` when exhausted within the bounds; narrowing the state budget
  yields `Proof.Bounded` (documented semantics).

## Consequence for weregild

`weregild` has no workspace member that can depend on `pkg/verify` without editing
`workspace.blood` / `package.lock` (outside this lane). Even if it did, `verify` would
only re-discharge T2 finite/bounded checks (for example bounded small-domain sweeps and
the 4-entry audit tamper model already recorded in `proof/wer*_*.json`). It cannot move
WER-01/05/06/07/12 to T3. The T3 work is in `docs/LEMMAS.md` (paper proofs, explicitly
unmechanized); current tiers stay at T2 with target T3.
