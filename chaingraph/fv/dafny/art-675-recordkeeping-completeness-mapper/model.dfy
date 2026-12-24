// Target: art-675-recordkeeping-completeness-mapper
//
// Self-contained model of compute(pp) over exact values: `int` for counts and
// the whole-number completeness percentage, `seq<char>` for names / verdicts /
// retrieval enums, `bool` for the captured flag. NO float types anywhere.
// kernel.mjs:105 roundHalfUp(x)=floor(x+1/2) on x>=0 is modeled as
// roundWhole(v) = (v + 1/2).Floor over exact real v = 100*captured/total.

// compute() reads an arbitrary JS value. The driver only tags it (In);
// every validation decision, the fail-closed payload and the roll-up are here.
// Strings arrive as UTF-16 code units, so equality is exactly JS equality.

newtype u16 = x: int | 0 <= x < 0x1_0000

datatype Name = NStr(units: seq<u16>) | NOther
datatype Flag = FBool(value: bool) | FOther
datatype Retr = RStr(units: seq<u16>) | ROther
datatype Row = Row(name: Name, captured: Flag, retrieval: Retr)
datatype In = NotArr | Arr(rows: seq<Row>)

datatype Channel = Channel(name: seq<u16>, captured: bool, retrieval_test: seq<char>)

datatype Out =
  | Fail(uncaptured: seq<seq<u16>>, domain_errors: seq<seq<char>>, trace: seq<char>)
  | Ok(
  total: int,
  captured: int,
  completeness_pct: int,
  uncaptured: seq<seq<u16>>,
  retrieval_passes: int,
  overall: seq<char>
)

predicate ValidRetrieval(s: seq<char>)
{
  s == "pass" || s == "fail" || s == "not_run"
}

predicate ChannelsOK(cs: seq<Channel>, i: int)
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then true
  else cs[i].name != [] && ValidRetrieval(cs[i].retrieval_test) && ChannelsOK(cs, i + 1)
}

predicate NamesUnique(cs: seq<Channel>)
{
  forall i, j :: 0 <= i < |cs| && 0 <= j < |cs| && i != j ==> cs[i].name != cs[j].name
}

function CountCapturedFrom(cs: seq<Channel>, i: int): int
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then 0 else (if cs[i].captured then 1 else 0) + CountCapturedFrom(cs, i + 1)
}

function CountCaptured(cs: seq<Channel>): int
{
  CountCapturedFrom(cs, 0)
}

function CountPassesFrom(cs: seq<Channel>, i: int): int
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then 0 else (if cs[i].retrieval_test == "pass" then 1 else 0) + CountPassesFrom(cs, i + 1)
}

function CountPasses(cs: seq<Channel>): int
{
  CountPassesFrom(cs, 0)
}

function CountUncapturedFrom(cs: seq<Channel>, i: int): int
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then 0 else (if cs[i].captured then 0 else 1) + CountUncapturedFrom(cs, i + 1)
}

function CountUncaptured(cs: seq<Channel>): int
{
  CountUncapturedFrom(cs, 0)
}

function UncapturedNamesFrom(cs: seq<Channel>, i: int): seq<seq<u16>>
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then [] else (if cs[i].captured then [] else [cs[i].name]) + UncapturedNamesFrom(cs, i + 1)
}

function UncapturedNames(cs: seq<Channel>): seq<seq<u16>>
{
  UncapturedNamesFrom(cs, 0)
}

function HasNotRunFrom(cs: seq<Channel>, i: int): bool
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then false else cs[i].retrieval_test == "not_run" || HasNotRunFrom(cs, i + 1)
}

function HasNotRun(cs: seq<Channel>): bool
{
  HasNotRunFrom(cs, 0)
}

function roundWhole(v: real): int
{
  (v + 0.5).Floor
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundWholeMono(a: real, b: real)
  requires a <= b
  ensures roundWhole(a) <= roundWhole(b)
{
  FloorMono(a + 0.5, b + 0.5);
}

lemma RoundWholeZero()
  ensures roundWhole(0.0) == 0
{
}

lemma RoundWhole100()
  ensures roundWhole(100.0) == 100
{
}

lemma RoundWholeLow(v: real)
  requires 0.0 <= v
  ensures 0 <= roundWhole(v)
{
  assert v + 0.5 < (v + 0.5).Floor as real + 1.0;
}

lemma RoundWholeHigh(v: real)
  requires v <= 100.0
  ensures roundWhole(v) <= 100
{
  FloorMono(v + 0.5, 100.5);
  assert (100.5).Floor == 100;
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma RealDivNonneg(a: real, b: real)
  requires a >= 0.0
  requires b > 0.0
  ensures a / b >= 0.0
{
  assert 1.0 / b > 0.0;
  assert a / b == a * (1.0 / b);
  MulLeMonoLeft(1.0 / b, 0.0, a);
  assert 0.0 * (1.0 / b) == 0.0;
}

lemma RealDivLeOne(a: real, b: real)
  requires a >= 0.0
  requires a <= b
  requires b > 0.0
  ensures a / b <= 1.0
{
  assert 1.0 / b > 0.0;
  assert a / b == a * (1.0 / b);
  MulLeMonoLeft(1.0 / b, a, b);
  assert b * (1.0 / b) == 1.0;
}

lemma RealDivSelf(b: real)
  requires b > 0.0
  ensures b / b == 1.0
{
}

lemma CountCapturedNonnegFrom(cs: seq<Channel>, i: int)
  requires 0 <= i <= |cs|
  ensures 0 <= CountCapturedFrom(cs, i)
  decreases |cs| - i
{
  if i < |cs| {
    CountCapturedNonnegFrom(cs, i + 1);
  }
}

lemma CountCapturedLeFrom(cs: seq<Channel>, i: int)
  requires 0 <= i <= |cs|
  ensures CountCapturedFrom(cs, i) <= |cs| - i
  decreases |cs| - i
{
  if i < |cs| {
    CountCapturedLeFrom(cs, i + 1);
  }
}

lemma CountPassesNonnegFrom(cs: seq<Channel>, i: int)
  requires 0 <= i <= |cs|
  ensures 0 <= CountPassesFrom(cs, i)
  decreases |cs| - i
{
  if i < |cs| {
    CountPassesNonnegFrom(cs, i + 1);
  }
}

lemma CountPassesLeFrom(cs: seq<Channel>, i: int)
  requires 0 <= i <= |cs|
  ensures CountPassesFrom(cs, i) <= |cs| - i
  decreases |cs| - i
{
  if i < |cs| {
    CountPassesLeFrom(cs, i + 1);
  }
}

lemma UncapturedLenFrom(cs: seq<Channel>, i: int)
  requires 0 <= i <= |cs|
  ensures |UncapturedNamesFrom(cs, i)| == CountUncapturedFrom(cs, i)
  decreases |cs| - i
{
  if i < |cs| {
    UncapturedLenFrom(cs, i + 1);
  }
}

lemma CapturedPlusUncapturedFrom(cs: seq<Channel>, i: int)
  requires 0 <= i <= |cs|
  ensures CountCapturedFrom(cs, i) + CountUncapturedFrom(cs, i) == |cs| - i
  decreases |cs| - i
{
  if i < |cs| {
    CapturedPlusUncapturedFrom(cs, i + 1);
  }
}

lemma NotRunPassesLtFrom(cs: seq<Channel>, i: int)
  requires 0 <= i < |cs|
  requires HasNotRunFrom(cs, i)
  ensures CountPassesFrom(cs, i) < |cs| - i
  decreases |cs| - i
{
  CountPassesLeFrom(cs, i + 1);
  if cs[i].retrieval_test == "not_run" {
    assert CountPassesFrom(cs, i) == CountPassesFrom(cs, i + 1);
  } else {
    assert HasNotRunFrom(cs, i + 1);
    NotRunPassesLtFrom(cs, i + 1);
    assert CountPassesFrom(cs, i) <= 1 + CountPassesFrom(cs, i + 1);
  }
}

const PASS: seq<u16> := [112, 97, 115, 115]
const FAIL: seq<u16> := [102, 97, 105, 108]
const NOT_RUN: seq<u16> := [110, 111, 116, 95, 114, 117, 110]

function Rows(pp: In): seq<Row>
{
  if pp.Arr? then pp.rows else []
}

predicate ShapeOk(pp: In)
{
  pp.Arr? && 0 < |pp.rows| <= 4096
}

predicate BadName(rs: seq<Row>, i: int)
  requires 0 <= i < |rs|
{
  !rs[i].name.NStr? || |rs[i].name.units| == 0 || exists j :: 0 <= j < i && rs[j].name == rs[i].name
}

predicate BadCaptured(r: Row)
{
  !r.captured.FBool?
}

predicate BadRetrieval(r: Row)
{
  !r.retrieval.RStr? || (r.retrieval.units != PASS && r.retrieval.units != FAIL && r.retrieval.units != NOT_RUN)
}

predicate RowOK(rs: seq<Row>, i: int)
  requires 0 <= i < |rs|
{
  !BadName(rs, i) && !BadCaptured(rs[i]) && !BadRetrieval(rs[i])
}

predicate AllRowsOK(rs: seq<Row>, n: int)
  requires 0 <= n <= |rs|
{
  forall k :: 0 <= k < n ==> RowOK(rs, k)
}

predicate Valid(pp: In)
{
  ShapeOk(pp) && AllRowsOK(pp.rows, |pp.rows|)
}

predicate FirstBad(rs: seq<Row>, i: int)
{
  0 <= i < |rs| && AllRowsOK(rs, i) && !RowOK(rs, i)
}

function ToChannel(r: Row): Channel
{
  Channel(if r.name.NStr? then r.name.units else [],
          r.captured == FBool(true),
          if r.retrieval == RStr(PASS) then "pass" else if r.retrieval == RStr(FAIL) then "fail" else "not_run")
}

function Chans(pp: In): seq<Channel>
{
  seq(|Rows(pp)|, i requires 0 <= i < |Rows(pp)| => ToChannel(Rows(pp)[i]))
}

function {:opaque} TraceFor(code: seq<char>): seq<char>
{
  "fail-closed: " +
  (if code == "INVALID_CHANNELS" then "channels must be a non-empty array of channel objects, at most 4096 entries"
   else if code == "INVALID_CHANNEL_NAME" then "each channel.name must be a non-empty string and channel names must be unique"
   else if code == "INVALID_CAPTURED" then "each channel.captured must be a boolean"
   else "each channel.retrieval_test must be one of pass, fail, not_run")
  + "; no completeness roll-up computed -- correct the named inputs and resubmit. Arithmetic of caller-declared channel declarations only: no live records, tapes, feeds, or registers are checked."
}

function Failed(code: seq<char>): Out
{
  Fail([], [code], TraceFor(code))
}

lemma CodesDistinct()
  ensures "INVALID_CHANNEL_NAME"[10] != "INVALID_CAPTURED"[10] && "INVALID_CHANNEL_NAME" != "INVALID_CAPTURED"
  ensures "INVALID_CHANNEL_NAME" != "INVALID_RETRIEVAL_TEST" && "INVALID_CAPTURED" != "INVALID_RETRIEVAL_TEST"
{
}

lemma ScaleDiv(c: real, t: real)
  requires t > 0.0
  ensures 100.0 * c / t == 100.0 * (c / t)
{
}

method TwinCompute(pp: In) returns (o: Out)
  // Which payload, and why (the first failing row decides, in kernel order)
  ensures o.Ok? <==> Valid(pp)
  ensures o.Fail? ==> o.uncaptured == []
  ensures o.Fail? ==> |o.domain_errors| == 1 && o.trace == TraceFor(o.domain_errors[0])
  ensures o.Fail? ==> (o.domain_errors == ["INVALID_CHANNELS"] <==> !ShapeOk(pp))
  ensures o.Fail? && ShapeOk(pp) ==> exists i :: FirstBad(Rows(pp), i) && (o.domain_errors == ["INVALID_CHANNEL_NAME"] <==> BadName(Rows(pp), i)) && (o.domain_errors == ["INVALID_CAPTURED"] <==> !BadName(Rows(pp), i) && BadCaptured(Rows(pp)[i])) && (o.domain_errors == ["INVALID_RETRIEVAL_TEST"] <==> !BadName(Rows(pp), i) && !BadCaptured(Rows(pp)[i]))
  // SPEC S1
  ensures o.Ok? ==> o.total == |Chans(pp)|
  // SPEC S2
  ensures o.Ok? ==> o.captured == CountCaptured(Chans(pp))
  // SPEC S3
  ensures o.Ok? ==> 0 <= o.captured && o.captured <= o.total
  // SPEC S4
  ensures o.Ok? ==> o.retrieval_passes == CountPasses(Chans(pp))
  // SPEC S5
  ensures o.Ok? ==> 0 <= o.retrieval_passes && o.retrieval_passes <= o.total
  // SPEC S6
  ensures o.Ok? ==> o.uncaptured == UncapturedNames(Chans(pp))
  // SPEC S7
  ensures o.Ok? ==> |o.uncaptured| == o.total - o.captured
  // SPEC S8
  ensures o.Ok? ==> o.completeness_pct == roundWhole(100.0 * (o.captured as real) / (o.total as real))
  // SPEC S9
  ensures o.Ok? ==> 0 <= o.completeness_pct && o.completeness_pct <= 100
  // SPEC S10
  ensures o.Ok? ==> (o.captured == o.total ==> o.completeness_pct == 100)
  // SPEC S11
  ensures o.Ok? ==> (o.captured == 0 ==> o.completeness_pct == 0)
  // SPEC S13
  ensures o.Ok? ==> (o.overall == "COMPLETE" ==> (o.captured == o.total && o.retrieval_passes == o.total))
  // SPEC S14
  ensures o.Ok? ==> ((o.captured == o.total && o.retrieval_passes == o.total) ==> o.overall == "COMPLETE")
  // SPEC S15
  ensures o.Ok? ==> ((o.captured < o.total || o.retrieval_passes < o.total) ==> o.overall == "GAPS_FOUND")
  // SPEC S16
  ensures o.Ok? ==> (HasNotRun(Chans(pp)) ==> o.overall == "GAPS_FOUND")
  // SPEC S17
  ensures o.Ok? ==> (HasNotRun(Chans(pp)) ==> o.retrieval_passes < o.total)
{
  if !ShapeOk(pp) {
    return Failed("INVALID_CHANNELS");
  }
  var rs := pp.rows;
  var i := 0;
  while i < |rs| && RowOK(rs, i)
    invariant 0 <= i <= |rs|
    invariant AllRowsOK(rs, i)
  {
    i := i + 1;
  }
  if i < |rs| {
    assert FirstBad(rs, i) && Rows(pp) == rs;
    CodesDistinct();
    if BadName(rs, i) {
      o := Failed("INVALID_CHANNEL_NAME");
    } else if BadCaptured(rs[i]) {
      o := Failed("INVALID_CAPTURED");
    } else {
      o := Failed("INVALID_RETRIEVAL_TEST");
    }
    return;
  }
  assert Valid(pp);
  var channels := Chans(pp);
  var total := |channels|;
  var captured := CountCaptured(channels);
  var passes := CountPasses(channels);
  var uncaptured := UncapturedNames(channels);
  var ratio: real := 100.0 * (captured as real) / (total as real);
  var pct := roundWhole(ratio);
  var overall: seq<char> := "GAPS_FOUND";
  if captured == total && passes == total {
    overall := "COMPLETE";
  }
  o := Ok(total, captured, pct, uncaptured, passes, overall);

  CountCapturedNonnegFrom(channels, 0);
  CountCapturedLeFrom(channels, 0);
  CountPassesNonnegFrom(channels, 0);
  CountPassesLeFrom(channels, 0);
  UncapturedLenFrom(channels, 0);
  CapturedPlusUncapturedFrom(channels, 0);
  assert |uncaptured| == total - captured;

  assert (total as real) > 0.0;
  assert (captured as real) >= 0.0;
  assert (captured as real) <= (total as real);
  assert 100.0 * (captured as real) >= 0.0;
  RealDivNonneg(100.0 * (captured as real), total as real);
  RealDivLeOne((captured as real), total as real);
  assert 100.0 * ((captured as real) / (total as real)) <= 100.0;
  ScaleDiv(captured as real, total as real);
  assert ratio == 100.0 * ((captured as real) / (total as real));
  assert ratio >= 0.0;
  assert ratio <= 100.0;
  RoundWholeLow(ratio);
  RoundWholeHigh(ratio);

  if captured == total {
    RealDivSelf(total as real);
    assert ratio == 100.0;
    RoundWhole100();
    assert pct == 100;
  }
  if captured == 0 {
    assert ratio == 0.0;
    RoundWholeZero();
    assert pct == 0;
  }
  if HasNotRun(channels) {
    NotRunPassesLtFrom(channels, 0);
    assert passes < total;
  }
}

method TwinComputeFull(pp: In) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: In)
{
  var o := TwinCompute(pp);
  assert o.Ok? <==> Valid(pp);
  assert o.Fail? ==> o.uncaptured == [];
  assert o.Fail? ==> |o.domain_errors| == 1 && o.trace == TraceFor(o.domain_errors[0]);
  assert o.Fail? ==> (o.domain_errors == ["INVALID_CHANNELS"] <==> !ShapeOk(pp));
  assert o.Fail? && ShapeOk(pp) ==> exists i :: FirstBad(Rows(pp), i) && (o.domain_errors == ["INVALID_CHANNEL_NAME"] <==> BadName(Rows(pp), i)) && (o.domain_errors == ["INVALID_CAPTURED"] <==> !BadName(Rows(pp), i) && BadCaptured(Rows(pp)[i])) && (o.domain_errors == ["INVALID_RETRIEVAL_TEST"] <==> !BadName(Rows(pp), i) && !BadCaptured(Rows(pp)[i]));
  assert o.Ok? ==> o.total == |Chans(pp)|;
  assert o.Ok? ==> o.captured == CountCaptured(Chans(pp));
  assert o.Ok? ==> 0 <= o.captured && o.captured <= o.total;
  assert o.Ok? ==> o.retrieval_passes == CountPasses(Chans(pp));
  assert o.Ok? ==> 0 <= o.retrieval_passes && o.retrieval_passes <= o.total;
  assert o.Ok? ==> o.uncaptured == UncapturedNames(Chans(pp));
  assert o.Ok? ==> |o.uncaptured| == o.total - o.captured;
  assert o.Ok? ==> o.completeness_pct == roundWhole(100.0 * (o.captured as real) / (o.total as real));
  assert o.Ok? ==> 0 <= o.completeness_pct && o.completeness_pct <= 100;
  assert o.Ok? ==> (o.captured == o.total ==> o.completeness_pct == 100);
  assert o.Ok? ==> (o.captured == 0 ==> o.completeness_pct == 0);
  assert o.Ok? ==> (o.overall == "COMPLETE" ==> (o.captured == o.total && o.retrieval_passes == o.total));
  assert o.Ok? ==> ((o.captured == o.total && o.retrieval_passes == o.total) ==> o.overall == "COMPLETE");
  assert o.Ok? ==> ((o.captured < o.total || o.retrieval_passes < o.total) ==> o.overall == "GAPS_FOUND");
  assert o.Ok? ==> (HasNotRun(Chans(pp)) ==> o.overall == "GAPS_FOUND");
  assert o.Ok? ==> (HasNotRun(Chans(pp)) ==> o.retrieval_passes < o.total);
}
