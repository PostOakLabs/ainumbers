#!/usr/bin/env node
/**
 * check-structural-carrier.selftest.mjs (MQ-STRUCTURAL-CHAIN-REFUSAL-GATE-1, GATE-SELFTEST-META-1 pair)
 *
 * RED/GREEN proof of the carrier gate's decision, driven through the REAL
 * assembler classifier (classifyAssembly): a chain-structural edit without a
 * carrier fails; the same edit with the carrier passes; a copy-only edit passes;
 * a node add passes; removals fail. Also asserts the fence: nothing here and no
 * workflow passes --land-structural.
 */
import assert from 'node:assert/strict'
import { readFileSync, readdirSync, mkdtempSync, mkdirSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve, dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { decide, exitFor, committedPathFor } from './check-structural-carrier.mjs'
import { classifyAssembly } from './assemble-chaingraph.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const classify = (c, a) => classifyAssembly(c, a, { targetExists: () => true })

const base = () => ({
  nodes: [{ tool_id: 'n1', v: 1 }],
  chains: [{ name: 'c1', title: 'T', description: 'D', regulatory_refs: ['r1'], steps: ['n1'] }],
})
const txt = (o) => JSON.stringify(o)
let n = 0
const t = (name, fn) => { fn(); n++; console.log(`ok - ${name}`) }

const committed = txt(base())

const structural = base(); structural.chains[0].regulatory_refs = ['r1', 'r2']
t('RED: chain-structural edit, committed tree lacks carrier -> REFUSED, block exits 1', () => {
  const r = decide(committed, txt(structural), classify)
  assert.equal(r.status, 'REFUSED')
  assert.equal(r.refusals[0].kind, 'chain-structural-edit')
  assert.equal(exitFor(r.status, 'block'), 1)
})
t('advisory mode never fails, even on REFUSED', () => {
  assert.equal(exitFor('REFUSED', 'advisory'), 0)
  assert.equal(exitFor('PARSE-ERROR', 'advisory'), 0)
})
t('GREEN: same edit WITH the carrier (committed == assembled) -> CLEAN, exit 0', () => {
  const r = decide(txt(structural), txt(structural), classify)
  assert.equal(r.status, 'CLEAN')
  assert.equal(exitFor(r.status, 'block'), 0)
})
t('GREEN: copy-only chain edit passes', () => {
  const o = base(); o.chains[0].description = 'new words'
  const r = decide(committed, txt(o), classify)
  assert.equal(r.status, 'OK')
  assert.equal(exitFor(r.status, 'block'), 0)
})
t('GREEN: node add passes', () => {
  const o = base(); o.nodes.push({ tool_id: 'n2' })
  const r = decide(committed, txt(o), classify)
  assert.equal(r.status, 'OK')
  assert.equal(exitFor(r.status, 'block'), 0)
})
t('GREEN: node modification and chain add pass', () => {
  const o = base(); o.nodes[0].v = 2; o.chains.push({ name: 'c2' })
  assert.equal(decide(committed, txt(o), classify).status, 'OK')
})
t('RED: node removed -> REFUSED', () => {
  const o = base(); o.nodes = []
  const r = decide(committed, txt(o), classify)
  assert.equal(r.status, 'REFUSED'); assert.equal(r.refusals[0].kind, 'node-removed')
})
t('RED: chain removed -> REFUSED', () => {
  const o = base(); o.chains = []
  const r = decide(committed, txt(o), classify)
  assert.equal(r.status, 'REFUSED'); assert.equal(r.refusals[0].kind, 'chain-removed')
})
t('RED: composer_url repoint to an unmappable url -> REFUSED', () => {
  const o = base(); o.chains[0].composer_url = 'https://elsewhere.example/x.html'
  const r = decide(committed, txt(o), classify)
  assert.equal(r.status, 'REFUSED'); assert.equal(r.refusals[0].kind, 'chain-composer-url-unmappable')
})
t('RED: unparseable side fails closed in block mode', () => {
  const r = decide(committed, '{not json', classify)
  assert.equal(r.status, 'PARSE-ERROR'); assert.equal(exitFor(r.status, 'block'), 1)
})
t('DERIVED_ROOT: advisory reads the derived root, block ignores it', () => {
  const saved = process.env.DERIVED_ROOT
  try {
    const dr = mkdtempSync(join(tmpdir(), 'carrier-dr-'))
    mkdirSync(join(dr, 'chaingraph'))
    writeFileSync(join(dr, 'chaingraph', 'chaingraph.json'), '{}')
    const own = join(here, '..', 'chaingraph', 'chaingraph.json')
    process.env.DERIVED_ROOT = dr
    assert.equal(resolve(committedPathFor('advisory', join(here, '..'))), resolve(dr, 'chaingraph', 'chaingraph.json'))
    assert.equal(resolve(committedPathFor('block', join(here, '..'))), resolve(own))
    delete process.env.DERIVED_ROOT
    assert.equal(resolve(committedPathFor('advisory', join(here, '..'))), resolve(own))
    rmSync(dr, { recursive: true, force: true })
  } finally {
    if (saved === undefined) delete process.env.DERIVED_ROOT; else process.env.DERIVED_ROOT = saved
  }
})
t('FENCE: no workflow nor this gate passes --land-structural', () => {
  const wfDir = resolve(here, '..', '.github', 'workflows')
  const bad = []
  for (const f of readdirSync(wfDir)) {
    if (/--land-structural/.test(readFileSync(join(wfDir, f), 'utf8'))) bad.push(f)
  }
  if (/--land-structural[= ]/.test(readFileSync(join(here, 'check-structural-carrier.mjs'), 'utf8').replace(/^\s*(\*|\/\/).*$/gm, '').replace(/`[^`]*`|'[^']*'/g, ''))) bad.push('check-structural-carrier.mjs')
  assert.deepEqual(bad, [])
})

console.log(`check-structural-carrier.selftest: ${n} checks passed`)
