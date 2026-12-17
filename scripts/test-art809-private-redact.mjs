// ART809-VALIDATION-ERROR-REDACT-1 behavioural test: runs the page's own
// registered WebMCP execute() against stubs and asserts that no private
// witness value ever appears in an error detail or in the inputs echo, that
// undeclared fields are not echoed, and that malformed salts are refused in
// the browser path. Exit 0 pass, 1 fail.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const page = path.join(here, '..', 'chaingraph', 'art-809-check-reserves-cover-outstanding-private.html');
const html = readFileSync(page, 'utf8');
const m = html.match(/<!-- WEBMCP:GEN-BEGIN[\s\S]*?-->\s*<script>([\s\S]*?)<\/script>\s*<!-- WEBMCP:GEN-END -->/);
if (!m) { console.error('FAIL: no generated WebMCP block found'); process.exit(1); }

let tool = null;
const echoEl = { id: '', textContent: '' };
const sandbox = {
  document: {
    modelContext: { registerTool: (t) => { tool = t; return Promise.resolve(); } },
    getElementById: () => echoEl,
    createElement: () => echoEl,
    querySelector: () => null,
    body: { insertBefore() {}, firstChild: null },
  },
  computeReservesCover: async (pp) => {
    if (pp.unit === 'THROW_WITNESS') throw new Error('bad ' + pp.reserves_salt + ' ' + JSON.stringify(pp.outstanding));
    return { ok: true };
  },
  renderResults: async () => {},
  _lastArtifact: null,
  Promise, JSON, Object, Array, String, Error,
};
vm.createContext(sandbox);
vm.runInContext(m[1], sandbox);
if (!tool) { console.error('FAIL: tool not registered'); process.exit(1); }

const slot = (c) => ({ category: c, amount_minor: '00000000000000000001' });
const reserves = Array.from({ length: 16 }, () => slot('01'));
const goodSalt = 'a'.repeat(64);
const base = () => ({ reserves, outstanding: { outstanding_minor: '00000000000000000002' }, reserves_salt: goodSalt, outstanding_salt: 'b'.repeat(64), unit: 'USD', as_of: '2026-01-01' });

let failed = 0;
const check = (name, ok, extra) => { if (!ok) { failed++; console.error('FAIL: ' + name + (extra ? ' :: ' + extra : '')); } else console.log('ok: ' + name); };
const call = async (p) => { echoEl.textContent = ''; const r = await tool.execute(p); return { r, echo: echoEl.textContent }; };

// 1. wrong-typed witness: type only, never the value
{
  const p = base(); p.reserves_salt = 12345678;
  const { r } = await call(p);
  check('witness type error omits value', r && r.detail && !String(r.detail).includes('12345678'), JSON.stringify(r));
}
// 2. undeclared field must not be echoed
{
  const p = base(); p.surprise_secret = 'LEAK-ME-777';
  const { echo } = await call(p);
  check('undeclared field not echoed', !echo.includes('LEAK-ME-777'), echo);
  check('declared public field still echoed', echo.includes('USD'), echo);
}
// 3. catch detail never carries a witness value
{
  const p = base(); p.unit = 'THROW_WITNESS';
  const { r } = await call(p);
  const s = JSON.stringify(r);
  check('catch detail omits witness salt', !s.includes(goodSalt), s);
  check('catch detail omits witness amount', !s.includes('00000000000000000002'), s);
}
// 3b. same detail shape on every branch: always the message with witness
// values replaced in place, never a whole-message swap that depends on input
{
  const p = base(); p.unit = 'THROW_WITNESS';
  const { r } = await call(p);
  check('witness branch keeps message shape', r && r.error === 'compute_failed' && /^bad \[redacted\] /.test(r.detail || ''), JSON.stringify(r));
  check('witness branch redacts amount in place', r && /"outstanding_minor":"\[redacted\]"/.test(r.detail || ''), JSON.stringify(r));
  const q = base(); q.unit = 'THROW_PLAIN';
  sandbox.computeReservesCover = async () => { throw new Error('plain failure'); };
  const { r: r2 } = await call(q);
  check('non-witness branch same shape', r2 && r2.error === 'compute_failed' && r2.detail === 'plain failure', JSON.stringify(r2));
  sandbox.computeReservesCover = async () => ({ ok: true });
}
// 4. salt format/length enforced in the browser path, field name only
for (const [label, salt] of [['short', 'abcd'], ['non-hex', 'z'.repeat(64)]]) {
  const p = base(); p.reserves_salt = salt;
  const { r } = await call(p);
  check('salt ' + label + ' refused', r && r.error === 'compute_failed' && /reserves_salt/.test(r.detail || ''), JSON.stringify(r));
  check('salt ' + label + ' value not echoed', !JSON.stringify(r).includes(salt), JSON.stringify(r));
}
// 5. good input still passes
{
  const { r } = await call(base());
  check('valid input still computes', r && r.ok === true, JSON.stringify(r));
}
process.exit(failed ? 1 : 0);
