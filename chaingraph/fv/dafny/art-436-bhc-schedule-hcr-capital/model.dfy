// Target: art-436-bhc-schedule-hcr-capital
// Model of compute(pp) over exact rationals; no floating-point types and no escape hatches.
// ECMAScript Math.round(v*S)/S is floor(v*S+1/2)/S over exact rationals.
// SPEC ids S1-S27 are AGREED (S18/S19/S21/S26 updated to the current kernel's
// eSLR rule; S28-S32 pin the surcharge-derived buffer and refusal); numeric
// equality pins are written as a <=/>= pair.
// Preconditions: compute() throws nothing; safeNum defaults are applied by the
// twin driver before TwinCompute, so R1 is `requires true`.
// Current kernel eSLR rule: a GSIB's leverage buffer is 50 percent of its own
// method 1 surcharge (r6), a caller-declared eslr_buffer_pct is honoured only
// as a fallback when no surcharge is declared, and a GSIB with neither fails
// closed. eslrBufferPct below is the declared fallback value; the surcharge
// presence/value and the fallback presence are passed in by the driver.

function {:opaque} roundAt(v: real, s: real): real
{
  if s == 0.0 then 0.0 else ((v * s + 0.5).Floor as real) / s
}

function round2(v: real): real { roundAt(v, 100.0) }

function round6(v: real): real { roundAt(v, 1000000.0) }

datatype Out = Out(
  entityId: seq<char>,
  reportingPeriod: seq<char>,
  constantsVersion: seq<char>,
  isGsib: bool,
  reportForm: seq<char>,
  schedule: seq<char>,
  cet1CapUsd: real,
  additionalTier1Usd: real,
  tier1CapUsd: real,
  tier2CapUsd: real,
  totalCapitalUsd: real,
  totalRwaUsd: real,
  totalLeverageExposureUsd: real,
  cet1RatioPct: real,
  tier1RatioPct: real,
  totalCapitalRatioPct: real,
  slrPct: real,
  eslrBufferPct: real,
  eslrRequiredPct: real,
  eslrApplicable: bool,
  eslrRequiredPresent: bool,
  cet1Pass: bool,
  tier1Pass: bool,
  totalCapitalPass: bool,
  slrPass: bool,
  eslrPass: bool,
  finalRuleCitation: seq<char>,
  boundaryNote: seq<char>,
  taxonomyNote: seq<char>,
  eslrRefused: bool,
  eslrBufferSource: seq<char>,
  eslrMethod1SurchargePresent: bool,
  eslrMethod1SurchargePct: real,
  eslrRefusal: seq<char>
)

method TwinCompute(
  entityId: seq<char>,
  reportingPeriod: seq<char>,
  constantsVersion: seq<char>,
  isGsib: bool,
  cet1CapitalUsd: real,
  additionalTier1Usd: real,
  tier1CapitalUsd: real,
  tier2CapitalUsd: real,
  totalRwaUsd: real,
  totalLeverageExposureUsd: real,
  cet1MinPct: real,
  tier1MinPct: real,
  totalCapitalMinPct: real,
  slrMinPct: real,
  eslrBufferPct: real,
  hasSurcharge: bool,
  method1SurchargePct: real,
  hasBufferOverride: bool
) returns (o: Out)
  // SPEC S1
  ensures o.entityId == entityId
  // SPEC S2
  ensures o.reportingPeriod == reportingPeriod
  // SPEC S3
  ensures o.constantsVersion == constantsVersion
  // SPEC S4
  ensures o.reportForm == "FR Y-9C"
  // SPEC S5
  ensures o.schedule == "HC-R"
  // SPEC S6
  ensures o.isGsib == isGsib
  // SPEC S7a
  ensures o.cet1CapUsd <= round2(cet1CapitalUsd)
  // SPEC S7b
  ensures o.cet1CapUsd >= round2(cet1CapitalUsd)
  // SPEC S8a
  ensures o.additionalTier1Usd <= round2(additionalTier1Usd)
  // SPEC S8b
  ensures o.additionalTier1Usd >= round2(additionalTier1Usd)
  // SPEC S9a
  ensures o.tier1CapUsd <= round2(tier1CapitalUsd)
  // SPEC S9b
  ensures o.tier1CapUsd >= round2(tier1CapitalUsd)
  // SPEC S10a
  ensures o.tier2CapUsd <= round2(tier2CapitalUsd)
  // SPEC S10b
  ensures o.tier2CapUsd >= round2(tier2CapitalUsd)
  // SPEC S11a
  ensures o.totalCapitalUsd <= round2(tier1CapitalUsd + tier2CapitalUsd)
  // SPEC S11b
  ensures o.totalCapitalUsd >= round2(tier1CapitalUsd + tier2CapitalUsd)
  // SPEC S12a
  ensures o.totalRwaUsd <= round2(totalRwaUsd)
  // SPEC S12b
  ensures o.totalRwaUsd >= round2(totalRwaUsd)
  // SPEC S13a
  ensures o.totalLeverageExposureUsd <= round2(totalLeverageExposureUsd)
  // SPEC S13b
  ensures o.totalLeverageExposureUsd >= round2(totalLeverageExposureUsd)
  // SPEC S14a
  ensures o.cet1RatioPct <= (if totalRwaUsd > 0.0 then round6(cet1CapitalUsd / totalRwaUsd) else 0.0)
  // SPEC S14b
  ensures o.cet1RatioPct >= (if totalRwaUsd > 0.0 then round6(cet1CapitalUsd / totalRwaUsd) else 0.0)
  // SPEC S15a
  ensures o.tier1RatioPct <= (if totalRwaUsd > 0.0 then round6(tier1CapitalUsd / totalRwaUsd) else 0.0)
  // SPEC S15b
  ensures o.tier1RatioPct >= (if totalRwaUsd > 0.0 then round6(tier1CapitalUsd / totalRwaUsd) else 0.0)
  // SPEC S16a
  ensures o.totalCapitalRatioPct <= (if totalRwaUsd > 0.0 then round6(o.totalCapitalUsd / totalRwaUsd) else 0.0)
  // SPEC S16b
  ensures o.totalCapitalRatioPct >= (if totalRwaUsd > 0.0 then round6(o.totalCapitalUsd / totalRwaUsd) else 0.0)
  // SPEC S17a
  ensures o.slrPct <= (if totalLeverageExposureUsd > 0.0 then round6(tier1CapitalUsd / totalLeverageExposureUsd) else 0.0)
  // SPEC S17b
  ensures o.slrPct >= (if totalLeverageExposureUsd > 0.0 then round6(tier1CapitalUsd / totalLeverageExposureUsd) else 0.0)
  // SPEC S18a (updated: GSIB buffer is half the method 1 surcharge, fallback only otherwise)
  ensures o.eslrBufferPct <= (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0)
  // SPEC S18b (updated: same kernel branch, lower bound)
  ensures o.eslrBufferPct >= (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0)
  // SPEC S19a (updated: required SLR uses the resolved buffer, never the raw fallback)
  ensures o.eslrRequiredPct <= round6(slrMinPct + (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0))
  // SPEC S19b (updated: same kernel branch, lower bound)
  ensures o.eslrRequiredPct >= round6(slrMinPct + (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0))
  // SPEC S20
  ensures o.eslrApplicable == isGsib
  // SPEC S21 (updated: required_slr_pct is null for a refused GSIB as well as a non-GSIB)
  ensures o.eslrRequiredPresent == (isGsib && (hasSurcharge || hasBufferOverride))
  // SPEC S22
  ensures o.cet1Pass == (o.cet1RatioPct >= cet1MinPct)
  // SPEC S23
  ensures o.tier1Pass == (o.tier1RatioPct >= tier1MinPct)
  // SPEC S24
  ensures o.totalCapitalPass == (o.totalCapitalRatioPct >= totalCapitalMinPct)
  // SPEC S25
  ensures o.slrPass == (o.slrPct >= slrMinPct)
  // SPEC S26 (updated: a refused GSIB fails the eSLR check, never a defaulted pass)
  ensures o.eslrPass == (!isGsib || (!o.eslrRefused && o.slrPct >= o.eslrRequiredPct))
  // SPEC S27
  ensures o.finalRuleCitation == "eSLR final rule, published 2025-12-01, effective 2026-04-01 (§0.2)"
  // SPEC S28 (GSIB with neither a method 1 surcharge nor a declared buffer fails closed)
  ensures o.eslrRefused == (isGsib && !hasSurcharge && !hasBufferOverride)
  // SPEC S29 (kernel's buffer_source label, surfaced only for GSIBs)
  ensures o.eslrBufferSource == (if hasSurcharge then "half_of_method1_surcharge" else "caller_declared_buffer")
  // SPEC S30 (kernel echoes method1_surcharge_pct only when it was declared)
  ensures o.eslrMethod1SurchargePresent == hasSurcharge
  // SPEC S31a (echoed surcharge value pin, upper bound)
  ensures o.eslrMethod1SurchargePct <= method1SurchargePct
  // SPEC S31b (echoed surcharge value pin, lower bound)
  ensures o.eslrMethod1SurchargePct >= method1SurchargePct
  // SPEC S32 (named refusal text; empty unless the GSIB was refused)
  ensures o.eslrRefusal == (if isGsib && !hasSurcharge && !hasBufferOverride then "BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING: a GSIB holding company must declare method1_surcharge_pct (12 CFR 217.11: buffer is 50 percent of the most recent method 1 surcharge); no default is applied" else "")
{
  var totalCap: real := round2(tier1CapitalUsd + tier2CapitalUsd);
  var cet1Ratio: real := if totalRwaUsd > 0.0 then round6(cet1CapitalUsd / totalRwaUsd) else 0.0;
  var tier1Ratio: real := if totalRwaUsd > 0.0 then round6(tier1CapitalUsd / totalRwaUsd) else 0.0;
  var totalRatio: real := if totalRwaUsd > 0.0 then round6(totalCap / totalRwaUsd) else 0.0;
  var slr: real := if totalLeverageExposureUsd > 0.0 then round6(tier1CapitalUsd / totalLeverageExposureUsd) else 0.0;
  var buffer: real := if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0;
  var refused: bool := isGsib && !hasSurcharge && !hasBufferOverride;
  var required: real := round6(slrMinPct + buffer);
  o := Out(entityId, reportingPeriod, constantsVersion, isGsib, "FR Y-9C", "HC-R",
           round2(cet1CapitalUsd), round2(additionalTier1Usd), round2(tier1CapitalUsd),
           round2(tier2CapitalUsd), totalCap, round2(totalRwaUsd),
           round2(totalLeverageExposureUsd), cet1Ratio, tier1Ratio, totalRatio, slr,
           buffer, required, isGsib, isGsib && (hasSurcharge || hasBufferOverride),
           cet1Ratio >= cet1MinPct, tier1Ratio >= tier1MinPct,
           totalRatio >= totalCapitalMinPct, slr >= slrMinPct,
           !isGsib || (!refused && slr >= required),
           "eSLR final rule, published 2025-12-01, effective 2026-04-01 (§0.2)",
           "Capital component and RWA values are caller-declared; this kernel performs only ratio arithmetic and threshold comparison against caller-declared, version-pinned minimums. It does not calculate risk weights, classify exposures, or derive GSIB status.",
           "No public XBRL edit taxonomy exists for FR Y-9C (§0.2); capital-component field names mirror the FR Y-9/FFIEC BHCK consolidated mnemonic convention, hand-encoded from FR Y-9C instruction text.",
           refused,
           if hasSurcharge then "half_of_method1_surcharge" else "caller_declared_buffer",
           hasSurcharge, method1SurchargePct,
           if refused then "BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING: a GSIB holding company must declare method1_surcharge_pct (12 CFR 217.11: buffer is 50 percent of the most recent method 1 surcharge); no default is applied" else "");
}

method TwinComputeFull(
  entityId: seq<char>,
  reportingPeriod: seq<char>,
  constantsVersion: seq<char>,
  isGsib: bool,
  cet1CapitalUsd: real,
  additionalTier1Usd: real,
  tier1CapitalUsd: real,
  tier2CapitalUsd: real,
  totalRwaUsd: real,
  totalLeverageExposureUsd: real,
  cet1MinPct: real,
  tier1MinPct: real,
  totalCapitalMinPct: real,
  slrMinPct: real,
  eslrBufferPct: real,
  hasSurcharge: bool,
  method1SurchargePct: real,
  hasBufferOverride: bool
) returns (o: Out)
{
  o := TwinCompute(entityId, reportingPeriod, constantsVersion, isGsib,
                   cet1CapitalUsd, additionalTier1Usd, tier1CapitalUsd,
                   tier2CapitalUsd, totalRwaUsd, totalLeverageExposureUsd,
                   cet1MinPct, tier1MinPct, totalCapitalMinPct, slrMinPct,
                   eslrBufferPct, hasSurcharge, method1SurchargePct, hasBufferOverride);
}

method AssertSpec() returns (o: Out)
{
  o := TwinCompute("E", "P", "V", false, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.045, 0.06, 0.08, 0.03, 0.02, false, 0.0, false);
}

method AssertMoneyPins(cet1: real, tier1: real, tier2: real, rwa: real) returns (o: Out)
{
  o := TwinCompute("E", "P", "V", false, cet1, 0.0, tier1, tier2, rwa, 0.0, 0.045, 0.06, 0.08, 0.03, 0.02, false, 0.0, false);
  assert o.cet1CapUsd <= round2(cet1);
  assert o.cet1CapUsd >= round2(cet1);
  assert o.additionalTier1Usd <= round2(0.0);
  assert o.additionalTier1Usd >= round2(0.0);
  assert o.tier1CapUsd <= round2(tier1);
  assert o.tier1CapUsd >= round2(tier1);
  assert o.tier2CapUsd <= round2(tier2);
  assert o.tier2CapUsd >= round2(tier2);
  assert o.totalCapitalUsd <= round2(tier1 + tier2);
  assert o.totalCapitalUsd >= round2(tier1 + tier2);
  assert o.totalRwaUsd <= round2(rwa);
  assert o.totalRwaUsd >= round2(rwa);
  assert o.totalLeverageExposureUsd <= round2(0.0);
  assert o.totalLeverageExposureUsd >= round2(0.0);
}

method AssertRatioPins(cet1: real, tier1: real, totalCap: real, rwa: real, lev: real) returns (o: Out)
{
  o := TwinCompute("E", "P", "V", false, cet1, 0.0, tier1, 0.0, rwa, lev, 0.045, 0.06, 0.08, 0.03, 0.02, false, 0.0, false);
  assert o.cet1RatioPct <= (if rwa > 0.0 then round6(cet1 / rwa) else 0.0);
  assert o.cet1RatioPct >= (if rwa > 0.0 then round6(cet1 / rwa) else 0.0);
  assert o.tier1RatioPct <= (if rwa > 0.0 then round6(tier1 / rwa) else 0.0);
  assert o.tier1RatioPct >= (if rwa > 0.0 then round6(tier1 / rwa) else 0.0);
  assert o.totalCapitalRatioPct <= (if rwa > 0.0 then round6(round2(tier1) / rwa) else 0.0);
  assert o.totalCapitalRatioPct >= (if rwa > 0.0 then round6(round2(tier1) / rwa) else 0.0);
  assert o.slrPct <= (if lev > 0.0 then round6(tier1 / lev) else 0.0);
  assert o.slrPct >= (if lev > 0.0 then round6(tier1 / lev) else 0.0);
}

method AssertEchoPins() returns (o: Out)
{
  o := TwinCompute("E", "P", "V", false, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.045, 0.06, 0.08, 0.03, 0.02, false, 0.0, false);
  assert o.entityId == "E";
  assert o.reportingPeriod == "P";
  assert o.constantsVersion == "V";
  assert o.reportForm == "FR Y-9C";
  assert o.schedule == "HC-R";
  assert o.isGsib == false;
  assert o.finalRuleCitation == "eSLR final rule, published 2025-12-01, effective 2026-04-01 (§0.2)";
}

method AssertEsLrPins(buf: real, slrMin: real, slrPct: real) returns (o: Out)
{
  o := TwinCompute("E", "P", "V", true, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.045, 0.06, 0.08, slrMin, buf, false, 0.0, true);
  assert o.eslrBufferPct <= buf;
  assert o.eslrBufferPct >= buf;
  assert o.eslrRequiredPct <= round6(slrMin + buf);
  assert o.eslrRequiredPct >= round6(slrMin + buf);
  assert o.eslrApplicable;
  assert o.eslrRequiredPresent;
}

method AssertPassPins(ratio: real, m: real) returns (o: Out)
  requires ratio >= m
{
  o := TwinCompute("E", "P", "V", false, ratio, 0.0, ratio, 0.0, 1.0, 1.0, m, m, m, m, 0.02, false, 0.0, false);
  assert o.cet1Pass == (o.cet1RatioPct >= m);
  assert o.tier1Pass == (o.tier1RatioPct >= m);
  assert o.totalCapitalPass == (o.totalCapitalRatioPct >= m);
  assert o.slrPass == (o.slrPct >= m);
  assert o.eslrPass;
}

method AssertMonoNumerator(cet1A: real, cet1B: real, rwa: real) returns (a: Out, b: Out)
  requires cet1A <= cet1B
  requires rwa > 0.0
{
  a := TwinCompute("E", "P", "V", false, cet1A, 0.0, cet1A, 0.0, rwa, 0.0, 0.045, 0.06, 0.08, 0.03, 0.02, false, 0.0, false);
  b := TwinCompute("E", "P", "V", false, cet1B, 0.0, cet1B, 0.0, rwa, 0.0, 0.045, 0.06, 0.08, 0.03, 0.02, false, 0.0, false);
  RatioMonoNum(cet1A, cet1B, rwa);
  assert a.cet1RatioPct <= b.cet1RatioPct;
  assert a.tier1RatioPct <= b.tier1RatioPct;
  PassMono(a.cet1RatioPct, b.cet1RatioPct, 0.045);
  assert a.cet1Pass ==> b.cet1Pass;
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeNonneg(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma DivMonoPos(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert (1.0 / c) * a == a / c;
  assert (1.0 / c) * b == b / c;
  MulLeNonneg(1.0 / c, a, b);
}

lemma RoundAtMono(a: real, b: real, s: real)
  requires a <= b
  requires s > 0.0
  ensures roundAt(a, s) <= roundAt(b, s)
{
  reveal roundAt();
  MulLeNonneg(s, a, b);
  assert a * s + 0.5 <= b * s + 0.5;
  FloorMono(a * s + 0.5, b * s + 0.5);
  DivMonoPos((a * s + 0.5).Floor as real, (b * s + 0.5).Floor as real, s);
}

lemma RatioMonoNum(a: real, b: real, den: real)
  requires a <= b
  requires den > 0.0
  ensures (if den > 0.0 then round6(a / den) else 0.0) <= (if den > 0.0 then round6(b / den) else 0.0)
{
  DivMonoPos(a, b, den);
  RoundAtMono(a / den, b / den, 1000000.0);
}

lemma PassMono(a: real, b: real, m: real)
  requires a <= b
  ensures (a >= m) ==> (b >= m)
{
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(entityId: seq<char>, reportingPeriod: seq<char>, constantsVersion: seq<char>, isGsib: bool, cet1CapitalUsd: real, additionalTier1Usd: real, tier1CapitalUsd: real, tier2CapitalUsd: real, totalRwaUsd: real, totalLeverageExposureUsd: real, cet1MinPct: real, tier1MinPct: real, totalCapitalMinPct: real, slrMinPct: real, eslrBufferPct: real, hasSurcharge: bool, method1SurchargePct: real, hasBufferOverride: bool)
{
  var o := TwinCompute(entityId, reportingPeriod, constantsVersion, isGsib, cet1CapitalUsd, additionalTier1Usd, tier1CapitalUsd, tier2CapitalUsd, totalRwaUsd, totalLeverageExposureUsd, cet1MinPct, tier1MinPct, totalCapitalMinPct, slrMinPct, eslrBufferPct, hasSurcharge, method1SurchargePct, hasBufferOverride);
  assert o.entityId == entityId;
  assert o.reportingPeriod == reportingPeriod;
  assert o.constantsVersion == constantsVersion;
  assert o.reportForm == "FR Y-9C";
  assert o.schedule == "HC-R";
  assert o.isGsib == isGsib;
  assert o.cet1CapUsd <= round2(cet1CapitalUsd);
  assert o.cet1CapUsd >= round2(cet1CapitalUsd);
  assert o.additionalTier1Usd <= round2(additionalTier1Usd);
  assert o.additionalTier1Usd >= round2(additionalTier1Usd);
  assert o.tier1CapUsd <= round2(tier1CapitalUsd);
  assert o.tier1CapUsd >= round2(tier1CapitalUsd);
  assert o.tier2CapUsd <= round2(tier2CapitalUsd);
  assert o.tier2CapUsd >= round2(tier2CapitalUsd);
  assert o.totalCapitalUsd <= round2(tier1CapitalUsd + tier2CapitalUsd);
  assert o.totalCapitalUsd >= round2(tier1CapitalUsd + tier2CapitalUsd);
  assert o.totalRwaUsd <= round2(totalRwaUsd);
  assert o.totalRwaUsd >= round2(totalRwaUsd);
  assert o.totalLeverageExposureUsd <= round2(totalLeverageExposureUsd);
  assert o.totalLeverageExposureUsd >= round2(totalLeverageExposureUsd);
  assert o.cet1RatioPct <= (if totalRwaUsd > 0.0 then round6(cet1CapitalUsd / totalRwaUsd) else 0.0);
  assert o.cet1RatioPct >= (if totalRwaUsd > 0.0 then round6(cet1CapitalUsd / totalRwaUsd) else 0.0);
  assert o.tier1RatioPct <= (if totalRwaUsd > 0.0 then round6(tier1CapitalUsd / totalRwaUsd) else 0.0);
  assert o.tier1RatioPct >= (if totalRwaUsd > 0.0 then round6(tier1CapitalUsd / totalRwaUsd) else 0.0);
  assert o.totalCapitalRatioPct <= (if totalRwaUsd > 0.0 then round6(o.totalCapitalUsd / totalRwaUsd) else 0.0);
  assert o.totalCapitalRatioPct >= (if totalRwaUsd > 0.0 then round6(o.totalCapitalUsd / totalRwaUsd) else 0.0);
  assert o.slrPct <= (if totalLeverageExposureUsd > 0.0 then round6(tier1CapitalUsd / totalLeverageExposureUsd) else 0.0);
  assert o.slrPct >= (if totalLeverageExposureUsd > 0.0 then round6(tier1CapitalUsd / totalLeverageExposureUsd) else 0.0);
  assert o.eslrBufferPct <= (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0);
  assert o.eslrBufferPct >= (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0);
  assert o.eslrRequiredPct <= round6(slrMinPct + (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0));
  assert o.eslrRequiredPct >= round6(slrMinPct + (if !isGsib then 0.0 else if hasSurcharge then round6(0.5 * method1SurchargePct) else if hasBufferOverride then eslrBufferPct else 0.0));
  assert o.eslrApplicable == isGsib;
  assert o.eslrRequiredPresent == (isGsib && (hasSurcharge || hasBufferOverride));
  assert o.cet1Pass == (o.cet1RatioPct >= cet1MinPct);
  assert o.tier1Pass == (o.tier1RatioPct >= tier1MinPct);
  assert o.totalCapitalPass == (o.totalCapitalRatioPct >= totalCapitalMinPct);
  assert o.slrPass == (o.slrPct >= slrMinPct);
  assert o.eslrPass == (!isGsib || (!o.eslrRefused && o.slrPct >= o.eslrRequiredPct));
  assert o.finalRuleCitation == "eSLR final rule, published 2025-12-01, effective 2026-04-01 (§0.2)";
  assert o.eslrRefused == (isGsib && !hasSurcharge && !hasBufferOverride);
  assert o.eslrBufferSource == (if hasSurcharge then "half_of_method1_surcharge" else "caller_declared_buffer");
  assert o.eslrMethod1SurchargePresent == hasSurcharge;
  assert o.eslrMethod1SurchargePct <= method1SurchargePct;
  assert o.eslrMethod1SurchargePct >= method1SurchargePct;
  assert o.eslrRefusal == (if isGsib && !hasSurcharge && !hasBufferOverride then "BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING: a GSIB holding company must declare method1_surcharge_pct (12 CFR 217.11: buffer is 50 percent of the most recent method 1 surcharge); no default is applied" else "");
}
