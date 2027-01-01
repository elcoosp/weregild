# weregild — durable store (`weregild.store`)

`weregild.store/store.blood` persists invoices, books, credit ledgers, usage events, the
hash-chained audit log, anchors, reconciliation and refund journals, settled journals and
customer statements as deterministic, line-based UTF-8 documents. It is the durable file
adapter edge (`caps: [.Fs, .Clock]`); the pure library stays `caps: []` (the CLI, fuzz and
gates edges also declare `.Fs` for their own read-only or output paths).

Public API:

- `save_invoice` / `load_invoice`
- `save_book` / `load_book`
- `save_credit_ledger` / `load_credit_ledger`
- `save_events` / `load_events`
- `save_audit` / `append_audit` / `load_audit` / `load_audit_payloads` /
  `load_audit_checked` / `verify_audit_file`
- `save_invoice_with_audit`
- `save_reconciliation` / `load_reconciliation`
- `save_refund_journal` / `load_refund_journal`
- `save_settled_journal` / `load_settled_journal`
- `save_statement` / `load_statement`
- `save_anchor` / `load_anchor`
- `acquire_lock` / `acquire_lock_ttl` / `release_lock` / `lock_is_held`,
  `lock_exclusive` / `unlock_exclusive`
- every document writer above has a `_locked` twin

## On-disk format

Tabs separate fields, newlines terminate lines, no regex is used anywhere. The first line is
the header:

```
WEREGILD-STORE<TAB>1
```

It is followed by zero or more sections, each introduced by a literal line and appearing at
most once, in any order:

```
@invoice
CUR<TAB><ISO 4217 code: three uppercase ASCII letters>
NUMBER<TAB><escaped text>
STATUS<TAB>Draft|Issued|Paid|Void
LINES<TAB><count u64>
LINE<TAB><escaped description><TAB><quantity decimal><TAB><unit amount decimal><TAB><vat bps u32>
```

```
@book
CUR<TAB><ISO 4217 code>
SEQ<TAB><sequence u64>
JOURNAL<TAB><count u64>
ENTRY<TAB><escaped key>
<invoice body rows, as in @invoice>
CURRENT
<invoice body rows>
```

```
@credit
CUR<TAB><ISO 4217 code>
SEQ<TAB><sequence u64>
CREDITED<TAB><count u64>
VIEW<TAB><escaped invoice number><TAB><gross decimal><TAB><credited decimal>
JOURNAL<TAB><count u64>
<credit journal entries>
```

```
@events
COUNT<TAB><count u64>
EVENT<TAB><escaped id><TAB><escaped metric><TAB><quantity decimal><TAB><at u64>
```

```
@audit
COUNT<TAB><count u64>
ENTRY<TAB><seq u64><TAB><prev hex><TAB><payload_hash hex><TAB><hash hex>
PAYLOAD<TAB><escaped payload>
```

```
@recon
CUR<TAB><ISO 4217 code>
UNAPPLIED<TAB><minor units, i64>
COUNT<TAB><count u64>
SETTLE<TAB><escaped invoice number><TAB><gross minor><TAB><paid minor><TAB><outstanding minor>
```

```
@refunds
CUR<TAB><ISO 4217 code>
UNAPPLIED<TAB><minor units, i64>
SETTLES<TAB><count u64>
SETTLE<TAB><escaped invoice number><TAB><gross minor><TAB><paid minor><TAB><outstanding minor>
REFUNDS<TAB><count u64>
REFUND<TAB><escaped invoice number><TAB><amount minor><TAB><escaped reason><TAB><escaped date>
```

```
@settled
CUR<TAB><ISO 4217 code>
UNAPPLIED<TAB><minor units, i64>
SETTLES<TAB><count u64>
SETTLE<TAB><escaped invoice number><TAB><gross minor><TAB><paid minor><TAB><outstanding minor>
FEES<TAB><count u64>
FEE<TAB><escaped invoice number><TAB><fee minor>
```

```
@statement
<JSON wire form of a StatementDoc, one line from weregild.billing.encode_statement>
```

Which writer emits which section:

| Function | Sections written |
|---|---|
| `save_invoice` | `@invoice` |
| `save_book` | `@book` |
| `save_credit_ledger` | `@credit` |
| `save_events` | `@events` |
| `save_audit`, `append_audit` | `@audit` |
| `save_invoice_with_audit` | `@invoice`, then `@audit` |
| `save_reconciliation` | `@recon` |
| `save_refund_journal` | `@refunds` |
| `save_settled_journal` | `@settled` |
| `save_statement` | `@statement` |

`NUMBER`, line descriptions, event ids/metrics, audit payloads and the `@refunds` and
`@settled` invoice numbers, refund reasons and dates escape backslash, tab,
newline and carriage return as `\\`, `\t`, `\n` and `\r`; all other bytes (including UTF-8)
pass through unchanged. Decimal quantities and amounts are exact `Decimal.to_str` text,
never binary floats. Currency codes are validated on write and must match the caller's `cur`
type on `load_invoice`, otherwise the load fails `std.Malformed`.

Loading is strict: a missing header, an unknown or duplicate section, an empty line, a
section present without the requested rows, a wrong row count, an unknown status, a malformed
decimal/u64, or an invalid event fails `std.Malformed`; a missing file fails
`std.sys.IoError`. Sections other than the requested one are ignored by that loader.

## Atomicity mechanism

Every write (including `append_audit` and `save_invoice_with_audit`) goes through a private
`durable_write`, which delegates to `std.sys.Fs.write_durable` with
`std.os.SyncMode.Stable`:

1. Create an exclusive sibling temporary file `.<leaf>.blood-tmp-<pid>-<n>` with
   `OpenHow.CreateNew` (`O_EXCL`, mode `0644` masked by `umask`), seeded by
   `std.sys.Fs.temp_seed`.
2. Write every byte, sync the file (`fsync` on Linux, `F_FULLFSYNC` on macOS) and close
   the descriptor.
3. Rename the temporary file over the target in one atomic step.
4. Sync the containing directory (`std.sys.Fs.sync_dir_os`).

Any failure before the rename succeeds unlinks the temporary file and leaves an existing
target intact. Only the rename is the publish point, so a reader observes either the complete
old file or the complete new file — never a partially written document.

`WER-26` proves this on a bounded crash-prefix model: `weregild.store/store_tests.blood`
injects a rename failure through a forwarding `Fs` layer (`Fs.FailRename`, overriding
`rename_os` and `rename`), plants stale temporary files, targets an unwritable path (a
directory), and checks both the interrupted and the successful `append_audit` branches.

## Recovery semantics

- A handled write failure leaves the previous file byte-for-byte intact; the original
  document still loads and verifies.
- A stale temporary file left behind by a process kill (which does not run cleanup) does not
  corrupt anything: `load_invoice`, `load_events`, `load_audit`, `load_audit_payloads`,
  `load_audit_checked` and `verify_audit_file` read only the target path.
- A successful save leaves exactly one file at the target and no `.tmp` or `.blood-tmp-*`
  leftover from that save.
- An interrupted `append_audit` leaves the previously stored chain verifying; a completed
  `append_audit` leaves the extended chain verifying. There is no third, torn state.
- The store does not adopt or delete stale temporary files itself. They are inert and may be
  removed by an operator; deleting them never affects the target.

## Loaded-audit verification contract

Every typed audit load (`load_audit`, `load_audit_payloads`, `load_audit_checked`) and the
stored prefix read by `append_audit` re-derives the chain:

1. Parse each stored `ENTRY`/`PAYLOAD` pair.
2. Append each payload to a fresh `weregild.AuditLog`, recomputing `seq`, `prev`,
   `payload_hash` and `hash` with the same SHA-256 chain as the in-memory log.
3. Compare all four hex fields against the stored values, entry by entry.

A mismatch in any payload, sequence, previous-hash, payload-hash or entry-hash field fails
`StoreError.Tampered` from the typed loaders, or returns `false` from `verify_audit_file`.
Structural malformation still fails `std.Malformed`; a missing file fails `std.sys.IoError`.
`save_audit` and `save_invoice_with_audit` verify the chain before writing, and
`append_audit` additionally requires the stored prefix to match the supplied log entry for
entry (a diverging log fails `std.Malformed` and the file is not rewritten).

## Limitations

- **Durability boundary.** The file and its directory are synced (`SyncMode.Stable`), so
  a crash before the file sync keeps the old file and a crash after the directory sync
  keeps the new one; a crash between the rename and the directory sync can lose the new
  directory entry on some filesystems, and a failed directory sync reports
  `std.sys.IoError` with the new file already in place. There is still no multi-file
  transaction and no protection against a concurrent plain `save_*` (last rename wins).
- **Full-rewrite tampering.** The chain detects edits to a stored payload or entry while the
  rest of the file is unchanged. An attacker who can rewrite the whole file and recompute
  every hash can produce a self-consistent document; anchor `AuditLog.head` (or the root)
  outside the file to detect wholesale rewrites.
- **Kernel-held OS lock.** `lock_exclusive(path)` opens or creates `<path>.oslock` and
  takes a non-blocking exclusive OS advisory lock (`flock`); a competing holder fails
  `std.Malformed`, and `unlock_exclusive(guard)` releases it. The kernel releases it on
  process death, so there is no stale lock to steal. It is independent from the
  `<path>.lock` existence lock below.
- **Single-writer lock.** `acquire_lock(path)` creates `<path>.lock` with an exclusive
  create (a second acquire fails `std.Malformed`), `release_lock(path)` removes it
  idempotently and `lock_is_held(path)` reports whether it exists. Every document writer
  has a locked variant — `save_invoice_locked`, `save_book_locked`,
  `save_credit_ledger_locked`, `save_events_locked`, `save_audit_locked`,
  `append_audit_locked`, `save_invoice_with_audit_locked`, `save_anchor_locked`,
  `save_reconciliation_locked`, `save_refund_journal_locked`, `save_settled_journal_locked` and `save_statement_locked`: it acquires `<path>.lock` first (a held lock fails
  `std.Malformed` without touching the document), runs the plain writer, and releases the
  lock on success and on failure (a release error during unwinding never masks the writer's
  failure), so a failed save never leaves the lock held. The plain `save_*` writers stay
  unchanged and advisory for callers that bracket a whole read-modify-write themselves.
  `acquire_lock_ttl(path, ttl_ms)` records the creation wall time in the lock file and
  steals a lock whose recorded age exceeds `ttl_ms` (only a lock without a readable
  creation timestamp is never stolen, so plain `acquire_lock` locks keep the caller's
  stale policy). Mutual exclusion covers cooperating writers only; every reader still sees
  a complete old-or-new file.
- **Whole-file memory.** Loaders read the entire document into memory; there is no
  streaming or partial update. `append_audit` rewrites the full audit section.
