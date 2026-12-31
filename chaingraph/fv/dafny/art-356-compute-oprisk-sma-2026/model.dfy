// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
// The tool works in binary64. V is such a value: a finite one carries its exact rational value.
datatype V = Fin(x: real) | Inf(neg: bool) | NaN
datatype N = Conv(v: V) | Throws
const Two52: real := 4503599627370496.0
const Two53: real := 9007199254740992.0
function Pow2(e: int): real decreases (if e >= 0 then e else -e) { if e == 0 then 1.0 else if e > 0 then 2.0 * Pow2(e - 1) else Pow2(e + 1) / 2.0 }
datatype Sc = Sc(y: real, e: int)
// Scale a positive value into [2^52, 2^53), or as low as the smallest exponent allows.
function Norm(y: real, e: int): Sc requires y > 0.0 && e >= -1074
  decreases (if y >= Two53 then 1 else 0), (if y >= Two53 then y else 0.0), e + 1074
{
  if y >= Two53 then Norm(y / 2.0, e + 1) else if y < Two52 && e > -1074 then Norm(y * 2.0, e - 1) else Sc(y, e)
}
// Round to a whole number, ties to even.
function Even(y: real): int { var f := y.Floor; var d := y - f as real; if d > 0.5 || (d == 0.5 && f % 2 == 1) then f + 1 else f }
function Pos(a: real): V requires a > 0.0 {
  var s := Norm(a, 0);
  var q := Even(s.y);
  if s.e > 971 || (s.e == 971 && q >= 9007199254740992) then Inf(false) else Fin(q as real * Pow2(s.e))
}
function Negate(v: V): V { match v case Fin(x) => Fin(-x) case Inf(n) => Inf(!n) case NaN => NaN }
// Nearest binary64 of an exact value.
function Fl(a: real): V { if a == 0.0 then Fin(0.0) else if a > 0.0 then Pos(a) else Negate(Pos(-a)) }
function Add(a: V, b: V): V {
  if a.NaN? || b.NaN? then NaN else if a.Inf? && b.Inf? then (if a.neg == b.neg then a else NaN) else if a.Inf? then a else if b.Inf? then b else Fl(a.x + b.x)
}
// Math.round(v * 100) / 100, and 0 for a value that is not finite.
function R2(v: V): V {
  if !v.Fin? then Fin(0.0) else
    var m := Fl(v.x * 100.0);
    if !m.Fin? then m else Fl((m.x + 0.5).Floor as real / 100.0)
}
function SafeNum(n: N): V { if n.Conv? && n.v.Fin? then n.v else Fin(0.0) }
// Number(v). Strings, lists and objects go through the parameter num.
function ToNumber(p: Opt, num: J -> N): N {
  if p.None? then Conv(NaN) else
    match p.v
    case JNull => Conv(Fin(0.0))
    case JBool(b) => Conv(Fin(if b then 1.0 else 0.0))
    case JNum(r, t) => Conv(Fin(r))
    case JStr(s) => num(p.v)
    case JArr(a) => num(p.v)
    case JObj(o) => num(p.v)
}
function Losses(pp: J): seq<J> { var p := Get(pp, "annual_op_losses"); if p.Some? && p.v.JArr? then p.v.a else [] }
predicate Faults(pp: J, num: J -> N) {
  ToNumber(Get(pp, "ildc_avg"), num).Throws? || ToNumber(Get(pp, "sc_avg"), num).Throws? || ToNumber(Get(pp, "fc_avg"), num).Throws? ||
  exists i :: 0 <= i < |Losses(pp)| && ToNumber(Some(Losses(pp)[i]), num).Throws?
}
function Reduce(acc: V, s: seq<J>, num: J -> N): V decreases |s| { if |s| == 0 then acc else Reduce(Add(acc, SafeNum(ToNumber(Some(s[0]), num))), s[1..], num) }
function AvgOf(pp: J, num: J -> N): V { R2(Over(Reduce(Fin(0.0), Losses(pp), num), |Losses(pp)|)) }
function Prod(a: real, b: real): real { a * b }
const C12: real := (1080863910568919.0 / 9007199254740992.0)
const C15: real := (5404319552844595.0 / 36028797018963968.0)
const C18: real := (3242591731706757.0 / 18014398509481984.0)
const E1: real := (3869226701182825.0 / 2251799813685248.0)
function Min(a: V, c: real): V { if a.Fin? && a.x <= c then a else if a.Inf? && a.neg then a else Fin(c) }
function Max0(a: V): V { if a.Fin? && a.x > 0.0 then a else if a.Inf? && !a.neg then a else Fin(0.0) }
function Times(c: real, v: V): V { match v case Fin(x) => Fl(c * x) case Inf(n) => Inf(n) case NaN => NaN }
datatype Out = Fault_ | Done(bi: V, bic: V, bucket: int, ilm: V, loss: V, avg: V, orc: V, rwa: V, ildc: V, sc: V, fc: V, neutral: bool,
                             constants: string, status: string)
function Model(pp: J, lg: V -> V, num: J -> N): Out {
  if Faults(pp, num) then Fault_ else
    var ildc := SafeNum(ToNumber(Get(pp, "ildc_avg"), num));
    var sc := SafeNum(ToNumber(Get(pp, "sc_avg"), num));
    var fc := SafeNum(ToNumber(Get(pp, "fc_avg"), num));
    var neutral := Get(pp, "use_us_ilm_neutralization") != Some(JBool(false));
    var bi := Max0(R2(Add(Add(ildc, sc), fc)));
    var b1 := Min(bi, 1000000000.0);
    var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0)));
    var b3 := Max0(Add(bi, Fin(-30000000000.0)));
    var bic := R2(Add(Add(Times(C12, b1), Times(C15, b2)), Times(C18, b3)));
    var bucket := if b3 != Fin(0.0) then 3 else if b2 != Fin(0.0) then 2 else 1;
    var used := !neutral && |Losses(pp)| >= 5;
    var avg := if used then AvgOf(pp, num) else Fin(0.0);
    var loss := if used then R2(Times(15.0, avg)) else Fin(0.0);
    var ilm := if used && bic.Fin? && bic.x > 0.0 then lg(Add(Fin(E1), Quo(loss, bic.x))) else Fin(1.0);
    var orc := R2(if bic.Fin? && ilm.Fin? then Fl(Prod(bic.x, ilm.x)) else NaN);
    Done(bi, bic, bucket, R2(ilm), loss, avg, orc, R2(Times(12.5, orc)), R2(ildc), R2(sc), R2(fc), neutral,
         "BASEL-SMA-US-2026-PROPOSAL-2026-03-19", "proposed")
}
function Over(v: V, n: int): V { match v case Fin(x) => if n <= 0 then NaN else Fl(x / n as real) case Inf(g) => Inf(g) case NaN => NaN }
function Quo(v: V, d: real): V requires d > 0.0 { match v case Fin(x) => Fl(x / d) case Inf(g) => Inf(g) case NaN => NaN }
// SPEC
function R2S(v: V): V { if v.Fin? then (var m := Fl(v.x * 100.0); if m.Fin? then Fl((m.x + 0.5).Floor as real / 100.0) else m) else Fin(0.0) }
function Field(pp: J, k: string, num: J -> N): V { SafeNum(ToNumber(Get(pp, k), num)) }
function SumTo(s: seq<J>, n: nat, num: J -> N): V requires n <= |s| { if n == 0 then Fin(0.0) else Add(SumTo(s, n - 1, num), SafeNum(ToNumber(Some(s[n - 1]), num))) }
predicate Used(pp: J) { Get(pp, "use_us_ilm_neutralization") == Some(JBool(false)) && |Losses(pp)| >= 5 }
lemma Pow2Pos(e: int)
  ensures Pow2(e) > 0.0
  decreases (if e >= 0 then e else -e)
{ if e > 0 { Pow2Pos(e - 1); } else if e < 0 { Pow2Pos(e + 1); } }
lemma MulPos(a: real, b: real)
  requires a > 0.0 && b > 0.0
  ensures a * b > 0.0
{}
lemma NormRange(y: real, e: int)
  requires y > 0.0 && e >= -1074
  ensures var s := Norm(y, e); s.y < 9007199254740992.0 && (s.y >= 4503599627370496.0 || s.e == -1074) && s.e >= -1074 && s.y > 0.0 && s.y * Pow2(s.e) == y * Pow2(e)
  decreases (if y >= Two53 then 1 else 0), (if y >= Two53 then y else 0.0), e + 1074
{
  if y >= Two53 { NormRange(y / 2.0, e + 1); assert Pow2(e + 1) == 2.0 * Pow2(e) by { if e < 0 { assert Pow2(e) == Pow2(e + 1) / 2.0; } } }
  else if y < Two52 && e > -1074 { NormRange(y * 2.0, e - 1); assert Pow2(e) == 2.0 * Pow2(e - 1) by { if e <= 0 { assert Pow2(e - 1) == Pow2(e) / 2.0; } } }
}
lemma EvenNear(y: real)
  ensures -0.5 <= Even(y) as real - y <= 0.5
  ensures (Even(y) as real - y == 0.5 || y - Even(y) as real == 0.5) ==> Even(y) % 2 == 0
{}
lemma NormBig(y: real, e: int, k: nat)
  requires y > 0.0 && e >= -1074 && k <= e + 1074 && y * Pow2(k) >= 1.0
  ensures Norm(y, e).y >= 1.0
  decreases (if y >= Two53 then 1 else 0), (if y >= Two53 then y else 0.0), e + 1074
{
  if y >= Two53 { assert (y / 2.0) * Pow2(0) >= 1.0; NormBig(y / 2.0, e + 1, 0); }
  else if y < Two52 && e > -1074 {
    if k == 0 { assert (y * 2.0) * Pow2(0) >= 1.0; NormBig(y * 2.0, e - 1, 0); }
    else { assert (y * 2.0) * Pow2(k - 1) == y * Pow2(k); NormBig(y * 2.0, e - 1, k - 1); }
  }
}
lemma PosSign(a: real)
  requires a > 0.0
  ensures var v := Pos(a); (v.Fin? && v.x >= 0.0) || v == Inf(false)
{
  var s := Norm(a, 0); NormRange(a, 0); Pow2Pos(s.e);
  if Even(s.y) > 0 { MulPos(Even(s.y) as real, Pow2(s.e)); } else { assert Even(s.y) == 0; }
}
lemma PosBig(a: real)
  requires a >= 1.0 / 1073741824.0
  ensures var v := Pos(a); (v.Fin? && v.x > 0.0) || v == Inf(false)
{
  var s := Norm(a, 0); NormRange(a, 0); Pow2Pos(s.e);
  assert Pow2(30) == 1073741824.0 by { assert Pow2(10) == 1024.0; assert Pow2(20) == 1048576.0; }
  NormBig(a, 0, 30);
  EvenNear(s.y);
  assert s.y >= 1.0;
  var q := Even(s.y);
  assert q >= s.y.Floor >= 1;
  MulPos(q as real, Pow2(s.e));
  assert Pos(a) == (if s.e > 971 || (s.e == 971 && q >= 9007199254740992) then Inf(false) else Fin(q as real * Pow2(s.e)));
}
lemma Signs(a: real)
  ensures a < 0.0 ==> Max0(Fl(a)) == Fin(0.0)
  ensures a >= 1.0 / 1073741824.0 ==> Max0(Fl(a)) == Fl(a) && Fl(a) != Fin(0.0)
  ensures a == 0.0 ==> Max0(Fl(a)) == Fin(0.0)
{
  if a < 0.0 { PosSign(-a); } else if a >= 1.0 / 1073741824.0 { PosBig(a); }
}
lemma ReduceIs(s: seq<J>, i: nat, num: J -> N)
  requires i <= |s|
  ensures Reduce(SumTo(s, i, num), s[i..], num) == SumTo(s, |s|, num)
  decreases |s| - i
{
  if i < |s| { assert s[i..][1..] == s[i + 1..]; ReduceIs(s, i + 1, num); }
}
lemma Low(bi: V)
  requires bi.Fin? && 0.0 <= bi.x <= 1000000000.0
  ensures var b1 := Min(bi, 1000000000.0); var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(bi, Fin(-30000000000.0))); b1 == bi && b2 == Fin(0.0) && b3 == Fin(0.0) && Times(C15, b2) == Fin(0.0) && Times(C18, b3) == Fin(0.0)
{
  hide Fl, R2, Times;
  Signs(bi.x - 1000000000.0); Signs(bi.x - 30000000000.0);
  reveal Times; assert Times(C15, Fin(0.0)) == Fin(0.0) && Times(C18, Fin(0.0)) == Fin(0.0) by { reveal Fl; }
}
lemma Middle(bi: V)
  requires bi.Fin? && 1000000000.0 + 1.0 / 1073741824.0 <= bi.x <= 30000000000.0
  ensures var b1 := Min(bi, 1000000000.0); var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(bi, Fin(-30000000000.0))); b1 == Fin(1000000000.0) && b2 == Fl(bi.x - 1000000000.0) && b2 != Fin(0.0) && b3 == Fin(0.0) && Times(C18, b3) == Fin(0.0)
{
  hide Fl, R2, Times;
  Signs(bi.x - 1000000000.0); Signs(bi.x - 30000000000.0);
  assert Times(C18, Fin(0.0)) == Fin(0.0) by { reveal Times, Fl; }
}
lemma High(bi: V)
  requires bi == Inf(false) || (bi.Fin? && bi.x >= 30000000000.0 + 1.0 / 1073741824.0)
  ensures var b1 := Min(bi, 1000000000.0); var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(bi, Fin(-30000000000.0))); b1 == Fin(1000000000.0) && b2 == Fl(29000000000.0) && b2 != Fin(0.0) && b3 == Add(bi, Fin(-30000000000.0)) && b3 != Fin(0.0)
{
  hide Fl, R2, Times;
  Signs(29000000000.0);
  if bi.Fin? { Signs(bi.x - 30000000000.0); }
}
lemma BiSign(v: V)
  ensures var bi := Max0(R2(v)); bi != Inf(true) && !bi.NaN? && (bi.Fin? ==> bi.x >= 0.0)
{
  if v.Fin? {
    var m := Fl(v.x * 100.0);
    if m.Fin? {
      var a := (m.x + 0.5).Floor as real / 100.0;
      if a > 0.0 { PosSign(a); } else if a < 0.0 { PosSign(-a); }
    }
  }
}
lemma R2Same(v: V)
  ensures R2S(v) == R2(v)
{}
lemma SumIs(pp: J, num: J -> N)
  ensures Reduce(Fin(0.0), Losses(pp), num) == SumTo(Losses(pp), |Losses(pp)|, num)
{ ReduceIs(Losses(pp), 0, num); assert Losses(pp)[0..] == Losses(pp); }
lemma Echo(v: V)
  requires var bi := Max0(R2(v)); bi != Inf(true)
  ensures var r := R2S(v); Max0(R2(v)) == (if (r.Fin? && r.x <= 0.0) || r == Inf(true) || r.NaN? then Fin(0.0) else r)
{}
lemma ModelIs(pp: J, lg: V -> V, num: J -> N)
  requires Model(pp, lg, num).Done?
  ensures var o := Model(pp, lg, num);
    o.bi == Max0(R2(Add(Add(Field(pp, "ildc_avg", num), Field(pp, "sc_avg", num)), Field(pp, "fc_avg", num))))
  ensures var o := Model(pp, lg, num); var b1 := Min(o.bi, 1000000000.0); var b2 := Max0(Add(Min(o.bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(o.bi, Fin(-30000000000.0)));
    o.bic == R2(Add(Add(Times(C12, b1), Times(C15, b2)), Times(C18, b3))) && o.bucket == (if b3 != Fin(0.0) then 3 else if b2 != Fin(0.0) then 2 else 1)
  ensures var o := Model(pp, lg, num); var used := !o.neutral && |Losses(pp)| >= 5;
    o.neutral == (Get(pp, "use_us_ilm_neutralization") != Some(JBool(false)))
  ensures var o := Model(pp, lg, num); var used := !o.neutral && |Losses(pp)| >= 5;
    o.avg == (if used then AvgOf(pp, num) else Fin(0.0))
  ensures var o := Model(pp, lg, num); var used := !o.neutral && |Losses(pp)| >= 5;
    o.loss == (if used then R2(Times(15.0, o.avg)) else Fin(0.0))
  ensures var o := Model(pp, lg, num); var used := !o.neutral && |Losses(pp)| >= 5;
    used && o.bic.Fin? && o.bic.x > 0.0 ==> o.ilm == R2(lg(Add(Fin(E1), Quo(o.loss, o.bic.x))))
  ensures var o := Model(pp, lg, num); var used := !o.neutral && |Losses(pp)| >= 5;
    used && o.bic.Fin? && o.bic.x > 0.0 ==> var m := lg(Add(Fin(E1), Quo(o.loss, o.bic.x))); o.orc == R2(if m.Fin? then Fl(Prod(o.bic.x, m.x)) else NaN)
  ensures var o := Model(pp, lg, num); var used := !o.neutral && |Losses(pp)| >= 5;
    !(used && o.bic.Fin? && o.bic.x > 0.0) ==> o.ilm == R2(Fin(1.0)) && o.orc == R2(if o.bic.Fin? then Fl(Prod(o.bic.x, 1.0)) else NaN)
  ensures var o := Model(pp, lg, num); o.rwa == R2(Times(12.5, o.orc))
  ensures var o := Model(pp, lg, num); o.ildc == R2(Field(pp, "ildc_avg", num)) && o.sc == R2(Field(pp, "sc_avg", num)) && o.fc == R2(Field(pp, "fc_avg", num))
  ensures var o := Model(pp, lg, num); o.constants == "BASEL-SMA-US-2026-PROPOSAL-2026-03-19" && o.status == "proposed"
{ hide Fl, R2, Times, AvgOf, Reduce, Prod; }
lemma TimesFin(c: real, v: V)
  requires v.Fin?
  ensures Times(c, v) == Fl(c * v.x)
{}
lemma BucketLow(bi: V, bic: V, b: int)
  requires bi != Inf(true) && !bi.NaN? && (bi.Fin? ==> bi.x >= 0.0)
  requires var b1 := Min(bi, 1000000000.0); var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(bi, Fin(-30000000000.0)));
    bic == R2(Add(Add(Times(C12, b1), Times(C15, b2)), Times(C18, b3))) && b == (if b3 != Fin(0.0) then 3 else if b2 != Fin(0.0) then 2 else 1)
  requires bi.Fin? && bi.x <= 1000000000.0
  ensures b == 1 && bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * bi.x), Fin(0.0)), Fin(0.0)))
{
  hide Fl, R2, R2S, Add, Times, Max0, Min;
  Low(bi);
  TimesFin(C12, bi);
  R2Same(Add(Add(Times(C12, bi), Fin(0.0)), Fin(0.0)));
}
lemma BucketMiddle(bi: V, bic: V, b: int)
  requires bi != Inf(true) && !bi.NaN? && (bi.Fin? ==> bi.x >= 0.0)
  requires var b1 := Min(bi, 1000000000.0); var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(bi, Fin(-30000000000.0)));
    bic == R2(Add(Add(Times(C12, b1), Times(C15, b2)), Times(C18, b3))) && b == (if b3 != Fin(0.0) then 3 else if b2 != Fin(0.0) then 2 else 1)
  requires bi.Fin? && 1000000000.0 + 1.0 / 1073741824.0 <= bi.x <= 30000000000.0
  ensures b == 2 && bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0), Times(5404319552844595.0 / 36028797018963968.0, Fl(bi.x - 1000000000.0))), Fin(0.0)))
{
  hide Fl, R2, R2S, Add, Times, Max0, Min;
  R2Same(Add(Add(Times(C12, Min(bi, 1000000000.0)), Times(C15, Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))))), Times(C18, Max0(Add(bi, Fin(-30000000000.0))))));
  Middle(bi); reveal Times; assert Times(C12, Fin(1000000000.0)) == Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0);
}
lemma BucketHigh(bi: V, bic: V, b: int)
  requires bi != Inf(true) && !bi.NaN? && (bi.Fin? ==> bi.x >= 0.0)
  requires var b1 := Min(bi, 1000000000.0); var b2 := Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))); var b3 := Max0(Add(bi, Fin(-30000000000.0)));
    bic == R2(Add(Add(Times(C12, b1), Times(C15, b2)), Times(C18, b3))) && b == (if b3 != Fin(0.0) then 3 else if b2 != Fin(0.0) then 2 else 1)
  requires bi.Inf? || bi.x >= 30000000000.0 + 1.0 / 1073741824.0
  ensures b == 3 && bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0), Times(5404319552844595.0 / 36028797018963968.0, Fl(29000000000.0))), Times(3242591731706757.0 / 18014398509481984.0, Add(bi, Fin(-30000000000.0)))))
{
  hide Fl, R2, R2S, Add, Times, Max0, Min;
  R2Same(Add(Add(Times(C12, Min(bi, 1000000000.0)), Times(C15, Max0(Add(Min(bi, 30000000000.0), Fin(-1000000000.0))))), Times(C18, Max0(Add(bi, Fin(-30000000000.0))))));
  High(bi); reveal Times; assert Times(C12, Fin(1000000000.0)) == Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0);
}
method TwinCompute(pp: J, lg: V -> V, num: J -> N) returns (o: Out)
  ensures o.Fault_? <==> Faults(pp, num)
  ensures o.Done? ==> var r := R2S(Add(Add(Field(pp, "ildc_avg", num), Field(pp, "sc_avg", num)), Field(pp, "fc_avg", num))); o.bi == (if (r.Fin? && r.x <= 0.0) || r == Inf(true) || r.NaN? then Fin(0.0) else r)
  ensures o.Done? && o.bi.Fin? && o.bi.x <= 1000000000.0 ==> o.bucket == 1 && o.bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * o.bi.x), Fin(0.0)), Fin(0.0)))
  ensures o.Done? && o.bi.Fin? && 1000000000.0 + 1.0 / 1073741824.0 <= o.bi.x <= 30000000000.0 ==> o.bucket == 2 && o.bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0), Times(5404319552844595.0 / 36028797018963968.0, Fl(o.bi.x - 1000000000.0))), Fin(0.0)))
  ensures o.Done? && (o.bi.Inf? || o.bi.x >= 30000000000.0 + 1.0 / 1073741824.0) ==> o.bucket == 3 && o.bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0), Times(5404319552844595.0 / 36028797018963968.0, Fl(29000000000.0))), Times(3242591731706757.0 / 18014398509481984.0, Add(o.bi, Fin(-30000000000.0)))))
  ensures o.Done? ==> (o.neutral <==> Get(pp, "use_us_ilm_neutralization") != Some(JBool(false)))
  ensures o.Done? && !Used(pp) ==> o.avg == Fin(0.0) && o.loss == Fin(0.0)
  ensures o.Done? && Used(pp) ==> o.avg == R2S(Over(SumTo(Losses(pp), |Losses(pp)|, num), |Losses(pp)|))
  ensures o.Done? && Used(pp) ==> o.loss == R2S(Times(15.0, o.avg))
  ensures o.Done? && Used(pp) && o.bic.Fin? && o.bic.x > 0.0 ==> var m := lg(Add(Fin(3869226701182825.0 / 2251799813685248.0), Quo(o.loss, o.bic.x))); o.ilm == R2S(m) && o.orc == R2S(if m.Fin? then Fl(Prod(o.bic.x, m.x)) else NaN)
  ensures o.Done? && !(Used(pp) && o.bic.Fin? && o.bic.x > 0.0) ==> o.ilm == R2S(Fin(1.0)) && o.orc == R2S(if o.bic.Fin? then Fl(Prod(o.bic.x, 1.0)) else NaN)
  ensures o.Done? ==> o.rwa == R2S(Times(12.5, o.orc))
  ensures o.Done? ==> o.ildc == R2S(Field(pp, "ildc_avg", num)) && o.sc == R2S(Field(pp, "sc_avg", num)) && o.fc == R2S(Field(pp, "fc_avg", num))
  ensures o.Done? ==> o.constants == "BASEL-SMA-US-2026-PROPOSAL-2026-03-19" && o.status == "proposed"
{
  o := Model(pp, lg, num);
  hide Fl, R2, R2S, Add, Times, Reduce, SumTo, Over, Quo, Faults, Max0, Min, Field, Prod;
  forall v: V ensures R2S(v) == R2(v) { R2Same(v); }
  if o.Done? {
    ModelIs(pp, lg, num);
    var v := Add(Add(Field(pp, "ildc_avg", num), Field(pp, "sc_avg", num)), Field(pp, "fc_avg", num));
    BiSign(v);
    Echo(v);
    if o.bi.Fin? && o.bi.x <= 1000000000.0 { BucketLow(o.bi, o.bic, o.bucket); }
    if o.bi.Fin? && 1000000000.0 + 1.0 / 1073741824.0 <= o.bi.x <= 30000000000.0 { BucketMiddle(o.bi, o.bic, o.bucket); }
    if o.bi.Inf? || o.bi.x >= 30000000000.0 + 1.0 / 1073741824.0 { BucketHigh(o.bi, o.bic, o.bucket); }
    var used := Used(pp) && o.bic.Fin? && o.bic.x > 0.0;
    if used {
      var m := lg(Add(Fin(E1), Quo(o.loss, o.bic.x)));
      assert E1 == 3869226701182825.0 / 2251799813685248.0;
      R2Same(m); R2Same(if m.Fin? then Fl(Prod(o.bic.x, m.x)) else NaN);
      assert o.ilm == R2S(m);
      assert o.orc == R2S(if m.Fin? then Fl(Prod(o.bic.x, m.x)) else NaN);
    } else {
      R2Same(Fin(1.0)); R2Same(if o.bic.Fin? then Fl(Prod(o.bic.x, 1.0)) else NaN);
    }
    if Used(pp) { SumIs(pp, num); assert AvgOf(pp, num) == R2(Over(SumTo(Losses(pp), |Losses(pp)|, num), |Losses(pp)|)); }
  }
}
method AssertSpec(pp: J, lg: V -> V, num: J -> N) {
  hide *;
  var o := TwinCompute(pp, lg, num);
  assert o.Fault_? <==> Faults(pp, num);
  assert o.Done? ==> var r := R2S(Add(Add(Field(pp, "ildc_avg", num), Field(pp, "sc_avg", num)), Field(pp, "fc_avg", num))); o.bi == (if (r.Fin? && r.x <= 0.0) || r == Inf(true) || r.NaN? then Fin(0.0) else r);
  assert o.Done? && o.bi.Fin? && o.bi.x <= 1000000000.0 ==> o.bucket == 1 && o.bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * o.bi.x), Fin(0.0)), Fin(0.0)));
  assert o.Done? && o.bi.Fin? && 1000000000.0 + 1.0 / 1073741824.0 <= o.bi.x <= 30000000000.0 ==> o.bucket == 2 && o.bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0), Times(5404319552844595.0 / 36028797018963968.0, Fl(o.bi.x - 1000000000.0))), Fin(0.0)));
  assert o.Done? && (o.bi.Inf? || o.bi.x >= 30000000000.0 + 1.0 / 1073741824.0) ==> o.bucket == 3 && o.bic == R2S(Add(Add(Fl((1080863910568919.0 / 9007199254740992.0) * 1000000000.0), Times(5404319552844595.0 / 36028797018963968.0, Fl(29000000000.0))), Times(3242591731706757.0 / 18014398509481984.0, Add(o.bi, Fin(-30000000000.0)))));
  assert o.Done? ==> (o.neutral <==> Get(pp, "use_us_ilm_neutralization") != Some(JBool(false)));
  assert o.Done? && !Used(pp) ==> o.avg == Fin(0.0) && o.loss == Fin(0.0);
  assert o.Done? && Used(pp) ==> o.avg == R2S(Over(SumTo(Losses(pp), |Losses(pp)|, num), |Losses(pp)|));
  assert o.Done? && Used(pp) ==> o.loss == R2S(Times(15.0, o.avg));
  assert o.Done? && Used(pp) && o.bic.Fin? && o.bic.x > 0.0 ==> var m := lg(Add(Fin(3869226701182825.0 / 2251799813685248.0), Quo(o.loss, o.bic.x))); o.ilm == R2S(m) && o.orc == R2S(if m.Fin? then Fl(Prod(o.bic.x, m.x)) else NaN);
  assert o.Done? && !(Used(pp) && o.bic.Fin? && o.bic.x > 0.0) ==> o.ilm == R2S(Fin(1.0)) && o.orc == R2S(if o.bic.Fin? then Fl(Prod(o.bic.x, 1.0)) else NaN);
  assert o.Done? ==> o.rwa == R2S(Times(12.5, o.orc));
  assert o.Done? ==> o.ildc == R2S(Field(pp, "ildc_avg", num)) && o.sc == R2S(Field(pp, "sc_avg", num)) && o.fc == R2S(Field(pp, "fc_avg", num));
  assert o.Done? ==> o.constants == "BASEL-SMA-US-2026-PROPOSAL-2026-03-19" && o.status == "proposed";
}
lemma ExampleTies()
{
  assert Even(2.5) == 2 && Even(3.5) == 4 && Even(2.4) == 2 && Even(2.6) == 3;
  assert Pow2(3) == 8.0 && Pow2(-2) == 0.25;
  assert Add(Inf(true), Inf(false)) == NaN && Add(Inf(true), Fin(1.0)) == Inf(true) && Negate(Inf(true)) == Inf(false);
  assert Add(NaN, Fin(1.0)) == NaN && Add(Fin(1.0), NaN) == NaN && Add(Inf(false), Inf(false)) == Inf(false) && Prod(2.0, 3.0) == 6.0;
  assert Max0(Inf(true)) == Fin(0.0) && Max0(Inf(false)) == Inf(false) && Min(Inf(false), 2.0) == Fin(2.0) && Min(Fin(1.0), 2.0) == Fin(1.0);
}
lemma ExampleKinds(num: J -> N)
{
  assert ToNumber(None, num) == Conv(NaN) && ToNumber(Some(JNull), num) == Conv(Fin(0.0)) && ToNumber(Some(JBool(true)), num) == Conv(Fin(1.0)) && ToNumber(Some(JBool(false)), num) == Conv(Fin(0.0));
  assert SafeNum(Conv(Inf(false))) == Fin(0.0) && SafeNum(Conv(NaN)) == Fin(0.0) && R2(Inf(false)) == Fin(0.0) && R2(NaN) == Fin(0.0);
}
