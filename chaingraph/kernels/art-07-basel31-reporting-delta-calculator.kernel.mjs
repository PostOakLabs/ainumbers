/**
 * art-07-basel31-reporting-delta-calculator.kernel.mjs
 * Basel 3.1 Reporting Delta Calculator — fully deterministic, no PRNG.
 * Pure decision kernel — no DOM, no window, no Date.now().
 */

import { executionHash } from './_hash.mjs';

export const meta = {
  tool_id:      'art-07-basel31-reporting-delta-calculator',
  mcp_name:     'compute_basel31_delta',
  mandate_type: 'capital_assessment',
  version:      '1.0.0',
};

const TOOL_ID = 'art-07-basel31-reporting-delta-calculator';
const TOOL_VERSION = '1.0.0';

// ── Asset class definitions (SA risk weights current vs Basel 3.1) ────────────
const ASSET_CLASSES = [
  { id: 'residential_mortgage', label: 'Residential Mortgage',  current_sa_rw: 0.35, basel31_sa_rw: 0.20, irb_rw: 0.15 },
  { id: 'sme_retail',           label: 'SME Retail',            current_sa_rw: 0.75, basel31_sa_rw: 0.75, irb_rw: 0.60 },
  { id: 'large_corporate',      label: 'Large Corporate',       current_sa_rw: 1.00, basel31_sa_rw: 0.85, irb_rw: 0.72 },
  { id: 'bank',                 label: 'Bank / FI',             current_sa_rw: 0.20, basel31_sa_rw: 0.40, irb_rw: 0.30 },
  { id: 'sovereign',            label: 'Sovereign',             current_sa_rw: 0.00, basel31_sa_rw: 0.00, irb_rw: 0.00 },
  { id: 'equity',               label: 'Equity',                current_sa_rw: 1.00, basel31_sa_rw: 1.50, irb_rw: 1.25 },
];

// ── Output floor factor x (transitional schedule) ─────────────────────────────
// CRR3 floor rule: "TREA = max{U-TREA; x ∙ S-TREA}", "x = 72,5 %" (Regulation (EU) 2024/1623).
// CRR3 transitional rule: institutions may apply x = 50 % (1 Jan-31 Dec 2025), 55 % (2026), 60 % (2027),
//   65 % (2028), 70 % (2029); 72,5 % thereafter under the floor rule.
//   https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:32024R1623
// BCBS RBC90.1 (in force 2023-01-01 text): 50 % (1 Jan 2023), 55 % (2024), 60 % (2025),
//   65 % (2026), 70 % (2027), 72.5 % (1 Jan 2028).
//   https://www.bis.org/committees/bcbs/basel-framework/standard/rbc/90/inforce/2023-01-01/published/2020-03-27
// RBC20.11: the floor base is the standardised approaches, applied to total RWA.
//   https://www.bis.org/committees/bcbs/basel-framework/standard/rbc/20/inforce/2023-01-01/published/2020-11-26
// UK PRA (PS1/26 Appendix 1, CRR rule instrument effective 1 Jan 2027), Required Level of Own Funds (CRR) Part:
//   floor rule: "TREA = max {U-TREA; x · S-TREA + OF-ADJ}", "x = 72.5%" (PDF p 13);
//   transitional rule: x may be 60% (1 Jan-31 Dec 2027), 65% (2028), 70% (2029) (PDF p 15); 72.5% from 1 Jan 2030.
//   Before 1 Jan 2027 the PRA floor does not apply: no schedule row, x omitted (fail-closed).
//   https://www.bankofengland.co.uk/-/media/boe/files/prudential-regulation/policy-statement/2026/january/ps126app1.pdf
//   The OF-ADJ term (IRB T2, IRB CET1, GCRA, SA T2 adjustment) is not modelled.
// Not encoded: the optional CRR3 / RBC90.2 transitional cap on the floor uplift. Callers must declare x via output_floor_factor.
const OUTPUT_FLOOR_SCHEDULES = {
  eu_crr3: [
    [2025, 0.50, 'CRR3 Art 465(1)(a)'],
    [2026, 0.55, 'CRR3 Art 465(1)(b)'],
    [2027, 0.60, 'CRR3 Art 465(1)(c)'],
    [2028, 0.65, 'CRR3 Art 465(1)(d)'],
    [2029, 0.70, 'CRR3 Art 465(1)(e)'],
    [2030, 0.725, 'CRR3 Art 92(3)'],
  ],
  bcbs: [
    [2023, 0.50, 'BCBS RBC90.1'],
    [2024, 0.55, 'BCBS RBC90.1'],
    [2025, 0.60, 'BCBS RBC90.1'],
    [2026, 0.65, 'BCBS RBC90.1'],
    [2027, 0.70, 'BCBS RBC90.1'],
    [2028, 0.725, 'BCBS RBC90.1; RBC20.4(2)'],
  ],
  uk_pra: [
    [2027, 0.60, 'PRA PS1/26 Art 92(5)(a)'],
    [2028, 0.65, 'PRA PS1/26 Art 92(5)(b)'],
    [2029, 0.70, 'PRA PS1/26 Art 92(5)(c)'],
    [2030, 0.725, 'PRA PS1/26 Art 92(2A)'],
  ],
};

// Resolve x: a caller-declared factor wins; else (jurisdiction, year) on a quoted schedule;
// else null (no floor applied, caller must declare x). Never defaults to 72.5 %.
function resolveOutputFloor(pp) {
  const declared = pp.output_floor_factor;
  if (typeof declared === 'number' && Number.isFinite(declared) && declared > 0 && declared <= 1) {
    return { factor: declared, source: 'caller_declared' };
  }
  const sched = OUTPUT_FLOOR_SCHEDULES[pp.output_floor_jurisdiction];
  const year = pp.reporting_year;
  if (sched && Number.isInteger(year) && year >= sched[0][0]) {
    let row = sched[0];
    for (const r of sched) if (year >= r[0]) row = r;
    return { factor: row[1], source: row[2] };
  }
  return { factor: null, source: null };
}

// ── Presets ───────────────────────────────────────────────────────────────────
const PRESETS = {
  retail_bank: {
    ead_bn: 100,
    approach: 'sa',
    cet1_ratio: 0.155,
    mix: { residential_mortgage: 0.55, sme_retail: 0.20, large_corporate: 0.10, bank: 0.08, sovereign: 0.05, equity: 0.02 },
  },
  wholesale_bank: {
    ead_bn: 200,
    approach: 'irb',
    cet1_ratio: 0.170,
    mix: { residential_mortgage: 0.10, sme_retail: 0.10, large_corporate: 0.40, bank: 0.20, sovereign: 0.15, equity: 0.05 },
  },
  universal_bank: {
    ead_bn: 500,
    approach: 'irb',
    cet1_ratio: 0.160,
    mix: { residential_mortgage: 0.30, sme_retail: 0.15, large_corporate: 0.25, bank: 0.15, sovereign: 0.10, equity: 0.05 },
  },
};

export function compute(pp) {
  // Resolve preset or use custom mix
  const preset = pp.preset ? PRESETS[pp.preset] : null;
  const ead_bn        = pp.ead_bn        ?? preset?.ead_bn        ?? 100;
  const approach      = pp.approach      ?? preset?.approach      ?? 'sa';
  const cet1_ratio    = pp.cet1_ratio    ?? preset?.cet1_ratio    ?? 0.155;
  const mix           = pp.mix           ?? preset?.mix           ?? { residential_mortgage: 1.0 };

  // Per-class calculation
  let current_rwa_bn  = 0;
  let basel31_rwa_bn  = 0;   // U-TREA: un-floored total
  let standardised_rwa_bn = 0; // S-TREA: standardised total (RBC20.11 floor base)
  const asset_class_summary = [];

  for (const ac of ASSET_CLASSES) {
    const weight = mix[ac.id] ?? 0;
    if (weight === 0) continue;
    const ead_class = ead_bn * weight;
    const rw = approach === 'irb' ? ac.irb_rw : ac.current_sa_rw;
    const current_rwa  = ead_class * rw;
    const basel31_rwa_sa = ead_class * ac.basel31_sa_rw;
    const basel31_irb    = approach === 'irb' ? ead_class * ac.irb_rw : basel31_rwa_sa;
    // Per-class figures are un-floored; the floor applies once, to the total.
    const basel31_final  = basel31_irb;

    current_rwa_bn  += current_rwa;
    basel31_rwa_bn  += basel31_final;
    standardised_rwa_bn += basel31_rwa_sa;

    asset_class_summary.push({
      id:                   ac.id,
      label:                ac.label,
      ead_bn:               +ead_class.toFixed(3),
      current_rwa_bn:       +current_rwa.toFixed(3),
      basel31_rwa_bn:       +basel31_final.toFixed(3),
      rwa_delta_bn:         +(basel31_final - current_rwa).toFixed(3),
      rwa_delta_pct:        current_rwa > 0 ? +((basel31_final / current_rwa - 1) * 100).toFixed(2) : 0,
    });
  }

  const { factor: output_floor_factor, source: output_floor_source } = resolveOutputFloor(pp);
  // TREA = max{U-TREA; x * S-TREA}; floor omitted when x is not declared.
  const floor_rwa_bn       = output_floor_factor === null ? null : standardised_rwa_bn * output_floor_factor;
  const output_floor_binding = approach === 'irb' && floor_rwa_bn !== null && basel31_rwa_bn < floor_rwa_bn;
  const effective_rwa_bn   = output_floor_binding ? floor_rwa_bn : basel31_rwa_bn;
  const rwa_delta_bn       = +(effective_rwa_bn - current_rwa_bn).toFixed(3);
  const rwa_delta_pct      = current_rwa_bn > 0 ? +((effective_rwa_bn / current_rwa_bn - 1) * 100).toFixed(2) : 0;
  const cet1_bn            = current_rwa_bn * cet1_ratio;
  const cet1_ratio_current_pct  = +(cet1_ratio * 100).toFixed(2);
  // Threshold test uses the unrounded ratio; only the reported figure is rounded.
  const cet1_ratio_basel31_raw = effective_rwa_bn > 0
    ? (cet1_bn / effective_rwa_bn) * 100
    : cet1_ratio * 100;
  const cet1_ratio_basel31_pct  = effective_rwa_bn > 0
    ? +cet1_ratio_basel31_raw.toFixed(2)
    : cet1_ratio_current_pct;
  const capital_shortfall_bn = +(Math.max(0, (effective_rwa_bn - current_rwa_bn) * 0.08)).toFixed(3);

  const compliance_flags = [];
  if (output_floor_binding) compliance_flags.push('OUTPUT_FLOOR_BINDING');
  else if (approach === 'irb' && floor_rwa_bn === null) compliance_flags.push('OUTPUT_FLOOR_FACTOR_NOT_DECLARED');
  else compliance_flags.push('OUTPUT_FLOOR_NOT_BINDING');
  if (rwa_delta_pct > 20)   compliance_flags.push('SIGNIFICANT_RWA_INCREASE');
  if (cet1_ratio_basel31_raw < 10.5) compliance_flags.push('CET1_BELOW_MINIMUM_THRESHOLD');
  else compliance_flags.push('CET1_ADEQUATE');

  return {
    verdict:               rwa_delta_pct > 10 ? 'MATERIAL_IMPACT' : rwa_delta_pct > 0 ? 'MODERATE_IMPACT' : 'MINIMAL_IMPACT',
    current_rwa_bn:        +current_rwa_bn.toFixed(3),
    basel31_rwa_bn:        +effective_rwa_bn.toFixed(3),
    rwa_delta_bn,
    rwa_delta_pct,
    output_floor_binding,
    floor_rwa_bn:          floor_rwa_bn === null ? null : +floor_rwa_bn.toFixed(3),
    output_floor_factor,
    output_floor_source,
    standardised_rwa_bn:   +standardised_rwa_bn.toFixed(3),
    unfloored_rwa_bn:      +basel31_rwa_bn.toFixed(3),
    capital_shortfall_bn,
    cet1_ratio_current_pct,
    cet1_ratio_basel31_pct,
    asset_class_summary,
    compliance_flags,
  };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const result = compute(pp);
  const { compliance_flags = {} } = result;
  const output_payload = result;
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
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
