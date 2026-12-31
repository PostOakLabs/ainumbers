// Target: art-171-iso42001-aims-clause-conformance. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

datatype Gap = Gap(field: string, status: string)
datatype Out = Out(overall_maturity: int, maturity_band: string, clause_score: int, control_score: int, clauses_fully_present: int, controls_fully_present: int, gaps: seq<Gap>, total_clauses: int, total_controls: int)
const Clauses: seq<string> := ["clause_4_context", "clause_5_leadership", "clause_6_planning", "clause_7_support", "clause_8_operation", "clause_9_evaluation", "clause_10_improvement"]
const Controls: seq<string> := ["annex_a_ai_policy", "annex_a_roles", "annex_a_impact_assessment", "annex_a_data_governance", "annex_a_system_lifecycle", "annex_a_third_party"]
function Aims(pp: J): J { Get(pp, "aims") }
function Val(pp: J, f: string): J { Get(Aims(pp), f) }
// weights in halves: present 2, partial 1, absent 0
function Halves(v: J): int { if v == JB(true) then 2 else if v == JS("partial") then 1 else 0 }
function Status(v: J): string { if v == JB(true) then "present" else if v == JS("partial") then "partial" else "absent" }
function Sum(pp: J, fs: seq<string>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else Halves(Val(pp, fs[0])) + Sum(pp, fs[1..])
}
function Full(pp: J, fs: seq<string>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else (if Val(pp, fs[0]) == JB(true) then 1 else 0) + Full(pp, fs[1..])
}
function GapsOf(pp: J, fs: seq<string>): seq<Gap>
  decreases |fs|
{
  if |fs| == 0 then [] else (if Val(pp, fs[0]) == JB(true) then [] else [Gap(fs[0], Status(Val(pp, fs[0])))]) + GapsOf(pp, fs[1..])
}
lemma Bounds(pp: J, fs: seq<string>)
  ensures 0 <= Sum(pp, fs) <= 2 * |fs|
  ensures 0 <= Full(pp, fs) <= |fs|
  ensures |GapsOf(pp, fs)| + Full(pp, fs) == |fs|
  decreases |fs|
{
  if |fs| > 0 { Bounds(pp, fs[1..]); }
}
// Math.round((halves / 2 / n) * 100) equals this for n = 7 and n = 6 over every possible sum
function Pct(h: int, n: int): int requires n > 0 { (100 * h + n) / (2 * n) }
function ClauseScore(pp: J): int { Pct(Sum(pp, Clauses), 7) }
function ControlScore(pp: J): int { Pct(Sum(pp, Controls), 6) }
function Overall(pp: J): int { (ClauseScore(pp) + ControlScore(pp) + 1) / 2 }
function Band(n: int): string { if n < 25 then "Initial" else if n < 50 then "Developing" else if n < 75 then "Defined" else if n < 90 then "Managed" else "Optimizing" }
function Both<T>(a: seq<T>, b: seq<T>): seq<T> { a + b }

lemma WitnessFull()
  ensures Pct(14, 7) == 100 && Pct(12, 6) == 100 && Pct(0, 7) == 0
{ }
lemma WitnessBands()
  ensures Band(24) == "Initial" && Band(25) == "Developing" && Band(50) == "Defined" && Band(75) == "Managed" && Band(90) == "Optimizing"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.clause_score == ClauseScore(pp)
  ensures o.control_score == ControlScore(pp)
  ensures o.overall_maturity == Overall(pp)
  ensures o.maturity_band == Band(Overall(pp))
  ensures o.clauses_fully_present == Full(pp, Clauses)
  ensures o.controls_fully_present == Full(pp, Controls)
  ensures o.gaps == GapsOf(pp, Clauses) + GapsOf(pp, Controls)
  ensures o.total_clauses == |Clauses|
  ensures o.total_controls == |Controls|
  ensures 0 <= o.clause_score <= 100 && 0 <= o.control_score <= 100 && 0 <= o.overall_maturity <= 100
  ensures |o.gaps| + o.clauses_fully_present + o.controls_fully_present == 13
{
  Bounds(pp, Clauses);
  Bounds(pp, Controls);
  var cs := Sum(pp, Clauses);
  var ks := Sum(pp, Controls);
  var c := (100 * cs + 7) / 14;
  var k := (100 * ks + 6) / 12;
  var overall := (c + k + 1) / 2;
  var band := if overall < 25 then "Initial" else if overall < 50 then "Developing" else if overall < 75 then "Defined" else if overall < 90 then "Managed" else "Optimizing";
  o := Out(overall, band, c, k, Full(pp, Clauses), Full(pp, Controls), Both(GapsOf(pp, Clauses), GapsOf(pp, Controls)), 7, 6);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.clause_score == ClauseScore(pp);
  assert o.control_score == ControlScore(pp);
  assert o.overall_maturity == Overall(pp);
  assert o.maturity_band == Band(Overall(pp));
  assert o.clauses_fully_present == Full(pp, Clauses);
  assert o.controls_fully_present == Full(pp, Controls);
  assert o.gaps == GapsOf(pp, Clauses) + GapsOf(pp, Controls);
  assert o.total_clauses == |Clauses|;
  assert o.total_controls == |Controls|;
  assert 0 <= o.clause_score <= 100 && 0 <= o.control_score <= 100 && 0 <= o.overall_maturity <= 100;
  assert |o.gaps| + o.clauses_fully_present + o.controls_fully_present == 13;
}
