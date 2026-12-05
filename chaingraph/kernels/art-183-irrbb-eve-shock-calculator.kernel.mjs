import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-183-irrbb-eve-shock-calculator';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'calculate_irrbb_eve_shocks',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Delta-EVE under the 6 BCBS standardised IRRBB shock scenarios (parallel up/down,
// short up/down, steepener, flattener), BCBS SRP31 in force 1 Jan 2026 (the BCBS d578
// recalibration, published 16 Jul 2024). Duration-based sensitivity approximation over
// 6 simplified time buckets:
//   DeltaEVE_scenario = -sum(net_cashflow_gap_b * duration_b * shock_bps_b / 10000).
// Shock sizes are currency-specific (SRP31.90 Table 2, parallel / short / long, bp).
// SRP31.91: parallel = constant +/- S_parallel; short = +/- S_short * e^(-t_k/x);
// long = +/- S_long * (1 - e^(-t_k/x)); x = 4 (footnote 8); steepener =
// -0.65*|short| + 0.9*|long|; flattener = +0.8*|short| - 0.6*|long|.
// Check: SRP31.92 JPY example at t_k = 3.5 (100bp, e^(-3.5/4) = 0.417): flattener -1.6bp.
// A currency outside Table 2 is REFUSED unless the caller declares all three sizes.
// Simplified: 6 buckets not the 19 of the standard; does not apply the post-shock
// rate floor (out of scope). The EU RTS (CDR 2024/856) sizes are not modelled.
// Root node of irrbb-supervisory-outlier-test chain. NaN-safe. Zero network, zero PII.
const X = 4;
// BCBS SRP31.90 Table 2, [parallel, short, long] bp.
const TABLE_2 = {
  ARS: [400, 500, 300], AUD: [350, 425, 300], BRL: [400, 500, 300], CAD: [200, 275, 175],
  CHF: [175, 250, 200], CNY: [225, 300, 150], EUR: [225, 350, 200], GBP: [275, 425, 250],
  HKD: [225, 375, 200], IDR: [400, 500, 300], INR: [325, 475, 225], JPY: [100, 100, 100],
  KRW: [225, 350, 225], MXN: [400, 500, 200], RUB: [400, 500, 300], SAR: [275, 375, 250],
  SEK: [275, 425, 200], SGD: [175, 250, 225], TRY: [400, 500, 300], USD: [200, 300, 225],
  ZAR: [325, 500, 300],
};
const BUCKETS = [
  { key: 'on_1m',    midpoint: 0.04 },
  { key: 'm1_y1',    midpoint: 0.5 },
  { key: 'y1_y3',    midpoint: 2 },
  { key: 'y3_y5',    midpoint: 4 },
  { key: 'y5_y10',   midpoint: 7.5 },
  { key: 'y10_plus', midpoint: 15 },
];

// SRP31.91: short scalar e^(-t/x); long scalar 1 - short scalar.
// e^(-t/x) is computed as 1 / e^(t/x) with a Taylor series in +, *, / only, so the value is
// bit-identical on every engine (no libm transcendental). t/x <= 3.75 here; 60 terms is far
// past double precision (3.75^60 / 60! ~ 1e-40).
function shortScalar(midpoint) {
  const y = midpoint / X;
  let term = 1, sum = 1;
  for (let n = 1; n <= 60; n++) { term = term * y / n; sum += term; }
  return 1 / sum;
}

function shockBps(scenario, midpoint, sz) {
  const a = shortScalar(midpoint);
  const sh = sz.short * a;
  const lg = sz.long * (1 - a);
  switch (scenario) {
    case 'parallel_up':   return sz.parallel;
    case 'parallel_down': return -sz.parallel;
    case 'short_up':      return sh;
    case 'short_down':    return -sh;
    case 'steepener':     return -0.65 * sh + 0.9 * lg;
    case 'flattener':     return  0.8 * sh - 0.6 * lg;
    default: return 0;
  }
}

const SIZE_OK = (v) => typeof v === 'number' && Number.isFinite(v) && v > 0;

export function compute(pp) {
  const { repricing_gaps = {} } = pp;
  const g = (v) => Number.isFinite(Number(v)) ? Number(v) : 0;

  const currency = typeof pp.currency === 'string' ? pp.currency.trim().toUpperCase() : '';
  const declared = pp.declared_shock_sizes_bps;
  let sz = null, size_source = null;
  if (Object.prototype.hasOwnProperty.call(TABLE_2, currency)) {
    sz = { parallel: TABLE_2[currency][0], short: TABLE_2[currency][1], long: TABLE_2[currency][2] };
    size_source = 'BCBS_SRP31_TABLE_2';
  } else if (declared && SIZE_OK(declared.parallel) && SIZE_OK(declared.short) && SIZE_OK(declared.long)) {
    sz = { parallel: declared.parallel, short: declared.short, long: declared.long };
    size_source = 'CALLER_DECLARED';
  }
  if (sz === null) {
    return {
      output_payload: {
        refused: true,
        refusal_reason: 'currency not in BCBS SRP31.90 Table 2 and no declared_shock_sizes_bps {parallel, short, long} given',
        currency,
        supported_currencies: Object.keys(TABLE_2),
      },
      compliance_flags: ['IRRBB_CURRENCY_NOT_SUPPORTED_REFUSED'],
    };
  }

  const gaps = BUCKETS.map((b) => ({ ...b, net_cashflow_gap: g(repricing_gaps[b.key]) }));
  const total_net_gap = gaps.reduce((s, b) => s + b.net_cashflow_gap, 0);

  const SCENARIOS = ['parallel_up', 'parallel_down', 'short_up', 'short_down', 'steepener', 'flattener'];
  const shocks = {};
  for (const scenario of SCENARIOS) {
    const delta_eve = Math.round(
      -gaps.reduce((s, b) => s + b.net_cashflow_gap * b.midpoint * shockBps(scenario, b.midpoint, sz) / 10000, 0) * 100
    ) / 100;
    shocks[scenario] = { delta_eve };
  }

  let worst_scenario = SCENARIOS[0], worst_delta_eve = shocks[SCENARIOS[0]].delta_eve;
  for (const s of SCENARIOS) {
    if (shocks[s].delta_eve < worst_delta_eve) { worst_delta_eve = shocks[s].delta_eve; worst_scenario = s; }
  }

  const compliance_flags = [];
  compliance_flags.push('IRRBB_EVE_SHOCKS_CALCULATED');
  if (size_source === 'CALLER_DECLARED') compliance_flags.push('IRRBB_SHOCK_SIZES_CALLER_DECLARED');
  if (worst_delta_eve < 0) compliance_flags.push('IRRBB_WORST_SCENARIO_IS_DECLINE');

  return {
    output_payload: {
      shocks,
      worst_scenario,
      worst_delta_eve,
      total_net_gap,
      buckets_used: BUCKETS.map((b) => b.key),
      currency,
      shock_sizes_bps: sz,
      shock_size_source: size_source,
      reference_parallel_shock_bps: sz.parallel,
    },
    compliance_flags,
  };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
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
