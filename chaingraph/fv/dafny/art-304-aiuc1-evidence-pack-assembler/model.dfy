// Model of compute(pp) for the AIUC-1 evidence pack assembler: catalog version
// check, digest resolution per control, claim strength, assessment results,
// cadence table and anchor pass-through. The model receives the policy
// parameters as a tagged JSON value. Flagged out of domain: non-JSON values
// (non-finite numbers).

datatype Json =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(r: real, lit: seq<char>)
  | JStr(s: seq<char>)
  | JArr(items: seq<Json>)
  | JObj(fields: seq<Field>)
  | JOther

datatype Field = Field(key: seq<char>, value: Json)

function Lookup(fields: seq<Field>, key: seq<char>): Json
  decreases |fields|
{
  if |fields| == 0 then JUndef
  else if fields[0].key == key then fields[0].value
  else Lookup(fields[1..], key)
}

function Get(v: Json, key: seq<char>): Json { if v.JObj? then Lookup(v.fields, key) else JUndef }
function Items(v: Json): seq<Json> { if v.JArr? then v.items else [] }
predicate Truthy(v: Json)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| > 0
  case _ => true
}

// Strict equality of parsed JSON values; separate objects and arrays never match.
predicate StrictEq(x: Json, y: Json)
{
  match x
  case JNull => y.JNull?
  case JBool(b) => y.JBool? && y.b == b
  case JNum(r, _) => y.JNum? && y.r == r
  case JStr(s) => y.JStr? && y.s == s
  case _ => false
}

// First element of a pool whose id or digest equals the reference.
function Find(pool: seq<Json>, ref: Json): Json
  decreases |pool|
{
  if |pool| == 0 then JUndef
  else if Truthy(pool[0]) && (StrictEq(Get(pool[0], "id"), ref) || StrictEq(Get(pool[0], "digest"), ref)) then pool[0]
  else Find(pool[1..], ref)
}

function DigestIn(pool: seq<Json>, ref: Json): seq<char>
{
  var d := Get(Find(pool, ref), "digest");
  if d.JStr? then d.s else ""
}

// Empty text means unresolved (a resolved digest is never empty).
function Resolve(artifacts: Json, ref: Json): seq<char>
{
  var a := DigestIn(Items(Get(artifacts, "receipts")), ref);
  if a != "" then a else
    var b := DigestIn(Items(Get(artifacts, "escalation_closures")), ref);
    if b != "" then b else DigestIn(Items(Get(artifacts, "mandates")), ref)
}

function Digests(artifacts: Json, refs: seq<Json>): seq<seq<char>>
  decreases |refs|
{
  if |refs| == 0 then []
  else
    var d := Resolve(artifacts, refs[0]);
    (if d != "" then [d] else []) + Digests(artifacts, refs[1..])
}

function IdOf(m: Json): Json { var id := Get(m, "control_id"); if id.JStr? then id else JNull }

datatype Status = Missing | AttestationOnly | ReceiptBacked
datatype Strength = StrInsufficient | StrAttestationOnly | StrReceiptBacked
datatype Ctrl = Ctrl(nRefs: int, nResolved: int)

datatype Out = Out(
  version_mismatch: bool,
  insufficient_evidence: bool,
  cadence_present: bool,
  cadence_all_within: bool,
  oscal_present: bool,
  aiuc1_version: Json,
  controls: seq<Entry>,
  strength_name: seq<char>,
  citation: seq<char>,
  oscal_type: seq<char>,
  states: seq<seq<char>>,
  period_days: Json,
  rows: seq<Row>,
  anchor: Json,
  outOfDomain: bool
)

function StatusOf(c: Ctrl): Status
{
  if c.nRefs == 0 then Missing
  else if c.nResolved == c.nRefs then ReceiptBacked else AttestationOnly
}
function RbCount(s: seq<Ctrl>): int
  decreases |s|
{
  if |s| == 0 then 0 else (if StatusOf(s[0]) == ReceiptBacked then 1 else 0) + RbCount(s[1..])
}
function AoCount(s: seq<Ctrl>): int
  decreases |s|
{
  if |s| == 0 then 0 else (if StatusOf(s[0]) == AttestationOnly then 1 else 0) + AoCount(s[1..])
}
function PackStrength(s: seq<Ctrl>): Strength
{
  var rb := RbCount(s);
  var ao := AoCount(s);
  if rb + ao == 0 then StrInsufficient else if ao > 0 then StrAttestationOnly else StrReceiptBacked
}
lemma BoundNonneg(s: seq<Ctrl>)
  ensures 0 <= RbCount(s) + AoCount(s)
  decreases |s|
{
  if |s| != 0 { BoundNonneg(s[1..]); }
}

function CtrlOf(artifacts: Json, m: Json): Ctrl
{
  var refs := Items(Get(m, "artifact_refs"));
  Ctrl(|refs|, |Digests(artifacts, refs)|)
}

function Ctrls(artifacts: Json, mapping: seq<Json>): seq<Ctrl>
{
  seq(|mapping|, i requires 0 <= i < |mapping| => CtrlOf(artifacts, mapping[i]))
}

datatype Row = Row(control_id: Json, max_gap_days: Json, within_cadence: bool)

function RowOf(r: Json, period: real): Row
{
  var g := Get(r, "max_gap_days");
  Row(IdOf(r), if g.JNum? then g else JNull, g.JNum? && g.r <= period)
}

function Rows(rows: seq<Json>, period: real): seq<Row>
{
  seq(|rows|, i requires 0 <= i < |rows| => RowOf(rows[i], period))
}

predicate AllWithin(rows: seq<Row>)
  decreases |rows|
{
  |rows| == 0 || (rows[0].within_cadence && AllWithin(rows[1..]))
}

datatype Entry = Entry(control_id: Json, status: seq<char>, artifact_digests: seq<seq<char>>)

function StatusName(st: Status): seq<char>
{
  match st
  case Missing => "missing"
  case AttestationOnly => "attestation-only"
  case ReceiptBacked => "receipt-backed"
}

function EntryOf(artifacts: Json, m: Json): Entry
{
  Entry(IdOf(m), StatusName(StatusOf(CtrlOf(artifacts, m))), Digests(artifacts, Items(Get(m, "artifact_refs"))))
}

function Entries(artifacts: Json, mapping: seq<Json>): seq<Entry>
{
  seq(|mapping|, i requires 0 <= i < |mapping| => EntryOf(artifacts, mapping[i]))
}

function StateName(status: seq<char>): seq<char>
{
  if status == "receipt-backed" then "satisfied" else if status == "attestation-only" then "not-satisfied" else "not-applicable"
}

function StrengthName(p: Strength): seq<char>
{
  match p
  case StrInsufficient => "insufficient"
  case StrAttestationOnly => "attestation-only"
  case StrReceiptBacked => "receipt-backed"
}

function Citation(): seq<char> { "arXiv:2604.13767 AI-evidence property-extension mapping (Apache-2.0 reference implementation); documented mapping only, not a runtime dependency." }
function OscalType(): seq<char> { "oscal-assessment-results" }

function Catalog(): seq<char> { "2026-Q1" }

// The policy parameters as the decisions read them.
function VersionOk(pp: Json): bool { Get(pp, "aiuc1_version") == JStr(Catalog()) }
function VersionEcho(pp: Json): Json { var v := Get(pp, "aiuc1_version"); if v.JStr? then v else JNull }
function ArtifactsOf(pp: Json): Json { Get(pp, "artifacts") }
function Mapping(pp: Json): seq<Json> { Items(Get(pp, "control_mapping")) }
function Controls(pp: Json): seq<Ctrl> { Ctrls(ArtifactsOf(pp), Mapping(pp)) }
function GapTable(pp: Json): Json { Get(Get(pp, "cadence_attestation_input"), "max_gap_days_by_control") }
function CadenceSupplied(pp: Json): bool { GapTable(pp).JArr? }
function Period(pp: Json): Json
{
  var p := Get(pp, "cadence_period_days");
  if p.JNum? then p else JNum(90.0, "90")
}
function CadenceRows(pp: Json): seq<Row> { Rows(Items(GapTable(pp)), Period(pp).r) }
function AnchorOf(pp: Json): Json
{
  var a := Get(pp, "anchor_document_integrity");
  if Truthy(a) then a else JNull
}

predicate HasOther(v: Json)
  decreases v
{
  match v
  case JOther => true
  case JArr(items) => exists i | 0 <= i < |items| :: HasOther(items[i])
  case JObj(fields) => exists i | 0 <= i < |fields| :: HasOther(fields[i].value)
  case _ => false
}

method TwinCompute(pp: Json) returns (o: Out)
  ensures o.version_mismatch == !VersionOk(pp)
  ensures o.insufficient_evidence == (VersionOk(pp) && |Controls(pp)| == 0)
  ensures o.oscal_present == (VersionOk(pp) && |Controls(pp)| > 0)
  ensures o.cadence_present == (VersionOk(pp) && CadenceSupplied(pp))
  ensures o.cadence_all_within == (VersionOk(pp) && CadenceSupplied(pp) && AllWithin(CadenceRows(pp)))
  ensures o.controls == (if VersionOk(pp) then Entries(ArtifactsOf(pp), Mapping(pp)) else [])
  ensures o.strength_name == (if !VersionOk(pp) || RbCount(Controls(pp)) + AoCount(Controls(pp)) == 0 then "insufficient" else if AoCount(Controls(pp)) > 0 then "attestation-only" else "receipt-backed")
  ensures o.period_days == (if Get(pp, "cadence_period_days").JNum? then Get(pp, "cadence_period_days") else JNum(90.0, "90"))
  ensures |o.rows| == |Items(GapTable(pp))|
  ensures forall i {:trigger o.rows[i]} :: 0 <= i < |o.rows| && i < |Items(GapTable(pp))| ==> o.rows[i].control_id == IdOf(Items(GapTable(pp))[i])
  ensures forall i {:trigger o.rows[i]} :: 0 <= i < |o.rows| && i < |Items(GapTable(pp))| ==> o.rows[i].max_gap_days == (if Get(Items(GapTable(pp))[i], "max_gap_days").JNum? then Get(Items(GapTable(pp))[i], "max_gap_days") else JNull)
  ensures forall i {:trigger o.rows[i]} :: 0 <= i < |o.rows| && i < |Items(GapTable(pp))| ==> (o.rows[i].within_cadence <==> Get(Items(GapTable(pp))[i], "max_gap_days").JNum? && Get(Items(GapTable(pp))[i], "max_gap_days").r <= Period(pp).r)
{
  var versionOk := VersionOk(pp);
  var controls := Controls(pp);
  var cadencePresent := CadenceSupplied(pp);
  var strength := if versionOk then PackStrength(controls) else StrInsufficient;
  var entries := if versionOk then Entries(ArtifactsOf(pp), Mapping(pp)) else [];
  o := Out(!versionOk,
           versionOk && |controls| == 0,
           versionOk && cadencePresent,
           versionOk && cadencePresent && AllWithin(CadenceRows(pp)),
           versionOk && |controls| > 0,
           VersionEcho(pp), entries, StrengthName(strength), Citation(), OscalType(),
           seq(|entries|, i requires 0 <= i < |entries| => StateName(entries[i].status)),
           Period(pp), CadenceRows(pp), if versionOk then AnchorOf(pp) else JNull, HasOther(pp));
}

method TwinComputeFull(pp: Json) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Json)
{
  var o := TwinCompute(pp);
  assert o.version_mismatch == !VersionOk(pp);
  assert o.insufficient_evidence == (VersionOk(pp) && |Controls(pp)| == 0);
  assert o.oscal_present == (VersionOk(pp) && |Controls(pp)| > 0);
  assert o.cadence_present == (VersionOk(pp) && CadenceSupplied(pp));
  assert o.cadence_all_within == (VersionOk(pp) && CadenceSupplied(pp) && AllWithin(CadenceRows(pp)));
  assert o.controls == (if VersionOk(pp) then Entries(ArtifactsOf(pp), Mapping(pp)) else []);
  assert o.strength_name == (if !VersionOk(pp) || RbCount(Controls(pp)) + AoCount(Controls(pp)) == 0 then "insufficient" else if AoCount(Controls(pp)) > 0 then "attestation-only" else "receipt-backed");
  assert o.period_days == (if Get(pp, "cadence_period_days").JNum? then Get(pp, "cadence_period_days") else JNum(90.0, "90"));
  assert |o.rows| == |Items(GapTable(pp))|;
  assert forall i {:trigger o.rows[i]} :: 0 <= i < |o.rows| && i < |Items(GapTable(pp))| ==> o.rows[i].control_id == IdOf(Items(GapTable(pp))[i]);
  assert forall i {:trigger o.rows[i]} :: 0 <= i < |o.rows| && i < |Items(GapTable(pp))| ==> o.rows[i].max_gap_days == (if Get(Items(GapTable(pp))[i], "max_gap_days").JNum? then Get(Items(GapTable(pp))[i], "max_gap_days") else JNull);
  assert forall i {:trigger o.rows[i]} :: 0 <= i < |o.rows| && i < |Items(GapTable(pp))| ==> (o.rows[i].within_cadence <==> Get(Items(GapTable(pp))[i], "max_gap_days").JNum? && Get(Items(GapTable(pp))[i], "max_gap_days").r <= Period(pp).r);
}

// A receipt-backed control beside a partly resolved one.
lemma MixedStrength()
  ensures PackStrength([Ctrl(1, 1), Ctrl(2, 1)]) == StrAttestationOnly
{
  var s := [Ctrl(1, 1), Ctrl(2, 1)];
  assert s[1..] == [Ctrl(2, 1)] && s[1..][1..] == [];
}
