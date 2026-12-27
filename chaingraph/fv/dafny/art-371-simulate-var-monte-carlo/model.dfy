datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
function Num(v: J, fallback: real): real { if v.JNum? then v.r else fallback }
// Math.trunc.
function Trunc(x: real): int { if x >= 0.0 then x.Floor else -((-x).Floor) }
function Clamp(x: int, lo: int, hi: int): int { if x < lo then lo else if x > hi then hi else x }
// BigInt division, which rounds toward zero.
function TDiv(a: int, b: int): int
  requires b > 0
{ if a >= 0 then a / b else -((-a) / b) }
function Mul(a: int, b: int): int { TDiv(a * b, 1000000) }
function Assets(p: J): int { Clamp(Trunc(Num(Get(p,"n_assets"),10.0)), 2, 10) }
function Paths(p: J): int { Clamp(Trunc(Num(Get(p,"n_paths"),10000.0)), 100, 20000) }
function Holding(p: J): int { var h := Trunc(Num(Get(p,"holding_period"),10.0)); if h < 1 then 1 else h }
function Conf(p: J, fl: real -> real): real {
  var c := Get(p,"conf_level");
  if c.JNum? && (c.r == fl(0.95) || c.r == fl(0.99) || c.r == fl(0.999)) then c.r else fl(0.99)
}
function Corr(p: J, fl: real -> real): real {
  var c := Num(Get(p,"correlation"), fl(0.30));
  var low := if c < 0.0 then 0.0 else c;
  if low > fl(0.95) then fl(0.95) else low
}
function Portfolio(p: J): real { Num(Get(p,"portfolio_value_mm"),100.0) }
function Seed(p: J): int { Trunc(Num(Get(p,"seed"), (42 + Assets(p)) as real)) }
predicate TooBig(p: J) {
  Num(Get(p,"holding_period"),10.0) > 1000000000.0 || Num(Get(p,"portfolio_value_mm"),100.0) > 1000000000000000000000000000000.0 || Num(Get(p,"portfolio_value_mm"),100.0) < -1000000000000000000000000000000.0
}
function Vol(i: nat): int
  requires i < 10
{ [250000, 200000, 180000, 300000, 150000, 220000, 280000, 160000, 240000, 190000][i] }
datatype Factors = Factors(sqrtRho: int, sqrtRest: int, weight: int, rootTime: int)
function MakeFactors(p: J, sqrt: int -> int, fl: real -> real): Factors
{
  var rho := (fl(Corr(p,fl) * 1000000.0) + 0.5).Floor;
  var n := Assets(p);
  var assets := if n > 0 then n else 1;
  var time := TDiv(Holding(p) * 1000000 * 1000000, 252 * 1000000);
  Factors(sqrt(rho), sqrt(1000000 - rho), TDiv(1000000, assets), sqrt(time))
}
// The sum over the first k assets of path j. Draws are numbered in the order the tool takes them.
function PathReturn(f: Factors, z: nat -> int, j: nat, n: nat, k: nat): int
  requires k <= n <= 10
{
  if k == 0 then 0 else
    var zc := Mul(f.sqrtRho, z(j * (n + 1))) + Mul(f.sqrtRest, z(j * (n + 1) + k));
    PathReturn(f, z, j, n, k - 1) + Mul(Mul(f.weight, Vol(k - 1)), Mul(f.rootTime, zc))
}
function Returns(f: Factors, z: nat -> int, n: nat, paths: nat): seq<int>
  requires n <= 10
{
  seq(paths, j requires 0 <= j < paths => PathReturn(f, z, j, n, n))
}
predicate Sorted(s: seq<int>) { forall i, k :: 0 <= i < k < |s| ==> s[i] <= s[k] }
lemma Lowest(s: seq<int>, i: nat)
  requires Sorted(s) && i < |s|
  ensures forall y :: y in s[i..] ==> s[i] <= y
  ensures forall y :: y in s[i+1..] ==> y in s[i..]
{
  forall y | y in s[i..]
    ensures s[i] <= y
  {
    var t :| 0 <= t < |s[i..]| && s[i..][t] == y;
    assert y == s[i+t];
  }
  assert s[i..] == [s[i]] + s[i+1..];
}
lemma Push(s: seq<int>, v: int)
  requires Sorted(s) && forall x :: x in s ==> x <= v
  ensures Sorted(s + [v])
{
  forall i, k | 0 <= i < k < |s + [v]|
    ensures (s + [v])[i] <= (s + [v])[k]
  {
    assert s[i] in s;
  }
}
method Merge(a: seq<int>, b: seq<int>) returns (r: seq<int>)
  requires Sorted(a) && Sorted(b)
  ensures Sorted(r) && multiset(r) == multiset(a) + multiset(b) && |r| == |a| + |b|
{
  var i, k := 0, 0;
  r := [];
  // c is a short buffer, so that long lists aren't copied at every step.
  var c: seq<int> := [];
  ghost var g: seq<int> := [];
  while i < |a| || k < |b|
    invariant 0 <= i <= |a| && 0 <= k <= |b|
    invariant g == r + c
    invariant |g| == i + k
    invariant multiset(g) == multiset(a[..i]) + multiset(b[..k])
    invariant Sorted(g)
    invariant forall x, y :: x in g && y in a[i..] ==> x <= y
    invariant forall x, y :: x in g && y in b[k..] ==> x <= y
    decreases |a| - i + |b| - k
  {
    if k >= |b| || (i < |a| && a[i] <= b[k]) {
      assert a[..i+1] == a[..i] + [a[i]];
      assert a[i..][0] == a[i];
      Lowest(a, i);
      if k < |b| { Lowest(b, k); }
      assert a[i] in a[i..];
      Push(g, a[i]);
      assert g + [a[i]] == r + (c + [a[i]]);
      g := g + [a[i]];
      c := c + [a[i]];
      i := i + 1;
    } else {
      assert b[..k+1] == b[..k] + [b[k]];
      assert b[k..][0] == b[k];
      Lowest(b, k);
      if i < |a| { Lowest(a, i); }
      assert b[k] in b[k..];
      Push(g, b[k]);
      assert g + [b[k]] == r + (c + [b[k]]);
      g := g + [b[k]];
      c := c + [b[k]];
      k := k + 1;
    }
    if |c| >= 128 {
      r := r + c;
      c := [];
    }
  }
  r := r + c;
  assert a[..|a|] == a && b[..|b|] == b;
}
method Sort(s: seq<int>) returns (r: seq<int>)
  ensures Sorted(r) && multiset(r) == multiset(s) && |r| == |s|
  decreases |s|
{
  if |s| <= 1 { return s; }
  var m := |s| / 2;
  var a := Sort(s[..m]);
  var b := Sort(s[m..]);
  assert s == s[..m] + s[m..];
  r := Merge(a, b);
}
function Sum(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else Sum(s[..|s|-1]) + s[|s|-1]
}
function Tail(paths: int, conf: real, fl: real -> real): int {
  var a := fl(paths as real * fl(1.0 - conf)).Floor - 1;
  if a < 0 then 0 else a
}
function Round6(x: real, fl: real -> real): real { fl((fl(x * 1000000.0) + 0.5).Floor as real / 1000000.0) }
function Pct(v: int, fl: real -> real): real { Round6(fl(fl(v as real) / 1000000.0), fl) }
function Dollars(pct: real, value: real, fl: real -> real): real { fl((fl(fl(pct * value) * 10000.0) + 0.5).Floor as real / 10000.0) }
datatype Out = Out(verdict: string, mc_var_pct: real, mc_es_pct: real, var_dollar_mm: real, es_dollar_mm: real, conf_level: real,
  holding_period: int, n_assets: int, n_paths: int, correlation: real, prng_algorithm: string, seed: int, draw_count: int)
datatype Result = Outside | Done(d: Out, pnl: seq<int>)
lemma ReturnRule(f: Factors, z: nat -> int, n: nat)
  requires n <= 10
  ensures forall j: nat, k: nat {:trigger PathReturn(f,z,j,n,k)} :: 1 <= k <= n ==> PathReturn(f,z,j,n,k) == PathReturn(f,z,j,n,k-1) + Mul(Mul(f.weight, Vol(k-1)), Mul(f.rootTime, Mul(f.sqrtRho, z(j*(n+1))) + Mul(f.sqrtRest, z(j*(n+1)+k))))
  ensures forall j: nat {:trigger PathReturn(f,z,j,n,0)} :: PathReturn(f,z,j,n,0) == 0
{
}
lemma Rules(p: J, sqrt: int -> int, fl: real -> real)
  ensures forall n: int, c: real {:trigger Tail(n,c,fl)} :: Tail(n,c,fl) == (if fl(n as real * fl(1.0 - c)).Floor - 1 < 0 then 0 else fl(n as real * fl(1.0 - c)).Floor - 1)
  ensures forall v: int {:trigger Pct(v,fl)} :: Pct(v,fl) == fl((fl(fl(fl(v as real) / 1000000.0) * 1000000.0) + 0.5).Floor as real / 1000000.0)
  ensures forall x: real, y: real {:trigger Dollars(x,y,fl)} :: Dollars(x,y,fl) == fl((fl(fl(x * y) * 10000.0) + 0.5).Floor as real / 10000.0)
  ensures MakeFactors(p,sqrt,fl) == Factors(sqrt((fl(Corr(p,fl) * 1000000.0) + 0.5).Floor), sqrt(1000000 - (fl(Corr(p,fl) * 1000000.0) + 0.5).Floor), TDiv(1000000, if Assets(p) > 0 then Assets(p) else 1), sqrt(TDiv(Holding(p) * 1000000 * 1000000, 252000000)))
  ensures forall f: Factors, d: nat -> int, j: nat, n: nat, k: nat {:trigger PathReturn(f,d,j,n,k)} :: 1 <= k <= n <= 10 ==> PathReturn(f,d,j,n,k) == PathReturn(f,d,j,n,k-1) + TDiv(TDiv(f.weight * Vol(k-1), 1000000) * TDiv(f.rootTime * (TDiv(f.sqrtRho * d(j*(n+1)), 1000000) + TDiv(f.sqrtRest * d(j*(n+1)+k), 1000000)), 1000000), 1000000)
{
}
method TwinCompute(p: J, z: (int, nat) -> int, sqrt: int -> int, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> TooBig(p) || Tail(Paths(p), Conf(p,fl), fl) >= Paths(p)
  ensures o.Done? ==> (o.d.n_assets == (if Trunc(Num(Get(p,"n_assets"),10.0)) < 2 then 2 else if Trunc(Num(Get(p,"n_assets"),10.0)) > 10 then 10 else Trunc(Num(Get(p,"n_assets"),10.0))))
  ensures o.Done? ==> (o.d.n_paths == (if Trunc(Num(Get(p,"n_paths"),10000.0)) < 100 then 100 else if Trunc(Num(Get(p,"n_paths"),10000.0)) > 20000 then 20000 else Trunc(Num(Get(p,"n_paths"),10000.0))))
  ensures o.Done? ==> (o.d.holding_period == (if Trunc(Num(Get(p,"holding_period"),10.0)) < 1 then 1 else Trunc(Num(Get(p,"holding_period"),10.0))))
  ensures o.Done? ==> (o.d.conf_level == (if Get(p,"conf_level").JNum? && (Get(p,"conf_level").r == fl(0.95) || Get(p,"conf_level").r == fl(0.99) || Get(p,"conf_level").r == fl(0.999)) then Get(p,"conf_level").r else fl(0.99)))
  ensures o.Done? ==> (o.d.correlation == (if (if Num(Get(p,"correlation"), fl(0.30)) < 0.0 then 0.0 else Num(Get(p,"correlation"), fl(0.30))) > fl(0.95) then fl(0.95) else if Num(Get(p,"correlation"), fl(0.30)) < 0.0 then 0.0 else Num(Get(p,"correlation"), fl(0.30))))
  ensures o.Done? ==> (o.d.seed == Trunc(Num(Get(p,"seed"), (42 + o.d.n_assets) as real)))
  ensures o.Done? ==> (o.d.draw_count == o.d.n_paths * (o.d.n_assets + 1) * 12)
  ensures o.Done? ==> (o.d.prng_algorithm == "xoshiro256**")
  ensures o.Done? ==> (|o.pnl| == o.d.n_paths && Sorted(o.pnl))
  ensures Vol(0) == 250000 && Vol(1) == 200000 && Vol(2) == 180000 && Vol(3) == 300000 && Vol(4) == 150000 && Vol(5) == 220000 && Vol(6) == 280000 && Vol(7) == 160000 && Vol(8) == 240000 && Vol(9) == 190000
  ensures o.Done? ==> (!Get(p,"holding_period").JNum? ==> o.d.holding_period == 10)
  ensures o.Done? ==> (!Get(p,"n_paths").JNum? ==> o.d.n_paths == 10000)
  ensures o.Done? ==> (0 <= o.d.n_assets <= 10 && 0 <= o.d.n_paths && multiset(o.pnl) == multiset(Returns(MakeFactors(p,sqrt,fl), (k: nat) => z(o.d.seed,k), o.d.n_assets, o.d.n_paths)))
  ensures o.Done? ==> (0 <= Tail(o.d.n_paths, o.d.conf_level, fl) < |o.pnl| && o.d.mc_var_pct == Pct(-o.pnl[Tail(o.d.n_paths, o.d.conf_level, fl)], fl))
  ensures o.Done? ==> (0 <= Tail(o.d.n_paths, o.d.conf_level, fl) < |o.pnl| && o.d.mc_es_pct == Pct(TDiv(-Sum(o.pnl[..Tail(o.d.n_paths, o.d.conf_level, fl)+1]), Tail(o.d.n_paths, o.d.conf_level, fl)+1), fl))
  ensures o.Done? ==> (o.d.var_dollar_mm == Dollars(o.d.mc_var_pct, Portfolio(p), fl))
  ensures o.Done? ==> (o.d.es_dollar_mm == Dollars(o.d.mc_es_pct, Portfolio(p), fl))
  ensures o.Done? ==> ((o.d.verdict == "HIGH_RISK" <==> o.d.mc_var_pct > fl(0.10)))
  ensures o.Done? ==> ((o.d.verdict == "MODERATE_RISK" <==> o.d.mc_var_pct <= fl(0.10) && o.d.mc_var_pct > fl(0.05)))
  ensures o.Done? ==> ((o.d.verdict == "LOW_RISK" <==> o.d.mc_var_pct <= fl(0.10) && o.d.mc_var_pct <= fl(0.05)))
  ensures forall n: int, c: real {:trigger Tail(n,c,fl)} :: Tail(n,c,fl) == (if fl(n as real * fl(1.0 - c)).Floor - 1 < 0 then 0 else fl(n as real * fl(1.0 - c)).Floor - 1)
  ensures forall v: int {:trigger Pct(v,fl)} :: Pct(v,fl) == fl((fl(fl(fl(v as real) / 1000000.0) * 1000000.0) + 0.5).Floor as real / 1000000.0)
  ensures forall x: real, y: real {:trigger Dollars(x,y,fl)} :: Dollars(x,y,fl) == fl((fl(fl(x * y) * 10000.0) + 0.5).Floor as real / 10000.0)
  ensures MakeFactors(p,sqrt,fl) == Factors(sqrt((fl(Corr(p,fl) * 1000000.0) + 0.5).Floor), sqrt(1000000 - (fl(Corr(p,fl) * 1000000.0) + 0.5).Floor), TDiv(1000000, if Assets(p) > 0 then Assets(p) else 1), sqrt(TDiv(Holding(p) * 1000000 * 1000000, 252000000)))
  ensures forall f: Factors, d: nat -> int, j: nat, n: nat, k: nat {:trigger PathReturn(f,d,j,n,k)} :: 1 <= k <= n <= 10 ==> PathReturn(f,d,j,n,k) == PathReturn(f,d,j,n,k-1) + TDiv(TDiv(f.weight * Vol(k-1), 1000000) * TDiv(f.rootTime * (TDiv(f.sqrtRho * d(j*(n+1)), 1000000) + TDiv(f.sqrtRest * d(j*(n+1)+k), 1000000)), 1000000), 1000000)
{
  Rules(p, sqrt, fl);
  if TooBig(p) || Tail(Paths(p), Conf(p,fl), fl) >= Paths(p) { o := Outside; return; }
  var n := Assets(p);
  var paths := Paths(p);
  var factors := MakeFactors(p, sqrt, fl);
  var seed := Seed(p);
  var draws := (k: nat) => z(seed, k);
  var raw := Returns(factors, draws, n, paths);
  var sorted := Sort(raw);
  var conf := Conf(p, fl);
  var a := Tail(paths, conf, fl);
  var v := Pct(-sorted[a], fl);
  var es := Pct(TDiv(-Sum(sorted[..a+1]), a+1), fl);
  var value := Portfolio(p);
  var verdict := if v > fl(0.10) then "HIGH_RISK" else if v > fl(0.05) then "MODERATE_RISK" else "LOW_RISK";
  o := Done(Out(verdict, v, es, Dollars(v,value,fl), Dollars(es,value,fl), conf, Holding(p), n, paths, Corr(p,fl), "xoshiro256**", seed, paths * (n + 1) * 12), sorted);
}
lemma ExampleInteger()
  ensures TDiv(-7, 2) == -3 && TDiv(7, 2) == 3 && Mul(-1500000, 1) == -1 && Trunc(-2.5) == -2 && Clamp(1, 2, 10) == 2
{
}
lemma ExampleRounding()
  ensures Round6(0.0000005, x => x) == 0.000001 && Pct(250000, x => x) == 0.25 && Dollars(0.5, 100.0, x => x) == 50.0
  ensures Tail(100, 0.95, x => x) == 4 && Tail(100, 0.999, x => x) == 0 && Sum([1, 2, 3]) == 6
{
  assert [1, 2, 3][..2] == [1, 2];
  assert [1, 2][..1] == [1];
  assert [1][..0] == [];
}

method AssertSpec(p: J, z: (int, nat) -> int, sqrt: int -> int, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, z, sqrt, fl);
  assert o.Outside? <==> TooBig(p) || Tail(Paths(p), Conf(p,fl), fl) >= Paths(p);
  assert o.Done? ==> (o.d.n_assets == (if Trunc(Num(Get(p,"n_assets"),10.0)) < 2 then 2 else if Trunc(Num(Get(p,"n_assets"),10.0)) > 10 then 10 else Trunc(Num(Get(p,"n_assets"),10.0))));
  assert o.Done? ==> (o.d.n_paths == (if Trunc(Num(Get(p,"n_paths"),10000.0)) < 100 then 100 else if Trunc(Num(Get(p,"n_paths"),10000.0)) > 20000 then 20000 else Trunc(Num(Get(p,"n_paths"),10000.0))));
  assert o.Done? ==> (o.d.holding_period == (if Trunc(Num(Get(p,"holding_period"),10.0)) < 1 then 1 else Trunc(Num(Get(p,"holding_period"),10.0))));
  assert o.Done? ==> (o.d.conf_level == (if Get(p,"conf_level").JNum? && (Get(p,"conf_level").r == fl(0.95) || Get(p,"conf_level").r == fl(0.99) || Get(p,"conf_level").r == fl(0.999)) then Get(p,"conf_level").r else fl(0.99)));
  assert o.Done? ==> (o.d.correlation == (if (if Num(Get(p,"correlation"), fl(0.30)) < 0.0 then 0.0 else Num(Get(p,"correlation"), fl(0.30))) > fl(0.95) then fl(0.95) else if Num(Get(p,"correlation"), fl(0.30)) < 0.0 then 0.0 else Num(Get(p,"correlation"), fl(0.30))));
  assert o.Done? ==> (o.d.seed == Trunc(Num(Get(p,"seed"), (42 + o.d.n_assets) as real)));
  assert o.Done? ==> (o.d.draw_count == o.d.n_paths * (o.d.n_assets + 1) * 12);
  assert o.Done? ==> (o.d.prng_algorithm == "xoshiro256**");
  assert o.Done? ==> (|o.pnl| == o.d.n_paths && Sorted(o.pnl));
  assert Vol(0) == 250000 && Vol(1) == 200000 && Vol(2) == 180000 && Vol(3) == 300000 && Vol(4) == 150000 && Vol(5) == 220000 && Vol(6) == 280000 && Vol(7) == 160000 && Vol(8) == 240000 && Vol(9) == 190000;
  assert o.Done? ==> (!Get(p,"holding_period").JNum? ==> o.d.holding_period == 10);
  assert o.Done? ==> (!Get(p,"n_paths").JNum? ==> o.d.n_paths == 10000);
  assert o.Done? ==> (0 <= o.d.n_assets <= 10 && 0 <= o.d.n_paths && multiset(o.pnl) == multiset(Returns(MakeFactors(p,sqrt,fl), (k: nat) => z(o.d.seed,k), o.d.n_assets, o.d.n_paths)));
  assert o.Done? ==> (0 <= Tail(o.d.n_paths, o.d.conf_level, fl) < |o.pnl| && o.d.mc_var_pct == Pct(-o.pnl[Tail(o.d.n_paths, o.d.conf_level, fl)], fl));
  assert o.Done? ==> (0 <= Tail(o.d.n_paths, o.d.conf_level, fl) < |o.pnl| && o.d.mc_es_pct == Pct(TDiv(-Sum(o.pnl[..Tail(o.d.n_paths, o.d.conf_level, fl)+1]), Tail(o.d.n_paths, o.d.conf_level, fl)+1), fl));
  assert o.Done? ==> (o.d.var_dollar_mm == Dollars(o.d.mc_var_pct, Portfolio(p), fl));
  assert o.Done? ==> (o.d.es_dollar_mm == Dollars(o.d.mc_es_pct, Portfolio(p), fl));
  assert o.Done? ==> ((o.d.verdict == "HIGH_RISK" <==> o.d.mc_var_pct > fl(0.10)));
  assert o.Done? ==> ((o.d.verdict == "MODERATE_RISK" <==> o.d.mc_var_pct <= fl(0.10) && o.d.mc_var_pct > fl(0.05)));
  assert o.Done? ==> ((o.d.verdict == "LOW_RISK" <==> o.d.mc_var_pct <= fl(0.10) && o.d.mc_var_pct <= fl(0.05)));
  assert forall n: int, c: real {:trigger Tail(n,c,fl)} :: Tail(n,c,fl) == (if fl(n as real * fl(1.0 - c)).Floor - 1 < 0 then 0 else fl(n as real * fl(1.0 - c)).Floor - 1);
  assert forall v: int {:trigger Pct(v,fl)} :: Pct(v,fl) == fl((fl(fl(fl(v as real) / 1000000.0) * 1000000.0) + 0.5).Floor as real / 1000000.0);
  assert forall x: real, y: real {:trigger Dollars(x,y,fl)} :: Dollars(x,y,fl) == fl((fl(fl(x * y) * 10000.0) + 0.5).Floor as real / 10000.0);
  assert MakeFactors(p,sqrt,fl) == Factors(sqrt((fl(Corr(p,fl) * 1000000.0) + 0.5).Floor), sqrt(1000000 - (fl(Corr(p,fl) * 1000000.0) + 0.5).Floor), TDiv(1000000, if Assets(p) > 0 then Assets(p) else 1), sqrt(TDiv(Holding(p) * 1000000 * 1000000, 252000000)));
  assert forall f: Factors, d: nat -> int, j: nat, n: nat, k: nat {:trigger PathReturn(f,d,j,n,k)} :: 1 <= k <= n <= 10 ==> PathReturn(f,d,j,n,k) == PathReturn(f,d,j,n,k-1) + TDiv(TDiv(f.weight * Vol(k-1), 1000000) * TDiv(f.rootTime * (TDiv(f.sqrtRho * d(j*(n+1)), 1000000) + TDiv(f.sqrtRest * d(j*(n+1)+k), 1000000)), 1000000), 1000000);
}
