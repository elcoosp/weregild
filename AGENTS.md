# AGENTS.md — weregild

## Ground rules

- Language: **English only** in code, comments, docs, tests.
- Toolchain: Blood `0.0.28`. Put it on PATH in every shell: `export PATH="$HOME/.blood/bin:$PATH"`.
- Read `ARCHITECTURE.md` before editing. It is the contract: thesis, juice ledger, architecture,
  perf budget, correctness gates, roadmap.
- License: MIT OR Apache-2.0. Keep both files at the repo root.
- Library packages declare `caps: []` and no `needs`. Capabilities stay at the edges
  (`<name>.cli`, generators, tests) and are declared explicitly there.
- Benchmarks and tests that need capabilities live in their own workspace member
  (e.g. `<name>.bench`), never in the library package: an external consumer cannot grant caps
  past a `caps: []` manifest.
- Golden vectors and claims are machine-readable: `bench/ledger.jsonl`, `CLAIMS.md`, `slo.toml`,
  and a status/ratchet file per phase. Gates are not lowered to pass a test.
- No regex heuristics over source or data. Tokens/AST or table-driven code only.
- Crypto note: `std.crypto`, `jwt`, `tls` are pre-alpha and unaudited. Production paths go
  through an audited FFI backend (OpenSSL 3.x / libsodium), `std.crypto` is dev/test only.

## Dependencies

- Pin GitHub dependencies by tag or full commit SHA in `package.blood`, then `blood pkg lock`.
- Never clone another project of this org for a dependency; consume it as a `Dep`.

## Finish gate

```sh
blood check && blood lint && blood test && blood bench --compare <tag>
```

## Proof-first doctrine (mandatory, 2026-12-28)

Every library is defined by the properties it can never break; code is an implementation detail
of those properties. A property is guaranteed at the lowest possible tier; tests are the
explicitly-justified residue, and the residue shrinks monotonically.

- **Spec first**: `SPEC.md` is the frozen semantics. `inv.toml` is the invariant registry — the
  source of truth for what weregild promises and at which tier. `PROOF_HOLES.md` lists every
  FFI / unsafe / comptime escape and dependency assumption.
- **Tier ladder**: T0 construction / compiler theorem (`linear`, newtypes, type-state, `needs`/
  `fails`, comptime tables, `@budget`) → T1 contracts (`requires`/`ensures`) → T2 bounded
  exhaustive / FSM model-checking → T3 kernel proofs / algebraic lemmas → T4 justified residue
  (fuzz, corpora, external oracles).
- **Ratchet**: an invariant has one current tier and a target tier; the tier may only lower.
  Adding a feature requires adding its invariants first. No test without an INV-id. No feature
  without invariants. Every T4 entry carries a `justification`.
- **Reference model**: `weregild.model` is the slow, pure, empty-`needs` executable reference;
  the fast kernels are validated against it at T2 (exhaustive small domains) and its
  translation-validation artifacts live under `proof/`.
- **Gate shape**: `G_k = { inv_ids, min_tier, artifacts_present, counterexample_corpus: empty }`.
  Gates reference INV-ids and artifact hashes, not activity.
- Full text: `~/.capy/drive/captain-bloody/specs/proof-first-doctrine.md`.
