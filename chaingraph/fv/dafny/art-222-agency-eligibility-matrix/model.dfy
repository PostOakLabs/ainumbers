// Target: art-222-agency-eligibility-matrix
// Exact-rational twin of compute(). See SPEC.md for enum/string classification.

datatype Occ = OPrimary | OSecondHome | OInvestment
datatype Purpose = PPurchase | PRateTermRefi | PCashOutRefi
datatype UwMode = UDU | ULPA | UManual

function MinR(a: real, b: real): real { if a <= b then a else b }

function {:opaque} Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function OccIdx(o: Occ): int { if o == OSecondHome then 1 else if o == OInvestment then 2 else 0 }

function PurposeLtv(p: Purpose, i: int): real
{
  if p == PCashOutRefi then (if i == 1 then 75.0 else if i == 2 then 70.0 else 80.0)
  else (if i == 1 then 90.0 else if i == 2 then 85.0 else 97.0)
}

function PurposeCltv(p: Purpose, i: int): real
{
  if p == PCashOutRefi then (if i == 1 then 75.0 else if i == 2 then 70.0 else 80.0)
  else (if i == 1 then 90.0 else if i == 2 then 85.0 else 105.0)
}

function MultiCap(units: int, inv: bool): real
{
  if units == 2 then (if inv then 75.0 else 85.0)
  else if units == 3 then (if inv then 70.0 else 75.0)
  else (if inv then 70.0 else 75.0)
}

function MaxLtv(p: Purpose, o: Occ, units: int): real
{
  var base := PurposeLtv(p, OccIdx(o));
  if units >= 2 && o != OSecondHome then MinR(base, MultiCap(units, o == OInvestment)) else base
}

function MaxCltv(p: Purpose, o: Occ, units: int): real
{
  var base := PurposeCltv(p, OccIdx(o));
  if units >= 2 && o != OSecondHome then MinR(base, MultiCap(units, o == OInvestment)) else base
}

function DtiCap(u: UwMode): real
{
  if u == UManual then 45.0 else 50.0
}

datatype CheckRec = CheckRec(
  name: seq<char>,
  kind: int,
  limit: real,
  actual: real,
  pass: bool,
  note_present: bool,
  note: seq<char>,
  uw_present: bool,
  underwriting: seq<char>
)

datatype Constants = Constants(
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  pii_note: seq<char>
)

function ConstantsTwin(): Constants
{
  Constants(
    "FNM-LPA-ELIGIBILITY-2026-01-01",
    "Fannie Mae Selling Guide B3-2-01/B3-3.1-09 (DU); Freddie Mac Guide Ch.5100 (LPA); effective 2026-01-01",
    "12 USC 4501 (FHFA); Fannie Mae Selling Guide; Freddie Mac Single-Family Guide; DU v11.1+",
    "All inputs processed locally in your browser. No data is transmitted."
  )
}

datatype Out = Out(
  eligible: bool,
  eligible_flag: seq<char>,
  fails: seq<seq<char>>,
  checks: seq<CheckRec>,
  max_ltv_pct: real,
  max_cltv_pct: real,
  max_hcltv_pct: real,
  max_dti_pct: real,
  underwriting_type: seq<char>,
  product_notes: seq<seq<char>>,
  constants: Constants,
  flags: seq<seq<char>>
)

method TwinCompute(fico: real, ltv: real, cltv: real, hcltv: real, dti: real, housingDti: real, occ: Occ, condo: bool, purpose: Purpose, uw: UwMode, uwText: seq<char>, units: int) returns (o: Out)
  requires 1 <= units <= 4
  // R1
  ensures o.max_ltv_pct == Round2(MaxLtv(purpose, occ, units))
  // R2
  ensures o.max_cltv_pct == Round2(MaxCltv(purpose, occ, units))
  // R3
  ensures o.max_hcltv_pct == Round2(MaxCltv(purpose, occ, units))
  // R4
  ensures o.max_dti_pct == Round2(if uw == UManual then 45.0 else 50.0)
  // R5
  ensures o.fails == (if !(fico >= 620.0 || uw == UManual) then ["FICO_BELOW_MINIMUM"] else []) + (if !(ltv <= MaxLtv(purpose, occ, units)) then ["LTV_EXCEEDS_MAX"] else []) + (if !(cltv <= MaxCltv(purpose, occ, units)) then ["CLTV_EXCEEDS_MAX"] else []) + (if !(hcltv <= MaxCltv(purpose, occ, units)) then ["HCLTV_EXCEEDS_MAX"] else []) + (if !(dti <= (if uw == UManual then 45.0 else 50.0)) then ["DTI_EXCEEDS_LIMIT"] else []) + (if uw == UManual && !(housingDti <= 36.0) then ["HOUSING_DTI_EXCEEDS_LIMIT"] else []) + (if occ == OSecondHome && units > 1 then ["SECOND_HOME_MUST_BE_1UNIT"] else []) + (if occ == OInvestment && purpose == PCashOutRefi && ltv > 70.0 then ["INVESTMENT_CASHOUT_MAX_LTV_70"] else [])
  // R6
  ensures o.eligible == (o.fails == [])
  // R7
  ensures o.eligible_flag == (if o.eligible then "ELIGIBLE" else "INELIGIBLE")
  // R8
  ensures o.checks == [CheckRec("fico_minimum", 0, 620.0, fico, fico >= 620.0 || uw == UManual, fico < 620.0 && uw == UManual, "Compensating factors required per Selling Guide B3-5.1-01", false, "")] + [CheckRec("ltv", 1, Round2(MaxLtv(purpose, occ, units)), Round2(ltv), ltv <= MaxLtv(purpose, occ, units), false, "", false, "")] + [CheckRec("cltv", 1, Round2(MaxCltv(purpose, occ, units)), Round2(cltv), cltv <= MaxCltv(purpose, occ, units), false, "", false, "")] + [CheckRec("hcltv", 1, Round2(MaxCltv(purpose, occ, units)), Round2(hcltv), hcltv <= MaxCltv(purpose, occ, units), false, "", false, "")] + [CheckRec("dti_total", 1, Round2(if uw == UManual then 45.0 else 50.0), Round2(dti), dti <= (if uw == UManual then 45.0 else 50.0), false, "", true, uwText)] + (if uw == UManual then [CheckRec("dti_housing", 1, 36.0, Round2(housingDti), housingDti <= 36.0, false, "", false, "")] else [])
  // R9
  ensures o.underwriting_type == uwText
  // R10
  ensures o.product_notes == (if condo then ["Warrantable condo: standard eligibility applies; non-warrantable condos require project review"] else [])
  // R11
  ensures o.constants == ConstantsTwin()
  // R12
  ensures o.flags == o.fails + (if ltv == 0.0 then ["LTV_MISSING"] else []) + (if fico == 0.0 then ["FICO_MISSING"] else []) + (if dti == 0.0 then ["DTI_MISSING"] else [])
{
  var ml := MaxLtv(purpose, occ, units);
  var mc := MaxCltv(purpose, occ, units);
  var dcap: real := if uw == UManual then 45.0 else 50.0;
  var fails: seq<seq<char>> := [];
  var ficoOk: bool := fico >= 620.0 || uw == UManual;
  if !ficoOk { fails := fails + ["FICO_BELOW_MINIMUM"]; }
  if !(ltv <= ml) { fails := fails + ["LTV_EXCEEDS_MAX"]; }
  if !(cltv <= mc) { fails := fails + ["CLTV_EXCEEDS_MAX"]; }
  if !(hcltv <= mc) { fails := fails + ["HCLTV_EXCEEDS_MAX"]; }
  if !(dti <= dcap) { fails := fails + ["DTI_EXCEEDS_LIMIT"]; }
  if uw == UManual && !(housingDti <= 36.0) { fails := fails + ["HOUSING_DTI_EXCEEDS_LIMIT"]; }
  if occ == OSecondHome && units > 1 { fails := fails + ["SECOND_HOME_MUST_BE_1UNIT"]; }
  if occ == OInvestment && purpose == PCashOutRefi && ltv > 70.0 { fails := fails + ["INVESTMENT_CASHOUT_MAX_LTV_70"]; }
  var checks: seq<CheckRec> := [];
  checks := checks + [CheckRec("fico_minimum", 0, 620.0, fico, ficoOk, fico < 620.0 && uw == UManual, "Compensating factors required per Selling Guide B3-5.1-01", false, "")];
  checks := checks + [CheckRec("ltv", 1, Round2(ml), Round2(ltv), ltv <= ml, false, "", false, "")];
  checks := checks + [CheckRec("cltv", 1, Round2(mc), Round2(cltv), cltv <= mc, false, "", false, "")];
  checks := checks + [CheckRec("hcltv", 1, Round2(mc), Round2(hcltv), hcltv <= mc, false, "", false, "")];
  checks := checks + [CheckRec("dti_total", 1, Round2(dcap), Round2(dti), dti <= dcap, false, "", true, uwText)];
  if uw == UManual { checks := checks + [CheckRec("dti_housing", 1, 36.0, Round2(housingDti), housingDti <= 36.0, false, "", false, "")]; }
  var fl: seq<seq<char>> := fails;
  if ltv == 0.0 { fl := fl + ["LTV_MISSING"]; }
  if fico == 0.0 { fl := fl + ["FICO_MISSING"]; }
  if dti == 0.0 { fl := fl + ["DTI_MISSING"]; }
  var notes: seq<seq<char>> := if condo then ["Warrantable condo: standard eligibility applies; non-warrantable condos require project review"] else [];
  o := Out(fails == [], if fails == [] then "ELIGIBLE" else "INELIGIBLE", fails, checks, Round2(ml), Round2(mc), Round2(mc), Round2(dcap), uwText, notes, ConstantsTwin(), fl);
}

method TwinPostconditionConsumer(fico: real, ltv: real, cltv: real, hcltv: real, dti: real, housingDti: real, occ: Occ, condo: bool, purpose: Purpose, uw: UwMode, uwText: seq<char>, units: int)
  requires 1 <= units <= 4
{
  var o := TwinCompute(fico, ltv, cltv, hcltv, dti, housingDti, occ, condo, purpose, uw, uwText, units);
  assert o.max_ltv_pct == Round2(MaxLtv(purpose, occ, units));
  assert o.max_cltv_pct == Round2(MaxCltv(purpose, occ, units));
  assert o.max_hcltv_pct == Round2(MaxCltv(purpose, occ, units));
  assert o.max_dti_pct == Round2(if uw == UManual then 45.0 else 50.0);
  assert o.fails == (if !(fico >= 620.0 || uw == UManual) then ["FICO_BELOW_MINIMUM"] else []) + (if !(ltv <= MaxLtv(purpose, occ, units)) then ["LTV_EXCEEDS_MAX"] else []) + (if !(cltv <= MaxCltv(purpose, occ, units)) then ["CLTV_EXCEEDS_MAX"] else []) + (if !(hcltv <= MaxCltv(purpose, occ, units)) then ["HCLTV_EXCEEDS_MAX"] else []) + (if !(dti <= (if uw == UManual then 45.0 else 50.0)) then ["DTI_EXCEEDS_LIMIT"] else []) + (if uw == UManual && !(housingDti <= 36.0) then ["HOUSING_DTI_EXCEEDS_LIMIT"] else []) + (if occ == OSecondHome && units > 1 then ["SECOND_HOME_MUST_BE_1UNIT"] else []) + (if occ == OInvestment && purpose == PCashOutRefi && ltv > 70.0 then ["INVESTMENT_CASHOUT_MAX_LTV_70"] else []);
  assert o.eligible == (o.fails == []);
  assert o.eligible_flag == (if o.eligible then "ELIGIBLE" else "INELIGIBLE");
  assert o.checks == [CheckRec("fico_minimum", 0, 620.0, fico, fico >= 620.0 || uw == UManual, fico < 620.0 && uw == UManual, "Compensating factors required per Selling Guide B3-5.1-01", false, "")] + [CheckRec("ltv", 1, Round2(MaxLtv(purpose, occ, units)), Round2(ltv), ltv <= MaxLtv(purpose, occ, units), false, "", false, "")] + [CheckRec("cltv", 1, Round2(MaxCltv(purpose, occ, units)), Round2(cltv), cltv <= MaxCltv(purpose, occ, units), false, "", false, "")] + [CheckRec("hcltv", 1, Round2(MaxCltv(purpose, occ, units)), Round2(hcltv), hcltv <= MaxCltv(purpose, occ, units), false, "", false, "")] + [CheckRec("dti_total", 1, Round2(if uw == UManual then 45.0 else 50.0), Round2(dti), dti <= (if uw == UManual then 45.0 else 50.0), false, "", true, uwText)] + (if uw == UManual then [CheckRec("dti_housing", 1, 36.0, Round2(housingDti), housingDti <= 36.0, false, "", false, "")] else []);
  assert o.underwriting_type == uwText;
  assert o.product_notes == (if condo then ["Warrantable condo: standard eligibility applies; non-warrantable condos require project review"] else []);
  assert o.constants == ConstantsTwin();
  assert o.flags == o.fails + (if ltv == 0.0 then ["LTV_MISSING"] else []) + (if fico == 0.0 then ["FICO_MISSING"] else []) + (if dti == 0.0 then ["DTI_MISSING"] else []);
}

method ConcreteConsumer()
{
  reveal Round2();
  var a := TwinCompute(720.0, 80.0, 80.0, 80.0, 40.0, 40.0, OPrimary, false, PPurchase, UDU, "du", 1);
  assert a.eligible && a.fails == [];
  assert a.max_ltv_pct == 97.0 && a.max_cltv_pct == 105.0 && a.max_hcltv_pct == 105.0 && a.max_dti_pct == 50.0;
  assert |a.checks| == 5 && a.flags == [];

  var b := TwinCompute(619.0, 80.0, 80.0, 80.0, 40.0, 40.0, OPrimary, false, PPurchase, UDU, "du", 1);
  assert !b.eligible && b.fails == ["FICO_BELOW_MINIMUM"];
  assert b.flags == ["FICO_BELOW_MINIMUM"];

  var c := TwinCompute(720.0, 97.01, 80.0, 80.0, 40.0, 40.0, OPrimary, false, PPurchase, UDU, "du", 1);
  assert c.fails == ["LTV_EXCEEDS_MAX"];

  var d := TwinCompute(720.0, 70.01, 70.0, 70.0, 40.0, 40.0, OInvestment, false, PCashOutRefi, UDU, "du", 1);
  assert d.fails == ["LTV_EXCEEDS_MAX", "INVESTMENT_CASHOUT_MAX_LTV_70"];
  assert d.max_ltv_pct == 70.0;

  var e := TwinCompute(580.0, 80.0, 80.0, 80.0, 45.0, 45.0, OPrimary, false, PPurchase, UManual, "manual", 1);
  assert e.fails == ["HOUSING_DTI_EXCEEDS_LIMIT"];
  assert e.max_dti_pct == 45.0 && |e.checks| == 6;

  var f := TwinCompute(720.0, 70.0, 70.0, 70.0, 40.0, 40.0, OInvestment, true, PPurchase, UDU, "du", 4);
  assert f.eligible && |f.product_notes| == 1;
  assert f.max_ltv_pct == 70.0;
}

// Raw input layer, appended after ConcreteConsumer so every old line keeps its
// place. The kernel reads JSON and then applies safeNum defaults, token
// classification and a units clamp before any threshold test. Dafny has no
// undefined and no NaN, so an absent or non-finite JSON number crosses the
// boundary as NoNum and every default is chosen here.

datatype RawNum = NoNum | SomeNum(v: real)

function NumOr(r: RawNum, d: real): real
{
  if r.SomeNum? then r.v else d
}

// ASCII lowercasing as an explicit table. No char arithmetic and no cast, so
// there is no conversion obligation to discharge.

function LowerChar(c: char): char
{
  if c == 'A' then 'a' else if c == 'B' then 'b' else if c == 'C' then 'c' else
  if c == 'D' then 'd' else if c == 'E' then 'e' else if c == 'F' then 'f' else
  if c == 'G' then 'g' else if c == 'H' then 'h' else if c == 'I' then 'i' else
  if c == 'J' then 'j' else if c == 'K' then 'k' else if c == 'L' then 'l' else
  if c == 'M' then 'm' else if c == 'N' then 'n' else if c == 'O' then 'o' else
  if c == 'P' then 'p' else if c == 'Q' then 'q' else if c == 'R' then 'r' else
  if c == 'S' then 's' else if c == 'T' then 't' else if c == 'U' then 'u' else
  if c == 'V' then 'v' else if c == 'W' then 'w' else if c == 'X' then 'x' else
  if c == 'Y' then 'y' else if c == 'Z' then 'z' else c
}

function Lower(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [LowerChar(s[0])] + Lower(s[1..])
}

// The kernel's || default. An absent field arrives as the empty sequence.

function TextOr(s: seq<char>, d: seq<char>): seq<char>
{
  if |s| == 0 then d else s
}

function DashToUnderscore(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [(if s[0] == '-' then '_' else s[0])] + DashToUnderscore(s[1..])
}

function HasCashFrom(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i + 4 > |s| then false
  else if s[i] == 'c' && s[i + 1] == 'a' && s[i + 2] == 's' && s[i + 3] == 'h' then true
  else HasCashFrom(s, i + 1)
}

function HasCash(s: seq<char>): bool
{
  HasCashFrom(s, 0)
}

// normPurpose: alias set, then the cash substring test, then the fallback.

function PurposeOf(raw: seq<char>): Purpose
{
  var s := DashToUnderscore(Lower(TextOr(raw, "purchase")));
  if s == "refinance" || s == "rate_term" || s == "rate_term_refi" then PRateTermRefi
  else if HasCash(s) then PCashOutRefi
  else PPurchase
}

// occupancyIndex: two equality tests, everything else is primary.

function OccOf(raw: seq<char>): Occ
{
  var s := Lower(TextOr(raw, "primary"));
  if s == "second_home" then OSecondHome
  else if s == "investment" then OInvestment
  else OPrimary
}

// The lowercased underwriting token is both echoed in the payload and classified.

function UwTextOf(raw: seq<char>): seq<char>
{
  Lower(TextOr(raw, "du"))
}

function UwOf(raw: seq<char>): UwMode
{
  var s := UwTextOf(raw);
  if s == "lpa" then ULPA else if s == "manual" then UManual else UDU
}

function CondoOf(raw: seq<char>): bool
{
  Lower(TextOr(raw, "sfr")) == "condo"
}

// safeNum with the kernel's defaults. The hcltv default is the derived cltv,
// so the two calls are chained in this order.

function FicoOf(raw: RawNum): real { NumOr(raw, 0.0) }
function LtvOf(raw: RawNum): real { NumOr(raw, 0.0) }
function DtiOf(raw: RawNum): real { NumOr(raw, 0.0) }
function CltvOf(raw: RawNum, ltv: real): real { NumOr(raw, ltv) }
function HcltvOf(raw: RawNum, cltv: real): real { NumOr(raw, cltv) }
function HousingDtiOf(raw: RawNum, dti: real): real { NumOr(raw, dti) }

// Math.round is floor(x + 0.5) for every real, including the negative
// half-way cases, so RoundHalfUp is the kernel's rounding on the nose.

function RoundHalfUp(v: real): int
{
  (v + 0.5).Floor
}

// Math.max(1, Math.min(4, r)).

function ClampUnits(r: int): int
{
  if r < 1 then 1 else if r > 4 then 4 else r
}

function UnitsOf(raw: RawNum): int
{
  ClampUnits(RoundHalfUp(NumOr(raw, 1.0)))
}

// Discharges requires 1 <= units <= 4 for TwinCompute at any raw value.

lemma UnitsOfRange(raw: RawNum)
  ensures 1 <= UnitsOf(raw) <= 4
{
  var r := RoundHalfUp(NumOr(raw, 1.0));
  if r < 1 {
    assert ClampUnits(r) == 1;
  } else if r > 4 {
    assert ClampUnits(r) == 4;
  } else {
    assert ClampUnits(r) == r;
  }
  assert 1 <= UnitsOf(raw) <= 4;
}

method TwinComputeRaw(
  ficoRaw: RawNum, ltvRaw: RawNum, cltvRaw: RawNum, hcltvRaw: RawNum,
  dtiRaw: RawNum, housingDtiRaw: RawNum,
  occupancyRaw: seq<char>, propertyRaw: seq<char>,
  purposeRaw: seq<char>, underwritingRaw: seq<char>,
  unitsRaw: RawNum) returns (o: Out)
  // SPEC R1
  ensures o.max_ltv_pct == Round2(MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)))
  // SPEC R2
  ensures o.max_cltv_pct == Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)))
  // SPEC R3
  ensures o.max_hcltv_pct == Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)))
  // SPEC R4
  ensures o.max_dti_pct == Round2(if UwOf(underwritingRaw) == UManual then 45.0 else 50.0)
  // SPEC R5
  ensures o.fails == (if !(FicoOf(ficoRaw) >= 620.0 || UwOf(underwritingRaw) == UManual) then ["FICO_BELOW_MINIMUM"] else []) + (if !(LtvOf(ltvRaw) <= MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))) then ["LTV_EXCEEDS_MAX"] else []) + (if !(CltvOf(cltvRaw, LtvOf(ltvRaw)) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))) then ["CLTV_EXCEEDS_MAX"] else []) + (if !(HcltvOf(hcltvRaw, CltvOf(cltvRaw, LtvOf(ltvRaw))) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))) then ["HCLTV_EXCEEDS_MAX"] else []) + (if !(DtiOf(dtiRaw) <= (if UwOf(underwritingRaw) == UManual then 45.0 else 50.0)) then ["DTI_EXCEEDS_LIMIT"] else []) + (if UwOf(underwritingRaw) == UManual && !(HousingDtiOf(housingDtiRaw, DtiOf(dtiRaw)) <= 36.0) then ["HOUSING_DTI_EXCEEDS_LIMIT"] else []) + (if OccOf(occupancyRaw) == OSecondHome && UnitsOf(unitsRaw) > 1 then ["SECOND_HOME_MUST_BE_1UNIT"] else []) + (if OccOf(occupancyRaw) == OInvestment && PurposeOf(purposeRaw) == PCashOutRefi && LtvOf(ltvRaw) > 70.0 then ["INVESTMENT_CASHOUT_MAX_LTV_70"] else [])
  // SPEC R6
  ensures o.eligible == (o.fails == [])
  // SPEC R7
  ensures o.eligible_flag == (if o.eligible then "ELIGIBLE" else "INELIGIBLE")
  // SPEC R8
  ensures o.checks == [CheckRec("fico_minimum", 0, 620.0, FicoOf(ficoRaw), FicoOf(ficoRaw) >= 620.0 || UwOf(underwritingRaw) == UManual, FicoOf(ficoRaw) < 620.0 && UwOf(underwritingRaw) == UManual, "Compensating factors required per Selling Guide B3-5.1-01", false, "")] + [CheckRec("ltv", 1, Round2(MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))), Round2(LtvOf(ltvRaw)), LtvOf(ltvRaw) <= MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)), false, "", false, "")] + [CheckRec("cltv", 1, Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))), Round2(CltvOf(cltvRaw, LtvOf(ltvRaw))), CltvOf(cltvRaw, LtvOf(ltvRaw)) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)), false, "", false, "")] + [CheckRec("hcltv", 1, Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))), Round2(HcltvOf(hcltvRaw, CltvOf(cltvRaw, LtvOf(ltvRaw)))), HcltvOf(hcltvRaw, CltvOf(cltvRaw, LtvOf(ltvRaw))) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)), false, "", false, "")] + [CheckRec("dti_total", 1, Round2(if UwOf(underwritingRaw) == UManual then 45.0 else 50.0), Round2(DtiOf(dtiRaw)), DtiOf(dtiRaw) <= (if UwOf(underwritingRaw) == UManual then 45.0 else 50.0), false, "", true, UwTextOf(underwritingRaw))] + (if UwOf(underwritingRaw) == UManual then [CheckRec("dti_housing", 1, 36.0, Round2(HousingDtiOf(housingDtiRaw, DtiOf(dtiRaw))), HousingDtiOf(housingDtiRaw, DtiOf(dtiRaw)) <= 36.0, false, "", false, "")] else [])
  // SPEC R9
  ensures o.underwriting_type == UwTextOf(underwritingRaw)
  // SPEC R10
  ensures o.product_notes == (if CondoOf(propertyRaw) then ["Warrantable condo: standard eligibility applies; non-warrantable condos require project review"] else [])
  // SPEC R11
  ensures o.constants == ConstantsTwin()
  // SPEC R12
  ensures o.flags == o.fails + (if LtvOf(ltvRaw) == 0.0 then ["LTV_MISSING"] else []) + (if FicoOf(ficoRaw) == 0.0 then ["FICO_MISSING"] else []) + (if DtiOf(dtiRaw) == 0.0 then ["DTI_MISSING"] else [])
{
  var fico := FicoOf(ficoRaw);
  var ltv := LtvOf(ltvRaw);
  var cltv := CltvOf(cltvRaw, ltv);
  var hcltv := HcltvOf(hcltvRaw, cltv);
  var dti := DtiOf(dtiRaw);
  var housingDti := HousingDtiOf(housingDtiRaw, dti);
  var occ := OccOf(occupancyRaw);
  var condo := CondoOf(propertyRaw);
  var purpose := PurposeOf(purposeRaw);
  var uw := UwOf(underwritingRaw);
  var uwText := UwTextOf(underwritingRaw);
  var units := UnitsOf(unitsRaw);
  UnitsOfRange(unitsRaw);
  o := TwinCompute(fico, ltv, cltv, hcltv, dti, housingDti, occ, condo, purpose, uw, uwText, units);
}

// Consumer pins every TwinComputeRaw postcondition verbatim, so a weakened or
// mutated SPEC clause is killed by verification.

method RawPostconditionConsumer(
  ficoRaw: RawNum, ltvRaw: RawNum, cltvRaw: RawNum, hcltvRaw: RawNum,
  dtiRaw: RawNum, housingDtiRaw: RawNum,
  occupancyRaw: seq<char>, propertyRaw: seq<char>,
  purposeRaw: seq<char>, underwritingRaw: seq<char>,
  unitsRaw: RawNum)
{
  var o := TwinComputeRaw(ficoRaw, ltvRaw, cltvRaw, hcltvRaw, dtiRaw, housingDtiRaw, occupancyRaw, propertyRaw, purposeRaw, underwritingRaw, unitsRaw);
  assert o.max_ltv_pct == Round2(MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))); // RAW-R1
  assert o.max_cltv_pct == Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))); // RAW-R2
  assert o.max_hcltv_pct == Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))); // RAW-R3
  assert o.max_dti_pct == Round2(if UwOf(underwritingRaw) == UManual then 45.0 else 50.0); // RAW-R4
  assert o.fails == (if !(FicoOf(ficoRaw) >= 620.0 || UwOf(underwritingRaw) == UManual) then ["FICO_BELOW_MINIMUM"] else []) + (if !(LtvOf(ltvRaw) <= MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))) then ["LTV_EXCEEDS_MAX"] else []) + (if !(CltvOf(cltvRaw, LtvOf(ltvRaw)) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))) then ["CLTV_EXCEEDS_MAX"] else []) + (if !(HcltvOf(hcltvRaw, CltvOf(cltvRaw, LtvOf(ltvRaw))) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))) then ["HCLTV_EXCEEDS_MAX"] else []) + (if !(DtiOf(dtiRaw) <= (if UwOf(underwritingRaw) == UManual then 45.0 else 50.0)) then ["DTI_EXCEEDS_LIMIT"] else []) + (if UwOf(underwritingRaw) == UManual && !(HousingDtiOf(housingDtiRaw, DtiOf(dtiRaw)) <= 36.0) then ["HOUSING_DTI_EXCEEDS_LIMIT"] else []) + (if OccOf(occupancyRaw) == OSecondHome && UnitsOf(unitsRaw) > 1 then ["SECOND_HOME_MUST_BE_1UNIT"] else []) + (if OccOf(occupancyRaw) == OInvestment && PurposeOf(purposeRaw) == PCashOutRefi && LtvOf(ltvRaw) > 70.0 then ["INVESTMENT_CASHOUT_MAX_LTV_70"] else []); // RAW-R5
  assert o.eligible == (o.fails == []); // RAW-R6
  assert o.eligible_flag == (if o.eligible then "ELIGIBLE" else "INELIGIBLE"); // RAW-R7
  assert o.checks == [CheckRec("fico_minimum", 0, 620.0, FicoOf(ficoRaw), FicoOf(ficoRaw) >= 620.0 || UwOf(underwritingRaw) == UManual, FicoOf(ficoRaw) < 620.0 && UwOf(underwritingRaw) == UManual, "Compensating factors required per Selling Guide B3-5.1-01", false, "")] + [CheckRec("ltv", 1, Round2(MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))), Round2(LtvOf(ltvRaw)), LtvOf(ltvRaw) <= MaxLtv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)), false, "", false, "")] + [CheckRec("cltv", 1, Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))), Round2(CltvOf(cltvRaw, LtvOf(ltvRaw))), CltvOf(cltvRaw, LtvOf(ltvRaw)) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)), false, "", false, "")] + [CheckRec("hcltv", 1, Round2(MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw))), Round2(HcltvOf(hcltvRaw, CltvOf(cltvRaw, LtvOf(ltvRaw)))), HcltvOf(hcltvRaw, CltvOf(cltvRaw, LtvOf(ltvRaw))) <= MaxCltv(PurposeOf(purposeRaw), OccOf(occupancyRaw), UnitsOf(unitsRaw)), false, "", false, "")] + [CheckRec("dti_total", 1, Round2(if UwOf(underwritingRaw) == UManual then 45.0 else 50.0), Round2(DtiOf(dtiRaw)), DtiOf(dtiRaw) <= (if UwOf(underwritingRaw) == UManual then 45.0 else 50.0), false, "", true, UwTextOf(underwritingRaw))] + (if UwOf(underwritingRaw) == UManual then [CheckRec("dti_housing", 1, 36.0, Round2(HousingDtiOf(housingDtiRaw, DtiOf(dtiRaw))), HousingDtiOf(housingDtiRaw, DtiOf(dtiRaw)) <= 36.0, false, "", false, "")] else []); // RAW-R8
  assert o.underwriting_type == UwTextOf(underwritingRaw); // RAW-R9
  assert o.product_notes == (if CondoOf(propertyRaw) then ["Warrantable condo: standard eligibility applies; non-warrantable condos require project review"] else []); // RAW-R10
  assert o.constants == ConstantsTwin(); // RAW-R11
  assert o.flags == o.fails + (if LtvOf(ltvRaw) == 0.0 then ["LTV_MISSING"] else []) + (if FicoOf(ficoRaw) == 0.0 then ["FICO_MISSING"] else []) + (if DtiOf(dtiRaw) == 0.0 then ["DTI_MISSING"] else []); // RAW-R12
}

// Concrete witness for the numeric half of the raw layer. It exercises the
// default chain and the round and clamp, and it proves the method is callable
// at raw inputs, which is the only way the old requires can be satisfied now.

method ConcreteRawConsumer()
{
  assert NumOr(NoNum, 80.0) == 80.0;
  assert NumOr(SomeNum(0.0), 80.0) == 0.0;
  assert CltvOf(NoNum, 80.0) == 80.0;
  assert HcltvOf(NoNum, CltvOf(NoNum, 80.0)) == 80.0;
  assert HousingDtiOf(NoNum, 40.0) == 40.0;
  assert UnitsOf(NoNum) == 1;
  assert UnitsOf(SomeNum(2.4)) == 2;
  assert UnitsOf(SomeNum(2.5)) == 3;
  assert UnitsOf(SomeNum(0.2)) == 1;
  assert UnitsOf(SomeNum(9.0)) == 4;
  var a := TwinComputeRaw(SomeNum(720.0), SomeNum(80.0), NoNum, NoNum, SomeNum(40.0), NoNum, "primary", "sfr", "purchase", "du", SomeNum(1.0));
  assert a.eligible == (a.fails == []);
  assert a.max_dti_pct == Round2(if UwOf("du") == UManual then 45.0 else 50.0);
}
