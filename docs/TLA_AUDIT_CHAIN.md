# TLA+ model — audit trail hash chain

`WER-05` covers the append-only audit trail: every entry hash commits to its
sequence number, the previous entry's hash (genesis first) and the payload
hash, so altering, renumbering, reordering or dropping an entry breaks
`verify()`. This model gives `AuditLog.append` and `verify_chain` an explicit
finite state-machine check against an independent canonical reference.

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

The finite abstraction has three payloads (`p1`, `p2`, `p3`), abstract
string hashes (`H|prev|payload|seq`, noncanonical `NC|seq|prev|payload`), and
logs of at most `Max = 3` entries.

| File | Role |
| --- | --- |
| `specs/weregild_audit_chain.tla` | model: entries, payloads, mode, `Verify`, `Reference`, tamper actions, the WER-05 invariants |
| `specs/weregild_audit_chain.cfg` | main config: canonical append-only chain, verify agrees with Reference |
| `specs/weregild_audit_chain-mutant-ignoreprev.cfg` | mutant: verify skips the previous-hash link check — must fail |
| `specs/weregild_audit_chain-mutant-ignoreseq.cfg` | mutant: verify skips the seq = index check — must fail |
| `specs/weregild_audit_chain-mutant-reorder.cfg` | mutant: verify accepts a reordered log — must fail |
| `specs/weregild_audit_chain-mutant-drop.cfg` | mutant: verify accepts a dropped non-tail entry — must fail |
| `specs/weregild_audit_chain-mutant-payload.cfg` | mutant: verify skips the payload-hash check — must fail |
| `specs/weregild_audit_chain-mutant-noncanonical.cfg` | mutant: hashes use a noncanonical serialization — must fail |
| `tools/tla_audit_chain.sh` | gate: runs all seven configs, checks expected verdicts, docs, proof JSON and the WER-05 mechanism note |
| `proof/tla_audit_chain.json` | gate record |

## Run

```sh
./tools/tla_audit_chain.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, and
requires `docs/TLA_AUDIT_CHAIN.md`, `proof/tla_audit_chain.json` and the
`inv.toml` WER-05 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `CleanVerified`: a log in mode `clean` is accepted by `Verify` and rebuilt
  exactly by the independent canonical `Reference`.
- `TamperedRejected`: a log in mode `tampered` (payload altered, seq renumbered
  and rehashed, wrong previous hash and rehashed, reordered, or non-tail entry
  dropped) is rejected by both `Verify` and `Reference`.
- `VerifyIsReference`: `Verify(entries, payloads)` equals `Reference(entries,
  payloads)` on every reachable state.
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
  breaking `VerifyIsReference` on clean logs.
