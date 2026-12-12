#!/usr/bin/env node
// Selftest for check-no-internal-research-paths.mjs (RED + GREEN fixtures).
import { countHits, trackedSet, evaluate } from './check-no-internal-research-paths.mjs';

const tracked = trackedSet(['research/index.html', 'research/zkprof-harness/index.html']);
let pass = 0, fail = 0;
function t(name, ok) { if (ok) pass++; else fail++; console.log((ok ? 'PASS ' : 'FAIL ') + name); }

// RED fixtures: must be flagged.
t('RED new private path counts 1', countHits('see research/day-1/NOTES.md for more', tracked) === 1);
t('RED two private paths count 2', countHits('research/a/b.md and research/c/d.md.', tracked) === 2);
t('RED new hit in new file fails', evaluate({ 'x.md': 1 }, {}).regressions.length === 1);
t('RED count rise fails', evaluate({ 'x.md': 3 }, { 'x.md': 2 }).regressions.length === 1);

// RED spellings (normalised before matching).
t('RED ./ prefix', countHits('see ./research/x.md', tracked) === 1);
t('RED ../ prefix', countHits('see ../research/x.md', tracked) === 1);
t('RED backslash form', countHits('see research\\day-1\\NOTES.md', tracked) === 1);
t('RED drive letter', countHits('see C:/research/x.md', tracked) === 1);
t('RED drive letter backslash', countHits('see C:\\research\\x.md', tracked) === 1);

// GREEN fixtures: must pass.
t('GREEN ./ snapshot allowed', countHits('./research/clause-snapshots/a.json', tracked) === 0);
t('GREEN backslash snapshot allowed', countHits('research\\clause-snapshots\\a.json', tracked) === 0);
t('GREEN allowlisted snapshot path', countHits('research/clause-snapshots/foo.json', tracked) === 0);
t('GREEN tracked file', countHits('open research/index.html now', tracked) === 0);
t('GREEN tracked directory', countHits('see research/zkprof-harness/ here', tracked) === 0);
t('GREEN url-embedded prefix not counted', countHits('https://x.co/foo-research/bar', tracked) === 0);
t('GREEN unchanged baseline', (() => { const r = evaluate({ 'x.md': 2 }, { 'x.md': 2 }); return !r.regressions.length && !r.reductions.length; })());
t('GREEN reduction passes', (() => { const r = evaluate({ 'x.md': 1 }, { 'x.md': 2 }); return !r.regressions.length && r.reductions.length === 1 && r.reductions[0].count === 1; })());

console.log(`check-no-internal-research-paths selftest: ${pass} pass, ${fail} fail`);
process.exit(fail ? 1 : 0);
