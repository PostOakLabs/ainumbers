import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-338-compute-federal-withholding';
const TOOL_VERSION = '1.1.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_federal_withholding',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Federal income tax withholding, percentage method, per IRS Publication 15-T
// Worksheet 1A "Employer's Withholding Worksheet for Percentage Method Tables
// for Automated Payroll Systems," applied to a 2020-or-later Form W-4.
//
// YEAR-KEYED AND FAIL-CLOSED. `tax_year` is a REQUIRED string input; the
// bracket schedules are selected from PARAMS[tax_year]. An absent or
// unsupported year returns error `unsupported_or_missing_tax_year` and
// computes nothing -- it never silently falls back to a default edition.
// This replaces the v1.0.0 design, which had NO year input and hard-coded a
// single edition, so a 2026 payroll was computed with 2025 constants.
//
// FEDERAL ONLY. NOT TAX ADVICE. State and local withholding are out of scope.
// The Form W-4 Step 2 multiple-jobs CHECKBOX withholding tables (a separate,
// lower-threshold schedule) are NOT implemented -- this kernel always applies
// the STANDARD Withholding Rate Schedules and the box-not-checked line-1g
// backout amount, matching an employee who has NOT checked the Step 2 box.
// See `compliance_flags` for an explicit marker.
//
// Bracket tables + pay-period counts below are inlined from the shipped,
// versioned, digest-pinned datasets (CURATED-DATASET CONVENTION; kernels may
// only import `_hash.mjs`, never JSON, so the tables are duplicated here
// verbatim -- keep byte-identical to the canonical copies):
//   data/reference/irs-pub15t-2025-percentage-method.json
//   data/reference/irs-pub15t-2026-percentage-method.json
// The 2027 row is entered from Publication 15-T (2027) directly; no 2027
// dataset file exists yet.
//
// Pure ECMA-262 arithmetic only -- no Math.pow, no Date.now/new Date(), no
// Math.random, no Intl/.toLocaleString. Dollar values are cent-rounded (r2) at
// each worksheet line (1c, 1e, 1h, 1i, 2e, 2g, 2h, 3b, 3c, 4b); the rounded
// 2h and 3b values are also reused in line 3c, so the emitted tentative and
// credit fields feed the final amount. Pub 15-T fixes no intermediate
// precision, so per-line cent rounding is this kernel's stated convention. The
// bracket table values are already 2-decimal-clean.

const FILING_STATUSES = ['single_or_mfs', 'married_filing_jointly', 'head_of_household'];

// Number of pay periods in a year, Publication 15-T Table 3. Identical across
// the 2025, 2026 and 2027 editions, so it is edition-independent, not year-keyed.
const PAY_PERIODS_PER_YEAR = {
  daily: 260, weekly: 52, biweekly: 26, semimonthly: 24, monthly: 12, quarterly: 4, semiannually: 2,
};

const PARAMS = {
  '2025': {
    // Publication 15-T (2025), Section 4, STANDARD Withholding Rate Schedules, ANNUAL.
    annual_brackets: {
      single_or_mfs: [
        { at_least: 0,      less_than: 6400,   base_tax: 0,         rate: 0.00 },
        { at_least: 6400,   less_than: 18325,  base_tax: 0,         rate: 0.10 },
        { at_least: 18325,  less_than: 54875,  base_tax: 1192.50,   rate: 0.12 },
        { at_least: 54875,  less_than: 109750, base_tax: 5578.50,   rate: 0.22 },
        { at_least: 109750, less_than: 203700, base_tax: 17651.00,  rate: 0.24 },
        { at_least: 203700, less_than: 256925, base_tax: 40199.00,  rate: 0.32 },
        { at_least: 256925, less_than: 632750, base_tax: 57231.00,  rate: 0.35 },
        { at_least: 632750, less_than: null,   base_tax: 188769.75, rate: 0.37 },
      ],
      married_filing_jointly: [
        { at_least: 0,      less_than: 17100,  base_tax: 0,         rate: 0.00 },
        { at_least: 17100,  less_than: 40950,  base_tax: 0,         rate: 0.10 },
        { at_least: 40950,  less_than: 114050, base_tax: 2385.00,   rate: 0.12 },
        { at_least: 114050, less_than: 223800, base_tax: 11157.00,  rate: 0.22 },
        { at_least: 223800, less_than: 411700, base_tax: 35302.00,  rate: 0.24 },
        { at_least: 411700, less_than: 518150, base_tax: 80398.00,  rate: 0.32 },
        { at_least: 518150, less_than: 768700, base_tax: 114462.00, rate: 0.35 },
        { at_least: 768700, less_than: null,   base_tax: 202154.50, rate: 0.37 },
      ],
      head_of_household: [
        { at_least: 0,      less_than: 13900,  base_tax: 0,         rate: 0.00 },
        { at_least: 13900,  less_than: 30900,  base_tax: 0,         rate: 0.10 },
        { at_least: 30900,  less_than: 78750,  base_tax: 1700.00,   rate: 0.12 },
        { at_least: 78750,  less_than: 117250, base_tax: 7442.00,   rate: 0.22 },
        { at_least: 117250, less_than: 211200, base_tax: 15912.00,  rate: 0.24 },
        { at_least: 211200, less_than: 264400, base_tax: 38460.00,  rate: 0.32 },
        { at_least: 264400, less_than: 640250, base_tax: 55484.00,  rate: 0.35 },
        { at_least: 640250, less_than: null,   base_tax: 187031.50, rate: 0.37 },
      ],
    },
    // Worksheet 1A line 1g, box-not-checked amounts.
    multiple_jobs_backout_amount: {
      married_filing_jointly: 12900, single_or_mfs: 8600, head_of_household: 8600,
    },
    regulatory_basis: 'IRS Publication 15-T (2025), Section 4, Percentage Method Tables for Automated Payroll Systems; Worksheet 1A.',
  },
  '2026': {
    // Publication 15-T (2026), Section 1, "2026 Percentage Method Tables for
    // Automated Payroll Systems and Withholding on Periodic Payments of
    // Pensions and Annuities", STANDARD Withholding Rate Schedules, ANNUAL.
    annual_brackets: {
      single_or_mfs: [
        { at_least: 0,      less_than: 7500,   base_tax: 0,         rate: 0.00 },
        { at_least: 7500,   less_than: 19900,  base_tax: 0,         rate: 0.10 },
        { at_least: 19900,  less_than: 57900,  base_tax: 1240.00,   rate: 0.12 },
        { at_least: 57900,  less_than: 113200, base_tax: 5800.00,   rate: 0.22 },
        { at_least: 113200, less_than: 209275, base_tax: 17966.00,  rate: 0.24 },
        { at_least: 209275, less_than: 263725, base_tax: 41024.00,  rate: 0.32 },
        { at_least: 263725, less_than: 648100, base_tax: 58448.00,  rate: 0.35 },
        { at_least: 648100, less_than: null,   base_tax: 192979.25, rate: 0.37 },
      ],
      married_filing_jointly: [
        { at_least: 0,      less_than: 19300,  base_tax: 0,         rate: 0.00 },
        { at_least: 19300,  less_than: 44100,  base_tax: 0,         rate: 0.10 },
        { at_least: 44100,  less_than: 120100, base_tax: 2480.00,   rate: 0.12 },
        { at_least: 120100, less_than: 230700, base_tax: 11600.00,  rate: 0.22 },
        { at_least: 230700, less_than: 422850, base_tax: 35932.00,  rate: 0.24 },
        { at_least: 422850, less_than: 531750, base_tax: 82048.00,  rate: 0.32 },
        { at_least: 531750, less_than: 788000, base_tax: 116896.00, rate: 0.35 },
        { at_least: 788000, less_than: null,   base_tax: 206583.50, rate: 0.37 },
      ],
      head_of_household: [
        { at_least: 0,      less_than: 15550,  base_tax: 0,         rate: 0.00 },
        { at_least: 15550,  less_than: 33250,  base_tax: 0,         rate: 0.10 },
        { at_least: 33250,  less_than: 83000,  base_tax: 1770.00,   rate: 0.12 },
        { at_least: 83000,  less_than: 121250, base_tax: 7740.00,   rate: 0.22 },
        { at_least: 121250, less_than: 217300, base_tax: 16155.00,  rate: 0.24 },
        { at_least: 217300, less_than: 271750, base_tax: 39207.00,  rate: 0.32 },
        { at_least: 271750, less_than: 656150, base_tax: 56631.00,  rate: 0.35 },
        { at_least: 656150, less_than: null,   base_tax: 191171.00, rate: 0.37 },
      ],
    },
    // Worksheet 1A line 1g, box-not-checked amounts. Unchanged from 2025.
    multiple_jobs_backout_amount: {
      married_filing_jointly: 12900, single_or_mfs: 8600, head_of_household: 8600,
    },
    regulatory_basis: 'IRS Publication 15-T (2026), Section 1, Percentage Method Tables for Automated Payroll Systems and Withholding on Periodic Payments of Pensions and Annuities; Worksheet 1A.',
  },
  '2027': {
    // Publication 15-T (2027), Section 1, "2027 Percentage Method Tables for
    // Automated Payroll Systems and Withholding on Periodic Payments of
    // Pensions and Annuities", STANDARD Withholding Rate Schedules, ANNUAL.
    annual_brackets: {
      single_or_mfs: [
        { at_least: 0,      less_than: 8000,   base_tax: 0,         rate: 0.00 },
        { at_least: 8000,   less_than: 20800,  base_tax: 0,         rate: 0.10 },
        { at_least: 20800,  less_than: 60025,  base_tax: 1280.00,   rate: 0.12 },
        { at_least: 60025,  less_than: 117125, base_tax: 5987.00,   rate: 0.22 },
        { at_least: 117125, less_than: 216325, base_tax: 18549.00,  rate: 0.24 },
        { at_least: 216325, less_than: 272550, base_tax: 42357.00,  rate: 0.32 },
        { at_least: 272550, less_than: 669375, base_tax: 60349.00,  rate: 0.35 },
        { at_least: 669375, less_than: null,   base_tax: 199237.75, rate: 0.37 },
      ],
      married_filing_jointly: [
        { at_least: 0,      less_than: 20300,  base_tax: 0,         rate: 0.00 },
        { at_least: 20300,  less_than: 45900,  base_tax: 0,         rate: 0.10 },
        { at_least: 45900,  less_than: 124350, base_tax: 2560.00,   rate: 0.12 },
        { at_least: 124350, less_than: 238550, base_tax: 11974.00,  rate: 0.22 },
        { at_least: 238550, less_than: 436950, base_tax: 37098.00,  rate: 0.24 },
        { at_least: 436950, less_than: 549400, base_tax: 84714.00,  rate: 0.32 },
        { at_least: 549400, less_than: 813950, base_tax: 120698.00, rate: 0.35 },
        { at_least: 813950, less_than: null,   base_tax: 213290.50, rate: 0.37 },
      ],
      head_of_household: [
        { at_least: 0,      less_than: 16325,  base_tax: 0,         rate: 0.00 },
        { at_least: 16325,  less_than: 34575,  base_tax: 0,         rate: 0.10 },
        { at_least: 34575,  less_than: 85975,  base_tax: 1825.00,   rate: 0.12 },
        { at_least: 85975,  less_than: 125425, base_tax: 7993.00,   rate: 0.22 },
        { at_least: 125425, less_than: 224625, base_tax: 16672.00,  rate: 0.24 },
        { at_least: 224625, less_than: 280875, base_tax: 40480.00,  rate: 0.32 },
        { at_least: 280875, less_than: 677675, base_tax: 58480.00,  rate: 0.35 },
        { at_least: 677675, less_than: null,   base_tax: 197360.00, rate: 0.37 },
      ],
    },
    // Worksheet 1A line 1g, box-not-checked amounts. Same amounts as the 2026
    // edition (Pub 15-T (2027): $12,900 married filing jointly, $8,600 otherwise).
    multiple_jobs_backout_amount: {
      married_filing_jointly: 12900, single_or_mfs: 8600, head_of_household: 8600,
    },
    regulatory_basis: 'IRS Publication 15-T (2027), Section 1, Percentage Method Tables for Automated Payroll Systems and Withholding on Periodic Payments of Pensions and Annuities; Worksheet 1A.',
  },
};

const SUPPORTED_TAX_YEARS = Object.keys(PARAMS);

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }
function r2(v) { return Number.isFinite(v) ? Math.round(v * 100) / 100 : 0; }

function bracketFor(rows, annualWageAmount) {
  for (const row of rows) {
    if (annualWageAmount >= row.at_least && (row.less_than === null || annualWageAmount < row.less_than)) {
      return row;
    }
  }
  return rows[rows.length - 1];
}

export function compute(pp) {
  pp = pp || {};

  // Year key first: an absent or unsupported tax_year computes NOTHING.
  // Own-key test: "constructor", "__proto__" and the like are refused, never looked up.
  const taxYear = typeof pp.tax_year === 'string' && Object.prototype.hasOwnProperty.call(PARAMS, pp.tax_year) ? pp.tax_year : null;
  if (!taxYear) {
    return {
      output_payload: {
        tax_year: null,
        federal_withholding_per_period: null,
        pay_frequency: null,
        periods_per_year: null,
        filing_status: null,
        adjusted_annual_wage_amount: null,
        bracket_at_least: null,
        bracket_rate: null,
        tentative_annual_withholding: null,
        tentative_withholding_this_period: null,
        step3_credit_this_period: null,
        step4c_extra_withholding_per_period: null,
        constants_version: null,
        supported_tax_years: SUPPORTED_TAX_YEARS,
        regulatory_basis: null,
        error: 'unsupported_or_missing_tax_year',
        note: 'tax_year is a required input and must be one of the supported editions. No withholding was computed; this kernel does not fall back to a default edition.',
      },
      compliance_flags: ['FEDERAL_WITHHOLDING_TAX_YEAR_NOT_SUPPORTED', 'FEDERAL_ONLY_NOT_TAX_ADVICE'],
    };
  }

  const params = PARAMS[taxYear];

  const grossWagesPerPeriod = Math.max(0, safeNum(pp.gross_wages_per_period, 0));
  const payFrequency = Object.prototype.hasOwnProperty.call(PAY_PERIODS_PER_YEAR, pp.pay_frequency) ? pp.pay_frequency : 'biweekly';
  const filingStatus = FILING_STATUSES.includes(pp.filing_status) ? pp.filing_status : 'single_or_mfs';
  const step3DependentsCreditAnnual = Math.max(0, safeNum(pp.step3_dependents_credit_annual, 0));
  const step4aOtherIncomeAnnual = Math.max(0, safeNum(pp.step4a_other_income_annual, 0));
  const step4bDeductionsAnnual = Math.max(0, safeNum(pp.step4b_deductions_annual, 0));
  const step4cExtraWithholdingPerPeriod = Math.max(0, safeNum(pp.step4c_extra_withholding_per_period, 0));

  const compliance_flags = ['MULTIPLE_JOBS_CHECKBOX_NOT_SUPPORTED_V1', 'FEDERAL_ONLY_NOT_TAX_ADVICE'];

  const periodsPerYear = PAY_PERIODS_PER_YEAR[payFrequency];

  // Worksheet 1A, Step 1: Adjust the employee's payment amount.
  const line1c = r2(grossWagesPerPeriod * periodsPerYear);
  const line1e = r2(line1c + step4aOtherIncomeAnnual);
  const backoutAmount = params.multiple_jobs_backout_amount[filingStatus];
  const line1h = r2(step4bDeductionsAnnual + backoutAmount);
  const adjustedAnnualWageAmount = Math.max(0, r2(line1e - line1h));

  // Worksheet 1A, Step 2: Figure the Tentative Withholding Amount.
  const bracket = bracketFor(params.annual_brackets[filingStatus], adjustedAnnualWageAmount);
  const excessOverBracketFloor = r2(adjustedAnnualWageAmount - bracket.at_least);
  const tentativeAnnualWithholding = r2(bracket.base_tax + excessOverBracketFloor * bracket.rate);
  const tentativeWithholdingThisPeriod = r2(tentativeAnnualWithholding / periodsPerYear);

  // Worksheet 1A, Step 3: Account for tax credits.
  const line3b = r2(step3DependentsCreditAnnual / periodsPerYear);
  const line3c = Math.max(0, r2(tentativeWithholdingThisPeriod - line3b));

  // Worksheet 1A, Step 4: Figure the final amount to withhold.
  const federalWithholdingPerPeriod = r2(line3c + step4cExtraWithholdingPerPeriod);

  if (grossWagesPerPeriod <= 0) compliance_flags.push('WITHHOLDING_ZERO_WAGES');
  if (bracket.rate >= 0.37) compliance_flags.push('TOP_MARGINAL_BRACKET');

  const output_payload = {
    tax_year: taxYear,
    federal_withholding_per_period: federalWithholdingPerPeriod,
    pay_frequency: payFrequency,
    periods_per_year: periodsPerYear,
    filing_status: filingStatus,
    adjusted_annual_wage_amount: adjustedAnnualWageAmount,
    bracket_at_least: bracket.at_least,
    bracket_rate: bracket.rate,
    tentative_annual_withholding: tentativeAnnualWithholding,
    tentative_withholding_this_period: tentativeWithholdingThisPeriod,
    step3_credit_this_period: line3b,
    step4c_extra_withholding_per_period: step4cExtraWithholdingPerPeriod,
    constants_version: taxYear,
    supported_tax_years: SUPPORTED_TAX_YEARS,
    regulatory_basis: params.regulatory_basis,
    error: null,
    note: 'STANDARD Withholding Rate Schedules only (Form W-4 Step 2 multiple-jobs checkbox not supported). Federal withholding only; not tax advice; state and local withholding out of scope.',
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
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
