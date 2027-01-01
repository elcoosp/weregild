# TLA+ model — invoice-book numbering

`WER-22` promises sequential, gap-free, zero-padded numbering per `InvoiceBook`:
`PREFIX-000001`, `PREFIX-000002`, ... with the counter advancing by one per issuance.
`specs/weregild_invoice_number.tla` is the dedicated finite model of that promise:
per-book counters, sequential and concurrent issuance, persistence/reopen, the
`PREFIX-%06d` format, the width bound and the overflow guard.

## What the model encodes

From `weregild/invoice.blood`:

- each `InvoiceBook` owns a counter starting at 0; `next_number` advances it by one
  and formats `PREFIX-` + the body zero-padded to six digits;
- a body six digits or wider is returned unpadded (`PREFIX-1000000`);
- `from_parts` refuses a counter at `u64::MAX`, and `next_number` fails
  `std.Overflow` there instead of wrapping;
- persistence saves the counter with the book, so a reopened book continues the
  same sequence with no gap and no repeat;
- concurrent issuance is serialized (each issuance is an atomic
  read-increment-write), so two concurrent issuances claim two consecutive numbers.

Finite abstraction: two books (`INV` and `CR`), counters bounded at `MaxSeq = 6`, at
most `MaxOps = 3` operations, and issued-number histories per book. TLC integers are
32-bit, so the `u64::MAX` guard is modelled at the finite boundary `OverflowAt ==
MaxSeq`; the guard shape is identical (refuse, never wrap, never truncate). The
transition system explores every interleaving of:

- `Issue(b)`: one number from book `b`'s counter, saved durably;
- `ConcurrentIssue(b)`: two simultaneous issuances on book `b`, serialized into two
  consecutive numbers;
- `Reopen(b)`: a reopened book restores its durable counter.

## Independent oracle

`OracleFormat` builds the number from repeated division by ten (`Digits`), then
left-pads with `Repeat("0", 6 - Len(Digits(n)))`. The implementation path
(`ImplBodyW`) instead extracts six fixed positions by powers of ten and only falls
back to natural digits once the body reaches six digits. The two never share a
formula. `WrongOracle` shifts the oracle by one, showing the agreement invariants are
not an identity copy.

## Invariants checked (`Inv`)

- `TypeOk`: counters, saved counters, operation count and issued history lengths stay
  in their bounded domains;
- `SequentialGapFree`: per book, the j-th issued number equals the oracle number for
  position j, and the book counter equals the count issued (sequential, gap-free);
- `NoDuplicates`: no emitted number repeats within or across books;
- `PerBookIndependent`: each book starts at its own `PREFIX-000001` and advances its
  own counter, independent of the other book;
- `OracleAgreement`: implementation format equals the oracle on 0, 1, boundary and
  seven-digit bodies;
- `WidthBound`: `INV-000001`, `INV-999999`, `INV-1000000`, `CR-000001`, `CR-123456`
  — padded to six digits below 1,000,000, widened without truncation above;
- `OverflowBound`: the boundary counter is refused `Overflow`; the counter below it
  formats its successor;
- `PersistenceOk`: the durable counter equals the live counter, so a reopened book
  continues the same sequence.

| File | Role |
| --- | --- |
| `specs/weregild_invoice_number.tla` | model: counters, issuance, persistence, format, oracle |
| `specs/weregild_invoice_number.cfg` | main config: all mutant flags off |
| `specs/weregild_invoice_number-mutant-skip-number.cfg` | counter +2 — must fail |
| `specs/weregild_invoice_number-mutant-duplicate-number.cfg` | repeats a number — must fail |
| `specs/weregild_invoice_number-mutant-wrong-padding.cfg` | five-digit padding — must fail |
| `specs/weregild_invoice_number-mutant-shared-counter.cfg` | shared counter across books — must fail |
| `specs/weregild_invoice_number-mutant-rollback-gap.cfg` | stale reopen counter — must fail |
| `specs/weregild_invoice_number-mutant-oracle-non-identity.cfg` | oracle off by one — must fail |
| `specs/weregild_invoice_number-mutant-lost-update.cfg` | concurrent lost update — must fail |
| `specs/weregild_invoice_number-mutant-overflow-accepted.cfg` | overflow guard dropped — must fail |
| `tools/tla_invoice_number.sh` | gate: runs all nine configs and checks expected verdicts |
| `proof/tla_invoice_number.json` | gate record |

## Run

```sh
./tools/tla_invoice_number.sh
```

The gate uses a pinned sTLA+ runner: `$TLC_SH` when set, else `tools/tla/tlc.sh`,
else `tlc.sh` on `PATH`. It fails on zero work (no configs, no generated states),
requires `INVARIANT Inv` in every config, self-tests the zero-work and
missing-INVARIANT guards, treats TLC exit 12 as an invariant violation, and requires
this document, `proof/tla_invoice_number.json` and the `inv.toml` `WER-22` mechanism
note citing the model and gate.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

- main: no error; 89 states generated, 41 distinct;
- mutant-skip-number: `Inv` violated as expected; 2/2 states;
- mutant-duplicate-number: `Inv` violated as expected; 6/6 states;
- mutant-wrong-padding: `Inv` violated in the initial state; 1/1 states;
- mutant-shared-counter: `Inv` violated as expected; 7/7 states;
- mutant-rollback-gap: `Inv` violated as expected; 10/10 states;
- mutant-oracle-non-identity: `Inv` violated in the initial state; 1/1 states;
- mutant-lost-update: `Inv` violated as expected; 4/4 states;
- mutant-overflow-accepted: `Inv` violated in the initial state; 1/1 states.

## Scope and caveats

The model is a bounded sensitivity check (two books, counters at most 6, three
operations) of the numbering state relation, the formatter and the persistence and
concurrency interleavings. The unbounded counter argument (strictly increasing,
gap-free, format injectivity) lives in `proof/smt/wer22_numbering.smt2`, cited by
`WER-22` in `inv.toml`; `docs/TLA_LIFECYCLE.md` covers lifecycle numbering as well.
The `u64::MAX` overflow boundary is represented at a finite counter bound because TLC
integers are 32-bit.
