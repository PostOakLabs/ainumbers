// Sales on-target earnings (OTE) and commission analyzer over exact rationals.
// Models gross W-2 compensation (base salary plus variable pay as a function of
// quota attainment, with optional accelerator tier and recoverable draw), input
// validation and refusal semantics, zero-coercion bookkeeping, and fixed
// reference metadata.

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
  | NWrongType(typeName: seq<char>)

datatype BoolInput =
  | BBool(b: bool)
  | BMissing
  | BNull
  | BWrongType

datatype OptReal =
  | NoReal
  | SomeReal(v: real)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype OptBool =
  | NoBool
  | SomeBool(b: bool)

datatype FVal =
  | FNum(v: real)
  | FNonFinite

datatype OptFVal =
  | NoFVal
  | SomeFVal(v: FVal)

datatype Coercion = Coercion(
  field: seq<char>,
  supplied: OptReal,
  substituted: real
)

datatype DomainError = DomainError(
  code: seq<char>,
  text: seq<char>
)

datatype AccelInsight = AccelInsight(
  attainment_pct: real,
  variable: FVal,
  total_w2: FVal,
  threshold_pct: real,
  multiplier: real
)

datatype OptAccelInsight =
  | NoAccelInsight
  | SomeAccelInsight(v: AccelInsight)

datatype Scenario = Scenario(
  attainment_pct: real,
  variable: FVal,
  total_w2: FVal,
  after_tax: FVal,
  vs_ote_pct: FVal,
  meets_or_exceeds_ote: bool,
  highlighted: bool
)

datatype Draw = Draw(
  applies: bool,
  draw_monthly: real,
  annual_draw: FVal,
  monthly_variable_at_target: FVal,
  months_to_payback: OptFVal,
  months_to_payback_rounded_1dp: OptFVal,
  payback_computable: bool,
  clawback_elevated: bool
)

datatype OptDraw =
  | NoDraw
  | SomeDraw(v: Draw)

datatype Out = Out(
  as_of: OptStr,
  base_salary: OptReal,
  ote: OptReal,
  quota: OptReal,
  attainment_pct: OptReal,
  federal_tax_rate_pct: OptReal,
  accelerator_threshold_pct: OptReal,
  accelerator_multiplier: OptReal,
  draw_monthly: OptReal,
  has_accelerator: OptBool,
  has_draw: OptBool,
  base_commission_rate: OptFVal,
  variable_at_target: OptFVal,
  total_w2_at_target: OptFVal,
  after_tax_at_target: OptFVal,
  base_split_pct: OptFVal,
  variable_split_pct: OptFVal,
  risk_label: OptStr,
  risk_rank: OptInt,
  accelerator_insight: OptAccelInsight,
  attainment_scenarios: seq<Scenario>,
  draw: OptDraw,
  apex_zero_coercion_applied: seq<Coercion>,
  refusal_reason: OptStr,
  domain_errors: seq<DomainError>,
  flsa_commission_basis: OptStr,
  scope_note: seq<char>,
  constants_version: seq<char>
)

const CONSTANTS_VERSION: seq<char> := "2026"
const FLSA_COMMISSION_BASIS: seq<char> := "29 CFR 778.117 (commission payments are payments for hours worked and must be included in the regular rate)"
const SCOPE_NOTE: seq<char> := "Models the gross W-2 of an OTE offer only: base salary plus variable pay as a function of quota attainment, with an optional accelerator tier and an optional recoverable draw. It computes NO tax liability: after_tax_at_target is gross W-2 times a single caller-supplied flat federal rate, which ignores the standard deduction and the 2026 marginal bracket schedule in Rev. Proc. 2025-32 sec. 4.01 (recorded above as named literals, not applied). No state tax, no FICA, no pre-tax deductions, no benefits load. It computes NO FLSA regular rate and NO overtime: see FLSA_COMMISSION_BASIS and cross-reference node art-340-compute-flsa-regular-rate, and note the duty test at 29 CFR 541.500. The risk labels (high/moderate/low at 60%/40% of OTE in variable pay), the 6-month clawback threshold and the 25-point highlight bucket are the Apex tool's own editorial constants with no cited source; they are not regulatory. The draw/clawback figures are arithmetic on the caller-supplied draw, not a reading of any offer letter or of wage law. NOT TAX ADVICE, NOT WAGE-HOUR LEGAL ADVICE, NOT COMPENSATION ADVICE."

const MAX_SAFE_INT_REAL: real := 9007199254740991.0

function Pow2(n: nat): int
  decreases n
{
  if n == 0 then 1
  else if n % 2 == 0 then var h := Pow2(n / 2); h * h
  else 2 * Pow2(n - 1)
}

// IEEE-754 binary64 round-to-nearest overflow threshold: 2^1024 - 2^970.
function {:opaque} MaxDoubleThreshold(): real
{
  ((Pow2(54) - 1) * Pow2(970)) as real
}

function AbsReal(v: real): real
{
  if v < 0.0 then -v else v
}

function {:opaque} CheckFinite(v: real): FVal
{
  if AbsReal(v) >= MaxDoubleThreshold() then FNonFinite else FNum(v)
}

function {:opaque} FAdd(a: FVal, b: FVal): FVal
{
  if a.FNum? && b.FNum? then CheckFinite(a.v + b.v) else FNonFinite
}

function {:opaque} FSub(a: FVal, b: FVal): FVal
{
  if a.FNum? && b.FNum? then CheckFinite(a.v - b.v) else FNonFinite
}

function {:opaque} FMul(a: FVal, b: FVal): FVal
{
  if a.FNum? && b.FNum? then CheckFinite(a.v * b.v) else FNonFinite
}

function {:opaque} FDiv(a: FVal, b: FVal): FVal
{
  if a.FNum? && b.FNum? && b.v != 0.0 then CheckFinite(a.v / b.v) else FNonFinite
}

function IsInteger(v: real): bool
{
  (v.Floor as real) == v
}

function IsUnsafeInt(v: real): bool
{
  IsInteger(v) && (v < -MAX_SAFE_INT_REAL || v > MAX_SAFE_INT_REAL)
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function DigitVal(c: char): int
{
  (c as int) - ('0' as int)
}

// Validates YYYY-MM-DD as a real Gregorian calendar date with no trimming.
function {:opaque} IsIsoDateStr(s: seq<char>): bool
{
  if |s| != 10 || s[4] != '-' || s[7] != '-' then false
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
            IsDigit(s[5]) && IsDigit(s[6]) && IsDigit(s[8]) && IsDigit(s[9])) then false
  else
    var y := DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 + DigitVal(s[3]);
    var m := DigitVal(s[5]) * 10 + DigitVal(s[6]);
    var d := DigitVal(s[8]) * 10 + DigitVal(s[9]);
    var leap := (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
    var dim := if m == 2 then (if leap then 29 else 28)
               else if m == 4 || m == 6 || m == 9 || m == 11 then 30
               else 31;
    1 <= m && m <= 12 && 1 <= d && d <= dim
}

function {:opaque} IsIsoDate(x: StrInput): bool
{
  match x {
    case SStr(s) => IsIsoDateStr(s)
    case _ => false
  }
}

function TakeErr(key: seq<char>, x: NumInput): OptStr
{
  match x {
    case NMissing => NoStr
    case NNull => SomeStr(key + " must be a finite number, got null; never coerced")
    case NWrongType(t) => SomeStr(key + " must be a finite number, got " + t + "; never coerced")
    case NPosInf => SomeStr(key + " must be a finite number and a safe integer when integral")
    case NNegInf => SomeStr(key + " must be a finite number and a safe integer when integral")
    case NNaN => SomeStr(key + " must be a finite number and a safe integer when integral")
    case NFinite(v) =>
      if IsUnsafeInt(v) then SomeStr(key + " must be a finite number and a safe integer when integral")
      else NoStr
  }
}

function {:opaque} TakeVal(x: NumInput, fallback: real): real
{
  match x {
    case NFinite(v) =>
      if IsUnsafeInt(v) then fallback
      else if v != 0.0 then v
      else fallback
    case _ => fallback
  }
}

function TakeCoercion(key: seq<char>, x: NumInput, fallback: real): seq<Coercion>
{
  match x {
    case NMissing => [Coercion(key, NoReal, fallback)]
    case NFinite(v) => if v == 0.0 then [Coercion(key, SomeReal(0.0), fallback)] else []
    case _ => []
  }
}

function BoolErr(key: seq<char>, b: BoolInput): OptStr
{
  match b {
    case BMissing => NoStr
    case BBool(_) => NoStr
    case BNull => SomeStr(key + " must be a boolean when present; never coerced")
    case BWrongType => SomeStr(key + " must be a boolean when present; never coerced")
  }
}

function FirstSome(a: OptStr, b: OptStr): OptStr
{
  if a.SomeStr? then a else b
}

function {:opaque} FirstInputErr(
  base_salary_in: NumInput,
  ote_in: NumInput,
  quota_in: NumInput,
  attainment_pct_in: NumInput,
  federal_tax_rate_pct_in: NumInput,
  accelerator_threshold_pct_in: NumInput,
  accelerator_multiplier_in: NumInput,
  draw_monthly_in: NumInput,
  has_accelerator_in: BoolInput,
  has_draw_in: BoolInput
): OptStr
{
  FirstSome(TakeErr("base_salary", base_salary_in),
  FirstSome(TakeErr("ote", ote_in),
  FirstSome(TakeErr("quota", quota_in),
  FirstSome(TakeErr("attainment_pct", attainment_pct_in),
  FirstSome(TakeErr("federal_tax_rate_pct", federal_tax_rate_pct_in),
  FirstSome(TakeErr("accelerator_threshold_pct", accelerator_threshold_pct_in),
  FirstSome(TakeErr("accelerator_multiplier", accelerator_multiplier_in),
  FirstSome(TakeErr("draw_monthly", draw_monthly_in),
  FirstSome(BoolErr("has_accelerator", has_accelerator_in),
            BoolErr("has_draw", has_draw_in))))))))))
}

function {:opaque} AllCoercions(
  base_salary_in: NumInput,
  ote_in: NumInput,
  quota_in: NumInput,
  attainment_pct_in: NumInput,
  federal_tax_rate_pct_in: NumInput,
  accelerator_threshold_pct_in: NumInput,
  accelerator_multiplier_in: NumInput,
  draw_monthly_in: NumInput
): seq<Coercion>
{
  TakeCoercion("base_salary", base_salary_in, 0.0) +
  TakeCoercion("ote", ote_in, 0.0) +
  TakeCoercion("quota", quota_in, 1.0) +
  TakeCoercion("attainment_pct", attainment_pct_in, 100.0) +
  TakeCoercion("federal_tax_rate_pct", federal_tax_rate_pct_in, 32.0) +
  TakeCoercion("accelerator_threshold_pct", accelerator_threshold_pct_in, 100.0) +
  TakeCoercion("accelerator_multiplier", accelerator_multiplier_in, 1.5) +
  TakeCoercion("draw_monthly", draw_monthly_in, 0.0)
}

// JavaScript Math.round: rounds half towards positive infinity.
function JsRound(v: real): real
{
  (v + 0.5).Floor as real
}

// Rounds to 1 decimal place half away from zero, returning 0 when non-finite.
function ApexFixed1(v: real): real
{
  if v >= 0.0 then ((v * 10.0 + 0.5).Floor as real) / 10.0
  else -((((-v) * 10.0 + 0.5).Floor as real) / 10.0)
}

function {:opaque} ApexFixed1F(x: FVal): FVal
{
  match x {
    case FNonFinite => FNum(0.0)
    case FNum(v) => CheckFinite(ApexFixed1(v))
  }
}

function {:opaque} ComputeVarF(
  attPct: real,
  base: real,
  quotaC: real,
  oteC: real,
  hasAccel: bool,
  accelThresh: real,
  accelMult: real
): FVal
{
  var targetVar := FSub(FNum(oteC), FNum(base));
  var baseCommRate := FDiv(targetVar, FNum(quotaC));
  if !hasAccel || attPct <= accelThresh then
    FMul(FDiv(FNum(attPct), FNum(100.0)), targetVar)
  else
    var threshVar := FMul(FDiv(FNum(accelThresh), FNum(100.0)), targetVar);
    var excessRevenue := FMul(FDiv(FSub(FNum(attPct), FNum(accelThresh)), FNum(100.0)), FNum(quotaC));
    var accelVar := FMul(FMul(excessRevenue, baseCommRate), FNum(accelMult));
    FAdd(threshVar, accelVar)
}

function {:opaque} HighlightBucketF(attainment: real): FVal
{
  FMul(CheckFinite(JsRound(attainment / 25.0)), FNum(25.0))
}

function HashErrFVal(path: seq<char>, x: FVal): OptStr
{
  match x {
    case FNonFinite => SomeStr(path + ": non_finite")
    case FNum(v) => if IsUnsafeInt(v) then SomeStr(path + ": unsafe_integer") else NoStr
  }
}

function HashErrOptFVal(path: seq<char>, x: OptFVal): OptStr
{
  match x {
    case NoFVal => NoStr
    case SomeFVal(fv) => HashErrFVal(path, fv)
  }
}

function HashErrScenario(idx: seq<char>, sc: Scenario): OptStr
{
  var p := "output.attainment_scenarios[" + idx + "]";
  FirstSome(HashErrFVal(p + ".after_tax", sc.after_tax),
  FirstSome(HashErrFVal(p + ".total_w2", sc.total_w2),
  FirstSome(HashErrFVal(p + ".variable", sc.variable),
            HashErrFVal(p + ".vs_ote_pct", sc.vs_ote_pct))))
}

// Walks computed output fields in sorted key order to match canonical hash refusal.
function {:opaque} OutputHashErr(
  base: real,
  oteC: real,
  quotaC: real,
  attainment: real,
  fedTax: real,
  accelThresh: real,
  accelMult: real,
  drawMonthly: real,
  hasAccel: bool,
  hasDraw: bool
): OptStr
{
  var baseCommRate := FDiv(FSub(FNum(oteC), FNum(base)), FNum(quotaC));
  var varAtTarget := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var totalAtTarget := FAdd(FNum(base), varAtTarget);
  var taxFactor := FSub(FNum(1.0), FDiv(FNum(fedTax), FNum(100.0)));
  var afterTaxAtTarget := FMul(totalAtTarget, taxFactor);
  var baseSplit := FMul(FDiv(FNum(base), FNum(oteC)), FNum(100.0));
  var varSplit := FSub(FNum(100.0), baseSplit);
  var hb := HighlightBucketF(attainment);

  var accelErr := if hasAccel then
    var var150 := ComputeVarF(150.0, base, quotaC, oteC, true, accelThresh, accelMult);
    FirstSome(HashErrFVal("output.accelerator_insight.total_w2", FAdd(FNum(base), var150)),
              HashErrFVal("output.accelerator_insight.variable", var150))
  else NoStr;

  var v0 := ComputeVarF(50.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t0 := FAdd(FNum(base), v0);
  var r0 := FMul(FDiv(FSub(t0, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var s0 := Scenario(50.0, v0, t0, FMul(t0, taxFactor), r0, r0.FNum? && r0.v >= 0.0, (hb.FNum? && hb.v == 50.0));

  var v1 := ComputeVarF(75.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t1 := FAdd(FNum(base), v1);
  var r1 := FMul(FDiv(FSub(t1, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var s1 := Scenario(75.0, v1, t1, FMul(t1, taxFactor), r1, r1.FNum? && r1.v >= 0.0, (hb.FNum? && hb.v == 75.0));

  var v2 := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t2 := FAdd(FNum(base), v2);
  var r2 := FMul(FDiv(FSub(t2, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var s2 := Scenario(100.0, v2, t2, FMul(t2, taxFactor), r2, r2.FNum? && r2.v >= 0.0, true);

  var v3 := ComputeVarF(125.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t3 := FAdd(FNum(base), v3);
  var r3 := FMul(FDiv(FSub(t3, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var s3 := Scenario(125.0, v3, t3, FMul(t3, taxFactor), r3, r3.FNum? && r3.v >= 0.0, (hb.FNum? && hb.v == 125.0));

  var v4 := ComputeVarF(150.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t4 := FAdd(FNum(base), v4);
  var r4 := FMul(FDiv(FSub(t4, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var s4 := Scenario(150.0, v4, t4, FMul(t4, taxFactor), r4, r4.FNum? && r4.v >= 0.0, (hb.FNum? && hb.v == 150.0));

  var v5 := ComputeVarF(200.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t5 := FAdd(FNum(base), v5);
  var r5 := FMul(FDiv(FSub(t5, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var s5 := Scenario(200.0, v5, t5, FMul(t5, taxFactor), r5, r5.FNum? && r5.v >= 0.0, (hb.FNum? && hb.v == 200.0));

  var drawErr := if hasDraw && drawMonthly > 0.0 then
    var annualDraw := FMul(FNum(drawMonthly), FNum(12.0));
    var monthlyVar := FDiv(varAtTarget, FNum(12.0));
    var paybackExact := if varAtTarget.FNum? && varAtTarget.v > 0.0 then SomeFVal(FDiv(annualDraw, monthlyVar)) else NoFVal;
    var paybackRounded := if paybackExact.SomeFVal? then SomeFVal(ApexFixed1F(paybackExact.v)) else NoFVal;
    FirstSome(HashErrFVal("output.draw.annual_draw", annualDraw),
    FirstSome(HashErrFVal("output.draw.monthly_variable_at_target", monthlyVar),
    FirstSome(HashErrOptFVal("output.draw.months_to_payback", paybackExact),
              HashErrOptFVal("output.draw.months_to_payback_rounded_1dp", paybackRounded))))
  else NoStr;

  FirstSome(accelErr,
  FirstSome(HashErrFVal("output.after_tax_at_target", afterTaxAtTarget),
  FirstSome(HashErrScenario("0", s0),
  FirstSome(HashErrScenario("1", s1),
  FirstSome(HashErrScenario("2", s2),
  FirstSome(HashErrScenario("3", s3),
  FirstSome(HashErrScenario("4", s4),
  FirstSome(HashErrScenario("5", s5),
  FirstSome(HashErrFVal("output.base_commission_rate", baseCommRate),
  FirstSome(HashErrFVal("output.base_split_pct", baseSplit),
  FirstSome(drawErr,
  FirstSome(HashErrFVal("output.total_w2_at_target", totalAtTarget),
  FirstSome(HashErrFVal("output.variable_at_target", varAtTarget),
            HashErrFVal("output.variable_split_pct", varSplit))))))))))))))
}

function RefusedOut(coerced: seq<Coercion>, reason: seq<char>, text: seq<char>): Out
{
  Out(
    NoStr, NoReal, NoReal, NoReal, NoReal, NoReal, NoReal, NoReal, NoReal,
    NoBool, NoBool,
    NoFVal, NoFVal, NoFVal, NoFVal, NoFVal, NoFVal,
    NoStr, NoInt, NoAccelInsight, [], NoDraw,
    coerced,
    SomeStr(reason),
    [DomainError(reason, text)],
    NoStr, SCOPE_NOTE, CONSTANTS_VERSION
  )
}

method ComputeAccepted(
  as_of_in: StrInput,
  base: real,
  oteC: real,
  quotaC: real,
  attainment: real,
  fedTax: real,
  accelThresh: real,
  accelMult: real,
  drawMonthly: real,
  hasAccel: bool,
  hasDraw: bool,
  coerced: seq<Coercion>
) returns (o: Out)
  ensures o.refusal_reason == NoStr
  ensures o.domain_errors == []
  ensures o.apex_zero_coercion_applied == coerced
  ensures o.as_of == (match as_of_in { case SStr(s) => SomeStr(s) case _ => NoStr })
  ensures o.base_salary == SomeReal(base)
  ensures o.ote == SomeReal(oteC)
  ensures o.quota == SomeReal(quotaC)
  ensures o.attainment_pct == SomeReal(attainment)
  ensures o.federal_tax_rate_pct == SomeReal(fedTax)
  ensures o.accelerator_threshold_pct == SomeReal(accelThresh)
  ensures o.accelerator_multiplier == SomeReal(accelMult)
  ensures o.draw_monthly == SomeReal(drawMonthly)
  ensures o.has_accelerator == SomeBool(hasAccel)
  ensures o.has_draw == SomeBool(hasDraw)
  ensures o.base_commission_rate == SomeFVal(FDiv(FSub(FNum(oteC), FNum(base)), FNum(quotaC)))
  ensures o.variable_at_target == SomeFVal(ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult))
  ensures o.total_w2_at_target == SomeFVal(FAdd(FNum(base), ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult)))
  ensures o.after_tax_at_target == SomeFVal(FMul(FAdd(FNum(base), ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult)), FSub(FNum(1.0), FDiv(FNum(fedTax), FNum(100.0)))))
  ensures o.base_split_pct == SomeFVal(FMul(FDiv(FNum(base), FNum(oteC)), FNum(100.0)))
  ensures o.variable_split_pct == SomeFVal(FSub(FNum(100.0), FMul(FDiv(FNum(base), FNum(oteC)), FNum(100.0))))
  ensures o.risk_label == (var varSplit := FSub(FNum(100.0), FMul(FDiv(FNum(base), FNum(oteC)), FNum(100.0))); if varSplit.FNum? && varSplit.v >= 60.0 then SomeStr("high") else if varSplit.FNum? && varSplit.v >= 40.0 then SomeStr("moderate") else SomeStr("low"))
  ensures o.risk_rank == (if o.risk_label == SomeStr("high") then SomeInt(3) else if o.risk_label == SomeStr("moderate") then SomeInt(2) else SomeInt(1))
  ensures o.accelerator_insight == (if !hasAccel then NoAccelInsight else var var150 := ComputeVarF(150.0, base, quotaC, oteC, true, accelThresh, accelMult); SomeAccelInsight(AccelInsight(150.0, var150, FAdd(FNum(base), var150), accelThresh, accelMult)))
  ensures o.attainment_scenarios == (var taxFactor := FSub(FNum(1.0), FDiv(FNum(fedTax), FNum(100.0))); var hb := HighlightBucketF(attainment); var v0 := ComputeVarF(50.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t0 := FAdd(FNum(base), v0); var r0 := FMul(FDiv(FSub(t0, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v1 := ComputeVarF(75.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t1 := FAdd(FNum(base), v1); var r1 := FMul(FDiv(FSub(t1, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v2 := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t2 := FAdd(FNum(base), v2); var r2 := FMul(FDiv(FSub(t2, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v3 := ComputeVarF(125.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t3 := FAdd(FNum(base), v3); var r3 := FMul(FDiv(FSub(t3, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v4 := ComputeVarF(150.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t4 := FAdd(FNum(base), v4); var r4 := FMul(FDiv(FSub(t4, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v5 := ComputeVarF(200.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t5 := FAdd(FNum(base), v5); var r5 := FMul(FDiv(FSub(t5, FNum(oteC)), FNum(oteC)), FNum(100.0)); [Scenario(50.0, v0, t0, FMul(t0, taxFactor), r0, r0.FNum? && r0.v >= 0.0, hb.FNum? && hb.v == 50.0), Scenario(75.0, v1, t1, FMul(t1, taxFactor), r1, r1.FNum? && r1.v >= 0.0, hb.FNum? && hb.v == 75.0), Scenario(100.0, v2, t2, FMul(t2, taxFactor), r2, r2.FNum? && r2.v >= 0.0, true), Scenario(125.0, v3, t3, FMul(t3, taxFactor), r3, r3.FNum? && r3.v >= 0.0, hb.FNum? && hb.v == 125.0), Scenario(150.0, v4, t4, FMul(t4, taxFactor), r4, r4.FNum? && r4.v >= 0.0, hb.FNum? && hb.v == 150.0), Scenario(200.0, v5, t5, FMul(t5, taxFactor), r5, r5.FNum? && r5.v >= 0.0, hb.FNum? && hb.v == 200.0)])
  ensures o.draw == (if !(hasDraw && drawMonthly > 0.0) then NoDraw else var varAtTarget := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var annualDraw := FMul(FNum(drawMonthly), FNum(12.0)); var monthlyVar := FDiv(varAtTarget, FNum(12.0)); var paybackComputable := varAtTarget.FNum? && varAtTarget.v > 0.0; var paybackExact := if paybackComputable then SomeFVal(FDiv(annualDraw, monthlyVar)) else NoFVal; var paybackRounded := if paybackExact.SomeFVal? then SomeFVal(ApexFixed1F(paybackExact.v)) else NoFVal; SomeDraw(Draw(true, drawMonthly, annualDraw, monthlyVar, paybackExact, paybackRounded, paybackComputable, paybackRounded.SomeFVal? && paybackRounded.v.FNum? && paybackRounded.v.v > 6.0)))
  ensures o.flsa_commission_basis == SomeStr(FLSA_COMMISSION_BASIS)
  ensures o.scope_note == SCOPE_NOTE
  ensures o.constants_version == CONSTANTS_VERSION
{
  var asOf := match as_of_in { case SStr(s) => SomeStr(s) case _ => NoStr };
  var baseCommRate := FDiv(FSub(FNum(oteC), FNum(base)), FNum(quotaC));
  var varAtTarget := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var totalAtTarget := FAdd(FNum(base), varAtTarget);
  var taxFactor := FSub(FNum(1.0), FDiv(FNum(fedTax), FNum(100.0)));
  var afterTaxAtTarget := FMul(totalAtTarget, taxFactor);
  var baseSplit := FMul(FDiv(FNum(base), FNum(oteC)), FNum(100.0));
  var varSplit := FSub(FNum(100.0), baseSplit);
  var riskLabel := if varSplit.FNum? && varSplit.v >= 60.0 then "high"
                   else if varSplit.FNum? && varSplit.v >= 40.0 then "moderate"
                   else "low";
  var riskRank := if riskLabel == "high" then 3 else if riskLabel == "moderate" then 2 else 1;

  var accelInsight := if hasAccel then
    var var150 := ComputeVarF(150.0, base, quotaC, oteC, true, accelThresh, accelMult);
    SomeAccelInsight(AccelInsight(150.0, var150, FAdd(FNum(base), var150), accelThresh, accelMult))
  else NoAccelInsight;

  var hb := HighlightBucketF(attainment);
  var v0 := ComputeVarF(50.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t0 := FAdd(FNum(base), v0);
  var r0 := FMul(FDiv(FSub(t0, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v1 := ComputeVarF(75.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t1 := FAdd(FNum(base), v1);
  var r1 := FMul(FDiv(FSub(t1, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v2 := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t2 := FAdd(FNum(base), v2);
  var r2 := FMul(FDiv(FSub(t2, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v3 := ComputeVarF(125.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t3 := FAdd(FNum(base), v3);
  var r3 := FMul(FDiv(FSub(t3, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v4 := ComputeVarF(150.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t4 := FAdd(FNum(base), v4);
  var r4 := FMul(FDiv(FSub(t4, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v5 := ComputeVarF(200.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t5 := FAdd(FNum(base), v5);
  var r5 := FMul(FDiv(FSub(t5, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var scenarios := [
    Scenario(50.0, v0, t0, FMul(t0, taxFactor), r0, r0.FNum? && r0.v >= 0.0, hb.FNum? && hb.v == 50.0),
    Scenario(75.0, v1, t1, FMul(t1, taxFactor), r1, r1.FNum? && r1.v >= 0.0, hb.FNum? && hb.v == 75.0),
    Scenario(100.0, v2, t2, FMul(t2, taxFactor), r2, r2.FNum? && r2.v >= 0.0, true),
    Scenario(125.0, v3, t3, FMul(t3, taxFactor), r3, r3.FNum? && r3.v >= 0.0, hb.FNum? && hb.v == 125.0),
    Scenario(150.0, v4, t4, FMul(t4, taxFactor), r4, r4.FNum? && r4.v >= 0.0, hb.FNum? && hb.v == 150.0),
    Scenario(200.0, v5, t5, FMul(t5, taxFactor), r5, r5.FNum? && r5.v >= 0.0, hb.FNum? && hb.v == 200.0)
  ];

  var draw := if hasDraw && drawMonthly > 0.0 then
    var annualDraw := FMul(FNum(drawMonthly), FNum(12.0));
    var monthlyVar := FDiv(varAtTarget, FNum(12.0));
    var paybackComputable := varAtTarget.FNum? && varAtTarget.v > 0.0;
    var paybackExact := if paybackComputable then SomeFVal(FDiv(annualDraw, monthlyVar)) else NoFVal;
    var paybackRounded := if paybackExact.SomeFVal? then SomeFVal(ApexFixed1F(paybackExact.v)) else NoFVal;
    SomeDraw(Draw(true, drawMonthly, annualDraw, monthlyVar, paybackExact, paybackRounded, paybackComputable, paybackRounded.SomeFVal? && paybackRounded.v.FNum? && paybackRounded.v.v > 6.0))
  else NoDraw;

  o := Out(
    asOf,
    SomeReal(base),
    SomeReal(oteC),
    SomeReal(quotaC),
    SomeReal(attainment),
    SomeReal(fedTax),
    SomeReal(accelThresh),
    SomeReal(accelMult),
    SomeReal(drawMonthly),
    SomeBool(hasAccel),
    SomeBool(hasDraw),
    SomeFVal(baseCommRate),
    SomeFVal(varAtTarget),
    SomeFVal(totalAtTarget),
    SomeFVal(afterTaxAtTarget),
    SomeFVal(baseSplit),
    SomeFVal(varSplit),
    SomeStr(riskLabel),
    SomeInt(riskRank),
    accelInsight,
    scenarios,
    draw,
    coerced,
    NoStr,
    [],
    SomeStr(FLSA_COMMISSION_BASIS),
    SCOPE_NOTE,
    CONSTANTS_VERSION
  );
}

method TwinCompute(
  is_plain_object: bool,
  as_of_in: StrInput,
  base_salary_in: NumInput,
  ote_in: NumInput,
  quota_in: NumInput,
  attainment_pct_in: NumInput,
  federal_tax_rate_pct_in: NumInput,
  accelerator_threshold_pct_in: NumInput,
  accelerator_multiplier_in: NumInput,
  draw_monthly_in: NumInput,
  has_accelerator_in: BoolInput,
  has_draw_in: BoolInput
) returns (o: Out)
  ensures o.refusal_reason == (var badInput := FirstInputErr(base_salary_in, ote_in, quota_in, attainment_pct_in, federal_tax_rate_pct_in, accelerator_threshold_pct_in, accelerator_multiplier_in, draw_monthly_in, has_accelerator_in, has_draw_in); var base := TakeVal(base_salary_in, 0.0); var oteC := TakeVal(ote_in, 0.0); var quotaC := TakeVal(quota_in, 1.0); var attainment := TakeVal(attainment_pct_in, 100.0); var fedTax := TakeVal(federal_tax_rate_pct_in, 32.0); var accelThresh := TakeVal(accelerator_threshold_pct_in, 100.0); var accelMult := TakeVal(accelerator_multiplier_in, 1.5); var drawMonthly := TakeVal(draw_monthly_in, 0.0); var hasAccel := has_accelerator_in == BBool(true); var hasDraw := has_draw_in == BBool(true); if !is_plain_object then SomeStr("REFUSED_BAD_INPUT") else if !IsIsoDate(as_of_in) then SomeStr("REFUSED_BAD_AS_OF") else if badInput.SomeStr? then SomeStr("REFUSED_BAD_INPUT") else if oteC <= base then SomeStr("OTE_NOT_ABOVE_BASE") else if base <= 0.0 then SomeStr("BASE_NOT_POSITIVE") else if OutputHashErr(base, oteC, quotaC, attainment, fedTax, accelThresh, accelMult, drawMonthly, hasAccel, hasDraw).SomeStr? then SomeStr("REFUSED_RESULT_NOT_HASHABLE") else NoStr)
  ensures o.domain_errors == (var badInput := FirstInputErr(base_salary_in, ote_in, quota_in, attainment_pct_in, federal_tax_rate_pct_in, accelerator_threshold_pct_in, accelerator_multiplier_in, draw_monthly_in, has_accelerator_in, has_draw_in); var base := TakeVal(base_salary_in, 0.0); var oteC := TakeVal(ote_in, 0.0); var quotaC := TakeVal(quota_in, 1.0); var attainment := TakeVal(attainment_pct_in, 100.0); var fedTax := TakeVal(federal_tax_rate_pct_in, 32.0); var accelThresh := TakeVal(accelerator_threshold_pct_in, 100.0); var accelMult := TakeVal(accelerator_multiplier_in, 1.5); var drawMonthly := TakeVal(draw_monthly_in, 0.0); var hasAccel := has_accelerator_in == BBool(true); var hasDraw := has_draw_in == BBool(true); if !is_plain_object then [DomainError("REFUSED_BAD_INPUT", "policy_parameters must be a plain object")] else if !IsIsoDate(as_of_in) then [DomainError("REFUSED_BAD_AS_OF", "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock")] else if badInput.SomeStr? then [DomainError("REFUSED_BAD_INPUT", badInput.s)] else if oteC <= base then [DomainError("OTE_NOT_ABOVE_BASE", "OTE must be greater than base salary.")] else if base <= 0.0 then [DomainError("BASE_NOT_POSITIVE", "Base salary must be positive.")] else var hashErr := OutputHashErr(base, oteC, quotaC, attainment, fedTax, accelThresh, accelMult, drawMonthly, hasAccel, hasDraw); if hashErr.SomeStr? then [DomainError("REFUSED_RESULT_NOT_HASHABLE", "the computed result is not a finite safe number (" + hashErr.s + "); reduce the input magnitudes")] else [])
  ensures o.apex_zero_coercion_applied == (var badInput := FirstInputErr(base_salary_in, ote_in, quota_in, attainment_pct_in, federal_tax_rate_pct_in, accelerator_threshold_pct_in, accelerator_multiplier_in, draw_monthly_in, has_accelerator_in, has_draw_in); if !is_plain_object || !IsIsoDate(as_of_in) || badInput.SomeStr? then [] else AllCoercions(base_salary_in, ote_in, quota_in, attainment_pct_in, federal_tax_rate_pct_in, accelerator_threshold_pct_in, accelerator_multiplier_in, draw_monthly_in))
  ensures o.as_of == (if o.refusal_reason.SomeStr? then NoStr else match as_of_in { case SStr(s) => SomeStr(s) case _ => NoStr })
  ensures o.base_salary == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(base_salary_in, 0.0)))
  ensures o.ote == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(ote_in, 0.0)))
  ensures o.quota == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(quota_in, 1.0)))
  ensures o.attainment_pct == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(attainment_pct_in, 100.0)))
  ensures o.federal_tax_rate_pct == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(federal_tax_rate_pct_in, 32.0)))
  ensures o.accelerator_threshold_pct == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(accelerator_threshold_pct_in, 100.0)))
  ensures o.accelerator_multiplier == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(accelerator_multiplier_in, 1.5)))
  ensures o.draw_monthly == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(TakeVal(draw_monthly_in, 0.0)))
  ensures o.has_accelerator == (if o.refusal_reason.SomeStr? then NoBool else SomeBool(has_accelerator_in == BBool(true)))
  ensures o.has_draw == (if o.refusal_reason.SomeStr? then NoBool else SomeBool(has_draw_in == BBool(true)))
  ensures o.base_commission_rate == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(FDiv(FSub(FNum(TakeVal(ote_in, 0.0)), FNum(TakeVal(base_salary_in, 0.0))), FNum(TakeVal(quota_in, 1.0)))))
  ensures o.variable_at_target == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(ComputeVarF(100.0, TakeVal(base_salary_in, 0.0), TakeVal(quota_in, 1.0), TakeVal(ote_in, 0.0), has_accelerator_in == BBool(true), TakeVal(accelerator_threshold_pct_in, 100.0), TakeVal(accelerator_multiplier_in, 1.5))))
  ensures o.total_w2_at_target == (if o.refusal_reason.SomeStr? then NoFVal else var base := TakeVal(base_salary_in, 0.0); SomeFVal(FAdd(FNum(base), ComputeVarF(100.0, base, TakeVal(quota_in, 1.0), TakeVal(ote_in, 0.0), has_accelerator_in == BBool(true), TakeVal(accelerator_threshold_pct_in, 100.0), TakeVal(accelerator_multiplier_in, 1.5)))))
  ensures o.after_tax_at_target == (if o.refusal_reason.SomeStr? then NoFVal else var base := TakeVal(base_salary_in, 0.0); var total := FAdd(FNum(base), ComputeVarF(100.0, base, TakeVal(quota_in, 1.0), TakeVal(ote_in, 0.0), has_accelerator_in == BBool(true), TakeVal(accelerator_threshold_pct_in, 100.0), TakeVal(accelerator_multiplier_in, 1.5))); SomeFVal(FMul(total, FSub(FNum(1.0), FDiv(FNum(TakeVal(federal_tax_rate_pct_in, 32.0)), FNum(100.0))))))
  ensures o.base_split_pct == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(FMul(FDiv(FNum(TakeVal(base_salary_in, 0.0)), FNum(TakeVal(ote_in, 0.0))), FNum(100.0))))
  ensures o.variable_split_pct == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(FSub(FNum(100.0), FMul(FDiv(FNum(TakeVal(base_salary_in, 0.0)), FNum(TakeVal(ote_in, 0.0))), FNum(100.0)))))
  ensures o.risk_label == (if o.refusal_reason.SomeStr? then NoStr else var varSplit := FSub(FNum(100.0), FMul(FDiv(FNum(TakeVal(base_salary_in, 0.0)), FNum(TakeVal(ote_in, 0.0))), FNum(100.0))); if varSplit.FNum? && varSplit.v >= 60.0 then SomeStr("high") else if varSplit.FNum? && varSplit.v >= 40.0 then SomeStr("moderate") else SomeStr("low"))
  ensures o.risk_rank == (if o.refusal_reason.SomeStr? then NoInt else if o.risk_label == SomeStr("high") then SomeInt(3) else if o.risk_label == SomeStr("moderate") then SomeInt(2) else SomeInt(1))
  ensures o.accelerator_insight == (if o.refusal_reason.SomeStr? || has_accelerator_in != BBool(true) then NoAccelInsight else var base := TakeVal(base_salary_in, 0.0); var accelThresh := TakeVal(accelerator_threshold_pct_in, 100.0); var accelMult := TakeVal(accelerator_multiplier_in, 1.5); var var150 := ComputeVarF(150.0, base, TakeVal(quota_in, 1.0), TakeVal(ote_in, 0.0), true, accelThresh, accelMult); SomeAccelInsight(AccelInsight(150.0, var150, FAdd(FNum(base), var150), accelThresh, accelMult)))
  ensures o.attainment_scenarios == (if o.refusal_reason.SomeStr? then [] else var base := TakeVal(base_salary_in, 0.0); var oteC := TakeVal(ote_in, 0.0); var quotaC := TakeVal(quota_in, 1.0); var attainment := TakeVal(attainment_pct_in, 100.0); var fedTax := TakeVal(federal_tax_rate_pct_in, 32.0); var hasAccel := has_accelerator_in == BBool(true); var accelThresh := TakeVal(accelerator_threshold_pct_in, 100.0); var accelMult := TakeVal(accelerator_multiplier_in, 1.5); var taxFactor := FSub(FNum(1.0), FDiv(FNum(fedTax), FNum(100.0))); var hb := HighlightBucketF(attainment); var v0 := ComputeVarF(50.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t0 := FAdd(FNum(base), v0); var r0 := FMul(FDiv(FSub(t0, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v1 := ComputeVarF(75.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t1 := FAdd(FNum(base), v1); var r1 := FMul(FDiv(FSub(t1, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v2 := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t2 := FAdd(FNum(base), v2); var r2 := FMul(FDiv(FSub(t2, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v3 := ComputeVarF(125.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t3 := FAdd(FNum(base), v3); var r3 := FMul(FDiv(FSub(t3, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v4 := ComputeVarF(150.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t4 := FAdd(FNum(base), v4); var r4 := FMul(FDiv(FSub(t4, FNum(oteC)), FNum(oteC)), FNum(100.0)); var v5 := ComputeVarF(200.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult); var t5 := FAdd(FNum(base), v5); var r5 := FMul(FDiv(FSub(t5, FNum(oteC)), FNum(oteC)), FNum(100.0)); [Scenario(50.0, v0, t0, FMul(t0, taxFactor), r0, r0.FNum? && r0.v >= 0.0, hb.FNum? && hb.v == 50.0), Scenario(75.0, v1, t1, FMul(t1, taxFactor), r1, r1.FNum? && r1.v >= 0.0, hb.FNum? && hb.v == 75.0), Scenario(100.0, v2, t2, FMul(t2, taxFactor), r2, r2.FNum? && r2.v >= 0.0, true), Scenario(125.0, v3, t3, FMul(t3, taxFactor), r3, r3.FNum? && r3.v >= 0.0, hb.FNum? && hb.v == 125.0), Scenario(150.0, v4, t4, FMul(t4, taxFactor), r4, r4.FNum? && r4.v >= 0.0, hb.FNum? && hb.v == 150.0), Scenario(200.0, v5, t5, FMul(t5, taxFactor), r5, r5.FNum? && r5.v >= 0.0, hb.FNum? && hb.v == 200.0)])
  ensures o.draw == (var drawMonthly := TakeVal(draw_monthly_in, 0.0); if o.refusal_reason.SomeStr? || !(has_draw_in == BBool(true) && drawMonthly > 0.0) then NoDraw else var varAtTarget := ComputeVarF(100.0, TakeVal(base_salary_in, 0.0), TakeVal(quota_in, 1.0), TakeVal(ote_in, 0.0), has_accelerator_in == BBool(true), TakeVal(accelerator_threshold_pct_in, 100.0), TakeVal(accelerator_multiplier_in, 1.5)); var annualDraw := FMul(FNum(drawMonthly), FNum(12.0)); var monthlyVar := FDiv(varAtTarget, FNum(12.0)); var paybackComputable := varAtTarget.FNum? && varAtTarget.v > 0.0; var paybackExact := if paybackComputable then SomeFVal(FDiv(annualDraw, monthlyVar)) else NoFVal; var paybackRounded := if paybackExact.SomeFVal? then SomeFVal(ApexFixed1F(paybackExact.v)) else NoFVal; SomeDraw(Draw(true, drawMonthly, annualDraw, monthlyVar, paybackExact, paybackRounded, paybackComputable, paybackRounded.SomeFVal? && paybackRounded.v.FNum? && paybackRounded.v.v > 6.0)))
  ensures o.flsa_commission_basis == (if o.refusal_reason.SomeStr? then NoStr else SomeStr(FLSA_COMMISSION_BASIS))
  ensures o.scope_note == SCOPE_NOTE
  ensures o.constants_version == CONSTANTS_VERSION
{
  if !is_plain_object {
    o := RefusedOut([], "REFUSED_BAD_INPUT", "policy_parameters must be a plain object");
    return;
  }

  if !IsIsoDate(as_of_in) {
    o := RefusedOut([], "REFUSED_BAD_AS_OF", "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock");
    return;
  }

  var badInput := FirstInputErr(
    base_salary_in, ote_in, quota_in, attainment_pct_in,
    federal_tax_rate_pct_in, accelerator_threshold_pct_in, accelerator_multiplier_in,
    draw_monthly_in, has_accelerator_in, has_draw_in
  );

  if badInput.SomeStr? {
    o := RefusedOut([], "REFUSED_BAD_INPUT", badInput.s);
    return;
  }

  var base := TakeVal(base_salary_in, 0.0);
  var oteC := TakeVal(ote_in, 0.0);
  var quotaC := TakeVal(quota_in, 1.0);
  var attainment := TakeVal(attainment_pct_in, 100.0);
  var fedTax := TakeVal(federal_tax_rate_pct_in, 32.0);
  var accelThresh := TakeVal(accelerator_threshold_pct_in, 100.0);
  var accelMult := TakeVal(accelerator_multiplier_in, 1.5);
  var drawMonthly := TakeVal(draw_monthly_in, 0.0);
  var hasAccel := has_accelerator_in == BBool(true);
  var hasDraw := has_draw_in == BBool(true);
  var coerced := AllCoercions(
    base_salary_in, ote_in, quota_in, attainment_pct_in,
    federal_tax_rate_pct_in, accelerator_threshold_pct_in,
    accelerator_multiplier_in, draw_monthly_in
  );

  if oteC <= base {
    o := RefusedOut(coerced, "OTE_NOT_ABOVE_BASE", "OTE must be greater than base salary.");
    return;
  }

  if base <= 0.0 {
    o := RefusedOut(coerced, "BASE_NOT_POSITIVE", "Base salary must be positive.");
    return;
  }

  var hashErr := OutputHashErr(base, oteC, quotaC, attainment, fedTax, accelThresh, accelMult, drawMonthly, hasAccel, hasDraw);
  if hashErr.SomeStr? {
    o := RefusedOut(coerced, "REFUSED_RESULT_NOT_HASHABLE", "the computed result is not a finite safe number (" + hashErr.s + "); reduce the input magnitudes");
    return;
  }

  o := ComputeAccepted(as_of_in, base, oteC, quotaC, attainment, fedTax, accelThresh, accelMult, drawMonthly, hasAccel, hasDraw, coerced);
}

method TwinComputeFull(
  is_plain_object: bool,
  as_of_in: StrInput,
  base_salary_in: NumInput,
  ote_in: NumInput,
  quota_in: NumInput,
  attainment_pct_in: NumInput,
  federal_tax_rate_pct_in: NumInput,
  accelerator_threshold_pct_in: NumInput,
  accelerator_multiplier_in: NumInput,
  draw_monthly_in: NumInput,
  has_accelerator_in: BoolInput,
  has_draw_in: BoolInput
) returns (o: Out)
{
  o := TwinCompute(
    is_plain_object,
    as_of_in,
    base_salary_in,
    ote_in,
    quota_in,
    attainment_pct_in,
    federal_tax_rate_pct_in,
    accelerator_threshold_pct_in,
    accelerator_multiplier_in,
    draw_monthly_in,
    has_accelerator_in,
    has_draw_in
  );
}

method AssertSpec(
  is_plain_object: bool,
  as_of_in: StrInput,
  base_salary_in: NumInput,
  ote_in: NumInput,
  quota_in: NumInput,
  attainment_pct_in: NumInput,
  federal_tax_rate_pct_in: NumInput,
  accelerator_threshold_pct_in: NumInput,
  accelerator_multiplier_in: NumInput,
  draw_monthly_in: NumInput,
  has_accelerator_in: BoolInput,
  has_draw_in: BoolInput
)
{
  hide *;
  var o := TwinCompute(
    is_plain_object,
    as_of_in,
    base_salary_in,
    ote_in,
    quota_in,
    attainment_pct_in,
    federal_tax_rate_pct_in,
    accelerator_threshold_pct_in,
    accelerator_multiplier_in,
    draw_monthly_in,
    has_accelerator_in,
    has_draw_in
  );
  var badInput := FirstInputErr(
    base_salary_in, ote_in, quota_in, attainment_pct_in,
    federal_tax_rate_pct_in, accelerator_threshold_pct_in,
    accelerator_multiplier_in, draw_monthly_in,
    has_accelerator_in, has_draw_in
  );
  var base := TakeVal(base_salary_in, 0.0);
  var oteC := TakeVal(ote_in, 0.0);
  var quotaC := TakeVal(quota_in, 1.0);
  var attainment := TakeVal(attainment_pct_in, 100.0);
  var fedTax := TakeVal(federal_tax_rate_pct_in, 32.0);
  var accelThresh := TakeVal(accelerator_threshold_pct_in, 100.0);
  var accelMult := TakeVal(accelerator_multiplier_in, 1.5);
  var drawMonthly := TakeVal(draw_monthly_in, 0.0);
  var hasAccel := has_accelerator_in == BBool(true);
  var hasDraw := has_draw_in == BBool(true);
  var hashErr := OutputHashErr(base, oteC, quotaC, attainment, fedTax, accelThresh, accelMult, drawMonthly, hasAccel, hasDraw);

  assert o.refusal_reason == (
    if !is_plain_object then SomeStr("REFUSED_BAD_INPUT")
    else if !IsIsoDate(as_of_in) then SomeStr("REFUSED_BAD_AS_OF")
    else if badInput.SomeStr? then SomeStr("REFUSED_BAD_INPUT")
    else if oteC <= base then SomeStr("OTE_NOT_ABOVE_BASE")
    else if base <= 0.0 then SomeStr("BASE_NOT_POSITIVE")
    else if hashErr.SomeStr? then SomeStr("REFUSED_RESULT_NOT_HASHABLE")
    else NoStr
  );
  assert o.domain_errors == (
    if !is_plain_object then [DomainError("REFUSED_BAD_INPUT", "policy_parameters must be a plain object")]
    else if !IsIsoDate(as_of_in) then [DomainError("REFUSED_BAD_AS_OF", "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock")]
    else if badInput.SomeStr? then [DomainError("REFUSED_BAD_INPUT", badInput.s)]
    else if oteC <= base then [DomainError("OTE_NOT_ABOVE_BASE", "OTE must be greater than base salary.")]
    else if base <= 0.0 then [DomainError("BASE_NOT_POSITIVE", "Base salary must be positive.")]
    else if hashErr.SomeStr? then [DomainError("REFUSED_RESULT_NOT_HASHABLE", "the computed result is not a finite safe number (" + hashErr.s + "); reduce the input magnitudes")]
    else []
  );
  assert o.apex_zero_coercion_applied == (
    if !is_plain_object || !IsIsoDate(as_of_in) || badInput.SomeStr? then []
    else AllCoercions(base_salary_in, ote_in, quota_in, attainment_pct_in, federal_tax_rate_pct_in, accelerator_threshold_pct_in, accelerator_multiplier_in, draw_monthly_in)
  );
  assert o.as_of == (if o.refusal_reason.SomeStr? then NoStr else match as_of_in { case SStr(s) => SomeStr(s) case _ => NoStr });
  assert o.base_salary == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(base));
  assert o.ote == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(oteC));
  assert o.quota == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(quotaC));
  assert o.attainment_pct == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(attainment));
  assert o.federal_tax_rate_pct == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(fedTax));
  assert o.accelerator_threshold_pct == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(accelThresh));
  assert o.accelerator_multiplier == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(accelMult));
  assert o.draw_monthly == (if o.refusal_reason.SomeStr? then NoReal else SomeReal(drawMonthly));
  assert o.has_accelerator == (if o.refusal_reason.SomeStr? then NoBool else SomeBool(hasAccel));
  assert o.has_draw == (if o.refusal_reason.SomeStr? then NoBool else SomeBool(hasDraw));

  var varAtTarget := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var totalAtTarget := FAdd(FNum(base), varAtTarget);
  var taxFactor := FSub(FNum(1.0), FDiv(FNum(fedTax), FNum(100.0)));
  var baseSplit := FMul(FDiv(FNum(base), FNum(oteC)), FNum(100.0));
  var varSplit := FSub(FNum(100.0), baseSplit);
  assert o.base_commission_rate == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(FDiv(FSub(FNum(oteC), FNum(base)), FNum(quotaC))));
  assert o.variable_at_target == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(varAtTarget));
  assert o.total_w2_at_target == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(totalAtTarget));
  assert o.after_tax_at_target == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(FMul(totalAtTarget, taxFactor)));
  assert o.base_split_pct == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(baseSplit));
  assert o.variable_split_pct == (if o.refusal_reason.SomeStr? then NoFVal else SomeFVal(varSplit));
  assert o.risk_label == (
    if o.refusal_reason.SomeStr? then NoStr
    else if varSplit.FNum? && varSplit.v >= 60.0 then SomeStr("high")
    else if varSplit.FNum? && varSplit.v >= 40.0 then SomeStr("moderate")
    else SomeStr("low")
  );
  assert o.risk_rank == (
    if o.refusal_reason.SomeStr? then NoInt
    else if o.risk_label == SomeStr("high") then SomeInt(3)
    else if o.risk_label == SomeStr("moderate") then SomeInt(2)
    else SomeInt(1)
  );
  assert o.accelerator_insight == (
    if o.refusal_reason.SomeStr? || !hasAccel then NoAccelInsight
    else
      var var150 := ComputeVarF(150.0, base, quotaC, oteC, true, accelThresh, accelMult);
      SomeAccelInsight(AccelInsight(150.0, var150, FAdd(FNum(base), var150), accelThresh, accelMult))
  );
  var hb := HighlightBucketF(attainment);
  var v0 := ComputeVarF(50.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t0 := FAdd(FNum(base), v0);
  var r0 := FMul(FDiv(FSub(t0, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v1 := ComputeVarF(75.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t1 := FAdd(FNum(base), v1);
  var r1 := FMul(FDiv(FSub(t1, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v2 := ComputeVarF(100.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t2 := FAdd(FNum(base), v2);
  var r2 := FMul(FDiv(FSub(t2, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v3 := ComputeVarF(125.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t3 := FAdd(FNum(base), v3);
  var r3 := FMul(FDiv(FSub(t3, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v4 := ComputeVarF(150.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t4 := FAdd(FNum(base), v4);
  var r4 := FMul(FDiv(FSub(t4, FNum(oteC)), FNum(oteC)), FNum(100.0));
  var v5 := ComputeVarF(200.0, base, quotaC, oteC, hasAccel, accelThresh, accelMult);
  var t5 := FAdd(FNum(base), v5);
  var r5 := FMul(FDiv(FSub(t5, FNum(oteC)), FNum(oteC)), FNum(100.0));
  assert o.attainment_scenarios == (
    if o.refusal_reason.SomeStr? then []
    else [
      Scenario(50.0, v0, t0, FMul(t0, taxFactor), r0, r0.FNum? && r0.v >= 0.0, hb.FNum? && hb.v == 50.0),
      Scenario(75.0, v1, t1, FMul(t1, taxFactor), r1, r1.FNum? && r1.v >= 0.0, hb.FNum? && hb.v == 75.0),
      Scenario(100.0, v2, t2, FMul(t2, taxFactor), r2, r2.FNum? && r2.v >= 0.0, true),
      Scenario(125.0, v3, t3, FMul(t3, taxFactor), r3, r3.FNum? && r3.v >= 0.0, hb.FNum? && hb.v == 125.0),
      Scenario(150.0, v4, t4, FMul(t4, taxFactor), r4, r4.FNum? && r4.v >= 0.0, hb.FNum? && hb.v == 150.0),
      Scenario(200.0, v5, t5, FMul(t5, taxFactor), r5, r5.FNum? && r5.v >= 0.0, hb.FNum? && hb.v == 200.0)
    ]
  );
  var annualDraw := FMul(FNum(drawMonthly), FNum(12.0));
  var monthlyVar := FDiv(varAtTarget, FNum(12.0));
  var paybackComputable := varAtTarget.FNum? && varAtTarget.v > 0.0;
  var paybackExact := if paybackComputable then SomeFVal(FDiv(annualDraw, monthlyVar)) else NoFVal;
  var paybackRounded := if paybackExact.SomeFVal? then SomeFVal(ApexFixed1F(paybackExact.v)) else NoFVal;
  assert o.draw == (
    if o.refusal_reason.SomeStr? || !(hasDraw && drawMonthly > 0.0) then NoDraw
    else SomeDraw(Draw(true, drawMonthly, annualDraw, monthlyVar, paybackExact, paybackRounded, paybackComputable, paybackRounded.SomeFVal? && paybackRounded.v.FNum? && paybackRounded.v.v > 6.0))
  );
  assert o.flsa_commission_basis == (if o.refusal_reason.SomeStr? then NoStr else SomeStr(FLSA_COMMISSION_BASIS));
  assert o.scope_note == SCOPE_NOTE;
  assert o.constants_version == CONSTANTS_VERSION;
}

lemma Pow2Pos(n: nat)
  ensures Pow2(n) >= 1
  decreases n
{
  if n == 0 {
  } else if n % 2 == 0 {
    Pow2Pos(n / 2);
  } else {
    Pow2Pos(n - 1);
  }
}

lemma MaxDoubleThresholdGe()
  ensures MaxDoubleThreshold() >= 10000000000000000.0
{
  reveal MaxDoubleThreshold;
  Pow2Pos(970);
  assert Pow2(1) == 2;
  assert Pow2(2) == 4;
  assert Pow2(3) == 8;
  assert Pow2(6) == 64;
  assert Pow2(12) == 4096;
  assert Pow2(13) == 8192;
  assert Pow2(26) == 67108864;
  assert Pow2(27) == 134217728;
  assert Pow2(54) == 18014398509481984;
  assert (Pow2(54) - 1) * Pow2(970) >= (Pow2(54) - 1) * 1;
}

lemma WitnessDefaultOffer()
  ensures IsIsoDate(SStr("2026-10-13"))
  ensures ComputeVarF(100.0, 75000.0, 1000000.0, 150000.0, true, 100.0, 1.5) == FNum(75000.0)
  ensures ComputeVarF(150.0, 75000.0, 1000000.0, 150000.0, true, 100.0, 1.5) == FNum(131250.0)
  ensures 150000.0 * (1.0 - 32.0 / 100.0) == 102000.0
  ensures 75000.0 / 1000000.0 == 0.075
  ensures 100.0 - (75000.0 / 150000.0) * 100.0 == 50.0
  ensures JsRound(100.0 / 25.0) * 25.0 == 100.0
{
  reveal IsIsoDate, IsIsoDateStr, ComputeVarF, FAdd, FSub, FMul, FDiv, CheckFinite;
  MaxDoubleThresholdGe();
  var s := "2026-10-13";
  assert |s| == 10 && s[4] == '-' && s[7] == '-';
  assert DigitVal(s[0]) == 2 && DigitVal(s[1]) == 0 && DigitVal(s[2]) == 2 && DigitVal(s[3]) == 6;
  assert DigitVal(s[5]) == 1 && DigitVal(s[6]) == 0 && DigitVal(s[8]) == 1 && DigitVal(s[9]) == 3;
  assert 75000.0 / 1000000.0 == 0.075;
  assert ((150.0 - 100.0) / 100.0) * 1000000.0 == 500000.0;
  assert 500000.0 * 0.075 == 37500.0;
  assert 37500.0 * 1.5 == 56250.0;
  assert 75000.0 + 56250.0 == 131250.0;
  assert 4.0 <= 100.0 / 25.0 + 0.5 < 5.0;
}

lemma WitnessDrawPaybackBoundary()
  ensures 3152.0 * 12.0 / (75000.0 / 12.0) == 6.05184
  ensures ApexFixed1(6.05184) == 6.1
  ensures ApexFixed1(6.05184) > 6.0
  ensures 3126.0 * 12.0 / (75000.0 / 12.0) == 6.00192
  ensures ApexFixed1(6.00192) == 6.0
  ensures !(ApexFixed1(6.00192) > 6.0)
{
  assert 3152.0 * 12.0 == 37824.0;
  assert 75000.0 / 12.0 == 6250.0;
  assert 37824.0 / 6250.0 == 6.05184;
  assert 61.0 <= 6.05184 * 10.0 + 0.5 < 62.0;
  assert (6.05184 * 10.0 + 0.5).Floor == 61;
  assert 3126.0 * 12.0 == 37512.0;
  assert 37512.0 / 6250.0 == 6.00192;
  assert 60.0 <= 6.00192 * 10.0 + 0.5 < 61.0;
  assert (6.00192 * 10.0 + 0.5).Floor == 60;
}

lemma WitnessZeroCoercionAndRefusal()
  ensures TakeVal(NFinite(0.0), 100.0) == 100.0
  ensures TakeCoercion("attainment_pct", NFinite(0.0), 100.0) == [Coercion("attainment_pct", SomeReal(0.0), 100.0)]
  ensures TakeErr("ote", NWrongType("string")) == SomeStr("ote" + " must be a finite number, got " + "string" + "; never coerced")
  ensures TakeErr("attainment_pct", NNull) == SomeStr("attainment_pct" + " must be a finite number, got null; never coerced")
  ensures !IsIsoDate(SStr([0x00A0 as char]))
{
  reveal IsIsoDate, IsIsoDateStr, TakeVal;
  assert !IsUnsafeInt(0.0);
  var nbsp := [0x00A0 as char];
  assert |nbsp| == 1;
}

lemma WitnessHighlightAndHalfwayPayback()
  ensures JsRound(112.0 / 25.0) * 25.0 == 100.0
  ensures JsRound(113.0 / 25.0) * 25.0 == 125.0
  ensures 50820.0 / 8400.0 == 6.05
  ensures ApexFixed1(6.05) == 6.1
{
  assert 4.0 <= 112.0 / 25.0 + 0.5 < 5.0;
  assert (112.0 / 25.0 + 0.5).Floor == 4;
  assert 5.0 <= 113.0 / 25.0 + 0.5 < 6.0;
  assert (113.0 / 25.0 + 0.5).Floor == 5;
  assert 50820.0 / 8400.0 == 6.05;
  assert 6.05 * 10.0 + 0.5 == 61.0;
  assert (6.05 * 10.0 + 0.5).Floor == 61;
}
