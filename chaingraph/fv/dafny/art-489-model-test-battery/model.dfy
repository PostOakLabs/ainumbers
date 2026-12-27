datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
function Arr(v: J): seq<J> { if v.JA? then v.a else [] }
function Abs(x: real): real { if x < 0.0 then -x else x }
predicate Falsy(v: J) { v.JU? || v.JN? || v == JB(false) || v == JNum(0.0) || v == JS("") }
function Num(v: J): Opt<real> { if v.JNum? then Some(v.r) else Nil }

// +x.toFixed(10): nearest step of 1e-10 (halves away from zero) on the exact binary value, read back as a double.
function Steps(a: real): int { (a * 10000000000.0 + 0.5).Floor }
function Fix(x: real, fl: real -> real): real {
  if Abs(x) >= 1000000000000000000000.0 then x
  else if x < 0.0 then -fl(Steps(-x) as real / 10000000000.0) else fl(Steps(x) as real / 10000000000.0)
}

// Discrimination.
datatype Obs = Obs(score: real, outcome: int)
function Outcome(v: J): Opt<int> {
  if v == JNum(1.0) || v == JB(true) then Some(1) else if v == JNum(0.0) || v == JB(false) then Some(0) else Nil
}
function Rows(xs: seq<J>): seq<Obs>
  decreases |xs|
{
  if |xs| == 0 then [] else
    var r := xs[|xs|-1];
    var score := Num(Get(r, "score"));
    var outcome := Outcome(Get(r, "outcome"));
    Rows(xs[..|xs|-1]) + (if score.Some? && outcome.Some? then [Obs(score.x, outcome.x)] else [])
}
// Stable sort, highest score first: a new row goes after every row with a score at least as high.
predicate Before(x: Obs, y: Obs) { x.score >= y.score }
function Insert(s: seq<Obs>, r: Obs): seq<Obs>
  decreases |s|
{ if |s| == 0 then [r] else if Before(s[0], r) then [s[0]] + Insert(s[1..], r) else [r] + s }
function Sort(xs: seq<Obs>): seq<Obs>
  decreases |xs|
{ if |xs| == 0 then [] else Insert(Sort(xs[..|xs|-1]), xs[|xs|-1]) }
function Positives(xs: seq<Obs>): nat decreases |xs| { if |xs| == 0 then 0 else Positives(xs[..|xs|-1]) + (if xs[|xs|-1].outcome == 1 then 1 else 0) }
datatype Walk = Walk(p: nat, n: nat, auc: real, ks: real, fpr: real, tpr: real)
function Area(auc: real, fpr: real, lastFpr: real, tpr: real, lastTpr: real, fl: real -> real): real {
  fl(auc + fl(fl(fl(fpr - lastFpr) * fl(tpr + lastTpr)) / 2.0))
}
function Larger(best: real, x: real): real { if x > best then x else best }
function Next(w: Walk, r: Obs, pos: nat, neg: nat, fl: real -> real): Walk
  requires pos > 0 && neg > 0
{
  var p := if r.outcome == 1 then w.p + 1 else w.p;
  var n := if r.outcome == 1 then w.n else w.n + 1;
  var tpr := fl(p as real / pos as real);
  var fpr := fl(n as real / neg as real);
  Walk(p, n, Area(w.auc, fpr, w.fpr, tpr, w.tpr, fl), Larger(w.ks, Abs(fl(tpr - fpr))), fpr, tpr)
}
function Trace(xs: seq<Obs>, pos: nat, neg: nat, fl: real -> real): Walk
  requires pos > 0 && neg > 0
  decreases |xs|
{ if |xs| == 0 then Walk(0, 0, 0.0, 0.0, 0.0, 0.0) else Next(Trace(xs[..|xs|-1], pos, neg, fl), xs[|xs|-1], pos, neg, fl) }
function Gini(auc: real, fl: real -> real): real { fl(fl(2.0 * auc) - 1.0) }
datatype Disc = Disc(gini: real, ks: real)
function Discrimination(xs: seq<J>, fl: real -> real): Opt<Disc> {
  var s := Sort(Rows(xs));
  var pos := Positives(s);
  if pos == 0 || |s| - pos <= 0 then Nil else
    var w := Trace(s, pos, |s| - pos, fl);
    Some(Disc(Fix(Gini(w.auc, fl), fl), Fix(w.ks, fl)))
}

// Stability indexes.
function Count(b: J, k: string, number: J -> Opt<real>): real { var x := number(Get(b, k)); if x.Some? then x.x else 0.0 }
function Total(bs: seq<J>, k: string, number: J -> Opt<real>, fl: real -> real): real
  decreases |bs|
{ if |bs| == 0 then 0.0 else fl(Total(bs[..|bs|-1], k, number, fl) + Count(bs[|bs|-1], k, number)) }
function Floored(p: real, fl: real -> real): real { if p <= 0.0 then fl(0.000001) else p }
function Term(e: real, a: real, ln: real -> real, fl: real -> real): real { if e == 0.0 then 0.0 else fl(fl(a - e) * ln(fl(a / e))) }
function Index(bs: seq<J>, et: real, at: real, number: J -> Opt<real>, ln: real -> real, fl: real -> real): real
  requires et > 0.0 && at > 0.0
  decreases |bs|
{
  if |bs| == 0 then 0.0 else
    var b := bs[|bs|-1];
    var e := Floored(fl(Count(b, "expected_count", number) / et), fl);
    var a := Floored(fl(Count(b, "actual_count", number) / at), fl);
    fl(Index(bs[..|bs|-1], et, at, number, ln, fl) + Term(e, a, ln, fl))
}
function Stability(bs: seq<J>, number: J -> Opt<real>, ln: real -> real, fl: real -> real): Opt<real> {
  var et := Total(bs, "expected_count", number, fl);
  var at := Total(bs, "actual_count", number, fl);
  if |bs| == 0 || et <= 0.0 || at <= 0.0 then Nil else Some(Fix(Index(bs, et, at, number, ln, fl), fl))
}
// `b && b.characteristic`, then String(...).trim(), then the fallback name.
function Name(b: J, text: J -> string): string {
  var t := text(if Falsy(b) then b else Get(b, "characteristic"));
  Unlabelled(t)
}
function Unlabelled(t: string): string { if |t| == 0 then "(unlabeled)" else t }
function Names(bs: seq<J>, text: J -> string): seq<string>
  decreases |bs|
{
  if |bs| == 0 then [] else
    var before := Names(bs[..|bs|-1], text);
    var c := Name(bs[|bs|-1], text);
    if c in before then before else before + [c]
}
function Group(bs: seq<J>, c: string, text: J -> string): seq<J>
  decreases |bs|
{ if |bs| == 0 then [] else Group(bs[..|bs|-1], c, text) + (if Name(bs[|bs|-1], text) == c then [bs[|bs|-1]] else []) }
function MaxOf(best: Opt<real>, x: Opt<real>): Opt<real> {
  if x.Nil? then best else if best.Nil? || x.x > best.x then x else best
}
function Worst(cs: seq<string>, bs: seq<J>, number: J -> Opt<real>, text: J -> string, ln: real -> real, fl: real -> real): Opt<real>
  decreases |cs|
{ if |cs| == 0 then Nil else MaxOf(Worst(cs[..|cs|-1], bs, number, text, ln, fl), Stability(Group(bs, cs[|cs|-1], text), number, ln, fl)) }

// Calibration: largest |actual - predicted| over bins that give both rates.
function Calibration(bs: seq<J>, fl: real -> real): Opt<real>
  decreases |bs|
{
  if |bs| == 0 then Nil else
    var p := Num(Get(bs[|bs|-1], "predicted_rate"));
    var a := Num(Get(bs[|bs|-1], "actual_rate"));
    var before := Calibration(bs[..|bs|-1], fl);
    var soFar := if before.Some? then before.x else 0.0;
    if p.Some? && a.Some? then Some(Larger(soFar, Abs(fl(a.x - p.x))))
    // a bin that is the number 0 passes the tool's finite-number test with no rates in it
    else if bs[|bs|-1] == JNum(0.0) then Some(soFar) else before
}
function Rounded(x: Opt<real>, fl: real -> real): Opt<real> { if x.Some? then Some(Fix(x.x, fl)) else Nil }

function Gate(metric: Opt<real>, threshold: Opt<real>, atLeast: bool): string {
  if metric.Nil? then "skipped_insufficient_data"
  else if threshold.Nil? then "skipped_no_threshold"
  else if (if atLeast then metric.x >= threshold.x else metric.x <= threshold.x) then "pass" else "breach"
}
function Tally(rs: seq<string>, what: string): nat
  decreases |rs|
{ if |rs| == 0 then 0 else Tally(rs[..|rs|-1], what) + (if rs[|rs|-1] == what then 1 else 0) }

datatype Limits = Limits(gini_min: Opt<real>, ks_min: Opt<real>, psi_max: Opt<real>, csi_max: Opt<real>, calibration_max_diff: Opt<real>)
function Threshold(pp: J, k: string): Opt<real> { Num(Get(Get(pp, "thresholds"), k)) }
function Scored(pp: J): seq<J> { Arr(Get(Get(pp, "discrimination"), "scored_outcomes")) }
function Population(pp: J): seq<J> { Arr(Get(Get(pp, "stability"), "population_bins")) }
function Characteristics(pp: J): seq<J> { Arr(Get(Get(pp, "stability"), "characteristic_bins")) }
function Backtest(pp: J): seq<J> { Arr(Get(Get(pp, "backtest"), "bins")) }
function GiniOf(pp: J, fl: real -> real): Opt<real> { var d := Discrimination(Scored(pp), fl); if d.Some? then Some(d.x.gini) else Nil }
function KsOf(pp: J, fl: real -> real): Opt<real> { var d := Discrimination(Scored(pp), fl); if d.Some? then Some(d.x.ks) else Nil }
function PsiOf(pp: J, number: J -> Opt<real>, ln: real -> real, fl: real -> real): Opt<real> { Stability(Population(pp), number, ln, fl) }
function CsiOf(pp: J, number: J -> Opt<real>, text: J -> string, ln: real -> real, fl: real -> real): Opt<real> {
  Worst(Names(Characteristics(pp), text), Characteristics(pp), number, text, ln, fl)
}
function CalOf(pp: J, fl: real -> real): Opt<real> { Rounded(Calibration(Backtest(pp), fl), fl) }

// Sizes past which sums could overflow a double; the model does not cover them.
predicate Odd(x: Opt<real>) {
  x.Some? && x.x != 0.0 && (Abs(x.x) > 1000000000000000000000000000000000000000000000000000000000000.0 || Abs(x.x) < 0.000000000000000000000000000000000000000000000000000000000001)
}
predicate OddBins(bs: seq<J>, number: J -> Opt<real>) {
  exists i :: 0 <= i < |bs| && (Odd(number(Get(bs[i], "expected_count"))) || Odd(number(Get(bs[i], "actual_count"))))
}
predicate OddRates(bs: seq<J>) {
  exists i :: 0 <= i < |bs| && (Odd(Num(Get(bs[i], "predicted_rate"))) || Odd(Num(Get(bs[i], "actual_rate"))))
}
predicate TooExtreme(pp: J, number: J -> Opt<real>) {
  OddBins(Population(pp), number) || OddBins(Characteristics(pp), number) || OddRates(Backtest(pp))
}

datatype Out = Out(thresholds_applied: Limits, results: seq<string>, tests_run: nat, tests_passed: nat, tests_breached: nat, tests_skipped_no_threshold: nat, tests_skipped_insufficient_data: nat)
datatype Result = Outside | Done(d: Out)

function Results(pp: J, number: J -> Opt<real>, text: J -> string, ln: real -> real, fl: real -> real): seq<string> {
  [Gate(GiniOf(pp, fl), Threshold(pp, "gini_min"), true),
   Gate(KsOf(pp, fl), Threshold(pp, "ks_min"), true),
   Gate(PsiOf(pp, number, ln, fl), Threshold(pp, "psi_max"), false),
   Gate(CsiOf(pp, number, text, ln, fl), Threshold(pp, "csi_max"), false),
   Gate(CalOf(pp, fl), Threshold(pp, "calibration_max_diff"), false)]
}
predicate IsResult(r: string) { r == "pass" || r == "breach" || r == "skipped_no_threshold" || r == "skipped_insufficient_data" }
lemma Partition(rs: seq<string>)
  requires forall i :: 0 <= i < |rs| ==> IsResult(rs[i])
  ensures Tally(rs, "pass") + Tally(rs, "breach") + Tally(rs, "skipped_no_threshold") + Tally(rs, "skipped_insufficient_data") == |rs|
  decreases |rs|
{
  assert "pass"[0] != "breach"[0] && "pass"[0] != "skipped_no_threshold"[0] && "breach"[0] != "skipped_no_threshold"[0];
  assert "skipped_no_threshold"[8] != "skipped_insufficient_data"[8] && "pass"[0] != "skipped_insufficient_data"[0] && "breach"[0] != "skipped_insufficient_data"[0];
  if |rs| > 0 { Partition(rs[..|rs|-1]); assert IsResult(rs[|rs|-1]); }
}

method TwinCompute(pp: J, number: J -> Opt<real>, text: J -> string, ln: real -> real, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> TooExtreme(pp, number)
  ensures o.Done? ==> o.d.thresholds_applied.gini_min == Threshold(pp, "gini_min")
  ensures o.Done? ==> o.d.thresholds_applied.ks_min == Threshold(pp, "ks_min")
  ensures o.Done? ==> o.d.thresholds_applied.psi_max == Threshold(pp, "psi_max")
  ensures o.Done? ==> o.d.thresholds_applied.csi_max == Threshold(pp, "csi_max")
  ensures o.Done? ==> o.d.thresholds_applied.calibration_max_diff == Threshold(pp, "calibration_max_diff")
  ensures o.Done? ==> |o.d.results| == 5 && o.d.results[0] == Gate(GiniOf(pp, fl), Threshold(pp, "gini_min"), true)
  ensures o.Done? ==> |o.d.results| == 5 && o.d.results[1] == Gate(KsOf(pp, fl), Threshold(pp, "ks_min"), true)
  ensures o.Done? ==> |o.d.results| == 5 && o.d.results[2] == Gate(PsiOf(pp, number, ln, fl), Threshold(pp, "psi_max"), false)
  ensures o.Done? ==> |o.d.results| == 5 && o.d.results[3] == Gate(CsiOf(pp, number, text, ln, fl), Threshold(pp, "csi_max"), false)
  ensures o.Done? ==> |o.d.results| == 5 && o.d.results[4] == Gate(CalOf(pp, fl), Threshold(pp, "calibration_max_diff"), false)
  ensures o.Done? ==> o.d.tests_passed == Tally(o.d.results, "pass")
  ensures o.Done? ==> o.d.tests_breached == Tally(o.d.results, "breach")
  ensures o.Done? ==> o.d.tests_skipped_no_threshold == Tally(o.d.results, "skipped_no_threshold")
  ensures o.Done? ==> o.d.tests_skipped_insufficient_data == Tally(o.d.results, "skipped_insufficient_data")
  ensures o.Done? ==> o.d.tests_run == o.d.tests_passed + o.d.tests_breached
  ensures o.Done? ==> o.d.tests_run + o.d.tests_skipped_no_threshold + o.d.tests_skipped_insufficient_data == 5
{
  if TooExtreme(pp, number) { return Outside; }
  var rs := Results(pp, number, text, ln, fl);
  assert forall i :: 0 <= i < |rs| ==> IsResult(rs[i]);
  Partition(rs);
  var limits := Limits(Threshold(pp, "gini_min"), Threshold(pp, "ks_min"), Threshold(pp, "psi_max"), Threshold(pp, "csi_max"), Threshold(pp, "calibration_max_diff"));
  var passed := Tally(rs, "pass");
  var breached := Tally(rs, "breach");
  o := Done(Out(limits, rs, passed + breached, passed, breached, Tally(rs, "skipped_no_threshold"), Tally(rs, "skipped_insufficient_data")));
}

lemma ExampleGate()
  ensures Gate(Nil, Some(1.0), true) == "skipped_insufficient_data" && Gate(Some(1.0), Nil, true) == "skipped_no_threshold"
  ensures Gate(Some(1.0), Some(1.0), true) == "pass" && Gate(Some(1.0), Some(1.0), false) == "pass"
  ensures Gate(Some(2.0), Some(1.0), true) == "pass" && Gate(Some(2.0), Some(1.0), false) == "breach" && Gate(Some(0.0), Some(1.0), true) == "breach"
{ }
lemma ExampleHelpers()
  ensures Outcome(JB(true)) == Some(1) && Outcome(JNum(0.0)) == Some(0) && Outcome(JS("1")) == Nil
  ensures Before(Obs(1.0, 0), Obs(1.0, 1)) && !Before(Obs(1.0, 0), Obs(2.0, 1))
  ensures Larger(1.0, 2.0) == 2.0 && Larger(2.0, 1.0) == 2.0
  ensures MaxOf(Some(1.0), Some(2.0)) == Some(2.0) && MaxOf(Some(2.0), Some(1.0)) == Some(2.0) && MaxOf(Some(1.0), Nil) == Some(1.0)
  ensures Unlabelled("") == "(unlabeled)" && Unlabelled("a") == "a"
  ensures Falsy(JNum(0.0)) && Falsy(JS("")) && !Falsy(JNum(1.0))
  ensures Steps(0.00000000005) == 1
{ }
lemma ExampleZeroBin()
  ensures Calibration([JNum(0.0)], x => x) == Some(0.0) && Calibration([JNum(1.0)], x => x) == Nil
{ }
lemma ExampleArithmetic()
  ensures Area(0.0, 1.0, 0.0, 1.0, 1.0, x => x) == 1.0 && Gini(1.0, x => x) == 1.0
  ensures Floored(0.0, x => x) == 0.000001 && Floored(0.5, x => x) == 0.5
  ensures Term(0.5, 0.25, x => 2.0, x => x) == -0.5
{ }

method AssertSpec(pp: J, number: J -> Opt<real>, text: J -> string, ln: real -> real, fl: real -> real)
{
  hide *;
  var o := TwinCompute(pp, number, text, ln, fl);
  assert o.Outside? <==> TooExtreme(pp, number);
  assert o.Done? ==> o.d.thresholds_applied.gini_min == Threshold(pp, "gini_min");
  assert o.Done? ==> o.d.thresholds_applied.ks_min == Threshold(pp, "ks_min");
  assert o.Done? ==> o.d.thresholds_applied.psi_max == Threshold(pp, "psi_max");
  assert o.Done? ==> o.d.thresholds_applied.csi_max == Threshold(pp, "csi_max");
  assert o.Done? ==> o.d.thresholds_applied.calibration_max_diff == Threshold(pp, "calibration_max_diff");
  assert o.Done? ==> |o.d.results| == 5 && o.d.results[0] == Gate(GiniOf(pp, fl), Threshold(pp, "gini_min"), true);
  assert o.Done? ==> |o.d.results| == 5 && o.d.results[1] == Gate(KsOf(pp, fl), Threshold(pp, "ks_min"), true);
  assert o.Done? ==> |o.d.results| == 5 && o.d.results[2] == Gate(PsiOf(pp, number, ln, fl), Threshold(pp, "psi_max"), false);
  assert o.Done? ==> |o.d.results| == 5 && o.d.results[3] == Gate(CsiOf(pp, number, text, ln, fl), Threshold(pp, "csi_max"), false);
  assert o.Done? ==> |o.d.results| == 5 && o.d.results[4] == Gate(CalOf(pp, fl), Threshold(pp, "calibration_max_diff"), false);
  assert o.Done? ==> o.d.tests_passed == Tally(o.d.results, "pass");
  assert o.Done? ==> o.d.tests_breached == Tally(o.d.results, "breach");
  assert o.Done? ==> o.d.tests_skipped_no_threshold == Tally(o.d.results, "skipped_no_threshold");
  assert o.Done? ==> o.d.tests_skipped_insufficient_data == Tally(o.d.results, "skipped_insufficient_data");
  assert o.Done? ==> o.d.tests_run == o.d.tests_passed + o.d.tests_breached;
  assert o.Done? ==> o.d.tests_run + o.d.tests_skipped_no_threshold + o.d.tests_skipped_insufficient_data == 5;
}
