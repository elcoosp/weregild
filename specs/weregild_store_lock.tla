----------------------- MODULE weregild_store_lock -----------------------
(*
  Protocol-level TLA+ model of weregild's store single-writer lock (WER-39).

  Modelled from weregild.store/store.blood (acquire_lock, release_lock,
  lock_is_held):
    - the lock file <path>.lock sits beside the document and is created with
      an exclusive create (O_CREAT | O_EXCL on POSIX), so an existing lock
      cannot be created again and the losing caller fails std.Malformed
      without touching the lock state;
    - the lock file records one holder token; release_lock removes it and is
      idempotent when the lock is already absent;
    - lock_is_held reports whether the lock file exists.

  Finite abstraction:
    two holder identities {h1, h2}, the lock existence bit, the holder set,
    the lock_is_held observation, a last-status token and a holder-count
    oracle over Holders -> 0..2 maintained independently of the implementation
    holder set (the oracle counts successful acquires per holder and clears
    on release; the holder set is derived from the counts, not copied from
    the implementation state).

  Main config checks:
    TypeOk            : state domains are finite
    AtMostOneHolder   : Cardinality(holders) <= 1
    LockConsistent    : lockExists <=> holders /= {}
    ReportAccurate    : report = lockExists (lock_is_held is accurate)
    FailedNoMutation  : a refused acquire leaves lockExists, holders, report
                        and the oracle unchanged
    ReleaseIdempotent : a release leaves no lock, no holder and a false
                        report, and releasing an absent lock changes no state
    OracleMatches     : holders equals the independent holder-set oracle

  Mutants flip one flag at a time and must fail:
    TwoHolders          : acquire records two holders on one lock
    AllowSecondAcquire  : a second acquire succeeds instead of failing
    ReleaseWhileHeld    : release removes the lock but keeps the holder
    ReleaseNotIdempotent: releasing an absent lock recreates the lock
    ReportFalse         : lock_is_held reports false while the lock exists
    OracleNonIdentity   : the oracle ignores successful acquires (non-identity)
*)
EXTENDS Naturals, FiniteSets

CONSTANTS
  TwoHolders,
  AllowSecondAcquire,
  ReleaseWhileHeld,
  ReleaseNotIdempotent,
  ReportFalse,
  OracleNonIdentity

Holders == {"h1", "h2"}
Statuses == {"init", "acquired", "failed", "released"}
EmptyCount == [h \in Holders |-> 0]

VARIABLES
  lockExists,
  holders,
  report,
  lastStatus,
  oracleCount,
  preLockExists,
  preHolders,
  preReport,
  preOracleCount

vars == <<lockExists, holders, report, lastStatus, oracleCount,
          preLockExists, preHolders, preReport, preOracleCount>>

OracleHolderSet == {h \in Holders : oracleCount[h] > 0}

TypeOk ==
  /\ lockExists \in BOOLEAN
  /\ holders \in SUBSET Holders
  /\ report \in BOOLEAN
  /\ lastStatus \in Statuses
  /\ oracleCount \in [Holders -> 0..2]
  /\ preLockExists \in BOOLEAN
  /\ preHolders \in SUBSET Holders
  /\ preReport \in BOOLEAN
  /\ preOracleCount \in [Holders -> 0..2]

Init ==
  /\ lockExists = FALSE
  /\ holders = {}
  /\ report = FALSE
  /\ lastStatus = "init"
  /\ oracleCount = EmptyCount
  /\ preLockExists = FALSE
  /\ preHolders = {}
  /\ preReport = FALSE
  /\ preOracleCount = EmptyCount

Acquire(h) ==
  LET ok == ~lockExists \/ AllowSecondAcquire
  IN /\ preLockExists' = lockExists
     /\ preHolders' = holders
     /\ preReport' = report
     /\ preOracleCount' = oracleCount
     /\ IF ok
        THEN /\ lockExists' = TRUE
             /\ holders' = IF TwoHolders THEN Holders ELSE holders \cup {h}
             /\ report' = IF ReportFalse THEN FALSE ELSE TRUE
             /\ lastStatus' = "acquired"
             /\ oracleCount' = IF OracleNonIdentity
                               THEN EmptyCount
                               ELSE [oracleCount EXCEPT ![h] = oracleCount[h] + 1]
        ELSE /\ lockExists' = lockExists
             /\ holders' = holders
             /\ report' = report
             /\ lastStatus' = "failed"
             /\ oracleCount' = oracleCount

Release ==
  /\ preLockExists' = lockExists
  /\ preHolders' = holders
  /\ preReport' = report
  /\ preOracleCount' = oracleCount
  /\ IF ReleaseWhileHeld /\ lockExists
     THEN /\ lockExists' = FALSE
          /\ holders' = holders
          /\ report' = FALSE
          /\ lastStatus' = "released"
          /\ oracleCount' = oracleCount
     ELSE IF ReleaseNotIdempotent /\ ~lockExists
     THEN /\ lockExists' = TRUE
          /\ holders' = {}
          /\ report' = TRUE
          /\ lastStatus' = "released"
          /\ oracleCount' = oracleCount
     ELSE /\ lockExists' = FALSE
          /\ holders' = {}
          /\ report' = FALSE
          /\ lastStatus' = "released"
          /\ oracleCount' = EmptyCount

Next == (\E h \in Holders : Acquire(h)) \/ Release

Spec == Init /\ [][Next]_vars

AtMostOneHolder == Cardinality(holders) <= 1

LockConsistent == lockExists <=> (holders /= {})

ReportAccurate == report = lockExists

FailedNoMutation ==
  lastStatus = "failed" =>
    /\ lockExists = preLockExists
    /\ holders = preHolders
    /\ report = preReport
    /\ oracleCount = preOracleCount

ReleaseIdempotent ==
  /\ lastStatus = "released" =>
       (/\ ~lockExists
        /\ holders = {}
        /\ ~report
        /\ oracleCount = EmptyCount)
  /\ (lastStatus = "released" /\ ~preLockExists) =>
       (/\ lockExists = preLockExists
        /\ holders = preHolders
        /\ report = preReport
        /\ oracleCount = preOracleCount)

OracleMatches == holders = OracleHolderSet

Inv ==
  /\ TypeOk
  /\ AtMostOneHolder
  /\ LockConsistent
  /\ ReportAccurate
  /\ FailedNoMutation
  /\ ReleaseIdempotent
  /\ OracleMatches
=============================================================================
