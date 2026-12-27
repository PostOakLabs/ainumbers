type str = seq<int>
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Max(a: real, b: real): real { if a > b then a else b }
function Min(a: real, b: real): real { if a < b then a else b }
function Abs(x: real): real { if x < 0.0 then -x else x }
// toFixed: round the magnitude half up at scale k.
function Fix(x: real, k: real): real { if k == 0.0 then 0.0 else (if x < 0.0 then -1.0 else 1.0) * ((Abs(x) * k + 0.5).Floor as real) / k }
function Merge(a: seq<real>, b: seq<real>): seq<real> decreases |a| + |b| {
  if |a| == 0 then b else if |b| == 0 then a
  else if a[0] <= b[0] then [a[0]] + Merge(a[1..], b) else [b[0]] + Merge(a, b[1..])
}
function Sort(s: seq<real>): seq<real> decreases |s| {
  if |s| <= 1 then s else Merge(Sort(s[..|s| / 2]), Sort(s[|s| / 2..]))
}
function At(s: seq<real>, i: int): real { if 0 <= i < |s| then s[i] else 0.0 }
// fl is binary64 round-to-nearest; e, l, sq are the tool's exp, log and Math.sqrt. All are taken as given.
datatype M = M(fl: real -> real, e: real -> real, l: real -> real, sq: real -> real)
datatype In = In(scenario: str, n: int, T: nat, rr: real, buf: real, seed: int)
datatype Shock = Shock(sigma: real, peak: real, fire: real)
datatype Gen = Gen(s: int, has: bool, spare: real, ok: bool)
datatype Normal = Normal(g: Gen, x: real)
datatype Vec = Vec(g: Gen, v: seq<real>)
datatype Path = Path(end: real, low: real, days: nat)
datatype Sims = Sims(cov: seq<real>, low: seq<real>, ok: bool)
datatype Out = Out(verdict: str, p50: real, p5: real, breach: real, peak: real, adequate: real, scenario: str, n: int, T: int, warnings: seq<str>, ok: bool)

function Effective(s: str): str { if s == U("mild") || s == U("severe") then s else U("moderate") }
function Profile(s: str): Shock {
  if s == U("mild") then Shock(0.008, 0.08, 0.10) else if s == U("severe") then Shock(0.025, 0.35, 0.40) else Shock(0.015, 0.18, 0.20)
}
function Paths(n: int): nat { if n < 50 then 50 else if n > 2000 then 2000 else n }
// Seeded generator: whole-number state modulo 2^32.
function Step(s: int): int { (1664525 * s + 1013904223) % 4294967296 }
function Uni(s: int, m: M): real { m.fl(m.fl(m.fl((s as real) / 4294967295.0) * 2.0) - 1.0) }
// Polar Box-Muller with a cached second value. ok turns false after 128 rejected pairs.
function Polar(g: Gen, fuel: nat, m: M): Normal decreases fuel {
  if fuel == 0 then Normal(g.(ok := false), 0.0) else
  var s1 := Step(g.s); var s2 := Step(s1); var u := Uni(s1, m); var v := Uni(s2, m);
  var q := m.fl(m.fl(u * u) + m.fl(v * v));
  if q >= 1.0 || q == 0.0 then Polar(g.(s := s2), fuel - 1, m) else
  var k := m.sq(m.fl(m.fl(-2.0 * m.l(q)) / q));
  Normal(Gen(s2, true, m.fl(v * k), g.ok), m.fl(u * k))
}
function Randn(g: Gen, m: M): Normal { if g.has then Normal(g.(has := false), g.spare) else Polar(g, 128, m) }
function Curve(d: nat, T: nat, p: Shock, g: Gen, out: seq<real>, m: M): Vec decreases T - d {
  if d >= T then Vec(g, out) else
  var base := m.fl(m.fl(p.peak) * m.e(m.fl(-Abs((d - 5) as real) * m.fl(0.3))));
  var z := Randn(g, m);
  Curve(d + 1, T, p, z.g, out + [Max(0.0, m.fl(base + m.fl(z.x * m.fl(p.sigma))))], m)
}
function Scalars(d: nat, T: nat, p: Shock, g: Gen, prev: real, out: seq<real>, m: M): Vec decreases T - d {
  if d >= T then Vec(g, out) else
  var z := Randn(g, m); var shock := m.fl(z.x * m.fl(p.sigma));
  var revert := m.fl(m.fl(1.0 - prev) * m.fl(0.05));
  var next := Max(0.5, m.fl(m.fl(prev + shock) + revert));
  Scalars(d + 1, T, p, z.g, next, out + [next], m)
}
function Coverage(supply: real, reserve: real, m: M): real {
  if supply > 0.0 then m.fl(reserve / supply) else if reserve > 0.0 then 999.0 else 0.0
}
function Days(d: nat, c: seq<real>, x: seq<real>, p: Shock, supply: real, reserve: real, low: real, days: nat, m: M): Path decreases |c| - d {
  if d >= |c| then Path(Coverage(supply, reserve, m), low, days) else
  var red := m.fl(supply * c[d]); var sc := At(x, d);
  var fire := m.fl(m.fl(red * m.fl(p.fire)) * sc);
  var s := Max(0.0, m.fl(supply - red));
  var r := m.fl(Max(0.0, m.fl(m.fl(reserve - red) - fire)) * sc);
  var cov := Coverage(s, r, m);
  Days(d + 1, c, x, p, s, r, if cov < low then cov else low, if cov < 1.0 && s > 0.0 then days + 1 else days, m)
}
function Run(k: nat, a: In, p: Shock, g: Gen, cov: seq<real>, low: seq<real>, m: M): Sims decreases k {
  if k == 0 then Sims(cov, low, g.ok) else
  var c := Curve(0, a.T, p, g, [], m);
  var x := Scalars(1, a.T, p, c.g, 1.0, [1.0], m);
  var path := Days(0, c.v, x.v, p, 1.0, a.rr, a.rr, 0, m);
  Run(k - 1, a, p, x.g, cov + [path.end], low + [path.low], m)
}
opaque function Simulate(a: In, m: M): Sims {
  Run(Paths(a.n), a, Profile(a.scenario), Gen(a.seed % 4294967296, false, 0.0, true), [], [], m)
}
function Below(s: seq<real>): nat { if |s| == 0 then 0 else (if s[0] < 1.0 then 1 else 0) + Below(s[1..]) }
// Nearest rank: index ceil(q*n)-1, held inside the list.
function Rank(q: real, n: nat, m: M): int {
  var k := -((-m.fl(m.fl(q) * (n as real))).Floor) - 1;
  if k < 0 then 0 else if k > n - 1 then n - 1 else k
}
function Pct(s: seq<real>, q: real, m: M): real { At(Sort(s), Rank(q, |s|, m)) }
function Figure(x: real, k: real, m: M): real { m.fl(Fix(x, k)) }
function Share(c: nat, n: nat, m: M): real { if n == 0 then 0.0 else Figure(m.fl(m.fl((c as real) / (n as real)) * 100.0), 100.0, m) }
function Verdict(b: real): str { if b < 5.0 then U("ADEQUATE") else if b < 20.0 then U("AT_RISK") else U("BREACH_LIKELY") }
function Warnings(b: real, buffered: bool): seq<str> {
  (if b < 5.0 then [] else if b < 20.0 then [U("MICA_ART36_RESERVE_AT_RISK")] else [U("MICA_ART36_RESERVE_BREACH_LIKELY")])
  + (if buffered then [] else [U("MICA_ART36_BUFFER_INSUFFICIENT")])
}

method TwinCompute(a: In, m: M) returns (o: Out)
  ensures a.n < 50 ==> o.n == 50
  ensures a.n > 2000 ==> o.n == 2000
  ensures 50 <= a.n <= 2000 ==> o.n == a.n
  ensures a.scenario != U("mild") && a.scenario != U("severe") ==> o.scenario == U("moderate")
  ensures a.scenario == U("mild") || a.scenario == U("severe") ==> o.scenario == a.scenario
  ensures o.T == a.T
  ensures o.p50 == Figure(Pct(Simulate(a, m).cov, 0.50, m), 10000.0, m)
  ensures o.p5 == Figure(Pct(Simulate(a, m).cov, 0.05, m), 10000.0, m)
  ensures o.breach == Share(Below(Simulate(a, m).cov), Paths(a.n), m)
  ensures o.peak == Share(Below(Simulate(a, m).low), Paths(a.n), m)
  ensures o.p5 >= m.fl(1.0 + a.buf) ==> o.adequate == 100.0
  ensures !(o.p5 >= m.fl(1.0 + a.buf)) ==> o.adequate == 0.0
  ensures o.breach < 5.0 ==> o.verdict == U("ADEQUATE")
  ensures 5.0 <= o.breach < 20.0 ==> o.verdict == U("AT_RISK")
  ensures o.breach >= 20.0 ==> o.verdict == U("BREACH_LIKELY")
  ensures o.warnings == Warnings(o.breach, o.p5 >= m.fl(1.0 + a.buf))
  ensures o.ok == Simulate(a, m).ok
{
  var t := Simulate(a, m); var n := Paths(a.n);
  var p50 := Figure(Pct(t.cov, 0.50, m), 10000.0, m); var p5 := Figure(Pct(t.cov, 0.05, m), 10000.0, m);
  var b := Share(Below(t.cov), n, m); var buffered := p5 >= m.fl(1.0 + a.buf);
  o := Out(Verdict(b), p50, p5, b, Share(Below(t.low), n, m), if buffered then 100.0 else 0.0,
           Effective(a.scenario), n, a.T, Warnings(b, buffered), t.ok);
}
method AssertSpec(a: In, m: M) {
  hide *;
  var o := TwinCompute(a, m);
  assert a.n < 50 ==> o.n == 50;
  assert a.n > 2000 ==> o.n == 2000;
  assert 50 <= a.n <= 2000 ==> o.n == a.n;
  assert a.scenario != U("mild") && a.scenario != U("severe") ==> o.scenario == U("moderate");
  assert a.scenario == U("mild") || a.scenario == U("severe") ==> o.scenario == a.scenario;
  assert o.T == a.T;
  assert o.p50 == Figure(Pct(Simulate(a, m).cov, 0.50, m), 10000.0, m);
  assert o.p5 == Figure(Pct(Simulate(a, m).cov, 0.05, m), 10000.0, m);
  assert o.breach == Share(Below(Simulate(a, m).cov), Paths(a.n), m);
  assert o.peak == Share(Below(Simulate(a, m).low), Paths(a.n), m);
  assert o.p5 >= m.fl(1.0 + a.buf) ==> o.adequate == 100.0;
  assert !(o.p5 >= m.fl(1.0 + a.buf)) ==> o.adequate == 0.0;
  assert o.breach < 5.0 ==> o.verdict == U("ADEQUATE");
  assert 5.0 <= o.breach < 20.0 ==> o.verdict == U("AT_RISK");
  assert o.breach >= 20.0 ==> o.verdict == U("BREACH_LIKELY");
  assert o.warnings == Warnings(o.breach, o.p5 >= m.fl(1.0 + a.buf));
  assert o.ok == Simulate(a, m).ok;
}
lemma GeneratorExample()
  ensures Step(42) == 1083814273 && Step(Step(42)) == 378494188
{}
lemma BandExample()
  ensures Paths(10) == 50 && Paths(5000) == 2000
  ensures Verdict(4.99) == U("ADEQUATE") && Verdict(5.0) == U("AT_RISK") && Verdict(20.0) == U("BREACH_LIKELY")
  ensures Fix(1.00005, 10000.0) == 1.0001
  ensures Below([1.0, 0.5]) == 1
{}
