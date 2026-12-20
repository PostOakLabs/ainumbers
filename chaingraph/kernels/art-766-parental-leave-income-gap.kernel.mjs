// art-766-parental-leave-income-gap — port of ApexLogics Apex #131 "Parental Leave Income Gap
// Planner" (AL-138, tool_id 131-parental-leave-income-gap, v1.0.0) inline calculate()
// (Apex L329-399), landed from the APEXPORT-131 porting payload (bus ps,
// GRADES PASS-PENDING-XV 2026-10-18, Builder-verifies-at-land: 35/35 payload fixture
// vectors re-executed through compute() matching the stored outputs — 28 reproduce the
// Apex page exactly, 7 diverge by declared design — plus an independent 35/35 Apex-side
// re-execution against the re-fetched source page, APEX-PORT-131-LAND-1).
//
// Source bytes pinned in APEXPORT-131-REPORT.md (Apex page 34107 bytes,
// sha256 ddd140c288a9219c6873ad1c54fe724d271e81dfa4216014b1da4cc5a0ec3001,
// fetched 2026-10-13T19:57:11Z). Apex HTML line numbers cited below as "Apex L<n>".
// A 2026-10-20 re-fetch of the same URL (34712 bytes, sha256
// e46d43fe23e6161ced0b5eafb920ea245ed331614f29f15d2731827bf5341aff) differs only in
// prose/markup: re-running the page's own inline script on the re-fetched bytes
// reproduces all 35 payload Apex vectors exactly (builder re-derivation at land).
//
// Pure function: no Date, no clock, no randomness, no I/O. The Apex arithmetic reads
// NO clock (no Date/now in calculate(), L329-399; `new Date()` appears only in the AP2
// export envelope), so the computation is deterministic as-is and zkVM-promotable with
// NO as-of parameter (the APEXPORT-110B as-of pattern does not apply).
//
// GROUNDING / VINTAGE (see APEXPORT-131 payload CITES.md and DIFFERS.md D1-D11):
// - FMLA entitlement reference 12 workweeks is GROUNDED (CITES G0, the FMLA
//   entitlement clause named in node metadata regulatory_basis);
//   it appears in NO arithmetic on either side.
// - CORRECTED (ART766-PFL-CORRECTION-1): the earlier Apex 2025-vintage flat rates/caps were
//   wrong in 5 of 6 states. State benefits now follow each state's published formula and the
//   caps in force on 2026-01-01; every output carries ART766_PFL_SCHEDULE_2026_01_01.
// - The state-benefit haircut at half the entered tax rate (Apex L351) is UNGROUNDED
//   (CITES U2) — flagged ART766_PFL_PARTIALLY_TAXABLE_ASSUMPTION on every output.
// - The 1.05x no-windfall cap (Apex L374) is an Apex-authored modelling choice,
//   UNGROUNDED — flagged ART766_WINDFALL_CAP.
// - The falsy-default idiom of the Apex page (parseFloat(...) || default, L330-342) is
//   deliberately NOT reproduced: the kernel validates declared form domains and either
//   uses the explicit value or refuses by name (DIFFERS D10; boundary fixtures
//   BF-T1..BF-T7 pin all seven divergences).
//
// Reservation: art-766 reserved by APEX-PORT-ARTNUM-ALLOC-1 2026-10-18 for Apex #131;
// re-verified absent on fresh origin/main 674dd9556 before the first kernel byte
// (PR-ID-COLLISION-GATE-1).

import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-766-parental-leave-income-gap';
const TOOL_VERSION = '1.0.0';
const APEX_SOURCE = {
  al_id: 'AL-138',
  tool_id: '131-parental-leave-income-gap',
  display_number: '#131',
  page_url: 'https://apexlogics.org/tools/131-parental-leave-income-gap/',
  page_bytes: 34107,
  page_sha256: 'ddd140c288a9219c6873ad1c54fe724d271e81dfa4216014b1da4cc5a0ec3001',
  fetch_date: '2026-10-13',
};

// --- Named literals (Apex line refs are to the fetched page) ---------------

// Base salary is quoted per year; the week is the schedule atom (Apex L344).
export const WEEKS_PER_YEAR = 52; // exact by definition
// Apex month denominator, L346-347. NOTE: 52/12 = 4.3333...; Apex truncates to the
// literal 4.333. Reproduced verbatim for fixture parity (effect < 0.01%; DIFFERS D9).
export const WEEKS_PER_MONTH = 4.333; // Apex L346, L347, L382

// STATE PFL BENEFIT SCHEDULE, values in force on PFL_SCHEDULE_EFFECTIVE_DATE.
// CORRECTION (ART766-PFL-CORRECTION-1): the earlier "2025 vintage" table (flat rates
// ca .65 / wa .75 / co .90 / or .60 and caps 1620/1177/1055/1574/1292/1470) was wrong
// for 2025 in 5 of 6 states. Each state now follows its published benefit formula.
// The kernel has no date input, so every constant below is the value in force on
// 2026-01-01; mid-year and 2027 changes are NOT selected (named in the vintage flag).
export const PFL_SCHEDULE_EFFECTIVE_DATE = '2026-01-01';

// Weekly benefit caps in force on 2026-01-01.
export const STATE_CAPS_WEEKLY_2026 = Object.freeze({
  none: 0, // Apex L323 -> falsy -> STATE_CAP_FALLBACK via || (L350)
  ca: 1765, // EDD "Calculating PFL Benefit Payment Amounts": "up to a $1,765 maximum" (ca-pfl-formula-2026-12-19/edd-calculating-pfl-amounts.html l.2534)
  ny: 1228.53, // NY 2026 maximum (ny-pfl-2027 capture)
  nj: 1119, // NJDOL 2025-12-29: TDI/FLI maximum "increases to $1,119, from $1,081", effective 2026-01-01 (nj-2026-benefit-rates.html l.354, l.379)
  wa: 1647, // WA ESD: "the maximum paid leave benefit is $1,647" (wa-esd-2026-wage-release.html l.1032, l.1095); $1,727 applies to claims filed on/after 2027-01-01, not selected
  co: 1381.45, // CDLE bulletin 2025-06-24: max "will increase to $1,381.45" effective 2025-07-01 (cdle-bulletin l.352); $1,448.02 from 2026-07-01 not selected
  or: 1636.56, // OED 2026-05-29: Paid Leave Oregon max "$1,636.56 -> $1,692.16"; $1,692.16 only for benefit years beginning on/after 2026-06-28 (or-oed-2026-min-max.pdf p.1), not selected
  custom: 99999, // Apex L323
});

// State average weekly wage figures behind the formulas (kernel-fixed, no input).
export const WA_SAWW_2026 = 1830; // 90% of it = the $1,647 WA max (RCW 50A.15.020(6)(a)); ESD release: AWW "$1,830 in 2024" (l.1022)
export const CO_SAWW_2025_26 = 1534.94; // CDLE bulletin 2025-06-24 l.352 (2026-27 SAWW 1,608.91 not selected before 2026-07-01)
export const OR_SAWW_2024 = 1363.80; // OED 2026-05-29: "$1,363.80 in 2024"; 120% = $1,636.56 (ORS 657B.050(2)(a))

// Formula points (statute / agency text cited per row).
export const NY_RATE = 0.67; // NY PFL: "67% of their average weekly wage" (ny-pfl-2027.html l.236); 2026 cap 1228.53 = 2027 max 1,287.91 less the printed $59.38 increase
export const NJ_RATE = 0.85; // NJ FLI 85%: UNCHANGED from the earlier table (matched in the 2026-12-19 source check); the 85% figure is not printed in either NJ capture, so it is not re-sourced here
export const WA_LOW_RATE = 0.9; // RCW 50A.15.020(5)(a)/(b)(i)
export const WA_HIGH_RATE = 0.5; // RCW 50A.15.020(5)(b)(ii)
export const CO_LOW_RATE = 0.9; // FAMLI calculator: first half of SAWW replaced at 90%
export const CO_HIGH_RATE = 0.5; // FAMLI calculator: rest at 50%
export const OR_LOW_RATE = 1.0; // ORS 657B.050(1)(a)
export const OR_THRESHOLD_SHARE = 0.65; // ORS 657B.050(1): 65 percent of the average weekly wage
export const OR_HIGH_RATE = 0.5; // ORS 657B.050(1)(b)(B)

// California: EDD published 2026 tier table, keyed on weekly wages = highest base-period
// quarter / 13 (the page's weekly gross = salary / 52, so highest quarter = salary / 4 under
// level pay). Source lines: edd-calculating-pfl-amounts.html l.2523-2534. No 63%-of-SAWW
// derivation and no minimum are claimed (not in the capture).
export const CA_TIER1_QUARTER_MAX = 16279.90; // $722.50 to $16,279.90 -> 90% of weekly wages
export const CA_TIER2_QUARTER_MAX = 20931.30; // $16,279.91 to $20,931.30 -> flat $1,127
export const CA_TIER1_RATE = 0.9;
export const CA_TIER2_FLAT = 1127;
export const CA_TIER3_RATE = 0.7; // $20,931.31 or more -> 70% up to the $1,765 maximum

// Uncapped weekly benefit before the cap, from weekly gross wages (wg) and annual salary.
export function stateBenefitBeforeCap(program, wg, baseSalary) {
  switch (program) {
    case 'ca': {
      const quarter = baseSalary / 4; // = wg * 13
      if (quarter <= CA_TIER1_QUARTER_MAX) return wg * CA_TIER1_RATE;
      if (quarter <= CA_TIER2_QUARTER_MAX) return CA_TIER2_FLAT;
      return wg * CA_TIER3_RATE;
    }
    case 'ny': return wg * NY_RATE;
    case 'nj': return wg * NJ_RATE;
    case 'wa': {
      const half = WA_SAWW_2026 / 2;
      return wg <= half ? wg * WA_LOW_RATE : half * WA_LOW_RATE + (wg - half) * WA_HIGH_RATE;
    }
    case 'co': {
      const half = CO_SAWW_2025_26 / 2;
      return wg <= half ? wg * CO_LOW_RATE : half * CO_LOW_RATE + (wg - half) * CO_HIGH_RATE;
    }
    case 'or': {
      const th = OR_SAWW_2024 * OR_THRESHOLD_SHARE;
      return wg <= th ? wg * OR_LOW_RATE : th * OR_LOW_RATE + (wg - th) * OR_HIGH_RATE;
    }
    default: return 0;
  }
}

// Fallback cap when the table entry is falsy (Apex L350:
// `STATE_CAPS_WEEKLY[stateProgram] || 99999`). Only 'none' (0) takes it.
export const STATE_CAP_FALLBACK = 99999; // Apex L350

// "PFL often partially taxable": Apex haircuts the state benefit by half the entered
// effective tax rate (Apex L351). No source is cited on the page; CITES.md records it
// UNGROUNDED (U2). Flagged on every output.
export const PFL_TAXABLE_SHARE = 0.5; // Apex L351

// Standing disclosure stamps, declared once and attached to every non-refused output
// (FLAGS-COMPUTED-LINT-1: emitted as named constants, the computed class, not a literal
// array — a stamp attests the data vintage / declared assumption, it never attests
// computed work).
export const ART766_PFL_SCHEDULE_2026_01_01 = 'ART766_PFL_SCHEDULE_2026_01_01'; // state formulas and caps are the values in force on 2026-01-01; mid-2026 and 2027 changes are not selected (no date input)
export const ART766_PFL_PARTIALLY_TAXABLE_ASSUMPTION = 'ART766_PFL_PARTIALLY_TAXABLE_ASSUMPTION'; // L351 haircut is ungrounded (CITES U2)
export const ART766_WINDFALL_CAP = 'ART766_WINDFALL_CAP'; // L374 1.05 cap is a modelling choice, not a cited fact
export const ART766_STANDING_FLAGS = [ART766_PFL_SCHEDULE_2026_01_01, ART766_PFL_PARTIALLY_TAXABLE_ASSUMPTION, ART766_WINDFALL_CAP];

// "No windfall": employer pay + state PFL can never exceed 105% of net weekly pay in
// any week (Apex L374). Modelling choice, not a cited fact.
export const WINDFALL_CAP_MULT = 1.05; // Apex L374

// Recovery sentinel: written when post-return surplus is not positive (Apex L390).
// Display sentinel, not a computed quantity (DIFFERS D8).
export const RECOVERY_SENTINEL_MONTHS = 999; // Apex L390, L408, L418

// Verdict gate: savings above half the gap read "warn", at/below half read "danger"
// (Apex L411). Display gate only.
export const VERDICT_HALF = 0.5; // Apex L411

// FMLA reference: 12 workweeks (CITES G0 — the FMLA entitlement clause named in
// node metadata regulatory_basis). Display/prose reference
// only — it appears in NO arithmetic on either side.
export const FMLA_WEEKS_REFERENCE = 12;

export const STATE_PROGRAMS = Object.freeze(['none', 'ca', 'ny', 'nj', 'wa', 'co', 'or', 'custom']);

// Declared form domains, taken from the input min/max attributes (Apex L122-193).
// The kernel enforces them and refuses by name; the Apex page does NOT enforce them
// in code (all reads are `||` fallbacks).
export const DOMAINS = Object.freeze({
  base_salary: { min: 10000, max: 500000 },
  tax_rate_pct: { min: 0, max: 50 },
  monthly_expenses: { min: 500, max: 30000 },
  partner_income: { min: 0, max: 20000 },
  savings: { min: 0, max: 500000 },
  employer_paid_weeks: { min: 0, max: 26 },
  employer_partial_weeks: { min: 0, max: 26 },
  employer_partial_pct: { min: 0, max: 100 },
  state_pfl_weeks: { min: 0, max: 16 },
  custom_pfl_rate_pct: { min: 0, max: 100 },
  total_leave_weeks: { min: 1, max: 52, integer: true },
  baby_expense: { min: 0, max: 5000 },
});

function refused(field, text) {
  const err = /** @type {Error & { code?: string, field?: string }} */ (new Error(`REFUSED_BAD_${field}: ${text}`));
  err.code = `REFUSED_BAD_${field}`;
  err.field = field;
  throw err;
}

function num(v, name, { integer = false } = {}) {
  const d = DOMAINS[name];
  if (typeof v !== 'number' || !Number.isFinite(v)) refused(name.toUpperCase(), `${name} must be a finite number`);
  if (integer && !Number.isInteger(v)) refused(name.toUpperCase(), `${name} must be an integer`);
  if (v < d.min || v > d.max) refused(name.toUpperCase(), `${name}=${v} outside declared form domain [${d.min}, ${d.max}]`);
  return v;
}

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'parental_leave_income_gap',
  mandate_type: 'career_workforce', gpu: false,
};

// Pure compute. pp = {
//   base_salary: number 10000..500000 (annual gross, Apex L122),
//   tax_rate_pct: number 0..50 (effective tax rate PERCENT, Apex L126),
//   monthly_expenses: number 500..30000 (Apex L130),
//   partner_income: number 0..20000 (partner monthly take-home, Apex L136),
//   savings: number 0..500000 (Apex L140),
//   employer_paid_weeks: number 0..26 (Apex L150),
//   employer_partial_weeks: number 0..26 (Apex L153),
//   employer_partial_pct: number 0..100 (PERCENT of net weekly pay, Apex L158),
//   state_program: 'none'|'ca'|'ny'|'nj'|'wa'|'co'|'or'|'custom' (Apex L164),
//   state_pfl_weeks: number 0..16 (Apex L177),
//   custom_pfl_rate_pct: number 0..100 (PERCENT, used only for custom, Apex L181),
//   total_leave_weeks: integer 1..52 (Apex L187),
//   baby_expense: number 0..5000 (Apex L190),
// }.
// Out-of-domain inputs are refused by throw with a named REFUSED_BAD_* reason (the
// payload contract; DIFFERS D10 — the Apex page silently substituted falsy defaults).
// Returns the full week-by-week schedule plus headline gap/shortfall/recovery numbers
// and the compliance_flags array (mirrored at the envelope level by compute()).
function computeFlat(pp) {
  if (!pp || typeof pp !== 'object') refused('INPUT', 'pp must be an object');

  const baseSalary = num(pp['base_salary'], 'base_salary');
  const taxRatePct = num(pp['tax_rate_pct'], 'tax_rate_pct');
  const monthlyExpenses = num(pp['monthly_expenses'], 'monthly_expenses');
  const partnerIncome = num(pp['partner_income'], 'partner_income');
  const savings = num(pp['savings'], 'savings');
  const employerPaidWeeks = num(pp['employer_paid_weeks'], 'employer_paid_weeks');
  const employerPartialWeeks = num(pp['employer_partial_weeks'], 'employer_partial_weeks');
  const employerPartialPct = num(pp['employer_partial_pct'], 'employer_partial_pct');
  const stateProgram = pp.state_program;
  if (!STATE_PROGRAMS.includes(stateProgram)) refused('STATE_PROGRAM', `state_program=${JSON.stringify(stateProgram)} not in [${STATE_PROGRAMS.join(', ')}]`);
  const statePflWeeks = num(pp['state_pfl_weeks'], 'state_pfl_weeks');
  const customPflRatePct = num(pp['custom_pfl_rate_pct'], 'custom_pfl_rate_pct');
  const totalLeaveWeeks = num(pp['total_leave_weeks'], 'total_leave_weeks', { integer: true });
  const babyExpense = num(pp['baby_expense'], 'baby_expense');

  const taxRate = taxRatePct / 100; // L331
  const employerPartialRate = employerPartialPct / 100; // L337
  const customPflRate = customPflRatePct / 100; // L340

  const weeklyGross = baseSalary / WEEKS_PER_YEAR; // L344
  const weeklyNet = weeklyGross * (1 - taxRate); // L345
  const weeklyExpenses = (monthlyExpenses + babyExpense) / WEEKS_PER_MONTH; // L346
  const weeklyPartner = partnerIncome / WEEKS_PER_MONTH; // L347

  // Benefit before cap: custom = flat user rate; a state = its published formula.
  const benefitBeforeCap = stateProgram === 'custom' ? weeklyGross * customPflRate : stateBenefitBeforeCap(stateProgram, weeklyGross, baseSalary);
  // state_pfl_rate is the effective pre-cap replacement rate (benefit before cap / weekly gross).
  const statePflRate = stateProgram === 'custom' ? customPflRate : benefitBeforeCap / weeklyGross; // L349 (formula-derived)
  const stateCap = STATE_CAPS_WEEKLY_2026[stateProgram] || STATE_CAP_FALLBACK; // L350
  const capBinds = benefitBeforeCap >= stateCap; // diagnostic only
  // L351 (UNGROUNDED haircut U2):
  const statePflWeekly = Math.min(benefitBeforeCap, stateCap) * (1 - taxRate * PFL_TAXABLE_SHARE);

  const rows = [];
  let totalGap = 0;
  let totalIncome = 0;

  for (let w = 1; w <= totalLeaveWeeks; w++) {
    let phase, empPay, statePfl;
    if (w <= employerPaidWeeks) { // C1, L360
      phase = 'Employer Paid';
      empPay = weeklyNet;
    } else if (w <= employerPaidWeeks + employerPartialWeeks) { // C2, L363
      phase = 'Employer Partial';
      empPay = weeklyNet * employerPartialRate;
    } else { // L366
      phase = 'Unpaid / FMLA';
      empPay = 0;
    }
    statePfl = w <= statePflWeeks ? statePflWeekly : 0; // C3, L372
    // C4 no-windfall cap, L374:
    const capped = Math.min(empPay + statePfl, weeklyNet * WINDFALL_CAP_MULT);
    const windfallCapped = empPay + statePfl > weeklyNet * WINDFALL_CAP_MULT;
    const combinedIncome = capped + weeklyPartner;
    const net = combinedIncome - weeklyExpenses;
    if (net < 0) totalGap += Math.abs(net); // C5, L376
    totalIncome += combinedIncome;
    rows.push({ week: w, phase, emp_pay: empPay, state_pfl: statePfl, partner: weeklyPartner, total_in: combinedIncome, expenses: weeklyExpenses, net, windfall_capped: windfallCapped });
  }

  const avgLeaveMonthly = (totalIncome / totalLeaveWeeks) * WEEKS_PER_MONTH; // L382
  const shortfallMonthly = Math.max(0, monthlyExpenses + babyExpense - avgLeaveMonthly); // C6, L383
  const savingsNeeded = totalGap; // L384
  const isFullyCovered = savings >= savingsNeeded; // C7, L385

  const returnMonthlyNet = (baseSalary / 12) * (1 - taxRate); // L388
  const surplusPerMonth = Math.max(0, returnMonthlyNet + partnerIncome - monthlyExpenses - babyExpense); // L389
  const recoveryFinite = surplusPerMonth > 0; // C8, L390
  const recoveryMonths = recoveryFinite ? Math.ceil(savingsNeeded / surplusPerMonth) : RECOVERY_SENTINEL_MONTHS; // L390

  // Verdict gates, L411-414 (C9). recovery display gate (L408: < 999) is a page
  // concern; the kernel reports recovery_finite so no consumer mistakes the sentinel
  // for a duration.
  const verdict = isFullyCovered ? 'positive' : savings > savingsNeeded * VERDICT_HALF ? 'warn' : 'danger'; // C9

  // FLAGS-COMPUTED-LINT-1: the standing stamps attach via spread of the module-level
  // STANDING_FLAGS tuple (the never-fires class: the spread attests standing
  // disclosures, not computed work); only the data-dependent flags are inline ternaries.
  const conditionalWarnings = [
    ...(capBinds ? ['ART766_STATE_CAP_BINDS'] : []),
    ...(recoveryFinite ? [] : ['ART766_RECOVERY_SENTINEL']),
  ];
  const compliance_flags = [
    ...ART766_STANDING_FLAGS,
    ...conditionalWarnings,
  ];

  return {
    total_gap: totalGap,
    avg_leave_monthly: avgLeaveMonthly,
    shortfall_monthly: shortfallMonthly,
    savings_needed: savingsNeeded,
    recovery_months: recoveryMonths,
    recovery_finite: recoveryFinite,
    is_fully_covered: isFullyCovered,
    verdict,
    weekly_gross: weeklyGross,
    weekly_net: weeklyNet,
    weekly_expenses: weeklyExpenses,
    weekly_partner: weeklyPartner,
    state_pfl_rate: statePflRate,
    state_pfl_weekly: statePflWeekly,
    state_cap: stateCap,
    state_cap_binds: capBinds,
    return_monthly_net: returnMonthlyNet,
    surplus_per_month: surplusPerMonth,
    rows,
    // Flag-mirror doctrine (AUTHORING-STANDARD mirror list): the closed-list member that is
    // truthy exactly when the conditional flags are present (0 -> falsy).
    warn_count: conditionalWarnings.length,
    compliance_flags,
  };
}

/**
 * compute(pp) — pure decision kernel (port of Apex #131 inline calculate()).
 * Invalid-domain inputs are rejected by throw with a named REFUSED_BAD_* reason
 * (the payload contract; no refused-payload branch — see fixtures/proptest).
 * The output_payload carries the kernel's compliance_flags inline (vintage,
 * ungrounded-assumption and sentinel flags), mirrored in the envelope.
 * @param {object} pp policy_parameters
 * @returns {{ output_payload: object, compliance_flags: string[] }}
 */
export function compute(pp) {
  const output_payload = computeFlat(pp);
  return { output_payload, compliance_flags: output_payload.compliance_flags };
}

// ── hashability walk (D6) ────────────────────────────────────────────────────────
// Mirrors the classes _hash.mjs assertIJson() refuses before canonicalizing: a non-finite
// number or an integer outside the 2^53 safe range, nesting past its MAX_DEPTH, more values
// than its MAX_ELEMENTS. Reports { reason, detail } with the path and kind only, never the
// value; null when the subtree is safe to hash. The shared _hash.mjs stays untouched.
const HASH_MAX_DEPTH = 512;        // _hash.mjs MAX_DEPTH
const HASH_MAX_ELEMENTS = 1000000; // _hash.mjs MAX_ELEMENTS

function findHashRefusal(v, path, depth, budget) {
  if (path.length > 160) path = path.slice(0, 160) + '...'; // a 511-deep path stays bounded
  if (depth > budget.maxDepth) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_deep' };
  if (++budget.n > budget.maxElements) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_many_values' };
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': non_finite' };
    if (Number.isInteger(v) && !Number.isSafeInteger(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': unsafe_integer' };
    return null;
  }
  if (Array.isArray(v)) {
    for (let i = 0; i < v.length; i++) {
      const r = findHashRefusal(v[i], path + '[' + i + ']', depth + 1, budget);
      if (r !== null) return r;
    }
    return null;
  }
  if (v !== null && typeof v === 'object') {
    const ks = Object.keys(v).sort();
    for (let i = 0; i < ks.length; i++) {
      const r = findHashRefusal(v[ks[i]], path + '.' + ks[i], depth + 1, budget);
      if (r !== null) return r;
    }
    return null;
  }
  return null;
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  // An input the shared canonicalizer would refuse mints a refusal artifact (null
  // execution_hash plus hash_refusal) instead of throwing (D6). pp is walked before
  // compute() so no arithmetic or hash ever runs on it. Domain refusals of a hashable pp
  // keep compute()'s declared throw contract as it was.
  const preHash = findHashRefusal({ policy_parameters: pp }, 'pp', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  if (preHash !== null) {
    return {
      '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
      chaingraph_version: '0.4.0',
      mandate_type: meta.mandate_type,
      tool_id: TOOL_ID,
      tool_version: TOOL_VERSION,
      generated_at: now ?? null,
      execution_hash: null,
      hash_refusal: { reason: preHash.reason, detail: preHash.detail },
      chain: { parent_hashes, parent_tool_ids, chain_depth },
      policy_parameters: null,
      output_payload: { refused: true, reason: preHash.reason, detail: preHash.detail },
      compliance_flags: [],
      compute_mode: 'server',
      compute_proof_ready: 'deferred',
      audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
    };
  }
  const { output_payload, compliance_flags } = compute(pp);
  // Backstop: output_payload is part of the preimage too.
  const unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'pp', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const hash = unhashable === null ? await executionHash(pp, output_payload) : null;
  const refusal = unhashable === null ? {} : { hash_refusal: { reason: unhashable.reason, detail: unhashable.detail } };
  return {
    ...refusal,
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
