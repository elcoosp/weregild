# TLA+ model — audit trail hash chain

`WER-05` covers the append-only audit trail: every entry hash commits to its
sequence number, the previous entry's hash (genesis first) and the payload
hash, so altering, renumbering, reordering or dropping an entry breaks
`verify()`. This model gives `AuditLog.append` and `verify_chain` an explicit
finite state-machine check against a structurally independent oracle.

`specs/weregild_audit_chain.tla` models `weregild/audit.blood`'s
`AuditLog.append`, `verify_chain` and `AuditLog.verify`:

- `AppendPayload(p)` appends an entry with `seq = entries.len()`,
  `prev` = the previous entry hash (or the zero genesis digest), and
  `hash = link_hash(prev, payload_hash, seq)`;
- `TamperPayload` changes a recorded payload without touching its entry;
- `TamperSeq` renumbers every entry (`seq + 1`) and rehashes consistently;
- `TamperRelink` sets the second entry's `prev` to genesis (a wrong previous
  hash) and rehashes the rest of the chain;
- `TamperReorder` swaps two entries with different payloads;
- `TamperDrop` drops a non-tail entry (a tail drop is a consistent prefix and
  is detected by root/head change, not by `verify`).

`Verify` walks the entries checking `seq = index`, the previous-hash link,
the payload-hash, and the entry hash. `Reference` is an independent canonical
rebuild from the payloads alone. Clean logs must satisfy both; tampered logs
must satisfy neither; and `Verify` must always agree with `Reference`.

The oracle lives in its own `(* ORACLE-BEGIN *)` / `(* ORACLE-END *)` block and
is structurally independent: it owns its genesis seed (`OGenesis`), its unary
payload digest (`ODigest`), its seq table (`OSeqStr`), its canonical link
serializer (`OLink`) and its own canonical rebuild (`ORebuildWalk`, `ORebuild`,
`OAccepts`). It calls no implementation helper, reads no implementation state,
uses no mutant flag, and contains neither `\div` nor `%`. `OracleAgreement`
compares the oracle's rebuild verdict with both `Verify` and `Reference`, so a
link encoding the implementation and its own reference share is still caught.

The finite abstraction has three payloads (`p1`, `p2`, `p3`), abstract
string hashes (`H|prev|payload|seq`, noncanonical `NC|seq|prev|payload`), and
logs of at most `Max = 3` entries.

| File | Role |
| --- | --- |
| `specs/weregild_audit_chain.tla` | model: entries, payloads, mode, `Verify`, `Reference`, ORACLE block, tamper actions, the WER-05 invariants |
| `specs/weregild_audit_chain.cfg` | main config: canonical append-only chain, verify agrees with Reference and the oracle |
| `specs/weregild_audit_chain-mutant-ignoreprev.cfg` | mutant: verify skips the previous-hash link check — must fail |
| `specs/weregild_audit_chain-mutant-ignoreseq.cfg` | mutant: verify skips the seq = index check — must fail |
| `specs/weregild_audit_chain-mutant-reorder.cfg` | mutant: verify accepts a reordered log — must fail |
| `specs/weregild_audit_chain-mutant-drop.cfg` | mutant: verify accepts a dropped non-tail entry — must fail |
| `specs/weregild_audit_chain-mutant-payload.cfg` | mutant: verify skips the payload-hash check — must fail |
| `specs/weregild_audit_chain-mutant-noncanonical.cfg` | mutant: hashes use a noncanonical serialization — must fail |
| `specs/weregild_audit_chain-mutant-ambiguous.cfg` | mutant: canonical link drops the field separators — implementation agrees with itself, only the oracle catches it — must fail |
| `specs/weregild_audit_chain-mutant-seqenc.cfg` | mutant: canonical link encodes `seq + 1` — implementation agrees with itself, only the oracle catches it — must fail |
| `tools/tla_audit_chain.sh` | gate: runs all nine configs, checks expected verdicts (TLC exit 12), self-tests the zero-work, missing-INVARIANT, oracle-independence and oracle load-bearing guards, and checks docs, proof JSON and the WER-05 mechanism note |
| `proof/tla_audit_chain.json` | gate record |

## Run

```sh
./tools/tla_audit_chain.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work,
requires `INVARIANT Inv` in every config, and requires
`docs/TLA_AUDIT_CHAIN.md`, `proof/tla_audit_chain.json` and the `inv.toml`
WER-05 mechanism note citing the model and the gate. It self-tests that the
zero-work and missing-INVARIANT guards fail, that the oracle-independence guard
rejects a doctored oracle that calls an implementation helper, and that
`OracleAgreement` is load-bearing: the ambiguous-link mutant fails with the
clause and model-checks clean once the clause is removed from `Inv`.

Expected output: `tla gate: OK (9 configs, model .../specs/weregild_audit_chain.tla)`,
with every mutant run exiting 12 and printing `Error: Invariant Inv is violated`.

## Invariants checked (main config)

- `CleanVerified`: a log in mode `clean` is accepted by `Verify` and rebuilt
  exactly by the independent canonical `Reference`.
- `TamperedRejected`: a log in mode `tampered` (payload altered, seq renumbered
  and rehashed, wrong previous hash and rehashed, reordered, or non-tail entry
  dropped) is rejected by both `Verify` and `Reference`.
- `VerifyIsReference`: `Verify(entries, payloads)` equals `Reference(entries,
  payloads)` on every reachable state.
- `OracleAgreement`: the independent oracle's own rebuild verdict equals both
  `Verify` and `Reference` on every reachable state.
- `TypeOk`: bounded log, payloads valid, mode valid.

## Mutant sensitivity

Each mutant enables one verifier or serialization defect and is expected to
violate `Inv`:

- `MutIgnorePrev` accepts a chain whose previous-hash link is wrong (relinked
  and rehashed);
- `MutIgnoreSeq` accepts a renumbered and rehashed chain;
- `MutAllowReorder` accepts a swapped pair of entries;
- `MutAllowDrop` accepts a dropped non-tail entry;
- `MutAcceptAlteredPayload` accepts a changed payload;
- `MutNoncanonical` produces hashes an independent canonical verifier rejects,
  breaking `VerifyIsReference` on clean logs;
- `MutAmbiguousLink` drops the link-field separators; implementation `Verify`
  and its own `Reference` share the encoding, so only `OracleAgreement` catches
  it (escaped the previous model: no error, 442/442 states);
- `MutSeqOffByOne` encodes `seq + 1` in the link; implementation `Verify` and
  its own `Reference` share the encoding, so only `OracleAgreement` catches it
  (escaped the previous model: no error, 442/442 states).

## Results (2027-01-02, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_audit_chain.cfg` | no error | 442 / 442 |
| `weregild_audit_chain-mutant-ignoreprev.cfg` | `Inv` violated (expected) | 31 / 31 |
| `weregild_audit_chain-mutant-ignoreseq.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_audit_chain-mutant-reorder.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_audit_chain-mutant-drop.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_audit_chain-mutant-payload.cfg` | `Inv` violated (expected) | 8 / 8 |
| `weregild_audit_chain-mutant-noncanonical.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_audit_chain-mutant-ambiguous.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_audit_chain-mutant-seqenc.cfg` | `Inv` violated (expected) | 2 / 2 |

All eight mutant runs exit 12 and print `Error: Invariant Inv is violated`.
The two new link-encoding mutants both escaped the previous model's invariants
(its HEAD model with each defect injected checks clean: no error, 442/442
states), so only the independent oracle's agreement clause catches them.
