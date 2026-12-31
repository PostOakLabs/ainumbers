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

// ---- art-278 compute() ----
// num is Number(), parse is Date.parse (Nothing for NaN), pow2 is the kernel's pow(2, y) (Nothing when infinite).
// Sums and products are exact real arithmetic.

datatype Maybe<T> = Nothing | Just(value: T)
datatype NumR = Finite(r: real) | PosInf | NegInf | NotANumber

function P(v: Opt, k: string): Opt { Prop(v, U(k)) }
// v ?? d
function Or(v: Opt, d: J): J { if v.None? || v.v.JNull? then d else v.v }
// === between two values parsed separately: objects and arrays are never the same object.
predicate StrictEq(a: J, b: J) {
  (a.JStr? && b.JStr? && a.s == b.s) || (a.JNum? && b.JNum? && a.r == b.r) || (a.JBool? && b.JBool? && a.b == b.b) || (a.JNull? && b.JNull?)
}
function Subject(pp: Opt): J { Or(P(pp, "subject_id"), JStr([])) }
function AsOf(pp: Opt): J { Or(P(pp, "as_of"), JStr([])) }
predicate Missing(v: Opt) { v.None? || v.v.JNull? }
predicate Scoped(a: J, subject: J) { Missing(P(Some(a), "subject_id")) || StrictEq(P(Some(a), "subject_id").v, subject) }
predicate SelfIssued(a: J, subject: J) {
  var i := P(Some(a), "issuer_id");
  i.Some? && StrictEq(i.v, Or(P(Some(a), "subject_id"), subject))
}
opaque function Filter(s: seq<J>, f: J -> bool): seq<J> decreases |s| { if |s| == 0 then [] else Filter(s[..|s| - 1], f) + (if f(s[|s| - 1]) then [s[|s| - 1]] else []) }

// `${x}` of a property.
function Template(v: Opt): str { if v.None? then U("undefined") else ToStr(v.v) }
function Key(a: J): str { Template(P(Some(a), "issuer_id")) + U("::") + Template(P(Some(a), "receipt_hash")) }
function Stamp(a: J): J { Or(P(Some(a), "issued_at"), JStr(U("1970-01-01"))) }
function Date(a: J, parse: str -> Maybe<real>): Maybe<real> { parse(ToStr(Stamp(a))) }
predicate Newer(a: J, e: J, parse: str -> Maybe<real>) {
  Date(a, parse).Just? && (Date(e, parse).Nothing? || Date(a, parse).value > Date(e, parse).value)
}
function IndexOf(m: seq<J>, k: str): int
  ensures -1 <= IndexOf(m, k) < |m|
  ensures IndexOf(m, k) >= 0 ==> Key(m[IndexOf(m, k)]) == k
  ensures IndexOf(m, k) == -1 ==> forall i | 0 <= i < |m| :: Key(m[i]) != k
  decreases |m|
{
  if |m| == 0 then -1
  else if Key(m[0]) == k then 0
  else
    var j := IndexOf(m[1..], k);
    assert forall i | 1 <= i < |m| :: m[i] == m[1..][i - 1];
    if j < 0 then -1 else j + 1
}
function Put(m: seq<J>, a: J, parse: str -> Maybe<real>): seq<J> {
  var i := IndexOf(m, Key(a));
  if i < 0 then m + [a] else if Newer(a, m[i], parse) then m[i := a] else m
}
opaque function Dedupe(s: seq<J>, parse: str -> Maybe<real>): seq<J> decreases |s| { if |s| == 0 then [] else Put(Dedupe(s[..|s| - 1], parse), s[|s| - 1], parse) }

function Age(a: J, asOf: J, parse: str -> Maybe<real>): Maybe<real> {
  var from := parse(ToStr(Or(P(Some(a), "issued_at"), JStr([]))));
  var to := parse(ToStr(asOf));
  if from.Just? && to.Just? then Just((to.value - from.value) / 86400000.0) else Nothing
}
predicate NotPositive(h: NumR) { (h.Finite? && h.r <= 0.0) || h.NegInf? }
function Decay(age: real, h: NumR, pow2: real -> Maybe<real>): Maybe<real> {
  if h.PosInf? then Just(1.0) else if h.Finite? && h.r != 0.0 then pow2(-age / h.r) else Nothing
}
function Hint(a: J, num: J -> NumR): real {
  var h := num(Or(P(Some(a), "weight_hint"), JNum(1.0, U("1"))));
  if h.Finite? && h.r > 0.0 then h.r else 1.0
}
function Dims(a: J): Opt { Some(Or(P(Some(a), "dims"), JObj([]))) }
const DimNames: seq<string> := ["competence", "integrity", "timeliness", "cooperation"]
function Raw(a: J, d: nat, num: J -> NumR): NumR
  requires d < 4
{ var v := P(Dims(a), DimNames[d]); if v.None? then NotANumber else num(v.v) }
function Unit(x: real): real { if x > 1.0 then 1.0 else if x < -1.0 then -1.0 else x }
datatype Weighted = Weighted(weight: real, dims: seq<real>, source: J)
function Weigh(a: J, asOf: J, h: NumR, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>): Maybe<Weighted> {
  var age := Age(a, asOf, parse);
  if age.Nothing? || NotPositive(h) then Nothing
  else
    var d := Decay(age.value, h, pow2);
    if d.Nothing? || d.value * Hint(a, num) <= 0.0 then Nothing
    else if !(Raw(a, 0, num).Finite? && Raw(a, 1, num).Finite? && Raw(a, 2, num).Finite? && Raw(a, 3, num).Finite?) then Nothing
    else Just(Weighted(d.value * Hint(a, num), [Unit(Raw(a, 0, num).r), Unit(Raw(a, 1, num).r), Unit(Raw(a, 2, num).r), Unit(Raw(a, 3, num).r)], a))
}
opaque function WeighAll(s: seq<J>, asOf: J, h: NumR, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>): seq<Weighted> decreases |s| {
  if |s| == 0 then []
  else
    var w := Weigh(s[|s| - 1], asOf, h, num, parse, pow2);
    WeighAll(s[..|s| - 1], asOf, h, num, parse, pow2) + (if w.Just? then [w.value] else [])
}
function Total(w: seq<Weighted>): real decreases |w| { if |w| == 0 then 0.0 else Total(w[..|w| - 1]) + w[|w| - 1].weight }
function Mul(a: real, b: real): real { a * b }
function Sum(w: seq<Weighted>, d: nat): real decreases |w| {
  if |w| == 0 then 0.0 else Sum(w[..|w| - 1], d) + Mul(w[|w| - 1].weight, if d < |w[|w| - 1].dims| then w[|w| - 1].dims[d] else 0.0)
}
// parseFloat(x.toFixed(6)): halves go away from zero.
function Fix6(x: real): real {
  if x < 0.0 then -(((-x) * 1000000.0 + 0.5).Floor as real / 1000000.0) else (x * 1000000.0 + 0.5).Floor as real / 1000000.0
}
function Mean(w: seq<Weighted>, d: nat): real { if Total(w) > 0.0 then Fix6(Unit(Sum(w, d) / Total(w))) else 0.0 }

// ---- where the tool throws ----
function Attestations(pp: Opt): seq<J> { var v := P(pp, "attestations"); if v.Some? && v.v.JArr? then v.v.a else [] }
predicate BadOpt(v: Opt) { v.Some? && Throws(v.v) }
function HalfLife(pp: Opt, num: J -> NumR): NumR { num(Or(P(pp, "decay_half_life_days"), JNum(180.0, U("180")))) }
function InScope(pp: Opt): seq<J> { Filter(Attestations(pp), a => Scoped(a, Subject(pp))) }
function Others(pp: Opt): seq<J> { Filter(InScope(pp), a => !SelfIssued(a, Subject(pp))) }
predicate ThrowsEarly(pp: Opt) {
  pp.None? || pp.v.JNull? || Throws(Or(P(pp, "decay_half_life_days"), JNull))
  || (!Missing(P(pp, "attestations")) && !P(pp, "attestations").v.JArr?)
  || (exists i | 0 <= i < |Attestations(pp)| :: Attestations(pp)[i].JNull?)
  || (exists i | 0 <= i < |Others(pp)| :: BadOpt(P(Some(Others(pp)[i]), "issuer_id")) || BadOpt(P(Some(Others(pp)[i]), "receipt_hash")))
}
// Date.parse runs on both stamps whenever a key repeats.
predicate ThrowsDates(s: seq<J>, parse: str -> Maybe<real>) {
  exists i | 0 <= i < |s| :: var m := Dedupe(s[..i], parse); var j := IndexOf(m, Key(s[i])); j >= 0 && (Throws(Stamp(m[j])) || Throws(Stamp(s[i])))
}
predicate ThrowsDims(a: J, num: J -> NumR) {
  BadOpt(P(Dims(a), DimNames[0]))
  || (Raw(a, 0, num).Finite? && (BadOpt(P(Dims(a), DimNames[1]))
    || (Raw(a, 1, num).Finite? && (BadOpt(P(Dims(a), DimNames[2]))
      || (Raw(a, 2, num).Finite? && BadOpt(P(Dims(a), DimNames[3])))))))
}
predicate Counts(a: J, age: real, h: NumR, num: J -> NumR, pow2: real -> Maybe<real>) {
  Decay(age, h, pow2).Just? && Decay(age, h, pow2).value * Hint(a, num) > 0.0
}
predicate ThrowsAged(a: J, age: real, h: NumR, num: J -> NumR, pow2: real -> Maybe<real>) {
  Throws(Or(P(Some(a), "weight_hint"), JNull)) || (Counts(a, age, h, num, pow2) && ThrowsDims(a, num))
}
predicate ThrowsWeigh(a: J, asOf: J, h: NumR, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>) {
  Throws(Or(P(Some(a), "issued_at"), JStr([]))) || Throws(asOf)
  || (Age(a, asOf, parse).Just? && !NotPositive(h) && ThrowsAged(a, Age(a, asOf, parse).value, h, num, pow2))
}
opaque predicate ThrowsAt(pp: Opt, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>) {
  ThrowsEarly(pp) || ThrowsDates(Others(pp), parse)
  || (exists i | 0 <= i < |Dedupe(Others(pp), parse)| :: ThrowsWeigh(Dedupe(Others(pp), parse)[i], AsOf(pp), HalfLife(pp, num), num, parse, pow2))
}

datatype Out = Threw | Result(subject: J, asOf: J, dims: seq<real>, composite: real, weighted: seq<Weighted>, selfCount: nat, halfLife: NumR, insufficient: bool, flags: seq<str>)

function Flags(insufficient: bool, composite: real, self_: nat): seq<str> {
  [if insufficient then U("REPUTATION_INSUFFICIENT_EVIDENCE") else if composite >= 0.5 then U("REPUTATION_STRONG_POSITIVE")
    else if composite <= -0.5 then U("REPUTATION_STRONG_NEGATIVE") else U("REPUTATION_MIXED_OR_NEUTRAL")]
  + (if self_ > 0 then [U("SELF_ISSUED_ATTESTATIONS_EXCLUDED")] else [])
}
function Compute(pp: Opt, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>): Out {
  if ThrowsAt(pp, num, parse, pow2) then Threw
  else
    var w := WeighAll(Dedupe(Others(pp), parse), AsOf(pp), HalfLife(pp, num), num, parse, pow2);
    var none := |w| == 0;
    var dims := if none then [0.0, 0.0, 0.0, 0.0] else [Mean(w, 0), Mean(w, 1), Mean(w, 2), Mean(w, 3)];
    var composite := if none then 0.0 else Fix6(Unit((dims[0] + dims[1] + dims[2] + dims[3]) / 4.0));
    var self_ := |InScope(pp)| - |Others(pp)|;
    Result(Subject(pp), AsOf(pp), dims, composite, w, if self_ >= 0 then self_ else 0, HalfLife(pp, num), none, Flags(none, composite, if self_ >= 0 then self_ else 0))
}

// ---- Output layout ----
function JO(v: J): O decreases v {
  match v
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => JO(a[i])))
  case JObj(o) => OObj(seq(|o|, i requires 0 <= i < |o| => (o[i].0, JO(o[i].1))))
}
function Render(pp: Opt, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>): O {
  match Compute(pp, num, parse, pow2)
  case Threw => OStr(U("THREW"))
  case Result(subject, asOf, dims, composite, w, self_, h, none, flags) =>
    OObj([(U("subject_id"), JO(subject)), (U("as_of"), JO(asOf)),
      (U("dims"), OObj(seq(4, d requires 0 <= d < 4 => (U(DimNames[d]), OReal(if d < |dims| then dims[d] else 0.0))))),
      (U("composite"), OReal(composite)), (U("attestation_count"), OInt(|w|)), (U("excluded_self_issued"), OInt(self_)),
      (U("decay_half_life_days"), if h.Finite? then OReal(h.r) else ONull), (U("insufficient_evidence"), OBool(none)),
      (U("compliance_flags"), OArr(MapO((x: str) => OStr(x), flags)))])
}

// ---- Specification ----
lemma FilterOK(s: seq<J>, f: J -> bool)
  ensures forall x :: x in Filter(s, f) <==> x in s && f(x)
  ensures |Filter(s, f)| <= |s|
  decreases |s|
{
  reveal Filter();
  if |s| > 0 { FilterOK(s[..|s| - 1], f); assert s == s[..|s| - 1] + [s[|s| - 1]]; }
}
lemma SplitCount(s: seq<J>, f: J -> bool, g: J -> bool)
  requires forall x :: f(x) == !g(x)
  ensures |Filter(s, f)| + |Filter(s, g)| == |s|
  decreases |s|
{
  reveal Filter();
  if |s| > 0 { SplitCount(s[..|s| - 1], f, g); }
}
ghost predicate DistinctKeys(m: seq<J>) { forall i, j | 0 <= i < j < |m| :: Key(m[i]) != Key(m[j]) }
// b is the kept receipt for a's key and a is not dated later than it.
ghost predicate Covers(m: seq<J>, a: J, parse: str -> Maybe<real>) { exists b :: b in m && Key(b) == Key(a) && !Newer(a, b, parse) }
lemma PutOK(m: seq<J>, a: J, parse: str -> Maybe<real>)
  requires DistinctKeys(m)
  ensures DistinctKeys(Put(m, a, parse))
  ensures forall x :: x in Put(m, a, parse) ==> x == a || x in m
  ensures Covers(Put(m, a, parse), a, parse)
  ensures forall y :: Covers(m, y, parse) ==> Covers(Put(m, a, parse), y, parse)
{
  var i := IndexOf(m, Key(a));
  var r := Put(m, a, parse);
  if i < 0 { assert a in r; }
  else if Newer(a, m[i], parse) { assert r[i] == a; }
  else { assert m[i] in r; }
  forall y | Covers(m, y, parse) ensures Covers(r, y, parse) {
    var b :| b in m && Key(b) == Key(y) && !Newer(y, b, parse);
    var j :| 0 <= j < |m| && m[j] == b;
    if i >= 0 && j == i && Newer(a, m[i], parse) {
      assert r[i] == a && Key(a) == Key(y) && !Newer(y, a, parse);
    } else {
      assert r[j] == b;
    }
  }
}
lemma DedupeOK(s: seq<J>, parse: str -> Maybe<real>)
  ensures DistinctKeys(Dedupe(s, parse))
  ensures forall x :: x in Dedupe(s, parse) ==> x in s
  ensures forall i | 0 <= i < |s| :: Covers(Dedupe(s, parse), s[i], parse)
  decreases |s|
{
  reveal Dedupe();
  if |s| > 0 {
    var p := s[..|s| - 1];
    DedupeOK(p, parse);
    PutOK(Dedupe(p, parse), s[|s| - 1], parse);
    forall i | 0 <= i < |s| ensures Covers(Dedupe(s, parse), s[i], parse) {
      if i < |s| - 1 { assert p[i] == s[i]; }
    }
  }
}
ghost predicate EntryOK(e: Weighted, from: seq<J>) {
  e.source in from && e.weight > 0.0 && |e.dims| == 4 && forall d | 0 <= d < 4 :: -1.0 <= e.dims[d] <= 1.0
}
lemma WeighOK(s: seq<J>, asOf: J, h: NumR, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>)
  ensures forall e :: e in WeighAll(s, asOf, h, num, parse, pow2) ==> EntryOK(e, s)
  ensures forall i | 0 <= i < |s| && Weigh(s[i], asOf, h, num, parse, pow2).Just? :: Weigh(s[i], asOf, h, num, parse, pow2).value in WeighAll(s, asOf, h, num, parse, pow2)
  ensures |WeighAll(s, asOf, h, num, parse, pow2)| <= |s|
  decreases |s|
{
  reveal WeighAll();
  if |s| > 0 {
    var p := s[..|s| - 1];
    WeighOK(p, asOf, h, num, parse, pow2);
    assert s == p + [s[|s| - 1]];
    forall i | 0 <= i < |s| && Weigh(s[i], asOf, h, num, parse, pow2).Just? ensures Weigh(s[i], asOf, h, num, parse, pow2).value in WeighAll(s, asOf, h, num, parse, pow2) {
      if i < |s| - 1 { assert p[i] == s[i]; }
    }
  }
}
lemma Product(a: real, b: real)
  requires a >= 0.0 && b >= 0.0
  ensures a * b >= 0.0
{
}
lemma Scale(w: real, x: real)
  requires w > 0.0 && -1.0 <= x <= 1.0
  ensures -w <= Mul(w, x) <= w
{
  Product(w, 1.0 - x);
  Product(w, 1.0 + x);
  assert w * (1.0 - x) == w - w * x;
  assert w * (1.0 + x) == w + w * x;
}
lemma SumBound(w: seq<Weighted>, d: nat, from: seq<J>)
  requires d < 4 && forall e :: e in w ==> EntryOK(e, from)
  ensures -Total(w) <= Sum(w, d) <= Total(w)
  ensures |w| > 0 ==> Total(w) > 0.0
  decreases |w|
{
  if |w| > 0 {
    var p := w[..|w| - 1];
    var last := w[|w| - 1];
    assert w == p + [last];
    assert last in w;
    assert forall e :: e in p ==> e in w;
    SumBound(p, d, from);
    assert EntryOK(last, from);
    var x := last.dims[d];
    Scale(last.weight, x);
    var y := Mul(last.weight, x);
    assert Sum(w, d) == Sum(p, d) + y;
    assert Total(w) == Total(p) + last.weight;
    assert -last.weight <= y <= last.weight;
    assert Total(p) >= 0.0;
  }
}
ghost predicate Near(a: real, b: real) { -0.0000005 <= a - b <= 0.0000005 }
lemma Fix6Near(x: real)
  ensures Near(Fix6(x), x)
  ensures -1.0 <= x <= 1.0 ==> -1.0 <= Fix6(x) <= 1.0
{
}
lemma MeanOK(w: seq<Weighted>, d: nat, from: seq<J>)
  requires |w| > 0 && d < 4 && forall e :: e in w ==> EntryOK(e, from)
  ensures Total(w) > 0.0 && Near(Mean(w, d), Sum(w, d) / Total(w)) && -1.0 <= Mean(w, d) <= 1.0
{
  SumBound(w, d, from);
  var t := Total(w);
  var q := Sum(w, d) / t;
  assert q * t == Sum(w, d);
  assert -1.0 <= q <= 1.0 by {
    if q > 1.0 { assert (q - 1.0) * t > 0.0; assert false; }
    if q < -1.0 { assert (-1.0 - q) * t > 0.0; assert false; }
  }
  Fix6Near(q);
}

method TwinCompute(pp: Opt, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>) returns (o: Out)
  ensures o.Threw? <==> ThrowsAt(pp, num, parse, pow2)
  ensures o.Result? ==> o.subject == Subject(pp) && o.asOf == AsOf(pp) && o.halfLife == HalfLife(pp, num)
  ensures o.Result? ==> o.selfCount == |Filter(InScope(pp), a => SelfIssued(a, Subject(pp)))|
  ensures o.Result? ==> DistinctKeys(Dedupe(Others(pp), parse))
  ensures o.Result? ==> forall i | 0 <= i < |Others(pp)| :: Covers(Dedupe(Others(pp), parse), Others(pp)[i], parse)
  ensures o.Result? ==> forall a :: a in Dedupe(Others(pp), parse) ==> a in Attestations(pp) && Scoped(a, Subject(pp)) && !SelfIssued(a, Subject(pp))
  ensures o.Result? ==> forall e :: e in o.weighted ==> EntryOK(e, Dedupe(Others(pp), parse))
  ensures o.Result? ==> o.weighted == WeighAll(Dedupe(Others(pp), parse), AsOf(pp), HalfLife(pp, num), num, parse, pow2)
  ensures o.Result? ==> (o.insufficient <==> |o.weighted| == 0)
  ensures o.Result? ==> |o.dims| == 4 && forall d | 0 <= d < 4 :: -1.0 <= o.dims[d] <= 1.0
  ensures o.Result? && |o.weighted| > 0 ==> Total(o.weighted) > 0.0 && forall d | 0 <= d < 4 :: Near(o.dims[d], Sum(o.weighted, d) / Total(o.weighted))
  ensures o.Result? && |o.weighted| == 0 ==> o.dims == [0.0, 0.0, 0.0, 0.0] && o.composite == 0.0
  ensures o.Result? && |o.weighted| > 0 ==> Near(o.composite, (o.dims[0] + o.dims[1] + o.dims[2] + o.dims[3]) / 4.0)
  ensures o.Result? ==> o.flags == Flags(o.insufficient, o.composite, o.selfCount)
{
  o := Compute(pp, num, parse, pow2);
  if o.Result? {
    var s := Subject(pp);
    FilterOK(Attestations(pp), a => Scoped(a, s));
    FilterOK(InScope(pp), a => !SelfIssued(a, s));
    SplitCount(InScope(pp), a => SelfIssued(a, s), a => !SelfIssued(a, s));
    var m := Dedupe(Others(pp), parse);
    DedupeOK(Others(pp), parse);
    WeighOK(m, AsOf(pp), HalfLife(pp, num), num, parse, pow2);
    if |o.weighted| > 0 {
      forall d | 0 <= d < 4 ensures -1.0 <= o.dims[d] <= 1.0 && Total(o.weighted) > 0.0 && Near(o.dims[d], Sum(o.weighted, d) / Total(o.weighted)) {
        MeanOK(o.weighted, d, m);
      }
      var avg := (o.dims[0] + o.dims[1] + o.dims[2] + o.dims[3]) / 4.0;
      Fix6Near(Unit(avg));
    }
  }
}

method AssertSpec(pp: Opt, num: J -> NumR, parse: str -> Maybe<real>, pow2: real -> Maybe<real>)
{
  hide *;
  var o := TwinCompute(pp, num, parse, pow2);
  assert o.Threw? <==> ThrowsAt(pp, num, parse, pow2);
  assert o.Result? ==> o.subject == Subject(pp) && o.asOf == AsOf(pp) && o.halfLife == HalfLife(pp, num);
  assert o.Result? ==> o.selfCount == |Filter(InScope(pp), a => SelfIssued(a, Subject(pp)))|;
  assert o.Result? ==> DistinctKeys(Dedupe(Others(pp), parse));
  assert o.Result? ==> forall i | 0 <= i < |Others(pp)| :: Covers(Dedupe(Others(pp), parse), Others(pp)[i], parse);
  assert o.Result? ==> forall a :: a in Dedupe(Others(pp), parse) ==> a in Attestations(pp) && Scoped(a, Subject(pp)) && !SelfIssued(a, Subject(pp));
  assert o.Result? ==> forall e :: e in o.weighted ==> EntryOK(e, Dedupe(Others(pp), parse));
  assert o.Result? ==> o.weighted == WeighAll(Dedupe(Others(pp), parse), AsOf(pp), HalfLife(pp, num), num, parse, pow2);
  assert o.Result? ==> (o.insufficient <==> |o.weighted| == 0);
  assert o.Result? ==> |o.dims| == 4 && forall d | 0 <= d < 4 :: -1.0 <= o.dims[d] <= 1.0;
  assert o.Result? && |o.weighted| > 0 ==> Total(o.weighted) > 0.0 && forall d | 0 <= d < 4 :: Near(o.dims[d], Sum(o.weighted, d) / Total(o.weighted));
  assert o.Result? && |o.weighted| == 0 ==> o.dims == [0.0, 0.0, 0.0, 0.0] && o.composite == 0.0;
  assert o.Result? && |o.weighted| > 0 ==> Near(o.composite, (o.dims[0] + o.dims[1] + o.dims[2] + o.dims[3]) / 4.0);
  assert o.Result? ==> o.flags == Flags(o.insufficient, o.composite, o.selfCount);
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures StrictEq(JStr([97]), JStr([97])) && !StrictEq(JArr([]), JArr([])) && !StrictEq(JNum(1.0, [49]), JStr([49]))
  ensures Unit(2.0) == 1.0 && Unit(-2.0) == -1.0 && Fix6(0.0000015) == 0.000002 && Fix6(-0.0000015) == -0.000002
  ensures Flags(false, 0.5, 0) == [U("REPUTATION_STRONG_POSITIVE")] && Flags(false, -0.5, 0) == [U("REPUTATION_STRONG_NEGATIVE")] && |Flags(true, 0.0, 1)| == 2
  ensures Total([Weighted(2.0, [], JNull)]) == 2.0 && Near(1.0, 1.0) && !Near(1.0, 1.1)
  ensures NotPositive(Finite(0.0)) && NotPositive(NegInf) && !NotPositive(PosInf) && !NotPositive(NotANumber)
  ensures Key(JObj([(U("issuer_id"), JStr([97])), (U("receipt_hash"), JStr([98]))])) == [97, 58, 58, 98]
  ensures !SelfIssued(JObj([(U("issuer_id"), JStr([97])), (U("subject_id"), JStr([98]))]), JStr([97]))
  ensures Age(JObj([(U("issued_at"), JStr([97]))]), JStr([98]), x => if x == [97] then Just(0.0) else Just(86400000.0)) == Just(1.0)
  ensures Decay(1.0, Finite(1.0), x => Just(x)) == Just(-1.0)
  ensures Hint(JObj([]), x => Finite(-1.0)) == 1.0
{
  var a := JObj([(U("issuer_id"), JStr([97])), (U("receipt_hash"), JStr([98]))]);
  var b := JObj([(U("issuer_id"), JStr([97])), (U("subject_id"), JStr([98]))]);
  var c := JObj([(U("issued_at"), JStr([97]))]);
  assert U("issuer_id")[0] != U("receipt_hash")[0] && U("issuer_id")[0] != U("subject_id")[2];
  assert U("issuer_id") != U("receipt_hash") && U("issuer_id") != U("subject_id");
  assert P(Some(a), "issuer_id") == Some(JStr([97]));
  assert P(Some(a), "receipt_hash") == Some(JStr([98]));
  assert U("::") == [58, 58];
  assert P(Some(b), "subject_id") == Some(JStr([98]));
  assert P(Some(b), "issuer_id") == Some(JStr([97]));
  assert P(Some(c), "issued_at") == Some(JStr([97]));
}
