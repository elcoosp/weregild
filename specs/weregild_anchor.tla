--------------------------- MODULE weregild_anchor ---------------------------
(*
  Protocol-level TLA+ model of weregild's external audit anchor (WER-28):
  weregild/anchor.blood's Anchor { head, size, mac }, anchor_from_log,
  anchor_compute, anchor_mac, Anchor.verify and Anchor.matches.

  Modelled from:
    weregild/anchor.blood
      anchor_mac(head, size, key) : domain-separated keyed digest over
        "weregild-anchor-v1" || key || head || size LE (abstracted as the
        injective token Mac(key, head, size));
      anchor_compute(log, key) : None when key is empty or log.verify() fails,
        else Some(Anchor { head = log.tree_head().root or zero digest,
        size = log.len(), mac = anchor_mac(head, size, key) });
      anchor_from_log(log, key) : fails Malformed on the None branch;
      Anchor.verify(anchor, log, key) : anchor.matches(fresh) where fresh is
        anchor_compute(log, key); false on the None branch;
      Anchor.matches(a, b) : a.size = b.size /\ a.head = b.head
        /\ a.mac = b.mac.

  Finite abstraction:
    three payloads (p1, p2, p3), two nonempty keys (k1, k2) plus the empty
    key, logs of at most Max = 3 entries, the Merkle root of a log as an
    injective token Root(payloads) (zero digest for the empty log), and the
    keyed digest as the injective token Mac(key, head, size).

  A sealed anchor binds the source log's root, length and key. Probe actions
  then verify the anchor against: the same log and key (fresh), a shorter
  prefix (rollback), an extended log (extension), a same-length rewrite, a
  different key (wrong key), a tampered mac, an empty key, and an invalid log.

  Independent oracle: RefRoot folds the payloads right-to-left and RefMac
  joins the mac parts through a generic join, computing the expected verdict
  without reusing Root/Mac or Verify; VerifyIsReference requires the
  implementation Verify and the oracle ReferenceVerify to agree everywhere.

  Main config checks:
    TypeOk                 : bounded log/probe, valid payloads, key and rel
    FreshVerified          : verify accepts the anchored log under its key
    RollbackRejected       : verify rejects a shorter prefix
    ExtensionRejected      : verify rejects an extended log
    RewriteRejected        : verify rejects a same-length rewrite
    WrongKeyRejected       : verify rejects a different nonempty key
    EmptyKeyRejected       : verify rejects the empty key
    InvalidLogRejected     : verify rejects a log that does not verify
    TamperedMacRejected    : verify rejects a changed mac
    EmptyKeyUnsealable     : anchor_from_log never seals an empty key
    InvalidLogUnsealable   : anchor_from_log never seals an invalid log
    AnchorBinding          : a sealed anchor equals the fresh anchor of its log
    VerifyIsReference      : implementation Verify equals the oracle

  Mutants flip one anchor/verify defect at a time and must fail:
    MutAcceptRollback          : verify accepts a rolled-back log
    MutAcceptExtension         : verify accepts an extended log
    MutAcceptRewrite           : verify checks the anchor's own mac instead of
                                 re-deriving it from the log root
    MutIgnoreMac               : verify skips the keyed-digest comparison
    MutAcceptWrongKey          : the keyed digest ignores the verification key
    MutAcceptEmptyKey          : anchor_from_log seals an empty key
    MutAcceptInvalidLog        : anchor_from_log seals an invalid log
    MutWrongOracle             : the independent oracle is inverted
*)
EXTENDS Naturals, Sequences

CONSTANTS
  MutAcceptRollback,
  MutAcceptExtension,
  MutAcceptRewrite,
  MutIgnoreMac,
  MutAcceptWrongKey,
  MutAcceptEmptyKey,
  MutAcceptInvalidLog,
  MutWrongOracle

Payloads == {"p1", "p2", "p3"}
Keys == {"", "k1", "k2"}
Max == 3
ZeroDigest == "ZERO"

SizeStr(n) ==
  IF n = 0 THEN "0"
  ELSE IF n = 1 THEN "1"
  ELSE IF n = 2 THEN "2"
  ELSE IF n = 3 THEN "3"
  ELSE "4"

RECURSIVE RootFold(_, _, _)
RootFold(ps, i, acc) ==
  IF i > Len(ps) THEN acc
  ELSE RootFold(ps, i + 1, acc \o "|" \o ps[i])

Root(ps) ==
  IF Len(ps) = 0 THEN ZeroDigest
  ELSE "R" \o RootFold(ps, 1, "")

RECURSIVE RootRight(_, _)
RootRight(ps, i) ==
  IF i = Len(ps) THEN "|" \o ps[i]
  ELSE "|" \o ps[i] \o RootRight(ps, i + 1)

RefRoot(ps) ==
  IF Len(ps) = 0 THEN ZeroDigest
  ELSE "R" \o RootRight(ps, 1)

Mac(key, head, size) == "M|" \o key \o "|" \o head \o "|" \o SizeStr(size)

RECURSIVE PartsJoin(_, _, _)
PartsJoin(parts, i, acc) ==
  IF i > Len(parts) THEN acc
  ELSE PartsJoin(parts, i + 1, acc \o (IF i = 1 THEN "" ELSE "|") \o parts[i])

RefMac(key, head, size) ==
  PartsJoin(<< "M", key, head, SizeStr(size) >>, 1, "")

LogOf(es) == [entries |-> es, ok |-> TRUE]
TaintedLogOf(es) == [entries |-> es, ok |-> FALSE]

NoAnchor == [present |-> FALSE, head |-> ZeroDigest, size |-> 0, mac |-> ZeroDigest]

KeyOk(k) == MutAcceptEmptyKey \/ k /= ""
LogOk(l) == MutAcceptInvalidLog \/ l.ok
MacKey(k) == IF MutAcceptWrongKey THEN "k1" ELSE k

AnchorCompute(l, k) ==
  IF ~KeyOk(k) THEN NoAnchor
  ELSE IF ~LogOk(l) THEN NoAnchor
  ELSE LET h == Root(l.entries)
           s == Len(l.entries)
       IN [present |-> TRUE,
           head |-> h,
           size |-> s,
           mac |-> Mac(MacKey(k), h, s)]

Verify(anchor, probe, vkey) ==
  IF ~anchor.present THEN FALSE
  ELSE LET fresh == AnchorCompute(probe, vkey)
       IN IF ~fresh.present THEN FALSE
          ELSE IF MutAcceptRollback /\ Len(probe.entries) < anchor.size THEN TRUE
          ELSE IF MutAcceptExtension /\ Len(probe.entries) > anchor.size THEN TRUE
          ELSE IF MutAcceptRewrite
                 THEN LET selfMac == Mac(MacKey(vkey), anchor.head, anchor.size)
                      IN /\ anchor.size = fresh.size
                         /\ (anchor.mac = selfMac \/ MutIgnoreMac)
               ELSE /\ anchor.head = fresh.head
                    /\ anchor.size = fresh.size
                    /\ (anchor.mac = fresh.mac \/ MutIgnoreMac)

RefValid(l, k) == k /= "" /\ l.ok

RefAnchor(l, k) ==
  [valid |-> RefValid(l, k),
   head |-> RefRoot(l.entries),
   size |-> Len(l.entries),
   mac |-> RefMac(k, RefRoot(l.entries), Len(l.entries))]

ReferenceVerify(anchor, probe, vkey) ==
  LET r == RefAnchor(probe, vkey)
      ok == /\ anchor.present
            /\ r.valid
            /\ anchor.head = r.head
            /\ anchor.size = r.size
            /\ anchor.mac = r.mac
  IN IF MutWrongOracle THEN ~ok ELSE ok

VARIABLES
  log,
  anchor,
  sealed,
  key,
  probe,
  vkey,
  rel

vars == <<log, anchor, sealed, key, probe, vkey, rel>>

TypeOk ==
  /\ Len(log.entries) <= Max
  /\ \A i \in 1..Len(log.entries) : log.entries[i] \in Payloads
  /\ Len(probe.entries) <= Max
  /\ \A i \in 1..Len(probe.entries) : probe.entries[i] \in Payloads
  /\ key \in Keys
  /\ vkey \in Keys
  /\ rel \in {"unsealed", "sealfailed", "fresh", "rollback", "extension",
               "rewrite", "wrongkey", "emptykey", "invalidlog", "tamperedmac"}

Init ==
  /\ log = LogOf(<<>>)
  /\ anchor = NoAnchor
  /\ sealed = FALSE
  /\ key = "k1"
  /\ probe = LogOf(<<>>)
  /\ vkey = "k1"
  /\ rel = "unsealed"

AppendSrc(p) ==
  /\ ~sealed
  /\ log.ok
  /\ p \in Payloads
  /\ Len(log.entries) < Max
  /\ log' = LogOf(Append(log.entries, p))
  /\ UNCHANGED <<anchor, sealed, key, probe, vkey, rel>>

TamperSrc ==
  /\ ~sealed
  /\ log.ok
  /\ log' = TaintedLogOf(log.entries)
  /\ UNCHANGED <<anchor, sealed, key, probe, vkey, rel>>

Seal(k) ==
  /\ ~sealed
  /\ k \in Keys
  /\ LET fresh == AnchorCompute(log, k)
     IN /\ sealed' = TRUE
        /\ key' = k
        /\ anchor' = fresh
        /\ probe' = log
        /\ vkey' = k
        /\ rel' = IF fresh.present THEN "fresh" ELSE "sealfailed"
  /\ UNCHANGED log

Intact ==
  /\ sealed
  /\ anchor.present
  /\ anchor.head = Root(log.entries)
  /\ anchor.size = Len(log.entries)
  /\ anchor.mac = Mac(key, Root(log.entries), Len(log.entries))

ProbeFresh ==
  /\ Intact
  /\ probe' = log
  /\ vkey' = key
  /\ rel' = "fresh"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeRollback ==
  /\ Intact
  /\ Len(log.entries) >= 1
  /\ \E m \in 0..(Len(log.entries) - 1) :
       probe' = LogOf(SubSeq(log.entries, 1, m))
  /\ vkey' = key
  /\ rel' = "rollback"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeExtension ==
  /\ Intact
  /\ Len(log.entries) < Max
  /\ \E q \in Payloads :
       probe' = LogOf(Append(log.entries, q))
  /\ vkey' = key
  /\ rel' = "extension"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeRewrite ==
  /\ Intact
  /\ Len(log.entries) >= 1
  /\ \E i \in 1..Len(log.entries), q \in Payloads :
       /\ q /= log.entries[i]
       /\ probe' = LogOf([log.entries EXCEPT ![i] = q])
  /\ vkey' = key
  /\ rel' = "rewrite"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeWrongKey ==
  /\ Intact
  /\ \E k \in Keys :
       /\ k /= ""
       /\ k /= key
       /\ vkey' = k
  /\ probe' = log
  /\ rel' = "wrongkey"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeEmptyKey ==
  /\ Intact
  /\ probe' = log
  /\ vkey' = ""
  /\ rel' = "emptykey"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeInvalidLog ==
  /\ Intact
  /\ probe' = TaintedLogOf(log.entries)
  /\ vkey' = key
  /\ rel' = "invalidlog"
  /\ UNCHANGED <<log, anchor, sealed, key>>

ProbeTamperedMac ==
  /\ Intact
  /\ anchor' = [anchor EXCEPT !.mac = "TAMPERED"]
  /\ probe' = log
  /\ vkey' = key
  /\ rel' = "tamperedmac"
  /\ UNCHANGED <<log, sealed, key>>

Next ==
  \/ \E p \in Payloads : AppendSrc(p)
  \/ TamperSrc
  \/ \E k \in Keys : Seal(k)
  \/ ProbeFresh
  \/ ProbeRollback
  \/ ProbeExtension
  \/ ProbeRewrite
  \/ ProbeWrongKey
  \/ ProbeEmptyKey
  \/ ProbeInvalidLog
  \/ ProbeTamperedMac

Spec == Init /\ [][Next]_vars

FreshVerified == rel = "fresh" => Verify(anchor, probe, vkey)

RollbackRejected == rel = "rollback" => ~Verify(anchor, probe, vkey)

ExtensionRejected == rel = "extension" => ~Verify(anchor, probe, vkey)

RewriteRejected == rel = "rewrite" => ~Verify(anchor, probe, vkey)

WrongKeyRejected == rel = "wrongkey" => ~Verify(anchor, probe, vkey)

EmptyKeyRejected == rel = "emptykey" => ~Verify(anchor, probe, vkey)

InvalidLogRejected == rel = "invalidlog" => ~Verify(anchor, probe, vkey)

TamperedMacRejected == rel = "tamperedmac" => ~Verify(anchor, probe, vkey)

EmptyKeyUnsealable == sealed /\ anchor.present => key /= ""

InvalidLogUnsealable == sealed /\ anchor.present => log.ok

AnchorBinding ==
  (sealed /\ anchor.present /\ rel /= "tamperedmac") =>
    /\ anchor.head = Root(log.entries)
    /\ anchor.size = Len(log.entries)
    /\ anchor.mac = Mac(key, Root(log.entries), Len(log.entries))

VerifyIsReference ==
  Verify(anchor, probe, vkey) = ReferenceVerify(anchor, probe, vkey)

Inv ==
  /\ TypeOk
  /\ FreshVerified
  /\ RollbackRejected
  /\ ExtensionRejected
  /\ RewriteRejected
  /\ WrongKeyRejected
  /\ EmptyKeyRejected
  /\ InvalidLogRejected
  /\ TamperedMacRejected
  /\ EmptyKeyUnsealable
  /\ InvalidLogUnsealable
  /\ AnchorBinding
  /\ VerifyIsReference
==============================================================================
