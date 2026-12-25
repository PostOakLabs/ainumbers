// Dafny model of compute() for art-280-reserve-proof-verifier.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact: Number() of a JSON value is kept exact (a decimal text is not rounded to a double);
// a value at or beyond the double range becomes Infinity and one below half the smallest double becomes 0.
// The hash is a parameter H from text to hex text: the model builds the exact text that goes into it.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MStr = Null | S(t: seq<int>)
datatype Node = Node(hash: seq<int>, sum: Num)
datatype MNode = NoNode | NodeV(nd: Node)
// One step of a path: String(hash ?? ''), Number(sum ?? 0), and whether the sibling is on the left.
datatype Step = Step(hash: seq<int>, sum: Num, left: bool)
datatype MNum = NoNum | N(n: Num)
datatype Por = NoPor | Por(rid: J, stale: Num, maxs: Num, isStale: bool, dev: MNum, bound: J, breach: bool)
datatype Comp = Comp(composed: bool, source: J, note: seq<int>)
datatype Out =
  | Throws
  | Out(det: seq<int>, exchange: J, incl: bool, rootMatch: bool, sumOk: bool, leafHash: seq<int>, croot: MNode, droot: Node,
        serr: MStr, por: Por, comp: Comp, notProven: seq<(seq<int>, seq<int>)>, reg: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const NOTE_ON: seq<int> := U("Composed with an on-chain storage-proof result (VR-1 State-Proof Verifier).")
const NOTE_OFF: seq<int> := U("Composition hook stubbed, no on-chain storage-proof result supplied (VR-1 composes here once available); the inclusion result above is self-contained and does not depend on this.")
const NOT_PROVEN: seq<(seq<int>, seq<int>)> := [
  (U("Total liabilities completeness"), U("Only the audited customer set is provable from a single-leaf inclusion proof. An issuer could omit accounts from the tree entirely and this proof cannot detect the omission.")),
  (U("Off-balance-sheet encumbrances"), U("Pledges, rehypothecation, or liens against reserve assets are not visible in a Merkle-sum inclusion proof.")),
  (U("Continuous solvency"), U("This is a point-in-time snapshot at attestation time, not a continuous or real-time solvency guarantee.")),
  (U("PCAOB audit opinion"), U("This tool performs no audit and carries no PCAOB or other audit-firm opinion; it is a cryptographic inclusion check only."))]
const REG: seq<int> := U("Voluntary Merkle-sum PoR attestation (Summa report structure) + Chainlink PoR/NAVLink round data; not a GENIUS Act §4 filing (see art-275) and not a PCAOB audit.")

// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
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

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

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

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}

function Add(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fin(x + y)
}

// Number::toString for a finite double x given exactly: the shortest decimal that rounds back to x (closest, then even),
// written as JavaScript writes it (plain up to 21 digits, "0.000001" down to 1e-6, else exponent form).
function Pw(b: real, n: nat): real decreases n
{
  if n == 0 then 1.0 else if n % 2 == 0 then (var h := Pw(b, n / 2); h * h) else b * Pw(b, n - 1)
}
function Inv(x: real): real
{
  if x == 0.0 then 0.0 else 1.0 / x
}
function PB(b: real, e: int): real
{
  if e >= 0 then Pw(b, e) else Inv(Pw(b, -e))
}
function BS(x: real, b: real, lo: int, hi: int): int decreases hi - lo
{
  if hi - lo <= 1 then lo else (var m := (lo + hi) / 2; if PB(b, m) <= x then BS(x, b, m, hi) else BS(x, b, lo, m))
}
function DecStr(n: nat): seq<int> ensures |DecStr(n)| >= 1 decreases n
{
  if n < 10 then [48 + n] else DecStr(n / 10) + [48 + n % 10]
}
function Zeros(n: int): seq<int>
{
  seq(if n > 0 then n else 0, _ => 48)
}
predicate InI(v: real, lo: real, hi: real, even: bool)
{
  (lo < v && v < hi) || (even && (v == lo || v == hi))
}
function Shortest(x: real, lo: real, hi: real, even: bool, t: int, k: nat): (int, int) decreases 18 - k
{
  if k >= 18 then (0, 0)
  else
    var step := PB(10.0, t + 1 - k);
    var sl := (x * Inv(step)).Floor;
    var vlo := sl as real * step;
    var vhi := (sl + 1) as real * step;
    var inLo := InI(vlo, lo, hi, even);
    var inHi := InI(vhi, lo, hi, even);
    if !inLo && !inHi then Shortest(x, lo, hi, even, t, k + 1)
    else if inHi && (!inLo || vhi - x < x - vlo || (vhi - x == x - vlo && (sl + 1) % 2 == 0)) then
      (if (sl + 1) as real == Pw(10.0, k) then (1, t + 2) else (sl + 1, t + 1))
    else (sl, t + 1)
}
function Format(ds: seq<int>, n: int): seq<int> requires |ds| >= 1 ensures |Format(ds, n)| >= 1
{
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + [46] + ds[n..]
  else if -6 < n <= 0 then [48, 46] + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + DecStr(if e >= 0 then e else -e);
    if k <= 1 then ds + [101] + es else ds[..1] + [46] + ds[1..] + [101] + es
}
function NumPos(x: real): seq<int> requires x > 0.0
{
  var e2 := BS(x, 2.0, -1100, 1100);
  var q := if e2 - 52 > -1074 then e2 - 52 else -1074;
  var ulp := PB(2.0, q);
  var lowgap := if x == PB(2.0, e2) && e2 > -1022 then ulp / 2.0 else ulp;
  var even := (x * Inv(ulp)).Floor % 2 == 0;
  var t := BS(x, 10.0, -400, 400);
  var sn := Shortest(x, x - lowgap / 2.0, x + ulp / 2.0, even, t, 1);
  Format(DecStr(if sn.0 >= 0 then sn.0 else 0), sn.1)
}
opaque function NumText(r: real): seq<int> ensures |NumText(r)| >= 1
{
  if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r)
}

function Join(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs|
{
  if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + Join(xs[1..], sep)
}
// String(v); inside an array, null is written as empty text.
opaque function Str(v: J): seq<int> decreases v
{
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i] == JNull then [] else Str(a[i])), [44])
  case JObj(_) => U("[object Object]")
}

// ---- Members and truthiness ----
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function Mem(v: J, key: seq<int>): Opt
{
  if v.JObj? then Lookup(v.o, key) else None
}
// x?.key, and x.key on a value that is not null or undefined.
function MemO(x: Opt, key: seq<int>): Opt
{
  if x.Some? then Mem(x.v, key) else None
}
predicate Nullish(x: Opt) { x.None? || x.v == JNull }
predicate Falsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }
predicate Truthy(x: Opt) { x.Some? && !Falsy(x.v) }

// ---- Numbers ----
// 2^1024 - 2^970: from here up a value rounds to Infinity; 2^-1075 and below rounds to 0.
opaque function OVF(): real ensures OVF() > 1000000.0 { 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 }
opaque function TINY(): real ensures 0.0 < TINY() < 0.000001 { 1.0 / 404804506614621236704990693437834614099113299528284236713802716054860679135990693783920767402874248990374155728633623822779617474771586953734026799881477019843034848553132722728933815484186432682479535356945490137124014966849385397236206711298319112681620113024717539104666829230461005064372655017292012526615415482186989568.0 }
function Clamp(x: real): Num
{
  if x >= OVF() then PInf else if x <= -OVF() then NInf else if -TINY() <= x <= TINY() then Fin(0.0) else Fin(x)
}
function Fix(n: Num): Num { if n.Fin? then Clamp(n.r) else n }
// Number(x ?? 0).
function NumOr(x: Opt, d: real): Num { if Nullish(x) then Fin(d) else Fix(ToNumber(x.v)) }
function NegN(a: Num): Num { match a case Fin(x) => Fin(-x) case PInf => NInf case NInf => PInf case NaN => NaN }
function AddN(a: Num, b: Num): Num { Fix(Add(a, b)) }
function SubN(a: Num, b: Num): Num { AddN(a, NegN(b)) }
function AbsN(a: Num): Num { match a case Fin(x) => Fin(if x < 0.0 then -x else x) case NInf => PInf case other => other }
predicate GtN(a: Num, b: Num)
{
  match (a, b)
  case (Fin(x), Fin(y)) => x > y
  case (PInf, Fin(_)) => true
  case (PInf, NInf) => true
  case (Fin(_), NInf) => true
  case _ => false
}
predicate EqN(a: Num, b: Num) { a != NaN && a == b }
// Math.max(0, x).
function Max0(a: Num): Num { match a case Fin(x) => Fin(if x > 0.0 then x else 0.0) case NInf => Fin(0.0) case other => other }
// |reported - sum| / sum * 100 for sum > 0.
function DevRaw(rep: Num, sum: Num): Num
{
  match (AbsN(SubN(rep, sum)), sum)
  case (Fin(d), Fin(s)) => if s > 0.0 then Fix(Fin(d / s * 100.0)) else NaN
  case (PInf, Fin(_)) => PInf
  case _ => NaN
}
// parseFloat(x.toFixed(4)) for x >= 0: the nearest multiple of 1/10000, ties to the larger; from 10^21 up, x itself.
function Fixed4(a: Num): Num
{
  match a
  case Fin(x) => if x >= 1000000000000000000000.0 then a else Fin(((x * 10000.0 + 0.5).Floor as real) / 10000.0)
  case other => other
}
function NText(n: Num): seq<int>
{
  match n case Fin(r) => NumText(r) case PInf => U("Infinity") case NInf => U("-Infinity") case NaN => U("NaN")
}
// String(x ?? '').
function TextOr(x: Opt): seq<int> { if Nullish(x) then [] else Str(x.v) }

// ---- The proof formats ----
datatype Fmt = Fmt(path: seq<int>, hash: seq<int>, sum: seq<int>, pos: seq<int>, truthyPos: bool, uid: seq<int>, bal: seq<int>, rootObj: MStr, rootHash: seq<int>, rootSum: seq<int>)
function FmtOf(ex: J): Fmt
{
  if ex == JStr(U("okx")) then Fmt(U("merklePath"), U("siblingHash"), U("siblingSum"), U("isLeft"), true, U("userId"), U("balance"), S(U("merkleRoot")), U("hash"), U("sum"))
  else if ex == JStr(U("binance")) then Fmt(U("proofs"), U("sibling"), U("sum"), U("direction"), false, U("uid"), U("amount"), S(U("root")), U("rootHash"), U("rootSum"))
  else if ex == JStr(U("gate")) then Fmt(U("path"), U("hash"), U("sum"), U("left"), true, U("user_id"), U("balance"), Null, U("root_hash"), U("root_sum"))
  else if ex == JStr(U("kraken")) then Fmt(U("merkle_branch"), U("node_hash"), U("node_sum"), U("side"), false, U("account_hash"), U("verified_balance"), S(U("published_root")), U("hash"), U("sum"))
  else Fmt(U("path"), U("hash"), U("sum"), U("position"), false, U("leaf_user_id_hash"), U("leaf_balance"), S(U("root")), U("hash"), U("sum"))
}
function ToStep(e: J, f: Fmt): Step
{
  var p := Mem(e, f.pos);
  Step(TextOr(Mem(e, f.hash)), NumOr(Mem(e, f.sum), 0.0), if f.truthyPos then Truthy(p) else p == Some(JStr(U("left"))))
}
function Steps(a: seq<J>, f: Fmt): seq<Step> { seq(|a|, i requires 0 <= i < |a| => ToStep(a[i], f)) }
function Combine(l: Node, r: Node, H: seq<int> -> seq<int>): Node
{
  Node(H(l.hash + [124] + NText(l.sum) + [124] + r.hash + [124] + NText(r.sum)), AddN(l.sum, r.sum))
}
function Walk(cur: Node, path: seq<Step>, H: seq<int> -> seq<int>): Node decreases |path|
{
  if |path| == 0 then cur
  else
    var sib := Node(path[0].hash, path[0].sum);
    Walk(if path[0].left then Combine(sib, cur, H) else Combine(cur, sib, H), path[1..], H)
}

// ---- compute() ----
// raw.path ?? [] mapped to steps; Null when the kernel throws (a present path that is not an array, or a null element).
function PathOf(raw: J, f: Fmt): MSteps
{
  var x := Mem(raw, f.path);
  if Nullish(x) then Ok([])
  else if !x.v.JArr? then Bad
  else if exists i :: 0 <= i < |x.v.a| && x.v.a[i] == JNull then Bad
  else Ok(Steps(x.v.a, f))
}
datatype MSteps = Bad | Ok(st: seq<Step>)
function RawOf(pp: J): J
{
  var m := Mem(pp, U("merkle_proof"));
  if Nullish(m) then JObj([]) else m.v
}
function ExOf(pp: J): J
{
  var e := Mem(pp, U("exchange"));
  if Nullish(e) then JStr(U("generic")) else e.v
}
function RootOf(raw: J, f: Fmt): Node
{
  var ro := if f.rootObj.S? then Mem(raw, f.rootObj.t) else Some(raw);
  Node(TextOr(MemO(ro, f.rootHash)), NumOr(MemO(ro, f.rootSum), 0.0))
}
function LeafOf(raw: J, f: Fmt, H: seq<int> -> seq<int>): Node
{
  var sum := NumOr(Mem(raw, f.bal), 0.0);
  Node(H(TextOr(Mem(raw, f.uid)) + [124] + NText(sum)), sum)
}
// The round's values once read: Number() of the three times, the reported reserves (NoNum when null or missing), the bound, and the two copied members.
opaque function PorCore(upd: Num, now: Num, maxs: Num, rep: MNum, bound: Num, rid: J, bnd: J, croot: MNode): (p: Por) ensures p.Por?
{
  var stale := Max0(SubN(now, upd));
  var dev :=
    if rep.NoNum? || croot.NoNode? then NoNum
    else if GtN(croot.nd.sum, Fin(0.0)) then N(Fixed4(DevRaw(rep.n, croot.nd.sum)))
    else if rep.n == Fin(0.0) then N(Fin(0.0)) else NoNum;
  Por(rid, stale, maxs, GtN(stale, maxs), dev, bnd, dev.N? && GtN(dev.n, bound))
}
function PorOf(pp: J, croot: MNode): Por
{
  var r := Mem(pp, U("por_round"));
  if !Truthy(r) then NoPor
  else
    var repX := Mem(r.v, U("reserves_reported_usd"));
    var bx := Mem(r.v, U("deviation_bound_pct"));
    var rid := Mem(r.v, U("round_id"));
    PorCore(NumOr(Mem(r.v, U("updated_at_seconds")), 0.0), NumOr(Mem(r.v, U("current_timestamp_seconds")), 0.0), NumOr(Mem(r.v, U("max_staleness_seconds")), 86400.0),
      if Nullish(repX) then NoNum else N(Fix(ToNumber(repX.v))), NumOr(bx, 5.0), if Nullish(rid) then JNull else rid.v, if Nullish(bx) then JNull else bx.v, croot)
}
function CompOf(pp: J): Comp
{
  var c := Mem(pp, U("storage_proof_composition"));
  if Truthy(c) && Mem(c.v, U("verified")) == Some(JBool(true)) then
    var src := Mem(c.v, U("source"));
    Comp(true, if Nullish(src) then JStr(U("vr-1")) else src.v, NOTE_ON)
  else Comp(false, JNull, NOTE_OFF)
}
opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out
{
  if Nullish(pp) then Throws
  else
    var ex := ExOf(pp.v);
    var f := FmtOf(ex);
    var raw := RawOf(pp.v);
    var ps := PathOf(raw, f);
    if ps.Bad? then Throws
    else
      var path := ps.st;
      var leaf := LeafOf(raw, f, H);
      var root := RootOf(raw, f);
      var serr := if |path| > 40 then S(U("Merkle path depth ") + DecStr(|path|) + U(" exceeds the 40-level bound.")) else Null;
      var croot := if serr.S? then NoNode else NodeV(Walk(leaf, path, H));
      var rm := croot.NodeV? && croot.nd.hash == root.hash && root.hash != [];
      var sv := croot.NodeV? && EqN(croot.nd.sum, root.sum);
      var incl := rm && sv;
      var por := PorOf(pp.v, croot);
      var det := if serr.S? then U("STRUCTURAL_ERROR") else if !incl then U("FAIL") else if por.Por? && (por.isStale || por.breach) then U("WARN") else U("PASS");
      Out(det, ex, incl, rm, sv, leaf.hash, croot, root, serr, por, CompOf(pp.v), NOT_PROVEN, REG)
}


method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Throws? <==> SThrows(pp)
  ensures o.Out? ==> o.exchange == SEx(pp) && o.notProven == NOT_PROVEN && o.reg == REG
  ensures o.Out? ==> (o.serr.S? <==> |SSteps(pp)| > 40) && (o.serr.S? ==> o.serr.t == U("Merkle path depth ") + SDec(|SSteps(pp)|) + U(" exceeds the 40-level bound.")) && (o.croot.NoNode? <==> o.serr.S?)
  ensures o.Out? ==> o.leafHash == H(SIdText(pp) + U("|") + SNT(SLeafSum(pp)))
  ensures o.Out? ==> o.droot == Node(SRootHash(pp), SRootSum(pp))
  ensures o.Out? && o.croot.NodeV? ==> o.croot.nd == SFold(Node(o.leafHash, SLeafSum(pp)), SSteps(pp), H)
  ensures o.Out? && o.croot.NodeV? && SLeafSum(pp).Fin? && (forall i :: 0 <= i < |SSteps(pp)| ==> SSteps(pp)[i].sum.Fin?) && (forall k :: 0 <= k <= |SSteps(pp)| ==> SSmall(SLeafSum(pp).r + SSumTo(SSteps(pp), k))) ==> o.croot.nd.sum == Fin(SLeafSum(pp).r + SSumTo(SSteps(pp), |SSteps(pp)|))
  ensures o.Out? && o.croot.NodeV? && (SLeafSum(pp) == NaN || exists i :: 0 <= i < |SSteps(pp)| && SSteps(pp)[i].sum == NaN) ==> o.croot.nd.sum == NaN
  ensures o.Out? ==> (o.rootMatch <==> o.croot.NodeV? && o.croot.nd.hash == o.droot.hash && |o.droot.hash| > 0) && (o.sumOk <==> o.croot.NodeV? && o.croot.nd.sum == o.droot.sum && o.droot.sum != NaN)
  ensures o.Out? ==> (o.incl <==> o.rootMatch && o.sumOk)
  ensures o.Out? ==> o.det == (if o.serr.S? then U("STRUCTURAL_ERROR") else if !o.incl then U("FAIL") else if o.por.Por? && (o.por.isStale || o.por.breach) then U("WARN") else U("PASS"))
  ensures o.Out? ==> (o.por.Por? <==> STruthy(SRound(pp)))
  ensures o.Out? && o.por.Por? ==> o.por.rid == SOr(SRF(pp, "round_id"), JNull) && o.por.bound == SOr(SRF(pp, "deviation_bound_pct"), JNull) && o.por.maxs == SNum(SRF(pp, "max_staleness_seconds"), 86400.0)
  ensures o.Out? && o.por.Por? ==> o.por.stale == SMax0(SAdd(SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNeg(SNum(SRF(pp, "updated_at_seconds"), 0.0)))) && (o.por.isStale <==> SGt(o.por.stale, o.por.maxs))
  ensures o.Out? && o.por.Por? ==> (o.por.dev.N? <==> !SNullish(SRF(pp, "reserves_reported_usd")) && o.croot.NodeV? && (SGt(o.croot.nd.sum, Fin(0.0)) || SRep(pp) == Fin(0.0)))
  ensures o.Out? && o.por.Por? && o.por.dev.N? && !SGt(o.croot.nd.sum, Fin(0.0)) ==> o.por.dev.n == Fin(0.0)
  ensures o.Out? && o.por.Por? && o.por.dev.N? && o.por.dev.n.Fin? && o.por.dev.n.r < 1000000000000000000000.0 ==> o.por.dev.n.r >= 0.0 && (o.por.dev.n.r * 10000.0).Floor as real == o.por.dev.n.r * 10000.0
  ensures o.Out? && o.por.Por? && o.por.dev.N? && o.croot.nd.sum.Fin? && o.croot.nd.sum.r > 0.0 && SRep(pp).Fin? && SSmall(SRep(pp).r - o.croot.nd.sum.r) && SSmall(SAbs(SRep(pp).r - o.croot.nd.sum.r) / o.croot.nd.sum.r * 100.0) && SAbs(SRep(pp).r - o.croot.nd.sum.r) / o.croot.nd.sum.r * 100.0 < 1000000000000000000000.0 ==> o.por.dev.n.Fin? && o.por.dev.n.r * 10000.0 - 0.5 <= SAbs(SRep(pp).r - o.croot.nd.sum.r) / o.croot.nd.sum.r * 1000000.0 < o.por.dev.n.r * 10000.0 + 0.5
  ensures o.Out? && o.por.Por? ==> (o.por.breach <==> o.por.dev.N? && SGt(o.por.dev.n, SBound(pp)))
  ensures o.Out? ==> (o.comp.composed <==> SCompOn(pp)) && o.comp.note == (if o.comp.composed then NOTE_ON else NOTE_OFF) && o.comp.source == (if o.comp.composed then SOr(SM(SF(pp, U("storage_proof_composition")).v, U("source")), JStr(U("vr-1"))) else JNull)
{
  o := Compute(pp, H);
  GA(pp, H);
  GF1(pp, H);
  GF2(pp, H);
  GF3(pp, H);
  GB(pp, H);
  GB2(pp, H);
  GC(pp, H);
}
method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}
method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.Throws? <==> SThrows(pp);
  assert o.Out? ==> o.exchange == SEx(pp) && o.notProven == NOT_PROVEN && o.reg == REG;
  assert o.Out? ==> (o.serr.S? <==> |SSteps(pp)| > 40) && (o.serr.S? ==> o.serr.t == U("Merkle path depth ") + SDec(|SSteps(pp)|) + U(" exceeds the 40-level bound.")) && (o.croot.NoNode? <==> o.serr.S?);
  assert o.Out? ==> o.leafHash == H(SIdText(pp) + U("|") + SNT(SLeafSum(pp)));
  assert o.Out? ==> o.droot == Node(SRootHash(pp), SRootSum(pp));
  assert o.Out? && o.croot.NodeV? ==> o.croot.nd == SFold(Node(o.leafHash, SLeafSum(pp)), SSteps(pp), H);
  assert o.Out? && o.croot.NodeV? && SLeafSum(pp).Fin? && (forall i :: 0 <= i < |SSteps(pp)| ==> SSteps(pp)[i].sum.Fin?) && (forall k :: 0 <= k <= |SSteps(pp)| ==> SSmall(SLeafSum(pp).r + SSumTo(SSteps(pp), k))) ==> o.croot.nd.sum == Fin(SLeafSum(pp).r + SSumTo(SSteps(pp), |SSteps(pp)|));
  assert o.Out? && o.croot.NodeV? && (SLeafSum(pp) == NaN || exists i :: 0 <= i < |SSteps(pp)| && SSteps(pp)[i].sum == NaN) ==> o.croot.nd.sum == NaN;
  assert o.Out? ==> (o.rootMatch <==> o.croot.NodeV? && o.croot.nd.hash == o.droot.hash && |o.droot.hash| > 0) && (o.sumOk <==> o.croot.NodeV? && o.croot.nd.sum == o.droot.sum && o.droot.sum != NaN);
  assert o.Out? ==> (o.incl <==> o.rootMatch && o.sumOk);
  assert o.Out? ==> o.det == (if o.serr.S? then U("STRUCTURAL_ERROR") else if !o.incl then U("FAIL") else if o.por.Por? && (o.por.isStale || o.por.breach) then U("WARN") else U("PASS"));
  assert o.Out? ==> (o.por.Por? <==> STruthy(SRound(pp)));
  assert o.Out? && o.por.Por? ==> o.por.rid == SOr(SRF(pp, "round_id"), JNull) && o.por.bound == SOr(SRF(pp, "deviation_bound_pct"), JNull) && o.por.maxs == SNum(SRF(pp, "max_staleness_seconds"), 86400.0);
  assert o.Out? && o.por.Por? ==> o.por.stale == SMax0(SAdd(SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNeg(SNum(SRF(pp, "updated_at_seconds"), 0.0)))) && (o.por.isStale <==> SGt(o.por.stale, o.por.maxs));
  assert o.Out? && o.por.Por? ==> (o.por.dev.N? <==> !SNullish(SRF(pp, "reserves_reported_usd")) && o.croot.NodeV? && (SGt(o.croot.nd.sum, Fin(0.0)) || SRep(pp) == Fin(0.0)));
  assert o.Out? && o.por.Por? && o.por.dev.N? && !SGt(o.croot.nd.sum, Fin(0.0)) ==> o.por.dev.n == Fin(0.0);
  assert o.Out? && o.por.Por? && o.por.dev.N? && o.por.dev.n.Fin? && o.por.dev.n.r < 1000000000000000000000.0 ==> o.por.dev.n.r >= 0.0 && (o.por.dev.n.r * 10000.0).Floor as real == o.por.dev.n.r * 10000.0;
  assert o.Out? && o.por.Por? && o.por.dev.N? && o.croot.nd.sum.Fin? && o.croot.nd.sum.r > 0.0 && SRep(pp).Fin? && SSmall(SRep(pp).r - o.croot.nd.sum.r) && SSmall(SAbs(SRep(pp).r - o.croot.nd.sum.r) / o.croot.nd.sum.r * 100.0) && SAbs(SRep(pp).r - o.croot.nd.sum.r) / o.croot.nd.sum.r * 100.0 < 1000000000000000000000.0 ==> o.por.dev.n.Fin? && o.por.dev.n.r * 10000.0 - 0.5 <= SAbs(SRep(pp).r - o.croot.nd.sum.r) / o.croot.nd.sum.r * 1000000.0 < o.por.dev.n.r * 10000.0 + 0.5;
  assert o.Out? && o.por.Por? ==> (o.por.breach <==> o.por.dev.N? && SGt(o.por.dev.n, SBound(pp)));
  assert o.Out? ==> (o.comp.composed <==> SCompOn(pp)) && o.comp.note == (if o.comp.composed then NOTE_ON else NOTE_OFF) && o.comp.source == (if o.comp.composed then SOr(SM(SF(pp, U("storage_proof_composition")).v, U("source")), JStr(U("vr-1"))) else JNull);
}

// ---- Specification helpers, written separately from the model. ----
function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}
function SM(v: J, key: seq<int>): Opt { match v case JObj(o) => SFind(o, key) case _ => None }
function SF(pp: Opt, key: seq<int>): Opt { match pp case None => None case Some(v) => SM(v, key) }
predicate SNullish(x: Opt) { match x case None => true case Some(v) => v == JNull }
predicate STruthy(x: Opt) { match x case None => false case Some(v) => v !in {JNull, JBool(false), JNum(0.0), JStr([])} }
function SOr(x: Opt, d: J): J { if SNullish(x) then d else x.v }
// Number(x ?? d), with values beyond the double range read as Infinity and below half the smallest double as 0.
opaque function SOVF(): real { 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 }
opaque function STINY(): real { 1.0 / 404804506614621236704990693437834614099113299528284236713802716054860679135990693783920767402874248990374155728633623822779617474771586953734026799881477019843034848553132722728933815484186432682479535356945490137124014966849385397236206711298319112681620113024717539104666829230461005064372655017292012526615415482186989568.0 }
function SCl(x: real): Num { if x >= SOVF() then PInf else if -x >= SOVF() then NInf else if -STINY() <= x <= STINY() then Fin(0.0) else Fin(x) }
function SNum(x: Opt, d: real): Num { if SNullish(x) then Fin(d) else (match ToNumber(x.v) case Fin(r) => SCl(r) case n => n) }
function SAdd(a: Num, b: Num): Num
{
  if a == NaN || b == NaN || (a == PInf && b == NInf) || (a == NInf && b == PInf) then NaN
  else if a == PInf || b == PInf then PInf else if a == NInf || b == NInf then NInf else SCl(a.r + b.r)
}
function SNeg(a: Num): Num { if a.Fin? then Fin(-a.r) else if a == PInf then NInf else if a == NInf then PInf else NaN }
predicate SGt(a: Num, b: Num) { a != NaN && b != NaN && a != b && (a == PInf || b == NInf || (a.Fin? && b.Fin? && a.r > b.r)) }
function SMax0(a: Num): Num { if a == NaN || a == PInf then a else if a == NInf || a.r <= 0.0 then Fin(0.0) else a }
function SNT(n: Num): seq<int> { if n == NaN then U("NaN") else if n == PInf then U("Infinity") else if n == NInf then U("-Infinity") else NumText(n.r) }
predicate SSmall(x: real) { -SOVF() < x < SOVF() && (x == 0.0 || x > STINY() || x < -STINY()) }
function SAbs(x: real): real { if x >= 0.0 then x else -x }
// The proof format of the exchange: member names of the path, a step, the leaf and the root.
function SEx(pp: Opt): J { SOr(SF(pp, U("exchange")), JStr(U("generic"))) }
function SKind(pp: Opt): int
{
  match SEx(pp)
  case JStr(t) => if t == U("okx") then 1 else if t == U("binance") then 2 else if t == U("gate") then 3 else if t == U("kraken") then 4 else 0
  case _ => 0
}
function SPick(k: int, a: string, b: string, c: string, d: string, e: string): seq<int> { U(if k == 1 then a else if k == 2 then b else if k == 3 then c else if k == 4 then d else e) }
function SRaw(pp: Opt): J { SOr(SF(pp, U("merkle_proof")), JObj([])) }
function SPathX(pp: Opt): Opt { SM(SRaw(pp), SPick(SKind(pp), "merklePath", "proofs", "path", "merkle_branch", "path")) }
predicate SThrows(pp: Opt)
{
  SNullish(pp) || (!SNullish(SPathX(pp)) && (!SPathX(pp).v.JArr? || JNull in SPathX(pp).v.a))
}
function SElems(pp: Opt): seq<J> { match SPathX(pp) case Some(JArr(a)) => a case _ => [] }
function SStep(pp: Opt, e: J): Step
{
  var k := SKind(pp);
  var p := SM(e, SPick(k, "isLeft", "direction", "left", "side", "position"));
  Step(if SNullish(SM(e, SPick(k, "siblingHash", "sibling", "hash", "node_hash", "hash"))) then [] else Str(SM(e, SPick(k, "siblingHash", "sibling", "hash", "node_hash", "hash")).v),
       SNum(SM(e, SPick(k, "siblingSum", "sum", "sum", "node_sum", "sum")), 0.0),
       if k == 1 || k == 3 then STruthy(p) else p == Some(JStr(U("left"))))
}
function SSteps(pp: Opt): seq<Step> { var a := SElems(pp); seq(|a|, i requires 0 <= i < |a| => SStep(pp, a[i])) }
function SLeafSum(pp: Opt): Num { SNum(SM(SRaw(pp), SPick(SKind(pp), "balance", "amount", "balance", "verified_balance", "leaf_balance")), 0.0) }
function SIdText(pp: Opt): seq<int> { var x := SM(SRaw(pp), SPick(SKind(pp), "userId", "uid", "user_id", "account_hash", "leaf_user_id_hash")); if SNullish(x) then [] else Str(x.v) }
function SRootObj(pp: Opt): Opt { if SKind(pp) == 3 then Some(SRaw(pp)) else SM(SRaw(pp), SPick(SKind(pp), "merkleRoot", "root", "", "published_root", "root")) }
function SRootHash(pp: Opt): seq<int>
{
  var x := match SRootObj(pp) case None => None case Some(r) => SM(r, SPick(SKind(pp), "hash", "rootHash", "root_hash", "hash", "hash"));
  if SNullish(x) then [] else Str(x.v)
}
function SRootSum(pp: Opt): Num
{
  SNum(match SRootObj(pp) case None => None case Some(r) => SM(r, SPick(SKind(pp), "sum", "rootSum", "root_sum", "sum", "sum")), 0.0)
}
// The node above n with sibling st, in the step's order, hashed as "hash|sum|hash|sum".
function SUp(n: Node, st: Step, H: seq<int> -> seq<int>): Node
{
  var l := if st.left then Node(st.hash, st.sum) else n;
  var r := if st.left then n else Node(st.hash, st.sum);
  Node(H(l.hash + U("|") + SNT(l.sum) + U("|") + r.hash + U("|") + SNT(r.sum)), SAdd(l.sum, r.sum))
}
// The root from the leaf, the last step applied last.
function SFold(leaf: Node, st: seq<Step>, H: seq<int> -> seq<int>): Node decreases |st|
{
  if st == [] then leaf else SUp(SFold(leaf, st[..|st| - 1], H), st[|st| - 1], H)
}
function SSumTo(st: seq<Step>, k: int): real requires 0 <= k <= |st| decreases k { if k == 0 then 0.0 else SSumTo(st, k - 1) + (if st[k - 1].sum.Fin? then st[k - 1].sum.r else 0.0) }
function SDec(n: nat): seq<int> decreases n { if n >= 10 then SDec(n / 10) + [n % 10 + 48] else [n + 48] }
function SRound(pp: Opt): Opt { SF(pp, U("por_round")) }
function SRF(pp: Opt, key: string): Opt { match SRound(pp) case None => None case Some(r) => SM(r, U(key)) }
function SBound(pp: Opt): Num { SNum(SRF(pp, "deviation_bound_pct"), 5.0) }
function SRep(pp: Opt): Num { if SNullish(SRF(pp, "reserves_reported_usd")) then NaN else (match ToNumber(SRF(pp, "reserves_reported_usd").v) case Fin(r) => SCl(r) case n => n) }
predicate SCompOn(pp: Opt) { STruthy(SF(pp, U("storage_proof_composition"))) && SM(SF(pp, U("storage_proof_composition")).v, U("verified")) == Some(JBool(true)) }

// ---- Lemmas: the model's helpers agree with the specification helpers. ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures Lookup(ps, key) == SFind(ps, key) decreases |ps|
{
  if ps != [] { FindEq(ps[1..], key); }
}
lemma MemEq(v: J, key: seq<int>) ensures Mem(v, key) == SM(v, key)
{
  if v.JObj? { FindEq(v.o, key); }
}
lemma ClampEq(x: real) ensures Clamp(x) == SCl(x) && (SSmall(x) ==> SCl(x) == Fin(x))
{
  reveal OVF(), TINY(), SOVF(), STINY();
}
lemma NumEq(x: Opt, d: real) ensures NumOr(x, d) == SNum(x, d)
{
  if !Nullish(x) && ToNumber(x.v).Fin? { ClampEq(ToNumber(x.v).r); }
}
lemma AddEq(a: Num, b: Num) ensures AddN(a, b) == SAdd(a, b)
{
  if a.Fin? && b.Fin? { ClampEq(a.r + b.r); }
}
lemma NTEq(n: Num) ensures NText(n) == SNT(n) { }
lemma NegEq(a: Num) ensures NegN(a) == SNeg(a) { }
lemma GtEq(a: Num, b: Num) ensures GtN(a, b) == SGt(a, b) { }
lemma Max0Eq(a: Num) ensures Max0(a) == SMax0(a) { }
lemma TextEq(x: Opt) ensures TextOr(x) == (if SNullish(x) then [] else Str(x.v)) { }
// The format's member names, read off the exchange.
lemma FmtEq(pp: Opt) requires pp.Some?
  ensures ExOf(pp.v) == SEx(pp) && RawOf(pp.v) == SRaw(pp)
  ensures var f := FmtOf(SEx(pp)); var k := SKind(pp);
    f.path == SPick(k, "merklePath", "proofs", "path", "merkle_branch", "path") && f.hash == SPick(k, "siblingHash", "sibling", "hash", "node_hash", "hash")
    && f.sum == SPick(k, "siblingSum", "sum", "sum", "node_sum", "sum") && f.pos == SPick(k, "isLeft", "direction", "left", "side", "position") && f.truthyPos == (k == 1 || k == 3)
    && f.uid == SPick(k, "userId", "uid", "user_id", "account_hash", "leaf_user_id_hash") && f.bal == SPick(k, "balance", "amount", "balance", "verified_balance", "leaf_balance")
    && (f.rootObj.Null? <==> k == 3) && (k != 3 ==> f.rootObj.t == SPick(k, "merkleRoot", "root", "", "published_root", "root"))
    && f.rootHash == SPick(k, "hash", "rootHash", "root_hash", "hash", "hash") && f.rootSum == SPick(k, "sum", "rootSum", "root_sum", "sum", "sum")
{
  MemEq(pp.v, U("exchange"));
  MemEq(pp.v, U("merkle_proof"));
  var ex := SEx(pp);
  if ex.JStr? {
    if ex.s == U("okx") { } else if ex.s == U("binance") { } else if ex.s == U("gate") { } else if ex.s == U("kraken") { }
    else { assert ex != JStr(U("okx")) && ex != JStr(U("binance")) && ex != JStr(U("gate")) && ex != JStr(U("kraken")); }
  }
}
lemma StepEq(pp: Opt, e: J) requires pp.Some? ensures ToStep(e, FmtOf(SEx(pp))) == SStep(pp, e)
{
  FmtEq(pp);
  var f := FmtOf(SEx(pp));
  MemEq(e, f.pos); MemEq(e, f.hash); MemEq(e, f.sum);
  NumEq(Mem(e, f.sum), 0.0);
  assert Truthy(Mem(e, f.pos)) == STruthy(SM(e, f.pos));
}
lemma PathEq(pp: Opt) requires pp.Some? && pp.v != JNull
  ensures PathOf(RawOf(pp.v), FmtOf(ExOf(pp.v))).Bad? <==> SThrows(pp)
  ensures PathOf(RawOf(pp.v), FmtOf(ExOf(pp.v))).Ok? ==> PathOf(RawOf(pp.v), FmtOf(ExOf(pp.v))).st == SSteps(pp)
{
  FmtEq(pp);
  var f := FmtOf(SEx(pp));
  MemEq(SRaw(pp), f.path);
  var x := SPathX(pp);
  if !SNullish(x) && x.v.JArr? {
    var a := x.v.a;
    assert (exists i :: 0 <= i < |a| && a[i] == JNull) <==> JNull in a;
    forall i | 0 <= i < |a| ensures ToStep(a[i], f) == SStep(pp, a[i]) { StepEq(pp, a[i]); }
  }
}
lemma LeafRootEq(pp: Opt, H: seq<int> -> seq<int>) requires pp.Some?
  ensures LeafOf(RawOf(pp.v), FmtOf(ExOf(pp.v)), H) == Node(H(SIdText(pp) + U("|") + SNT(SLeafSum(pp))), SLeafSum(pp))
  ensures RootOf(RawOf(pp.v), FmtOf(ExOf(pp.v))) == Node(SRootHash(pp), SRootSum(pp))
{
  FmtEq(pp);
  var f := FmtOf(SEx(pp));
  var raw := SRaw(pp);
  MemEq(raw, f.uid); MemEq(raw, f.bal);
  NumEq(Mem(raw, f.bal), 0.0);
  NTEq(SLeafSum(pp));
  assert U("|") == [124];
  assert TextOr(Mem(raw, f.uid)) == SIdText(pp);
  assert NumOr(Mem(raw, f.bal), 0.0) == SLeafSum(pp);
  assert TextOr(Mem(raw, f.uid)) + [124] + NText(SLeafSum(pp)) == SIdText(pp) + U("|") + SNT(SLeafSum(pp));
  if f.rootObj.S? { MemEq(raw, f.rootObj.t); }
  var ro := SRootObj(pp);
  if ro.Some? { MemEq(ro.v, f.rootHash); MemEq(ro.v, f.rootSum); NumEq(Mem(ro.v, f.rootSum), 0.0); } else { NumEq(None, 0.0); }
}
lemma UpEq(n: Node, st: Step, H: seq<int> -> seq<int>)
  ensures (if st.left then Combine(Node(st.hash, st.sum), n, H) else Combine(n, Node(st.hash, st.sum), H)) == SUp(n, st, H)
{
  NTEq(n.sum); NTEq(st.sum); AddEq(n.sum, st.sum); AddEq(st.sum, n.sum);
  assert U("|") == [124];
  var l := if st.left then Node(st.hash, st.sum) else n;
  var r := if st.left then n else Node(st.hash, st.sum);
  assert l.hash + [124] + NText(l.sum) + [124] + r.hash + [124] + NText(r.sum) == l.hash + U("|") + SNT(l.sum) + U("|") + r.hash + U("|") + SNT(r.sum);
}
lemma WalkSnoc(cur: Node, p: seq<Step>, x: Step, H: seq<int> -> seq<int>) ensures Walk(cur, p + [x], H) == SUp(Walk(cur, p, H), x, H) decreases |p|
{
  if p == [] {
    assert ([] + [x])[1..] == [];
    UpEq(cur, x, H);
  } else {
    assert (p + [x])[1..] == p[1..] + [x];
    var nxt := if p[0].left then Combine(Node(p[0].hash, p[0].sum), cur, H) else Combine(cur, Node(p[0].hash, p[0].sum), H);
    WalkSnoc(nxt, p[1..], x, H);
  }
}
lemma WalkFold(cur: Node, p: seq<Step>, H: seq<int> -> seq<int>) ensures Walk(cur, p, H) == SFold(cur, p, H) decreases |p|
{
  if p != [] {
    var q := p[..|p| - 1];
    assert p == q + [p[|p| - 1]];
    WalkFold(cur, q, H);
    WalkSnoc(cur, q, p[|p| - 1], H);
  }
}
lemma SumPre(st: seq<Step>, n: int, k: int) requires 0 <= k <= n <= |st| ensures SSumTo(st[..n], k) == SSumTo(st, k) decreases k
{
  if k > 0 { SumPre(st, n, k - 1); }
}
lemma SUpSum(n: Node, st: Step, H: seq<int> -> seq<int>) requires n.sum.Fin? && st.sum.Fin? && SSmall(n.sum.r + st.sum.r)
  ensures SUp(n, st, H).sum == Fin(n.sum.r + st.sum.r)
{
  ClampEq(n.sum.r + st.sum.r);
  assert st.sum.r + n.sum.r == n.sum.r + st.sum.r;
}
lemma FoldSum(leaf: Node, st: seq<Step>, H: seq<int> -> seq<int>)
  requires leaf.sum.Fin? && (forall i :: 0 <= i < |st| ==> st[i].sum.Fin?) && (forall k :: 0 <= k <= |st| ==> SSmall(leaf.sum.r + SSumTo(st, k)))
  ensures SFold(leaf, st, H).sum == Fin(leaf.sum.r + SSumTo(st, |st|))
  decreases |st|
{
  if st != [] {
    var n := |st| - 1;
    var q := st[..n];
    forall k | 0 <= k <= |q| ensures SSmall(leaf.sum.r + SSumTo(q, k)) { SumPre(st, n, k); }
    FoldSum(leaf, q, H);
    SumPre(st, n, n);
    var prev := SFold(leaf, q, H);
    assert prev.sum == Fin(leaf.sum.r + SSumTo(st, n));
    assert SSumTo(st, n + 1) == SSumTo(st, n) + st[n].sum.r;
    assert SSmall(leaf.sum.r + SSumTo(st, n + 1));
    SUpSum(prev, st[n], H);
    assert SFold(leaf, st, H) == SUp(prev, st[n], H);
  }
}
lemma FoldNaN(leaf: Node, st: seq<Step>, H: seq<int> -> seq<int>)
  requires leaf.sum == NaN || exists i :: 0 <= i < |st| && st[i].sum == NaN
  ensures SFold(leaf, st, H).sum == NaN
  decreases |st|
{
  if st != [] {
    var n := |st| - 1;
    var q := st[..n];
    if st[n].sum != NaN {
      if leaf.sum != NaN {
        var i :| 0 <= i < |st| && st[i].sum == NaN;
        assert i < n && q[i] == st[i];
      }
      FoldNaN(leaf, q, H);
    }
  }
}
lemma Fixed4Facts(x: real)
  ensures Fixed4(Fin(x)).Fin?
  ensures x < 1000000000000000000000.0 ==> Fixed4(Fin(x)).r * 10000.0 == (x * 10000.0 + 0.5).Floor as real
  ensures x >= 0.0 && x < 1000000000000000000000.0 ==> Fixed4(Fin(x)).r >= 0.0
{
}

// ---- Group lemmas about the opaque Compute. ----
// What Compute gives, read off once, in terms of the specification helpers.
lemma Facts(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Throws? <==> SThrows(pp)
  ensures Compute(pp, H).Out? ==> pp.Some? && pp.v != JNull && Compute(pp, H).exchange == SEx(pp) && Compute(pp, H).notProven == NOT_PROVEN && Compute(pp, H).reg == REG
  ensures Compute(pp, H).Out? ==> Compute(pp, H).leafHash == H(SIdText(pp) + U("|") + SNT(SLeafSum(pp))) && Compute(pp, H).droot == Node(SRootHash(pp), SRootSum(pp))
  ensures Compute(pp, H).Out? ==> Compute(pp, H).serr == (if |SSteps(pp)| > 40 then S(U("Merkle path depth ") + SDec(|SSteps(pp)|) + U(" exceeds the 40-level bound.")) else Null)
  ensures Compute(pp, H).Out? ==> Compute(pp, H).croot == (if |SSteps(pp)| > 40 then NoNode else NodeV(Walk(Node(Compute(pp, H).leafHash, SLeafSum(pp)), SSteps(pp), H)))
  ensures Compute(pp, H).Out? ==> var o := Compute(pp, H); o.rootMatch == (o.croot.NodeV? && o.croot.nd.hash == o.droot.hash && o.droot.hash != []) && o.sumOk == (o.croot.NodeV? && EqN(o.croot.nd.sum, o.droot.sum)) && o.incl == (o.rootMatch && o.sumOk)
  ensures Compute(pp, H).Out? ==> var o := Compute(pp, H); o.por == PorOf(pp.v, o.croot) && o.comp == CompOf(pp.v)
  ensures Compute(pp, H).Out? ==> var o := Compute(pp, H); o.det == (if o.serr.S? then U("STRUCTURAL_ERROR") else if !o.incl then U("FAIL") else if o.por.Por? && (o.por.isStale || o.por.breach) then U("WARN") else U("PASS"))
{
  reveal Compute();
  if pp.Some? && pp.v != JNull {
    FmtEq(pp);
    PathEq(pp);
    LeafRootEq(pp, H);
    DecEq(|SSteps(pp)|);
  }
}
lemma GA(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Throws? <==> SThrows(pp)
  ensures Compute(pp, H).Out? ==> Compute(pp, H).exchange == SEx(pp) && Compute(pp, H).notProven == NOT_PROVEN && Compute(pp, H).reg == REG
  ensures Compute(pp, H).Out? ==> (Compute(pp, H).serr.S? <==> |SSteps(pp)| > 40) && (Compute(pp, H).serr.S? ==> Compute(pp, H).serr.t == U("Merkle path depth ") + SDec(|SSteps(pp)|) + U(" exceeds the 40-level bound.")) && (Compute(pp, H).croot.NoNode? <==> Compute(pp, H).serr.S?)
  ensures Compute(pp, H).Out? ==> Compute(pp, H).leafHash == H(SIdText(pp) + U("|") + SNT(SLeafSum(pp)))
  ensures Compute(pp, H).Out? ==> Compute(pp, H).droot == Node(SRootHash(pp), SRootSum(pp))
  ensures Compute(pp, H).Out? ==> (Compute(pp, H).rootMatch <==> Compute(pp, H).croot.NodeV? && Compute(pp, H).croot.nd.hash == Compute(pp, H).droot.hash && |Compute(pp, H).droot.hash| > 0) && (Compute(pp, H).sumOk <==> Compute(pp, H).croot.NodeV? && Compute(pp, H).croot.nd.sum == Compute(pp, H).droot.sum && Compute(pp, H).droot.sum != NaN)
  ensures Compute(pp, H).Out? ==> (Compute(pp, H).incl <==> Compute(pp, H).rootMatch && Compute(pp, H).sumOk)
  ensures Compute(pp, H).Out? ==> Compute(pp, H).det == (if Compute(pp, H).serr.S? then U("STRUCTURAL_ERROR") else if !Compute(pp, H).incl then U("FAIL") else if Compute(pp, H).por.Por? && (Compute(pp, H).por.isStale || Compute(pp, H).por.breach) then U("WARN") else U("PASS"))
{
  Facts(pp, H);
}
lemma GF1(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? && Compute(pp, H).croot.NodeV? ==> Compute(pp, H).croot.nd == SFold(Node(Compute(pp, H).leafHash, SLeafSum(pp)), SSteps(pp), H)
{
  Facts(pp, H);
  var o := Compute(pp, H);
  if o.Out? && o.croot.NodeV? { WalkFold(Node(o.leafHash, SLeafSum(pp)), SSteps(pp), H); }
}
lemma GF2(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? && Compute(pp, H).croot.NodeV? && SLeafSum(pp).Fin? && (forall i :: 0 <= i < |SSteps(pp)| ==> SSteps(pp)[i].sum.Fin?) && (forall k :: 0 <= k <= |SSteps(pp)| ==> SSmall(SLeafSum(pp).r + SSumTo(SSteps(pp), k))) ==> Compute(pp, H).croot.nd.sum == Fin(SLeafSum(pp).r + SSumTo(SSteps(pp), |SSteps(pp)|))
{
  GF1(pp, H);
  var o := Compute(pp, H);
  var st := SSteps(pp);
  if o.Out? && o.croot.NodeV? && SLeafSum(pp).Fin? && (forall i :: 0 <= i < |st| ==> st[i].sum.Fin?) && (forall k :: 0 <= k <= |st| ==> SSmall(SLeafSum(pp).r + SSumTo(st, k))) { FoldSum(Node(o.leafHash, SLeafSum(pp)), st, H); }
}
lemma GF3(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? && Compute(pp, H).croot.NodeV? && (SLeafSum(pp) == NaN || exists i :: 0 <= i < |SSteps(pp)| && SSteps(pp)[i].sum == NaN) ==> Compute(pp, H).croot.nd.sum == NaN
{
  GF1(pp, H);
  var o := Compute(pp, H);
  var st := SSteps(pp);
  if o.Out? && o.croot.NodeV? && (SLeafSum(pp) == NaN || exists i :: 0 <= i < |st| && st[i].sum == NaN) { FoldNaN(Node(o.leafHash, SLeafSum(pp)), st, H); }
}
lemma DecEq(n: nat) ensures DecStr(n) == SDec(n) decreases n
{
  if n >= 10 { DecEq(n / 10); }
}
lemma PorEq(pp: Opt, cr: MNode) requires pp.Some? && pp.v != JNull
  ensures PorOf(pp.v, cr) == if STruthy(SRound(pp)) then PorCore(SNum(SRF(pp, "updated_at_seconds"), 0.0), SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNum(SRF(pp, "max_staleness_seconds"), 86400.0), if SNullish(SRF(pp, "reserves_reported_usd")) then NoNum else N(SRep(pp)), SBound(pp), SOr(SRF(pp, "round_id"), JNull), SOr(SRF(pp, "deviation_bound_pct"), JNull), cr) else NoPor
{
  MemEq(pp.v, U("por_round"));
  var r := SRound(pp);
  if STruthy(r) {
    MemEq(r.v, U("round_id")); MemEq(r.v, U("updated_at_seconds")); MemEq(r.v, U("current_timestamp_seconds"));
    MemEq(r.v, U("max_staleness_seconds")); MemEq(r.v, U("reserves_reported_usd")); MemEq(r.v, U("deviation_bound_pct"));
    NumEq(SRF(pp, "updated_at_seconds"), 0.0); NumEq(SRF(pp, "current_timestamp_seconds"), 0.0);
    NumEq(SRF(pp, "max_staleness_seconds"), 86400.0); NumEq(SRF(pp, "deviation_bound_pct"), 5.0);
    var rx := SRF(pp, "reserves_reported_usd");
    if !SNullish(rx) && ToNumber(rx.v).Fin? { ClampEq(ToNumber(rx.v).r); }
  }
}
lemma PorCoreA(upd: Num, now: Num, maxs: Num, rep: MNum, bound: Num, rid: J, bnd: J, cr: MNode)
  ensures var p := PorCore(upd, now, maxs, rep, bound, rid, bnd, cr); p.Por? && p.rid == rid && p.bound == bnd && p.maxs == maxs && p.stale == SMax0(SAdd(now, SNeg(upd))) && (p.isStale <==> SGt(p.stale, maxs))
  ensures var p := PorCore(upd, now, maxs, rep, bound, rid, bnd, cr); (p.dev.N? <==> rep.N? && cr.NodeV? && (SGt(cr.nd.sum, Fin(0.0)) || rep.n == Fin(0.0))) && (p.dev.N? && !SGt(cr.nd.sum, Fin(0.0)) ==> p.dev.n == Fin(0.0)) && (p.breach <==> p.dev.N? && SGt(p.dev.n, bound))
{
  reveal PorCore();
  NegEq(upd); AddEq(now, NegN(upd)); Max0Eq(SubN(now, upd));
  var p := PorCore(upd, now, maxs, rep, bound, rid, bnd, cr);
  GtEq(p.stale, maxs);
  if cr.NodeV? { GtEq(cr.nd.sum, Fin(0.0)); }
  if p.dev.N? { GtEq(p.dev.n, bound); }
}
lemma Fixed4Near(x: real) requires 0.0 <= x < 1000000000000000000000.0
  ensures Fixed4(Fin(x)).Fin? && Fixed4(Fin(x)).r >= 0.0 && (Fixed4(Fin(x)).r * 10000.0).Floor as real == Fixed4(Fin(x)).r * 10000.0 && Fixed4(Fin(x)).r * 10000.0 - 0.5 <= x * 10000.0 < Fixed4(Fin(x)).r * 10000.0 + 0.5
{
  var k := (x * 10000.0 + 0.5).Floor;
  assert k >= 0;
  assert Fixed4(Fin(x)) == Fin(k as real / 10000.0);
  assert (k as real / 10000.0) * 10000.0 == k as real;
}
lemma DevNonNeg(rep: Num, s: real) requires s > 0.0
  ensures DevRaw(rep, Fin(s)).Fin? ==> DevRaw(rep, Fin(s)).r >= 0.0
{
  var a := AbsN(SubN(rep, Fin(s)));
  if a.Fin? {
    assert a.r >= 0.0;
    var x := a.r / s * 100.0;
    assert a.r / s >= 0.0;
    reveal OVF(), TINY();
  }
}
lemma DevExact(rep: real, s: real) requires s > 0.0 && SSmall(rep - s) && SSmall(SAbs(rep - s) / s * 100.0)
  ensures DevRaw(Fin(rep), Fin(s)) == Fin(SAbs(rep - s) / s * 100.0)
{
  ClampEq(rep - s);
  assert SubN(Fin(rep), Fin(s)) == Fin(rep - s);
  assert AbsN(SubN(Fin(rep), Fin(s))) == Fin(SAbs(rep - s));
  ClampEq(SAbs(rep - s) / s * 100.0);
}
lemma PorCoreC(upd: Num, now: Num, maxs: Num, rep: MNum, bound: Num, rid: J, bnd: J, cr: MNode)
  ensures var p := PorCore(upd, now, maxs, rep, bound, rid, bnd, cr); p.dev.N? && p.dev.n.Fin? && p.dev.n.r < 1000000000000000000000.0 ==> p.dev.n.r >= 0.0 && (p.dev.n.r * 10000.0).Floor as real == p.dev.n.r * 10000.0
  ensures var p := PorCore(upd, now, maxs, rep, bound, rid, bnd, cr); p.dev.N? && cr.NodeV? && cr.nd.sum.Fin? && cr.nd.sum.r > 0.0 && rep.N? && rep.n.Fin? && SSmall(rep.n.r - cr.nd.sum.r) && SSmall(SAbs(rep.n.r - cr.nd.sum.r) / cr.nd.sum.r * 100.0) && SAbs(rep.n.r - cr.nd.sum.r) / cr.nd.sum.r * 100.0 < 1000000000000000000000.0 ==> p.dev.n.Fin? && p.dev.n.r * 10000.0 - 0.5 <= SAbs(rep.n.r - cr.nd.sum.r) / cr.nd.sum.r * 1000000.0 < p.dev.n.r * 10000.0 + 0.5
{
  reveal PorCore();
  var p := PorCore(upd, now, maxs, rep, bound, rid, bnd, cr);
  if p.dev.N? && cr.NodeV? && GtN(cr.nd.sum, Fin(0.0)) {
    var s := cr.nd.sum;
    assert p.dev.n == Fixed4(DevRaw(rep.n, s));
    if s.Fin? {
      DevNonNeg(rep.n, s.r);
      var raw := DevRaw(rep.n, s);
      if raw.Fin? && raw.r < 1000000000000000000000.0 { Fixed4Near(raw.r); }
      if rep.n.Fin? && SSmall(rep.n.r - s.r) && SSmall(SAbs(rep.n.r - s.r) / s.r * 100.0) {
        DevExact(rep.n.r, s.r);
        var x := SAbs(rep.n.r - s.r) / s.r * 100.0;
        if x < 1000000000000000000000.0 {
          Fixed4Near(x);
          assert x * 10000.0 == SAbs(rep.n.r - s.r) / s.r * 1000000.0;
        }
      }
    } else {
      assert DevRaw(rep.n, s) == NaN;
    }
  }
}
lemma FactsP(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? ==> pp.Some? && pp.v != JNull && Compute(pp, H).por == PorOf(pp.v, Compute(pp, H).croot)
{
  Facts(pp, H);
}
lemma GB(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? ==> (Compute(pp, H).por.Por? <==> STruthy(SRound(pp)))
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? ==> Compute(pp, H).por.rid == SOr(SRF(pp, "round_id"), JNull) && Compute(pp, H).por.bound == SOr(SRF(pp, "deviation_bound_pct"), JNull) && Compute(pp, H).por.maxs == SNum(SRF(pp, "max_staleness_seconds"), 86400.0)
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? ==> Compute(pp, H).por.stale == SMax0(SAdd(SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNeg(SNum(SRF(pp, "updated_at_seconds"), 0.0)))) && (Compute(pp, H).por.isStale <==> SGt(Compute(pp, H).por.stale, Compute(pp, H).por.maxs))
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? ==> (Compute(pp, H).por.dev.N? <==> !SNullish(SRF(pp, "reserves_reported_usd")) && Compute(pp, H).croot.NodeV? && (SGt(Compute(pp, H).croot.nd.sum, Fin(0.0)) || SRep(pp) == Fin(0.0)))
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? && Compute(pp, H).por.dev.N? && !SGt(Compute(pp, H).croot.nd.sum, Fin(0.0)) ==> Compute(pp, H).por.dev.n == Fin(0.0)
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? ==> (Compute(pp, H).por.breach <==> Compute(pp, H).por.dev.N? && SGt(Compute(pp, H).por.dev.n, SBound(pp)))
{
  FactsP(pp, H);
  var o := Compute(pp, H);
  if o.Out? {
    PorEq(pp, o.croot);
    if STruthy(SRound(pp)) {
      var rep := if SNullish(SRF(pp, "reserves_reported_usd")) then NoNum else N(SRep(pp));
      assert o.por == PorCore(SNum(SRF(pp, "updated_at_seconds"), 0.0), SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNum(SRF(pp, "max_staleness_seconds"), 86400.0), rep, SBound(pp), SOr(SRF(pp, "round_id"), JNull), SOr(SRF(pp, "deviation_bound_pct"), JNull), o.croot);
      PorCoreA(SNum(SRF(pp, "updated_at_seconds"), 0.0), SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNum(SRF(pp, "max_staleness_seconds"), 86400.0), rep, SBound(pp), SOr(SRF(pp, "round_id"), JNull), SOr(SRF(pp, "deviation_bound_pct"), JNull), o.croot);
    }
  }
}
lemma GB2(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? && Compute(pp, H).por.dev.N? ==> Compute(pp, H).croot.NodeV?
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? && Compute(pp, H).por.dev.N? && Compute(pp, H).por.dev.n.Fin? && Compute(pp, H).por.dev.n.r < 1000000000000000000000.0 ==> Compute(pp, H).por.dev.n.r >= 0.0 && (Compute(pp, H).por.dev.n.r * 10000.0).Floor as real == Compute(pp, H).por.dev.n.r * 10000.0
  ensures Compute(pp, H).Out? && Compute(pp, H).por.Por? && Compute(pp, H).por.dev.N? && Compute(pp, H).croot.nd.sum.Fin? && Compute(pp, H).croot.nd.sum.r > 0.0 && SRep(pp).Fin? && SSmall(SRep(pp).r - Compute(pp, H).croot.nd.sum.r) && SSmall(SAbs(SRep(pp).r - Compute(pp, H).croot.nd.sum.r) / Compute(pp, H).croot.nd.sum.r * 100.0) && SAbs(SRep(pp).r - Compute(pp, H).croot.nd.sum.r) / Compute(pp, H).croot.nd.sum.r * 100.0 < 1000000000000000000000.0 ==> Compute(pp, H).por.dev.n.Fin? && Compute(pp, H).por.dev.n.r * 10000.0 - 0.5 <= SAbs(SRep(pp).r - Compute(pp, H).croot.nd.sum.r) / Compute(pp, H).croot.nd.sum.r * 1000000.0 < Compute(pp, H).por.dev.n.r * 10000.0 + 0.5
{
  FactsP(pp, H);
  var o := Compute(pp, H);
  if o.Out? {
    PorEq(pp, o.croot);
    if STruthy(SRound(pp)) {
      var upd, now, maxs := SNum(SRF(pp, "updated_at_seconds"), 0.0), SNum(SRF(pp, "current_timestamp_seconds"), 0.0), SNum(SRF(pp, "max_staleness_seconds"), 86400.0);
      var rid, bnd := SOr(SRF(pp, "round_id"), JNull), SOr(SRF(pp, "deviation_bound_pct"), JNull);
      if SNullish(SRF(pp, "reserves_reported_usd")) {
        assert o.por == PorCore(upd, now, maxs, NoNum, SBound(pp), rid, bnd, o.croot);
        PorCoreA(upd, now, maxs, NoNum, SBound(pp), rid, bnd, o.croot);
        PorCoreC(upd, now, maxs, NoNum, SBound(pp), rid, bnd, o.croot);
      } else {
        var rep := SRep(pp);
        assert o.por == PorCore(upd, now, maxs, N(rep), SBound(pp), rid, bnd, o.croot);
        PorCoreA(upd, now, maxs, N(rep), SBound(pp), rid, bnd, o.croot);
        PorCoreC(upd, now, maxs, N(rep), SBound(pp), rid, bnd, o.croot);
      }
    }
  }
}
lemma GC(pp: Opt, H: seq<int> -> seq<int>)
  ensures Compute(pp, H).Out? ==> (Compute(pp, H).comp.composed <==> SCompOn(pp)) && Compute(pp, H).comp.note == (if Compute(pp, H).comp.composed then NOTE_ON else NOTE_OFF) && Compute(pp, H).comp.source == (if Compute(pp, H).comp.composed then SOr(SM(SF(pp, U("storage_proof_composition")).v, U("source")), JStr(U("vr-1"))) else JNull)
{
  Facts(pp, H);
  if pp.Some? && pp.v != JNull {
    MemEq(pp.v, U("storage_proof_composition"));
    var c := SF(pp, U("storage_proof_composition"));
    if c.Some? { MemEq(c.v, U("verified")); MemEq(c.v, U("source")); }
  }
}

// ---- Witnesses ----
// Number() of other values: true is 1, [7] is 7, {} is NaN, "" is 0, and a missing value reads as the default.
lemma WitnessNumber()
  ensures NumOr(Some(JBool(true)), 0.0) == Fin(1.0) && NumOr(Some(JArr([JNum(7.0)])), 0.0) == Fin(7.0) && NumOr(Some(JObj([])), 0.0) == NaN
  ensures NumOr(Some(JStr([])), 0.0) == Fin(0.0) && NumOr(None, 86400.0) == Fin(86400.0) && NumOr(Some(JNull), 5.0) == Fin(5.0)
{
  reveal StringToNumber();
}
// Deviation: reported 105 against a root sum of 100 is exactly 5 percent, and 100.00005 rounds up to 0.0001.
lemma WitnessDeviation()
  ensures Fixed4(Fin(5.0)) == Fin(5.0) && Fixed4(Fin(0.00005)) == Fin(0.0001) && Fixed4(Fin(0.000049)) == Fin(0.0)
  ensures AbsN(Fin(105.0 - 100.0)) == Fin(5.0) && !GtN(Fin(5.0), Fin(5.0)) && GtN(Fin(5.0001), Fin(5.0))
{
}
