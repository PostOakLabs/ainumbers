import { executionHash } from './_hash.mjs';

// 792-curator-vault-cap-auditor — audit a vault curator's allocation snapshot against
// per-market caps and a declared mandate.
//
// Primary text (SO #38), pinned 2026-10-30 — https://docs.morpho.org/curate/concepts/liquidity/ (sha256 e7b67e7064ef64eb747e2a2eef6a4c48337ed2a0598d7561d32aa3e8c7decbc7),
// snapshots + sha256 under research/clause-snapshots/curator-vault-caps/:
//   Morpho docs, "Liquidity curation" concepts page (pinned edition):
//     - Absolute Cap: "A fixed maximum amount of assets" per id/market.
//     - Relative Cap: "A maximum percentage of the vault's total assets that an
//       allocation can reach".
//     - Caps constrain allocation operations, not a continuously enforced ceiling;
//       exposure can legitimately end up above a cap (withdrawals shrink the total,
//       interest grows positions) — so this node AUDITS a point-in-time snapshot and
//       reports observed breaches.
//     - "relative caps are measured against the vault's total assets at the start of
//       the transaction" — here: the snapshot's total_assets_minor.
//   The Morpho Vault V2 contracts are GPL-2.0: ONLY the documentation was read. No code
//   was copied. Rules only the code states (exact on-chain rounding, id-granularity
//   encoding) are shipped caller-declared / excluded.
//
// DETERMINISM: compute() is a PURE function of pp — no Date.now()/Math.random(), no
// network, no filesystem. It runs unmodified inside the QuickJS-ng zkVM guest.

const TOOL_ID = '792-curator-vault-cap-auditor';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'audit_curator_vault_caps',
  mandate_type: 'compliance_control', gpu: false,
};

const SCOPE_NOTE =
  'Values-only audit of a declared curator allocation snapshot against per-market caps ' +
  '(absolute + relative) and a caller-declared mandate. No on-chain reads, no pricing: ' +
  'share pricing is the art-610 (ERC-4626 share math) domain and async redemption state ' +
  'is the art-611 (ERC-7540 request accounting) domain — this node reads declared' +
  'minor-unit values only. Asset classes are a fixed declared enum. No curator or ' +
  'platform is named by this node.';

const ASSET_CLASSES = ['rwa_treasury', 'rwa_credit', 'defi_lending', 'other'];
const PROFILES = ['morpho_vault_v2', 'generic'];

// One documented rounding rule: NO division anywhere. Relative comparisons use exact
// integer cross-multiplication in the minor-unit-by-10000 domain
// (allocated_minor * 10000  vs  cap_bp * total_assets_minor), so there is no rounding
// step at all; shares are reported in integer basis points floored.
function floorBp(numerator, denominator) {
  if (denominator <= 0n) return 0;
  return Number((numerator * 10000n) / denominator);
}

function isInt(v) {
  return typeof v === 'number' && Number.isSafeInteger(v);
}

const HASH_MAX_DEPTH = 512;
const HASH_MAX_ELEMENTS = 1000000;
const PP_MAX_DEPTH = HASH_MAX_DEPTH - 8;
const PP_MAX_ELEMENTS = 199000;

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
  }
  return null;
}

function isPlainObject(v) {
  if (v === null || typeof v !== 'object' || Array.isArray(v)) return false;
  const proto = Object.getPrototypeOf(v);
  return proto === Object.prototype || proto === null;
}

function malformed(reasons) {
  const flags = [];
  for (const f of ['CURATOR_VAULT_CAPS_INDETERMINATE', 'CURATOR_VAULT_CAPS_MALFORMED_INPUT']) {
    if (!flags.includes(f)) flags.push(f);
  }
  return {
    output_payload: {
      profile: null,
      conservation: null,
      cap_breaches: [],
      mandate_breaches: [],
      concentration: null,
      coverage: null,
      verdict: 'INDETERMINATE',
      warnings: [...flags],
      scope_note: SCOPE_NOTE,
      reasons,
    },
    compliance_flags: flags,
  };
}

/**
 * compute(rawPp) — pure decision kernel.
 * @param {object} rawPp policy_parameters
 * @returns {{ output_payload: object, compliance_flags: string[] }}
 */
export function compute(rawPp) {
  const reasons = [];
  if (!isPlainObject(rawPp)) {
    reasons.push('REFUSED_INPUT_WRONG_TYPE: policy_parameters must be a plain object');
  } else {
    const unhashable = findHashRefusal(rawPp, 'pp', 1, { maxDepth: PP_MAX_DEPTH, maxElements: PP_MAX_ELEMENTS, n: 0 });
    if (unhashable !== null) reasons.push(`${unhashable.reason}: ${unhashable.detail}`);
  }
  const pp = reasons.length === 0 ? Object.fromEntries(Object.entries(rawPp)) : {};
  const profile = pp.profile;
  if (!PROFILES.includes(profile)) {
    reasons.push(`profile must be one of ${PROFILES.join(' | ')} (got ${profile == null ? 'undefined' : (JSON.stringify(profile) ?? 'undefined')}); generic carries caller-declared cap semantics`);
  }
  const snap = pp.snapshot || {};
  const total = snap.total_assets_minor;
  const idle = snap.idle_minor;
  if (!isInt(total) || total < 0) reasons.push('snapshot.total_assets_minor must be a non-negative safe integer');
  if (!isInt(idle) || idle < 0) reasons.push('snapshot.idle_minor must be a non-negative safe integer');
  if (!Array.isArray(snap.markets) || snap.markets.length === 0) {
    reasons.push('snapshot.markets must be a non-empty array of declared market rows');
  } else {
    snap.markets.forEach((m, i) => {
      const at = `snapshot.markets[${i}]`;
      if (!m || typeof m.market_label !== 'string' || m.market_label.length === 0 || m.market_label.length > 120) {
        reasons.push(`${at}.market_label must be a declared label string of 1-120 characters`);
      }
      if (!ASSET_CLASSES.includes(m.asset_class)) {
        reasons.push(`${at}.asset_class must be one of ${ASSET_CLASSES.join(' | ')}`);
      }
      if (!isInt(m.allocated_minor) || m.allocated_minor < 0) reasons.push(`${at}.allocated_minor must be a non-negative safe integer`);
      if (m.abs_cap_minor != null && (!isInt(m.abs_cap_minor) || m.abs_cap_minor < 0)) reasons.push(`${at}.abs_cap_minor must be a non-negative safe integer when declared`);
      if (m.rel_cap_bp != null && (!isInt(m.rel_cap_bp) || m.rel_cap_bp < 0 || m.rel_cap_bp > 1000000)) reasons.push(`${at}.rel_cap_bp must be an integer in [0, 1000000] when declared`);
      if (m.withdrawable_minor != null && (!isInt(m.withdrawable_minor) || m.withdrawable_minor < 0)) reasons.push(`${at}.withdrawable_minor must be a non-negative safe integer when declared`);
    });
  }
  const man = pp.mandate || {};
  if (!isInt(man.max_per_market_bp) || man.max_per_market_bp < 0 || man.max_per_market_bp > 1000000) reasons.push('mandate.max_per_market_bp must be an integer in [0, 1000000]');
  const rawClassCaps = man.max_per_asset_class_bp;
  let classCaps = {};
  if (rawClassCaps !== undefined) {
    if (rawClassCaps === null || typeof rawClassCaps !== 'object' || Array.isArray(rawClassCaps)) {
      reasons.push('mandate.max_per_asset_class_bp must be an object of asset_class -> integer bp when declared (present null or wrong type refuses)');
    } else {
      for (const k of Object.keys(rawClassCaps)) {
        if (!ASSET_CLASSES.includes(k)) reasons.push(`mandate.max_per_asset_class_bp key "${k}" is outside the declared asset_class enum`);
        else if (!isInt(rawClassCaps[k]) || rawClassCaps[k] < 0 || rawClassCaps[k] > 1000000) reasons.push(`mandate.max_per_asset_class_bp.${k} must be an integer in [0, 1000000]`);
      }
      classCaps = rawClassCaps;
    }
  }
  if (!isInt(man.min_idle_bp) || man.min_idle_bp < 0 || man.min_idle_bp > 1000000) reasons.push('mandate.min_idle_bp must be an integer in [0, 1000000]');
  if (man.min_rwa_bp != null && (!isInt(man.min_rwa_bp) || man.min_rwa_bp < 0 || man.min_rwa_bp > 1000000)) reasons.push('mandate.min_rwa_bp must be an integer in [0, 1000000] when declared');
  if (man.max_defi_bp != null && (!isInt(man.max_defi_bp) || man.max_defi_bp < 0 || man.max_defi_bp > 1000000)) reasons.push('mandate.max_defi_bp must be an integer in [0, 1000000] when declared');
  let red = null;
  if (pp.redemptions !== undefined && pp.redemptions !== null) {
    red = pp.redemptions;
    if (!red || !isInt(red.pending_minor) || red.pending_minor < 0) reasons.push('redemptions.pending_minor must be a non-negative safe integer');
    if (!red || !isInt(red.horizon_hours) || red.horizon_hours < 0) reasons.push('redemptions.horizon_hours must be a non-negative safe integer');
  }
  if (reasons.length > 0) return malformed(reasons);

  // ── conservation first: idle + allocations vs declared total ────────────────────────
  const markets = snap.markets;
  let allocatedSum = 0n;
  for (const m of markets) allocatedSum += BigInt(m.allocated_minor);
  const idleBig = BigInt(idle);
  const totalBig = BigInt(total);
  const idlePlusAlloc = idleBig + allocatedSum;
  const conservationDelta = totalBig - idlePlusAlloc; // >0 shortfall, <0 excess
  const conserved = conservationDelta === 0n;

  // ── cap breaches (Morpho pinned semantics: absolute = fixed max amount; relative =
  //    max share of total assets, cross-multiplied, no division) ──────────────────────
  const cap_breaches = [];
  for (const m of markets) {
    if (m.abs_cap_minor != null && BigInt(m.allocated_minor) > BigInt(m.abs_cap_minor)) {
      cap_breaches.push({
        market_label: m.market_label,
        kind: 'absolute',
        allocated_minor: m.allocated_minor,
        cap_minor: m.abs_cap_minor,
        excess_minor: Number(BigInt(m.allocated_minor) - BigInt(m.abs_cap_minor)),
      });
    }
    if (m.rel_cap_bp != null && BigInt(m.allocated_minor) * 10000n > BigInt(m.rel_cap_bp) * totalBig) {
      cap_breaches.push({
        market_label: m.market_label,
        kind: 'relative',
        allocated_minor: m.allocated_minor,
        cap_bp: m.rel_cap_bp,
        observed_bp: floorBp(BigInt(m.allocated_minor), totalBig),
      });
    }
  }

  // ── mandate breaches ─────────────────────────────────────────────────────────────────
  const mandate_breaches = [];
  for (const m of markets) {
    if (BigInt(m.allocated_minor) * 10000n > BigInt(man.max_per_market_bp) * totalBig) {
      mandate_breaches.push({
        scope: 'market',
        label: m.market_label,
        limit_bp: man.max_per_market_bp,
        observed_bp: floorBp(BigInt(m.allocated_minor), totalBig),
      });
    }
  }
  const classSum = {};
  for (const c of ASSET_CLASSES) classSum[c] = 0n;
  for (const m of markets) classSum[m.asset_class] += BigInt(m.allocated_minor);
  for (const c of ASSET_CLASSES) {
    if (classCaps[c] != null &&classSum[c] * 10000n > BigInt(classCaps[c]) * totalBig) {
      mandate_breaches.push({
        scope: 'asset_class',
        label: c,
        limit_bp: classCaps[c],
        observed_bp: floorBp(classSum[c], totalBig),
      });
    }
  }
  // idle: mandate floor on unallocated liquidity
  if (idleBig * 10000n < BigInt(man.min_idle_bp) * totalBig) {
    mandate_breaches.push({
      scope: 'idle',
      label: 'idle_minor',
      limit_bp: man.min_idle_bp,
      observed_bp: floorBp(idleBig, totalBig),
      direction: 'below_min',
    });
  }
  // split limits: minimum RWA share, maximum DeFi share
  const rwaSum = classSum.rwa_treasury + classSum.rwa_credit;
  if (man.min_rwa_bp != null && rwaSum * 10000n < BigInt(man.min_rwa_bp) * totalBig) {
    mandate_breaches.push({
      scope: 'asset_class',
      label: 'rwa_treasury+rwa_credit',
      limit_bp: man.min_rwa_bp,
      observed_bp: floorBp(rwaSum, totalBig),
      direction: 'below_min',
    });
  }
  if (man.max_defi_bp != null && classSum.defi_lending * 10000n > BigInt(man.max_defi_bp) * totalBig) {
    mandate_breaches.push({
      scope: 'asset_class',
      label: 'defi_lending',
      limit_bp: man.max_defi_bp,
      observed_bp: floorBp(classSum.defi_lending, totalBig),
      direction: 'above_max',
    });
  }

  // ── concentration: largest market share and Herfindahl index, basis points ──────────
  let largest = null;
  let herfindahl = 0;
  for (const m of markets) {
    const shareBp = floorBp(BigInt(m.allocated_minor), totalBig);
    herfindahl += shareBp * shareBp; // sum of squared bp shares, integer
    if (!largest || shareBp > largest.share_bp) largest = { market_label: m.market_label, share_bp: shareBp };
  }

  // ── redemption coverage: idle + withdrawable vs pending (declared values only) ──────
  let coverage = null;
  if (red) {
    let withdrawable = 0n;
    for (const m of markets) if (m.withdrawable_minor != null) withdrawable += BigInt(m.withdrawable_minor);
    const available = idleBig + withdrawable;
    const pending = BigInt(red.pending_minor);
    coverage = {
      horizon_hours: red.horizon_hours,
      pending_minor: red.pending_minor,
      available_minor: Number(available),
      available_is_floor: markets.some((m) => m.withdrawable_minor == null),
      shortfall_minor: available >= pending ? 0 : Number(pending - available),
      covered: available >= pending,
    };
  }

  // ── verdict ─────────────────────────────────────────────────────────────────────────
  let verdict;
  if (!conserved) verdict = 'BREACH';
  else if (cap_breaches.length > 0 || mandate_breaches.length > 0) verdict = 'BREACH';
  else if (coverage && !coverage.covered) verdict = 'BREACH';
  else if (coverage && coverage.available_is_floor) verdict = 'WITHIN_MANDATE_WITH_WARNINGS';
  else verdict = 'WITHIN_MANDATE';

  const compliance_flags = [];
  if (!conserved) compliance_flags.push('CURATOR_VAULT_CAPS_NOT_CONSERVED');
  if (cap_breaches.length > 0) compliance_flags.push('CURATOR_VAULT_CAPS_CAP_BREACH');
  if (mandate_breaches.length > 0) compliance_flags.push('CURATOR_VAULT_CAPS_MANDATE_BREACH');
  if (coverage && !coverage.covered) compliance_flags.push('CURATOR_VAULT_CAPS_REDEMPTION_COVERAGE_SHORT');
  if (coverage && coverage.available_is_floor) compliance_flags.push('CURATOR_VAULT_CAPS_WITHDRAWABLE_INCOMPLETE');
  if (compliance_flags.length === 0) compliance_flags.push('CURATOR_VAULT_CAPS_WITHIN_MANDATE');

  return {
    output_payload: {
      profile,
      declared_context: { unit: 'minor', basis_points: true, rounding_rule: 'no division: relative comparisons are exact integer cross-multiplications (value * 10000 vs bp * total_assets_minor); reported shares are floored to integer basis points' },
      conservation: {
        reported_total_assets_minor: total,
        idle_plus_allocations_minor: Number(idlePlusAlloc),
        delta_minor: Number(conservationDelta),
        conserved,
      },
      cap_breaches,
      mandate_breaches,
      concentration: { largest_market: largest, herfindahl_bp2: herfindahl },
      coverage,
      verdict,
      warnings: [...compliance_flags],
      scope_note: SCOPE_NOTE,
      primary_text: 'Morpho docs, Liquidity curation concepts page, https://docs.morpho.org/curate/concepts/liquidity/, pinned edition 2026-10-30, sha256 e7b67e7064ef64eb747e2a2eef6a4c48337ed2a0598d7561d32aa3e8c7decbc7',
    },
    compliance_flags,
  };
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'pp', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const artifact = {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: unhashable === null ? await executionHash(pp, output_payload) : null,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    compute_mode: 'server',
    compute_proof_ready: 'deferred',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
  if (unhashable !== null) artifact.hash_refusal = { reason: unhashable.reason, detail: unhashable.detail };
  return artifact;
}
