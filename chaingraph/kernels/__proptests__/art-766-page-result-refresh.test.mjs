// art-766-page-result-refresh.test.mjs
// Page-level test for chaingraph/art-766-parental-leave-income-gap.html.
// Loads the page's inline script in a vm with a minimal DOM stub, then drives it the way a user does:
//   1. a refusal run (total_leave_weeks=0),
//   2. one valid calculation,
//   3. a run whose result cannot be built (execution hash throws).
// Asserts the displayed result AND both export payloads reflect the newest completed run, and that
// a failed run leaves no stale result or export behind.
// Usage: node art-766-page-result-refresh.test.mjs [path-to-page.html]   (default: the repo page)
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const pagePath = process.argv[2] ? resolve(process.argv[2]) : resolve(here, '..', '..', 'art-766-parental-leave-income-gap.html');
const html = readFileSync(pagePath, 'utf8');

let failures = 0;
function check(name, cond, detail) {
  if (cond) console.log('ok   - ' + name);
  else { failures++; console.log('FAIL - ' + name + (detail ? ' :: ' + detail : '')); }
}

// ---- minimal DOM -------------------------------------------------------------------------------
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const script = scripts[scripts.length - 1];
const els = new Map();
function el(id) {
  if (!els.has(id)) {
    const m = html.match(new RegExp('<(input|select|button)[^>]*id="' + id + '"[^>]*>'));
    const tag = m ? m[0] : '';
    const v = tag.match(/value="([^"]*)"/);
    // a <select> has no value attribute: its default is the first <option> (state_program -> "none")
    const sel = html.match(new RegExp('<select[^>]*id="' + id + '"[^>]*>\\s*<option value="([^"]*)"'));
    els.set(id, { id, value: v ? v[1] : sel ? sel[1] : '', textContent: '', innerHTML: '', disabled: /\sdisabled/.test(tag), style: {}, classList: { add() {}, remove() {} } });
  }
  return els.get(id);
}
const downloads = [];
class FakeBlob { constructor(parts, opts) { this.text = parts.join(''); this.type = opts && opts.type; } }
const ctx = vm.createContext({
  console, TextEncoder, Uint8Array, Array, Object, JSON, Math, Number, Date, Promise, String, Error, Blob: FakeBlob,
  crypto: globalThis.crypto,
  URL: { createObjectURL: (b) => b },
  document: {
    getElementById: el,
    createElement: () => { const a = { click() { downloads.push({ name: a.download, text: a.href.text }); } }; return a; },
  },
});
vm.runInContext(script, ctx);
const get = (expr) => vm.runInContext(expr, ctx);

// ---- 1. refusal run ----------------------------------------------------------------------------
el('totalLeaveWeeks').value = '0';
await get('run()');
const refusalArtifact = get('_lastArtifact');
check('refusal run completes with a refusal artifact', refusalArtifact && refusalArtifact.output_payload.verdict === 'refused');

// ---- 2. valid run after the refusal ------------------------------------------------------------
el('totalLeaveWeeks').value = '16';
let threw = null;
try { await get('run()'); } catch (e) { threw = e; }
check('valid run does not throw (helpers are defined, no swallowed block comment)', !threw, threw && String(threw));
const art = get('_lastArtifact');
check('valid run replaces the refusal artifact', art && art.output_payload && art.output_payload.verdict !== 'refused' && !art.output_payload.refusal_reason,
  art && JSON.stringify(art.output_payload && art.output_payload.verdict));
check('valid run carries an execution hash', !!(art && /^sha256:[0-9a-f]{64}$/.test(art.execution_hash || '')));
check('generated_at shown matches the new artifact', !!art && el('generatedAt').textContent === 'generated_at ' + art.generated_at);
check('verdict area no longer shows the refusal', !/REFUSED/.test(el('verdictDiv').innerHTML), el('verdictDiv').innerHTML);
check('both export buttons enabled after a completed result', !el('ap2ExportBtn').disabled && !el('artifactExportBtn').disabled);
downloads.length = 0;
get('exportArtifact(_lastArtifact)');
get('exportAP2(_lastArtifact)');
const exp = downloads.map((d) => { try { return JSON.parse(d.text); } catch { return null; } });
check('artifact export is the new valid run', !!(exp[0] && art && exp[0].execution_hash === art.execution_hash && !exp[0].output_payload.refusal_reason));
check('policy-mandate export is the new valid run', !!(exp[1] && art && exp[1].execution_hash === art.execution_hash && !exp[1].output_payload.refusal_reason));

// ---- 3. a run that cannot be built must leave no stale result or export ------------------------
vm.runInContext('executionHash = async function(){ throw new Error("simulated hash failure"); }', ctx);
try { await get('run()'); } catch (e) { check('failed run is handled inside run() (no unhandled rejection)', false, String(e)); }
check('failed run clears the stored artifact', get('_lastArtifact') === null);
check('failed run disables both export buttons', el('ap2ExportBtn').disabled && el('artifactExportBtn').disabled);
check('failed run shows the exact failure copy', el('verdictDiv').innerHTML.includes('Calculation could not finish. No result is available to export. Try Calculate again.'), el('verdictDiv').innerHTML);
check('failed run clears the stale timestamp and hash', el('generatedAt').textContent === '' && el('execHash').textContent === '');
downloads.length = 0;
get('exportArtifact(_lastArtifact)');
get('exportAP2(_lastArtifact)');
check('no export file is produced after a failed run', downloads.length === 0);

if (failures) { console.log('art-766-page-result-refresh: ' + failures + ' FAILED'); process.exit(1); }
console.log('art-766-page-result-refresh: all checks passed');
