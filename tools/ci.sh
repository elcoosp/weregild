#!/usr/bin/env bash
# weregild local release gate (docs/RELEASE.md).
# Runs the full deterministic release gate in order and stops on the first failure.
#
# Usage: bash tools/ci.sh [--with-bench] [--with-cli] [--db DIR]
#   --with-bench  also run the benchmark comparison against bench/baseline.json
#   --with-cli    also run the adversarial CLI invocation table (tools/cli_adversarial.sh)
#   --db DIR      isolated Blood store directory (default /tmp/wg-ci-db, or $WG_DB)
#
# Requires Blood 0.0.29 on PATH (or in $HOME/.blood/bin), z3 for proof/smt/run.sh and
# tools/tla_idempotency.sh, tools/tla_credit_ledger.sh, tools/tla_settlement.sh,
# tools/tla_billing_run.sh, tools/tla_refund.sh, tools/tla_lifecycle.sh, tools/tla_usage_idempotency.sh, tools/tla_audit_chain.sh, tools/tla_allocation.sh, tools/tla_vat.sh, tools/tla_proration.sh, tools/tla_store_lock.sh, tools/tla_ageing.sh, tools/tla_fee.sh, tools/tla_fx_settle.sh, tools/tla_recon_journal.sh, tools/tla_reconcile_match.sh, tools/tla_credit_conservation.sh (sTLA+ TLC pinned by the Captain).

# tools/tla_billing_run.sh, tools/tla_refund.sh, tools/tla_lifecycle.sh, tools/tla_usage_idempotency.sh, tools/tla_audit_chain.sh, tools/tla_allocation.sh, tools/tla_vat.sh, tools/tla_proration.sh, tools/tla_store_lock.sh, tools/tla_ageing.sh, tools/tla_fx_settle.sh (sTLA+ TLC pinned by the Captain).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO"
export PATH="$HOME/.blood/bin:$PATH"

DB="${WG_DB:-/tmp/wg-ci-db}"
WITH_BENCH=0
WITH_CLI=0

usage() {
    echo "usage: bash tools/ci.sh [--with-bench] [--with-cli] [--db DIR]"
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --with-bench)
            WITH_BENCH=1
            shift
            ;;
        --with-cli)
            WITH_CLI=1
            shift
            ;;
        --db)
            if [ "$#" -lt 2 ]; then
                echo "error: --db requires a directory" >&2
                usage >&2
                exit 2
            fi
            DB="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown argument: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if ! command -v blood >/dev/null 2>&1; then
    echo "error: blood not found on PATH (expected \$HOME/.blood/bin/blood)" >&2
    exit 1
fi

BLOOD=(blood --db "$DB")
STEP=0
CURRENT="setup"
WORK_DIR=""

cleanup() {
    if [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ]; then
        rm -rf "$WORK_DIR"
    fi
}
trap cleanup EXIT

on_error() {
    local rc=$?
    echo >&2
    echo "FAIL: step ${STEP} (${CURRENT}) exited ${rc}" >&2
    echo "FAIL: release gate aborted at step ${STEP}" >&2
    exit "$rc"
}
trap on_error ERR

run_step() {
    STEP=$((STEP + 1))
    CURRENT="$1"
    shift
    echo
    echo "=== [${STEP}] ${CURRENT} ==="
    "$@"
}

echo "weregild release gate"
blood --version
echo "store: ${DB}"

run_step "blood check" "${BLOOD[@]}" check
run_step "blood lint" "${BLOOD[@]}" lint
run_step "blood test" "${BLOOD[@]}" test
run_step "G0 no-float gate" "${BLOOD[@]}" run weregild.gates.main -- weregild
run_step "INV-id gate" "${BLOOD[@]}" run weregild.gates.main -- --inv-map \
    weregild weregild.model weregild.pdf weregild.cli weregild.billing \
    weregild.store weregild.fuzz weregild.bench weregild.gates
run_step "API-coverage gate" "${BLOOD[@]}" run weregild.gates.main -- --api-coverage weregild
run_step "trap-audit gate" "${BLOOD[@]}" run weregild.gates.main -- --trap-audit
run_step "doc-counts gate" "${BLOOD[@]}" run weregild.gates.main -- --doc-counts
run_step "SMT proofs" sh proof/smt/run.sh
run_step "TLA+ idempotency model" bash tools/tla_idempotency.sh
run_step "TLA+ credit-ledger model" bash tools/tla_credit_ledger.sh
run_step "TLA+ credit conservation model" bash tools/tla_credit_conservation.sh
run_step "TLA+ credit numbering model" bash tools/tla_credit_number.sh
run_step "TLA+ settlement model" bash tools/tla_settlement.sh
run_step "TLA+ billing-run model" bash tools/tla_billing_run.sh
run_step "TLA+ refund model" bash tools/tla_refund.sh
run_step "TLA+ lifecycle model" bash tools/tla_lifecycle.sh
run_step "TLA+ invoice numbering model" bash tools/tla_invoice_number.sh
run_step "TLA+ store atomic model" bash tools/tla_store_atomic.sh
run_step "TLA+ usage idempotency model" bash tools/tla_usage_idempotency.sh
run_step "TLA+ audit chain model" bash tools/tla_audit_chain.sh
run_step "TLA+ allocation model" bash tools/tla_allocation.sh
run_step "TLA+ VAT table model" bash tools/tla_vat.sh
run_step "TLA+ proration model" bash tools/tla_proration.sh
run_step "TLA+ store lock model" bash tools/tla_store_lock.sh
run_step "TLA+ ageing model" bash tools/tla_ageing.sh
run_step "TLA+ cycle geometry model" bash tools/tla_cycle.sh
run_step "TLA+ fee model" bash tools/tla_fee.sh

run_step "TLA+ FX conversion model" bash tools/tla_fx.sh
run_step "TLA+ fx settlement model" bash tools/tla_fx_settle.sh
run_step "TLA+ reconciliation journal model" bash tools/tla_recon_journal.sh
run_step "TLA+ reconciliation match model" bash tools/tla_reconcile_match.sh
run_step "TLA+ Money scale model" bash tools/tla_money_scale.sh
run_step "TLA+ single-rounding model" bash tools/tla_single_rounding.sh
run_step "TLA+ invoice totals model" bash tools/tla_totals.sh
run_step "TLA+ totality model" bash tools/tla_totality.sh
run_step "TLA+ e-invoice XML model" bash tools/tla_einvoice.sh
run_step "TLA+ locale parsing model" bash tools/tla_locale_parse.sh
run_step "TLA+ money format model" bash tools/tla_money_format.sh
run_step "TLA+ currency separation model" bash tools/tla_currency_separation.sh
run_step "TLA+ usage tiers model" bash tools/tla_usage_tiers.sh
run_step "TLA+ Money overflow model" bash tools/tla_overflow.sh
run_step "TLA+ PDF well-formedness model" bash tools/tla_pdf.sh
run_step "TLA+ wire round-trip model" bash tools/tla_wire.sh
run_step "TLA+ Money parse model" bash tools/tla_money_parse.sh
run_step "TLA+ Money addition laws model" bash tools/tla_money_laws.sh
run_step "TLA+ audit anchor model" bash tools/tla_anchor.sh
run_step "TLA+ INV-id scanner model" bash tools/tla_inv_scanner.sh
run_step "TLA+ no-float scanner model" bash tools/tla_no_float.sh
run_step "TLA+ allocation-free hot-path model" bash tools/tla_alloc_free.sh
if [ "$WITH_BENCH" -eq 1 ]; then
    run_step "benchmark compare" "${BLOOD[@]}" bench weregild.bench \
        --samples 8 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/wg-ci.XXXXXX")"
CLI_BIN="${WORK_DIR}/weregild"
run_step "CLI build" "${BLOOD[@]}" build weregild.cli.main -o "$CLI_BIN"

STEP=$((STEP + 1))
CURRENT="CLI version smoke"
echo
echo "=== [${STEP}] ${CURRENT} ==="
VERSION_OUT="$("$CLI_BIN" version)"
echo "$VERSION_OUT"
case "$VERSION_OUT" in
    "weregild "*)
        ;;
    *)
        echo "FAIL: unexpected CLI version output: ${VERSION_OUT}" >&2
        exit 1
        ;;
esac

if [ "$WITH_CLI" -eq 1 ]; then
    run_step "CLI adversarial table" bash tools/cli_adversarial.sh "$CLI_BIN"
fi

echo
echo "================================================================"
echo "PASS: weregild release gate (${STEP} steps)"
echo "  store:            ${DB}"
echo "  bench compare:    $([ "$WITH_BENCH" -eq 1 ] && echo ran || echo skipped)"
echo "  CLI adversarial:  $([ "$WITH_CLI" -eq 1 ] && echo ran || echo skipped)"
echo "================================================================"
