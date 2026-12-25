// Period-over-period regulatory-report variance explainer model over exact rationals.
// Models compute(pp) output_payload fields including cell map construction,
// per-line materiality overrides, stable contribution ranking, summary totals,
// JavaScript whitespace trimming, and fixed note text.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull
  | NWrongType

datatype OptReal =
  | NoReal
  | SomeReal(v: real)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype RawCell = RawCell(
  line_item: StrInput,
  value: NumInput
)

datatype RawOverride = RawOverride(
  line_item: seq<char>,
  abs_thr: NumInput,
  pct_thr: NumInput
)

datatype VarianceRow = VarianceRow(
  line_item: seq<char>,
  prior_value: OptReal,
  current_value: OptReal,
  abs_change: OptReal,
  pct_change: OptReal,
  threshold_abs: real,
  threshold_pct: real,
  is_material: bool,
  has_explanation: bool,
  requires_explanation: bool,
  contribution: real,
  rank: int
)

datatype Summary = Summary(
  total_line_items: int,
  material_count: int,
  requires_explanation_count: int,
  total_abs_movement: real,
  all_material_explained: bool
)

datatype Out = Out(
  prior_as_of: OptStr,
  current_as_of: OptStr,
  policy_version: OptStr,
  variances: seq<VarianceRow>,
  summary: Summary,
  note: seq<char>
)

const NOTE_TEXT: seq<char> := "Period-over-period variance, ranked by absolute-movement contribution, flagged against a policy-supplied materiality threshold (default plus per-line overrides). Whether a supplied explanation is adequate is a human review step, not judged here; this output feeds that gate."

function AbsReal(x: real): real
{
  if x < 0.0 then -x else x
}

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
    case _ => NoReal
  }
}

function FiniteOrZero(x: NumInput): real
{
  match x {
    case NFinite(v) => v
    case _ => 0.0
  }
}

function BuildMap(cells: seq<RawCell>, m: map<seq<char>, OptReal>, order: seq<seq<char>>): (map<seq<char>, OptReal>, seq<seq<char>>)
  decreases |cells|
{
  if |cells| == 0 then (m, order)
  else
    var k := SafeStr(cells[0].line_item);
    if k == "" then BuildMap(cells[1..], m, order)
    else
      var nextOrder := if k in m then order else order + [k];
      BuildMap(cells[1..], m[k := FiniteNum(cells[0].value)], nextOrder)
}

function AppendNewKeys(base: seq<seq<char>>, extra: seq<seq<char>>, seen: set<seq<char>>): seq<seq<char>>
  decreases |extra|
{
  if |extra| == 0 then base
  else if extra[0] in seen then AppendNewKeys(base, extra[1..], seen)
  else AppendNewKeys(base + [extra[0]], extra[1..], seen + {extra[0]})
}

function BuildExplainedSet(exps: seq<StrInput>): set<seq<char>>
  decreases |exps|
{
  if |exps| == 0 then {}
  else
    var k := SafeStr(exps[0]);
    if k == "" then BuildExplainedSet(exps[1..])
    else {k} + BuildExplainedSet(exps[1..])
}

function LookupOverride(overrides: seq<RawOverride>, key: seq<char>, defAbs: real, defPct: real): (real, real)
  decreases |overrides|
{
  if |overrides| == 0 then (defAbs, defPct)
  else if overrides[0].line_item == key then
    (
      if FiniteNum(overrides[0].abs_thr).SomeReal? then FiniteNum(overrides[0].abs_thr).v else defAbs,
      if FiniteNum(overrides[0].pct_thr).SomeReal? then FiniteNum(overrides[0].pct_thr).v else defPct
    )
  else LookupOverride(overrides[1..], key, defAbs, defPct)
}

function MakeVariance(
  k: seq<char>,
  priorMap: map<seq<char>, OptReal>,
  currMap: map<seq<char>, OptReal>,
  overrides: seq<RawOverride>,
  defAbs: real,
  defPct: real,
  explained: set<seq<char>>
): VarianceRow
{
  var pVal := if k in priorMap then priorMap[k] else NoReal;
  var cVal := if k in currMap then currMap[k] else NoReal;
  var hasBoth := pVal.SomeReal? && cVal.SomeReal?;
  var absChg := if hasBoth then SomeReal(cVal.v - pVal.v) else NoReal;
  var pctChg := if hasBoth && pVal.v != 0.0 then SomeReal((cVal.v - pVal.v) / AbsReal(pVal.v)) else NoReal;
  var th := LookupOverride(overrides, k, defAbs, defPct);
  var tAbs := th.0;
  var tPct := th.1;
  var bAbs := absChg.SomeReal? && AbsReal(absChg.v) >= tAbs && tAbs > 0.0;
  var bPct := pctChg.SomeReal? && AbsReal(pctChg.v) >= tPct && tPct > 0.0;
  var isMat := bAbs || bPct;
  var hasExp := k in explained;
  var reqExp := isMat && !hasExp;
  var contrib := if absChg.SomeReal? then AbsReal(absChg.v) else 0.0;
  VarianceRow(k, pVal, cVal, absChg, pctChg, tAbs, tPct, isMat, hasExp, reqExp, contrib, 0)
}

function InsertDescStable(x: VarianceRow, ys: seq<VarianceRow>): seq<VarianceRow>
  decreases |ys|
{
  if |ys| == 0 then [x]
  else if x.contribution > ys[0].contribution then [x] + ys
  else [ys[0]] + InsertDescStable(x, ys[1..])
}

function SortDescStable(xs: seq<VarianceRow>, acc: seq<VarianceRow>): seq<VarianceRow>
  decreases |xs|
{
  if |xs| == 0 then acc
  else SortDescStable(xs[1..], InsertDescStable(xs[0], acc))
}

function AssignRanks(xs: seq<VarianceRow>, idx: int): seq<VarianceRow>
  decreases |xs|
{
  if |xs| == 0 then []
  else [xs[0].(rank := idx)] + AssignRanks(xs[1..], idx + 1)
}

function BuildUnsorted(
  keys: seq<seq<char>>,
  priorMap: map<seq<char>, OptReal>,
  currMap: map<seq<char>, OptReal>,
  overrides: seq<RawOverride>,
  defAbs: real,
  defPct: real,
  explained: set<seq<char>>
): seq<VarianceRow>
  decreases |keys|
{
  if |keys| == 0 then []
  else [MakeVariance(keys[0], priorMap, currMap, overrides, defAbs, defPct, explained)] + BuildUnsorted(keys[1..], priorMap, currMap, overrides, defAbs, defPct, explained)
}

function {:opaque} ExpectedVariances(
  priorCells: seq<RawCell>,
  currCells: seq<RawCell>,
  defAbsIn: NumInput,
  defPctIn: NumInput,
  overrides: seq<RawOverride>,
  exps: seq<StrInput>
): seq<VarianceRow>
{
  var pm := BuildMap(priorCells, map[], []);
  var cm := BuildMap(currCells, map[], []);
  var keys := AppendNewKeys(pm.1, cm.1, pm.0.Keys);
  var explained := BuildExplainedSet(exps);
  var unsorted := BuildUnsorted(keys, pm.0, cm.0, overrides, FiniteOrZero(defAbsIn), FiniteOrZero(defPctIn), explained);
  AssignRanks(SortDescStable(unsorted, []), 1)
}

function {:opaque} CountMaterial(vs: seq<VarianceRow>): int
  decreases |vs|
{
  if |vs| == 0 then 0
  else CountMaterial(vs[..|vs| - 1]) + (if vs[|vs| - 1].is_material then 1 else 0)
}

function {:opaque} CountReqExp(vs: seq<VarianceRow>): int
  decreases |vs|
{
  if |vs| == 0 then 0
  else CountReqExp(vs[..|vs| - 1]) + (if vs[|vs| - 1].requires_explanation then 1 else 0)
}

function {:opaque} SumContrib(vs: seq<VarianceRow>): real
  decreases |vs|
{
  if |vs| == 0 then 0.0
  else SumContrib(vs[..|vs| - 1]) + vs[|vs| - 1].contribution
}

method TwinCompute(
  prior_as_of_in: StrInput,
  current_as_of_in: StrInput,
  prior_cells: seq<RawCell>,
  current_cells: seq<RawCell>,
  policy_version_in: StrInput,
  default_threshold_abs_in: NumInput,
  default_threshold_pct_in: NumInput,
  per_line_overrides: seq<RawOverride>,
  explanations: seq<StrInput>
) returns (o: Out)
  ensures o.prior_as_of == (if SafeStr(prior_as_of_in) == "" then NoStr else SomeStr(SafeStr(prior_as_of_in)))
  ensures o.current_as_of == (if SafeStr(current_as_of_in) == "" then NoStr else SomeStr(SafeStr(current_as_of_in)))
  ensures o.policy_version == (if SafeStr(policy_version_in) == "" then NoStr else SomeStr(SafeStr(policy_version_in)))
  ensures o.variances == ExpectedVariances(prior_cells, current_cells, default_threshold_abs_in, default_threshold_pct_in, per_line_overrides, explanations)
  ensures o.summary == Summary(|o.variances|, CountMaterial(o.variances), CountReqExp(o.variances), SumContrib(o.variances), CountReqExp(o.variances) == 0)
  ensures o.note == NOTE_TEXT
{
  var pAsOf := SafeStr(prior_as_of_in);
  var cAsOf := SafeStr(current_as_of_in);
  var polVer := SafeStr(policy_version_in);
  var defAbs := FiniteOrZero(default_threshold_abs_in);
  var defPct := FiniteOrZero(default_threshold_pct_in);

  var pm := BuildMap(prior_cells, map[], []);
  var cm := BuildMap(current_cells, map[], []);
  var keys := AppendNewKeys(pm.1, cm.1, pm.0.Keys);
  var explained := BuildExplainedSet(explanations);
  var unsorted := BuildUnsorted(keys, pm.0, cm.0, per_line_overrides, defAbs, defPct, explained);
  var ranked := AssignRanks(SortDescStable(unsorted, []), 1);
  assert ranked == ExpectedVariances(prior_cells, current_cells, default_threshold_abs_in, default_threshold_pct_in, per_line_overrides, explanations) by {
    reveal ExpectedVariances;
  }

  var matCount := 0;
  var reqCount := 0;
  var totalMove := 0.0;
  assert matCount == CountMaterial(ranked[..0]) by { reveal CountMaterial; }
  assert reqCount == CountReqExp(ranked[..0]) by { reveal CountReqExp; }
  assert totalMove == SumContrib(ranked[..0]) by { reveal SumContrib; }
  var i := 0;
  while i < |ranked|
    invariant 0 <= i <= |ranked|
    invariant matCount == CountMaterial(ranked[..i])
    invariant reqCount == CountReqExp(ranked[..i])
    invariant totalMove == SumContrib(ranked[..i])
  {
    reveal CountMaterial, CountReqExp, SumContrib;
    assert ranked[..i + 1][..i] == ranked[..i];
    assert ranked[..i + 1][i] == ranked[i];
    if ranked[i].is_material {
      matCount := matCount + 1;
    }
    if ranked[i].requires_explanation {
      reqCount := reqCount + 1;
    }
    totalMove := totalMove + ranked[i].contribution;
    i := i + 1;
  }
  assert ranked[..|ranked|] == ranked;

  var summary := Summary(|ranked|, matCount, reqCount, totalMove, reqCount == 0);
  o := Out(
    if pAsOf == "" then NoStr else SomeStr(pAsOf),
    if cAsOf == "" then NoStr else SomeStr(cAsOf),
    if polVer == "" then NoStr else SomeStr(polVer),
    ranked,
    summary,
    NOTE_TEXT
  );
}

method TwinComputeFull(
  prior_as_of_in: StrInput,
  current_as_of_in: StrInput,
  prior_cells: seq<RawCell>,
  current_cells: seq<RawCell>,
  policy_version_in: StrInput,
  default_threshold_abs_in: NumInput,
  default_threshold_pct_in: NumInput,
  per_line_overrides: seq<RawOverride>,
  explanations: seq<StrInput>
) returns (o: Out)
{
  o := TwinCompute(
    prior_as_of_in, current_as_of_in, prior_cells, current_cells,
    policy_version_in, default_threshold_abs_in, default_threshold_pct_in,
    per_line_overrides, explanations
  );
}

method AssertSpec(
  prior_as_of_in: StrInput,
  current_as_of_in: StrInput,
  prior_cells: seq<RawCell>,
  current_cells: seq<RawCell>,
  policy_version_in: StrInput,
  default_threshold_abs_in: NumInput,
  default_threshold_pct_in: NumInput,
  per_line_overrides: seq<RawOverride>,
  explanations: seq<StrInput>
)
{
  var o := TwinCompute(
    prior_as_of_in, current_as_of_in, prior_cells, current_cells,
    policy_version_in, default_threshold_abs_in, default_threshold_pct_in,
    per_line_overrides, explanations
  );
  assert o.prior_as_of == (if SafeStr(prior_as_of_in) == "" then NoStr else SomeStr(SafeStr(prior_as_of_in)));
  assert o.current_as_of == (if SafeStr(current_as_of_in) == "" then NoStr else SomeStr(SafeStr(current_as_of_in)));
  assert o.policy_version == (if SafeStr(policy_version_in) == "" then NoStr else SomeStr(SafeStr(policy_version_in)));
  assert o.variances == ExpectedVariances(prior_cells, current_cells, default_threshold_abs_in, default_threshold_pct_in, per_line_overrides, explanations);
  assert o.summary == Summary(|o.variances|, CountMaterial(o.variances), CountReqExp(o.variances), SumContrib(o.variances), CountReqExp(o.variances) == 0);
  assert o.note == NOTE_TEXT;
}

lemma WitnessEmptyInput()
  ensures ExpectedVariances([], [], NMissing, NMissing, [], []) == []
  ensures CountMaterial([]) == 0 && CountReqExp([]) == 0 && SumContrib([]) == 0.0
{
  reveal ExpectedVariances, CountMaterial, CountReqExp, SumContrib;
}

lemma WitnessCleanExplainedRow()
  ensures var r := MakeVariance("total_loans", map["total_loans" := SomeReal(10000.0)], map["total_loans" := SomeReal(11500.0)], [], 100.0, 0.05, {"total_loans"});
          r.abs_change == SomeReal(1500.0) && r.pct_change == SomeReal(0.15) && r.is_material && r.has_explanation && !r.requires_explanation && r.contribution == 1500.0
{
}
