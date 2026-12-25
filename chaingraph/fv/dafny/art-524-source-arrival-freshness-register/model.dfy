// Source-feed arrival and freshness register model over exact rationals.
// Models compute(pp) output_payload fields including expected-source inventory
// kill condition, observed-arrival matching, lateness and staleness checks,
// JavaScript whitespace trimming, and summary lists.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype OptReal =
  | NoReal
  | SomeReal(v: real)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype RawExpected = RawExpected(
  source_id: StrInput,
  expected_as_of: NumInput,
  freshness_threshold_hours: NumInput
)

datatype RawObserved = RawObserved(
  source_id: StrInput,
  arrived_not_false: bool,
  observed_as_of: NumInput
)

datatype OptObs =
  | NoObs
  | YesObs(o: RawObserved)

datatype Row = Row(
  source_id: seq<char>,
  expected_as_of: OptReal,
  freshness_threshold_hours: OptReal,
  arrived: bool,
  observed_as_of: OptReal,
  late: bool,
  stale: bool,
  source_status: seq<char>
)

datatype Out = Out(
  execution_state: seq<char>,
  decision: OptStr,
  reason: OptStr,
  source_count: int,
  sources: seq<Row>,
  missing_sources: seq<seq<char>>,
  late_or_stale_sources: seq<seq<char>>,
  unknown_freshness_sources: seq<seq<char>>
)

const KILL_REASON: seq<char> := "expected_source_inventory_not_declared"

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function {:opaque} JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function SafeStr(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => JsTrim(s)
    case _ => ""
  }
}

function FiniteNum(x: NumInput): OptReal
{
  match x {
    case NFinite(v) => SomeReal(v)
    case NNull => SomeReal(0.0)
    case _ => NoReal
  }
}

function FindObs(obs: seq<RawObserved>, id: seq<char>, i: int): OptObs
  decreases i + 1
{
  if id == "" || i < 0 || i >= |obs| then NoObs
  else if SafeStr(obs[i].source_id) == id then YesObs(obs[i])
  else FindObs(obs, id, i - 1)
}

function RowOf(es: RawExpected, obs: seq<RawObserved>, reference: OptReal): Row
{
  var sid := SafeStr(es.source_id);
  var expAsOf := FiniteNum(es.expected_as_of);
  var freshThr := FiniteNum(es.freshness_threshold_hours);
  var f := FindObs(obs, sid, |obs| - 1);
  if !f.YesObs? || !f.o.arrived_not_false then
    Row(sid, expAsOf, freshThr, false, NoReal, false, false, "missing")
  else
    var obsAsOf := FiniteNum(f.o.observed_as_of);
    if obsAsOf.NoReal? then
      Row(sid, expAsOf, freshThr, true, NoReal, false, false, "unknown_freshness")
    else
      var late := expAsOf.SomeReal? && obsAsOf.v > expAsOf.v;
      var stale := reference.SomeReal? && freshThr.SomeReal? && (reference.v - obsAsOf.v) > freshThr.v;
      var st := if late && stale then "late_and_stale" else if late then "late" else if stale then "stale" else "current";
      Row(sid, expAsOf, freshThr, true, obsAsOf, late, stale, st)
}

function {:opaque} ExpectedRows(expected: seq<RawExpected>, obs: seq<RawObserved>, reference: OptReal): seq<Row>
  decreases |expected|
{
  if |expected| == 0 then []
  else ExpectedRows(expected[..|expected| - 1], obs, reference) + [RowOf(expected[|expected| - 1], obs, reference)]
}

function {:opaque} FilterMissing(rows: seq<Row>): seq<seq<char>>
  decreases |rows|
{
  if |rows| == 0 then []
  else FilterMissing(rows[..|rows| - 1]) + (if rows[|rows| - 1].source_status == "missing" then [rows[|rows| - 1].source_id] else [])
}

function {:opaque} FilterUnknown(rows: seq<Row>): seq<seq<char>>
  decreases |rows|
{
  if |rows| == 0 then []
  else FilterUnknown(rows[..|rows| - 1]) + (if rows[|rows| - 1].source_status == "unknown_freshness" then [rows[|rows| - 1].source_id] else [])
}

function {:opaque} FilterLateOrStale(rows: seq<Row>): seq<seq<char>>
  decreases |rows|
{
  if |rows| == 0 then []
  else FilterLateOrStale(rows[..|rows| - 1]) + (if rows[|rows| - 1].source_status == "late" || rows[|rows| - 1].source_status == "stale" || rows[|rows| - 1].source_status == "late_and_stale" then [rows[|rows| - 1].source_id] else [])
}

method TwinCompute(
  expected_sources: seq<RawExpected>,
  observed_arrivals: seq<RawObserved>,
  reference_as_of_in: NumInput
) returns (o: Out)
  ensures o.source_count == |expected_sources|
  ensures o.sources == ExpectedRows(expected_sources, observed_arrivals, FiniteNum(reference_as_of_in))
  ensures o.missing_sources == FilterMissing(o.sources)
  ensures o.unknown_freshness_sources == FilterUnknown(o.sources)
  ensures o.late_or_stale_sources == FilterLateOrStale(o.sources)
  ensures o.execution_state == (if |expected_sources| == 0 then "did_not_run" else if |o.missing_sources| == 0 && |o.unknown_freshness_sources| > 0 then "ran_stale" else "ran")
  ensures o.decision == (if |expected_sources| == 0 then NoStr else if |o.missing_sources| > 0 then SomeStr("reject") else if |o.unknown_freshness_sources| > 0 then NoStr else if |o.late_or_stale_sources| > 0 then SomeStr("review_required") else SomeStr("auto_pass"))
  ensures o.reason == (if |expected_sources| == 0 then SomeStr(KILL_REASON) else NoStr)
{
  var reference := FiniteNum(reference_as_of_in);
  if |expected_sources| == 0 {
    assert ExpectedRows(expected_sources, observed_arrivals, reference) == [] by { reveal ExpectedRows; }
    assert FilterMissing([]) == [] by { reveal FilterMissing; }
    assert FilterUnknown([]) == [] by { reveal FilterUnknown; }
    assert FilterLateOrStale([]) == [] by { reveal FilterLateOrStale; }
    o := Out("did_not_run", NoStr, SomeStr(KILL_REASON), 0, [], [], [], []);
    return;
  }

  var rows: seq<Row> := [];
  assert rows == ExpectedRows(expected_sources[..0], observed_arrivals, reference) by { reveal ExpectedRows; }
  var i := 0;
  while i < |expected_sources|
    invariant 0 <= i <= |expected_sources|
    invariant rows == ExpectedRows(expected_sources[..i], observed_arrivals, reference)
  {
    reveal ExpectedRows;
    assert expected_sources[..i + 1][..i] == expected_sources[..i];
    assert expected_sources[..i + 1][i] == expected_sources[i];
    rows := rows + [RowOf(expected_sources[i], observed_arrivals, reference)];
    i := i + 1;
  }
  assert expected_sources[..|expected_sources|] == expected_sources;

  var miss: seq<seq<char>> := [];
  var unk: seq<seq<char>> := [];
  var lateStale: seq<seq<char>> := [];
  assert miss == FilterMissing(rows[..0]) by { reveal FilterMissing; }
  assert unk == FilterUnknown(rows[..0]) by { reveal FilterUnknown; }
  assert lateStale == FilterLateOrStale(rows[..0]) by { reveal FilterLateOrStale; }
  var j := 0;
  while j < |rows|
    invariant 0 <= j <= |rows|
    invariant miss == FilterMissing(rows[..j])
    invariant unk == FilterUnknown(rows[..j])
    invariant lateStale == FilterLateOrStale(rows[..j])
  {
    reveal FilterMissing, FilterUnknown, FilterLateOrStale;
    assert rows[..j + 1][..j] == rows[..j];
    assert rows[..j + 1][j] == rows[j];
    if rows[j].source_status == "missing" {
      miss := miss + [rows[j].source_id];
    }
    if rows[j].source_status == "unknown_freshness" {
      unk := unk + [rows[j].source_id];
    }
    if rows[j].source_status == "late" || rows[j].source_status == "stale" || rows[j].source_status == "late_and_stale" {
      lateStale := lateStale + [rows[j].source_id];
    }
    j := j + 1;
  }
  assert rows[..|rows|] == rows;

  var execState := "ran";
  var dec: OptStr;
  if |miss| > 0 {
    dec := SomeStr("reject");
  } else if |unk| > 0 {
    execState := "ran_stale";
    dec := NoStr;
  } else if |lateStale| > 0 {
    dec := SomeStr("review_required");
  } else {
    dec := SomeStr("auto_pass");
  }

  o := Out(execState, dec, NoStr, |expected_sources|, rows, miss, lateStale, unk);
}

method TwinComputeFull(
  expected_sources: seq<RawExpected>,
  observed_arrivals: seq<RawObserved>,
  reference_as_of_in: NumInput
) returns (o: Out)
{
  o := TwinCompute(expected_sources, observed_arrivals, reference_as_of_in);
}

method AssertSpec(
  expected_sources: seq<RawExpected>,
  observed_arrivals: seq<RawObserved>,
  reference_as_of_in: NumInput
)
{
  var o := TwinCompute(expected_sources, observed_arrivals, reference_as_of_in);
  assert o.source_count == |expected_sources|;
  assert o.sources == ExpectedRows(expected_sources, observed_arrivals, FiniteNum(reference_as_of_in));
  assert o.missing_sources == FilterMissing(o.sources);
  assert o.unknown_freshness_sources == FilterUnknown(o.sources);
  assert o.late_or_stale_sources == FilterLateOrStale(o.sources);
  assert o.execution_state == (if |expected_sources| == 0 then "did_not_run" else if |o.missing_sources| == 0 && |o.unknown_freshness_sources| > 0 then "ran_stale" else "ran");
  assert o.decision == (if |expected_sources| == 0 then NoStr else if |o.missing_sources| > 0 then SomeStr("reject") else if |o.unknown_freshness_sources| > 0 then NoStr else if |o.late_or_stale_sources| > 0 then SomeStr("review_required") else SomeStr("auto_pass"));
  assert o.reason == (if |expected_sources| == 0 then SomeStr(KILL_REASON) else NoStr);
}

lemma WitnessAllCurrent()
  ensures var es := RawExpected(SStr("core-ledger-extract"), NFinite(990.0), NFinite(50.0));
          var obs := [RawObserved(SStr("core-ledger-extract"), true, NFinite(980.0))];
          RowOf(es, obs, SomeReal(1000.0)).source_status == "current"
{
  reveal JsTrim;
}

lemma WitnessMissingAndEmptyId()
  ensures var es := RawExpected(SStr("collateral-position-feed"), NFinite(950.0), NFinite(50.0));
          var obs := [RawObserved(SStr("core-ledger-extract"), true, NFinite(980.0))];
          RowOf(es, obs, SomeReal(1000.0)).source_status == "missing"
  ensures FindObs([RawObserved(SStr(""), true, NFinite(10.0))], "", 0) == NoObs
{
  reveal JsTrim;
}
