// Target: art-104-tfr-travel-rule-batch-validator. Model of compute(pp).output_payload.
// `real` is exact rationals, counters are int, text and ids are seq<char>.
// The driver tags typeof, truthiness and nullishness. The destructuring defaults,
// `transfer || {}`, field truthiness, the strict counterparty tests, the fixed-order
// missing_fields list, the amount threshold test, the flag-entry shape, the rounding,
// the sorted-id djb2 merkle value and the constants are decided in this model.
// compliance_flags, buildArtifact and the hash are outside output_payload and are not compared.

const TFR_NOTE: seq<char> := "TFR recast Reg. (EU) 2023/1113 applied 30 Dec 2024 (technical transitional ended 31 Jul 2025). Unhosted wallet enhanced DD per Art 19(2)."
const REFERENCE_VERSION: seq<char> := "2026-06"
const NOTE: seq<char> := "Operates on synthetic/hashed transfer data only. No real PII. Decision-support draft."
const DEFAULT_THRESHOLD: real := 1000.0
const U32: nat := 4294967296

// ---- decided value and tagged raw value ----

datatype Transfer = Transfer(
  idTruthy: bool, idText: seq<char>,
  origTruthy: bool, acctTruthy: bool,
  benNameTruthy: bool, benAcctTruthy: bool,
  isCasp: bool, isUnhosted: bool,
  amount: real
)

datatype RawTransfer = RawTransfer(
  present: bool,
  idTruthy: bool, idText: seq<char>,
  origTruthy: bool, acctTruthy: bool,
  benNameTruthy: bool, benAcctTruthy: bool,
  cpMissing: bool, cpIsStr: bool, cpText: seq<char>,
  amtMissing: bool, amt: real
)

datatype RawIn = RawIn(
  batch: seq<RawTransfer>, batchMissing: bool,
  thresholdMissing: bool, threshold: real
)

datatype FlagEntry = FlagEntry(
  idTruthy: bool, idNull: bool, idText: seq<char>,
  hasMissing: bool, missing: seq<seq<char>>, dd: bool
)

datatype Out = Out(
  batch_size: int,
  batch_conformance_pct: int,
  transfers_flagged: seq<FlagEntry>,
  unhosted_dd_required_count: int,
  merkle_root: seq<char>,
  tfr_note: seq<char>,
  reference_version: seq<char>,
  note: seq<char>
)

// ---- raw -> decided (all defaults, exactly as the kernel destructures) ----

function DPresent(r: RawTransfer): bool { r.present }
function DIdTruthy(r: RawTransfer): bool { r.present && r.idTruthy }
function DIdText(r: RawTransfer): seq<char> { if DIdTruthy(r) then r.idText else "" }
function DOrig(r: RawTransfer): bool { r.present && r.origTruthy }
function DAcct(r: RawTransfer): bool { r.present && r.acctTruthy }
function DBenName(r: RawTransfer): bool { r.present && r.benNameTruthy }
function DBenAcct(r: RawTransfer): bool { r.present && r.benAcctTruthy }

function DCpIsStr(r: RawTransfer): bool
{
  if !r.present then true
  else if r.cpMissing then true   // destructuring default 'casp' is a string
  else r.cpIsStr
}

function DCpText(r: RawTransfer): seq<char>
{
  if !r.present || r.cpMissing then "casp" else r.cpText
}

function DIsCasp(r: RawTransfer): bool { DCpIsStr(r) && DCpText(r) == "casp" }
function DIsUnhosted(r: RawTransfer): bool { DCpIsStr(r) && DCpText(r) == "unhosted" }
function DAmount(r: RawTransfer): real { if !r.present || r.amtMissing then 0.0 else r.amt }

function Decide(r: RawTransfer): Transfer
{
  Transfer(DIdTruthy(r), DIdText(r), DOrig(r), DAcct(r), DBenName(r),
           DBenAcct(r), DIsCasp(r), DIsUnhosted(r), DAmount(r))
}

function Decides(xs: seq<RawTransfer>): seq<Transfer>
  decreases |xs|
{
  if |xs| == 0 then [] else [Decide(xs[0])] + Decides(xs[1..])
}

function DBatch(r: RawIn): seq<Transfer>
{
  if r.batchMissing then [] else Decides(r.batch)
}

function DThreshold(r: RawIn): real
{
  if r.thresholdMissing then DEFAULT_THRESHOLD else r.threshold
}

// ---- decided-level decisions ----

// Fixed insertion order: originator_name, originator_account, beneficiary_name,
// beneficiary_account. A beneficiary name is appended once at most because the
// casp / unhosted branches are mutually exclusive.
function MissingOf(t: Transfer): seq<seq<char>>
{
  (if !t.origTruthy then ["originator_name"] else []) +
  (if !t.acctTruthy then ["originator_account"] else []) +
  (if t.isCasp then
     (if !t.benNameTruthy then ["beneficiary_name"] else []) +
     (if !t.benAcctTruthy then ["beneficiary_account"] else [])
   else if t.isUnhosted then
     (if !t.benNameTruthy then ["beneficiary_name"] else [])
   else [])
}

function DdOf(t: Transfer, threshold: real): bool
{
  t.isUnhosted && t.amount > threshold
}

function IsFlagged(t: Transfer, threshold: real): bool
{
  |MissingOf(t)| > 0 || DdOf(t, threshold)
}

function FlagOf(t: Transfer, threshold: real): FlagEntry
{
  FlagEntry(t.idTruthy, !t.idTruthy, t.idText, |MissingOf(t)| > 0, MissingOf(t), DdOf(t, threshold))
}

function Flagged(xs: seq<Transfer>, threshold: real): seq<FlagEntry>
  decreases |xs|
{
  if |xs| == 0 then []
  else if IsFlagged(xs[0], threshold) then [FlagOf(xs[0], threshold)] + Flagged(xs[1..], threshold)
  else Flagged(xs[1..], threshold)
}

function MissingCount(xs: seq<Transfer>): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if |MissingOf(xs[0])| > 0 then 1 else 0) + MissingCount(xs[1..])
}

function DdCount(xs: seq<Transfer>, threshold: real): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if DdOf(xs[0], threshold) then 1 else 0) + DdCount(xs[1..], threshold)
}

function FlaggedCount(xs: seq<Transfer>, threshold: real): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if IsFlagged(xs[0], threshold) then 1 else 0) + FlaggedCount(xs[1..], threshold)
}

// ---- exact percentage: Math.round over exact rationals ----

function RoundToInt(v: real): int { (v + 0.5).Floor }

function PctFromInts(n: int, m: int): int
  requires 0 < n
{
  RoundToInt((((n - m) as real) * 100.0) / (n as real))
}

function ConformancePct(xs: seq<Transfer>, threshold: real): int
{
  if |xs| == 0 then 100 else PctFromInts(|xs|, MissingCount(xs))
}

// ---- merkle root simulation: sorted ids, joined, djb2, 8 hex digits ----

function transferIds(xs: seq<Transfer>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else [xs[0].idText] + transferIds(xs[1..])
}

function lexLe(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else lexLe(a[1..], b[1..])
}

function insertId(x: seq<char>, ys: seq<seq<char>>): seq<seq<char>>
  decreases |ys|
{
  if |ys| == 0 then [x]
  else if lexLe(x, ys[0]) then [x] + ys
  else [ys[0]] + insertId(x, ys[1..])
}

function sortIds(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else insertId(xs[0], sortIds(xs[1..]))
}

function joinIds(ids: seq<seq<char>>): seq<char>
  decreases |ids|
{
  if |ids| == 0 then []
  else if |ids| == 1 then ids[0]
  else ids[0] + ['|'] + joinIds(ids[1..])
}

function xorNat(a: nat, b: nat): nat
  decreases a
{
  if a == 0 then b
  else if b == 0 then a
  else (((a % 2) + (b % 2)) % 2) + 2 * xorNat(a / 2, b / 2)
}

function djb2From(h: nat, s: seq<char>): nat
  decreases |s|
{
  if |s| == 0 then h
  else djb2From(xorNat(h * 33, s[0] as int) % U32, s[1..])
}

function hexDigit(n: int): char
  requires 0 <= n < 16
{
  if n < 10 then ('0' as int + n) as char else ('a' as int + (n - 10)) as char
}

function hex8(n: nat): seq<char>
{
  [hexDigit((n / 268435456) % 16),
   hexDigit((n / 16777216) % 16),
   hexDigit((n / 1048576) % 16),
   hexDigit((n / 65536) % 16),
   hexDigit((n / 4096) % 16),
   hexDigit((n / 256) % 16),
   hexDigit((n / 16) % 16),
   hexDigit(n % 16)]
}

function MerkleRoot(xs: seq<Transfer>): seq<char>
{
  "sim-root:" + hex8(djb2From(5381, joinIds(sortIds(transferIds(xs)))))
}

// ---- helper lemmas (induction, no axioms) ----

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma DivMonoPosNum(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert (1.0 / c) * a == a / c;
  assert (1.0 / c) * b == b / c;
  assert a * (1.0 / c) <= b * (1.0 / c);
}

lemma PctBounds(n: int, m: int)
  requires 0 <= m <= n
  requires 0 < n
  ensures 0 <= PctFromInts(n, m)
  ensures PctFromInts(n, m) <= 100
{
  assert (n as real) > 0.0;
  assert ((n - m) as real) >= 0.0;
  assert ((n - m) as real) <= (n as real);
  assert (((n - m) as real) * 100.0) / (n as real) >= 0.0;
  DivMonoPosNum(((n - m) as real) * 100.0, (n as real) * 100.0, n as real);
  assert ((n as real) * 100.0) / (n as real) == 100.0;
  assert (((n - m) as real) * 100.0) / (n as real) <= 100.0;
  FloorMono(0.5, (((n - m) as real) * 100.0) / (n as real) + 0.5);
  assert (0.5).Floor == 0;
  FloorMono((((n - m) as real) * 100.0) / (n as real) + 0.5, 100.5);
  assert (100.5).Floor == 100;
}

lemma PctAllConformant(n: int)
  requires 0 < n
  ensures PctFromInts(n, 0) == 100
{
  assert (n as real) > 0.0;
  assert ((n as real) * 100.0) / (n as real) == 100.0;
  assert (100.5).Floor == 100;
}

lemma CountNonneg(xs: seq<Transfer>, threshold: real)
  ensures 0 <= MissingCount(xs)
  ensures 0 <= DdCount(xs, threshold)
  ensures 0 <= FlaggedCount(xs, threshold)
  decreases |xs|
{
  if |xs| > 0 { CountNonneg(xs[1..], threshold); }
}

lemma CountLeLen(xs: seq<Transfer>, threshold: real)
  ensures MissingCount(xs) <= |xs|
  ensures DdCount(xs, threshold) <= |xs|
  ensures FlaggedCount(xs, threshold) <= |xs|
  decreases |xs|
{
  if |xs| > 0 { CountLeLen(xs[1..], threshold); }
}

lemma DdLeFlagged(xs: seq<Transfer>, threshold: real)
  ensures DdCount(xs, threshold) <= FlaggedCount(xs, threshold)
  decreases |xs|
{
  if |xs| > 0 { DdLeFlagged(xs[1..], threshold); }
}

lemma MissingLeFlagged(xs: seq<Transfer>, threshold: real)
  ensures MissingCount(xs) <= FlaggedCount(xs, threshold)
  decreases |xs|
{
  if |xs| > 0 { MissingLeFlagged(xs[1..], threshold); }
}

lemma FlaggedLength(xs: seq<Transfer>, threshold: real)
  ensures |Flagged(xs, threshold)| == FlaggedCount(xs, threshold)
  decreases |xs|
{
  if |xs| > 0 { FlaggedLength(xs[1..], threshold); }
}

lemma MissingOfBound(t: Transfer)
  ensures 0 <= |MissingOf(t)| <= 4
{
  if t.origTruthy {
    if t.acctTruthy {
      if t.isCasp {
      } else if t.isUnhosted {
      }
    }
  }
}

lemma FlaggedShape(xs: seq<Transfer>, threshold: real)
  ensures forall i | 0 <= i < |Flagged(xs, threshold)| ::
            Flagged(xs, threshold)[i].hasMissing == (|Flagged(xs, threshold)[i].missing| > 0) &&
            Flagged(xs, threshold)[i].idNull == !Flagged(xs, threshold)[i].idTruthy &&
            |Flagged(xs, threshold)[i].missing| <= 4
  decreases |xs|
{
  if |xs| > 0 {
    FlaggedShape(xs[1..], threshold);
    MissingOfBound(xs[0]);
  }
}

lemma FlagOfInFlagged(xs: seq<Transfer>, threshold: real, i: int)
  requires 0 <= i < |xs|
  requires IsFlagged(xs[i], threshold)
  ensures FlagOf(xs[i], threshold) in Flagged(xs, threshold)
  decreases |xs|
{
  if i == 0 {
  } else {
    FlagOfInFlagged(xs[1..], threshold, i - 1);
  }
}

lemma CountsAllComplete(xs: seq<Transfer>, threshold: real)
  requires forall i | 0 <= i < |xs| :: MissingOf(xs[i]) == [] && !DdOf(xs[i], threshold)
  ensures MissingCount(xs) == 0
  ensures DdCount(xs, threshold) == 0
  ensures Flagged(xs, threshold) == []
  decreases |xs|
{
  if |xs| > 0 { CountsAllComplete(xs[1..], threshold); }
}

lemma CountsNoneDd(xs: seq<Transfer>, threshold: real)
  requires forall i | 0 <= i < |xs| :: MissingOf(xs[i]) == [] && !DdOf(xs[i], threshold)
  ensures MissingCount(xs) == 0
  ensures DdCount(xs, threshold) == 0
  ensures FlaggedCount(xs, threshold) == 0
  decreases |xs|
{
  if |xs| > 0 { CountsNoneDd(xs[1..], threshold); }
}

lemma CountsSingleDd(xs: seq<Transfer>, threshold: real, idx: int)
  requires 0 <= idx < |xs|
  requires forall i | 0 <= i < |xs| :: MissingOf(xs[i]) == []
  requires forall i | 0 <= i < |xs| :: i != idx ==> !DdOf(xs[i], threshold)
  requires DdOf(xs[idx], threshold)
  ensures DdCount(xs, threshold) == 1
  ensures FlaggedCount(xs, threshold) == 1
  decreases |xs|
{
  if idx == 0 {
    assert MissingOf(xs[0]) == [];
    assert DdOf(xs[0], threshold);
    assert IsFlagged(xs[0], threshold);
    assert forall i | 0 <= i < |xs[1..]| :: MissingOf(xs[1..][i]) == [] && !DdOf(xs[1..][i], threshold);
    CountsNoneDd(xs[1..], threshold);
  } else {
    assert MissingOf(xs[0]) == [];
    assert !DdOf(xs[0], threshold);
    assert !IsFlagged(xs[0], threshold);
    assert forall i | 0 <= i < |xs[1..]| :: MissingOf(xs[1..][i]) == [];
    assert forall i | 0 <= i < |xs[1..]| && i != idx - 1 :: !DdOf(xs[1..][i], threshold);
    CountsSingleDd(xs[1..], threshold, idx - 1);
  }
}

// ---- SPEC: decision-level assembler ----

method TwinCompute(batch: seq<Transfer>, threshold: real) returns (o: Out)
  // SPEC S1
  ensures o.batch_size == |batch|
  // SPEC S2
  ensures o.transfers_flagged == Flagged(batch, threshold)
  // SPEC S3
  ensures o.unhosted_dd_required_count == DdCount(batch, threshold)
  // SPEC S4
  ensures o.batch_conformance_pct == ConformancePct(batch, threshold)
  // SPEC S5
  ensures o.merkle_root == MerkleRoot(batch)
  // SPEC S6
  ensures o.tfr_note == TFR_NOTE
  // SPEC S7
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC S8
  ensures o.note == NOTE
  // SPEC S9
  ensures |o.transfers_flagged| == FlaggedCount(batch, threshold)
  // SPEC S10
  ensures MissingCount(batch) <= |o.transfers_flagged|
  // SPEC S11
  ensures o.unhosted_dd_required_count <= |o.transfers_flagged|
  // SPEC S12
  ensures 0 <= o.unhosted_dd_required_count
  // SPEC S13
  ensures 0 <= o.batch_conformance_pct <= 100
  // SPEC S14
  ensures |batch| == 0 ==> o.batch_conformance_pct == 100
  // SPEC S15
  ensures MissingCount(batch) == 0 ==> o.batch_conformance_pct == 100
  // SPEC S18
  ensures forall i | 0 <= i < |o.transfers_flagged| ::
            |o.transfers_flagged[i].missing| <= 4
{
  var n: int := |batch|;
  var dd: int := DdCount(batch, threshold);
  var miss: int := MissingCount(batch);
  var pct: int := if n == 0 then 100 else PctFromInts(n, miss);
  var root: seq<char> := MerkleRoot(batch);
  var fs: seq<FlagEntry> := Flagged(batch, threshold);

  CountNonneg(batch, threshold);
  CountLeLen(batch, threshold);
  DdLeFlagged(batch, threshold);
  MissingLeFlagged(batch, threshold);
  FlaggedLength(batch, threshold);
  FlaggedShape(batch, threshold);
  if n > 0 {
    PctBounds(n, miss);
    if miss == 0 { PctAllConformant(n); }
  }

  o := Out(n, pct, fs, dd, root, TFR_NOTE, REFERENCE_VERSION, NOTE);
}

// ---- SPEC: raw-input entry point ----

method TwinComputeFull(r: RawIn) returns (o: Out)
  // SPEC F1
  ensures o.batch_size == |DBatch(r)|
  // SPEC F2
  ensures o.transfers_flagged == Flagged(DBatch(r), DThreshold(r))
  // SPEC F3
  ensures o.unhosted_dd_required_count == DdCount(DBatch(r), DThreshold(r))
  // SPEC F4
  ensures o.batch_conformance_pct == ConformancePct(DBatch(r), DThreshold(r))
  // SPEC F5
  ensures o.merkle_root == MerkleRoot(DBatch(r))
  // SPEC F6
  ensures o.tfr_note == TFR_NOTE
  // SPEC F7
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC F8
  ensures o.note == NOTE
  // SPEC F9
  ensures r.batchMissing ==> o.batch_size == 0 && |o.transfers_flagged| == 0 && o.batch_conformance_pct == 100
  // SPEC F10
  ensures r.thresholdMissing ==> o.unhosted_dd_required_count == DdCount(DBatch(r), DEFAULT_THRESHOLD)
  // SPEC F11
  ensures forall i | 0 <= i < |DBatch(r)| ::
            (|MissingOf(DBatch(r)[i])| > 0 || DdOf(DBatch(r)[i], DThreshold(r))) ==>
            (FlagOf(DBatch(r)[i], DThreshold(r)) in o.transfers_flagged)
{
  var b := DBatch(r);
  var th := DThreshold(r);
  o := TwinCompute(b, th);
  forall i | 0 <= i < |b| && (|MissingOf(b[i])| > 0 || DdOf(b[i], th))
    ensures FlagOf(b[i], th) in o.transfers_flagged
  {
    FlagOfInFlagged(b, th, i);
  }
}

// ---- contract consumers: every ensures has a call-site assertion ----

method AssertSpec(batch: seq<Transfer>, threshold: real)
{
  var o := TwinCompute(batch, threshold);
  assert o.batch_size == |batch|;
  assert o.transfers_flagged == Flagged(batch, threshold);
  assert o.unhosted_dd_required_count == DdCount(batch, threshold);
  assert o.batch_conformance_pct == ConformancePct(batch, threshold);
  assert o.merkle_root == MerkleRoot(batch);
  assert o.tfr_note == TFR_NOTE;
  assert o.reference_version == REFERENCE_VERSION;
  assert o.note == NOTE;
  assert |o.transfers_flagged| == FlaggedCount(batch, threshold);
  assert MissingCount(batch) <= |o.transfers_flagged|;
  assert o.unhosted_dd_required_count <= |o.transfers_flagged|;
  assert 0 <= o.unhosted_dd_required_count;
  assert 0 <= o.batch_conformance_pct <= 100;
  assert |batch| == 0 ==> o.batch_conformance_pct == 100;
  assert MissingCount(batch) == 0 ==> o.batch_conformance_pct == 100;
  assert forall i | 0 <= i < |o.transfers_flagged| :: |o.transfers_flagged[i].missing| <= 4;
}

method AssertFull(r: RawIn)
{
  var o := TwinComputeFull(r);
  assert o.batch_size == |DBatch(r)|;
  assert o.transfers_flagged == Flagged(DBatch(r), DThreshold(r));
  assert o.unhosted_dd_required_count == DdCount(DBatch(r), DThreshold(r));
  assert o.batch_conformance_pct == ConformancePct(DBatch(r), DThreshold(r));
  assert o.merkle_root == MerkleRoot(DBatch(r));
  assert o.tfr_note == TFR_NOTE;
  assert o.reference_version == REFERENCE_VERSION;
  assert o.note == NOTE;
  assert r.batchMissing ==> o.batch_size == 0 && |o.transfers_flagged| == 0 && o.batch_conformance_pct == 100;
  assert r.thresholdMissing ==> o.unhosted_dd_required_count == DdCount(DBatch(r), DEFAULT_THRESHOLD);
}

// ---- concrete witnesses ----

// Published golden vector: pp = {} -> empty batch, threshold default, 100%.
method WitnessDefault()
{
  var r := RawIn([], true, true, 0.0);
  var o := TwinComputeFull(r);
  assert |DBatch(r)| == 0;
  assert DThreshold(r) == 1000.0;
  assert o.batch_size == 0;
  assert o.batch_conformance_pct == 100;
  assert o.transfers_flagged == [];
  assert o.merkle_root == "sim-root:00001505";
}

// A fully populated casps batch: no missing fields, no DD, 100%, ids sorted.
method WitnessAllComplete()
{
  var t := Transfer(true, "T2", true, true, true, true, true, false, 500.0);
  var u := Transfer(true, "T1", true, true, true, true, false, false, 500.0);
  var b := [t, u];
  forall i | 0 <= i < |b|
    ensures MissingOf(b[i]) == [] && !DdOf(b[i], 1000.0)
  {
  }
  CountsAllComplete(b, 1000.0);
  PctAllConformant(2);
  assert MissingCount(b) == 0;
  assert DdCount(b, 1000.0) == 0;
  assert Flagged(b, 1000.0) == [];
  assert ConformancePct(b, 1000.0) == 100;
  var o := TwinCompute(b, 1000.0);
  assert o.batch_size == 2;
  assert o.batch_conformance_pct == 100;
  assert o.transfers_flagged == [];
}

// Strict > threshold: amount exactly at the threshold is NOT unhosted DD.
method WitnessDdBoundary()
{
  var at := Transfer(true, "A", true, true, true, false, false, true, 1000.0);
  var over := Transfer(true, "B", true, true, true, false, false, true, 1000.5);
  var b := [at, over];
  forall i | 0 <= i < |b|
    ensures MissingOf(b[i]) == []
  {
  }
  forall i | 0 <= i < |b| && i != 1
    ensures !DdOf(b[i], 1000.0)
  {
  }
  assert DdOf(b[1], 1000.0);
  CountsSingleDd(b, 1000.0, 1);
  var o := TwinCompute(b, 1000.0);
  assert o.unhosted_dd_required_count == 1;
  assert |o.transfers_flagged| == 1;
  assert !o.transfers_flagged[0].hasMissing;
  assert o.transfers_flagged[0].dd;
}

// Missing fields in fixed order, null id, dd-only flag shape.
method WitnessFlagShape()
{
  var t := Transfer(false, "", false, false, false, false, true, false, 0.0);
  assert MissingOf(t) == ["originator_name", "originator_account", "beneficiary_name", "beneficiary_account"];
  var e := FlagOf(t, 1000.0);
  assert e.idNull;
  assert e.hasMissing;
  assert e.dd == false;
  assert |e.missing| == 4;
  var o := TwinCompute([t], 1000.0);
  assert o.batch_conformance_pct == 0;
  assert |o.transfers_flagged| == 1;
}

// Raw default path: falsy transfer + undefined counterparty/amount.
method WitnessRawDefaults()
{
  var r := RawTransfer(false, false, "", false, false, false, false, false, false, "", true, 0.0);
  var t := Decide(r);
  assert t.isCasp;
  assert !t.isUnhosted;
  assert t.amount == 0.0;
  assert MissingOf(t) == ["originator_name", "originator_account", "beneficiary_name", "beneficiary_account"];
}

// Half-integer exact percentage: 3/8 -> 37.5 -> round-half-up 38.
method WitnessHalfInteger()
{
  assert PctFromInts(8, 5) == 38;
  assert PctFromInts(40, 17) == 58;
}

// A kind is "absent", "number" or "other". Amounts and thresholds that are not
// plain finite numbers, truthy non-string ids, and ids holding a code unit from
// 0xD800 up are not modelled.
predicate Outside(r: RawIn, kinds: seq<seq<char>>)
{
  (exists i :: 0 <= i < |kinds| && kinds[i] == "other") ||
  (exists i, j :: 0 <= i < |r.batch| && 0 <= j < |r.batch[i].idText| && r.batch[i].idText[j] as int >= 0xD800)
}
