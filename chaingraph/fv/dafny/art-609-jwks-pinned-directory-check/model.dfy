// Model of a pinned JWKS directory checker.
// Text is a sequence of UTF-16 code units.
// H is the hash function parameter: it takes the UTF-8 bytes of the canonical text
// built by this model and returns the lowercase hex digest as code units.
// H is supplied by the driver from the tool's own SHA-256 and taken as given.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str decreases |t| ensures |U(t)| == |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): Opt decreases |ks| { if |ks| == 0 then None else if ks[0] == k then Some(if |vs| > 0 then vs[0] else JUndef) else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k) }
function PropOpt(v: J, k: str): Opt { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => None }
function Prop(v: J, k: str): J { match PropOpt(v, k) case Some(x) => x case None => JUndef }
function LowerCh(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function LowerStr(s: str): str { seq(|s|, i requires 0 <= i < |s| => LowerCh(s[i])) }

// ---- canonical JSON text (keys sorted by UTF-16 code unit, no spaces) ----
function CmpStr(a: str, b: str): int decreases |a| + |b| {
  if |a| == 0 && |b| == 0 then 0
  else if |a| == 0 then -1
  else if |b| == 0 then 1
  else if a[0] < b[0] then -1
  else if a[0] > b[0] then 1
  else CmpStr(a[1..], b[1..])
}
function StrLe(a: str, b: str): bool { CmpStr(a, b) <= 0 }
function Pow10(n: nat): int { if n == 0 then 1 else 10 * Pow10(n - 1) }
function AllDig(s: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then true else (48 <= s[i] <= 57) && AllDig(s, i + 1)
}
function DigVal(s: str, i: int): int requires 0 <= i decreases |s| - i {
  if i >= |s| then 0 else (s[i] - 48) * Pow10(|s| - 1 - i) + DigVal(s, i + 1)
}
// JS object key order: canonical array-index keys ascending numeric, then other keys by UTF-16 order.
function IsIdx(s: str): bool {
  |s| > 0 && (|s| == 1 || s[0] != 48) && AllDig(s, 0) && DigVal(s, 0) <= 4294967294
}
function KeyLe(a: str, b: str): bool {
  if IsIdx(a) && IsIdx(b) then DigVal(a, 0) <= DigVal(b, 0)
  else if IsIdx(a) then true
  else if IsIdx(b) then false
  else StrLe(a, b)
}
function Ins(k: str, xs: seq<str>): seq<str> decreases |xs| {
  if |xs| == 0 then [k]
  else if KeyLe(k, xs[0]) then [k] + xs
  else [xs[0]] + Ins(k, xs[1..])
}
function InsSort(xs: seq<str>): seq<str> decreases |xs| {
  if |xs| <= 1 then xs else Ins(xs[|xs| - 1], InsSort(xs[..|xs| - 1]))
}
function HexDig(v: int): int { if v < 10 then 48 + v else 87 + v }
function Hex4(c: int): str { [92, 117, HexDig((c / 4096) % 16), HexDig((c / 256) % 16), HexDig((c / 16) % 16), HexDig(c % 16)] }
function QuoteFrom(s: str, i: int): str requires 0 <= i decreases |s| - i {
  if i >= |s| then []
  else
    var c := s[i];
    if c == 34 then [92, 34] + QuoteFrom(s, i + 1)
    else if c == 92 then [92, 92] + QuoteFrom(s, i + 1)
    else if c == 8 then [92, 98] + QuoteFrom(s, i + 1)
    else if c == 9 then [92, 116] + QuoteFrom(s, i + 1)
    else if c == 10 then [92, 110] + QuoteFrom(s, i + 1)
    else if c == 12 then [92, 102] + QuoteFrom(s, i + 1)
    else if c == 13 then [92, 114] + QuoteFrom(s, i + 1)
    else if c < 32 then Hex4(c) + QuoteFrom(s, i + 1)
    else if 55296 <= c <= 56319 && i + 1 < |s| && 56320 <= s[i + 1] <= 57343 then [c, s[i + 1]] + QuoteFrom(s, i + 2)
    else if 55296 <= c <= 57343 then Hex4(c) + QuoteFrom(s, i + 1)
    else [c] + QuoteFrom(s, i + 1)
}
function Quote(s: str): str { [34] + QuoteFrom(s, 0) + [34] }
function JoinParts(ps: seq<str>, i: int): str requires 0 <= i decreases |ps| - i {
  if i >= |ps| then [] else (if i > 0 then [44] else []) + ps[i] + JoinParts(ps, i + 1)
}
function ArrParts(a: seq<J>, i: int, fuel: nat): seq<str> requires 0 <= i decreases fuel {
  if fuel == 0 || i >= |a| then []
  else
    var piece := match a[i] case JUndef => U("null") case _ => JText(a[i], fuel - 1);
    [piece] + ArrParts(a, i + 1, fuel - 1)
}
function ObjParts(sorted: seq<str>, ks: seq<str>, vs: seq<J>, i: int, fuel: nat): seq<str> requires 0 <= i decreases fuel {
  if fuel == 0 || i >= |sorted| then []
  else
    var k := sorted[i];
    var v := Prop(JObj(ks, vs), k);
    if v.JUndef? then ObjParts(sorted, ks, vs, i + 1, fuel - 1)
    else [Quote(k) + [58] + JText(v, fuel - 1)] + ObjParts(sorted, ks, vs, i + 1, fuel - 1)
}
function JText(v: J, fuel: nat): str decreases fuel {
  if fuel == 0 then []
  else
    match v
    case JUndef => []
    case JNull => U("null")
    case JBool(b) => if b then U("true") else U("false")
    case JNum(_, t) => t
    case JStr(s) => Quote(s)
    case JArr(a) => [91] + JoinParts(ArrParts(a, 0, fuel - 1), 0) + [93]
    case JObj(ks, vs) => [123] + JoinParts(ObjParts(InsSort(ks), ks, vs, 0, fuel - 1), 0) + [125]
    case JNaN => U("null")
    case JPosInf => U("null")
    case JNegInf => U("null")
}

// ---- UTF-8 bytes of the canonical text ----
function Utf8From(s: str, i: int): seq<int> requires 0 <= i decreases |s| - i {
  if i >= |s| then []
  else
    var c := s[i];
    if c < 128 then [c] + Utf8From(s, i + 1)
    else if c < 2048 then [192 + c / 64, 128 + c % 64] + Utf8From(s, i + 1)
    else if 55296 <= c <= 56319 then
      var lo := if i + 1 < |s| then s[i + 1] else 56320;
      var cp := 65536 + (c - 55296) * 1024 + (lo - 56320);
      [240 + cp / 262144, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64] + Utf8From(s, i + 2)
    else [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64] + Utf8From(s, i + 1)
}
const FUEL: nat := 100000
function CanonText(v: J): str { JText(v, FUEL) }
function CanonBytes(v: J): seq<int> { Utf8From(CanonText(v), 0) }

// ---- input validation and normalization ----
function AbsR(r: real): real { if r < 0.0 then -r else r }
function BadNum(r: real): bool { var f := r.Floor as real; r == f && AbsR(r) > 9007199254740991.0 }
function BadSeq(a: seq<J>, i: int, fuel: nat): bool requires 0 <= i decreases fuel {
  if fuel == 0 || i >= |a| then false
  else BadV(a[i], fuel - 1) || BadSeq(a, i + 1, fuel - 1)
}
function BadV(v: J, fuel: nat): bool decreases fuel {
  if fuel == 0 then false
  else
    match v
    case JNum(r, _) => BadNum(r)
    case JArr(a) => BadSeq(a, 0, fuel - 1)
    case JObj(ks, vs) => BadSeq(vs, 0, fuel - 1)
    case JNaN => true
    case JPosInf => true
    case JNegInf => true
    case _ => false
}
function NormPP(pp: J): J { if pp.JNull? then JObj([], []) else if pp.JObj? || pp.JArr? then pp else JObj([], []) }
function DirJwks(pp: J): J {
  var d := Prop(NormPP(pp), U("directory_jwks"));
  if d.JObj? || d.JArr? then d else JObj([], [])
}
function RawPin(pp: J): J { Prop(NormPP(pp), U("pinned_digest")) }
function PinPresent(pp: J): bool { match RawPin(pp) case JStr(s) => |s| > 0 case _ => false }
function PinRaw(pp: J): str { match RawPin(pp) case JStr(s) => s case _ => [] }
function AllHex64(s: str): bool { |s| == 64 && forall i | 0 <= i < 64 :: (48 <= s[i] <= 57) || (65 <= s[i] <= 70) || (97 <= s[i] <= 102) }
function PinWF(pp: J): bool { PinPresent(pp) && AllHex64(PinRaw(pp)) }
function KCount(pp: J): int {
  match Prop(DirJwks(pp), U("keys")) case JArr(a) => |a| case _ => 0
}
datatype SOpt = SNone | SSome(s: str)
datatype Core =
  COutside
| CRes(digest: str, pinned: SOpt, well_formed: bool, matched: bool, key_count: int)

function Compute(pp: J, H: seq<int> -> seq<int>): Core {
  if BadV(DirJwks(pp), FUEL) then COutside
  else
    var d := DirJwks(pp);
    var dig := H(CanonBytes(d));
    var pres := PinPresent(pp);
    var wf := PinWF(pp);
    var pin := if pres then SSome(PinRaw(pp)) else SNone;
    var mt := wf && LowerStr(PinRaw(pp)) == dig;
    CRes(dig, pin, wf, mt, KCount(pp))
}

function Render(c: Core): O {
  match c
  case COutside => OStr(U("Outside"))
  case CRes(dig, pin, wf, mt, kc) => OObj([(U("computed_digest"), OStr(dig)), (U("pinned_digest"), (match pin case SNone => ONull case SSome(s) => OStr(s))), (U("pinned_digest_well_formed"), OBool(wf)), (U("digest_match"), OBool(mt)), (U("key_count"), OInt(kc))])
}

// ---- specification ----
method TwinCompute(pp: J, H: seq<int> -> seq<int>) returns (c: Core)
  ensures c.COutside? <==> BadV(DirJwks(pp), FUEL)
  ensures !c.COutside? ==> c.digest == H(CanonBytes(DirJwks(pp)))
  ensures !c.COutside? ==> c.key_count == KCount(pp)
  ensures !c.COutside? ==> (c.pinned.SSome? <==> PinPresent(pp))
  ensures !c.COutside? && c.pinned.SSome? ==> c.pinned.s == PinRaw(pp)
  ensures !c.COutside? ==> c.well_formed == PinWF(pp)
  ensures !c.COutside? ==> c.matched == (PinWF(pp) && LowerStr(PinRaw(pp)) == H(CanonBytes(DirJwks(pp))))
{
  c := Compute(pp, H);
}

method TwinComputeFull(pp: J, H: seq<int> -> seq<int>) returns (o: O) {
  var c := TwinCompute(pp, H);
  o := Render(c);
}

method AssertSpec(pp: J, H: seq<int> -> seq<int>) {
  hide *;
  var c := TwinCompute(pp, H);
  assert c.COutside? <==> BadV(DirJwks(pp), FUEL);
  assert !c.COutside? ==> c.digest == H(CanonBytes(DirJwks(pp)));
  assert !c.COutside? ==> c.key_count == KCount(pp);
  assert !c.COutside? ==> (c.pinned.SSome? <==> PinPresent(pp));
  assert !c.COutside? && c.pinned.SSome? ==> c.pinned.s == PinRaw(pp);
  assert !c.COutside? ==> c.well_formed == PinWF(pp);
  assert !c.COutside? ==> c.matched == (PinWF(pp) && LowerStr(PinRaw(pp)) == H(CanonBytes(DirJwks(pp))));
}

// ---- witness lemmas ----
// Canonical text of an object: sorted keys, quotes, no spaces.
lemma WitnessCanonText()
  ensures CanonText(JObj([U("k")], [JStr(U("x"))])) == [123,34,107,34,58,34,120,34,125]
{
  var v := JObj([U("k")], [JStr(U("x"))]);
  assert InsSort([U("k")]) == [U("k")];
  assert Prop(v, U("k")) == JStr(U("x"));
  assert Quote(U("k")) == [34,107,34] && Quote(U("x")) == [34,120,34];
  assert JText(JStr(U("x")), FUEL - 2) == [34,120,34];
  assert ObjParts([U("k")], [U("k")], [JStr(U("x"))], 1, FUEL - 2) == [];
  assert [U("k")][0] == U("k");
  assert Prop(JObj([U("k")], [JStr(U("x"))]), [U("k")][0]) == JStr(U("x"));
  assert Quote([U("k")][0]) + [58] + JText(JStr(U("x")), FUEL - 2) == [34,107,34,58,34,120,34];
  assert ObjParts([U("k")], [U("k")], [JStr(U("x"))], 0, FUEL - 1) == [[34,107,34,58,34,120,34]];
  assert CanonText(v) == [123,34,107,34,58,34,120,34,125];
}
// String quoting: quotes, backslash and control characters.
lemma WitnessCanonQuote()
  ensures CanonText(JObj([U("k")], [JStr([97,34,98,92,99,10])])) == [123,34,107,34,58,34,97,92,34,98,92,92,99,92,110,34,125]
{
  assert QuoteFrom([97,34,98,92,99,10], 0) == [97,92,34,98,92,92,99,92,110];
  assert Quote([97,34,98,92,99,10]) == [34,97,92,34,98,92,92,99,92,110,34];
  assert CanonText(JObj([U("k")], [JStr([97,34,98,92,99,10])])) == [123,34,107,34,58,34,97,92,34,98,92,92,99,92,110,34,125];
}
