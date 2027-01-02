// art-481-rdarr-quality-scorecard — Dafny model.
// Pure integer arithmetic for all 5 RDARR metrics (pct2 scaled x100 = floor(num*10000/den)).

datatype Rat = Rat(num: int, den: int)
predicate ValidRat(r: Rat) { r.den > 0 }

datatype Opt<T> = None | Some(val: T)

datatype JsVal =
  | JsUndef
  | JsNull
  | JsStr(s: string)
  | JsNum(r: Rat)
  | JsBool(b: bool)
  | JsOther

predicate ValidJsVal(v: JsVal)
{
  v.JsNum? ==> ValidRat(v.r)
}

datatype RawArea = AreaAbsent | AreaPresent(v: JsVal)

datatype NotProvenEntry = NotProvenEntry(item: string, detail: string)

datatype AttrEntry = AttrEntry(key: string, val: JsVal)

datatype ExtractRecord = ExtractRecord(
  attributes: seq<AttrEntry>,
  node_id: JsVal,
  as_of_date: JsVal,
  as_of_date_num: Opt<Rat>,
  reconciled: JsVal,
  manual_adjustment: JsVal
)

predicate ValidExtractRecord(r: ExtractRecord)
{
  (forall k :: 0 <= k < |r.attributes| ==> ValidJsVal(r.attributes[k].val)) &&
  ValidJsVal(r.node_id) &&
  ValidJsVal(r.as_of_date) &&
  (r.as_of_date_num.Some? ==> ValidRat(r.as_of_date_num.val)) &&
  ValidJsVal(r.reconciled) &&
  ValidJsVal(r.manual_adjustment)
}

datatype Threshold = Threshold(present: bool, val: Rat)

datatype MetricRow = MetricRow(
  metric: string,
  ecb_prerequisite_area: JsVal,
  record_count: nat,
  total_records: nat,
  value_pct_x100: int,
  threshold_present: bool,
  threshold_val: Rat,
  comparator: string,
  status: string
)

datatype Input = Input(
  guide_version: JsVal,
  cutoff_date: JsVal,
  mandatory_attributes: seq<string>,
  hierarchy_node_ids: seq<JsVal>,
  extract: seq<ExtractRecord>,
  thresholds: seq<Threshold>, // 5 entries in metricDefs order
  areas: seq<RawArea>         // 5 entries in metricDefs order
)

predicate ValidInput(inp: Input)
{
  ValidJsVal(inp.guide_version) &&
  ValidJsVal(inp.cutoff_date) &&
  (forall k :: 0 <= k < |inp.hierarchy_node_ids| ==> ValidJsVal(inp.hierarchy_node_ids[k])) &&
  (forall k :: 0 <= k < |inp.extract| ==> ValidExtractRecord(inp.extract[k])) &&
  |inp.thresholds| == 5 &&
  |inp.areas| == 5 &&
  (forall i :: 0 <= i < 5 ==> ValidRat(inp.thresholds[i].val)) &&
  (forall i :: 0 <= i < 5 ==> inp.areas[i].AreaPresent? ==> ValidJsVal(inp.areas[i].v))
}

predicate HasOtherNode(nodes: seq<JsVal>)
{
  exists k :: 0 <= k < |nodes| && nodes[k].JsOther?
}

predicate IsOutsideInput(inp: Input)
  requires |inp.areas| == 5
{
  inp.guide_version.JsOther? ||
  inp.cutoff_date.JsOther? ||
  (exists i :: 0 <= i < 5 && inp.areas[i].AreaPresent? && inp.areas[i].v.JsOther?) ||
  (HasOtherNode(inp.hierarchy_node_ids) && (exists k :: 0 <= k < |inp.extract| && inp.extract[k].node_id.JsOther?))
}

datatype Output = Output(
  guide_version: JsVal,
  cutoff_date: JsVal,
  total_records: nat,
  metrics: seq<MetricRow>,
  pass_count: nat,
  breach_count: nat,
  missing_threshold_count: nat,
  overall_status: string,
  not_proven: seq<NotProvenEntry>,
  fence: string
)

datatype Result = Ok(o: Output) | Outside

const DEFAULT_GUIDE: string := "ECB Guide on effective risk data aggregation and risk reporting, 3 May 2024"

const DEFAULT_AREAS: seq<string> := [
  "Completeness",
  "Accuracy and integrity",
  "Timeliness",
  "Accuracy and integrity",
  "Adaptability"
]

const FENCE: string := "Extract records and thresholds are SUPPLIED, asserted, and digested into this receipt. This kernel scores deterministic structural metrics against the declared thresholds and attests THAT — never a supervisory pass mark, never a materiality judgement, never confirmation the reported figures reconcile (see art-480), zero-egress by contract."

const METRIC_KEYS: seq<string> := [
  "completeness_pct",
  "referential_integrity_pct",
  "timeliness_pct",
  "reconciliation_coverage_pct",
  "manual_adjustment_ratio_pct"
]

const COMPARATORS: seq<string> := ["min", "min", "min", "min", "max"]

const NP_0_ITEM: string := "Extract accuracy"
const NP_0_DETAIL: string := "Every extract record is caller-supplied and asserted. This kernel checks structural properties (presence, referential linkage, dates, flags) and performs no market-data or source-system lookups (zero-egress)."
const NP_1_ITEM: string := "Threshold appropriateness"
const NP_1_DETAIL: string := "Thresholds and the metric-to-prerequisite-area map are policy inputs supplied by the caller; this kernel takes no position on whether a given threshold set is correct for a given supervisor."
const NP_2_ITEM: string := "Materiality"
const NP_2_DETAIL: string := "Whether a breach is material is a governance judgement outside this kernel's scope — it is never emitted as a kernel output, only pass/breach against the supplied threshold."
const NP_3_ITEM: string := "Aggregation-figure correctness"
const NP_3_DETAIL: string := "This kernel scores data-quality structure only. Whether a reported risk figure recomputes correctly is scored separately by art-480-rdarr-aggregation-recompute."

function RatLe(a: Rat, b: Rat): bool
  requires ValidRat(a) && ValidRat(b)
{
  a.num * b.den <= b.num * a.den
}

function StrLe(a: string, b: string): bool
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else StrLe(a[1..], b[1..])
}

function JsValEq(a: JsVal, b: JsVal): bool
  requires ValidJsVal(a) && ValidJsVal(b)
{
  match a
  case JsUndef => b.JsUndef?
  case JsNull => b.JsNull?
  case JsStr(s1) => b.JsStr? && s1 == b.s
  case JsNum(r1) => b.JsNum? && r1.num * b.r.den == b.r.num * r1.den
  case JsBool(b1) => b.JsBool? && b1 == b.b
  case JsOther => false
}

function LookupAttr(attrs: seq<AttrEntry>, k: string): JsVal
{
  if |attrs| == 0 then JsUndef
  else if attrs[0].key == k then attrs[0].val
  else LookupAttr(attrs[1..], k)
}

function IsPresentVal(v: JsVal): bool
{
  !(v.JsUndef? || v.JsNull? || (v.JsStr? && v.s == ""))
}

function RecordComplete(r: ExtractRecord, mandatory: seq<string>): bool
{
  forall m :: 0 <= m < |mandatory| ==> IsPresentVal(LookupAttr(r.attributes, mandatory[m]))
}

function NodeInList(nodeId: JsVal, nodes: seq<JsVal>): bool
  requires ValidJsVal(nodeId)
  requires forall k :: 0 <= k < |nodes| ==> ValidJsVal(nodes[k])
{
  exists k :: 0 <= k < |nodes| && JsValEq(nodeId, nodes[k])
}

function RecordRefIntact(r: ExtractRecord, nodes: seq<JsVal>): bool
  requires ValidExtractRecord(r)
  requires forall k :: 0 <= k < |nodes| ==> ValidJsVal(nodes[k])
{
  !r.node_id.JsUndef? && !r.node_id.JsNull? && NodeInList(r.node_id, nodes)
}

function RecordTimely(r: ExtractRecord, cutoff: JsVal): bool
  requires ValidExtractRecord(r) && ValidJsVal(cutoff)
{
  r.as_of_date.JsStr? &&
  match cutoff
  case JsUndef => false
  case JsNull => false
  case JsStr(c) => StrLe(r.as_of_date.s, c)
  case JsNum(cr) => r.as_of_date_num.Some? && RatLe(r.as_of_date_num.val, cr)
  case JsBool(cb) => r.as_of_date_num.Some? && RatLe(r.as_of_date_num.val, Rat(if cb then 1 else 0, 1))
  case JsOther => false
}

function RecordReconciled(r: ExtractRecord): bool
{
  r.reconciled == JsBool(true)
}

function RecordManual(r: ExtractRecord): bool
{
  r.manual_adjustment == JsBool(true)
}

function CountComplete(xs: seq<ExtractRecord>, mandatory: seq<string>): nat
{
  if |xs| == 0 then 0
  else (if RecordComplete(xs[|xs| - 1], mandatory) then 1 else 0) + CountComplete(xs[..|xs| - 1], mandatory)
}

function CountRefIntact(xs: seq<ExtractRecord>, nodes: seq<JsVal>): nat
  requires forall k :: 0 <= k < |xs| ==> ValidExtractRecord(xs[k])
  requires forall k :: 0 <= k < |nodes| ==> ValidJsVal(nodes[k])
{
  if |xs| == 0 then 0
  else (if RecordRefIntact(xs[|xs| - 1], nodes) then 1 else 0) + CountRefIntact(xs[..|xs| - 1], nodes)
}

function CountTimely(xs: seq<ExtractRecord>, cutoff: JsVal): nat
  requires forall k :: 0 <= k < |xs| ==> ValidExtractRecord(xs[k])
  requires ValidJsVal(cutoff)
{
  if |xs| == 0 then 0
  else (if RecordTimely(xs[|xs| - 1], cutoff) then 1 else 0) + CountTimely(xs[..|xs| - 1], cutoff)
}

function CountReconciled(xs: seq<ExtractRecord>): nat
{
  if |xs| == 0 then 0
  else (if RecordReconciled(xs[|xs| - 1]) then 1 else 0) + CountReconciled(xs[..|xs| - 1])
}

function CountManual(xs: seq<ExtractRecord>): nat
{
  if |xs| == 0 then 0
  else (if RecordManual(xs[|xs| - 1]) then 1 else 0) + CountManual(xs[..|xs| - 1])
}

function ResolveGuide(v: JsVal): JsVal
{
  if v.JsUndef? || v.JsNull? then JsStr(DEFAULT_GUIDE) else v
}

function ResolveCutoff(v: JsVal): JsVal
{
  if v.JsUndef? || v.JsNull? then JsNull else v
}

function ResolveArea(a: RawArea, idx: int): JsVal
  requires 0 <= idx < 5
{
  match a
  case AreaAbsent => JsStr(DEFAULT_AREAS[idx])
  case AreaPresent(v) => if v.JsUndef? || v.JsNull? then JsNull else v
}

function CountStatus(rows: seq<MetricRow>, target: string): nat
{
  if |rows| == 0 then 0
  else (if rows[|rows| - 1].status == target then 1 else 0) + CountStatus(rows[..|rows| - 1], target)
}

function {:opaque} Pct2X100(num: nat, den: nat): int
  ensures den == 0 ==> Pct2X100(num, den) == 0
  ensures den > 0 ==> Pct2X100(num, den) == (num * 1000000 / den) / 100
{
  if den == 0 then 0 else (num * 1000000 / den) / 100
}

function {:opaque} EvalStatus(valX100: int, thr: Threshold, cmp: string): string
  requires ValidRat(thr.val)
  ensures !thr.present ==> EvalStatus(valX100, thr, cmp) == "threshold_missing"
  ensures (thr.present && cmp == "min") ==> EvalStatus(valX100, thr, cmp) == (if valX100 * thr.val.den >= thr.val.num * 100 then "pass" else "breach")
  ensures (thr.present && cmp != "min") ==> EvalStatus(valX100, thr, cmp) == (if valX100 * thr.val.den <= thr.val.num * 100 then "pass" else "breach")
{
  if !thr.present then "threshold_missing"
  else if cmp == "min" then (if valX100 * thr.val.den >= thr.val.num * 100 then "pass" else "breach")
  else (if valX100 * thr.val.den <= thr.val.num * 100 then "pass" else "breach")
}

method {:isolate_assertions} TwinCompute(inp: Input) returns (res: Result)
  requires ValidInput(inp)
  ensures res.Outside? <==> IsOutsideInput(inp)
  ensures res.Ok? ==> res.o.guide_version == ResolveGuide(inp.guide_version) && res.o.cutoff_date == ResolveCutoff(inp.cutoff_date)
  ensures res.Ok? ==> res.o.total_records == |inp.extract|
  ensures res.Ok? ==> |res.o.metrics| == 5
  ensures res.Ok? ==> res.o.pass_count == CountStatus(res.o.metrics, "pass") && res.o.breach_count == CountStatus(res.o.metrics, "breach") && res.o.missing_threshold_count == CountStatus(res.o.metrics, "threshold_missing")
  ensures res.Ok? ==> res.o.pass_count + res.o.breach_count + res.o.missing_threshold_count == 5
  ensures res.Ok? ==> res.o.overall_status == (if res.o.missing_threshold_count > 0 then "incomplete_policy" else if res.o.breach_count > 0 then "breach" else "pass")
  ensures res.Ok? ==> res.o.metrics[0].record_count == CountComplete(inp.extract, inp.mandatory_attributes)
  ensures res.Ok? ==> res.o.metrics[1].record_count == CountRefIntact(inp.extract, inp.hierarchy_node_ids)
  ensures res.Ok? ==> res.o.metrics[2].record_count == CountTimely(inp.extract, res.o.cutoff_date)
  ensures res.Ok? ==> res.o.metrics[3].record_count == CountReconciled(inp.extract)
  ensures res.Ok? ==> res.o.metrics[4].record_count == CountManual(inp.extract)
  ensures res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].metric == METRIC_KEYS[i] && res.o.metrics[i].ecb_prerequisite_area == ResolveArea(inp.areas[i], i) && res.o.metrics[i].comparator == COMPARATORS[i]
  ensures res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].total_records == res.o.total_records
  ensures res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].value_pct_x100 == Pct2X100(res.o.metrics[i].record_count, res.o.total_records)
  ensures res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].threshold_present == inp.thresholds[i].present && res.o.metrics[i].threshold_val == inp.thresholds[i].val
  ensures res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].status == EvalStatus(res.o.metrics[i].value_pct_x100, inp.thresholds[i], COMPARATORS[i])
  ensures res.Ok? ==> |res.o.not_proven| == 4
  ensures res.Ok? ==> res.o.not_proven[0] == NotProvenEntry("Extract accuracy", "Every extract record is caller-supplied and asserted. This kernel checks structural properties (presence, referential linkage, dates, flags) and performs no market-data or source-system lookups (zero-egress).")
  ensures res.Ok? ==> res.o.not_proven[1] == NotProvenEntry("Threshold appropriateness", "Thresholds and the metric-to-prerequisite-area map are policy inputs supplied by the caller; this kernel takes no position on whether a given threshold set is correct for a given supervisor.")
  ensures res.Ok? ==> res.o.not_proven[2] == NotProvenEntry("Materiality", "Whether a breach is material is a governance judgement outside this kernel's scope — it is never emitted as a kernel output, only pass/breach against the supplied threshold.")
  ensures res.Ok? ==> res.o.not_proven[3] == NotProvenEntry("Aggregation-figure correctness", "This kernel scores data-quality structure only. Whether a reported risk figure recomputes correctly is scored separately by art-480-rdarr-aggregation-recompute.")
  ensures res.Ok? ==> res.o.fence == "Extract records and thresholds are SUPPLIED, asserted, and digested into this receipt. This kernel scores deterministic structural metrics against the declared thresholds and attests THAT — never a supervisory pass mark, never a materiality judgement, never confirmation the reported figures reconcile (see art-480), zero-egress by contract."
{
  if inp.guide_version.JsOther? || inp.cutoff_date.JsOther? {
    return Outside;
  }
  var aIdx := 0;
  while aIdx < 5
    invariant 0 <= aIdx <= 5
    invariant forall k :: 0 <= k < aIdx ==> !(inp.areas[k].AreaPresent? && inp.areas[k].v.JsOther?)
  {
    if inp.areas[aIdx].AreaPresent? && inp.areas[aIdx].v.JsOther? {
      return Outside;
    }
    aIdx := aIdx + 1;
  }

  var hasOtherH := false;
  var hIdx := 0;
  while hIdx < |inp.hierarchy_node_ids|
    invariant 0 <= hIdx <= |inp.hierarchy_node_ids|
    invariant hasOtherH <==> (exists k :: 0 <= k < hIdx && inp.hierarchy_node_ids[k].JsOther?)
  {
    if inp.hierarchy_node_ids[hIdx].JsOther? {
      hasOtherH := true;
    }
    hIdx := hIdx + 1;
  }
  if hasOtherH {
    var eIdx := 0;
    while eIdx < |inp.extract|
      invariant 0 <= eIdx <= |inp.extract|
      invariant forall k :: 0 <= k < eIdx ==> !inp.extract[k].node_id.JsOther?
    {
      if inp.extract[eIdx].node_id.JsOther? {
        return Outside;
      }
      eIdx := eIdx + 1;
    }
  }

  var guide := ResolveGuide(inp.guide_version);
  var cutoff := ResolveCutoff(inp.cutoff_date);

  var total: nat := |inp.extract|;
  var cComp: nat := 0;
  var cRef: nat := 0;
  var cTime: nat := 0;
  var cRec: nat := 0;
  var cMan: nat := 0;

  var i := 0;
  while i < total
    invariant 0 <= i <= total
    invariant cComp == CountComplete(inp.extract[..i], inp.mandatory_attributes)
    invariant cRef == CountRefIntact(inp.extract[..i], inp.hierarchy_node_ids)
    invariant cTime == CountTimely(inp.extract[..i], cutoff)
    invariant cRec == CountReconciled(inp.extract[..i])
    invariant cMan == CountManual(inp.extract[..i])
  {
    var r := inp.extract[i];
    assert inp.extract[..i + 1][..i] == inp.extract[..i];
    if RecordComplete(r, inp.mandatory_attributes) { cComp := cComp + 1; }
    if RecordRefIntact(r, inp.hierarchy_node_ids) { cRef := cRef + 1; }
    if RecordTimely(r, cutoff) { cTime := cTime + 1; }
    if RecordReconciled(r) { cRec := cRec + 1; }
    if RecordManual(r) { cMan := cMan + 1; }
    i := i + 1;
  }
  assert inp.extract[..total] == inp.extract;

  var counts := [cComp, cRef, cTime, cRec, cMan];
  var rows: seq<MetricRow> := [];
  var passC: nat := 0;
  var breachC: nat := 0;
  var missC: nat := 0;

  var j := 0;
  while j < 5
    invariant 0 <= j <= 5
    invariant |rows| == j
    invariant passC == CountStatus(rows, "pass")
    invariant breachC == CountStatus(rows, "breach")
    invariant missC == CountStatus(rows, "threshold_missing")
    invariant passC + breachC + missC == j
    invariant forall k :: 0 <= k < j ==> rows[k].metric == METRIC_KEYS[k] && rows[k].ecb_prerequisite_area == ResolveArea(inp.areas[k], k) && rows[k].comparator == COMPARATORS[k]
    invariant forall k :: 0 <= k < j ==> rows[k].record_count == counts[k] && rows[k].total_records == total
    invariant forall k :: 0 <= k < j ==> rows[k].value_pct_x100 == Pct2X100(rows[k].record_count, total)
    invariant forall k :: 0 <= k < j ==> rows[k].threshold_present == inp.thresholds[k].present && rows[k].threshold_val == inp.thresholds[k].val
    invariant forall k :: 0 <= k < j ==> rows[k].status == EvalStatus(rows[k].value_pct_x100, inp.thresholds[k], COMPARATORS[k])
  {
    var vp := Pct2X100(counts[j], total);
    var st := EvalStatus(vp, inp.thresholds[j], COMPARATORS[j]);
    if st == "pass" { passC := passC + 1; }
    else if st == "breach" { breachC := breachC + 1; }
    else { missC := missC + 1; }
    var row := MetricRow(
      METRIC_KEYS[j], ResolveArea(inp.areas[j], j), counts[j], total, vp,
      inp.thresholds[j].present, inp.thresholds[j].val,
      COMPARATORS[j], st
    );
    var newRows := rows + [row];
    assert newRows[..j] == rows;
    rows := newRows;
    j := j + 1;
  }

  var overall := if missC > 0 then "incomplete_policy" else if breachC > 0 then "breach" else "pass";
  var np := [
    NotProvenEntry(NP_0_ITEM, NP_0_DETAIL),
    NotProvenEntry(NP_1_ITEM, NP_1_DETAIL),
    NotProvenEntry(NP_2_ITEM, NP_2_DETAIL),
    NotProvenEntry(NP_3_ITEM, NP_3_DETAIL)
  ];
  res := Ok(Output(guide, cutoff, total, rows, passC, breachC, missC, overall, np, FENCE));
}

method TwinComputeFull(inp: Input) returns (res: Result)
  requires ValidInput(inp)
{
  res := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (res: Result)
  requires ValidInput(inp)
{
  res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  if res.Ok? {
    var o := res.o;
    assert o.metrics[0].record_count == CountComplete(inp.extract, inp.mandatory_attributes);
    assert o.metrics[1].record_count == CountRefIntact(inp.extract, inp.hierarchy_node_ids);
    assert o.metrics[2].record_count == CountTimely(inp.extract, o.cutoff_date);
    assert o.pass_count == CountStatus(o.metrics, "pass");
    assert o.breach_count == CountStatus(o.metrics, "breach");
    assert o.missing_threshold_count == CountStatus(o.metrics, "threshold_missing");
    assert o.pass_count + o.breach_count + o.missing_threshold_count == 5;
    assert (o.missing_threshold_count > 0) <==> (o.overall_status == "incomplete_policy");
    assert (o.missing_threshold_count == 0 && o.breach_count > 0) <==> (o.overall_status == "breach");
    assert (o.missing_threshold_count == 0 && o.breach_count == 0) <==> (o.overall_status == "pass");
    assert |o.not_proven| == 4;
    assert o.fence == FENCE;
  }
}

lemma WitnessPct2ZeroDen()
  ensures Pct2X100(0, 0) == 0
  ensures Pct2X100(2, 3) == 6666
{
  reveal Pct2X100();
}

lemma WitnessEvalStatus()
  ensures EvalStatus(8000, Threshold(true, Rat(80, 1)), "min") == "pass"
  ensures EvalStatus(8001, Threshold(true, Rat(80, 1)), "max") == "breach"
  ensures EvalStatus(5000, Threshold(false, Rat(0, 1)), "min") == "threshold_missing"
{
  reveal EvalStatus();
}

lemma WitnessRecordRules()
  ensures RecordComplete(ExtractRecord([AttrEntry("a", JsStr("v")), AttrEntry("b", JsNum(Rat(0, 1)))], JsStr("n1"), JsStr("2026-01-01"), None, JsBool(true), JsBool(false)), ["a", "b"])
  ensures !RecordComplete(ExtractRecord([AttrEntry("a", JsStr(""))], JsStr("n1"), JsStr("2026-01-01"), None, JsBool(true), JsBool(false)), ["a"])
  ensures RecordRefIntact(ExtractRecord([], JsStr("n1"), JsNull, None, JsBool(false), JsBool(false)), [JsStr("n1"), JsStr("n2")])
  ensures !RecordRefIntact(ExtractRecord([], JsNull, JsNull, None, JsBool(false), JsBool(false)), [JsNull])
  ensures RecordTimely(ExtractRecord([], JsStr("n1"), JsStr("2026-01-01"), None, JsBool(false), JsBool(false)), JsStr("2026-01-02"))
  ensures !RecordTimely(ExtractRecord([], JsStr("n1"), JsStr("2026-01-03"), None, JsBool(false), JsBool(false)), JsStr("2026-01-02"))
{
  var mand := ["a"];
  assert mand[0] == "a" && !IsPresentVal(LookupAttr([AttrEntry("a", JsStr(""))], mand[0]));
  assert JsValEq(JsStr("n1"), [JsStr("n1"), JsStr("n2")][0]);
  assert StrLe("2026-01-01", "2026-01-02");
  assert !StrLe("2026-01-03", "2026-01-02");
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
  requires ValidInput(inp)
{
  var res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  assert res.Ok? ==> res.o.guide_version == ResolveGuide(inp.guide_version) && res.o.cutoff_date == ResolveCutoff(inp.cutoff_date);
  assert res.Ok? ==> res.o.total_records == |inp.extract|;
  assert res.Ok? ==> |res.o.metrics| == 5;
  assert res.Ok? ==> res.o.pass_count == CountStatus(res.o.metrics, "pass") && res.o.breach_count == CountStatus(res.o.metrics, "breach") && res.o.missing_threshold_count == CountStatus(res.o.metrics, "threshold_missing");
  assert res.Ok? ==> res.o.pass_count + res.o.breach_count + res.o.missing_threshold_count == 5;
  assert res.Ok? ==> res.o.overall_status == (if res.o.missing_threshold_count > 0 then "incomplete_policy" else if res.o.breach_count > 0 then "breach" else "pass");
  assert res.Ok? ==> res.o.metrics[0].record_count == CountComplete(inp.extract, inp.mandatory_attributes);
  assert res.Ok? ==> res.o.metrics[1].record_count == CountRefIntact(inp.extract, inp.hierarchy_node_ids);
  assert res.Ok? ==> res.o.metrics[2].record_count == CountTimely(inp.extract, res.o.cutoff_date);
  assert res.Ok? ==> res.o.metrics[3].record_count == CountReconciled(inp.extract);
  assert res.Ok? ==> res.o.metrics[4].record_count == CountManual(inp.extract);
  assert res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].metric == METRIC_KEYS[i] && res.o.metrics[i].ecb_prerequisite_area == ResolveArea(inp.areas[i], i) && res.o.metrics[i].comparator == COMPARATORS[i];
  assert res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].total_records == res.o.total_records;
  assert res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].value_pct_x100 == Pct2X100(res.o.metrics[i].record_count, res.o.total_records);
  assert res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].threshold_present == inp.thresholds[i].present && res.o.metrics[i].threshold_val == inp.thresholds[i].val;
  assert res.Ok? ==> forall i :: 0 <= i < 5 ==> res.o.metrics[i].status == EvalStatus(res.o.metrics[i].value_pct_x100, inp.thresholds[i], COMPARATORS[i]);
  assert res.Ok? ==> |res.o.not_proven| == 4;
  assert res.Ok? ==> res.o.not_proven[0] == NotProvenEntry("Extract accuracy", "Every extract record is caller-supplied and asserted. This kernel checks structural properties (presence, referential linkage, dates, flags) and performs no market-data or source-system lookups (zero-egress).");
  assert res.Ok? ==> res.o.not_proven[1] == NotProvenEntry("Threshold appropriateness", "Thresholds and the metric-to-prerequisite-area map are policy inputs supplied by the caller; this kernel takes no position on whether a given threshold set is correct for a given supervisor.");
  assert res.Ok? ==> res.o.not_proven[2] == NotProvenEntry("Materiality", "Whether a breach is material is a governance judgement outside this kernel's scope — it is never emitted as a kernel output, only pass/breach against the supplied threshold.");
  assert res.Ok? ==> res.o.not_proven[3] == NotProvenEntry("Aggregation-figure correctness", "This kernel scores data-quality structure only. Whether a reported risk figure recomputes correctly is scored separately by art-480-rdarr-aggregation-recompute.");
  assert res.Ok? ==> res.o.fence == "Extract records and thresholds are SUPPLIED, asserted, and digested into this receipt. This kernel scores deterministic structural metrics against the declared thresholds and attests THAT — never a supervisory pass mark, never a materiality judgement, never confirmation the reported figures reconcile (see art-480), zero-egress by contract.";
}
