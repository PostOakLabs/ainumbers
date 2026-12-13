import { executionHash } from './_hash.mjs';

// CONTRACT: a grade is issued only when all twelve questions (q1..q12) carry a valid answer
// ('yes', 'partial' or 'no'). A missing, null or otherwise invalid answer makes the verdict
// INDETERMINATE: no grade, no score, and output_payload.missing_answers lists the question ids
// that were not validly answered. An unanswered question is never scored as a "no".
// Fully answered input grades exactly as before (A to F).

const TOOL_ID = '503-canton-tokenization-readiness-diagnostic';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'diagnose_canton_readiness',
  mandate_type: 'readiness_diagnostic',
  gpu: false,
};

const DOMAINS = [
  { key: 'settlement_ops',      weight: 20, qs: ['q1','q2'] },
  { key: 'custody_eligibility', weight: 18, qs: ['q3','q4'] },
  { key: 'cash_leg',            weight: 18, qs: ['q5','q6'] },
  { key: 'privacy_disclosure',  weight: 14, qs: ['q7','q8'] },
  { key: 'aml_kya',             weight: 15, qs: ['q9','q10'] },
  { key: 'capital_governance',  weight: 15, qs: ['q11','q12'] },
];

const GAP_THRESHOLDS = {
  settlement_ops:      10,
  custody_eligibility:  9,
  cash_leg:             9,
  privacy_disclosure:   7,
  aml_kya:              7.5,
  capital_governance:   7.5,
};

const GAP_FLAG_KEYS = {
  settlement_ops:      'SETTLEMENT_OPS_GAP',
  custody_eligibility: 'CUSTODY_ELIGIBILITY_GAP',
  cash_leg:            'CASH_LEG_GAP',
  privacy_disclosure:  'PRIVACY_DISCLOSURE_GAP',
  aml_kya:             'AML_KYA_GAP',
  capital_governance:  'CAPITAL_GOVERNANCE_GAP',
};

function getGrade(score) {
  if (score >= 85) return 'A';
  if (score >= 70) return 'B';
  if (score >= 55) return 'C';
  if (score >= 40) return 'D';
  if (score >= 25) return 'E';
  return 'F';
}

// A question is answered only by one of these three strings. Anything else (absent, null,
// boolean, number, any other string) is an unanswered question, never a "no".
export const VALID_ANSWERS = ['yes', 'partial', 'no'];
const ALL_QS = DOMAINS.flatMap(d => d.qs);

export function compute(rawPp) {
  // Own-property read only: an inherited or prototype-named key is never an answer.
  const src = (rawPp !== null && typeof rawPp === 'object' && !Array.isArray(rawPp)) ? rawPp : {};
  const pp = {};
  for (const q of ALL_QS) {
    pp[q] = Object.prototype.hasOwnProperty.call(src, q) ? src[q] : undefined;
  }

  // Missing, null or invalid answer => INDETERMINATE: no grade, no implied "no".
  const missing_answers = ALL_QS.filter(q => !(typeof pp[q] === 'string' && VALID_ANSWERS.includes(pp[q])));
  if (missing_answers.length > 0) {
    return {
      output_payload: {
        verdict: 'INDETERMINATE',
        total_score: null,
        domain_scores: null,
        gaps: [],
        missing_answers,
      },
      compliance_flags: ['CANTON_READINESS_INDETERMINATE'],
    };
  }

  const domain_scores = {};
  const gaps = [];

  for (const d of DOMAINS) {
    const yesCount = d.qs.filter(q => pp[q] === 'yes').length;
    const dScore = (yesCount / 2) * d.weight;
    domain_scores[d.key] = dScore;
    if (dScore < GAP_THRESHOLDS[d.key]) {
      gaps.push(d.key);
    }
  }

  const total_score = +Object.values(domain_scores).reduce((a, b) => a + b, 0).toFixed(1);
  const grade = getGrade(total_score);
  const isReady = grade === 'A' || grade === 'B';

  const compliance_flags = ['CANTON_READINESS_SCORED'];
  if (isReady) compliance_flags.push('CANTON_READY');
  if (!isReady) compliance_flags.push('NOT_CANTON_READY');

  for (const [key, flagKey] of Object.entries(GAP_FLAG_KEYS)) {
    if (gaps.includes(key)) compliance_flags.push(flagKey);
  }

  const output_payload = { verdict: grade, total_score, domain_scores, gaps };
  return { output_payload, compliance_flags };
}

// Hashability walk (D6): mirrors what _hash.mjs refuses (non-finite number, unsafe integer,
// nesting past MAX_DEPTH, more than MAX_ELEMENTS values). Path and kind only, never the value.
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
  // The walked object is the exact execution_hash preimage. On a hit mint a refusal artifact
  // (execution_hash null + hash_refusal) instead of letting the canonicalizer throw.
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
