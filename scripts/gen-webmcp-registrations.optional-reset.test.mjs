#!/usr/bin/env node
// gen-webmcp-registrations.optional-reset.test.mjs — WEBMCP-EXECUTE-OPTIONAL-RESET-2
// done-criteria, under `node --test --test-reporter=dot`.
//
// A page-mode execute writes the page's own form controls. An optional
// property that is omitted or null used to be SKIPPED, so the previous call's
// value survived into the compute. The fix restores such a control to its
// INITIAL state (defaultValue / defaultChecked / defaultSelected), never to "".
//
// These tests RUN the emitted execute against a small fake DOM (two calls in
// sequence), one case per control kind, plus the required-typeless and
// x_null_distinct null paths and the full-field-unchanged assertion.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildBlock } from './gen-webmcp-registrations.mjs';

// ── fake DOM ─────────────────────────────────────────────────────────────────
function makeInput(initial) { return { value: initial, defaultValue: initial }; }
function makeCheckbox(initial) { return { checked: initial, defaultChecked: initial }; }
function makeSelect(optionValues, initiallySelected) {
  // A value with no matching option leaves NO option selected (the real DOM
  // reports ""); the raw text is kept so the test can see a stray "null".
  let raw = null;
  const options = optionValues.map((v) => {
    let sel = v === initiallySelected;
    return {
      value: v,
      defaultSelected: v === initiallySelected,
      get selected() { return sel; },
      set selected(b) { sel = b; if (b) raw = null; },
    };
  });
  return {
    options,
    get value() { if (raw !== null) return raw; const s = options.find((o) => o.selected); return s ? s.value : ''; },
    set value(v) { raw = null; let hit = false; for (const o of options) { o.selected = (o.value === v); if (o.selected) hit = true; } if (!hit) raw = v; },
  };
}

/** Builds the page-mode block for `manifest`, evaluates its FIRST script against
 *  `els` and returns the registered execute plus a probe of what compute saw. */
function load(manifest, els, idMap = {}) {
  const block = buildBlock(manifest, 'manifests/fx.manifest.json', idMap, 'run');
  const first = /<script>\n([\s\S]*?)\n<\/script>/.exec(block)[1].replace('RESULT_GLOBAL', '__snap');
  let tool = null;
  const document = {
    modelContext: { registerTool(t) { tool = t; return Promise.resolve(); } },
    getElementById(id) { return els[id]; },
  };
  const seen = [];
  const run = async () => {
    const snap = {};
    for (const k of Object.keys(els)) snap[k] = els[k].checked !== undefined ? els[k].checked : els[k].value;
    seen.push(snap);
  };
  const __snap = null;
  new Function('document', 'run', '__snap', first)(document, run, __snap);
  return { block, execute: tool.execute, seen };
}

function manifestOf(properties, required = []) {
  return {
    mcp_tool_definition: { name: 'compute_fx', description: 'fixture', inputSchema: { type: 'object', required, properties } },
    execution: { function_name: 'run' },
  };
}

test('value input (number): call 2 omitting / null restores the default, not ""', async () => {
  const m = manifestOf({ price: { type: 'number' } });
  const els = { price: makeInput('1') };
  const { execute, seen } = load(m, els);
  await execute({ price: 9 });
  await execute({});
  await execute({ price: 7 });
  await execute({ price: null });
  assert.deepEqual(seen.map((s) => s.price), ['9', '1', '7', '1']);
});

test('checkbox: checked survives today; restored to defaultChecked on omit/null', async () => {
  const m = manifestOf({ flag: { type: 'boolean' } });
  const els = { flag: makeCheckbox(false) };
  const { execute, seen } = load(m, els);
  await execute({ flag: true });
  await execute({});
  await execute({ flag: true });
  await execute({ flag: null });
  assert.deepEqual(seen.map((s) => s.flag), [true, false, true, false]);
});

test('boolstring select: restored to its initially-selected option', async () => {
  const m = manifestOf({ cur: { type: 'boolean' } });
  const els = { cur: makeSelect(['', 'true', 'false'], '') };
  const { execute, seen } = load(m, els, { cur: { element_id: 'cur', via: 'boolstring' } });
  await execute({ cur: true });
  await execute({});
  assert.deepEqual(seen.map((s) => s.cur), ['true', '']);
});

test('JSON textarea (array): stale JSON text is restored to the initial text', async () => {
  const m = manifestOf({ rows: { type: 'array' } });
  const els = { rows: makeInput('[]') };
  const { execute, seen } = load(m, els, { rows: { element_id: 'rows', via: 'json' } });
  await execute({ rows: [1, 2] });
  await execute({ rows: null });
  assert.deepEqual(seen.map((s) => s.rows), ['[1,2]', '[]']);
});

test('art-12 style: select default "auto" (no "" option) is restored, never ""', async () => {
  const m = manifestOf({ message_type_override: { type: 'string' } });
  const els = { message_type_override: makeSelect(['auto', 'CheckoutRequest', 'CheckoutResponse'], 'auto') };
  const { execute, seen } = load(m, els);
  await execute({ message_type_override: 'CheckoutRequest' });
  await execute({});
  await execute({ message_type_override: null });
  assert.deepEqual(seen.map((s) => s.message_type_override), ['CheckoutRequest', 'auto', 'auto']);
});

test('art-732 style: preset value "0" is restored, never ""', async () => {
  const m = manifestOf({ stated_cushion: { type: 'number' } });
  const els = { stated_cushion: makeInput('0') };
  const { execute, seen } = load(m, els);
  await execute({ stated_cushion: 250 });
  await execute({});
  assert.deepEqual(seen.map((s) => s.stated_cushion), ['250', '0']);
});

test('(a) required typeless property: null is written as before, the reset is for optional properties only', async () => {
  const m = manifestOf({ issuer_regulator: {} }, ['issuer_regulator']);
  const els = { issuer_regulator: makeSelect(['', 'OCC', 'FDIC'], '') };
  const { execute, seen } = load(m, els);
  await execute({ issuer_regulator: 'OCC' });
  await execute({ issuer_regulator: null });
  assert.deepEqual(seen.map((s) => s.issuer_regulator), ['OCC', 'null']);
});

test('(b) optional x_null_distinct: undefined and null on a plain control restore the initial state', async () => {
  const m = manifestOf({ na: { type: 'string', x_null_distinct: true } });
  const els = { na: makeInput('') };
  const { execute, seen } = load(m, els);
  await execute({ na: 'x' });
  await execute({});
  await execute({ na: 'y' });
  await execute({ na: null });
  assert.deepEqual(seen.map((s) => s.na), ['x', '', 'y', '']);
});

test('(b) optional x_null_distinct on a JSON control: null is written as the JSON text "null"', async () => {
  const m = manifestOf({ blob: { type: 'object', x_null_distinct: true } });
  const els = { blob: makeInput('{}') };
  const { execute, seen } = load(m, els);
  await execute({ blob: null });
  await execute({});
  assert.deepEqual(seen.map((s) => s.blob), ['null', '{}']);
});

test('full-field call: every property present and non-null writes exactly as before, reset never taken', async () => {
  const m = manifestOf({ n: { type: 'number' }, f: { type: 'boolean' }, s: { type: 'string' } });
  const els = { n: makeInput('1'), f: makeCheckbox(true), s: makeInput('d') };
  const { block, execute, seen } = load(m, els);
  await execute({ n: 0, f: false, s: '' });
  assert.deepEqual(seen[0], { n: '0', f: false, s: '' });
  assert.ok(block.includes("if (params.n !== undefined && params.n !== null) document.getElementById('n').value = String(params.n);"));
});
