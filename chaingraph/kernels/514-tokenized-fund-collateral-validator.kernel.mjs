import { executionHash } from './_hash.mjs';

const TOOL_ID = '514-tokenized-fund-collateral-validator';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'validate_fund_collateral',
  mandate_type: 'collateral_mandate',
  gpu: false,
};

const SEC_TYPES = ['sec_govt_mmf','sec_retail_prime_mmf','sec_inst_prime_mmf'];
const EU_TYPES  = ['eu_cnav','eu_lvnav','eu_vnav'];

// ── input validation (fail closed) ───────────────────────────────────────────────
// Contract (stated in the node's page): a missing, null or non-finite required number, or a
// missing or non-string fund_type or collateral_use, is refused up front with eligibility
// NOT_EVALUATED, before any arithmetic, so no comparison ever sees NaN. Required:
//   always:                     fund_type (string), collateral_use (string), total_fund_value (finite >= 0)
//   SEC or EU fund types:       daily_liquid_assets_pct, weekly_liquid_assets_pct (finite, 0..100)
//   sec_inst_prime_mmf, eu_lvnav: nav (finite > 0)
// A numeric field that is present is validated for any fund type. platform is optional (a
// present non-string is refused). sftr_consent, reuse_flag, provider_informed and
// cp_jurisdiction are not read by this kernel and are not declared required by the node, so
// they are not validated here.
function isNum(v) { return typeof v === 'number' && Number.isFinite(v); }

function validate(pp) {
  if (pp === null || typeof pp !== 'object' || Array.isArray(pp)) return ['policy_parameters: must be an object'];
  const errors = [];
  const get = (k) => (Object.hasOwn(pp, k) ? pp[k] : undefined);
  const fund_type = get('fund_type');
  const collateral_use = get('collateral_use');
  if (typeof fund_type !== 'string') errors.push('fund_type: ' + (fund_type === undefined ? 'missing' : 'must be a string'));
  if (typeof collateral_use !== 'string') errors.push('collateral_use: ' + (collateral_use === undefined ? 'missing' : 'must be a string'));
  const platform = get('platform');
  if (platform !== undefined && typeof platform !== 'string') errors.push('platform: must be a string');

  const regime = SEC_TYPES.includes(fund_type) || EU_TYPES.includes(fund_type);
  const needsNav = fund_type === 'sec_inst_prime_mmf' || fund_type === 'eu_lvnav';
  const num = (key, required, ok, rule) => {
    const v = get(key);
    if (v === undefined) { if (required) errors.push(key + ': missing'); return; }
    if (!isNum(v)) errors.push(key + ': must be a finite number');
    else if (!ok(v)) errors.push(key + ': ' + rule);
  };
  num('total_fund_value', true, (v) => v >= 0, 'must not be negative');
  num('daily_liquid_assets_pct', regime, (v) => v >= 0 && v <= 100, 'must be within 0 to 100');
  num('weekly_liquid_assets_pct', regime, (v) => v >= 0 && v <= 100, 'must be within 0 to 100');
  num('nav', needsNav, (v) => v > 0, 'must be greater than 0');
  return errors;
}

export function compute(pp) {
  const errors = validate(pp);
  if (errors.length > 0) {
    return {
      output_payload: {
        eligibility: 'NOT_EVALUATED',
        haircut_applied: null,
        adjusted_collateral_value: null,
        hqla_tier: null,
        refusal_reasons: errors,
      },
      compliance_flags: ['INPUT_REFUSED'],
    };
  }
  const {
    fund_type,
    total_fund_value,
    daily_liquid_assets_pct: dla,
    weekly_liquid_assets_pct: wla,
    nav,
    collateral_use,
    platform,
    sftr_consent,
    reuse_flag,
    cp_jurisdiction,
  } = pp;

  const isSecRegime = SEC_TYPES.includes(fund_type);
  const isEuRegime  = EU_TYPES.includes(fund_type);

  // flags accumulator: { pass, err, warn } — internal only, used to derive severity below.
  // The schema-facing compliance_flags is the array of keys, built after severity is computed.
  const flagState = {};
  const setFlag = (key, type) => {
    flagState[key] = { pass: type === 'pass', err: type === 'err', warn: type === 'warn' };
  };

  // SEC Rule 2a-7 checks
  if (isSecRegime) {
    if (dla < 25) setFlag('SEC_2A7_DLA_BREACH', 'err');
    if (wla < 50) setFlag('SEC_2A7_WLA_BREACH', 'err');
    if (fund_type === 'sec_inst_prime_mmf' && Math.abs(nav - 1.0) < 0.0001) setFlag('SEC_2A7_FNAV_REQUIRED', 'err');
  }

  // EU MMFR checks
  if (isEuRegime) {
    const dlaThr = fund_type === 'eu_vnav' ? 7.5 : 10;
    const wlaThr = fund_type === 'eu_vnav' ? 15 : 30;
    if (dla < dlaThr) setFlag('EU_MMFR_DLA_BREACH', 'err');
    if (wla < wlaThr) setFlag('EU_MMFR_WLA_BREACH', 'err');
    if (fund_type === 'eu_lvnav' && Math.abs(nav - 1.0) > 0.0020) setFlag('LVNAV_COLLAR_BREACHED', 'err');
  }

  // Collateral use
  if (collateral_use === 'repo_collateral')  setFlag('REPO_COLLATERAL_INELIGIBLE', 'err');
  if (collateral_use === 'im_derivative')    setFlag('IM_NON_STANDARD_COLLATERAL', 'warn');
  if (collateral_use === 'vm_derivative')    setFlag('VM_NON_STANDARD_COLLATERAL', 'warn');
  if (collateral_use === 'lender_collateral') setFlag('LENDER_COLLATERAL_CHECK', 'pass');

  // Canton
  if (platform === 'canton_benji') setFlag('CANTON_BENJI_PLATFORM', 'pass');

  // Haircut
  const isGovt = ['sec_govt_mmf','other_govt_fund','eu_cnav'].includes(fund_type);
  const haircut = isGovt ? 0 : 0.10;
  const adjusted_collateral_value = +((Number.isFinite(Number(total_fund_value)) ? Number(total_fund_value) : 0) * (1 - haircut)).toFixed(2);

  // Always set
  setFlag('FUND_HQLA_EXCLUDED', 'pass'); // pass:false per spec — but the structure requires a type
  flagState.FUND_HQLA_EXCLUDED = { pass: false, err: false, warn: false };
  setFlag('FUND_COLLATERAL_VALIDATED', 'pass');

  // Eligibility
  const hasHardFail = Object.values(flagState).some(f => f.err === true);
  const hasWarn     = Object.values(flagState).some(f => f.warn === true);

  const compliance_flags = Object.keys(flagState);

  let eligibility;
  if (collateral_use === 'repo_collateral' || hasHardFail) {
    eligibility = 'INELIGIBLE';
  } else if (hasWarn) {
    eligibility = 'ELIGIBLE_WITH_CONDITIONS';
  } else {
    eligibility = 'ELIGIBLE';
  }

  const output_payload = {
    eligibility,
    haircut_applied: haircut,
    adjusted_collateral_value,
    hqla_tier: 'NON_HQLA',
  };

  return { output_payload, compliance_flags };
}

// Hashability walk: mirrors the classes _hash.mjs refuses (non-finite number, unsafe integer,
// nesting past MAX_DEPTH, more than MAX_ELEMENTS values). Reports the path and kind only.
const HASH_MAX_DEPTH = 512;
const HASH_MAX_ELEMENTS = 1000000;
function findHashRefusal(v, path, depth, budget) {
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

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'pp', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const hash = unhashable === null ? await executionHash(pp, output_payload) : null;
  const artifact = {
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
  if (unhashable !== null) artifact.hash_refusal = { reason: unhashable.reason, detail: unhashable.detail };
  return artifact;
}
