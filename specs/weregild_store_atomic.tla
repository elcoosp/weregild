----------------------- MODULE weregild_store_atomic -----------------------
(*
  Protocol-level TLA+ model of weregild's atomic store replacement (WER-26).

  Modelled from weregild.store's save path through std.sys.Fs.write_atomic:
    - a save writes the new image into a sibling temporary file, syncs it,
      then atomically renames the temporary file over the target;
    - a crash may happen at any point before or after the rename: before the
      write starts, after a partial temp write, after the temp write completes,
      after the sync, or after the rename;
    - recovery discards any stale temp file and exposes whatever the target
      holds; the target must always be the old image or the new image, never a
      partial (torn) image;
    - a successful save leaves the target holding the new image and no temp
      file behind.

  Finite durable storage abstraction:
    rawHeader in {"ok", "missing"} and rawBody in {"old", "new", "partial"}
    encode the target bytes; temp in {"absent", "partial", "complete",
    "synced"} encodes the sibling temporary file; phase tracks progress
    through write/sync/rename/crash/recovery; oracle is the independent
    recovery observer's classification of the durable target, computed by
    OracleClassify from the raw target slots rather than copied from the
    implementation's own body marker. The implementation's "not torn" test is
    compared against that independent classification.

  Independent recovery oracle:
    OracleClassify reads the raw header/body pair and returns "old", "new" or
    "torn" through its own validity table. OracleNonIdentity ignores the
    durable target and always reports "old", proving the OracleAgrees
    invariant is not an identity copy of the implementation predicate.

  Main config checks:
    TypeOk              : all domains stay finite
    NeverTorn           : the target never holds the partial (torn) image
    NeverMissingHeader  : the target header is never missing
    SuccessfulSave      : after a successful save the target is new and the
                          temp file is absent
    CrashRecoverySafe   : after recovery the target is old or new and the
                          oracle agrees with an independent classification
    OracleAgrees        : a recovered target's oracle view equals the
                          implementation's content marker
    TempAbsentOnSuccess : no temp file survives a successful save

  Mutants flip one flag at a time and must fail:
    RenameEarly        : rename fires while the temp is only partially written
    InPlaceOverwrite   : save truncates and overwrites the target in place
    TempLeftAfterSuccess: rename leaves the temp file behind after success
    LostOld            : a crash before rename removes the old target
    TornWriteVisible   : the partial temp write becomes visible at the target
    OracleNonIdentity  : the oracle always reports the old image
*)
EXTENDS Naturals

CONSTANTS
  RenameEarly,
  InPlaceOverwrite,
  TempLeftAfterSuccess,
  LostOld,
  TornWriteVisible,
  OracleNonIdentity

Headers == {"ok", "missing"}
Bodies == {"old", "new", "partial"}
Temps == {"absent", "partial", "complete", "synced"}
Phases == {"idle", "writing", "written", "synced", "saved", "crashed", "recovered"}
OracleViews == {"unset", "old", "new", "torn"}

VARIABLES
  rawHeader,
  rawBody,
  temp,
  phase,
  oracle

vars == <<rawHeader, rawBody, temp, phase, oracle>>

OracleClassify ==
  IF OracleNonIdentity
  THEN "old"
  ELSE IF rawHeader = "ok" /\ rawBody = "old" THEN "old"
  ELSE IF rawHeader = "ok" /\ rawBody = "new" THEN "new"
  ELSE "torn"

Init ==
  /\ rawHeader = "ok"
  /\ rawBody = "old"
  /\ temp = "absent"
  /\ phase = "idle"
  /\ oracle = "unset"

WriteTempPartial ==
  /\ phase = "idle"
  /\ temp = "absent"
  /\ rawHeader' = rawHeader
  /\ rawBody' = IF TornWriteVisible THEN "partial" ELSE rawBody
  /\ temp' = "partial"
  /\ phase' = "writing"
  /\ oracle' = oracle

WriteTempComplete ==
  /\ phase = "writing"
  /\ temp = "partial"
  /\ rawHeader' = rawHeader
  /\ rawBody' = rawBody
  /\ temp' = "complete"
  /\ phase' = "written"
  /\ oracle' = oracle

SyncTemp ==
  /\ phase = "written"
  /\ temp = "complete"
  /\ rawHeader' = rawHeader
  /\ rawBody' = rawBody
  /\ temp' = "synced"
  /\ phase' = "synced"
  /\ oracle' = oracle

Rename ==
  /\ \/ /\ phase = "synced"
        /\ temp = "synced"
     \/ /\ RenameEarly
        /\ phase = "writing"
        /\ temp = "partial"
  /\ rawHeader' = "ok"
  /\ rawBody' = IF phase = "writing" THEN "partial" ELSE "new"
  /\ temp' = IF TempLeftAfterSuccess THEN temp ELSE "absent"
  /\ phase' = "saved"
  /\ oracle' = oracle

InPlaceWrite ==
  /\ InPlaceOverwrite
  /\ phase = "idle"
  /\ temp = "absent"
  /\ rawHeader' = rawHeader
  /\ rawBody' = "partial"
  /\ temp' = "absent"
  /\ phase' = "writing"
  /\ oracle' = oracle

InPlaceComplete ==
  /\ InPlaceOverwrite
  /\ phase = "writing"
  /\ rawBody = "partial"
  /\ rawHeader' = rawHeader
  /\ rawBody' = "new"
  /\ temp' = "absent"
  /\ phase' = "saved"
  /\ oracle' = oracle

Crash ==
  /\ phase \in {"idle", "writing", "written", "synced", "saved"}
  /\ rawHeader' = IF LostOld /\ phase /= "saved" THEN "missing" ELSE rawHeader
  /\ rawBody' = IF LostOld /\ phase /= "saved" THEN "partial" ELSE rawBody
  /\ temp' = temp
  /\ phase' = "crashed"
  /\ oracle' = oracle

Recover ==
  /\ phase = "crashed"
  /\ rawHeader' = rawHeader
  /\ rawBody' = rawBody
  /\ temp' = "absent"
  /\ phase' = "recovered"
  /\ oracle' = OracleClassify

Next ==
  \/ WriteTempPartial
  \/ WriteTempComplete
  \/ SyncTemp
  \/ Rename
  \/ InPlaceWrite
  \/ InPlaceComplete
  \/ Crash
  \/ Recover

Spec == Init /\ [][Next]_vars

TypeOk ==
  /\ rawHeader \in Headers
  /\ rawBody \in Bodies
  /\ temp \in Temps
  /\ phase \in Phases
  /\ oracle \in OracleViews

NeverTorn == rawBody /= "partial"

NeverMissingHeader == rawHeader = "ok"

SuccessfulSave ==
  phase = "saved" =>
    /\ rawBody = "new"
    /\ rawHeader = "ok"

TempAbsentOnSuccess ==
  phase = "saved" => temp = "absent"

OracleAgrees ==
  phase = "recovered" =>
    /\ rawBody \in {"old", "new"}
    /\ oracle = rawBody

CrashRecoverySafe ==
  phase = "recovered" =>
    /\ oracle \in {"old", "new"}
    /\ rawBody \in {"old", "new"}
    /\ oracle = rawBody

Inv ==
  /\ TypeOk
  /\ NeverTorn
  /\ NeverMissingHeader
  /\ SuccessfulSave
  /\ TempAbsentOnSuccess
  /\ OracleAgrees
  /\ CrashRecoverySafe
=============================================================================
