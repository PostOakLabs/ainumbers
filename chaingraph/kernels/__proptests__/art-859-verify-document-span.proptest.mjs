// art-859-verify-document-span - class-K property-test FLOOR.
// kernel_digest_at_authoring: sha256:56f944ce0a0dcf87323aa5bf8e818d9bf57b76c58453ae7b6250ffc4a9e5bbc9
// spec: the ocg-document-span@1 profile (chaingraph/standard/ocg-document-span-v1.schema.json)
// human_sign_off: PENDING
//
// Properties:
//   P1 agreement   : the kernel and the reference checker (scripts/check-document-span.mjs) return the
//                    same structural / verifiable / reason_code / detail on every schema fixture, against
//                    the full published digest list.
//   P2 differential: on seeded random mutations of a CSV and a JSON document, of the lexical, and of the
//                    policy value, the two implementations agree, and `verified` is never returned when
//                    the mutation changed the extracted cell, the lexical or the bound value.
//   P3 fail-closed : junk records and junk inputs never throw, never return verified, and `external` is
//                    returned only with no document supplied.
//   P4 own-key     : header and key columns named constructor / __proto__ / toString behave as ordinary names.
//   P5 determinism : same input, same output.
//   P6 buildArtifact_never_throws.
//
// ZERO external dependencies - Node built-ins plus in-repo helpers only.
// Run: node chaingraph/kernels/__proptests__/art-859-verify-document-span.proptest.mjs

import { readFileSync, readdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { compute, buildArtifact } from '../art-859-verify-document-span.kernel.mjs';
import { runFixtureOracle, summarize, mulberry32 } from './_pbt-common.mjs';
import { verifyDocumentSpan, loadPublishedDigestHexes } from '../../../scripts/check-document-span.mjs';

const KERNEL_ID = 'art-859-verify-document-span';
const HERE = dirname(fileURLToPath(import.meta.url));
const FIX_DIR = join(HERE, '..', '..', 'standard', 'fixtures', 'document-span');
const ALL_DIGESTS = loadPublishedDigestHexes();
// A sandboxed copy of this file (mutation tier) has no registry/kernel directory: fall back to the one
// digest the fixtures name.
const ALL_LIST = ALL_DIGESTS ? [...ALL_DIGESTS] : ['c34b449deffbcaba90e9e3d2df644f2bf51f90b1f9b31a00025de8ab6a836152'];

function byteLen(text) { return /** @type {any} */ (Buffer).byteLength(text, 'utf8'); }
function sha(text) { return createHash('sha256').update(text, 'utf8').digest('hex'); }
function loadFixtures() {
  return readdirSync(FIX_DIR).filter((f) => f.endsWith('.json')).sort().map((f) => JSON.parse(readFileSync(join(FIX_DIR, f), 'utf8')));
}
function ppFor(fx, list) {
  const pp = { record: fx.record, published_kernel_digests: list };
  if (typeof fx.document === 'string') { pp.document_text = fx.document; pp.document_sha256_computed = sha(fx.document); }
  if (fx.policy_parameters !== undefined && fx.policy_parameters !== null) pp.target_policy_parameters = fx.policy_parameters;
  return pp;
}
function refFor(pp) {
  return verifyDocumentSpan(pp.record, {
    documentText: pp.document_text,
    policyParameters: pp.target_policy_parameters,
    digestHexes: new Set(pp.published_kernel_digests),
  });
}
function sameVerdict(a, b) {
  return a.structural === b.structural && a.verifiable === b.verifiable && a.reason_code === b.reason_code
    && JSON.stringify(a.detail) === JSON.stringify(b.detail) && a.pointer === b.pointer && a.type === b.type && a.profile === b.profile;
}

function checkP1Agreement() {
  let checked = 0, violations = 0;
  for (const fx of loadFixtures()) {
    checked++;
    const pp = ppFor(fx, ALL_LIST);
    const got = compute(pp).output_payload;
    if (!sameVerdict(got, refFor(pp))) { violations++; console.log(`P1 violation: ${fx.name} disagrees with the reference checker`); }
    if (got.structural !== fx.expect.structural || got.verifiable !== fx.expect.verifiable || got.reason_code !== fx.expect.reason_code) {
      violations++; console.log(`P1 violation: ${fx.name} differs from its declared expectation`);
    }
  }
  return { name: 'P1 agreement with the reference checker on every schema fixture', checked, violations };
}

function checkP2Differential() {
  const fxs = loadFixtures();
  const csv = fxs.find((f) => f.name === 'pos-01-csv-cell-row-key');
  const json = fxs.find((f) => f.name === 'pos-05-json-pointer-decimal-plain');
  const rnd = mulberry32(8590001);
  const alphabet = ['0', '1', '9', ',', '"', '\r', '\n', 'x', ' ', '.', '-', '{', '}'];
  let checked = 0, violations = 0;
  for (const base of [csv, json]) {
    for (let i = 0; i < 400; i++) {
      const fx = JSON.parse(JSON.stringify(base));
      const mode = Math.floor(rnd() * 3);
      let documentMutated = false;
      if (mode === 0 && typeof fx.document === 'string') {
        const pos = Math.floor(rnd() * fx.document.length);
        const ch = alphabet[Math.floor(rnd() * alphabet.length)];
        const next = fx.document.slice(0, pos) + ch + fx.document.slice(pos + 1);
        documentMutated = next !== fx.document;
        fx.document = next;
        fx.record.proof.document.bytes = byteLen(next);
        fx.record.proof.document.sha256 = sha(next);
      } else if (mode === 1) {
        fx.record.proof.lexical = fx.record.proof.lexical + alphabet[Math.floor(rnd() * alphabet.length)];
      } else {
        const k = Object.keys(fx.policy_parameters)[0];
        fx.policy_parameters[k] = typeof fx.policy_parameters[k] === 'number' ? fx.policy_parameters[k] + 1 : String(fx.policy_parameters[k]) + 'x';
      }
      checked++;
      const pp = ppFor(fx, ALL_LIST);
      const got = compute(pp).output_payload;
      if (!sameVerdict(got, refFor(pp))) { violations++; console.log(`P2 violation: differential disagreement (${base.name}, mode ${mode})`); }
      if (mode !== 0 || documentMutated) {
        // A lexical or bound-value change must never verify. A document change may verify only if the
        // extracted cell is still the recorded lexical, which the reference decides.
        if (mode !== 0 && got.verifiable === 'verified') { violations++; console.log(`P2 violation: verified after mode ${mode} mutation`); }
      }
    }
  }
  return { name: 'P2 differential vs the reference on seeded mutations; no verified after lexical or value change', checked, violations };
}

function checkP3FailClosed() {
  const fxs = loadFixtures();
  const base = fxs.find((f) => f.name === 'pos-01-csv-cell-row-key');
  /** @type {any[]} */
  const junk = [null, 0, 1.5, -1, 'x', '', [], {}, true, { constructor: 1 }, { __proto__: null }];
  const keys = ['type', 'pointer', 'source_ref', 'proof'];
  const proofKeys = ['profile', 'document', 'locator', 'extractor', 'lexical', 'normalization'];
  let checked = 0, violations = 0;
  const run = (pp, label) => {
    checked++;
    let out;
    try { out = compute(pp); } catch (e) { violations++; console.log(`P3 violation: compute threw (${label}): ${String(e.message).slice(0, 80)}`); return; }
    const v = out.output_payload.verifiable;
    if (v === 'verified') { violations++; console.log(`P3 violation: verified on junk (${label})`); }
    if (v === 'external' && pp.document_text !== undefined) { violations++; console.log(`P3 violation: external with a document (${label})`); }
  };
  for (const j of junk) {
    run({ record: j }, 'record junk');
    for (const k of keys) {
      if (k === 'source_ref' && j === 'x') continue; // a bare file name is a valid source_ref, not junk
      const fx = JSON.parse(JSON.stringify(base)); fx.record[k] = j; run(ppFor(fx, ALL_LIST), 'record.' + k);
    }
    for (const k of proofKeys) {
      const fx = JSON.parse(JSON.stringify(base)); fx.record.proof[k] = j; run(ppFor(fx, ALL_LIST), 'proof.' + k);
    }
    for (const k of ['document_text', 'document_sha256_computed', 'target_policy_parameters', 'published_kernel_digests']) {
      const pp = ppFor(base, ALL_LIST); pp[k] = j; run(pp, 'pp.' + k);
    }
  }
  // Deleted keys.
  for (const k of keys) { const fx = JSON.parse(JSON.stringify(base)); delete fx.record[k]; run(ppFor(fx, ALL_LIST), 'delete ' + k); }
  for (const k of ['record', 'document_text', 'document_sha256_computed', 'published_kernel_digests']) {
    const pp = ppFor(base, ALL_LIST); delete pp[k]; run(pp, 'delete pp.' + k);
  }
  for (const j of junk) run(j, 'pp junk');
  // The caller digest of a different document must not verify.
  const pp = ppFor(base, ALL_LIST); pp.document_sha256_computed = sha('other'); run(pp, 'wrong caller digest');
  if (compute(pp).output_payload.reason_code !== 'DOCUMENT_DIGEST_MISMATCH') { violations++; console.log('P3 violation: wrong caller digest not named'); }
  return { name: 'P3 fail-closed: junk never throws, never verified, external only without a document', checked, violations };
}

function checkP4OwnKey() {
  let checked = 0, violations = 0;
  for (const name of ['constructor', '__proto__', 'toString', 'hasOwnProperty', 'valueOf']) {
    const text = `${name},amount\r\nA,10\r\nB,20\r\n`;
    const record = {
      type: 'document-span', pointer: '/v', source_ref: 'f.csv',
      proof: {
        profile: 'ocg-document-span@1',
        document: { sha256: sha(text), media_type: 'text/csv', bytes: byteLen(text) },
        locator: { scheme: 'csv-rfc4180-cell', record: 1, column: 1, header: 'amount', row_key: { column: name, value: 'B' } },
        extractor: { tool_id: 'art-788-csv-rfc4180-parser', kernel_digest: 'sha256:c34b449deffbcaba90e9e3d2df644f2bf51f90b1f9b31a00025de8ab6a836152' },
        lexical: '20', normalization: 'integer-plain',
      },
    };
    const pp = { record, document_text: text, document_sha256_computed: sha(text), target_policy_parameters: { v: 20 }, published_kernel_digests: ALL_LIST };
    checked++;
    const out = compute(pp).output_payload;
    if (out.verifiable !== 'verified') { violations++; console.log(`P4 violation: column named ${name} did not verify (${out.reason_code})`); }
    // A policy object that only inherits the pointer name must not bind.
    checked++;
    const inherit = compute({ ...pp, record: { ...record, pointer: '/' + name }, target_policy_parameters: {} }).output_payload;
    if (inherit.reason_code !== 'POINTER_NOT_IN_POLICY') { violations++; console.log(`P4 violation: inherited name ${name} resolved in policy`); }
  }
  return { name: 'P4 own-key lookups: prototype names are ordinary column and key names', checked, violations };
}

function checkP5Determinism() {
  let checked = 0, violations = 0;
  for (const fx of loadFixtures()) {
    checked++;
    const pp = ppFor(fx, ALL_LIST);
    if (JSON.stringify(compute(pp)) !== JSON.stringify(compute(pp))) { violations++; console.log(`P5 violation: ${fx.name} not deterministic`); }
  }
  return { name: 'P5 determinism', checked, violations };
}

async function checkP6BuildArtifactNeverThrows() {
  let checked = 0, violations = 0;
  /** @type {any} */ let deep = 1; for (let i = 0; i < 600; i++) deep = [deep];
  const wide = new Array(1000001).fill(0);
  const base = ppFor(loadFixtures().find((f) => f.name === 'pos-01-csv-cell-row-key'), ALL_LIST.slice(0, 3));
  const hostile = [{ zzz: 1e300 }, { zzz: Infinity }, { zzz: NaN }, { zzz: { a: [Number.MAX_SAFE_INTEGER + 2] } }, { zzz: deep }, { zzz: wide }];
  for (const delta of hostile) {
    checked++;
    try {
      const art = await buildArtifact({ ...base, ...delta });
      const r = art.hash_refusal;
      if (art.execution_hash !== null || !r || !/^REFUSED_INPUT_(UNSAFE_NUMBER|HASH_LIMIT)$/.test(r.reason)) { violations++; console.log('P6 violation: artifact shape'); }
    } catch (e) { violations++; console.log(`P6 violation: buildArtifact threw: ${String(e.message).slice(0, 80)}`); }
  }
  for (const pp of [base, null, 5, [], {}]) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      if (!/^[0-9a-f]{64}$/.test(art.execution_hash) || art.hash_refusal !== undefined) { violations++; console.log('P6 violation: clean input lost its hash'); }
    } catch (e) { violations++; console.log(`P6 violation: buildArtifact threw on clean input: ${String(e.message).slice(0, 80)}`); }
  }
  return { name: 'buildArtifact_never_throws (null hash + hash_refusal on unhashable, hash on clean)', checked, violations };
}

// ---------- run ----------
let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkP1Agreement(),
  checkP2Differential(),
  checkP3FailClosed(),
  checkP4OwnKey(),
  checkP5Determinism(),
  await checkP6BuildArtifactNeverThrows(),
];
console.log(`[${KERNEL_ID}] class-K floor property test`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
