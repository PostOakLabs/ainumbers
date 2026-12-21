#!/usr/bin/env node
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const checker = path.join(here, 'check-flags-oracle.mjs');
const temp = await fs.mkdtemp(path.join(os.tmpdir(), 'flags-oracle-selftest-'));
const fixtureDir = path.join(temp, 'chaingraph', 'kernels', 'fixtures');
const kernelDir = path.join(temp, 'chaingraph', 'kernels');
const tool = 'selftest-oracle';
const fixturePath = path.join(fixtureDir, `${tool}.fixtures.json`);
const kernelPath = path.join(kernelDir, `${tool}.kernel.mjs`);
const baselinePath = path.join(temp, 'baseline.json');
const cases = [];

async function setVectors(vectors) {
  await fs.writeFile(fixturePath, JSON.stringify({ tool_id: tool, vectors }));
}

function runChecker(args = []) {
  return spawnSync(process.execPath, [checker, '--repo', temp, '--json', ...args], { encoding: 'utf8', timeout: 10000 });
}

async function assertExit(label, args, expectedExit) {
  const result = runChecker(args);
  const ok = result.status === expectedExit;
  cases.push({ label, expectedExit, actualExit: result.status, pass: ok });
  if (!ok) throw new Error(`${label}: expected exit ${expectedExit}, got ${result.status}; ${result.stderr || result.stdout}`);
}

const nestedVector = (name, expected, emitted) => ({ name, policy_parameters: { flags: emitted }, independent_oracle: { expect: { compliance_flags: expected } } });
const topLevelVector = (name, expected, emitted) => ({ name, policy_parameters: { flags: emitted }, compliance_flags: expected });

try {
  await fs.mkdir(fixtureDir, { recursive: true });
  await fs.mkdir(kernelDir, { recursive: true });
  await fs.writeFile(kernelPath, 'export function compute(pp) { return { compliance_flags: pp.flags }; }\n');

  await setVectors([nestedVector('nested-match', ['FLAG_A'], ['FLAG_A'])]);
  await assertExit('nested matching flags', [], 0);
  await setVectors([nestedVector('dropped-flag', ['FLAG_A'], [])]);
  await assertExit('nested dropped flag', [], 1);
  await setVectors([nestedVector('extra-flag', ['FLAG_A'], ['FLAG_A', 'FLAG_B'])]);
  await assertExit('nested unexpected extra flag', [], 1);
  await setVectors([nestedVector('empty-array-guard', [], ['FLAG_A'])]);
  await assertExit('nested empty-array guard', [], 1);

  await setVectors([topLevelVector('top-level-match', ['FLAG_A'], ['FLAG_A'])]);
  await assertExit('top-level matching flags', [], 0);
  await setVectors([topLevelVector('top-level-drop', ['FLAG_A'], [])]);
  await assertExit('top-level dropped flag', [], 1);
  await setVectors([{ ...nestedVector('location-disagreement', ['FLAG_A'], ['FLAG_A']), compliance_flags: ['FLAG_B'] }]);
  await assertExit('nested/top-level disagreement', [], 1);

  await setVectors([
    nestedVector('previously-covered', ['FLAG_A'], ['FLAG_A']),
    { name: 'replacement-vector', policy_parameters: { flags: [] } },
  ]);
  const seed = spawnSync(process.execPath, [checker, '--repo', temp, '--json', '--write-baseline', baselinePath], { encoding: 'utf8', timeout: 10000 });
  if (seed.status !== 0) throw new Error(`baseline seed failed: ${seed.stderr || seed.stdout}`);
  await setVectors([
    { name: 'previously-covered', policy_parameters: { flags: ['FLAG_A'] } },
    nestedVector('replacement-vector', [], []),
  ]);
  await assertExit('ratchet dropped expected key at constant missing count', ['--baseline', baselinePath], 1);

  // Case (a): per-tool improvement (missing drops 1 -> 0, covered key kept) passes.
  await setVectors([
    nestedVector('kept', ['FLAG_A'], ['FLAG_A']),
    { name: 'was-missing', policy_parameters: { flags: [] } },
  ]);
  const seedA = spawnSync(process.execPath, [checker, '--repo', temp, '--json', '--write-baseline', baselinePath], { encoding: 'utf8', timeout: 10000 });
  if (seedA.status !== 0) throw new Error(`baseline seed (a) failed: ${seedA.stderr || seedA.stdout}`);
  await setVectors([
    nestedVector('kept', ['FLAG_A'], ['FLAG_A']),
    nestedVector('was-missing', [], []),
  ]);
  await assertExit('ratchet per-tool improvement passes', ['--baseline', baselinePath], 0);

  // Case (b): tool A worse, tool B better, same global missing count, fails.
  const toolB = 'selftest-oracle-b';
  const fixtureB = path.join(fixtureDir, `${toolB}.fixtures.json`);
  await fs.writeFile(path.join(kernelDir, `${toolB}.kernel.mjs`), 'export function compute(pp) { return { compliance_flags: pp.flags }; }\n');
  await setVectors([
    nestedVector('a-covered', ['FLAG_A'], ['FLAG_A']),
    { name: 'a-gap', policy_parameters: { flags: [] } },
  ]);
  await fs.writeFile(fixtureB, JSON.stringify({ tool_id: toolB, vectors: [
    { name: 'b-gap', policy_parameters: { flags: [] } },
    { name: 'b-gap-2', policy_parameters: { flags: [] } },
  ] }));
  // Baseline: A missing 1, B missing 2 (global 3).
  const seedB = spawnSync(process.execPath, [checker, '--repo', temp, '--json', '--write-baseline', baselinePath], { encoding: 'utf8', timeout: 10000 });
  if (seedB.status !== 0) throw new Error(`baseline seed (b) failed: ${seedB.stderr || seedB.stdout}`);
  // Now A: both missing (2), B: one covered (1), global still 3, covered keys of A dropped too? keep a-covered covered.
  await setVectors([
    nestedVector('a-covered', ['FLAG_A'], ['FLAG_A']),
    { name: 'a-gap', policy_parameters: { flags: [] } },
    { name: 'a-gap-new', policy_parameters: { flags: [] } },
  ]);
  await fs.writeFile(fixtureB, JSON.stringify({ tool_id: toolB, vectors: [
    nestedVector('b-gap', [], []),
    { name: 'b-gap-2', policy_parameters: { flags: [] } },
  ] }));
  await assertExit('ratchet shift A worse B better at same global count', ['--baseline', baselinePath], 1);

  console.log(JSON.stringify({ passed: cases.filter((item) => item.pass).length, failed: 0, cases }, null, 2));
} catch (error) {
  console.error(JSON.stringify({ passed: cases.filter((item) => item.pass).length, failed: 1, cases, error: error.message }, null, 2));
  process.exitCode = 1;
} finally {
  await fs.rm(temp, { recursive: true, force: true });
}
