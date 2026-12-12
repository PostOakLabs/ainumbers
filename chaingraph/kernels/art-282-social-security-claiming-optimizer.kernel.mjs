import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-282-social-security-claiming-optimizer';
const TOOL_VERSION = '1.1.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'optimize_social_security_claim_age',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Social Security claiming-age decision support (Social Security Act Sec.202/216(l)).
// Inputs are USER-SUPPLIED off the claimant's own SSA statement --
// no SSA API, no PII stored. Computes: Full Retirement Age (FRA) by birth year;
// early-claim reduction (5/9 of 1% per month for the first 36 months before FRA, 5/12
// of 1% per month beyond that -- Sec.202(q)); delayed retirement credit (2/3 of 1% per
// month, i.e. 8%/year, for months worked past FRA up to age 70 -- Sec.202(w));
// earnings-test withholding below FRA (annual exempt amount, defaulted and
// user-overridable, $1-for-$2 withholding above it -- Sec.203(f)); lifetime PV at 62, FRA, 70,
// and the user's chosen claim age (annuity-style PV loop, portable +-*'/ only, no
// engine transcendentals); and the 62-vs-70 undiscounted break-even age. Pure
// arithmetic, NaN-safe, zero network, zero PII (no SSN/name ever accepted).
//
// EARNINGS-TEST EXEMPT AMOUNT, KEYED BY EARNINGS YEAR. The lower annual exempt
// amount (claimants who attain normal retirement age AFTER the earnings year)
// is looked up in the table below by `claimant.earningsYear`; an omitted year
// means 2026. A year that is given but not in the table is REFUSED by name
// (earnings_year_not_in_table) -- never extrapolated, never silently mapped to
// another year. 2026: $24,480 (SSA Exempt Amounts Under the Earnings Test,
// retrieved 2026-08-23). 2027: $25,560 ($2,130 a month), 91 FR 67380 (FR Doc.
// 2026-21796, 2026-10-26). v1.0.0 shipped $23,400 -- the 2025 amount carrying a
// 2026 label.
//
// `claimant.earningsTestAnnualLimit` still OVERRIDES the table (the supplied
// figure is used and labelled user_supplied), so a claimant can supply the
// figure from their own SSA statement.
// Only the $1-for-$2 withholding below FRA is modeled (Sec.203(f)). The
// higher exempt amount and $1-for-$3 rate of the year the claimant attains NRA
// are out of scope here and are NOT modeled; an override does not add them.
const SS_EARNINGS_TEST_LOWER_LIMIT_BY_YEAR = {
  2026: 24480,
  2027: 25560,
};
const SS_EARNINGS_TEST_DEFAULT_YEAR = 2026;

function fraYears(birthYear) {
  const y = Number.isFinite(Number(birthYear)) ? Number(birthYear) : 1960;
  if (y <= 1937) return 65;
  if (y >= 1943 && y <= 1954) return 66;
  if (y >= 1960) return 67;
  if (y >= 1955 && y <= 1959) {
    // FRA rises 2 months per birth year from 66 (1954) to 67 (1960)
    return 66 + (y - 1954) * (2 / 12);
  }
  // 1938-1942: FRA rises 2 months per birth year from 65 to 66
  return 65 + (y - 1937) * (2 / 12);
}

function monthlyFactor(claimAgeYears, fraYearsVal) {
  const claimMonths = Math.round(claimAgeYears * 12);
  const fraMonths = Math.round(fraYearsVal * 12);
  const diff = claimMonths - fraMonths;
  if (diff === 0) return 1;
  if (diff < 0) {
    const early = -diff;
    const first36 = early < 36 ? early : 36;
    const rest = early > 36 ? early - 36 : 0;
    const reduction = first36 * (5 / 9 / 100) + rest * (5 / 12 / 100);
    return 1 - reduction;
  }
  const delayedMonths = diff;
  return 1 + delayedMonths * (2 / 3 / 100);
}

function pvOfAnnuity(annualAmount, years, discountRatePct) {
  const r = discountRatePct / 100;
  let pv = 0;
  let discountFactor = 1;
  for (let t = 0; t < years; t++) {
    pv += annualAmount / discountFactor;
    discountFactor *= (1 + r);
  }
  return pv;
}

export function compute(pp) {
  const { claimant = {} } = pp;
  const g = (v, d = 0) => Number.isFinite(Number(v)) ? Number(v) : d;

  const birthYear = g(claimant.birthYear, 1960);
  const pia = g(claimant.pia, 0);
  const claimAge = Math.min(70, Math.max(62, g(claimant.claimAge, 67)));
  const earningsIfWorking = g(claimant.earningsIfWorking, 0);
  const discountRatePct = g(claimant.discountRatePct, 3);
  const longevityAge = Math.min(110, Math.max(claimAge + 1, g(claimant.longevityAge, 85)));
  // User-supplied exempt amount wins over the pinned default; a non-finite or
  // negative entry falls back to the default rather than producing a negative
  // withholding threshold.
  const suppliedLimit = g(claimant.earningsTestAnnualLimit, -1);
  const yearGiven = claimant.earningsYear !== undefined && claimant.earningsYear !== null;
  const earningsYear = yearGiven ? Number(claimant.earningsYear) : SS_EARNINGS_TEST_DEFAULT_YEAR;
  const tableHit = Number.isInteger(earningsYear)
    && Object.prototype.hasOwnProperty.call(SS_EARNINGS_TEST_LOWER_LIMIT_BY_YEAR, String(earningsYear));
  if (suppliedLimit < 0 && !tableHit) {
    return {
      output_payload: {
        refusal: 'earnings_year_not_in_table',
        requestedEarningsYear: yearGiven ? claimant.earningsYear : null,
        supportedEarningsYears: Object.keys(SS_EARNINGS_TEST_LOWER_LIMIT_BY_YEAR).map(Number),
      },
      compliance_flags: ['SS_EARNINGS_YEAR_NOT_SUPPORTED'],
    };
  }
  const earningsTestAnnualLimit = suppliedLimit >= 0 ? suppliedLimit : SS_EARNINGS_TEST_LOWER_LIMIT_BY_YEAR[earningsYear];
  const earningsTestLimitSource = suppliedLimit >= 0 ? 'user_supplied' : 'year_table_' + earningsYear;

  const fra = fraYears(birthYear);

  const candidateAges = [62, fra, 70, claimAge];
  const candidates = candidateAges.map((age) => {
    const factor = monthlyFactor(age, fra);
    const monthlyBenefit = pia * factor;
    const years = Math.max(0, longevityAge - age);
    const withheld = age < fra
      ? Math.min(monthlyBenefit * 12, Math.max(0, earningsIfWorking - earningsTestAnnualLimit) / 2)
      : 0;
    const annualNet = monthlyBenefit * 12 - withheld;
    const lifetimePV = pvOfAnnuity(annualNet, years, discountRatePct);
    return { age, monthlyBenefit, annualNet, lifetimePV };
  });

  let best = candidates[0];
  for (const c of candidates) if (c.lifetimePV > best.lifetimePV) best = c;
  const recommendedClaimAge = best.age;

  const c62 = candidates[0], c70 = candidates[2];
  let breakEvenAge = null;
  for (let age = 70; age <= 100; age++) {
    const cum62 = c62.annualNet * Math.max(0, age - 62);
    const cum70 = c70.annualNet * Math.max(0, age - 70);
    if (cum70 >= cum62) { breakEvenAge = age; break; }
  }

  const userChoice = candidates[3];
  const compliance_flags = ['SS_CLAIMING_AGE_MODELED'];
  if (userChoice.age < fra && earningsIfWorking > earningsTestAnnualLimit) compliance_flags.push('SS_EARNINGS_TEST_WITHHOLDING_APPLIES');
  if (recommendedClaimAge !== userChoice.age) compliance_flags.push('SS_ALTERNATE_CLAIM_AGE_HAS_HIGHER_PV');

  return {
    output_payload: {
      birthYear,
      fullRetirementAge: fra,
      pia,
      claimAge: userChoice.age,
      monthlyBenefitAtClaimAge: userChoice.monthlyBenefit,
      recommendedClaimAge,
      lifetimePV: userChoice.lifetimePV,
      breakEvenAge62vs70: breakEvenAge,
      earningsTestAnnualLimit,
      earningsTestLimitSource,
      earningsTestYear: earningsYear,
      longevityAge,
    },
    compliance_flags,
  };
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0', mandate_type: meta.mandate_type,
    tool_id: TOOL_ID, tool_version: TOOL_VERSION, generated_at: now ?? null,
    execution_hash: hash, chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp, output_payload, compliance_flags, compute_mode: 'server',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
