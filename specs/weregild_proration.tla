----------------------- MODULE weregild_proration -----------------------
(*
  Protocol-level TLA+ model of weregild's proration bounds (WER-12).

  Modelled from weregild/proration.blood (prorate): for amount >= 0,
  0 <= kept <= total and all 7 decimal.Rounding modes,
      prorate(amount, kept, total, mode) = round(amount * kept / total, mode)
  with a single rounding at the currency's minor unit, total = 0 failing
  std.DivByZero.

  Finite abstraction:
    amounts x 7 rounding modes x (total, kept) pairs with totals
    {0,1,2,3,4,5,7,8} and every kept in 0..total, scanned by a deterministic
    index counter. Each reachable state is one proration input with its result
    and declared failure. Amounts reach past the 4-digit minor cap (10000) so a
    saturation bug cannot hide under the previous 9999 ceiling.

  Main config checks against an independent exact oracle:
    TypeOk          : state domains and bounds
    BoundsOk        : 0 <= prorate(amount, kept, total) <= amount
    FullPeriodExact : prorate(amount, total, total) = amount exactly
    ZeroKeptZero    : prorate(amount, 0, total) = 0
    DivByZeroOk     : total = 0 fails std.DivByZero; total > 0 succeeds
    Monotone        : prorate(amount, kept) <= prorate(amount, kept + 1)
    OracleAgreement : result equals the independent oracle
    Inv             : conjunction of the above

  Independent oracle:
    The ORACLE-BEGIN/ORACLE-END block owns the oracle outright and calls no
    implementation symbol (ImplRound, ImplProrate, the input tables, the scan
    or any implementation mutant flag), and uses neither \div nor %. It finds
    the floor k by exact multiplication inequalities (k*total <= amount*kept
    and (k+1)*total > amount*kept) over its own candidate window, then selects
    the mode result by on-product remainder comparisons and a multiplication
    parity test. WrongOracle perturbs the oracle by one, showing
    OracleAgreement is not an identity copy. The gate checks the block
    structurally and self-tests that OracleAgreement is load-bearing.

  Mutants flip one flag at a time and must fail:
    CeilOverBound      : Ceiling returns q + 1 even on exact division
    NegativeResult     : Floor of a non-exact share returns q - 1
    FullPeriodOffByOne : full period returns amount + 1
    WrongRoundingMode  : every mode truncates (ignores the requested mode)
    DivByZeroAccepted  : total = 0 returns 0 instead of failing DivByZero
    TieAlwaysUp        : HalfEven ties always round up, never to even (only
                         OracleAgreement catches it)
    MinorCappedAt9999  : results above 9999 saturate to 9999 (inert over the
                         previous 9999-ceiling input space; the added amount
                         10000 exposes it)
    WrongOracle        : the oracle itself is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  CeilOverBound,
  NegativeResult,
  FullPeriodOffByOne,
  WrongRoundingMode,
  DivByZeroAccepted,
  TieAlwaysUp,
  MinorCappedAt9999,
  WrongOracle

Amounts == <<0, 1, 2, 3, 5, 7, 10, 13, 100, 108, 1234, 9999, 10000>>

Modes ==
  <<"HalfEven", "HalfAwayFromZero", "HalfTowardZero",
    "TowardZero", "AwayFromZero", "Ceiling", "Floor">>

Days ==
  <<<<0, 0>>,
    <<1, 0>>, <<1, 1>>,
    <<2, 0>>, <<2, 1>>, <<2, 2>>,
    <<3, 0>>, <<3, 1>>, <<3, 2>>, <<3, 3>>,
    <<4, 0>>, <<4, 1>>, <<4, 2>>, <<4, 3>>, <<4, 4>>,
    <<5, 0>>, <<5, 1>>, <<5, 2>>, <<5, 3>>, <<5, 4>>, <<5, 5>>,
    <<7, 0>>, <<7, 1>>, <<7, 2>>, <<7, 3>>, <<7, 4>>, <<7, 5>>, <<7, 6>>, <<7, 7>>,
    <<8, 0>>, <<8, 1>>, <<8, 2>>, <<8, 3>>, <<8, 4>>, <<8, 5>>, <<8, 6>>, <<8, 7>>, <<8, 8>>>>

NA == Len(Amounts)
NM == Len(Modes)
ND == Len(Days)
TotalStates == NA * NM * ND

InputAt(i) ==
  LET im == i % NM
      ia == (i \div NM) % NA
      id == i \div (NM * NA)
      d == Days[id + 1]
  IN [amount |-> Amounts[ia + 1],
      mode |-> Modes[im + 1],
      total |-> d[1],
      kept |-> d[2]]

(* Implementation rounding over non-negative num and positive den. *)
ImplRound(num, den, mode) ==
  LET q == num \div den
      r == num % den
  IN IF WrongRoundingMode
     THEN q
     ELSE CASE mode = "Floor" ->
            IF NegativeResult /\ r /= 0 THEN q - 1 ELSE q
          [] mode = "Ceiling" ->
            IF CeilOverBound THEN q + 1
            ELSE IF r = 0 THEN q ELSE q + 1
          [] mode = "TowardZero" ->
            q
          [] mode = "AwayFromZero" ->
            IF r = 0 THEN q ELSE q + 1
          [] mode = "HalfEven" ->
            IF 2 * r > den THEN q + 1
            ELSE IF 2 * r < den THEN q
            ELSE IF TieAlwaysUp THEN q + 1
            ELSE IF q % 2 = 0 THEN q ELSE q + 1
          [] mode = "HalfAwayFromZero" ->
            IF 2 * r >= den THEN q + 1 ELSE q
          [] mode = "HalfTowardZero" ->
            IF 2 * r > den THEN q + 1 ELSE q

ImplProrate(amount, kept, total, mode) ==
  IF total = 0
  THEN IF DivByZeroAccepted
       THEN [ok |-> TRUE, minor |-> 0, failure |-> "None"]
       ELSE [ok |-> FALSE, minor |-> 0, failure |-> "DivByZero"]
  ELSE LET base == ImplRound(amount * kept, total, mode)
           bump == IF FullPeriodOffByOne /\ kept = total THEN base + 1 ELSE base
           val == IF MinorCappedAt9999 /\ bump > 9999 THEN 9999 ELSE bump
       IN [ok |-> TRUE, minor |-> val, failure |-> "None"]

(* ORACLE-BEGIN *)
(* Independent exact oracle: own candidate window, floor by multiplication
   inequalities, mode by on-product remainder comparison and multiplication
   parity test; by construction this block calls no implementation operator,
   input table or implementation mutant flag and uses neither \div nor %. *)

OracleCandidates(amount) == 0..amount

OracleFloor(amount, kept, total) ==
  CHOOSE k \in OracleCandidates(amount) :
    k * total <= amount * kept /\ (k + 1) * total > amount * kept

OracleParityEven(k) == \E m \in 0..k : 2 * m = k

OracleRound(amount, kept, total, mode) ==
  LET k == OracleFloor(amount, kept, total)
      exact == k * total = amount * kept
      twice == 2 * (amount * kept - k * total)
  IN CASE mode = "Floor" -> k
        [] mode = "Ceiling" -> IF exact THEN k ELSE k + 1
        [] mode = "TowardZero" -> k
        [] mode = "AwayFromZero" -> IF exact THEN k ELSE k + 1
        [] mode = "HalfEven" ->
             IF twice > total THEN k + 1
             ELSE IF twice < total THEN k
             ELSE IF OracleParityEven(k) THEN k ELSE k + 1
        [] mode = "HalfAwayFromZero" -> IF twice >= total THEN k + 1 ELSE k
        [] mode = "HalfTowardZero" -> IF twice > total THEN k + 1 ELSE k

OracleProrate(amount, kept, total, mode) ==
  LET val == OracleRound(amount, kept, total, mode)
  IN IF WrongOracle THEN val + 1 ELSE val
(* ORACLE-END *)

VARIABLES
  idx,
  amount,
  mode,
  total,
  kept,
  ok,
  minor,
  failure

vars == <<idx, amount, mode, total, kept, ok, minor, failure>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ amount \in {Amounts[i] : i \in 1..NA}
  /\ mode \in {Modes[i] : i \in 1..NM}
  /\ total \in 0..8
  /\ kept \in 0..8
  /\ kept <= total
  /\ ok \in BOOLEAN
  /\ failure \in {"None", "DivByZero"}
  /\ minor \in -1..10001

Init ==
  LET inp == InputAt(0)
      res == ImplProrate(inp.amount, inp.kept, inp.total, inp.mode)
  IN /\ idx = 0
     /\ amount = inp.amount
     /\ mode = inp.mode
     /\ total = inp.total
     /\ kept = inp.kept
     /\ ok = res.ok
     /\ minor = res.minor
     /\ failure = res.failure

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      res == ImplProrate(inp.amount, inp.kept, inp.total, inp.mode)
  IN /\ idx' = nxt
     /\ amount' = inp.amount
     /\ mode' = inp.mode
     /\ total' = inp.total
     /\ kept' = inp.kept
     /\ ok' = res.ok
     /\ minor' = res.minor
     /\ failure' = res.failure

Spec == Init /\ [][Next]_vars

BoundsOk == ok => (minor >= 0 /\ minor <= amount)

FullPeriodExact == ok /\ total > 0 /\ kept = total => minor = amount

ZeroKeptZero == ok /\ kept = 0 => minor = 0

DivByZeroOk ==
  /\ (total = 0 => (~ok /\ failure = "DivByZero"))
  /\ (total > 0 => ok /\ failure = "None")

Monotone ==
  ok /\ total > 0 /\ kept < total =>
    /\ ImplProrate(amount, kept, total, mode).minor
       <= ImplProrate(amount, kept + 1, total, mode).minor

OracleAgreement ==
  total > 0 => (ok /\ minor = OracleProrate(amount, kept, total, mode))

Inv ==
  /\ TypeOk
  /\ BoundsOk
  /\ FullPeriodExact
  /\ ZeroKeptZero
  /\ DivByZeroOk
  /\ Monotone
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
=============================================================================
