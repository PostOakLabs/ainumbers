// Model of the uncleared margin rules readiness diagnostic: the group notional amount decides
// whether the group is in scope, each declared counterparty is normalised and graded, and the
// overall grade and the remediation list are taken over the counterparties above the margin
// threshold. Numbers are exact rationals. Text, list or object values in numeric fields, and
// counterparty identifiers that are truthy but neither text nor true, are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf | JS(s: seq<char>) | JA | JO

datatype Cp = Cp(id: J, im: J, doc: J, custodian: J)

datatype Row = Row(counterparty_id: seq<char>, estimated_im_eur: real, documentation_status: seq<char>,
  custodian_ready: bool, over_im_threshold: bool, readiness_grade: seq<char>)

datatype Act = Act(counterparty_id: seq<char>, action: seq<char>)

datatype Out = Out(aana_group_eur: real, aana_threshold: int, im_threshold: int, in_scope_aana: bool,
  counterparty_count: int, counterparties: seq<Row>, over_count: int, overall_grade: seq<char>,
  remediation: seq<Act>)

const Note: seq<char> := "Eligibility/readiness diagnostic for the BCBS-IOSCO uncleared margin rules (UMR). Estimated IM per counterparty is a caller declaration, never a SIMM computation -- SIMM is a licensed ISDA methodology, not reproduced here. Not legal or margin advice."
const Disambiguation: seq<char> := "This receipt attests our computation over the AANA and per-counterparty inputs the caller declared -- it does not audit or verify those inputs, and is not a determination that any entity is in or out of UMR scope."
const ActBoth: seq<char> := "Execute the ISDA/CSA UMR documentation and stand up segregated custodian connectivity before regulatory IM applies."
const ActDocs: seq<char> := "Execute the ISDA/CSA UMR documentation for this counterparty."
const ActCustodian: seq<char> := "Stand up segregated custodian connectivity for this counterparty."
const ConstantsVersion: seq<char> := "2026-07-19.umr-bcbs-iosco-v1"
const Vintage: seq<char> := "2026-07-19"

// Number(v) with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JU => d
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JNaN => d
  case JInf => d
  case JS(_) => d
  case JA => d
  case JO => d
}

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c as int == 11 || c as int == 12 || c as int == 160 ||
  c as int == 5760 || (8192 <= c as int <= 8202) || c as int == 8232 || c as int == 8233 || c as int == 8239 ||
  c as int == 8287 || c as int == 12288 || c as int == 65279
}
function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s
}
function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function IdOf(v: J): seq<char>
{
  if !Truthy(v) then "" else if v.JS? then TrimRight(TrimLeft(v.s)) else "true"
}

function StatusOf(v: J): seq<char>
{
  if v == JS("executed") then "executed" else if v == JS("in_progress") then "in_progress" else "not_started"
}

function DocScore(s: seq<char>): int
{
  if s == "executed" then 2 else if s == "in_progress" then 1 else 0
}

function Points(r: Row): int
{
  DocScore(r.documentation_status) + (if r.custodian_ready then 2 else 0)
}

function Grade(s: real): seq<char>
{
  if s >= 1.75 then "A" else if s >= 1.25 then "B" else if s >= 0.75 then "C" else if s >= 0.25 then "D" else "F"
}

function RowOf(inScope: bool, c: Cp): Row
{
  var status := StatusOf(c.doc);
  var cust := Truthy(c.custodian);
  var over := inScope && SafeNum(c.im, 0.0) > 50000000.0;
  Row(IdOf(c.id), Round2(SafeNum(c.im, 0.0)), status, cust, over,
      if over then Grade((DocScore(status) + (if cust then 2 else 0)) as real / 2.0) else "N/A")
}

function CountOver(rs: seq<Row>): int
  decreases |rs|
{
  if |rs| == 0 then 0 else (if rs[0].over_im_threshold then 1 else 0) + CountOver(rs[1..])
}

function SumOver(rs: seq<Row>): int
  decreases |rs|
{
  if |rs| == 0 then 0 else (if rs[0].over_im_threshold then Points(rs[0]) else 0) + SumOver(rs[1..])
}

function Checklist(rs: seq<Row>): seq<Act>
  decreases |rs|
{
  if |rs| == 0 then []
  else
    var r := rs[0];
    (if r.over_im_threshold && (r.documentation_status != "executed" || !r.custodian_ready) then
       [Act(r.counterparty_id,
            if r.documentation_status != "executed" && !r.custodian_ready then ActBoth
            else if r.documentation_status != "executed" then ActDocs else ActCustodian)]
     else []) + Checklist(rs[1..])
}

predicate InDomain(aana: J, cps: seq<Cp>)
{
  !Coerced(aana) &&
  forall i :: 0 <= i < |cps| ==> !Coerced(cps[i].im) && (!Truthy(cps[i].id) || cps[i].id.JS? || cps[i].id == JB(true))
}

lemma CountOverRange(rs: seq<Row>)
  ensures 0 <= CountOver(rs) <= |rs|
  decreases |rs|
{
}

lemma ChecklistShort(rs: seq<Row>)
  ensures |Checklist(rs)| <= |rs|
  decreases |rs|
{
}

method TwinCompute(aana: J, cps: seq<Cp>) returns (o: Out)
  ensures o.in_scope_aana == (SafeNum(aana, 0.0) > 8000000000.0)
  ensures o.aana_group_eur == Round2(SafeNum(aana, 0.0))
  ensures |o.counterparties| == |cps|
  ensures o.counterparty_count == |o.counterparties|
  ensures forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].counterparty_id == IdOf(cps[i].id)
  ensures forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].estimated_im_eur == Round2(SafeNum(cps[i].im, 0.0))
  ensures forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].documentation_status == (if cps[i].doc == JS("executed") then "executed" else if cps[i].doc == JS("in_progress") then "in_progress" else "not_started")
  ensures forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].custodian_ready == Truthy(cps[i].custodian)
  ensures forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].over_im_threshold == (o.in_scope_aana && SafeNum(cps[i].im, 0.0) > 50000000.0)
  ensures forall i :: 0 <= i < |o.counterparties| ==> o.counterparties[i].readiness_grade == (if o.counterparties[i].over_im_threshold then Grade(Points(o.counterparties[i]) as real / 2.0) else "N/A")
  ensures o.over_count == CountOver(o.counterparties)
  ensures o.overall_grade == (if !o.in_scope_aana || o.over_count <= 0 then "N/A" else Grade(SumOver(o.counterparties) as real / (o.over_count * 2) as real))
  ensures o.remediation == Checklist(o.counterparties)
  ensures o.aana_threshold == 8000000000 && o.im_threshold == 50000000
{
  var inScope := SafeNum(aana, 0.0) > 8000000000.0;
  var rows := seq(|cps|, i requires 0 <= i < |cps| => RowOf(inScope, cps[i]));
  CountOverRange(rows);
  var n := CountOver(rows);
  var grade := "N/A";
  if inScope && n > 0 { grade := Grade(SumOver(rows) as real / (n * 2) as real); }
  o := Out(Round2(SafeNum(aana, 0.0)), 8000000000, 50000000, inScope, |rows|, rows, n, grade, Checklist(rows));
}

method TwinComputeFull(aana: J, cps: seq<Cp>) returns (o: Out)
{
  o := TwinCompute(aana, cps);
}

method AssertSpec(aana: J, cps: seq<Cp>)
{
  var o := TwinCompute(aana, cps);
  assert o.in_scope_aana == (SafeNum(aana, 0.0) > 8000000000.0);
  assert o.aana_group_eur == Round2(SafeNum(aana, 0.0));
  assert |o.counterparties| == |cps|;
  assert o.counterparty_count == |o.counterparties|;
  assert forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].counterparty_id == IdOf(cps[i].id);
  assert forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].estimated_im_eur == Round2(SafeNum(cps[i].im, 0.0));
  assert forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].documentation_status == (if cps[i].doc == JS("executed") then "executed" else if cps[i].doc == JS("in_progress") then "in_progress" else "not_started");
  assert forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].custodian_ready == Truthy(cps[i].custodian);
  assert forall i :: 0 <= i < |cps| && i < |o.counterparties| ==> o.counterparties[i].over_im_threshold == (o.in_scope_aana && SafeNum(cps[i].im, 0.0) > 50000000.0);
  assert forall i :: 0 <= i < |o.counterparties| ==> o.counterparties[i].readiness_grade == (if o.counterparties[i].over_im_threshold then Grade(Points(o.counterparties[i]) as real / 2.0) else "N/A");
  assert o.over_count == CountOver(o.counterparties);
  assert o.overall_grade == (if !o.in_scope_aana || o.over_count <= 0 then "N/A" else Grade(SumOver(o.counterparties) as real / (o.over_count * 2) as real));
  assert o.remediation == Checklist(o.counterparties);
  assert o.aana_threshold == 8000000000 && o.im_threshold == 50000000;
}
