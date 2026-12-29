#!/usr/bin/env bash
# Wave-34 wire cost decomposition: writes a throwaway probe package into weregild.bench,
# measures the published wire pieces, prints insts/allocs per probe and removes the probe.
# Instruction counts are load-independent; the ns columns are not published from a loaded host.
#
# Usage: bash bench/wire_profile.sh [samples]
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH" BLOOD_TOOLCHAIN=local
repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"
samples="${1:-2}"
probe="$repo/weregild.bench/tmp_wire_probe_$$.blood"
out="$(mktemp -t wg-wire-profile)"
db="$(mktemp -d -t wg-wire-profile-db)"
cleanup() { rm -f "$probe" "$out" "$out.lock"; rm -rf "$db"; }
trap cleanup EXIT

cat > "$probe" <<'BLOOD'
namespace weregild.bench

priv fn wp_eur(text: str) -> weregild.money.Money<weregild.currency.EUR> {
    weregild.money.Money.parse(text, move weregild.currency.EUR {}) ?? weregild.money.Money.zero(move weregild.currency.EUR {})
}

priv fn wp_dec(text: str) -> decimal.Decimal {
    decimal.Decimal.parse(text) ?? decimal.Decimal.ZERO
}

priv fn wp_invoice(count: u64) -> weregild.invoice.Invoice<weregild.currency.EUR> {
    let inv: weregild.invoice.Invoice<weregild.currency.EUR> = weregild.invoice.Invoice.new("INV-000001", move weregild.currency.EUR {})
    let i: u64 = 0u64
    while i < count {
        let bps: u32 = if i % 3u64 == 0u64 { 2000u32 } else if i % 3u64 == 1u64 { 1000u32 } else { 550u32 }
        let item = weregild.invoice.LineItem.new("Line item description", wp_dec("1.5"), wp_eur("19.99"), bps)
        inv = inv.add_line(item) ?? inv
        i += 1u64
    }
    inv
}

pub fn bench_wp_tostr_1000(mut b: std.perf.Bencher) -> u64 {
    let inv = wp_invoice(1000u64)
    let last: u64 = 0u64
    while b.step() {
        let n: u64 = 0u64
        for item in inv.lines {
            n = n + decimal.Decimal.to_str(item.quantity).len()
            n = n + decimal.Decimal.to_str(weregild.money.Money.amount(item.unit_price)).len()
            n = n + weregild.money.Money.currency_code(item.unit_price).len()
        }
        last = n
    }
    last
}

pub fn bench_wp_encode_line_1000(mut b: std.perf.Bencher) -> u64 {
    let inv = wp_invoice(1000u64)
    let last: u64 = 0u64
    while b.step() {
        let n: u64 = 0u64
        for item in inv.lines {
            n = n + weregild.wire.encode_line_item(item).len()
        }
        last = n
    }
    last
}

pub fn bench_wp_decode_line_1000(mut b: std.perf.Bencher) -> u64 {
    let inv = wp_invoice(1000u64)
    let json: Vec<str> = Vec.with_capacity<str>(1000u64)
    for item in inv.lines {
        json.push(weregild.wire.encode_line_item(item))
    }
    let last: u64 = 0u64
    while b.step() {
        let n: u64 = 0u64
        for j in json {
            let li = try {
                weregild.wire.decode_line_item(j, move weregild.currency.EUR {})?
            } catch {
                std.json.Bad { .. } => inv.lines[0].clone(),
                weregild.wire.WireError.CurrencyMismatch { .. } => inv.lines[0].clone(),
                weregild.wire.WireError.InvalidStatus { .. } => inv.lines[0].clone(),
                std.Malformed { .. } => inv.lines[0].clone(),
                std.Overflow { .. } => inv.lines[0].clone(),
                decimal.InvalidScale { .. } => inv.lines[0].clone(),
                decimal.Inexact { .. } => inv.lines[0].clone(),
            }
            n = n + li.description.len()
        }
        last = n
    }
    last
}

pub fn bench_wp_manual_line_1000(mut b: std.perf.Bencher) -> u64 {
    let inv = wp_invoice(1000u64)
    let last: u64 = 0u64
    while b.step() {
        let n: u64 = 0u64
        for item in inv.lines {
            let q: str = decimal.Decimal.to_str(item.quantity)
            let amt: str = decimal.Decimal.to_str(weregild.money.Money.amount(item.unit_price))
            let cur: str = weregild.money.Money.currency_code(item.unit_price)
            let vat: str = ""
            std.text.push_u64(mut vat, item.vat_bps.to_u64())
            let d: str = std.json.encode(item.description)
            let line: str = "{\"description\":${d},\"quantity\":\"${q}\",\"unit_price\":{\"currency\":\"${cur}\",\"amount\":\"${amt}\"},\"vat_bps\":${vat}}"
            n = n + line.len()
        }
        last = n
    }
    last
}

pub fn bench_wp_parse_money_1000(mut b: std.perf.Bencher) -> u64 {
    let last: u64 = 0u64
    while b.step() {
        let n: u64 = 0u64
        let i: u64 = 0u64
        while i < 1000u64 {
            let m = try {
                weregild.money.Money.parse("19.99", move weregild.currency.EUR {})?
            } catch {
                std.Malformed { .. } => weregild.money.Money.zero(move weregild.currency.EUR {}),
                std.Overflow { .. } => weregild.money.Money.zero(move weregild.currency.EUR {}),
                decimal.InvalidScale { .. } => weregild.money.Money.zero(move weregild.currency.EUR {}),
                decimal.Inexact { .. } => weregild.money.Money.zero(move weregild.currency.EUR {}),
            }
            n = n + weregild.money.Money.minor_units(m).to_u64()
            i += 1u64
        }
        last = n
    }
    last
}
BLOOD

if ! blood --db "$db" bench weregild.bench -k wp_ --samples "$samples" --warmup-ms 10 --min-ms 10 --save "$out" >"$out.log" 2>&1; then
  echo "wire_profile: blood bench failed:" >&2
  cat "$out.log" >&2
  exit 1
fi
rm -f "$out.log"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(open(sys.argv[1]).read().strip().split('\n')[-1])
print(f"{'probe':28s} {'insts/iter':>12s} {'allocs':>8s} {'heap bytes':>11s}")
for r in d['rows']:
    print(f"{r['name'].split('.')[-1]:28s} {r['insts']:12.0f} {r['allocs']:8.0f} {r['heap_bytes']:11.0f}")
PY
