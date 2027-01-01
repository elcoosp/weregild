# TLA+ model — PDF 1.7 well-formedness

`WER-16` covers the PDF 1.7 emitter and its validator: every invoice or credit note
must start with `%PDF-1.7`, end with `%%EOF`, carry a byte-accurate xref table and
pointer, validate with the expected page count, expose its exact subtotal, tax and
total, and be deterministic for identical inputs. This model checks that contract
over a finite invoice domain against an independent validator oracle.

`specs/weregild_pdf.tla` models `weregild.pdf/write.blood` (`build_pages`,
`render_invoice`) and `weregild.pdf/layout.blood` (`page_count_for_rows`):

- a finite scenario is one row count in `{0, 1, 5, 31, 32, 33, 64, 65}` crossed with
  five amount shapes (positive EUR, negative EUR, zero EUR, JPY, KWD), scanned by a
  deterministic index;
- the layout has `body(rows)` pages, `1` when `rows = 0` else `ceil(rows / 32)`, each
  page carrying its rows and a `Page p of M` label, and the final page carrying the
  `Subtotal:`, `Tax:` and `Total:` lines;
- the object layout is Catalog (1), Pages (2), then for each page `p` a Page object
  (`2p+1`) and a Contents stream (`2p+2`), with the shared Helvetica Font object
  (`3 + 2*body`) last; the Content `/Length`, Pages `/Count` and `/Kids` are exact;
- emitted offsets come from accumulating the byte length of each `id 0 obj ... endobj`
  block after the header; the xref table records the free entry 0 and one entry per
  object, `startxref` and the trailer `/Size` carry the xref offset and object count,
  and the document ends with `%%EOF`.

The independent validator oracle never calls the emitter accumulators:
`OracleWalk` recomputes object offsets from the emitted object bodies with its own
block-length arithmetic, `OracleXrefOk` checks the written xref entries, count and
pointers, `OracleHeaderOk` and `OracleFooterOk` check the framing bytes,
`OraclePageCount` counts the emitted `/Type /Page` objects and compares them with the
expected page count for the row count, and `OracleTotalsOk` checks the extracted
lines carry the exact amounts. `WrongOracle` shifts the oracle offsets by one, proving
`OracleAgreement` is not an identity copy of the implementation predicates.

| File | Role |
| --- | --- |
| `specs/weregild_pdf.tla` | model: scenarios, layout, objects, xref emitter, oracle, WER-16 invariants |
| `specs/weregild_pdf.cfg` | main config: all invariants, oracle agreement and determinism |
| `specs/weregild_pdf-mutant-wrong-header.cfg` | mutant: header is `%PDF-1.6` — must fail |
| `specs/weregild_pdf-mutant-missing-eof.cfg` | mutant: trailing `%%EOF` is missing — must fail |
| `specs/weregild_pdf-mutant-wrong-xref-offset.cfg` | mutant: xref entries are one byte high — must fail |
| `specs/weregild_pdf-mutant-missing-totals.cfg` | mutant: the totals block is omitted — must fail |
| `specs/weregild_pdf-mutant-nondeterministic-timestamp.cfg` | mutant: `/CreationDate` differs between renders — must fail |
| `specs/weregild_pdf-mutant-oracle-non-identity.cfg` | mutant: the oracle offsets are off by one — must fail |
| `tools/tla_pdf.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-16 mechanism note |
| `proof/tla_pdf.json` | gate record |

## Run

```sh
./tools/tla_pdf.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_PDF.md`,
`proof/tla_pdf.json` and the `inv.toml` WER-16 mechanism note citing the model
and the gate. It also self-tests that the zero-work and missing-INVARIANT guards fail.

## Invariants checked (main config)

- `TypeOk`: finite state domains and document shape.
- `ObjectLayoutOk`: object count `3 + 2*pages`, fixed object order and sequential ids.
- `HeaderOk`: the emitted document starts with `%PDF-1.7`.
- `FooterOk`: the emitted document ends with `%%EOF`.
- `XrefCountOk`: `k+1` xref entries with the free entry 0 first.
- `XrefEntryMatchesActual`: every written xref offset equals the object's actual byte
  offset in the emitted layout.
- `XrefPointerMatchesActual`: `startxref` and `xrefOffset` equal the actual xref table
  offset.
- `XrefSpansObjects`: object offsets are strictly increasing and inside
  `[0, xrefOffset)`.
- `ActualPagesOk`: the emitted Page objects equal the expected page count.
- `PageLabelsPresent`: every page carries its `Page p of M` label.
- `TotalsPresent`: the exact `Subtotal:`, `Tax:` and `Total:` lines are present.
- `Deterministic`: two renders of the same input are identical.
- `OracleAgreement`: the independent oracle report equals the implementation report
  predicate by predicate.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_pdf.cfg` | no error | 41 / 40 |
| `weregild_pdf-mutant-wrong-header.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_pdf-mutant-missing-eof.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_pdf-mutant-wrong-xref-offset.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_pdf-mutant-missing-totals.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_pdf-mutant-nondeterministic-timestamp.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_pdf-mutant-oracle-non-identity.cfg` | `Inv` violated (initial state) | 1 / 1 |

## Scope and caveats

- **Not extraction from Blood.** The model is a hand-written abstraction of the PDF
  writer, layout pagination, xref emitter and validator oracle; byte-level `pkg/pdf`
  parsing and the rendered page content remain covered by
  `weregild.pdf/pdf_validation_tests.blood` and `proof/wer16_pdf.json`.
- **Bounded invoice domain.** Eight row counts and five amount shapes over ASCII
  content streams; arbitrary UTF-8 text, clipping and extreme u64 sizes are covered by
  the Blood tests and the z3 structural lemma `proof/smt/wer16_pdf.smt2`.
- **Simplified content streams.** Row text in the model is a fixed line per row, so
  the model checks offsets, xref pointers and totals presence rather than the full
  layout text metrics, which stay in `weregild.pdf/layout_tests.blood` style coverage
  and `proof/wer16_pdf.json`.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
