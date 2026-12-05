import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-101-mica-art67-own-funds-calculator';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'calculate_mica_own_funds',
  mandate_type: 'compliance_mandate',
  gpu: false,
};

// Annex IV permanent minimums (EUR), Regulation (EU) 2023/1114 Annex IV, "Minimum capital
// requirements for crypto-asset service providers":
//   Class 1 (execution of orders, placing, transfer services, reception and transmission of
//           orders, advice, portfolio management)                         EUR 50 000
//   Class 2 (class 1 services and custody and administration, exchange of crypto-assets for
//           funds, exchange of crypto-assets for other crypto-assets)      EUR 125 000
//   Class 3 (class 2 services and operation of a trading platform)         EUR 150 000
// Input ids are kept stable: 'advisory' = class 1, 'custody-exchange' = class 2,
// 'trading-platform' = class 3.
const PERMANENT_MINIMUMS = {
  'advisory': 50000,
  'custody-exchange': 125000,
  'trading-platform': 150000,
};

export function compute(pp) {
  const {
    service_class: service_class_in,
    fixed_overheads_annual: fixed_overheads_annual_in,
    own_funds_held: own_funds_held_in,
    own_funds_form: own_funds_form_in,
  } = pp.inputs ?? pp;
  // An absent input and an explicit null give the same answer (the documented defaults).
  const service_class = service_class_in ?? 'advisory';
  const fixed_overheads_annual = fixed_overheads_annual_in ?? 0;
  const own_funds_held = own_funds_held_in ?? 0;
  const own_funds_form = own_funds_form_in ?? 'cet1';

  // An unrecognised service class is INDETERMINATE: no amount is invented for it.
  if (!Object.prototype.hasOwnProperty.call(PERMANENT_MINIMUMS, service_class)) {
    return {
      output_payload: {
        status: 'INDETERMINATE',
        warnings: ['SERVICE_CLASS_UNKNOWN'],
        reason: 'service_class is not one of advisory, custody-exchange, trading-platform (Annex IV classes 1, 2, 3); no minimum capital amount is applied',
        required_own_funds: null,
        permanent_minimum: null,
        fixed_overheads_quarter: null,
        binding_basis: null,
        own_funds_held,
        surplus_shortfall: null,
        form_eligible: own_funds_form === 'cet1',
        reference_version: '2026-06',
        note: 'Art 67 + Annex IV MiCA Reg. (EU) 2023/1114.',
      },
      compliance_flags: ['SERVICE_CLASS_UNKNOWN'],
    };
  }
  const permanent_minimum = PERMANENT_MINIMUMS[service_class];
  const foh_quarter = fixed_overheads_annual / 4;
  const required = Math.max(permanent_minimum, foh_quarter);
  const surplus_shortfall = own_funds_held - required;
  const form_eligible = own_funds_form === 'cet1';
  const binding_basis = foh_quarter > permanent_minimum ? 'fixed-overheads-quarter' : 'permanent-minimum';

  const compliance_flags = [];
  if (surplus_shortfall < 0) compliance_flags.push('OWN_FUNDS_SHORTFALL');
  if (binding_basis === 'fixed-overheads-quarter') compliance_flags.push('FIXED_OVERHEADS_BINDING');

  const output_payload = {
    warnings: [...compliance_flags],
    required_own_funds: required,
    permanent_minimum,
    fixed_overheads_quarter: foh_quarter,
    binding_basis,
    own_funds_held,
    surplus_shortfall,
    form_eligible,
    form_note: 'CET1 is the primary eligible form; insurance/guarantee are conditional (verify Annex IV)',
    reference_version: '2026-06',
    note: 'Art 67 + Annex IV MiCA Reg. (EU) 2023/1114. Verify current thresholds.',
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    compute_mode: 'server',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: hash,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    audit_signature: {
      payloadType: 'application/vnd.openchain.graph+json;version=0.4',
      payload: '',
      signatures: [],
    },
  };
}
