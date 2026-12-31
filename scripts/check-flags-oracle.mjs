#!/usr/bin/env node
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const DEFAULT_REPO = fileURLToPath(new URL('..', import.meta.url));

function parseArgs(argv) {
  const opts = { repo: DEFAULT_REPO, tool: null, json: false, baseline: null, writeBaseline: null };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (['--repo', '--tool', '--baseline', '--write-baseline'].includes(arg)) {
      if (!argv[i + 1]) throw new Error(`${arg} requires a value`);
      const key = arg === '--write-baseline' ? 'writeBaseline' : arg.slice(2);
      opts[key] = argv[++i];
    } else if (arg === '--json') opts.json = true;
    else throw new Error(`Unknown argument: ${arg}`);
  }
  if (opts.tool && opts.baseline) throw new Error('--baseline cannot be combined with --tool (ratchet requires a full scan)');
  if (opts.tool && opts.writeBaseline) throw new Error('--write-baseline cannot be combined with --tool (baseline requires a full scan)');
  return opts;
}

function isStringArray(value) {
  return Array.isArray(value) && value.every((item) => typeof item === 'string');
}

function normalized(values) { return [...new Set(values)].sort(); }
function sameSet(left, right) {
  const a = normalized(left);
  const b = normalized(right);
  return a.length === b.length && a.every((item, index) => item === b[index]);
}

function actualFlags(result) {
  if (result && Object.hasOwn(result, 'compliance_flags')) return result.compliance_flags;
  if (result?.output_payload && Object.hasOwn(result.output_payload, 'compliance_flags')) return result.output_payload.compliance_flags;
  return undefined;
}

function expectedLocations(vector) {
  const nested = vector?.independent_oracle?.expect?.compliance_flags;
  const topLevel = vector?.compliance_flags;
  return { nested, topLevel, present: nested !== undefined || topLevel !== undefined };
}

function baselineShape(summary) {
  const tools = {};
  for (const [toolId, data] of Object.entries(summary.byTool)) {
    tools[toolId] = { withExpect: data.withExpect, missingExpect: data.missingExpect, vectors: [...data.coveredVectors].sort() };
  }
  return { schema: 1, withExpect: summary.withExpect, missingExpect: summary.missingExpect, tools };
}

async function readBaseline(filename) {
  const baseline = JSON.parse(await fs.readFile(filename, 'utf8'));
  if (baseline?.schema !== 1 || !Number.isInteger(baseline.withExpect) || !Number.isInteger(baseline.missingExpect) || !baseline.tools || typeof baseline.tools !== 'object') {
    throw new Error('Baseline must have schema: 1, integer withExpect/missingExpect, and a tools object');
  }
  for (const [toolId, data] of Object.entries(baseline.tools)) {
    if (!Array.isArray(data?.vectors) || !data.vectors.every((name) => typeof name === 'string')) {
      throw new Error(`Baseline tools.${toolId}.vectors must be an array of vector names`);
    }
  }
  return baseline;
}

async function run() {
  const opts = parseArgs(process.argv.slice(2));
  const repoRoot = path.resolve(opts.repo);
  const fixtureDir = path.join(repoRoot, 'chaingraph', 'kernels', 'fixtures');
  const kernelDir = path.join(repoRoot, 'chaingraph', 'kernels');
  const names = (await fs.readdir(fixtureDir)).filter((name) => name.endsWith('.fixtures.json')).sort();
  const selected = opts.tool ? names.filter((name) => name === `${opts.tool}.fixtures.json`) : names;
  if (opts.tool && selected.length === 0) throw new Error(`No fixture file found for tool ${opts.tool}`);

  const summary = {
    tools: 0, vectors: 0, withExpect: 0, missingExpect: 0, mismatches: 0, errors: 0,
    justifiedEmpty: 0, skippedNonVectorFixtures: 0, ratchetFailures: [], failures: [], byTool: {},
  };
  for (const filename of selected) {
    const toolId = filename.slice(0, -'.fixtures.json'.length);
    let fixture;
    try {
      fixture = JSON.parse(await fs.readFile(path.join(fixtureDir, filename), 'utf8'));
      if (!Array.isArray(fixture.vectors)) {
        summary.skippedNonVectorFixtures++;
        continue;
      }
    } catch (error) {
      summary.errors++;
      summary.failures.push({ tool: toolId, vector: null, type: 'fixture-error', message: error.message });
      continue;
    }

    summary.tools++;
    const toolSummary = { withExpect: 0, missingExpect: 0, coveredVectors: new Set() };
    summary.byTool[toolId] = toolSummary;
    let kernelPromise;
    for (const vector of fixture.vectors) {
      summary.vectors++;
      const vectorName = typeof vector?.name === 'string' ? vector.name : `#${summary.vectors}`;
      const locations = expectedLocations(vector);
      if (!locations.present) {
        summary.missingExpect++;
        toolSummary.missingExpect++;
        continue;
      }
      summary.withExpect++;
      toolSummary.withExpect++;
      toolSummary.coveredVectors.add(vectorName);

      const expectedValues = [locations.nested, locations.topLevel].filter((value) => value !== undefined);
      if (expectedValues.some((value) => !isStringArray(value))) {
        summary.errors++;
        summary.failures.push({ tool: toolId, vector: vectorName, type: 'invalid-expect', message: 'compliance_flags expectations must be arrays of strings' });
        continue;
      }
      const expected = expectedValues[0];
      let mismatchReasons = [];
      if (expectedValues.length === 2 && !sameSet(expectedValues[0], expectedValues[1])) {
        mismatchReasons.push({ type: 'expectation-location-disagreement', nested: normalized(locations.nested), topLevel: normalized(locations.topLevel) });
      }

      if (!kernelPromise) {
        const kernelPath = path.join(kernelDir, `${toolId}.kernel.mjs`);
        kernelPromise = import(pathToFileURL(kernelPath).href);
      }
      try {
        const kernel = await kernelPromise;
        if (typeof kernel.compute !== 'function') throw new Error('kernel does not export compute()');
        const result = await kernel.compute(vector.policy_parameters);
        const actual = actualFlags(result);
        if (!isStringArray(actual)) throw new Error('compute() did not return compliance_flags as an array of strings');
        const justified = expected.length === 0 && typeof vector?.independent_oracle?.expect?.flags_empty_justified === 'string'
          && vector.independent_oracle.expect.flags_empty_justified.trim().length > 0;
        if (justified) summary.justifiedEmpty++;
        for (const expectedValue of expectedValues) {
          if (!sameSet(expectedValue, actual)) {
            mismatchReasons.push({ type: expectedValue.length === 0 && actual.length > 0 ? 'empty-array-guard' : 'flag-set-mismatch', expected: normalized(expectedValue), actual: normalized(actual), justifiedEmpty: justified });
            break;
          }
        }
      } catch (error) {
        summary.errors++;
        summary.failures.push({ tool: toolId, vector: vectorName, type: 'kernel-error', message: error.message });
        continue;
      }
      if (mismatchReasons.length) {
        summary.mismatches++;
        summary.failures.push({ tool: toolId, vector: vectorName, type: 'flags-mismatch', reasons: mismatchReasons });
      }
    }
  }

  if (opts.baseline) {
    const baseline = await readBaseline(path.resolve(opts.baseline));
    if (summary.missingExpect > baseline.missingExpect) {
      summary.ratchetFailures.push({ type: 'missing-expect-increased', baseline: baseline.missingExpect, current: summary.missingExpect });
    }
    // Per-tool ratchet: no tool may exceed its own baseline missing count; a tool absent from the baseline must have none.
    for (const [toolId, data] of Object.entries(summary.byTool)) {
      const prior = baseline.tools[toolId];
      const allowed = Number.isInteger(prior?.missingExpect) ? prior.missingExpect : 0;
      if (data.missingExpect > allowed) {
        summary.ratchetFailures.push({ type: prior ? 'tool-missing-expect-increased' : 'new-tool-missing-expect', tool: toolId, baseline: prior ? allowed : null, current: data.missingExpect });
      }
    }
    for (const [toolId, prior] of Object.entries(baseline.tools)) {
      const current = summary.byTool[toolId]?.coveredVectors ?? new Set();
      for (const vectorName of prior.vectors) {
        if (!current.has(vectorName)) summary.ratchetFailures.push({ type: 'dropped-expected-key', tool: toolId, vector: vectorName });
      }
    }
  }

  const report = { ...summary, byTool: Object.fromEntries(Object.entries(summary.byTool).map(([id, data]) => [id, { withExpect: data.withExpect, missingExpect: data.missingExpect, coveredVectors: [...data.coveredVectors].sort() }])) };
  if (opts.writeBaseline && !summary.mismatches && !summary.errors && !summary.ratchetFailures.length) {
    await fs.writeFile(path.resolve(opts.writeBaseline), `${JSON.stringify(baselineShape(summary), null, 2)}\n`, 'utf8');
  }
  if (opts.json) console.log(JSON.stringify(report, null, 2));
  else {
    console.log(`tools=${summary.tools} vectors=${summary.vectors} withExpect=${summary.withExpect} missingExpect=${summary.missingExpect} mismatches=${summary.mismatches} errors=${summary.errors} ratchetFailures=${summary.ratchetFailures.length} justifiedEmpty=${summary.justifiedEmpty}`);
    for (const failure of summary.failures) console.log(`FAIL ${JSON.stringify(failure)}`);
    for (const failure of summary.ratchetFailures) console.log(`RATCHET FAIL ${JSON.stringify(failure)}`);
  }
  return summary.mismatches || summary.errors || summary.ratchetFailures.length ? 1 : 0;
}

run().then((code) => { process.exitCode = code; }).catch((error) => {
  if (process.argv.includes('--json')) console.log(JSON.stringify({ fatal: error.message }));
  else console.error(`ERROR ${error.message}`);
  process.exitCode = 2;
});
