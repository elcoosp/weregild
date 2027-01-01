# TLA+ model — credit-note numbering and idempotency

`WER-30` promises that `CreditLedger.next_number` issues sequential, gap-free,
zero-padded numbers (`PREFIX-000001`, `PREFIX-000002`, ...), that a credited
idempotency key replays its recorded note, and that a refused credit records
nothing. `specs/weregild_credit_number.tla` is the dedicated finite model of
that promise: the ledger counter, issued number history, credited totals, the
keyed journal, an outcome log and the credit commands.

## What the model encodes

From `weregild/credit.blood`:

- `CreditLedger.next_number` advances the ledger's counter by exactly one and
  formats `PREFIX-` + the body zero-padded to six digits; a body six digits or
  wider is returned unpadded (`CN-1000000`);
- `CreditLedger.apply` looks up the idempotency key first: an applied key
  returns its recorded note as `Replayed` without changing credited totals,
  journal or counter;
- a fresh note is applied only when its amount is positive and the invoice's
  cumulative credited stays at or below its gross cap; it appends one journal
  entry and updates the credited total;
- a refused credit records nothing, leaving totals, journal and counter
  unchanged.

Finite abstraction: one ledger with counter bounded at `MaxSeq = 5`, two
invoices with gross cap `Cap = 4`, two idempotency keys, amounts `{0, 1, 2}`
(0 is refused), at most `MaxJournal = 4` journal entries and `MaxOps = 4`
operations. The transition system explores every interleaving of:

- `NextNumber`: advance the counter by one and issue `CN-%06d`;
- `ApplyCredit`: replay a used key, apply a fresh in-bound note, or refuse a
  non-positive or over-cap credit, recording before/after fingerprints in the
  outcome log.

## Independent oracle

`OracleFormat` builds the number from repeated division by ten (`Digits`), then
left-pads with `Repeat("0", 6 - Len(Digits(n)))`. The implementation path
(`ImplBodyW`) instead extracts six fixed decimal positions by powers of ten and
only falls back to natural digits once the body reaches six digits. The two
never share a formula. `WrongOracle` shifts the oracle by one, showing the
agreement invariants are not an identity copy.

## Invariants checked (`Inv`)

- `TypeOk`: every ledger variable and outcome stays in its bounded domain;
- `SequentialGapFree`: `seq = Len(issued)` and the `j`-th issued number equals
  the oracle number for position `j` (sequential, gap-free);
- `NoDuplicates`: no issued number repeats;
- `CounterMatchesNumber`: the counter equals the issued count and the last
  issued number is `ImplFormat(seq)`;
- `OracleAgreement`: implementation format equals the independent oracle on 0,
  1, boundary and seven-digit bodies;
- `WidthBound`: `CN-000001`, `CN-999999`, `CN-1000000` — padded to six digits
  below 1,000,000, widened without truncation above;
- `NoDuplicateKeys`: an idempotency key appears at most once in the journal;
- `ReplayReturnsOriginal`: a replayed key returns its original recorded note;
- `ReplayNoMutation`: a replay leaves counter, journal length and credited
  totals unchanged;
- `FailedNoMutation`: a refused credit leaves counter, journal length and
  credited totals unchanged;
- `JournalConsistent`: per invoice, credited total equals the sum of journal
  amounts for that invoice.

## Files

| File | Role |
| --- | --- |
| `specs/weregild_credit_number.tla` | model: counter, issued history, journal, outcomes, commands, oracle |
| `specs/weregild_credit_number.cfg` | main config: all mutant flags off |
| `specs/weregild_credit_number-mutant-duplicate-key-new-note.cfg` | duplicate key records a new note — must fail |
| `specs/weregild_credit_number-mutant-failed-credit-mutates.cfg` | refused credit increments the counter — must fail |
| `specs/weregild_credit_number-mutant-gap-number.cfg` | counter advances by two — must fail |
| `specs/weregild_credit_number-mutant-duplicate-number.cfg` | non-first issue repeats the previous number — must fail |
| `specs/weregild_credit_number-mutant-wrong-padding.cfg` | five-digit padding — must fail |
| `specs/weregild_credit_number-mutant-oracle-non-identity.cfg` | oracle off by one — must fail |
| `tools/tla_credit_number.sh` | gate: runs all seven configs and checks expected verdicts |
| `proof/tla_credit_number.json` | gate record |

## Run

```sh
./tools/tla_credit_number.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override
with `TLC_SH=...`). TLC exits 12 on an invariant violation. The gate fails on
zero work (no configs or no generated states), requires `INVARIANT Inv` in
every config, self-tests the zero-work and missing-INVARIANT guards, and
requires this document, `proof/tla_credit_number.json` and the `inv.toml`
`WER-30` mechanism note citing the model and the gate.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_credit_number.cfg` | no error | 1811945 / 414745 |
| `weregild_credit_number-mutant-duplicate-key-new-note.cfg` | `Inv` violated (expected) | 247 / 207 |
| `weregild_credit_number-mutant-failed-credit-mutates.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_credit_number-mutant-gap-number.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_credit_number-mutant-duplicate-number.cfg` | `Inv` violated (expected) | 63 / 53 |
| `weregild_credit_number-mutant-wrong-padding.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_credit_number-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

No new implementation defect was found; the credit ledger issues sequential
gap-free zero-padded numbers, replays a used key with the recorded note and
records nothing on a refused credit on this finite domain. The mutants pin the
numbering, padding, counter and idempotency rules.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the
  credit ledger numbering and idempotency bookkeeping; it does not model
  decimal rounding, note totals, invoice line arithmetic or
  `CreditLedger.from_parts` validation.
- **Small domain.** One ledger, two invoices, two keys, a four-entry journal
  and four operations; this is a bounded exhaustive check, not a proof for
  arbitrary ledgers.
- **Counter boundary.** `u64::MAX` overflow refusal is covered by the existing
  numbering tests and SMT proof, not by this finite model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
