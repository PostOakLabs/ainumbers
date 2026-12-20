/**
 * art-78-csdr-penalty-calculator.kernel.mjs
 * Wave 17 — CSDR Cash-Penalty Calculator (W-A flagship).
 * Estimates one settlement fail and sums estimates for optional caller-supplied open fails
 * over their supplied durations. This is not a forecast or a CSD penalty notice.
 * Pure decision kernel — no DOM, no window, no Date.now().
 *
 * Citations:
 *   CSDR Reg. (EU) 909/2014 Art 7 — penalty mechanism.
 *   Delegated Reg. (EU) 2017/389 Annex — penalty-rate schedule (original text).
 *   Delegated Reg. (EU) 2017/389 Art 3 — reference price = aggregated market value for each business day of the fail.
 *   Penalty rates (bp/day): liquid shares 1, illiquid shares 0.5, SME-growth non-debt 0.25,
 *     sovereign-type debt 0.10, other debt 0.20, SME-growth debt 0.15, ETFs and others 0.5,
 *     lack of cash = central bank overnight credit rate, floor 0.
 *   EDUCATIONAL: outputs are decision-support drafts, not regulatory penalty notices.
 */
import { executionHash } from './_hash.mjs';

const TOOL_ID      = 'art-78-csdr-penalty-calculator';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id:      TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name:     'calculate_csdr_penalty',
  mandate_type: 'compliance_mandate',
  gpu:          false,
};

// ─── CSDR penalty rate table (bps per day) ────────────────────────────────────
// Source: Annex "Penalty rates applicable to settlement fails" of Commission
// Delegated Regulation (EU) 2017/389, original OJ text (no amending act in force
// at the 2026-12-11 capture). Rates are in basis points per day (1 bp = 0.0001).
// Annex row refs: 1 liquid shares, 2 illiquid shares, 3 SME-growth non-debt,
// 4 sovereign-type debt (debt "issued or guaranteed by" a sovereign issuer, third-country
// sovereign, local government authority, central bank, MDB, EFSF or ESM), 5 other debt,
// 6 SME-growth debt, 7 all other instruments (ETFs sit here per recital 10), 8 cash
// ("Official interest rate for overnight credit charged by the central bank issuing the
// settlement currency with a floor of 0": not a fixed bp rate, so asset_class 'cash' takes
// overnight_rate_pct + day_count_basis from the caller and is handled in resolveRate()).
const PENALTY_RATES_BPS = {
  equity:            1.00,   // Annex 1 — shares with a liquid market
  illiquid:          0.50,   // Annex 2 — shares without a liquid market
  sme_growth_equity: 0.25,   // Annex 3 — financial instruments on SME growth markets, excluding debt
  ssa_bond:          0.10,   // Annex 4 — debt of sovereign / third-country sovereign / local authority / central bank / MDB / EFSF-ESM
  non_ssa_bond:      0.20,   // Annex 5 — other debt instruments
  sme_growth_bond:   0.15,   // Annex 6 — debt traded on SME growth markets
  etf:               0.50,   // Annex 7 — all other instruments (recital 10: ETFs)
  other:             0.50,   // Annex 7 — all other instruments
};

const RATE_TABLE_VERSION = 'CSDR-DR-2017-389-ANNEX';

// A class outside the table is refused, never defaulted to the equity rate.
function rateBpsFor(ac) {
  if (!Object.prototype.hasOwnProperty.call(PENALTY_RATES_BPS, ac)) {
    throw Object.assign(
      new Error('CSDR_UNKNOWN_ASSET_CLASS: "' + String(ac) + '" has no row in the Delegated Regulation (EU) 2017/389 Annex rate table; allowed: ' + Object.keys(PENALTY_RATES_BPS).join(', ')),
      { code: 'CSDR_UNKNOWN_ASSET_CLASS' });
  }
  return PENALTY_RATES_BPS[ac];
}

// CSDR §2.8 (ICMA best-practice guidance) distinguishes a running Settlement
// Fail Penalty (SEFP) on the open fail from a Late Matching Fail Penalty (LMFP)
// on a late-matched reinstruction — both can accrue over the same window on
// overlapping quantities, and the LMFP leg is a reclaim candidate, not a sum.
// See research/HANDTEST-2-2026-07-27.md.
const PENALTY_TYPES = new Set(['sefp', 'lmfp']);

export function compute(pp) {
  // An explicit null is treated exactly like an absent field (null-equals-absent).
  const { fail: fail_in = {}, rate_table_version: rtv_in, open_fails: open_in } = pp;
  const fl = fail_in ?? {};
  const asset_class         = fl.asset_class ?? 'equity';
  const notional            = fl.notional ?? 0;
  const reference_price     = fl.reference_price ?? notional;  // reference/transaction price — CSDR prices the penalty off this, not raw notional
  const fail_days           = fl.fail_days ?? 1;
  const partial_settled_pct = fl.partial_settled_pct ?? 0;
  const penalty_type        = fl.penalty_type ?? 'sefp';       // 'sefp' (running settlement fail penalty) | 'lmfp' (late matching fail penalty)
  const rate_table_version  = rtv_in ?? RATE_TABLE_VERSION;
  const open_fails          = open_in ?? [];   // optional batch: [{ asset_class, notional, reference_price, fail_days, partial_settled_pct, penalty_type }]

  // Daily rate in bp for a fail record. Rows 1 to 7: fixed table. Row 8 (cash): the central
  // bank's official overnight credit rate, floored at 0, converted to a daily rate with the
  // caller-declared day-count basis (the Annex text names no basis, so it is never assumed).
  const resolveRate = (ac, rec) => {
    if (ac !== 'cash') return { bps: rateBpsFor(ac), floored: false };
    const pct = rec.overnight_rate_pct;
    const basis = rec.day_count_basis;
    if (typeof pct !== 'number' || !Number.isFinite(pct)) {
      throw Object.assign(new Error('CSDR_CASH_RATE_REQUIRED: a lack-of-cash fail needs overnight_rate_pct (annual percent, official overnight credit rate of the central bank issuing the settlement currency)'), { code: 'CSDR_CASH_RATE_REQUIRED' });
    }
    if (basis !== 360 && basis !== 365) {
      throw Object.assign(new Error('CSDR_CASH_DAY_COUNT_REQUIRED: a lack-of-cash fail needs day_count_basis 360 or 365 for the settlement currency'), { code: 'CSDR_CASH_DAY_COUNT_REQUIRED' });
    }
    return { bps: (Math.max(0, pct) * 100) / basis, floored: pct < 0 };
  };

  // The reference price is the aggregated market value for EACH business day the
  // transaction fails. daily_reference_prices (one entry per business day) is applied day by
  // day; without it the single reference_price is the caller-declared value for every day.
  const mismatch = (msg) => Object.assign(new Error('CSDR_DAILY_PRICE_MISMATCH: ' + msg), { code: 'CSDR_DAILY_PRICE_MISMATCH' });
  // Days: a string is checked for exact integrality and the safe range BEFORE any numeric
  // conversion ("2.0000000000000001" refuses; "1e2" = 100). A native number keeps the
  // safe-positive-integer check (digits a JSON parser already rounded cannot be recovered).
  const parseDays = (raw) => {
    const bad = () => mismatch('Enter a positive whole number of chargeable business days.');
    if (typeof raw === 'number') {
      if (!Number.isSafeInteger(raw) || raw < 1) throw bad();
      return raw;
    }
    if (typeof raw !== 'string') throw bad();
    const m = /^\+?(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$/.exec(raw.trim());
    if (!m || (m[1] === '' && (m[2] === undefined || m[2] === ''))) throw bad();
    const frac = m[2] ?? '';
    const exp = (m[3] === undefined ? 0 : Number(m[3])) - frac.length;
    if (!Number.isFinite(exp) || Math.abs(exp) > 400) throw bad();
    let digits = (m[1] + frac).replace(/^0+/, '');
    if (digits === '') throw bad();
    if (exp < 0) {
      const cut = -exp;
      if (digits.length <= cut || !/^0*$/.test(digits.slice(digits.length - cut))) throw bad();
      digits = digits.slice(0, digits.length - cut);
    } else if (digits.length + exp > 17) {
      throw bad();
    } else {
      digits += '0'.repeat(exp);
    }
    const n = Number(digits);
    if (!Number.isSafeInteger(n) || n < 1) throw bad();
    return n;
  };
  const calcPenalty = (ac, price, days_raw, partial_raw, rec = {}) => {
    const { bps } = resolveRate(ac, rec);
    const rate      = bps / 10000;
    const daily     = rec.daily_reference_prices;
    const hasDaily  = daily !== undefined && daily !== null;
    // The same duration and price validators run on the main record and on every open-fail
    // record, before branching. Existing code only (no new error code).
    const days = parseDays(days_raw);
    // A supplied scalar reference must be valid even when a daily list is present.
    const suppliedRef = rec.reference_price !== undefined && rec.reference_price !== null;
    if (!hasDaily || suppliedRef) {
      if (!Number.isFinite(price) || price < 0) {
        throw mismatch('Enter a finite, non-negative market value.');
      }
    }
    if (hasDaily) {
      if (!Array.isArray(daily) || daily.length !== days || !daily.every((p) => typeof p === 'number' && Number.isFinite(p) && p >= 0)) {
        throw Object.assign(new Error('CSDR_DAILY_PRICE_MISMATCH: daily_reference_prices must be an array of finite, non-negative numbers with exactly fail_days (an integer) entries, one per business day of the fail (Delegated Reg. 2017/389 Art 3(1))'), { code: 'CSDR_DAILY_PRICE_MISMATCH' });
      }
      // Daily guard BEFORE clamping or defaulting: omitted or 0 = zero; finite nonzero in
      // (0, 1] = the double-credit refusal; a supplied invalid value (negative, above 1,
      // non-numeric) = the "Enter 0" refusal.
      if (partial_raw !== 0 && partial_raw !== '0') {
        const pv = typeof partial_raw === 'string' && partial_raw.trim() === '' ? NaN : +partial_raw;
        if (!Number.isFinite(pv) || pv < 0 || pv > 1) {
          throw mismatch('Enter 0 for the settled fraction when supplying daily values.');
        }
        if (pv !== 0) {
          throw mismatch('Daily values already represent the unsettled amount. Clear the constant settled fraction when supplying daily values.');
        }
      }
      const keep = 1;
      let sum = 0;
      for (const p of daily) sum += rate * (p * keep);
      return +sum.toFixed(2);
    }
    const keepFlat = 1 - Math.min(1, Math.max(0, +partial_raw));
    return +(rate * (price * keepFlat) * days).toFixed(2);
  };

  const rr            = resolveRate(asset_class, fl);
  const rate_bps      = rr.bps;
  const resolved_type = PENALTY_TYPES.has(penalty_type) ? penalty_type : 'sefp';
  const penalty_amount = calcPenalty(asset_class, +reference_price, fail_days, partial_settled_pct, fl);

  // ── Batch ──
  let batch_total_exposure = 0;
  const batch_detail = [];
  for (const f of open_fails) {
    const f_price = +(f.reference_price ?? f.notional ?? 0);
    const f_type  = PENALTY_TYPES.has(f.penalty_type) ? f.penalty_type : resolved_type;
    const p = calcPenalty(f.asset_class ?? asset_class, f_price, (f.fail_days ?? 1), (f.partial_settled_pct ?? 0), f);
    batch_total_exposure += p;
    batch_detail.push({ ...f, penalty_type: f_type, penalty: p });
  }
  if (open_fails.length === 0) batch_total_exposure = penalty_amount;

  // ── Compliance flags ──
  const compliance_flags = [];
  if (rate_table_version !== RATE_TABLE_VERSION) compliance_flags.push('RATE_TABLE_VERSION_MISMATCH');
  if (asset_class === 'illiquid')                compliance_flags.push('ILLIQUID_INSTRUMENT_TIER');
  if (rr.floored)                                compliance_flags.push('CASH_RATE_FLOORED_AT_ZERO');
  if (+fail_days > 5)                            compliance_flags.push('LONG_DURATION_FAIL');
  if (resolved_type === 'lmfp') {
    compliance_flags.push('LMFP_RECLAIM_REVIEW');
  }

  const output_payload = {
    penalty_amount,
    daily_rate_bps:   rate_bps,
    asset_class,
    fail_days:        +fail_days,
    partial_settled_pct: +partial_settled_pct,
    // Reference value removed by the constant settled fraction: explicit flat base x effective
    // fraction; unset when daily values are supplied (no flat base to reduce).
    partial_credit:   (fl.daily_reference_prices !== undefined && fl.daily_reference_prices !== null)
      ? undefined
      : +(+reference_price * Math.min(1, Math.max(0, +partial_settled_pct))).toFixed(2),
    notional:         +notional,
    reference_price:  +reference_price,
    penalty_type:     resolved_type,
    batch_total_exposure: +batch_total_exposure.toFixed(2),
    batch_detail:     batch_detail.length > 0 ? batch_detail : null,
    batch_items:      batch_detail.length > 0 ? batch_detail : null,   // additive typed array form of the per-item batch result
    rate_table_version: RATE_TABLE_VERSION,
    warnings:         [...compliance_flags],   // output mirror of the conditional compliance flags (flag-mirror doctrine)
    reference: {
      regulation:     'CSDR Reg. (EU) 909/2014 Art 7; Commission Delegated Reg. (EU) 2017/389 Annex (penalty rates applicable to settlement fails)',
      rts:            'Rates are the Annex of Delegated Reg. (EU) 2017/389, original text, https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32017R0389',
      note:           'The 15 January 2020 corrigendum applies to Spanish recital 10 and Latvian Annex row 8. The Latvian correction aligns its wording with the existing zero floor; it does not change the English Annex rate table.',
    },
    note: 'Decision-support estimate, not a regulatory penalty notice. Applies the caller-selected Annex rate to the declared market-value basis and chargeable days. Check the CSD calendar, cut-off, unsettled amount and cash-rate convention.',
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context':         'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    compute_mode:       'server',
    mandate_type:       meta.mandate_type,
    tool_id:            TOOL_ID,
    tool_version:       TOOL_VERSION,
    generated_at:       now ?? null,
    execution_hash:     hash,
    chain:              { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters:  pp,
    output_payload,
    compliance_flags,
    audit_signature:    { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
