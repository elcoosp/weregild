----------------------- MODULE weregild_money_scale -----------------------
(*
  Protocol-level TLA+ model of the weregild Money invariant (WER-18).

  Modelled from weregild/money.blood and weregild/currency.blood:

    - a finite currency table carries JPY (0 minor units), EUR (2) and
      KWD (3); every stored Money value carries both a minor-unit amount
      and the decimal scale of the stored value;
    - the Money invariant is that every stored value carries
      scale == the currency's minor units (JPY 0, EUR 2, KWD 3);
    - Money.parse reads a plain decimal text with a fractional digit count
      and refuses more fractional digits than the currency's minor unit
      (decimal.Inexact) instead of rounding;
    - Money.format writes the canonical text with exactly the currency's
      minor-unit digits (no fractional digits for JPY, three for KWD);
    - Money.add combines two values in the same currency exactly in minor
      units and refuses a currency mismatch (std.Malformed);
    - a stored value records (minor, scale, currency).

  Finite abstraction:
    currency in {JPY, EUR, KWD}, minor amount in {-250, 0, 1, 5, 234, 1500},
    second currency in {JPY, EUR, KWD}, second amount in the same grid,
    fractional digits in {0, 1, 2, 3, 4}, fractional value in {0, 1, 5, 34, 234},
    scanned by a deterministic index.

  Independent oracle (never calls the implementation predicates):
    OracleMinorUnits holds its own currency table, OraclePow10 is a separate
    lookup table, OracleParse computes exact acceptance and minor amount from
    the table, and OracleAdd computes the exact same-currency sum and the
    mismatch refusal. The WrongOracle flag perturbs the oracle result so the
    mutant proves the oracle is not an identity copy of the implementation.

  Main config checks:
    TypeOk                       : state domains and bounds
    StoredScaleMatchesMinorUnits : every stored value has scale = minor units
    ParseExtraDigitsRejected     : fractional digits > minor units are refused
    ParseOracleAgreement         : parse result agrees with the exact oracle
    FormatDigitsExact            : formatted text has exactly minor-unit digits
    FormatValueExact             : format preserves the stored minor value
    ArithmeticExact              : same-currency add is exact in minor units and
                                   the result carries the currency's scale
    CurrencyMismatchRejected     : a cross-currency add is refused
    AddOracleAgreement           : add agrees with the independent add oracle
    ArithmeticScaleExact         : an arithmetic result carries minor-unit scale
    Inv                          : conjunction of the above

  Mutants flip one flag at a time and must fail:
    ScaleDrift                 : stored scale drifts to minor units + 1
    JpyZero                    : JPY is treated as a 2-digit currency
    Truncation3                : KWD third digit is truncated
    CurrencyMismatchAccepted   : a cross-currency add is accepted
    FormatRounds               : KWD format drops to 2 digits and rounds
    WrongOracle                : the independent oracle parse is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  ScaleDrift,
  JpyZero,
  Truncation3,
  CurrencyMismatchAccepted,
  FormatRounds,
  WrongOracle

Currencies == <<"JPY", "EUR", "KWD">>
Amounts == <<-250, 0, 1, 5, 234, 1500>>
FracDigits == <<0, 1, 2, 3, 4>>
FracValues == <<0, 1, 5, 34, 234>>

NC == Len(Currencies)
NA == Len(Amounts)
NF == Len(FracDigits)
NV == Len(FracValues)
TotalStates == NC * NA * NC * NA * NF * NV

InputAt(i) ==
  LET ic == i % NC
      ia == (i \div NC) % NA
      ic2 == (i \div (NC * NA)) % NC
      ib == (i \div (NC * NA * NC)) % NA
      ifd == (i \div (NC * NA * NC * NA)) % NF
      ifv == (i \div (NC * NA * NC * NA * NF)) % NV
  IN [cur |-> Currencies[ic + 1],
      minor |-> Amounts[ia + 1],
      cur2 |-> Currencies[ic2 + 1],
      minorB |-> Amounts[ib + 1],
      fd |-> FracDigits[ifd + 1],
      fv |-> FracValues[ifv + 1]]

(* ---------------- implementation: currency minor units and constructors ------- *)

ImplMinorUnits(c) ==
  IF JpyZero /\ c = "JPY"
  THEN 2
  ELSE CASE c = "JPY" -> 0
        [] c = "EUR" -> 2
        [] c = "KWD" -> 3
        [] OTHER -> 0

ImplPow10(n) == 10 ^ n

ImplStoreScale(c) ==
  IF ScaleDrift THEN ImplMinorUnits(c) + 1 ELSE ImplMinorUnits(c)

ImplParse(c, fd, fv) ==
  LET mu == ImplMinorUnits(c)
      exact == IF fd <= mu
               THEN [ok |-> TRUE, minor |-> fv * ImplPow10(mu - fd), reason |-> "None"]
               ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Inexact"]
  IN IF Truncation3 /\ c = "KWD" /\ exact.ok
     THEN [ok |-> TRUE, minor |-> (exact.minor \div 10) * 10, reason |-> "None"]
     ELSE exact

ImplAdd(c1, A, c2, B) ==
  IF c1 /= c2
  THEN IF CurrencyMismatchAccepted
       THEN [ok |-> TRUE, minor |-> A + B, reason |-> "None", scale |-> ImplMinorUnits(c1)]
       ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Malformed", scale |-> ImplMinorUnits(c1)]
  ELSE LET sum == A + B
           res == IF Truncation3 /\ c1 = "KWD" THEN (sum \div 10) * 10 ELSE sum
       IN [ok |-> TRUE, minor |-> res, reason |-> "None", scale |-> ImplMinorUnits(c1)]

ImplFormat(c, m) ==
  LET mu == ImplMinorUnits(c)
  IN IF FormatRounds /\ c = "KWD"
     THEN [digits |-> 2, value |-> ((m + 5) \div 10) * 10]
     ELSE [digits |-> mu, value |-> m]

(* ---------------- independent exact Money oracle ---------------- *)

OracleMinorUnits(c) ==
  CASE c = "JPY" -> 0
    [] c = "EUR" -> 2
    [] c = "KWD" -> 3
    [] OTHER -> 0

OraclePow10(n) ==
  CASE n = 0 -> 1
    [] n = 1 -> 10
    [] n = 2 -> 100
    [] n = 3 -> 1000
    [] n = 4 -> 10000
    [] OTHER -> 1

OracleParse(c, fd, fv) ==
  LET mu == OracleMinorUnits(c)
  IN IF fd > mu
     THEN [ok |-> FALSE, minor |-> 0]
     ELSE LET base == [ok |-> TRUE, minor |-> fv * OraclePow10(mu - fd)]
          IN IF WrongOracle
             THEN [ok |-> TRUE, minor |-> base.minor + 1]
             ELSE base

OracleAdd(c1, A, c2, B) ==
  IF c1 /= c2
  THEN [ok |-> FALSE, minor |-> 0]
  ELSE [ok |-> TRUE, minor |-> A + B]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  cur,
  minor,
  cur2,
  minorB,
  fd,
  fv,
  storedScale,
  parsedOk,
  parsedMinor,
  parsedReason,
  addOk,
  addMinor,
  addReason,
  addScale,
  fmtDigits,
  fmtValue

vars == <<idx, cur, minor, cur2, minorB, fd, fv, storedScale,
          parsedOk, parsedMinor, parsedReason,
          addOk, addMinor, addReason, addScale,
          fmtDigits, fmtValue>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ cur \in {Currencies[j] : j \in 1..NC}
  /\ minor \in {Amounts[j] : j \in 1..NA}
  /\ cur2 \in {Currencies[j] : j \in 1..NC}
  /\ minorB \in {Amounts[j] : j \in 1..NA}
  /\ fd \in {FracDigits[j] : j \in 1..NF}
  /\ fv \in {FracValues[j] : j \in 1..NV}
  /\ storedScale \in 0..4
  /\ parsedOk \in BOOLEAN
  /\ parsedMinor \in -2000000..2000000
  /\ parsedReason \in {"None", "Inexact"}
  /\ addOk \in BOOLEAN
  /\ addMinor \in -2000000..2000000
  /\ addReason \in {"None", "Malformed"}
  /\ addScale \in 0..4
  /\ fmtDigits \in 0..4
  /\ fmtValue \in -2000000..2000000

Init ==
  LET inp == InputAt(0)
      p == ImplParse(inp.cur, inp.fd, inp.fv)
      a == ImplAdd(inp.cur, inp.minor, inp.cur2, inp.minorB)
      f == ImplFormat(inp.cur, inp.minor)
  IN /\ idx = 0
     /\ cur = inp.cur
     /\ minor = inp.minor
     /\ cur2 = inp.cur2
     /\ minorB = inp.minorB
     /\ fd = inp.fd
     /\ fv = inp.fv
     /\ storedScale = ImplStoreScale(inp.cur)
     /\ parsedOk = p.ok
     /\ parsedMinor = p.minor
     /\ parsedReason = p.reason
     /\ addOk = a.ok
     /\ addMinor = a.minor
     /\ addReason = a.reason
     /\ addScale = a.scale
     /\ fmtDigits = f.digits
     /\ fmtValue = f.value

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      p == ImplParse(inp.cur, inp.fd, inp.fv)
      a == ImplAdd(inp.cur, inp.minor, inp.cur2, inp.minorB)
      f == ImplFormat(inp.cur, inp.minor)
  IN /\ idx' = nxt
     /\ cur' = inp.cur
     /\ minor' = inp.minor
     /\ cur2' = inp.cur2
     /\ minorB' = inp.minorB
     /\ fd' = inp.fd
     /\ fv' = inp.fv
     /\ storedScale' = ImplStoreScale(inp.cur)
     /\ parsedOk' = p.ok
     /\ parsedMinor' = p.minor
     /\ parsedReason' = p.reason
     /\ addOk' = a.ok
     /\ addMinor' = a.minor
     /\ addReason' = a.reason
     /\ addScale' = a.scale
     /\ fmtDigits' = f.digits
     /\ fmtValue' = f.value

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

StoredScaleMatchesMinorUnits ==
  storedScale = OracleMinorUnits(cur)

ParseExtraDigitsRejected ==
  (fd > OracleMinorUnits(cur)) =>
    (~parsedOk /\ parsedReason = "Inexact")

ParseOracleAgreement ==
  parsedOk = OracleParse(cur, fd, fv).ok
  /\ (parsedOk => parsedMinor = OracleParse(cur, fd, fv).minor)

FormatDigitsExact ==
  fmtDigits = OracleMinorUnits(cur)

FormatValueExact ==
  fmtValue = minor

ArithmeticExact ==
  (cur = cur2) =>
    (addOk /\ addMinor = OracleAdd(cur, minor, cur2, minorB).minor
      /\ addScale = OracleMinorUnits(cur))

CurrencyMismatchRejected ==
  (cur /= cur2) =>
    (~addOk /\ addReason = "Malformed" /\ addMinor = 0)

AddOracleAgreement ==
  addOk = OracleAdd(cur, minor, cur2, minorB).ok
  /\ (addOk => addMinor = OracleAdd(cur, minor, cur2, minorB).minor)

ArithmeticScaleExact ==
  addScale = OracleMinorUnits(cur)

Inv ==
  /\ TypeOk
  /\ StoredScaleMatchesMinorUnits
  /\ ParseExtraDigitsRejected
  /\ ParseOracleAgreement
  /\ FormatDigitsExact
  /\ FormatValueExact
  /\ ArithmeticExact
  /\ CurrencyMismatchRejected
  /\ AddOracleAgreement
  /\ ArithmeticScaleExact
=============================================================================
