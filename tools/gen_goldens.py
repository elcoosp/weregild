#!/usr/bin/env python3
"""Generate fixtures/goldens.json.

External-oracle golden fixtures for weregild (WER-06, WER-07, WER-12, WER-14).
Every expectation is computed by an independent Python implementation:

* arithmetic rounding uses Python's decimal module with a high precision context
  and the matching IEEE 754 / Python decimal rounding mode
  (HalfEven -> ROUND_HALF_EVEN, HalfAwayFromZero -> ROUND_HALF_UP,
  HalfTowardZero -> ROUND_HALF_DOWN, TowardZero -> ROUND_DOWN,
  AwayFromZero -> ROUND_UP, Ceiling -> ROUND_CEILING, Floor -> ROUND_FLOOR);
* an exact Fraction implementation cross-checks every rounded value, so a
  precision artefact in the decimal division can never enter a fixture;
* largest-remainder allocation uses exact Python integers (Hamilton method,
  leftover units go to the largest remainders, ties to the earlier index).

The grid is fixed and deterministic; running the script twice writes identical
bytes. Output decimals are plain strings with the currency's minor-unit digits
("12.34", "JPY" -> "123", "KWD" -> "1.234").
"""

from __future__ import annotations

import json
import os
from decimal import Decimal, ROUND_CEILING, ROUND_DOWN, ROUND_FLOOR, ROUND_HALF_DOWN
from decimal import ROUND_HALF_EVEN, ROUND_HALF_UP, ROUND_UP, localcontext
from fractions import Fraction

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_PATH = os.path.join(ROOT, "fixtures", "goldens.json")

ROUNDING_MODES = [
    "HalfEven",
    "HalfAwayFromZero",
    "HalfTowardZero",
    "TowardZero",
    "AwayFromZero",
    "Ceiling",
    "Floor",
]

PY_ROUNDING = {
    "HalfEven": ROUND_HALF_EVEN,
    "HalfAwayFromZero": ROUND_HALF_UP,
    "HalfTowardZero": ROUND_HALF_DOWN,
    "TowardZero": ROUND_DOWN,
    "AwayFromZero": ROUND_UP,
    "Ceiling": ROUND_CEILING,
    "Floor": ROUND_FLOOR,
}

MINOR_UNITS = {"EUR": 2, "JPY": 0, "KWD": 3, "USD": 2}
CURRENCIES = ["EUR", "JPY", "KWD"]

BPS_GRID = [0, 500, 1900, 2000, 2500, 10000]
MINOR_GRID = list(range(-500, 501, 7))

PRORATE_TOTALS = [1, 3, 7, 30, 365]
PRORATE_AMOUNTS = list(range(0, 1001, 97))

ALLOCATE_AMOUNTS = [0, 1, 3, 7, 97, 100, 1234, 10000, -1, -100, -1234]
ALLOCATE_WEIGHTS = [
    [1],
    [1, 1, 1],
    [1, 2, 3],
    [0, 1, 1],
    [3, 1, 4, 1, 5],
    [7, 11, 13, 17],
]

# Rates copied verbatim from weregild/fx.blood (FX_PER_EUR).
FX_PER_EUR = {
    "EUR": "1",
    "USD": "1.0823",
    "GBP": "0.8412",
    "CHF": "0.9385",
    "JPY": "160.50",
    "KWD": "0.3310",
}
FX_AMOUNTS = [-10000, -1234, -500, -1, 0, 1, 5, 123, 500, 1234, 10000]
FX_TARGETS = ["USD", "JPY", "KWD"]


def round_fraction_exact(num: int, den: int, mode: str) -> int:
    """Round the exact rational num/den to an integer with the named mode.

    This mirrors decimal.Rounding as defined by the decimal package: Floor,
    Ceiling, TowardZero, AwayFromZero and the three half modes.
    """
    if den <= 0:
        raise ValueError("denominator must be positive")
    q, r = divmod(num, den)  # q = floor(num/den), 0 <= r < den
    if r == 0:
        return q
    if mode == "Floor":
        return q
    if mode == "Ceiling":
        return q + 1
    if mode == "TowardZero":
        return q if num >= 0 else q + 1
    if mode == "AwayFromZero":
        return q + 1 if num >= 0 else q
    twice = 2 * r
    if twice > den:
        return q + 1
    if twice < den:
        return q
    if mode == "HalfEven":
        return q if q % 2 == 0 else q + 1
    if mode == "HalfAwayFromZero":
        return q + 1 if num >= 0 else q
    if mode == "HalfTowardZero":
        return q if num >= 0 else q + 1
    raise ValueError("unknown rounding mode: " + mode)


def round_decimal(num: int, den: int, mode: str) -> int:
    """Round num/den with Python's decimal module, cross-checked by Fraction."""
    frac_value = round_fraction_exact(num, den, mode)
    with localcontext() as ctx:
        ctx.prec = 80
        quotient = Decimal(num) / Decimal(den)
        dec_value = int(quotient.quantize(Decimal(1), rounding=PY_ROUNDING[mode]))
    if dec_value != frac_value:
        raise AssertionError(
            "decimal/Fraction disagreement for %d/%d %s: %d vs %d"
            % (num, den, mode, dec_value, frac_value)
        )
    return dec_value


def fmt_minor(minor: int, digits: int) -> str:
    if minor == 0:
        minor = 0
    sign = "-" if minor < 0 else ""
    mag = abs(minor)
    if digits == 0:
        return sign + str(mag)
    digits_str = str(mag).rjust(digits + 1, "0")
    return sign + digits_str[:-digits] + "." + digits_str[-digits:]


def rate_fraction(text: str) -> Fraction:
    return Fraction(text)


def gen_tax() -> list[dict]:
    rows: list[dict] = []
    for op in ["tax_on", "tax_from_gross"]:
        for bps in BPS_GRID:
            for cur in CURRENCIES:
                digits = MINOR_UNITS[cur]
                for minor in MINOR_GRID:
                    for mode in ROUNDING_MODES:
                        num = minor * bps
                        den = 10000 if op == "tax_on" else 10000 + bps
                        result = round_decimal(num, den, mode)
                        rows.append(
                            {
                                "op": op,
                                "cur": cur,
                                "bps": bps,
                                "minor": minor,
                                "mode": mode,
                                "expect": fmt_minor(result, digits),
                            }
                        )
    return rows


def gen_prorate() -> list[dict]:
    rows: list[dict] = []
    for cur in CURRENCIES:
        digits = MINOR_UNITS[cur]
        for total in PRORATE_TOTALS:
            for kept in range(0, total + 1, 13):
                for amount_minor in PRORATE_AMOUNTS:
                    for mode in ROUNDING_MODES:
                        result = round_decimal(amount_minor * kept, total, mode)
                        rows.append(
                            {
                                "cur": cur,
                                "amount_minor": amount_minor,
                                "kept": kept,
                                "total": total,
                                "mode": mode,
                                "expect": fmt_minor(result, digits),
                            }
                        )
    return rows


def allocate_minor(total_minor: int, weights: list[int]) -> list[int]:
    tw = sum(weights)
    if tw <= 0:
        raise ValueError("total weight must be positive")
    mag = abs(total_minor)
    quotients = []
    remainders = []
    for w in weights:
        q, r = divmod(mag * w, tw)
        quotients.append(q)
        remainders.append(r)
    leftover = mag - sum(quotients)
    order = sorted(range(len(weights)), key=lambda i: (-remainders[i], i))
    for k in range(leftover):
        quotients[order[k]] += 1
    if total_minor < 0:
        return [-q for q in quotients]
    return quotients


def gen_allocate() -> list[dict]:
    rows: list[dict] = []
    for cur in CURRENCIES:
        digits = MINOR_UNITS[cur]
        for amount_minor in ALLOCATE_AMOUNTS:
            for weights in ALLOCATE_WEIGHTS:
                shares = allocate_minor(amount_minor, weights)
                if sum(shares) != amount_minor:
                    raise AssertionError("allocation does not conserve")
                rows.append(
                    {
                        "cur": cur,
                        "amount_minor": amount_minor,
                        "weights": list(weights),
                        "expect": [fmt_minor(s, digits) for s in shares],
                    }
                )
    return rows


def gen_fx() -> list[dict]:
    rows: list[dict] = []
    eur_digits = MINOR_UNITS["EUR"]
    for target in FX_TARGETS:
        target_digits = MINOR_UNITS[target]
        per_eur = rate_fraction(FX_PER_EUR[target])
        for amount_minor in FX_AMOUNTS:
            for mode in ROUNDING_MODES:
                # amount_major = amount_minor / 10^eur_digits; target_minor =
                # amount_major * per_eur * 10^target_digits, rounded once.
                num = amount_minor * per_eur.numerator
                den = per_eur.denominator
                if target_digits > eur_digits:
                    num *= 10 ** (target_digits - eur_digits)
                elif eur_digits > target_digits:
                    den *= 10 ** (eur_digits - target_digits)
                result = round_decimal(num, den, mode)
                rows.append(
                    {
                        "to": target,
                        "amount_minor": amount_minor,
                        "mode": mode,
                        "expect": fmt_minor(result, target_digits),
                    }
                )
    return rows


def main() -> None:
    tax = gen_tax()
    prorate = gen_prorate()
    allocate = gen_allocate()
    fx = gen_fx()
    tax_on = sum(1 for row in tax if row["op"] == "tax_on")
    tax_from_gross = sum(1 for row in tax if row["op"] == "tax_from_gross")
    counts = {
        "tax_on": tax_on,
        "tax_from_gross": tax_from_gross,
        "prorate": len(prorate),
        "allocate": len(allocate),
        "fx": len(fx),
        "total": len(tax) + len(prorate) + len(allocate) + len(fx),
    }
    document = {
        "schema": 1,
        "oracle": "python decimal",
        "generated_by": "tools/gen_goldens.py",
        "invariants": ["WER-06", "WER-07", "WER-12", "WER-14"],
        "rounding_modes": ROUNDING_MODES,
        "counts": counts,
        "tax": tax,
        "prorate": prorate,
        "allocate": allocate,
        "fx": fx,
    }
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as handle:
        json.dump(document, handle, indent=1, ensure_ascii=True)
        handle.write("\n")
    print("wrote %s: %d tax, %d prorate, %d allocate, %d fx, total %d" % (
        OUT_PATH, len(tax), len(prorate), len(allocate), len(fx), counts["total"]
    ))


if __name__ == "__main__":
    main()
