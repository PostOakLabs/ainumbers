// kernel_digest_at_authoring: sha256:b276ab0180f43c84228abc5e3ef91dac0d7b208f6e1288fa5a620a7dee6a3a21
// FV floor (PBT-floor tier, FV-PBT-FLOOR-BUILD-SPEC.md) for art-618-naic-clo-rbc-factor-calculator.
// Engineering QC only -- no assurance-grade vocabulary. Separate from, and narrower than, the
// class-A exhaustive-enumeration verification artifact at research/NAIC-CLO-RBC-K-1-verification-artifact.json,
// which checks the full 31-state declared domain against an independently-transcribed factor table.

import { compute } from '../art-618-naic-clo-rbc-factor-calculator.kernel.mjs';
import { deepStrictEqual, ok } from 'node:assert';

const VALID_DESIGNATIONS = [
  '1.A', '1.B', '1.C', '1.D', '1.E', '1.F', '1.G',
  '2.A', '2.B', '2.C',
  '3.A', '3.B', '3.C',
  '4.A', '4.B', '4.C',
  '5.A', '5.B', '5.C',
  '6',
];

function run() {
  // Property: portfolio_total_rbc_requirement is always the sum of per-tranche rbc_requirement.
  for (const d of VALID_DESIGNATIONS) {
    const pp = { tranches: [
      { naic_designation: d, book_adjusted_carrying_value: 1000000 },
      { naic_designation: d, book_adjusted_carrying_value: 250000 },
    ] };
    const { output_payload } = compute(pp);
    const sum = output_payload.tranches.reduce((a, t) => a + t.rbc_requirement, 0);
    deepStrictEqual(output_payload.portfolio_total_rbc_requirement, sum, `portfolio sum property failed for ${d}`);
  }

  // Property: applied_factor is always a non-negative number <= 1 for every valid designation, at
  // both override states (where eligible).
  for (const d of VALID_DESIGNATIONS) {
    for (const thin of [false, true]) {
      const pp = { tranches: [{ naic_designation: d, book_adjusted_carrying_value: 100, bsl_thin_tranche: thin, tranche_thickness_pct: thin ? 2 : 50 }] };
      const { output_payload } = compute(pp);
      const f = output_payload.tranches[0].applied_factor;
      ok(typeof f === 'number' && f >= 0 && f <= 1, `applied_factor out of range for ${d} thin=${thin}: ${f}`);
    }
  }

  // Property: zero book/adjusted carrying value always yields a zero RBC requirement, for every
  // valid designation.
  for (const d of VALID_DESIGNATIONS) {
    const { output_payload } = compute({ tranches: [{ naic_designation: d, book_adjusted_carrying_value: 0 }] });
    deepStrictEqual(output_payload.tranches[0].rbc_requirement, 0, `zero-BACV property failed for ${d}`);
  }

  // Property: an unrecognized designation is always flagged as an error and contributes zero to
  // the portfolio total, never silently priced.
  {
    const { output_payload } = compute({ tranches: [{ naic_designation: 'not-a-designation', book_adjusted_carrying_value: 999999 }] });
    deepStrictEqual(output_payload.tranches[0].error, 'unrecognized_naic_designation');
    deepStrictEqual(output_payload.tranches[0].rbc_requirement, 0);
  }

  // Property: the thin-tranche override never applies to a designation outside the eligible set
  // (1.A-1.G, 2.A, 2.B), regardless of the caller-supplied flags.
  for (const d of ['1.A', '1.B', '1.C', '1.D', '1.E', '1.F', '1.G', '2.A', '2.B']) {
    const { output_payload } = compute({ tranches: [{ naic_designation: d, book_adjusted_carrying_value: 100, bsl_thin_tranche: true, tranche_thickness_pct: 1 }] });
    deepStrictEqual(output_payload.tranches[0].override_applied, false, `override incorrectly applied for ineligible designation ${d}`);
  }

  // ---- MUTATION-FLOOR cure (2026-12-05): rule-derived properties. Rule text, from the kernel's cited
  // LR002 description: the BSL thin-tranche override (factor 0.1177) is eligible only for a designation
  // at or below 2.C in the credit-quality order AND a tranche thickness of at most 4 percent AND the
  // caller's claim; the requirement is ROUND(MAX(0, BACV) x factor, 0); portfolio totals are sums.
  const ORDER = VALID_DESIGNATIONS; // best to worst, the LR002 credit-quality order
  const ELIGIBLE_FROM = ORDER.indexOf('2.C');
  const tr = (d, extra = {}) => ({ naic_designation: d, book_adjusted_carrying_value: 10000, ...extra });
  const one = (t) => compute({ tranches: [t] }).output_payload.tranches[0];

  // P-override matrix: designation x claim x thickness
  for (const [i, d] of ORDER.entries()) {
    for (const claim of [true, false, 'true', 1, undefined]) {
      for (const thick of [undefined, 'abc', 0, 3.99, 4, 4.0001, 50]) {
        const t = one(tr(d, { bsl_thin_tranche: claim, tranche_thickness_pct: thick }));
        const eligible = i >= ELIGIBLE_FROM;
        const thickOk = typeof thick === 'number' && thick <= 4;
        const want = eligible && claim === true && thickOk;
        deepStrictEqual(t.override_eligible, eligible, `override_eligible ${d}`);
        deepStrictEqual(t.override_applied, want, `override_applied ${d} claim=${claim} thick=${thick}`);
        if (want) {
          deepStrictEqual(t.applied_factor, 0.1177, `override factor ${d}`);
          deepStrictEqual(t.rbc_requirement, 1177, `override requirement ${d}`);
        }
      }
    }
  }

  // P-requirement: ROUND(BACV x applied_factor, 0), with non-override factors nondecreasing down the order
  let prev = -1;
  for (const d of ORDER) {
    const t = one(tr(d, { book_adjusted_carrying_value: 3333 }));
    ok(t.applied_factor >= prev, `factor not nondecreasing at ${d}`);
    prev = t.applied_factor;
    deepStrictEqual(t.rbc_requirement, Math.round(3333 * t.applied_factor), `requirement mismatch ${d}`);
    ok(t.rbc_requirement <= 3333, `requirement exceeds carrying value ${d}`);
    deepStrictEqual(t.naic_designation, d);
    deepStrictEqual(t.error, null);
  }
  deepStrictEqual(one(tr('6', { book_adjusted_carrying_value: 1000000 })).applied_factor, one(tr('6', { book_adjusted_carrying_value: 1 })).applied_factor);
  deepStrictEqual(one(tr('2.c')).naic_designation, '2.C', 'lowercase designation normalizes');
  deepStrictEqual(one(tr('2.C', { bsl_thin_tranche: true, tranche_thickness_pct: 3333 / 1000 })).override_applied, true);

  // P-negative: a negative carrying value is clamped to zero everywhere
  {
    const t = one(tr('3.A', { book_adjusted_carrying_value: -500 }));
    deepStrictEqual(t.book_adjusted_carrying_value, 0);
    deepStrictEqual(t.rbc_requirement, 0);
    const p = compute({ tranches: [tr('3.A', { book_adjusted_carrying_value: -500 }), tr('3.A', { book_adjusted_carrying_value: 700 })] }).output_payload;
    deepStrictEqual(p.portfolio_total_bacv, 700);
  }

  // P-totals: BACV total is the sum and the count is the tranche count
  {
    const p = compute({ tranches: [tr('1.A', { book_adjusted_carrying_value: 100 }), tr('4.B', { book_adjusted_carrying_value: 250 }), tr('zz', { book_adjusted_carrying_value: 50 })] }).output_payload;
    deepStrictEqual(p.portfolio_total_bacv, 400);
    deepStrictEqual(p.tranche_count, 3);
    deepStrictEqual(compute({ tranches: 'not-an-array' }).output_payload.tranche_count, 0);
    deepStrictEqual(compute({}).output_payload.portfolio_total_bacv, 0);
    deepStrictEqual(compute(undefined).output_payload.tranche_count, 0);
  }

  // P-flags and verify note: exact flag sets, one tranche among several triggering each
  {
    const good = tr('1.A');
    const bad = tr('nope');
    const thin = tr('4.A', { bsl_thin_tranche: true, tranche_thickness_pct: 2 });
    const clean = compute({ tranches: [good, good] });
    deepStrictEqual(clean.compliance_flags, { NAIC_CLO_RBC_RECOMPUTE: true });
    deepStrictEqual(clean.output_payload.verify_note, 'recompute matches the adopted grid');
    deepStrictEqual(compute({ tranches: [] }).compliance_flags, { NAIC_CLO_RBC_RECOMPUTE: true });
    const withBad = compute({ tranches: [good, bad, good] });
    deepStrictEqual(withBad.compliance_flags, { NAIC_CLO_RBC_RECOMPUTE: true, UNRECOGNIZED_DESIGNATION_PRESENT: true });
    ok(withBad.output_payload.verify_note.startsWith('recompute diverges'), 'verify note on error');
    const withThin = compute({ tranches: [good, thin, good] });
    deepStrictEqual(withThin.compliance_flags, { NAIC_CLO_RBC_RECOMPUTE: true, BSL_THIN_TRANCHE_OVERRIDE_APPLIED: true });
    const both = compute({ tranches: [bad, thin] });
    deepStrictEqual(Object.keys(both.compliance_flags).sort(), ['BSL_THIN_TRANCHE_OVERRIDE_APPLIED', 'NAIC_CLO_RBC_RECOMPUTE', 'UNRECOGNIZED_DESIGNATION_PRESENT']);
    ok(typeof clean.output_payload.naic_clo_rbc_factor_vintage === 'string' && clean.output_payload.naic_clo_rbc_factor_vintage.length > 0);
    ok(typeof clean.output_payload.scope_note === 'string' && clean.output_payload.scope_note.length > 0);
  }

  // P-unrecognized: the full shape of an excluded tranche
  {
    const t = one({ naic_designation: undefined, book_adjusted_carrying_value: 900, bsl_thin_tranche: true, tranche_thickness_pct: 1 });
    deepStrictEqual(t, { naic_designation: null, tranche_thickness_pct: 1, book_adjusted_carrying_value: 900, override_eligible: false, override_applied: false, applied_factor: null, rbc_requirement: 0, error: 'unrecognized_naic_designation' });
  }

  console.log('OK art-618-naic-clo-rbc-factor-calculator.proptest.mjs — all properties held');
}

run();
