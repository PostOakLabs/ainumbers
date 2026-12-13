#!/usr/bin/env node
// Selftest: llms.txt privacy-stance regions are healed in place from one SSOT table.
import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { applyPrivacyStance, PRIVACY_STANCE, FONT_QUALIFIER } from './gen-estate-map.mjs';

let fails = 0;
const ok = (c, m) => { if (!c) { fails++; console.error('FAIL ' + m); } else console.log('ok   ' + m); };

const legacy = PRIVACY_STANCE.map((e) => e.legacy).join('\n');
const healed = applyPrivacyStance(legacy);
ok(healed !== legacy, 'legacy sentences are rewritten');
ok(PRIVACY_STANCE.every((e) => healed.includes(`<!--PRIVACY-STANCE-${e.id}:start-->${e.text}<!--PRIVACY-STANCE-${e.id}:end-->`)), 'every region carries its SSOT text');
ok(applyPrivacyStance(healed) === healed, 'idempotent on a healed file');
const stale = healed.replace(PRIVACY_STANCE[0].text, 'old text');
ok(applyPrivacyStance(stale) === healed, 'stale region content is refreshed');
ok(FONT_QUALIFIER && PRIVACY_STANCE.every((e) => !/—/.test(e.text)), 'no em-dashes in SSOT text');
let threw = false;
try { applyPrivacyStance('nothing here'); } catch { threw = true; }
ok(threw, 'missing region and legacy sentence throws');

const here = dirname(fileURLToPath(import.meta.url));
const live = readFileSync(resolve(here, '..', 'llms.txt'), 'utf8');
let liveOk = true;
try { applyPrivacyStance(live); } catch (e) { liveOk = false; console.error(e.message); }
ok(liveOk, 'live llms.txt heals without error');
for (const e of PRIVACY_STANCE) {
  const n = live.split(e.legacy).length - 1;
  ok(n <= 1 || live.includes(`<!--PRIVACY-STANCE-${e.id}:start-->`), `legacy sentence ${e.id} is unique in llms.txt (count ${n})`);
}
process.exit(fails ? 1 : 0);
