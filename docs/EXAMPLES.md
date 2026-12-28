# weregild — examples

The `examples` workspace member (`weregild.examples`) contains two runnable Blood programs
that exercise the public weregild surface end to end. Both use exact decimal amounts only,
return deterministic output, declare their failure sets, and exit `0` on success or `1`
after printing one error line.

## Build and run

From the repository root with Blood `0.0.25` on `PATH`:

```sh
export PATH="$HOME/.blood/bin:$PATH"
DB=/tmp/wg-examples-db

blood --db "$DB" check examples
blood --db "$DB" lint examples

blood --db "$DB" build weregild.examples.quickstart.main -o /tmp/wg-example
/tmp/wg-example [output.pdf]

blood --db "$DB" build weregild.examples.usage_to_invoice.main -o /tmp/wg-usage-example
/tmp/wg-usage-example
```

The quickstart takes one optional argument: the PDF output path. It defaults to
`/tmp/weregild-example.pdf`. The durable store copy is written next to it as
`<output>.store`, so the default store path is `/tmp/weregild-example.pdf.store`.

## quickstart.blood

`weregild.examples.quickstart.main` walks the full surface in order:

1. Constructs EUR `Money` values with exact decimal parsing (`Money.parse`) and exact
   addition (`Money.add`).
2. Looks up the France standard VAT rate with `weregild.vat.rule_for(.FR, .Standard)` and
   computes net/tax/gross with `weregild.tax.breakdown`.
3. Builds two `LineItem`s and a Draft invoice, issues and pays it through `InvoiceBook`
   under explicit `IdempotencyKey`s, then repeats the pay key to show a `Replayed` outcome.
4. Prorates a 30-day EUR 300.00 subscription for 10 kept days with
   `weregild.proration.prorate`.
5. Ingests three usage events into a `UsageLedger` (one duplicate is refused as
   `Duplicate`) and rates the 25-unit total against a three-tier graduated `PricePlan`.
6. Converts the first invoice total from EUR to USD with `weregild.fx.eur_to` and the
   bundled reference rate table.
7. Appends two entries to an `AuditLog` and verifies the hash chain.
8. Runs `weregild.billing.run` for a second invoice, writes the rendered PDF 1.7 bytes to
   the output path, and prints the exact totals.
9. Saves the billed invoice with `weregild.store.save_invoice` and reloads it with
   `weregild.store.load_invoice`.

Expected output for the default run (`/tmp/wg-example` with no arguments):

```text
weregild quickstart
money: EUR 100.00 + EUR 25.00 = EUR 125.00
vat: FR standard 20.00% net=EUR 100.00 tax=EUR 20.00 gross=EUR 120.00
invoice: INV-2026-001 lines=2 subtotal=EUR 400.00 tax=EUR 80.00 total=EUR 480.00
lifecycle: issue=APPLIED status=Issued pay=APPLIED status=Paid
replay: pay=REPLAYED applied_keys=2 status=Paid
proration: 10/30 of EUR 300.00 = EUR 100.00
usage: api_calls quantity=25.00 tiers=2 [EUR 1.00,EUR 0.75] charge=EUR 1.75 ingest=Accepted/Duplicate/Accepted
fx: EUR 480.00 -> USD 519.50
audit: entries=2 verified=true digest=93a19dacdb7229dd1968553a0d3a5489228b86f931e2f038b3ea36ab861fdb27
billing: INV-2026-002 applied=true lines=2 subtotal=EUR 201.75 tax=EUR 40.35 total=EUR 242.10
pdf: wrote /tmp/weregild-example.pdf bytes=1321
store: reloaded INV-2026-002 status=Issued lines=2 total=EUR 242.10
done
```

With an explicit output path, only the `pdf:` line changes to echo that path; the PDF itself
starts with `%PDF-1.7` and ends with `%%EOF` (1,321 bytes for this input).

INV-ids demonstrated: `WER-01` (invoice conservation), `WER-02` (idempotent replay and
unchanged book), `WER-04` (Draft -> Issued -> Paid lifecycle), `WER-05` (hash-chained audit
and `verify`), `WER-06` (single exact rounding), `WER-08` (exact `Money.parse`), `WER-11`
(FR VAT lookup and breakdown), `WER-12` (proration bounds), `WER-13` (usage duplicate
refusal), `WER-14` (FX single rounding), `WER-16` (PDF 1.7 well-formedness), `WER-17`
(declared failures instead of traps), `WER-18` (money scale invariant), `WER-19` (billing
run conservation and PDF), `WER-23` (graduated tier rating), `WER-24` (cycle geometry), and
`WER-26` (atomic store save/load).

## usage_to_invoice.blood

`weregild.examples.usage_to_invoice.main` is the short metering-to-billing path:

1. Builds five `UsageEvent`s across two metrics (`api_calls`, `storage_gb`) and ingests them
   into a `UsageLedger`, replaying one event to show the `Duplicate` outcome.
2. Defines a graduated three-tier `PricePlan` for `api_calls` and a one-tier plan for
   `storage_gb`, then calls `UsageLedger.rollup` over the half-open window `[0, 100)`.
3. Turns the rated totals into invoice lines and issues one invoice through
   `weregild.billing.run` under the derived idempotency key.

Expected output:

```text
usage to invoice
ledger: events=5 duplicate=Duplicate
api_calls: quantity=20.00 tiers=2 [EUR 1.00,EUR 0.50] charge=EUR 1.50
storage_gb: quantity=4.00 tiers=1 [EUR 0.80] charge=EUR 0.80
invoice: INV-2026-101 lines=2 applied=true
subtotal=EUR 2.30
tax=EUR 0.46
total=EUR 2.76
done
```

INV-ids demonstrated: `WER-01` (invoice conservation), `WER-06` (single rounding), `WER-11`
(FR VAT), `WER-13` (usage duplicate refusal), `WER-18` (money scale), `WER-19` (billing
run), and `WER-23` (exact window aggregation and graduated tier rating).
