import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-364-compute-lcr-nsfr-leverage';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_lcr_nsfr_leverage',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Basel III Liquidity Coverage Ratio (BCBS 238), Net Stable Funding Ratio (BCBS 295), and
// Leverage Ratio (BCBS 270, finalised in Basel III: Finalising post-crisis reforms, BCBS d424,
// Dec 2017) point-in-time calculators, ported from the shipped tools/469-lcr-calculator.html,
// tools/470-nsfr-calculator.html, and tools/471-leverage-ratio-calculator.html. The fixtures,
// not byte-parity with the tool pages, are the gate: the HQLA cap and Level 2B haircut logic
// below follows the Basel Framework text and the tool-469 page mirrors it. Deterministic
// point calculation from caller-supplied positions/factors, NOT a Monte Carlo stress
// distribution -- see sim-01-lcr-nsfr-liquidity-stress-test for the stochastic path
// simulator (1,000 paths, P5-P95, breach probability); this kernel is its deterministic
// point-calculation companion.
//
// Basel Framework sources (https://www.bis.org/basel_framework/):
//   LCR30.36 -- the maximum adjusted Level 2B is 15/85 times the sum of adjusted Level 1 and
//     Level 2A, or, where the 40% cap is binding, 1/4 times adjusted Level 1 (both after
//     haircuts): l2bCap = min(15/85 * (l1 + l2a), 15/60 * l1).
//   LCR30.45 -- Level 2B haircuts by category: RMBS 25%, corporate debt 50%, common equity 50%.
//   LEV40 / RBC40.4 -- the G-SIB leverage ratio buffer is 50% of the bucket's higher loss
//     absorbency requirement (BCBS d424 leverage para 9; RBC40.4 Table 1: buckets 1-5 =
//     1.0 / 1.5 / 2.0 / 2.5 / 3.5% of RWA), so 0.5 / 0.75 / 1.0 / 1.25 / 1.75%.
//   LCR30.31 / LCR30.41 -- Level 1 is an enumerated list; a level the kernel cannot place is
//     excluded from HQLA with a flag, never defaulted to Level 1.
//
// Pure ECMA-262 arithmetic only -- no Date.now/new Date(), no Math.random. Ratios and
// dollar figures rounded to 2 decimals (r2) only at declared output boundaries; a
// zero-denominator ratio is reported as null (finite gate: never NaN/Infinity).

const HQLA_HAIRCUTS = { l1: 0, l2a: 0.15 };
// Level 2B haircut by category (LCR30.45(1)-(3)). A Level 2B position with no or an unknown
// category takes the conservative 50% and raises a flag (legacy inputs carried no category).
const L2B_CATEGORY_HAIRCUTS = { rmbs: 0.25, corporate_debt: 0.50, equity: 0.50 };
const L2B_DEFAULT_HAIRCUT = 0.50;

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }
function r2(v) { return (v === null || !Number.isFinite(v)) ? null : Math.round(v * 100) / 100; }
function arr(v) { return Array.isArray(v) ? v : []; }
function isPlainObject(v) { return v !== null && typeof v === 'object' && !Array.isArray(v); }
// A required section counts as supplied only when it is a non-empty plain object.
function isFilledSection(v) { return isPlainObject(v) && Object.keys(v).length > 0; }

function computeLcr(lcrInput, flags) {
  let l1 = 0, l2a = 0, l2b = 0;
  for (const h of arr(lcrInput.hqla_positions)) {
    const level = h && h.level;
    const mv = Math.max(0, safeNum(h && h.market_value_musd, 0));
    if (level === 'l1') l1 += mv;
    else if (level === 'l2a') l2a += mv * (1 - HQLA_HAIRCUTS.l2a);
    else if (level === 'l2b') {
      const cat = h.category;
      const known = typeof cat === 'string' && Object.prototype.hasOwnProperty.call(L2B_CATEGORY_HAIRCUTS, cat);
      if (!known) flags.l2bDefaulted = true;
      l2b += mv * (1 - (known ? L2B_CATEGORY_HAIRCUTS[cat] : L2B_DEFAULT_HAIRCUT));
    } else {
      flags.levelExcluded = true; // eligible 0: not counted at any level
    }
  }

  const rawTotal = l1 + l2a + l2b;
  let hqlaTotal = 0;
  if (rawTotal > 0) {
    // LCR30.36: Level 2B cap on adjusted amounts, then Level 2 combined 40% (L2A <= 2/3 L1 - L2B).
    const l2bCap = Math.min((15 / 85) * (l1 + l2a), (15 / 60) * l1);
    const l2bUsed = Math.min(l2b, l2bCap);
    const l2aMax = (2 / 3) * l1 - l2bUsed;
    const l2aUsed = Math.min(l2a, Math.max(0, l2aMax));
    hqlaTotal = l1 + l2aUsed + l2bUsed;
  }

  const outflows = arr(lcrInput.outflows).map((o) => ({
    label: (o && o.label) || '',
    balance_musd: Math.max(0, safeNum(o && o.balance_musd, 0)),
    rate_pct: Math.min(100, Math.max(0, safeNum(o && o.rate_pct, 0))),
  }));
  const grossOut = outflows.reduce((s, o) => s + o.balance_musd * o.rate_pct / 100, 0);

  const inflows = arr(lcrInput.inflows).map((i) => ({
    label: (i && i.label) || '',
    balance_musd: Math.max(0, safeNum(i && i.balance_musd, 0)),
    rate_pct: Math.min(100, Math.max(0, safeNum(i && i.rate_pct, 0))),
  }));
  const grossIn = inflows.reduce((s, i) => s + i.balance_musd * i.rate_pct / 100, 0);

  const inflowCap = grossOut * 0.75;
  const netInflows = Math.min(grossIn, inflowCap);
  const nco = Math.max(grossOut - netInflows, 0);
  const lcrRatio = nco > 0 ? hqlaTotal / nco : null;

  return {
    hqla_total_musd: r2(hqlaTotal),
    gross_outflows_musd: r2(grossOut),
    gross_inflows_musd: r2(grossIn),
    inflow_cap_musd: r2(inflowCap),
    net_inflows_musd: r2(netInflows),
    net_cash_outflows_musd: r2(nco),
    lcr_pct: lcrRatio === null ? null : r2(lcrRatio * 100),
    lcr_compliant: lcrRatio === null ? true : lcrRatio >= 1,
    lcr_surplus_shortfall_musd: r2(hqlaTotal - nco),
  };
}

function computeNsfr(nsfrInput) {
  const asfItems = arr(nsfrInput.asf_items).map((a) => ({
    label: (a && a.label) || '',
    amount_musd: Math.max(0, safeNum(a && a.amount_musd, 0)),
    factor_pct: Math.min(100, Math.max(0, safeNum(a && a.factor_pct, 0))),
  }));
  const totalAsf = asfItems.reduce((s, a) => s + a.amount_musd * a.factor_pct / 100, 0);

  const rsfItems = arr(nsfrInput.rsf_items).map((r) => ({
    label: (r && r.label) || '',
    amount_musd: Math.max(0, safeNum(r && r.amount_musd, 0)),
    factor_pct: Math.min(100, Math.max(0, safeNum(r && r.factor_pct, 0))),
  }));
  const totalRsf = rsfItems.reduce((s, r) => s + r.amount_musd * r.factor_pct / 100, 0);

  const nsfrRatio = totalRsf > 0 ? totalAsf / totalRsf : null;

  return {
    total_asf_musd: r2(totalAsf),
    total_rsf_musd: r2(totalRsf),
    nsfr_pct: nsfrRatio === null ? null : r2(nsfrRatio * 100),
    nsfr_compliant: nsfrRatio === null ? true : nsfrRatio >= 1,
  };
}

// G-SIB higher-loss-absorbency (HLA) requirement by bucket, % of RWA (RBC40.4 Table 1).
// Bucket 5 is defined at 3.5% of RWA; consult the applicable FSB list for occupancy and
// effective dates. RBC40.5 provides for adding another bucket if bucket 5 becomes populated.
// The leverage ratio buffer is 50% of the bucket's HLA requirement (BCBS d424 leverage
// para 9; Basel Framework LEV40). Bucket 0 = not a G-SIB, buffer 0.
const HLA_RATE_PCT = { 1: 1.0, 2: 1.5, 3: 2.0, 4: 2.5, 5: 3.5 };

// Fail-closed bucket read: absent (undefined) means non-G-SIB (0); anything else must be an
// integer number 0..5, otherwise the bucket is invalid and never defaulted or extrapolated.
function readGsibBucket(v) {
  if (v === undefined) return { ok: true, bucket: 0 };
  if (typeof v === 'number' && Number.isInteger(v) && v >= 0 && v <= 5) return { ok: true, bucket: v };
  return { ok: false, bucket: 0 };
}

function computeLeverage(levInput) {
  const cet1 = Math.max(0, safeNum(levInput.cet1_musd, 0));
  const at1 = Math.max(0, safeNum(levInput.at1_musd, 0));
  const tier1 = cet1 + at1;
  const bucketRead = readGsibBucket(levInput.gsib_bucket);
  const gsibBucket = bucketRead.bucket;
  const lrBufferPct = gsibBucket > 0 ? 0.5 * HLA_RATE_PCT[gsibBucket] : 0;
  const minLrPct = 3.0 + lrBufferPct;

  const obs = Math.max(0, safeNum(levInput.onbs_exposure_musd, 0));
  const deriv = Math.max(0, safeNum(levInput.derivative_exposure_musd, 0));
  const sft = Math.max(0, safeNum(levInput.sft_exposure_musd, 0));
  const offbs = Math.max(0, safeNum(levInput.offbs_exposure_musd, 0));
  const other = Math.max(0, safeNum(levInput.other_exposure_musd, 0));
  const totalExp = obs + deriv + sft + offbs + other;

  const lr = totalExp > 0 ? (tier1 / totalExp) * 100 : null;

  return {
    tier1_capital_musd: r2(tier1),
    total_exposure_musd: r2(totalExp),
    leverage_ratio_pct: r2(lr),
    min_leverage_ratio_pct: r2(minLrPct),
    // Undefined ratio (no positive exposure measure) is not a pass: null, routed to INDETERMINATE in compute().
    leverage_ratio_compliant: lr === null ? null : lr >= minLrPct,
    gsib_leverage_buffer_pct: r2(lrBufferPct),
    _gsib_bucket_invalid: !bucketRead.ok,
  };
}

export function compute(pp) {
  pp = isPlainObject(pp) ? pp : {};

  // Fail-closed on missing input: lcr, nsfr and leverage are required (manifest input_schema).
  // A section that is absent, null, empty or whitespace-only is not evidence of compliance:
  // the verdict is INDETERMINATE, never a vacuous pass.
  const missing_required_fields = [];
  if (!isFilledSection(pp.lcr)) missing_required_fields.push('lcr');
  if (!isFilledSection(pp.nsfr)) missing_required_fields.push('nsfr');
  if (!isFilledSection(pp.leverage)) missing_required_fields.push('leverage');

  const hqlaFlags = { l2bDefaulted: false, levelExcluded: false };
  const lcr = computeLcr(isPlainObject(pp.lcr) ? pp.lcr : {}, hqlaFlags);
  const nsfr = computeNsfr(isPlainObject(pp.nsfr) ? pp.nsfr : {});
  const leverage = computeLeverage(isPlainObject(pp.leverage) ? pp.leverage : {});
  const gsibBucketInvalid = leverage._gsib_bucket_invalid === true;
  delete leverage._gsib_bucket_invalid;

  const compliance_flags = [];
  if (gsibBucketInvalid) {
    // Fail-closed: a bucket outside the integers 0..5 is not evidence of any buffer. No
    // compliance verdict is reported for leverage; the invalid field is named.
    leverage.leverage_ratio_compliant = null;
    if (missing_required_fields.indexOf('leverage.gsib_bucket') === -1) missing_required_fields.push('leverage.gsib_bucket');
    compliance_flags.push('GSIB_BUCKET_INVALID_INDETERMINATE');
  }
  if (leverage.leverage_ratio_pct === null && missing_required_fields.indexOf('leverage') === -1) {
    // Zero leverage exposure: the ratio is undefined, so no verdict (existing INDETERMINATE path).
    missing_required_fields.push('leverage.total_exposure_musd');
  }
  if (missing_required_fields.length > 0) {
    // A missing section reports no compliance verdict (null), not the vacuous true.
    if (missing_required_fields.indexOf('lcr') !== -1) lcr.lcr_compliant = null;
    if (missing_required_fields.indexOf('nsfr') !== -1) nsfr.nsfr_compliant = null;
    if (missing_required_fields.indexOf('leverage') !== -1) leverage.leverage_ratio_compliant = null;
    compliance_flags.push('INPUT_MISSING_INDETERMINATE');
  }
  if (lcr.lcr_compliant === false) compliance_flags.push('LCR_BELOW_100PCT_DEFICIENT');
  if (nsfr.nsfr_compliant === false) compliance_flags.push('NSFR_BELOW_100PCT_DEFICIENT');
  if (leverage.leverage_ratio_compliant === false) compliance_flags.push('LEVERAGE_RATIO_BELOW_MINIMUM_DEFICIENT');
  if (compliance_flags.length === 0) compliance_flags.push('ALL_THREE_RATIOS_COMPLIANT');
  if (hqlaFlags.levelExcluded) compliance_flags.push('HQLA_LEVEL_UNRECOGNISED_EXCLUDED');
  if (hqlaFlags.l2bDefaulted) compliance_flags.push('HQLA_L2B_CATEGORY_DEFAULTED_50PCT');

  const output_payload = {
    lcr,
    nsfr,
    leverage,
    regulatory_basis: 'Basel III Liquidity Coverage Ratio (BCBS 238); Net Stable Funding Ratio (BCBS 295); Leverage Ratio (BCBS 270, finalised in Basel III: Finalising post-crisis reforms, BCBS d424, Dec 2017).',
    note: 'Deterministic point calculation from caller-supplied positions and regulatory factors for a single reporting date. For a stochastic multi-scenario liquidity stress distribution, use sim-01-lcr-nsfr-liquidity-stress-test.',
  };
  if (missing_required_fields.length > 0) {
    output_payload.verdict = 'INDETERMINATE';
    output_payload.missing_required_fields = missing_required_fields;
  }
  if (hqlaFlags.levelExcluded || hqlaFlags.l2bDefaulted) {
    output_payload.manual_review_required = true;
    output_payload.review_reasons = [];
    if (hqlaFlags.levelExcluded) output_payload.review_reasons.push('HQLA position with an unrecognised level excluded from HQLA (eligible 0); supply l1, l2a or l2b.');
    if (hqlaFlags.l2bDefaulted) output_payload.review_reasons.push('Level 2B position without a recognised category taken at the conservative 50% haircut; supply category rmbs, corporate_debt or equity.');
  }

  return { output_payload, compliance_flags };
}

// Walks the exact execution_hash preimage for values the shared canonicalizer refuses:
// non-finite or unsafe numbers, BigInt, nesting past MAX_DEPTH, more values than MAX_ELEMENTS.
// Reports { reason, detail } with path and kind only, never the value; null when safe to hash.
const HASH_MAX_DEPTH = 512;        // _hash.mjs MAX_DEPTH
const HASH_MAX_ELEMENTS = 1000000; // _hash.mjs MAX_ELEMENTS

function findHashRefusal(v, path, depth, budget) {
  if (depth > budget.maxDepth) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_deep' };
  if (++budget.n > budget.maxElements) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_many_values' };
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': non_finite' };
    if (Number.isInteger(v) && !Number.isSafeInteger(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': unsafe_integer' };
    return null;
  }
  if (typeof v === 'bigint') return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': bigint' };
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

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  // Backstop: when the canonicalizer would refuse the preimage, mint a null execution_hash with
  // the reason beside it instead of letting the hash throw.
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
    compute_proof_ready: 'deferred',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
  if (unhashable !== null) artifact.hash_refusal = { reason: unhashable.reason, detail: unhashable.detail };
  return artifact;
}
