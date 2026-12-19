#!/usr/bin/env node
// check-kernel-input-usage.selftest.mjs — RED/GREEN mutation control for KERNEL-INPUT-USAGE-CHECK-1.
//
// SO #40(b): a gate proves RED before GREEN. Everything here drives the SHIPPED functions and the
// SHIPPED CLI from ./check-kernel-input-usage.mjs — never a restatement of their logic (SO #34).
//
// Layers:
//   1. FIXTURE SCAN — four fixture kernels + manifests (one per surviving finding code, one clean
//      exercising all four read shapes) plus two registers, copied into a temp root and scanned
//      through scanRepo(): each surviving code fires exactly once, on exactly its fixture, and the
//      clean kernel/register yield nothing. Registers are no longer scanned: REGISTER-EMPTY-INPUTS
//      was retired by INPUT-USAGE-REGISTER-CLASS-1 (2026-10-01) — a register's `declared_inputs`
//      are upstream graph edges (gen-euc-register.mjs:211 `node.consumes ?? []`), never schema
//      inputs, so the art-9005 empty-inputs register (declared_inputs: [], manifest with
//      properties) is the standing control that it fires NOTHING.
//   2. RATCHET MECHANICS — diffBaseline() accepts/shields/heals; the CLI --init pins (and refuses a
//      second pin), the plain run fails a NEW finding and shields a baselined one, --prune removes
//      healed entries and never adds, --json parses with per-finding baselined flags, and a missing
//      baseline hard-fails (F-11: a deleted baseline is a disabled ratchet, never a green one).
//   3. REAL-KERNEL REPRODUCTION — the art-224 shape must reproduce on the real kernel in THIS
//      checkout: `art-224-fha-mip-eligibility READ-NOT-USED loan_purpose`. If it is absent because
//      ART224-DECLARED-UNUSED-INPUT-1 landed (kernel fixed), the absence itself is asserted
//      (loan_purpose must then be either unread or read-into-a-used-local) and the pass is printed
//      as HEALED-ABSENCE. Any other absence is a failure.
//
// Exit 0 = all controls green; exit 1 = any control red (named on its own line).

import { spawnSync } from 'node:child_process';
import { cpSync, mkdtempSync, readFileSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { scanRepo, diffBaseline, classifyKernel, keyOf, advisoryContext, REPO, BASELINE_PATH } from './check-kernel-input-usage.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const FIXTURES = join(HERE, 'fixtures', 'kernel-input-usage');
const CHECKER = join(HERE, 'check-kernel-input-usage.mjs');

const failures = [];
const check = (name, ok, detail) => {
  console.log(`${ok ? '  ok ' : '  RED '} ${name}${detail ? `  -- ${detail}` : ''}`);
  if (!ok) failures.push(name);
};

// ---------------------------------------------------------------- build the temp fixture root
const root = mkdtempSync(join(tmpdir(), 'kiu-selftest-'));
cpSync(FIXTURES, root, { recursive: true });

const FINDING_KEYS = [
  'art-9001-declared-not-read DECLARED-NOT-READ unused_threshold',
  'art-9002-read-not-used READ-NOT-USED notice_text',
  'art-9003-read-not-declared READ-NOT-DECLARED rush_processing',
];

try {
  // ---------------------------------------------------------------- layer 1: fixture scan
  console.log('layer 1 — fixture scan (one finding per code, clean yields nothing)');
  const scan = scanRepo(root);
  const keys = scan.findings.map(keyOf);
  for (const k of FINDING_KEYS) check(`fixture fires: ${k}`, keys.includes(k));
  check('no finding besides the three fixtures', keys.length === FINDING_KEYS.length, `got ${JSON.stringify(keys)}`);
  check('retired class fires nothing: art-9005 register (declared_inputs: [], manifest with properties) yields NO REGISTER-EMPTY-INPUTS finding',
    !keys.some((k) => k.includes('REGISTER-EMPTY-INPUTS')), `got ${JSON.stringify(keys.filter((k) => k.includes('REGISTER-EMPTY-INPUTS')))}`);
  check('clean kernel yields nothing', !keys.some((k) => k.startsWith('art-9004-clean')));
  check('clean register yields nothing', !keys.some((k) => k.startsWith('art-9004-clean')));
  check('counts exact', JSON.stringify(scan.counts) === JSON.stringify({
    'DECLARED-NOT-READ': 1, 'READ-NOT-USED': 1, 'READ-NOT-DECLARED': 1,
  }), JSON.stringify(scan.counts));
  check('scanned 4 kernels', scan.kernels_scanned === 4,
    `kernels=${scan.kernels_scanned}`);

  // The clean fixture names all four read shapes — assert each shape was actually read (if a
  // shape regex broke, its key would fall into DECLARED-NOT-READ and the count assert above
  // would already be red; this names WHICH shape broke).
  const cleanSrc = readFileSync(join(root, 'chaingraph', 'kernels', 'art-9004-clean.kernel.mjs'), 'utf8');
  const cleanDeclared = ['amount_cents', 'risk_tier', 'region_code', 'channel'];
  const clean = classifyKernel(cleanSrc, cleanDeclared);
  check('shape 1 read (pp.<key>)', clean.read.has('amount_cents'));
  check('shape 2 read (policy_parameters.<key>)', clean.read.has('risk_tier'));
  check("shape 3 read (pp['<key>'])", clean.read.has('region_code'));
  check('shape 4 read ({ <key> } = pp)', clean.read.has('channel'));
  check('clean kernel has zero unused-bound reads', clean.unusedBound.length === 0, JSON.stringify(clean.unusedBound));

  // ---------------------------------------------------------------- layer 1a: every binding of a key counts
  // KERNEL-INPUT-USAGE-SCANNER-FP-1. Inline sources through the SHIPPED classifyKernel(). The art-839
  // shape: a same-line echo local (`const t = ...; return t ...`) is the earliest binding, a later
  // `const tol = ...` is the genuinely used one.
  console.log('layer 1a — every binding of a key is considered; same-line recurrence after the declaration counts');
  const bindSrc = (body) => `export function compute(pp) {\n${body}\n}\n`;
  const ub = (body, declared) => JSON.stringify(classifyKernel(bindSrc(body), declared).unusedBound);
  check('(a) GREEN: early same-line echo binding + later used binding (art-839 shape) is not flagged',
    ub("  const shell = {\n    k: (() => { const t = toInt(pp.k); return t === null ? null : Number(t); })(),\n  };\n  const tol = toInt(pp.k);\n  return tol > 1n ? shell : null;", ['k']) === '[]');
  check('(a) GREEN: same-line recurrence alone (`const t = f(pp.k); return t;`) counts as used',
    ub('  const t = f(pp.k); return t;', ['k']) === '[]');
  check('(a) GREEN: early dead binding + later used binding is not flagged',
    ub('  const a = f(pp.k);\n  const b = f(pp.k);\n  return b;', ['k']) === '[]');
  check('(b) RED: a genuinely unused const read is still flagged',
    ub('  const notice = pp.k;\n  return 1;', ['k']) === '["k"]');
  check('(c) RED: art-224 dead-read shape (single binding, never recurs) is still flagged',
    ub('  const notice_text = String(pp.k || "");\n  return { ok: true };', ['k']) === '["k"]');
  check('(b) RED: every binding dead (two bindings, neither recurs) is still flagged',
    ub('  const a = pp.k;\n  const b = pp.k;\n  return 1;', ['k']) === '["k"]');
  check('(b) RED: the key name after `pp.` on the declaration line is not a recurrence (`const k = pp.k;`)',
    ub('  const k = pp.k;\n  return 1;', ['k']) === '["k"]');

  // ---------------------------------------------------------------- layer 1b: section 25 private profile
  // KERNEL-INPUT-USAGE-PRIVATE-PROFILE-1. Inline sources through the SHIPPED classifyKernel().
  console.log('layer 1b — section 25 private-profile kernels count buildArtifact witness reads');
  const privSrc = (readLines, profile = true) => [
    'export const meta = {',
    "  tool_id: 'art-9100-private-fixture',",
    profile ? "  private_input_profile: 'ocg-private-input@1'," : '',
    '};',
    'export function compute(pp) { return { unit: pp.unit ?? null }; }',
    'export async function buildArtifact(raw, { now } = {}) {',
    '  const r = raw || {};',
    ...readLines,
    '  return { r, now };',
    '}',
    '',
  ].join('\n');
  const privDeclared = ['unit', 'reserves', 'outstanding', 'salt_a'];
  // GREEN control: art-809 shape (witness keys read only in buildArtifact via the alias and the param).
  const green = classifyKernel(privSrc(['  const a = r.reserves; const b = r.outstanding;', "  const s = raw['salt_a'];", '  return [a, b, s];']), privDeclared);
  check('GREEN: private-profile kernel, witness keys read only in buildArtifact -> no DECLARED-NOT-READ',
    green.neverRead.length === 0, JSON.stringify(green.neverRead));
  // RED control: a key read in neither compute() nor buildArtifact still reports.
  const red = classifyKernel(privSrc(['  const a = r.reserves; const b = r.outstanding;', '  return [a, b];']), privDeclared);
  check('RED: private-profile kernel, salt_a read nowhere -> still DECLARED-NOT-READ salt_a',
    JSON.stringify(red.neverRead) === JSON.stringify(['salt_a']), JSON.stringify(red.neverRead));
  // Scope control: the SAME buildArtifact reads in a kernel WITHOUT the profile change nothing.
  const plain = classifyKernel(privSrc(['  const a = r.reserves; const b = r.outstanding;', "  const s = raw['salt_a'];", '  return [a, b, s];'], false), privDeclared);
  check('SCOPE: no private_input_profile -> witness reads NOT counted (reserves, outstanding, salt_a stay DECLARED-NOT-READ)',
    JSON.stringify(plain.neverRead) === JSON.stringify(['reserves', 'outstanding', 'salt_a']), JSON.stringify(plain.neverRead));
  // Reads outside buildArtifact do not count, and undeclared witness keys add no finding.
  const outside = classifyKernel(privSrc(['  return 1;']) + 'function helper(r) { return r.salt_a; }\n', privDeclared);
  check('SCOPE: a read outside buildArtifact does not count', outside.neverRead.includes('salt_a'), JSON.stringify(outside.neverRead));
  const extra = classifyKernel(privSrc(['  const z = r.not_in_schema; return z;']), privDeclared);
  check('SCOPE: undeclared witness key adds no READ-NOT-DECLARED', extra.notDeclared.length === 0, JSON.stringify(extra.notDeclared));

  // ---------------------------------------------------------------- layer 1c: defaults + computed reads
  // KERNEL-INPUT-USAGE-SCANNER-DEFAULTS-COMPUTED-1. Inline sources through the SHIPPED classifyKernel().
  console.log('layer 1c — destructure-with-defaults and literal-list computed reads (red-proofs)');
  const nr = (src, declared) => JSON.stringify(classifyKernel(src, declared).neverRead);
  // (i) destructure with defaults: multi-line, nested {} / [] defaults, rename, rest.
  const dsSrc = [
    'export function compute(pp) {',
    '  const {',
    '    card = {}, ids = [], max_age_s = 3600,',
    '    // comment, with a comma',
    '    renamed_key: local = { a: 1, b: [2, 3] }, ...others',
    '  } = pp;',
    '  return { card, ids, max_age_s, local, others };',
    '}',
  ].join('\n');
  check('(i) GREEN: destructure with defaults (nested, multi-line, rename) clears DECLARED-NOT-READ',
    nr(dsSrc, ['card', 'ids', 'max_age_s', 'renamed_key']) === '[]', nr(dsSrc, ['card', 'ids', 'max_age_s', 'renamed_key']));
  check('(i) single-line `const { card = {}, d = [] } = pp` clears',
    nr('const { card = {}, d = [] } = pp;\nuse(card, d);', ['card', 'd']) === '[]');
  // (iii) RED: a declared key not in the destructure still fires; rest elements and the local name of a rename count nothing.
  check('(iii) RED: declared key absent from the destructure still DECLARED-NOT-READ',
    nr(dsSrc, ['card', 'missing_key']) === '["missing_key"]', nr(dsSrc, ['card', 'missing_key']));
  check('(iii) RED: rename counts the property key, not the local name; rest `...others` counts nothing',
    nr(dsSrc, ['local', 'others']) === '["local","others"]', nr(dsSrc, ['local', 'others']));
  check('(iii) RED: `{ a = 1 } = other` (not pp) reads nothing',
    nr('const { a = 1 } = other;\nuse(a);', ['a']) === '["a"]');
  // (ii) computed read over a literal list.
  const forSrc = "export function compute(pp) {\n  let n = 0;\n  for (const q of ['q1', 'q2']) n += pp[q] ? 1 : 0;\n  return n;\n}\n";
  check('(ii) GREEN: for (const q of [literal list]) { pp[q] } clears the listed keys', nr(forSrc, ['q1', 'q2']) === '[]', nr(forSrc, ['q1', 'q2']));
  const constSrc = "const QS = ['q1', 'q2'];\nexport function compute(pp) {\n  return QS.map((q) => pp[q]).length + QS.forEach(q => pp[q]);\n}\n";
  check('(ii) GREEN: const QS = [..]; QS.map((q) => pp[q]) / QS.forEach(q => pp[q]) clears', nr(constSrc, ['q1', 'q2']) === '[]', nr(constSrc, ['q1', 'q2']));
  const dimSrc = "const DIMS = [{ questions: ['q1', 'q2'] }, { questions: ['q3'] }];\nexport function compute(pp) {\n  return DIMS.map(d => d.questions.reduce(\n    (acc, q) => acc + (pp[q] ?? 0),\n    0));\n}\n";
  check('(ii) GREEN: dim.questions.reduce((acc, q) => pp[q]) over every `questions: [..]` list clears', nr(dimSrc, ['q1', 'q2', 'q3']) === '[]', nr(dimSrc, ['q1', 'q2', 'q3']));
  // (iii) RED: declared key not in the literal list still fires.
  check('(iii) RED: declared key NOT in the literal list still DECLARED-NOT-READ',
    nr(forSrc, ['q1', 'q2', 'q9']) === '["q9"]' && nr(constSrc, ['q1', 'q3']) === '["q3"]' && nr(dimSrc, ['q1', 'q4']) === '["q4"]');
  // (iv) RED: unbound / non-literal / wrong-position computed access counts NOTHING (never "all inputs read").
  check('(iv) RED: pp[someVar] with no binding fires for every declared key',
    nr('export function compute(pp, k) { return pp[k]; }', ['q1', 'q2']) === '["q1","q2"]');
  check('(iv) RED: q iterated from a non-literal source (function result / param) fires for every declared key',
    nr('export function compute(pp, list) { return list.map((q) => pp[q]) + getKeys().map((q) => pp[q]); }', ['q1', 'q2']) === '["q1","q2"]');
  check('(iv) RED: list with a non-string entry is not guessed',
    nr("const QS = ['q1', someVar];\nexport function compute(pp) { return QS.map((q) => pp[q]); }", ['q1']) === '["q1"]');
  check('(iv) RED: q bound as the ACC of reduce (not the element) counts nothing',
    nr("const QS = ['q1'];\nexport function compute(pp) { return QS.reduce((q, x) => pp[q], 0); }", ['q1']) === '["q1"]');
  check('(iv) RED: computed keys never invent READ-NOT-DECLARED (listed key outside the schema adds nothing)',
    classifyKernel(forSrc, ['q1']).notDeclared.length === 0);

  // ---------------------------------------------------------------- layer 1d: scanner false-clear holes
  // KERNEL-INPUT-USAGE-SCANNER-HOLES-1: each hole gets a negative (still fires) and a green control.
  console.log('layer 1d — comments/strings, optional chain, loop scope, writes (red-proofs)');
  // D1: comments and string literals are not reads.
  check('(D1) RED: block-commented multi-line destructure reads nothing',
    nr('/* const {\n  a,\n  b\n} = pp; */\nexport function compute(pp) { return 1; }\n', ['a', 'b']) === '["a","b"]');
  check('(D1) RED: line-commented single-line destructure reads nothing',
    nr('// const { a } = pp;\nexport function compute(pp) { return 1; }\n', ['a']) === '["a"]');
  check('(D1) RED: `// pp[q]` comment beside a literal-list loop that never reads pp[q] reads nothing',
    nr("const QS = ['q1'];\n// pp[q]\nexport function compute(pp) { for (const q of QS) { log(q); } }\n", ['q1']) === '["q1"]');
  check('(D1) RED: `/* pp[q] */` and a "pp[q]" string read nothing',
    nr("const QS = ['q1'];\nexport function compute(pp) { /* pp[q] */ const s = \"pp[q]\"; for (const q of QS) { log(q, s); } }\n", ['q1']) === '["q1"]');
  check('(D1) GREEN: a template `${pp[q]}` interpolation is code and still reads',
    nr("export function compute(pp) { for (const q of ['q1']) { log(`v=${pp[q]}`); } }\n", ['q1']) === '[]');
  check('(D1) GREEN: a real `pp[\'key\']` read next to a comment is still a read',
    nr("export function compute(pp) { // note\n  return pp['k1']; }\n", ['k1']) === '[]');
  check('(D1) GREEN: a regex literal holding a quote does not derail the mask; reads after it still count',
    nr("export function compute(pp) { const s = /[\",]/.test(x) ? `\"${y.replace(/\"/g, '')}\"` : ''; return [pp.k1, pp.k2, s]; }\n", ['k1', 'k2']) === '[]');
  // D2: optional-chain destructure is a read of pp.inputs, never of pp.<key>.
  check('(D2) RED: `const { a } = pp?.inputs` reads nothing',
    nr('export function compute(pp) { const { a } = pp?.inputs; return a; }\n', ['a']) === '["a"]');
  check('(D2) RED: `const { a } = policy_parameters?.inputs` reads nothing',
    nr('export function compute(policy_parameters) { const { a } = policy_parameters?.inputs; return a; }\n', ['a']) === '["a"]');
  check('(D2) RED: multi-line `= pp?.inputs` reads nothing',
    nr('export function compute(pp) {\n  const {\n    a,\n    b = 1,\n  } = pp?.inputs;\n  return [a, b];\n}\n', ['a', 'b']) === '["a","b"]');
  check('(D2) GREEN: `const { a } = pp ?? {}` and plain `= pp` still read',
    nr('const { a } = pp ?? {};\nuse(a);\n', ['a']) === '[]' && nr('const { a } = pp;\nuse(a);\n', ['a']) === '[]');
  // D4: a computed binding counts only inside its own loop / callback.
  const d4Src = "const QS = ['q1'];\nexport function compute(pp) {\n  QS.forEach((q) => log(q));\n  return helper(pp);\n}\nfunction helper(pp, q) { return pp[q]; }\n";
  check('(D4) RED: loop binds q but pp[q] is read in another function (q unbound there)', nr(d4Src, ['q1']) === '["q1"]', nr(d4Src, ['q1']));
  const d4Two = "const A = ['a1'];\nconst B = ['b1'];\nexport function f1(pp) { return A.map((q) => pp[q]); }\nexport function f2(pp, q) { B.forEach((q) => log(q)); return pp[q]; }\n";
  check('(D4) RED: two bindings of q over different lists; only the list whose own scope holds pp[q] counts', nr(d4Two, ['a1', 'b1']) === '["b1"]', nr(d4Two, ['a1', 'b1']));
  const d4Stmt = "export function compute(pp) {\n  for (const q of ['q1'])\n    log(q);\n  return pp[q];\n}\n";
  check('(D4) RED: single-statement for-of body ends at its `;`; pp[q] after it is out of scope', nr(d4Stmt, ['q1']) === '["q1"]', nr(d4Stmt, ['q1']));
  const d4Both = "const A = ['a1'];\nconst B = ['b1'];\nexport function f1(pp) { return A.map((q) => pp[q]); }\nexport function f2(pp) { for (const q of B) { use(pp[q]); } }\n";
  check('(D4) GREEN: each function reading pp[q] inside its own loop clears its own list', nr(d4Both, ['a1', 'b1']) === '[]', nr(d4Both, ['a1', 'b1']));
  // D6: writes, updates and deletes are not reads.
  check('(D6) RED: write-only `pp[q] = 1` over a literal list reads nothing',
    nr("export function compute(pp) { for (const q of ['q1']) { pp[q] = 1; } }\n", ['q1']) === '["q1"]');
  check('(D6) RED: `pp[q]++`, `--pp[q]` and `delete pp[q]` read nothing',
    nr("export function compute(pp) { for (const q of ['q1']) { pp[q]++; } }\n", ['q1']) === '["q1"]'
    && nr("export function compute(pp) { for (const q of ['q1']) { --pp[q]; } }\n", ['q1']) === '["q1"]'
    && nr("export function compute(pp) { for (const q of ['q1']) { delete pp[q]; } }\n", ['q1']) === '["q1"]');
  check('(D6) GREEN: comparison `pp[q] === 1`, `x = pp[q]` and `pp[q] += 1` (reads the old value) still read',
    nr("export function compute(pp) { for (const q of ['q1']) { if (pp[q] === 1) go(); } }\n", ['q1']) === '[]'
    && nr("export function compute(pp) { for (const q of ['q1']) { const x = pp[q]; use(x); } }\n", ['q1']) === '[]'
    && nr("export function compute(pp) { for (const q of ['q1']) { pp[q] += 1; } }\n", ['q1']) === '[]');

  // HOLES-2 (U2-U6): five more false-clear shapes, each a negative that must still fire.
  console.log('layer 1e — HOLES-2: spaced ?., ASI bodies, destructuring writes, spaced writes, statement regex');
  check('(U2) RED: comment between pp and ?. is still an optional chain, not a destructure of pp',
    nr('export function compute(pp) { const { b } = pp /* c */ ?.a; return b; }\n', ['b']) === '["b"]');
  check('(U2) RED: newline-split `pp\\n  ?.inputs` is still an optional chain',
    nr('export function compute(pp) {\n  const {\n    a,\n  } = pp\n  ?.inputs;\n  return a;\n}\n', ['a']) === '["a"]');
  check('(U2) GREEN: `pp ?? {}` and a spaced plain `= pp` still read',
    nr('const { a } = pp   ?? {};\nuse(a);\n', ['a']) === '[]' && nr('const { a } = pp /* c */;\nuse(a);\n', ['a']) === '[]');
  check('(U3) RED: ASI braceless for body (no `;`) ends at its line; pp[q] after it is out of scope',
    nr("export function compute(pp) {\n  for (const q of ['q1'])\n    log(q)\n  return pp[q];\n}\n", ['q1']) === '["q1"]');
  check('(U3) RED: braceless body ending in an if-block `}` does not swallow the following statement',
    nr("export function compute(pp) {\n  for (const q of ['q1'])\n    if (ready) { log(q); }\n  return pp[q];\n}\n", ['q1']) === '["q1"]');
  check('(U3) RED: same shape where the in-loop use is a write',
    nr("export function compute(pp) {\n  for (const q of ['q1'])\n    if (ready) { pp[q] = 1; }\n  return pp[q];\n}\n", ['q1']) === '["q1"]');
  check('(U3) GREEN: braceless body that really reads pp[q] (with and without `;`) still counts',
    nr("export function compute(pp) {\n  for (const q of ['q1'])\n    use(pp[q])\n  return 1;\n}\n", ['q1']) === '[]'
    && nr("export function compute(pp) {\n  for (const q of ['q1'])\n    use(pp[q]);\n  return 1;\n}\n", ['q1']) === '[]');
  check('(U4) RED: array-destructuring target `[pp[q]] = arr` is a write',
    nr("export function compute(pp) { for (const q of ['q1']) { [pp[q]] = arr; } }\n", ['q1']) === '["q1"]');
  check('(U4) RED: object-destructuring target `({a: pp[q]} = o)` is a write',
    nr("export function compute(pp) { for (const q of ['q1']) { ({a: pp[q]} = o); } }\n", ['q1']) === '["q1"]');
  check('(U4) RED: nested `for (pp[q] of xs)` target inside a bound loop is a write',
    nr("export function compute(pp) { for (const q of ['q1']) { for (pp[q] of xs) { log(1); } } }\n", ['q1']) === '["q1"]');
  check('(U4) GREEN: `[pp[q], x] = arr` is still a write but `[pp[q]]` as an array literal value reads',
    nr("export function compute(pp) { for (const q of ['q1']) { use([pp[q]]); } }\n", ['q1']) === '[]'
    && nr("export function compute(pp) { for (const q of ['q1']) { const z = [pp[q]]; use(z); } }\n", ['q1']) === '[]');
  check('(U5) RED: `pp[q]    = 1` (4 spaces) is a write',
    nr("export function compute(pp) { for (const q of ['q1']) { pp[q]    = 1; } }\n", ['q1']) === '["q1"]');
  check('(U5) RED: `pp[q]   ++`, `++   pp[q]` and `pp[q] /* c */ = v` are writes',
    nr("export function compute(pp) { for (const q of ['q1']) { pp[q]   ++; } }\n", ['q1']) === '["q1"]'
    && nr("export function compute(pp) { for (const q of ['q1']) { ++      pp[q]; } }\n", ['q1']) === '["q1"]'
    && nr("export function compute(pp) { for (const q of ['q1']) { pp[q] /* c */ = v; } }\n", ['q1']) === '["q1"]'
    && nr("export function compute(pp) { for (const q of ['q1']) { delete      pp[q]; } }\n", ['q1']) === '["q1"]');
  check('(U5) GREEN: widely spaced `pp[q]      === 1` and `pp[q]      += 1` still read',
    nr("export function compute(pp) { for (const q of ['q1']) { if (pp[q]      === 1) go(); } }\n", ['q1']) === '[]'
    && nr("export function compute(pp) { for (const q of ['q1']) { pp[q]      += 1; } }\n", ['q1']) === '[]');
  check('(U6) RED: statement-position regex after `)` is not code: `if (x) /pp.k1/.test(s);`',
    nr('export function compute(pp) { if (x) /pp.k1/.test(s); return 1; }\n', ['k1']) === '["k1"]');
  check('(U6) RED: same family `while (x) /pp.k1/.test(s);` and `for (;;) /pp[\'k1\']/.test(s);`',
    nr('export function compute(pp) { while (x) /pp.k1/.test(s); return 1; }\n', ['k1']) === '["k1"]'
    && nr("export function compute(pp) { for (;;) /pp['k1']/.test(s); return 1; }\n", ['k1']) === '["k1"]');
  check('(U6) GREEN: real division after `)` still leaves code visible: `(a) / pp.k1`, `f(x) / pp.k1 / 2`',
    nr('export function compute(pp) { return (a) / pp.k1; }\n', ['k1']) === '[]'
    && nr('export function compute(pp) { return f(x) / pp.k1 / 2; }\n', ['k1']) === '[]');

  // ---------------------------------------------------------------- layer 1f: same-kernel helper reads
  // KERNEL-INPUT-USAGE-SCANNER-OWNGET-1: `H(pp, 'key', ...)` reads `key` when H is defined in the SAME kernel
  // and H's own body reads its 2nd parameter from its 1st (static proof). Fixtures mirror the helper families on
  // main/PR branches: ownGet (art-859 body), readAmount / readEnum / optionalBool (art-856 bodies, hasOwn const arrow).
  console.log('layer 1f — same-kernel helper reads: H(pp, literal) with a body-read proof (red-proofs)');
  const OWNGET_DEF = ['function ownGet(obj, key) {', '  if (obj === null || typeof obj !== \'object\') return undefined;', '  return Object.hasOwn(obj, key) ? obj[key] : undefined;', '}'].join('\n');
  const A856_DEFS = [
    'const hasOwn = (o, k) => Object.hasOwn(o, k);',
    'function readAmount(holder, key, errors, path, opts) {',
    '  if (!hasOwn(holder, key) || holder[key] === null) { return null; }',
    '  const v = holder[key]; return v;',
    '}',
    'function readEnum(holder, key, allowed, errors, path, opts) {',
    '  if (!hasOwn(holder, key) || holder[key] === null) { return null; }',
    '  const v = holder[key]; return allowed.includes(v) ? v : null;',
    '}',
    'function optionalBool(holder, key, errors, path) {',
    '  if (!hasOwn(holder, key) || holder[key] === null) return null;',
    '  return holder[key];',
    '}',
  ].join('\n');
  const withBody = (defs, body) => `${defs}\nexport function compute(pp) {\n${body}\n}\n`;
  // positives
  check("(H+) GREEN: local ownGet + ownGet(pp, 'a') marks a as read (single quotes)",
    nr(withBody(OWNGET_DEF, "  const a = ownGet(pp, 'a'); return a;"), ['a']) === '[]');
  check('(H+) GREEN: double-quoted key',
    nr(withBody(OWNGET_DEF, '  return ownGet(pp, "a");'), ['a']) === '[]');
  check('(H+) GREEN: spacing, newline and a comment between the tokens',
    nr(withBody(OWNGET_DEF, "  return ownGet (  /* c */ pp ,\n    // c2\n    'a'\n  );"), ['a']) === '[]');
  check('(H+) GREEN: policy_parameters spelling as the first argument',
    nr(OWNGET_DEF + "\nexport function compute(policy_parameters) { return ownGet(policy_parameters, 'a'); }\n", ['a']) === '[]');
  check('(H+) GREEN: art-856 families readAmount / readEnum / optionalBool (hasOwn const arrow + bracket read)',
    nr(withBody(A856_DEFS, "  return [readAmount(pp, 'n', errors, 'pp', {}), readEnum(pp, 'e', ['x'], errors, 'pp', {}), optionalBool(pp, 'b', errors, 'pp')];"), ['n', 'e', 'b']) === '[]');
  check('(H+) GREEN: const arrow helper (expression body) and function-expression helper, bracket / `in` / hasOwnProperty bodies',
    nr(withBody('const g1 = (o, k) => o[k];\nconst g2 = function (o, k) { return k in o; };\nconst g3 = (o, k) => { return o.hasOwnProperty(k); };\nconst g4 = (o, k) => Object.prototype.hasOwnProperty.call(o, k);',
      "  return [g1(pp, 'a'), g2(pp, 'b'), g3(pp, 'c'), g4(pp, 'd')];"), ['a', 'b', 'c', 'd']) === '[]');
  check('(H+) GREEN: a helper that delegates to another same-kernel proven helper counts (wrap -> ownGet)',
    nr(withBody(OWNGET_DEF + '\nfunction wrap(p, name) { return ownGet(p, name); }', "  return wrap(pp, 'a');"), ['a']) === '[]');
  check('(H+) a helper read adds no READ-NOT-USED (inline read)',
    classifyKernel(withBody(OWNGET_DEF, "  const a = ownGet(pp, 'a'); return 1;"), ['a']).unusedBound.length === 0);
  // negatives: all must stay flagged
  check("(H-) RED: computed key `ownGet(pp, k)` reads nothing",
    nr(withBody(OWNGET_DEF, '  const k = x(); return ownGet(pp, k);'), ['a']) === '["a"]');
  check('(H-) RED: template-literal key reads nothing',
    nr(withBody(OWNGET_DEF, '  return ownGet(pp, `a`);'), ['a']) === '["a"]');
  check("(H-) RED: a different first argument (`ownGet(other, 'a')`, `ownGet(pp.sub, 'a')`) reads nothing",
    nr(withBody(OWNGET_DEF, "  return ownGet(other, 'a');"), ['a']) === '["a"]'
    && nr(withBody(OWNGET_DEF, "  return ownGet(ppx, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: imported helper with no local definition reads nothing",
    nr("import { ownGet } from './_input.mjs';\nexport function compute(pp) { return ownGet(pp, 'a'); }\n", ['a']) === '["a"]');
  check("(H-) RED: undefined helper reads nothing",
    nr("export function compute(pp) { return mystery(pp, 'a'); }\n", ['a']) === '["a"]');
  check("(H-) RED: helper that ignores its key (logs it) reads nothing",
    nr(withBody('function peek(obj, key) { log(key); return obj; }', "  return peek(pp, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: helper reading a DIFFERENT key (`obj.fixed`, `obj['x']`) is not a body read of its 2nd param",
    nr(withBody("function peek(obj, key) { return [obj.fixed, obj['x'], key]; }", "  return peek(pp, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: helper reading its 1st parameter from the key position (`key[obj]`) reads nothing",
    nr(withBody('function peek(obj, key) { return key[obj]; }', "  return peek(pp, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: helper whose body only WRITES `obj[key] = 1` reads nothing",
    nr(withBody('function put(obj, key) { obj[key] = 1; return 0; }', "  return put(pp, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: helper delegating to an unproven helper reads nothing",
    nr(withBody('function dead(o, k) { return o; }\nfunction wrap(p, n) { return dead(p, n); }', "  return wrap(pp, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: the key is the FIRST argument (`ownGet('a', pp)`) reads nothing",
    nr(withBody(OWNGET_DEF, "  return ownGet('a', pp);"), ['a']) === '["a"]');
  check("(H-) RED: a call inside a line comment, block comment or string reads nothing",
    nr(withBody(OWNGET_DEF, "  // ownGet(pp, 'a')\n  /* ownGet(pp, 'a') */\n  const s = \"ownGet(pp, 'a')\"; return s;"), ['a']) === '["a"]');
  check("(H-) RED: a method call `x.ownGet(pp, 'a')` is not the local helper",
    nr(withBody(OWNGET_DEF, "  return x.ownGet(pp, 'a');"), ['a']) === '["a"]');
  check("(H-) RED: a helper defined only inside a comment or string is not a definition",
    nr("// function ownGet(obj, key) { return obj[key]; }\nexport function compute(pp) { return ownGet(pp, 'a'); }\n", ['a']) === '["a"]');
  check("(H-) a helper read of an undeclared key does add READ-NOT-DECLARED (read, like pp.<key>)",
    JSON.stringify(classifyKernel(withBody(OWNGET_DEF, "  return ownGet(pp, 'zzz');"), ['a']).notDeclared) === '["zzz"]');

  // ---------------------------------------------------------------- layer 2: ratchet mechanics
  console.log('layer 2— ratchet mechanics (accept, shield, fail-new, prune, json, missing-baseline)');

  const fullAccepted = FINDING_KEYS.slice();
  const d0 = diffBaseline(scan.findings, fullAccepted);
  check('accepts everything: no new', d0.new.length === 0);
  check('accepts everything: 3 baselined with indices', d0.baselined.length === 3 && d0.baselined.every((b) => b.baseline_index >= 0));
  check('accepts everything: nothing healed', d0.healed.length === 0);

  // A finding that disappears from the tree while still accepted is HEALED (prune material);
  // an accepted entry dropped from the baseline while its finding is live is NEW (covered below).
  const fewer = scan.findings.filter((f) => keyOf(f) !== FINDING_KEYS[0]);
  const d1 = diffBaseline(fewer, fullAccepted);
  check('no new when the tree merely healed', d1.new.length === 0);
  check('live findings shrink -> HEALED names the dead entry', d1.healed.length === 1 && d1.healed[0] === FINDING_KEYS[0], JSON.stringify(d1.healed));
  check('the remaining two stay baselined', d1.baselined.length === 2);

  check('advisoryContext: pull_request is blocking (MAIN-ONLY-PATHS-GATE-1)',
    advisoryContext({ GITHUB_ACTIONS: 'true', GITHUB_EVENT_NAME: 'pull_request' }) === false);
  check('advisoryContext: push is blocking',
    advisoryContext({ GITHUB_ACTIONS: 'true', GITHUB_EVENT_NAME: 'push' }) === false);
  check('advisoryContext: merge_group is blocking',
    advisoryContext({ GITHUB_ACTIONS: 'true', GITHUB_EVENT_NAME: 'merge_group' }) === false);
  check('advisoryContext: local (unset) is blocking (fail-closed)',
    advisoryContext({}) === false);

  const run = (args, extraEnv = {}) => spawnSync(process.execPath, [CHECKER, ...args], {
    encoding: 'utf8', timeout: 120000, windowsHide: true,
    env: {
      ...process.env,
      KIU_REPO_ROOT: root,
      GITHUB_ACTIONS: '', GITHUB_EVENT_NAME: '', // blocking context unless a case overrides
      ...extraEnv,
    },
  });
  const envOf = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, v ?? '']));
  const outOf = (r) => `${r.stdout || ''}${r.stderr || ''}`;

  // missing baseline -> hard fail (F-11)
  let r = run([]);
  check('CLI: missing baseline exits 1', r.status === 1, `status=${r.status}`);
  check('CLI: missing baseline names MISSING-FILE', /MISSING-FILE/.test(outOf(r)));

  // --init pins once, refuses a second pin
  r = run(['--init']);
  check('CLI: --init exits 0', r.status === 0, `status=${r.status} ${outOf(r).slice(0, 120)}`);
  check('CLI: --init wrote the baseline', existsSync(join(root, 'scripts', 'kernel-input-usage-baseline.json')));
  const pinned = JSON.parse(readFileSync(join(root, 'scripts', 'kernel-input-usage-baseline.json'), 'utf8'));
  check('CLI: --init accepted all three findings', JSON.stringify(pinned.accepted.slice().sort()) === JSON.stringify(FINDING_KEYS.slice().sort()), JSON.stringify(pinned.accepted));
  check('CLI: --init pinned the three counts and no retired-class key',
    pinned.declared_not_read === 1 && pinned.read_not_used === 1 && pinned.read_not_declared === 1 && pinned.register_empty_inputs === undefined,
    JSON.stringify(pinned));
  r = run(['--init']);
  check('CLI: second --init REFUSED (exit 2)', r.status === 2, `status=${r.status}`);

  // plain run, everything baselined, blocking context -> green
  r = run([]);
  check('CLI: all-baselined blocking run exits 0', r.status === 0, `status=${r.status} ${outOf(r).slice(-200)}`);
  check('CLI: baselined rows are marked', /\[baselined\]/.test(r.stdout || '') && !/\[NEW\]/.test(r.stdout || ''));

  // --json parses; carries counts, flags and new/healed
  r = run(['--json']);
  const lines = String(r.stdout || '').split(/\r?\n/).filter(Boolean);
  const jsonLine = [...lines].reverse().find((l) => l.startsWith('{'));
  let doc = null;
  try { doc = JSON.parse(jsonLine); } catch { /* named by the check below */ }
  check('CLI: --json emits a parseable document', doc !== null);
  if (doc) {
    check('CLI: --json counts exact', JSON.stringify(doc.counts) === JSON.stringify({ 'DECLARED-NOT-READ': 1, 'READ-NOT-USED': 1, 'READ-NOT-DECLARED': 1 }));
    check('CLI: --json flags baselined findings', doc.findings.length === 3 && doc.findings.every((f) => f.baselined === true));
    check('CLI: --json new/healed empty', doc.new.length === 0 && doc.healed.length === 0);
  }

  // heal one finding -> prune removes exactly it and never adds; the healed-again kernel is NEW again
  rmSync(join(root, 'chaingraph', 'kernels', 'art-9001-declared-not-read.kernel.mjs'));
  rmSync(join(root, 'manifests', 'art-9001-declared-not-read.manifest.json'));
  r = run([]);
  check('CLI: healed finding does not fail the run (exit 0)', r.status === 0, `status=${r.status}`);
  check('CLI: healed finding is reported', /HEALED 1/.test(r.stdout || '') && /healed: art-9001-declared-not-read DECLARED-NOT-READ unused_threshold/.test(r.stdout || ''));
  r = run(['--prune']);
  check('CLI: --prune exits 0 and removes 1', r.status === 0 && /removed 1 healed/.test(r.stdout || ''), `status=${r.status}`);
  const pruned = JSON.parse(readFileSync(join(root, 'scripts', 'kernel-input-usage-baseline.json'), 'utf8'));
  check('CLI: --prune shrank accepted to 2', pruned.accepted.length === 2 && !pruned.accepted.includes(FINDING_KEYS[0]), JSON.stringify(pruned.accepted));
  cpSync(join(FIXTURES, 'chaingraph', 'kernels', 'art-9001-declared-not-read.kernel.mjs'), join(root, 'chaingraph', 'kernels', 'art-9001-declared-not-read.kernel.mjs'));
  cpSync(join(FIXTURES, 'manifests', 'art-9001-declared-not-read.manifest.json'), join(root, 'manifests', 'art-9001-declared-not-read.manifest.json'));
  r = run([]);
  check('CLI: the un-pruned finding is NEW again and FAILS (exit 1)', r.status === 1, `status=${r.status}`);
  check('CLI: the failing row is marked [NEW]', /art-9001-declared-not-read DECLARED-NOT-READ unused_threshold \[NEW\]/.test(r.stdout || ''));

  // same tree, CI pull_request context -> still FAILS (MAIN-ONLY-PATHS-GATE-1: PR-hard)
  r = run([], envOf({ GITHUB_ACTIONS: 'true', GITHUB_EVENT_NAME: 'pull_request' }));
  check('CLI: pull_request context FAILS on the same tree (exit 1)', r.status === 1, `status=${r.status}`);
  check('CLI: pull_request context prints no ADVISORY line', !/ADVISORY/.test(r.stdout || ''));

  // ---------------------------------------------------------------- layer 3: real-kernel reproduction
  console.log('layer 3 — real-kernel reproduction (the art-224 shape, in THIS checkout)');
  const real = scanRepo(REPO);
  const want = 'art-224-fha-mip-eligibility READ-NOT-USED loan_purpose';
  const hit = real.findings.map(keyOf).includes(want);
  if (hit) {
    check(`REAL-KERNEL reproduces: ${want}`, true);
  } else {
    // Absent is only acceptable if ART224-DECLARED-UNUSED-INPUT-1 landed: the kernel must no
    // longer carry the shape (loan_purpose unread, or read into a local that IS used).
    let healedShape = false;
    try {
      const ksrc = readFileSync(join(REPO, 'chaingraph', 'kernels', 'art-224-fha-mip-eligibility.kernel.mjs'), 'utf8');
      const manifest = JSON.parse(readFileSync(join(REPO, 'manifests', 'art-224-fha-mip-eligibility.manifest.json'), 'utf8'));
      const declared = Object.keys((manifest.input_schema && manifest.input_schema.properties) || {});
      const cls = classifyKernel(ksrc, declared);
      healedShape = !cls.unusedBound.includes('loan_purpose');
    } catch { /* unreadable -> not healed */ }
    check(`REAL-KERNEL ${want}${healedShape ? ' — HEALED-ABSENCE (ART224-DECLARED-UNUSED-INPUT-1 landed; the shape is gone)' : ' — MISSING and the kernel still carries the shape: FAIL'}`, healedShape);
  }
  check('real scan covers the estate', real.kernels_scanned > 400,
    `kernels=${real.kernels_scanned}`);
} finally {
  rmSync(root, { recursive: true, force: true });
}

console.log(`\ncheck-kernel-input-usage.selftest — ${failures.length ? `${failures.length} RED` : 'all controls green'}`);
if (failures.length) {
  for (const f of failures) console.log(`  RED: ${f}`);
  process.exit(1);
}
