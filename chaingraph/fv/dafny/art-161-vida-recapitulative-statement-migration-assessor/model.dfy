// Target: art-161-vida-recapitulative-statement-migration-assessor. Model of compute(pp).output_payload.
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

function Push<T>(a: seq<T>, x: T): seq<T> { a + [x] }
predicate InRange(i: int, n: int) { 0 <= i <= n }

predicate Ws(c: char)
{
  c == '\t' || c == '\n' || c == '\U{000B}' || c == '\U{000C}' || c == '\r' || c == ' ' || c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}
function TrimStart(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[0]) then TrimStart(s[1..]) else s
}
function TrimEnd(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}
function Trim(s: string): string { TrimEnd(TrimStart(s)) }

// unmodelled: transaction_value given as a string, array or object (the manifest type is number)
datatype Out = Out(refused: bool, unmodelled: bool, harmonize_deadline: string, pre2024_domestic: bool, esl_fields_assessed: int, drr_gap_fields: seq<string>, gap_count: int, migration_ready: bool, transaction_value: J)
const F1: string := "seller_vat_id"
const F2: string := "buyer_vat_id"
const F3: string := "reporting_period"
const F4: string := "supply_type"
function Regime(pp: J): J { Def(Get(pp, "regime"), JO([])) }
predicate Throws(pp: J) { Nullish(pp) || Regime(pp).JN? }
predicate Pre(pp: J) { !Throws(pp) && Get(Regime(pp), "pre2024_domestic") == JB(true) }
predicate Provided(pp: J, f: string) { var v := Get(Regime(pp), f); v.JS? && |Trim(v.s)| > 0 }
function Gaps(a: bool, b: bool, c: bool, d: bool): seq<string> { (if a then [] else [F1]) + (if b then [] else [F2]) + (if c then [] else [F3]) + (if d then [] else [F4]) }
function GapSpec(pp: J): seq<string> { Gaps(Provided(pp, F1), Provided(pp, F2), Provided(pp, F3), Provided(pp, F4)) }
function Value(v: J): J
{
  match v
  case JNum(s) => v
  case JB(b) => JNum(if b then "1" else "0")
  case _ => JNum("0")
}
predicate Unmodelled(pp: J) { !Throws(pp) && var v := Get(Regime(pp), "transaction_value"); v.JS? || v.JA? || v.JO? }
function Deadline(pp: J): string { if Pre(pp) then "2035-01-01" else "2030-07-01" }
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate DomainRule(pp: J, o: Out) { o.unmodelled <==> Unmodelled(pp) }
predicate PreRule(pp: J, o: Out) { o.pre2024_domestic <==> Pre(pp) }
predicate ReadyRule(pp: J, o: Out) { o.migration_ready <==> (Provided(pp, F1) && Provided(pp, F2) && Provided(pp, F3) && Provided(pp, F4)) }
predicate ValueRule(pp: J, o: Out) { o.transaction_value == Value(Get(Regime(pp), "transaction_value")) }
predicate Listed(pp: J, o: Out, f: string) { f in o.drr_gap_fields <==> !Provided(pp, f) }
predicate ReadyIffNoGaps(o: Out) { o.migration_ready <==> o.gap_count == 0 }

lemma DistinctFields()
  ensures F1 != F2 && F1 != F3 && F1 != F4 && F2 != F3 && F2 != F4 && F3 != F4
{ }
lemma WitnessBlank()
  ensures |Trim("  ")| == 0
{
  assert Ws(' ');
  assert "  "[1..] == " ";
  assert " "[1..] == "";
  assert TrimStart("") == "";
  assert TrimStart(" ") == "";
  assert TrimStart("  ") == "";
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.unmodelled <==> Unmodelled(pp)
  ensures o.pre2024_domestic <==> Pre(pp)
  ensures o.migration_ready <==> (Provided(pp, F1) && Provided(pp, F2) && Provided(pp, F3) && Provided(pp, F4))
  ensures o.transaction_value == Value(Get(Regime(pp), "transaction_value"))
  ensures o.harmonize_deadline == Deadline(pp)
  ensures o.esl_fields_assessed == 4
  ensures o.drr_gap_fields == GapSpec(pp)
  ensures o.gap_count == |o.drr_gap_fields|
  ensures F1 in o.drr_gap_fields <==> !Provided(pp, F1)
  ensures F2 in o.drr_gap_fields <==> !Provided(pp, F2)
  ensures F3 in o.drr_gap_fields <==> !Provided(pp, F3)
  ensures F4 in o.drr_gap_fields <==> !Provided(pp, F4)
  ensures o.migration_ready <==> o.gap_count == 0
{
  var t := Throws(pp);
  var a := Provided(pp, F1);
  var b := Provided(pp, F2);
  var c := Provided(pp, F3);
  var d := Provided(pp, F4);
  var gaps := Gaps(a, b, c, d);
  var ready := ((a && b) && c) && d;
  DistinctFields();
  o := Out(t, Unmodelled(pp), Deadline(pp), Pre(pp), 4, gaps, |gaps|, ready, Value(Get(Regime(pp), "transaction_value")));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert DomainRule(pp, o);
  assert PreRule(pp, o);
  assert ReadyRule(pp, o);
  assert ValueRule(pp, o);
  assert o.harmonize_deadline == Deadline(pp);
  assert o.esl_fields_assessed == 4;
  assert o.drr_gap_fields == GapSpec(pp);
  assert o.gap_count == |o.drr_gap_fields|;
  assert Listed(pp, o, F1);
  assert Listed(pp, o, F2);
  assert Listed(pp, o, F3);
  assert Listed(pp, o, F4);
  assert ReadyIffNoGaps(o);
}
