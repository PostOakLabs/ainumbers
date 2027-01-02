// Target: art-308-pld-disclosure-pack-builder. Model of compute(pp).output_payload.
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

function U16(s: string): seq<int>
  decreases |s|
{
  if |s| == 0 then [] else
  var c := s[0] as int;
  (if c < 65536 then [c] else [55296 + (c - 65536) / 1024, 56320 + (c - 65536) % 1024]) + U16(s[1..])
}
predicate LeqInts(a: seq<int>, b: seq<int>)
  decreases |a|
{
  |a| == 0 || (|b| > 0 && (a[0] < b[0] || (a[0] == b[0] && LeqInts(a[1..], b[1..]))))
}
predicate Leq(a: string, b: string) { LeqInts(U16(a), U16(b)) }
function Insert(x: string, s: seq<string>): seq<string>
  decreases |s|
{
  if |s| == 0 then [x] else if Leq(x, s[0]) then [x] + s else [s[0]] + Insert(x, s[1..])
}
function Sort(s: seq<string>): seq<string>
  decreases |s|
{
  if |s| == 0 then [] else Insert(s[0], Sort(s[1..]))
}
lemma InsertContents(x: string, s: seq<string>)
  ensures multiset(Insert(x, s)) == multiset(s) + multiset{x}
  decreases |s|
{
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    if !Leq(x, s[0]) { InsertContents(x, s[1..]); }
  }
}
lemma SortContents(s: seq<string>)
  ensures multiset(Sort(s)) == multiset(s)
  decreases |s|
{
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    SortContents(s[1..]);
    InsertContents(s[0], Sort(s[1..]));
  }
}

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function F(k: string, v: J): KV { KV(k, v) }
function IntStr(i: int): string { if i < 0 then "-" + NatStr(0 - i) else NatStr(i) }
function N(i: int): J { JNum(IntStr(i)) }
function T(s: string): J { JS(s) }
function B(b: bool): J { JB(b) }
function Texts(l: seq<string>): J { JA(seq(|l|, i requires 0 <= i < |l| => JS(l[i]))) }

datatype Out = Out(refused: bool, unmodelled: bool, product: J, window: J, trace: J, replay: J, nondisclosure: seq<string>, breach: seq<string>, gap: bool, insufficient: bool, anchor: J, defect: J)
function Receipts(pp: J): seq<J> { if Get(pp, "receipts").JA? then Get(pp, "receipts").xs else [] }
function Window(pp: J): J { var w := Get(pp, "disputed_window"); if (w.JO? || w.JA?) then w else JO([F("from", JN), F("to", JN)]) }
function TextOrNull(v: J): J { if v.JS? then v else JN }
function HashOf(r: J): J { Get(r, "receipt_hash") }
function Hashes(rs: seq<J>): seq<string>
  decreases |rs|
{
  if |rs| == 0 then [] else
  var h := HashOf(rs[0]);
  (if h.JS? && h.s != "" then [h.s] else []) + Hashes(rs[1..])
}
predicate Rebuts(r: J, t: string) { Get(r, "rebuts").JA? && JS(t) in Get(r, "rebuts").xs }
function Rebutting(rs: seq<J>, t: string): seq<string>
  decreases |rs|
{
  if |rs| == 0 then [] else
  var h := HashOf(rs[0]);
  (if Rebuts(rs[0], t) && h.JS? then [h.s] else []) + Rebutting(rs[1..], t)
}
function CommaJoin(l: seq<string>): string
  decreases |l|
{
  if |l| == 0 then "" else if |l| == 1 then l[0] else l[0] + "," + CommaJoin(l[1..])
}
function TraceOf(l: seq<string>): J { if |l| == 0 then JN else JS("trace:" + NatStr(|l|) + ":" + CommaJoin(Sort(l))) }
function Product(pp: J): string { var p := Get(pp, "product_ref"); if p.JS? && p.s != "" then p.s else "the product" }
function End(w: J, k: string): string { var v := Get(w, k); if !Truthy(v) || BadString(v) then "?" else Str(v) }
predicate Throws(pp: J) { |Receipts(pp)| > 0 && ((Truthy(Get(Window(pp), "from")) && BadString(Get(Window(pp), "from"))) || (Truthy(Get(Window(pp), "to")) && BadString(Get(Window(pp), "to")))) }
function ReplayOf(pp: J): J
{
  if |Receipts(pp)| == 0 then JN else
  JS("Replay each of the " + NatStr(|Receipts(pp)|) + " receipt(s) for " + Product(pp) + " over the window " + End(Window(pp), "from") + ".." + End(Window(pp), "to") + " and confirm execution_hash reproduces every receipt_hash in trace_digest.")
}
function AnchorOf(pp: J): J { var a := Get(pp, "anchor_document_integrity"); if Truthy(a) then a else JN }
function Row(t: string, l: seq<string>): J { JO([F("presumption_trigger", T(t)), F("rebutting_receipts", Texts(l))]) }
function Payload(o: Out): J
{
  JO([F("product_ref", o.product), F("disputed_window", o.window), F("trace_digest", o.trace), F("replay_instructions", o.replay), F("rebuttal_mapping", JA([Row("non_disclosure", o.nondisclosure), Row("ai_act_breach", o.breach)])), F("gap_in_window", B(o.gap)), F("insufficient_evidence", B(o.insufficient)), F("anchor", o.anchor), F("alleged_defect", o.defect)])
}
predicate Clause01(pp: J, o: Out) { Throws(pp) ==> o.refused }
predicate Clause02(pp: J, o: Out) { o.refused ==> Throws(pp) }
predicate Clause03(o: Out) { !o.unmodelled }
predicate Clause04(pp: J, o: Out) { o.product == TextOrNull(Get(pp, "product_ref")) }
predicate Clause05(pp: J, o: Out) { o.window == Window(pp) }
predicate Clause06(pp: J, o: Out) { o.trace == TraceOf(Hashes(Receipts(pp))) }
predicate Clause07(pp: J, o: Out) { o.replay == ReplayOf(pp) }
predicate Clause08(pp: J, o: Out) { o.nondisclosure == Rebutting(Receipts(pp), "non_disclosure") }
predicate Clause09(pp: J, o: Out) { o.breach == Rebutting(Receipts(pp), "ai_act_breach") }
predicate Clause10(pp: J, o: Out) { o.gap <==> |Receipts(pp)| == 0 }
predicate Clause11(o: Out) { o.insufficient == o.gap }
predicate Clause12(pp: J, o: Out) { o.anchor == AnchorOf(pp) }
predicate Clause13(pp: J, o: Out) { o.defect == TextOrNull(Get(pp, "alleged_defect")) }
predicate Clause14(o: Out) { o.gap ==> o.trace == JN && o.replay == JN }
predicate Clause15(o: Out) { o.gap ==> o.nondisclosure == [] && o.breach == [] }
predicate Clause16(pp: J, o: Out) { |o.nondisclosure| <= |Receipts(pp)| && |o.breach| <= |Receipts(pp)| }

lemma WitnessHashes()
  ensures Hashes([]) == [] && TraceOf([]) == JN && CommaJoin(["a"]) == "a"
{ }
lemma WitnessRebuts()
  ensures !Rebuts(JN, "non_disclosure") && Rebutting([], "x") == []
{ }

lemma RebutBound(rs: seq<J>, t: string)
  ensures |Rebutting(rs, t)| <= |rs|
  decreases |rs|
{
  if |rs| > 0 { RebutBound(rs[1..], t); }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures Throws(pp) ==> o.refused
  ensures o.refused ==> Throws(pp)
  ensures !o.unmodelled
  ensures o.product == TextOrNull(Get(pp, "product_ref"))
  ensures o.window == Window(pp)
  ensures o.trace == TraceOf(Hashes(Receipts(pp)))
  ensures o.replay == ReplayOf(pp)
  ensures o.nondisclosure == Rebutting(Receipts(pp), "non_disclosure")
  ensures o.breach == Rebutting(Receipts(pp), "ai_act_breach")
  ensures o.gap <==> |Receipts(pp)| == 0
  ensures o.insufficient == o.gap
  ensures o.anchor == AnchorOf(pp)
  ensures o.defect == TextOrNull(Get(pp, "alleged_defect"))
  ensures o.gap ==> o.trace == JN && o.replay == JN
  ensures o.gap ==> o.nondisclosure == [] && o.breach == []
  ensures |o.nondisclosure| <= |Receipts(pp)| && |o.breach| <= |Receipts(pp)|
{
  var rs := Receipts(pp);
  RebutBound(rs, "non_disclosure");
  RebutBound(rs, "ai_act_breach");
  var gap := |rs| == 0;
  o := Out(Throws(pp), false, TextOrNull(Get(pp, "product_ref")), Window(pp), TraceOf(Hashes(rs)), ReplayOf(pp), Rebutting(rs, "non_disclosure"), Rebutting(rs, "ai_act_breach"), gap, gap, AnchorOf(pp), TextOrNull(Get(pp, "alleged_defect")));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert Clause01(pp, o);
  assert Clause02(pp, o);
  assert Clause03(o);
  assert Clause04(pp, o);
  assert Clause05(pp, o);
  assert Clause06(pp, o);
  assert Clause07(pp, o);
  assert Clause08(pp, o);
  assert Clause09(pp, o);
  assert Clause10(pp, o);
  assert Clause11(o);
  assert Clause12(pp, o);
  assert Clause13(pp, o);
  assert Clause14(o);
  assert Clause15(o);
  assert Clause16(pp, o);
}
