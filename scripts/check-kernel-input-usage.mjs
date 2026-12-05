#!/usr/bin/env node
// check-kernel-input-usage.mjs — KERNEL-INPUT-USAGE-CHECK-1 (2026-09-26).
//
// A zero-LLM gate for the "declared input never used" class (instance: art-224, whose manifest
// declares `loan_purpose`, whose kernel reads it into a local named `purpose` and never uses it —
// measured at origin/main ba49b25c, chaingraph/kernels/art-224-fha-mip-eligibility.kernel.mjs:66).
// Session 9's B12 found 21 of a 60-register sample carrying `declared_inputs: []`. No gate compared
// declared inputs to kernel usage, so the class recurred silently. Deciding implement-vs-remove
// needs primary text — that is a farm lane draft's job (farm/notes/INPUT-USAGE.md, fed by
// farm-ticks.mjs's `input-usage` step into draft-factory's `inputs` source). This gate only REPORTS.
//
// Scan (regex over source, four shapes and NOTHING else — no AST, by row spec):
//   1. `pp.<key>`                       2. `policy_parameters.<key>`
//   3. `pp['<key>']` / `pp["<key>"]`    4. destructuring `{ <key>[, …] } = pp`
// For each read key bound to a local (`const <id> = … pp.<key> …`, single line), `used` = the local
// identifier recurs at least once AFTER its declaration line. A read not bound to a const is used by
// construction. Known, accepted limits of the regex rule (documented, deliberate): a multi-const
// line can mis-bind the local (`const a = pp.x, b = pp.y` binds y to `a`); a key read only through
// a computed `pp[var]` is invisible (SCANNER-DEFAULTS-COMPUTED-1 narrowed both: destructuring with
// defaults / nested / multi-line patterns is read, and `pp[q]` reads exactly the keys of the string-literal
// list q iterates; any other computed access still counts nothing). Neither can invent a finding class the AST would remove —
// they can only shift individual rows, and the ratchet makes shifting expensive.
//
// Findings, three codes:
//   DECLARED-NOT-READ      key in manifest input_schema.properties, never read in any shape
//   READ-NOT-USED          the art-224 shape: read into a const local that never recurs
//   READ-NOT-DECLARED      the inverse lie: kernel reads a key the schema does not declare
//
//   REGISTER-EMPTY-INPUTS was retired 2026-10-01 by INPUT-USAGE-REGISTER-CLASS-1: a register's `declared_inputs` are the upstream `consumes` graph edges (gen-euc-register.mjs line 211, `node.consumes ?? []`), never schema inputs, so the class misflagged every root node by construction — its 355 false entries, accepted at `--init`, are pruned main-side by the first green regen (never hand-edited).
// Scope: top-level chaingraph/kernels/art-*.kernel.mjs that have manifests/<tool_id>.manifest.json.
//
// Baseline ratchet, nav-island shape (scripts/nav-island-baseline.json) with the shared HARD-FAILING
// loader (scripts/ratchet-baseline.mjs — the object-baseline loader `loadRatchetBaselineOrExit`; this
// baseline carries a `accepted` name-list plus the count ceilings, so it loads through there
// rather than being hand-parsed):
//   plain run  : a finding NOT in the baseline FAILS (exit 1) — the recurrence guard.
//                A finding already in the baseline is printed and marked `[baselined]`.
//                BLOCKING in every context: pull_request, main, merge_group, local.
//                MAIN-ONLY-PATHS-GATE-1 (2026-11-03) removed the pull_request advisory arm:
//                the baseline is single-writer on main, but a PR greens a new finding by
//                fixing its kernel (implement the input or drop the declaration), and the
//                queue blocks it anyway, so a PR-side warning only moved the red into the queue.
//   --init     : HUMAN, ONCE: accepts every current finding, writes the baseline, exits 0.
//                Refuses to overwrite an existing baseline (never --init again).
//   --prune    : regen mode for main-side healing: removes accepted entries that no longer
//                correspond to a live finding, never adds. Exit 0.
//   --json     : machine document on stdout for the farm tick (same verdict semantics).
// Exit codes: 0 = verdict computed, nothing to fail on. 1 = new finding(s) in a blocking context,
// or a hard-failing baseline (MISSING-FILE / INVALID-JSON / MISSING-KEY / NAN-KEY / BAD-LIST-KEY).
// A deleted baseline is the "deletable baseline" state (gate-integrity F-11): the shared loader
// hard-fails it, and even without the loader the empty accepted set would fail every finding.

import { readFileSync, writeFileSync, existsSync, readdirSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execSync } from 'node:child_process';
import { loadRatchetBaselineOrExit, readBaselineForUpdate } from './ratchet-baseline.mjs';
import { gitEnv } from './_git-env-lib.mjs'; // GIT-ENV-LEAK-SWEEP-1: every git child passes a scrubbed env

// REPO is the checkout this file lives in — always script-relative, NEVER cwd: the farm tick
// spawns `node repo/scripts/check-kernel-input-usage.mjs --json` with cwd = the workspace root,
// and preflight runs it with cwd = repo root; both must scan the same tree. The KIU_REPO_ROOT
// override exists ONLY for the self-test's fixture trees (its CLI cases run against a temp root);
// no registered invocation sets it.
export const REPO = process.env.KIU_REPO_ROOT || join(dirname(fileURLToPath(import.meta.url)), '..');
export const BASELINE_PATH = join(REPO, 'scripts', 'kernel-input-usage-baseline.json');
export const BASELINE_LABEL = 'kernel-input-usage ratchet';
export const BASELINE_REPIN = 'node scripts/check-kernel-input-usage.mjs --init';
export const CODES = ['DECLARED-NOT-READ', 'READ-NOT-USED', 'READ-NOT-DECLARED'];
const COUNT_KEYS = {
  'DECLARED-NOT-READ': 'declared_not_read',
  'READ-NOT-USED': 'read_not_used',
  'READ-NOT-DECLARED': 'read_not_declared',
};
const REQUIRED_BASELINE_KEYS = [
  { key: 'accepted', type: 'name-list' },
  ...CODES.map((c) => ({ key: COUNT_KEYS[c], type: 'count' })),
];

const ID = '[A-Za-z_$][\\w$]*';                       // identifier
const KEYRE = new RegExp(`^${ID}$`);                  // a key/local name
const PPOBJ = '(?:pp|policy_parameters)';             // the two parameter-object spellings

// The four read shapes (and nothing else). `member` matches both `pp.<key>` and
// `policy_parameters.<key>`; `bracket` the quoted-subscript shape; `destructure` the
// `{ a, b = 1 } = pp` shape (RHS `pp` only, per spec).
const MEMBER_RE = new RegExp(`\\b(?:pp|policy_parameters)\\.(${ID})`, 'g');
const BRACKET_RE = new RegExp(`\\bpp\\[(['\\"])(${ID})\\1\\]`, 'g');
const DESTRUCTURE_RE = new RegExp(`\\{([^{}]+)\\}\\s*=\\s*${PPOBJ}\\b`, 'g');
const CONST_BIND_RE = (key) => new RegExp(`\\bconst\\s+(${ID})\\s*=[^;\\n]*\\b(?:pp|policy_parameters)\\.${key}\\b`);

// Reads of one kernel, keyed by input key:
//   { bound: localName | null, declLine: <0-based line of the binding>, inline: bool }
// The FIRST (lowest-line) const binding wins; a later plain read sets `inline`.
function readKeysOf(src) {
  const lines = src.split(/\r?\n/);
  const reads = new Map();
  const mark = (key, local, line) => {
    if (!KEYRE.test(key)) return;
    const e = reads.get(key) || { bound: null, declLine: -1, inline: false };
    if (local !== null && (e.bound === null || line < e.declLine)) { e.bound = local; e.declLine = line; }
    else if (local === null) e.inline = true;
    reads.set(key, e);
  };
  lines.forEach((l, i) => {
    let m;
    MEMBER_RE.lastIndex = 0;
    while ((m = MEMBER_RE.exec(l))) mark(m[1], CONST_BIND_RE(m[1]).test(l) ? CONST_BIND_RE(m[1]).exec(l)[1] : null, i);
    BRACKET_RE.lastIndex = 0;
    while ((m = BRACKET_RE.exec(l))) mark(m[2], null, i);
    DESTRUCTURE_RE.lastIndex = 0;
    while ((m = DESTRUCTURE_RE.exec(l))) {
      for (const part of m[1].split(',')) {
        const km = new RegExp(`^\\s*(?:\\.${ID}\\s*:\\s*)?(${ID})\\s*(?:=[^,]*)?$`).exec(part);
        if (km) mark(km[1], km[1], i); // destructuring binds the key's own name
      }
    }
  });
  // Whole-source shapes (they span lines). Destructured keys are plain reads (inline: never a
  // READ-NOT-USED, since the multi-line forms bind no single declaration line); computed-list keys
  // are returned apart because they may only CLEAR a DECLARED-NOT-READ, never add a finding.
  const starts = [0];
  for (let i = 0; i < src.length; i++) if (src[i] === '\n') starts.push(i + 1);
  const lineOf = (off) => { let lo = 0, hi = starts.length - 1; while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (starts[mid] <= off) lo = mid; else hi = mid - 1; } return lo; };
  for (const r of destructureReads(src, lineOf)) mark(r.key, null, r.line);
  const computed = new Set(computedReadKeys(src, lineOf).map((r) => r.key));
  return { lines, reads, computed };
}

// ---- KERNEL-INPUT-USAGE-SCANNER-DEFAULTS-COMPUTED-1 (2026-12-05): two read shapes the line regexes
// cannot see. Both are small string scans, no AST, and both are CONSERVATIVE.

// Index of the delimiter matching the opener at `start` (`{`/`[`/`(`), string/comment aware, or -1.
const CLOSER = { '{': '}', '[': ']', '(': ')' };
function matchingClose(src, start) {
  const open = src[start], close = CLOSER[open];
  let depth = 0;
  for (let i = start; i < src.length; i++) {
    const c = src[i];
    if (c === '"' || c === "'" || c === '`') {
      for (i++; i < src.length && src[i] !== c; i++) if (src[i] === '\\') i++;
    } else if (c === '/' && src[i + 1] === '/') { while (i < src.length && src[i] !== '\n') i++; }
    else if (c === '/' && src[i + 1] === '*') { i = src.indexOf('*/', i + 2); if (i < 0) return -1; i++; }
    else if (c === open) depth++;
    else if (c === close && --depth === 0) return i;
  }
  return -1;
}

// Top-level comma split of a pattern/list body (nesting and strings respected).
function splitTopLevel(body) {
  const parts = [];
  let depth = 0, from = 0;
  for (let i = 0; i < body.length; i++) {
    const c = body[i];
    if (c === '"' || c === "'" || c === '`') { for (i++; i < body.length && body[i] !== c; i++) if (body[i] === '\\') i++; }
    else if (c === '{' || c === '[' || c === '(') depth++;
    else if (c === '}' || c === ']' || c === ')') depth--;
    else if (c === ',' && depth === 0) { parts.push(body.slice(from, i)); from = i + 1; }
  }
  parts.push(body.slice(from));
  return parts;
}

const stripComments = (s) => s.replace(/\/\*[\s\S]*?\*\//g, ' ').replace(/(^|[^:'"`])\/\/[^\n]*/g, '$1');

// (a) `const { a, b = 1, c: d, e = {}, ...rest } = pp` in any layout: nested `{}`/`[]` defaults and
// multi-line patterns included. Returns [{ key, line }] with the 0-based line of the `= pp`.
// The bound key is the property name (`c: d` counts `c`); a rest element `...x` counts nothing.
const DESTR_EQ_RE = new RegExp(`(?<![=!<>])=(?!=)\\s*${PPOBJ}(?![\\w$.\\[(])`, 'g');
function destructureReads(src, lineOf) {
  const out = [];
  let m;
  DESTR_EQ_RE.lastIndex = 0;
  while ((m = DESTR_EQ_RE.exec(src))) {
    let j = m.index - 1;
    while (j >= 0 && /\s/.test(src[j])) j--;
    if (src[j] !== '}') continue;
    let depth = 0, open = -1; // walk back to the matching `{` (naive on strings: patterns rarely hold braces in strings)
    for (let i = j; i >= 0; i--) {
      if (src[i] === '}') depth++;
      else if (src[i] === '{' && --depth === 0) { open = i; break; }
    }
    if (open < 0) continue;
    const body = stripComments(src.slice(open + 1, j));
    for (const part of splitTopLevel(body)) {
      const p = part.trim();
      if (!p || p.startsWith('...')) continue;
      const km = new RegExp(`^(?:(${ID})|(['"])(${ID})\\2)\\s*(?::|=|$)`).exec(p);
      if (km) out.push({ key: km[1] || km[3], line: lineOf(m.index) });
    }
  }
  return out;
}

// (b) computed reads `pp[q]`. `q` counts as reading key k ONLY when q is bound in this same kernel by
// iterating a list of string literals that contains k: `for (const q of ['a','b'])`,
// `const QS = ['a','b']; QS.forEach((q) => pp[q])`, `.map(q => pp[q])`, `.reduce((acc, q) => ...)`,
// or a property list `dim.questions.reduce((acc, q) => pp[q])` over every `questions: ['a','b']` in the
// file. ANYTHING ELSE counts NOTHING: never "all inputs read". A blanket rule (any computed access
// reads every declared input) would hide real DECLARED-NOT-READ findings, which is the gate's job.
const STRING_LIT_RE = /^(['"`])([^'"`\\$]*)\1$/;
function stringArrayAt(src, at) { // src[at] === '[' ; Set of the literals, or null if any entry is not a plain string literal
  const end = matchingClose(src, at);
  if (end < 0) return null;
  const keys = new Set();
  for (const part of splitTopLevel(stripComments(src.slice(at + 1, end)))) {
    const p = part.trim();
    if (!p) continue;
    const sm = STRING_LIT_RE.exec(p);
    if (!sm) return null;
    keys.add(sm[2]);
  }
  return keys;
}
// Keys of the list a receiver path names (`NAME` -> `const NAME = [..]`; `x.NAME` -> every `NAME: [..]`).
function listByName(src, name) {
  const n = name.replace(/\$/g, '\\$');
  const union = new Set();
  let found = false, m;
  const decl = new RegExp(`\\b(?:const|let|var)\\s+${n}\\s*=\\s*\\[`, 'g');
  const prop = new RegExp(`(?<![\\w$.])${n}\\s*:\\s*\\[`, 'g');
  for (const re of [decl, prop]) {
    while ((m = re.exec(src))) {
      const set = stringArrayAt(src, m.index + m[0].length - 1);
      if (set === null) return null; // one non-literal list under that name: do not guess
      for (const k of set) union.add(k);
      found = true;
    }
  }
  return found ? union : null;
}
const ELEM_PARAM_INDEX = { forEach: 0, map: 0, filter: 0, some: 0, every: 0, flatMap: 0, find: 0, reduce: 1 };
function computedReadKeys(src, lineOf) {
  const out = [];
  const idents = new Set();
  const useRe = new RegExp(`\\b${PPOBJ}\\[\\s*(${ID})\\s*\\]`, 'g');
  let m;
  while ((m = useRe.exec(src))) idents.add(m[1]);
  for (const q of idents) {
    const qe = q.replace(/\$/g, '\\$');
    const lists = []; // one entry per binding found; null = unresolvable
    const resolve = (at, recvStart) => { // at = index just after the receiver expression
      const text = src.slice(recvStart, at).trim();
      if (text.startsWith('[')) return stringArrayAt(src, src.indexOf('[', recvStart));
      const path = /^[\w$.]+$/.test(text) ? text.split('.').pop() : null;
      return path ? listByName(src, path) : null;
    };
    // for (const q of <recv>)
    const forRe = new RegExp(`\\bfor\\s*\\(\\s*(?:const|let|var)\\s+${qe}\\s+of\\s+`, 'g');
    while ((m = forRe.exec(src))) {
      const s = m.index + m[0].length;
      const e = src[s] === '[' ? matchingClose(src, s) + 1 : s + (/^[\w$.]*/.exec(src.slice(s))[0].length);
      lists.push(e > s ? resolve(e, s) : null);
    }
    // <recv>.method(callback with q in the element position)
    const cbRe = new RegExp(`\\.(${Object.keys(ELEM_PARAM_INDEX).join('|')})\\(\\s*(?:async\\s*)?(?:function\\s*\\w*\\s*)?(?:\\(([^)]*)\\)|(${ID}))\\s*(?:=>|\\{)`, 'g');
    while ((m = cbRe.exec(src))) {
      const params = (m[2] !== undefined ? m[2] : m[3]).split(',').map((p) => p.trim().replace(/\s*=.*$/, ''));
      if (params[ELEM_PARAM_INDEX[m[1]]] !== q) continue;
      // receiver: the `[...]` literal or the identifier path directly before `.method(`
      let e = m.index, s;
      if (src[e - 1] === ']') {
        let depth = 0; s = -1;
        for (let i = e - 1; i >= 0; i--) { if (src[i] === ']') depth++; else if (src[i] === '[' && --depth === 0) { s = i; break; } }
      } else {
        s = e; while (s > 0 && /[\w$.]/.test(src[s - 1])) s--;
      }
      lists.push(s >= 0 && s < e ? resolve(e, s) : null);
    }
    if (!lists.length || lists.some((l) => l === null)) continue; // unbound or unresolvable: counts nothing
    useRe.lastIndex = 0;
    let u;
    while ((u = useRe.exec(src))) if (u[1] === q) for (const l of lists) for (const k of l) out.push({ key: k, line: lineOf(u.index) });
  }
  return out;
}

function localUsedAfter(lines, declLine, local) {
  const re = new RegExp(`\\b${local}\\b`);
  for (let j = declLine + 1; j < lines.length; j++) if (re.test(lines[j])) return true;
  return false;
}

// KERNEL-INPUT-USAGE-PRIVATE-PROFILE-1 (2026-12-03). A kernel that declares a section 25
// `private_input_profile` (SPEC.md section 25, `ocg-private-input@1`) takes its PRIVATE WITNESS as
// buildArtifact's first argument (art-809: `buildArtifact(raw, ...)`, `const r = raw || {}`, then
// `r.reserves`, `r.outstanding_salt`, ...), and its compute() is a decoy that never reads the
// witness. For those kernels ONLY, `<witness>.<key>` / `<witness>['<key>']` / `{ key } = <witness>`
// inside buildArtifact count as reads of a DECLARED key (they only ever clear DECLARED-NOT-READ:
// they add no READ-NOT-USED / READ-NOT-DECLARED finding). Every other kernel is untouched.
const PRIVATE_PROFILE_RE = /\bprivate_input_profile\s*:/;
export function isPrivateProfileKernel(src) {
  return PRIVATE_PROFILE_RE.test(src);
}

// Body text of `function buildArtifact(...) { ... }` plus its first parameter name, or null.
function buildArtifactOf(src) {
  const m = new RegExp(`function\\s+buildArtifact\\s*\\(\\s*(${ID})`).exec(src);
  if (!m) return null;
  const open = src.indexOf('{', src.indexOf(')', m.index));
  if (open < 0) return null;
  let depth = 0, end = src.length;
  for (let i = open; i < src.length; i++) {
    if (src[i] === '{') depth++;
    else if (src[i] === '}' && --depth === 0) { end = i + 1; break; }
  }
  return { param: m[1], body: src.slice(open, end) };
}

// Keys read off the witness inside buildArtifact (the parameter and its direct `const x = param`
// aliases, optionally `|| {}` / `?? {}`).
function witnessReadKeys(src) {
  const ba = buildArtifactOf(src);
  const keys = new Set();
  if (!ba) return keys;
  const names = new Set([ba.param]);
  const aliasRe = new RegExp(`\\b(?:const|let)\\s+(${ID})\\s*=\\s*${ba.param}\\b\\s*(?:(?:\\|\\||\\?\\?)\\s*\\{\\s*\\})?\\s*[;\\n]`, 'g');
  let m;
  while ((m = aliasRe.exec(ba.body))) names.add(m[1]);
  for (const n of names) {
    const obj = n.replace(/\$/g, '\\$');
    const member = new RegExp(`\\b${obj}\\.(${ID})`, 'g');
    const bracket = new RegExp(`\\b${obj}\\[(['"])(${ID})\\1\\]`, 'g');
    const destr = new RegExp(`\\{([^{}]+)\\}\\s*=\\s*${obj}\\b`, 'g');
    while ((m = member.exec(ba.body))) keys.add(m[1]);
    while ((m = bracket.exec(ba.body))) keys.add(m[2]);
    while ((m = destr.exec(ba.body))) {
      for (const part of m[1].split(',')) {
        const km = new RegExp(`^\\s*(?:(${ID})\\s*:\\s*)?(${ID})\\s*(?:=[^,]*)?$`).exec(part);
        if (km) keys.add(km[1] || km[2]);
      }
    }
  }
  return keys;
}

// Pure kernel half of the scan (exported for the self-test): given one kernel's source and its
// manifest's declared input keys, return { read: Set, unusedBound: Set, neverRead: Set, notDeclared: Set }.
export function classifyKernel(src, declared) {
  const { lines, reads, computed } = readKeysOf(src);
  const neverRead = [], unusedBound = [], notDeclared = [];
  for (const [key, e] of reads) {
    if (!declared.includes(key)) { notDeclared.push(key); continue; }
    if (e.bound !== null && !localUsedAfter(lines, e.declLine, e.bound)) unusedBound.push(key);
  }
  const witness = isPrivateProfileKernel(src) ? witnessReadKeys(src) : new Set();
  for (const d of declared) if (!reads.has(d) && !witness.has(d) && !computed.has(d)) neverRead.push(d);
  const read = new Set(reads.keys());
  for (const k of witness) if (declared.includes(k)) read.add(k);
  for (const k of computed) if (declared.includes(k)) read.add(k);
  return { read, unusedBound, neverRead, notDeclared };
}

// Pure whole scan (exported for the self-test): root must contain chaingraph/kernels and
// manifests. Deterministic order: kernels by stem, codes in CODES order, keys sorted.
export function scanRepo(root) {
  const kdir = join(root, 'chaingraph', 'kernels');
  const mdir = join(root, 'manifests');
  const findings = [];
  let kernelsScanned = 0;
  const stems = existsSync(kdir)
    ? readdirSync(kdir).filter((n) => /^art-.*\.kernel\.mjs$/.test(n)).map((n) => n.replace(/\.kernel\.mjs$/, '')).sort()
    : [];
  for (const stem of stems) {
    const mpath = join(mdir, `${stem}.manifest.json`);
    if (!existsSync(mpath)) continue; // "that has a manifest" — the row's scope rule
    let manifest;
    try { manifest = JSON.parse(readFileSync(mpath, 'utf8')); } catch { continue; } // unparseable manifest: not this gate's class
    const toolId = typeof manifest.tool_id === 'string' && manifest.tool_id ? manifest.tool_id : stem;
    const declared = Object.keys((manifest.input_schema && manifest.input_schema.properties) || {});
    let src;
    try { src = readFileSync(join(kdir, `${stem}.kernel.mjs`), 'utf8'); } catch { continue; }
    kernelsScanned++;
    const { neverRead, unusedBound, notDeclared } = classifyKernel(src, declared);
    for (const k of neverRead.sort()) findings.push({ tool_id: toolId, code: 'DECLARED-NOT-READ', key: k });
    for (const k of unusedBound.sort()) findings.push({ tool_id: toolId, code: 'READ-NOT-USED', key: k });
    for (const k of notDeclared.sort()) findings.push({ tool_id: toolId, code: 'READ-NOT-DECLARED', key: k });
  }
  const counts = Object.fromEntries(CODES.map((c) => [c, 0]));
  for (const f of findings) counts[f.code]++;
  return { findings, counts, kernels_scanned: kernelsScanned };
}

// Pure ratchet diff (exported for the self-test): accepted is the baseline's `accepted` strings.
// baselined findings keep the scan order and carry baseline_index (-1 for new); `healed` lists
// accepted strings with no live finding (prune material — never added to, only removed).
export const keyOf = (f) => `${f.tool_id} ${f.code} ${f.key}`;
export function diffBaseline(findings, accepted) {
  const idx = new Map(accepted.map((s, i) => [s, i]));
  const seen = new Set(findings.map(keyOf));
  const baselined = [], fresh = [];
  for (const f of findings) {
    const k = keyOf(f);
    if (idx.has(k)) baselined.push({ ...f, baselined: true, baseline_index: idx.get(k) });
    else fresh.push({ ...f, baselined: false, baseline_index: -1 });
  }
  const healed = accepted.filter((s) => !seen.has(s));
  return { new: fresh, baselined, healed };
}

// Context (exported for the self-test): no context is advisory. MAIN-ONLY-PATHS-GATE-1 removed the
// CI pull_request arm (env.GITHUB_ACTIONS === 'true' && GITHUB_EVENT_NAME === 'pull_request'), so
// the gate blocks on pull_request, main, merge_group and locally alike.
export function advisoryContext(_env) {
  return false;
}

function repoHead() {
  try { return execSync('git rev-parse --short HEAD', { cwd: REPO, encoding: 'utf8', env: gitEnv() }).trim(); }
  catch { return 'unknown'; }
}

function printReport(scan, diff, advisory) {
  for (const f of scan.findings) {
    const k = keyOf(f);
    const tag = diff.baselined.some((b) => keyOf(b) === k) ? ' [baselined]' : ' [NEW]';
    console.log(`${k}${tag}`);
  }
  console.log(`DECLARED-NOT-READ ${scan.counts['DECLARED-NOT-READ']} / READ-NOT-USED ${scan.counts['READ-NOT-USED']} / READ-NOT-DECLARED ${scan.counts['READ-NOT-DECLARED']}  (kernels=${scan.kernels_scanned}, head=${repoHead()})`);
}

function jsonDoc(scan, diff, advisory) {
  return {
    context: advisory ? 'pull_request-advisory' : 'blocking',
    counts: scan.counts,
    kernels_scanned: scan.kernels_scanned,
    head: repoHead(),
    findings: scan.findings.map((f) => {
      const d = diff.baselined.find((b) => keyOf(b) === keyOf(f));
      return { ...f, baselined: Boolean(d), baseline_index: d ? d.baseline_index : -1 };
    }),
    new: diff.new.map(keyOf),
    healed: diff.healed,
  };
}

function main() {
  const argv = process.argv.slice(2);
  const json = argv.includes('--json');
  const advisory = advisoryContext(process.env);

  if (argv.includes('--init')) {
    if (existsSync(BASELINE_PATH)) {
      console.error(`REFUSED --init: ${BASELINE_PATH} already exists. --init ran exactly ONCE (KERNEL-INPUT-USAGE-CHECK-1); healing is --prune's job, and a deliberate reviewed re-pin is a human row of its own.`);
      process.exit(2);
    }
    const scan = scanRepo(REPO);
    const doc = {
      accepted: scan.findings.map(keyOf).sort(),
      declared_not_read: scan.counts['DECLARED-NOT-READ'],
      read_not_used: scan.counts['READ-NOT-USED'],
      read_not_declared: scan.counts['READ-NOT-DECLARED'],
    };
    mkdirSync(dirname(BASELINE_PATH), { recursive: true });
    writeFileSync(BASELINE_PATH, JSON.stringify(doc, null, 2) + '\n');
    console.log(`--init wrote ${BASELINE_PATH}: ${doc.accepted.length} accepted findings`);
    console.log(`DECLARED-NOT-READ ${doc.declared_not_read} / READ-NOT-USED ${doc.read_not_used} / READ-NOT-DECLARED ${doc.read_not_declared}`);
    return;
  }

  const scan = scanRepo(REPO);
  let accepted = [];
  if (argv.includes('--prune')) {
    // Writer path: absent baseline is a legal first prune (writes the empty-ratchet document);
    // present-but-corrupt still hard-fails (never overwrite damage as if it were a first pin).
    const prior = readBaselineForUpdate(BASELINE_PATH, REQUIRED_BASELINE_KEYS, { label: BASELINE_LABEL, repinCommand: BASELINE_REPIN });
    accepted = prior ? prior.accepted.filter((s) => scan.findings.some((f) => keyOf(f) === s)) : [];
    const doc = {
      accepted: accepted.slice().sort(),
      declared_not_read: scan.counts['DECLARED-NOT-READ'],
      read_not_used: scan.counts['READ-NOT-USED'],
      read_not_declared: scan.counts['READ-NOT-DECLARED'],
    };
    mkdirSync(dirname(BASELINE_PATH), { recursive: true });
    writeFileSync(BASELINE_PATH, JSON.stringify(doc, null, 2) + '\n');
    const removed = prior ? prior.accepted.length - accepted.length : 0;
    console.log(`--prune wrote ${BASELINE_PATH}: ${accepted.length} accepted (removed ${removed} healed; never adds)`);
    console.log(`DECLARED-NOT-READ ${doc.declared_not_read} / READ-NOT-USED ${doc.read_not_used} / READ-NOT-DECLARED ${doc.read_not_declared}`);
    return;
  }

  // Gate path. Missing/corrupt baseline hard-fails through the shared loader (F-11: a missing
  // baseline is a disabled ratchet, never a green one).
  const baseline = loadRatchetBaselineOrExit(BASELINE_PATH, REQUIRED_BASELINE_KEYS, { label: BASELINE_LABEL, repinCommand: BASELINE_REPIN });
  accepted = baseline.accepted;
  const diff = diffBaseline(scan.findings, accepted);
  if (diff.healed.length && !json) {
    console.log(`HEALED ${diff.healed.length} baselined finding(s) no longer present — main-side regen may run --prune (never --init):`);
    for (const s of diff.healed) console.log(`  healed: ${s}`);
  }
  printReport(scan, diff, advisory);
  if (json) console.log(JSON.stringify(jsonDoc(scan, diff, advisory))); // the LAST { line on stdout; verdict lines may follow
  if (diff.new.length === 0) {
    console.log(`OK: no new input-usage findings against the baseline (${accepted.length} accepted)${advisory ? ' · context=pull_request' : ''}`);
    return;
  }
  console.error(`FAIL: ${diff.new.length} input-usage finding(s) not in the baseline (context=blocking). New findings are a red by design: fix the kernel (implement the input or remove the declaration), or — main-side only, after the fix — --prune the healed entries. --init will refuse: it ran exactly once.`);
  process.exit(1);
}

if (process.argv[1] && /check-kernel-input-usage\.mjs$/.test(process.argv[1].replace(/\\/g, '/'))) main();
