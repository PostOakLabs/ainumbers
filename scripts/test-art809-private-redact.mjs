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
// 3b. SAFE-CATCH-CURE: the tool catch returns ONE fixed generic message, never
// exception text, whatever the exception carries.
const GENERIC = 'compute failed; detail withheld.';
{
  const p = base(); p.unit = 'THROW_WITNESS';
  const { r } = await call(p);
  check('tool catch returns the fixed generic message', r && r.error === 'compute_failed' && r.detail === GENERIC, JSON.stringify(r));
  const SECRET = 'sk-live-SECRET-9f8e7d6c5b4a';
  sandbox.computeReservesCover = async () => { throw new Error('boom ' + SECRET); };
  const { r: r2 } = await call(base());
  check('tool catch: secret-like exception text not returned', r2 && r2.detail === GENERIC && !JSON.stringify(r2).includes(SECRET), JSON.stringify(r2));
  sandbox.computeReservesCover = async () => { throw { toString() { return SECRET; }, stack: SECRET }; };
  const { r: r3 } = await call(base());
  check('tool catch: non-Error throw not returned', r3 && r3.detail === GENERIC && !JSON.stringify(r3).includes(SECRET), JSON.stringify(r3));
  sandbox.computeReservesCover = async () => ({ ok: true });
}
// 4. salt format/length enforced in the browser path; generic refusal, value not echoed
for (const [label, salt] of [['short', 'abcd'], ['non-hex', 'z'.repeat(64)]]) {
  const p = base(); p.reserves_salt = salt;
  const { r } = await call(p);
  check('salt ' + label + ' refused', r && r.error === 'compute_failed' && r.detail === GENERIC, JSON.stringify(r));
  check('salt ' + label + ' value not echoed', !JSON.stringify(r).includes(salt), JSON.stringify(r));
}
// 4b. form catch (runCompute): fixed generic text, no exception text
{
  const fm = html.match(/async function runCompute\(\) \{[\s\S]*?\n\}\n/);
  check('runCompute found in page', !!fm);
  if (fm) {
    const SECRET = 'sk-live-SECRET-form-123456';
    const errEl = { textContent: '' };
    const fs = {
      RESERVE_SLOTS: 1, pad20: (v) => v, _lastArtifact: null, _lastWitness: null, renderResults() {},
      document: { getElementById: (id) => (id === 'inputError' ? errEl : { value: '1' }) },
      computeReservesCover: async () => { throw new Error('bad ' + SECRET); },
    };
    vm.createContext(fs);
    vm.runInContext(fm[0] + '\nthis.__run = runCompute;', fs);
    await fs.__run();
    check('form catch: fixed generic text', errEl.textContent === 'Refused: the inputs could not be computed.', errEl.textContent);
    check('form catch: secret-like text not shown', !errEl.textContent.includes(SECRET), errEl.textContent);
  }
}
// 4c. emitter output: the generated witness catch has no exception-text return,
// and the page region matches it (regen is byte-stable).
{
  const gen = readFileSync(path.join(here, 'gen-webmcp-registrations.mjs'), 'utf8');
  const i = gen.indexOf('Private-profile page: the catch returns ONE');
  const j = gen.indexOf('} else {', i);
  const wb = gen.slice(i, j);
  check('emitter witness catch located', i > 0 && j > i);
  check('emitter witness catch: no err.message / String(err)', !/err\.message|String\(\(err|__detail|\.stack/.test(wb), wb);
  check('emitter witness catch: fixed generic detail', wb.includes("detail: '" + GENERIC + "'"), wb);
  const cs = html.indexOf('} catch (err) {', html.indexOf('execute: async function'));
  const ce = html.indexOf('\n      }\n', cs);
  const pc = html.slice(cs, ce);
  check('page tool catch: no exception text', !/err\.message|String\(\(err|__detail|\.stack/.test(pc), pc);
}
// 5. good input still passes
{
  const { r } = await call(base());
  check('valid input still computes', r && r.ok === true, JSON.stringify(r));
}
process.exit(failed ? 1 : 0);
