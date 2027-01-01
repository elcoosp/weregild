# TLA+ model — external audit anchor

`WER-28` covers the external audit anchor: an `Anchor { head, size, mac }`
stored outside the log verifies a log only when the log's Merkle root and
length equal the anchored ones, the keyed digest matches, the key is
non-empty and the log itself verifies. This model gives `anchor_from_log`,
`anchor_mac`, `Anchor.verify` and `Anchor.matches` an explicit finite
state-machine check against an independent oracle.

`specs/weregild_anchor.tla` models `weregild/anchor.blood`:

- `AnchorCompute(log, key)` returns no anchor when the key is empty or the
  log does not verify, else `Anchor { head = Root(payloads), size = len,
  mac = Mac(key, head, size) }` where the empty log has the zero digest;
- `Seal(k)` seals an anchor over the source log under key `k`;
- `ProbeFresh`, `ProbeRollback`, `ProbeExtension`, `ProbeRewrite`,
  `ProbeWrongKey`, `ProbeEmptyKey`, `ProbeInvalidLog` and
  `ProbeTamperedMac` build the probe log/anchor each must decide;
- `Verify(anchor, probe, vkey)` mirrors `Anchor.verify`: false when the
  anchor is absent, the key is empty or the probe log is invalid, else
  `anchor.matches(fresh)` on head, size and mac;
- `RefRoot`/`RefMac`/`ReferenceVerify` re-derive the expected verdict
  independently — the root is folded right-to-left and the mac is joined
  through a generic join instead of reusing `Root`/`Mac`/`Verify`.

The finite abstraction has three payloads (`p1`, `p2`, `p3`), keys
`{"", "k1", "k2"}`, logs of at most `Max = 3` entries, an injective root
token (`ZERO` for the empty log, `R|p1|p2` otherwise) and an injective
keyed-digest token `M|key|head|size`. The empty log, the length-1 boundary
and the maximum-length log are all reachable.

| File | Role |
| --- | --- |
| `specs/weregild_anchor.tla` | model: anchor sealing, probe actions, `Verify`, `ReferenceVerify`, the WER-28 invariants |
| `specs/weregild_anchor.cfg` | main config: fresh verify accepted, rollback/extension/rewrite/wrong-key/empty-key/invalid-log/tampered-mac rejected, verify agrees with the oracle |
| `specs/weregild_anchor-mutant-rollback.cfg` | mutant: verify accepts a rolled-back log — must fail |
| `specs/weregild_anchor-mutant-extension.cfg` | mutant: verify accepts an extended log — must fail |
| `specs/weregild_anchor-mutant-rewrite.cfg` | mutant: verify checks the anchor's own mac instead of re-deriving it from the log — must fail |
| `specs/weregild_anchor-mutant-ignoremac.cfg` | mutant: verify skips the keyed-digest check — must fail |
| `specs/weregild_anchor-mutant-wrongkey.cfg` | mutant: the keyed digest ignores the verification key — must fail |
| `specs/weregild_anchor-mutant-emptykey.cfg` | mutant: `anchor_from_log` seals an empty key — must fail |
| `specs/weregild_anchor-mutant-invalidlog.cfg` | mutant: `anchor_from_log` seals an invalid log — must fail |
| `specs/weregild_anchor-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is inverted — must fail |
| `tools/tla_anchor.sh` | gate: runs all nine configs, checks expected verdicts, docs, proof JSON and the WER-28 mechanism note |
| `proof/tla_anchor.json` | gate record |

## Run

```sh
./tools/tla_anchor.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, requires
each mutant to exit 12 with `Error: Invariant Inv is violated`, self-tests the zero-work
and missing-INVARIANT guards, and requires `docs/TLA_ANCHOR.md`,
`proof/tla_anchor.json` and the `inv.toml` WER-28 mechanism note citing the model and
the gate.

## Invariants checked (main config)

- `FreshVerified`: an anchor sealed over a log verifies that same log under the same key.
- `RollbackRejected`: a shorter prefix of the anchored log fails verification.
- `ExtensionRejected`: an extended log fails verification.
- `RewriteRejected`: a same-length log with a different Merkle root fails verification.
- `WrongKeyRejected`: the anchored log under a different nonempty key fails verification.
- `EmptyKeyRejected`: the empty key fails verification.
- `InvalidLogRejected`: a log that does not verify fails verification.
- `TamperedMacRejected`: an anchor with a changed keyed digest fails verification.
- `EmptyKeyUnsealable`: `anchor_from_log` never seals an anchor under the empty key.
- `InvalidLogUnsealable`: `anchor_from_log` never seals an anchor over an invalid log.
- `AnchorBinding`: a sealed anchor binds exactly the source log's root, length and keyed digest.
- `VerifyIsReference`: `Verify(anchor, probe, vkey)` equals the independent `ReferenceVerify` on every reachable state.
- `TypeOk`: bounded source and probe logs, valid payloads and keys.

## Mutant sensitivity

Each mutant enables one anchor defect and is expected to violate `Inv`:

- `MutAcceptRollback` accepts any shorter probe log, breaking `RollbackRejected`;
- `MutAcceptExtension` accepts any longer probe log, breaking `ExtensionRejected`;
- `MutAcceptRewrite` validates the anchor's own mac over its own head, accepting a same-length rewrite;
- `MutIgnoreMac` skips the keyed-digest comparison, accepting tampered macs and wrong keys;
- `MutAcceptWrongKey` derives the keyed digest from a fixed key, accepting a wrong key;
- `MutAcceptEmptyKey` lets `anchor_from_log` seal an empty key;
- `MutAcceptInvalidLog` lets `anchor_from_log` seal a log that does not verify;
- `MutWrongOracle` inverts the independent oracle, breaking `VerifyIsReference`.
