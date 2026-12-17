import { executionHash } from './_hash.mjs';

// art-865-stripe-payout-gl-recon: ties each automatic payout in a caller-supplied payment
// processor balance-transaction export to its itemized rows, and to caller-declared bank
// deposit and GL clearing totals. Integer minor units only (BigInt sums inside, safe
// integers at the boundary). The node never fetches anything, holds no keys and moves no
// money: every amount is the caller's declaration, recomputed and compared here.
//
// DETERMINISM: compute() is a pure function of pp. No clock, no randomness, no network, no
// TextEncoder/atob/btoa/URL (the zkVM guest is a strict subset of a browser global scope).

const TOOL_ID = 'art-865-stripe-payout-gl-recon';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'reconcile_stripe_payout_gl',
  mandate_type: 'attestation_mandate', gpu: false,
};

const MAX_ROWS = 5000;
const MAX_PAYOUTS = 500;
const MAX_SAFE = BigInt(Number.MAX_SAFE_INTEGER);
const FORBIDDEN_KEYS = ['__proto__', 'constructor', 'prototype'];
const ID_RE = /^[A-Za-z0-9_]{1,64}$/;
const CODE_RE = /^[a-z_]{1,64}$/;

const TOP_KEYS = ['currency', 'run_label', 'transactions', 'payouts'];
const ROW_KEYS = ['balance_transaction_id', 'automatic_payout_id', 'reporting_category', 'type', 'amount', 'fee', 'net', 'currency', 'available_on'];
const PAYOUT_KEYS = ['payout_id', 'payout_amount', 'bank_deposit_total', 'gl_clearing_total', 'payout_status'];
// Optional declared state of the payout. failed and canceled force INDETERMINATE: the itemized
// rows of a payout that did not complete cannot be tied out to a bank deposit.
const PAYOUT_STATUSES = ['paid', 'pending', 'in_transit', 'failed', 'canceled'];
const PII_RE = /(name|email|address|phone|card_|customer|shipping|description|statement_descriptor|metadata)/;
const SCOPE_RE = /(key|secret|token|password|create_payout|create_transfer|send_payout|move_funds)/;

// Category list as published by the processor's reporting-category reference.
const KNOWN_CATEGORIES = [
  'charge', 'charge_failure', 'dispute', 'dispute_reversal', 'partial_capture_reversal', 'refund', 'refund_failure',
  'anticipation_repayment', 'climate_order_purchase', 'climate_order_refund', 'contribution', 'currency_conversion',
  'fee', 'other_adjustment', 'payment_network_reserve_hold', 'payment_network_reserve_release', 'payout',
  'payout_minimum_balance_hold', 'payout_minimum_balance_release', 'payout_reversal', 'revenue_share', 'reward',
  'risk_reserved_funds', 'stripe_balance_payment_debit', 'stripe_balance_payment_debit_reversal', 'tax', 'tax_fund',
  'tax_withholding', 'topup', 'topup_reversal', 'unreconciled_customer_funds', 'issuing_authorization_hold',
  'issuing_authorization_release', 'issuing_disbursement', 'issuing_dispute', 'issuing_dispute_fraud_liability_debit',
  'issuing_dispute_provisional_credit', 'issuing_dispute_provisional_credit_reversal', 'issuing_transaction',
  'advance', 'advance_funding', 'connect_collection_transfer', 'connect_reserved_funds', 'platform_earning',
  'platform_earning_refund', 'transfer', 'transfer_reversal', 'fee_credit_funding',
];
/** @type {Array<[string, string[]]>} */
const BUCKETS = [
  ['charges', ['charge', 'charge_failure', 'partial_capture_reversal']],
  ['refunds', ['refund', 'refund_failure']],
  ['disputes', ['dispute', 'dispute_reversal']],
  ['reserves', ['risk_reserved_funds', 'payment_network_reserve_hold', 'payment_network_reserve_release', 'payout_minimum_balance_hold', 'payout_minimum_balance_release', 'connect_reserved_funds']],
  ['fee_rows', ['fee', 'tax']],
];
const BUCKET_NAMES = ['charges', 'refunds', 'disputes', 'reserves', 'fee_rows', 'other', 'unknown'];
const IDENTITIES = ['ROW_NET', 'BATCH_NET', 'PAYOUT_ROW', 'BANK_DEPOSIT', 'GL_CLEARING'];
const BREAK_FLAG = { ROW_NET: 'SPGR_ROW_NET_BREAK', BATCH_NET: 'SPGR_BATCH_NET_BREAK', PAYOUT_ROW: 'SPGR_PAYOUT_ROW_BREAK', BANK_DEPOSIT: 'SPGR_BANK_BREAK', GL_CLEARING: 'SPGR_GL_BREAK' };

const FENCE = 'An internal tie-out aid: a deterministic recalculation that flags variances between a caller-supplied balance-transaction export, the caller\'s bank deposits and the caller\'s GL clearing entries. Every amount is the caller\'s declaration. It is not tax-notice, penalty-abatement or audit evidence, not an accounting opinion and not advice. It never contacts the processor, holds no keys and moves no money.';

const NOT_PROVEN = [
  'The export is caller-supplied; its completeness and authenticity are not proven.',
  'Bank deposit totals and GL clearing totals are caller-declared; they are compared, never fetched or checked against a bank or ledger.',
  'Rows without an automatic payout id (manual or instant payouts) are not handled.',
  'Currency conversion is not handled: one currency per run.',
  'Connect transfer rows are summed into the batch net like any other row; platform and connected-account splits are not modelled, so exclude Connect transfers from the export if they do not belong to the payout.',
  'The reconciliation rules are design choices of this node; the processor publishes a data schema, not a reconciliation algorithm.',
  'GL account mapping and journal entries are not produced.',
];

// ---------- refusal plumbing ----------
class Refuse extends Error {
  constructor(code, detail) { super(code); this.code = code; this.detail = detail; }
}

function isPlainObject(v) { return v !== null && typeof v === 'object' && !Array.isArray(v); }

function readInt(v, path, lo) {
  if (typeof v !== 'number' || !Number.isFinite(v) || !Number.isInteger(v)) throw new Refuse('INPUT_TYPE', path + ': integer minor units required');
  if (!Number.isSafeInteger(v)) throw new Refuse('UNSAFE_INTEGER', path + ': beyond 2^53-1');
  if (lo !== null && v < lo) throw new Refuse('INPUT_TYPE', path + ': must be >= ' + lo);
  return v;
}

function readId(v, path) {
  if (typeof v !== 'string' || !ID_RE.test(v)) throw new Refuse('INPUT_TYPE', path + ': id of 1-64 letters, digits or underscores required');
  if (FORBIDDEN_KEYS.includes(v)) throw new Refuse('KEY_FORBIDDEN', path + ': reserved name');
  return v;
}

function daysInMonth(y, m) {
  if (m === 2) return (y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0)) ? 29 : 28;
  return (m === 4 || m === 6 || m === 9 || m === 11) ? 30 : 31;
}

function readDate(v, path) {
  if (typeof v !== 'string') throw new Refuse('INPUT_TYPE', path + ': string required');
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v);
  if (m === null) throw new Refuse('DATE_INVALID', path + ': not YYYY-MM-DD');
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  if (y < 1 || mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo)) throw new Refuse('DATE_INVALID', path + ': impossible calendar date');
  return v;
}

// Closed key sets. Reserved names first, then scope requests, then PII-shaped keys.
function scanKeys(obj, path, allowed, top) {
  const ks = Object.keys(obj);
  for (let i = 0; i < ks.length; i++) {
    const k = ks[i];
    if (FORBIDDEN_KEYS.includes(k)) throw new Refuse('KEY_FORBIDDEN', path + ': reserved key name');
    if (allowed.includes(k)) continue;
    if (top && SCOPE_RE.test(k)) throw new Refuse('SCOPE_REQUEST', path + '.' + k + ': keys, credentials and money movement are out of scope');
    if (PII_RE.test(k)) throw new Refuse('PII_FIELD', path + '.' + k + ': personal or descriptive fields are refused; ids and amounts only');
    throw new Refuse('UNKNOWN_FIELD', path + '.' + k + ': not an accepted field');
  }
}

function safeBig(b, path) {
  if (b > MAX_SAFE || b < -MAX_SAFE) throw new Refuse('UNSAFE_INTEGER', path + ': beyond 2^53-1');
  return Number(b);
}

function bucketOf(cat) {
  if (!KNOWN_CATEGORIES.includes(cat)) return 'unknown';
  for (let i = 0; i < BUCKETS.length; i++) if (BUCKETS[i][1].includes(cat)) return BUCKETS[i][0];
  return 'other';
}

// ---------- validation + arithmetic ----------
function reconcile(pp) {
  if (!isPlainObject(pp)) throw new Refuse('INPUT_TYPE', 'policy_parameters: object required');
  scanKeys(pp, 'policy_parameters', TOP_KEYS, true);

  if (pp.currency === undefined) throw new Refuse('INPUT_MISSING', 'currency');
  if (typeof pp.currency !== 'string' || !/^[a-z]{3}$/.test(pp.currency)) throw new Refuse('INPUT_TYPE', 'currency: three lowercase letters required');
  const currency = pp.currency;

  let run_label = null;
  if (pp.run_label !== undefined) {
    if (typeof pp.run_label !== 'string' || !/^[A-Za-z0-9_.-]{1,64}$/.test(pp.run_label)) throw new Refuse('INPUT_TYPE', 'run_label: 1-64 of letters, digits, underscore, dot or hyphen');
    run_label = pp.run_label;
  }

  if (pp.transactions === undefined) throw new Refuse('INPUT_MISSING', 'transactions');
  if (!Array.isArray(pp.transactions)) throw new Refuse('INPUT_TYPE', 'transactions: array required');
  if (pp.transactions.length < 1 || pp.transactions.length > MAX_ROWS) throw new Refuse('ROW_COUNT', 'transactions: 1 to ' + MAX_ROWS + ' rows required');
  if (pp.payouts === undefined) throw new Refuse('INPUT_MISSING', 'payouts');
  if (!Array.isArray(pp.payouts)) throw new Refuse('INPUT_TYPE', 'payouts: array required');
  if (pp.payouts.length < 1 || pp.payouts.length > MAX_PAYOUTS) throw new Refuse('PAYOUT_COUNT', 'payouts: 1 to ' + MAX_PAYOUTS + ' declared payouts required');

  // declared payouts
  const declared = new Map();
  const order = [];
  for (let i = 0; i < pp.payouts.length; i++) {
    const p = pp.payouts[i];
    const at = 'payouts[' + i + ']';
    if (!isPlainObject(p)) throw new Refuse('INPUT_TYPE', at + ': object required');
    scanKeys(p, at, PAYOUT_KEYS, false);
    if (p.payout_id === undefined) throw new Refuse('INPUT_MISSING', at + '.payout_id');
    const payout_id = readId(p.payout_id, at + '.payout_id');
    if (declared.has(payout_id)) throw new Refuse('DUPLICATE_PAYOUT_ID', at + '.payout_id: repeated');
    if (p.payout_amount === undefined) throw new Refuse('INPUT_MISSING', at + '.payout_amount');
    const payout_amount = readInt(p.payout_amount, at + '.payout_amount', 0);
    const bank = p.bank_deposit_total === undefined ? null : readInt(p.bank_deposit_total, at + '.bank_deposit_total', 0);
    const gl = p.gl_clearing_total === undefined ? null : readInt(p.gl_clearing_total, at + '.gl_clearing_total', 0);
    let pstatus = null;
    if (p.payout_status !== undefined) {
      if (typeof p.payout_status !== 'string' || !PAYOUT_STATUSES.includes(p.payout_status)) throw new Refuse('INPUT_TYPE', at + '.payout_status: one of ' + PAYOUT_STATUSES.join(', ') + ' required');
      pstatus = p.payout_status;
    }
    declared.set(payout_id, { payout_id, payout_amount, bank, gl, pstatus, rows: [] });
    order.push(payout_id);
  }

  // transaction rows
  const seenTx = new Set();
  const orphans = [];
  for (let i = 0; i < pp.transactions.length; i++) {
    const t = pp.transactions[i];
    const at = 'transactions[' + i + ']';
    if (!isPlainObject(t)) throw new Refuse('INPUT_TYPE', at + ': object required');
    scanKeys(t, at, ROW_KEYS, false);
    if (t.balance_transaction_id === undefined) throw new Refuse('INPUT_MISSING', at + '.balance_transaction_id');
    const id = readId(t.balance_transaction_id, at + '.balance_transaction_id');
    if (seenTx.has(id)) throw new Refuse('DUPLICATE_TRANSACTION_ID', at + '.balance_transaction_id: repeated');
    seenTx.add(id);
    if (t.automatic_payout_id === undefined) throw new Refuse('INPUT_MISSING', at + '.automatic_payout_id');
    const pid = readId(t.automatic_payout_id, at + '.automatic_payout_id');
    if (t.reporting_category === undefined) throw new Refuse('INPUT_MISSING', at + '.reporting_category');
    if (typeof t.reporting_category !== 'string' || !CODE_RE.test(t.reporting_category)) throw new Refuse('INPUT_TYPE', at + '.reporting_category: lowercase code required');
    if (t.type !== undefined && (typeof t.type !== 'string' || !CODE_RE.test(t.type))) throw new Refuse('INPUT_TYPE', at + '.type: lowercase code required');
    if (t.amount === undefined) throw new Refuse('INPUT_MISSING', at + '.amount');
    const amount = readInt(t.amount, at + '.amount', null);
    if (t.fee === undefined) throw new Refuse('INPUT_MISSING', at + '.fee');
    const fee = readInt(t.fee, at + '.fee', null);
    if (t.net === undefined) throw new Refuse('INPUT_MISSING', at + '.net');
    const net = readInt(t.net, at + '.net', null);
    if (t.currency !== undefined) {
      if (typeof t.currency !== 'string') throw new Refuse('INPUT_TYPE', at + '.currency: string required');
      if (t.currency !== currency) throw new Refuse('CURRENCY_MIX', at + '.currency differs from the run currency');
    }
    if (t.available_on !== undefined) readDate(t.available_on, at + '.available_on');
    const row = { id, category: t.reporting_category, amount, fee, net };
    if (declared.has(pid)) declared.get(pid).rows.push(row);
    else orphans.push(id);
  }

  // per payout
  const payouts = [];
  let totPay = 0n, totNet = 0n, totBank = 0n, totGl = 0n;
  const flags = new Set();
  let anyVariance = false, anyIndet = orphans.length > 0;
  for (let k = 0; k < order.length; k++) {
    const d = declared.get(order[k]);
    const at = 'payouts.' + d.payout_id;
    const sums = new Map(BUCKET_NAMES.map((b) => [b, 0n]));
    let batchNet = 0n, feeTot = 0n, payoutRowNet = 0n, payoutRows = 0, batchRows = 0;
    const variances = [];
    const reasons = [];
    let rowNetBroken = false, unknownSeen = false, reversed = false;
    for (let j = 0; j < d.rows.length; j++) {
      const r = d.rows[j];
      const want = BigInt(r.amount) - BigInt(r.fee);
      if (BigInt(r.net) !== want) {
        rowNetBroken = true;
        variances.push({ identity: 'ROW_NET', balance_transaction_id: r.id, delta: safeBig(BigInt(r.net) - want, at + '.ROW_NET') });
      }
      if (r.category === 'payout') { payoutRowNet += BigInt(r.net); payoutRows++; continue; }
      if (r.category === 'payout_reversal') reversed = true;
      batchRows++;
      const b = bucketOf(r.category);
      if (b === 'unknown') unknownSeen = true;
      sums.set(b, sums.get(b) + BigInt(r.amount));
      batchNet += BigInt(r.net);
      feeTot += BigInt(r.fee);
    }
    const pa = BigInt(d.payout_amount);
    const ident = { ROW_NET: rowNetBroken ? 'BROKEN' : 'HOLDS', BATCH_NET: 'NOT_TESTED', PAYOUT_ROW: 'NOT_TESTED', BANK_DEPOSIT: 'NOT_TESTED', GL_CLEARING: 'NOT_TESTED' };
    if (batchRows === 0) reasons.push('NO_ROWS_FOR_PAYOUT');
    else if (batchNet === pa) ident.BATCH_NET = 'HOLDS';
    else { ident.BATCH_NET = 'BROKEN'; variances.push({ identity: 'BATCH_NET', delta: safeBig(batchNet - pa, at + '.BATCH_NET') }); }
    if (payoutRows > 0) {
      if (-payoutRowNet === pa) ident.PAYOUT_ROW = 'HOLDS';
      else { ident.PAYOUT_ROW = 'BROKEN'; variances.push({ identity: 'PAYOUT_ROW', delta: safeBig(-payoutRowNet - pa, at + '.PAYOUT_ROW') }); }
    }
    if (d.bank === null) reasons.push('BANK_TOTAL_NOT_DECLARED');
    else if (BigInt(d.bank) === pa) ident.BANK_DEPOSIT = 'HOLDS';
    else { ident.BANK_DEPOSIT = 'BROKEN'; variances.push({ identity: 'BANK_DEPOSIT', delta: safeBig(pa - BigInt(d.bank), at + '.BANK_DEPOSIT') }); }
    if (d.gl === null) reasons.push('GL_TOTAL_NOT_DECLARED');
    else if (BigInt(d.gl) === pa) ident.GL_CLEARING = 'HOLDS';
    else { ident.GL_CLEARING = 'BROKEN'; variances.push({ identity: 'GL_CLEARING', delta: safeBig(pa - BigInt(d.gl), at + '.GL_CLEARING') }); }
    if (unknownSeen) { reasons.push('UNKNOWN_REPORTING_CATEGORY'); flags.add('SPGR_UNKNOWN_CATEGORY'); }
    if (reversed) reasons.push('PAYOUT_REVERSED');
    if (d.pstatus === 'failed') reasons.push('PAYOUT_FAILED');
    if (d.pstatus === 'canceled') reasons.push('PAYOUT_CANCELED');
    const notCompleted = d.pstatus === 'failed' || d.pstatus === 'canceled';
    for (let q = 0; q < IDENTITIES.length; q++) if (ident[IDENTITIES[q]] === 'BROKEN') flags.add(BREAK_FLAG[IDENTITIES[q]]);

    const status = notCompleted ? 'INDETERMINATE' : variances.length > 0 ? 'VARIANCE' : (reasons.length > 0 ? 'INDETERMINATE' : 'RECONCILED');
    if (status === 'VARIANCE') anyVariance = true;
    if (status === 'INDETERMINATE') anyIndet = true;
    const breakdown = {};
    for (let q = 0; q < BUCKET_NAMES.length; q++) breakdown[BUCKET_NAMES[q]] = safeBig(sums.get(BUCKET_NAMES[q]), at + '.breakdown');
    breakdown.fees_total = safeBig(feeTot, at + '.fees_total');
    const entry = {
      payout_id: d.payout_id, status, row_count: batchRows,
      batch_net: safeBig(batchNet, at + '.batch_net'),
      payout_amount: d.payout_amount,
      bank_deposit_total: d.bank, gl_clearing_total: d.gl,
      payout_row_net: payoutRows > 0 ? safeBig(payoutRowNet, at + '.payout_row_net') : null,
      breakdown, identities: ident, variances, indeterminate_reasons: reasons,
    };
    if (d.pstatus !== null) entry.payout_status = d.pstatus;
    payouts.push(entry);
    totPay += pa; totNet += batchNet;
    if (d.bank !== null) totBank += BigInt(d.bank);
    if (d.gl !== null) totGl += BigInt(d.gl);
  }
  if (orphans.length > 0) flags.add('SPGR_ORPHAN_ROWS');

  const status = anyVariance ? 'VARIANCE' : (anyIndet ? 'INDETERMINATE' : 'RECONCILED');
  const totals = {
    payout_count: payouts.length,
    row_count: pp.transactions.length,
    payout_amount: safeBig(totPay, 'totals.payout_amount'),
    batch_net: safeBig(totNet, 'totals.batch_net'),
    bank_deposit_total_declared: safeBig(totBank, 'totals.bank_deposit_total_declared'),
    gl_clearing_total_declared: safeBig(totGl, 'totals.gl_clearing_total_declared'),
  };
  return { status, currency, run_label, payouts, orphans, totals, flags };
}

/**
 * compute(pp): pure decision kernel. Returns { output_payload, compliance_flags }.
 * Never throws on caller input; a refusal returns null numerics plus a refusal object.
 */
export function compute(pp) {
  let r = null;
  let refusal = null;
  try {
    r = reconcile(pp);
  } catch (e) {
    if (!(e instanceof Refuse)) throw e;
    refusal = { code: e.code, detail: e.detail };
  }
  const compliance_flags = [];
  if (refusal !== null) {
    compliance_flags.push('SPGR_REFUSED');
  } else {
    compliance_flags.push('SPGR_' + r.status);
    const order = ['SPGR_ROW_NET_BREAK', 'SPGR_BATCH_NET_BREAK', 'SPGR_PAYOUT_ROW_BREAK', 'SPGR_BANK_BREAK', 'SPGR_GL_BREAK', 'SPGR_ORPHAN_ROWS', 'SPGR_UNKNOWN_CATEGORY'];
    for (let i = 0; i < order.length; i++) if (r.flags.has(order[i])) compliance_flags.push(order[i]);
  }
  const warnings = compliance_flags.slice(1);
  const output_payload = {
    status: refusal === null ? r.status : 'REFUSED',
    currency: r === null ? null : r.currency,
    run_label: r === null ? null : r.run_label,
    payouts: r === null ? null : r.payouts,
    orphan_transaction_ids: r === null ? null : r.orphans,
    totals: r === null ? null : r.totals,
    refusal,
    errors: refusal === null ? [] : [refusal.code],
    warnings,
    not_proven: NOT_PROVEN.slice(),
    fence: FENCE,
  };
  return { output_payload, compliance_flags };
}

// Never-throw hash guard: mirrors the _hash.mjs canonicalizer limits (depth 512, 1e6
// values, finite safe numbers, no BigInt) so an unhashable input is refused with a null
// execution_hash and a named hash_refusal, never thrown out of buildArtifact.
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
    return null;
  }
  return null;
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  // Walk the caller input first so compute() never sees an unhashable value, then walk
  // the {policy_parameters, output_payload} pair that executionHash() will canonicalize.
  let unhashable = findHashRefusal(pp, 'policy_parameters', 2, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const result = unhashable === null ? compute(pp) : null;
  const output_payload = result === null ? null : result.output_payload;
  const compliance_flags = result === null ? ['INPUT_UNHASHABLE_REFUSED'] : result.compliance_flags;
  if (unhashable === null) {
    unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'artifact', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  }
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
