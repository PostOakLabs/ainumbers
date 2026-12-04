// _mr-pilot.discovery.mjs — MR-SHAPE-PBT-PILOT-1 DISCOVERY-leg runner (NON-BLOCKING).
// NOT a *.proptest.mjs: run-proptests.mjs globs only that suffix, so this is never a CI
// floor and the committed-seed leg of every kernel (including the ten pilot kernels' own
// proptest files, left byte-identical) is untouched. It never edits a kernel, never asserts
// a pass/fail verdict on a kernel, and always exits 0: every failure is a FINDING routed to
// its own row (HASH-NEUTRAL != PROOF-NEUTRAL: a fix to a sealed kernel forces a re-prove).
//
// Run: node chaingraph/kernels/__proptests__/_mr-pilot.discovery.mjs [--seed N] [--out file.json]
//   default seed = rotatingSeed() (calendar-day bucket), same discipline as the value-level leg.
//
// Pilot set chosen by RULE (see research findings doc): money-math-tier kernels whose first
// committed fixture vector carries a non-empty array-of-objects field with a numeric member,
// ranked by money-math mutant count, top 8, plus art-705-bond-ladder-builder and
// art-326-tvm-xirr force-included.
//
// Per kernel the runner reports, in ISO/IEC/IEEE 29119-4 section 6.2.11 terms, metamorphic
// relations applicable / passed / failed / not-applicable, plus a "shape smoke" over a size
// ramp (0, 1, 2, typical, large) that records throws, shape violations and refusals by n.

import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  mulberry32, rotatingSeed, findShapeViolations, shapedLengths, genShapedArray,
  shrinkShapedFailure, checkRelation, MR_TEMPLATES,
} from './_pbt-common.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const KERNELS = join(HERE, '..');

const NA_ORDER = 'item order is part of the kernel contract (sequential / chained / priority semantics)';

function addDays(iso, days) {
  const d = new Date(`${iso}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

// Per-kernel opt-in table. Options absent => that relation is recorded not-applicable with
// the declared reason. `fixup(pp, n, rng)` repairs cross-field invariants that a longer or
// shorter list legitimately needs (e.g. weights summing to one).
export const PILOT = [
  {
    id: '733-servicing-compliance-clock', arrayKey: 'events', minLength: 0, maxLength: 24,
    mr: { permutation: {}, relabel: { reason: 'no identifier field on events' }, zero: { reason: 'no additive amount' }, split: { reason: 'no additive amount' }, scale: { reason: 'no monetary input' } },
  },
  {
    id: 'art-596-ap2-x402-cart-correlation', arrayKey: 'cart_items', minLength: 0, maxLength: 24,
    mr: {
      permutation: { reason: 'cart_root is a hash chain over ordered items (' + NA_ORDER + ')' },
      relabel: { reason: 'sku/description are bound into cart_root' },
      zero: { reason: 'cart total must equal the signed authorization value' },
      split: { reason: 'cart_root binds item boundaries' },
      scale: { reason: 'authorization value is a signed absolute amount' },
    },
  },
  {
    id: 'art-571-lease-schedule-recompute-asc842-ifrs16', arrayKey: 'payment_schedule', minLength: 1, maxLength: 24,
    mr: {
      // `where` is an index-path echo ("payment_schedule[2]") inside rejected_inputs, declared.
      permutation: { ignore: ['where'] },
      relabel: { reason: 'no identifier field' },
      zero: { zeroItem: (pp) => ({ date: pp.payment_schedule[pp.payment_schedule.length - 1].date, amount_minor: 0 }) },
      split: { splitKey: 'amount_minor', integer: true },
      scale: { reason: 'preparer_schedule and fair_value are signed absolute figures' },
    },
  },
  {
    id: 'art-701-three-way-invoice-match', arrayKey: 'prior_invoices', minLength: 0, maxLength: 24,
    mr: { permutation: {}, relabel: { reason: 'invoice numbers drive duplicate detection and are echoed' }, zero: { reason: 'no additive amount in prior_invoices' }, split: { reason: 'no additive amount in prior_invoices' }, scale: { reason: 'tolerance bands are absolute minor units' } },
  },
  {
    id: 'art-662-odnsf-fee-recompute', arrayKey: 'ledger', minLength: 0, maxLength: 24,
    mr: {
      permutation: { reason: NA_ORDER + ': posting_order_policy decides sequence' },
      relabel: { labelKeys: ['txn_id', 'representment_of'] },
      zero: { reason: 'a zero-amount transaction is itself an event row' },
      split: { reason: 'one overdraft event per transaction; splitting changes fee count by design' },
      scale: { reason: 'fee schedule is fixed absolute amounts, not proportional' },
    },
  },
  {
    id: 'art-595-ap2-cartmandate-hashchain-builder', arrayKey: 'cart_items', minLength: 0, maxLength: 24,
    mr: { permutation: { reason: 'hash chain is order-bound (' + NA_ORDER + ')' }, relabel: { reason: 'sku bound into the chain' }, zero: { reason: 'every item is a chain link' }, split: { reason: 'every item is a chain link' }, scale: { reason: 'unit prices are bound into the chain' } },
  },
  {
    id: 'art-626-deterministic-amortization-schedule', arrayKey: 'periods', minLength: 0, maxLength: 24,
    mr: { permutation: { reason: NA_ORDER }, relabel: { reason: 'no identifier field' }, zero: { reason: 'every period is a schedule row' }, split: { reason: 'every period is a schedule row' }, scale: { reason: 'periods carry absolute payments against a principal' } },
  },
  {
    id: 'art-509-recompute-payment-waterfall', arrayKey: 'available_funds', minLength: 1, maxLength: 12,
    mr: { permutation: {}, relabel: { reason: 'ledger names are bound to priority_ladder' }, zero: { zeroItem: () => ({ ledger: 'interest', amount_minor_units: 0 }) }, split: { splitKey: 'amount_minor_units', integer: true }, scale: { reason: 'step caps and amounts due are absolute' } },
  },
  {
    id: 'art-705-bond-ladder-builder', arrayKey: 'rungs', minLength: 1, maxLength: 24,
    fixup(pp) {
      const n = pp.rungs.length;
      pp.rungs = pp.rungs.map((r) => ({ ...r, target_weight: 1 / n }));
      return pp;
    },
    mr: {
      // by-design echoes, declared: `rung` is the 1-based position label, `num_rungs` the item count.
      permutation: { ignore: ['rung'] },
      relabel: { reason: 'no identifier field on rungs' },
      zero: { zeroItem: (pp) => ({ ...pp.rungs[0], target_weight: 0 }), ignore: ['num_rungs'] },
      split: { splitKey: 'target_weight', ignore: ['num_rungs'] },
      // price is rounded to 2 decimals (kernel's declared rounding): +-0.005 per value.
      scale: { scale: (pp, k) => ({ ...pp, notional: pp.notional * k }), rounding: 5e-3 },
    },
  },
  {
    id: 'art-326-tvm-xirr', arrayKey: 'cash_flows', minLength: 2, maxLength: 24,
    // Dated, one outflow then inflows; the first flow anchors the day count.
    build(pp, n) {
      const flows = [{ amount: -1000, date: '2020-01-01' }];
      for (let i = 1; i < n; i++) flows.push({ amount: Math.round((1500 / (n - 1)) * 100) / 100, date: addDays('2020-01-01', 90 * i) });
      return { ...pp, cash_flows: flows };
    },
    mr: {
      permutation: { ignore: ['anchor_date'] },
      relabel: { reason: 'no identifier field on cash flows' },
      zero: { zeroItem: (pp) => ({ amount: 0, date: pp.cash_flows[0].date }), ignore: ['num_cash_flows'] },
      split: { splitKey: 'amount', ignore: ['num_cash_flows'] },
      scale: { scale: (pp, k) => ({ ...pp, cash_flows: pp.cash_flows.map((f) => ({ ...f, amount: f.amount * k })) }), rounding: 5e-7 },
    },
  },
];

function loadFixtureBase(spec) {
  const fx = JSON.parse(readFileSync(join(KERNELS, 'fixtures', `${spec.id}.fixtures.json`), 'utf8'));
  const vectors = fx.vectors || fx.cases || [];
  const pool = [];
  const seen = new Set();
  for (const v of vectors) {
    const arr = (v.policy_parameters || {})[spec.arrayKey];
    if (!Array.isArray(arr)) continue;
    for (const it of arr) { const s = JSON.stringify(it); if (!seen.has(s)) { seen.add(s); pool.push(it); } }
  }
  const baseVec = vectors.find((v) => Array.isArray((v.policy_parameters || {})[spec.arrayKey]) && v.policy_parameters[spec.arrayKey].length > 0);
  return { basePP: baseVec.policy_parameters, pool };
}

function isRefused(res) {
  const o = res && res.output_payload;
  return !!(o && typeof o === 'object' && (o.error || (Array.isArray(o.domain_errors) && o.domain_errors.length)));
}

function buildInput(spec, basePP, pool, rng, n) {
  if (spec.build) return spec.build(basePP, n);
  const items = genShapedArray(rng, { make: (r) => JSON.parse(JSON.stringify(pool[Math.floor(r() * pool.length)])) }, n);
  const pp = { ...JSON.parse(JSON.stringify(basePP)), [spec.arrayKey]: items };
  return spec.fixup ? spec.fixup(pp, n, rng) : pp;
}

function relationTemplates(spec) {
  const mr = spec.mr;
  const ak = spec.arrayKey;
  const na = (o) => (o && o.reason ? { reason: o.reason } : null);
  const tolFor = (o) => ({ abs: (o && o.rounding) || 1e-9, rel: 1e-9 });
  return [
    MR_TEMPLATES.permutation({ arrayKey: na(mr.permutation) ? null : ak, ignore: mr.permutation.ignore, tol: { abs: 1e-9, rel: 1e-9 }, reason: mr.permutation.reason }),
    MR_TEMPLATES.relabel({ arrayKey: ak, labelKeys: mr.relabel.labelKeys, ignore: mr.relabel.ignore, tol: { abs: 1e-9, rel: 1e-9 }, reason: mr.relabel.reason }),
    MR_TEMPLATES.zeroElement({ arrayKey: ak, zeroItem: mr.zero.zeroItem, ignore: mr.zero.ignore, tol: tolFor(mr.zero), reason: mr.zero.reason }),
    MR_TEMPLATES.splitMerge({ arrayKey: ak, splitKey: mr.split.splitKey, integer: mr.split.integer, ignore: mr.split.ignore, tol: tolFor(mr.split), reason: mr.split.reason }),
    MR_TEMPLATES.homogeneousScaling({ scale: mr.scale.scale, ignore: mr.scale.ignore, tol: { abs: mr.scale.rounding || 1e-6, rel: 1e-9 }, reason: mr.scale.reason }),
  ];
}

export async function runPilotKernel(spec, seed) {
  const mod = await import(pathToFileURL(join(KERNELS, `${spec.id}.kernel.mjs`)).href);
  const compute = mod.compute;
  const { basePP, pool } = loadFixtureBase(spec);
  const rng = mulberry32(seed ^ 0x5eed);
  const lengths = shapedLengths(rng, { minLength: spec.minLength, maxLength: spec.maxLength, typical: 8, extra: 2 });
  const templates = relationTemplates(spec);
  const smoke = [];
  const relations = {};
  for (const t of templates) relations[t.name] = { applicable: 0, passed: 0, failed: 0, notApplicable: 0, naReasons: {}, failures: [] };
  for (const n of lengths) {
    const input = buildInput(spec, basePP, pool, rng, n);
    // shape smoke: throw / non-finite / refusal by n
    let row = { n };
    try {
      const res = compute(input);
      const viol = findShapeViolations(res.output_payload);
      if (viol.length) row.shape_violations = viol.slice(0, 3);
      if (isRefused(res)) row.refused = String(res.output_payload.error || 'domain_errors');
    } catch (e) { row.threw = String((e && e.message) || e).slice(0, 160); }
    smoke.push(row);
    for (const t of templates) {
      const rec = checkRelation(spec.id, compute, input, t.transform, t);
      const slot = relations[t.name];
      if (rec.status === 'not-applicable') {
        slot.notApplicable++;
        const r = rec.reason || 'n/a';
        slot.naReasons[r] = (slot.naReasons[r] || 0) + 1;
      } else {
        slot.applicable++;
        if (rec.status === 'pass') slot.passed++;
        else {
          slot.failed++;
          if (slot.failures.length < 3) {
            const failsAt = (items) => checkRelation(spec.id, compute, rebuild(spec, input, items), t.transform, t).status === 'fail';
            const shrunk = shrinkShapedFailure(input[spec.arrayKey], failsAt, { minLength: spec.minLength });
            slot.failures.push({ n, detail: rec.detail, shrunk_length: shrunk.firstFailingLength, shrunk_items: shrunk.items });
          }
        }
      }
    }
  }
  const sum = (k) => Object.values(relations).reduce((a, r) => a + r[k], 0);
  return {
    kernelId: spec.id, arrayKey: spec.arrayKey, seed, lengths, smoke, relations,
    coverage_29119_4_6_2_11: {
      relation_templates: templates.length,
      relation_templates_applicable: Object.values(relations).filter((r) => r.applicable > 0).length,
      checks_applicable: sum('applicable'), checks_passed: sum('passed'), checks_failed: sum('failed'), checks_not_applicable: sum('notApplicable'),
    },
  };
}

function rebuild(spec, input, items) {
  const pp = { ...input, [spec.arrayKey]: items };
  return spec.fixup ? spec.fixup(pp, items.length) : pp;
}

const isMain = process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url;
if (isMain) {
  const argv = process.argv.slice(2);
  const si = argv.indexOf('--seed');
  const oi = argv.indexOf('--out');
  const seed = si !== -1 ? Number(argv[si + 1]) : rotatingSeed();
  /** @type {any[]} */
  const results = [];
  for (const spec of PILOT) {
    try { results.push(await runPilotKernel(spec, seed)); }
    catch (e) { results.push({ kernelId: spec.id, error: String((e && e.stack) || e).slice(0, 400) }); }
  }
  const json = JSON.stringify({ leg: 'mr-shape-pbt-pilot discovery (non-blocking)', seed, results }, null, 2);
  if (oi !== -1) writeFileSync(argv[oi + 1], json); else console.log(json);
  for (const r of results) {
    if (r.error) { console.log(`${r.kernelId}: LOAD/RUN ERROR`); continue; }
    const c = r.coverage_29119_4_6_2_11;
    console.log(`${r.kernelId}: relations applicable ${c.checks_applicable} / passed ${c.checks_passed} / failed ${c.checks_failed} / not-applicable ${c.checks_not_applicable}`);
  }
  console.log('NON-BLOCKING discovery leg: exit 0 regardless. Route each failure to its own row; never fix kernels here.');
  process.exit(0);
}
