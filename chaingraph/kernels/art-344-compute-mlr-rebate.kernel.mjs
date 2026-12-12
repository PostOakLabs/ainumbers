import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-344-compute-mlr-rebate';
const TOOL_VERSION = '1.1.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_mlr_rebate',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Medical Loss Ratio (MLR) rebate computation per 45 CFR 158 (ACA MLR rule).
// Numerator = adjusted incurred claims (claims + quality-improvement activity
// expenditures, net of reinsurance recoveries and risk-adjustment/risk-corridors
// transfers) per 158.140-158.150. Denominator = adjusted earned premium (earned
// premium less federal/state taxes and licensing/regulatory fees) per 158.160-158.162.
// Three-year aggregation per 158.220(b): current year plus up to two prior years,
// one numerator and one denominator over the whole aggregation. Credibility per
// 158.230-158.232: the tier and the adjustment are judged on AGGREGATE life-years
// (158.231(a)); non-credible experience (< 1,000) is deemed compliant without a
// rebate calculation (158.230(d)); fully credible experience (>= 75,000) gets no
// add-on; partially credible experience gets the Table 1 base credibility factor
// times the Table 2 deductible factor (158.232(a)-(c)), linearly interpolated
// between the listed points, with the 158.232(c)(2) election of a 1.0 deductible
// factor when no average deductible is supplied. The adjustment is zero when every
// year in the aggregation has at least 1,000 life-years and a preliminary MLR
// below the applicable standard (158.232(d)-(f)). One credibility adjustment is
// added to the 3-year aggregate MLR (158.221(a)(1)), which is rounded to three
// decimal places (158.221(a)(2)). Rebate per 158.240: (threshold - MLR) x current
// year adjusted earned premium, when positive; the threshold is the 158.210 figure
// or a higher State standard substituted per 158.211(a). De minimis per 158.243:
// no payment required when the average rebate is below $5 per recipient in the
// individual market or per subscriber for group rebates paid to subscribers, or
// below $20 per group policy for group rebates paid to policyholders; absent a
// recipient count the even-premium life-year proxy stands in on the individual
// and subscriber paths, while the group policyholder path is indeterminate.
//
// Pure ECMA-262 arithmetic only -- no Math.pow, no Date.now/new Date(), no
// Math.random.

const THRESHOLD_PCT = { individual: 80, small_group: 80, large_group: 85 };
const DE_MINIMIS_USD = { individual: 5, small_group: 20, large_group: 20 };
const NON_CREDIBLE_MAX_LIFE_YEARS = 1000;
const FULLY_CREDIBLE_MIN_LIFE_YEARS = 75000;
// Table 1 to 158.232(b)(2): base credibility factors (percentage points) by
// life-years included in the aggregation; linear interpolation between points.
const TABLE1_LIFE_YEARS = [1000, 2500, 5000, 10000, 25000, 50000, 75000];
const TABLE1_BASE_FACTOR_PCT = [8.3, 5.2, 3.7, 2.6, 1.6, 1.2, 0];
// Table 2 to 158.232(c): deductible factor by average per person deductible
// (USD); 1.000 below $2,500, 1.736 at $10,000 and above, interpolation between.
const TABLE2_DEDUCTIBLE_USD = [2500, 5000, 10000];
const TABLE2_DEDUCTIBLE_FACTOR = [1.164, 1.402, 1.736];

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }
function optNum(v) {
  if (v === null || v === undefined) return null;
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}
function flag(list, name) { if (!list.includes(name)) list.push(name); return list; }
function r2(v) { return Number.isFinite(v) ? Math.round(v * 100) / 100 : 0; }
function r3(v) { return Math.round(v * 1000) / 1000; }
function r4(v) { return Math.round(v * 10000) / 10000; }

function interp(x, xs, ys) {
  const last = xs.length - 1;
  if (x <= xs[0]) return ys[0];
  if (x >= xs[last]) return ys[last];
  for (let i = 0; i < last; i++) {
    if (x >= xs[i] && x <= xs[i + 1]) {
      return ys[i] + (ys[i + 1] - ys[i]) * (x - xs[i]) / (xs[i + 1] - xs[i]);
    }
  }
  return ys[last];
}

function credibilityTierFor(lifeYears) {
  if (lifeYears < NON_CREDIBLE_MAX_LIFE_YEARS) return 'non_credible';
  if (lifeYears >= FULLY_CREDIBLE_MIN_LIFE_YEARS) return 'fully_credible';
  return 'partially_credible';
}

function baseCredibilityFactorPct(lifeYears) {
  if (lifeYears < NON_CREDIBLE_MAX_LIFE_YEARS) return null;
  if (lifeYears >= FULLY_CREDIBLE_MIN_LIFE_YEARS) return 0;
  return interp(lifeYears, TABLE1_LIFE_YEARS, TABLE1_BASE_FACTOR_PCT);
}

function deductibleFactorFor(avgDeductible) {
  if (avgDeductible < TABLE2_DEDUCTIBLE_USD[0]) return 1;
  return interp(avgDeductible, TABLE2_DEDUCTIBLE_USD, TABLE2_DEDUCTIBLE_FACTOR);
}

export function compute(pp) {
  pp = pp || {};

  const market = ['individual', 'small_group', 'large_group'].includes(pp.market) ? pp.market : 'individual';
  const reportingYear = safeNum(pp.reporting_year, 0);
  const earnedPremium = safeNum(pp.earned_premium, 0);
  const federalTaxesFees = safeNum(pp.federal_taxes_fees, 0);
  const stateTaxesFees = safeNum(pp.state_taxes_fees, 0);
  const incurredClaims = safeNum(pp.incurred_claims, 0);
  const qualityImprovementExpenditures = safeNum(pp.quality_improvement_expenditures, 0);
  const reinsuranceRecoveries = safeNum(pp.reinsurance_recoveries, 0);
  const riskAdjustmentNet = safeNum(pp.risk_adjustment_net, 0);
  const riskCorridorsNet = safeNum(pp.risk_corridors_net, 0);
  const memberLifeYears = safeNum(pp.member_life_years, 0);
  const priorYear1AdjustedMlrPct = optNum(pp.prior_year_1_adjusted_mlr_pct);
  const priorYear1EarnedPremium = safeNum(pp.prior_year_1_earned_premium, 0);
  const priorYear2AdjustedMlrPct = optNum(pp.prior_year_2_adjusted_mlr_pct);
  const priorYear2EarnedPremium = safeNum(pp.prior_year_2_earned_premium, 0);
  const priorYear1LifeYears = optNum(pp.prior_year_1_life_years);
  const priorYear2LifeYears = optNum(pp.prior_year_2_life_years);
  const averageDeductible = optNum(pp.average_deductible);
  const preliminaryMlrPct = optNum(pp.preliminary_mlr_pct);
  const priorYear1PreliminaryMlrPct = optNum(pp.prior_year_1_preliminary_mlr_pct);
  const priorYear2PreliminaryMlrPct = optNum(pp.prior_year_2_preliminary_mlr_pct);
  const stateMlrStandardPct = optNum(pp.state_mlr_standard_pct);
  const rebateRecipientCount = optNum(pp.rebate_recipient_count);
  const groupRebateRecipient = pp.group_rebate_recipient === 'subscriber' ? 'subscriber' : 'policyholder';

  const compliance_flags = [];

  const adjustedIncurredClaims = r2(incurredClaims + qualityImprovementExpenditures - reinsuranceRecoveries + riskAdjustmentNet + riskCorridorsNet);
  const adjustedEarnedPremium = r2(earnedPremium - federalTaxesFees - stateTaxesFees);
  const zeroPremium = adjustedEarnedPremium <= 0;

  let rawMlrPct = 0;
  if (zeroPremium) {
    flag(compliance_flags, 'MLR_ZERO_PREMIUM');
  } else {
    rawMlrPct = r2((adjustedIncurredClaims / adjustedEarnedPremium) * 100);
  }

  // 158.220(b) / 158.231(a): one aggregation over the reporting year plus prior
  // years that are included in the average (prior-year MLR and premium given).
  // Prior-year MLR inputs are pre-adjustment figures; the prior year's claims
  // are its MLR times its own adjusted earned premium (158.221 applied per year
  // to build the aggregate numerator).
  const years = [];
  if (!zeroPremium) {
    years.push({
      lifeYears: memberLifeYears,
      lifeYearsKnown: true,
      premium: adjustedEarnedPremium,
      claims: adjustedIncurredClaims,
    });
    if (priorYear1AdjustedMlrPct !== null && priorYear1EarnedPremium > 0) {
      years.push({
        lifeYears: priorYear1LifeYears !== null ? priorYear1LifeYears : 0,
        lifeYearsKnown: priorYear1LifeYears !== null,
        premium: priorYear1EarnedPremium,
        claims: r2((priorYear1AdjustedMlrPct / 100) * priorYear1EarnedPremium),
      });
    }
    if (priorYear2AdjustedMlrPct !== null && priorYear2EarnedPremium > 0) {
      years.push({
        lifeYears: priorYear2LifeYears !== null ? priorYear2LifeYears : 0,
        lifeYearsKnown: priorYear2LifeYears !== null,
        premium: priorYear2EarnedPremium,
        claims: r2((priorYear2AdjustedMlrPct / 100) * priorYear2EarnedPremium),
      });
    }
  }

  let aggregateLifeYears = null;
  let aggregateRawMlrPct = null;
  let aggregateEarnedPremium = 0;
  let aggregateIncurredClaims = 0;
  for (const y of years) {
    aggregateLifeYears = (aggregateLifeYears === null ? 0 : aggregateLifeYears) + y.lifeYears;
    aggregateEarnedPremium += y.premium;
    aggregateIncurredClaims += y.claims;
  }
  if (aggregateLifeYears === null) aggregateLifeYears = 0;
  if (aggregateEarnedPremium > 0) {
    aggregateRawMlrPct = r4((aggregateIncurredClaims / aggregateEarnedPremium) * 100);
  }

  const credibilityTier = zeroPremium ? 'indeterminate' : credibilityTierFor(aggregateLifeYears);

  // 158.211(a): a State higher standard is substituted; a supplied value that is
  // not higher than the 158.210 figure is ignored and flagged.
  let thresholdPct = THRESHOLD_PCT[market];
  let thresholdBasis = 'federal';
  if (stateMlrStandardPct !== null && stateMlrStandardPct > thresholdPct) {
    thresholdPct = stateMlrStandardPct;
    thresholdBasis = 'state_higher';
  } else if (stateMlrStandardPct !== null) {
    flag(compliance_flags, 'MLR_STATE_STANDARD_NOT_HIGHER_IGNORED');
  }

  // 158.232(a)-(d): Table 1 base factor x Table 2 deductible factor, zero when
  // 158.232(d) is met. Preliminary MLRs (158.232(f)) default per year to that
  // year's own pre-adjustment single-year MLR, flagged.
  let baseCredibilityFactorPctValue = null;
  let deductibleFactorValue = null;
  let deductibleFactorBasis = null;
  let credibilityAdjustmentZeroed = null;
  let credibilityAdjustmentPct = 0;
  if (!zeroPremium && credibilityTier === 'partially_credible') {
    baseCredibilityFactorPctValue = baseCredibilityFactorPct(aggregateLifeYears);
    if (averageDeductible === null) {
      deductibleFactorValue = 1;
      deductibleFactorBasis = 'elected_1.0';
    } else {
      deductibleFactorValue = deductibleFactorFor(averageDeductible);
      deductibleFactorBasis = 'table_2';
    }
    credibilityAdjustmentPct = baseCredibilityFactorPctValue * deductibleFactorValue;
    credibilityAdjustmentZeroed = true;
    for (let i = 0; i < years.length; i++) {
      const y = years[i];
      let prelim;
      if (i === 0) prelim = preliminaryMlrPct !== null ? preliminaryMlrPct : (y.claims / y.premium) * 100;
      else if (i === 1) prelim = priorYear1PreliminaryMlrPct !== null ? priorYear1PreliminaryMlrPct : priorYear1AdjustedMlrPct;
      else prelim = priorYear2PreliminaryMlrPct !== null ? priorYear2PreliminaryMlrPct : priorYear2AdjustedMlrPct;
      if (!y.lifeYearsKnown || y.lifeYears < NON_CREDIBLE_MAX_LIFE_YEARS || prelim >= thresholdPct) {
        credibilityAdjustmentZeroed = false;
      }
    }
    if (preliminaryMlrPct === null) flag(compliance_flags, 'MLR_PRELIMINARY_MLR_ASSUMED_EQUAL_RAW');
    if (years.length > 1 && priorYear1AdjustedMlrPct !== null && priorYear1EarnedPremium > 0) {
      if (priorYear1LifeYears === null) flag(compliance_flags, 'MLR_PRIOR_LIFE_YEARS_MISSING');
      if (priorYear1PreliminaryMlrPct === null) flag(compliance_flags, 'MLR_PRELIMINARY_MLR_ASSUMED_EQUAL_RAW');
    }
    if (years.length > 2 && priorYear2AdjustedMlrPct !== null && priorYear2EarnedPremium > 0) {
      if (priorYear2LifeYears === null) flag(compliance_flags, 'MLR_PRIOR_LIFE_YEARS_MISSING');
      if (priorYear2PreliminaryMlrPct === null) flag(compliance_flags, 'MLR_PRELIMINARY_MLR_ASSUMED_EQUAL_RAW');
    }
    if (credibilityAdjustmentZeroed) credibilityAdjustmentPct = 0;
  }

  let currentYearAdjustedMlrPct = null;
  let threeYrAverageMlrPct = null;
  let yearsIncludedInAverage = 0;
  let rebateOwed = false;
  let rebatePctPoints = 0;
  let rebateAmount = 0;
  let deMinimis = false;
  let deMinimisThresholdUsd = null;
  let rebatePerRecipient = null;
  let unpaidDeMinimisRebate = null;

  if (zeroPremium) {
    // no computable MLR -- nothing further to derive.
  } else if (credibilityTier === 'non_credible') {
    flag(compliance_flags, 'MLR_NON_CREDIBLE_DEFAULT_COMPLIANT');
  } else {
    // 158.221(a): one adjustment on the aggregate, MLR rounded to three
    // decimals of the ratio (reported as one decimal of percent).
    yearsIncludedInAverage = years.length;
    const aggregateRatio = aggregateIncurredClaims / aggregateEarnedPremium;
    const regulatoryMlrFraction = r3(aggregateRatio + credibilityAdjustmentPct / 100);
    threeYrAverageMlrPct = Math.round(regulatoryMlrFraction * 1000) / 10;
    currentYearAdjustedMlrPct = Math.round(r3((adjustedIncurredClaims / adjustedEarnedPremium)) * 1000) / 10;

    if (regulatoryMlrFraction * 100 < thresholdPct) {
      rebatePctPoints = r2(thresholdPct - regulatoryMlrFraction * 100);
      rebateAmount = r2((thresholdPct / 100 - regulatoryMlrFraction) * adjustedEarnedPremium);
      rebateOwed = rebateAmount > 0;
    }

    if (rebateOwed) {
      flag(compliance_flags, 'MLR_BELOW_THRESHOLD_REBATE_OWED');
      // 158.243(a): $5 individual / group-to-subscriber, $20 group-to-policyholder.
      deMinimisThresholdUsd = groupRebateRecipient === 'subscriber'
        ? 5
        : DE_MINIMIS_USD[market];
      // 158.243 tested per group policy (policyholder path) or per subscriber;
      // absent a recipient count the subscriber and individual paths use the
      // even-premium life-year proxy, flagged; the group policyholder path is
      // indeterminate (flagged), never proxied.
      let perRecipient = null;
      if (rebateRecipientCount !== null && rebateRecipientCount > 0) {
        perRecipient = rebateAmount / rebateRecipientCount;
      } else if (market !== 'individual' && groupRebateRecipient === 'policyholder') {
        // 158.243(a)(1): the $20 test is per group policy. A life-year count is a
        // subscriber-scale denominator and would over-suppress the rebate, so with
        // no policyholder count the test is indeterminate: no per-recipient figure,
        // no de minimis finding, flagged.
        flag(compliance_flags, 'MLR_DE_MINIMIS_RECIPIENT_COUNT_MISSING');
        flag(compliance_flags, 'MLR_DE_MINIMIS_INDETERMINATE_POLICYHOLDER_COUNT_MISSING');
      } else {
        perRecipient = memberLifeYears > 0 ? rebateAmount / memberLifeYears : rebateAmount;
        flag(compliance_flags, 'MLR_DE_MINIMIS_RECIPIENT_COUNT_MISSING');
      }
      if (perRecipient !== null) {
        rebatePerRecipient = r4(perRecipient);
        if (perRecipient < deMinimisThresholdUsd) {
          deMinimis = true;
          unpaidDeMinimisRebate = rebateAmount;
          flag(compliance_flags, 'MLR_DE_MINIMIS_NO_PAYMENT');
          flag(compliance_flags, 'MLR_DE_MINIMIS_UNPAID_REDISTRIBUTION_REQUIRED');
        }
      }
    }
  }

  const output_payload = {
    market,
    reporting_year: reportingYear,
    constants_version: String(reportingYear || 'unspecified'),
    adjusted_incurred_claims: adjustedIncurredClaims,
    adjusted_earned_premium: adjustedEarnedPremium,
    raw_mlr_pct: rawMlrPct,
    member_life_years: memberLifeYears,
    aggregate_life_years: aggregateLifeYears,
    aggregate_raw_mlr_pct: aggregateRawMlrPct,
    credibility_tier: credibilityTier,
    credibility_adjustment_pct_points: r4(credibilityAdjustmentPct),
    base_credibility_factor_pct: baseCredibilityFactorPctValue === null ? null : r4(baseCredibilityFactorPctValue),
    deductible_factor: deductibleFactorValue === null ? null : r4(deductibleFactorValue),
    deductible_factor_basis: deductibleFactorBasis,
    credibility_adjustment_zeroed: credibilityAdjustmentZeroed,
    current_year_adjusted_mlr_pct: currentYearAdjustedMlrPct,
    three_yr_average_mlr_pct: threeYrAverageMlrPct,
    years_included_in_average: yearsIncludedInAverage,
    threshold_pct: thresholdPct,
    threshold_basis: thresholdBasis,
    rebate_owed: rebateOwed,
    rebate_pct_points: rebatePctPoints,
    rebate_amount: rebateAmount,
    de_minimis: deMinimis,
    de_minimis_threshold_usd: deMinimisThresholdUsd,
    rebate_per_recipient: rebatePerRecipient,
    unpaid_de_minimis_rebate: unpaidDeMinimisRebate,
    regulatory_basis: '45 CFR 158 (ACA Medical Loss Ratio rule): numerator/denominator 158.140-158.162, 3-year aggregation 158.220(b), credibility on aggregate life-years 158.230-158.231, credibility adjustment 158.232 (Tables 1 and 2, zero adjustment under 158.232(d)), MLR rounding 158.221(a), rebate calculation 158.240, de minimis 158.243, State higher standard 158.211(a).',
    note: 'Credibility is judged on 3-year aggregate life-years; the adjustment is the Table 1 base factor times the Table 2 deductible factor, zero when every year in the aggregation has at least 1,000 life-years and a preliminary MLR below the applicable standard (158.232(d)); it is added once to the 3-year aggregate MLR, rounded to three decimals (158.221(a)(2)). De minimis is tested on the average rebate per group policy (policyholder path) or per subscriber; absent a recipient count the even-premium life-year proxy is used on the individual and subscriber paths, and the group policyholder path is left indeterminate and flagged. Not modelled: risk adjustment, risk corridors and reinsurance placement, the 158.240(d) rebate liability limit, the student and merged markets, a Secretary-adjusted standard, and per-enrollee redistribution of unpaid de minimis rebates. Prior-year MLR inputs are pre-adjustment figures.',
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: hash,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    compute_mode: 'server',
    compute_proof_ready: 'deferred',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
