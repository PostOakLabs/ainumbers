import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-220-reg-z-threshold-lookup';
const TOOL_VERSION = '1.2.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'lookup_reg_z_thresholds',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Reg Z threshold lookup service.
// This node exists because agents reliably hallucinate current-year dollar thresholds.
// Tables: qm_points_fees | hoepa | hpml | card_penalty
// All values version-pinned with Federal Register citations.
// Input: { year, table } → returns the full threshold row for that year.

// ---- QM POINTS-AND-FEES (§1026.43(e)(3)) ----
// Values and citations pinned from the CFPB annual threshold-adjustment notices
// (primary-text snapshots: research/clause-snapshots/ART220-QM-HOEPA-THRESHOLDS-FR-2021-2026-*.md).
const QM_POINTS_FEES = {
  2021: { fr_citation: 'FR 2020-15900, 85 FR 50944', effective: '2021-01-01', tier_1_min: 110260, tier_1_pct: 3, tier_2_fixed: 3308, tier_3_min: 22052, tier_3_pct: 5, tier_4_fixed: 1103, tier_5_pct: 8 },
  2022: { fr_citation: 'FR 2021-23478, 86 FR 60357', effective: '2022-01-01', tier_1_min: 114847, tier_1_pct: 3, tier_2_fixed: 3445, tier_3_min: 22969, tier_3_pct: 5, tier_4_fixed: 1148, tier_5_pct: 8 },
  2023: { fr_citation: 'FR 2022-28023, 87 FR 78831', effective: '2023-01-01', tier_1_min: 124331, tier_1_pct: 3, tier_2_fixed: 3730, tier_3_min: 24866, tier_3_pct: 5, tier_4_fixed: 1243, tier_5_pct: 8 },
  2024: { fr_citation: 'FR 2023-20476, 88 FR 65113', effective: '2024-01-01', tier_1_min: 130461, tier_1_pct: 3, tier_2_fixed: 3914, tier_3_min: 26092, tier_3_pct: 5, tier_4_fixed: 1305, tier_5_pct: 8 },
  2025: { fr_citation: 'FR 2024-27553, 89 FR 95080', effective: '2025-01-01', tier_1_min: 134841, tier_1_pct: 3, tier_2_fixed: 4045, tier_3_min: 26968, tier_3_pct: 5, tier_4_fixed: 1348, tier_5_pct: 8 },
  2026: { fr_citation: 'FR 2025-22773, 90 FR 57890', effective: '2026-01-01', tier_1_min: 137958, tier_1_pct: 3, tier_2_fixed: 4139, tier_3_min: 27592, tier_3_pct: 5, tier_4_fixed: 1380, tier_5_pct: 8 },
};

// ---- HOEPA HIGH-COST MORTGAGE (§1026.32(a)(1)) ----
// HOEPA rate spread trigger: APR > APOR + threshold pp
// HOEPA points-and-fees trigger (as % of loan or fixed floor)
const HOEPA = {
  2021: { fr_citation: 'FR 2020-15900, 85 FR 50944', effective: '2021-01-01', rate_spread_first_lien_pp: 6.5, rate_spread_sub_lien_pp: 8.5, points_fees_pct: 5, points_fees_floor: 1103 },
  2022: { fr_citation: 'FR 2021-23478, 86 FR 60357', effective: '2022-01-01', rate_spread_first_lien_pp: 6.5, rate_spread_sub_lien_pp: 8.5, points_fees_pct: 5, points_fees_floor: 1148 },
  2023: { fr_citation: 'FR 2022-28023, 87 FR 78831', effective: '2023-01-01', rate_spread_first_lien_pp: 6.5, rate_spread_sub_lien_pp: 8.5, points_fees_pct: 5, points_fees_floor: 1243 },
  2024: { fr_citation: 'FR 2023-20476, 88 FR 65113', effective: '2024-01-01', rate_spread_first_lien_pp: 6.5, rate_spread_sub_lien_pp: 8.5, points_fees_pct: 5, points_fees_floor: 1305 },
  // 2025 corrected from FR 2024-28929 / 1345 to the primary text (ART220-HOEPA-2025-CONSTANT-FIX-1,
  // folded into PR #1862; ruling 2026-09-11T23:28Z -- parity is restored by fixing art-220, never by
  // changing art-234 back). FR 2024-27553, 89 FR 95080: "Effective January 1, 2025, for purposes of
  // determining under Sec. 1026.32(a)(1)(ii) the points-and-fees coverage test under HOEPA to which a
  // transaction is subject, the total loan amount threshold figure is $26,968, and the adjusted
  // points-and-fees dollar trigger under Sec. 1026.32(a)(1)(ii)(B) is $1,348."
  2025: { fr_citation: 'FR 2024-27553, 89 FR 95080', effective: '2025-01-01', rate_spread_first_lien_pp: 6.5, rate_spread_sub_lien_pp: 8.5, points_fees_pct: 5, points_fees_floor: 1348 },
  2026: { fr_citation: 'FR 2025-22773, 90 FR 57890', effective: '2026-01-01', rate_spread_first_lien_pp: 6.5, rate_spread_sub_lien_pp: 8.5, points_fees_pct: 5, points_fees_floor: 1380 },
};

// ---- HPML HIGHER-PRICED MORTGAGE (§1026.35) ----
// HPML trigger: APR exceeds APOR by threshold pp
// (1.5 pp for first lien; 2.5 pp for jumbo first lien >= FHFA conforming limit; 3.5 pp for sub lien)
// These rate triggers are set by Dodd-Frank and do NOT change annually - stable since 2014-01-10 (that effective date rides each row's own `effective` field; re-verified as of 2026-09-20).
//
// FIELD RENAME (ART220-CARD-PENALTY-RECORD section 6c, adjudicated 2026-09-08): the annual dollar
// figure on these rows was mislabelled `escrow_exemption_threshold`. It is not the escrow
// exemption. That exemption is an ASSET-SIZE test on the creditor, denominated in billions and
// adjusted by its own separate annual rule (FR 2026-00085, 2026-01-07, $2.785 billion for 2026).
// The 27,200 / 28,500 / 31,000 / 32,400 / 33,500 / 34,200 series is instead the SPECIAL-APPRAISAL
// exemption for smaller loans, adjusted by the joint OCC / Board / Bureau rule titled "Appraisals
// for Higher-Priced Mortgage Loans Exemption Threshold". Each row's own fr_citation pins that
// year's joint rule, verbatim amounts.
// ⚠ The pre-rebase branch pinned the 2026 figure to FR 2025-22773; that attribution is wrong
// (2025-22773 does not amend, cite or mention this part anywhere - record section 7f) and main's
// 34,500 matched no published year. Both are corrected here.
const HPML = {
  2021: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2020-25872, 85 FR 79385 (eff. 2021-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 27200 },
  2022: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2021-25908, 86 FR 67843 (eff. 2022-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 28500 },
  2023: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2022-22820, 87 FR 63663 (eff. 2023-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 31000 },
  2024: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2023-25047, 88 FR 83311 (eff. 2024-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 32400 },
  2025: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2024-23277, 89 FR 82931 (eff. 2025-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 33500 },
  2026: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2025-22875, 90 FR 58141 (eff. 2026-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 34200 },
  // 2027: Reg Z 1026.35(c)(2)(ii) exemption threshold $35,500 (up from $34,200), FR 2026-24344, 91 FR 76955, published 2026-11-30, eff. 2027-01-01 (rate triggers unchanged).
  2027: { fr_citation: 'Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2026-24344, 91 FR 76955 (eff. 2027-01-01)', effective: '2014-01-10', first_lien_pp: 1.5, first_lien_jumbo_pp: 2.5, sub_lien_pp: 3.5, hpml_special_appraisal_exemption_threshold: 35500 },
};

// ---- CARD ACT PENALTY FEES (Reg Z 1026.52(b), Subpart G) ----
// Do NOT re-derive this table from the e-regulation site or the printed rule text: both still PRINT a rule a federal
// court set aside (as of 2026-12-04), and printed is not in force. Verify against the Federal Register.
//
// THE RULE: the safe harbor in force is $30 first violation / $41 subsequent violation,
// Reg Z 1026.52(b)(1)(ii)(A)/(B), effective 2022-01-01, for late fees and all other penalty
// fees, all issuers. Regulatory text, 86 FR 60360: "(A) $30; (B) $41 if the card issuer
// previously imposed a fee pursuant to paragraph (b)(1)(ii)(A) ..."; effective date, 86 FR 60357:
// "This final rule is effective January 1, 2022."
//
// THE VACATUR: the CFPB Credit Card Penalty Fees rule (89 FR 19128, FR doc 2024-05011, eff.
// 2024-05-14) would have set $8 for larger issuers' late fees and raised (A)/(B) to $32/$43.
// The court stayed it 2024-05-10, four days before its effective date, and on 2025-04-15
// set it aside in full on the parties' consent judgment (Chamber of Commerce v. CFPB,
// No. 4:24-cv-00213-P, N.D. Tex., ECF 150, as of 2025-04-15: "the Court hereby VACATES the rule
// entitled, Credit Card Penalty Fees (Regulation Z), 89 Fed. Reg. 19128 (Mar. 15, 2024)"). The
// order carves out no part of the rule, so the $32/$43 revision fell with the $8 cap. $8, $32
// and $43 never took effect. (5th Cir. No. 24-10266, 2024-05-03, is the mandamus about transfer,
// not a ruling on the rule; see 89 FR 19128.)
//
// UNSETTLED: Reg Z 1026.52(b)(1)(ii)(D) calls for annual adjustment, but the CFPB has published
// none since 2022 (87 FR 78831, 88 FR 65113, 89 FR 95080 and 90 FR 57890 do not amend 1026.52),
// and the printed rule text and the e-regulation site still show the vacated text (as of 2026-12-04). Rows 2024+ carry legal_status
// 'UNSETTLED' and compute() raises CARD_PENALTY_SAFE_HARBOR_UNSETTLED for them.
const CARD_PENALTY_NOTE_PRE2024 = 'General penalty-fee safe harbor under 12 CFR 1026.52(b)(1)(ii)(A)/(B), covering late fees and other violations alike: $29 first / $40 subsequent for 2021 (86 FR 60364, through December 31, 2021) and $30 / $41 from 2022-01-01 (86 FR 60357; text at 86 FR 60360).';
const CARD_PENALTY_NOTE_2024ON = 'General penalty-fee safe harbor under 12 CFR 1026.52(b)(1)(ii)(A)/(B): $30 for a first violation and $41 for each subsequent violation of the same type within the same or next six billing cycles, for late fees and other violations alike, for all card issuers. Last set by the CFPB effective 2022-01-01 (86 FR 60357; text at 86 FR 60360). The CFPB\'s 2024 Credit Card Penalty Fees rule (89 FR 19128), which would have set an $8 late fee for larger issuers and raised these amounts to $32 and $43, was stayed by the court on 2024-05-10, before its 2024-05-14 effective date, and vacated in full on 2025-04-15 (Chamber of Commerce v. CFPB, No. 4:24-cv-00213-P, N.D. Tex.). The CFPB has published no adjustment to these amounts since 2022, although 12 CFR 1026.52(b)(1)(ii)(D) calls for annual adjustment, and the printed CFR and eCFR still show the vacated text. Status: unsettled; confirm with counsel before relying on any amount other than $30 and $41.';
const CARD_PENALTY_CITATION_2024ON = 'Reg Z §1026.52(b)(1)(ii)(A)/(B); 86 FR 60357 (text 86 FR 60360), eff. 2022-01-01; not readjusted by 87 FR 78831, 88 FR 65113, 89 FR 95080 or 90 FR 57890; 89 FR 19128 stayed 2024-05-10 and vacated in full 2025-04-15 (N.D. Tex. 4:24-cv-00213-P)';
const CARD_PENALTY = {
  2021: { fr_citation: 'Reg Z §1026.52(b)(1)(ii)(A)/(B); 84 FR 37567', effective: '2019-08-01', late_fee_first: 29, late_fee_subsequent: 40, returned_payment: 29, over_limit: 29, note: CARD_PENALTY_NOTE_PRE2024 },
  2022: { fr_citation: 'Reg Z §1026.52(b)(1)(ii)(A)/(B); 86 FR 60357 (text 86 FR 60360)', effective: '2022-01-01', late_fee_first: 30, late_fee_subsequent: 41, returned_payment: 30, over_limit: 30, note: CARD_PENALTY_NOTE_PRE2024 },
  2023: { fr_citation: 'Reg Z §1026.52(b)(1)(ii)(A)/(B); 86 FR 60357 (text 86 FR 60360); not readjusted by 87 FR 78831', effective: '2022-01-01', late_fee_first: 30, late_fee_subsequent: 41, returned_payment: 30, over_limit: 30, note: CARD_PENALTY_NOTE_PRE2024 },
  // 2024-2026: deciding sources are 86 FR 60360 ($30/$41), the 2023-2026 annual notices (none amends 1026.52) and ECF 150 (vacates 89 FR 19128 in full).
  2024: { fr_citation: CARD_PENALTY_CITATION_2024ON, effective: '2022-01-01', late_fee_first: 30, late_fee_subsequent: 41, returned_payment: 30, over_limit: 30, legal_status: 'UNSETTLED', note: CARD_PENALTY_NOTE_2024ON },
  2025: { fr_citation: CARD_PENALTY_CITATION_2024ON, effective: '2022-01-01', late_fee_first: 30, late_fee_subsequent: 41, returned_payment: 30, over_limit: 30, legal_status: 'UNSETTLED', note: CARD_PENALTY_NOTE_2024ON },
  2026: { fr_citation: CARD_PENALTY_CITATION_2024ON, effective: '2022-01-01', late_fee_first: 30, late_fee_subsequent: 41, returned_payment: 30, over_limit: 30, legal_status: 'UNSETTLED', note: CARD_PENALTY_NOTE_2024ON },
};

const TABLES = {
  qm_points_fees: QM_POINTS_FEES,
  hoepa: HOEPA,
  hpml: HPML,
  card_penalty: CARD_PENALTY,
};

const VALID_TABLES = Object.keys(TABLES);

// Single-writer export (ART220-TABLE-SINGLE-WRITER-1): the node page's TABLES block is
// generated from this object by scripts/check-art220-table-parity.mjs; the page never
// hand-maintains a second copy of these constants.
export const THRESHOLD_TABLES = TABLES;

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }

export function compute(pp) {
  pp = pp || {};

  const year = Math.round(safeNum(pp.year, 2026));
  const table = String(pp.table || 'qm_points_fees');

  if (!VALID_TABLES.includes(table)) {
    return {
      output_payload: {
        error: 'unknown_table', table, valid_tables: VALID_TABLES,
        year, note: 'Supported tables: qm_points_fees, hoepa, hpml, card_penalty',
      },
      compliance_flags: ['LOOKUP_TABLE_UNKNOWN'],
    };
  }

  const tableData = TABLES[table];
  const row = tableData[year];
  const available_years = Object.keys(tableData).map(Number).sort((a, b) => a - b);

  if (!row) {
    return {
      output_payload: {
        error: 'year_not_in_table', table, year, available_years,
        note: 'Only years ' + available_years[0] + '-' + available_years[available_years.length - 1] + ' are in this version-pinned table.',
      },
      compliance_flags: ['LOOKUP_YEAR_UNAVAILABLE'],
    };
  }

  const isCard = table === 'card_penalty';
  const output_payload = {
    table,
    year,
    available_years,
    data: row,
    regulatory_basis: 'Reg Z 12 CFR 1026 (version-pinned threshold table)',
    note: isCard
      ? 'This node exists because agents hallucinate current-year dollar thresholds. Values are pinned at build time; refresh yearly. Verify against the Federal Register, not the eCFR or CFPB eRegs, which print stale or vacated amounts for §1026.52.'
      : 'This node exists because agents hallucinate current-year dollar thresholds. Values are pinned at build time; refresh yearly. Always verify at consumerfinance.gov for the latest effective rule.',
  };

  const compliance_flags = [];
  if (isCard && year >= 2024) {
    compliance_flags.push('CARD_PENALTY_SAFE_HARBOR_UNSETTLED');
    output_payload.caveats = ['CARD_PENALTY_SAFE_HARBOR_UNSETTLED: legal status unsettled; confirm with counsel before relying on any amount other than $30 and $41.'];
  }

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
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
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
