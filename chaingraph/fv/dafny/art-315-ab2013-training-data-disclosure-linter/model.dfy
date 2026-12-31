// Target: art-315-ab2013-training-data-disclosure-linter
//
// Self-contained exact-value model of compute(pp). Counters are int, datapoint
// names / status strings are seq<char>, disclosure values are the JVal datatype.
// NO float types; no assume/{:axiom}/{:verify false}/{:extern}. The kernel has
// no monetary rounding and no timestamp inputs, so no round-to-cents helper and
// no epoch-minute modeling are present. isPresent is modeled by Present(JVal):
// JNull -> false, JStr -> trimmed length > 0, JOther -> true. The driver only tags
// each value.

datatype JVal = JNull | JStr(s: seq<char>) | JOther

datatype DPResult = DPResult(datapoint: seq<char>, status: seq<char>)

datatype Out = Out(
  per_datapoint: seq<DPResult>,
  missing_datapoints: seq<seq<char>>,
  present_count: int,
  total_datapoints: int,
  all_present: bool,
  insufficient_evidence: bool,
  statute_citation: seq<char>
)

const STATUTE: seq<char> := "Cal. Bus. & Prof. Code §22757.7 (AB 2013), eff. 2026-01-01 -- DRAFT-PINNED against secondary-source summaries"

const DP_NAMES: seq<seq<char>> := [
  "dataset_sources_or_owners",
  "dataset_purpose_alignment",
  "number_of_datapoints",
  "types_of_datapoints",
  "ip_status_copyright_trademark_patent_or_public_domain",
  "purchased_or_licensed",
  "includes_personal_information",
  "includes_aggregate_consumer_information",
  "cleaning_processing_or_modification_description",
  "synthetic_data_use",
  "collection_time_period",
  "collection_dates_or_version"
]

predicate IsWs(c: char)
{
  var x := c as int;
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 || x == 160 || x == 0x1680
  || (x >= 0x2000 && x <= 0x200A) || x == 0x2028 || x == 0x2029 || x == 0x202F
  || x == 0x205F || x == 0x3000 || x == 0xFEFF
}

function Trim(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then Trim(s[1..])
  else if IsWs(s[|s| - 1]) then Trim(s[..|s| - 1])
  else s
}

predicate Present(v: JVal)
{
  match v
  case JNull => false
  case JStr(s) => |Trim(s)| > 0
  case JOther => true
}

function StatusOf(v: JVal): seq<char>
{
  if Present(v) then "present" else "missing"
}

function BuildPer(vals: seq<JVal>, i: int): seq<DPResult>
  requires |vals| == 12
  requires 0 <= i <= 12
  decreases 12 - i
{
  if i == 12 then []
  else [DPResult(DP_NAMES[i], StatusOf(vals[i]))] + BuildPer(vals, i + 1)
}

function BuildMissing(vals: seq<JVal>, i: int): seq<seq<char>>
  requires |vals| == 12
  requires 0 <= i <= 12
  decreases 12 - i
{
  if i == 12 then []
  else if Present(vals[i]) then BuildMissing(vals, i + 1)
  else [DP_NAMES[i]] + BuildMissing(vals, i + 1)
}

function CountPresent(vals: seq<JVal>, i: int): int
  requires |vals| == 12
  requires 0 <= i <= 12
  decreases 12 - i
{
  if i == 12 then 0
  else if Present(vals[i]) then 1 + CountPresent(vals, i + 1)
  else CountPresent(vals, i + 1)
}

function AnyMissing(vals: seq<JVal>, i: int): bool
  requires |vals| == 12
  requires 0 <= i <= 12
  decreases 12 - i
{
  if i == 12 then false
  else if Present(vals[i]) then AnyMissing(vals, i + 1)
  else true
}

lemma CountMissingLen(vals: seq<JVal>, i: int)
  requires |vals| == 12
  requires 0 <= i <= 12
  ensures CountPresent(vals, i) + |BuildMissing(vals, i)| == 12 - i
  decreases 12 - i
{
  if i < 12 {
    if Present(vals[i]) {
      assert CountPresent(vals, i) == 1 + CountPresent(vals, i + 1);
      assert BuildMissing(vals, i) == BuildMissing(vals, i + 1);
    } else {
      assert CountPresent(vals, i) == CountPresent(vals, i + 1);
      assert BuildMissing(vals, i) == [DP_NAMES[i]] + BuildMissing(vals, i + 1);
    }
    CountMissingLen(vals, i + 1);
  }
}

lemma CountBounds(vals: seq<JVal>, i: int)
  requires |vals| == 12
  requires 0 <= i <= 12
  ensures 0 <= CountPresent(vals, i) <= 12 - i
  decreases 12 - i
{
  if i < 12 {
    CountBounds(vals, i + 1);
    if Present(vals[i]) {
      assert CountPresent(vals, i) == 1 + CountPresent(vals, i + 1);
    } else {
      assert CountPresent(vals, i) == CountPresent(vals, i + 1);
    }
  }
}

lemma PerLen(vals: seq<JVal>, i: int)
  requires |vals| == 12
  requires 0 <= i <= 12
  ensures |BuildPer(vals, i)| == 12 - i
  decreases 12 - i
{
  if i < 12 {
    assert BuildPer(vals, i) == [DPResult(DP_NAMES[i], StatusOf(vals[i]))] + BuildPer(vals, i + 1);
    PerLen(vals, i + 1);
  }
}

lemma PerAt(vals: seq<JVal>, i: int, j: int)
  requires |vals| == 12
  requires 0 <= i <= j < 12
  requires j - i < |BuildPer(vals, i)|
  ensures BuildPer(vals, i)[j - i] == DPResult(DP_NAMES[j], StatusOf(vals[j]))
  decreases j - i
{
  assert BuildPer(vals, i) == [DPResult(DP_NAMES[i], StatusOf(vals[i]))] + BuildPer(vals, i + 1);
  if i < j {
    PerAt(vals, i + 1, j);
  }
}

lemma AnyMissingEquiv(vals: seq<JVal>, i: int)
  requires |vals| == 12
  requires 0 <= i <= 12
  ensures AnyMissing(vals, i) == (|BuildMissing(vals, i)| > 0)
  decreases 12 - i
{
  if i < 12 {
    if Present(vals[i]) {
      assert AnyMissing(vals, i) == AnyMissing(vals, i + 1);
      assert BuildMissing(vals, i) == BuildMissing(vals, i + 1);
    } else {
      assert AnyMissing(vals, i);
      assert BuildMissing(vals, i) == [DP_NAMES[i]] + BuildMissing(vals, i + 1);
      assert |BuildMissing(vals, i)| > 0;
    }
    AnyMissingEquiv(vals, i + 1);
  }
}

lemma PerStatusAll(vals: seq<JVal>)
  requires |vals| == 12
  ensures forall i :: 0 <= i < 12 ==> BuildPer(vals, 0)[i].status == StatusOf(vals[i])
{
  PerLen(vals, 0);
  forall i | 0 <= i < 12
    ensures BuildPer(vals, 0)[i].status == StatusOf(vals[i])
  {
    assert i < |BuildPer(vals, 0)|;
    PerAt(vals, 0, i);
  }
}

method TwinCompute(vals: seq<JVal>, keycount: int) returns (o: Out)
  requires |vals| == 12
  requires keycount >= 0
  // SPEC S1
  ensures o.total_datapoints == 12
  // SPEC S2
  ensures |o.per_datapoint| == o.total_datapoints
  // SPEC S3
  ensures o.present_count + |o.missing_datapoints| == o.total_datapoints
  // SPEC S4
  ensures o.all_present == (|o.missing_datapoints| == 0)
  // SPEC S5
  // SPEC S6
  ensures 0 <= o.present_count <= o.total_datapoints
  // SPEC S7
  ensures o.insufficient_evidence == (keycount == 0)
  // SPEC S8
  ensures o.statute_citation == STATUTE
  // SPEC S9
  ensures forall i :: 0 <= i < o.total_datapoints ==> o.per_datapoint[i].status == StatusOf(vals[i])
{
  var per := BuildPer(vals, 0);
  var miss := BuildMissing(vals, 0);
  var pc := CountPresent(vals, 0);
  var ap := !AnyMissing(vals, 0);
  var ins := keycount == 0;

  CountMissingLen(vals, 0);
  CountBounds(vals, 0);
  PerLen(vals, 0);
  AnyMissingEquiv(vals, 0);
  PerStatusAll(vals);
  assert pc + |miss| == 12;
  assert 0 <= pc <= 12;
  assert |per| == 12;
  assert ap == (|miss| == 0);

  o := Out(per, miss, pc, 12, ap, ins, STATUTE);
}

// Every AGREED ensures clause is re-asserted after a real call, so the
// mutation gate's S1-drop and S2-weak mutants are killed by a failing assert.
method AssertSpecs(vals: seq<JVal>, keycount: int)
  requires |vals| == 12
  requires keycount >= 0
{
  var o := TwinCompute(vals, keycount);
  // SPEC S1
  assert o.total_datapoints == 12;
  // SPEC S2
  assert |o.per_datapoint| == o.total_datapoints;
  // SPEC S3
  assert o.present_count + |o.missing_datapoints| == o.total_datapoints;
  // SPEC S4
  assert o.all_present == (|o.missing_datapoints| == 0);
  // SPEC S5
  // SPEC S6
  assert 0 <= o.present_count <= o.total_datapoints;
  // SPEC S7
  assert o.insufficient_evidence == (keycount == 0);
  // SPEC S8
  assert o.statute_citation == STATUTE;
  // SPEC S9
  assert forall i :: 0 <= i < o.total_datapoints ==> o.per_datapoint[i].status == StatusOf(vals[i]);
}

// ---- raw disclosure ----

datatype Disclosure = NotObject | Object(vals: seq<JVal>, keycount: nat)

method TwinComputeFull(d: Disclosure) returns (o: Out)
  requires d.Object? ==> |d.vals| == 12
{
  if d.Object? {
    o := TwinCompute(d.vals, d.keycount);
  } else {
    o := TwinCompute([JNull, JNull, JNull, JNull, JNull, JNull, JNull, JNull, JNull, JNull, JNull, JNull], 0);
  }
}
