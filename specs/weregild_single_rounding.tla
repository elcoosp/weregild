----------------------- MODULE weregild_single_rounding -----------------------
(*
  Protocol-level TLA+ model of weregild's single-rounding money contract
  (WER-06).

  Modelled from weregild/money.blood:

    - Money carries a minor-unit amount and the currency's minor-unit
      scale (JPY 0, EUR 2, KWD 3);
    - Money.from_decimal rescales an exact decimal once directly into the
      currency's minor unit with the caller's decimal.Rounding mode;
    - Money.mul multiplies the minor-unit amount by an exact decimal
      quantity with one rounding into minor units;
    - Money.div divides the minor-unit amount by an exact decimal divisor
      with one rounding into minor units (a zero divisor fails DivByZero);
    - Money.parse accepts an exact decimal text only when its fractional
      digits fit the currency minor units (trailing zeros allowed) and
      otherwise fails Inexact, never silently rounding;
    - Money.format prints exactly the currency's minor-unit digits and
      preserves the stored value.

  Five rounding modes are modelled: HalfEven, HalfAwayFromZero, Floor,
  Ceiling, TowardZero.

  Finite abstraction:
    every state is one operation input scanned by a deterministic index:
    Rescale (currency x mode x mantissa x scale), Mul (currency x mode x
    amount x quantity mantissa x quantity scale), Div (the same with a
    positive divisor set including zero) and Parse (currency x fractional
    digits x fractional value). The grid includes exact ties (1250/10^4,
    5*5/10, ...), the double-rounding witness (1251/10^4 into cents:
    13 once, 12 twice), negative values and every currency's minor scale.

  Independent oracle (never calls the implementation predicates):
    OracleRound scans the two integer magnitude candidates around
    floor(|num|/den) and selects one by multiplication bound checks
    (Floor/Ceiling/TowardZero) or distance comparisons with an explicit
    tie rule (HalfEven/HalfAwayFromZero). OracleTie is a separate
    closed-form tie rule. OracleParse, OracleRescale and OracleRun derive
    the full outcome from OracleMinorUnits and OraclePow10 lookup tables.
    WrongOracle perturbs the oracle by one, proving the agreement
    invariants are not an identity copy.

  Main config checks:
    TypeOk                        : state domains are finite and bounded
    ResultAgreement               : implementation outcome equals the
                                    independent oracle for every op
    SingleRounding                : a rounding op result equals the direct
                                    single rounding of its exact rational
    TiesExact                     : on an exact half tie the result follows
                                    the mode's tie rule
    OutputScaleEqualsCurrency     : every result scale equals the currency
                                    minor units
    ParseRejectsExcessDigits      : excess non-zero fractional digits are
                                    refused with Inexact
    ParseExactAccepted            : exact text is accepted with the exact
                                    minor-unit amount
    FormatDigitsExact             : formatted text carries the currency
                                    minor-unit digits
    FormatValuePreserved          : format preserves the stored value
    DivByZeroRejected             : a zero divisor is refused
    RepresentationInvariant       : rescaling m/10^s and 10m/10^(s+1)
                                    produce the same result (determinism)
    DeterministicRound            : replaying the state input reproduces the
                                    stored result

  Mutants flip one flag at a time and must fail:
    DoubleRounding    : rounds twice through a finer intermediate scale
    TieWrongDirection : a half tie breaks the wrong way
    WrongScale        : the result and formatted digit count drift by one
    ParseRounds       : parse rounds excess digits instead of rejecting
    CeilFloorSwapped  : Ceiling and Floor are swapped
    WrongOracle       : the independent oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  DoubleRounding,
  TieWrongDirection,
  WrongScale,
  ParseRounds,
  CeilFloorSwapped,
  WrongOracle

Currencies == <<"JPY", "EUR", "KWD">>
Modes ==
  <<"HalfEven", "HalfAwayFromZero", "Floor", "Ceiling", "TowardZero">>
Mants ==
  <<-1251, -1250, -1249, -250, -125, -5, -1, 0,
    1, 5, 15, 125, 250, 1249, 1250, 1251>>
Scales == <<0, 1, 2, 3, 4>>
Amounts == <<-250, -125, -5, -1, 0, 1, 5, 25, 125, 250>>
MulQms == <<-25, -5, 1, 5, 25, 50, 125, 333>>
Qss == <<0, 1, 2, 3>>
DivQms == <<0, 1, 5, 25, 50, 125, 333>>
Fds == <<0, 1, 2, 3, 4>>
Fvs == <<0, 1, 5, 10, 15, 34, 100, 1200, 1234, 123400>>

NC == Len(Currencies)
NM == Len(Modes)
NMant == Len(Mants)
NS == Len(Scales)
NA == Len(Amounts)
NQmMul == Len(MulQms)
NQmDiv == Len(DivQms)
NQs == Len(Qss)
NFd == Len(Fds)
NFv == Len(Fvs)

NRescale == NC * NM * NMant * NS
NMul == NC * NM * NA * NQmMul * NQs
NDiv == NC * NM * NA * NQmDiv * NQs
NParse == NC * NFd * NFv
Total == NRescale + NMul + NDiv + NParse

InputAt(i) ==
  IF i < NRescale
  THEN LET ic == i % NC
           im == (i \div NC) % NM
           iv == (i \div (NC * NM)) % NMant
           is == i \div (NC * NM * NMant)
       IN [op |-> "Rescale", cur |-> Currencies[ic + 1],
           mode |-> Modes[im + 1], m |-> Mants[iv + 1],
           s |-> Scales[is + 1], A |-> 0, qm |-> 0, qs |-> 0,
           fd |-> 0, fv |-> 0]
  ELSE IF i < NRescale + NMul
  THEN LET b == i - NRescale
           ic == b % NC
           im == (b \div NC) % NM
           ia == (b \div (NC * NM)) % NA
           iq == (b \div (NC * NM * NA)) % NQmMul
           iqs == b \div (NC * NM * NA * NQmMul)
       IN [op |-> "Mul", cur |-> Currencies[ic + 1],
           mode |-> Modes[im + 1], m |-> 0, s |-> 0,
           A |-> Amounts[ia + 1], qm |-> MulQms[iq + 1],
           qs |-> Qss[iqs + 1], fd |-> 0, fv |-> 0]
  ELSE IF i < NRescale + NMul + NDiv
  THEN LET b == i - NRescale - NMul
           ic == b % NC
           im == (b \div NC) % NM
           ia == (b \div (NC * NM)) % NA
           iq == (b \div (NC * NM * NA)) % NQmDiv
           iqs == b \div (NC * NM * NA * NQmDiv)
       IN [op |-> "Div", cur |-> Currencies[ic + 1],
           mode |-> Modes[im + 1], m |-> 0, s |-> 0,
           A |-> Amounts[ia + 1], qm |-> DivQms[iq + 1],
           qs |-> Qss[iqs + 1], fd |-> 0, fv |-> 0]
  ELSE LET b == i - NRescale - NMul - NDiv
           ic == b % NC
           ifd == (b \div NC) % NFd
           ifv == b \div (NC * NFd)
       IN [op |-> "Parse", cur |-> Currencies[ic + 1],
           mode |-> "HalfEven", m |-> 0, s |-> 0, A |-> 0,
           qm |-> 0, qs |-> 0, fd |-> Fds[ifd + 1],
           fv |-> Fvs[ifv + 1]]

(* ---------------- implementation ---------------- *)

Abs(x) == IF x < 0 THEN -x ELSE x

ImplMinorUnits(c) ==
  CASE c = "JPY" -> 0
    [] c = "EUR" -> 2
    [] c = "KWD" -> 3
    [] OTHER -> 0

ImplPow10(n) ==
  CASE n = 0 -> 1
    [] n = 1 -> 10
    [] n = 2 -> 100
    [] n = 3 -> 1000
    [] n = 4 -> 10000
    [] n = 5 -> 100000
    [] OTHER -> 1

ImplRoundOnce(num, den, mode) ==
  LET neg == num < 0
      M == Abs(num)
      q == M \div den
      r == M % den
      floorInc == neg /\ r > 0
      ceilInc == (~neg) /\ r > 0
      inc == CASE mode = "Floor" ->
                 IF CeilFloorSwapped THEN ceilInc ELSE floorInc
             [] mode = "Ceiling" ->
                 IF CeilFloorSwapped THEN floorInc ELSE ceilInc
             [] mode = "TowardZero" -> FALSE
             [] mode = "HalfEven" ->
                 IF 2 * r > den THEN TRUE
                 ELSE IF 2 * r < den THEN FALSE
                 ELSE IF TieWrongDirection THEN q % 2 = 0
                      ELSE q % 2 = 1
             [] mode = "HalfAwayFromZero" ->
                 IF TieWrongDirection THEN 2 * r > den
                 ELSE 2 * r >= den
      mag == q + (IF inc THEN 1 ELSE 0)
  IN IF neg THEN -mag ELSE mag

ImplRound(num, den, mode) ==
  IF DoubleRounding /\ den >= 100 /\ den % 100 = 0
  THEN ImplRoundOnce(ImplRoundOnce(num, den \div 10, mode), 10, mode)
  ELSE ImplRoundOnce(num, den, mode)

ImplRescaleValue(c, m, s, mode) ==
  LET mu == ImplMinorUnits(c)
      num == m * (IF s < mu THEN ImplPow10(mu - s) ELSE 1)
      den == IF s > mu THEN ImplPow10(s - mu) ELSE 1
  IN ImplRound(num, den, mode)

ImplParse(c, fd, fv) ==
  LET mu == ImplMinorUnits(c)
  IN IF fd <= mu
     THEN [ok |-> TRUE, minor |-> fv * ImplPow10(mu - fd),
           reason |-> "None"]
     ELSE LET d == ImplPow10(fd - mu)
          IN IF ParseRounds
             THEN [ok |-> TRUE,
                   minor |-> ImplRound(fv, d, "HalfEven"),
                   reason |-> "None"]
             ELSE IF fv % d = 0
                  THEN [ok |-> TRUE, minor |-> fv \div d,
                        reason |-> "None"]
                  ELSE [ok |-> FALSE, minor |-> 0,
                        reason |-> "Inexact"]

ImplRun(inp) ==
  LET mu == ImplMinorUnits(inp.cur)
      sc == IF WrongScale THEN mu + 1 ELSE mu
  IN CASE inp.op = "Parse" ->
       LET p == ImplParse(inp.cur, inp.fd, inp.fv)
       IN [num |-> 0, den |-> 1, res |-> p.minor, ok |-> p.ok,
           reason |-> p.reason, scale |-> sc, fmtDigits |-> sc,
           fmtValue |-> p.minor]
     [] inp.op = "Rescale" ->
       LET num == inp.m * (IF inp.s < mu THEN ImplPow10(mu - inp.s)
                           ELSE 1)
           den == IF inp.s > mu THEN ImplPow10(inp.s - mu) ELSE 1
           r == ImplRound(num, den, inp.mode)
       IN [num |-> num, den |-> den, res |-> r, ok |-> TRUE,
           reason |-> "None", scale |-> sc, fmtDigits |-> sc,
           fmtValue |-> r]
     [] inp.op = "Mul" ->
       LET num == inp.A * inp.qm
           den == ImplPow10(inp.qs)
           r == ImplRound(num, den, inp.mode)
       IN [num |-> num, den |-> den, res |-> r, ok |-> TRUE,
           reason |-> "None", scale |-> sc, fmtDigits |-> sc,
           fmtValue |-> r]
     [] inp.op = "Div" ->
       IF inp.qm = 0
       THEN [num |-> 0, den |-> 1, res |-> 0, ok |-> FALSE,
             reason |-> "DivByZero", scale |-> sc, fmtDigits |-> sc,
             fmtValue |-> 0]
       ELSE LET num == inp.A * ImplPow10(inp.qs)
                den == inp.qm
                r == ImplRound(num, den, inp.mode)
            IN [num |-> num, den |-> den, res |-> r, ok |-> TRUE,
                reason |-> "None", scale |-> sc, fmtDigits |-> sc,
                fmtValue |-> r]

(* ---------------- independent oracle ---------------- *)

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
    [] n = 5 -> 100000
    [] OTHER -> 1

OracleDist(M, den, k) == Abs(M - k * den)

OracleAdmissible(M, den, neg, mode, k) ==
  LET q0 == M \div den
      qs == q0..(q0 + 1)
      floorMag == k * den <= M /\ (k + 1) * den > M
      ceilMag == k * den >= M /\ (k - 1) * den < M
      d == OracleDist(M, den, k)
  IN CASE mode = "Floor" -> IF neg THEN ceilMag ELSE floorMag
       [] mode = "Ceiling" -> IF neg THEN floorMag ELSE ceilMag
       [] mode = "TowardZero" -> floorMag
       [] mode = "HalfEven" ->
            /\ \A j \in qs : d <= OracleDist(M, den, j)
            /\ \A j \in qs :
                 OracleDist(M, den, j) = d => (j = k \/ k % 2 = 0)
       [] mode = "HalfAwayFromZero" ->
            /\ \A j \in qs : d <= OracleDist(M, den, j)
            /\ \A j \in qs :
                 OracleDist(M, den, j) = d => (j = k \/ k >= j)

OracleRound(num, den, mode) ==
  LET neg == num < 0
      M == Abs(num)
      q0 == M \div den
      k == CHOOSE k \in q0..(q0 + 1) :
             OracleAdmissible(M, den, neg, mode, k)
      v == IF neg THEN -k ELSE k
  IN IF WrongOracle THEN v + 1 ELSE v

OracleTie(num, den, mode) ==
  LET neg == num < 0
      M == Abs(num)
      q0 == M \div den
      mag == CASE mode = "HalfEven" ->
                   IF q0 % 2 = 0 THEN q0 ELSE q0 + 1
             [] mode = "HalfAwayFromZero" -> q0 + 1
             [] mode = "Floor" -> IF neg THEN q0 + 1 ELSE q0
             [] mode = "Ceiling" -> IF neg THEN q0 ELSE q0 + 1
             [] mode = "TowardZero" -> q0
  IN IF neg THEN -mag ELSE mag

TieCase(num, den) ==
  den > 1 /\ 2 * (Abs(num) % den) = den

OracleParse(c, fd, fv) ==
  LET mu == OracleMinorUnits(c)
  IN IF fd <= mu
     THEN [ok |-> TRUE, minor |-> fv * OraclePow10(mu - fd),
           reason |-> "None"]
     ELSE LET d == OraclePow10(fd - mu)
          IN IF fv % d = 0
             THEN [ok |-> TRUE, minor |-> fv \div d, reason |-> "None"]
             ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Inexact"]

OracleRun(inp) ==
  LET mu == OracleMinorUnits(inp.cur)
  IN CASE inp.op = "Parse" ->
       LET p == OracleParse(inp.cur, inp.fd, inp.fv)
       IN [res |-> p.minor, ok |-> p.ok, reason |-> p.reason]
     [] inp.op = "Rescale" ->
       LET num == inp.m * (IF inp.s < mu THEN OraclePow10(mu - inp.s)
                           ELSE 1)
           den == IF inp.s > mu THEN OraclePow10(inp.s - mu) ELSE 1
       IN [res |-> OracleRound(num, den, inp.mode), ok |-> TRUE,
           reason |-> "None"]
     [] inp.op = "Mul" ->
       [res |-> OracleRound(inp.A * inp.qm, OraclePow10(inp.qs),
                            inp.mode),
        ok |-> TRUE, reason |-> "None"]
     [] inp.op = "Div" ->
       IF inp.qm = 0
       THEN [res |-> 0, ok |-> FALSE, reason |-> "DivByZero"]
       ELSE [res |-> OracleRound(inp.A * OraclePow10(inp.qs), inp.qm,
                                 inp.mode),
             ok |-> TRUE, reason |-> "None"]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  op,
  cur,
  mode,
  m,
  s,
  A,
  qm,
  qs,
  fd,
  fv,
  num,
  den,
  res,
  outScale,
  ok,
  reason,
  fmtDigits,
  fmtValue

vars == <<idx, op, cur, mode, m, s, A, qm, qs, fd, fv,
          num, den, res, outScale, ok, reason, fmtDigits, fmtValue>>

CurInp ==
  [op |-> op, cur |-> cur, mode |-> mode, m |-> m, s |-> s,
   A |-> A, qm |-> qm, qs |-> qs, fd |-> fd, fv |-> fv]

TypeOk ==
  /\ idx \in 0..(Total - 1)
  /\ op \in {"Rescale", "Mul", "Div", "Parse"}
  /\ cur \in {Currencies[j] : j \in 1..NC}
  /\ mode \in {Modes[j] : j \in 1..NM}
  /\ m \in -100000..100000
  /\ s \in 0..5
  /\ A \in -100000..100000
  /\ qm \in -100000..100000
  /\ qs \in 0..4
  /\ fd \in 0..4
  /\ fv \in 0..200000
  /\ num \in -1000000000..1000000000
  /\ den \in 1..100000
  /\ res \in -1000000000..1000000000
  /\ outScale \in 0..5
  /\ ok \in BOOLEAN
  /\ reason \in {"None", "Inexact", "DivByZero"}
  /\ fmtDigits \in 0..5
  /\ fmtValue \in -1000000000..1000000000

Init ==
  LET inp == InputAt(0)
      r == ImplRun(inp)
  IN /\ idx = 0
     /\ op = inp.op
     /\ cur = inp.cur
     /\ mode = inp.mode
     /\ m = inp.m
     /\ s = inp.s
     /\ A = inp.A
     /\ qm = inp.qm
     /\ qs = inp.qs
     /\ fd = inp.fd
     /\ fv = inp.fv
     /\ num = r.num
     /\ den = r.den
     /\ res = r.res
     /\ outScale = r.scale
     /\ ok = r.ok
     /\ reason = r.reason
     /\ fmtDigits = r.fmtDigits
     /\ fmtValue = r.fmtValue

Next ==
  LET nxt == (idx + 1) % Total
      inp == InputAt(nxt)
      r == ImplRun(inp)
  IN /\ idx' = nxt
     /\ op' = inp.op
     /\ cur' = inp.cur
     /\ mode' = inp.mode
     /\ m' = inp.m
     /\ s' = inp.s
     /\ A' = inp.A
     /\ qm' = inp.qm
     /\ qs' = inp.qs
     /\ fd' = inp.fd
     /\ fv' = inp.fv
     /\ num' = r.num
     /\ den' = r.den
     /\ res' = r.res
     /\ outScale' = r.scale
     /\ ok' = r.ok
     /\ reason' = r.reason
     /\ fmtDigits' = r.fmtDigits
     /\ fmtValue' = r.fmtValue

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

ResultAgreement ==
  LET o == OracleRun(CurInp)
  IN /\ res = o.res
     /\ ok = o.ok
     /\ reason = o.reason

SingleRounding ==
  (op \in {"Rescale", "Mul", "Div"} /\ ok) =>
    res = OracleRound(num, den, mode)

TiesExact ==
  (op \in {"Rescale", "Mul", "Div"} /\ ok /\ TieCase(num, den)) =>
    res = OracleTie(num, den, mode)

OutputScaleEqualsCurrency ==
  outScale = OracleMinorUnits(cur)

ParseExactNow ==
  IF fd <= OracleMinorUnits(cur)
  THEN TRUE
  ELSE fv % OraclePow10(fd - OracleMinorUnits(cur)) = 0

ParseRejectsExcessDigits ==
  (op = "Parse" /\ ~ParseExactNow) =>
    (~ok /\ reason = "Inexact")

ParseExactAccepted ==
  (op = "Parse" /\ ParseExactNow) =>
    (ok /\ res = OracleParse(cur, fd, fv).minor)

FormatDigitsExact ==
  fmtDigits = OracleMinorUnits(cur)

FormatValuePreserved ==
  fmtValue = res

DivByZeroRejected ==
  (op = "Div" /\ qm = 0) => (~ok /\ reason = "DivByZero")

DeterministicRound ==
  LET o == ImplRun(CurInp)
  IN /\ res = o.res
     /\ ok = o.ok
     /\ reason = o.reason
     /\ outScale = o.scale
     /\ fmtDigits = o.fmtDigits
     /\ fmtValue = o.fmtValue

RepresentationInvariant ==
  (op = "Rescale" /\ ok) =>
    ImplRescaleValue(cur, m, s, mode)
      = ImplRescaleValue(cur, m * 10, s + 1, mode)

Inv ==
  /\ TypeOk
  /\ ResultAgreement
  /\ SingleRounding
  /\ TiesExact
  /\ OutputScaleEqualsCurrency
  /\ ParseRejectsExcessDigits
  /\ ParseExactAccepted
  /\ FormatDigitsExact
  /\ FormatValuePreserved
  /\ DivByZeroRejected
  /\ DeterministicRound
  /\ RepresentationInvariant
=============================================================================
