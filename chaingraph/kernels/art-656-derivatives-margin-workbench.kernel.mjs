import { executionHash } from './_hash.mjs';

// art-656-derivatives-margin-workbench — DERIV-WF-MARGIN-1. Consolidates AT-01/AT-02/AT-05 of
// DERIV-WORKFLOWS-BUILD-SPEC.md (workspace root) into one node under the single art-656
// reservation: event-market linear PnL (AT-01 Mode 1), margin health with a DECLARED venue
// margin model (AT-02, enhanced per this row's spec amendment — venue mechanics are an input,
// never a hardcoded per-venue lookup table, same doctrine DERIVMATH applies to funding
// mechanism), and two-position correlation-VaR cross-margin efficiency (AT-05 Mode A).
// Formulas transcribed verbatim from the internal source doc
// (ainumbers-internal/archive/autonity/autonity-workflows.md, AT-01/AT-02/AT-05 sections);
// this is market-convention/pedagogical math, not a cited regulatory text — standards_basis:
// not_applicable (no clause-snapshot obligation under SO #38).
//
// STRICT INPUT: nothing is coerced, defaulted-from-garbage or silently clamped. Every field is
// checked as a finite JSON number (or an exact lowercase enum) and a bad or missing required
// field refuses the whole computation: output_payload.input_valid is false, input_issues lists
// each { field, reason }, and compliance_flags carries INPUT_REFUSED. The one deliberate clamp is
// the event-market settlement range, which is flagged (EVENT_SETTLEMENT_OUT_OF_RANGE), not silent.
// Documented defaults apply ONLY to an ABSENT optional field: event_market.unit_value (1),
// event_market.n_contracts (1), event_market.min_price/max_price (unbounded),
// venue_margin_model.label (class label), cross_margin.position_b_imr (the position A imr),
// cross_margin.weight_a (notional share) and weight_b (1 - weight_a). null and "" never default.
//
// DETERMINISM: compute() is a PURE function of pp — no Date.now()/Math.random(), no network,
// no filesystem. No TextEncoder/atob/btoa/URL used (guest-builtin-safe by construction).

const TOOL_ID = 'art-656-derivatives-margin-workbench';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_derivatives_margin_workbench',
  mandate_type: 'derivatives_margin_health', gpu: false,
};

const DISCLAIMER = 'Not financial advice. Venue margin conventions, funding mechanics, and event-contract terms vary and change; verify current parameters with the venue before trading. For informational purposes only.';

function round6(v) { return Number.isFinite(v) ? Math.round(v * 1e6) / 1e6 : 0; }
function round4(v) { return Number.isFinite(v) ? Math.round(v * 1e4) / 1e4 : 0; }
function clamp(v, lo, hi) { return Math.min(hi, Math.max(lo, v)); }
function isNum(v) { return typeof v === 'number' && Number.isFinite(v); }
function isObj(v) { return v !== null && typeof v === 'object' && !Array.isArray(v); }

const SIDES = ['long', 'short'];
const MARGIN_MODES = ['isolated', 'cross'];
const VMM_CLASSES = ['regulated_dcm', 'offshore_perp'];

/**
 * validateInput(pp) — strict, non-coercing validation. Returns the normalized values plus the
 * list of { field, reason } issues. Any issue means the whole computation is refused.
 */
function validateInput(pp) {
  const issues = [];
  const bad = (field, reason) => { issues.push({ field, reason }); };
  const num = (o, key, path, required, def, test, why) => {
    const v = o[key];
    if (v === undefined) {
      if (required) bad(path, 'required: a finite JSON number');
      return def;
    }
    if (!isNum(v)) { bad(path, 'must be a finite JSON number (strings, null and empty values are refused)'); return def; }
    if (!test(v)) { bad(path, why); return def; }
    return v;
  };
  const en = (o, key, path, allowed) => {
    const v = o[key];
    if (v === undefined) { bad(path, 'required: one of ' + allowed.join(', ')); return null; }
    if (typeof v !== 'string' || allowed.indexOf(v) < 0) { bad(path, 'must be exactly one of ' + allowed.join(', ') + ' (lowercase, no coercion)'); return null; }
    return v;
  };
  const obj = (parent, key, path, required) => {
    const v = parent[key];
    if (v === undefined || v === null) { if (required) bad(path, 'required: an object'); return null; }
    if (!isObj(v)) { bad(path, 'must be an object'); return null; }
    return v;
  };
  const any = () => true;
  const root = isObj(pp) ? pp : {};
  if (pp !== undefined && pp !== null && !isObj(pp)) bad('policy_parameters', 'must be an object');

  const emIn = obj(root, 'event_market', 'event_market', true) || {};
  const em = {
    side: en(emIn, 'side', 'event_market.side', SIDES),
    strike: num(emIn, 'strike', 'event_market.strike', true, 0, any, ''),
    settlement_value: num(emIn, 'settlement_value', 'event_market.settlement_value', true, 0, any, ''),
    unit_value: num(emIn, 'unit_value', 'event_market.unit_value', false, 1, (x) => x > 0, 'must be greater than 0'),
    n_contracts: num(emIn, 'n_contracts', 'event_market.n_contracts', false, 1, (x) => x >= 0, 'must be 0 or greater'),
    min_price: num(emIn, 'min_price', 'event_market.min_price', false, -Infinity, any, ''),
    max_price: num(emIn, 'max_price', 'event_market.max_price', false, Infinity, any, ''),
  };
  if (em.min_price > em.max_price) bad('event_market.min_price', 'must not exceed event_market.max_price');

  const mgIn = obj(root, 'margin', 'margin', true) || {};
  const vmmIn = obj(mgIn, 'venue_margin_model', 'margin.venue_margin_model', true) || {};
  const vmmClass = en(vmmIn, 'class', 'margin.venue_margin_model.class', VMM_CLASSES);
  let vmmLabel = null;
  if (vmmIn.label !== undefined) {
    if (typeof vmmIn.label === 'string' && vmmIn.label.length > 0) vmmLabel = vmmIn.label;
    else bad('margin.venue_margin_model.label', 'when present must be a non-empty string');
  }
  const fraction = (x) => x > 0 && x <= 1;
  const FRACTION_WHY = 'must be a fraction in (0, 1] (e.g. 0.05 for 5%), not a percent';
  const imr = num(vmmIn, 'imr', 'margin.venue_margin_model.imr', true, 0.1, fraction, FRACTION_WHY);
  const mmr = num(vmmIn, 'mmr', 'margin.venue_margin_model.mmr', true, 0.05, fraction, FRACTION_WHY);
  if (isNum(vmmIn.imr) && isNum(vmmIn.mmr) && fraction(vmmIn.imr) && fraction(vmmIn.mmr) && vmmIn.mmr > vmmIn.imr) {
    bad('margin.venue_margin_model.mmr', 'must not exceed margin.venue_margin_model.imr');
  }
  const mg = {
    side: en(mgIn, 'side', 'margin.side', SIDES),
    margin_mode: en(mgIn, 'margin_mode', 'margin.margin_mode', MARGIN_MODES),
    entry_price: num(mgIn, 'entry_price', 'margin.entry_price', true, 1, (x) => x > 0, 'must be greater than 0'),
    mark_price: num(mgIn, 'mark_price', 'margin.mark_price', true, 1, (x) => x > 0, 'must be greater than 0'),
    notional: num(mgIn, 'notional', 'margin.notional', true, 0, (x) => x >= 0, 'must be 0 or greater'),
    margin_posted: num(mgIn, 'margin_posted', 'margin.margin_posted', true, 0, (x) => x >= 0, 'must be 0 or greater'),
    vmm_class: vmmClass,
    vmm_label: vmmLabel,
    imr, mmr,
  };

  let cm = null;
  const cmIn = obj(root, 'cross_margin', 'cross_margin', false);
  if (cmIn) {
    cm = {
      position_b_notional: num(cmIn, 'position_b_notional', 'cross_margin.position_b_notional', true, 0, (x) => x >= 0, 'must be 0 or greater'),
      position_b_imr: num(cmIn, 'position_b_imr', 'cross_margin.position_b_imr', false, imr, fraction, FRACTION_WHY),
      correlation: num(cmIn, 'correlation', 'cross_margin.correlation', true, 0, (x) => x >= -1 && x <= 1, 'must be within [-1, 1]'),
      weight_a: num(cmIn, 'weight_a', 'cross_margin.weight_a', false, null, (x) => x >= 0 && x <= 1, 'must be within [0, 1]'),
      weight_b: num(cmIn, 'weight_b', 'cross_margin.weight_b', false, null, (x) => x >= 0 && x <= 1, 'must be within [0, 1]'),
    };
  }
  return { issues, em, mg, cm };
}

/**
 * compute(pp) — pure decision kernel.
 * @param {object} pp policy_parameters — { event_market, margin, cross_margin? }
 * @returns {{ output_payload: object, compliance_flags: string[] }}
 */
export function compute(pp) {
  const compliance_flags = [];
  const checked = validateInput(pp);
  if (checked.issues.length > 0) {
    compliance_flags.push('INPUT_REFUSED');
    return {
      output_payload: {
        input_valid: false,
        input_issues: checked.issues,
        event_market: null,
        margin: null,
        cross_margin: null,
        warnings: ['One or more inputs failed strict validation; no PnL, margin or cross-margin figure is computed. Correct every field named in input_issues and resubmit.'],
        scope_note: 'Inputs are never coerced, clamped or defaulted from a bad value: a missing, malformed or out-of-domain required field refuses the whole computation.',
        disclaimer: DISCLAIMER,
      },
      compliance_flags,
    };
  }

  // ---------- Block 1: event-market PnL — AT-01 Mode 1 (scalar/linear payoff) ----------
  const em = checked.em;
  const emSide = em.side;
  const emSideSign = emSide === 'long' ? 1 : -1;
  const strike = em.strike;
  const unitValue = em.unit_value;
  const nContracts = em.n_contracts;
  const minPrice = em.min_price;
  const maxPrice = em.max_price;
  const settlementValue = em.settlement_value;
  const settlementInRange = settlementValue >= minPrice && settlementValue <= maxPrice;
  const settlementClamped = clamp(settlementValue, minPrice, maxPrice);
  const settlementDelta = round6(settlementClamped - strike);
  const eventPnl = round6(emSideSign * settlementDelta * unitValue * nContracts);

  if (!settlementInRange) compliance_flags.push('EVENT_SETTLEMENT_OUT_OF_RANGE');

  const event_market = {
    side: emSide,
    strike: round6(strike),
    settlement_value: round6(settlementValue),
    settlement_in_range: settlementInRange,
    unit_value: round6(unitValue),
    n_contracts: round6(nContracts),
    settlement_delta: settlementDelta,
    pnl: eventPnl,
  };

  // ---------- Block 2: margin health — AT-02, venue margin model DECLARED not hardcoded ----------
  const mg = checked.mg;
  const mgSide = mg.side;
  const mgSideSign = mgSide === 'long' ? 1 : -1;
  const entryPrice = mg.entry_price;
  const markPrice = mg.mark_price;
  const notional = mg.notional;
  const marginPosted = mg.margin_posted;
  const marginMode = mg.margin_mode;

  // venue_margin_model is a DECLARED policy_parameter — regulated-DCM vs offshore-perp class,
  // each carrying its own imr/mmr. No per-venue-name lookup table lives in this kernel; the
  // caller states the mechanism, same doctrine DERIV-WF-DERIVMATH-1 applies to funding mechanism.
  const vmmClass = mg.vmm_class;
  const vmmLabel = mg.vmm_label !== null
    ? mg.vmm_label
    : (vmmClass === 'offshore_perp' ? 'Offshore perpetual venue class' : 'Regulated designated contract market class');
  const imr = mg.imr;
  const mmr = mg.mmr;

  const initialMarginRequired = round6(notional * imr);
  const maintenanceThreshold = round6(notional * mmr);
  const unrealizedPnl = round6(mgSideSign * (markPrice - entryPrice) * (notional / entryPrice));
  const marginBalance = round6(marginPosted + unrealizedPnl);
  const buffer = round6(marginBalance - maintenanceThreshold);
  const bufferPct = maintenanceThreshold > 0 ? round4((buffer / maintenanceThreshold) * 100) : 0;

  const notionalOverEntry = notional / entryPrice || 1; // guards div-by-zero when notional === 0
  const liquidationPrice = round6(entryPrice - (mgSideSign * (marginPosted - maintenanceThreshold)) / notionalOverEntry);
  const leverageRatio = marginBalance > 0 ? round4(notional / marginBalance) : Infinity;

  let health;
  if (bufferPct > 100) health = 'GREEN';
  else if (bufferPct > 0) health = 'AMBER';
  else health = 'RED';

  if (marginPosted < initialMarginRequired) compliance_flags.push('MARGIN_BELOW_INITIAL');
  if (marginBalance < maintenanceThreshold) compliance_flags.push('MARGIN_BELOW_MAINTENANCE');
  if (Number.isFinite(leverageRatio) && leverageRatio > 10) compliance_flags.push('HIGH_LEVERAGE');

  const margin = {
    side: mgSide,
    margin_mode: marginMode,
    entry_price: round6(entryPrice),
    mark_price: round6(markPrice),
    notional: round6(notional),
    margin_posted: round6(marginPosted),
    venue_margin_model: {
      class: vmmClass,
      label: vmmLabel,
      imr_pct: round4(imr * 100),
      mmr_pct: round4(mmr * 100),
    },
    initial_margin_required: initialMarginRequired,
    unrealized_pnl: unrealizedPnl,
    margin_balance: marginBalance,
    maintenance_threshold: maintenanceThreshold,
    buffer: buffer,
    buffer_pct: bufferPct,
    liquidation_price: marginMode === 'isolated' ? liquidationPrice : null,
    leverage_ratio: Number.isFinite(leverageRatio) ? leverageRatio : null,
    health: health,
    cross_margin_note: marginMode === 'cross'
      ? "Cross-margin: account-level liquidation fires when account value (incl. unrealized PnL) falls below the sum of each position's maintenance requirement. Leverage sets how much collateral is drawn, not the liquidation trigger."
      : null,
  };

  // ---------- Block 3: cross-margin efficiency — AT-05 Mode A (correlation-VaR, 2 positions) ----------
  const cm = checked.cm;
  let cross_margin = null;
  if (cm) {
    const bNotional = cm.position_b_notional;
    const bImr = cm.position_b_imr;
    const correlation = cm.correlation;
    const totalNotional = notional + bNotional;
    const defaultWeightA = totalNotional > 0 ? notional / totalNotional : 0.5;
    const weightA = cm.weight_a !== null ? cm.weight_a : defaultWeightA;
    const weightB = cm.weight_b !== null ? cm.weight_b : clamp(1 - weightA, 0, 1);

    const siloed = round6(notional * imr + bNotional * bImr);
    const shared = round6(siloed * Math.sqrt(Math.max(0, 1 + 2 * correlation * weightA * weightB)));
    const efficiencyRatio = siloed > 0 ? round4(shared / siloed) : 1;
    const capitalSaved = round6(siloed - shared);

    let benefit;
    if (efficiencyRatio < 0.75) benefit = 'SIGNIFICANT';
    else if (efficiencyRatio <= 0.90) benefit = 'MODERATE';
    else if (efficiencyRatio < 1.0) benefit = 'MINIMAL';
    else benefit = 'NONE';

    if (efficiencyRatio < 1.0) compliance_flags.push('SUBOPTIMAL_MARGINING');
    if (Math.abs(correlation) < 0.2) compliance_flags.push('UNCORRELATED_POSITIONS');
    if (correlation > 0.5) compliance_flags.push('POSITIVE_CORRELATION');

    cross_margin = {
      position_a_notional: round6(notional),
      position_a_imr_pct: round4(imr * 100),
      position_b_notional: round6(bNotional),
      position_b_imr_pct: round4(bImr * 100),
      correlation: round4(correlation),
      weight_a: round4(weightA),
      weight_b: round4(weightB),
      siloed_margin: siloed,
      shared_margin: shared,
      efficiency_ratio: efficiencyRatio,
      capital_saved: capitalSaved,
      benefit: benefit,
    };
  }

  // Flag-mirror doctrine (AUTHORING-STANDARD.md, mirror-into-output-payload section):
  // compliance_flags is CONDITIONAL (it differs across observed inputs), so it must mirror into
  // a truthy output_payload member — `warnings` carries the same caveats in reader-facing prose,
  // never a re-derivation of the codes.
  const WARNING_TEXT = {
    EVENT_SETTLEMENT_OUT_OF_RANGE: 'Event-market settlement value was outside the declared [min_price, max_price] range and was clamped before computing PnL.',
    MARGIN_BELOW_INITIAL: 'Margin posted is below the initial margin required by the declared venue margin model.',
    MARGIN_BELOW_MAINTENANCE: 'Margin balance is below the maintenance threshold; this position is eligible for liquidation.',
    HIGH_LEVERAGE: 'Effective leverage exceeds 10x.',
    SUBOPTIMAL_MARGINING: 'Cross-margining raises the combined requirement above the siloed total for this correlation and weighting.',
    UNCORRELATED_POSITIONS: 'Correlation magnitude is below 0.2; cross-margining benefit is minimal for uncorrelated positions.',
    POSITIVE_CORRELATION: 'Correlation exceeds 0.5; same-direction risk is not diversified away by cross-margining.',
  };
  const warnings = compliance_flags.map((code) => WARNING_TEXT[code] || code);

  const output_payload = {
    input_valid: true,
    input_issues: [],
    event_market,
    margin,
    cross_margin,
    warnings,
    scope_note: 'Cross-margin efficiency is a closed-form correlation-VaR approximation of what scenario-grid margin systems deliver. Production risk engines use scenario stress grids, not this formula.',
    disclaimer: DISCLAIMER,
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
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
}
