# TLA+ model — e-invoice UBL 2.1 / EN 16931 XML

`WER-31` covers `weregild.einvoice.to_ubl`: an issued invoice renders as a
deterministic UBL 2.1 `Invoice` document whose tax total, legal monetary
totals and per-line nets equal the invoice arithmetic, whose every text
field is XML-escaped, and which refuses an empty or voided invoice, a blank
number, an incomplete party or a malformed issue date with a declared
`EinvoiceError`. This model checks that contract over finite invoice data
against an independent validator oracle.

`specs/weregild_einvoice.tla` models `weregild/einvoice.blood` (`escape_xml`,
`valid_issue_date`, `xml_text_ok`, `party_checked`, `to_ubl`):

- a finite scenario is one invoice record — status (`Issued`, `Draft`,
  `Void`), number, currency (`EUR` 2, `JPY` 0, `KWD` 3 minor digits), issue
  date, seller and buyer parties, and 0..2 lines with description, quantity
  in tenths, unit price in minor units and a VAT rate in basis points —
  crossed into 15 deterministic cases scanned by a case index;
- line net = `round_half_even(price * qty_tenths, 10)`, line tax =
  `round_half_even(net * vat_bps, 10000)`, subtotal = sum of nets, tax total
  = sum of taxes, total = subtotal + tax;
- an accepted invoice builds a UBL element tree: `cbc:ID`, `cbc:IssueDate`,
  `cbc:DocumentCurrencyCode`, both parties (`cbc:Name`, `cbc:CompanyID`,
  `cbc:IdentificationCode`), `cbc:TaxAmount`, `cbc:LineExtensionAmount`,
  `cbc:TaxExclusiveAmount`, `cbc:TaxInclusiveAmount`, `cbc:PayableAmount`
  and one line block per line (`cbc:ID`, `cbc:InvoicedQuantity`,
  `cbc:LineExtensionAmount`, `cbc:Name`, `cbc:Percent`, `cbc:PriceAmount`);
  every text leaf passes through XML escaping of `& < > " '`;
- `to_ubl` refuses a void or empty invoice (`EmptyInvoice`), a blank number
  (`MissingNumber`), a blank seller or buyer field (`MissingPartyName`,
  `MissingPartyVat`, `MissingPartyCountry`) and a date that is not a real
  calendar day `YYYY-MM-DD` (`BadIssueDate`), leap years included.

The independent validator oracle never calls the emitter predicates or its
tree, and every oracle-owned helper lives inside a marked oracle block
(`ORACLE-BEGIN`/`ORACLE-END`), which the gate statically checks for any
implementation symbol. `ParseXml` scans the emitted document string left to
right, splitting the declaration, root open tag, leaf open tags with
attributes, leaf text and closing tags, and reports a parse failure on any
malformed structure. `OracleLeaves` re-derives the expected element sequence
from the scenario with its own right-to-left escaper (`OEscChar`), its own
digit writer, padding and minor-unit formatter (`OInt`, `OPriceText`,
`OPercentText`, `OQuantityText`), its own half-even rounding and totals
(`ORound`, `OLineNet`, `OSubtotal`, `OTaxTotal`, `OTotal`), its own attribute
literal (`OAttr`), its own blank check (`OBlank`), its own date oracle with its
own digit parser, digit set, leap rule and month-length table (`ODigitVal`,
`ODigitSet`, `OLeapOf`, `ONum`, `OracleValidDate`) and its own
declaration/root literals (`ODecl`, `ORootOpen`, `ORootClose`) — no
implementation helper is shared. `SafeEntityText` checks that every parsed text
leaf carries no raw `<` or `>` and that every `&` begins one of the five
predefined entities. `OracleOk` compares the parsed document with `OracleLeaves`
and the refusal outcome with `OracleStatus`. `WrongOracle` perturbs the oracle's
tax total expectation, and the helper-sensitivity mutants perturb only
implementation helpers while the oracle stays independent, proving
`OracleAgreement` is not an identity copy of the implementation predicates.
`SwapParties` emits the buyer party before the seller party: every other
invariant still holds, so only oracle agreement on the ordered element tree
catches it. `WrongDigitVal` maps `'4'` to 5 in the implementation date digit
parser, which the old oracle that shared `DigitVal` could not see; the
independent `ODigitVal` catches it.

| File | Role |
| --- | --- |
| `specs/weregild_einvoice.tla` | model: finite invoices, rounding, escaping, element tree, XML parser, oracle, WER-31 invariants |
| `specs/weregild_einvoice.cfg` | main config: all invariants, oracle agreement and determinism |
| `specs/weregild_einvoice-mutant-unescaped-ampersand.cfg` | mutant: `&` is emitted raw — must fail |
| `specs/weregild_einvoice-mutant-totals-mismatch.cfg` | mutant: `TaxAmount` is one minor unit too high — must fail |
| `specs/weregild_einvoice-mutant-missing-line-net.cfg` | mutant: per-line `LineExtensionAmount` omitted — must fail |
| `specs/weregild_einvoice-mutant-wrong-total.cfg` | mutant: `PayableAmount` is one minor unit too high — must fail |
| `specs/weregild_einvoice-mutant-empty-number-accepted.cfg` | mutant: a blank invoice number is accepted — must fail |
| `specs/weregild_einvoice-mutant-nondeterministic-output.cfg` | mutant: the document carries the render call index — must fail |
| `specs/weregild_einvoice-mutant-oracle-non-identity.cfg` | mutant: oracle expects `TaxAmount` one minor unit high — must fail |
| `specs/weregild_einvoice-mutant-wrong-escape-map.cfg` | mutant: implementation escapes `<` as `&LT;` — must fail |
| `specs/weregild_einvoice-mutant-wrong-price-format.cfg` | mutant: implementation formats amounts with a comma — must fail |
| `specs/weregild_einvoice-mutant-wrong-quantity-format.cfg` | mutant: implementation prints raw quantity tenths — must fail |
| `specs/weregild_einvoice-mutant-wrong-rounding.cfg` | mutant: implementation truncates instead of half-even — must fail |
| `specs/weregild_einvoice-mutant-wrong-blank.cfg` | mutant: implementation treats only empty string as blank — must fail |
| `specs/weregild_einvoice-mutant-wrong-leap.cfg` | mutant: implementation never accepts a leap day — must fail |
| `specs/weregild_einvoice-mutant-wrong-attr.cfg` | mutant: implementation spells `currencyId` lower-case — must fail |
| `specs/weregild_einvoice-mutant-wrong-digit-val.cfg` | mutant: implementation date digit parser maps `'4'` to 5 — must fail (missed by an oracle sharing `DigitVal`) |
| `specs/weregild_einvoice-mutant-swap-parties.cfg` | mutant: buyer party leaves precede the seller party leaves — must fail only via oracle agreement |
| `tools/tla_einvoice.sh` | gate: runs all seventeen configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, checks oracle structural independence and self-tests that `OracleAgreement` is load-bearing, and checks docs, proof JSON and the WER-31 mechanism note |
| `proof/tla_einvoice.json` | gate record |

## Run

```sh
./tools/tla_einvoice.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override
with `TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero
work, requires `INVARIANT Inv` in every config, and requires
`docs/TLA_EINVOICE.md`, `proof/tla_einvoice.json` and the `inv.toml` WER-31
mechanism note citing the model and the gate. It self-tests that the zero-work
and missing-INVARIANT guards fail, checks that the marked oracle blocks call no
implementation symbol (and rejects a leaking oracle in a self-test), and
self-tests that `OracleAgreement` is load-bearing: the swap-parties mutant
fails with the clause and escapes when the clause is removed from `Inv`.

## Invariants checked (main config)

- `TypeOk`: case index in the finite domain and the output is `ToUbl(case, 1)`.
- `RefusalsTyped`: accepted/refused matches the independent oracle status and
  every refusal carries the typed error name.
- `Deterministic`: two renders of the same invoice are identical.
- `TotalsMatch`: emitted `TaxAmount`, `LineExtensionAmount` (legal total),
  `TaxExclusiveAmount`, `TaxInclusiveAmount` and `PayableAmount` equal the
  invoice arithmetic exactly.
- `LinesMatch`: one `InvoiceLine` per line with matching net, name, quantity,
  VAT percent and unit price.
- `EscapingSafe`: every parsed text leaf is entity-safe (no raw `<` or `>`,
  every `&` starts a predefined entity) and every tree text leaf escapes to a
  safe string.
- `DocWellFormed`: declaration, UBL root open tag, ordered tags and closing
  tag parse cleanly.
- `OracleAgreement`: the independent oracle report equals the implementation
  report predicate by predicate.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_einvoice.cfg` | no error | 16 / 15 |
| `weregild_einvoice-mutant-unescaped-ampersand.cfg` | `Inv` violated (case 2) | 2 / 2 |
| `weregild_einvoice-mutant-totals-mismatch.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-missing-line-net.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-wrong-total.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-empty-number-accepted.cfg` | `Inv` violated (case 7) | 7 / 7 |
| `weregild_einvoice-mutant-nondeterministic-output.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-oracle-non-identity.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-wrong-escape-map.cfg` | `Inv` violated (case 2) | 2 / 2 |
| `weregild_einvoice-mutant-wrong-price-format.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-wrong-quantity-format.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-wrong-rounding.cfg` | `Inv` violated (case 4) | 4 / 4 |
| `weregild_einvoice-mutant-wrong-blank.cfg` | `Inv` violated (case 7) | 7 / 7 |
| `weregild_einvoice-mutant-wrong-leap.cfg` | `Inv` violated (case 2) | 2 / 2 |
| `weregild_einvoice-mutant-wrong-attr.cfg` | `Inv` violated (initial state) | 1 / 1 |
| `weregild_einvoice-mutant-wrong-digit-val.cfg` | `Inv` violated (case 2) | 2 / 2 |
| `weregild_einvoice-mutant-swap-parties.cfg` | `Inv` violated (initial state) | 1 / 1 |

## Scope and caveats

- **Not extraction from Blood.** The model is a hand-written abstraction of
  the e-invoice emitter, escaping, element tree and validator oracle;
  byte-level XML parsing and the CLI path remain covered by
  `weregild/einvoice_tests.blood` and `proof/wer31_einvoice.json`.
- **Bounded invoice domain.** Fifteen scenarios over EUR/JPY/KWD amounts,
  three statuses, metacharacter and blank text probes and eleven date probes;
  arbitrary UTF-8 text, control characters (`InvalidCharacter`) and extreme
  quantities/amounts are covered by the Blood tests and the z3 string lemma
  `proof/smt/wer31_einvoice_escape.smt2`.
- **Flat element model.** The UBL tree is a flat sequence of leaf elements
  under the `Invoice` root (no nested party/inline grouping), so the model
  checks element order, escaping, attributes, amounts and refusals rather
  than the full namespace-qualified nesting, which stays in the Blood tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified
  checker.
