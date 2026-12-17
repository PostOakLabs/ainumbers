#!/usr/bin/env node
/**
 * gen-input-schemas.selftest.mjs — controls for MANIFEST-SCHEMA-BACKFILL-1's
 * schema generator (scripts/gen-input-schemas.mjs).
 *
 * GREEN controls prove the inference rules derive what the code evidences;
 * the RED control proves the --check freshness gate actually REDS on a
 * hand-edit to a provenance-marked schema block (SO #34c: a gate that has
 * only ever been observed green has not been observed at all — here it is
 * observed red, by mutation, in the same run).
 *
 * Row-mandated controls:
 *   - enum inference (>=2 evidenced literals -> enum with the literal set)
 *   - unknown-type honesty (no evidenced type -> NO `type` key + the description
 *     sentence; MCP-SCHEMA-CONFORMANCE-1, RULINGS 2026-09-10T20:30:44Z — the
 *     pre-ruling `"type": "unknown"` is not valid JSON Schema)
 * Plus: default capture (?? lit / destructure = lit / safeNum(pp.f, lit)),
 *       required rule (bare-only reads + no default -> required; ?. or default -> optional),
 *       array inference (for..of), conflicting evidence -> type omitted,
 *       property set == sweep extractor's read set (exactness),
 *       provenance mark at the manifest level (never inside the schema object),
 *       --check green on BOTH shapes (new + legacy transition), red-by-mutation,
 *       RED control: a fixture rendered with `"type": "unknown"` FAILS the
 *       check-manifest-schema.mjs illegal-type validator,
 *       WebMCP flip guard (TODO function_name never flips; a real mapped name does).
 *
 * Run: node scripts/gen-input-schemas.selftest.mjs   (exit 1 on any failed control)
 */
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { execFileSync } from 'node:child_process';
import { deriveInputSchema, checkDerivedSchemas, wouldFlipToEmittable, foldOwnedManifest, mechanicalDescription, PROVENANCE, TYPE_NOT_EVIDENCED } from './gen-input-schemas.mjs';
import { illegalTypeViolations, validate as schemaValidate } from './check-manifest-schema.mjs';
import { gitEnv } from './_git-env-lib.mjs';

const failures = [];
function check(name, ok, detail) {
  if (ok) console.log(`  ✓ ${name}`);
  else { console.error(`  ✗ ${name}${detail ? ' — ' + detail : ''}`); failures.push(name); }
}

const KERNELS = {
  'fx-901-enum-inference': `const TOOL_ID = 'fx-901-enum-inference';
function safeNum(v, d) { const n = Number(v); return Number.isFinite(n) ? n : d; }
export function compute(pp) {
  const level = pp.risk_level === 'low' ? 1 : pp.risk_level === 'high' ? 3 : 2;
  if (pp.risk_level === 'medium') { return { level }; }
  const floor = safeNum(pp.floor_usd, 250);
  return { level, floor, mode: level };
}
export function buildArtifact(input) { return { artifact: input }; }
`,
  'fx-902-unknown-honesty': `const TOOL_ID = 'fx-902-unknown-honesty';
export function compute(pp) {
  return { echoed: pp.mystery_payload, other: pp?.mystery_payload };
}
export function buildArtifact(input) { return { artifact: input }; }
`,
  'fx-903-defaults-required': `const TOOL_ID = 'fx-903-defaults-required';
function helper(q) { return q.discount ?? 0; }
export function compute(pp) {
  const { horizon_yrs = 10 } = pp;
  const cap = safeNum(pp.cap_mn, 5);
  const hard = pp.absolute_min + 1;
  const sub = pp.sub_min - 1;
  const soft = pp?.tolerated_min ?? 0;
  let total = 0;
  for (const v of pp.line_items) total += v;
  const dflt = pp.discount ?? 0;
  helper(pp);
  return { total, cap, hard, sub, soft, horizon_yrs, dflt };
}
export function buildArtifact(input) { return { artifact: input }; }
`,
  'fx-904-conflict-unknown': `const TOOL_ID = 'fx-904-conflict-unknown';
export function compute(pp) {
  const a = Number(pp.dual_nature);
  const b = pp.dual_nature.trim();
  return { a, b };
}
export function buildArtifact(input) { return { artifact: input }; }
`,
  // D1: a non-identifier string default must survive (stripJS blanks it).
  'fx-905-string-default': `const TOOL_ID = 'fx-905-string-default';
export function compute(pp) {
  const algo = pp.pqc_algorithm ?? 'ML-DSA-65';
  return { algo };
}
export function buildArtifact(input) { return { artifact: input }; }
`,
  // D1: a comment before the next destructuring default must not hide it (art-71 shape).
  'fx-906-comment-before-default': `const TOOL_ID = 'fx-906-comment-before-default';
export function compute(pp) {
  const {
    first_usd = null, // 'a'|'b' note with a quote
    horizon_yrs = 7, // years
    label_text = 'Q1-2026', // free text
  } = pp;
  return { first_usd, horizon_yrs, label_text };
}
export function buildArtifact(input) { return { artifact: input }; }
`,
};

const expected = {
  'fx-905-string-default': {
    properties: { pqc_algorithm: { default: 'ML-DSA-65' } },
    typeless: [],
    required: [],
  },
  'fx-906-comment-before-default': {
    properties: { horizon_yrs: { default: 7 }, label_text: { default: 'Q1-2026' } },
    typeless: [],
    required: [],
  },
  'fx-901-enum-inference': {
    properties: {
      risk_level: { type: 'string', enum: ['high', 'low', 'medium'] },
      floor_usd: { type: 'number', default: 250, description: 'Amount in US dollars' },
    },
    typeless: [],
    required: ['risk_level'],
  },
  'fx-902-unknown-honesty': {
    properties: { mystery_payload: { description: TYPE_NOT_EVIDENCED } },
    typeless: ['mystery_payload'], // no evidenced type -> NO `type` key + the sentence (never "unknown")
    required: [], // one bare + one ?. read: the kernel contemplates absence -> optional by rule
  },
  'fx-903-defaults-required': {
    properties: {
      horizon_yrs: { type: undefined, default: 10, description: `Duration in years${'; ' + TYPE_NOT_EVIDENCED}` }, // type OMITTED (checked via typeless below)
      cap_mn: { type: 'number', default: 5, description: 'Amount in millions' },
      absolute_min: { description: TYPE_NOT_EVIDENCED }, // `+ 1` is concat-ambiguous in JS — NOT number evidence
      sub_min: { type: 'number' }, // `- 1` has no string overload — number evidence
      tolerated_min: { default: 0, description: TYPE_NOT_EVIDENCED },
      line_items: { type: 'array' },
      discount: { default: 0, description: TYPE_NOT_EVIDENCED },
    },
    typeless: ['horizon_yrs', 'absolute_min', 'tolerated_min', 'discount'],
    required: ['absolute_min', 'sub_min', 'line_items'],
  },
  'fx-904-conflict-unknown': {
    properties: { dual_nature: { description: TYPE_NOT_EVIDENCED } },
    typeless: ['dual_nature'], // conflicting evidence -> OMITTED (never pick a winner)
    required: ['dual_nature'],
  },
};

async function main() {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'msb-selftest-'));
  try {
    // ── fixture tree ──
    fs.mkdirSync(path.join(tmp, 'chaingraph', 'kernels'), { recursive: true });
    fs.mkdirSync(path.join(tmp, 'manifests'), { recursive: true });
    for (const [id, src] of Object.entries(KERNELS)) {
      fs.writeFileSync(path.join(tmp, 'chaingraph', 'kernels', `${id}.kernel.mjs`), src, 'utf8');
    }
    execFileSync('git', ['init', '-q'], { cwd: tmp, env: gitEnv() });
    execFileSync('git', ['add', '-A'], { cwd: tmp, env: gitEnv() });

    // ── GREEN inference controls ──
    console.log('enum inference + defaults + no-evidence honesty (typeless) + required rule:');
    for (const [id, want] of Object.entries(expected)) {
      const { inputSchema, rec } = deriveInputSchema(tmp, `chaingraph/kernels/${id}.kernel.mjs`);
      check(`${id}: property set == sweep read set (exactness)`,
        JSON.stringify(Object.keys(inputSchema.properties).sort()) === JSON.stringify(rec.reads.sort()),
        `properties=[${Object.keys(inputSchema.properties)}] reads=[${rec.reads}]`);
      for (const [field, wantProp] of Object.entries(want.properties)) {
        const got = inputSchema.properties[field];
        for (const [k, v] of Object.entries(wantProp)) {
          if (k === 'type' && v === undefined) continue; // absence asserted via want.typeless
          const gotV = got?.[k];
          const same = JSON.stringify(gotV) === JSON.stringify(v);
          check(`${id}.${field}.${k} === ${JSON.stringify(v)}`, same, `got ${JSON.stringify(gotV)}`);
        }
        if (want.typeless.includes(field)) {
          check(`${id}.${field}: carries NO 'type' key (omitted, never invented)`, !!got && !('type' in got), `got ${JSON.stringify(got)}`);
        }
      }
      check(`${id}: required === ${JSON.stringify(want.required.sort())}`,
        JSON.stringify(inputSchema.required) === JSON.stringify(want.required.sort()),
        `got ${JSON.stringify(inputSchema.required)}`);
      check(`${id}: provenance mark NOT inside the schema object (moved to the manifest-level sibling)`, !('x_schema_provenance' in inputSchema));
    }

    // ── MCP-SCHEMA-CONFORMANCE-1 RED control: "type": "unknown" fails the validator ──
    console.log('illegal-type validator (check-manifest-schema.mjs, recursive):');
    const unknownFixture = { type: 'object', required: [], properties: { mystery_payload: { type: 'unknown' } } };
    const redViolations = illegalTypeViolations(unknownFixture, 'input_schema');
    check('fixture rendered with "type": "unknown" FAILS the validator (illegal-type-name)',
      redViolations.length === 1 && redViolations[0] === 'illegal-type-name input_schema.properties.mystery_payload=unknown',
      `got ${JSON.stringify(redViolations)}`);
    const honestFixture = { type: 'object', required: [], properties: { mystery_payload: { description: TYPE_NOT_EVIDENCED } } };
    check('the honest typeless rendering PASSES the validator', illegalTypeViolations(honestFixture, 'input_schema').length === 0,
      `got ${JSON.stringify(illegalTypeViolations(honestFixture, 'input_schema'))}`);
    const nestedFixture = { type: 'object', properties: { rows: { type: 'array', items: { type: 'unknown' } } } };
    check('illegal type inside nested items FAILS (recursive reach)',
      illegalTypeViolations(nestedFixture, 'input_schema').some((v) => v === 'illegal-type-name input_schema.properties.rows.items=unknown'),
      `got ${JSON.stringify(illegalTypeViolations(nestedFixture, 'input_schema'))}`);

    // ── --check: GREEN on the one accepted shape, RED on mutation (SO #34c), and
    //    the removed transition stays removed: an inner-mark-only manifest is NOT ours ──
    console.log('--check freshness gate (green on the accepted shape, red by mutation, legacy inner mark no longer owned):');
    const derived = deriveInputSchema(tmp, 'chaingraph/kernels/fx-901-enum-inference.kernel.mjs').inputSchema;
    const manifest = {
      tool_id: 'fx-901-enum-inference',
      input_schema: JSON.parse(JSON.stringify(derived)),
      input_schema_provenance: PROVENANCE, // NEW shape: the mark lives at the manifest level
      mcp_tool_definition: { name: 'fx_901_probe', description: 'probe manifest for the freshness mutation control', inputSchema: JSON.parse(JSON.stringify(derived)) },
    };
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(manifest, null, 2) + '\n', 'utf8');
    // REMOVED-TRANSITION control: fx-902 rendered the pre-ruling way (`unknown`
    // types + the mark INSIDE the schema object, no top-level key). The
    // MCP-SCHEMA-CONFORMANCE-1 transition used to call this owned; PR-5 removed
    // that fallback, so this fixture must now be invisible to --check — not a
    // silently accepted second shape. The fixture is built here (the generator no
    // longer knows how to render the legacy shape at all).
    const fresh902 = deriveInputSchema(tmp, 'chaingraph/kernels/fx-902-unknown-honesty.kernel.mjs').inputSchema;
    const legacy902 = JSON.parse(JSON.stringify(fresh902));
    for (const prop of Object.values(legacy902.properties || {})) {
      if (prop && typeof prop === 'object' && !Array.isArray(prop) && !('type' in prop)) {
        prop.type = 'unknown';
        delete prop.description;
      }
    }
    legacy902.x_schema_provenance = PROVENANCE;
    const manifest902 = {
      tool_id: 'fx-902-unknown-honesty',
      input_schema: JSON.parse(JSON.stringify(legacy902)), // inner mark only — no longer an ownership mark
      mcp_tool_definition: { name: 'fx_902_probe', description: 'legacy-shape probe manifest for the removed-transition control', inputSchema: JSON.parse(JSON.stringify(legacy902)) },
    };
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-902-unknown-honesty.manifest.json'), JSON.stringify(manifest902, null, 2) + '\n', 'utf8');
    execFileSync('git', ['add', '-A'], { cwd: tmp, env: gitEnv() });
    const green = checkDerivedSchemas(tmp);
    check('--check GREEN on fresh derived manifest (accepted shape, top-level mark)',
      green.owned === 1 && green.problems.length === 0,
      `owned=${green.owned} problems=${JSON.stringify(green.problems)}`);
    check('legacy inner mark confers NO ownership (the PR-5-removed transition stays removed)',
      green.owned === 1,
      `owned=${green.owned} — an inner x_schema_provenance was counted as ours`);
    // mutation: hand-edit the derived enum (the exact drift class the gate exists for)
    const tampered = JSON.parse(fs.readFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), 'utf8'));
    tampered.input_schema.properties.risk_level.enum = ['high', 'low']; // dropped 'medium' — a hand-widened/narrowed lie
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(tampered, null, 2) + '\n', 'utf8');
    const red = checkDerivedSchemas(tmp);
    check('--check RED on hand-edited derived schema (mutation)', red.problems.length > 0 && red.problems.some((p) => p.includes('drifted')),
      `problems=${JSON.stringify(red.problems)}`);

    // ── WORKER-NULLPARITY-MANIFESTS-1: x_null_distinct home → in-schema fold ──
    // The worker normalizer exempts in-schema `x_null_distinct: true` properties
    // at any depth (mcp-apps-poc/_null_normalize.mjs:47); the declaration HOME is
    // the top-level manifest sibling (same doctrine as x_order_bearing). The
    // derived region must be reachable ONLY through home + generator: fold green,
    // hand in-schema key red, bad path red, one-slot-only parity red.
    console.log('x_null_distinct fold (home → in-schema, items.properties depth, round-trip):');
    const { foldXNullDistinct, nullDistinctHome, foldHomeIntoInputSchema } = await import('./gen-input-schemas.mjs');
    const pristine = JSON.parse(JSON.stringify(manifest)); // the un-tampered manifest written above
    pristine.input_schema = JSON.parse(JSON.stringify(derived));
    pristine.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(derived));
    // Pure-function controls on fx-903's derived schema (it has an array property):
    const derived903 = deriveInputSchema(tmp, 'chaingraph/kernels/fx-903-defaults-required.kernel.mjs').inputSchema;
    const folded903 = JSON.parse(JSON.stringify(derived903));
    foldXNullDistinct(folded903, ['properties.discount', 'properties.line_items.items.properties.unit']);
    check('fold creates declaration-only items.properties shell (no type/description invented)',
      JSON.stringify(folded903.properties.line_items.items) === JSON.stringify({ properties: { unit: { x_null_distinct: true } } }),
      `got ${JSON.stringify(folded903.properties.line_items.items)}`);
    check('fold sets the key on an existing terminal property',
      folded903.properties.discount.x_null_distinct === true && folded903.properties.discount.default === 0,
      `got ${JSON.stringify(folded903.properties.discount)}`);
    // RED: a home naming a nonexistent top-level property must never silently fold
    try {
      foldXNullDistinct(JSON.parse(JSON.stringify(derived)), ['properties.nonexistent_property']);
      check('home naming a nonexistent top-level property -> RED (never invents)', false, 'no throw');
    } catch (e) {
      check('home naming a nonexistent top-level property -> RED (never invents)', /read set/.test(e.message), `threw: ${e.message}`);
    }
    // RED: an in-schema x_null_distinct WITHOUT the home is drift like any hand-edit
    const orphan = JSON.parse(JSON.stringify(pristine));
    orphan.input_schema.properties.risk_level.x_null_distinct = true;
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(orphan, null, 2) + '\n', 'utf8');
    const orphanRed = checkDerivedSchemas(tmp);
    check('--check RED on in-schema x_null_distinct without a home (hand-edit class)',
      orphanRed.problems.length > 0 && orphanRed.problems.some((p) => p.includes('drifted')),
      `problems=${JSON.stringify(orphanRed.problems)}`);
    check('nullDistinctHome validates shape (non-array home red)',
      (() => { try { nullDistinctHome({ tool_id: 'x', x_null_distinct: 'properties.a' }); return false; } catch { return true; } })());
    // Disk controls on the fx-901 fixture manifest: home folded into BOTH slots.
    const homeManifest = JSON.parse(JSON.stringify(pristine));
    homeManifest.x_null_distinct = ['properties.risk_level'];
    const folded = JSON.parse(JSON.stringify(deriveInputSchema(tmp, 'chaingraph/kernels/fx-901-enum-inference.kernel.mjs').inputSchema));
    foldXNullDistinct(folded, homeManifest.x_null_distinct);
    homeManifest.input_schema = JSON.parse(JSON.stringify(folded));
    homeManifest.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(folded));
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(homeManifest, null, 2) + '\n', 'utf8');
    const foldGreen = checkDerivedSchemas(tmp);
    check('--check GREEN when in-schema keys == fold(top-level home)',
      foldGreen.owned === 1 && foldGreen.problems.length === 0,
      `owned=${foldGreen.owned} problems=${JSON.stringify(foldGreen.problems)}`);
    // RED: two-writer parity — the fold must land in BOTH schema slots
    const parity = JSON.parse(JSON.stringify(homeManifest));
    parity.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(pristine.input_schema)); // home folded in one slot only
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(parity, null, 2) + '\n', 'utf8');
    const parityRed = checkDerivedSchemas(tmp);
    check('--check RED when only input_schema carries the fold (two-writer parity)',
      parityRed.problems.length > 0 && parityRed.problems.some((p) => p.includes('two schema writers')),
      `problems=${JSON.stringify(parityRed.problems)}`);
    // round-trip: the same home re-folded onto a fresh derivation reproduces the
    // on-disk schema byte-for-byte (the redraft-stability property --check enforces)
    const refolded = JSON.parse(JSON.stringify(deriveInputSchema(tmp, 'chaingraph/kernels/fx-901-enum-inference.kernel.mjs').inputSchema));
    foldHomeIntoInputSchema(homeManifest, refolded);
    check('round-trip: fold(home, fresh derivation) reproduces the on-disk schema',
      JSON.stringify(refolded) === JSON.stringify(homeManifest.input_schema));
    // restore the GREEN home state for the flip-guard controls below
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(homeManifest, null, 2) + '\n', 'utf8');

    // ── --refresh-owned: explicit refresh of a stale owned manifest without a home ──
    console.log('--refresh-owned (owned manifest, no x_null_distinct home):');
    const staleSchema = { type: 'object', properties: { pqc_algorithm: { default: '         ', description: TYPE_NOT_EVIDENCED } } };
    const staleManifest = {
      tool_id: 'fx-905-string-default',
      keep_me: { nested: [1, 2] },
      input_schema: JSON.parse(JSON.stringify(staleSchema)),
      input_schema_provenance: PROVENANCE,
      mcp_tool_definition: { name: 'fx_905', description: 'd', inputSchema: JSON.parse(JSON.stringify(staleSchema)) },
    };
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-905-string-default.manifest.json'), JSON.stringify(staleManifest, null, 2) + '\n', 'utf8');
    const item905 = { toolId: 'fx-905-string-default', kernelFile: 'chaingraph/kernels/fx-905-string-default.kernel.mjs', manifest: 'manifests/fx-905-string-default.manifest.json' };
    const refused = await foldOwnedManifest(tmp, item905);
    check('default (no flag): owned manifest without a home is still refused',
      typeof refused.error === 'string' && /x_null_distinct home/.test(refused.error), JSON.stringify(refused).slice(0, 160));
    const refreshed = await foldOwnedManifest(tmp, item905, { refreshOwned: true });
    check('--refresh-owned: derived default restored in input_schema',
      refreshed.manifest?.input_schema?.properties?.pqc_algorithm?.default === 'ML-DSA-65', JSON.stringify(refreshed.manifest?.input_schema));
    check('--refresh-owned: mcp_tool_definition.inputSchema kept in parity',
      JSON.stringify(refreshed.manifest?.mcp_tool_definition?.inputSchema) === JSON.stringify(refreshed.manifest?.input_schema));
    check('--refresh-owned: provenance and every non-derived key kept',
      refreshed.manifest?.input_schema_provenance === PROVENANCE && JSON.stringify(refreshed.manifest?.keep_me) === JSON.stringify(staleManifest.keep_me)
      && refreshed.manifest?.mcp_tool_definition?.name === 'fx_905');

    // repair the deliberately stale fx-905 fixture on disk so later --check runs are not red for it
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-905-string-default.manifest.json'), JSON.stringify(refreshed.manifest, null, 2) + '\n', 'utf8');

    // ── MANIFEST-SCHEMA-GEN-STUB-CURE-1: x_schema_overrides home survives regen ──
    console.log('x_schema_overrides (reviewed correction survives regen; --check byte-matches derivation+fold):');
    const { applySchemaOverrides, schemaOverridesHome } = await import('./gen-input-schemas.mjs');
    const ovr = JSON.parse(JSON.stringify(pristine));
    ovr.x_schema_overrides = { properties: { floor_usd: { description: 'Floor in US dollars, e.g. 250', minimum: 0 } }, required_add: ['floor_usd'] };
    const ovrSchema = deriveInputSchema(tmp, 'chaingraph/kernels/fx-901-enum-inference.kernel.mjs').inputSchema;
    foldHomeIntoInputSchema(ovr, ovrSchema);
    check('override replaces description and adds minimum, keeps derived default',
      ovrSchema.properties.floor_usd.description === 'Floor in US dollars, e.g. 250' && ovrSchema.properties.floor_usd.minimum === 0 && ovrSchema.properties.floor_usd.default === 250,
      JSON.stringify(ovrSchema.properties.floor_usd));
    check('required_add grows required (sorted), never shrinks', ovrSchema.required.includes('floor_usd') && ovrSchema.required.includes('risk_level'), JSON.stringify(ovrSchema.required));
    ovr.input_schema = JSON.parse(JSON.stringify(ovrSchema));
    ovr.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(ovrSchema));
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(ovr, null, 2) + '\n', 'utf8');
    const ovrGreen = checkDerivedSchemas(tmp);
    check('--check GREEN when schema == derivation + overrides home', ovrGreen.problems.length === 0, JSON.stringify(ovrGreen.problems));
    const ovrItem = { toolId: 'fx-901-enum-inference', kernelFile: 'chaingraph/kernels/fx-901-enum-inference.kernel.mjs', manifest: 'manifests/fx-901-enum-inference.manifest.json' };
    const ovrRefreshed = await foldOwnedManifest(tmp, ovrItem, { refreshOwned: true });
    check('regen (--refresh-owned) KEEPS the override (not overwritten)',
      JSON.stringify(ovrRefreshed.manifest?.input_schema) === JSON.stringify(ovr.input_schema), JSON.stringify(ovrRefreshed).slice(0, 200));
    const ovrNoFlag = await foldOwnedManifest(tmp, ovrItem);
    check('overrides home alone lets the owned manifest be redrafted without --refresh-owned', !ovrNoFlag.error, ovrNoFlag.error);
    const ovrTamper = JSON.parse(JSON.stringify(ovr));
    ovrTamper.input_schema.properties.floor_usd.minimum = 5;
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(ovrTamper, null, 2) + '\n', 'utf8');
    const ovrRed = checkDerivedSchemas(tmp);
    check('--check RED on hand edit that disagrees with the overrides home', ovrRed.problems.some((p) => p.includes('fx-901') && p.includes('drifted')), JSON.stringify(ovrRed.problems));
    const throws = (fn) => { try { fn(); return false; } catch { return true; } };
    // MCP-slot-only mutation must also fail, scoped to fx-901 (fx-905 is stale on purpose)
    const ovrMcp = JSON.parse(JSON.stringify(ovr));
    ovrMcp.mcp_tool_definition.inputSchema.properties.floor_usd.minimum = 5;
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(ovrMcp, null, 2) + '\n', 'utf8');
    const ovrMcpRed = checkDerivedSchemas(tmp);
    check('--check RED when only the MCP slot is mutated (fx-901 scoped)', ovrMcpRed.problems.some((p) => p.includes('fx-901')), JSON.stringify(ovrMcpRed.problems));
    // real manifest-schema gate: a valid override is admitted, an unknown override key is not
    const msSchema = JSON.parse(fs.readFileSync(new URL('../chaingraph/schemas/manifest.schema.json', import.meta.url), 'utf8'));
    const gateErrs = (m) => { const e = []; schemaValidate(msSchema, m, msSchema, 'manifest', e); return e; };
    const nodeFlavor = { tool_id: 't', version: '1', mcp_name: 't', title: 't', description: 'd', spec_version: '0.4', chaingraph_version: '0.4', regulation: 'r', page_url: 'p', mandate_type: 'm', gpu: false, compute_proof_ready: 'no', mcp_tool_definition: { name: 't', description: 'd', inputSchema: { type: 'object' } } };
    const withOvr = { ...nodeFlavor, x_schema_overrides: { properties: { a: { description: 'x' } }, required_add: ['a'] } };
    check('manifest schema gate admits a valid x_schema_overrides (node flavor)', gateErrs(withOvr).length === 0, JSON.stringify(gateErrs(withOvr)));
    check('manifest schema gate keeps the override object closed (unknown key RED)',
      gateErrs({ ...nodeFlavor, x_schema_overrides: { properties: {}, required_remove: ['a'] } }).length > 0);
    check('manifest schema gate keeps the manifest closed (stray top-level key RED)', gateErrs({ ...nodeFlavor, x_stray: 1 }).length > 0);
    // non-widening: type/enum may only be kept or narrowed
    const wide = { type: 'object', required: [], properties: { mode: { type: 'string', enum: ['a', 'b'] }, n: { type: 'integer' } } };
    const tryOvr = (o) => applySchemaOverrides({ tool_id: 'x', x_schema_overrides: { properties: o } }, JSON.parse(JSON.stringify(wide)));
    check('override widening enum is REJECTED', throws(() => tryOvr({ mode: { enum: ['a', 'b', 'c'] } })));
    check('override widening type (union) is REJECTED', throws(() => tryOvr({ n: { type: ['integer', 'string'] } })));
    check('override changing type is REJECTED', throws(() => tryOvr({ n: { type: 'string' } })));
    check('override narrowing enum is allowed', !throws(() => tryOvr({ mode: { enum: ['a'] } })));
    check('override minimum as a string is REJECTED', throws(() => tryOvr({ n: { minimum: '0' } })));
    check('override maximum NaN/non-finite is REJECTED', throws(() => tryOvr({ n: { maximum: null } })));
    check('override pattern as a number is REJECTED', throws(() => tryOvr({ mode: { pattern: 5 } })));
    check('override pattern with an invalid regex is REJECTED', throws(() => tryOvr({ mode: { pattern: '(' } })));
    check('override minLength negative is REJECTED', throws(() => tryOvr({ mode: { minLength: -1 } })));
    check('override description non-string is REJECTED', throws(() => tryOvr({ n: { description: 7 } })));
    check('override with valid numeric/string keywords is allowed', !throws(() => tryOvr({ n: { minimum: 0, maximum: 10, description: 'ok' }, mode: { pattern: '^a', minLength: 1 } })));
    // Meta-schema keyword-value table (PR 3682 FOLD-METASCHEMA-CURE-1)
    check('override numeric items is REJECTED', throws(() => tryOvr({ n: { items: 5 } })));
    check('override items as a string is REJECTED', throws(() => tryOvr({ n: { items: 'x' } })));
    check('override items as an array (2020-12 uses prefixItems) is REJECTED', throws(() => tryOvr({ n: { items: [{}] } })));
    check('override items as a boolean/object schema is allowed', !throws(() => tryOvr({ n: { items: true } })) && !throws(() => tryOvr({ n: { items: { type: 'string' } } })));
    check('override nested malformed items (anyOf[0].items = 3) is REJECTED', throws(() => tryOvr({ n: { anyOf: [{ items: 3 }] } })));
    check('override examples as an object (array-valued class) is REJECTED', throws(() => tryOvr({ mode: { examples: { a: 1 } } })));
    check('override anyOf as an empty array is REJECTED', throws(() => tryOvr({ n: { anyOf: [] } })));
    check('override anyOf with a non-schema member is REJECTED', throws(() => tryOvr({ n: { anyOf: [1] } })));
    check('override patternProperties as an array (object-valued class) is REJECTED', throws(() => tryOvr({ n: { patternProperties: [] } })));
    check('override additionalProperties as a number is REJECTED', throws(() => tryOvr({ n: { additionalProperties: 1 } })));
    check('override deprecated as a string is REJECTED', throws(() => tryOvr({ n: { deprecated: 'yes' } })));
    check('override minContains fractional (numeric class) is REJECTED', throws(() => tryOvr({ n: { minContains: 1.5 } })));
    check('override contains object schema is allowed', !throws(() => tryOvr({ n: { contains: { minimum: 0 } } })));
    check('override naming an inherited name (constructor) is REJECTED', throws(() => tryOvr({ constructor: { description: 'x' } })));
    check('override naming a field outside the read set -> RED (never invents)',
      throws(() => applySchemaOverrides({ tool_id: 'x', x_schema_overrides: { properties: { ghost: { description: 'x' } } } }, JSON.parse(JSON.stringify(ovrSchema)))));
    check('required_add naming a field outside the read set -> RED',
      throws(() => applySchemaOverrides({ tool_id: 'x', x_schema_overrides: { required_add: ['ghost'] } }, JSON.parse(JSON.stringify(ovrSchema)))));
    check('override may not carry required/properties (no structural rewrite)',
      throws(() => schemaOverridesHome({ tool_id: 'x', x_schema_overrides: { properties: { floor_usd: { required: [] } } } })));
    check('unknown home key refused (no required_remove escape hatch)',
      throws(() => schemaOverridesHome({ tool_id: 'x', x_schema_overrides: { required_remove: ['a'] } })));
    check('_pct stub text unchanged by this row (a reword would re-derive 50+ published manifests)',
      mechanicalDescription('cet1_min_pct') === 'Percentage value', mechanicalDescription('cet1_min_pct'));
    const pctOvr = { tool_id: 'x', x_schema_overrides: { properties: { cet1_min_pct: { description: 'Fraction, e.g. 0.045 for 4.5%' } } } };
    const pctSchema = { type: 'object', required: [], properties: { cet1_min_pct: { description: 'Percentage value' } } };
    applySchemaOverrides(pctOvr, pctSchema);
    check('override can correct the stale _pct unit label', pctSchema.properties.cet1_min_pct.description === 'Fraction, e.g. 0.045 for 4.5%');
    fs.writeFileSync(path.join(tmp, 'manifests', 'fx-901-enum-inference.manifest.json'), JSON.stringify(homeManifest, null, 2) + '\n', 'utf8');

    // ── WebMCP flip guard ──
    console.log('WebMCP flip guard:');
    fs.mkdirSync(path.join(tmp, 'chaingraph'), { recursive: true });
    const page = `<html><body><input id="risk_level"><input id="floor_usd">
      <script>function runProbe(){ window._lastResult = 1; }</script></body></html>`;
    fs.writeFileSync(path.join(tmp, 'chaingraph', 'fx-901-enum-inference.html'), page, 'utf8');
    const flipManifest = {
      tool_id: 'fx-901-enum-inference',
      execution: { type: 'browser-javascript', entry: 'chaingraph/fx-901-enum-inference.html', function_name: 'runProbe', timeout_ms: 5000 },
      mcp_tool_definition: { name: 'fx_901_probe', description: 'probe', inputSchema: { type: 'object', properties: { risk_level: { type: 'string' }, floor_usd: { type: 'number' } } } },
    };
    check('real mapped function_name + element ids + result global -> FLIP', wouldFlipToEmittable(flipManifest, tmp) === true);
    const todoManifest = JSON.parse(JSON.stringify(flipManifest));
    todoManifest.execution.function_name = 'TODO_FUNCTION_NAME_REVIEW';
    check('TODO function_name -> never flips', wouldFlipToEmittable(todoManifest, tmp) === false);
    const noIdManifest = JSON.parse(JSON.stringify(flipManifest));
    noIdManifest.mcp_tool_definition.inputSchema.properties.extra_prop = { type: 'string' };
    check('unmapped property id -> no flip', wouldFlipToEmittable(noIdManifest, tmp) === false);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }

  if (failures.length) {
    console.error(`\nGEN-INPUT-SCHEMAS SELFTEST: FAIL (${failures.length})`);
    process.exit(1);
  }
  console.log('\nGEN-INPUT-SCHEMAS SELFTEST: PASS');
}

main();
