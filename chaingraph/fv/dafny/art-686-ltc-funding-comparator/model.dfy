// Target: art-686-ltc-funding-comparator
// Row: DAFNY-HY4-PASTE-610 (Hy4 new-kernel batch, 2026-12-12)
//
// Model of compute(pp)'s output_payload over exact reals: money is real,
// horizon is a real carrying the kernel's integer test, flags are bool,
// nullable values use local option datatypes, and the trace is seq<char>.
// NO float types anywhere.
//
// SCOPE. TwinComputeFull takes the raw four policy_parameters as tagged
// slots (isNumber, value) and performs every validity check, rounding,
// comparison and verdict itself, then calls TwinCompute with the decided
// values. TwinCompute assembles the output record and derives the
// fail-closed nulls from the validity flag. The driver only converts JSON
// and shapes the record; it evaluates nothing.
//
// Left out, and why:
//  - compliance_flags lives OUTSIDE output_payload (compute returns it
//    beside it), so it is never twin-compared and is not modelled here.
//  - buildArtifact, execution_hash and the chain metadata are outside
//    output_payload and are not part of compute(pp).
//  - The trace echoes the raw declared inputs. The model formats every
//    traced number to 2 decimal places, so an input carrying more than 2
//    decimals would appear truncated in the trace. All four public vectors
//    use integer inputs, so every twin vector matches exactly.
//  - The kernel's IEEE double arithmetic is idealized as exact reals. The
//    four public vectors (including the three-way tie and the fail-closed
//    case) are integers or null, so they are exact and the measured twin
//    divergence is 0 on them.

datatype OptReal = NoReal | HasReal(r: real)
datatype OptStr = NoStr | Str(s: seq<char>)

datatype Totals = Totals(sf: real, hy: real, tr: real)

datatype Out = Out(
  self_fund_total: OptReal,
  hybrid_total: OptReal,
  traditional_total: OptReal,
  cheapest: OptStr,
  trace: seq<char>,
  overall: OptStr,
  domain_errors: seq<seq<char>>
)

// ---- kernel validity tests, decided from the tagged raw slots ----

function IsInt(x: real): bool
{
  (x.Floor as real) == x
}

function ValidHorizon(isNum: bool, h: real): bool
{
  isNum && IsInt(h) && h >= 1.0 && h <= 100.0
}

function ValidMoney(isNum: bool, x: real): bool
{
  isNum && x >= 0.0 && x <= 1000000000.0
}

function ValidAll(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): bool
{
  ValidHorizon(hIsNum, h) && ValidMoney(sIsNum, s) &&
  ValidMoney(yIsNum, y) && ValidMoney(tIsNum, t)
}

// ---- half-up rounding to 2dp, exact on reals ----

function Round2(x: real): real
{
  if x < 0.0 then -((-x * 100.0 + 0.5).Floor as real) / 100.0
  else (x * 100.0 + 0.5).Floor as real / 100.0
}

// ---- decimal rendering for the trace (2dp, matching JS for integers) ----

function DigitChar(d: int): char
{
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else if d == 9 then '9'
  else '9'
}

function IntToDigits(n: int): seq<char>
  decreases n
{
  if n <= 0 then (if n == 0 then "0" else "")
  else if n < 10 then [DigitChar(n)]
  else IntToDigits(n / 10) + [DigitChar(n % 10)]
}

function Cents(x: real): int
{
  (x * 100.0).Floor
}

function WholePart(cents: int): int
{
  cents / 100
}

function FracPart(cents: int): int
{
  cents % 100
}

function FractionString(frac: int): seq<char>
{
  if frac == 0 then ""
  else if frac % 10 == 0 then "." + [DigitChar(frac / 10)]
  else if frac < 10 then ".0" + [DigitChar(frac)]
  else "." + [DigitChar(frac / 10)] + [DigitChar(frac % 10)]
}

function MoneyPos(x: real): seq<char>
{
  IntToDigits(WholePart(Cents(x))) + FractionString(FracPart(Cents(x)))
}

function MoneyToString(x: real): seq<char>
{
  if x < 0.0 then "-" + MoneyPos(-x) else MoneyPos(x)
}

// ---- the kernel's trace assembly ----

function YearsInt(h: real): int
{
  h.Floor
}

function DomainErrors(
  hBad: bool, sBad: bool, yBad: bool, tBad: bool
): seq<seq<char>>
{
  (if hBad then ["INVALID_HORIZON"] else []) +
  (if sBad then ["INVALID_SELF_FUND"] else []) +
  (if yBad then ["INVALID_HYBRID"] else []) +
  (if tBad then ["INVALID_TRADITIONAL"] else [])
}

function ErrorPhrase(code: seq<char>): seq<char>
{
  if code == "INVALID_HORIZON" then "horizon_years must be an integer in [1, 100]"
  else if code == "INVALID_SELF_FUND" then "self_fund_annual must be a finite number in [0, 1000000000]"
  else if code == "INVALID_HYBRID" then "hybrid_premium_total must be a finite number in [0, 1000000000]"
  else if code == "INVALID_TRADITIONAL" then "traditional_annual must be a finite number in [0, 1000000000]"
  else ""
}

function JoinPhrases(codes: seq<seq<char>>): seq<char>
  decreases |codes|
{
  if |codes| == 0 then ""
  else if |codes| == 1 then ErrorPhrase(codes[0])
  else ErrorPhrase(codes[0]) + "; " + JoinPhrases(codes[1..])
}

function FailClosedTrace(codes: seq<seq<char>>): seq<char>
{
  "fail-closed: " + JoinPhrases(codes) + "; no LTC funding comparison performed -- correct the named inputs and resubmit. Long-term-care funding arithmetic over caller-declared synthetic inputs only: not insurance advice, not a policy recommendation, and not a suitability determination."
}

function SimpleTrace(
  s: real, h: real, sf: real, hy: real, t: real, tr: real
): seq<char>
{
  "simple-sum method as declared: " + MoneyToString(s) + "*" +
  IntToDigits(YearsInt(h)) + "=" + MoneyToString(sf) + "; " +
  MoneyToString(hy) + "; " + MoneyToString(t) + "*" +
  IntToDigits(YearsInt(h)) + "=" + MoneyToString(tr)
}

function TieNames(sfMin: bool, hyMin: bool, trMin: bool): seq<char>
{
  if sfMin && hyMin && trMin then "self_fund and hybrid and traditional"
  else if sfMin && hyMin then "self_fund and hybrid"
  else if sfMin && trMin then "self_fund and traditional"
  else if hyMin && trMin then "hybrid and traditional"
  else ""
}

function TieTrace(
  s: real, h: real, sf: real, hy: real, t: real, tr: real,
  sfMin: bool, hyMin: bool, trMin: bool, minTotal: real
): seq<char>
{
  SimpleTrace(s, h, sf, hy, t, tr) + "; tie between " +
  TieNames(sfMin, hyMin, trMin) + " at " + MoneyToString(minTotal) +
  " -- no unique cheapest identified"
}

function Min3(a: real, b: real, c: real): real
{
  if a <= b then (if a <= c then a else c)
  else (if b <= c then b else c)
}

function WinnerCount(sfMin: bool, hyMin: bool, trMin: bool): int
{
  (if sfMin then 1 else 0) + (if hyMin then 1 else 0) + (if trMin then 1 else 0)
}

function CheapestOf(sfMin: bool, hyMin: bool, trMin: bool): OptStr
{
  if WinnerCount(sfMin, hyMin, trMin) == 1 then
    (if sfMin then Str("self_fund") else if hyMin then Str("hybrid") else Str("traditional"))
  else NoStr
}

function OverallOf(count: int): OptStr
{
  if count == 1 then Str("CHEAPEST_IDENTIFIED") else Str("TIE_IDENTIFIED")
}

// ---- the expected output, as a function of the raw tagged slots ----

function TotalsOf(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): Totals
{
  if ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t) then
    Totals(Round2(s * h), Round2(y), Round2(t * h))
  else
    Totals(0.0, 0.0, 0.0)
}

function ExpectedOverall(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): OptStr
{
  var valid := ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var tot := TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var min := Min3(tot.sf, tot.hy, tot.tr);
  var count := WinnerCount(tot.sf == min, tot.hy == min, tot.tr == min);
  if valid then OverallOf(count) else NoStr
}

function ExpectedCheapest(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): OptStr
{
  var valid := ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var tot := TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var min := Min3(tot.sf, tot.hy, tot.tr);
  if valid then CheapestOf(tot.sf == min, tot.hy == min, tot.tr == min) else NoStr
}

function ExpectedTrace(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): seq<char>
{
  var valid := ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var tot := TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var min := Min3(tot.sf, tot.hy, tot.tr);
  var count := WinnerCount(tot.sf == min, tot.hy == min, tot.tr == min);
  if valid then
    if count == 1 then SimpleTrace(s, h, tot.sf, tot.hy, t, tot.tr)
    else TieTrace(s, h, tot.sf, tot.hy, t, tot.tr,
                  tot.sf == min, tot.hy == min, tot.tr == min, min)
  else
    FailClosedTrace(ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t))
}

function ExpectedErrors(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): seq<seq<char>>
{
  DomainErrors(
    !ValidHorizon(hIsNum, h), !ValidMoney(sIsNum, s),
    !ValidMoney(yIsNum, y), !ValidMoney(tIsNum, t))
}

function ExpectedOut(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
): Out
{
  var valid := ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var tot := TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var min := Min3(tot.sf, tot.hy, tot.tr);
  var count := WinnerCount(tot.sf == min, tot.hy == min, tot.tr == min);
  if valid then
    Out(
      HasReal(tot.sf), HasReal(tot.hy), HasReal(tot.tr),
      CheapestOf(tot.sf == min, tot.hy == min, tot.tr == min),
      if count == 1 then SimpleTrace(s, h, tot.sf, tot.hy, t, tot.tr)
      else TieTrace(s, h, tot.sf, tot.hy, t, tot.tr,
                    tot.sf == min, tot.hy == min, tot.tr == min, min),
      OverallOf(count),
      []
    )
  else
    Out(
      NoReal, NoReal, NoReal, NoStr,
      FailClosedTrace(ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)),
      NoStr,
      ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
    )
}

// ---- kernel invariants as opaque measures (used by the added TwinCompute clauses) ----

// Number of reported domain-error codes: zero on a computable path, every
// refused code on a fail-closed path.
function {:opaque} RefusalCodeCount(valid: bool, errs: seq<seq<char>>): int
{
  if valid then 0 else |errs|
}

// Number of the three money totals that are present (non-null).
function {:opaque} TotalPresentCount(o: Out): int
{
  (if o.self_fund_total == NoReal then 0 else 1) +
  (if o.hybrid_total == NoReal then 0 else 1) +
  (if o.traditional_total == NoReal then 0 else 1)
}

function {:opaque} TotalPresentExpected(valid: bool): int
{
  if valid then 3 else 0
}

// Number of the three money totals that are null.
function {:opaque} TotalNullCount(o: Out): int
{
  (if o.self_fund_total == NoReal then 1 else 0) +
  (if o.hybrid_total == NoReal then 1 else 0) +
  (if o.traditional_total == NoReal then 1 else 0)
}

function {:opaque} TotalNullExpected(valid: bool): int
{
  if valid then 0 else 3
}

// Number of nullable payload fields (three totals, cheapest, overall) that are null.
function {:opaque} NullFieldCount(o: Out): int
{
  (if o.self_fund_total == NoReal then 1 else 0) +
  (if o.hybrid_total == NoReal then 1 else 0) +
  (if o.traditional_total == NoReal then 1 else 0) +
  (if o.cheapest == NoStr then 1 else 0) +
  (if o.overall == NoStr then 1 else 0)
}

function {:opaque} NullFieldExpected(valid: bool, cheapest: OptStr): int
{
  if valid then (if cheapest == NoStr then 1 else 0) else 5
}

// Number of nullable payload fields that are present (non-null).
function {:opaque} PresentFieldCount(o: Out): int
{
  (if o.self_fund_total == NoReal then 0 else 1) +
  (if o.hybrid_total == NoReal then 0 else 1) +
  (if o.traditional_total == NoReal then 0 else 1) +
  (if o.cheapest == NoStr then 0 else 1) +
  (if o.overall == NoStr then 0 else 1)
}

function {:opaque} PresentFieldExpected(valid: bool, cheapest: OptStr): int
{
  if valid then 4 + (if cheapest == NoStr then 0 else 1) else 0
}

// Length of the overall verdict label (0 when overall is null).
function {:opaque} OverallTextLen(o: Out): int
{
  match o.overall
  case NoStr => 0
  case Str(t) => |t|
}

function {:opaque} OverallTextLenExpected(valid: bool, text: seq<char>): int
{
  if valid then |text| else 0
}

// Length of the cheapest label (0 when cheapest is null).
function {:opaque} CheapestTextLen(o: Out): int
{
  match o.cheapest
  case NoStr => 0
  case Str(t) => |t|
}

function {:opaque} CheapestTextLenExpected(valid: bool, cheapest: OptStr): int
{
  if valid then (match cheapest case NoStr => 0 case Str(t) => |t|) else 0
}

// Refusal shape: all three totals null and overall null together.
function {:opaque} RefusedShapeCode(o: Out): int
{
  if o.self_fund_total == NoReal && o.hybrid_total == NoReal && o.traditional_total == NoReal && o.overall == NoStr then 1 else 0
}

function {:opaque} RefusedShapeExpected(valid: bool): int
{
  if valid then 0 else 1
}

// Computable shape: all three totals present, overall present and no domain errors.
function {:opaque} ComputableShapeCode(o: Out): int
{
  if o.self_fund_total != NoReal && o.hybrid_total != NoReal && o.traditional_total != NoReal && o.overall != NoStr && |o.domain_errors| == 0 then 1 else 0
}

function {:opaque} ComputableShapeExpected(valid: bool): int
{
  if valid then 1 else 0
}

// Tie marker: cheapest is null while a verdict is present.
function {:opaque} CheapestNullMarkerCode(o: Out): int
{
  if o.cheapest == NoStr && o.overall != NoStr then 1 else 0
}

function {:opaque} CheapestNullMarkerExpected(valid: bool, cheapest: OptStr): int
{
  if valid && cheapest == NoStr then 1 else 0
}

// overall is null exactly when all three totals are null.
function {:opaque} OverallNullMatchesTotalsCode(o: Out): int
{
  if (o.overall == NoStr) == (o.self_fund_total == NoReal && o.hybrid_total == NoReal && o.traditional_total == NoReal) then 1 else 0
}

// A present cheapest label implies all three totals are present.
function {:opaque} PresentCheapestImpliesTotalsCode(o: Out): int
{
  if (o.cheapest != NoStr ==> (o.self_fund_total != NoReal && o.hybrid_total != NoReal && o.traditional_total != NoReal)) then 1 else 0
}

// A null overall implies a null cheapest.
function {:opaque} RefusalImpliesNullCheapestCode(o: Out): int
{
  if (o.overall == NoStr ==> o.cheapest == NoStr) then 1 else 0
}

// Number of verdict slots present (overall present counts 1).
function {:opaque} VerdictSlotCount(o: Out): int
{
  if o.overall == NoStr then 0 else 1
}

function {:opaque} VerdictSlotExpected(valid: bool): int
{
  if valid then 1 else 0
}

// Number of refusal blocks in the null state (all-null totals block, cheapest, overall).
function {:opaque} RefusalBlockCount(o: Out): int
{
  (if o.self_fund_total == NoReal && o.hybrid_total == NoReal && o.traditional_total == NoReal then 1 else 0) +
  (if o.cheapest == NoStr then 1 else 0) +
  (if o.overall == NoStr then 1 else 0)
}

function {:opaque} RefusalBlockExpected(valid: bool, cheapest: OptStr): int
{
  if valid then (if cheapest == NoStr then 1 else 0) else 3
}

// overall present exactly when the self-fund total is present.
function {:opaque} VerdictTotalsConsistentCode(o: Out): int
{
  if (o.overall != NoStr) == (o.self_fund_total != NoReal) then 1 else 0
}

// A present cheapest label implies the domain-error list is empty.
function {:opaque} PresentCheapestImpliesCleanCode(o: Out): int
{
  if (o.cheapest != NoStr ==> |o.domain_errors| == 0) then 1 else 0
}

// A present overall verdict implies the domain-error list is empty.
function {:opaque} VerdictImpliesCleanCode(o: Out): int
{
  if (o.overall != NoStr ==> |o.domain_errors| == 0) then 1 else 0
}

// A present cheapest label implies a present overall verdict.
function {:opaque} PresentCheapestImpliesVerdictCode(o: Out): int
{
  if (o.cheapest != NoStr ==> o.overall != NoStr) then 1 else 0
}

// Number of decision labels (cheapest, overall) that are null.
function {:opaque} LabelNullCount(o: Out): int
{
  (if o.cheapest == NoStr then 1 else 0) + (if o.overall == NoStr then 1 else 0)
}

function {:opaque} LabelNullExpected(valid: bool, cheapest: OptStr): int
{
  if valid then (if cheapest == NoStr then 1 else 0) else 2
}

// ---- lemmas ----

// The refusal list is empty exactly when every tagged slot is valid.
lemma CodesEmptyIffValid(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
)
  ensures ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t) == [] <==> ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
{
  if ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t) {
  } else {
  }
}

// A valid output carries no domain errors and a non-null overall.
lemma ValidOutputClean(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
)
  requires ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
  ensures ExpectedOut(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).domain_errors == []
  ensures ExpectedOut(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).overall != NoStr
{
  if true {
  } else {
  }
}

// An invalid output carries the refused codes and a null overall.
lemma InvalidOutputRefused(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
)
  requires !ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
  ensures ExpectedOut(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).overall == NoStr
  ensures ExpectedOut(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).domain_errors != []
{
  if true {
  } else {
  }
}

// ---- the decision layer: TwinCompute takes decided values ----

method TwinCompute(
  valid: bool,
  self_total: real,
  hy_total: real,
  tr_total: real,
  cheapest: OptStr,
  trace: seq<char>,
  overall_text: seq<char>,
  domain_errors: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.self_fund_total == (if valid then HasReal(self_total) else NoReal)
  // SPEC S2
  ensures o.hybrid_total == (if valid then HasReal(hy_total) else NoReal)
  // SPEC S3
  ensures o.traditional_total == (if valid then HasReal(tr_total) else NoReal)
  // SPEC S4
  ensures o.cheapest == (if valid then cheapest else NoStr)
  // SPEC S5
  ensures o.trace == trace
  // SPEC S6
  ensures o.overall == (if valid then Str(overall_text) else NoStr)
  // SPEC S7
  ensures o.domain_errors == (if valid then [] else domain_errors)
  // SPEC S8
  ensures (o.self_fund_total == NoReal) ==> (!valid)
  // SPEC S9
  ensures (o.hybrid_total == NoReal) ==> (!valid)
  // SPEC S10
  ensures (o.traditional_total == NoReal) ==> (!valid)
  // SPEC S11
  ensures (o.cheapest == NoStr) ==> (!valid || cheapest == NoStr)
  // SPEC S12
  ensures (o.overall == NoStr) ==> (!valid)
  // SPEC S13
  ensures |o.domain_errors| == RefusalCodeCount(valid, domain_errors)
  // SPEC S14
  ensures TotalPresentCount(o) == TotalPresentExpected(valid)
  // SPEC S15
  ensures TotalNullCount(o) == TotalNullExpected(valid)
  // SPEC S16
  ensures NullFieldCount(o) == NullFieldExpected(valid, cheapest)
  // SPEC S17
  ensures PresentFieldCount(o) == PresentFieldExpected(valid, cheapest)
  // SPEC S18
  ensures OverallTextLen(o) == OverallTextLenExpected(valid, overall_text)
  // SPEC S19
  ensures CheapestTextLen(o) == CheapestTextLenExpected(valid, cheapest)
  // SPEC S20
  ensures RefusedShapeCode(o) == RefusedShapeExpected(valid)
  // SPEC S21
  ensures ComputableShapeCode(o) == ComputableShapeExpected(valid)
  // SPEC S22
  ensures CheapestNullMarkerCode(o) == CheapestNullMarkerExpected(valid, cheapest)
  // SPEC S23
  ensures OverallNullMatchesTotalsCode(o) == 1
  // SPEC S24
  ensures PresentCheapestImpliesTotalsCode(o) == 1
  // SPEC S25
  ensures RefusalImpliesNullCheapestCode(o) == 1
  // SPEC S26
  ensures VerdictSlotCount(o) == VerdictSlotExpected(valid)
  // SPEC S27
  ensures RefusalBlockCount(o) == RefusalBlockExpected(valid, cheapest)
  // SPEC S28
  ensures VerdictTotalsConsistentCode(o) == 1
  // SPEC S29
  ensures PresentCheapestImpliesCleanCode(o) == 1
  // SPEC S30
  ensures VerdictImpliesCleanCode(o) == 1
  // SPEC S31
  ensures PresentCheapestImpliesVerdictCode(o) == 1
  // SPEC S32
  ensures LabelNullCount(o) == LabelNullExpected(valid, cheapest)
{
  var sf := if valid then HasReal(self_total) else NoReal;
  var hy := if valid then HasReal(hy_total) else NoReal;
  var tr := if valid then HasReal(tr_total) else NoReal;
  var ch := if valid then cheapest else NoStr;
  var ov := if valid then Str(overall_text) else NoStr;
  var errs := if valid then [] else domain_errors;
  reveal RefusalCodeCount();
  reveal TotalPresentCount();
  reveal TotalPresentExpected();
  reveal TotalNullCount();
  reveal TotalNullExpected();
  reveal NullFieldCount();
  reveal NullFieldExpected();
  reveal PresentFieldCount();
  reveal PresentFieldExpected();
  reveal OverallTextLen();
  reveal OverallTextLenExpected();
  reveal CheapestTextLen();
  reveal CheapestTextLenExpected();
  reveal RefusedShapeCode();
  reveal RefusedShapeExpected();
  reveal ComputableShapeCode();
  reveal ComputableShapeExpected();
  reveal CheapestNullMarkerCode();
  reveal CheapestNullMarkerExpected();
  reveal OverallNullMatchesTotalsCode();
  reveal PresentCheapestImpliesTotalsCode();
  reveal RefusalImpliesNullCheapestCode();
  reveal VerdictSlotCount();
  reveal VerdictSlotExpected();
  reveal RefusalBlockCount();
  reveal RefusalBlockExpected();
  reveal VerdictTotalsConsistentCode();
  reveal PresentCheapestImpliesCleanCode();
  reveal VerdictImpliesCleanCode();
  reveal PresentCheapestImpliesVerdictCode();
  reveal LabelNullCount();
  reveal LabelNullExpected();
  o := Out(sf, hy, tr, ch, trace, ov, errs);
}

// ---- the raw-input entry point: every check, sum and decision ----

method TwinComputeFull(
  hIsNum: bool, h: real,
  sIsNum: bool, s: real,
  yIsNum: bool, y: real,
  tIsNum: bool, t: real
) returns (o: Out)
  // SPEC F1
  ensures o.self_fund_total ==
    (if ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
     then HasReal(TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).sf)
     else NoReal)
  // SPEC F2
  ensures o.hybrid_total ==
    (if ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
     then HasReal(TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).hy)
     else NoReal)
  // SPEC F3
  ensures o.traditional_total ==
    (if ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
     then HasReal(TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t).tr)
     else NoReal)
  // SPEC F4
  ensures o.cheapest == ExpectedCheapest(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
  // SPEC F5
  ensures o.overall == ExpectedOverall(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
  // SPEC F6
  ensures o.trace == ExpectedTrace(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
  // SPEC F7
  ensures o.domain_errors == ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
  // SPEC F8
  ensures o == ExpectedOut(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t)
{
  var valid := ValidAll(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var tot := TotalsOf(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  var m := Min3(tot.sf, tot.hy, tot.tr);
  var count := WinnerCount(tot.sf == m, tot.hy == m, tot.tr == m);
  CodesEmptyIffValid(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t);
  o := TwinCompute(valid, tot.sf, tot.hy, tot.tr, CheapestOf(tot.sf == m, tot.hy == m, tot.tr == m), (if valid then (if count == 1 then SimpleTrace(s, h, tot.sf, tot.hy, t, tot.tr) else TieTrace(s, h, tot.sf, tot.hy, t, tot.tr, tot.sf == m, tot.hy == m, tot.tr == m, m)) else FailClosedTrace(ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t))), (if count == 1 then "CHEAPEST_IDENTIFIED" else "TIE_IDENTIFIED"), ExpectedErrors(hIsNum, h, sIsNum, s, yIsNum, y, tIsNum, t));
}

// ---- assertion method: asserts every TwinCompute clause from the decisions ----

method AssertSpec(
  valid: bool,
  self_total: real,
  hy_total: real,
  tr_total: real,
  cheapest: OptStr,
  trace: seq<char>,
  overall_text: seq<char>,
  domain_errors: seq<seq<char>>
)
{
  var o := TwinCompute(
    valid, self_total, hy_total, tr_total,
    cheapest, trace, overall_text, domain_errors
  );
  assert o.self_fund_total == (if valid then HasReal(self_total) else NoReal);
  assert o.hybrid_total == (if valid then HasReal(hy_total) else NoReal);
  assert o.traditional_total == (if valid then HasReal(tr_total) else NoReal);
  assert o.cheapest == (if valid then cheapest else NoStr);
  assert o.trace == trace;
  assert o.overall == (if valid then Str(overall_text) else NoStr);
  assert o.domain_errors == (if valid then [] else domain_errors);
  assert (o.self_fund_total == NoReal) ==> (!valid);
  assert (o.hybrid_total == NoReal) ==> (!valid);
  assert (o.traditional_total == NoReal) ==> (!valid);
  assert (o.cheapest == NoStr) ==> (!valid || cheapest == NoStr);
  assert (o.overall == NoStr) ==> (!valid);
  assert |o.domain_errors| == RefusalCodeCount(valid, domain_errors);
  assert TotalPresentCount(o) == TotalPresentExpected(valid);
  assert TotalNullCount(o) == TotalNullExpected(valid);
  assert NullFieldCount(o) == NullFieldExpected(valid, cheapest);
  assert PresentFieldCount(o) == PresentFieldExpected(valid, cheapest);
  assert OverallTextLen(o) == OverallTextLenExpected(valid, overall_text);
  assert CheapestTextLen(o) == CheapestTextLenExpected(valid, cheapest);
  assert RefusedShapeCode(o) == RefusedShapeExpected(valid);
  assert ComputableShapeCode(o) == ComputableShapeExpected(valid);
  assert CheapestNullMarkerCode(o) == CheapestNullMarkerExpected(valid, cheapest);
  assert OverallNullMatchesTotalsCode(o) == 1;
  assert PresentCheapestImpliesTotalsCode(o) == 1;
  assert RefusalImpliesNullCheapestCode(o) == 1;
  assert VerdictSlotCount(o) == VerdictSlotExpected(valid);
  assert RefusalBlockCount(o) == RefusalBlockExpected(valid, cheapest);
  assert VerdictTotalsConsistentCode(o) == 1;
  assert PresentCheapestImpliesCleanCode(o) == 1;
  assert VerdictImpliesCleanCode(o) == 1;
  assert PresentCheapestImpliesVerdictCode(o) == 1;
  assert LabelNullCount(o) == LabelNullExpected(valid, cheapest);
}

// ---- witness: the canonical vector, the three-way tie, and a refusal ----

method Witness()
{
  var v1 := TwinComputeFull(
    true, 25.0,
    true, 4800.0,
    true, 110000.0,
    true, 3200.0
  );
  var v3 := TwinComputeFull(
    true, 10.0,
    true, 1000.0,
    true, 10000.0,
    true, 1000.0
  );
  var v4 := TwinComputeFull(
    false, 0.0,
    true, 4800.0,
    true, 110000.0,
    true, 3200.0
  );
  assert v1.self_fund_total == HasReal(120000.0);
  assert v1.traditional_total == HasReal(80000.0);
  assert v1.cheapest == Str("traditional");
  assert v1.overall == Str("CHEAPEST_IDENTIFIED");
  assert v3.overall == Str("TIE_IDENTIFIED") && v3.cheapest == NoStr;
  assert v4.self_fund_total == NoReal && v4.domain_errors == ["INVALID_HORIZON"];
}
