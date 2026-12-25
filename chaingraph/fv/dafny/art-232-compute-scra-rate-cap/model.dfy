// art-232-compute-scra-rate-cap: exact-rational Dafny twin of compute().
// SCRA interest-rate cap: caps a pre-service obligation at 6% per year.
// Excess interest above 6% is forgiven, not deferred.
// Each numeric input is a tag: a finite exact rational, NaN, +Infinity or -Infinity.
// A non-finite value takes the default 0. A negative value is clamped to 0.
// covered_months is rounded to the nearest integer (half up) and clamped to 0.
// Interest is simple interest rounded to cents; excess rate is rounded to 4 decimals.

const SCRA_NOTE: seq<char> := "Per 50 USC §3937(a)(2), excess interest above 6% must be forgiven -- creditor may not collect deferred excess after active duty ends. This is not a deferral."
const REG_BASIS: seq<char> := "50 USC §3937 (SCRA); formerly Soldiers and Sailors Civil Relief Act 50 USC §527; DoD Financial Management Regulation 7000.14-R Vol 7A Chapter 40"
const TABLE_VERSION: seq<char> := "SCRA-50USC3937-2024"
const TABLE_SOURCE_ZERO: seq<char> := "50 USC §3937 (SCRA, codified 2003); 50 USC §3937(a)(1) 6% rate cap; 50 USC §3937(a)(2) excess forgiven not deferred; Pub. L. 108-189 §108-189 (Dec 19, 2003)"
const TABLE_SOURCE_MAIN: seq<char> := "50 USC §3937 (SCRA codified 2003, Pub. L. 108-189 Dec 19 2003); 50 USC §3937(a)(1) 6% annual rate cap; 50 USC §3937(a)(2) excess forgiven not deferred; 50 USC §3937(d) 180-day notice requirement"
const PII_NOTE: seq<char> := "All inputs are processed locally in your browser. No data is transmitted."

datatype Num = Fin(r: real) | NNan | NInf | NNegInf
datatype MaybeReal = NoReal | SomeReal(value: real)
datatype MaybeText = NoText | SomeText(t: seq<char>)

datatype Out = Out(
  original_rate_pct: real,
  capped_rate_pct: real,
  effective_rate_pct: MaybeReal,
  excess_rate_pct: real,
  exceeds_cap: bool,
  excess_forgiven: bool,
  total_interest_at_original_rate: real,
  total_interest_at_cap: real,
  interest_delta_forgiven: real,
  retroactive_credit: real,
  covered_months: int,
  loan_balance: real,
  is_pre_service_obligation: bool,
  servicemember_notified: bool,
  scra_note: MaybeText,
  regulatory_basis: seq<char>,
  table_version: seq<char>,
  table_source: seq<char>,
  pii_note: seq<char>
)

// Pure computation: input tags in, output record out.
function ComputeOut(rateIn: Num, balanceIn: Num, monthsIn: Num, preFalse: bool, notified: bool): Out
{
  var rate := if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0;
  var balance := if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0;
  var months := if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0;
  var guard := rate == 0.0 && balance == 0.0;
  var outMonths := if guard then 0 else months;
  var active := balance > 0.0 && outMonths > 0;
  var exceeds := rate > 6.0;
  var excess := if exceeds then (((rate - 6.0) * 10000.0 + 0.5).Floor as real) / 10000.0 else 0.0;
  var io := if !active then 0.0 else (((balance * (rate / 100.0) * ((outMonths as real) / 12.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  var ic := if !active then 0.0 else (((balance * (6.0 / 100.0) * ((outMonths as real) / 12.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  var delta := (((io - ic) * 100.0 + 0.5).Floor as real) / 100.0;
  var retro := if exceeds then delta else 0.0;
  Out(rate, 6.0,
      if guard then NoReal else SomeReal(if exceeds then 6.0 else rate),
      excess, exceeds, true, io, ic, delta, retro,
      outMonths, balance,
      !preFalse, notified,
      if guard then NoText else SomeText(SCRA_NOTE),
      REG_BASIS, TABLE_VERSION,
      if guard then TABLE_SOURCE_ZERO else TABLE_SOURCE_MAIN,
      PII_NOTE)
}

method TwinCompute(
  rateIn: Num, balanceIn: Num, monthsIn: Num, preFalse: bool, notified: bool
) returns (o: Out)
  // original_rate_pct is the rate clamped to 0; non-finite takes default 0.
  ensures o.original_rate_pct == (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0)
  // The statutory cap is always 6%.
  ensures o.capped_rate_pct == 6.0
  // Effective rate is absent in the zero state; otherwise it is the capped rate.
  ensures o.effective_rate_pct == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then NoReal else SomeReal(if rate > 6.0 then 6.0 else rate))
  // Excess rate is the amount above 6%, rounded to 4 decimals, never negative.
  ensures o.excess_rate_pct == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); if rate > 6.0 then (((rate - 6.0) * 10000.0 + 0.5).Floor as real) / 10000.0 else 0.0)
  // A rate strictly above 6% exceeds the cap.
  ensures o.exceeds_cap == ((if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0) > 6.0)
  // Excess interest is always forgiven, never deferred.
  ensures o.excess_forgiven == true
  // Interest at the original rate: 0 unless balance and months are positive; simple interest to cents.
  ensures o.total_interest_at_original_rate == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); var months := (if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0); var outMonths := (if rate == 0.0 && balance == 0.0 then 0 else months); if balance > 0.0 && outMonths > 0 then (((balance * (rate / 100.0) * ((outMonths as real) / 12.0)) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0)
  // Interest at the 6% cap: same conditions and cents rounding.
  ensures o.total_interest_at_cap == (var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var months := (if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0); var outMonths := (if rate == 0.0 && balance == 0.0 then 0 else months); if balance > 0.0 && outMonths > 0 then (((balance * (6.0 / 100.0) * ((outMonths as real) / 12.0)) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0)
  // Forgiven delta is original interest minus cap interest, rounded to cents.
  ensures o.interest_delta_forgiven == (((o.total_interest_at_original_rate - o.total_interest_at_cap) * 100.0 + 0.5).Floor as real) / 100.0
  // Retroactive credit equals the forgiven delta only when the rate exceeds the cap.
  ensures o.retroactive_credit == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); if rate > 6.0 then o.interest_delta_forgiven else 0.0)
  // Covered months are 0 in the zero state; otherwise the input rounded and clamped as above.
  ensures o.covered_months == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then 0 else (if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0))
  // Loan balance is the balance clamped to 0; non-finite takes default 0.
  ensures o.loan_balance == (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0)
  // Applicability is true for every input except an explicit false.
  ensures o.is_pre_service_obligation == !preFalse
  // Notification flag is carried through.
  ensures o.servicemember_notified == notified
  // The explanatory note is absent in the zero state.
  ensures o.scra_note == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then NoText else SomeText(SCRA_NOTE))
  // The regulatory basis text is the same in both states.
  ensures o.regulatory_basis == REG_BASIS
  // The table version text is the same in both states.
  ensures o.table_version == TABLE_VERSION
  // The table source text depends on the zero-state branch.
  ensures o.table_source == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then TABLE_SOURCE_ZERO else TABLE_SOURCE_MAIN)
  // The privacy note text is the same in both states.
  ensures o.pii_note == PII_NOTE
{
  o := ComputeOut(rateIn, balanceIn, monthsIn, preFalse, notified);
}

method TwinComputeFull(
  rateIn: Num, balanceIn: Num, monthsIn: Num, preFalse: bool, notified: bool
) returns (o: Out)
{
  o := TwinCompute(rateIn, balanceIn, monthsIn, preFalse, notified);
}

method AssertSpec(
  rateIn: Num, balanceIn: Num, monthsIn: Num, preFalse: bool, notified: bool
)
{
  var o := TwinCompute(rateIn, balanceIn, monthsIn, preFalse, notified);
  assert o.original_rate_pct == (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0);
  assert o.capped_rate_pct == 6.0;
  assert o.effective_rate_pct == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then NoReal else SomeReal(if rate > 6.0 then 6.0 else rate));
  assert o.excess_rate_pct == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); if rate > 6.0 then (((rate - 6.0) * 10000.0 + 0.5).Floor as real) / 10000.0 else 0.0);
  assert o.exceeds_cap == ((if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0) > 6.0);
  assert o.excess_forgiven == true;
  assert o.total_interest_at_original_rate == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); var months := (if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0); var outMonths := (if rate == 0.0 && balance == 0.0 then 0 else months); if balance > 0.0 && outMonths > 0 then (((balance * (rate / 100.0) * ((outMonths as real) / 12.0)) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0);
  assert o.total_interest_at_cap == (var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var months := (if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0); var outMonths := (if rate == 0.0 && balance == 0.0 then 0 else months); if balance > 0.0 && outMonths > 0 then (((balance * (6.0 / 100.0) * ((outMonths as real) / 12.0)) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0);
  assert o.interest_delta_forgiven == (((o.total_interest_at_original_rate - o.total_interest_at_cap) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.retroactive_credit == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); if rate > 6.0 then o.interest_delta_forgiven else 0.0);
  assert o.covered_months == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then 0 else (if monthsIn.Fin? && monthsIn.r > 0.0 then (monthsIn.r + 0.5).Floor else 0));
  assert o.loan_balance == (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0);
  assert o.is_pre_service_obligation == !preFalse;
  assert o.servicemember_notified == notified;
  assert o.scra_note == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then NoText else SomeText(SCRA_NOTE));
  assert o.regulatory_basis == REG_BASIS;
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == (var rate := (if rateIn.Fin? && rateIn.r > 0.0 then rateIn.r else 0.0); var balance := (if balanceIn.Fin? && balanceIn.r > 0.0 then balanceIn.r else 0.0); if rate == 0.0 && balance == 0.0 then TABLE_SOURCE_ZERO else TABLE_SOURCE_MAIN);
  assert o.pii_note == PII_NOTE;
}

// Pure arithmetic used only by the witness lemmas for concrete examples.
function Round2(v: real): real { (((v * 100.0) + 0.5).Floor as real) / 100.0 }
function Round4(v: real): real { (((v * 10000.0) + 0.5).Floor as real) / 10000.0 }
function EffectiveOf(rate: real, balance: real): MaybeReal { if rate == 0.0 && balance == 0.0 then NoReal else SomeReal(if rate > 6.0 then 6.0 else rate) }
function ExcessOf(rate: real): real { if rate > 6.0 then Round4(rate - 6.0) else 0.0 }
function OrigInterest(rate: real, balance: real, months: int): real { if balance > 0.0 && months > 0 then Round2(balance * (rate / 100.0) * ((months as real) / 12.0)) else 0.0 }
function CapInterest(balance: real, months: int): real { if balance > 0.0 && months > 0 then Round2(balance * (6.0 / 100.0) * ((months as real) / 12.0)) else 0.0 }
function DeltaOf(io: real, ic: real): real { Round2(io - ic) }

// Example 1: 8% on $10,000 over 12 months. The rate is 2 points over the cap,
// interest is $800 at 8% and $600 at 6%, so $200 is forgiven and credited.
lemma WitnessRate8PctCapsTo6()
  ensures EffectiveOf(8.0, 10000.0) == SomeReal(6.0)
  ensures ExcessOf(8.0) == 2.0
  ensures 8.0 > 6.0
  ensures OrigInterest(8.0, 10000.0, 12) == 800.0
  ensures CapInterest(10000.0, 12) == 600.0
  ensures DeltaOf(800.0, 600.0) == 200.0
{
}

// Example 2: 4% on $20,000 over 6 months. The rate is inside the cap.
// There is no excess; the delta is negative and no retroactive credit applies.
lemma WitnessWithinCapNoExcess()
  ensures EffectiveOf(4.0, 20000.0) == SomeReal(4.0)
  ensures ExcessOf(4.0) == 0.0
  ensures !(4.0 > 6.0)
  ensures OrigInterest(4.0, 20000.0, 6) == 400.0
  ensures CapInterest(20000.0, 6) == 600.0
  ensures DeltaOf(400.0, 600.0) == -200.0
{
}

// Example 3: zero rate and zero balance is the zero state. There is no
// effective rate and no interest.
lemma WitnessZeroStateGuard()
  ensures EffectiveOf(0.0, 0.0) == NoReal
  ensures ExcessOf(0.0) == 0.0
  ensures !(0.0 > 6.0)
  ensures OrigInterest(0.0, 0.0, 36) == 0.0
  ensures CapInterest(0.0, 36) == 0.0
  ensures DeltaOf(0.0, 0.0) == 0.0
{
}

// The fixed texts each equal their exact literal wording.
lemma WitnessTexts()
  ensures SCRA_NOTE == "Per 50 USC §3937(a)(2), excess interest above 6% must be forgiven -- creditor may not collect deferred excess after active duty ends. This is not a deferral."
  ensures REG_BASIS == "50 USC §3937 (SCRA); formerly Soldiers and Sailors Civil Relief Act 50 USC §527; DoD Financial Management Regulation 7000.14-R Vol 7A Chapter 40"
  ensures TABLE_VERSION == "SCRA-50USC3937-2024"
  ensures TABLE_SOURCE_ZERO == "50 USC §3937 (SCRA, codified 2003); 50 USC §3937(a)(1) 6% rate cap; 50 USC §3937(a)(2) excess forgiven not deferred; Pub. L. 108-189 §108-189 (Dec 19, 2003)"
  ensures TABLE_SOURCE_MAIN == "50 USC §3937 (SCRA codified 2003, Pub. L. 108-189 Dec 19 2003); 50 USC §3937(a)(1) 6% annual rate cap; 50 USC §3937(a)(2) excess forgiven not deferred; 50 USC §3937(d) 180-day notice requirement"
  ensures PII_NOTE == "All inputs are processed locally in your browser. No data is transmitted."
{
}

// Example 4: rounding to cents and to 4 decimals. A 6.00005% rate has a
// 0.00005 excess, which rounds up to 0.0001, and $100 at 5% for 7 months
// is $2.9166..., rounded to $2.92.
lemma WitnessRoundingHalfUp()
  ensures Round4(0.00005) == 0.0001
  ensures Round2(2.9166666666666665) == 2.92
  ensures Round2(0.005) == 0.01
{
}
