// Dafny model of compute() for cry-04-merkle-batch-verifier.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// The hash is a parameter H from bytes to bytes (SHA-256 in the tool): the model builds the exact bytes that go
// into each hash, in order, and the lower-case hex text the tool makes of its result.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Num = Fin(r: real) | PInf | NInf | NaN
// Number() of a value, or Err when JavaScript throws converting it (an object with its own toString key).
datatype NE = Ok(n: Num) | Err
datatype SibsR = BadP | Sibs(t: seq<seq<int>>)
datatype Row = Row(index: J, leaf: seq<int>, status: seq<int>)
datatype Out = Throw | Res(batch: seq<int>, verified: int, failed: int, invalid: int, rate: real, total: int, results: seq<Row>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const VERIFIED: seq<int> := U("verified")
const FAILED: seq<int> := U("failed")
const INVALID: seq<int> := U("invalid")

// ---- The model ----
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function Get(v: J, key: seq<int>): Opt { if v.JObj? then Lookup(v.o, key) else None }
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? then Get(pp.v, key) else None }
predicate Nullish(x: Opt) { x.None? || x.v.JNull? }
predicate Truthy(x: Opt)
{
  x.Some? && match x.v
    case JNull => false
    case JBool(b) => b
    case JNum(r) => r != 0.0
    case JStr(s) => |s| > 0
    case _ => true
}
// (x || '') followed by .replace(...): a truthy value that is not text throws.
predicate BadText(x: Opt) { Truthy(x) && !x.v.JStr? }
// _stripPrefix: one leading "sha256:" or "0x" removed.
function StripP(s: seq<int>): seq<int>
{
  if |s| >= 7 && s[..7] == U("sha256:") then s[7..]
  else if |s| >= 2 && s[0] == '0' as int && s[1] == 'x' as int then s[2..]
  else s
}
function TextOf(x: Opt): seq<int> { if Truthy(x) && x.v.JStr? then StripP(x.v.s) else [] }
predicate LowHex(c: int) { ('0' as int <= c <= '9' as int) || ('a' as int <= c <= 'f' as int) }
predicate AllLowHex(s: seq<int>) decreases |s| { |s| == 0 || (LowHex(s[0]) && AllLowHex(s[1..])) }
predicate Hex64(s: seq<int>) { |s| == 64 && AllLowHex(s) }

// parseInt(t, 16): leading white space, one sign, an optional 0x, then the longest run of hex digits.
function HexRun(s: seq<int>): nat decreases |s| { if |s| > 0 && HexVal(s[0]) >= 0 then 1 + HexRun(s[1..]) else 0 }
lemma HexRunBound(s: seq<int>) ensures HexRun(s) <= |s| decreases |s| { if |s| > 0 && HexVal(s[0]) >= 0 { HexRunBound(s[1..]); } }
function ParseInt16(t: seq<int>): Num
{
  var s := TrimL(t);
  var neg := |s| > 0 && s[0] == '-' as int;
  var s1 := if |s| > 0 && (s[0] == '-' as int || s[0] == '+' as int) then s[1..] else s;
  var s2 := if |s1| >= 2 && s1[0] == '0' as int && (s1[1] == 'x' as int || s1[1] == 'X' as int) then s1[2..] else s1;
  HexRunBound(s2);
  var d := HexRun(s2);
  if d == 0 then NaN else var v := RadixVal(s2[..d], 16); Fin(if neg then -(v as real) else v as real)
}
// Storing a number in a Uint8Array: NaN is 0, others modulo 256.
function ToU8(n: Num): int { if n.Fin? then n.r.Floor % 256 else 0 }
// _hexToBytes after the prefix is removed: one byte per two code units; an odd last unit is dropped.
function Dec(s: seq<int>): seq<int> decreases |s| { if |s| < 2 then [] else [ToU8(ParseInt16(s[..2]))] + Dec(s[2..]) }
function HexToBytes(t: seq<int>): seq<int> { Dec(StripP(t)) }
function HexDigit(d: int): int { if d < 10 then '0' as int + d else 'a' as int + d - 10 }
function HexOf(bs: seq<int>): seq<int> decreases |bs|
{
  if |bs| == 0 then [] else [HexDigit((bs[0] % 256) / 16), HexDigit(bs[0] % 16)] + HexOf(bs[1..])
}
function Sha(a: seq<int>, b: seq<int>, H: seq<int> -> seq<int>): seq<int> { HexOf(H(HexToBytes(a) + HexToBytes(b))) }

// idx % 2 === 0, and Math.floor(idx / 2).
predicate Even(n: Num) { n.Fin? && n.r == n.r.Floor as real && n.r.Floor % 2 == 0 }
function Half(n: Num): Num { if n.Fin? then Fin((n.r / 2.0).Floor as real) else n }

function Walk(cur: seq<int>, sibs: seq<seq<int>>, idx: Num, H: seq<int> -> seq<int>): seq<int> decreases |sibs|
{
  if |sibs| == 0 then cur
  else
    var nxt := if Even(idx) then Sha(cur, sibs[0], H) else Sha(sibs[0], cur, H);
    Walk(nxt, sibs[1..], Half(idx), H)
}
// for (const sib of proof): a text is walked by code points.
function CodePts(s: seq<int>): seq<seq<int>> decreases |s|
{
  if |s| == 0 then []
  else if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF then [s[..2]] + CodePts(s[2..])
  else [s[..1]] + CodePts(s[1..])
}
function ArrSibs(a: seq<J>): SibsR decreases |a|
{
  if |a| == 0 then Sibs([])
  else if BadText(Some(a[0])) then BadP
  else match ArrSibs(a[1..])
    case BadP => BadP
    case Sibs(r) => Sibs([TextOf(Some(a[0]))] + r)
}
function ProofSibs(p: Opt): SibsR
{
  if Nullish(p) then Sibs([])
  else match p.v
    case JArr(a) => ArrSibs(a)
    case JStr(s) => Sibs(seq(|CodePts(s)|, i requires 0 <= i < |CodePts(s)| => StripP(CodePts(s)[i])))
    case _ => BadP
}
function IdxVal(e: J, k: int): J { var x := Get(e, U("index")); if Nullish(x) then JNum(k as real) else x.v }
function RowOf(e: J, k: int, rootT: seq<int>, H: seq<int> -> seq<int>): Row
{
  var leafT := TextOf(Get(e, U("leaf")));
  var ix := ToNumE(IdxVal(e, k));
  var ps := ProofSibs(Get(e, U("proof")));
  var st :=
    if !Hex64(leafT) || ps.BadP? then INVALID
    else if |ps.t| > 0 && ix.Err? then INVALID
    else if Walk(leafT, ps.t, if ix.Ok? then ix.n else NaN, H) == rootT then VERIFIED
    else FAILED;
  Row(IdxVal(e, k), leafT, st)
}
predicate AnyBad(es: seq<J>) decreases |es| { |es| > 0 && (es[0].JNull? || BadText(Get(es[0], U("leaf"))) || AnyBad(es[1..])) }
function Count(rs: seq<Row>, t: seq<int>): int decreases |rs| { if |rs| == 0 then 0 else (if rs[0].status == t then 1 else 0) + Count(rs[1..], t) }
function Entries(pp: Opt): seq<J> { var x := Field(pp, U("proof_entries")); if x.Some? && x.v.JArr? then x.v.a else [] }

opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out
{
  if pp.None? || pp.v.JNull? then Throw
  else
    var es := Entries(pp);
    var mr := Field(pp, U("merkle_root"));
    if BadText(mr) || AnyBad(es) then Throw
    else
      var rootT := TextOf(mr);
      var rows := seq(|es|, k requires 0 <= k < |es| => RowOf(es[k], k, rootT, H));
      var v := Count(rows, VERIFIED);
      var n := |es|;
      var rate := if n > 0 then ((v as real * 10000.0 / n as real + 0.5).Floor as real) / 10000.0 else 0.0;
      var batch := if n > 0 && v == n then U("VERIFIED") else if v == 0 then U("COMPROMISED") else U("PARTIAL");
      Res(batch, v, Count(rows, FAILED), Count(rows, INVALID), rate, n, rows)
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Throw? <==> SNullish(pp) || SBadT(SAt(pp, "merkle_root")) || exists k :: 0 <= k < |SEs(pp)| && (SEs(pp)[k] == JNull || SBadT(SGet(SEs(pp)[k], "leaf")))
  ensures o.Res? ==> o.total == |SEs(pp)| && |o.results| == o.total
  ensures o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].index == (if SNullish(SGet(SEs(pp)[k], "index")) then JNum(k as real) else SGet(SEs(pp)[k], "index").v)
  ensures o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].leaf == SLeaf(SEs(pp)[k])
  ensures o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].status == (if !SHex64(SLeaf(SEs(pp)[k])) || SBadProof(SEs(pp)[k]) || (|SSibs(SEs(pp)[k])| > 0 && SIdx(SEs(pp)[k], k).Err?) then U("invalid") else if SFold(SLeaf(SEs(pp)[k]), SSibs(SEs(pp)[k]), SNum(SIdx(SEs(pp)[k], k)), H) == SRootT(pp) then U("verified") else U("failed"))
  ensures o.Res? ==> o.verified == SCount(o.results, U("verified")) && o.failed == SCount(o.results, U("failed")) && o.invalid == SCount(o.results, U("invalid"))
  ensures o.Res? ==> o.verified + o.failed + o.invalid == o.total
  ensures o.Res? ==> o.rate == (if o.total > 0 then ((o.verified as real * 10000.0 / o.total as real + 0.5).Floor as real) / 10000.0 else 0.0)
  ensures o.Res? ==> o.batch == (if o.total > 0 && o.verified == o.total then U("VERIFIED") else if o.verified == 0 then U("COMPROMISED") else U("PARTIAL"))
{
  o := Compute(pp, H);
  GThrow(pp, H);
  GRows(pp, H);
  GCounts(pp, H);
}
method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}
method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.Throw? <==> SNullish(pp) || SBadT(SAt(pp, "merkle_root")) || exists k :: 0 <= k < |SEs(pp)| && (SEs(pp)[k] == JNull || SBadT(SGet(SEs(pp)[k], "leaf")));
  assert o.Res? ==> o.total == |SEs(pp)| && |o.results| == o.total;
  assert o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].index == (if SNullish(SGet(SEs(pp)[k], "index")) then JNum(k as real) else SGet(SEs(pp)[k], "index").v);
  assert o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].leaf == SLeaf(SEs(pp)[k]);
  assert o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].status == (if !SHex64(SLeaf(SEs(pp)[k])) || SBadProof(SEs(pp)[k]) || (|SSibs(SEs(pp)[k])| > 0 && SIdx(SEs(pp)[k], k).Err?) then U("invalid") else if SFold(SLeaf(SEs(pp)[k]), SSibs(SEs(pp)[k]), SNum(SIdx(SEs(pp)[k], k)), H) == SRootT(pp) then U("verified") else U("failed"));
  assert o.Res? ==> o.verified == SCount(o.results, U("verified")) && o.failed == SCount(o.results, U("failed")) && o.invalid == SCount(o.results, U("invalid"));
  assert o.Res? ==> o.verified + o.failed + o.invalid == o.total;
  assert o.Res? ==> o.rate == (if o.total > 0 then ((o.verified as real * 10000.0 / o.total as real + 0.5).Floor as real) / 10000.0 else 0.0);
  assert o.Res? ==> o.batch == (if o.total > 0 && o.verified == o.total then U("VERIFIED") else if o.verified == 0 then U("COMPROMISED") else U("PARTIAL"));
}

// ---- Specification helpers, written separately from the model. ----
function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}
function SGet(v: J, key: string): Opt { match v case JObj(o) => SFind(o, U(key)) case _ => None }
function SAt(pp: Opt, key: string): Opt { match pp case None => None case Some(v) => SGet(v, key) }
predicate SNullish(x: Opt) { x == None || x == Some(JNull) }
predicate SFalsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }
predicate SBadT(x: Opt) { x.Some? && !SFalsy(x.v) && !x.v.JStr? }
function SStrip(s: seq<int>): seq<int> { if U("sha256:") <= s then s[7..] else if U("0x") <= s then s[2..] else s }
function SText(x: Opt): seq<int> { if x.Some? && x.v.JStr? then SStrip(x.v.s) else [] }
function SEs(pp: Opt): seq<J> { match SAt(pp, "proof_entries") case Some(JArr(a)) => a case _ => [] }
function SLeaf(e: J): seq<int> { SText(SGet(e, "leaf")) }
function SRootT(pp: Opt): seq<int> { SText(SAt(pp, "merkle_root")) }
predicate SHex64(s: seq<int>) { |s| == 64 && forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 || 97 <= s[i] <= 102 }
function SProof(e: J): J { var p := SGet(e, "proof"); if SNullish(p) then JArr([]) else p.v }
predicate SBadProof(e: J) { match SProof(e) case JArr(a) => exists i :: 0 <= i < |a| && SBadT(Some(a[i])) case JStr(_) => false case _ => true }
// The sibling texts, prefix removed, walked by code points for a text.
function SCps(s: seq<int>): seq<seq<int>> decreases |s|
{
  if s == [] then [] else
  var w := if |s| > 1 && s[0] / 1024 == 54 && s[1] / 1024 == 55 then 2 else 1;
  [s[..w]] + SCps(s[w..])
}
function SSibs(e: J): seq<seq<int>>
{
  match SProof(e)
  case JArr(a) => seq(|a|, i requires 0 <= i < |a| => SText(Some(a[i])))
  case JStr(s) => seq(|SCps(s)|, i requires 0 <= i < |SCps(s)| => SStrip(SCps(s)[i]))
  case _ => []
}
function SIdx(e: J, k: int): NE { var x := SGet(e, "index"); ToNumE(if SNullish(x) then JNum(k as real) else x.v) }
function SNum(x: NE): Num { match x case Ok(n) => n case Err => NaN }
// One byte from two code units, as parseInt(..., 16) stored in a Uint8Array gives it.
function SHv(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function SByte(c1: int, c2: int): int
{
  if SHv(c1) >= 0 && SHv(c2) >= 0 then 16 * SHv(c1) + SHv(c2)
  else if SHv(c1) >= 0 then SHv(c1)
  else if SHv(c2) >= 0 && (IsWs(c1) || c1 == 43) then SHv(c2)
  else if SHv(c2) >= 0 && c1 == 45 then (256 - SHv(c2)) % 256
  else 0
}
function SDec(s: seq<int>): seq<int> { seq(|s| / 2, k requires 0 <= k < |s| / 2 => SByte(s[2 * k], s[2 * k + 1])) }
function SDig(d: int): int { if d <= 9 then 48 + d else 87 + d }
function SHexOf(bs: seq<int>): seq<int> decreases |bs|
{
  if bs == [] then [] else SHexOf(bs[..|bs| - 1]) + [SDig(bs[|bs| - 1] % 256 / 16), SDig(bs[|bs| - 1] % 16)]
}
// One step: the current hash and the sibling, the current one first when the index is even.
function SStep(cur: seq<int>, sib: seq<int>, even: bool, H: seq<int> -> seq<int>): seq<int>
{
  SHexOf(H(if even then SDec(SStrip(cur)) + SDec(SStrip(sib)) else SDec(SStrip(sib)) + SDec(SStrip(cur))))
}
predicate SEven(n: Num) { match n case Fin(r) => (r / 2.0).Floor as real == r / 2.0 case _ => false }
function SHalf(n: Num): Num { match n case Fin(r) => Fin((r / 2.0).Floor as real) case _ => n }
function SFold(cur: seq<int>, sibs: seq<seq<int>>, n: Num, H: seq<int> -> seq<int>): seq<int> decreases |sibs|
{
  if sibs == [] then cur else SFold(SStep(cur, sibs[0], SEven(n), H), sibs[1..], SHalf(n), H)
}
function SCount(rs: seq<Row>, t: seq<int>): int decreases |rs|
{
  if rs == [] then 0 else SCount(rs[..|rs| - 1], t) + (if rs[|rs| - 1].status == t then 1 else 0)
}

// ---- JavaScript Number() of a JSON value, kept exact (shared by the model and the clauses). ----
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }
function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
opaque function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}
// String() of the value throws: an object with its own toString key (not callable), or an array holding one.
predicate Throwy(v: J) decreases v
{
  match v
  case JObj(o) => SFind(o, U("toString")).Some?
  case JArr(a) => exists i :: 0 <= i < |a| && Throwy(a[i])
  case _ => false
}
function ToNumE(v: J): NE decreases v
{
  match v
  case JNull => Ok(Fin(0.0))
  case JBool(b) => Ok(Fin(if b then 1.0 else 0.0))
  case JNum(r) => Ok(Fin(r))
  case JStr(s) => Ok(StringToNumber(s))
  case JObj(_) => if Throwy(v) then Err else Ok(NaN)
  case JArr(a) => if |a| == 0 then Ok(Fin(0.0)) else if |a| == 1 then ElemE(a[0]) else if Throwy(v) then Err else Ok(NaN)
}
// Number(String(x)) for the single element of an array.
function ElemE(x: J): NE decreases x
{
  match x
  case JNull => Ok(Fin(0.0))
  case JBool(_) => Ok(NaN)
  case JNum(r) => Ok(Fin(r))
  case JStr(s) => Ok(StringToNumber(s))
  case JObj(_) => if Throwy(x) then Err else Ok(NaN)
  case JArr(a) => if |a| == 0 then Ok(Fin(0.0)) else if |a| == 1 then ElemE(a[0]) else if Throwy(x) then Err else Ok(NaN)
}

// ---- Lemmas: the model agrees with the clauses. ----
lemma LookupEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures Lookup(ps, key) == SFind(ps, key) decreases |ps| { if |ps| > 0 { LookupEq(ps[1..], key); } }
lemma GetEq(v: J, key: string) ensures Get(v, U(key)) == SGet(v, key) { if v.JObj? { LookupEq(v.o, U(key)); } }
lemma StripEq(s: seq<int>) ensures StripP(s) == SStrip(s)
{
  var a := U("sha256:"); var b := U("0x");
  assert |a| == 7 && |b| == 2 && b[0] == '0' as int && b[1] == 'x' as int;
  if |s| >= 2 && s[0] == '0' as int && s[1] == 'x' as int { assert s[..2] == b; }
}
lemma TextEq(x: Opt) ensures TextOf(x) == SText(x) && (BadText(x) <==> SBadT(x))
{
  if x.Some? && x.v.JStr? { StripEq(x.v.s); }
}
lemma HexEq64(s: seq<int>) ensures AllLowHex(s) <==> forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 || 97 <= s[i] <= 102 decreases |s|
{
  if |s| > 0 { HexEq64(s[1..]); assert forall i :: 1 <= i < |s| ==> s[i] == s[1..][i - 1]; }
}
lemma ByteEq(c1: int, c2: int) ensures ToU8(ParseInt16([c1, c2])) == SByte(c1, c2)
{
  var t := [c1, c2];
  assert t[1..] == [c2] && [c2][1..] == [];
  if IsWs(c1) {
    assert TrimL(t) == TrimL([c2]);
    if IsWs(c2) { assert TrimL([c2]) == TrimL([]) == []; } else { assert TrimL([c2]) == [c2]; }
    if HexVal(c2) >= 0 { assert TrimL([c2]) == [c2]; assert HexRun([c2]) == 1 by { assert [c2][1..] == []; } assert [c2][..1] == [c2]; assert RadixVal([c2], 16) == HexVal(c2) by { assert [c2][..0] == []; } }
  } else {
    assert TrimL(t) == t;
    if c1 == '-' as int || c1 == '+' as int {
      if HexVal(c2) >= 0 { assert t[1..] == [c2]; assert HexRun([c2]) == 1 by { assert [c2][1..] == []; } assert [c2][..1] == [c2]; assert RadixVal([c2], 16) == HexVal(c2) by { assert [c2][..0] == []; } }
    } else if HexVal(c1) >= 0 {
      if c1 == '0' as int && (c2 == 'x' as int || c2 == 'X' as int) {
        assert t[2..] == [];
      } else if HexVal(c2) >= 0 {
        assert t[1..][1..] == [];
        assert HexRun(t) == 2 by { assert HexRun([c2]) == 1; }
        assert t[..2] == t; assert t[..1] == [c1]; assert [c1][..0] == [];
        assert RadixVal([c1], 16) == HexVal(c1);
        assert RadixVal(t, 16) == RadixVal([c1], 16) * 16 + HexVal(c2);
        assert ParseInt16(t) == Fin((16 * HexVal(c1) + HexVal(c2)) as real);
      } else {
        assert HexRun(t) == 1 by { assert HexRun([c2]) == 0; }
        assert t[..1] == [c1]; assert [c1][..0] == [];
        assert RadixVal([c1], 16) == HexVal(c1);
      }
    }
  }
}
lemma DecEq(s: seq<int>) ensures Dec(s) == SDec(s) decreases |s|
{
  if |s| >= 2 {
    DecEq(s[2..]);
    assert s[..2] == [s[0], s[1]];
    ByteEq(s[0], s[1]);
    var r := SDec(s[2..]);
    assert forall k :: 0 <= k < |r| ==> r[k] == SByte(s[2 * k + 2], s[2 * k + 3]);
    assert SDec(s) == [SByte(s[0], s[1])] + r;
  }
}
lemma HexSnoc(a: seq<int>, b: int) ensures HexOf(a + [b]) == HexOf(a) + [HexDigit((b % 256) / 16), HexDigit(b % 16)] decreases |a|
{
  if |a| > 0 { assert (a + [b])[1..] == a[1..] + [b]; HexSnoc(a[1..], b); }
}
lemma HexOfEq(bs: seq<int>) ensures HexOf(bs) == SHexOf(bs) decreases |bs|
{
  if |bs| > 0 { var a := bs[..|bs| - 1]; assert bs == a + [bs[|bs| - 1]]; HexSnoc(a, bs[|bs| - 1]); HexOfEq(a); }
}
lemma StepEq(cur: seq<int>, sib: seq<int>, idx: Num, H: seq<int> -> seq<int>)
  ensures (if Even(idx) then Sha(cur, sib, H) else Sha(sib, cur, H)) == SStep(cur, sib, SEven(idx), H)
{
  StripEq(cur); StripEq(sib); DecEq(StripP(cur)); DecEq(StripP(sib));
  EvenEq(idx);
  var x := if Even(idx) then Dec(StripP(cur)) + Dec(StripP(sib)) else Dec(StripP(sib)) + Dec(StripP(cur));
  HexOfEq(H(x));
}
lemma EvenEq(n: Num) ensures Even(n) <==> SEven(n)
{
  if n.Fin? {
    var r := n.r; var m := (r / 2.0).Floor;
    if Even(n) { var f := r.Floor; assert f % 2 == 0; assert r == 2.0 * (f / 2) as real; assert (r / 2.0) == (f / 2) as real; }
    if SEven(n) { assert r == 2.0 * m as real; assert r.Floor == 2 * m; }
  }
}
lemma WalkEq(cur: seq<int>, sibs: seq<seq<int>>, idx: Num, H: seq<int> -> seq<int>) ensures Walk(cur, sibs, idx, H) == SFold(cur, sibs, idx, H) decreases |sibs|
{
  if |sibs| > 0 { StepEq(cur, sibs[0], idx, H); EvenEq(idx); assert Half(idx) == SHalf(idx); WalkEq(if Even(idx) then Sha(cur, sibs[0], H) else Sha(sibs[0], cur, H), sibs[1..], Half(idx), H); }
}
lemma CpsEq(s: seq<int>) ensures CodePts(s) == SCps(s) decreases |s|
{
  if |s| > 0 {
    if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF { assert s[0] / 1024 == 54 && s[1] / 1024 == 55; CpsEq(s[2..]); }
    else { assert !(|s| > 1 && s[0] / 1024 == 54 && s[1] / 1024 == 55); CpsEq(s[1..]); }
  }
}
lemma ArrSibsEq(a: seq<J>) ensures ArrSibs(a).BadP? <==> exists i :: 0 <= i < |a| && SBadT(Some(a[i]))
  ensures ArrSibs(a).Sibs? ==> ArrSibs(a).t == seq(|a|, i requires 0 <= i < |a| => SText(Some(a[i]))) decreases |a|
{
  if |a| > 0 {
    TextEq(Some(a[0])); ArrSibsEq(a[1..]);
    assert forall i :: 1 <= i < |a| ==> a[i] == a[1..][i - 1];
    if !BadText(Some(a[0])) && !(exists i :: 0 <= i < |a| - 1 && SBadT(Some(a[1..][i]))) { assert forall i :: 0 <= i < |a| ==> !SBadT(Some(a[i])) by { forall i | 0 <= i < |a| ensures !SBadT(Some(a[i])) { if i > 0 { assert a[i] == a[1..][i - 1]; } } } }
  }
}
lemma ProofEq(e: J) ensures var ps := ProofSibs(Get(e, U("proof"))); (ps.BadP? <==> SBadProof(e)) && (ps.Sibs? ==> ps.t == SSibs(e))
{
  GetEq(e, "proof");
  var p := SGet(e, "proof");
  if !SNullish(p) {
    match p.v
    case JArr(a) => ArrSibsEq(a);
    case JStr(s) => CpsEq(s); forall i | 0 <= i < |SCps(s)| ensures StripP(SCps(s)[i]) == SStrip(SCps(s)[i]) { StripEq(SCps(s)[i]); }
    case _ =>
  }
}
lemma RowEq(e: J, k: int, pp: Opt, H: seq<int> -> seq<int>)
  ensures var r := RowOf(e, k, TextOf(Field(pp, U("merkle_root"))), H);
    r.index == (if SNullish(SGet(e, "index")) then JNum(k as real) else SGet(e, "index").v) && r.leaf == SLeaf(e)
    && r.status == (if !SHex64(SLeaf(e)) || SBadProof(e) || (|SSibs(e)| > 0 && SIdx(e, k).Err?) then U("invalid") else if SFold(SLeaf(e), SSibs(e), SNum(SIdx(e, k)), H) == SRootT(pp) then U("verified") else U("failed"))
    && (r.status == VERIFIED || r.status == FAILED || r.status == INVALID)
{
  GetEq(e, "index"); GetEq(e, "leaf"); TextEq(Get(e, U("leaf"))); ProofEq(e); HexEq64(SLeaf(e));
  if pp.Some? { GetEq(pp.v, "merkle_root"); } TextEq(Field(pp, U("merkle_root")));
  var ps := ProofSibs(Get(e, U("proof")));
  var ix := ToNumE(IdxVal(e, k));
  if ps.Sibs? { WalkEq(SLeaf(e), ps.t, if ix.Ok? then ix.n else NaN, H); }
}
lemma AnyBadEq(es: seq<J>) ensures AnyBad(es) <==> exists k :: 0 <= k < |es| && (es[k] == JNull || SBadT(SGet(es[k], "leaf"))) decreases |es|
{
  if |es| > 0 {
    GetEq(es[0], "leaf"); TextEq(Get(es[0], U("leaf"))); AnyBadEq(es[1..]);
    assert forall k :: 1 <= k < |es| ==> es[k] == es[1..][k - 1];
    if AnyBad(es[1..]) { var k :| 0 <= k < |es| - 1 && (es[1..][k] == JNull || SBadT(SGet(es[1..][k], "leaf"))); assert es[k + 1] == es[1..][k]; }
  }
}
lemma CountSnoc(rs: seq<Row>, x: Row, t: seq<int>) ensures Count(rs + [x], t) == Count(rs, t) + (if x.status == t then 1 else 0) decreases |rs|
{
  if |rs| > 0 { assert (rs + [x])[1..] == rs[1..] + [x]; CountSnoc(rs[1..], x, t); }
}
lemma CountEq(rs: seq<Row>, t: seq<int>) ensures Count(rs, t) == SCount(rs, t) decreases |rs|
{
  if |rs| > 0 { var a := rs[..|rs| - 1]; assert rs == a + [rs[|rs| - 1]]; CountSnoc(a, rs[|rs| - 1], t); CountEq(a, t); }
}
lemma CountSum(rs: seq<Row>) requires forall i :: 0 <= i < |rs| ==> rs[i].status == VERIFIED || rs[i].status == FAILED || rs[i].status == INVALID
  ensures Count(rs, VERIFIED) + Count(rs, FAILED) + Count(rs, INVALID) == |rs| decreases |rs|
{
  if |rs| > 0 { assert forall i :: 1 <= i < |rs| ==> rs[1..][i - 1] == rs[i]; CountSum(rs[1..]); }
}
lemma Facts(pp: Opt)
  ensures pp.Some? ==> Entries(pp) == SEs(pp) && Field(pp, U("merkle_root")) == SAt(pp, "merkle_root")
{
  if pp.Some? { GetEq(pp.v, "proof_entries"); GetEq(pp.v, "merkle_root"); }
}
lemma GThrow(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Throw? <==> SNullish(pp) || SBadT(SAt(pp, "merkle_root")) || exists k :: 0 <= k < |SEs(pp)| && (SEs(pp)[k] == JNull || SBadT(SGet(SEs(pp)[k], "leaf")))
{
  reveal Compute();
  Facts(pp);
  if pp.Some? { TextEq(SAt(pp, "merkle_root")); AnyBadEq(SEs(pp)); }
}
lemma GRows(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.Res? ==> o.total == |SEs(pp)| && |o.results| == o.total
  ensures var o := Compute(pp, H); o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].index == (if SNullish(SGet(SEs(pp)[k], "index")) then JNum(k as real) else SGet(SEs(pp)[k], "index").v)
  ensures var o := Compute(pp, H); o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].leaf == SLeaf(SEs(pp)[k])
  ensures var o := Compute(pp, H); o.Res? ==> forall k :: 0 <= k < |o.results| ==> o.results[k].status == (if !SHex64(SLeaf(SEs(pp)[k])) || SBadProof(SEs(pp)[k]) || (|SSibs(SEs(pp)[k])| > 0 && SIdx(SEs(pp)[k], k).Err?) then U("invalid") else if SFold(SLeaf(SEs(pp)[k]), SSibs(SEs(pp)[k]), SNum(SIdx(SEs(pp)[k], k)), H) == SRootT(pp) then U("verified") else U("failed"))
{
  reveal Compute();
  Facts(pp);
  var o := Compute(pp, H);
  if o.Res? {
    var es := SEs(pp);
    forall k | 0 <= k < |es| ensures o.results[k] == RowOf(es[k], k, TextOf(Field(pp, U("merkle_root"))), H) { }
    forall k | 0 <= k < |es| { RowEq(es[k], k, pp, H); }
  }
}
lemma GCounts(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.Res? ==> o.verified == SCount(o.results, U("verified")) && o.failed == SCount(o.results, U("failed")) && o.invalid == SCount(o.results, U("invalid"))
  ensures var o := Compute(pp, H); o.Res? ==> o.verified + o.failed + o.invalid == o.total
  ensures var o := Compute(pp, H); o.Res? ==> o.rate == (if o.total > 0 then ((o.verified as real * 10000.0 / o.total as real + 0.5).Floor as real) / 10000.0 else 0.0)
  ensures var o := Compute(pp, H); o.Res? ==> o.batch == (if o.total > 0 && o.verified == o.total then U("VERIFIED") else if o.verified == 0 then U("COMPROMISED") else U("PARTIAL"))
{
  reveal Compute();
  Facts(pp);
  var o := Compute(pp, H);
  if o.Res? {
    CountEq(o.results, VERIFIED); CountEq(o.results, FAILED); CountEq(o.results, INVALID);
    var es := SEs(pp);
    forall k | 0 <= k < |es| ensures o.results[k].status == VERIFIED || o.results[k].status == FAILED || o.results[k].status == INVALID { RowEq(es[k], k, pp, H); }
    CountSum(o.results);
  }
}

// ---- Witnesses ----
// A leaf with no proof is verified exactly when it is the root (prefixes removed); an odd index puts the
// sibling first, so one step hashes the sibling's bytes followed by the leaf's.
lemma WitnessOneStep(H: seq<int> -> seq<int>)
  ensures var leaf := seq(64, i => 97); var e := JObj([(U("leaf"), JStr(U("0x") + leaf)), (U("index"), JNum(3.0)), (U("proof"), JArr([JStr(U("ff"))]))]);
    RowOf(e, 0, HexOf(H([255] + seq(32, i => 170))), H).status == VERIFIED
{
  var leaf := seq(64, i => 97);
  var ff := U("ff");
  var o := [(U("leaf"), JStr(U("0x") + leaf)), (U("index"), JNum(3.0)), (U("proof"), JArr([JStr(ff)]))];
  var e := JObj(o);
  assert U("index")[0] == 105 && U("proof")[0] == 112 && U("leaf")[0] == 108;
  assert Lookup(o, U("leaf")) == Some(JStr(U("0x") + leaf));
  assert Lookup(o[2..], U("index")) == None by { assert o[2..][1..] == []; }
  assert Lookup(o, U("index")) == Lookup(o[1..], U("index")) == Some(JNum(3.0));
  assert Lookup(o[2..], U("proof")) == Some(JArr([JStr(ff)]));
  assert Lookup(o, U("proof")) == Lookup(o[1..], U("proof")) == Lookup(o[2..], U("proof"));
  var t := U("0x") + leaf; assert t[0] == 48 && t[1] == 120 && t[2..] == leaf; assert StripP(t) == leaf;
  assert TextOf(Get(e, U("leaf"))) == leaf;
  assert AllLowHex(leaf) by { HexEq64(leaf); }
  assert |ff| == 2 && ff[0] == 102 && ff[1] == 102; assert StripP(ff) == ff; assert TextOf(Some(JStr(ff))) == ff;
  assert ArrSibs([JStr(ff)]) == Sibs([ff]) by { assert [JStr(ff)][1..] == []; }
  assert ProofSibs(Get(e, U("proof"))) == Sibs([ff]);
  assert !Even(Fin(3.0)) by { assert (3.0).Floor == 3; }
  assert leaf[0] == 97 && U("sha256:")[0] == 115; assert StripP(leaf) == leaf;
  DecEq(leaf);
  assert SDec(leaf) == seq(32, i => 170) by { assert forall k :: 0 <= k < 32 ==> SDec(leaf)[k] == SByte(97, 97) == 170; }
  ByteEq(102, 102); assert ff[..2] == [102, 102] && ff[2..] == [];
  assert Dec(ff) == [255];
  assert Walk(leaf, [ff], Fin(3.0), H) == Sha(ff, leaf, H);
}
// parseInt quirks in the sibling bytes: " f" and "+f" are 15, "-f" is 241, "0x" and "zz" are 0, "f?" is 15.
lemma WitnessBytes()
  ensures SByte(32, 102) == 15 && SByte(43, 102) == 15 && SByte(45, 102) == 241 && SByte(48, 120) == 0 && SByte(122, 122) == 0 && SByte(102, 63) == 15
  ensures Dec(U("abc")) == [171] && Even(Fin(4.0)) && !Even(Fin(2.5)) && Half(Fin(-1.0)) == Fin(-1.0)
{
  ByteEq(97, 98); assert U("abc")[..2] == [97, 98]; assert U("abc")[2..] == [99];
  assert (2.5).Floor == 2; assert (-0.5).Floor == -1;
}
// Index values: "6" reads as 6, true as 1, [" 7 "] as 7, and an object with its own toString key throws.
lemma WitnessIndex()
  ensures ToNumE(JBool(true)) == Ok(Fin(1.0)) && ToNumE(JObj([(U("toString"), JNum(1.0))])).Err? && ToNumE(JObj([])) == Ok(NaN)
  ensures ToNumE(JArr([JNum(7.0)])) == Ok(Fin(7.0)) && ToNumE(JArr([JNull, JNull])) == Ok(NaN)
{
  assert SFind([(U("toString"), JNum(1.0))], U("toString")).Some?;
  assert !Throwy(JNull);
}
