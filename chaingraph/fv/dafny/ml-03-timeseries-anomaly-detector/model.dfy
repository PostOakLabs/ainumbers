datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
function Abs(x: real): real { if x < 0.0 then -x else x }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
opaque function Mul(a: real, b: real): real { a * b }
predicate Truthy(j: J) { j.JO? || j.JA? || (j.JB? && j.b) || (j.JNum? && j.r != 0.0) || (j.JS? && |j.s| > 0) }
// Number(x) || d
function Or(p: J, k: string, d: real, number: J -> Opt<real>): real { var n := number(Get(p,k)); if n.Some? && n.x != 0.0 then n.x else d }
predicate Whole(x: real) { x == x.Floor as real }
function RawPeriods(p: J, number: J -> Opt<real>): real { var n := Or(p,"nPeriods",365.0,number); if n > 720.0 then 720.0 else n }
function Season(p: J, number: J -> Opt<real>): real { Or(p,"seasonPeriod",7.0,number) }
function Window(p: J, number: J -> Opt<real>): real { Or(p,"windowSize",21.0,number) }
function Threshold(p: J, number: J -> Opt<real>): real { Or(p,"zThreshold",3.0,number) }
function Injections(p: J, number: J -> Opt<real>): real { Or(p,"nAnomalies",3.0,number) }
function Count(a: real): nat { if a <= 0.0 then 0 else if Whole(a) then a.Floor else a.Floor + 1 }
function Start(p: J, number: J -> Opt<real>): int { if Window(p,number) > Season(p,number) then Window(p,number).Floor else Season(p,number).Floor }
function Room(p: J, number: J -> Opt<real>): int { RawPeriods(p,number).Floor - Start(p,number) - 20 }
predicate BadShape(p: J, number: J -> Opt<real>) {
  !Whole(RawPeriods(p,number)) || RawPeriods(p,number) < 2.0 || !Whole(Season(p,number)) || Season(p,number) < 1.0 || Season(p,number) > 1000000.0 ||
  !Whole(Window(p,number)) || Window(p,number) < 1.0 || Window(p,number) > 1000000.0 || Injections(p,number) > 50.0 ||
  (Injections(p,number) > 0.0 && (Room(p,number) < 1 || Room(p,number) < Count(Injections(p,number))))
}
datatype Lib = Lib(u: nat -> real, log: real -> real, sin: real -> real, cos: real -> real, sqrt: real -> real, pi: real, fl: real -> real)
function TrendMult(trend: J, t: nat, n: nat, L: Lib): real
  requires n >= 2
{
  var fl := L.fl;
  if !Truthy(trend) || trend == JS("flat") then 1.0
  else if trend == JS("growth") then fl(1.0 + fl(Mul(fl(Div(t as real, n as real)), fl(0.05))))
  else if trend == JS("decline") then fl(1.0 - fl(Mul(fl(Div(t as real, n as real)), fl(0.05))))
  else var mid := n / 2;
    if t < mid then fl(1.0 - fl(Mul(fl(Div(t as real, mid as real)), fl(0.30))))
    else fl(fl(0.70) + fl(Mul(fl(Div((t - mid) as real, mid as real)), fl(0.30))))
}
// Period t takes uniform draws 2t and 2t+1 for its noise.
function Randn(t: nat, L: Lib): real {
  var fl := L.fl;
  var u1 := fl(L.u(2*t) + fl(0.000000000000001));
  var u2 := L.u(2*t+1);
  fl(Mul(L.sqrt(fl(-2.0 * L.log(u1))), L.cos(fl(Mul(fl(2.0 * L.pi), u2)))))
}
function Base(trend: J, t: nat, n: nat, season: real, L: Lib): real
  requires n >= 2 && season != 0.0
{
  var fl := L.fl;
  var a := fl(Div(fl(Mul(fl(2.0 * L.pi), t as real)), season));
  var b := fl(Div(fl(Mul(fl(4.0 * L.pi), t as real)), season));
  var seas := fl(fl(Mul(fl(0.15), L.sin(a))) + fl(Mul(fl(0.05), L.sin(b))));
  var noise := fl(Mul(Randn(t,L), fl(0.04)));
  fl(Mul(fl(Mul(1000.0, TrendMult(trend,t,n,L))), fl(fl(1.0 + seas) + noise)))
}
datatype Hit = Hit(idx: int, next: nat)
function PlaceAt(k: nat, start: int, room: int, L: Lib): int { start + L.fl(Mul(L.u(k), room as real)).Floor }
// Adds injection number a at position i; x and y are its two uniform draws.
function Step(a: nat, s: seq<real>, i: int, x: real, y: real, L: Lib): seq<real> {
  var fl := L.fl;
  var dir := if x > fl(0.3) then 1.0 else -1.0;
  var mag := fl(2.5 + fl(Mul(y, 3.5)));
  var first := Bump(s, i, fl(Mul(fl(Mul(fl(Mul(dir, 1000.0)), fl(0.15))), mag)), L);
  if a == 1 && i + 1 < |s| then Bump(first, i+1, fl(Mul(fl(Mul(dir, 1000.0)), fl(0.08))), L) else first
}
// Draws positions from draw k until one is unused. Gives up after `fuel` draws.
function Place(k: nat, used: seq<int>, start: int, room: int, L: Lib, fuel: nat): Opt<Hit>
  decreases fuel
{
  if fuel == 0 then Nil else
    var idx := PlaceAt(k,start,room,L);
    if idx in used then Place(k+1, used, start, room, L, fuel-1) else Some(Hit(idx, k+1))
}
function Bump(s: seq<real>, i: int, by_: real, L: Lib): seq<real> {
  if 0 <= i < |s| then s[i := L.fl(s[i] + by_)] else s
}
// Injection number a onwards, out of count.
function Inject(a: nat, count: nat, k: nat, used: seq<int>, s: seq<real>, start: int, room: int, L: Lib): Opt<seq<real>>
  decreases count - a
{
  if a >= count then Some(s) else
    var h := Place(k, used, start, room, L, 200);
    if h.Nil? then Nil else
      var i := h.x.idx;
      var second := Step(a, s, i, L.u(h.x.next), L.u(h.x.next+1), L);
      Inject(a+1, count, h.x.next+2, used + [i], second, start, room, L)
}
function Series(p: J, number: J -> Opt<real>, L: Lib): Opt<seq<real>> {
  if BadShape(p,number) then Nil else
    var n: nat := RawPeriods(p,number).Floor;
    var base := seq(n, t requires 0 <= t < n => Base(Get(p,"trendType"), t, n, Season(p,number), L));
    Inject(0, Count(Injections(p,number)), 2*n, [], base, Start(p,number), Room(p,number), L)
}
function Sum(s: seq<real>, L: Lib): real
  decreases |s|
{
  if |s| == 0 then 0.0 else L.fl(Sum(s[..|s|-1],L) + s[|s|-1])
}
function SqSum(s: seq<real>, mu: real, L: Lib): real
  decreases |s|
{
  if |s| == 0 then 0.0 else var d := L.fl(s[|s|-1] - mu); L.fl(SqSum(s[..|s|-1],mu,L) + L.fl(Mul(d,d)))
}
function Z(s: seq<real>, t: nat, w: nat, L: Lib): real
  requires 1 <= w <= t < |s|
{
  var win := s[t-w..t];
  var mu := L.fl(Div(Sum(win,L), w as real));
  var std := L.fl(L.sqrt(L.fl(Div(SqSum(win,mu,L), w as real))) + L.fl(0.000001));
  var d := L.fl(s[t] - mu);
  if std != 0.0 then L.fl(Div(d, std)) else 0.0
}
function Fix(x: real, scale: real, L: Lib): real
  requires scale > 0.0
{
  if Abs(x) >= 1000000000000000000000.0 then x else
  var v := L.fl((Mul(Abs(x), scale) + 0.5).Floor as real / scale);
  if x < 0.0 then -v else v
}
datatype Flag = Flag(t: nat, z: real, severity: string, direction: string)
function Severity(z: real, L: Lib): string { if Abs(z) >= 5.0 then "HIGH" else if Abs(z) >= 3.5 then "MEDIUM" else "LOW" }
function FlagOf(t: nat, z: real, L: Lib): Flag { Flag(t, Fix(z,1000.0,L), Severity(z,L), if z > 0.0 then "Spike-Up" else "Spike-Down") }
// Flags for periods w up to (not including) end.
function Flags(s: seq<real>, w: nat, thr: real, end: nat, L: Lib): seq<Flag>
  requires 1 <= w && end <= |s|
  decreases end
{
  if end <= w then [] else
    var t := end - 1;
    Flags(s,w,thr,t,L) + (if Abs(Z(s,t,w,L)) >= thr then [FlagOf(t, Z(s,t,w,L), L)] else [])
}
function MaxAbs(f: seq<Flag>): real
  decreases |f|
{
  if |f| == 0 then 0.0 else var a := MaxAbs(f[..|f|-1]); var b := Abs(f[|f|-1].z); if b > a then b else a
}
function Tally(f: seq<Flag>, sev: string): nat
  decreases |f|
{
  if |f| == 0 then 0 else Tally(f[..|f|-1],sev) + (if f[|f|-1].severity == sev then 1 else 0)
}
datatype Out = Out(verdict: string, anomalies_flagged: nat, flag_rate: real, max_abs_z_score: real, high_severity_flags: nat, medium_severity_flags: nat,
  n_periods: nat, flagged_periods: seq<Flag>)
datatype Result = Outside | Done(d: Out, series: seq<real>, all: seq<Flag>)
lemma InjectLength(a: nat, count: nat, k: nat, used: seq<int>, s: seq<real>, start: int, room: int, L: Lib)
  ensures Inject(a,count,k,used,s,start,room,L).Some? ==> |Inject(a,count,k,used,s,start,room,L).x| == |s|
  decreases count - a
{
  if a < count {
    var h := Place(k, used, start, room, L, 200);
    if h.Some? {
      var i := h.x.idx;
      var second := Step(a, s, i, L.u(h.x.next), L.u(h.x.next+1), L);
      InjectLength(a+1, count, h.x.next+2, used + [i], second, start, room, L);
    }
  }
}
lemma FlagFacts(s: seq<real>, w: nat, thr: real, end: nat, L: Lib)
  requires 1 <= w && end <= |s|
  ensures forall f :: f in Flags(s,w,thr,end,L) ==> w <= f.t < end && Abs(Z(s,f.t,w,L)) >= thr && f == FlagOf(f.t, Z(s,f.t,w,L), L)
  ensures forall t: nat {:trigger Z(s,t,w,L)} :: w <= t < end && Abs(Z(s,t,w,L)) >= thr ==> FlagOf(t, Z(s,t,w,L), L) in Flags(s,w,thr,end,L)
  ensures forall i, k :: 0 <= i < k < |Flags(s,w,thr,end,L)| ==> Flags(s,w,thr,end,L)[i].t < Flags(s,w,thr,end,L)[k].t
  decreases end
{
  if end > w {
    FlagFacts(s,w,thr,end-1,L);
    var prev := Flags(s,w,thr,end-1,L);
    forall i | 0 <= i < |prev|
      ensures prev[i].t < end-1
    {
      assert prev[i] in prev;
    }
  }
}
lemma Rules(p: J, number: J -> Opt<real>, L: Lib)
  ensures RawPeriods(p,number) == (var v := number(Get(p,"nPeriods")); var r := if v.Some? && v.x != 0.0 then v.x else 365.0; if r > 720.0 then 720.0 else r)
  ensures Season(p,number) == (var v := number(Get(p,"seasonPeriod")); if v.Some? && v.x != 0.0 then v.x else 7.0)
  ensures Window(p,number) == (var v := number(Get(p,"windowSize")); if v.Some? && v.x != 0.0 then v.x else 21.0)
  ensures Threshold(p,number) == (var v := number(Get(p,"zThreshold")); if v.Some? && v.x != 0.0 then v.x else 3.0)
  ensures Injections(p,number) == (var v := number(Get(p,"nAnomalies")); if v.Some? && v.x != 0.0 then v.x else 3.0)
  ensures Room(p,number) == RawPeriods(p,number).Floor - (if Window(p,number) > Season(p,number) then Window(p,number).Floor else Season(p,number).Floor) - 20
  ensures forall k: nat, start: int, room: int {:trigger PlaceAt(k,start,room,L)} :: PlaceAt(k,start,room,L) == start + L.fl(Mul(L.u(k), room as real)).Floor
  ensures forall a: nat, s: seq<real>, i: int, x: real, y: real {:trigger Step(a,s,i,x,y,L)} :: 0 <= i && i + 1 < |s| ==> var dir := if x > L.fl(0.3) then 1.0 else -1.0; var first := s[i := L.fl(s[i] + L.fl(Mul(L.fl(Mul(L.fl(Mul(dir, 1000.0)), L.fl(0.15))), L.fl(2.5 + L.fl(Mul(y, 3.5))))))]; Step(a,s,i,x,y,L) == (if a == 1 then first[i+1 := L.fl(first[i+1] + L.fl(Mul(L.fl(Mul(dir, 1000.0)), L.fl(0.08))))] else first)
  ensures forall t: nat, w: nat, s: seq<real> {:trigger Z(s,t,w,L)} :: 1 <= w <= t < |s| ==> var mu := L.fl(Div(Sum(s[t-w..t],L), w as real)); var std := L.fl(L.sqrt(L.fl(Div(SqSum(s[t-w..t],mu,L), w as real))) + L.fl(0.000001)); Z(s,t,w,L) == (if std != 0.0 then L.fl(Div(L.fl(s[t] - mu), std)) else 0.0)
  ensures Sum([],L) == 0.0 && forall s: seq<real>, x: real {:trigger Sum(s+[x],L)} :: Sum(s+[x],L) == L.fl(Sum(s,L) + x)
  ensures forall mu: real {:trigger SqSum([],mu,L)} :: SqSum([],mu,L) == 0.0
  ensures forall s: seq<real>, x: real, mu: real {:trigger SqSum(s+[x],mu,L)} :: SqSum(s+[x],mu,L) == L.fl(SqSum(s,mu,L) + L.fl(Mul(L.fl(x - mu), L.fl(x - mu))))
  ensures forall f: seq<Flag>, x: Flag {:trigger MaxAbs(f+[x])} :: MaxAbs(f+[x]) >= Abs(x.z) && MaxAbs(f+[x]) >= MaxAbs(f) && (MaxAbs(f+[x]) == Abs(x.z) || MaxAbs(f+[x]) == MaxAbs(f))
  ensures MaxAbs([]) == 0.0 && Tally([],"HIGH") == 0
  ensures forall f: seq<Flag>, x: Flag, v: string {:trigger Tally(f+[x],v)} :: Tally(f+[x],v) == Tally(f,v) + (if x.severity == v then 1 else 0)
  ensures forall x: real, c: real {:trigger Fix(x,c,L)} :: c > 0.0 && Abs(x) < 1000000000000000000000.0 ==> Fix(x,c,L) == (if x < 0.0 then -L.fl((Mul(-x, c) + 0.5).Floor as real / c) else L.fl((Mul(x, c) + 0.5).Floor as real / c))
  ensures forall t: nat, n: nat, season: real, tr: J {:trigger Base(tr,t,n,season,L)} :: n >= 2 && season != 0.0 ==> Base(tr,t,n,season,L) == L.fl(Mul(L.fl(Mul(1000.0, TrendMult(tr,t,n,L))), L.fl(L.fl(1.0 + L.fl(L.fl(Mul(L.fl(0.15), L.sin(L.fl(Div(L.fl(Mul(L.fl(2.0 * L.pi), t as real)), season))))) + L.fl(Mul(L.fl(0.05), L.sin(L.fl(Div(L.fl(Mul(L.fl(4.0 * L.pi), t as real)), season))))))) + L.fl(Mul(L.fl(Mul(L.sqrt(L.fl(-2.0 * L.log(L.fl(L.u(2*t) + L.fl(0.000000000000001))))), L.cos(L.fl(Mul(L.fl(2.0 * L.pi), L.u(2*t+1)))))), L.fl(0.04))))))
  ensures forall t: nat, n: nat, tr: J {:trigger TrendMult(tr,t,n,L)} :: n >= 2 ==> TrendMult(tr,t,n,L) == (if !Truthy(tr) || tr == JS("flat") then 1.0 else if tr == JS("growth") then L.fl(1.0 + L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if tr == JS("decline") then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if t < n/2 then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, (n/2) as real)), L.fl(0.30)))) else L.fl(L.fl(0.70) + L.fl(Mul(L.fl(Div((t - n/2) as real, (n/2) as real)), L.fl(0.30)))))
{
  forall s: seq<real>, x: real
    ensures Sum(s+[x],L) == L.fl(Sum(s,L) + x)
  {
    assert (s+[x])[..|s+[x]|-1] == s;
  }
  forall s: seq<real>, x: real, mu: real
    ensures SqSum(s+[x],mu,L) == L.fl(SqSum(s,mu,L) + L.fl(Mul(L.fl(x - mu), L.fl(x - mu))))
  {
    assert (s+[x])[..|s+[x]|-1] == s;
  }
  forall f: seq<Flag>, x: Flag
    ensures MaxAbs(f+[x]) >= Abs(x.z) && MaxAbs(f+[x]) >= MaxAbs(f) && (MaxAbs(f+[x]) == Abs(x.z) || MaxAbs(f+[x]) == MaxAbs(f))
  {
    assert (f+[x])[..|f+[x]|-1] == f;
  }
  forall f: seq<Flag>, x: Flag, v: string
    ensures Tally(f+[x],v) == Tally(f,v) + (if x.severity == v then 1 else 0)
  {
    assert (f+[x])[..|f+[x]|-1] == f;
  }
  forall t: nat, n: nat, tr: J | n >= 2
    ensures TrendMult(tr,t,n,L) == (if !Truthy(tr) || tr == JS("flat") then 1.0 else if tr == JS("growth") then L.fl(1.0 + L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if tr == JS("decline") then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if t < n/2 then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, (n/2) as real)), L.fl(0.30)))) else L.fl(L.fl(0.70) + L.fl(Mul(L.fl(Div((t - n/2) as real, (n/2) as real)), L.fl(0.30)))))
  {
    var mid := n / 2;
    assert mid >= 1;
  }
}
lemma SeriesShape(p: J, number: J -> Opt<real>, L: Lib)
  requires Series(p,number,L).Some?
  ensures !BadShape(p,number) && RawPeriods(p,number) >= 2.0 && Window(p,number) >= 1.0
  ensures |Series(p,number,L).x| == RawPeriods(p,number).Floor
{
  var n: nat := RawPeriods(p,number).Floor;
  var base := seq(n, t requires 0 <= t < n => Base(Get(p,"trendType"), t, n, Season(p,number), L));
  InjectLength(0, Count(Injections(p,number)), 2*n, [], base, Start(p,number), Room(p,number), L);
}
method TwinCompute(p: J, number: J -> Opt<real>, L: Lib) returns (o: Result)
  ensures o.Outside? <==> Series(p,number,L).Nil?
  ensures o.Done? ==> (o.series == Series(p,number,L).x)
  ensures o.Done? ==> (o.d.n_periods == (if RawPeriods(p,number) > 0.0 then RawPeriods(p,number).Floor else 0) && |o.series| == o.d.n_periods)
  ensures o.Done? ==> (Window(p,number).Floor >= 1 && o.all == Flags(o.series, Window(p,number).Floor, Threshold(p,number), |o.series|, L))
  ensures o.Done? ==> (Window(p,number).Floor >= 1 && forall f :: f in o.all ==> Window(p,number).Floor <= f.t < |o.series| && Abs(Z(o.series,f.t,Window(p,number).Floor,L)) >= Threshold(p,number))
  ensures o.Done? ==> (Window(p,number).Floor >= 1 && forall t: nat {:trigger Z(o.series,t,Window(p,number).Floor,L)} :: Window(p,number).Floor <= t < |o.series| && Abs(Z(o.series,t,Window(p,number).Floor,L)) >= Threshold(p,number) ==> exists i :: 0 <= i < |o.all| && o.all[i].t == t)
  ensures o.Done? ==> (forall i, k :: 0 <= i < k < |o.all| ==> o.all[i].t < o.all[k].t)
  ensures o.Done? ==> (Window(p,number).Floor >= 1 && forall i :: 0 <= i < |o.all| && o.all[i].t < |o.series| && Window(p,number).Floor <= o.all[i].t ==> var z := Z(o.series,o.all[i].t,Window(p,number).Floor,L); o.all[i].z == Fix(z,1000.0,L) && o.all[i].severity == (if Abs(z) >= 5.0 then "HIGH" else if Abs(z) >= 3.5 then "MEDIUM" else "LOW") && o.all[i].direction == (if z > 0.0 then "Spike-Up" else "Spike-Down"))
  ensures o.Done? ==> (o.d.anomalies_flagged == |o.all|)
  ensures o.Done? ==> (o.d.n_periods > 0 && o.d.flag_rate == Fix(L.fl(Div(|o.all| as real, o.d.n_periods as real)), 10000.0, L))
  ensures o.Done? ==> (o.d.max_abs_z_score == Fix(MaxAbs(o.all), 1000.0, L))
  ensures o.Done? ==> (o.d.high_severity_flags == Tally(o.all,"HIGH") && o.d.medium_severity_flags == Tally(o.all,"MEDIUM"))
  ensures o.Done? ==> (|o.d.flagged_periods| == (if |o.all| > 10 then 10 else |o.all|) && o.d.flagged_periods <= o.all)
  ensures o.Done? ==> ((o.d.verdict == "Elevated Anomaly Rate — Review Required" <==> (|o.all| > 8 || Tally(o.all,"HIGH") >= 3 || MaxAbs(o.all) >= 6.0)))
  ensures o.Done? ==> ((o.d.verdict == "Moderate Anomaly Detection — Monitor" <==> !(|o.all| > 8 || Tally(o.all,"HIGH") >= 3 || MaxAbs(o.all) >= 6.0) && (|o.all| > 2 || MaxAbs(o.all) >= 4.0)))
  ensures o.Done? ==> ((o.d.verdict == "Normal Operating Range" <==> !(|o.all| > 8 || Tally(o.all,"HIGH") >= 3 || MaxAbs(o.all) >= 6.0) && |o.all| <= 2 && MaxAbs(o.all) < 4.0))
  ensures forall t: nat, w: nat, s: seq<real> {:trigger Z(s,t,w,L)} :: 1 <= w <= t < |s| ==> var mu := L.fl(Div(Sum(s[t-w..t],L), w as real)); var std := L.fl(L.sqrt(L.fl(Div(SqSum(s[t-w..t],mu,L), w as real))) + L.fl(0.000001)); Z(s,t,w,L) == (if std != 0.0 then L.fl(Div(L.fl(s[t] - mu), std)) else 0.0)
  ensures Sum([],L) == 0.0 && forall s: seq<real>, x: real {:trigger Sum(s+[x],L)} :: Sum(s+[x],L) == L.fl(Sum(s,L) + x)
  ensures forall mu: real {:trigger SqSum([],mu,L)} :: SqSum([],mu,L) == 0.0
  ensures forall s: seq<real>, x: real, mu: real {:trigger SqSum(s+[x],mu,L)} :: SqSum(s+[x],mu,L) == L.fl(SqSum(s,mu,L) + L.fl(Mul(L.fl(x - mu), L.fl(x - mu))))
  ensures forall f: seq<Flag>, x: Flag {:trigger MaxAbs(f+[x])} :: MaxAbs(f+[x]) >= Abs(x.z) && MaxAbs(f+[x]) >= MaxAbs(f) && (MaxAbs(f+[x]) == Abs(x.z) || MaxAbs(f+[x]) == MaxAbs(f))
  ensures MaxAbs([]) == 0.0 && Tally([],"HIGH") == 0
  ensures forall f: seq<Flag>, x: Flag, v: string {:trigger Tally(f+[x],v)} :: Tally(f+[x],v) == Tally(f,v) + (if x.severity == v then 1 else 0)
  ensures forall x: real, c: real {:trigger Fix(x,c,L)} :: c > 0.0 && Abs(x) < 1000000000000000000000.0 ==> Fix(x,c,L) == (if x < 0.0 then -L.fl((Mul(-x, c) + 0.5).Floor as real / c) else L.fl((Mul(x, c) + 0.5).Floor as real / c))
  ensures forall t: nat, n: nat, season: real, tr: J {:trigger Base(tr,t,n,season,L)} :: n >= 2 && season != 0.0 ==> Base(tr,t,n,season,L) == L.fl(Mul(L.fl(Mul(1000.0, TrendMult(tr,t,n,L))), L.fl(L.fl(1.0 + L.fl(L.fl(Mul(L.fl(0.15), L.sin(L.fl(Div(L.fl(Mul(L.fl(2.0 * L.pi), t as real)), season))))) + L.fl(Mul(L.fl(0.05), L.sin(L.fl(Div(L.fl(Mul(L.fl(4.0 * L.pi), t as real)), season))))))) + L.fl(Mul(L.fl(Mul(L.sqrt(L.fl(-2.0 * L.log(L.fl(L.u(2*t) + L.fl(0.000000000000001))))), L.cos(L.fl(Mul(L.fl(2.0 * L.pi), L.u(2*t+1)))))), L.fl(0.04))))))
  ensures forall t: nat, n: nat, tr: J {:trigger TrendMult(tr,t,n,L)} :: n >= 2 ==> TrendMult(tr,t,n,L) == (if !Truthy(tr) || tr == JS("flat") then 1.0 else if tr == JS("growth") then L.fl(1.0 + L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if tr == JS("decline") then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if t < n/2 then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, (n/2) as real)), L.fl(0.30)))) else L.fl(L.fl(0.70) + L.fl(Mul(L.fl(Div((t - n/2) as real, (n/2) as real)), L.fl(0.30)))))
  ensures RawPeriods(p,number) == (var v := number(Get(p,"nPeriods")); var r := if v.Some? && v.x != 0.0 then v.x else 365.0; if r > 720.0 then 720.0 else r)
  ensures Season(p,number) == (var v := number(Get(p,"seasonPeriod")); if v.Some? && v.x != 0.0 then v.x else 7.0)
  ensures Window(p,number) == (var v := number(Get(p,"windowSize")); if v.Some? && v.x != 0.0 then v.x else 21.0)
  ensures Threshold(p,number) == (var v := number(Get(p,"zThreshold")); if v.Some? && v.x != 0.0 then v.x else 3.0)
  ensures Injections(p,number) == (var v := number(Get(p,"nAnomalies")); if v.Some? && v.x != 0.0 then v.x else 3.0)
  ensures Room(p,number) == RawPeriods(p,number).Floor - (if Window(p,number) > Season(p,number) then Window(p,number).Floor else Season(p,number).Floor) - 20
  ensures forall k: nat, start: int, room: int {:trigger PlaceAt(k,start,room,L)} :: PlaceAt(k,start,room,L) == start + L.fl(Mul(L.u(k), room as real)).Floor
  ensures forall a: nat, s: seq<real>, i: int, x: real, y: real {:trigger Step(a,s,i,x,y,L)} :: 0 <= i && i + 1 < |s| ==> var dir := if x > L.fl(0.3) then 1.0 else -1.0; var first := s[i := L.fl(s[i] + L.fl(Mul(L.fl(Mul(L.fl(Mul(dir, 1000.0)), L.fl(0.15))), L.fl(2.5 + L.fl(Mul(y, 3.5))))))]; Step(a,s,i,x,y,L) == (if a == 1 then first[i+1 := L.fl(first[i+1] + L.fl(Mul(L.fl(Mul(dir, 1000.0)), L.fl(0.08))))] else first)
{
  hide *;
  Rules(p,number,L);
  var built := Series(p,number,L);
  if built.Nil? { o := Outside; return; }
  var series := built.x;
  SeriesShape(p,number,L);
  var n: nat := |series|;
  var w: nat := Window(p,number).Floor;
  var thr := Threshold(p,number);
  var all := Flags(series,w,thr,n,L);
  FlagFacts(series,w,thr,n,L);
  var peak := MaxAbs(all);
  var high := Tally(all,"HIGH");
  var verdict := if |all| > 8 || high >= 3 || peak >= 6.0 then "Elevated Anomaly Rate — Review Required"
    else if |all| > 2 || peak >= 4.0 then "Moderate Anomaly Detection — Monitor" else "Normal Operating Range";
  reveal FlagOf; reveal Severity;
  o := Done(Out(verdict, |all|, Fix(L.fl(Div(|all| as real, n as real)),10000.0,L), Fix(peak,1000.0,L), high, Tally(all,"MEDIUM"), n, if |all| > 10 then all[..10] else all), series, all);
}
lemma ExampleSums()
  ensures var L := Lib(k => 0.0, x => x, x => x, x => x, x => x, 3.0, x => x); Sum([1.0,2.0],L) == 3.0 && SqSum([1.0,3.0],2.0,L) == 2.0 && Fix(2.0005,1000.0,L) == 2.001
  ensures MaxAbs([Flag(0,-3.0,"LOW","x"), Flag(1,2.0,"LOW","x")]) == 3.0 && Tally([Flag(0,1.0,"LOW","x"),Flag(1,1.0,"LOW","x")],"LOW") == 2
{
  var L := Lib(k => 0.0, x => x, x => x, x => x, x => x, 3.0, x => x);
  reveal Mul();
  assert [1.0,2.0][..1] == [1.0];
  assert [1.0][..0] == [];
  assert [1.0,3.0][..1] == [1.0];
  assert Sum([1.0],L) == 1.0;
  assert SqSum([1.0],2.0,L) == 1.0 by { reveal Mul(); }
  var f := [Flag(0,-3.0,"LOW","x"), Flag(1,2.0,"LOW","x")];
  assert f[..1] == [f[0]];
  assert f[..1][..0] == [];
  assert MaxAbs(f[..1]) == 3.0;
  var g := [Flag(0,1.0,"LOW","x"),Flag(1,1.0,"LOW","x")];
  assert g[..1][..0] == [];
  assert Tally(g[..1],"LOW") == 1;
  reveal Mul();
}

method AssertSpec(p: J, number: J -> Opt<real>, L: Lib)
{
  hide *;
  var o := TwinCompute(p, number, L);
  assert o.Outside? <==> Series(p,number,L).Nil?;
  assert o.Done? ==> (o.series == Series(p,number,L).x);
  assert o.Done? ==> (o.d.n_periods == (if RawPeriods(p,number) > 0.0 then RawPeriods(p,number).Floor else 0) && |o.series| == o.d.n_periods);
  assert o.Done? ==> (Window(p,number).Floor >= 1 && o.all == Flags(o.series, Window(p,number).Floor, Threshold(p,number), |o.series|, L));
  assert o.Done? ==> (Window(p,number).Floor >= 1 && forall f :: f in o.all ==> Window(p,number).Floor <= f.t < |o.series| && Abs(Z(o.series,f.t,Window(p,number).Floor,L)) >= Threshold(p,number));
  assert o.Done? ==> (Window(p,number).Floor >= 1 && forall t: nat {:trigger Z(o.series,t,Window(p,number).Floor,L)} :: Window(p,number).Floor <= t < |o.series| && Abs(Z(o.series,t,Window(p,number).Floor,L)) >= Threshold(p,number) ==> exists i :: 0 <= i < |o.all| && o.all[i].t == t);
  assert o.Done? ==> (forall i, k :: 0 <= i < k < |o.all| ==> o.all[i].t < o.all[k].t);
  assert o.Done? ==> (Window(p,number).Floor >= 1 && forall i :: 0 <= i < |o.all| && o.all[i].t < |o.series| && Window(p,number).Floor <= o.all[i].t ==> var z := Z(o.series,o.all[i].t,Window(p,number).Floor,L); o.all[i].z == Fix(z,1000.0,L) && o.all[i].severity == (if Abs(z) >= 5.0 then "HIGH" else if Abs(z) >= 3.5 then "MEDIUM" else "LOW") && o.all[i].direction == (if z > 0.0 then "Spike-Up" else "Spike-Down"));
  assert o.Done? ==> (o.d.anomalies_flagged == |o.all|);
  assert o.Done? ==> (o.d.n_periods > 0 && o.d.flag_rate == Fix(L.fl(Div(|o.all| as real, o.d.n_periods as real)), 10000.0, L));
  assert o.Done? ==> (o.d.max_abs_z_score == Fix(MaxAbs(o.all), 1000.0, L));
  assert o.Done? ==> (o.d.high_severity_flags == Tally(o.all,"HIGH") && o.d.medium_severity_flags == Tally(o.all,"MEDIUM"));
  assert o.Done? ==> (|o.d.flagged_periods| == (if |o.all| > 10 then 10 else |o.all|) && o.d.flagged_periods <= o.all);
  assert o.Done? ==> ((o.d.verdict == "Elevated Anomaly Rate — Review Required" <==> (|o.all| > 8 || Tally(o.all,"HIGH") >= 3 || MaxAbs(o.all) >= 6.0)));
  assert o.Done? ==> ((o.d.verdict == "Moderate Anomaly Detection — Monitor" <==> !(|o.all| > 8 || Tally(o.all,"HIGH") >= 3 || MaxAbs(o.all) >= 6.0) && (|o.all| > 2 || MaxAbs(o.all) >= 4.0)));
  assert o.Done? ==> ((o.d.verdict == "Normal Operating Range" <==> !(|o.all| > 8 || Tally(o.all,"HIGH") >= 3 || MaxAbs(o.all) >= 6.0) && |o.all| <= 2 && MaxAbs(o.all) < 4.0));
  assert forall t: nat, w: nat, s: seq<real> {:trigger Z(s,t,w,L)} :: 1 <= w <= t < |s| ==> var mu := L.fl(Div(Sum(s[t-w..t],L), w as real)); var std := L.fl(L.sqrt(L.fl(Div(SqSum(s[t-w..t],mu,L), w as real))) + L.fl(0.000001)); Z(s,t,w,L) == (if std != 0.0 then L.fl(Div(L.fl(s[t] - mu), std)) else 0.0);
  assert Sum([],L) == 0.0 && forall s: seq<real>, x: real {:trigger Sum(s+[x],L)} :: Sum(s+[x],L) == L.fl(Sum(s,L) + x);
  assert forall mu: real {:trigger SqSum([],mu,L)} :: SqSum([],mu,L) == 0.0;
  assert forall s: seq<real>, x: real, mu: real {:trigger SqSum(s+[x],mu,L)} :: SqSum(s+[x],mu,L) == L.fl(SqSum(s,mu,L) + L.fl(Mul(L.fl(x - mu), L.fl(x - mu))));
  assert forall f: seq<Flag>, x: Flag {:trigger MaxAbs(f+[x])} :: MaxAbs(f+[x]) >= Abs(x.z) && MaxAbs(f+[x]) >= MaxAbs(f) && (MaxAbs(f+[x]) == Abs(x.z) || MaxAbs(f+[x]) == MaxAbs(f));
  assert MaxAbs([]) == 0.0 && Tally([],"HIGH") == 0;
  assert forall f: seq<Flag>, x: Flag, v: string {:trigger Tally(f+[x],v)} :: Tally(f+[x],v) == Tally(f,v) + (if x.severity == v then 1 else 0);
  assert forall x: real, c: real {:trigger Fix(x,c,L)} :: c > 0.0 && Abs(x) < 1000000000000000000000.0 ==> Fix(x,c,L) == (if x < 0.0 then -L.fl((Mul(-x, c) + 0.5).Floor as real / c) else L.fl((Mul(x, c) + 0.5).Floor as real / c));
  assert forall t: nat, n: nat, season: real, tr: J {:trigger Base(tr,t,n,season,L)} :: n >= 2 && season != 0.0 ==> Base(tr,t,n,season,L) == L.fl(Mul(L.fl(Mul(1000.0, TrendMult(tr,t,n,L))), L.fl(L.fl(1.0 + L.fl(L.fl(Mul(L.fl(0.15), L.sin(L.fl(Div(L.fl(Mul(L.fl(2.0 * L.pi), t as real)), season))))) + L.fl(Mul(L.fl(0.05), L.sin(L.fl(Div(L.fl(Mul(L.fl(4.0 * L.pi), t as real)), season))))))) + L.fl(Mul(L.fl(Mul(L.sqrt(L.fl(-2.0 * L.log(L.fl(L.u(2*t) + L.fl(0.000000000000001))))), L.cos(L.fl(Mul(L.fl(2.0 * L.pi), L.u(2*t+1)))))), L.fl(0.04))))));
  assert forall t: nat, n: nat, tr: J {:trigger TrendMult(tr,t,n,L)} :: n >= 2 ==> TrendMult(tr,t,n,L) == (if !Truthy(tr) || tr == JS("flat") then 1.0 else if tr == JS("growth") then L.fl(1.0 + L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if tr == JS("decline") then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, n as real)), L.fl(0.05)))) else if t < n/2 then L.fl(1.0 - L.fl(Mul(L.fl(Div(t as real, (n/2) as real)), L.fl(0.30)))) else L.fl(L.fl(0.70) + L.fl(Mul(L.fl(Div((t - n/2) as real, (n/2) as real)), L.fl(0.30)))));
  assert RawPeriods(p,number) == (var v := number(Get(p,"nPeriods")); var r := if v.Some? && v.x != 0.0 then v.x else 365.0; if r > 720.0 then 720.0 else r);
  assert Season(p,number) == (var v := number(Get(p,"seasonPeriod")); if v.Some? && v.x != 0.0 then v.x else 7.0);
  assert Window(p,number) == (var v := number(Get(p,"windowSize")); if v.Some? && v.x != 0.0 then v.x else 21.0);
  assert Threshold(p,number) == (var v := number(Get(p,"zThreshold")); if v.Some? && v.x != 0.0 then v.x else 3.0);
  assert Injections(p,number) == (var v := number(Get(p,"nAnomalies")); if v.Some? && v.x != 0.0 then v.x else 3.0);
  assert Room(p,number) == RawPeriods(p,number).Floor - (if Window(p,number) > Season(p,number) then Window(p,number).Floor else Season(p,number).Floor) - 20;
  assert forall k: nat, start: int, room: int {:trigger PlaceAt(k,start,room,L)} :: PlaceAt(k,start,room,L) == start + L.fl(Mul(L.u(k), room as real)).Floor;
  assert forall a: nat, s: seq<real>, i: int, x: real, y: real {:trigger Step(a,s,i,x,y,L)} :: 0 <= i && i + 1 < |s| ==> var dir := if x > L.fl(0.3) then 1.0 else -1.0; var first := s[i := L.fl(s[i] + L.fl(Mul(L.fl(Mul(L.fl(Mul(dir, 1000.0)), L.fl(0.15))), L.fl(2.5 + L.fl(Mul(y, 3.5))))))]; Step(a,s,i,x,y,L) == (if a == 1 then first[i+1 := L.fl(first[i+1] + L.fl(Mul(L.fl(Mul(dir, 1000.0)), L.fl(0.08))))] else first);
}
