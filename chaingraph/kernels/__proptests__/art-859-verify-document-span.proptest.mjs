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
//   P7 golden exact : compute() reproduces every fixtures-file vector output_payload verbatim
//                     (warnings, digest_split and detail included), under that vector's own
//                     policy_parameters.
//   P8 branch sweep : per-field junk pokes at every record nesting level plus crafted pointer,
//                     parser and verify cases, each vs the reference checker and the declared
//                     output contract — reaches the guards the schema-row negatives never hit.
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
// One schema fixture per vector of this kernel's own fixtures file: the same 48 cases under
// the same verdicts, re-expressed in the schema-fixture shape loadFixtures returns. The
// schema-row fixture directory (chaingraph/standard/fixtures/document-span/, 48 files) is in
// the tree; this fallback serves the mutation tier's sandbox only, which stages just the
// static-import closure plus this kernel's fixtures siblings and never
// chaingraph/standard/fixtures/. In a normal checkout the directory is read directly.
// Same degraded-source pattern as the digest-list fallback above.
function vectorToFixture(v) {
  const pp = (v && v.policy_parameters) || {};
  const fx = {
    name: v.name,
    record: pp.record,
    expect: {
      structural: v.output_payload.structural,
      verifiable: v.output_payload.verifiable,
      reason_code: v.output_payload.reason_code,
    },
  };
  if (typeof pp.document_text === 'string') fx.document = pp.document_text;
  if (pp.target_policy_parameters !== undefined && pp.target_policy_parameters !== null) fx.policy_parameters = pp.target_policy_parameters;
  return fx;
}
function loadFixtures() {
  try {
    return readdirSync(FIX_DIR).filter((f) => f.endsWith('.json')).sort().map((f) => JSON.parse(readFileSync(join(FIX_DIR, f), 'utf8')));
  } catch (e) {
    if (e.code !== 'ENOENT') throw e;
    const own = JSON.parse(readFileSync(join(HERE, '..', 'fixtures', `${KERNEL_ID}.fixtures.json`), 'utf8'));
    return (own.vectors || []).map(vectorToFixture);
  }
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

// P7 golden exactness: each fixtures-file vector stores the kernel's own golden output_payload
// under that vector's exact policy_parameters. Replaying them byte-for-byte pins every output
// field the verdict-only checks never read (warnings, digest_split, detail shape) — a mutant
// that changes any output byte on any of the 48 cases is killed, not silently scored.
function checkP7GoldenExact() {
  const own = JSON.parse(readFileSync(join(HERE, '..', 'fixtures', `${KERNEL_ID}.fixtures.json`), 'utf8'));
  let checked = 0, violations = 0;
  for (const v of own.vectors || []) {
    checked++;
    const got = compute(v.policy_parameters).output_payload;
    if (JSON.stringify(got) !== JSON.stringify(v.output_payload)) {
      violations++;
      console.log(`P7 violation: ${v.name} no longer reproduces its stored output_payload`);
    }
  }
  return { name: 'P7 golden exactness: compute() reproduces every fixture vector output_payload verbatim', checked, violations };
}

// P8 branch sweep: the schema-row negatives malform locator-level fields only, so the top-level
// record-shape guards, the row_key/scheme/extractor guards, the RFC 6901 pointer guards, the
// caller-input digest-list guards and several verify-step refusals had no floor input reaching
// them (measured: their mutants survived at 100%). This property pokes each of those fields one
// at a time with a fixed junk alphabet and replays a small table of crafted pointer, parser and
// verify cases, every case asserted against the reference checker AND the declared output
// contract (reason code path, exact warnings, digest_split).
const P8_JUNK = [null, 0, 1.5, -1, 'x', '', [], {}, true];
const P8_PATHS = [
  ['record'], ['record', 'type'], ['record', 'pointer'], ['record', 'source_ref'], ['record', 'proof'],
  ['record', 'proof', 'profile'], ['record', 'proof', 'document'], ['record', 'proof', 'locator'],
  ['record', 'proof', 'extractor'], ['record', 'proof', 'lexical'], ['record', 'proof', 'normalization'],
  ['record', 'proof', 'document', 'sha256'], ['record', 'proof', 'document', 'media_type'], ['record', 'proof', 'document', 'bytes'],
  ['record', 'proof', 'locator', 'scheme'], ['record', 'proof', 'locator', 'record'],
  ['record', 'proof', 'locator', 'column'], ['record', 'proof', 'locator', 'header'],
  ['record', 'proof', 'locator', 'row_key'],
  ['record', 'proof', 'locator', 'row_key', 'column'], ['record', 'proof', 'locator', 'row_key', 'value'],
  ['record', 'proof', 'extractor', 'tool_id'], ['record', 'proof', 'extractor', 'kernel_digest'],
  ['document_text'], ['document_sha256_computed'], ['target_policy_parameters'], ['published_kernel_digests'],
];
const P8_POLICY = { v: 1250000, arr: [10, 20], 'a~b': 7 };
const P8_POINTERS = [123, 'noslash', '/a~2b', '/missing', '', '/arr/1', '/arr/9', '/arr/x', '/deep/x', '/a~0b', '/constructor', '/arr/01'];
function p8Set(pp, path, value) {
  const clone = JSON.parse(JSON.stringify(pp));
  let cur = clone;
  for (let i = 0; i < path.length - 1; i++) cur = cur[path[i]];
  cur[path[path.length - 1]] = value;
  return clone;
}
function p8Without(pp, key) {
  const clone = JSON.parse(JSON.stringify(pp));
  delete clone[key];
  return clone;
}
function p8WithDoc(pp, doc) {
  const clone = JSON.parse(JSON.stringify(pp));
  clone.document_text = doc;
  clone.document_sha256_computed = sha(doc);
  clone.record.proof.document.sha256 = sha(doc);
  clone.record.proof.document.bytes = byteLen(doc);
  return clone;
}
function p8ExpectedWarnings(got) {
  if (typeof got.reason_code === 'string' && got.reason_code.indexOf('REFUSED_INPUT') === 0) return ['INPUT_REFUSED'];
  if (got.verifiable === 'failed') return ['SPAN_FAILED'];
  if (got.verifiable === 'external') return ['SPAN_EXTERNAL_NOT_CHECKED_AGAINST_DOCUMENT'];
  return [];
}
function checkP8BranchSweep() {
  const own = JSON.parse(readFileSync(join(HERE, '..', 'fixtures', `${KERNEL_ID}.fixtures.json`), 'utf8'));
  const SPLIT = (own.vectors && own.vectors[0] && own.vectors[0].output_payload && own.vectors[0].output_payload.digest_split) || null;
  const baseCsv = JSON.parse(JSON.stringify(own.vectors.find((v) => v.name === 'pos-01-csv-cell-row-key').policy_parameters));
  const baseJson = JSON.parse(JSON.stringify(own.vectors.find((v) => v.name === 'pos-05-json-pointer-decimal-plain').policy_parameters));
  let checked = 0, violations = 0;
  const run = (pp, label, expectReason) => {
    checked++;
    let got = null, gotThrew = null, ref = null, refThrew = null;
    try { got = compute(pp).output_payload; } catch (e) { gotThrew = e; }
    try { ref = refFor(pp); } catch (e) { refThrew = e; }
    if (gotThrew) { violations++; console.log(`P8 violation: compute threw (${label})`); return; }
    if (expectReason !== undefined) {
      if (got.reason_code !== expectReason) { violations++; console.log(`P8 violation: expected ${expectReason} got ${got.reason_code} (${label})`); }
    } else if (typeof got.reason_code === 'string' && got.reason_code.indexOf('REFUSED_INPUT') === 0) {
      if (JSON.stringify(got.warnings) !== JSON.stringify(['INPUT_REFUSED'])) { violations++; console.log(`P8 violation: refusal warnings (${label})`); }
    } else {
      if (refThrew) { violations++; console.log(`P8 violation: reference threw where the kernel judged (${label})`); return; }
      if (!sameVerdict(got, ref)) { violations++; console.log(`P8 violation: disagrees with the reference (${label})`); }
      if (JSON.stringify(got.warnings) !== JSON.stringify(p8ExpectedWarnings(got))) { violations++; console.log(`P8 violation: warnings contract (${label})`); }
    }
    if (got.digest_split !== SPLIT) { violations++; console.log(`P8 violation: digest_split (${label})`); }
  };

  // 1. per-field junk pokes at every nesting level. String junk on document_text goes through
  // p8WithDoc so the caller-supplied digest/bytes stay coherent — the kernel never hashes the
  // document (the digest split), so a text poke without its digest is a divergence BY DESIGN,
  // not a defect (the reference hashes the text itself, the kernel compares the caller digest).
  for (const p of P8_PATHS) {
    for (const j of P8_JUNK) {
      if (p.length === 1 && p[0] === 'document_text' && typeof j === 'string') continue;
      run(p8Set(baseCsv, p, j), p.join('.') + '=' + JSON.stringify(j));
    }
  }
  run(p8WithDoc(baseCsv, 'x'), 'document_text coherent one-byte doc');
  run(p8WithDoc(baseCsv, ''), 'document_text coherent empty doc');
  // 2. digest-list element junk and list absence
  for (const j of P8_JUNK) run(p8Set(baseCsv, ['published_kernel_digests'], [j]), 'digestList=[junk ' + typeof j + ']');
  run(p8Set(baseCsv, ['published_kernel_digests'], []), 'digestList=[]', 'EXTRACTOR_DIGEST_UNKNOWN');
  // Absent list: the kernel refuses by contract (no registry reads in-guest); the reference may
  // fall back to the tracked registry, so agreement is not the contract here — the reason is.
  run(p8Without(baseCsv, 'published_kernel_digests'), 'digestList absent', 'DIGEST_LIST_UNAVAILABLE');
  // 3. hostile toString digest: the typeof guard is load-bearing, the regex alone is not
  const HEX64 = 'c34b449deffbcaba90e9e3d2df644f2bf51f90b1f9b31a00025de8ab6a836152';
  run({ ...baseCsv, document_sha256_computed: { toString: () => HEX64 } }, 'hostile toString digest');
  // 4. policy-side RFC 6901 pointer guards (resolved before any extraction)
  for (const pt of P8_POINTERS) {
    run(p8Set(p8Set(baseCsv, ['record', 'pointer'], pt), ['target_policy_parameters'], P8_POLICY), 'policyPointer=' + JSON.stringify(pt));
  }
  // 5. json-extraction branches
  run(p8WithDoc({ ...p8Set(baseJson, ['record', 'proof', 'document', 'media_type'], 'text/csv'), record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, scheme: 'csv-rfc4180-cell' } } } }, baseJson.document_text), 'json doc + csv scheme');
  run(p8WithDoc(baseCsv, '{"v":"5"}'), 'csv doc + json-pointer scheme');
  run(p8WithDoc({ ...baseJson, record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, pointer: '/arr/1' } } } }, '{"arr":[1,2]}'), 'json array hit (target not a string)');
  run(p8WithDoc({ ...baseJson, record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, pointer: '/arr/01' } } } }, '{"arr":[1,2]}'), 'json array leading-zero index');
  run(p8WithDoc({ ...baseJson, record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, pointer: '/a~0b' } } } }, '{"a~b":"1250000.00"}'), 'json ~0 escape hit');
  run(p8WithDoc({ ...baseJson, record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, pointer: '/v~1x' } } } }, '{"v":"5"}'), 'json bad ~ escape');
  run(p8WithDoc({ ...baseJson, record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, pointer: '/v' } } } }, 'not json{'), 'json parse refused');
  run(p8WithDoc({ ...baseJson, record: { ...baseJson.record, proof: { ...baseJson.record.proof, locator: { ...baseJson.record.proof.locator, pointer: '/v' } } } }, '{"v":null}'), 'json target null');
  // 6. csv parser branches
  const H = 'account_id,date,balance,note';
  run(p8WithDoc(baseCsv, H + '\r\n"OP,extra",2026-01-01,1250000.00,ok\r\n'), 'quoted comma cell');
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,"12""5",ok\r\n'), 'doubled quotes');
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,"12\r\n5",ok\r\n'), 'quoted embedded CRLF');
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,12\r5,ok\r\n'), 'lone CR refused');
  run(p8WithDoc(baseCsv, H + '\nOP,2026-01-01,1250000.00,ok\n'), 'bare LF record breaks');
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,1250000.00,ok'), 'no trailing EOL');
  run(p8WithDoc(baseCsv, H + '\r\n'), 'header only (out of range)');
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,12"5,ok\r\n'), 'quote inside unquoted field');
  // 7. row-key semantics
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,1250000.00,ok\r\nOP,2026-01-02,5,ok\r\n'), 'row key ambiguous');
  run(p8WithDoc(baseCsv, H + '\r\nOP,2026-01-01,1250000.00,ok\r\n'), 'row key not found variant');
  // 8. no-document policy paths
  const noDoc = p8Without(p8Without(baseCsv, 'document_text'), 'document_sha256_computed');
  run(p8Set(noDoc, ['target_policy_parameters'], { v: 'other' }), 'lexical-only mismatch');
  run(p8Set(noDoc, ['target_policy_parameters'], { v: 1250000 }), 'lexical-only match (external)');
  run(noDoc, 'no document no policy');
  return { name: 'P8 branch sweep: shape/pointer/parser/verify guard inputs vs the reference and the output contract', checked, violations };
}

function checkP2Differential() {
  const fxs = loadFixtures();
  // Every positive schema fixture is a differential base (document media/locator/normalization
  // variety: CSV row-key, no-row-key, bare-LF, JSON string/decimal/integer/date-iso, reorder,
  // and the no-document external case) — not just the two the floor originally sampled.
  const bases = fxs.filter((f) => f.name.startsWith('pos-') && f.policy_parameters !== undefined && f.policy_parameters !== null);
  const rnd = mulberry32(8590001);
  const alphabet = ['0', '1', '9', ',', '"', '\r', '\n', 'x', ' ', '.', '-', '{', '}', '~', '[', ']', '/'];
  let checked = 0, violations = 0;
  for (const base of bases) {
    for (let i = 0; i < 250; i++) {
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
  checkP7GoldenExact(),
  checkP8BranchSweep(),
  checkP2Differential(),
  checkP3FailClosed(),
  checkP4OwnKey(),
  checkP5Determinism(),
  await checkP6BuildArtifactNeverThrows(),
];
console.log(`[${KERNEL_ID}] class-K floor property test`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
