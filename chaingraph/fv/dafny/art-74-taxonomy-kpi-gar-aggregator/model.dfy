// EU Taxonomy KPI and Green Asset Ratio (GAR) aggregator model (exact rational arithmetic with 2-decimal rounding).
// Each amount is the value Number() gives for the field, read as the decimal that String() prints.
// alignment_verdict is also given as its String() form, which the "starts with ALIGNED" rule reads.
// Infinity, and any amount or ratio beyond 9007199254740991, is Outside.

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)

datatype JsVal =
  | JsUndef
  | JsNull
  | JsBool(b: bool)
  | JsNum(r: Rat)
  | JsNaN
  | JsStr(s: string)
  | JsOther(json: string)

datatype RawNum =
  | RawUndef
  | RawNull
  | RawVal(r: OptRat)
  | RawInf

datatype ActivityIn = ActivityIn(
  nace_code: JsVal,
  alignment_verdict: JsVal,
  verdict_text: string,
  turnover: RawNum,
  capex: RawNum,
  opex: RawNum,
  absent: bool
)

datatype GarItemIn = GarItemIn(
  aligned: bool,
  amount: RawNum,
  absent: bool
)

// A list field: not given, given but not a list, or a list.
datatype ActList = NoActs | NotActs | Acts(rows: seq<ActivityIn>)
datatype ItemList = NoItems | NotItems | Items(rows: seq<GarItemIn>)

datatype Input = Input(
  activities: ActList,
  entity_type: JsVal,
  covered_assets: RawNum,
  total_assets: RawNum,
  gar_numerator_items: ItemList
)

datatype KpiRow = KpiRow(
  nace_code: JsVal,
  alignment_verdict: JsVal,
  is_aligned: bool,
  turnover: OptRat,
  capex: OptRat,
  opex: OptRat
)

datatype GarDetail = NoGarDetail | SomeGarDetail(
  aligned_covered_assets: OptRat,
  total_assets: OptRat,
  covered_assets: OptRat,
  gar_denominator_basis: string
)

datatype Output = Output(
  revenue_aligned_pct: OptRat,
  capex_aligned_pct: OptRat,
  opex_aligned_pct: OptRat,
  green_asset_ratio: OptRat,
  gar_detail: GarDetail,
  entity_type: JsVal,
  kpi_breakdown: seq<KpiRow>,
  activity_count: nat,
  aligned_count: nat,
  ref_non_financial: string,
  ref_financial: string,
  note: string
)

datatype Result = Outside | Inside(o: Output)

const DEFAULT_ENTITY_TYPE: string := "non-financial"
const ROUND2_SCALE: PosInt := 100
const GAR_DENOM_BASIS: string := "Total assets per Delegated Act Art 8. Verify denominator exclusions (Reg. 2021/2178 Annex V)."
const REF_NON_FINANCIAL: string := "EU Taxonomy Disclosures Delegated Act (EU) 2021/2178, Art 8"
const REF_FINANCIAL: string := "Taxonomy Delegated Act for credit institutions — GAR Annex V. Verify Omnibus I revisions (in force 28 Jan 2026)."
const NOTE_TEXT: string := "DECISION-SUPPORT DRAFT — not an official Taxonomy disclosure. KPI percentages depend on the scope of activities included. GAR denominator exclusions apply — verify against Reg. 2021/2178 Annex V. Omnibus I revisions (28 Jan 2026) may affect reporting thresholds; verify current edition."

function NullishEmptyStr(v: JsVal): JsVal
{
  if v.JsUndef? || v.JsNull? then JsStr("") else v
}

function UndefDefaultEntityType(v: JsVal): JsVal
{
  if v.JsUndef? then JsStr(DEFAULT_ENTITY_TYPE) else v
}

function RawNumOrZero(x: RawNum): OptRat
{
  match x
  case RawUndef => SomeRat(Rat(0, 1))
  case RawNull => SomeRat(Rat(0, 1))
  case RawVal(r) => r
  case RawInf => NoRat
}

function RawNumUndefZero(x: RawNum): OptRat
{
  match x
  case RawUndef => SomeRat(Rat(0, 1))
  case RawNull => SomeRat(Rat(0, 1))
  case RawVal(r) => r
  case RawInf => NoRat
}

// alignment_verdict === 'ALIGNED' || String(alignment_verdict ?? '').startsWith('ALIGNED')
predicate IsAlignedText(t: string)
{
  |t| >= 7 && t[0..7] == "ALIGNED"
}

predicate IsFinancialEntity(et: JsVal)
{
  et == JsStr("credit-institution") || et == JsStr("insurer")
}

function RatAdd(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function OptRatAdd(a: OptRat, b: OptRat): OptRat
{
  if a.SomeRat? && b.SomeRat? then SomeRat(RatAdd(a.r, b.r)) else NoRat
}

function Round2(r: Rat): Rat
{
  if r.num >= 0 then
    Rat((2 * r.num * ROUND2_SCALE + r.den) / (2 * r.den), ROUND2_SCALE)
  else
    var pos := -r.num;
    Rat(-((2 * pos * ROUND2_SCALE + r.den) / (2 * r.den)), ROUND2_SCALE)
}

function OptRound2(x: OptRat): OptRat
{
  if x.SomeRat? then SomeRat(Round2(x.r)) else NoRat
}

function SafePct(n: OptRat, d: OptRat): OptRat
{
  if d.SomeRat? && d.r.num > 0 then
    if n.SomeRat? then
      SomeRat(Round2(Rat(n.r.num * d.r.den * 100, n.r.den * d.r.num)))
    else
      NoRat
  else
    SomeRat(Rat(0, 1))
}

function {:opaque} KpiBreakdownSpec(acts: seq<ActivityIn>): seq<KpiRow>
{
  if |acts| == 0 then []
  else
    var a := acts[|acts| - 1];
    KpiBreakdownSpec(acts[..|acts| - 1]) + [KpiRow(
      NullishEmptyStr(a.nace_code),
      NullishEmptyStr(a.alignment_verdict),
      IsAlignedText(a.verdict_text),
      RawNumOrZero(a.turnover),
      RawNumOrZero(a.capex),
      RawNumOrZero(a.opex)
    )]
}

function {:opaque} SumTurnoverSpec(rows: seq<KpiRow>, alignedOnly: bool): OptRat
{
  if |rows| == 0 then SomeRat(Rat(0, 1))
  else
    var prev := SumTurnoverSpec(rows[..|rows| - 1], alignedOnly);
    var r := rows[|rows| - 1];
    if !alignedOnly || r.is_aligned then OptRatAdd(prev, r.turnover) else prev
}

function {:opaque} SumCapexSpec(rows: seq<KpiRow>, alignedOnly: bool): OptRat
{
  if |rows| == 0 then SomeRat(Rat(0, 1))
  else
    var prev := SumCapexSpec(rows[..|rows| - 1], alignedOnly);
    var r := rows[|rows| - 1];
    if !alignedOnly || r.is_aligned then OptRatAdd(prev, r.capex) else prev
}

function {:opaque} SumOpexSpec(rows: seq<KpiRow>, alignedOnly: bool): OptRat
{
  if |rows| == 0 then SomeRat(Rat(0, 1))
  else
    var prev := SumOpexSpec(rows[..|rows| - 1], alignedOnly);
    var r := rows[|rows| - 1];
    if !alignedOnly || r.is_aligned then OptRatAdd(prev, r.opex) else prev
}

function {:opaque} CountAlignedSpec(rows: seq<KpiRow>): nat
{
  if |rows| == 0 then 0
  else CountAlignedSpec(rows[..|rows| - 1]) + (if rows[|rows| - 1].is_aligned then 1 else 0)
}

function {:opaque} SumGarAlignedSpec(items: seq<GarItemIn>): OptRat
{
  if |items| == 0 then SomeRat(Rat(0, 1))
  else
    var prev := SumGarAlignedSpec(items[..|items| - 1]);
    var it := items[|items| - 1];
    if it.aligned then OptRatAdd(prev, RawNumOrZero(it.amount)) else prev
}

method AggregateActivities(acts: seq<ActivityIn>)
  returns (rows: seq<KpiRow>, totT: OptRat, alT: OptRat, totC: OptRat, alC: OptRat, totO: OptRat, alO: OptRat, alCnt: nat)
  ensures rows == KpiBreakdownSpec(acts)
  ensures |rows| == |acts|
  ensures totT == SumTurnoverSpec(rows, false) && alT == SumTurnoverSpec(rows, true)
  ensures totC == SumCapexSpec(rows, false) && alC == SumCapexSpec(rows, true)
  ensures totO == SumOpexSpec(rows, false) && alO == SumOpexSpec(rows, true)
  ensures alCnt == CountAlignedSpec(rows)
{
  reveal KpiBreakdownSpec();
  reveal SumTurnoverSpec();
  reveal SumCapexSpec();
  reveal SumOpexSpec();
  reveal CountAlignedSpec();
  rows := [];
  totT := SomeRat(Rat(0, 1)); alT := SomeRat(Rat(0, 1));
  totC := SomeRat(Rat(0, 1)); alC := SomeRat(Rat(0, 1));
  totO := SomeRat(Rat(0, 1)); alO := SomeRat(Rat(0, 1));
  alCnt := 0;

  var i := 0;
  while i < |acts|
    invariant 0 <= i <= |acts|
    invariant rows == KpiBreakdownSpec(acts[..i])
    invariant |rows| == i
    invariant totT == SumTurnoverSpec(rows, false) && alT == SumTurnoverSpec(rows, true)
    invariant totC == SumCapexSpec(rows, false) && alC == SumCapexSpec(rows, true)
    invariant totO == SumOpexSpec(rows, false) && alO == SumOpexSpec(rows, true)
    invariant alCnt == CountAlignedSpec(rows)
  {
    assert acts[..i + 1][..i] == acts[..i];
    var a := acts[i];
    var isAl := IsAlignedText(a.verdict_text);
    var tv := RawNumOrZero(a.turnover);
    var cv := RawNumOrZero(a.capex);
    var ov := RawNumOrZero(a.opex);
    var row := KpiRow(NullishEmptyStr(a.nace_code), NullishEmptyStr(a.alignment_verdict), isAl, tv, cv, ov);
    var nextRows := rows + [row];
    assert nextRows[..|rows|] == rows;
    rows := nextRows;
    totT := OptRatAdd(totT, tv);
    totC := OptRatAdd(totC, cv);
    totO := OptRatAdd(totO, ov);
    if isAl {
      alT := OptRatAdd(alT, tv);
      alC := OptRatAdd(alC, cv);
      alO := OptRatAdd(alO, ov);
      alCnt := alCnt + 1;
    }
    i := i + 1;
  }
  assert acts[..|acts|] == acts;
}

method AggregateGar(items: seq<GarItemIn>) returns (alCov: OptRat)
  ensures alCov == SumGarAlignedSpec(items)
{
  reveal SumGarAlignedSpec();
  alCov := SomeRat(Rat(0, 1));
  var i := 0;
  while i < |items|
    invariant 0 <= i <= |items|
    invariant alCov == SumGarAlignedSpec(items[..i])
  {
    assert items[..i + 1][..i] == items[..i];
    if items[i].aligned {
      alCov := OptRatAdd(alCov, RawNumOrZero(items[i].amount));
    }
    i := i + 1;
  }
  assert items[..|items|] == items;
}

function ActRows(inp: Input): seq<ActivityIn> { if inp.activities.Acts? then inp.activities.rows else [] }
function ItemRows(inp: Input): seq<GarItemIn> { if inp.gar_numerator_items.Items? then inp.gar_numerator_items.rows else [] }

const MAX_WHOLE: int := 9007199254740991

predicate BeyondOpt(x: OptRat) { x.SomeRat? && (x.r.num > MAX_WHOLE * x.r.den || x.r.num < -MAX_WHOLE * x.r.den) }
predicate BeyondRaw(x: RawNum) { x.RawInf? || (x.RawVal? && BeyondOpt(x.r)) }

// The inputs the model does not cover: a list field that is not a list, an empty element,
// a number that is not finite or is too large, or a ratio that is too large.
predicate IsOutside(inp: Input)
{
  var rows := KpiBreakdownSpec(ActRows(inp));
  var financial := IsFinancialEntity(UndefDefaultEntityType(inp.entity_type));
  inp.activities.NotActs? || inp.entity_type.JsNaN? ||
  BeyondRaw(inp.total_assets) || BeyondRaw(inp.covered_assets) ||
  (exists i | 0 <= i < |ActRows(inp)| :: var a := ActRows(inp)[i]; a.absent || a.nace_code.JsNaN? || a.alignment_verdict.JsNaN? || BeyondRaw(a.turnover) || BeyondRaw(a.capex) || BeyondRaw(a.opex)) ||
  BeyondOpt(SafePct(SumTurnoverSpec(rows, true), SumTurnoverSpec(rows, false))) ||
  BeyondOpt(SafePct(SumCapexSpec(rows, true), SumCapexSpec(rows, false))) ||
  BeyondOpt(SafePct(SumOpexSpec(rows, true), SumOpexSpec(rows, false))) ||
  (financial && (inp.gar_numerator_items.NotItems? ||
    (exists i | 0 <= i < |ItemRows(inp)| :: var it := ItemRows(inp)[i]; it.absent || BeyondRaw(it.amount)) ||
    BeyondOpt(SafePct(SumGarAlignedSpec(ItemRows(inp)), RawNumUndefZero(inp.total_assets))) ||
    BeyondOpt(SumGarAlignedSpec(ItemRows(inp)))))
}

method TwinCompute(inp: Input) returns (r: Result)
  ensures r.Outside? <==> IsOutside(inp)
  ensures r.Inside? ==> r.o.entity_type == UndefDefaultEntityType(inp.entity_type)
  ensures r.Inside? ==> r.o.kpi_breakdown == KpiBreakdownSpec(ActRows(inp))
  ensures r.Inside? ==> r.o.activity_count == |ActRows(inp)|
  ensures r.Inside? ==> r.o.aligned_count == CountAlignedSpec(r.o.kpi_breakdown)
  ensures r.Inside? ==> r.o.revenue_aligned_pct == SafePct(SumTurnoverSpec(r.o.kpi_breakdown, true), SumTurnoverSpec(r.o.kpi_breakdown, false))
  ensures r.Inside? ==> r.o.capex_aligned_pct == SafePct(SumCapexSpec(r.o.kpi_breakdown, true), SumCapexSpec(r.o.kpi_breakdown, false))
  ensures r.Inside? ==> r.o.opex_aligned_pct == SafePct(SumOpexSpec(r.o.kpi_breakdown, true), SumOpexSpec(r.o.kpi_breakdown, false))
  ensures r.Inside? && !IsFinancialEntity(r.o.entity_type) ==> (r.o.green_asset_ratio == NoRat && r.o.gar_detail == NoGarDetail)
  ensures r.Inside? && IsFinancialEntity(r.o.entity_type) ==> (r.o.green_asset_ratio == SafePct(SumGarAlignedSpec(ItemRows(inp)), RawNumUndefZero(inp.total_assets)) && r.o.gar_detail == SomeGarDetail(OptRound2(SumGarAlignedSpec(ItemRows(inp))), RawNumUndefZero(inp.total_assets), RawNumUndefZero(inp.covered_assets), GAR_DENOM_BASIS))
  ensures r.Inside? ==> r.o.ref_non_financial == REF_NON_FINANCIAL && r.o.ref_financial == REF_FINANCIAL && r.o.note == NOTE_TEXT
{
  if IsOutside(inp) {
    return Outside;
  }
  var et := UndefDefaultEntityType(inp.entity_type);
  var rows, totT, alT, totC, alC, totO, alO, alCnt := AggregateActivities(ActRows(inp));

  var revPct := SafePct(alT, totT);
  var capPct := SafePct(alC, totC);
  var opxPct := SafePct(alO, totO);

  var gar: OptRat := NoRat;
  var gd: GarDetail := NoGarDetail;
  if IsFinancialEntity(et) {
    var alCov := AggregateGar(ItemRows(inp));
    var totA := RawNumUndefZero(inp.total_assets);
    var covA := RawNumUndefZero(inp.covered_assets);
    gar := SafePct(alCov, totA);
    gd := SomeGarDetail(OptRound2(alCov), totA, covA, GAR_DENOM_BASIS);
  }

  r := Inside(Output(
    revPct, capPct, opxPct, gar, gd, et, rows, |rows|, alCnt,
    REF_NON_FINANCIAL, REF_FINANCIAL, NOTE_TEXT
  ));
}

method TwinComputeFull(inp: Input) returns (r: Result)
{
  r := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (r: Result)
{
  r := TwinCompute(inp);
  assert r.Outside? <==> IsOutside(inp);
  assert r.Inside? ==> r.o.entity_type == UndefDefaultEntityType(inp.entity_type);
  assert r.Inside? ==> r.o.kpi_breakdown == KpiBreakdownSpec(ActRows(inp));
  assert r.Inside? ==> r.o.activity_count == |ActRows(inp)|;
  assert r.Inside? ==> r.o.aligned_count == CountAlignedSpec(r.o.kpi_breakdown);
  assert r.Inside? ==> r.o.revenue_aligned_pct == SafePct(SumTurnoverSpec(r.o.kpi_breakdown, true), SumTurnoverSpec(r.o.kpi_breakdown, false));
  assert r.Inside? ==> r.o.capex_aligned_pct == SafePct(SumCapexSpec(r.o.kpi_breakdown, true), SumCapexSpec(r.o.kpi_breakdown, false));
  assert r.Inside? ==> r.o.opex_aligned_pct == SafePct(SumOpexSpec(r.o.kpi_breakdown, true), SumOpexSpec(r.o.kpi_breakdown, false));
  assert r.Inside? && !IsFinancialEntity(r.o.entity_type) ==> (r.o.green_asset_ratio == NoRat && r.o.gar_detail == NoGarDetail);
  assert r.Inside? && IsFinancialEntity(r.o.entity_type) ==> (r.o.green_asset_ratio == SafePct(SumGarAlignedSpec(ItemRows(inp)), RawNumUndefZero(inp.total_assets)) && r.o.gar_detail == SomeGarDetail(OptRound2(SumGarAlignedSpec(ItemRows(inp))), RawNumUndefZero(inp.total_assets), RawNumUndefZero(inp.covered_assets), GAR_DENOM_BASIS));
  assert r.Inside? ==> r.o.ref_non_financial == REF_NON_FINANCIAL && r.o.ref_financial == REF_FINANCIAL && r.o.note == NOTE_TEXT;
}

lemma WitnessConstantsAndHelpers()
  ensures DEFAULT_ENTITY_TYPE == "non-financial" && ROUND2_SCALE == 100
  ensures GAR_DENOM_BASIS == "Total assets per Delegated Act Art 8. Verify denominator exclusions (Reg. 2021/2178 Annex V)."
  ensures REF_NON_FINANCIAL == "EU Taxonomy Disclosures Delegated Act (EU) 2021/2178, Art 8"
  ensures REF_FINANCIAL == "Taxonomy Delegated Act for credit institutions — GAR Annex V. Verify Omnibus I revisions (in force 28 Jan 2026)."
  ensures NOTE_TEXT == "DECISION-SUPPORT DRAFT — not an official Taxonomy disclosure. KPI percentages depend on the scope of activities included. GAR denominator exclusions apply — verify against Reg. 2021/2178 Annex V. Omnibus I revisions (28 Jan 2026) may affect reporting thresholds; verify current edition."
  ensures IsAlignedText("ALIGNED") && IsAlignedText("ALIGNED_TRANSITIONAL") && !IsAlignedText("ELIGIBLE") && !IsAlignedText("null")
  ensures IsFinancialEntity(JsStr("credit-institution")) && IsFinancialEntity(JsStr("insurer")) && !IsFinancialEntity(JsStr("non-financial"))
  ensures NullishEmptyStr(JsUndef) == JsStr("") && NullishEmptyStr(JsNull) == JsStr("") && NullishEmptyStr(JsStr("D35")) == JsStr("D35")
  ensures UndefDefaultEntityType(JsUndef) == JsStr("non-financial") && UndefDefaultEntityType(JsNull) == JsNull
  ensures RawNumOrZero(RawUndef) == SomeRat(Rat(0, 1)) && RawNumOrZero(RawNull) == SomeRat(Rat(0, 1))
{
  assert "ALIGNED_TRANSITIONAL"[0..7] == "ALIGNED";
  assert "ELIGIBLE"[0..7][0] == 'E';
}

lemma WitnessRoundingAndPct()
  ensures Round2(Rat(201, 200)) == Rat(101, 100)
  ensures Round2(Rat(-5, 1000)) == Rat(-1, 100)
  ensures Round2(Rat(5, 1000)) == Rat(1, 100)
  ensures SafePct(SomeRat(Rat(201, 1)), SomeRat(Rat(20000, 1))) == SomeRat(Rat(101, 100))
  ensures SafePct(SomeRat(Rat(50, 1)), SomeRat(Rat(0, 1))) == SomeRat(Rat(0, 1))
  ensures SafePct(NoRat, SomeRat(Rat(100, 1))) == NoRat
  ensures OptRound2(NoRat) == NoRat
  ensures OptRatAdd(SomeRat(Rat(1, 2)), SomeRat(Rat(1, 3))) == SomeRat(Rat(5, 6))
  ensures OptRatAdd(NoRat, SomeRat(Rat(1, 1))) == NoRat
{}
