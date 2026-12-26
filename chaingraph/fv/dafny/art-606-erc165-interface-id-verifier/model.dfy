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

// ---- art-606 compute() ----
// H is the number made of the first four bytes of keccak-256 over the UTF-8 bytes of a canonical signature.

const Two32: nat := 0x1_0000_0000
function Sel(H: str -> nat, c: str): nat { H(c) % Two32 }

function Xor(a: nat, b: nat): nat decreases a + b {
  if a == 0 && b == 0 then 0 else 2 * Xor(a / 2, b / 2) + (a % 2 + b % 2) % 2
}
function XorAll(s: seq<nat>): nat decreases |s| { if |s| == 0 then 0 else Xor(XorAll(s[..|s| - 1]), s[|s| - 1]) }

function HexChar(d: nat): int { if d < 10 then 48 + d else 87 + d }
function HexN(n: nat, w: nat): str decreases w { if w == 0 then [] else HexN(n / 16, w - 1) + [HexChar(n % 16)] }
function Hex8(n: nat): str { [48, 120] + HexN(n, 8) }

function Squash(s: str): str decreases |s| { if |s| == 0 then [] else (if Space(s[0]) then [] else [s[0]]) + Squash(s[1..]) }
predicate IdStart(c: int) { 65 <= c <= 90 || 97 <= c <= 122 || c == 95 || c == 36 }
predicate IdChar(c: int) { IdStart(c) || 48 <= c <= 57 }
function IdRun(s: str): nat ensures IdRun(s) <= |s| decreases |s| { if |s| > 0 && IdChar(s[0]) then 1 + IdRun(s[1..]) else 0 }
// ^name(anything)$ on text with no white space left in it.
predicate Shape(c: str) {
  |c| > 0 && IdStart(c[0]) && IdRun(c) < |c| && c[IdRun(c)] == 40 && c[|c| - 1] == 41 && IdRun(c) < |c| - 1
}

datatype Entry = Good(signature: str, canonical: str, selector: nat) | Bad(signature: str, reason: str)

function Classify(v: J, H: str -> nat): Entry {
  if !v.JStr? || |Trim(v.s)| == 0 then Bad(ToStr(v), U("not a non-empty string"))
  else
    var t := Trim(v.s);
    var c := Squash(t);
    if !Shape(c) then Bad(t, U("does not match name(type,type,...) shape"))
    else Good(t, c, Sel(H, c))
}
function Entries(raw: seq<J>, H: str -> nat): seq<Entry> { seq(|raw|, i requires 0 <= i < |raw| => Classify(raw[i], H)) }
function Goods(e: seq<Entry>): seq<Entry> decreases |e| { if |e| == 0 then [] else Goods(e[..|e| - 1]) + (if e[|e| - 1].Good? then [e[|e| - 1]] else []) }
function Bads(e: seq<Entry>): seq<Entry> decreases |e| { if |e| == 0 then [] else Bads(e[..|e| - 1]) + (if e[|e| - 1].Bad? then [e[|e| - 1]] else []) }
function Canons(g: seq<Entry>): seq<str> { seq(|g|, i requires 0 <= i < |g| => if g[i].Good? then g[i].canonical else []) }
function Sels(g: seq<Entry>): seq<nat> { seq(|g|, i requires 0 <= i < |g| => if g[i].Good? then g[i].selector else 0) }
function Count(s: seq<str>, x: str): nat decreases |s| { if |s| == 0 then 0 else Count(s[..|s| - 1], x) + (if s[|s| - 1] == x then 1 else 0) }
// Canonical signatures seen more than once, in the order first seen.
function Firsts(s: seq<str>): seq<str> decreases |s| {
  if |s| == 0 then [] else var p := Firsts(s[..|s| - 1]); if s[|s| - 1] in p then p else p + [s[|s| - 1]]
}
function Repeated(order: seq<str>, all: seq<str>): seq<str> decreases |order| {
  if |order| == 0 then [] else Repeated(order[..|order| - 1], all) + (if Count(all, order[|order| - 1]) > 1 then [order[|order| - 1]] else [])
}

function RawSigs(pp: Opt): seq<J> {
  var v := Prop(pp, U("function_signatures"));
  if v.Some? && v.v.JArr? then v.v.a else []
}
function LowerAscii(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function ClaimText(pp: Opt): str {
  var v := Prop(pp, U("claimed_interface_id"));
  if v.Some? && v.v.JStr? then Trim(v.v.s) else []
}
predicate HexDigit(c: int) { 48 <= c <= 57 || 97 <= c <= 102 }
function Stripped(s: str): str { var l := LowerAscii(s); if |l| >= 2 && l[0] == 48 && l[1] == 120 then l[2..] else l }
predicate ClaimBad(pp: Opt) {
  ClaimText(pp) != [] && !(|Stripped(ClaimText(pp))| == 8 && forall i | 0 <= i < 8 :: HexDigit(Stripped(ClaimText(pp))[i]))
}
function Claimed(pp: Opt): str { if ClaimText(pp) == [] || ClaimBad(pp) then [] else [48, 120] + Stripped(ClaimText(pp)) }
predicate Refused(pp: Opt) { |RawSigs(pp)| == 0 || ClaimBad(pp) }
// String(entry) throws for an object with its own "toString" member.
predicate Threw(pp: Opt) { !Refused(pp) && exists i | 0 <= i < |RawSigs(pp)| :: !RawSigs(pp)[i].JStr? && Throws(RawSigs(pp)[i]) }

function KnownName(id: str): str {
  if id == U("0x01ffc9a7") then U("ERC-165 (itself)")
  else if id == U("0x80ac58cd") then U("ERC-721 (core)")
  else if id == U("0x5b5e139f") then U("ERC-721Metadata")
  else if id == U("0x780e9d63") then U("ERC-721Enumerable")
  else if id == U("0xd9b67a26") then U("ERC-1155 (core)")
  else if id == U("0x0e89341c") then U("ERC-1155MetadataURI")
  else if id == U("0x2a55205a") then U("ERC-2981 (royalty info)")
  else []
}

datatype Verdict = CONSISTENT | INCONSISTENT | INDETERMINATE
function VName(v: Verdict): str { match v case CONSISTENT => U("CONSISTENT") case INCONSISTENT => U("INCONSISTENT") case INDETERMINATE => U("INDETERMINATE") }

// claimed, computed and known are empty where the tool returns null.
datatype Out = Threw_ | Result(overall: Verdict, format: Verdict, claim: Verdict, computed: str, claimed: str, known: str,
  good: seq<Entry>, bad: seq<Entry>, dups: seq<str>, flags: seq<str>)

function FlagsFor(format: Verdict, claim: Verdict, known: bool, dup: bool): seq<str> {
  (if format == CONSISTENT then [U("ERC165_SIGNATURES_WELLFORMED")] else [])
  + (if format == INCONSISTENT then [U("ERC165_MALFORMED_INPUT")] else [])
  + (if claim == CONSISTENT then [U("ERC165_CLAIMED_MATCH")] else [])
  + (if claim == INCONSISTENT then [U("ERC165_CLAIMED_MISMATCH")] else [])
  + (if claim == INDETERMINATE then [U("ERC165_NO_CLAIM")] else [])
  + (if known then [U("ERC165_KNOWN_STANDARD_MATCH")] else [])
  + (if dup then [U("ERC165_DUPLICATE_SIGNATURES")] else [])
}

function Run(raw: seq<J>, claimed: str, H: str -> nat): Out {
  var e := Entries(raw, H);
  var good := Goods(e);
  var bad := Bads(e);
  var dups := Repeated(Firsts(Canons(good)), Canons(good));
  var computed := if |good| == 0 then [] else Hex8(XorAll(Sels(good)));
  var format := if |good| == 0 then INDETERMINATE else if |bad| == 0 then CONSISTENT else INCONSISTENT;
  var claim := if claimed == [] || computed == [] then INDETERMINATE else if computed == claimed then CONSISTENT else INCONSISTENT;
  var overall := if format == INCONSISTENT || claim == INCONSISTENT then INCONSISTENT
    else if format == INDETERMINATE || claim == INDETERMINATE then INDETERMINATE else CONSISTENT;
  var known := if computed == [] then [] else KnownName(computed);
  Result(overall, format, claim, computed, claimed, known, good, bad, dups, FlagsFor(format, claim, known != [], |dups| > 0))
}

function Compute(pp: Opt, H: str -> nat): Out {
  if Refused(pp) then
    Result(INDETERMINATE, INDETERMINATE, INDETERMINATE, [], Claimed(pp), [], [], [], [], [U("ERC165_INDETERMINATE"), U("ERC165_MALFORMED_INPUT")])
  else if Threw(pp) then Threw_
  else Run(RawSigs(pp), Claimed(pp), H)
}

// ---- Output layout ----
function Detail(o: Out, nraw: nat): str
  requires o.Result?
{
  if o.format == INDETERMINATE then U("No well-formed function signature was found among the declared entries -- nothing to XOR.")
  else if o.format == CONSISTENT then (NatStr(|o.good|) + U(" function signature(s) parsed and hashed cleanly."))
  else (NatStr(|o.bad|) + U(" of ") + NatStr(nraw) + U(" declared entries were malformed and excluded from the XOR: ")
    + Join(seq(|o.bad|, i requires 0 <= i < |o.bad| => o.bad[i].signature), U(", ")) + U("."))
}
function ClaimDetail(o: Out): str
  requires o.Result?
{
  if o.claimed == [] then U("No claimed_interface_id was supplied to compare against.")
  else if o.computed == [] then U("No computed_interface_id is available to compare (no well-formed signatures).")
  else if o.computed == o.claimed then U("computed_interface_id matches the claimed value.")
  else U("computed_interface_id (") + o.computed + U(") does NOT match the claimed value (") + o.claimed + U(").")
}
function Finding(check: string, v: Verdict, d: str): O { OObj([(U("check"), OStr(U(check))), (U("verdict"), OStr(VName(v))), (U("detail"), OStr(d))]) }
function OrNull(s: str): O { if s == [] then ONull else OStr(s) }
function EntryO(e: Entry): O {
  match e
  case Good(s, c, n) => OObj([(U("signature"), OStr(s)), (U("canonical_signature"), OStr(c)), (U("selector"), OStr(Hex8(n)))])
  case Bad(s, r) => OObj([(U("signature"), OStr(s)), (U("reason"), OStr(r))])
}
function RefusalText(pp: Opt): str {
  Join((if |RawSigs(pp)| == 0 then [U("function_signatures is required and must be a non-empty array of canonical Solidity function signature strings")] else [])
    + (if ClaimBad(pp) then [U("claimed_interface_id must be a 4-byte hex value (8 hex digits, optional 0x prefix)")] else []), U("; "))
}
function Render(pp: Opt, H: str -> nat): O {
  var o := Compute(pp, H);
  if o.Threw_? then OStr(U("THREW"))
  else
    OObj([(U("overall_determination"), OStr(VName(o.overall))),
      (U("findings"), OArr(if Refused(pp) then [Finding("input_validation", INDETERMINATE, RefusalText(pp))]
        else [Finding("signature_format_validity", o.format, Detail(o, |RawSigs(pp)|)), Finding("claimed_id_match", o.claim, ClaimDetail(o))])),
      (U("computed_interface_id"), OrNull(o.computed)), (U("claimed_interface_id"), OrNull(o.claimed)),
      (U("known_standard_match"), OrNull(o.known)), (U("selectors"), OArr(MapO(EntryO, o.good))),
      (U("malformed_signatures"), OArr(MapO(EntryO, o.bad))), (U("duplicate_signatures"), OArr(MapO((s: str) => OStr(s), o.dups))),
      (U("compliance_flags"), OArr(MapO((s: str) => OStr(s), o.flags)))])
}

// ---- Specification ----

lemma SplitOK(e: seq<Entry>)
  ensures forall x :: x in Goods(e) <==> x in e && x.Good?
  ensures forall x :: x in Bads(e) <==> x in e && x.Bad?
  ensures |Goods(e)| + |Bads(e)| == |e|
  decreases |e|
{
  if |e| > 0 { SplitOK(e[..|e| - 1]); assert e == e[..|e| - 1] + [e[|e| - 1]]; }
}
lemma CountPos(s: seq<str>, x: str)
  ensures x in s <==> Count(s, x) > 0
  decreases |s|
{
  if |s| > 0 { CountPos(s[..|s| - 1], x); assert s == s[..|s| - 1] + [s[|s| - 1]]; }
}
lemma FirstsOK(s: seq<str>)
  ensures forall x :: x in Firsts(s) <==> x in s
  ensures forall i, j | 0 <= i < j < |Firsts(s)| :: Firsts(s)[i] != Firsts(s)[j]
  decreases |s|
{
  if |s| > 0 { FirstsOK(s[..|s| - 1]); assert s == s[..|s| - 1] + [s[|s| - 1]]; }
}
lemma RepeatedOK(order: seq<str>, all: seq<str>)
  requires forall i, j | 0 <= i < j < |order| :: order[i] != order[j]
  ensures forall x :: x in Repeated(order, all) <==> x in order && Count(all, x) > 1
  ensures forall i, j | 0 <= i < j < |Repeated(order, all)| :: Repeated(order, all)[i] != Repeated(order, all)[j]
  decreases |order|
{
  if |order| > 0 {
    var p := order[..|order| - 1];
    RepeatedOK(p, all);
    assert order == p + [order[|order| - 1]];
    assert order[|order| - 1] !in p;
  }
}
lemma DupsOK(c: seq<str>)
  ensures forall x :: x in Repeated(Firsts(c), c) <==> Count(c, x) > 1
  ensures forall i, j | 0 <= i < j < |Repeated(Firsts(c), c)| :: Repeated(Firsts(c), c)[i] != Repeated(Firsts(c), c)[j]
{
  FirstsOK(c);
  RepeatedOK(Firsts(c), c);
  forall x | Count(c, x) > 1 ensures x in Firsts(c) { CountPos(c, x); }
}
lemma XorBound(a: nat, b: nat, k: nat)
  requires a < Pow2(k) && b < Pow2(k)
  ensures Xor(a, b) < Pow2(k)
  decreases k
{
  if k > 0 && !(a == 0 && b == 0) { XorBound(a / 2, b / 2, k - 1); }
}
function Pow2(k: nat): nat decreases k { if k == 0 then 1 else 2 * Pow2(k - 1) }
lemma XorTwice(a: nat, b: nat)
  ensures Xor(Xor(a, b), b) == a
  decreases a + b
{
  if !(a == 0 && b == 0) {
    XorTwice(a / 2, b / 2);
    var x := Xor(a, b);
    assert x / 2 == Xor(a / 2, b / 2) && x % 2 == (a % 2 + b % 2) % 2;
  }
}

// A signature declared twice more at the end leaves the XOR unchanged.
ghost predicate PairsCancel(s: seq<nat>) { forall v: nat :: XorAll(s + [v, v]) == XorAll(s) }
lemma PairLemma(s: seq<nat>)
  ensures PairsCancel(s)
{
  forall v: nat ensures XorAll(s + [v, v]) == XorAll(s) {
    var t := s + [v, v];
    assert t[..|t| - 1] == s + [v];
    assert (s + [v])[..|s|] == s;
    XorTwice(XorAll(s), v);
  }
}

method TwinCompute(pp: Opt, H: str -> nat) returns (o: Out)
  ensures o.Threw_? <==> Threw(pp)
  ensures o.Result? && Refused(pp) ==> o.overall == INDETERMINATE && o.computed == [] && o.good == [] && o.bad == [] && o.dups == [] && o.flags == [U("ERC165_INDETERMINATE"), U("ERC165_MALFORMED_INPUT")]
  ensures o.Result? ==> o.claimed == Claimed(pp)
  ensures o.Result? && !Refused(pp) ==> o.good == Goods(Entries(RawSigs(pp), H)) && o.bad == Bads(Entries(RawSigs(pp), H))
  ensures o.Result? && !Refused(pp) ==> forall x :: x in o.good ==> x.Good? && Shape(x.canonical) && x.canonical == Squash(x.signature) && x.selector == Sel(H, x.canonical)
  ensures o.Result? && !Refused(pp) ==> forall i | 0 <= i < |RawSigs(pp)| :: var v := RawSigs(pp)[i]; v.JStr? && |Trim(v.s)| > 0 && Shape(Squash(Trim(v.s))) ==> Good(Trim(v.s), Squash(Trim(v.s)), Sel(H, Squash(Trim(v.s)))) in o.good
  ensures o.Result? && !Refused(pp) ==> |o.good| + |o.bad| == |RawSigs(pp)|
  ensures o.Result? ==> (o.computed == [] <==> |o.good| == 0)
  ensures o.Result? && |o.good| > 0 ==> o.computed == Hex8(XorAll(Sels(o.good))) && PairsCancel(Sels(o.good))
  ensures o.Result? && !Refused(pp) ==> forall x :: x in o.dups <==> Count(Canons(o.good), x) > 1
  ensures o.Result? ==> forall i, j | 0 <= i < j < |o.dups| :: o.dups[i] != o.dups[j]
  ensures o.Result? && !Refused(pp) ==> o.format == (if |o.good| == 0 then INDETERMINATE else if |o.bad| == 0 then CONSISTENT else INCONSISTENT)
  ensures o.Result? && !Refused(pp) ==> (o.claim == CONSISTENT <==> o.claimed != [] && o.computed == o.claimed)
  ensures o.Result? && !Refused(pp) ==> (o.claim == INDETERMINATE <==> o.claimed == [] || o.computed == [])
  ensures o.Result? && !Refused(pp) ==> (o.overall == CONSISTENT <==> o.format == CONSISTENT && o.claim == CONSISTENT)
  ensures o.Result? && !Refused(pp) ==> (o.overall == INCONSISTENT <==> o.format == INCONSISTENT || o.claim == INCONSISTENT)
  ensures o.Result? ==> o.known == (if o.computed == [] then [] else KnownName(o.computed))
  ensures o.Result? && !Refused(pp) ==> o.flags == FlagsFor(o.format, o.claim, o.known != [], |o.dups| > 0)
{
  o := Compute(pp, H);
  if o.Result? && !Refused(pp) {
    var e := Entries(RawSigs(pp), H);
    SplitOK(e);
    DupsOK(Canons(o.good));
    PairLemma(Sels(o.good));
    forall x | x in o.good
      ensures x.Good? && Shape(x.canonical) && x.canonical == Squash(x.signature) && x.selector == Sel(H, x.canonical)
    {
      var i :| 0 <= i < |e| && e[i] == x;
      assert e[i] == Classify(RawSigs(pp)[i], H);
    }
    forall i | 0 <= i < |RawSigs(pp)|
      ensures var v := RawSigs(pp)[i]; v.JStr? && |Trim(v.s)| > 0 && Shape(Squash(Trim(v.s))) ==> Good(Trim(v.s), Squash(Trim(v.s)), Sel(H, Squash(Trim(v.s)))) in o.good
    {
      assert e[i] == Classify(RawSigs(pp)[i], H) && e[i] in e;
    }
  }
}

method AssertSpec(pp: Opt, H: str -> nat)
{
  hide *;
  var o := TwinCompute(pp, H);
  assert o.Threw_? <==> Threw(pp);
  assert o.Result? && Refused(pp) ==> o.overall == INDETERMINATE && o.computed == [] && o.good == [] && o.bad == [] && o.dups == [] && o.flags == [U("ERC165_INDETERMINATE"), U("ERC165_MALFORMED_INPUT")];
  assert o.Result? ==> o.claimed == Claimed(pp);
  assert o.Result? && !Refused(pp) ==> o.good == Goods(Entries(RawSigs(pp), H)) && o.bad == Bads(Entries(RawSigs(pp), H));
  assert o.Result? && !Refused(pp) ==> forall x :: x in o.good ==> x.Good? && Shape(x.canonical) && x.canonical == Squash(x.signature) && x.selector == Sel(H, x.canonical);
  assert o.Result? && !Refused(pp) ==> forall i | 0 <= i < |RawSigs(pp)| :: var v := RawSigs(pp)[i]; v.JStr? && |Trim(v.s)| > 0 && Shape(Squash(Trim(v.s))) ==> Good(Trim(v.s), Squash(Trim(v.s)), Sel(H, Squash(Trim(v.s)))) in o.good;
  assert o.Result? && !Refused(pp) ==> |o.good| + |o.bad| == |RawSigs(pp)|;
  assert o.Result? ==> (o.computed == [] <==> |o.good| == 0);
  assert o.Result? && |o.good| > 0 ==> o.computed == Hex8(XorAll(Sels(o.good))) && PairsCancel(Sels(o.good));
  assert o.Result? && !Refused(pp) ==> forall x :: x in o.dups <==> Count(Canons(o.good), x) > 1;
  assert o.Result? ==> forall i, j | 0 <= i < j < |o.dups| :: o.dups[i] != o.dups[j];
  assert o.Result? && !Refused(pp) ==> o.format == (if |o.good| == 0 then INDETERMINATE else if |o.bad| == 0 then CONSISTENT else INCONSISTENT);
  assert o.Result? && !Refused(pp) ==> (o.claim == CONSISTENT <==> o.claimed != [] && o.computed == o.claimed);
  assert o.Result? && !Refused(pp) ==> (o.claim == INDETERMINATE <==> o.claimed == [] || o.computed == []);
  assert o.Result? && !Refused(pp) ==> (o.overall == CONSISTENT <==> o.format == CONSISTENT && o.claim == CONSISTENT);
  assert o.Result? && !Refused(pp) ==> (o.overall == INCONSISTENT <==> o.format == INCONSISTENT || o.claim == INCONSISTENT);
  assert o.Result? ==> o.known == (if o.computed == [] then [] else KnownName(o.computed));
  assert o.Result? && !Refused(pp) ==> o.flags == FlagsFor(o.format, o.claim, o.known != [], |o.dups| > 0);
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Shape(U("f()")) && Shape(U("a(uint)")) && !Shape(U("f")) && !Shape(U("(a)")) && !Shape(U("1a()")) && !Shape(U("f()x")) && !Shape(U("f("))
  ensures Squash(U("a b")) == U("ab") && Hex8(0x80ac58cd) == U("0x80ac58cd") && Xor(12, 10) == 6 && XorAll([5, 3, 5]) == 3
  ensures KnownName(U("0x80ac58cd")) == U("ERC-721 (core)") && KnownName(U("0x00000000")) == []
{
  assert U("0x80ac58cd")[2] == 56 && U("0x01ffc9a7")[2] == 48 && U("0x5b5e139f")[2] == 53 && U("0x780e9d63")[2] == 55;
  assert U("0x00000000")[2] == 48 && U("0x00000000")[3] == 48 && U("0x01ffc9a7")[3] == 49 && U("0x0e89341c")[3] == 101;
  assert U("0x80ac58cd")[2] == 56 && U("0xd9b67a26")[2] == 100 && U("0x2a55205a")[2] == 50;
  assert U("f()") == [102, 40, 41];
  assert U("a(uint)") == [97, 40, 117, 105, 110, 116, 41];
  assert U("f") == [102];
  assert U("(a)") == [40, 97, 41];
  assert U("1a()") == [49, 97, 40, 41];
  assert U("f()x") == [102, 40, 41, 120];
  assert U("f(") == [102, 40];
  assert U("a b") == [97, 32, 98] && U("ab") == [97, 98];
  assert IdRun(U("f()")) == 1;
  assert IdRun(U("a(uint)")) == 1;
  assert IdRun(U("f")) == 1;
  assert IdRun(U("f()x")) == 1;
  assert IdRun(U("f(")) == 1;
  assert Xor(1, 1) == 0 && Xor(3, 2) == 1 && Xor(6, 5) == 3 && Xor(0, 5) == 5 && Xor(5, 3) == 6 && Xor(6, 5) == 3;
  assert [5, 3, 5][..2] == [5, 3] && [5, 3][..1] == [5];
  assert XorAll([5]) == 5;
}
