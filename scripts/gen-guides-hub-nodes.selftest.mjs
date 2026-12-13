#!/usr/bin/env node
/**
 * scripts/gen-guides-hub-nodes.selftest.mjs — HUB-AUTOSWEEP-GEN-1 paired
 * self-test (RED/GREEN, GATE-SELFTEST-META-1 shape).
 *
 * Proves, against a scratch fixture repo and one real-tree GREEN control:
 *   1. INSERT-ONCE: a hub with resolved members and no marker pair gains the
 *      pair exactly once, immediately before its <footer> (row selftest
 *      contract line 2); the block sits after </section>-level content, never
 *      in <head>.
 *   2. IDEMPOTENCE: a second write pass is byte-identical and reports zero
 *      drift (row selftest contract line 1); a MUTATED block is detected as
 *      drift by a check-mode pass (RED control, SO #34c: a checker proven red).
 *   3. ZERO-RESOLVED UNTOUCHED: a hub whose slug resolves zero nodes and has
 *      no markers is left byte-identical, markers never bootstrapped (row
 *      selftest contract line 3); a stale region on a zero-resolved hub heals
 *      to the bare pair instead of surviving (a re-tagging must not leave
 *      stale cards behind a green --check).
 *   4. SKIP DISCIPLINE: non-live, pageless, graph-missing and disk-missing
 *      members are skipped with reasons; only live, on-disk pages render;
 *      sorted by tool id; chaingraph pages say "Open the workflow",
 *      tools pages "Open the tool".
 *   5. MARKER GUARDS: a duplicated marker pair and a footerless page are
 *      skipped with the thrown reason, never silently mis-spliced
 *      (_marker-region-lib contract).
 *   6. FIRST SENTENCE: the one-liner is the description's first sentence,
 *      never truncated mid-sentence by an abbreviation period.
 *
 * Zero-dependency, no network, no wall clock. Exit 1 on any failed check.
 */
import { mkdtempSync, rmSync, mkdirSync, writeFileSync, readFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { countOf } from './_marker-region-lib.mjs';
import { START, END, hubNodePages, hubSlugOf, hubMembers, buildBlock, withBlock, firstSentence, run, parseOnly } from './gen-guides-hub-nodes.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');

let fails = 0;
const check = (name, ok, detail = '') => { console.log(`${ok ? '  ✓' : '  ✗'} ${name}${ok || !detail ? '' : ` — ${detail}`}`); if (!ok) fails++; };

// ── fixture repo ──────────────────────────────────────────────────────────────
const tmp = mkdtempSync(join(tmpdir(), 'gen-hub-nodes-'));
try {
  const SITE = 'https://ainumbers.co/';
  const node = (toolId, name, description, url, extra = {}) => ({ tool_id: toolId, display_name: name, description, url, status: 'live', ...extra });
  const graph = {
    nodes: [
      node('alpha-a-verifier', 'Alpha A Verifier', 'Recompute the alpha A value. Then a second sentence.', `${SITE}chaingraph/alpha-a-verifier.html`),
      node('alpha-b-tool', 'Alpha B Browser Tool', 'Check the alpha B shape in the browser.', `${SITE}tools/alpha-b-tool.html`),
      node('alpha-c-departed', 'Alpha C Departed', 'A node that left service.', `${SITE}chaingraph/alpha-c-departed.html`, { status: 'deprecated' }),
      node('alpha-d-pageless', 'Alpha D Pageless', 'A node with no on-site page.', ''),
      node('alpha-e-missing-page', 'Alpha E Missing Page', 'A node whose url page is not on disk.', `${SITE}chaingraph/alpha-e-missing-page.html`),
      node('beta-f-member', 'Beta F Member', 'Belongs to the other topic.', `${SITE}chaingraph/beta-f-member.html`),
    ],
  };
  mkdirSync(join(tmp, 'chaingraph'), { recursive: true });
  mkdirSync(join(tmp, 'chaingraph', 'hub-categories'), { recursive: true });
  mkdirSync(join(tmp, 'tools'), { recursive: true });
  mkdirSync(join(tmp, 'guides'), { recursive: true });
  writeFileSync(join(tmp, 'chaingraph', 'chaingraph.json'), JSON.stringify(graph));
  writeFileSync(join(tmp, 'chaingraph', 'hub-categories.json'), JSON.stringify({ 'Alpha Topic': { order: 1, blurb: 'fixture cluster' } }));
  const member = (toolId, slugs) => writeFileSync(join(tmp, 'chaingraph', 'hub-categories', `${toolId}.json`), JSON.stringify({ category: 'Alpha Topic', hubs: slugs }));
  member('alpha-a-verifier', ['alpha', 'nofooter']); // cross-listed: the nofooter fixture must reach the footer guard with a real member
  member('alpha-b-tool', ['alpha']);
  member('alpha-c-departed', ['alpha']);
  member('alpha-d-pageless', ['alpha']);
  member('alpha-e-missing-page', ['alpha']);
  member('beta-f-member', ['beta']);
  // On-disk pages: exactly the two cards that must render.
  writeFileSync(join(tmp, 'chaingraph', 'alpha-a-verifier.html'), '<html>node page</html>');
  writeFileSync(join(tmp, 'tools', 'alpha-b-tool.html'), '<html>tool page</html>');

  const footer = '<footer><div class="footer-inner-ai"><a href="../index.html">AINumbers</a></div></footer>';
  const page = (body) => `<!DOCTYPE html>\n<html lang="en">\n<head><title>t</title></head>\n<body>\n${body}\n${footer}\n</body>\n</html>\n`;
  writeFileSync(join(tmp, 'guides', 'alpha-hub.html'), page('<section class="section"><div class="container"><h2 class="sec-heading">Alpha hub</h2></div></section>'));
  writeFileSync(join(tmp, 'guides', 'beta-hub.html'), page('<section class="section"><div class="container"><h2 class="sec-heading">Beta hub, zero members</h2></div></section>'));
  writeFileSync(join(tmp, 'guides', 'gamma-hub.html'), page(`${START}\n<!-- STALE swept cards from a re-tagged topic -->\n${END}\n<section><div class="container"><h2>Gamma, members moved away</h2></div></section>`));
  writeFileSync(join(tmp, 'guides', 'dup-hub.html'), page(`${START}\n${END}\n${START}\n${END}\n<section><div class="container"><h2>Duplicated markers</h2></div></section>`));
  writeFileSync(join(tmp, 'guides', 'nofooter-hub.html'), '<!DOCTYPE html>\n<html lang="en">\n<head><title>t</title></head>\n<body><section><h2>No footer anywhere</h2></section></body>\n</html>\n');

  // ── membership discipline ───────────────────────────────────────────────────
  const { entries, skipped } = hubMembers('alpha', tmp);
  check('members: exactly the live, on-disk pair, sorted by tool id', entries.length === 2 && entries[0].tool_id === 'alpha-a-verifier' && entries[1].tool_id === 'alpha-b-tool', JSON.stringify(entries.map((e) => e.tool_id)));
  check('members: relative hrefs from guides/', entries[0].href === '../chaingraph/alpha-a-verifier.html' && entries[1].href === '../tools/alpha-b-tool.html', JSON.stringify(entries.map((e) => e.href)));
  check('members: one-liners are first sentences, not whole descriptions', entries[0].description === 'Recompute the alpha A value.' && entries[1].description === 'Check the alpha B shape in the browser.', JSON.stringify(entries.map((e) => e.description)));
  check('members: the four skip reasons are named', ['alpha-c-departed', 'alpha-d-pageless', 'alpha-e-missing-page'].every((id) => skipped.some((s) => s.includes(id))), skipped.join(' | '));

  // ── insert-once above the footer ────────────────────────────────────────────
  const first = run({ apply: true, dir: join(tmp, 'guides'), targets: hubNodePages(tmp), repo: tmp });
  check('insert: exactly two pages changed (alpha inserted, gamma stale healed)', first.changed.length === 2 && first.changed.includes('guides/alpha-hub.html') && first.changed.includes('guides/gamma-hub.html'), JSON.stringify(first.changed));
  const pageSkips = first.skipped.filter((s) => s.startsWith('guides/'));
  check('insert: page-level skips are exactly the two guard fixtures', pageSkips.length === 2 && pageSkips.some((s) => s.startsWith('guides/dup-hub.html:')) && pageSkips.some((s) => s.startsWith('guides/nofooter-hub.html:')), JSON.stringify(pageSkips));
  check('insert: no dead emitted hrefs', first.dead.length === 0, first.dead.join(' | '));

  const alpha = readFileSync(join(tmp, 'guides', 'alpha-hub.html'), 'utf8');
  check('insert: exactly one START and one END', countOf(alpha, START) === 1 && countOf(alpha, END) === 1);
  const bIdx = alpha.indexOf(buildBlock(entries));
  const fIdx = alpha.search(/<footer\b[^>]*>/i);
  check('insert: block present and immediately before the footer', bIdx !== -1 && fIdx > bIdx && alpha.slice(bIdx + buildBlock(entries).length, fIdx) === '\n', `b=${bIdx} f=${fIdx}`);
  check('insert: block is after the body sections, never in <head>', bIdx > alpha.indexOf('</head>'));
  check('insert: card markup copied from the hub card style', alpha.includes('<div class="tool-card"><h3>Alpha A Verifier</h3>') && alpha.includes('<a class="tool-card-link" href="../chaingraph/alpha-a-verifier.html">Open the workflow &rarr;</a>') && alpha.includes('<a class="tool-card-link" href="../tools/alpha-b-tool.html">Open the tool &rarr;</a>'));

  const betaBefore = readFileSync(join(tmp, 'guides', 'beta-hub.html'), 'utf8');
  check('zero-resolved: hub untouched, no markers bootstrapped', countOf(betaBefore, START) === 0 && countOf(betaBefore, END) === 0);

  const gamma = readFileSync(join(tmp, 'guides', 'gamma-hub.html'), 'utf8');
  const gammaPair = countOf(gamma, START) === 1 && countOf(gamma, END) === 1;
  check('zero-resolved: stale region healed to the bare pair', gammaPair && !gamma.includes('STALE swept cards'), gamma.slice(Math.max(0, gamma.indexOf(START) - 40), gamma.indexOf(START) + 160));

  // ── idempotence + RED control ───────────────────────────────────────────────
  const second = run({ apply: true, dir: join(tmp, 'guides'), targets: hubNodePages(tmp), repo: tmp });
  check('idempotence: second write pass changes nothing', second.changed.length === 0, JSON.stringify(second.changed));
  const alphaAgain = readFileSync(join(tmp, 'guides', 'alpha-hub.html'), 'utf8');
  check('idempotence: alpha byte-identical after the second pass', alphaAgain === alpha);
  check('zero-resolved: beta still byte-identical', readFileSync(join(tmp, 'guides', 'beta-hub.html'), 'utf8') === betaBefore);

  const mutated = alpha.replace('Every live workflow in this hub', 'Every live workflow in this hubs');
  check('RED control: mutation target found', mutated !== alpha);
  writeFileSync(join(tmp, 'guides', 'alpha-hub.html'), mutated);
  const red = run({ apply: false, dir: join(tmp, 'guides'), targets: ['guides/alpha-hub.html'], repo: tmp });
  check('RED control: check mode reports the drift', red.changed.length === 1, JSON.stringify(red.changed));
  const healed = run({ apply: true, dir: join(tmp, 'guides'), targets: ['guides/alpha-hub.html'], repo: tmp });
  check('RED control: the write heals back byte-identically', healed.changed.length === 1 && readFileSync(join(tmp, 'guides', 'alpha-hub.html'), 'utf8') === alpha);

  // ── marker guards ───────────────────────────────────────────────────────────
  check('guards: duplicated markers are skipped, not mis-spliced', first.skipped.some((s) => s.startsWith('guides/dup-hub.html:') && /marker pair/.test(s)), (first.skipped.find((s) => s.startsWith('guides/dup-hub.html:')) || 'missing').slice(0, 140));
  const nfFirst = run({ apply: true, dir: join(tmp, 'guides'), targets: ['guides/nofooter-hub.html'], repo: tmp });
  check('guards: footerless page refused, never written in <head>', nfFirst.changed.length === 0 && nfFirst.skipped.some((s) => s.includes('no <footer> found')), nfFirst.skipped.join(' | '));

  // ── first-sentence battery ─────────────────────────────────────────────────
  check('firstSentence: plain boundary', firstSentence('Recompute X from Y. Then verify.') === 'Recompute X from Y.');
  check('firstSentence: initials kept in one sentence', firstSentence('Used in the U.S. Treasury case. Then more.') === 'Used in the U.S. Treasury case.');
  check('firstSentence: e.g. runs on', firstSentence('Maps fields, e.g. The quick form. Done.') === 'Maps fields, e.g. The quick form.');
  check('firstSentence: exclamation boundary', firstSentence('Look out! Then more.') === 'Look out!');
  check('firstSentence: no boundary returns the text', firstSentence('No terminal punctuation here') === 'No terminal punctuation here');
  check('firstSentence: empty is empty', firstSentence('') === '' && firstSentence(null) === '');
  // The " -- " rule (HUB-AUTOSWEEP-GEN-1, post-regen copy-hallmarks red):
  // the em-dash substitute is zero-tolerance on hub pages, so the one-liner
  // takes the first CLEAN sentence, or cuts sentence 1 at the substitute.
  check('firstSentence: clean sentence 1 wins even with a dirty later sentence', firstSentence('Recompute X from Y. The claim holds -- never assume completeness.') === 'Recompute X from Y.');
  check('firstSentence: dirty sentence 1 skips to the next clean sentence', firstSentence('Writes the value -- as pinned. Then verifies it.') === 'Then verifies it.');
  check('firstSentence: no clean sentence cuts at the substitute and closes the line', firstSentence('Hashes to the value -- never completeness.') === 'Hashes to the value.');
  check('firstSentence: a later clean sentence beats cutting', firstSentence('A -- B -- C. Next sentence.') === 'Next sentence.');
  check('firstSentence: cut strips dangling colon punctuation before closing', firstSentence('Ends with a colon: -- like this.') === 'Ends with a colon.');

  // ── misc pure helpers ───────────────────────────────────────────────────────
  check('parseOnly: comma, repeat and = forms collapse', parseOnly(['--only', 'a,b', '--only=c', '--only', 'd']).join(',') === 'a,b,c,d');
  check('hubSlugOf: slug extraction and non-hub rejection', hubSlugOf('guides/ethereum-hub.html') === 'ethereum' && hubSlugOf('guides/index.html') === null && hubSlugOf('chaingraph/guide-x.html') === null);
  check('withBlock: half a pair refused', (() => { try { withBlock(`x\n${START}\ny`, buildBlock([])); return false; } catch { return true; } })());
} finally {
  rmSync(tmp, { recursive: true, force: true });
}

// ── real-tree GREEN control (the proof-links selftest shape) ─────────────────
// One real hub with at least one resolved member: insert into a SCRATCH copy,
// prove position/idempotence, never touch the real tree.
const realTargets = hubNodePages();
let slugWithMembers = null;
for (const page of realTargets) {
  const slug = hubSlugOf(page);
  if (slug && hubMembers(slug).entries.length >= 2) { slugWithMembers = slug; break; }
}
if (!slugWithMembers) { console.error('selftest: no real hub resolves >=2 members; real-tree control skipped'); }
else {
  const scratch = mkdtempSync(join(tmpdir(), 'gen-hub-nodes-real-'));
  try {
    mkdirSync(scratch, { recursive: true });
    const fname = `${slugWithMembers}-hub.html`;
    const src = readFileSync(resolve(REPO, 'guides', fname), 'utf8');
    const dst = join(scratch, fname);
    // Strip any pre-existing region so the insert path is what is proven
    // (pre-regen PR tree shape), on both a fresh and a post-regen tree.
    const spanA = src.indexOf(START);
    const spanB = spanA !== -1 ? src.indexOf(END, spanA) : -1;
    const stripped = spanA !== -1 && spanB !== -1 ? src.slice(0, spanA) + src.slice(spanB + END.length) : src;
    writeFileSync(dst, stripped);
    const members = hubMembers(slugWithMembers);
    const r1 = run({ apply: true, dir: scratch, targets: [`guides/${fname}`] });
    check(`real control (${slugWithMembers}): one insert, no dead hrefs`, r1.changed.length === 1 && r1.dead.length === 0, JSON.stringify({ changed: r1.changed, dead: r1.dead }));
    const written = readFileSync(dst, 'utf8');
    check(`real control (${slugWithMembers}): pair once, above the footer`, countOf(written, START) === 1 && countOf(written, END) === 1 && written.indexOf(START) < written.search(/<footer\b[^>]*>/i));
    check(`real control (${slugWithMembers}): cards rendered (${members.entries.length})`, written.includes('<div class="tool-card">') && members.entries.length > 0);
    const r2 = run({ apply: true, dir: scratch, targets: [`guides/${fname}`] });
    check(`real control (${slugWithMembers}): second pass byte-identical`, r2.changed.length === 0 && readFileSync(dst, 'utf8') === written);
    const r3 = run({ apply: false, dir: scratch, targets: [`guides/${fname}`] });
    check(`real control (${slugWithMembers}): check mode green on the written copy`, r3.changed.length === 0 && r3.dead.length === 0, JSON.stringify(r3.changed));
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

if (fails) {
  console.error(`✗ gen-guides-hub-nodes selftest FAILED: ${fails} check(s)`);
  process.exit(1);
}
console.log('✓ gen-guides-hub-nodes selftest: insert-once above the footer, idempotent second pass, mutated block RED, zero-resolved hub untouched, stale region healed, skip discipline + marker guards hold.');
