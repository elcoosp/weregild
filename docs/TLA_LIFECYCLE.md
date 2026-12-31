# TLA+ model — invoice lifecycle and sequential numbering

`WER-04` covers the invoice lifecycle transition relation and the absorption of `Paid` and
`Void`; `WER-22` covers sequential, gap-free, zero-padded numbering per `InvoiceBook`. This
model gives both a finite state-machine check (full proofs live in the SMT artifacts cited
in `inv.toml`).

`specs/weregild_lifecycle.tla` models `weregild/invoice.blood`:

- `InvoiceStatus` has `Draft`, `Issued`, `Paid` and `Void`; legal transitions are
  `Draft -> Issued` (issue), `Issued -> Paid`, and `Draft | Issued -> Void`
  (`add_line` is Draft-only and modeled as issuing into `Issued`);
- `Paid` and `Void` are terminal: once sealed, an invoice's status stays in
  `{Paid, Void}`;
- `InvoiceBook.next_number` emits `PREFIX-000001`, `PREFIX-000002`, ... per book, advancing
  the counter by exactly one per call, with two books (`INV` and `CR`).

The finite abstraction has four invoices over two books, at most six operations and
counters bounded at 4. The model checks `Inv`:

- `TypeOk`: statuses, sealed set, counters and operation count stay in their domains;
- `SealedTerminal`: every `Paid` or `Void` invoice stays `Paid` or `Void`;
- `NumberingOk`: the k-th number issued by a book equals `PREFIX-00000k` and the counter
  equals the number of the book's issued numbers.

| File | Role |
| --- | --- |
| `specs/weregild_lifecycle.tla` | model: lifecycle transitions, sealed set, per-book numbering |
| `specs/weregild_lifecycle.cfg` | main config: all legality flags off |
| `specs/weregild_lifecycle-mutant-reopen.cfg` | mutant: `Paid -> Draft` allowed — must fail |
| `specs/weregild_lifecycle-mutant-void-exit.cfg` | mutant: `Void -> Issued` allowed — must fail |
| `specs/weregild_lifecycle-mutant-duplicate.cfg` | mutant: a book reuses its previous number — must fail |
| `specs/weregild_lifecycle-mutant-gap.cfg` | mutant: the counter skips a number — must fail |
| `specs/weregild_lifecycle-mutant-format.cfg` | mutant: wrong prefix/padding — must fail |
| `tools/tla_lifecycle.sh` | gate: runs all six configs and checks expected verdicts |
| `proof/tla_lifecycle.json` | gate record |

## Run

```sh
./tools/tla_lifecycle.sh
```

The gate uses a pinned sTLA+ runner: `$TLC_SH` when set, else `tlc.sh` on `PATH`, else the
vendored copy at `tools/tla/tlc.sh`. The gate fails on zero work and requires
`INVARIANT Inv` in every config, this document, `proof/tla_lifecycle.json`, and the
`inv.toml` `WER-04` / `WER-22` mechanism notes citing the model and gate.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

- main: no error; 3297 states generated, 1138 distinct;
- mutant-reopen: `Inv` violated as expected; 96 states generated, 72 distinct;
- mutant-void-exit: `Inv` violated as expected; 48 states generated, 43 distinct;
- mutant-duplicate: `Inv` violated as expected; 10 states generated, 10 distinct;
- mutant-gap: `Inv` violated as expected; 2 states generated, 2 distinct;
- mutant-format: `Inv` violated as expected; 2 states generated, 2 distinct.

## Scope and caveats

The model abstracts `add_line` to the Draft state and does not model line totals, amounts or
the idempotency journal (covered by the WER-01/WER-02 models). It has two books over a
bounded counter and a bounded operation count, so it is a bounded sensitivity check of the
state relation and number format rather than an unbounded proof; the SMT proofs cited in
`inv.toml` cover the unbounded counter argument.
