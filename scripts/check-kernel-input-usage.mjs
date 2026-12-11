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
// KERNEL-INPUT-USAGE-SCANNER-HOLES-1 (2026-12-05) closed four false-clear holes: D1 comments and string
// literals no longer count as reads (maskSource), D2 `= pp?.inputs` is not a destructure of pp, D4 a
// computed `pp[q]` counts only inside its own loop/callback, D6 `pp[q] = v`, `pp[q]++` and
// `delete pp[q]` are writes, not reads. D3, D5 and D7 stay documented limits.
// KERNEL-INPUT-USAGE-SCANNER-HOLES-2 (2026-12-05) closed five more: U2 whitespace/comment before `?.`,
// U3 braceless loop bodies end at their real statement end (ASI, `}`, nested if/else), U4 destructuring-
// assignment targets are writes, U5 write detection skips any whitespace, U6 a `/` after the `)` of an
// `if|while|for|with` head opens a regex literal.
//
// KERNEL-INPUT-USAGE-SCANNER-OWNGET-1 (2026-12-06) added a fifth read shape: `H(pp, 'key', ...)` where H is a
// same-kernel helper whose own body reads its 2nd parameter from its 1st (ownGet, readAmount, readEnum,
// optionalBool families); rules and limits at helperReads() below.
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
const BRACKET_RE = new RegExp(`\\bpp\\[(['\\"])(\\u0001+)\\1\\]`, 'g'); // run on the MASKED text; see maskSource
// KERNEL-INPUT-USAGE-SCANNER-HOLES-1 D2: `= pp?.inputs` is a read of pp.inputs, never of pp.<key>, so the
// RHS `pp` must not be followed by an optional chain (`?.`). `pp ?? {}` and plain `= pp` still read.
const DESTRUCTURE_RE = new RegExp(`\\{([^{}]+)\\}\\s*=\\s*${PPOBJ}(?![\\w$]|\\s*\\?\\.(?!\\d))`, 'g'); // HOLES-2 U2: whitespace/comment (blanked in the mask) before `?.` is still a chain
const CONST_BIND_RE = (key) => new RegExp(`\\bconst\\s+(${ID})\\s*=[^;\\n]*\\b(?:pp|policy_parameters)\\.${key}\\b`);
const FILL = '\u0001'; // placeholder for the contents of a string literal in the masked source

// KERNEL-INPUT-USAGE-SCANNER-HOLES-1 D1: comments and string contents are not code. One pass returns
// two same-length strings (offsets and line numbers identical to `src`):
//   clean  : comments blanked to spaces, string literals intact (for reading literal lists/keys)
//   masked : comments blanked AND the contents of '..', ".." and the literal parts of `..` replaced by
//            FILL, quotes kept (for locating code shapes: `pp[q]`, `= pp`, loops). The `${ ... }`
//            interpolations inside a template literal ARE code and are kept in both.
export function maskSource(src) {
  const clean = src.split('');
  const masked = src.split('');
  const blank = (i) => { if (src[i] !== '\n' && src[i] !== '\r') { clean[i] = ' '; masked[i] = ' '; } };
  const tmplStack = []; // one brace-depth counter per open `${`
  const template = (i) => { // src[i-1] is the opener (backtick or `}` closing an interpolation); returns the next index to scan
    for (; i < src.length; i++) {
      const c = src[i];
      if (c === '\\') { masked[i] = FILL; if (i + 1 < src.length) masked[i + 1] = FILL; i++; continue; }
      if (c === '`') return i + 1;
      if (c === '$' && src[i + 1] === '{') { tmplStack.push(1); return i + 2; }
      if (c !== '\n' && c !== '\r') masked[i] = FILL;
    }
    return i;
  };
  // A `/` opens a regex literal (whose quotes must not start a string) when the last significant code
  // token cannot end an operand: an operator/opener character, a keyword like `return`, or the start.
  // HOLES-2 U6: a `/` right after the `)` that closes an `if|while|for|with` head starts a statement, so it
  // opens a regex literal (`if (x) /re/.test(s)`); after any other `)` it stays division (`(a) / b`).
  // parens holds one flag per open `(` (was it a statement head?); wordAfterDot keeps `Symbol.for(x) / 2` division.
  const HEAD_WORDS = new Set(['if', 'while', 'for', 'with']);
  const parens = [];
  let closedHead = false, wordAfterDot = false;
  let prev = '', word = '', gap = false;
  const REGEX_AFTER_WORD = new Set(['return', 'typeof', 'case', 'in', 'of', 'delete', 'void', 'throw', 'new', 'else', 'do', 'yield', 'await']);
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (c === '/' && src[i + 1] === '/') { while (i < src.length && src[i] !== '\n') blank(i++); i--; }
    else if (c === '/' && src[i + 1] === '*') {
      let e = src.indexOf('*/', i + 2); e = e < 0 ? src.length : e + 2;
      for (; i < e; i++) blank(i);
      i--;
    } else if (c === '/' && (prev === '' || '(,=:[!&|?{};+-*%<>~^'.includes(prev) || (/[\w$]/.test(prev) && REGEX_AFTER_WORD.has(word)) || (prev === ')' && closedHead))) {
      let inClass = false, k = i + 1;
      for (; k < src.length && src[k] !== '\n'; k++) {
        if (src[k] === '\\') { masked[k] = FILL; k++; if (k < src.length && src[k] !== '\n') masked[k] = FILL; continue; }
        if (src[k] === '[') inClass = true; else if (src[k] === ']') inClass = false;
        else if (src[k] === '/' && !inClass) break;
        masked[k] = FILL;
      }
      i = k; prev = '/'; word = '';
      while (/[a-z]/.test(src[i + 1] || '')) i++; // flags
      prev = '1';
    } else if (c === '"' || c === "'") {
      for (i++; i < src.length && src[i] !== c && src[i] !== '\n'; i++) { if (src[i] === '\\') { masked[i] = FILL; i++; } if (i < src.length && src[i] !== '\n') masked[i] = FILL; }
      prev = c; word = '';
    } else if (c === '`') { i = template(i + 1) - 1; prev = c; word = ''; }
    else if (tmplStack.length && c === '{') { tmplStack[tmplStack.length - 1]++; prev = c; word = ''; }
    else if (tmplStack.length && c === '}' && --tmplStack[tmplStack.length - 1] === 0) { tmplStack.pop(); i = template(i + 1) - 1; prev = '`'; word = ''; }
    else if (/\s/.test(c)) gap = true;
    else {
      if (c === '(') parens.push(HEAD_WORDS.has(word) && !wordAfterDot);
      else if (c === ')') closedHead = parens.length ? parens.pop() : false;
      if (/[\w$]/.test(c)) {
        if (/[\w$]/.test(prev) && !gap) word += c; else { word = c; wordAfterDot = prev === '.'; }
      } else word = '';
      prev = c; gap = false;
    }
  }
  return { clean: clean.join(''), masked: masked.join('') };
}

// Reads of one kernel, keyed by input key:
//   { bound: localName | null, declLine: <0-based line of the binding>, inline: bool }
// `bound`/`declLine` name the FIRST (lowest-line) const binding; `bindings` lists EVERY const binding
// ({ local, declLine }); a plain read sets `inline`.
function readKeysOf(rawSrc) {
  const { clean, masked } = maskSource(rawSrc);
  const lines = rawSrc.split(/\r?\n/);          // identifier-recurrence (localUsedAfter) keeps the raw text
  const mlines = masked.split(/\r?\n/);         // every read shape below is located on the masked text
  const clines = clean.split(/\r?\n/);          // literal contents (bracket keys) come from the comment-free text
  const src = { clean, masked };
  const reads = new Map();
  const mark = (key, local, line) => {
    if (!KEYRE.test(key)) return;
    const e = reads.get(key) || { bound: null, declLine: -1, inline: false, bindings: [] };
    if (local !== null) {
      // KERNEL-INPUT-USAGE-SCANNER-FP-1: every const binding of the key is kept (the key is used when ANY
      // binding's local is used); `bound`/`declLine` still name the earliest one.
      e.bindings.push({ local, declLine: line });
      if (e.bound === null || line < e.declLine) { e.bound = local; e.declLine = line; }
    } else e.inline = true;
    reads.set(key, e);
  };
  mlines.forEach((l, i) => {
    let m;
    MEMBER_RE.lastIndex = 0;
    while ((m = MEMBER_RE.exec(l))) mark(m[1], CONST_BIND_RE(m[1]).test(l) ? CONST_BIND_RE(m[1]).exec(l)[1] : null, i);
    BRACKET_RE.lastIndex = 0;
    while ((m = BRACKET_RE.exec(l))) { // the key text lives in the comment-free line; the mask only proves the subscript is code
      const at = m.index + m[0].indexOf(m[1]) + 1;
      mark(clines[i].slice(at, at + m[2].length), null, i);
    }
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
  for (let i = 0; i < rawSrc.length; i++) if (rawSrc[i] === '\n') starts.push(i + 1);
  const lineOf = (off) => { let lo = 0, hi = starts.length - 1; while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (starts[mid] <= off) lo = mid; else hi = mid - 1; } return lo; };
  for (const r of destructureReads(src, lineOf)) mark(r.key, null, r.line);
  for (const r of helperReads(src, lineOf)) mark(r.key, null, r.line); // KERNEL-INPUT-USAGE-SCANNER-OWNGET-1: H(pp,'key') same-kernel helper reads
  const computed = new Set(computedReadKeys(src, lineOf).map((r) => r.key));
  return { lines, mlines, reads, computed };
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

// (a) `const { a, b = 1, c: d, e = {}, ...rest } = pp` in any layout: nested `{}`/`[]` defaults and
// multi-line patterns included. Returns [{ key, line }] with the 0-based line of the `= pp`.
// The bound key is the property name (`c: d` counts `c`); a rest element `...x` counts nothing.
// HOLES-1 D1/D2: `= pp` is located on the masked text (so a comment or string never counts) and the
// RHS may not be followed by `?.` (optional chain). The walk-back and the body come from the
// comment-free text, exactly as before (D3's string-brace walk-back is deliberately untouched).
const DESTR_EQ_RE = new RegExp(`(?<![=!<>])=(?!=)\\s*${PPOBJ}(?![\\w$.\\[(]|\\s*\\?\\.(?!\\d))`, 'g'); // HOLES-2 U2: `\s*` also spans a newline or a blanked comment
function destructureReads({ clean: src, masked }, lineOf) {
  const out = [];
  let m;
  DESTR_EQ_RE.lastIndex = 0;
  while ((m = DESTR_EQ_RE.exec(masked))) {
    let j = m.index - 1;
    while (j >= 0 && /\s/.test(src[j])) j--;
    if (src[j] !== '}') continue;
    let depth = 0, open = -1; // walk back to the matching `{` (naive on strings: patterns rarely hold braces in strings)
    for (let i = j; i >= 0; i--) {
      if (src[i] === '}') depth++;
      else if (src[i] === '{' && --depth === 0) { open = i; break; }
    }
    if (open < 0) continue;
    const body = src.slice(open + 1, j);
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
function stringArrayAt(src, at) { // src (comment-free text)[at] === '[' ; Set of the literals, or null if any entry is not a plain string literal
  const end = matchingClose(src, at);
  if (end < 0) return null;
  const keys = new Set();
  for (const part of splitTopLevel(src.slice(at + 1, end))) {
    const p = part.trim();
    if (!p) continue;
    const sm = STRING_LIT_RE.exec(p);
    if (!sm) return null;
    keys.add(sm[2]);
  }
  return keys;
}
// Keys of the list a receiver path names (`NAME` -> `const NAME = [..]`; `x.NAME` -> every `NAME: [..]`).
function listByName({ clean: src, masked }, name) { // declarations are located on the masked text, literals read from the clean text
  const n = name.replace(/\$/g, '\\$');
  const union = new Set();
  let found = false, m;
  const decl = new RegExp(`\\b(?:const|let|var)\\s+${n}\\s*=\\s*\\[`, 'g');
  const prop = new RegExp(`(?<![\\w$.])${n}\\s*:\\s*\\[`, 'g');
  for (const re of [decl, prop]) {
    while ((m = re.exec(masked))) {
      const set = stringArrayAt(src, m.index + m[0].length - 1);
      if (set === null) return null; // one non-literal list under that name: do not guess
      for (const k of set) union.add(k);
      found = true;
    }
  }
  return found ? union : null;
}
const ELEM_PARAM_INDEX = { forEach: 0, map: 0, filter: 0, some: 0, every: 0, flatMap: 0, find: 0, reduce: 1 };
// HOLES-1 D4: a binding of q counts a `pp[q]` only INSIDE that binding's scope (the for-of body, or the
// whole `.method( ... )` call); a use takes the INNERMOST enclosing binding of its q, and counts nothing
// when no binding encloses it or the innermost one is unresolvable. HOLES-1 D6: `pp[q] = v`,
// `pp[q]++`, `--pp[q]` and `delete pp[q]` write, they do not read (compound `+=` etc. read the old
// value first, so they still count). HOLES-1 D1: every location below is found on the masked text.
// HOLES-2 U3: statementEnd ends the statement at its `;`, at its own closing `}` of a block body, at an
// ASI newline (previous token cannot continue, next token cannot continue), and recurses through
// `if (..) S [else S]`, `for|while|with (..) S` and `do S while (..)` so a nested body that ends in `}`
// or has no `;` no longer over-runs into the statements after the loop.
const skipWs = (s, i) => { while (i < s.length && /\s/.test(s[i])) i++; return i; };
const prevSig = (s, i) => { let j = i - 1; while (j >= 0 && /\s/.test(s[j])) j--; return j; }; // index of the last non-space char before i
const CONT_PREV = new Set([...',+-*/%&|^<>=?:.!~([{']);
const CONT_NEXT = new Set([...'.?:,+-*/%&|^<>=)]}([`']);
function statementEnd(masked, from) { // end (exclusive) of the single statement starting at `from`
  const s = skipWs(masked, from);
  const kw = /^(if|for|while|with|do)(?![\w$])/.exec(masked.slice(s, s + 8));
  if (kw) {
    const w = kw[1];
    if (w === 'do') {
      const b = statementEnd(masked, s + 2);
      const k = skipWs(masked, b);
      if (/^while(?![\w$])/.test(masked.slice(k, k + 6))) {
        const p = masked.indexOf('(', k), c = p < 0 ? -1 : matchingClose(masked, p);
        if (c >= 0) { const e = skipWs(masked, c + 1); return masked[e] === ';' ? e + 1 : c + 1; }
      }
      return b;
    }
    let p = skipWs(masked, s + w.length);
    if (w === 'for' && /^await(?![\w$])/.test(masked.slice(p, p + 6))) p = skipWs(masked, p + 5);
    const c = masked[p] === '(' ? matchingClose(masked, p) : -1;
    if (c >= 0) {
      const e = statementEnd(masked, c + 1);
      if (w === 'if') {
        const k = skipWs(masked, e);
        if (/^else(?![\w$])/.test(masked.slice(k, k + 5))) return statementEnd(masked, k + 4);
      }
      return e;
    }
  }
  if (masked[s] === '{') { const c = matchingClose(masked, s); return c < 0 ? masked.length : c + 1; }
  let d = 0;
  for (let k = s; k < masked.length; k++) {
    const c = masked[k];
    if (c === '(' || c === '[' || c === '{') d++;
    else if (c === ')' || c === ']' || c === '}') { if (d === 0) return k; d--; }
    else if (c === ';' && d === 0) return k + 1;
    else if (c === '\n' && d === 0) {
      const p = prevSig(masked, k);
      if (p < s) continue; // nothing yet on this statement
      const n = skipWs(masked, k);
      if (n >= masked.length) return masked.length;
      const pc = masked[p], pp2 = masked.slice(p - 1, p + 1);
      const prevContinues = CONT_PREV.has(pc) && pp2 !== '++' && pp2 !== '--';
      const nextContinues = CONT_NEXT.has(masked[n]) || /^(?:else|catch|finally|in|of|instanceof)(?![\w$])/.test(masked.slice(n, n + 11));
      if (!prevContinues && !nextContinues) return k;
    }
  }
  return masked.length;
}

// HOLES-2 U4: is the `pp[q]` occupying masked[start, end) an assignment TARGET inside a destructuring
// pattern (`[pp[q]] = a`, `({a: pp[q]} = o)`, `for (pp[q] of xs)`)? Such a site writes, never reads. The element
// must sit in target position (after `[`, `,`, `:` or `...`; a `= default` after it is the default VALUE
// of that same target), and the outermost enclosing `[..]`/`{..}` must be followed by `=` or `of`/`in`.
function isDestructuringTarget(masked, start, end) {
  const ws = (i) => skipWs(masked, i);
  let a = start, b = end;
  // bare `for (pp[q] of|in xs)`
  { const p = prevSig(masked, a), n = ws(b);
    if (masked[p] === '(' && /^(?:of|in)(?![\w$])/.test(masked.slice(n, n + 3)) && /(?:^|[^\w$.])for\s*(?:await\s*)?$/.test(masked.slice(Math.max(0, p - 12), p))) return true; }
  for (let hops = 0; hops < 12; hops++) {
    const p = prevSig(masked, a);
    const pc = masked[p];
    const pc3 = masked.slice(p - 2, p + 1);
    if (!(pc === '[' || pc === ',' || pc === ':' || pc3 === '...')) return false;
    const n = ws(b);
    if (!(masked[n] === ',' || masked[n] === ']' || masked[n] === '}' || (masked[n] === '=' && masked[n + 1] !== '=' && masked[n + 1] !== '>'))) return false;
    // nearest enclosing `[` or `{` of the element (walk back over balanced groups)
    let d = 0, open = -1;
    for (let i = p; i >= 0; i--) {
      const c = masked[i];
      if (c === ')' || c === ']' || c === '}') d++;
      else if (c === '(' || c === '[' || c === '{') { if (d === 0) { open = i; break; } d--; }
    }
    if (open < 0 || masked[open] === '(') return false;
    if (masked[open] === '[' ) { const q = prevSig(masked, open); if (q >= 0 && /[\w$)\]]/.test(masked[q]) && !/(?:^|[^\w$])(?:return|typeof|in|of|case|delete|void|throw|new|else|do|yield|await)$/.test(masked.slice(Math.max(0, q - 7), q + 1))) return false; } // `x[..]` is a subscript, not a pattern
    const close = matchingClose(masked, open);
    if (close < 0) return false;
    const nx = ws(close + 1);
    if (masked[nx] === '=' && masked[nx + 1] !== '=' && masked[nx + 1] !== '>') return true;
    if (/^(?:of|in)(?![\w$])/.test(masked.slice(nx, nx + 3))) { const q = prevSig(masked, open); if (masked[q] === '(') return true; }
    a = open; b = close + 1;
  }
  return false;
}
const WRITE_AFTER_RE = /[ \t]*(?:\+\+|--)|\s*=(?![=>])/y;
function computedReadKeys(S, lineOf) {
  const { clean, masked } = S;
  const out = [];
  const useRe = new RegExp(`\\b${PPOBJ}\\[\\s*(${ID})\\s*\\]`, 'g');
  const uses = []; // { q, index } of every computed READ site
  let m;
  while ((m = useRe.exec(masked))) {
    // D6 + HOLES-2 U5: write / update / delete. Whitespace-skipping lookahead/lookbehind (no fixed window);
    // comments are already blanked to spaces in the mask. A `++`/`--` must share the line with its operand.
    const end = m.index + m[0].length;
    WRITE_AFTER_RE.lastIndex = end;
    const pb = prevSig(masked, m.index);
    const before = pb < 0 ? '' : masked.slice(Math.max(0, pb - 6), pb + 1);
    if (WRITE_AFTER_RE.test(masked) || /(?:(?:^|[^\w$.])delete|\+\+|--)$/.test(before)) continue;
    if (isDestructuringTarget(masked, m.index, end)) continue; // HOLES-2 U4: destructuring-assignment target
    uses.push({ q: m[1], index: m.index });
  }
  for (const q of new Set(uses.map((u) => u.q))) {
    const qe = q.replace(/\$/g, '\\$');
    const bindings = []; // one entry per binding found: { start, end, list } (list null = unresolvable)
    const resolve = (at, recvStart) => { // at = index just after the receiver expression
      const text = clean.slice(recvStart, at).trim();
      if (text.startsWith('[')) return stringArrayAt(clean, clean.indexOf('[', recvStart));
      const path = /^[\w$.]+$/.test(text) ? text.split('.').pop() : null;
      return path ? listByName(S, path) : null;
    };
    // for (const q of <recv>) body
    const forRe = new RegExp(`\\bfor\\s*\\(\\s*(?:const|let|var)\\s+${qe}\\s+of\\s+`, 'g');
    while ((m = forRe.exec(masked))) {
      const s = m.index + m[0].length;
      const e = masked[s] === '[' ? matchingClose(clean, s) + 1 : s + (/^[\w$.]*/.exec(masked.slice(s))[0].length);
      const head = matchingClose(masked, m.index + m[0].indexOf('('));
      let b = head + 1;
      while (b < masked.length && /\s/.test(masked[b])) b++;
      const end = head < 0 ? masked.length : masked[b] === '{' ? (matchingClose(masked, b) < 0 ? masked.length : matchingClose(masked, b) + 1) : statementEnd(masked, b);
      bindings.push({ start: head < 0 ? m.index : head + 1, end, list: e > s ? resolve(e, s) : null });
    }
    // <recv>.method(callback with q in the element position): scope = the whole call
    const cbRe = new RegExp(`\\.(${Object.keys(ELEM_PARAM_INDEX).join('|')})\\(\\s*(?:async\\s*)?(?:function\\s*\\w*\\s*)?(?:\\(([^)]*)\\)|(${ID}))\\s*(?:=>|\\{)`, 'g');
    while ((m = cbRe.exec(masked))) {
      const params = (m[2] !== undefined ? m[2] : m[3]).split(',').map((p) => p.trim().replace(/\s*=.*$/, ''));
      if (params[ELEM_PARAM_INDEX[m[1]]] !== q) continue;
      // receiver: the `[...]` literal or the identifier path directly before `.method(`
      let e = m.index, s;
      if (masked[e - 1] === ']') {
        let depth = 0; s = -1;
        for (let i = e - 1; i >= 0; i--) { if (masked[i] === ']') depth++; else if (masked[i] === '[' && --depth === 0) { s = i; break; } }
      } else {
        s = e; while (s > 0 && /[\w$.]/.test(masked[s - 1])) s--;
      }
      const call = matchingClose(masked, m.index + 1 + m[1].length);
      bindings.push({ start: m.index, end: call < 0 ? masked.length : call + 1, list: s >= 0 && s < e ? resolve(e, s) : null });
    }
    for (const u of uses) {
      if (u.q !== q) continue;
      let inner = null;
      for (const b of bindings) if (u.index >= b.start && u.index < b.end && (inner === null || b.end - b.start < inner.end - inner.start)) inner = b;
      if (inner === null || inner.list === null) continue; // unbound / out of scope / unresolvable: counts nothing
      for (const k of inner.list) out.push({ key: k, line: lineOf(u.index) });
    }
  }
  return out;
}

// ---- KERNEL-INPUT-USAGE-SCANNER-OWNGET-1 (2026-12-06): one more read shape, same-kernel helper reads.
// `H(pp, 'key', ...)` (or `policy_parameters`, single or double quotes) reads `key` when ALL hold:
//   - H is defined in THIS kernel (function declaration, or const/let/var bound to an arrow or function
//     expression); an imported, undefined, method-called (`x.H(..)`) or comment/string-only H gets nothing;
//   - the first argument is exactly pp / policy_parameters and the second is a plain string literal
//     (computed keys, template literals and any other first argument count nothing);
//   - H's own body provably reads its 2nd parameter from its 1st (static, per helper): `p1[p2]` (not as a
//     write target), `p1?.[p2]`, `Object.hasOwn(p1, p2)`, `p1.hasOwnProperty(p2)`, `hasOwnProperty.call(p1, p2)`,
//     `p2 in p1`, or a call `H2(p1, p2, ...)` to ANOTHER same-kernel helper already proven (fixpoint; a name
//     defined twice counts only when every definition proves). A helper that only logs or validates its
//     arguments is never credited. Reads are inline (like a destructure): they clear DECLARED-NOT-READ and can
//     add a READ-NOT-DECLARED for an undeclared key, never a READ-NOT-USED. Known limit: the proof does not
//     track reassignment of p1/p2 inside H.
const escId = (s) => s.replace(/\$/g, '\\$');
const paramNames = (text) => splitTopLevel(text).map((p) => { const t = p.trim().replace(/\s*=[\s\S]*$/, ''); return KEYRE.test(t) ? t : null; });
function helperDefs(masked) { // Map name -> [{ p1, p2, body }] over the masked text (comments/strings never define)
  const defs = new Map();
  const add = (name, params, body) => {
    const ps = paramNames(params);
    const d = { p1: ps[0] || null, p2: ps[1] || null, body };
    defs.set(name, [...(defs.get(name) || []), d]);
  };
  let m;
  const fnRe = new RegExp(`(?<![\\w$.])function\\s+(${ID})\\s*\\(`, 'g');
  while ((m = fnRe.exec(masked))) {
    const open = m.index + m[0].length - 1, close = matchingClose(masked, open);
    if (close < 0) continue;
    const b = skipWs(masked, close + 1);
    if (masked[b] !== '{') continue;
    const e = matchingClose(masked, b);
    if (e >= 0) add(m[1], masked.slice(open + 1, close), masked.slice(b, e + 1));
  }
  const varRe = new RegExp(`(?<![\\w$.])(?:const|let|var)\\s+(${ID})\\s*=\\s*(?:async\\s*)?(function(?![\\w$])\\s*(?:${ID})?\\s*)?\\(`, 'g');
  while ((m = varRe.exec(masked))) {
    const open = m.index + m[0].length - 1, close = matchingClose(masked, open);
    if (close < 0) continue;
    let b = skipWs(masked, close + 1);
    if (!m[2]) { // arrow: `=>` then a block or an expression
      if (masked.slice(b, b + 2) !== '=>') continue;
      b = skipWs(masked, b + 2);
      const e = masked[b] === '{' ? matchingClose(masked, b) + 1 : statementEnd(masked, b);
      if (e > b) add(m[1], masked.slice(open + 1, close), masked.slice(b, e));
    } else if (masked[b] === '{') {
      const e = matchingClose(masked, b);
      if (e >= 0) add(m[1], masked.slice(open + 1, close), masked.slice(b, e + 1));
    }
  }
  return defs;
}
function provenHelpers(defs) { // names every definition of which reads its 2nd parameter from its 1st
  const proven = new Set();
  const reads = (d, delegates) => {
    if (!d.p1 || !d.p2 || d.p1 === d.p2) return false;
    const a = escId(d.p1), b = escId(d.p2);
    const pats = [
      `(?<![\\w$.])${a}\\s*(?:\\?\\.)?\\[\\s*${b}\\s*\\](?!\\s*=(?![=>]))`,
      `(?<![\\w$.])Object\\s*\\.\\s*hasOwn\\s*\\(\\s*${a}\\s*,\\s*${b}\\s*[,)]`,
      `(?<![\\w$.])${a}\\s*\\.\\s*hasOwnProperty\\s*\\(\\s*${b}\\s*[,)]`,
      `(?<![\\w$])hasOwnProperty\\s*\\.\\s*call\\s*\\(\\s*${a}\\s*,\\s*${b}\\s*[,)]`,
      `(?<![\\w$.])${b}\\s+in\\s+${a}(?![\\w$])`,
      ...delegates.map((n) => `(?<![\\w$.])${escId(n)}\\s*\\(\\s*${a}\\s*,\\s*${b}\\s*[,)]`),
    ];
    return pats.some((p) => new RegExp(p).test(d.body));
  };
  for (let changed = true; changed;) {
    changed = false;
    for (const [name, list] of defs) {
      if (proven.has(name)) continue;
      const delegates = [...proven].filter((n) => n !== name);
      if (list.every((d) => reads(d, delegates))) { proven.add(name); changed = true; }
    }
  }
  return proven;
}
// Returns [{ key, line }] for every `H(pp, 'key'...)` call of a proven same-kernel helper H.
function helperReads({ clean, masked }, lineOf) {
  const out = [];
  const proven = provenHelpers(helperDefs(masked));
  for (const name of proven) {
    const re = new RegExp(`((?<![\\w$.])${escId(name)}\\s*\\(\\s*${PPOBJ}\\s*,\\s*)(['"])(\\u0001+)\\2\\s*[,)]`, 'g');
    let m;
    while ((m = re.exec(masked))) {
      const at = m.index + m[1].length + 1; // the literal's first character; the key text lives in the comment-free source
      out.push({ key: clean.slice(at, at + m[3].length), line: lineOf(m.index) });
    }
  }
  return out;
}

function localUsedAfter(lines, declLine, local) {
  const re = new RegExp(`\\b${local}\\b`);
  for (let j = declLine + 1; j < lines.length; j++) if (re.test(lines[j])) return true;
  return false;
}

// KERNEL-INPUT-USAGE-SCANNER-FP-1: the local also counts as used when it recurs on its OWN declaration
// line after the declaration itself (`const t = f(pp.k); return t ...`). Property positions (`pp.k`,
// `o.t`) are not uses of the local, and the scan is on the masked line (no comments / strings).
function localRecursOnDeclLine(mline, local) {
  const re = new RegExp(`(?<![.\\w$])${local.replace(/\$/g, '\\$')}(?![\\w$])`, 'g');
  return (mline.match(re) || []).length >= 2;
}

// A key's read is USED when ANY of its const bindings has its local recur (later line, or same line
// after the declaration).
function bindingUsed(lines, mlines, b) {
  return localUsedAfter(lines, b.declLine, b.local) || localRecursOnDeclLine(mlines[b.declLine] || '', b.local);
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
  const { lines, mlines, reads, computed } = readKeysOf(src);
  const neverRead = [], unusedBound = [], notDeclared = [];
  for (const [key, e] of reads) {
    if (!declared.includes(key)) { notDeclared.push(key); continue; }
    if (e.bindings.length > 0 && !e.bindings.some((b) => bindingUsed(lines, mlines, b))) unusedBound.push(key);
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
