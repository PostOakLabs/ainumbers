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
  const calcPenalty = (ac, price, days, partial_pct, rec = {}) => {
    const { bps } = resolveRate(ac, rec);
    const rate      = bps / 10000;
    const keep      = 1 - Math.min(1, Math.max(0, partial_pct));
    const daily     = rec.daily_reference_prices;
    // The same duration and price validators run on the main record and on every open-fail
    // record, before branching. Existing code only (no new error code).
    if (!Number.isSafeInteger(days) || days < 1) {
      throw Object.assign(new Error('CSDR_DAILY_PRICE_MISMATCH: Enter a positive whole number of chargeable business days.'), { code: 'CSDR_DAILY_PRICE_MISMATCH' });
    }
    if (daily === undefined || daily === null) {
      if (!Number.isFinite(price) || price < 0) {
        throw Object.assign(new Error('CSDR_DAILY_PRICE_MISMATCH: Enter a finite, non-negative market value.'), { code: 'CSDR_DAILY_PRICE_MISMATCH' });
      }
    }
    if (daily !== undefined && daily !== null) {
      if (!Array.isArray(daily) || daily.length !== days || !daily.every((p) => typeof p === 'number' && Number.isFinite(p) && p >= 0)) {
        throw Object.assign(new Error('CSDR_DAILY_PRICE_MISMATCH: daily_reference_prices must be an array of finite, non-negative numbers with exactly fail_days (an integer) entries, one per business day of the fail (Delegated Reg. 2017/389 Art 3(1))'), { code: 'CSDR_DAILY_PRICE_MISMATCH' });
      }
      if (Number.isFinite(partial_pct) && partial_pct !== 0) {
        throw Object.assign(new Error('CSDR_DAILY_PRICE_MISMATCH: Daily values already represent the unsettled amount. Clear the constant settled fraction when supplying daily values.'), { code: 'CSDR_DAILY_PRICE_MISMATCH' });
      }
      let sum = 0;
      for (const p of daily) sum += rate * (p * keep);
      return +sum.toFixed(2);
    }
    return +(rate * (price * keep) * days).toFixed(2);
  };

  const rr            = resolveRate(asset_class, fl);
  const rate_bps      = rr.bps;
  const resolved_type = PENALTY_TYPES.has(penalty_type) ? penalty_type : 'sefp';
  const penalty_amount = calcPenalty(asset_class, +reference_price, +fail_days, +partial_settled_pct, fl);

  // ── Batch ──
  let batch_total_exposure = 0;
  const batch_detail = [];
  for (const f of open_fails) {
    const f_price = +(f.reference_price ?? f.notional ?? 0);
    const f_type  = PENALTY_TYPES.has(f.penalty_type) ? f.penalty_type : resolved_type;
    const p = calcPenalty(f.asset_class ?? asset_class, f_price, +(f.fail_days ?? 1), +(f.partial_settled_pct ?? 0), f);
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
