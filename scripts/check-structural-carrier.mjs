#!/usr/bin/env node
/**
 * check-structural-carrier.mjs  (MQ-STRUCTURAL-CHAIN-REFUSAL-GATE-1)
 *
 * Refuses a tree whose shards make the assembler REFUSE (chain-structural-edit,
 * chain-removed, node-removed, chain-composer-url-unmappable / -target-missing)
 * unless the same tree already carries the matching chaingraph/chaingraph.json
 * (the `--land-structural` carrier: assembled == committed).
 *
 * Why: merge_group assembles with `assemble-chaingraph.mjs --out`, which runs no
 * classifier and exits 0 for ANY shard diff, so a refused-class edit merged and
 * the main-side regen was the first place the classifier ran (main's regen failed
 * for hours). This gate runs the SAME classifier (classifyAssembly +
 * repoTargetExists, imported from the tree's own assemble-chaingraph.mjs) over
 * (committed monolith, monolith assembled from the tree's shards).
 *
 *   node scripts/check-structural-carrier.mjs --mode block      # merge_group: exit 1 on REFUSED w/o carrier
 *   node scripts/check-structural-carrier.mjs --mode advisory   # pull_request: always exit 0, summary line
 *   [--root <tree>]   judge another checkout (default: this repo)
 *
 * This script never passes --land-structural and never writes into the tree: the
 * assembly goes to an os.tmpdir() scratch file via the assembler's `--out`.
 */
import { mkdtempSync, readFileSync, rmSync, appendFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve, dirname, join } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { spawnSync } from 'node:child_process'
import { derivedResolve, derivedRoot } from './_derived-resolve-lib.mjs'

const here = dirname(fileURLToPath(import.meta.url))

/**
 * Pure decision. `classify(committedObj, assembledObj)` is the assembler's
 * classifier. Equal texts are carrier-satisfied/clean by construction.
 * @returns {{status:'CLEAN'|'OK'|'REFUSED'|'PARSE-ERROR', refusals:object[], allowed:object[]}}
 */
export function decide(committedText, assembledText, classify) {
  if (committedText === assembledText) return { status: 'CLEAN', refusals: [], allowed: [] }
  let result
  try {
    result = classify(JSON.parse(committedText), JSON.parse(assembledText))
  } catch {
    return { status: 'PARSE-ERROR', refusals: [], allowed: [] }
  }
  if (result.refusals.length > 0) return { status: 'REFUSED', refusals: result.refusals, allowed: result.allowed }
  return { status: 'OK', refusals: [], allowed: result.allowed }
}

export function exitFor(status, mode) {
  if (mode === 'advisory') return 0
  return status === 'REFUSED' || status === 'PARSE-ERROR' ? 1 : 0
}

/**
 * Where the committed monolith is read from. Advisory (preflight / pull_request) with the house
 * DERIVED_ROOT set reads it through derivedResolve (the same overlay every DERIVED_ROOT-aware
 * gate uses, e.g. check-chain-domain.mjs). Block (merge_group) ALWAYS reads the judged tree's
 * own chaingraph.json: that is the point of the gate (a land carrier changes it in the same tree).
 */
export function committedPathFor(mode, root) {
  if (mode === 'advisory' && derivedRoot()) return derivedResolve('chaingraph', 'chaingraph.json')
  return join(root, 'chaingraph', 'chaingraph.json')
}

function arg(name, dflt) {
  const i = process.argv.indexOf(name)
  return i === -1 ? dflt : process.argv[i + 1]
}

async function main() {
  const mode = arg('--mode', 'block')
  if (mode !== 'block' && mode !== 'advisory') {
    console.error('check-structural-carrier: --mode must be block or advisory')
    process.exit(2)
  }
  const root = resolve(arg('--root', resolve(here, '..')))
  const assembler = join(root, 'scripts', 'assemble-chaingraph.mjs')
  const scratchDir = mkdtempSync(join(tmpdir(), 'structural-carrier-'))
  const scratch = join(scratchDir, 'chaingraph.json')
  try {
    const run = spawnSync(process.execPath, [assembler, '--out', scratch], { encoding: 'utf8' })
    if (run.status !== 0) {
      console.error(`check-structural-carrier: assembler --out failed (exit ${run.status}): ${run.stderr || run.stdout}`)
      process.exitCode = mode === 'advisory' ? 0 : 1
      return
    }
    const assembledText = readFileSync(scratch, 'utf8')
    let committedText = ''
    try { committedText = readFileSync(committedPathFor(mode, root), 'utf8') } catch { /* none */ }
    const mod = await import(pathToFileURL(assembler).href)
    const classify = (c, a) => mod.classifyAssembly(c, a, { targetExists: mod.repoTargetExists })
    const out = decide(committedText, assembledText, classify)
    const exit = exitFor(out.status, mode)
    if (out.status === 'REFUSED') {
      const lines = out.refusals.map((r) => `${r.kind} ${r.key}${r.fields ? ` [${r.fields.join(', ')}]` : ''}: ${r.reason}`)
      const head = `needs a --land-structural carrier: ${out.refusals.length} change(s) the assembler REFUSES and chaingraph/chaingraph.json does not carry them.`
      console.error(`::${mode === 'advisory' ? 'warning' : 'error'} title=Structural chain change without carrier::${head}`)
      console.error(`${head}\n  ${lines.join('\n  ')}`)
      console.error('  A human ASSEMBLE/LAND row lands the carrier (node scripts/assemble-chaingraph.mjs --land-structural=<ROW-ID>); queue the carrier first or together.')
      if (process.env.GITHUB_STEP_SUMMARY) {
        appendFileSync(process.env.GITHUB_STEP_SUMMARY, `### Structural carrier (${mode})\n\n${head}\n\n${lines.map((l) => `- ${l}`).join('\n')}\n`)
      }
    } else {
      console.log(`check-structural-carrier (${mode}): ${out.status} — ${out.status === 'CLEAN' ? 'chaingraph.json matches its shards' : out.status === 'OK' ? `${out.allowed.length} auto-landable change(s), nothing refused` : 'could not parse'}.`)
    }
    process.exitCode = exit
  } finally {
    rmSync(scratchDir, { recursive: true, force: true })
  }
}

if (process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url))) {
  await main()
}
