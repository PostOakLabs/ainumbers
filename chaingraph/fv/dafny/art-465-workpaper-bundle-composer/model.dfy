// Target: art-465-workpaper-bundle-composer. Model of compute(pp).output_payload.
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

// String(v): arrays join their elements (null becomes empty), objects give [object Object],
// and an object with its own toString key (not callable after JSON.parse) throws.
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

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

datatype Art = Art(tool_id: string, execution_hash: string)
datatype Bad = Bad(tool_id: J, execution_hash: J, reason: string)
datatype Ex = Ex(item_id: string, reason_code: string, disposition: string, role: string)
datatype Role = Role(role: string, statement: string, declared: bool)
datatype Out = Out(refused: bool, procedure_id: J, population_hash: J, artifact_count: int, artifacts: seq<Art>, malformed: seq<Bad>, exception_count: int, disposed_count: int, undisposed: seq<string>, exceptions: seq<Ex>, preparer: Role, reviewer: Role, partner: Role, gate_status: string)
// String(v == null ? '' : v).trim()
function Clean(v: J): string { if Nullish(v) || BadString(v) then "" else Trim(Str(v)) }
predicate Poison(v: J) { !Nullish(v) && BadString(v) }
// the expression x && x.key
function Field(x: J, k: string): J { if Truthy(x) then Get(x, k) else x }
function List(pp: J, k: string): seq<J> { var v := Get(pp, k); if v.JA? then v.xs else [] }
function Id(a: J): string { Clean(Field(a, "tool_id")) }
function Hash(a: J): string { Clean(Field(a, "execution_hash")) }
function OrNone(s: string): J { if s == "" then JN else JS(s) }
function Good(xs: seq<J>): seq<Art>
  decreases |xs|
{
  if |xs| == 0 then [] else (if Id(xs[0]) != "" && Hash(xs[0]) != "" then [Art(Id(xs[0]), Hash(xs[0]))] else []) + Good(xs[1..])
}
function Malformed(xs: seq<J>): seq<Bad>
  decreases |xs|
{
  if |xs| == 0 then [] else (if Id(xs[0]) != "" && Hash(xs[0]) != "" then [] else [Bad(OrNone(Id(xs[0])), OrNone(Hash(xs[0])), if Id(xs[0]) == "" then "MISSING_TOOL_ID" else "MISSING_EXECUTION_HASH")]) + Malformed(xs[1..])
}
function Item(e: J): string { Clean(Field(e, "item_id")) }
function Exceptions(xs: seq<J>): seq<Ex>
  decreases |xs|
{
  if |xs| == 0 then [] else (if Item(xs[0]) == "" then [] else [Ex(Item(xs[0]), Clean(Field(xs[0], "reason_code")), Clean(Field(xs[0], "disposition")), Clean(Field(xs[0], "disposed_by_role")))]) + Exceptions(xs[1..])
}
function Open(es: seq<Ex>): seq<string>
  decreases |es|
  ensures |Open(es)| <= |es|
{
  if |es| == 0 then [] else (if es[0].disposition == "" then [es[0].item_id] else []) + Open(es[1..])
}
lemma Split(xs: seq<J>)
  ensures |Good(xs)| + |Malformed(xs)| == |xs|
  ensures forall i :: 0 <= i < |Good(xs)| ==> Good(xs)[i].tool_id != "" && Good(xs)[i].execution_hash != ""
  decreases |xs|
{
  if |xs| > 0 { Split(xs[1..]); }
}
function Sign(r: J): Role
{
  var role := Clean(Field(r, "role"));
  var st := Clean(Field(r, "statement"));
  Role(role, st, role != "" && st != "")
}
predicate BadArt(a: J) { Poison(Field(a, "tool_id")) || Poison(Field(a, "execution_hash")) }
predicate BadEx(e: J) { Poison(Field(e, "item_id")) || (Item(e) != "" && (Poison(Field(e, "reason_code")) || Poison(Field(e, "disposition")) || Poison(Field(e, "disposed_by_role")))) }
predicate BadRole(r: J) { Poison(Field(r, "role")) || Poison(Field(r, "statement")) }
predicate Throws(pp: J)
{
  Poison(Get(pp, "procedure_id")) || Poison(Get(pp, "population_hash"))
  || (exists i :: 0 <= i < |List(pp, "kernel_artifacts")| && BadArt(List(pp, "kernel_artifacts")[i]))
  || (exists i :: 0 <= i < |List(pp, "exceptions")| && BadEx(List(pp, "exceptions")[i]))
  || BadRole(Get(pp, "preparer")) || BadRole(Get(pp, "reviewer")) || BadRole(Get(pp, "partner"))
}
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate ProcedureRule(pp: J, o: Out) { o.procedure_id == OrNone(Clean(Get(pp, "procedure_id"))) }
predicate PopulationRule(pp: J, o: Out) { o.population_hash == OrNone(Clean(Get(pp, "population_hash"))) }
predicate ArtifactRule(pp: J, o: Out) { o.artifacts == Good(List(pp, "kernel_artifacts")) }
predicate MalformedRule(pp: J, o: Out) { o.malformed == Malformed(List(pp, "kernel_artifacts")) }
predicate ExceptionRule(pp: J, o: Out) { o.exceptions == Exceptions(List(pp, "exceptions")) }
predicate UndisposedRule(o: Out) { o.undisposed == Open(o.exceptions) }
predicate PreparerRule(pp: J, o: Out) { o.preparer == Sign(Get(pp, "preparer")) }
predicate ReviewerRule(pp: J, o: Out) { o.reviewer == Sign(Get(pp, "reviewer")) }
predicate PartnerRule(pp: J, o: Out) { o.partner == Sign(Get(pp, "partner")) }
predicate ArtifactCountMatches(o: Out) { o.artifact_count == |o.artifacts| }
predicate ExceptionCountMatches(o: Out) { o.exception_count == |o.exceptions| }
predicate DisposedPlusOpen(o: Out) { o.disposed_count + |o.undisposed| == o.exception_count }
predicate NothingLost(pp: J, o: Out) { |o.artifacts| + |o.malformed| == |List(pp, "kernel_artifacts")| }
predicate Complete(o: Out) { forall i :: 0 <= i < |o.artifacts| ==> o.artifacts[i].tool_id != "" && o.artifacts[i].execution_hash != "" }

lemma WitnessClean()
  ensures Clean(JN) == "" && OrNone("") == JN && OrNone("a") == JS("a")
{ }
lemma WitnessSign()
  ensures !Sign(JN).declared && !BadArt(JN)
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.procedure_id == OrNone(Clean(Get(pp, "procedure_id")))
  ensures o.population_hash == OrNone(Clean(Get(pp, "population_hash")))
  ensures o.artifacts == Good(List(pp, "kernel_artifacts"))
  ensures o.malformed == Malformed(List(pp, "kernel_artifacts"))
  ensures o.exceptions == Exceptions(List(pp, "exceptions"))
  ensures o.undisposed == Open(o.exceptions)
  ensures o.preparer == Sign(Get(pp, "preparer"))
  ensures o.reviewer == Sign(Get(pp, "reviewer"))
  ensures o.partner == Sign(Get(pp, "partner"))
  ensures o.gate_status == "review_required"
  ensures o.artifact_count == |o.artifacts|
  ensures o.exception_count == |o.exceptions|
  ensures o.disposed_count + |o.undisposed| == o.exception_count
  ensures |o.artifacts| + |o.malformed| == |List(pp, "kernel_artifacts")|
  ensures forall i :: 0 <= i < |o.artifacts| ==> o.artifacts[i].tool_id != "" && o.artifacts[i].execution_hash != ""
{
  var xs := List(pp, "kernel_artifacts");
  Split(xs);
  var good := Good(xs);
  var ex := Exceptions(List(pp, "exceptions"));
  var open := Open(ex);
  o := Out(Throws(pp), OrNone(Clean(Get(pp, "procedure_id"))), OrNone(Clean(Get(pp, "population_hash"))), |good|, good, Malformed(xs), |ex|, |ex| - |open|, open, ex, Sign(Get(pp, "preparer")), Sign(Get(pp, "reviewer")), Sign(Get(pp, "partner")), "review_required");
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert ProcedureRule(pp, o);
  assert PopulationRule(pp, o);
  assert ArtifactRule(pp, o);
  assert MalformedRule(pp, o);
  assert ExceptionRule(pp, o);
  assert UndisposedRule(o);
  assert PreparerRule(pp, o);
  assert ReviewerRule(pp, o);
  assert PartnerRule(pp, o);
  assert o.gate_status == "review_required";
  assert ArtifactCountMatches(o);
  assert ExceptionCountMatches(o);
  assert DisposedPlusOpen(o);
  assert NothingLost(pp, o);
  assert Complete(o);
}
