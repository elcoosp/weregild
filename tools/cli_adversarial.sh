#!/usr/bin/env bash
# Adversarial CLI invocation table for weregild.cli.main (WER-17 / WER-01 / WER-14 / WER-16).
# Builds the CLI to /tmp unless a binary path is passed as $1, then asserts the expected
# exit code, an optional diagnostic substring, and that no crash/trap output is emitted.
# Prints PASS/FAIL per case and exits non-zero when any case is unexpected.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
export PATH="$HOME/.blood/bin:$PATH"

if [ "${1:-}" != "" ]; then
    BIN="$1"
else
    BIN="/tmp/wg-cli-adversarial"
    if ! (cd "$REPO" && blood --db /tmp/wg-U2-db build weregild.cli.main -o "$BIN"); then
        echo "FAIL build weregild.cli.main"
        exit 1
    fi
fi

if [ ! -x "$BIN" ]; then
    echo "FAIL binary not executable: $BIN"
    exit 1
fi

WORK="$(mktemp -d /tmp/wg-cli-adversarial.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0

report_fail() {
    local name="$1"
    local reason="$2"
    FAIL=$((FAIL + 1))
    echo "FAIL $name: $reason"
    echo "  exit=$3"
    echo "  stdout=$(head -c 200 "$WORK/out" | tr '\n' ' ')"
    echo "  stderr=$(head -c 200 "$WORK/err" | tr '\n' ' ')"
}

has_crash_token() {
    local token
    for token in "Panic" "panic" "SIGSEGV" "Segmentation fault" "core dumped" "stack backtrace" "EnsuresViolation" "unreachable" "trap"; do
        if grep -Fq -- "$token" "$WORK/out" 2>/dev/null || grep -Fq -- "$token" "$WORK/err" 2>/dev/null; then
            echo "$token"
            return 0
        fi
    done
    return 1
}

check() {
    local name="$1"
    local want_exit="$2"
    local want_sub="$3"
    shift 3

    "$BIN" "$@" >"$WORK/out" 2>"$WORK/err"
    local ec=$?

    if [ "$ec" -ne "$want_exit" ]; then
        report_fail "$name" "exit $ec != expected $want_exit" "$ec"
        return
    fi

    if [ "$want_sub" != "" ]; then
        if ! grep -Fq -- "$want_sub" "$WORK/out" 2>/dev/null && ! grep -Fq -- "$want_sub" "$WORK/err" 2>/dev/null; then
            report_fail "$name" "missing diagnostic '$want_sub'" "$ec"
            return
        fi
    fi

    local bad
    if bad="$(has_crash_token)"; then
        report_fail "$name" "crash/trap token '$bad'" "$ec"
        return
    fi

    PASS=$((PASS + 1))
    echo "PASS $name"
}

check_text_file() {
    local name="$1"
    local needle="$2"
    local file="$3"
    if ! grep -q -F "$needle" "$file" 2>/dev/null; then
        report_fail "$name" "file does not contain: $needle" 0
        return
    fi
    PASS=$((PASS + 1))
    echo "PASS $name"
}

check_xml_file() {
    local name="$1"
    local file="$2"
    if ! grep -q "</Invoice>" "$file" 2>/dev/null; then
        report_fail "$name" "xml document missing the closing Invoice element" 0
        return
    fi
    if ! grep -q "<cbc:ID>INV/2026 &amp; &lt;x&gt;</cbc:ID>" "$file" 2>/dev/null; then
        report_fail "$name" "xml document did not escape the invoice number" 0
        return
    fi
    PASS=$((PASS + 1))
    echo "PASS $name"
}

check_pdf_file() {
    local name="$1"
    local file="$2"

    if [ ! -f "$file" ]; then
        FAIL=$((FAIL + 1))
        echo "FAIL $name: PDF file missing: $file"
        return
    fi
    if [ "$(head -c 8 "$file")" != "%PDF-1.7" ]; then
        FAIL=$((FAIL + 1))
        echo "FAIL $name: missing %PDF-1.7 header"
        return
    fi
    if [ "$(tail -c 5 "$file")" != "%%EOF" ]; then
        FAIL=$((FAIL + 1))
        echo "FAIL $name: missing %%EOF trailer"
        return
    fi
    PASS=$((PASS + 1))
    echo "PASS $name"
}

check "no arguments" 2 "requires a subcommand"
check "unknown subcommand" 2 "unrecognized subcommand" nope
check "unknown global flag" 2 "unexpected argument" --nope
check "unknown subcommand flag" 2 "unexpected argument" version --bogus
check "missing positional arguments" 2 "required arguments" tax
check "missing flag value --out" 2 "a value is required" invoice --out
check "missing flag value --number" 2 "a value is required" invoice --number
check "tax invalid net abc" 1 "tax error:" tax abc FR standard
check "tax invalid net 1.234" 1 "tax error:" tax 1.234 FR standard
check "tax invalid net empty" 1 "tax error:" tax "" FR standard
check "tax invalid net negative" 1 "must not be negative" tax -- -1 FR standard
check "tax invalid net huge 30 digits" 1 "tax error:" tax 999999999999999999999999999999 FR standard
check "tax unknown country ZZ" 1 "unknown country code" tax 100 ZZ standard
check "tax unknown category" 1 "unknown VAT category" tax 100 FR weird
check "tax JPY-scale fraction" 1 "too many fraction digits" tax 100.123 FR standard
check "tax JPY-scale country code" 1 "unknown country code" tax 1000 JPY standard
check "fx unknown source currency" 1 "unknown source currency" fx 10 XYZ EUR
check "fx unknown target currency" 1 "unknown target currency" fx 10 EUR XYZ
check "fx zero amount" 0 "fx: 0 EUR -> USD 0.00" fx 0 EUR USD
check "fx negative amount" 1 "must not be negative" fx -- -5 EUR USD
check "fx same currency" 0 "fx: 10 EUR -> EUR 10.00" fx 10 EUR EUR
check "fx invalid amount" 1 "fx error:" fx abc EUR USD
check "invoice --out unwritable directory" 1 "" invoice --out "$WORK/missing-dir/out.pdf"
check "invoice --out is a directory" 1 "" invoice --out "$WORK"
check "invoice special characters in number" 0 "wrote invoice PDF" invoice --number 'INV/../$(x) (1) \ "q"' --total 12.34 --out "$WORK/special.pdf"
check_pdf_file "invoice special number PDF trailer" "$WORK/special.pdf"
check "invoice unicode number and total" 0 "wrote invoice PDF" invoice --number "Ünïcodé — 日本語" --total 12.34 --out "$WORK/unicode.pdf"
check_pdf_file "invoice unicode PDF trailer" "$WORK/unicode.pdf"
check "unicode tax net" 1 "tax error:" tax "１２.３４" FR standard
check "unicode country code" 1 "unknown country code" tax 100 "FRÉ" standard
check "version" 0 "weregild 0.1.1" version
check "valid tax" 0 "rate=20.00% tax=EUR 20.00 gross=EUR 120.00" tax 100.00 FR standard
check "valid fx" 0 "fx: 100.00 EUR -> USD 108.23" fx 100.00 EUR USD
check "fx cross currency rounds once" 0 "fx: 0.03 USD -> GBP 0.02" fx 0.03 USD GBP
check "fx tiny negative amount is refused" 1 "must not be negative" fx -- -0.001 KWD EUR
check "einvoice renders a ubl document" 0 "urn:oasis:names:specification:ubl:schema:xsd:Invoice-2" einvoice
check "einvoice writes the xml file" 0 "wrote e-invoice XML" einvoice --out "$WORK/einvoice.xml" --number "INV/2026 & <x>" --net 144.00
check_xml_file "einvoice file tail" "$WORK/einvoice.xml"
check "einvoice refuses an impossible date" 1 "invalid issue date" einvoice --date 2026-02-31
check "einvoice refuses a blank seller" 1 "party name is blank" einvoice --seller "   "
check "einvoice refuses a negative net" 1 "must not be negative" einvoice --net=-1.00
check "einvoice refuses an invalid net" 1 "invalid net amount" einvoice --net abc
check "einvoice-import reads the rendered document" 0 "invoice: INV/2026 & <x>" einvoice-import --file "$WORK/einvoice.xml"
check "einvoice-import prints the wire json" 0 "\"schema\":1" einvoice-import --file "$WORK/einvoice.xml" --json
check "einvoice-import refuses a missing file" 1 "cannot read" einvoice-import --file "$WORK/nope.xml"
printf '<Invoice><cbc:ID>X</cbc:ID></Invoice>' > "$WORK/broken.xml"
check "einvoice-import refuses a document it cannot map" 1 "the issue date is not a calendar day" einvoice-import --file "$WORK/broken.xml"
check "einvoice-import requires a file" 1 "--file is required" einvoice-import
check "einvoice-import --save writes a store invoice file" 0 "saved invoice" einvoice-import --file "$WORK/einvoice.xml" --save "$WORK/imported.wg"
check_text_file "einvoice-import store file header" "@invoice" "$WORK/imported.wg"
check "einvoice-import --save refuses an unwritable path" 1 "cannot write" einvoice-import --file "$WORK/einvoice.xml" --save "$WORK/no-such-dir/x.wg"
check "store-save-invoice writes a store invoice file" 0 "saved invoice" store-save-invoice --ubl "$WORK/einvoice.xml" --out "$WORK/stored.wg"
check_text_file "store-save-invoice store file header" "@invoice" "$WORK/stored.wg"
check "store-show-invoice prints the stored invoice summary" 0 "status=Issued" store-show-invoice --file "$WORK/stored.wg"
check "store-show-invoice prints the stored invoice json" 0 "\"schema\":1" store-show-invoice --file "$WORK/stored.wg" --json
check "store-show-invoice refuses a non-store file" 1 "not a weregild store invoice" store-show-invoice --file "$WORK/einvoice.xml"
check "store-show-invoice refuses a missing file" 1 "cannot read" store-show-invoice --file "$WORK/nope.wg"
check "store-save-invoice requires its paths" 1 "--ubl and --out are required" store-save-invoice
check "store-show-invoice requires a file" 1 "--file is required" store-show-invoice
printf '%s' '<?xml version="1.0" encoding="UTF-8"?><CreditNote xmlns="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2"><cbc:ID>CN-ADV-1</cbc:ID><cbc:IssueDate>2026-12-31</cbc:IssueDate><cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode><cac:BillingReference><cac:InvoiceDocumentReference><cbc:ID>INV-ADV-1</cbc:ID></cac:InvoiceDocumentReference></cac:BillingReference><cac:AccountingSupplierParty><cac:Party><cac:PartyName><cbc:Name>S</cbc:Name></cac:PartyName><cac:PartyTaxScheme><cbc:CompanyID>FR1</cbc:CompanyID></cac:PartyTaxScheme><cac:PostalAddress><cac:Country><cbc:IdentificationCode>FR</cbc:IdentificationCode></cac:Country></cac:PostalAddress></cac:Party></cac:AccountingSupplierParty><cac:AccountingCustomerParty><cac:Party><cac:PartyName><cbc:Name>B</cbc:Name></cac:PartyName><cac:PartyTaxScheme><cbc:CompanyID>DE1</cbc:CompanyID></cac:PartyTaxScheme><cac:PostalAddress><cac:Country><cbc:IdentificationCode>DE</cbc:IdentificationCode></cac:Country></cac:PostalAddress></cac:Party></cac:AccountingCustomerParty><cac:TaxTotal><cbc:TaxAmount currencyID="EUR">2.00</cbc:TaxAmount><cac:TaxSubtotal><cbc:TaxableAmount currencyID="EUR">10.00</cbc:TaxableAmount><cbc:TaxAmount currencyID="EUR">2.00</cbc:TaxAmount><cac:TaxCategory><cbc:ID>S</cbc:ID><cbc:Percent>20.00</cbc:Percent></cac:TaxCategory></cac:TaxSubtotal></cac:TaxTotal><cac:LegalMonetaryTotal><cbc:LineExtensionAmount currencyID="EUR">10.00</cbc:LineExtensionAmount><cbc:TaxExclusiveAmount currencyID="EUR">10.00</cbc:TaxExclusiveAmount><cbc:TaxInclusiveAmount currencyID="EUR">12.00</cbc:TaxInclusiveAmount><cbc:PayableAmount currencyID="EUR">12.00</cbc:PayableAmount></cac:LegalMonetaryTotal><cac:CreditNoteLine><cbc:ID>1</cbc:ID><cbc:CreditedQuantity unitCode="C62">1</cbc:CreditedQuantity><cbc:LineExtensionAmount currencyID="EUR">10.00</cbc:LineExtensionAmount><cac:Item><cbc:Name>Refund</cbc:Name><cac:ClassifiedTaxCategory><cbc:ID>S</cbc:ID><cbc:Percent>20.00</cbc:Percent></cac:ClassifiedTaxCategory></cac:Item><cac:Price><cbc:PriceAmount currencyID="EUR">10.00</cbc:PriceAmount></cac:Price></cac:CreditNoteLine></CreditNote>' > "$WORK/note.xml"
check "store-save-credit-note writes a store note file" 0 "saved credit note CN-ADV-1" store-save-credit-note --ubl "$WORK/note.xml" --out "$WORK/note.wg"
check_text_file "store-save-credit-note store file section" "@note" "$WORK/note.wg"
check "store-show-credit-note prints the note summary" 0 "credit note: CN-ADV-1 invoice=INV-ADV-1 status=Issued currency=EUR lines=1 total=EUR 12.00" store-show-credit-note --file "$WORK/note.wg"
check "store-show-credit-note prints the note json" 0 "\"schema\":1" store-show-credit-note --file "$WORK/note.wg" --json
check "store-show-credit-note refuses an invoice file" 1 "not a weregild store credit note" store-show-credit-note --file "$WORK/stored.wg"
check "store-save-credit-note refuses an invoice document" 1 "cannot be read as a UBL 2.1 CreditNote" store-save-credit-note --ubl "$WORK/einvoice.xml" --out "$WORK/note2.wg"
check "store-save-credit-note requires its paths" 1 "--ubl and --out are required" store-save-credit-note
check "store-show-credit-note requires a file" 1 "--file is required" store-show-credit-note
check "store-import-invoice adopts a ubl invoice into a book" 0 "book: adopted INV/2026 & <x> sequence=0 applied=0" store-import-invoice --ubl "$WORK/einvoice.xml" --book "$WORK/book.wg"
check_text_file "store-import-invoice book section" "@book" "$WORK/book.wg"
check_text_file "store-import-invoice book current line" "CURRENT" "$WORK/book.wg"
check "store-import-invoice refuses a credit note document" 1 "cannot be read as a UBL 2.1 Invoice" store-import-invoice --ubl "$WORK/note.xml" --book "$WORK/book.wg"
check "store-import-invoice refuses a file that is not a book" 1 "is not a weregild store book" store-import-invoice --ubl "$WORK/einvoice.xml" --book "$WORK/stored.wg"
check "store-import-invoice requires its paths" 1 "--ubl and --book are required" store-import-invoice
check "store-show-book prints the book summary" 0 "book: current=INV/2026 & <x> status=Issued seq=0 applied=0" store-show-book --file "$WORK/book.wg"
check "store-show-book prints the book totals" 0 "lines=1 subtotal=EUR 144.00 tax=EUR 28.80 total=EUR 172.80" store-show-book --file "$WORK/book.wg"
check "store-show-book prints the book json" 0 "\"schema\":1" store-show-book --file "$WORK/book.wg" --json
check "store-show-book writes the view to --out" 0 "wrote store book view to" store-show-book --file "$WORK/book.wg" --out "$WORK/book.txt"
check "store-show-book refuses an invoice file" 1 "not a weregild store book" store-show-book --file "$WORK/stored.wg"
check "store-show-book refuses a missing file" 1 "cannot read" store-show-book --file "$WORK/nope.wg"
check "store-show-book requires a file" 1 "--file is required" store-show-book
check "audit-verify refuses a store file without an audit chain" 1 "not a weregild store file with an audit chain" audit-verify --file "$WORK/stored.wg"
check "audit-verify refuses a missing file" 1 "cannot read" audit-verify --file "$WORK/nope.wg"
check "audit-verify requires a file" 1 "--file is required" audit-verify
printf '%s\n' '{"schema":1,"id":"e1","metric":"api_calls","quantity":"10","at":1000}' '{"schema":1,"id":"e2","metric":"api_calls","quantity":"140","at":1100}' '{"schema":1,"id":"e2","metric":"api_calls","quantity":"140","at":1100}' > "$WORK/usage.ndjson"
check "usage-rate rates graduated tiers" 0 "charge=EUR 137.50" usage-rate --events "$WORK/usage.ndjson"
check "usage-rate rates volume tiers" 0 "charge=EUR 112.50" usage-rate --events "$WORK/usage.ndjson" --mode volume
check "usage-rate honours the window" 0 "quantity=10 tiers=1" usage-rate --events "$WORK/usage.ndjson" --to 1050
check "usage-rate refuses a bad tier table" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --tiers "abc:1.00"
check "usage-rate refuses a bad mode" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --mode flat
check "usage-rate refuses a bad events file" 1 "cannot read" usage-rate --events "$WORK/nope.ndjson"
check "usage-rate requires --events" 1 "--events is required" usage-rate
check "usage-rate refuses an overflowing window bound" 1 "--from must be a non-negative integer" usage-rate --events "$WORK/usage.ndjson" --from 99999999999999999999999
check "usage-rate refuses a negative unit price" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --tiers "100:-1.00"
check "usage-rate refuses a negative tier cap" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --tiers "-50:1.00,inf:0.75"
check "usage-rate refuses a non-increasing tier table" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --tiers "100:1.00,50:0.75"
check "usage-rate refuses a tier after the unbounded one" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --tiers "inf:1.00,100:0.75"
check "usage-rate refuses a blank tier segment" 1 "not a tier table" usage-rate --events "$WORK/usage.ndjson" --tiers "100:1.00,,inf:0.75"
check "usage-rate accepts a zero unit price" 0 "charge=EUR 0.00" usage-rate --events "$WORK/usage.ndjson" --tiers "inf:0.00"
check "usage-invoice issues one invoice for rated usage" 0 "total=EUR 165.00" usage-invoice --events "$WORK/usage.ndjson"
check "usage-invoice writes a store invoice file" 0 "subtotal=EUR 137.50 tax=EUR 27.50" usage-invoice --events "$WORK/usage.ndjson" --out "$WORK/usage-invoice.wg"
check "usage-invoice writes a store invoice that store-show-invoice reads" 0 "INV-2026-201" store-show-invoice --file "$WORK/usage-invoice.wg"
check "usage-invoice honours a volume plan" 0 "charge=EUR 112.50" usage-invoice --events "$WORK/usage.ndjson" --mode volume
check "usage-invoice refuses an empty window" 1 "no billable usage" usage-invoice --events "$WORK/usage.ndjson" --from 5000 --to 6000
check "usage-invoice refuses a bad tier table" 1 "not an increasing tier table" usage-invoice --events "$WORK/usage.ndjson" --tiers "100:-1.00"
check "usage-invoice refuses a missing events file" 1 "cannot read" usage-invoice --events "$WORK/nope.ndjson"
check "usage-invoice requires --events" 1 "--events is required" usage-invoice
check "usage-invoice requires --number" 1 "--number is required" usage-invoice --events "$WORK/usage.ndjson" --number ""
check "usage-invoice requires --customer" 1 "--customer is required" usage-invoice --events "$WORK/usage.ndjson" --customer ""
check "export-ubl renders a store invoice as UBL" 0 "<cbc:ID>INV-2026-201</cbc:ID>" export-ubl --file "$WORK/usage-invoice.wg"
check "export-ubl writes the XML to --out" 0 "wrote e-invoice XML to" export-ubl --file "$WORK/usage-invoice.wg" --out "$WORK/invoice.ubl.xml"
check "export-ubl output is read back by einvoice-import" 0 "INV-2026-201" einvoice-import --file "$WORK/invoice.ubl.xml"
check "export-ubl refuses a missing file" 1 "--file is required" export-ubl
check "export-ubl refuses a bad issue date" 1 "invalid issue date" export-ubl --file "$WORK/usage-invoice.wg" --date 31/12/2026
check "export-ubl refuses a blank seller VAT id" 1 "party VAT id is blank" export-ubl --file "$WORK/usage-invoice.wg" --seller-vat ""
check "export-ubl refuses a non-store file" 1 "not a weregild store invoice" export-ubl --file "$WORK/usage.ndjson"
check "export-ubl escapes a multi-byte party name" 0 "wrote e-invoice XML to" export-ubl --file "$WORK/usage-invoice.wg" --seller "Böhme & Söhne" --out "$WORK/utf8.ubl.xml"
check "export-ubl multi-byte output is read back by einvoice-import" 0 "seller=Böhme & Söhne" einvoice-import --file "$WORK/utf8.ubl.xml"
check "export-ubl-credit-note renders a store credit note as UBL" 0 "<cbc:ID>CN-ADV-1</cbc:ID>" export-ubl-credit-note --file "$WORK/note.wg"
check "export-ubl-credit-note writes the XML to --out" 0 "wrote credit note XML to" export-ubl-credit-note --file "$WORK/note.wg" --out "$WORK/note.ubl.xml"
check "export-ubl-credit-note output is read back by einvoice-import" 0 "CN-ADV-1" einvoice-import --file "$WORK/note.ubl.xml"
check "export-ubl-credit-note refuses a missing file" 1 "--file is required" export-ubl-credit-note
check "export-ubl-credit-note refuses an invoice store file" 1 "not a weregild store credit note" export-ubl-credit-note --file "$WORK/usage-invoice.wg"
check "export-ubl-credit-note refuses a bad issue date" 1 "invalid issue date" export-ubl-credit-note --file "$WORK/note.wg" --date 2026-13-40
check "credit prints the outstanding balance" 0 "credit: invoice=INV-2026-001 credited=EUR 24.00 outstanding=EUR 148.80" credit
check "credit writes the ledger json" 0 "wrote credit ledger JSON" credit --out "$WORK/credit.json"
check_text_file "credit json carries the view" '"credited":{"schema":1,"currency":"EUR","amount":"24.00"}' "$WORK/credit.json"
check "credit writes the note pdf" 0 "wrote credit note PDF" credit --pdf "$WORK/credit.pdf"
check_pdf_file "credit note PDF trailer" "$WORK/credit.pdf"
check "credit refuses an over-credit" 1 "passes the invoice gross" credit --amount 200.00 --gross 100.00
check "credit refuses a negative amount" 1 "must not be negative" credit --amount=-5.00
check "credit refuses an invalid gross" 1 "invalid invoice gross" credit --gross nope
check "credit refuses a zero note" 1 "must be positive" credit --amount 0.00

printf 'date,amount,reference\n2026-01-05,108.23,INV-1\n2026-01-06,50.00,\n' > "$WORK/statement.csv"
printf 'date,amount,reference\n2026-01-05,1,234.56,INV-1\n' > "$WORK/statement-bad.csv"
printf 'date,amount,reference\n2026-02-30,10.00,INV-1\n' > "$WORK/statement-date.csv"
check "reconcile settles a statement with a fee" 0 "reconcile: INV-1 gross=100.00 paid=100.00 outstanding=0.00" reconcile --csv "$WORK/statement.csv" --invoices "INV-1:100.00,INV-2:50.00" --fee-bps 290
check "reconcile reports unapplied money" 0 "reconcile: unapplied=3.64" reconcile --csv "$WORK/statement.csv" --invoices "INV-1:100.00,INV-2:50.00" --fee-bps 290
check "reconcile refuses a missing csv" 1 "reconcile error:" reconcile --invoices "INV-1:100.00"
check "reconcile refuses malformed invoice specs" 1 "reconcile error:" reconcile --csv "$WORK/statement.csv" --invoices "bogus"
check "reconcile refuses an impossible fee rate" 1 "reconcile error:" reconcile --csv "$WORK/statement.csv" --invoices "INV-1:100.00" --fee-bps 20000
check "reconcile refuses a non-numeric fee rate" 1 "reconcile error:" reconcile --csv "$WORK/statement.csv" --invoices "INV-1:100.00" --fee-bps xyz
check "reconcile refuses a malformed row" 1 "malformed statement row" reconcile --csv "$WORK/statement-bad.csv" --invoices "INV-1:100.00"
check "reconcile refuses a non-calendar date" 1 "malformed statement row" reconcile --csv "$WORK/statement-date.csv" --invoices "INV-1:100.00"
check "reconcile refuses a zero-gross invoice" 1 "reconcile error:" reconcile --csv "$WORK/statement.csv" --invoices "INV-1:0.00"
check "refund records a partial refund with reason and date" 0 "refund: invoice=INV-1 gross=100.00 paid=75.00 outstanding=25.00 unapplied=0.00" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-12-31
check "refund prints the record fields" 0 "refund record: reason=returned goods" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-12-31
check "refund refuses an amount above what was paid" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount 150.00 --reason "returned goods" --date 2026-12-31
check "refund refuses a zero amount" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount 0.00 --reason "returned goods" --date 2026-12-31
check "refund refuses a non-calendar date" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-02-30
check "refund refuses a blank reason" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "" --date 2026-12-31
check "refund refuses an unparseable amount" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount "1,2" --reason "returned goods" --date 2026-12-31
check "refund --out writes the journal" 0 "refund journal: $WORK/refund.wg" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-12-31 --out "$WORK/refund.wg"
check_text_file "refund journal carries the REFUND row" "REFUND	INV-1	2500	returned goods	2026-12-31" "$WORK/refund.wg"
check "refund --show reloads the written journal" 0 "refund journal record: invoice=INV-1" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-12-31 --out "$WORK/refund-show.wg" --show
check "refund --out refuses a missing directory" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-12-31 --out "$WORK/missing-dir/refund.wg"
check "refund --show requires --out" 1 "refund error:" refund --invoice INV-1 --paid 100.00 --amount 25.00 --reason "returned goods" --date 2026-12-31 --show
check "journal prints the stored settlements" 0 "journal settle: invoice=INV-1 gross=100.00 paid=75.00 outstanding=25.00" journal --path "$WORK/refund.wg"
check "journal prints the stored records" 0 "journal record: invoice=INV-1 amount=25.00 reason=returned goods date=2026-12-31" journal --path "$WORK/refund.wg"
check "journal prints the record count" 0 "journal records: 1" journal --path "$WORK/refund.wg"
check "journal without --path is a usage error" 2 "required arguments" journal
check "journal refuses an empty --path" 1 "journal error:" journal --path ""
check "journal refuses a missing file" 1 "journal error:" journal --path "$WORK/no-such-journal.wg"
printf 'not a refund journal\n' > "$WORK/journal-corrupt.wg"
check "journal refuses a corrupt file" 1 "journal error:" journal --path "$WORK/journal-corrupt.wg"
printf 'WEREGILD-STORE\t1\n@refunds\nCUR\tUSD\nUNAPPLIED\t0\nSETTLES\t0\nREFUNDS\t0\n' > "$WORK/journal-usd.wg"
check "journal refuses a journal in another currency" 1 "journal error:" journal --path "$WORK/journal-usd.wg"
printf 'invoice,due_date,gross,paid\nINV-A,2026-06-01,100.00,0.00\nINV-B,2026-05-15,50.00,10.00\n' > "$WORK/aging.csv"
printf 'invoice,due_date,gross,paid\nINV-A,2026-06-01,100.00\n' > "$WORK/aging-row.csv"
printf 'invoice,due_date,gross,paid\nINV-A,2026-02-29,100.00,0.00\n' > "$WORK/aging-date.csv"
printf 'invoice,due_date,gross,paid\nINV-A,2026-06-01,abc,0.00\n' > "$WORK/aging-amount.csv"
check "aging prints one line per bucket" 0 "aging: bucket=current count=1 outstanding=100.00" aging --csv "$WORK/aging.csv" --as-of 2026-06-01
check "aging prints the total line" 0 "aging: total=140.00" aging --csv "$WORK/aging.csv" --as-of 2026-06-01
check "aging --json prints the wire report" 0 "\"as_of\":\"2026-06-01\"" aging --csv "$WORK/aging.csv" --as-of 2026-06-01 --json
check "aging refuses a malformed row" 1 "aging error:" aging --csv "$WORK/aging-row.csv" --as-of 2026-06-01
check "aging refuses a bad due date" 1 "aging error:" aging --csv "$WORK/aging-date.csv" --as-of 2026-06-01
check "aging refuses a bad amount" 1 "aging error:" aging --csv "$WORK/aging-amount.csv" --as-of 2026-06-01
check "aging refuses a bad as-of date" 1 "aging error:" aging --csv "$WORK/aging.csv" --as-of 2026-02-30
check "aging refuses a missing csv" 1 "aging error:" aging --as-of 2026-06-01

check "statement prints the customer header" 0 "Customer: Acme GmbH" statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer "Acme GmbH"
check "statement prints one line per settlement" 0 "INV-A gross=EUR 100.00 paid=EUR 0.00 outstanding=EUR 100.00" statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer "Acme GmbH"
check "statement prints the ageing total" 0 "Total outstanding: EUR 140.00" statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer "Acme GmbH"
check "statement writes the statement pdf" 0 "wrote statement PDF" statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer "Acme GmbH" --out "$WORK/statement.pdf"
check_pdf_file "statement PDF trailer" "$WORK/statement.pdf"
check "statement --json prints the wire document" 0 '"as_of":"2026-06-01"' statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer "Acme GmbH" --json
check "statement --json refuses a bad as-of date" 1 "statement error:" statement --csv "$WORK/aging.csv" --as-of 2026-02-30 --customer "Acme GmbH" --json
check "statement refuses a missing csv" 1 "statement error:" statement --as-of 2026-06-01 --customer "Acme GmbH"
check "statement refuses a malformed row" 1 "statement error:" statement --csv "$WORK/aging-row.csv" --as-of 2026-06-01 --customer "Acme GmbH"
check "statement refuses a bad due date" 1 "statement error:" statement --csv "$WORK/aging-date.csv" --as-of 2026-06-01 --customer "Acme GmbH"
check "statement refuses a bad amount" 1 "statement error:" statement --csv "$WORK/aging-amount.csv" --as-of 2026-06-01 --customer "Acme GmbH"
check "statement refuses a bad as-of date" 1 "statement error:" statement --csv "$WORK/aging.csv" --as-of 2026-02-30 --customer "Acme GmbH"
check "statement refuses a blank customer" 1 "statement error:" statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer ""
check "statement refuses a control character in the customer" 1 "statement error:" statement --csv "$WORK/aging.csv" --as-of 2026-06-01 --customer "$(printf 'Acme\tGmbH')"

printf 'WEREGILD-STORE\t1\n@settled\nCUR\tEUR\nUNAPPLIED\t364\nSETTLES\t2\nSETTLE\tINV-A\t10000\t9710\t290\nSETTLE\tINV-B\t5000\t5000\t0\nFEES\t1\nFEE\tINV-A\t290\n' > "$WORK/settled.wg"
printf 'not a settled journal\n' > "$WORK/settled-corrupt.wg"
check "settlement prints one line per settlement with its fee" 0 "INV-A gross=EUR 100.00 paid=EUR 97.10 outstanding=EUR 2.90 fee=EUR 2.90" settlement --journal "$WORK/settled.wg"
check "settlement prints the unapplied amount" 0 "Unapplied: EUR 3.64" settlement --journal "$WORK/settled.wg"
check "settlement --out writes the statement text" 0 "wrote settlement statement to $WORK/settled.txt" settlement --journal "$WORK/settled.wg" --out "$WORK/settled.txt"
check_text_file "settlement text file carries the zero fee row" "INV-B gross=EUR 50.00 paid=EUR 50.00 outstanding=EUR 0.00 fee=EUR 0.00" "$WORK/settled.txt"
check "settlement refuses a missing journal" 1 "settlement error:" settlement --journal "$WORK/no-such-settled.wg"
check "settlement refuses a corrupt journal" 1 "settlement error:" settlement --journal "$WORK/settled-corrupt.wg"
check "settlement without --journal is a usage error" 2 "required arguments" settlement

check "audit-append starts an audit chain file" 0 "audit: entries=1 payloads=1 verified=true head=" audit-append --file "$WORK/chain.wg" --payload "first entry"
check "audit-append appends a second entry" 0 "audit: entries=2 payloads=2 verified=true head=" audit-append --file "$WORK/chain.wg" --payload "second entry"
check "audit-append chain verifies" 0 "audit: entries=2 payloads=2 verified=true head=" audit-verify --file "$WORK/chain.wg"
check "audit-append keeps a tabbed payload verifiable" 0 "audit: entries=3 payloads=3 verified=true head=" audit-append --file "$WORK/chain.wg" --payload "$(printf 'tab\tand newline')"
check "audit-append refuses a file with other sections" 1 "not a weregild store audit chain" audit-append --file "$WORK/usage-invoice.wg" --payload "x"
cp "$WORK/chain.wg" "$WORK/chain-tampered.wg"
LC_ALL=C sed -i.bak -e 's/first entry/first entrY/' "$WORK/chain-tampered.wg"
check "audit-append refuses a tampered chain" 1 "does not verify" audit-append --file "$WORK/chain-tampered.wg" --payload "x"
check "audit-append requires --file" 1 "--file is required" audit-append
check "audit-append requires --payload" 1 "--payload is required" audit-append --file "$WORK/chain.wg"
cp "$WORK/chain.wg" "$WORK/chain-locked.wg"
printf 'held\n' > "$WORK/chain-locked.wg.lock"
check "audit-append refuses a locked chain file" 1 "locked by another writer" audit-append --file "$WORK/chain-locked.wg" --payload "x"
rm -f "$WORK/chain-locked.wg.lock"
check "audit-append succeeds once the lock is cleared" 0 "audit: entries=4 payloads=4 verified=true head=" audit-append --file "$WORK/chain-locked.wg" --payload "x"
if [ -e "$WORK/chain-locked.wg.lock" ]; then
    report_fail "audit-append releases its lock" "lock file left behind" 0
fi

echo "cli adversarial: ${PASS} passed, ${FAIL} failed"

if [ "$FAIL" -ne 0 ]; then
    exit 1
fi

exit 0
