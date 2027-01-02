--------------------------- MODULE weregild_audit_chain ---------------------------
(*
  Protocol-level TLA+ model of weregild's audit trail hash chain (WER-05):
  an append-only audit log where each entry hash commits seq + previous hash +
  payload hash, and verify() rejects any altered, renumbered, reordered or
  dropped entry.

  Modelled from:
    weregild/audit.blood (AuditLog.append: seq = entries.len(), prev = last
      entry hash or the zero genesis digest, payload_hash = payload_digest(p),
      hash = link_hash(prev, payload_hash, seq); verify_chain: lengths match,
      e.seq = index, e.prev = previous entry hash (genesis first),
      e.payload_hash = payload_digest(payload), e.hash = link_hash(e.prev,
      e.payload_hash, e.seq))

  Finite abstraction:
    three payloads (p1, p2, p3), payload digests as abstract tokens, link
    hashes as injective records [tag, prev, ph, seq] (same model as the SMT
    tamper proof), logs of at most Max = 3 entries.

  Clean logs are canonical: verify(entries, payloads) is true and an
  independent Reference over payloads alone rebuilds the same entries.
  Tamper operations (alter payload, renumber + rehash, relink with a wrong
  previous hash + rehash, reorder, drop a non-tail entry) move the log to
  mode "tampered", where both verify and Reference must be false.

  Independent oracle (ORACLE-BEGIN/ORACLE-END block):
    the block owns its own genesis seed (OGenesis), its own unary payload
    digest (ODigest), its own seq table (OSeqStr), its own canonical link
    serializer (OLink) and its own canonical rebuild (ORebuildWalk, ORebuild,
    OAccepts). It calls no implementation helper, reads no implementation
    state and uses no mutant flag, and contains neither \div nor %.

  Main config checks against the independent oracle:
    TypeOk              : bounded log, payloads valid, mode valid
    CleanVerified       : mode = "clean" => verify and Reference both true
    TamperedRejected    : mode = "tampered" => verify and Reference both false
    VerifyIsReference   : verify(entries, payloads) = Reference(entries, payloads)
    OracleAgreement     : the oracle's own rebuild verdict equals both verify
                          and Reference (oracle-load-bearing-clause)

  Mutants flip one verifier/serialization flag at a time and must fail:
    MutIgnorePrev              : verify skips the previous-hash link check
    MutIgnoreSeq               : verify skips the seq = index check
    MutAllowReorder            : verify skips the seq and previous-hash checks
    MutAllowDrop               : verify skips the seq and previous-hash checks
    MutAcceptAlteredPayload    : verify skips the payload-hash check
    MutNoncanonical            : hashes use a noncanonical serialization
    MutAmbiguousLink           : canonical link drops the field separators
                                 (implementation agrees with itself; only the
                                 oracle catches it)
    MutSeqOffByOne             : canonical link encodes seq + 1 instead of seq
                                 (implementation agrees with itself; only the
                                 oracle catches it)
*)
EXTENDS Naturals, Sequences

CONSTANTS
  MutIgnorePrev,
  MutIgnoreSeq,
  MutAllowReorder,
  MutAllowDrop,
  MutAcceptAlteredPayload,
  MutNoncanonical,
  MutAmbiguousLink,
  MutSeqOffByOne

Payloads == {"p1", "p2", "p3"}
Max == 3
Genesis == "GENESIS"

PayloadDigest(p) == p

SeqStr(n) ==
  IF n = 0 THEN "0"
  ELSE IF n = 1 THEN "1"
  ELSE IF n = 2 THEN "2"
  ELSE IF n = 3 THEN "3"
  ELSE "4"

CanonLink(prev, ph, seq) == "H|" \o prev \o "|" \o ph \o "|" \o SeqStr(seq)
NonCanonLink(prev, ph, seq) == "NC|" \o SeqStr(seq) \o "|" \o prev \o "|" \o ph

ImplCanonLink(prev, ph, seq) ==
  IF MutAmbiguousLink THEN "H" \o prev \o ph \o SeqStr(seq)
  ELSE IF MutSeqOffByOne THEN "H|" \o prev \o "|" \o ph \o "|" \o SeqStr(seq + 1)
  ELSE CanonLink(prev, ph, seq)

LinkHash(prev, ph, seq) ==
  IF MutNoncanonical THEN NonCanonLink(prev, ph, seq)
  ELSE ImplCanonLink(prev, ph, seq)

RECURSIVE VerifyWalk(_, _, _, _)
VerifyWalk(es, ps, i, prev) ==
  IF i = Len(es) THEN TRUE
  ELSE LET e == es[i + 1]
           ph == PayloadDigest(ps[i + 1])
           ok ==
             /\ (MutIgnoreSeq \/ MutAllowReorder \/ MutAllowDrop \/ e.seq = i)
             /\ (MutIgnorePrev \/ MutAllowReorder \/ MutAllowDrop \/ e.prev = prev)
             /\ (MutAcceptAlteredPayload \/ e.ph = ph)
             /\ e.hash = LinkHash(e.prev, e.ph, e.seq)
       IN ok /\ VerifyWalk(es, ps, i + 1, e.hash)

Verify(es, ps) ==
  (Len(es) = Len(ps)) /\ VerifyWalk(es, ps, 0, Genesis)

RECURSIVE ReferenceWalk(_, _, _, _)
ReferenceWalk(es, ps, i, prev) ==
  IF i = Len(es) THEN TRUE
  ELSE LET e == es[i + 1]
           ph == PayloadDigest(ps[i + 1])
       IN /\ e.seq = i
          /\ e.prev = prev
          /\ e.ph = ph
          /\ e.hash = ImplCanonLink(e.prev, e.ph, e.seq)
          /\ ReferenceWalk(es, ps, i + 1, e.hash)

Reference(es, ps) ==
  (Len(es) = Len(ps)) /\ ReferenceWalk(es, ps, 0, Genesis)

(* ORACLE-BEGIN *)
(* Independent audit-chain oracle: its own genesis seed, payload digest, seq
   table, canonical link serializer and canonical rebuild. By construction this
   block calls no implementation helper, reads no implementation state, uses no
   mutant flag and contains neither \div nor %. *)

OGenesis == "GENESIS"

ODigest(p) == p

OSeqStr(n) ==
  IF n = 0 THEN "0"
  ELSE IF n = 1 THEN "1"
  ELSE IF n = 2 THEN "2"
  ELSE IF n = 3 THEN "3"
  ELSE "4"

OLink(prev, ph, seq) == "H|" \o prev \o "|" \o ph \o "|" \o OSeqStr(seq)

RECURSIVE ORebuildWalk(_, _, _)
ORebuildWalk(ps, i, prev) ==
  IF i = Len(ps) THEN <<>>
  ELSE LET ph == ODigest(ps[i + 1])
           h == OLink(prev, ph, i)
           e == [seq |-> i, prev |-> prev, ph |-> ph, hash |-> h]
       IN <<e>> \o ORebuildWalk(ps, i + 1, h)

ORebuild(ps) == ORebuildWalk(ps, 0, OGenesis)

OAccepts(es, ps) == es = ORebuild(ps)
(* ORACLE-END *)

RECURSIVE SeqUp(_, _, _, _)
SeqUp(es, i, out, prev) ==
  IF i > Len(es) THEN out
  ELSE LET e == es[i]
           s == e.seq + 1
           h == LinkHash(prev, e.ph, s)
           e2 == [seq |-> s, prev |-> prev, ph |-> e.ph, hash |-> h]
       IN SeqUp(es, i + 1, Append(out, e2), h)

RECURSIVE RelinkAt(_, _, _, _, _)
RelinkAt(es, wrongAt, i, out, prev) ==
  IF i > Len(es) THEN out
  ELSE LET e == es[i]
           np == IF i = 1 THEN Genesis
                 ELSE IF i = wrongAt THEN Genesis
                 ELSE prev
           h == LinkHash(np, e.ph, e.seq)
           e2 == [seq |-> e.seq, prev |-> np, ph |-> e.ph, hash |-> h]
       IN RelinkAt(es, wrongAt, i + 1, Append(out, e2), h)

Swap(s, a, b) ==
  LET t1 == [s EXCEPT ![a] = s[b]]
  IN [t1 EXCEPT ![b] = s[a]]

VARIABLES
  entries,
  payloads,
  mode

vars == <<entries, payloads, mode>>

TypeOk ==
  /\ Len(entries) <= Max
  /\ Len(entries) = Len(payloads)
  /\ \A i \in 1..Len(payloads) : payloads[i] \in Payloads
  /\ mode \in {"clean", "tampered"}

Init ==
  /\ entries = <<>>
  /\ payloads = <<>>
  /\ mode = "clean"

AppendPayload(p) ==
  /\ mode = "clean"
  /\ p \in Payloads
  /\ Len(entries) < Max
  /\ LET seq == Len(entries)
          prev == IF seq = 0 THEN Genesis ELSE entries[seq].hash
          ph == PayloadDigest(p)
          h == LinkHash(prev, ph, seq)
     IN /\ entries' = Append(entries, [seq |-> seq, prev |-> prev, ph |-> ph, hash |-> h])
        /\ payloads' = Append(payloads, p)
        /\ mode' = "clean"

TamperPayload ==
  \E i \in 1..Len(entries), p \in Payloads :
    /\ mode = "clean"
    /\ p /= payloads[i]
    /\ mode' = "tampered"
    /\ entries' = entries
    /\ payloads' = [payloads EXCEPT ![i] = p]

TamperSeq ==
  /\ mode = "clean"
  /\ Len(entries) >= 1
  /\ mode' = "tampered"
  /\ payloads' = payloads
  /\ entries' = SeqUp(entries, 1, <<>>, Genesis)

TamperRelink ==
  /\ mode = "clean"
  /\ Len(entries) >= 2
  /\ mode' = "tampered"
  /\ payloads' = payloads
  /\ entries' = RelinkAt(entries, 2, 1, <<>>, Genesis)

TamperReorder ==
  \E a, b \in 1..Len(entries) :
    /\ mode = "clean"
    /\ a < b
    /\ payloads[a] /= payloads[b]
    /\ mode' = "tampered"
    /\ entries' = Swap(entries, a, b)
    /\ payloads' = Swap(payloads, a, b)

TamperDrop ==
  \E i \in 1..Len(entries) :
    /\ mode = "clean"
    /\ i < Len(entries)
    /\ mode' = "tampered"
    /\ entries' = SubSeq(entries, 1, i - 1) \o SubSeq(entries, i + 1, Len(entries))
    /\ payloads' = SubSeq(payloads, 1, i - 1) \o SubSeq(payloads, i + 1, Len(payloads))

Next ==
  \/ \E p \in Payloads : AppendPayload(p)
  \/ TamperPayload
  \/ TamperSeq
  \/ TamperRelink
  \/ TamperReorder
  \/ TamperDrop

Spec == Init /\ [][Next]_vars

CleanVerified ==
  mode = "clean" => Verify(entries, payloads) /\ Reference(entries, payloads)

TamperedRejected ==
  mode = "tampered" => ~Verify(entries, payloads) /\ ~Reference(entries, payloads)

VerifyIsReference ==
  Verify(entries, payloads) = Reference(entries, payloads)

OracleAgreement ==
  /\ OAccepts(entries, payloads) = Verify(entries, payloads)
  /\ OAccepts(entries, payloads) = Reference(entries, payloads)

Inv ==
  /\ TypeOk
  /\ CleanVerified
  /\ TamperedRejected
  /\ VerifyIsReference
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
==============================================================================
