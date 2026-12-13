#!/usr/bin/env node
// check-fv-pilot-badge.mjs — FV-BADGE-1 per-kernel tier badge derivation.
//
// SCOPE: this is the four-kernel formal-verification PILOT on methods.html (art-157, art-27, art-215,
// art-376) -- a distinct, smaller tier from the PBT-floor tier check-fv-floor-coverage.mjs covers (594/600
// live kernels, internal QC only). Do not conflate the two counts or the two badge concepts.
//
// THREE badges, never one: class A "Verified by exhaustive enumeration (all N inputs)", class B
// "Property-tested over stated ranges", class C "Machine-checked proof (Dafny)" -- Tim's labels verbatim
// (methods.html). A generic "Formally Verified" badge is banned. Class C is granted only where a real,
// published Dafny proof exists -- chaingraph/fv/dafny/<tool_id>/ with a schema-valid proof-record.json
// whose four mechanical gates (verify, vacuity, mutation >= 0.80, twin replay) passed at build time.
//
// CHAINS AND WORKFLOWS: this badge is per-KERNEL only. A chain composed of a badged kernel plus
// non-pilot kernels must NEVER render or infer a chain-level FV badge -- an agreement between two
// runners (a chain's own hash-verify / differential check) is not a proof, and this module deliberately
// exposes no chain-level API. Verified 2026-08-14 (FV-BADGE-1): 3 of 363 chains include a pilot kernel
// (emir-reconciliation-and-lifecycle, mortgage-apr-accuracy-and-tolerance-cure, vop-liability-evidence)
// and none of their composer pages carry any formal-verification claim today -- their "verified"/"proof"
// occurrences are all the unrelated §16 DataIntegrityProof hash-verify UI. Do not add a chain-level badge
// without a real per-chain proof artifact to derive it from.
//
// DERIVATION, never authoring: each chaingraph/fv-pilot/<tool_id>.json record carries the class/label
// (Tim's pilot enrollment -- a one-time editorial fact, same as methods.html's own prose) plus a
// kernel_digest_at_authoring. This script recomputes sourceDigest() of the CURRENT kernel source and
// compares -- the badge is FRESH (shown) only when they match, DROPPED (never shown) the instant a kernel
// edit moves the digest. Nothing here re-authors class/label from a kernel edit; a stale kernel just loses
// its badge until a mechanical re-prove re-authors the record (re-prove = rerun the proof pipeline against
// the current bytes and refresh the record; no human step) -- same shape as classifyFloor() in
// check-fv-floor-coverage.mjs.
//
// Usage:
//   node scripts/check-fv-pilot-badge.mjs                 summary + exit 0 always (informational; a
//                                                           DROPPED badge is not a failure, it is the gate
//                                                           doing its job)
//   node scripts/check-fv-pilot-badge.mjs --list           print every pilot record + its derived state
//   node scripts/check-fv-pilot-badge.mjs --json            machine-readable derivation, one line per record
//   node scripts/check-fv-pilot-badge.mjs --check           exit 1 if any record's evidence_vector is
//                                                           shape/gate-invalid (FV-EVIDENCE-VECTOR-1), or
//                                                           if a named published proof fails its schema
//                                                           validation or its model/spec/kernel digest
//                                                           re-computation; badge freshness itself never
//                                                           fails this way (a stale badge is the gate
//                                                           doing its job, not an error)

import { readFileSync, existsSync, readdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const CG_DIR = resolve(REPO, 'chaingraph');
const PILOT_DIR = resolve(CG_DIR, 'fv-pilot');
const KDIR = resolve(CG_DIR, 'kernels');

const ALLOWED_CLASSES = new Set(['A', 'B', 'C']);

// ── classifyPilotStatus ──────────────────────────────────────────────────────────────────────────
// Pure function: given a pilot record ({tool_id, class, label, kernel_digest_at_authoring}), the CURRENT
// kernel source text (or null if the kernel is gone), and the canonical sourceDigest() function, return
// the derived badge state. Injectable so a self-test can exercise both fresh and stale paths without
// touching disk (mirrors classifyFloor() in check-fv-floor-coverage.mjs).
export async function classifyPilotStatus(record, kernelSource, sourceDigestFn) {
  if (!ALLOWED_CLASSES.has(record.class)) {
    return { tool_id: record.tool_id, badge: false, state: 'invalid-class', reason: `record class "${record.class}" is not one of A/B/C` };
  }
  if (kernelSource == null) {
    return { tool_id: record.tool_id, badge: false, state: 'missing-kernel', reason: `no kernel found for ${record.tool_id}` };
  }
  const current = await sourceDigestFn(kernelSource);
  if (current !== record.kernel_digest_at_authoring) {
    return {
      tool_id: record.tool_id, badge: false, state: 'stale',
      reason: `kernel_digest_at_authoring (${record.kernel_digest_at_authoring}) does not match the kernel as it stands now (${current}) -- the kernel moved since the proof was made, so the badge is dropped until a mechanical re-prove reruns the pipeline against the current bytes and refreshes the record`,
      recorded: record.kernel_digest_at_authoring, current,
    };
  }
  return { tool_id: record.tool_id, badge: true, state: 'fresh', class: record.class, label: record.label, reason: 'kernel_digest_at_authoring matches sourceDigest() of the current kernel' };
}

// ── validateEvidenceVector ───────────────────────────────────────────────────────────────────────
// FV-EVIDENCE-VECTOR-1. Pure shape/existence validator, never a re-execution engine. Every field that
// claims a script must name one, and that script must actually exist in this repo -- a field pointing at
// nothing (a typo, a path in a different repo, an invented gate) fails here. This does NOT re-run the
// named gates and re-derive their counts; it catches fabrication and drift in the vector's own shape, the
// mechanical bar this row's positive control asks for (SO #34: never trust a self-attested value with no
// re-runnable gate). existsFn is injectable so the selftest never touches real disk.
export function validateEvidenceVector(record, { existsFn = existsSync, repoRoot = REPO } = {}) {
  const errors = [];
  const ev = record.evidence_vector;
  if (ev == null || typeof ev !== 'object') {
    return { valid: false, errors: ['evidence_vector is missing or not an object'] };
  }

  const gatePath = (p) => resolve(repoRoot, p);
  function checkGate(path, label) {
    if (typeof path !== 'string' || path.trim() === '') { errors.push(`${label}: gate is missing or not a string`); return; }
    if (!existsFn(gatePath(path))) { errors.push(`${label}: gate "${path}" does not exist in this repo`); }
  }

  if (ev.authoritative_vectors != null) {
    const av = ev.authoritative_vectors;
    if (!Number.isInteger(av.count) || av.count < 0) errors.push('authoritative_vectors.count must be a non-negative integer');
    if (typeof av.source !== 'string' || av.source.trim() === '') errors.push('authoritative_vectors.source must be a non-empty string');
    checkGate(av.gate, 'authoritative_vectors');
  }

  if (ev.oracle_independence != null && !['structural', 'none'].includes(ev.oracle_independence)) {
    errors.push(`oracle_independence must be "structural" or "none", got "${ev.oracle_independence}"`);
  }

  if (ev.metamorphic_relations != null) {
    if (!Array.isArray(ev.metamorphic_relations)) {
      errors.push('metamorphic_relations must be an array');
    } else {
      ev.metamorphic_relations.forEach((rel, i) => {
        if (typeof rel.relation !== 'string' || rel.relation.trim() === '') errors.push(`metamorphic_relations[${i}].relation must be a non-empty string`);
        if (!Number.isInteger(rel.cases) || rel.cases < 0) errors.push(`metamorphic_relations[${i}].cases must be a non-negative integer`);
        if (!Number.isInteger(rel.divergences) || rel.divergences < 0) errors.push(`metamorphic_relations[${i}].divergences must be a non-negative integer`);
        checkGate(rel.gate, `metamorphic_relations[${i}]`);
      });
    }
  }

  if (ev.machine_proof != null) {
    const ALLOWED_KINDS = new Set(['dafny', 'enumeration', 'property+hand-proof']);
    if (!ALLOWED_KINDS.has(ev.machine_proof.kind)) errors.push(`machine_proof.kind must be one of dafny/enumeration/property+hand-proof, got "${ev.machine_proof.kind}"`);
    // A machine proof that names a published artifact must name a folder that exists in this repo,
    // plus the digest of the proof record it cites (SO #34: a claim with no re-runnable gate does
    // not go in the vector). Records whose machine proof predates the published-proof tree carry
    // no artifact field and stay valid under the original shape.
    if (ev.machine_proof.artifact != null) {
      if (typeof ev.machine_proof.artifact !== 'string' || ev.machine_proof.artifact.trim() === '') {
        errors.push('machine_proof.artifact must be a non-empty folder path');
      } else if (!existsFn(gatePath(ev.machine_proof.artifact))) {
        errors.push(`machine_proof: artifact "${ev.machine_proof.artifact}" does not exist in this repo`);
      }
      if (!/^sha256:[0-9a-f]{64}$/.test(String(ev.machine_proof.proof_record_digest || ''))) {
        errors.push('machine_proof.proof_record_digest must be "sha256:" followed by 64 hex characters');
      }
    }
  }

  if (ev.human_signature != null) {
    if (!['signed', 'none'].includes(ev.human_signature.status)) errors.push(`human_signature.status must be "signed" or "none", got "${ev.human_signature.status}"`);
  }

  return { valid: errors.length === 0, errors };
}

// ── validateAgainstJsonSchema ───────────────────────────────────────────────────────────────────
// The same draft-2020-12 SUBSET chaingraph/standard/schema-validate.mjs implements (type, required,
// properties, additionalProperties, enum, const, pattern, items, minItems/maxItems, minLength,
// minimum, $ref to local $defs) -- duplicated here, zero-dependency, because the badge gate must
// stand alone in CI and schema-validate.mjs validates the v0.4 artifact, not proof records.
function validateAgainstJsonSchema(schema, data, root, path, errs) {
  if (schema.$ref) {
    const def = schema.$ref.split('/').reduce((acc, part) => (part === '#' || acc == null) ? (part === '#' ? root : null) : acc[part], root);
    if (def == null) { errs.push(`${path}: unresolved $ref ${schema.$ref}`); return; }
    return validateAgainstJsonSchema(def, data, root, path, errs);
  }
  if (schema.const !== undefined && JSON.stringify(data) !== JSON.stringify(schema.const)) {
    errs.push(`${path}: expected const ${JSON.stringify(schema.const)}`);
  }
  if (schema.enum && !schema.enum.some((v) => JSON.stringify(v) === JSON.stringify(data))) {
    errs.push(`${path}: ${JSON.stringify(data)} not in enum [${schema.enum.join(', ')}]`);
  }
  const t = Array.isArray(schema.type) ? schema.type : (schema.type ? [schema.type] : null);
  if (t) {
    const isInt = typeof data === 'number' && Number.isInteger(data);
    const actual = Array.isArray(data) ? 'array' : data === null ? 'null' : typeof data;
    const okTypes = t.filter((tt) => (tt === 'integer' ? isInt : tt === actual));
    if (okTypes.length === 0) errs.push(`${path}: expected type ${t.join('|')}, got ${actual}${isInt ? ' (integer)' : ''}`);
  }
  if (typeof data === 'string') {
    if (schema.minLength !== undefined && data.length < schema.minLength) errs.push(`${path}: shorter than minLength ${schema.minLength}`);
    if (schema.pattern !== undefined && !new RegExp(schema.pattern).test(data)) errs.push(`${path}: does not match pattern ${schema.pattern}`);
  }
  if (typeof data === 'number' && schema.minimum !== undefined && !(data >= schema.minimum)) {
    errs.push(`${path}: ${data} below minimum ${schema.minimum}`);
  }
  if (Array.isArray(data)) {
    if (schema.minItems !== undefined && data.length < schema.minItems) errs.push(`${path}: fewer than minItems ${schema.minItems}`);
    if (schema.maxItems !== undefined && data.length > schema.maxItems) errs.push(`${path}: more than maxItems ${schema.maxItems}`);
    if (schema.items) data.forEach((item, i) => validateAgainstJsonSchema(schema.items, item, root, `${path}[${i}]`, errs));
  }
  if (data != null && typeof data === 'object' && !Array.isArray(data) && schema.type !== 'string') {
    for (const req of schema.required || []) {
      if (!(req in data)) errs.push(`${path}: missing required property "${req}"`);
    }
    for (const [key, sub] of Object.entries(schema.properties || {})) {
      if (key in data) validateAgainstJsonSchema(sub, data[key], root, `${path}.${key}`, errs);
    }
    if (schema.additionalProperties === false) {
      const allowed = new Set(Object.keys(schema.properties || {}));
      for (const key of Object.keys(data)) {
        if (!allowed.has(key)) errs.push(`${path}: additional property "${key}" is not allowed`);
      }
    }
  }
}

// ── checkPublishedProof ──────────────────────────────────────────────────────────────────────────
// For a pilot record whose machine_proof names a published artifact folder: validate the folder's
// proof-record.json against chaingraph/fv/dafny/proof-record.schema.json, recompute the model/spec
// digests against the published bytes, and recompute the kernel digest the proof was made against.
// Injectable I/O so a self-test can exercise pass and fail paths without touching disk.
export async function checkPublishedProof(record, opts) {
  const {
    repoRoot = REPO,
    existsFn = existsSync,
    readFileFn = (p) => readFileSync(p, 'utf8'),
    sha256Fn = null,
    sourceDigestFn = null,
    kernelSource = null,
  } = opts || {};
  const errors = [];
  const artifact = record?.evidence_vector?.machine_proof?.artifact;
  if (artifact == null) return { checked: false, valid: true, errors: ['no published machine_proof artifact'] };
  if (sha256Fn == null || sourceDigestFn == null) return { checked: false, valid: false, errors: ['sha256Fn and sourceDigestFn are required for a published artifact'] };

  let schema;
  try {
    schema = JSON.parse(readFileFn(resolve(repoRoot, 'chaingraph', 'fv', 'dafny', 'proof-record.schema.json')));
  } catch (e) {
    return { checked: false, valid: false, errors: [`proof-record schema unreadable: ${e.message}`] };
  }
  const recPath = resolve(repoRoot, artifact, 'proof-record.json');
  let rec;
  try {
    rec = JSON.parse(readFileFn(recPath));
  } catch (e) {
    return { checked: false, valid: false, errors: [`proof-record.json unreadable: ${e.message}`] };
  }
  const schemaErrs = [];
  validateAgainstJsonSchema(schema, rec, schema, '', schemaErrs);
  if (schemaErrs.length) return { checked: true, valid: false, errors: schemaErrs.map((e) => `schema: ${e}`) };

  if (rec.tool_id !== record.tool_id) errors.push(`proof-record.tool_id ${rec.tool_id} does not match the pilot record ${record.tool_id}`);
  if (typeof rec.model_path !== 'string' || rec.model_path === '') {
    return { checked: true, valid: false, errors: ['proof-record.model_path missing'] };
  }
  const modelPath = resolve(repoRoot, rec.model_path);
  if (!existsFn(modelPath)) errors.push(`model_path ${rec.model_path} does not exist`);
  else if (sha256Fn(modelPath) !== rec.model_digest) errors.push(`model_digest does not match the published model.dfy bytes`);
  const specPath = resolve(repoRoot, artifact, 'spec.md');
  if (!existsFn(specPath)) errors.push('spec.md missing from the published proof folder');
  else if (sha256Fn(specPath) !== rec.spec_digest) errors.push('spec_digest does not match the published spec.md bytes');
  if (sha256Fn(recPath) !== record.evidence_vector.machine_proof.proof_record_digest) errors.push('machine_proof.proof_record_digest does not match the sha256 of proof-record.json bytes');
  if (kernelSource != null) {
    const current = await sourceDigestFn(kernelSource);
    if (current !== rec.kernel_digest) errors.push(`kernel_digest in the proof record (${rec.kernel_digest}) does not match sourceDigest() of the current kernel (${current})`);
  }
  return { checked: true, valid: errors.length === 0, errors };
}

// ── deriveFvPilotBadges ──────────────────────────────────────────────────────────────────────────
// Reads every chaingraph/fv-pilot/*.json record, recomputes freshness against the live kernel tree.
// readKernelSource/sourceDigestFn are injectable for testing.
export async function deriveFvPilotBadges(readKernelSource, sourceDigestFn) {
  if (!existsSync(PILOT_DIR)) return [];
  const files = readdirSync(PILOT_DIR).filter((f) => f.endsWith('.json'));
  const out = [];
  for (const f of files) {
    const record = JSON.parse(readFileSync(resolve(PILOT_DIR, f), 'utf8'));
    const kernelSource = readKernelSource(record.tool_id);
    const status = await classifyPilotStatus(record, kernelSource, sourceDigestFn);
    status.evidenceVector = validateEvidenceVector(record);
    out.push(status);
  }
  return out.sort((a, b) => a.tool_id.localeCompare(b.tool_id));
}

// ── CLI entry point ──────────────────────────────────────────────────────────────────────────────
const IS_MAIN = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (IS_MAIN) {
  const { sourceDigest } = await import(pathToFileURL(resolve(KDIR, '_buildid.mjs')).href);
  function readKernelSource(tool_id) {
    const p = resolve(KDIR, `${tool_id}.kernel.mjs`);
    return existsSync(p) ? readFileSync(p, 'utf8') : null;
  }

  const results = await deriveFvPilotBadges(readKernelSource, sourceDigest);
  const fresh = results.filter((r) => r.badge);
  const dropped = results.filter((r) => !r.badge);

  // Published-proof cross-checks: for every record whose machine_proof names a published
  // artifact folder, validate the proof record against its schema and recompute every digest
  // it cites against the bytes in this tree. Checked records fail --check on any mismatch.
  const sha256Fn = (p) => 'sha256:' + createHash('sha256').update(readFileSync(p)).digest('hex');
  const recordById = new Map(readdirSync(PILOT_DIR).filter((f) => f.endsWith('.json')).map((f) => {
    const rec = JSON.parse(readFileSync(resolve(PILOT_DIR, f), 'utf8'));
    return [rec.tool_id, rec];
  }));
  let checkedProofs = 0;
  for (const r of results) {
    const rec = recordById.get(r.tool_id);
    if (rec?.evidence_vector?.machine_proof?.artifact == null) continue;
    const pc = await checkPublishedProof(rec, { sha256Fn, sourceDigestFn: sourceDigest, kernelSource: readKernelSource(r.tool_id) });
    r.proofRecord = pc;
    if (pc.checked) checkedProofs++;
  }

  if (process.argv.includes('--json')) {
    console.log(JSON.stringify(results, null, 2));
  } else if (process.argv.includes('--list')) {
    for (const r of results) {
      console.log(r.badge ? `  BADGE:   ${r.tool_id} — class ${r.class} — ${r.label}` : `  DROPPED: ${r.tool_id} — ${r.state} — ${r.reason}`);
      console.log(r.evidenceVector?.valid ? `           evidence_vector: valid` : `           evidence_vector: INVALID — ${r.evidenceVector?.errors?.join('; ')}`);
      if (r.proofRecord?.checked) {
        console.log(r.proofRecord.valid ? `           published proof: valid (schema + model/spec/kernel digests)` : `           published proof: INVALID — ${r.proofRecord.errors.join('; ')}`);
      }
    }
  }
  const evInvalid = results.filter((r) => !r.evidenceVector?.valid);
  const proofInvalid = results.filter((r) => r.proofRecord?.checked && !r.proofRecord.valid);
  console.log(`\nFV pilot badges (per-kernel tier, distinct from PBT-floor tier) — ${fresh.length}/${results.length} badge-eligible, ${dropped.length} dropped.`);
  console.log(`Evidence vectors — ${results.length - evInvalid.length}/${results.length} valid.`);
  console.log(`Published proofs — ${checkedProofs - proofInvalid.length}/${checkedProofs} named artifacts checked (schema, model/spec/kernel digests).`);
  if (evInvalid.length) {
    for (const r of evInvalid) console.error(`  ✗ ${r.tool_id}: ${r.evidenceVector.errors.join('; ')}`);
  }
  for (const r of proofInvalid) {
    console.error(`  ✗ ${r.tool_id} published proof: ${r.proofRecord.errors.join('; ')}`);
  }
  // Plain invocation stays informational (exit 0 always, unchanged contract); --check is the CI gate.
  if (process.argv.includes('--check') && (evInvalid.length || proofInvalid.length)) process.exit(1);
  process.exit(0);
}
