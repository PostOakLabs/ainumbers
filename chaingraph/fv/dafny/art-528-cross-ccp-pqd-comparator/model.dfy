// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// fl is binary64 round-to-nearest, taken as given.
datatype Ent = Ent(ccp: Opt, division: Opt, valid: bool)
datatype Look = Look(e: Ent, rej: seq<Rej>)
datatype Rej = Rej(where_: str, reason: str, supplied: O)
datatype Val = Missing(why: str) | Have(v: real, scope: str)
datatype Row = Row(id: str, a: Val, b: Val, delta: O, pct: O)
datatype Eval = Skip(entity: str, why: str) | Scored(entity: str, ratio: real, breach: bool)
datatype Thr = NoThr | Thr(id: str, op: str, pctO: real, pctText: str, a: Eval, b: Eval)
datatype Picked = Picked(ids: seq<str>, rej: seq<Rej>)
datatype ThrPart = ThrPart(t: Thr, rej: seq<Rej>)
datatype Out = Out(a: Ent, b: Ent, cross: bool, rows: seq<Row>, full: nat, partial: nat, none: nat, thr: Thr, rejected: seq<Rej>, rationale: seq<str>)

function Fix(x: real, k: real): real { if k == 0.0 then 0.0 else (if x < 0.0 then -1.0 else 1.0) * (((if x < 0.0 then -x else x) * k + 0.5).Floor as real) / k }
function Figure(x: real, k: real, fl: real -> real): real { fl(Fix(x, k)) }
// Any JSON value echoed back; undefined and null both become null.
function Echo(v: J): O {
  match v
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => Echo(a[i])))
  case JObj(o) => OObj(seq(|o|, i requires 0 <= i < |o| => (o[i].0, Echo(o[i].1))))
}
function Supplied(v: Opt): O { if v.Some? then Echo(v.v) else ONull }
predicate NonEmpty(v: Opt) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
// toUpperCase for ASCII and the non-ASCII letters that upper-case into ASCII and can spell a name here.
function UpChar(c: int): str { if 97 <= c <= 122 then [c - 32] else if c == 305 then [73] else if c == 383 then [83] else if c == 64257 then [70, 73] else [c] }
function Upper(s: str): str { if |s| == 0 then [] else UpChar(s[0]) + Upper(s[1..]) }
function Lower(s: str): str { if |s| == 0 then [] else [if 65 <= s[0] <= 90 then s[0] + 32 else s[0]] + Lower(s[1..]) }
function Name(v: Opt): Opt { if NonEmpty(v) then Some(JStr(Upper(Trim(v.v.s)))) else None }

predicate KnownCcp(c: str) { c == U("FICC") || c == U("ICE") }
predicate KnownDivision(c: str, d: str) {
  (c == U("FICC") && (d == U("GSD") || d == U("MBSD") || d == U("NSCC"))) || (c == U("ICE") && (d == U("ICC") || d == U("ICEU") || d == U("ICUS")))
}
predicate IsObject(v: Opt) { v.Some? && (v.v.JObj? || v.v.JArr?) }
function Lookup(v: Opt, lbl: str): Look
{
  if !IsObject(v) then Look(Ent(None, None, false), [Rej(lbl, U("absent or not an object"), ONull)]) else
  var c := Name(Prop(v, U("ccp"))); var d := Name(Prop(v, U("division")));
  if c.None? || !KnownCcp(c.v.s) then
    Look(Ent(c, d, false), [Rej(lbl + U(".ccp"), U("unknown CCP -- v1 dataset covers FICC and ICE only (CME/LCH named but not built)"), Supplied(Prop(v, U("ccp"))))])
  else if d.None? || !KnownDivision(c.v.s, d.v.s) then
    Look(Ent(c, d, false), [Rej(lbl + U(".division"), U("unknown division for ") + c.v.s, Supplied(Prop(v, U("division"))))])
  else Look(Ent(c, d, true), [])
}
predicate KnownField(f: str) {
  f == U("skin_in_the_game_usd") || f == U("backtest_coverage_pct") || f == U("largest_deficiency_usd")
  || f == U("default_fund_requirement_usd") || f == U("cover2_peak_stress_usd") || f == U("total_im_required_usd")
}
// The transcribed disclosure figures.
function Figures(c: str, d: str, f: str, fl: real -> real): Opt2 {
  if f == U("skin_in_the_game_usd") then (if c == U("ICE") then Just(343000000.0) else Nothing)
  else if c == U("FICC") && f == U("backtest_coverage_pct") then
    (if d == U("GSD") || d == U("MBSD") then Just(fl(99.7)) else if d == U("NSCC") then Just(fl(99.8)) else Nothing)
  else if c == U("FICC") && f == U("largest_deficiency_usd") then
    (if d == U("GSD") then Just(48600000.0) else if d == U("MBSD") then Just(24800000.0) else if d == U("NSCC") then Just(172900000.0) else Nothing)
  else if c == U("ICE") && f == U("default_fund_requirement_usd") then
    (if d == U("ICC") then Just(4798000000.0) else if d == U("ICEU") then Just(3706000000.0) else if d == U("ICUS") then Just(1009000000.0) else Nothing)
  else if c == U("ICE") && f == U("cover2_peak_stress_usd") then
    (if d == U("ICC") then Just(1178000000.0) else if d == U("ICEU") then Just(3670000000.0) else if d == U("ICUS") then Just(800000000.0) else Nothing)
  else if c == U("ICE") && f == U("total_im_required_usd") then
    (if d == U("ICC") then Just(57855000000.0) else if d == U("ICEU") then Just(60751000000.0) else if d == U("ICUS") then Just(18811000000.0) else Nothing)
  else Nothing
}
datatype Opt2 = Nothing | Just(x: real)
function FieldValue(e: Ent, f: str, fl: real -> real): Val {
  if !(e.valid && e.ccp.Some? && e.ccp.v.JStr? && e.division.Some? && e.division.v.JStr?) then Missing(U("entity not resolved")) else
  var c := e.ccp.v.s; var d := e.division.v.s; var x := Figures(c, d, f, fl);
  var level := f == U("skin_in_the_game_usd");
  if x.Just? then Have(x.x, if level then U("ccp_level") else U("division_level"))
  else Missing(c + (if level then [] else U(" ") + d) + U(" does not disclose ") + f + U(" in the fixture"))
}
function Pick(fs: seq<J>, i: nat): Picked
  ensures |Pick(fs, i).ids| + |Pick(fs, i).rej| == |fs|
  decreases |fs|
{
  if |fs| == 0 then Picked([], []) else
  var rest := Pick(fs[1..], i + 1);
  if NonEmpty(Some(fs[0])) && KnownField(Trim(fs[0].s)) then Picked([Trim(fs[0].s)] + rest.ids, rest.rej)
  else Picked(rest.ids, [Rej(U("fields[") + NatStr(i) + U("]"), U("not a known PQD field id"), Echo(fs[0]))] + rest.rej)
}
function FieldsIn(pp: J): seq<J> { var v := Prop(Some(pp), U("fields")); if v.Some? && v.v.JArr? then v.v.a else [] }
function MakeRow(a: Ent, b: Ent, f: str, fl: real -> real): Row {
  var x := FieldValue(a, f, fl); var y := FieldValue(b, f, fl);
  if x.Have? && y.Have? then
    Row(f, x, y, OReal(Figure(fl(y.v - x.v), 1000000.0, fl)), if x.v != 0.0 then OReal(Figure(fl(fl(fl(y.v - x.v) / x.v) * 100.0), 10000.0, fl)) else ONull)
  else Row(f, x, y, ONull, ONull)
}
function Rows(a: Ent, b: Ent, ids: seq<str>, fl: real -> real): seq<Row> {
  seq(|ids|, i requires 0 <= i < |ids| => MakeRow(a, b, ids[i], fl))
}
// kind 0: both sides, 1: one side only, 2: neither.
function Kind(r: Row): int { if r.a.Have? && r.b.Have? then 0 else if r.a.Have? || r.b.Have? then 1 else 2 }
function Count(rs: seq<Row>, k: int): nat { if |rs| == 0 then 0 else (if Kind(rs[0]) == k then 1 else 0) + Count(rs[1..], k) }
lemma Partition(rs: seq<Row>)
  ensures Count(rs, 0) + Count(rs, 1) + Count(rs, 2) == |rs|
{ if |rs| > 0 { Partition(rs[1..]); } }

predicate KnownOp(o: str) { o == U("gt") || o == U("gte") || o == U("lt") || o == U("lte") }
function Breach(op: str, ratio: real, limit: real): bool {
  if op == U("gt") then ratio > limit else if op == U("gte") then ratio >= limit else if op == U("lt") then ratio < limit else ratio <= limit
}
function Evaluate(e: Ent, lbl: str, f: str, op: str, limit: real, fl: real -> real): Eval {
  var n := FieldValue(e, f, fl); var d := FieldValue(e, U("default_fund_requirement_usd"), fl);
  if n.Missing? then Skip(lbl, n.why) else if d.Missing? then Skip(lbl, d.why)
  else if d.v == 0.0 then Skip(lbl, U("default_fund_requirement_usd is zero")) else
  var ratio := Figure(fl(fl(n.v / d.v) * 100.0), 10000.0, fl);
  Scored(lbl, ratio, Breach(op, ratio, limit))
}
predicate HasThreshold(pp: J) { var t := Prop(Some(pp), U("threshold")); t.Some? && !t.v.JNull? }
function ThrValue(pp: J, k: str): Opt { Prop(Prop(Some(pp), U("threshold")), k) }
predicate GoodField(pp: J) { var v := ThrValue(pp, U("field_id")); NonEmpty(v) && KnownField(Trim(v.v.s)) }
predicate GoodOp(pp: J) { var v := ThrValue(pp, U("operator")); NonEmpty(v) && KnownOp(Lower(Trim(v.v.s))) }
predicate GoodPct(pp: J) { var v := ThrValue(pp, U("value_pct_of_default_fund")); v.Some? && v.v.JNum? }
function TypeOf(v: J): str { if v.JStr? then U("string") else if v.JNum? then U("number") else if v.JBool? then U("boolean") else U("object") }
// How many rejections the threshold block adds.
function ThresholdRejects(pp: J): nat {
  if !HasThreshold(pp) then 0
  else if !IsObject(Prop(Some(pp), U("threshold"))) then 1
  else (if GoodField(pp) then 0 else 1) + (if GoodOp(pp) then 0 else 1) + (if GoodPct(pp) then 0 else 1)
}
function Threshold(pp: J, a: Ent, b: Ent, fl: real -> real): ThrPart
{
  var t := Prop(Some(pp), U("threshold"));
  if !HasThreshold(pp) then ThrPart(NoThr, [])
  else if !IsObject(t) then ThrPart(NoThr, [Rej(U("threshold"), U("present but not an object"), OStr(TypeOf(t.v)))])
  else
    var r1 := if GoodField(pp) then [] else [Rej(U("threshold.field_id"), U("not a known PQD field id"), Supplied(ThrValue(pp, U("field_id"))))];
    var r2 := if GoodOp(pp) then [] else [Rej(U("threshold.operator"), U("must be one of gt, gte, lt, lte"), Supplied(ThrValue(pp, U("operator"))))];
    var r3 := if GoodPct(pp) then [] else [Rej(U("threshold.value_pct_of_default_fund"), U("absent or not a finite number"), Supplied(ThrValue(pp, U("value_pct_of_default_fund"))))];
    if GoodField(pp) && GoodOp(pp) && GoodPct(pp) then
      var f := Trim(ThrValue(pp, U("field_id")).v.s); var op := Lower(Trim(ThrValue(pp, U("operator")).v.s));
      var n := ThrValue(pp, U("value_pct_of_default_fund")).v;
      ThrPart(Thr(f, op, n.r, n.t, Evaluate(a, U("entity_a"), f, op, n.r, fl), Evaluate(b, U("entity_b"), f, op, n.r, fl)), r1 + r2 + r3)
    else ThrPart(NoThr, r1 + r2 + r3)
}
function Text(v: Opt): str { if v.Some? && v.v.JStr? then v.v.s else [] }
function Rationale(a: Ent, b: Ent, n: nat, full: nat, partial: nat, none: nat, t: Thr): seq<str> {
  var first := if a.valid && b.valid then
    U("Comparing ") + Text(a.ccp) + U(" ") + Text(a.division) + U(" against ") + Text(b.ccp) + U(" ") + Text(b.division) + (if Text(a.ccp) != Text(b.ccp) then U(" (cross-CCP).") else U(" (same CCP)."))
    else U("One or both entities did not resolve to a known CCP/division in the v1 fixture.");
  var second := NatStr(n) + U(" field(s) requested: ") + NatStr(full) + U(" available on both sides, ") + NatStr(partial) + U(" available on one side only, ") + NatStr(none) + U(" available on neither side.");
  var third := if t.Thr? then [U("Threshold ") + t.id + U(" ") + t.op + U(" ") + t.pctText + U("% of default_fund_requirement_usd evaluated per entity where both figures are disclosed.")] else [];
  [first, second] + third + [U("All figures are fixture data manually transcribed from each CCP's own published quarterly PDF disclosure -- never a live feed. This is comparison arithmetic only: no ranking and no soundness judgment is expressed.")]
}

method TwinCompute(pp: J, fl: real -> real) returns (o: Out)
  ensures o.a == Lookup(Prop(Some(pp), U("entity_a")), U("entity_a")).e
  ensures o.b == Lookup(Prop(Some(pp), U("entity_b")), U("entity_b")).e
  ensures o.a.valid <==> o.a.ccp.Some? && o.a.division.Some? && o.a.ccp.v.JStr? && o.a.division.v.JStr? && KnownDivision(o.a.ccp.v.s, o.a.division.v.s)
  ensures o.cross <==> o.a.valid && o.b.valid && Text(o.a.ccp) != Text(o.b.ccp)
  ensures |o.rows| == |Pick(FieldsIn(pp), 0).ids|
  ensures forall i :: 0 <= i < |o.rows| ==> i < |Pick(FieldsIn(pp), 0).ids| && o.rows[i] == MakeRow(o.a, o.b, Pick(FieldsIn(pp), 0).ids[i], fl)
  ensures o.full == Count(o.rows, 0) && o.partial == Count(o.rows, 1) && o.none == Count(o.rows, 2)
  ensures o.full + o.partial + o.none == |o.rows|
  ensures |o.rejected| == (if o.a.valid then 0 else 1) + (if o.b.valid then 0 else 1) + (if |FieldsIn(pp)| == 0 then 1 else 0) + (|FieldsIn(pp)| - |o.rows|) + ThresholdRejects(pp)
  ensures o.thr.Thr? <==> HasThreshold(pp) && IsObject(Prop(Some(pp), U("threshold"))) && GoodField(pp) && GoodOp(pp) && GoodPct(pp)
  ensures o.thr.Thr? && o.thr.a.Scored? ==> o.thr.a.breach == Breach(o.thr.op, o.thr.a.ratio, o.thr.pctO)
  ensures o.thr.Thr? && o.thr.b.Scored? ==> o.thr.b.breach == Breach(o.thr.op, o.thr.b.ratio, o.thr.pctO)
  ensures o.rationale == Rationale(o.a, o.b, |o.rows|, o.full, o.partial, o.none, o.thr)
{
  var la := Lookup(Prop(Some(pp), U("entity_a")), U("entity_a"));
  var lb := Lookup(Prop(Some(pp), U("entity_b")), U("entity_b"));
  var fs := FieldsIn(pp);
  var empty := if |fs| == 0 then [Rej(U("fields"), U("absent or empty -- at least one field must be requested"), Supplied(Prop(Some(pp), U("fields"))))] else [];
  var p := Pick(fs, 0);
  var rows := Rows(la.e, lb.e, p.ids, fl);
  Partition(rows);
  var th := Threshold(pp, la.e, lb.e, fl);
  o := Out(la.e, lb.e, la.e.valid && lb.e.valid && Text(la.e.ccp) != Text(lb.e.ccp), rows, Count(rows, 0), Count(rows, 1), Count(rows, 2), th.t,
           la.rej + lb.rej + empty + p.rej + th.rej, Rationale(la.e, lb.e, |rows|, Count(rows, 0), Count(rows, 1), Count(rows, 2), th.t));
}
method AssertSpec(pp: J, fl: real -> real) {
  hide *;
  var o := TwinCompute(pp, fl);
  assert o.a == Lookup(Prop(Some(pp), U("entity_a")), U("entity_a")).e;
  assert o.b == Lookup(Prop(Some(pp), U("entity_b")), U("entity_b")).e;
  assert o.a.valid <==> o.a.ccp.Some? && o.a.division.Some? && o.a.ccp.v.JStr? && o.a.division.v.JStr? && KnownDivision(o.a.ccp.v.s, o.a.division.v.s);
  assert o.cross <==> o.a.valid && o.b.valid && Text(o.a.ccp) != Text(o.b.ccp);
  assert |o.rows| == |Pick(FieldsIn(pp), 0).ids|;
  assert forall i :: 0 <= i < |o.rows| ==> i < |Pick(FieldsIn(pp), 0).ids| && o.rows[i] == MakeRow(o.a, o.b, Pick(FieldsIn(pp), 0).ids[i], fl);
  assert o.full == Count(o.rows, 0) && o.partial == Count(o.rows, 1) && o.none == Count(o.rows, 2);
  assert o.full + o.partial + o.none == |o.rows|;
  assert |o.rejected| == (if o.a.valid then 0 else 1) + (if o.b.valid then 0 else 1) + (if |FieldsIn(pp)| == 0 then 1 else 0) + (|FieldsIn(pp)| - |o.rows|) + ThresholdRejects(pp);
  assert o.thr.Thr? <==> HasThreshold(pp) && IsObject(Prop(Some(pp), U("threshold"))) && GoodField(pp) && GoodOp(pp) && GoodPct(pp);
  assert o.thr.Thr? && o.thr.a.Scored? ==> o.thr.a.breach == Breach(o.thr.op, o.thr.a.ratio, o.thr.pctO);
  assert o.thr.Thr? && o.thr.b.Scored? ==> o.thr.b.breach == Breach(o.thr.op, o.thr.b.ratio, o.thr.pctO);
  assert o.rationale == Rationale(o.a, o.b, |o.rows|, o.full, o.partial, o.none, o.thr);
}

function Key(k: string, v: O): (str, O) { (U(k), v) }
function EntO(e: Ent): O {
  OObj([Key("ccp", if e.ccp.Some? then OStr(Text(e.ccp)) else ONull), Key("division", if e.division.Some? then OStr(Text(e.division)) else ONull), Key("resolved", OBool(e.valid))])
}
function ValO(v: Val): O {
  if v.Have? then OObj([Key("available", OBool(true)), Key("value", OReal(v.v)), Key("scope", OStr(v.scope))])
  else OObj([Key("available", OBool(false)), Key("reason", OStr(v.why))])
}
function RowO(r: Row): O { OObj([Key("field_id", OStr(r.id)), Key("entity_a", ValO(r.a)), Key("entity_b", ValO(r.b)), Key("delta", r.delta), Key("delta_pct", r.pct)]) }
function EvalO(e: Eval): O {
  if e.Scored? then OObj([Key("entity", OStr(e.entity)), Key("evaluable", OBool(true)), Key("ratio_pct", OReal(e.ratio)), Key("breach", OBool(e.breach))])
  else OObj([Key("entity", OStr(e.entity)), Key("evaluable", OBool(false)), Key("reason", OStr(e.why))])
}
function ThrO(t: Thr): O {
  if t.NoThr? then ONull else OObj([Key("field_id", OStr(t.id)), Key("operator", OStr(t.op)), Key("value_pct_of_default_fund", OReal(t.pctO)), Key("entity_a", EvalO(t.a)), Key("entity_b", EvalO(t.b))])
}
function Cite(pub: string, url: string, period: string): O { OObj([Key("publisher", OStr(U(pub))), Key("source_url", OStr(U(url))), Key("source_period", OStr(U(period)))]) }
function Payload(o: Out): O {
  OObj([Key("entity_a", EntO(o.a)), Key("entity_b", EntO(o.b)), Key("cross_ccp", OBool(o.cross)),
    Key("fields", OArr(seq(|o.rows|, i requires 0 <= i < |o.rows| => RowO(o.rows[i])))),
    Key("fully_available_field_count", OInt(o.full)), Key("partially_available_field_count", OInt(o.partial)), Key("unavailable_field_count", OInt(o.none)),
    Key("threshold", ThrO(o.thr)),
    Key("source_citations", OObj([Key("FICC", Cite("DTCC", "https://www.dtcc.com/legal/policy-and-compliance", "Q3 2025")), Key("ICE", Cite("ICE", "https://www.ice.com/clearing/quarterly-clearing-disclosures", "Q4 2025"))])),
    Key("rejected_inputs", OArr(seq(|o.rejected|, i requires 0 <= i < |o.rejected| => OObj([Key("where", OStr(o.rejected[i].where_)), Key("reason", OStr(o.rejected[i].reason)), Key("supplied", o.rejected[i].supplied)])))),
    Key("rationale", OArr(seq(|o.rationale|, i requires 0 <= i < |o.rationale| => OStr(o.rationale[i])))),
    Key("note", OStr(U("Compares caller-selected CPMI-IOSCO PQD fields across FICC and ICE using a manually-transcribed, source-cited fixture dataset (never a live feed). A field a CCP does not disclose is reported unavailable, never interpolated or defaulted. Comparison arithmetic and threshold flags only -- no ranking, no better/worse scoring language.")))])
}
method Run(pp: J, fl: real -> real) returns (v: O) {
  var o := TwinCompute(pp, fl);
  v := Payload(o);
}
lemma OperatorExample()
  ensures Breach(U("gt"), 50.0, 50.0) == false && Breach(U("gte"), 50.0, 50.0) && !Breach(U("lt"), 50.0, 50.0) && Breach(U("lte"), 50.0, 50.0)
{}
lemma NameExample()
  ensures Upper([105, 99, 101]) == [73, 67, 69] && Lower([71, 84]) == [103, 116]
  ensures KnownDivision(U("ICE"), U("ICUS")) && !KnownDivision(U("FICC"), U("ICC"))
{
  assert U("FICC")[0] == 70 && U("ICE")[0] == 73 && U("ICC")[0] == 73 && U("GSD")[0] == 71 && U("MBSD")[0] == 77 && U("NSCC")[0] == 78;
}
