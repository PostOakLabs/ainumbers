import { executionHash } from './_hash.mjs';

// CONTRACT: a grade is issued only when all twelve questions (q1..q12) carry a valid answer
// ('yes', 'partial' or 'no'). A missing, null or otherwise invalid answer makes the verdict
// INDETERMINATE: no grade, no score, and output_payload.missing_answers lists the question ids
// that were not validly answered. An unanswered question is never scored as a "no".
// Fully answered input grades exactly as before (A to F).

const TOOL_ID = 'art-28-mcp-server-deployability-diagnostic';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'run_mcp_deployability_diagnostic',
  mandate_type: 'agent_guardrail_mandate',
  gpu: false,
};

// 4 domains × 3 questions = 12 (q1–q12)
const DOMAINS = [
  { id: 'defs',      label: 'Tool Definitions & Schemas', qs: ['q1','q2','q3'] },
  { id: 'transport', label: 'Transport & Auth',            qs: ['q4','q5','q6'] },
  { id: 'security',  label: 'Security Hygiene',            qs: ['q7','q8','q9'] },
  { id: 'ops',       label: 'Operations',                  qs: ['q10','q11','q12'] },
];

const VALUES = { yes: 2, partial: 1, no: 0 };

function grade(pct) {
  return pct >= 85 ? 'A' : pct >= 70 ? 'B' : pct >= 55 ? 'C' : pct >= 40 ? 'D' : 'F';
}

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
        score_pct: null,
        domain_scores: null,
        gaps: [],
        all_answered: false,
        is_deployable: false,
        missing_answers,
      },
      compliance_flags: ['MCP_DEPLOYABILITY_INDETERMINATE'],
    };
  }

  let total = 0, max = 0;
  const domain_scores = {};
  const gaps = [];
  const all_answered = true;

  let qn = 0;
  for (const d of DOMAINS) {
    let t = 0, m = 0;
    for (const q of d.qs) {
      qn++;
      const v = pp[q];
      t += VALUES[v];
      m += 2;
      if (v !== 'yes') gaps.push({ question: q, domain: d.id, severity: v === 'no' ? 'no' : 'partial' });
    }
    domain_scores[d.id] = { label: d.label, pct: Math.round(100 * t / m) };
    total += t;
    max += m;
  }

  const score_pct = Math.round(100 * total / max);
  const g = grade(score_pct);
  const is_deployable = g === 'A' || g === 'B';

  const compliance_flags = ['MCP_DEPLOYABILITY_SCORED'];
  if (is_deployable) compliance_flags.push('MCP_SERVER_DEPLOYABLE');
  if (!is_deployable) compliance_flags.push('MCP_SERVER_NOT_DEPLOYABLE');
  if (domain_scores.defs.pct < 70) compliance_flags.push('TOOL_DEFINITIONS_GAP');
  if (domain_scores.transport.pct < 70) compliance_flags.push('TRANSPORT_AUTH_GAP');
  if (domain_scores.security.pct < 70) compliance_flags.push('SECURITY_HYGIENE_GAP');
  if (domain_scores.ops.pct < 70) compliance_flags.push('OPERATIONS_GAP');

  const output_payload = { verdict: g, score_pct, domain_scores, gaps, all_answered, is_deployable };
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
