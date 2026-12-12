import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-218-qm-points-and-fees';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'check_qm_points_and_fees',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Qualified Mortgage points-and-fees test per Reg Z §1026.43(e)(3).
// 2026 thresholds (Federal Register 2025-22773, effective 1 Jan 2026):
//   >= $137,958: 3% of loan amount
//   $82,775 -- $137,957.99: $4,139
//   $27,592 -- $82,774.99: 5% of loan amount
//   $17,245 -- $27,591.99: $1,380
//   < $17,245: 8% of loan amount
//
// Version-pinned fixture table with Federal Register citations.
// This node exists because agents reliably hallucinate current-year thresholds.
//
// Fail closed: a year that is given but not in the table below is refused with
// year_not_in_table (no fallback to the 2026 tiers); an omitted year defaults to 2026.
// A missing or non-numeric loan_amount / points_and_fees is refused with
// missing_required_input, never scored as zero.

// VERSION-PINNED QM POINTS-AND-FEES TIER TABLE
// Source: CFPB annual threshold updates under §1026.43(e)(3)(ii), published in
// the Federal Register each January. Thresholds indexed to CPI-U.
// History includes 2021-2027; update in a new yearly session.
//
// CONVERGED (REGZ-ART218-TABLE-CONVERGE-1, rides PR #1679): this table is the
// same regulatory schedule art-220-reg-z-threshold-lookup vendors (flat
// tier_N_* fields there, tiers[] here). Values and fr_citation strings are
// byte-converged to art-220's post-#1679 table; the intermediate tier bounds
// art-220 does not carry (tiers[1].threshold_min, tiers[3].threshold_min) are
// pinned to the same primary text art-220 pins: research/clause-snapshots/
// ART220-QM-HOEPA-THRESHOLDS-FR-2021-2026-2026-09-03.md (govinfo.gov full-text
// notices). DUP-TABLE-HASH-GATE-1 (scripts/check-shared-tables.mjs) enforces
// the convergence.
const QM_TIERS_BY_YEAR = {
  2021: {
    fr_citation: 'FR 2020-15900, 85 FR 50944',
    effective: '2021-01-01',
    tiers: [
      { threshold_min: 110260, limit_type: 'pct', limit_pct: 3.0, label: '>= $110,260: 3%' },
      { threshold_min: 66156, threshold_max: 110259.99, limit_type: 'fixed', limit_fixed: 3308, label: '$66,156 - $110,259.99: $3,308' },
      { threshold_min: 22052, threshold_max: 66155.99, limit_type: 'pct', limit_pct: 5.0, label: '$22,052 - $66,155.99: 5%' },
      { threshold_min: 13783, threshold_max: 22051.99, limit_type: 'fixed', limit_fixed: 1103, label: '$13,783 - $22,051.99: $1,103' },
      { threshold_max: 13782.99, limit_type: 'pct', limit_pct: 8.0, label: '< $13,783: 8%' },
    ],
  },
  2022: {
    fr_citation: 'FR 2021-23478, 86 FR 60357',
    effective: '2022-01-01',
    tiers: [
      { threshold_min: 114847, limit_type: 'pct', limit_pct: 3.0, label: '>= $114,847: 3%' },
      { threshold_min: 68908, threshold_max: 114846.99, limit_type: 'fixed', limit_fixed: 3445, label: '$68,908 - $114,846.99: $3,445' },
      { threshold_min: 22969, threshold_max: 68907.99, limit_type: 'pct', limit_pct: 5.0, label: '$22,969 - $68,907.99: 5%' },
      { threshold_min: 14356, threshold_max: 22968.99, limit_type: 'fixed', limit_fixed: 1148, label: '$14,356 - $22,968.99: $1,148' },
      { threshold_max: 14355.99, limit_type: 'pct', limit_pct: 8.0, label: '< $14,356: 8%' },
    ],
  },
  2023: {
    fr_citation: 'FR 2022-28023, 87 FR 78831',
    effective: '2023-01-01',
    tiers: [
      { threshold_min: 124331, limit_type: 'pct', limit_pct: 3.0, label: '>= $124,331: 3%' },
      { threshold_min: 74599, threshold_max: 124330.99, limit_type: 'fixed', limit_fixed: 3730, label: '$74,599 - $124,330.99: $3,730' },
      { threshold_min: 24866, threshold_max: 74598.99, limit_type: 'pct', limit_pct: 5.0, label: '$24,866 - $74,598.99: 5%' },
      { threshold_min: 15541, threshold_max: 24865.99, limit_type: 'fixed', limit_fixed: 1243, label: '$15,541 - $24,865.99: $1,243' },
      { threshold_max: 15540.99, limit_type: 'pct', limit_pct: 8.0, label: '< $15,541: 8%' },
    ],
  },
  2024: {
    fr_citation: 'FR 2023-20476, 88 FR 65113',
    effective: '2024-01-01',
    tiers: [
      { threshold_min: 130461, limit_type: 'pct', limit_pct: 3.0, label: '>= $130,461: 3%' },
      { threshold_min: 78277, threshold_max: 130460.99, limit_type: 'fixed', limit_fixed: 3914, label: '$78,277 - $130,460.99: $3,914' },
      { threshold_min: 26092, threshold_max: 78276.99, limit_type: 'pct', limit_pct: 5.0, label: '$26,092 - $78,276.99: 5%' },
      { threshold_min: 16308, threshold_max: 26091.99, limit_type: 'fixed', limit_fixed: 1305, label: '$16,308 - $26,091.99: $1,305' },
      { threshold_max: 16307.99, limit_type: 'pct', limit_pct: 8.0, label: '< $16,308: 8%' },
    ],
  },
  2025: {
    fr_citation: 'FR 2024-27553, 89 FR 95080',
    effective: '2025-01-01',
    tiers: [
      { threshold_min: 134841, limit_type: 'pct', limit_pct: 3.0, label: '>= $134,841: 3%' },
      { threshold_min: 80905, threshold_max: 134840.99, limit_type: 'fixed', limit_fixed: 4045, label: '$80,905 - $134,840.99: $4,045' },
      { threshold_min: 26968, threshold_max: 80904.99, limit_type: 'pct', limit_pct: 5.0, label: '$26,968 - $80,904.99: 5%' },
      { threshold_min: 16855, threshold_max: 26967.99, limit_type: 'fixed', limit_fixed: 1348, label: '$16,855 - $26,967.99: $1,348' },
      { threshold_max: 16854.99, limit_type: 'pct', limit_pct: 8.0, label: '< $16,855: 8%' },
    ],
  },
  2026: {
    fr_citation: 'FR 2025-22773, 90 FR 57890',
    effective: '2026-01-01',
    tiers: [
      { threshold_min: 137958, limit_type: 'pct', limit_pct: 3.0, label: '>= $137,958: 3%' },
      { threshold_min: 82775, threshold_max: 137957.99, limit_type: 'fixed', limit_fixed: 4139, label: '$82,775 - $137,957.99: $4,139' },
      { threshold_min: 27592, threshold_max: 82774.99, limit_type: 'pct', limit_pct: 5.0, label: '$27,592 - $82,774.99: 5%' },
      { threshold_min: 17245, threshold_max: 27591.99, limit_type: 'fixed', limit_fixed: 1380, label: '$17,245 - $27,591.99: $1,380' },
      { threshold_max: 17244.99, limit_type: 'pct', limit_pct: 8.0, label: '< $17,245: 8%' },
    ],
  },
  2027: {
    fr_citation: 'FR 2026-25165, 91 FR 80837',
    effective: '2027-01-01',
    tiers: [
      { threshold_min: 143215, limit_type: 'pct', limit_pct: 3.0, label: '>= $143,215: 3%' },
      { threshold_min: 85929, threshold_max: 143214.99, limit_type: 'fixed', limit_fixed: 4296, label: '$85,929 - $143,214.99: $4,296' },
      { threshold_min: 28643, threshold_max: 85928.99, limit_type: 'pct', limit_pct: 5.0, label: '$28,643 - $85,928.99: 5%' },
      { threshold_min: 17902, threshold_max: 28642.99, limit_type: 'fixed', limit_fixed: 1432, label: '$17,902 - $28,642.99: $1,432' },
      { threshold_max: 17901.99, limit_type: 'pct', limit_pct: 8.0, label: '< $17,902: 8%' },
    ],
  },
};

// Single-writer export (REGZ-TABLE-SINGLE-WRITER-3): the node page's QM_TABLES block is
// generated from this object by scripts/check-art218-table-parity.mjs; the page never
// hand-maintains a second copy of these constants.
export const THRESHOLD_TABLES = QM_TIERS_BY_YEAR;

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }
function isNumeric(v) {
  if (typeof v === 'number') return Number.isFinite(v);
  return typeof v === 'string' && v.trim() !== '' && Number.isFinite(Number(v));
}
function r2(v) { return Number.isFinite(v) ? Math.round(v * 100) / 100 : 0; }

// Exact "do not exceed" comparison in scaled integers (BigInt), immune to binary-float
// noise: each amount is read as its decimal value to 10 places (toFixed removes the
// ~1e-13 representation error of a value such as 4140.01) and scaled by 1e10.
//   pct tier:   fees <= loan * pct / 100   <=>   fees_s * 10000 <= loan_s * (pct * 100)
//   fixed tier: fees <= limit_fixed
// Amounts too large for toFixed to print positionally fall back to the plain float compare.
const SCALE_DIGITS = 10;
function scaled(v) {
  if (!Number.isFinite(v) || Math.abs(v) >= 1e15) return null;
  const s = v.toFixed(SCALE_DIGITS);
  const neg = s.startsWith('-');
  const [ip, fp] = (neg ? s.slice(1) : s).split('.');
  const n = BigInt(ip + fp);
  return neg ? -n : n;
}
function withinCapExactly(points_and_fees, loan_amount, tier) {
  const feesS = scaled(points_and_fees);
  if (tier.limit_type === 'pct') {
    const loanS = scaled(loan_amount);
    if (feesS === null || loanS === null) return points_and_fees <= loan_amount * tier.limit_pct / 100;
    return feesS * 10000n <= loanS * BigInt(Math.round(tier.limit_pct * 100));
  }
  const capS = scaled(tier.limit_fixed);
  if (feesS === null || capS === null) return points_and_fees <= tier.limit_fixed;
  return feesS <= capS;
}

function findTier(loan_amount, tiers) {
  for (const tier of tiers) {
    const min = typeof tier.threshold_min === 'number' ? tier.threshold_min : 0;
    const max = typeof tier.threshold_max === 'number' ? tier.threshold_max : Infinity;
    if (loan_amount >= min && loan_amount <= max) return tier;
  }
  return null;
}

export function compute(pp) {
  pp = pp || {};

  // Fail closed on a missing answer (the manifest requires loan_amount and
  // points_and_fees): an absent, null or non-numeric amount is never scored as zero,
  // which would silently report a pass.
  const missing = [];
  if (!isNumeric(pp.loan_amount)) missing.push('loan_amount');
  if (!isNumeric(pp.points_and_fees)) missing.push('points_and_fees');
  if (missing.length > 0) {
    return {
      output_payload: {
        pass: false, error: 'missing_required_input', missing,
        note: 'loan_amount and points_and_fees must each be a finite number; a missing answer is never treated as zero.',
      },
      compliance_flags: ['QM_REQUIRED_INPUT_MISSING'],
    };
  }

  // Both amounts were validated above, so Number() cannot yield NaN here.
  const loan_amount = Number(pp.loan_amount);
  const points_and_fees = Number(pp.points_and_fees);
  // The default year (absent or null) is 2026. A year that is given must be in the
  // table: no fallback to another year's tiers (art-220 year_not_in_table shape).
  const yearRaw = pp.year ?? 2026;
  const year = isNumeric(yearRaw) ? Math.round(Number(yearRaw)) : null;

  const yearData = year === null ? null : QM_TIERS_BY_YEAR[year];
  if (!yearData) {
    const available_years = Object.keys(QM_TIERS_BY_YEAR).map(Number).sort((a, b) => a - b);
    return {
      output_payload: {
        pass: false, error: 'year_not_in_table', year, available_years,
        note: 'Only years ' + available_years[0] + '-' + available_years[available_years.length - 1] + ' are in this version-pinned table.',
      },
      compliance_flags: ['LOOKUP_YEAR_UNAVAILABLE'],
    };
  }
  const tier = findTier(loan_amount, yearData.tiers);

  if (!tier) {
    return {
      output_payload: {
        pass: false, error: 'no_tier_matched', loan_amount: r2(loan_amount),
        points_and_fees: r2(points_and_fees), year,
      },
      compliance_flags: ['QM_TIER_LOOKUP_FAILED'],
    };
  }

  // A covered transaction is not a qualified mortgage unless total points and fees
  // "do not exceed" the cap (see the node metadata for the rule). The cap is compared EXACTLY: no
  // nearest-cent rounding of the cap and no half-cent slack. `limit` below is the
  // cent-rounded DISPLAY of the cap only; it never decides pass.
  const limit = tier.limit_type === 'pct'
    ? r2(loan_amount * tier.limit_pct / 100)
    : tier.limit_fixed;

  const pass = withinCapExactly(points_and_fees, loan_amount, tier);
  const headroom = r2(limit - points_and_fees);

  const compliance_flags = [];
  if (!pass) compliance_flags.push('QM_POINTS_AND_FEES_EXCEEDED');

  const output_payload = {
    pass,
    points_and_fees: r2(points_and_fees),
    loan_amount: r2(loan_amount),
    year,
    tier_label: tier.label,
    limit_type: tier.limit_type,
    limit_pct: tier.limit_type === 'pct' ? tier.limit_pct : null,
    limit_fixed: tier.limit_type === 'fixed' ? tier.limit_fixed : null,
    limit: limit,
    headroom,
    fr_citation: yearData.fr_citation,
    effective_date: yearData.effective,
    regulatory_basis: 'Reg Z §1026.43(e)(3)(ii), QM points-and-fees test',
    note: 'Thresholds are version-pinned. Run lookup_reg_z_thresholds for year-by-year table. Points-and-fees definition: §1026.32(b)(1). Confirm current thresholds at consumerfinance.gov/rules-policy/final-rules.',
  };

  return { output_payload, compliance_flags };
}

// Hashability walk: mirrors the classes _hash.mjs assertIJson() refuses (non-finite number,
// unsafe integer, nesting past MAX_DEPTH, more values than MAX_ELEMENTS). Reports path and
// kind only, never the value; null when the subtree is safe to hash.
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
  // The walked object is the exact execution_hash preimage. When the shared canonicalizer
  // would refuse it, mint the artifact with a null execution_hash and the reason beside it
  // instead of letting the hash throw.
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
