#!/usr/bin/env node
/**
 * gen-input-schemas.mjs — MANIFEST-SCHEMA-BACKFILL-1.
 *
 * Backfills `input_schema` for every kernel whose declared input schema does not
 * exist (sweep triage class NO-DECLARED-SCHEMA), DERIVED FROM MEASURED KERNEL
 * READS — the same static extraction `check-schema-read-divergence.mjs` performs
 * (that checker is the acceptance gate: every backfilled kernel must re-verify
 * CLEARED, i.e. declared == reads exactly, both directions).
 *
 * Honesty rules (row-fenced, never guessed):
 *   - property SET is the extractor's read set, verbatim — never widened, never narrowed;
 *   - types only where the code evidences them: safeNum(..)/Number(..)/numeric
 *     comparison -> number · boolean tests -> boolean · array iteration -> array ·
 *     >=2 distinct string literals in ===/case/includes -> enum(literals) ·
 *     string methods -> string · anything else -> NO `type` keyword at all
 *     (RULINGS 2026-09-10T20:30:44Z: `unknown` is not a JSON Schema type — a
 *     no-evidence property OMITS `type`, which is valid 2020-12 and accepts any
 *     JSON) + the description sentence 'type not evidenced by kernel source'
 *     (appended after a mechanical unit description when one exists);
 *     conflicting evidence -> omitted, exactly like no evidence (never pick a winner);
 *   - defaults captured ONLY where `?? <literal>`, destructuring `f = <literal>`,
 *     or `safeNum(pp.f, <literal>)` states one;
 *   - `required` is mechanical: a field is required iff it has NO evidenced default
 *     AND every one of its reads is a bare (non-`?.`) dereference — any optional-
 *     chained read means the kernel contemplates absence, so the field is optional;
 *   - descriptions ONLY where mechanical from the field name's unit suffix
 *     (_pct, _bn, _usd, _bps, _yrs, _days, ...); otherwise omitted, never invented.
 *
 * Provenance: every backfilled schema block is stamped at the MANIFEST level —
 *   "input_schema_provenance": "derived-from-kernel-reads 2026-09-01"
 * (machine-derived, honest, upgradeable). MCP reserves `x-` (hyphen) for schema
 * extensions, so the mark moved OUT of the schema objects (RULINGS
 * 2026-09-10T20:30:44Z; it used to sit inside them as `x_schema_provenance`).
 * This mark is also the OWNERSHIP mark for --check and for SKIP-HAND-SCHEMA:
 * manifests without it are hand-curated and never touched by this tool. The
 * transition that also honoured the old inner position is gone
 * (WEBMCP-SCHEMA-PR5-CLOSE-1 migrated the last 40 manifests carrying it), so an
 * inner `x_schema_provenance` no longer confers ownership on anything.
 *
 * The backfill writes BOTH declared-schema slots so the two writers agree
 * (gen-webmcp-registrations.mjs checkManifestSchemaParity): `input_schema`
 * (the sweep-cleared surface) and `mcp_tool_definition.inputSchema` (the WebMCP
 * emission surface). Manifest scaffolding for kernels with no manifest file is
 * drafted by the EXISTING MFSTGEN-1 generator (scripts/generate-node-manifest.mjs,
 * run as a subprocess — one writer for field derivation: TODO_*_REVIEW markers,
 * category from hub-categories.json, title/description from chaingraph.json).
 *
 * WebMCP flip guard: a backfilled manifest must never flip a tool into the
 * gen-webmcp-registrations emittable set (that would red the WebMCP freshness
 * gate until its page region is emitted — a WEBMCP-GEN-FROM-MANIFEST-1 deliverable,
 * fenced away from this row). Kernels whose DRAFT manifest would flip are SKIPPED
 * with reason and named for the tranche-2 handoff. The flip probe mirrors
 * gen-webmcp-registrations.mjs adjudicateTool G2/G3/G4/G5 (credited; its own
 * preflight gate remains the authority).
 *
 * Modes:
 *   node scripts/gen-input-schemas.mjs                  (report only — no writes)
 *   node scripts/gen-input-schemas.mjs --write [--only id1,id2,...]
 *   node scripts/gen-input-schemas.mjs --write --only id1,... --refresh-owned
 *                         (also redrafts an OWNED manifest named by --only that has
 *                          no x_null_distinct home; never without --only)
 *   node scripts/gen-input-schemas.mjs --check          (drift gate: hand-edits to
 *                    provenance-marked schema blocks go red; exit 1 on any drift.
 *                    ONE accepted shape — the on-disk schema must byte-match the
 *                    fresh derivation, typeless properties and all, with the mark
 *                    at the manifest level. The MCP-SCHEMA-CONFORMANCE-1 legacy
 *                    transition that also accepted `unknown` + an inner mark was
 *                    removed by WEBMCP-SCHEMA-PR5-CLOSE-1 once the last 40
 *                    legacy manifests were migrated)
 *   node scripts/gen-input-schemas.mjs --self-test      (controls incl. enum
 *                    inference + unknown-type honesty + default capture + a
 *                    tamper-red mutation control; exit 1 on any failed control)
 *
 * ⛔ Zero kernel bytes edited · chaingraph.json is READ (indexing) and NEVER written ·
 *   no tool-page edits. Fence: manifests' input-schema blocks + this generator + wiring.
 */
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { execFileSync } from 'node:child_process';
import {
  findCompute, findLocalHelper, extractReads, parseDestructureKeys,
  sweepKernel, loadManifestIndex, loadMcpNameIndex, listKernelFiles,
} from './check-schema-read-divergence.mjs';
import { gitEnv } from './_git-env-lib.mjs';

const HERE = path.dirname(new URL(import.meta.url).pathname.replace(/^\/(\w:)/, '$1'));
const REPO = path.resolve(HERE, '..');

export const PROVENANCE = 'derived-from-kernel-reads 2026-09-01';
const PROVENANCE_RE = /^derived-from-kernel-reads \d{4}-\d{2}-\d{2}$/;
const FLIP_STEM = 'TODO_FUNCTION_NAME_REVIEW'; // gen-webmcp G3 cannot pass on a TODO name

// RULINGS 2026-09-10T20:30:44Z — a property with no kernel-evidenced type OMITS
// the `type` keyword and carries this sentence (appended after a mechanical unit
// description when one exists). `unknown` is not a JSON Schema type.
export const TYPE_NOT_EVIDENCED = 'type not evidenced by kernel source';
const TYPE_NOT_EVIDENCED_SUFFIX = `; ${TYPE_NOT_EVIDENCED}`;

// ── mechanical unit-suffix descriptions (row: unit suffixes ONLY) ────────────
const UNIT_SUFFIX_DESCRIPTIONS = [
  ['_usd_bn', 'Amount in billions of US dollars'],
  ['_usd_mn', 'Amount in millions of US dollars'],
  ['_usd_mm', 'Amount in millions of US dollars'],
  ['_usd', 'Amount in US dollars'],
  ['_pctile', 'Percentile value'],
  // MANIFEST-SCHEMA-GEN-STUB-CURE-1: this stub is known to be unreliable (the suffix does
  // not evidence the unit; several kernels read a fraction from a `_pct` field). It is
  // left byte-identical on purpose: rewording it re-derives every owned manifest with a
  // `_pct` field (50+ published tool definitions). The unit is corrected per manifest
  // through x_schema_overrides; a generator-wide reword is a separate, Tim-released row.
  ['_pct', 'Percentage value'],
  ['_bps', 'Amount in basis points'],
  ['_bn', 'Amount in billions'],
  ['_mn', 'Amount in millions'],
  ['_mm', 'Amount in millions'],
  ['_yrs', 'Duration in years'],
  ['_yr', 'Duration in years'],
  ['_mos', 'Duration in months'],
  ['_days', 'Duration in days'],
  ['_hrs', 'Duration in hours'],
  ['_mins', 'Duration in minutes'],
  ['_secs', 'Duration in seconds'],
  ['_count', 'Count'],
  ['_cnt', 'Count'],
];

// ─────────────────────────────────────────────────────────────────────────────
// Body collection — mirrors check-schema-read-divergence sweepKernel's scope
// exactly (compute() + exported params-shaped consumers + one level of same-file
// helper resolution) so evidence search sees precisely the reads the checker sees.
// ─────────────────────────────────────────────────────────────────────────────
/**
 * Blank `//` and block comments to spaces (newlines kept), leaving string,
 * template and regex literals intact. Length-preserving. Small scanner: tracks
 * quotes, template `${}` nesting and a prev-token regex heuristic.
 */
export function blankComments(src) {
  const out = src.split('');
  const n = src.length;
  const blank = (a, b) => { for (let k = a; k < b && k < n; k++) if (out[k] !== '\n' && out[k] !== '\r') out[k] = ' '; };
  const stack = [{ t: 'code', depth: 0 }];
  let i = 0;
  let prev = ''; // last significant char in code
  while (i < n) {
    const fr = stack[stack.length - 1];
    const c = src[i];
    if (fr.t === 'tpl') {
      if (c === '\\') { i += 2; continue; }
      if (c === '`') { stack.pop(); prev = '"'; i++; continue; }
      if (c === '$' && src[i + 1] === '{') { stack.push({ t: 'code', depth: 0 }); i += 2; continue; }
      i++; continue;
    }
    if (c === '/' && src[i + 1] === '/') { const j = src.indexOf('\n', i); const e = j === -1 ? n : j; blank(i, e); i = e; continue; }
    if (c === '/' && src[i + 1] === '*') { const j = src.indexOf('*/', i + 2); const e = j === -1 ? n : j + 2; blank(i, e); i = e; continue; }
    if (c === '"' || c === "'") {
      let j = i + 1;
      while (j < n && src[j] !== c && src[j] !== '\n') { j += src[j] === '\\' ? 2 : 1; }
      i = j + 1; prev = '"'; continue;
    }
    if (c === '`') { stack.push({ t: 'tpl' }); i++; continue; }
    if (c === '/' && (prev === '' || '(,=:[!&|?{};+-*%<>~^'.includes(prev))) {
      // regex literal
      let j = i + 1; let cls = false;
      while (j < n && src[j] !== '\n') {
        if (src[j] === '\\') { j += 2; continue; }
        if (src[j] === '[') cls = true; else if (src[j] === ']') cls = false;
        else if (src[j] === '/' && !cls) break;
        j++;
      }
      i = j + 1; prev = '"'; continue;
    }
    if (c === '{') fr.depth++;
    else if (c === '}') {
      if (fr.depth === 0 && stack.length > 1) { stack.pop(); i++; continue; }
      fr.depth--;
    }
    if (!/\s/.test(c)) prev = c;
    i++;
  }
  return out.join('');
}

function collectBodies(stripped) {
  const comp = findCompute(stripped);
  if (!comp) return null;
  const bodies = [{ text: stripped.slice(comp.start, comp.end), param: comp.param }];
  const exportRe = /\bexport\s+(?:async\s+)?function\s+([A-Za-z_$][\w$]*)\s*\(\s*([A-Za-z_$][\w$]*)/g;
  let ex;
  while ((ex = exportRe.exec(stripped))) {
    const [, name, param] = ex;
    if (name === 'compute' || name === 'buildArtifact') continue;
    if (!/^(pp|params|policy_parameters|input|inputs|raw)$/.test(param)) continue;
    const open = stripped.indexOf('{', ex.index + ex[0].length - 1);
    if (open === -1) continue;
    const close = matchBracket(stripped, open, '{', '}');
    if (close === -1) continue;
    bodies.push({ text: stripped.slice(open + 1, close), param });
  }
  // helper resolution (same bounded loop shape as the checker)
  const firstPass = bodies.map((b) => extractReads(b.text, b.param));
  const pending = firstPass.flatMap((r) => r.helpers);
  const resolved = new Set();
  let guard = 0;
  while (pending.length && guard < 24) {
    guard++;
    const name = pending.shift();
    if (resolved.has(name)) continue;
    resolved.add(name);
    const h = findLocalHelper(stripped, name);
    if (!h) continue;
    const hr = extractReads(h.body, h.param);
    bodies.push({ text: h.body, param: h.param });
    for (const h2 of hr.helpers) if (!resolved.has(h2)) pending.push(h2);
  }
  // per-body alias sets, for access-pattern building
  return bodies.map((b, i) => ({ ...b, aliases: new Set(i < firstPass.length ? firstPass[i].aliases.keys() : []) }));
}

function matchBracket(text, openIdx, openCh, closeCh) {
  let depth = 0;
  for (let k = openIdx; k < text.length; k++) {
    if (text[k] === openCh) depth++;
    else if (text[k] === closeCh) { depth--; if (depth === 0) return k; }
  }
  return -1;
}

/** Access-matching source for `base` (param or alias) reaching field `f`. */
function accessPattern(base, f, aliasNames) {
  const esc = (s) => s.replace(/\$/g, '\\$');
  const bases = [base, ...aliasNames].map(esc);
  const B = `(?:${bases.join('|')})`;
  const F = esc(f);
  // pp.f | pp?.f | pp?.['f'] | pp['f'] | pp["f"]
  return new RegExp(
    `\\b${B}\\s*\\?\\.\\s*${F}\\b` +
    `|\\b${B}\\s*\\.\\s*${F}\\b` +
    `|\\b${B}\\s*\\?\\.?\\[\\s*['"]${F}['"]\\s*\\]` +
    `|\\b${B}\\s*\\[\\s*['"]${F}['"]\\s*\\]`,
    'g');
}

const isNumericLiteral = (s) => /^-?\d+(?:\.\d+)?$/.test(s);
const isStringLiteral = (s) => /^'[^']*'$|^"[^"]*"$/.test(s);
const unquote = (s) => (isStringLiteral(s) ? s.slice(1, -1) : s);

// ─────────────────────────────────────────────────────────────────────────────
// Type evidence per field, gathered from RAW kernel source (offsets from the
// stripped scan apply to the raw text 1:1 — stripJS only blanks).
// ─────────────────────────────────────────────────────────────────────────────
export function inferFieldEvidence(repoRoot, kernelFile, reads) {
  const src = fs.readFileSync(path.join(repoRoot, kernelFile), 'utf8');
  // Comment-aware RAW text: comments blanked, string literals kept, so a
  // non-identifier default ('ML-DSA-65') survives and a trailing `// note` cannot
  // hide the default behind it. Length-preserving, so offsets match stripJS.
  const stripped = blankComments(src);
  const bodies = collectBodies(stripped);
  const ev = {};
  for (const f of reads) ev[f] = { numbers: [], strings: [], enums: new Set(), boolean: false, array: false, default: undefined, hasDefault: false, bare: 0, optional: 0 };
  if (!bodies) return ev;

  for (const body of bodies) {
    for (const f of reads) {
      const e = ev[f];
      if (!e) continue;
      const accRe = accessPattern(body.param, f, body.aliases);
      let m;
      while ((m = accRe.exec(body.text))) {
        const at = m.index;
        const after = body.text.slice(accRe.lastIndex, accRe.lastIndex + 120);
        const before = body.text.slice(Math.max(0, at - 40), at);
        if (/^\s*\(/.test(after)) continue; // method-looking invocation on the field token
        // bare vs optional-chained (the matched operator tells us which)
        const matched = m[0];
        if (/\?\./.test(matched) || /\?\.\?\[/.test(matched)) e.optional++;
        else if (/\[\s*['"]/.test(matched)) e.bare++;
        else e.bare++;

        // `?? <literal>` default immediately after the access
        const dd = after.match(/^\s*\?\?\s*(-?\d+(?:\.\d+)?|'[^']*'|"[^"]*"|true|false|null)/);
        if (dd && !e.hasDefault) {
          const lit = dd[1];
          e.hasDefault = true;
          e.default = lit === 'null' ? null : isNumericLiteral(lit) ? Number(lit) : unquote(lit) === lit && (lit === 'true' || lit === 'false') ? lit === 'true' : unquote(lit);
        }
        // numeric comparison vs literal:  f > 0.5   |   0.5 < f
        if (/^\s*[<>]=?\s*-?\d/.test(after) || /-?\d(?:\.\d+)?\s*[<>]=?\s*$/.test(before)) e.numbers.push('cmp');
        // numeric-only arithmetic: f - 1 / f * 2 / f / 3 / f -= 4  (`+` is CONCAT-AMBIGUOUS in JS, never evidence)
        if (/^\s*[-*/]\s*=?\s*-?[\d.]/.test(after) || /[\d.)\]]\s*[-*/]\s*$/.test(before)) e.numbers.push('arith');
        // array evidence before the access: for..of / spread
        if (/\bfor\s*\(\s*(?:const|let|var)\s+[A-Za-z_$][\w$]*\s+of\s+$/.test(before)) e.array = true;
        if (/\.\.\.\s*$/.test(before)) e.array = true;
        // boolean shapes
        if (/^\s*===?\s*(true|false)/.test(after) || /^\s*!==?\s*(true|false)/.test(after)) e.boolean = true;
        if (/!\s*$/.test(before)) e.boolean = true;
        if (new RegExp(`\\bBoolean\\s*\\(\\s*$`).test(before)) e.boolean = true;
        // enum literals via === / ==
        const eq = after.match(/^\s*===?\s*'([^']*)'|^\s*===?\s*"([^"]*)"/);
        if (eq) e.enums.add(eq[1] ?? eq[2]);
        // wrapping coercions
        if (new RegExp(`\\b(?:safeNum|Number|parseFloat|parseInt|Math\\.(?:min|max|abs|round|floor|ceil))\\s*\\(\\s*$`).test(before)) e.numbers.push('wrap');
        if (new RegExp(`\\bArray\\.isArray\\s*\\(\\s*$`).test(before)) e.array = true;

        // member method evidence ON the field value — unambiguous array iterators only
        // (join/slice/indexOf exist on strings too, so they are NOT array evidence)
        const meth = after.match(/^\s*\.\s*(map|forEach|filter|reduce|reduceRight|some|every|find|findIndex|flatMap)\s*\(/);
        if (meth) e.array = true;
        const smeth = after.match(/^\s*\.\s*(trim|trimStart|trimEnd|toLowerCase|toUpperCase|startsWith|endsWith|charAt|charCodeAt|codePointAt|padStart|padEnd|repeat|replace|replaceAll|split|match|normalize|localeCompare)\s*\(/);
        if (smeth) e.strings.push(smeth[1]);
      }
      // dedicated switch scan: switch ( <access> ) { case 'lit': ... }
      const switchRe = new RegExp(`switch\\s*\\(\\s*${accessPattern(body.param, f, body.aliases).source.replace(/^\\\\b/, '')}\\s*\\)`, 'g');
      let wm;
      while ((wm = switchRe.exec(body.text))) {
        const caseBlock = body.text.slice(wm.index, Math.min(body.text.length, wm.index + 1200));
        const caseRe = /\bcase\s+'([^']*)'|\bcase\s+"([^"]*)"/g;
        let cm;
        while ((cm = caseRe.exec(caseBlock))) e.enums.add(cm[1] ?? cm[2]);
      }
      // ['a','b'].includes( <access> ) / includes via variable arrays are NOT enumerated — literal arrays only
      const incRe = new RegExp(`\\[\\s*(?:'([^']*)'\\s*|"([^"]*)"\\s*)(?:,\\s*(?:'([^']*)'\\s*|"([^"]*)"\\s*))*\\]\\s*\\.\\s*includes\\s*\\(\\s*${accessPattern(body.param, f, body.aliases).source}`, 'g');
      let im;
      while ((im = incRe.exec(body.text))) {
        const chunk = im[0];
        const litRe = /'([^']*)'|"([^"]*)"/g;
        let lm;
        while ((lm = litRe.exec(chunk))) e.enums.add(lm[1] ?? lm[2]);
      }
    }
    // destructuring defaults: const { f = <lit> , ... } = <param|alias>
    const declKw = /\b(?:const|let|var)\s*/g;
    let dm;
    while ((dm = declKw.exec(body.text))) {
      let k = dm.index + dm[0].length;
      if (body.text[k] !== '{') continue;
      const close = matchBracket(body.text, k, '{', '}');
      if (close === -1) continue;
      const after = body.text.slice(close + 1, close + 120);
      const eqM = after.match(/^\s*=\s*([A-Za-z_$][\w$]*)/);
      if (!eqM) continue;
      const srcName = eqM[1];
      if (srcName !== body.param && !body.aliases.has(srcName)) continue;
      const pattern = body.text.slice(k + 1, close);
      for (const f of reads) {
        const e = ev[f];
        if (!e || e.hasDefault) continue;
        const dflt = new RegExp(`(?:^\\s*|[,\\{]\\s*)${f.replace(/\$/g, '\\$')}\\s*=\\s*(-?\\d+(?:\\.\\d+)?|'[^']*'|"[^"]*"|true|false|null)\\s*(?:[,}]|$)`).exec(pattern);
        if (dflt) {
          const lit = dflt[1];
          e.hasDefault = true;
          e.default = lit === 'null' ? null : isNumericLiteral(lit) ? Number(lit) : lit === 'true' ? true : lit === 'false' ? false : unquote(lit);
        }
      }
    }
    // safeNum(<access>, <literal>) second-arg default + number evidence
    for (const f of reads) {
      const e = ev[f];
      if (!e) continue;
      const snRe = new RegExp(`\\bsafeNum\\s*\\(\\s*(${accessPattern(body.param, f, body.aliases).source})\\s*,\\s*(-?\\d+(?:\\.\\d+)?|'[^']*'|"[^"]*"|true|false|null)\\s*\\)`, 'g');
      let sn;
      while ((sn = snRe.exec(body.text))) {
        e.numbers.push('safeNum');
        if (!e.hasDefault) {
          const lit = sn[2];
          e.hasDefault = true;
          e.default = lit === 'null' ? null : isNumericLiteral(lit) ? Number(lit) : lit === 'true' ? true : lit === 'false' ? false : unquote(lit);
        }
      }
      const snBare = new RegExp(`\\bsafeNum\\s*\\(\\s*(${accessPattern(body.param, f, body.aliases).source})\\s*[,)]`, 'g');
      while ((sn = snBare.exec(body.text))) e.numbers.push('safeNum');
    }
  }
  return ev;
}

/** Mechanical unit-suffix description, or undefined. */
export function mechanicalDescription(fieldName) {
  const lower = fieldName.toLowerCase();
  for (const [suffix, desc] of UNIT_SUFFIX_DESCRIPTIONS) {
    if (lower.endsWith(suffix)) return desc;
  }
  return undefined;
}

/**
 * Derive the input-schema property map for one kernel. The property SET is the
 * sweep extractor's read set, verbatim. Types only where evidenced.
 * `indexes` ({manifestIndex, mcpNameByTool}) may be preloaded by batch callers.
 */
export function deriveInputSchema(repoRoot, kernelFile, indexes) {
  const mi = indexes?.manifestIndex || loadManifestIndex(repoRoot);
  const mn = indexes?.mcpNameByTool || loadMcpNameIndex(repoRoot);
  const rec = sweepKernel(repoRoot, kernelFile, mi, mn);
  const reads = rec.reads;
  const ev = inferFieldEvidence(repoRoot, kernelFile, reads);
  const properties = {};
  const required = [];
  for (const f of reads) {
    const e = ev[f];
    const prop = {};
    let type = null; // null = no single evidenced type -> NO `type` keyword is emitted
    const literals = [...e.enums].filter((x) => !x.startsWith('__method_'));
    const wantsNumber = e.numbers.length > 0;
    const wantsString = e.strings.length > 0;
    const wantsBoolean = e.boolean;
    const wantsArray = e.array;
    if (literals.length >= 2 && !wantsNumber && !wantsBoolean && !wantsArray) {
      type = 'string';
      prop.type = 'string';
      prop.enum = literals.sort();
    } else {
      const votes = [wantsNumber, wantsString, wantsBoolean, wantsArray].filter(Boolean).length;
      if (votes === 1) {
        if (wantsNumber) type = 'number';
        else if (wantsArray) type = 'array';
        else if (wantsBoolean) type = 'boolean';
        else if (wantsString) type = 'string';
        prop.type = type;
      } else {
        type = null; // no evidence OR conflicting evidence — omit `type` (never a guess, never a winner-pick)
      }
    }
    if (e.hasDefault) prop.default = e.default;
    const desc = mechanicalDescription(f);
    if (type === null) prop.description = desc ? `${desc}${TYPE_NOT_EVIDENCED_SUFFIX}` : TYPE_NOT_EVIDENCED;
    else if (desc) prop.description = desc;
    if (!e.hasDefault && e.optional === 0 && e.bare > 0) required.push(f);
    properties[f] = prop;
  }
  const inputSchema = {
    type: 'object',
    required: required.sort(),
    properties,
    // x_schema_provenance NO LONGER lives inside the schema object (MCP reserves
    // `x-` for extensions): the manifest-level sibling `input_schema_provenance`
    // carries the mark — stamped by buildBackfillManifest, read via provenanceMark().
  };
  return { inputSchema, rec };
}

/** The provenance mark: the manifest-level sibling, and nothing else. */
export function provenanceMark(m) {
  return m?.input_schema_provenance;
}

// ── x_null_distinct fold (WORKER-NULLPARITY-MANIFESTS-1) ─────────────────────
// The worker's null-member normalizer (mcp-apps-poc/_null_normalize.mjs:47)
// exempts an input property declaring `x_null_distinct: true` IN the schema, at
// the depth the member sits at (nested `properties`/`items` honoured). The
// declaration HOME is the top-level manifest sibling `x_null_distinct`
// (array of property paths) — same doctrine as `x_order_bearing` (#2096): the
// top-level manifest is the hand-curated home for order/semantics declarations,
// never the derived region. This generator folds the home into both derived
// schema slots (`input_schema` and `mcp_tool_definition.inputSchema`), and
// --check byte-matches disk against fresh-derivation-plus-fold, so the in-schema
// keys can only change through the home + this generator (never by hand).
//
// Path syntax: '.'-segregated schema segments as the generator writes them,
// e.g. "properties.events.items.properties.prev_tlc" — `properties` descends
// into the current node's `properties` map, `items` into its `items` node.
// Missing intermediate nodes are created as DECLARATION-ONLY shells (bare
// `properties`/`items` objects, no `type`, no `description`, no `required`
// claims — the derived honesty rules never invent types, and the fold invents
// nothing but the opt-out plumbing the normalizer reads). A terminal node is
// created as `{ x_null_distinct: true }`; an existing one gains the key.

/** Validate + read the top-level home. Returns string[] (empty when absent). */
export function nullDistinctHome(manifest) {
  const home = manifest?.x_null_distinct;
  if (home === undefined) return [];
  if (!Array.isArray(home) || !home.every((p) => typeof p === 'string' && p.length > 0)) {
    throw new Error(`x_null_distinct home must be an array of non-empty property-path strings (tool ${manifest?.tool_id})`);
  }
  return home;
}

/** Fold `paths` into `schema`, creating declaration-only shells as needed. */
export function foldXNullDistinct(schema, paths) {
  let out = schema;
  for (const p of paths) {
    const segs = p.split('.');
    let node = out;
    for (let i = 0; i < segs.length; i++) {
      const seg = segs[i];
      const isLast = i === segs.length - 1;
      if (seg === 'properties' || seg === 'items') {
        if (isLast) throw new Error(`x_null_distinct path "${p}" ends at schema keyword "${seg}" — must name a property`);
        if (seg === 'properties') {
          const key = segs[i + 1];
          if (i === 0 && !(schema.properties && schema.properties[key])) {
            // the FIRST property names a member of the kernel-evidenced read set —
            // never invented (deeper shells below an existing property are the
            // declaration-only plumbing the normalizer walks)
            throw new Error(`x_null_distinct path "${p}": top-level property "${key}" is not in the kernel-evidenced read set — a home may only name properties the derivation produced`);
          }
          if (!node.properties || typeof node.properties !== 'object') node.properties = {};
          if (!node.properties[key] || typeof node.properties[key] !== 'object') node.properties[key] = {};
          node = node.properties[key];
          i++;
        } else { // items
          if (!node.items || typeof node.items !== 'object') node.items = {};
          node = node.items;
        }
      } else {
        throw new Error(`x_null_distinct path "${p}": unexpected segment "${seg}" (only properties/items/property names allowed)`);
      }
    }
    if (out === schema && node === schema) throw new Error(`x_null_distinct path "${p}" did not resolve`);
    node.x_null_distinct = true;
  }
  return out;
}

// ── x_schema_overrides fold (MANIFEST-SCHEMA-GEN-STUB-CURE-1) ────────────────
// A reviewed correction to a derived schema (a unit label, a range, a stronger
// type, a `required` the kernel needs) used to be impossible: a hand edit of an
// owned block went red in --check and the next --refresh-owned regen overwrote
// it. The top-level manifest sibling `x_schema_overrides` is the hand-curated
// home (same doctrine as x_null_distinct): this generator folds it into both
// schema slots, and --check byte-matches disk against derivation-plus-fold.
//   { "properties": { "<read field>": { "description": "...", "minimum": 0, ... } },
//     "required_add": ["<read field>", ...] }
// Honesty fences: a home may only NAME fields in the kernel-evidenced read set
// (never add a property); `required` may only GROW (never trimmed below what the
// derivation computed); a property override is a shallow key merge and never
// carries `required` or `properties` (no structural rewrites).
const OVERRIDE_FORBIDDEN_KEYS = new Set(['required', 'properties']);

// Value-type check per known JSON-Schema keyword (unknown keywords pass through unchanged).
const isNum = (v) => typeof v === 'number' && Number.isFinite(v);
const isNonNegInt = (v) => Number.isInteger(v) && v >= 0;
const isStr = (v) => typeof v === 'string';
const isRegex = (v) => { if (typeof v !== 'string') return false; try { new RegExp(v, 'u'); return true; } catch { return false; } };
// Zero-dependency table mirroring the Draft 2020-12 meta-schema value rules
// (applicator / validation / meta-data / content vocabularies). Sub-schema
// positions recurse, so a malformed value nested at any depth fails the fold.
const isBool = (v) => typeof v === 'boolean';
const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const JSON_TYPES = ['array', 'boolean', 'integer', 'null', 'number', 'object', 'string'];
const isSchema = (v) => isBool(v) || (isObj(v) && Object.entries(v).every(([k, x]) => { const r = OVERRIDE_KEYWORD_TYPES[k]; return !r || r(x); }));
const isSchemaArray = (v) => Array.isArray(v) && v.length > 0 && v.every(isSchema);
const isSchemaMap = (v) => isObj(v) && Object.values(v).every(isSchema);
const isStrArray = (v) => Array.isArray(v) && v.every(isStr);
const isUniqueStrArray = (v) => isStrArray(v) && new Set(v).size === v.length;
const OVERRIDE_KEYWORD_TYPES = {
  // validation vocabulary
  minimum: isNum, maximum: isNum, exclusiveMinimum: isNum, exclusiveMaximum: isNum,
  multipleOf: (v) => isNum(v) && v > 0,
  minLength: isNonNegInt, maxLength: isNonNegInt, minItems: isNonNegInt, maxItems: isNonNegInt,
  minProperties: isNonNegInt, maxProperties: isNonNegInt, minContains: isNonNegInt, maxContains: isNonNegInt,
  pattern: isRegex,
  uniqueItems: isBool,
  type: (v) => (isStr(v) ? JSON_TYPES.includes(v) : Array.isArray(v) && v.length > 0 && v.every((t) => JSON_TYPES.includes(t)) && new Set(v).size === v.length),
  enum: Array.isArray,
  required: isUniqueStrArray,
  dependentRequired: (v) => isObj(v) && Object.values(v).every(isUniqueStrArray),
  // applicator vocabulary
  items: isSchema, additionalProperties: isSchema, contains: isSchema, propertyNames: isSchema,
  unevaluatedItems: isSchema, unevaluatedProperties: isSchema, not: isSchema,
  if: isSchema, then: isSchema, else: isSchema,
  prefixItems: isSchemaArray, allOf: isSchemaArray, anyOf: isSchemaArray, oneOf: isSchemaArray,
  properties: isSchemaMap, patternProperties: isSchemaMap, dependentSchemas: isSchemaMap, $defs: isSchemaMap,
  // meta-data / format / content / core
  format: isStr, description: isStr, title: isStr, $comment: isStr,
  contentEncoding: isStr, contentMediaType: isStr, contentSchema: isSchema,
  $id: isStr, $ref: isStr, $schema: isStr, $anchor: isStr, $dynamicRef: isStr, $dynamicAnchor: isStr,
  deprecated: isBool, readOnly: isBool, writeOnly: isBool,
  examples: Array.isArray,
};
const OVERRIDE_KEYWORD_EXPECT = {
  minimum: 'a finite number', maximum: 'a finite number', exclusiveMinimum: 'a finite number', exclusiveMaximum: 'a finite number',
  multipleOf: 'a number > 0', minLength: 'a non-negative integer', maxLength: 'a non-negative integer',
  minItems: 'a non-negative integer', maxItems: 'a non-negative integer', minProperties: 'a non-negative integer', maxProperties: 'a non-negative integer',
  minContains: 'a non-negative integer', maxContains: 'a non-negative integer',
  pattern: 'a valid regex string', format: 'a string', description: 'a string', title: 'a string', $comment: 'a string',
  uniqueItems: 'a boolean', examples: 'an array', enum: 'an array',
  type: 'a JSON type name or non-empty array of unique type names', required: 'an array of unique strings',
  dependentRequired: 'an object of arrays of unique strings',
  items: 'a schema object or boolean', additionalProperties: 'a schema object or boolean', contains: 'a schema object or boolean',
  propertyNames: 'a schema object or boolean', unevaluatedItems: 'a schema object or boolean', unevaluatedProperties: 'a schema object or boolean',
  not: 'a schema object or boolean', if: 'a schema object or boolean', then: 'a schema object or boolean', else: 'a schema object or boolean',
  contentSchema: 'a schema object or boolean',
  prefixItems: 'a non-empty array of schemas', allOf: 'a non-empty array of schemas', anyOf: 'a non-empty array of schemas', oneOf: 'a non-empty array of schemas',
  properties: 'an object of schemas', patternProperties: 'an object of schemas', dependentSchemas: 'an object of schemas', $defs: 'an object of schemas',
  contentEncoding: 'a string', contentMediaType: 'a string', $id: 'a string', $ref: 'a string', $schema: 'a string', $anchor: 'a string',
  $dynamicRef: 'a string', $dynamicAnchor: 'a string', deprecated: 'a boolean', readOnly: 'a boolean', writeOnly: 'a boolean',
};

export function schemaOverridesHome(manifest) {
  const h = manifest?.x_schema_overrides;
  if (h === undefined) return null;
  const bad = (m) => new Error(`x_schema_overrides invalid (tool ${manifest?.tool_id}): ${m}`);
  if (!h || typeof h !== 'object' || Array.isArray(h)) throw bad('must be an object');
  for (const k of Object.keys(h)) if (k !== 'properties' && k !== 'required_add') throw bad(`unknown key "${k}" (allowed: properties, required_add)`);
  if (h.properties !== undefined) {
    if (!h.properties || typeof h.properties !== 'object' || Array.isArray(h.properties)) throw bad('properties must be an object');
    for (const [f, o] of Object.entries(h.properties)) {
      if (!o || typeof o !== 'object' || Array.isArray(o) || Object.keys(o).length === 0) throw bad(`properties.${f} must be a non-empty object`);
      for (const k of Object.keys(o)) if (OVERRIDE_FORBIDDEN_KEYS.has(k)) throw bad(`properties.${f}.${k} is not overridable`);
    }
  }
  if (h.required_add !== undefined && (!Array.isArray(h.required_add) || !h.required_add.every((x) => typeof x === 'string' && x.length > 0))) throw bad('required_add must be an array of field names');
  return h;
}

/** Apply the overrides home onto a freshly derived schema (mutates + returns it). */
export function applySchemaOverrides(manifest, schema) {
  const h = schemaOverridesHome(manifest);
  if (!h) return schema;
  const bad = (m) => new Error(`x_schema_overrides invalid (tool ${manifest?.tool_id}): ${m}`);
  const typeSet = (t) => (Array.isArray(t) ? t : [t]);
  for (const [f, o] of Object.entries(h.properties || {})) {
    if (!Object.hasOwn(schema.properties, f)) throw new Error(`x_schema_overrides names "${f}", which is not in the kernel-evidenced read set (tool ${manifest?.tool_id}) — a home may only name derived properties`);
    const d = schema.properties[f];
    // Non-widening: a derived type may only be kept or narrowed; a derived enum may only shrink.
    if (Object.hasOwn(o, 'type')) {
      const ot = typeSet(o.type);
      if (!ot.length || !ot.every((x) => typeof x === 'string')) throw bad(`properties.${f}.type must be a type name or non-empty array of names`);
      if (d.type !== undefined && !ot.every((x) => typeSet(d.type).includes(x))) throw bad(`properties.${f}.type widens the derived type ${JSON.stringify(d.type)}`);
    }
    if (Object.hasOwn(o, 'enum')) {
      if (!Array.isArray(o.enum) || o.enum.length === 0) throw bad(`properties.${f}.enum must be a non-empty array`);
      if (Array.isArray(d.enum) && !o.enum.every((v) => d.enum.some((x) => JSON.stringify(x) === JSON.stringify(v)))) throw bad(`properties.${f}.enum widens the derived enum`);
    }
    // Keyword-value validation: every known JSON-Schema keyword must carry a value of its own type.
    for (const [k, v] of Object.entries(o)) {
      const rule = OVERRIDE_KEYWORD_TYPES[k];
      if (rule && !rule(v)) throw bad(`properties.${f}.${k} has an invalid value ${JSON.stringify(v)} (expected ${OVERRIDE_KEYWORD_EXPECT[k]})`);
    }
    schema.properties[f] = { ...d, ...JSON.parse(JSON.stringify(o)) };
  }
  for (const f of h.required_add || []) {
    if (!Object.hasOwn(schema.properties, f)) throw new Error(`x_schema_overrides.required_add names "${f}", which is not in the kernel-evidenced read set (tool ${manifest?.tool_id})`);
    if (!schema.required.includes(f)) schema.required = [...schema.required, f].sort();
  }
  return schema;
}

/** Fold a manifest's homes into a freshly derived schema (no-op without a home). */
export function foldHomeIntoInputSchema(manifest, inputSchema) {
  applySchemaOverrides(manifest, inputSchema);
  const paths = nullDistinctHome(manifest);
  return paths.length ? foldXNullDistinct(inputSchema, paths) : inputSchema;
}

/** Ownership test: the mark must be the generator's dated provenance string. */
export function isOwnedMark(prov) {
  return typeof prov === 'string' && PROVENANCE_RE.test(prov);
}

// ── WebMCP flip probe (mirrors gen-webmcp-registrations.mjs adjudicateTool
//    G2/G3/G4/G5; G1/G1b/G6 hold by construction for backfilled manifests) ────
export function wouldFlipToEmittable(manifest, repoRoot) {
  const toolId = manifest.tool_id;
  const pageRel = path.join('chaingraph', `${toolId}.html`);
  let pageSrc;
  try { pageSrc = fs.readFileSync(path.join(repoRoot, pageRel), 'utf8'); } catch { return false; } // no page → kernel-only → never emittable
  const entry = manifest.execution?.entry || '';
  if (entry && path.basename(entry) !== `${toolId}.html`) return false;
  const fn = manifest.execution?.function_name || '';
  if (!fn || fn === FLIP_STEM) return false; // TODO name can never satisfy G3
  const def = manifest.mcp_tool_definition;
  const props = Object.keys(def?.inputSchema?.properties || {});
  for (const p of props) {
    if (!new RegExp(`id=["']${p.replace(/\$/g, '\\$')}["']`).test(pageSrc)) return false;
  }
  if (!new RegExp(`function\\s+${fn.replace(/\$/g, '\\$')}\\s*\\(`).test(pageSrc)) return false;
  if (!/_lastResult\s*=|_lastArtifact\s*=/.test(pageSrc)) return false;
  const withoutOwn = stripMarkedRegions(pageSrc);
  if (/\.registerTool\s*\(/.test(withoutOwn)) return false; // G4: owned elsewhere → not a flip we cause
  return true;
}

function stripMarkedRegions(src) {
  const BEGIN = '<!-- WEBMCP:GEN-BEGIN ';
  const END = '<!-- WEBMCP:GEN-END -->';
  let out = src;
  let b;
  while ((b = out.indexOf(BEGIN)) !== -1) {
    const e = out.indexOf(END, b);
    if (e === -1) break;
    out = out.slice(0, b) + out.slice(e + END.length);
  }
  return out;
}

// ─────────────────────────────────────────────────────────────────────────────
// Backfill planning
// ─────────────────────────────────────────────────────────────────────────────
export function planBackfill(repoRoot) {
  const kernels = listKernelFiles(repoRoot);
  const manifestIndex = loadManifestIndex(repoRoot);
  const mcpNameByTool = loadMcpNameIndex(repoRoot);
  const indexes = { manifestIndex, mcpNameByTool };
  const plan = [];
  for (const kernelFile of kernels) {
    const toolId = path.basename(kernelFile, '.kernel.mjs');
    const rec = sweepKernel(repoRoot, kernelFile, manifestIndex, mcpNameByTool);
    const cls = rec.triage?.class || null;
    if (rec.verdict === 'UNPARSEABLE') {
      plan.push({ toolId, kernelFile, action: 'SKIP-UNPARSEABLE', reason: rec.unparseable_reason });
      continue;
    }
    if (rec.verdict === 'CLEARED') {
      plan.push({ toolId, kernelFile, action: 'SKIP-CLEARED', reason: 'reads already == declared — nothing to backfill' });
      continue;
    }
    if (rec.verdict !== 'DIVERGES' || cls !== 'NO-DECLARED-SCHEMA') {
      plan.push({ toolId, kernelFile, action: cls ? `SKIP-${cls}` : 'SKIP-DIVERGES', reason: `sweep verdict ${rec.verdict}${cls ? ` [${cls}]` : ''} — not a NO-DECLARED-SCHEMA backfill target` });
      continue;
    }
    // pairing manifest? (same pairing order as the checker: by tool_id, else by mcp_name)
    const mf = manifestIndex.byTool.get(toolId) || (mcpNameByTool.get(toolId) ? manifestIndex.byMcp.get(mcpNameByTool.get(toolId)) : null);
    let onDisk = null;
    if (mf) {
      try { onDisk = JSON.parse(fs.readFileSync(path.join(repoRoot, mf.file), 'utf8')); } catch { /* rewritten fresh below */ }
    }
    if (onDisk && onDisk.input_schema?.properties && isOwnedMark(provenanceMark(onDisk))) {
      plan.push({ toolId, kernelFile, action: 'ALREADY-DERIVED', manifest: mf.file });
      continue;
    }
    if (onDisk && onDisk.input_schema?.properties) {
      plan.push({ toolId, kernelFile, action: 'SKIP-HAND-SCHEMA', manifest: mf.file, reason: 'existing declared schema carries no derived-from-kernel-reads provenance — hand-curated surface, never overwritten by this tool' });
      continue;
    }
    plan.push({ toolId, kernelFile, action: mf ? 'BACKFILL-INJECT' : 'BACKFILL-CREATE', manifest: mf ? mf.file : `manifests/${toolId}.manifest.json` });
  }
  plan.sort((a, b) => a.toolId.localeCompare(b.toolId));
  return plan;
}

// ── manifest scaffolding for kernels without a manifest file: the EXISTING
//    MFSTGEN-1 generator is the single field-derivation writer (subprocess). ──
function draftViaMfstgen(repoRoot, toolId) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'msb-'));
  try {
    execFileSync(process.execPath, ['scripts/generate-node-manifest.mjs', '--tool-id', toolId, '--out', tmp], { cwd: repoRoot, env: gitEnv(), encoding: 'utf8' });
    const f = path.join(tmp, `${toolId}.manifest.json`);
    if (!fs.existsSync(f)) return { error: 'generate-node-manifest.mjs produced no draft (node absent from chaingraph.json?)' };
    return { manifest: JSON.parse(fs.readFileSync(f, 'utf8')) };
  } catch (e) {
    return { error: `MFSTGEN draft failed: ${e.message}` };
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

/**
 * WORKER-NULLPARITY-MANIFESTS-1: redraft an OWNED manifest's two schema slots as
 * fresh-derivation-plus-fold of its own top-level x_null_distinct home. Unlike
 * buildBackfillManifest this path does NOT run the WebMCP flip probe: the fold
 * only adds x_null_distinct constraint keys under EXISTING top-level properties
 * (it never adds a top-level property, never completes a page mapping), so it
 * cannot cause a flip; the authority (gen-webmcp-registrations.mjs --check) runs
 * in preflight and stays the arbiter. Every other manifest byte is preserved.
 */
export async function foldOwnedManifest(repoRoot, item, opts = {}) {
  const mf = item.manifest || `manifests/${item.toolId}.manifest.json`;
  const onDisk = JSON.parse(fs.readFileSync(path.join(repoRoot, mf), 'utf8'));
  const home = nullDistinctHome(onDisk);
  // --refresh-owned (explicit, with --only): a manifest with no x_null_distinct
  // home is refreshed from the fresh derivation alone; every other key is kept.
  if (!home.length && !onDisk.x_schema_overrides && !opts.refreshOwned) return { error: `${mf}: no top-level x_null_distinct home (or x_schema_overrides) — owned manifests are only redrafted through the fold landing path` };
  if (!onDisk.input_schema?.properties || !isOwnedMark(provenanceMark(onDisk))) {
    return { error: `${mf}: not a provenance-marked derived schema — refusing to redraft` };
  }
  if (!onDisk.mcp_tool_definition) return { error: `${mf} lacks mcp_tool_definition — cannot keep the two schema writers in parity` };
  const { inputSchema } = deriveInputSchema(repoRoot, item.kernelFile);
  const folded = JSON.parse(JSON.stringify(inputSchema));
  foldHomeIntoInputSchema(onDisk, folded);
  onDisk.input_schema = folded;
  onDisk.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(folded));
  onDisk.input_schema_provenance = PROVENANCE; // re-stamp: the mark's date is the shape's, unchanged by the fold
  return { manifest: onDisk, home };
}

/** Build the enriched manifest for one planned kernel (no I/O side effects on repo). */
export async function buildBackfillManifest(repoRoot, item, indexes) {
  const { inputSchema } = deriveInputSchema(repoRoot, item.kernelFile, indexes);
  const mi = indexes?.manifestIndex || loadManifestIndex(repoRoot);
  const mn = indexes?.mcpNameByTool || loadMcpNameIndex(repoRoot);
  const mf = mi.byTool.get(item.toolId) || (mn.get(item.toolId) ? mi.byMcp.get(mn.get(item.toolId)) : null);
  let manifest;
  if (mf) {
    manifest = JSON.parse(fs.readFileSync(path.join(repoRoot, mf.file), 'utf8'));
    if (!manifest.mcp_tool_definition) return { error: `paired manifest ${mf.file} lacks mcp_tool_definition — cannot keep the two schema writers in parity` };
  } else {
    const draft = draftViaMfstgen(repoRoot, item.toolId);
    if (draft.error) return { error: draft.error };
    manifest = draft.manifest;
    if (!manifest.mcp_tool_definition) return { error: 'MFSTGEN draft lacks mcp_tool_definition' };
  }
  manifest.input_schema = JSON.parse(JSON.stringify(inputSchema));
  manifest.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(inputSchema));
  // WORKER-NULLPARITY-MANIFESTS-1: a top-level x_null_distinct home on the paired
  // manifest survives this rewrite — the fresh derivation is folded before the
  // write so the normalizer's exemption keys stay byte-stable across redrafts.
  foldHomeIntoInputSchema(manifest, manifest.input_schema);
  manifest.mcp_tool_definition.inputSchema = JSON.parse(JSON.stringify(manifest.input_schema));
  // The provenance mark lives at the manifest level (RULINGS 2026-09-10T20:30:44Z
  // — moved out of the schema objects; MCP reserves `x-` for extensions). The
  // write replaces both schema slots wholesale, so a legacy inner mark cannot survive.
  manifest.input_schema_provenance = PROVENANCE;
  if (wouldFlipToEmittable(manifest, repoRoot)) {
    return { flip: true, reason: 'completed manifest would flip this tool into the gen-webmcp-registrations emittable set (real execution.function_name + page mapping complete) — handed to WEBMCP-GEN-FROM-MANIFEST-1 tranche-2, which owns page emission; skipping keeps the WebMCP freshness gate green' };
  }
  return { manifest };
}

// ─────────────────────────────────────────────────────────────────────────────
// --check: every provenance-marked schema block must byte-match a fresh
// derivation from its kernel. Hand-edits to derived blocks go red.
// ─────────────────────────────────────────────────────────────────────────────
function canonicalize(v) {
  if (Array.isArray(v)) return v.map(canonicalize);
  if (v && typeof v === 'object') {
    const out = {};
    for (const k of Object.keys(v).sort()) out[k] = canonicalize(v[k]);
    return out;
  }
  return v;
}

export function checkDerivedSchemas(repoRoot) {
  const kernels = listKernelFiles(repoRoot);
  const kernelByTool = new Map(kernels.map((k) => [path.basename(k, '.kernel.mjs'), k]));
  const mcpNameByTool = loadMcpNameIndex(repoRoot);
  const toolByMcpName = new Map([...mcpNameByTool.entries()].map(([tid, name]) => [name, tid]));
  const manifestIndex = loadManifestIndex(repoRoot);
  const problems = [];
  let owned = 0;
  for (const f of fs.readdirSync(path.join(repoRoot, 'manifests')).filter((x) => x.endsWith('.manifest.json'))) {
    const rel = `manifests/${f}`;
    let m;
    try { m = JSON.parse(fs.readFileSync(path.join(repoRoot, 'manifests', f), 'utf8')); } catch (e) {
      problems.push(`${rel}: invalid JSON: ${e.message}`);
      continue;
    }
    const prov = provenanceMark(m);
    if (!isOwnedMark(prov)) continue; // not ours — hand-curated surface
    owned++;
    // resolve the pairing kernel the same way the sweep checker pairs
    // (manifest by tool_id, else by the node's mcp_name — legacy-numbered
    // manifest filenames can carry a tool_id that belongs to no kernel)
    const byName = m.mcp_tool_definition?.name ? toolByMcpName.get(m.mcp_tool_definition.name) : null;
    const toolId = (kernelByTool.has(m.tool_id) ? m.tool_id : null) ?? byName ?? m.tool_id;
    const kernelFile = kernelByTool.get(toolId);
    if (!kernelFile) {
      problems.push(`${rel}: provenance-marked schema pairs with no kernel (kernel removed?)`);
      continue;
    }
    let fresh;
    try { fresh = deriveInputSchema(repoRoot, kernelFile, { manifestIndex, mcpNameByTool }).inputSchema; } catch (e) {
      problems.push(`${rel}: re-derivation failed: ${e.message}`);
      continue;
    }
    // WORKER-NULLPARITY-MANIFESTS-1: the on-disk schema must equal the fresh
    // derivation PLUS the fold of the manifest's own top-level x_null_distinct
    // home (when present). In-schema x_null_distinct keys without a home (or a
    // home that does not fold to exactly the on-disk keys) are drift like any
    // other hand-edit to a derived block.
    try { fresh = foldHomeIntoInputSchema(m, fresh); } catch (e) {
      problems.push(`${rel}: x_null_distinct home invalid: ${e.message}`);
      continue;
    }
    // The on-disk schema must equal the fresh derivation byte for byte. (The
    // MCP-SCHEMA-CONFORMANCE-1 transition that also accepted a legacy `unknown`
    // + inner-mark rendering is gone — WEBMCP-SCHEMA-PR5-CLOSE-1 migrated the
    // last 40 manifests carrying it, so there is one accepted shape again.)
    const freshNew = JSON.stringify(canonicalize(fresh));
    const gotSchema = JSON.stringify(canonicalize(m.input_schema));
    if (gotSchema !== freshNew) {
      problems.push(`${rel}: input_schema drifted from the kernel's measured reads — hand-edits to derived schemas are red; regenerate with node scripts/gen-input-schemas.mjs --write --only ${toolId}`);
    }
    const got = m.mcp_tool_definition?.inputSchema;
    const gotJson = got ? JSON.stringify(canonicalize(got)) : null;
    if (gotJson !== freshNew) {
      problems.push(`${rel}: mcp_tool_definition.inputSchema drifted from input_schema (the two schema writers must agree)`);
    }
  }
  return { owned, problems };
}

// ─────────────────────────────────────────────────────────────────────────────
// --migrate-legacy (REMOVED in the same PR that used it): the one-shot sweep
// that moved the last 40 inner `input_schema.x_schema_provenance` marks to
// top-level `input_schema_provenance` siblings. Nothing on disk carries the
// legacy shape any more, so the mode, legacyShape() and the `?? inner` ownership
// fallback are gone; a manifest either carries the manifest-level mark or is not
// ours. Recover the mode from git history if a legacy file ever reappears.
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// CLI
// ─────────────────────────────────────────────────────────────────────────────
function main() {
  const args = process.argv.slice(2);
  if (args.includes('--check')) {
    const { owned, problems } = checkDerivedSchemas(REPO);
    if (problems.length) {
      console.error(`✗ input-schema backfill freshness FAILED (${problems.length} problem(s), ${owned} derived schema(s) checked):`);
      problems.forEach((p) => console.error('  • ' + p));
      process.exit(1);
    }
    console.log(`✓ input-schema backfill freshness clean — ${owned} provenance-marked schema(s) byte-match fresh derivations from kernel reads (one accepted shape: typeless properties, mark at the manifest level — the MCP-SCHEMA-CONFORMANCE-1 legacy-shape transition is removed).`);
    process.exit(0);
  }

  const write = args.includes('--write');
  const onlyIdx = args.indexOf('--only');
  const only = onlyIdx !== -1 ? args[onlyIdx + 1].split(',').map((s) => s.trim()).filter(Boolean) : null;

  const plan = planBackfill(REPO);
  const targets = only ? plan.filter((p) => only.includes(p.toolId)) : plan;
  if (only) {
    const missing = only.filter((id) => !plan.some((p) => p.toolId === id));
    if (missing.length) {
      console.error(`--only names tool(s) not in the backfill plan: ${missing.join(', ')}`);
      process.exit(1);
    }
  }

  const counts = {};
  for (const item of plan) counts[item.action] = (counts[item.action] || 0) + 1;
  console.error(`plan: ${plan.length} kernel(s) — ${JSON.stringify(counts)}`);

  if (!write) {
    for (const item of targets) {
      const extra = item.reason ? ` — ${item.reason}` : '';
      console.log(`${item.action}\t${item.toolId}\t${item.manifest || item.kernelFile}${extra}`);
    }
    process.exit(0);
  }

  (async () => {
    const written = [];
    const flips = [];
    const failures = [];
    for (const item of targets) {
      let res;
      if (item.action !== 'BACKFILL-INJECT' && item.action !== 'BACKFILL-CREATE') {
        // WORKER-NULLPARITY-MANIFESTS-1: an owned manifest (ALREADY-DERIVED, or
        // SKIP-CLEARED — reads already == declared) is redrafted ONLY when
        // explicitly named via --only AND its on-disk manifest carries a
        // top-level x_null_distinct home (the fold's landing path — the derived
        // schema region is never hand-edited). A bare --write still never
        // rewrites owned manifests.
        if ((item.action !== 'ALREADY-DERIVED' && item.action !== 'SKIP-CLEARED') || !only || !only.includes(item.toolId)) continue;
        res = await foldOwnedManifest(REPO, item, { refreshOwned: args.includes('--refresh-owned') });
      } else {
        res = await buildBackfillManifest(REPO, item);
      }
      if (res.error) { failures.push(`${item.toolId}: ${res.error}`); continue; }
      if (res.flip) { flips.push(`${item.toolId}: ${res.reason}`); continue; }
      const mfPath = item.manifest || `manifests/${item.toolId}.manifest.json`;
      const outPath = path.join(REPO, mfPath);
      fs.writeFileSync(outPath, JSON.stringify(res.manifest, null, 2) + '\n', 'utf8');
      written.push(mfPath);
      console.log(`✓ ${item.action === 'BACKFILL-CREATE' ? 'created' : item.action === 'BACKFILL-INJECT' ? 'injected' : 'folded x_null_distinct into'} ${mfPath} (${item.toolId})`);
    }
    if (flips.length) {
      console.error(`\n⚠ ${flips.length} WebMCP-flip skip(s) — handed to WEBMCP-GEN-FROM-MANIFEST-1 tranche-2:`);
      flips.forEach((f) => console.error('  • ' + f));
    }
    if (failures.length) {
      console.error(`\n✗ ${failures.length} failure(s):`);
      failures.forEach((f) => console.error('  • ' + f));
    }
    console.error(`\nwrote ${written.length} manifest(s); ${flips.length} flip-skip(s); ${failures.length} failure(s).`);
    process.exit(failures.length ? 1 : 0);
  })();
}

if (process.argv[1] && process.argv[1].replace(/\\/g, '/').endsWith('gen-input-schemas.mjs')) main();
