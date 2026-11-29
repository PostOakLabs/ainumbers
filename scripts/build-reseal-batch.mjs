#!/usr/bin/env node
// build-reseal-batch.mjs — §18 RE-SEAL BATCH BUILDER (RISC0-310-R5-BATCH-ROUTE-1).
//
// Reads re-seal store records (<node>.receipt.json: the new compute_proof, the new risc0 compute_images entry,
// the entries it replaces, the proved input, fixture presence, per-node checks) and splices them into a tree by
// TEXT SURGERY, keeping each file's own formatting:
//   - the shard's compute_proof (seal + imageId; + journal for catch-up),
//   - the shard's risc0 compute_images entry, REPLACED (every old risc0 entry removed, exactly one written),
//   - the standalone chaingraph/kernels/fixtures/compute-proof/<id>.receipt.json, where one exists.
// Nothing else: no monolith, bundle, quarantine, baseline or compute_proof_ready change. The node page's
// PROOF-LINKS block comes from PR Autofix after the push.
//
// Every planned node is run through scripts/check-reseal-batch.mjs's evaluateNode (S1-S5 / C1-C5) against the
// tree before anything is written; any failing node aborts the write.
//
// FIRST PROOF (RISC0-310-R5-FIRSTPROOF-GATE-1). A store record whose node has NO base receipt in the tree is a first
// proof. It rides only a `--class firstproof` batch (its own batches, never mixed, <= 12 nodes to start), where the
// gate's F1-F5 judge it; under any other --class / --nodes run it is refused, as before. Its splice ADDS the
// compute_proof key, adds the risc0 compute_images entry, moves compute_proof_ready 'deferred' -> 'ready' and drops
// deferred_reason (the only bookkeeping F5 allows); the result is parsed back and must equal the planned shard.
//
// Batch rules (R5 plan): same-bytes, catch-up and first-proof never mix; same-bytes <= 33 nodes (start 10, then 25,
// then 33), catch-up <= 12, first-proof <= 12. Never batched: art-02, art-08, art-99, qfa-02 (stale kernel-digest record; kernel lane), the
// nodes in scripts/recompute-equality-quarantine.json (proved last, listed separately), any node with an open
// kernel PR. §25 private-input nodes are allowed and carry the "seal + image id only" verdict line.
//
// Usage:
//   node scripts/build-reseal-batch.mjs --store <dir> --class same|catchup|firstproof --size <n>    [--dry]
//   node scripts/build-reseal-batch.mjs --store <dir> --nodes <id,id,...> [--class firstproof]    [--dry]
//   ... --write --branch <name>      create <name> off HEAD in --root, write the files, commit them (no push)
//   --root <tree>                    target tree (default: this repo)
//   --skip-open-pr-check             dry mode only: skip the gh open-kernel-PR lookup (offline)// Default is --dry: prints the file list and per-node rule results, writes nothing.

import { readFileSync, writeFileSync, existsSync, readdirSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';
import { sourceDigest } from '../chaingraph/kernels/_buildid.mjs';
import { verifySealReport, CURRENT_IMAGE_IDS } from '../chaingraph/kernels/_computeproof.mjs';
import { recomputeJournalOutput } from './recompute-lib.mjs';
import { isPrivateInputKernel } from './check-recompute-equality.mjs';
import { evaluateNode, jcs, NODES_DIR, KERNELS_DIR, RECEIPT_FIXTURE_DIR, QUARANTINE_REL } from './check-reseal-batch.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
export const MAX_SAME = 33;
export const MAX_CATCHUP = 12;
export const MAX_FIRSTPROOF = 12;
export const NEVER_BATCH_PREFIXES = ['art-02-', 'art-08-', 'art-99-', 'qfa-02-'];

// ── JSON text surgery (pure) ───────────────────────────────────────────────────────────────────────────
// Scan a JSON text and return the [start, end) span of the value of a TOP-LEVEL key of the root object.
export function topLevelValueSpan(text, key) {
  let i = 0; let depth = 0;
  const n = text.length;
  const skipString = (p) => { p++; while (p < n) { if (text[p] === '\\') p += 2; else if (text[p] === '"') return p + 1; else p++; } throw new Error('unterminated string'); };
  const valueEnd = (p) => {
    if (text[p] === '"') return skipString(p);
    if (text[p] === '{' || text[p] === '[') {
      let d = 0;
      while (p < n) {
        const c = text[p];
        if (c === '"') { p = skipString(p); continue; }
        if (c === '{' || c === '[') d++;
        else if (c === '}' || c === ']') { d--; if (d === 0) return p + 1; }
        p++;
      }
      throw new Error('unbalanced value');
    }
    while (p < n && !/[,}\]\s]/.test(text[p])) p++;
    return p;
  };
  while (i < n) {
    const c = text[i];
    if (c === '"') {
      const end = skipString(i);
      if (depth === 1) {
        let j = end; while (j < n && /\s/.test(text[j])) j++;
        if (text[j] === ':') {
          const k = JSON.parse(text.slice(i, end));
          j++; while (j < n && /\s/.test(text[j])) j++;
          const vEnd = valueEnd(j);
          if (k === key) return [j, vEnd];
          i = vEnd; continue;
        }
      }
      i = end; continue;
    }
    if (c === '{' || c === '[') depth++;
    else if (c === '}' || c === ']') depth--;
    i++;
  }
  return null;
}

// The serialisation styles a value may be written in. indentPrefix = whitespace before the key on its line.
// exp2 variants (RISC0-310-R5-BUILDER-SERIAL-2): exponent tokens padded to two digits — art-325-tvm-irr and
// art-326-tvm-xirr write `"tolerance": 1e-09` where JSON.stringify emits `1e-9` (Python-repr convention).
// Padding is applied to number tokens OUTSIDE strings only, and every candidate is still gated on byte equality
// in restyle, so a text the padded form does not reproduce exactly keeps the refusal.
const padExp = (s) => {
  let out = ''; let i = 0;
  while (i < s.length) {
    if (s[i] === '"') {
      let j = i + 1;
      while (j < s.length) { if (s[j] === '\\') j += 2; else if (s[j] === '"') { j++; break; } else j++; }
      out += s.slice(i, j); i = j; continue;
    }
    let j = i;
    while (j < s.length && s[j] !== '"') j++;
    out += s.slice(i, j).replace(/([eE][-+])(\d)(?![\d])/g, '$10$2');
    i = j;
  }
  return out;
};
const STYLES = [
  { name: 'compact', fmt: (v) => JSON.stringify(v) },
  { name: 'compact-spaced', fmt: (v) => JSON.stringify(v).replace(/","/g, '", "').replace(/":/g, '": ') },
  ...[2, 4, '\t'].map((ind) => ({ name: `indent-${ind === '\t' ? 'tab' : ind}`, ind })),
].flatMap((s) => [s, { ...s, name: `${s.name}-exp2`, padExp: true }]);
function render(style, v, prefix) {
  const out = style.fmt ? style.fmt(v)
    : JSON.stringify(v, null, style.ind).split('\n').map((l, i) => (i === 0 ? l : prefix + l)).join('\n');
  return style.padExp ? padExp(out) : out;
}
// The whitespace before the closing bracket of a multi-line value (its last line), or null for a one-line value.
export function closingPrefix(text) {
  const nl = text.lastIndexOf('\n');
  if (nl < 0) return null;
  const m = /^[ \t]*/.exec(text.slice(nl + 1));
  return m[0];
}
// Find the style that reproduces `oldText` from `oldValue`; render `newValue` in it. Throws when none matches.
// Prefixes tried, in order: the key's line prefix (the original rule), then the closing bracket's own prefix
// (RISC0-310-R5-BUILDER-SERIAL-1: art-123..134, 189, 190, 195..197 carry a 2-space value whose continuation lines
// are indented from the closing bracket's column, not the key's). When the key prefix reproduces a multi-line value
// the two prefixes are equal, so the second candidate never changes the output for a text the first rule matched.
// Styles tried in the same order with the padded-exponent variants after their plain forms, so a text an earlier
// candidate reproduces is unaffected (RISC0-310-R5-BUILDER-SERIAL-2: art-325/art-326 `tolerance: 1e-09`).
// Every candidate must reproduce `oldText` byte for byte before anything is rendered; anything else is refused.
export function restyle(oldText, oldValue, newValue, prefix) {
  const prefixes = [prefix];
  const cp = closingPrefix(oldText);
  if (cp != null && cp !== prefix) prefixes.push(cp);
  for (const p of prefixes) for (const s of STYLES) if (render(s, oldValue, p) === oldText) return render(s, newValue, p);
  throw new Error('no known serialisation style reproduces the original text; refusing to rewrite it');
}
const linePrefix = (text, pos) => { const ls = text.lastIndexOf('\n', pos - 1) + 1; return (text.slice(ls, pos).match(/^\s*/) || [''])[0]; };

export function replaceTopLevel(text, key, newValue) {
  const span = topLevelValueSpan(text, key);
  if (!span) throw new Error(`top-level key "${key}" not found`);
  const [s, e] = span;
  const oldText = text.slice(s, e);
  const keyPos = text.lastIndexOf(`"${key}"`, s);
  const out = restyle(oldText, JSON.parse(oldText), newValue, linePrefix(text, keyPos));
  return text.slice(0, s) + out + text.slice(e);
}

// Plan the new shard/fixture objects from a base shard and a store record. Pure.
export function planNode(baseShard, rec) {
  const b = baseShard.compute_proof;
  if (!b) throw new Error('base shard has no compute_proof');
  const nc = rec.compute_proof;
  // journal text is kept when it is unchanged (same-bytes); the gate, not this flag, decides the class
  const sameBytes = jcs(nc.journal) === jcs(b.journal);
  const headCp = { ...b, imageId: nc.imageId, seal: nc.seal };
  if (!sameBytes) headCp.journal = nc.journal;
  const images = Array.isArray(baseShard.compute_images) ? baseShard.compute_images : [];
  const firstR0 = images.findIndex((e) => e?.system === 'risc0');
  const kept = images.filter((e) => e?.system !== 'risc0');
  const newEntry = rec.compute_images_risc0;
  const headImages = firstR0 < 0 ? [...kept, newEntry] : [...kept.slice(0, firstR0), newEntry, ...kept.slice(firstR0)];
  // the store must describe THIS tree: the entries it replaces are exactly the base risc0 entries
  const baseR0 = images.filter((e) => e?.system === 'risc0');
  const staleStore = jcs(baseR0.map((e) => e.image_id).sort()) !== jcs((rec.replaces_risc0 || []).map((e) => e.image_id).sort());
  return { sameBytes, headCp, headImages, staleStore, removedRisc0: baseR0.length };
}

export function spliceShardText(text, plan) {
  let t = replaceTopLevel(text, 'compute_proof', plan.headCp);
  t = replaceTopLevel(t, 'compute_images', plan.headImages);
  return t;
}
// Remove a TOP-LEVEL key (and the comma that joins it) from a JSON text. Pure.
export function removeTopLevelKey(text, key) {
  const span = topLevelValueSpan(text, key);
  if (!span) return text;
  const keyPos = text.lastIndexOf(`"${key}"`, span[0]);
  let s = keyPos; while (s > 0 && /\s/.test(text[s - 1])) s--;
  if (text[s - 1] === ',') return text.slice(0, s - 1) + text.slice(span[1]);
  // first key: drop the trailing comma and the whitespace up to the next key instead
  let e = span[1]; while (e < text.length && /\s/.test(text[e])) e++;
  if (text[e] === ',') { e++; while (e < text.length && /\s/.test(text[e])) e++; }
  return text.slice(0, keyPos) + text.slice(e);
}

// Append a TOP-LEVEL key as the root object's last member, indented like the first key, value in 2-space style. Pure.
export function appendTopLevelKey(text, key, value) {
  const close = text.lastIndexOf('}');
  if (close < 0) throw new Error('no root object');
  let p = close; while (p > 0 && /\s/.test(text[p - 1])) p--;
  const firstKey = text.indexOf('"', text.indexOf('{'));
  const prefix = linePrefix(text, firstKey);
  const rendered = JSON.stringify(value, null, 2).split('\n').map((l, i) => (i === 0 ? l : prefix + l)).join('\n');
  const sep = text[p - 1] === '{' ? '' : ',';
  return `${text.slice(0, p)}${sep}\n${prefix}${JSON.stringify(key)}: ${rendered}${text.slice(p)}`;
}

// Plan a FIRST PROOF from a base shard with no compute_proof and a store record. Pure.
export function planFirstProof(baseShard, rec) {
  if (baseShard.compute_proof) throw new Error('base shard already has a compute_proof (not a first proof)');
  const headCp = rec.compute_proof;
  const images = Array.isArray(baseShard.compute_images) ? baseShard.compute_images : [];
  const baseR0 = images.filter((e) => e?.system === 'risc0');
  const headImages = [...images.filter((e) => e?.system !== 'risc0'), rec.compute_images_risc0];
  const staleStore = jcs(baseR0.map((e) => e.image_id).sort()) !== jcs((rec.replaces_risc0 || []).map((e) => e.image_id).sort());
  const headShard = { ...baseShard, compute_images: headImages, compute_proof: headCp };
  if (baseShard.compute_proof_ready === 'deferred') headShard.compute_proof_ready = 'ready';
  delete headShard.deferred_reason;
  return { sameBytes: false, firstProof: true, headCp, headImages, headShard, staleStore, removedRisc0: baseR0.length };
}

export function spliceFirstProofText(text, plan) {
  let t = replaceTopLevel(text, 'compute_images', plan.headImages);
  if (topLevelValueSpan(t, 'compute_proof_ready') && plan.headShard.compute_proof_ready !== undefined) t = replaceTopLevel(t, 'compute_proof_ready', plan.headShard.compute_proof_ready);
  t = removeTopLevelKey(t, 'deferred_reason');
  t = appendTopLevelKey(t, 'compute_proof', plan.headCp);
  // the surgery must produce exactly the planned shard, or nothing is written
  if (jcs(JSON.parse(t)) !== jcs(plan.headShard)) throw new Error('first-proof splice does not reproduce the planned shard; refusing to rewrite it');
  return t;
}

export function spliceFixtureText(text, headCp) {
  const trail = (text.match(/\s*$/) || [''])[0];
  const body = text.slice(0, text.length - trail.length);
  return restyle(body, JSON.parse(body), headCp, '') + trail;
}

// ── CLI ────────────────────────────────────────────────────────────────────────────────────────────────
function git(args, root) { return execFileSync('git', args, { cwd: root, env: gitEnv(), maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'pipe'] }).toString(); }
const readOrNull = (p) => (existsSync(p) ? readFileSync(p, 'utf8') : null);

function openKernelPrIds() {
  const prs = JSON.parse(execFileSync('gh', ['pr', 'list', '-R', 'PostOakLabs/ainumbers', '--state', 'open', '--limit', '300', '--json', 'number,files'], { encoding: 'utf8', maxBuffer: 64 << 20 }));
  const ids = new Map();
  for (const p of prs) {
    let files = (p.files || []).map((f) => f.path);
    // `--json files` stops at 100: page the REST files list for the full set; if that fails, mark the PR (fail closed)
    if (files.length >= 100) {
      try {
        files = execFileSync('gh', ['api', '--paginate', `repos/PostOakLabs/ainumbers/pulls/${p.number}/files?per_page=100`, '--jq', '.[].filename'], { encoding: 'utf8', maxBuffer: 64 << 20 }).split('\n').filter(Boolean);
      } catch { ids.set(`#cap:${p.number}`, p.number); }
    }
    for (const f of files) { const m = /^chaingraph\/kernels\/([^/]+)\.kernel\.mjs$/.exec(f); if (m) ids.set(m[1], p.number); }
  }
  return ids;
}

async function main() {
  const argv = process.argv.slice(2);
  const arg = (k) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : undefined; };
  const store = arg('--store');
  const root = resolve(arg('--root') ?? REPO);
  const write = argv.includes('--write');
  const branch = arg('--branch');
  if (!store || !existsSync(store)) { console.error('✗ --store <dir> is required and must exist'); process.exit(2); }
  if (write && !branch) { console.error('✗ --write needs --branch <name>'); process.exit(2); }
  if (write && argv.includes('--skip-open-pr-check')) { console.error('✗ --skip-open-pr-check is dry-mode only'); process.exit(2); }

  const records = new Map();
  for (const f of readdirSync(store).filter((x) => x.endsWith('.receipt.json'))) {
    try { const r = JSON.parse(readFileSync(resolve(store, f), 'utf8')); if (r?.node) records.set(r.node, r); } catch { /* unreadable record: skipped, never batched */ }
  }
  const quarantine = JSON.parse(readOrNull(resolve(root, QUARANTINE_REL)) ?? '{"nodes":[]}');
  const qset = new Set((quarantine.nodes ?? []).map((q) => q.tool_id));
  let openPr = new Map();
  if (!argv.includes('--skip-open-pr-check')) {
    openPr = openKernelPrIds();
    const capped = [...openPr.keys()].filter((k) => k.startsWith('#cap:'));
    if (capped.length) {
      const msg = `open PR(s) over gh's 100-file cap whose full file list could not be read: ${capped.map((k) => k.slice(5)).join(', ')}; check them before batching`;
      if (write) { console.error(`✗ ${msg}`); process.exit(1); }
      console.error(`  ⚠ ${msg} (dry run continues; --write refuses)`);
    }
  }

  const excluded = [];
  const exclude = (id) => {
    if (NEVER_BATCH_PREFIXES.some((p) => id.startsWith(p))) return 'never batched (stale kernel-digest record; kernel lane)';
    if (qset.has(id)) return 'quarantined (proved last, listed separately)';
    if (openPr.has(id)) return `open kernel PR #${openPr.get(id)}`;
    const r = records.get(id);
    if (!r) return 'no store record';
    if (r.verdict !== 'PASS') return `store verdict ${r.verdict}`;
    return null;
  };
  let ids;
  const klassArg = arg('--class');
  const firstProofMode = klassArg === 'firstproof';
  // does the tree's shard for this node carry a receipt? (first proofs have none)
  const hasBaseReceipt = (id) => { const t = readOrNull(resolve(root, NODES_DIR, `${id}.json`)); try { return !!(t && JSON.parse(t).compute_proof); } catch { return true; } };
  if (arg('--nodes')) {
    if (klassArg && !firstProofMode) { console.error('✗ with --nodes, --class accepts only firstproof'); process.exit(2); }
    ids = arg('--nodes').split(',').map((s) => s.trim()).filter(Boolean);
  } else {
    if (!['same', 'catchup', 'firstproof'].includes(klassArg)) { console.error('✗ give --nodes <ids> or --class same|catchup|firstproof --size <n>'); process.exit(2); }
    const size = Number(arg('--size'));
    if (!Number.isInteger(size) || size < 1) { console.error('✗ --size <n> must be a positive integer'); process.exit(2); }
    ids = [];
    for (const id of [...records.keys()].sort()) {
      // first proofs are selected by the TREE (no base receipt), re-seals by the store's class
      if (firstProofMode ? hasBaseReceipt(id) : records.get(id).class !== klassArg) continue;
      const why = exclude(id);
      if (why) { excluded.push({ id, why }); continue; }
      ids.push(id);
      if (ids.length >= size) break;
    }
  }

  const deps = {
    sourceDigest, verifySealReport, currentIds: CURRENT_IMAGE_IDS,
    recompute: (id, cp) => recomputeJournalOutput({ tool_id: id, compute_proof: cp }, { kernelsDir: resolve(root, KERNELS_DIR), fixturesDir: resolve(root, KERNELS_DIR, 'fixtures') }),
  };
  const plans = []; let bad = 0;
  for (const id of ids) {
    const why = exclude(id);
    if (why) { excluded.push({ id, why }); continue; }
    const rec = records.get(id);
    const shardRel = `${NODES_DIR}/${id}.json`;
    const fixRel = `${RECEIPT_FIXTURE_DIR}/${id}.receipt.json`;
    const shardText = readOrNull(resolve(root, shardRel));
    if (shardText == null) { excluded.push({ id, why: `no shard ${shardRel}` }); continue; }
    const base = JSON.parse(shardText);
    let plan; let newShardText; let newFixText = null;
    const fixText = readOrNull(resolve(root, fixRel));
    try {
      if (firstProofMode) {
        if (base.compute_proof) throw new Error('the tree already carries a receipt for this node; not a first proof (use --class same|catchup)');
        plan = planFirstProof(base, rec);
      } else {
        if (!base.compute_proof) throw new Error('no base receipt in the tree: a first proof rides only a --class firstproof batch');
        plan = planNode(base, rec);
      }
      if (plan.staleStore) throw new Error('store record replaces risc0 entries this tree does not carry (stale store vs tree)');
      newShardText = firstProofMode ? spliceFirstProofText(shardText, plan) : spliceShardText(shardText, plan);
      if (fixText != null) newFixText = spliceFixtureText(fixText, plan.headCp);
    } catch (e) { console.error(`  ✗ ${id}: ${e.message}`); bad++; continue; }
    const head = JSON.parse(newShardText);
    const kernelSrc = readOrNull(resolve(root, KERNELS_DIR, `${id}.kernel.mjs`));
    const r = await evaluateNode({
      id, base, head, kernelSrc, fixtureBase: fixText == null ? null : JSON.parse(fixText), fixtureHead: newFixText == null ? null : JSON.parse(newFixText),
      quarantined: qset.has(id), privateInput: kernelSrc != null && isPrivateInputKernel(kernelSrc),
    }, deps);
    const expectClass = r.klass === 'same-bytes' ? 'same' : r.klass === 'first-proof' ? 'firstproof' : 'catchup';
    const recClass = rec.class === 'first-proof' ? 'firstproof' : rec.class;
    if (recClass && recClass !== expectClass) r.failures.push({ rule: 'CLASS', msg: `store says ${rec.class}, the gate classes it ${r.klass}` });
    if (firstProofMode && r.klass !== 'first-proof') r.failures.push({ rule: 'CLASS', msg: `--class firstproof, but the gate classes it ${r.klass}` });
    plan.sameBytes = r.klass === 'same-bytes';
    plan.klass = expectClass;
    plans.push({ id, plan, shardRel, fixRel, newShardText, newFixText, result: r });
    if (r.failures.length) bad++;
  }
  const classes = new Set(plans.map((p) => p.plan.klass));
  const errs = [];
  if (classes.size > 1) errs.push(`classes are mixed (${[...classes].join(', ')}); batch same-bytes, catch-up and first-proof separately`);
  const nSame = plans.filter((p) => p.plan.klass === 'same').length;
  const nFirst = plans.filter((p) => p.plan.klass === 'firstproof').length;
  const nCatch = plans.length - nSame - nFirst;
  if (nSame > MAX_SAME) errs.push(`same-bytes batch of ${nSame} exceeds ${MAX_SAME}`);
  if (nCatch > MAX_CATCHUP) errs.push(`catch-up batch of ${nCatch} exceeds ${MAX_CATCHUP}`);
  if (nFirst > MAX_FIRSTPROOF) errs.push(`first-proof batch of ${nFirst} exceeds ${MAX_FIRSTPROOF}`);
  const files = plans.flatMap((p) => [p.shardRel, ...(p.newFixText != null ? [p.fixRel] : [])]);
  if (files.length >= 100) errs.push(`${files.length} files reaches the 100-file cap (auto-arm and the classifier fail closed there)`);

  console.log(`re-seal batch ${write ? 'WRITE' : 'DRY'} — root ${root} · ${plans.length} node(s) (same-bytes ${nSame}, catch-up ${nCatch}, first-proof ${nFirst}) · ${files.length} file(s)`);
  for (const p of plans) {
    console.log(`  ${p.result.verdict}${p.plan.removedRisc0 > 1 ? ` · replaced ${p.plan.removedRisc0} risc0 entries with one` : ''}`);
    for (const f of p.result.failures) console.log(`    ✗ ${f.rule}: ${f.msg}`);
  }
  for (const x of excluded) console.log(`  excluded ${x.id}: ${x.why}`);
  console.log('  files:');
  for (const f of files) console.log(`    ${f}`);
  for (const e of errs) console.error(`  ✗ ${e}`);
  if (bad || errs.length || !plans.length) {
    console.error(`✗ batch not buildable (${bad} failing node(s), ${errs.length} batch error(s)${plans.length ? '' : ', zero nodes'})`);
    process.exit(1);
  }
  if (!write) { console.log('✓ dry run: every planned node passes its rules; nothing written.'); return; }

  const dirty = git(['status', '--porcelain', '--untracked-files=no'], root).trim();
  if (dirty) { console.error('✗ --write needs a clean tree in --root'); process.exit(1); }
  git(['switch', '-c', branch], root);
  for (const p of plans) {
    writeFileSync(resolve(root, p.shardRel), p.newShardText);
    if (p.newFixText != null) writeFileSync(resolve(root, p.fixRel), p.newFixText);
  }
  git(['add', '--', ...files], root);
  const kind = nSame ? 'same-bytes' : nFirst ? 'first-proof' : 'catch-up';
  git(['commit', '-m', `${nFirst ? 'first-proof' : 're-seal'} batch (${kind}, ${plans.length} nodes): risc0 3.1.0 receipts\n\n${plans.map((p) => p.result.verdict).join('\n')}`], root);
  console.log(`✓ wrote and committed ${files.length} file(s) on ${branch} (not pushed). PR Autofix writes the PROOF-LINKS blocks after the push.`);
}

const IS_MAIN = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (IS_MAIN) await main();
