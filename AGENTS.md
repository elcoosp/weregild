# AGENTS.md — weregild

## Ground rules

- Language: **English only** in code, comments, docs, tests.
- Toolchain: Blood `0.0.25`. Put it on PATH in every shell: `export PATH="$HOME/.blood/bin:$PATH"`.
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
