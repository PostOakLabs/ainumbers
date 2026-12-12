import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-99-mica-transitional-deadline-router';
const TOOL_VERSION = '1.2.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'route_mica_transitional_deadline',
  mandate_type: 'compliance_mandate',
  gpu: false,
};

// PRIMARY SUPPORT for the single retained date constant (ART99-MICA-DEADLINE-FIX-1).
// Source: Regulation (EU) 2023/1114 (MiCA), CELEX 32023R1114, transitional-measures
// provision, retrieved from EUR-Lex 2026-09-11. Operative rule, first subparagraph:
// providers lawfully serving before 30 December 2024 may continue until 1 July 2026,
// or until authorisation under the authorisation article is granted or refused,
// whichever is sooner. The second subparagraph lets Member States disapply or shorten
// the regime (the third subparagraph is the 30 June 2024 notification duty); ESMA's published grandfathering list records national expectations and
// states expressly that some "may not have been incorporated into national law yet".
// Neither primary supports a cliff/extended distinction, so the former
// CLIFF_DEADLINE ('2026-06-30'), EXTENDED_DEADLINE ('2026-12-30') and DEFAULT_DEADLINE
// ('2026-12-30') constants and the 16-state / 4-state Sets are DELETED (constants
// sweep: 4 MISMATCH rows on 2026-09-11 @ b42ecdaa and 2026-09-12 @ 7ba5b066). The
// router collapses to the single primary-supported deadline below. Per RIDER-KERNEL,
// the clause identity and verbatim text live in NODE METADATA (cited_clause_digest +
// the pinned clause snapshot), never in kernel source.
const TRANSITIONAL_END = '2026-07-01'; // primary text: grandfathering continues "until 1 July 2026"

// Estate NO-CLOCK convention: the evaluation date is a REQUIRED caller input (ISO 8601
// calendar date, UTC). The kernel never reads the wall clock (determinism hard ban on
// no-arg Date()); a caller that wants "execution date" semantics passes it explicitly.
// Shape regex AND a parse round-trip: '2026-13-01' matches the shape but is not a real
// calendar date, and an Invalid Date would leak NaN into window_months.
function isoDateOrNull(v) {
  if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return null;
  return Number.isFinite(Date.parse(v)) ? v : null;
}

// Granted-or-refused limb of the transitional rule (ART99-GRANTED-REFUSED-2). Optional
// and active ONLY when the caller supplies authorisation_status 'granted' or 'refused'; with no
// status (or 'pending') every output is byte-identical to the prior version. The date is the
// CALLER-DECLARED decision date: the Regulation fixes no decision, notification or day-after
// trigger and allows notification up to five working days after the decision, so the
// date is never asserted to be the legal end moment and no day is added. Boundary convention,
// the same as for the 1 July 2026 end date: as_of equal to the date is not yet past it.
// Inputs are read through inputOf so the usage scanner sees each key; it keeps the exact
// `pp.inputs ?? pp` container choice.
function inputOf(p, k) {
  const src = p.inputs ?? p;
  return p === src ? p[k] : src[k];
}
const AUTH_STATUS_VALUES = ['granted', 'refused', 'pending'];
const DECISION_DATE_SEMANTICS = 'The declared decision date is supplied by the caller and is not asserted to be the legal moment cover ends: Art 143(3) first subparagraph ends cover when an authorisation is "granted or refused" and does not fix a decision, notification or later date, and Art 63(9) provides that competent authorities "shall notify the applicant of their decision within five working days of the date of that decision". Confirm the date against the competent authority decision.';
const MEMBER_STATE_PERIODS_NOTE = 'Shortened Member State transitional periods (Art 143(3) second subparagraph) are not modelled: the single date of 1 July 2026 is kept, and it overstates remaining cover where a Member State disapplied or shortened the regime.';
const PRECONDITIONS_AUTHORISED = ['Continue under the Article 63 authorisation; the transitional regime no longer applies'];
const PRECONDITIONS_MUST_CEASE = [
  'Cease providing crypto-asset services in the Union: the transitional period ended when the authorisation was refused',
  'Providing crypto-asset services again requires authorisation under Article 63',
];

export function compute(pp) {
  const {
    existing_registration = 'no',
    as_of,
  } = pp.inputs ?? pp;
  const authorisation_status = inputOf(pp, 'authorisation_status');
  const declared_decision_date = inputOf(pp, 'declared_decision_date');
  const asOf = isoDateOrNull(as_of);

  const statusSupplied = authorisation_status !== undefined && authorisation_status !== null && authorisation_status !== '';
  const statusInvalid = statusSupplied && !AUTH_STATUS_VALUES.includes(authorisation_status);
  const statusActive = authorisation_status === 'granted' || authorisation_status === 'refused';
  const granted = authorisation_status === 'granted';
  // A malformed or absent date is treated as not supplied (named flag below), never guessed.
  const declared = statusActive ? isoDateOrNull(declared_decision_date) : null;
  const cap = TRANSITIONAL_END;

  let window_months = null;
  let decision;
  const compliance_flags = [];
  let expired = false;
  let verdict = false;
  let effective_end_date = null;
  let end_reason = granted ? 'authorisation_granted' : 'authorisation_refused';
  let decision_label = null;
  let endDate = cap;

  if (asOf === null) {
    // No evaluation date supplied: no window and no file/wind-down verdict can be computed.
    decision = 'unresolved';
    compliance_flags.push('AS_OF_REQUIRED');
  } else if (statusInvalid) {
    decision = 'unresolved';
    compliance_flags.push('AUTH_STATUS_INVALID');
  } else if (statusActive && declared === null) {
    // The status verdict stands; only the date and window computation is refused. A refusal
    // without a date is never reported as pending or file.
    verdict = true;
    compliance_flags.push('DECISION_DATE_REQUIRED');
  } else if (statusActive && asOf > declared) {
    verdict = true;
    window_months = 0;
    effective_end_date = declared < cap ? declared : cap;
    if (declared > cap) {
      end_reason = 'statutory_deadline';
      compliance_flags.push('DECISION_AFTER_TRANSITIONAL_END');
    }
  } else {
    if (statusActive) {
      // Decision date not yet past as_of: compute to the sooner of the cap and the date.
      endDate = declared < cap ? declared : cap;
      effective_end_date = endDate;
      if (declared >= cap) end_reason = 'statutory_deadline';
    }
    const diffMs = new Date(endDate).getTime() - new Date(asOf).getTime();
    if (diffMs < 0) {
      // The transitional rule allows continuation "until 1 July 2026" at the latest, so any
      // as_of after that date is past the transitional regime. There is no remaining
      // window (never a negative or "-0" month count) and no "file" verdict: a provider
      // without a MiCA authorisation can no longer rely on the transitional regime.
      window_months = 0;
      decision = 'transitional-expired';
      compliance_flags.push('TRANSITIONAL_PERIOD_EXPIRED');
      expired = true;
    } else {
      window_months = Math.round(diffMs / (1000 * 60 * 60 * 24 * 30.44));

      if (existing_registration === 'no' && window_months < 1) {
        decision = 'wind-down';
      } else {
        decision = 'file';
      }

      if (window_months < 1) compliance_flags.push('DEADLINE_IMMINENT');
      if (decision === 'wind-down') compliance_flags.push('WIND_DOWN_PATH');
    }
    if (statusActive) compliance_flags.push('DECISION_NOT_YET_EFFECTIVE');
  }

  if (verdict) {
    decision = granted ? 'authorised' : 'must-cease';
    decision_label = granted ? 'authorised (transitional period ended)' : 'must cease (transitional period ended)';
  }

  // FLAG-MIRROR doctrine (AUTHORING-STANDARD, flag-mirror section): the conditional
  // compliance_flags are mirrored into output_payload.warnings so a chain gate can route
  // on this step's payload.
  const output_payload = {
    as_of: asOf,
    transitional_end_date: TRANSITIONAL_END,
    window_months,
    file_by_preconditions: verdict
      ? (granted ? PRECONDITIONS_AUTHORISED : PRECONDITIONS_MUST_CEASE)
      : expired
      ? [
          'Transitional period ended on 1 July 2026, so cease providing crypto-asset services in the Union until authorised under Article 63',
          'Ensure Art 62 application pack complete',
        ]
      : [
          'Submit authorization application to NCA before transitional end',
          'Ensure Art 62 application pack complete',
        ],
    decision,
    warnings: compliance_flags.slice(),
    state_specific_notes: 'Art 143(3) MiCA Reg. (EU) 2023/1114: providers lawfully serving before 30 December 2024 may continue until 1 July 2026 or until their Article 63 authorisation is granted or refused, whichever is sooner. Member States may disapply or shorten the regime (Art 143(3) second subparagraph); the ESMA grandfathering list records national expectations, some of which may not yet be in national law.',
    reference_version: '2026-09',
    note: 'DECISION-SUPPORT DRAFT. Verify current ESMA grandfathering list and national implementation against official sources.',
  };
  if (statusActive && asOf !== null) {
    // New outputs exist only when the caller supplied a granted/refused status.
    output_payload.authorisation_status = authorisation_status;
    output_payload.declared_decision_date = declared;
    output_payload.effective_end_date = effective_end_date;
    output_payload.end_reason = end_reason;
    output_payload.decision_label = decision_label;
    output_payload.decision_date_semantics = DECISION_DATE_SEMANTICS;
    output_payload.member_state_periods_note = MEMBER_STATE_PERIODS_NOTE;
  }

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    compute_mode: 'server',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: hash,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    audit_signature: {
      payloadType: 'application/vnd.openchain.graph+json;version=0.4',
      payload: '',
      signatures: [],
    },
  };
}
