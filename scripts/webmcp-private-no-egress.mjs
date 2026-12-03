// webmcp-private-no-egress.mjs — the no-egress assertion helper for the WebMCP
// generator's private-input-profile admission (WEBMCP-SWEEP-PRIVATE-INPUT-PROFILE-1,
// ruling ART809-SWEEP-PRIVATE-1129, Tim 2026-11-29 "Sweep admits private kernels").
//
// What it does, exactly:
//   runPrivateEntry(pageSrc, fn, witness)
//     Loads the page's inline scripts in the same minimal-DOM node:vm sandbox the
//     generator's fn-exec probe uses (check-webmcp-wrapper-execute.mjs
//     makeExecuteSandbox), replaces every network, logging and storage surface in
//     that sandbox with a recording trap, clears the trap log after the page
//     scripts load, then calls `fn(witness)` once and records every trap hit made
//     during that call. Nothing leaves the process: the traps never forward.
//   assertNoWitnessEgress({ returned, egress, witness, witnessFields })
//     Returns a list of problems (empty = clean):
//       - any trap hit during the entry call (network, console, storage, cookie,
//         postMessage, worker or image-beacon use) is a problem, whatever its
//         arguments;
//       - any witness field NAME used as an object key anywhere in the returned
//         object is a problem (H2: the receipt, output_payload and the
//         execution_hash preimage are all inside the returned object);
//       - any witness LEAF VALUE found anywhere in the returned object's JSON is a
//         problem. Only distinctive leaves are matched: strings of 8+ characters
//         and numbers of 4+ digits. Short codes (e.g. a 2-character category) are
//         skipped because they collide with ordinary public text; the key-name
//         check above still covers the fields that hold them.
// It does not prove the absence of egress on paths the call does not reach
// (other functions on the page); the generator's admission runs it on every
// golden vector's witness.

import * as vm from 'node:vm';

const EGRESS_TIMEOUT_MS = 10_000;

/** Install recording traps over every egress surface of a sandbox. */
function installTraps(sandbox, log) {
  const trap = (name) => function trapped(...args) {
    log.push(name);
    return undefined;
  };
  const trapClass = (name) => class {
    constructor() { log.push(`new ${name}`); }
    open() { log.push(`${name}.open`); }
    send() { log.push(`${name}.send`); }
    postMessage() { log.push(`${name}.postMessage`); }
    close() {}
    addEventListener() {}
  };
  sandbox.fetch = trap('fetch');
  sandbox.XMLHttpRequest = trapClass('XMLHttpRequest');
  sandbox.WebSocket = trapClass('WebSocket');
  sandbox.EventSource = trapClass('EventSource');
  sandbox.Worker = trapClass('Worker');
  sandbox.SharedWorker = trapClass('SharedWorker');
  sandbox.BroadcastChannel = trapClass('BroadcastChannel');
  sandbox.RTCPeerConnection = trapClass('RTCPeerConnection');
  sandbox.Image = class { set src(v) { log.push('Image.src'); } };
  sandbox.importScripts = trap('importScripts');
  sandbox.postMessage = trap('postMessage');
  sandbox.open = trap('open');
  sandbox.navigator = { ...(sandbox.navigator || {}), sendBeacon: trap('navigator.sendBeacon') };
  sandbox.console = Object.fromEntries(
    ['log', 'warn', 'error', 'info', 'debug', 'trace', 'dir', 'table'].map((k) => [k, trap(`console.${k}`)]));
  const storage = (name) => ({
    getItem: trap(`${name}.getItem`), setItem: trap(`${name}.setItem`),
    removeItem: trap(`${name}.removeItem`), clear: trap(`${name}.clear`), key: trap(`${name}.key`),
  });
  sandbox.localStorage = storage('localStorage');
  sandbox.sessionStorage = storage('sessionStorage');
  sandbox.indexedDB = { open: trap('indexedDB.open'), deleteDatabase: trap('indexedDB.deleteDatabase') };
  if (sandbox.document) {
    Object.defineProperty(sandbox.document, 'cookie', {
      configurable: true,
      get() { log.push('document.cookie(read)'); return ''; },
      set() { log.push('document.cookie(write)'); },
    });
  }
}

/**
 * Run the page's pure entry once on a witness with every egress surface trapped.
 * Returns { returned, egress, error } — `egress` lists trap hits made DURING the
 * entry call only (page-load hits are cleared first; the entry is what an agent
 * call executes).
 */
export async function runPrivateEntry(pageSrc, fn, witness, timeoutMs = EGRESS_TIMEOUT_MS) {
  const { makeExecuteSandbox, extractInlineScripts } = await import('./check-webmcp-wrapper-execute.mjs');
  const { scripts, seedElements } = extractInlineScripts(pageSrc);
  const { sandbox } = makeExecuteSandbox(seedElements);
  const log = [];
  installTraps(sandbox, log);
  const context = vm.createContext(sandbox);
  for (let i = 0; i < scripts.length; i++) {
    try { new vm.Script(scripts[i], { filename: `private-entry#script-${i}` }).runInContext(context); } catch (e) {
      return { returned: undefined, egress: [], error: `inline script ${i} threw at load (${e.message})` };
    }
  }
  let target;
  try { target = new vm.Script(fn).runInContext(context); } catch { target = undefined; }
  if (typeof target !== 'function') return { returned: undefined, egress: [], error: `'${fn}' is not callable after the page scripts load` };
  log.length = 0;
  let timer;
  try {
    const returned = await Promise.race([
      Promise.resolve().then(() => target(JSON.parse(JSON.stringify(witness)))),
      new Promise((_, reject) => { timer = setTimeout(() => reject(new Error(`did not settle within ${timeoutMs}ms`)), timeoutMs); }),
    ]);
    return { returned, egress: log.slice(), error: null };
  } catch (e) {
    return { returned: undefined, egress: log.slice(), error: `threw on the witness (${e && e.message ? e.message : e})` };
  } finally {
    clearTimeout(timer);
  }
}

/** Distinctive leaf values of a witness (see the header for the thresholds). */
export function distinctiveLeaves(value, out = new Set()) {
  if (typeof value === 'string') { if (value.length >= 8) out.add(value); return out; }
  if (typeof value === 'number') { if (Number.isFinite(value) && String(Math.abs(Math.trunc(value))).length >= 4) out.add(String(value)); return out; }
  if (Array.isArray(value)) { for (const v of value) distinctiveLeaves(v, out); return out; }
  if (value && typeof value === 'object') { for (const v of Object.values(value)) distinctiveLeaves(v, out); }
  return out;
}

function keysDeep(value, out = new Set()) {
  if (Array.isArray(value)) { for (const v of value) keysDeep(v, out); return out; }
  if (value && typeof value === 'object') {
    for (const [k, v] of Object.entries(value)) { out.add(k); keysDeep(v, out); }
  }
  return out;
}

/** Problems list for one entry run (empty array = no egress, no witness in the result). */
export function assertNoWitnessEgress({ returned, egress, witness, witnessFields }) {
  const problems = [];
  if (egress && egress.length) problems.push(`egress during the entry call: ${[...new Set(egress)].join(', ')}`);
  const keys = keysDeep(returned);
  const leakedKeys = (witnessFields || []).filter((f) => keys.has(f));
  if (leakedKeys.length) problems.push(`witness field name(s) appear as keys in the result: ${leakedKeys.join(', ')}`);
  const fields = witnessFields || [];
  const leaves = new Set();
  for (const f of fields) if (witness && Object.prototype.hasOwnProperty.call(witness, f)) distinctiveLeaves(witness[f], leaves);
  const text = JSON.stringify(returned === undefined ? null : returned);
  const leakedValues = [...leaves].filter((v) => text.includes(v));
  // Names only, never the values themselves: this message may land in a public log.
  if (leakedValues.length) problems.push(`${leakedValues.length} witness value(s) appear in the result (receipt, output_payload or execution_hash preimage)`);
  return problems;
}
