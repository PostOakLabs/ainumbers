/**
 * art-78-csdr-penalty-calculator.kernel.mjs
 * Wave 17 — CSDR Cash-Penalty Calculator (W-A flagship).
 * Computes the CSDR cash penalty for a settlement fail: select the asset-class
 * daily rate (Delegated Reg. 2017/389 Annex), apply fail duration and reference
 * price/notional, credit partial settlement, and project forward penalty exposure
 * over an open-fails set.
 * Pure decision kernel — no DOM, no window, no Date.now().
 *
 * Citations:
 *   CSDR Reg. (EU) 909/2014 Art 7 — penalty mechanism.
 *   Delegated Reg. (EU) 2017/389 Annex — penalty-rate schedule (original text).
 *   Penalty rates (bp/day): liquid shares 1, illiquid shares 0.5, SME-growth non-debt 0.25,
 *     sovereign-type debt 0.10, other debt 0.20, SME-growth debt 0.15, ETFs and others 0.5.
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
// 4 sovereign-type debt, 5 other debt, 6 SME-growth debt, 7 all other instruments
// (ETFs sit here per recital 10), 8 cash (central bank overnight rate, floor 0:
// not a fixed bp rate, so no class in this table).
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

  const calcPenalty = (ac, price, days, partial_pct) => {
    const rate      = rateBpsFor(ac) / 10000;
    const adj_price = price * (1 - Math.min(1, Math.max(0, partial_pct)));
    return +(rate * adj_price * days).toFixed(2);
  };

  const rate_bps      = rateBpsFor(asset_class);
  const resolved_type = PENALTY_TYPES.has(penalty_type) ? penalty_type : 'sefp';
  const penalty_amount = calcPenalty(asset_class, +reference_price, +fail_days, +partial_settled_pct);

  // ── Batch ──
  let batch_total_exposure = 0;
  const batch_detail = [];
  for (const f of open_fails) {
    const f_price = +(f.reference_price ?? f.notional ?? 0);
    const f_type  = PENALTY_TYPES.has(f.penalty_type) ? f.penalty_type : resolved_type;
    const p = calcPenalty(f.asset_class ?? asset_class, f_price, +(f.fail_days ?? 1), +(f.partial_settled_pct ?? 0));
    batch_total_exposure += p;
    batch_detail.push({ ...f, penalty_type: f_type, penalty: p });
  }
  if (open_fails.length === 0) batch_total_exposure = penalty_amount;

  // ── Compliance flags ──
  const compliance_flags = [];
  if (rate_table_version !== RATE_TABLE_VERSION) compliance_flags.push('RATE_TABLE_VERSION_MISMATCH');
  if (asset_class === 'illiquid')                compliance_flags.push('ILLIQUID_INSTRUMENT_TIER');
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
    partial_credit:   +(notional * partial_settled_pct).toFixed(2),
    notional:         +notional,
    reference_price:  +reference_price,
    penalty_type:     resolved_type,
    batch_total_exposure: +batch_total_exposure.toFixed(2),
    batch_detail:     batch_detail.length > 0 ? batch_detail : null,
    rate_table_version: RATE_TABLE_VERSION,
    warnings:         [...compliance_flags],   // output mirror of the conditional compliance flags (flag-mirror doctrine)
    reference: {
      regulation:     'CSDR Reg. (EU) 909/2014 Art 7; Commission Delegated Reg. (EU) 2017/389 Annex (penalty rates applicable to settlement fails)',
      rts:            'Rates are the Annex of Delegated Reg. (EU) 2017/389, original text, https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32017R0389',
      note:           'Fixed-rate rows 1 to 7 of the Annex only; the cash row (central bank overnight rate, floor 0) is not covered. '
                    + 'A corrigendum to the regulation exists but its English text was not reviewed.',
    },
    note: 'DECISION-SUPPORT DRAFT — not a regulatory penalty notice. Penalty calculation is based on the versioned rate table (Delegated Reg. 2017/389 Annex rows 1 to 7). Partial-settlement credit applies proportionally. Reference price may differ from notional — use transaction reference price per CSDR methodology.',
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
