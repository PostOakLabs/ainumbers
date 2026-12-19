#!/usr/bin/env node
/**
 * scripts/gen-tieout-digests.mjs — tracked generator for the two vendored
 * kernel-digest snapshots (the Instinct #59 root cause: until now no tracked
 * generator owned either copy, so every kernel re-prove silently re-staled
 * them).
 *
 * Targets (updated identically from the same source of truth):
 *
 *   1. chaingraph/kernel-digests-snapshot.mjs  — KERNEL_DIGEST_LIST_STAMP +
 *      KERNEL_DIGEST_HEXES module (imported by chaingraph/verify.html).
 *   2. tools/848-tieout-workbench.html         — the __TIEOUT_SNAPSHOT region's
 *      embedded KERNEL_DIGEST_LIST_STAMP + KERNEL_DIGEST_HEXES block.
 *
 * Source of truth: registry/kernel/ on the tracked tree (one bare lower-case
 * <hex>.json per published kernel digest).
 *
 * Modes:
 *
 *   --write   regenerate the stamp and list regions of both targets in place.
 *             Everything outside those regions is preserved byte-for-byte
 *             (LF line endings, surrounding copy, ownership markers).
 *   --check   fail closed (exit 1) if either target's stamp or list region
 *             does not byte-equal the freshly rendered expectation, i.e. if
 *             either copy drifts from registry/kernel, from the registry stamp, or from the other copy. This is the default mode.
 *
 * Determinism: the stamp is derived from the last first-parent commit that
 * touched registry/kernel (10-char hash, full hash and that commit's UTC date),
 * never from tip HEAD or the wall clock, so the regen commit itself and any
 * later unrelated commit leave --check green. Zero dependencies beyond node and
 * git. Running --write twice is a no-op the second time.
 *
 * The focused selftest is scripts/gen-tieout-digests.selftest.mjs; the two
 * surface selftests (scripts/check-tieout-block.selftest.mjs and
 * scripts/check-tieout-workbench.selftest.mjs) hold the vendored lists to the
 * live registry on every run.
 *
 * Run: node scripts/gen-tieout-digests.mjs [--check|--write]
 */
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');

const HEX_RE = /^[0-9a-f]{64}$/;
const ENTRY_RE = /^  '([0-9a-f]{64})',$/;

/** Floor shared with the surface selftests' "implausibly small" guard. */
export const DEFAULT_MIN_ENTRIES = 700;

export const TARGETS = [
  {
    path: 'chaingraph/kernel-digests-snapshot.mjs',
    stampStart: 'export const KERNEL_DIGEST_LIST_STAMP = {',
    stampEnd: '};',
    listStart: 'export const KERNEL_DIGEST_HEXES = [',
    style: 'module',
  },
  {
    path: 'tools/848-tieout-workbench.html',
    stampStart: 'var KERNEL_DIGEST_LIST_STAMP = {',
    stampEnd: '  };',
    listStart: 'var KERNEL_DIGEST_HEXES = [',
    style: 'script',
  },
];

/** Sorted, validated list of published kernel digest hexes from registry/kernel. */
export function listRegistryDigests(registryDir, { minEntries = DEFAULT_MIN_ENTRIES } = {}) {
  const names = readdirSync(registryDir).filter((n) => n.endsWith('.json'));
  const hexes = names.map((n) => n.slice(0, -'.json'.length));
  for (const h of hexes) {
    if (!HEX_RE.test(h)) {
      throw new Error('registry/kernel holds a non-conforming file name: ' + h + '.json (expected bare lower-case sha256 hex)');
    }
  }
  hexes.sort(); // bytewise: entries are ASCII lower-case hex
  if (new Set(hexes).size !== hexes.length) {
    throw new Error('registry/kernel yields duplicate digest names (case-insensitive filesystem?)');
  }
  if (hexes.length < minEntries) {
    throw new Error('registry/kernel holds only ' + hexes.length + ' digests; below the implausibly-small floor of ' + minEntries);
  }
  return hexes;
}

function git(repoRoot, args) {
  return execFileSync('git', args, {
    cwd: repoRoot,
    encoding: 'utf8',
    env: gitEnv({ TZ: 'UTC0' }),
  }).trim();
}

/**
 * Stamp derived from the LAST FIRST-PARENT COMMIT THAT TOUCHED registry/kernel
 * (no wall clock, no tip HEAD), so a later commit that leaves registry/kernel
 * alone (including the commit carrying the regen output) cannot drift it.
 * as_of is the first 10 hex chars of that hash (fixed length); the date is that
 * commit's UTC date from %ct.
 */
export function stampFromHead(repoRoot, count) {
  const out = git(repoRoot, ['log', '-1', '--first-parent', '--format=%H%x09%ct', '--', 'registry/kernel']);
  if (!out) {
    throw new Error('no commit touches registry/kernel; cannot derive a stamp');
  }
  const [full, ct] = out.split('\t');
  if (!/^[0-9a-f]{40}$/.test(full) || !/^\d+$/.test(ct)) {
    throw new Error('unexpected git log output while deriving the stamp: ' + JSON.stringify(out));
  }
  const abbrev = full.slice(0, 10);
  const date = new Date(Number(ct) * 1000).toISOString().slice(0, 10);
  return {
    source: 'registry/kernel',
    as_of: abbrev,
    as_of_ref: 'generated by scripts/gen-tieout-digests.mjs from registry/kernel at ' + full,
    date,
    count,
  };
}

/** Render the stamp region in the target's own style. */
export function renderStamp(stamp, style) {
  if (style === 'module') {
    return [
      'export const KERNEL_DIGEST_LIST_STAMP = {',
      "  source: 'registry/kernel',",
      "  as_of: '" + stamp.as_of + "',",
      "  as_of_ref: '" + stamp.as_of_ref + "',",
      "  date: '" + stamp.date + "',",
      '  count: ' + stamp.count + ',',
      '};',
    ];
  }
  if (style === 'script') {
    return [
      'var KERNEL_DIGEST_LIST_STAMP = {',
      '    "source": "registry/kernel",',
      '    "as_of": "' + stamp.as_of + '",',
      '    "as_of_ref": "' + stamp.as_of_ref + '",',
      '    "date": "' + stamp.date + '",',
      '    "count": ' + stamp.count,
      '  };',
    ];
  }
  throw new Error('unknown target style: ' + style);
}

/** Render the digest list region (listStart line, one entry per line, closing bracket). */
export function renderList(target, hexes) {
  const lines = [target.listStart];
  for (const h of hexes) lines.push("  '" + h + "',");
  lines.push('];');
  return lines;
}

/**
 * Replace the lines from the unique line equal to `startMarker` through the
 * next line equal to `endLine` (inclusive) with `replacement`. Fails closed on
 * a missing or ambiguous marker.
 */
export function replaceRegion(lines, startMarker, endLine, replacement, label) {
  const starts = [];
  for (let i = 0; i < lines.length; i++) {
    if (lines[i] === startMarker) starts.push(i);
  }
  if (starts.length !== 1) {
    throw new Error(label + ': expected exactly one "' + startMarker + '" line, found ' + starts.length);
  }
  const start = starts[0];
  let end = -1;
  for (let i = start + 1; i < lines.length; i++) {
    if (lines[i] === endLine) { end = i; break; }
  }
  if (end === -1) {
    throw new Error(label + ': no closing "' + endLine.trim() + '" line after the region start');
  }
  return [...lines.slice(0, start), ...replacement, ...lines.slice(end + 1)];
}

/** Render the full expected file text for a target given the current file text. */
export function renderExpected(fileText, target, stamp, hexes) {
  if (fileText.includes('\r')) {
    throw new Error(target.path + ': CRLF line endings found; the snapshots are LF-only');
  }
  let lines = fileText.split('\n');
  lines = replaceRegion(lines, target.stampStart, target.stampEnd, renderStamp(stamp, target.style), target.path + ' stamp region');
  lines = replaceRegion(lines, target.listStart, '];', renderList(target, hexes), target.path + ' list region');
  return lines.join('\n');
}

/**
 * Compare a target's current text with the expected render. Returns a list of
 * human-readable problems (empty when the target is fresh).
 */
export function checkTargetText(fileText, target, stamp, hexes) {
  const problems = [];
  let expected;
  try {
    expected = renderExpected(fileText, target, stamp, hexes);
  } catch (e) {
    return [target.path + ': ' + (e && e.message ? e.message : e)];
  }
  if (expected === fileText) return problems;

  // Drift found; describe it precisely instead of dumping a whole-file diff.
  const lines = fileText.split('\n');
  const listStart = lines.indexOf(target.listStart);
  const listEnd = listStart === -1 ? -1 : lines.indexOf('];', listStart + 1);
  const actual = listStart === -1 || listEnd === -1 ? [] : lines.slice(listStart + 1, listEnd);
  const actualHexes = [];
  for (const l of actual) {
    const m = l.match(ENTRY_RE);
    if (!m) {
      problems.push(target.path + ': malformed list entry line: ' + JSON.stringify(l.slice(0, 80)));
      continue;
    }
    actualHexes.push(m[1]);
  }
  const actualSet = new Set(actualHexes);
  const expectedSet = new Set(hexes);
  const missing = hexes.filter((h) => !actualSet.has(h));
  const stale = actualHexes.filter((h) => !expectedSet.has(h));
  if (missing.length) problems.push(target.path + ': ' + missing.length + ' registry digests absent from the snapshot (first: ' + missing[0] + ')');
  if (stale.length) problems.push(target.path + ': ' + stale.length + ' snapshot entries not in registry/kernel (first: ' + stale[0] + ')');
  if (!missing.length && !stale.length) {
    const sorted = [...actualHexes].sort();
    if (actualHexes.length !== actualSet.size) problems.push(target.path + ': duplicate entries in the snapshot list');
    else if (actualHexes.join('\n') !== sorted.join('\n')) problems.push(target.path + ': snapshot list is not sorted bytewise');
  }
  const stampIdx = lines.indexOf(target.stampStart);
  const stampRegion = stampIdx === -1 ? [] : lines.slice(stampIdx, stampIdx + 7).join('\n');
  const wantStamp = renderStamp(stamp, target.style).join('\n');
  if (stampRegion !== wantStamp) {
    problems.push(target.path + ': stamp drifted (expected as_of ' + stamp.as_of + ', date ' + stamp.date + ', count ' + stamp.count + ')');
  }
  if (!problems.length) problems.push(target.path + ': region formatting drifted from the generator render');
  return problems;
}

function usage() {
  console.error('usage: node scripts/gen-tieout-digests.mjs [--check|--write]');
  process.exit(2);
}

function main(argv) {
  const wantsWrite = argv.includes('--write');
  const wantsCheck = argv.includes('--check');
  if (wantsWrite && wantsCheck) usage();
  // --min-entries=N lowers the implausibly-small floor; the selftest uses it on tiny temp repos.
  const minArg = argv.find((a) => /^--min-entries=\d+$/.test(a));
  if (argv.some((a) => !['--write', '--check'].includes(a) && a !== minArg)) usage();
  const mode = wantsWrite ? 'write' : 'check'; // fail closed: default is --check

  const registryDir = join(REPO, 'registry', 'kernel');
  const hexes = listRegistryDigests(
    registryDir,
    minArg ? { minEntries: Number(minArg.split('=')[1]) } : undefined,
  );
  let stamp;
  try {
    stamp = stampFromHead(REPO, hexes.length);
  } catch (e) {
    console.error('gen-tieout-digests: ' + (e && e.message ? e.message : e));
    return 1;
  }

  if (mode === 'write') {
    let changed = 0;
    for (const target of TARGETS) {
      const abs = join(REPO, target.path);
      const before = readFileSync(abs, 'utf8');
      const after = renderExpected(before, target, stamp, hexes);
      if (after === before) {
        console.log('unchanged  ' + target.path);
      } else {
        writeFileSync(abs, after);
        changed++;
        console.log('rewrote    ' + target.path + '  (' + hexes.length + ' digests, as_of ' + stamp.as_of + ', ' + stamp.date + ')');
      }
    }
    console.log(changed === 0 ? 'both targets already fresh' : 'updated ' + changed + ' target(s) identically from registry/kernel');
    return 0;
  }

  const problems = [];
  for (const target of TARGETS) {
    const abs = join(REPO, target.path);
    problems.push(...checkTargetText(readFileSync(abs, 'utf8'), target, stamp, hexes));
  }
  if (problems.length) {
    console.error('gen-tieout-digests --check FAILED (run with --write to refresh):');
    for (const p of problems) console.error('  - ' + p);
    return 1;
  }
  console.log('gen-tieout-digests --check OK: both snapshots match registry/kernel (' + hexes.length + ' digests, as_of ' + stamp.as_of + ', ' + stamp.date + ')');
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  process.exit(main(process.argv.slice(2)));
}
