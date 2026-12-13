#!/usr/bin/env node
/**
 * scripts/gen-estate-map.mjs
 *
 * SSOT: data/suite-map.json (rail[] -- 3 stops; concepts[] -- 5 conceptual steps)
 *
 * Renders the agent-facing "How the estate fits together" markdown section
 * and injects it into llms.txt between the ESTATE-MAP sentinels. Text only --
 * no visual rail, no wf- / wayfinder CSS, no numeral glyphs (do-not-regress,
 * see scripts/gen-wayfinder.mjs header).
 *
 * LLMS-TXT-AGENTIC-1 (2026-09-05): also renders the "What an agent can do
 * here" block between the AGENT-TASKS sentinels in the same file. This script
 * stays the SINGLE writer for both llms.txt marker regions (SO #35 -- do not
 * add a second writer).
 *
 * TODO-SSOT (2026-09-05, LLMS-TXT-AGENTIC-1): the agent task lines and the
 * four agent rules are embedded fallbacks sourced from
 * research/WEBMCP-AGENT-SHOWCASE-PROMPTS-2026-09-05.md §1-§5 and the
 * AGENT-REACH-BUILD-SPEC §3.4 rule list. When mcp/showcase-prompts.json
 * (MCP-SHOWCASE-PROMPTS-1) and agent-kit/kit.json (AIN-AGENT-KIT-1) land,
 * this generator already prefers them; delete the fallbacks then.
 *
 * Usage:
 *   node scripts/gen-estate-map.mjs          # inject into llms.txt
 *   node scripts/gen-estate-map.mjs --check  # freshness gate (exit 1 if stale)
 */
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertMarkerRegion } from './_marker-region-lib.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const MAP_PATH = resolve(REPO, 'data', 'suite-map.json');
const LLMS_PATH = resolve(REPO, 'llms.txt');
const PROMPTS_PATH = resolve(REPO, 'mcp', 'showcase-prompts.json');
const KIT_PATH = resolve(REPO, 'agent-kit', 'kit.json');

const START = '<!--ESTATE-MAP:start-->';
const END = '<!--ESTATE-MAP:end-->';
const AGENT_HEADING = '## What an agent can do here';
const AGENT_START = '<!--AGENT-TASKS:start-->';
const AGENT_END = '<!--AGENT-TASKS:end-->';
// INFRA-PAGE-1 (2026-09-08): third marker region owned by this single writer —
// the "Infrastructure map" block, one line per category with its page count,
// sourced from the derived registry (data/infra-registry.json, written by
// gen-infra-registry.mjs; the human map and the agent map stay one file).
const INFRA_REGISTRY_PATH = resolve(REPO, 'data', 'infra-registry.json');
const INFRA_HEADING = '## Infrastructure map';
const INFRA_START = '<!--INFRA-MAP:start-->';
const INFRA_END = '<!--INFRA-MAP:end-->';

// EVREG-1 (2026-09-22): fourth marker region owned by this single writer — the
// claim-level evidence register block. Deliberately a FIXED text block that
// reads no file: the register's claim set changes independently of this map,
// and coupling them would make llms.txt stale on every claim edit. The block
// points agents at the two stable surfaces (landing page + claims.json); the
// per-claim snapshot links live on the landing page.
const EVIDENCE_HEADING = '## Claim-level evidence register';
const EVIDENCE_START = '<!--EVIDENCE-REGISTER:start-->';
const EVIDENCE_END = '<!--EVIDENCE-REGISTER:end-->';
const CATEGORY_ORDER = ['run', 'verify', 'anchor', 'convert', 'agents', 'learn', 'helm', 'guide'];
const CATEGORY_LABELS = {
  run: 'Run', verify: 'Verify', anchor: 'Anchor', convert: 'Convert',
  agents: 'Agents', learn: 'Learn', helm: 'Helm', guide: 'Guide',
};

function audienceLabel(a) {
  if (a === 'agent') return 'agent';
  if (a === 'human') return 'human';
  return 'human + agent';
}

export function renderEstateMap(map) {
  const lines = [];
  lines.push('The AINumbers estate is a closed loop. The user-facing navigation rail has three stops:');
  lines.push('');
  map.rail.forEach((stop, i) => {
    const surfaces = stop.surfaces
      .map(s => `${s.name} (${s.url}, ${audienceLabel(s.audience)})`)
      .join('; ');
    const micro = stop.microtext ? ` (${stop.microtext})` : '';
    lines.push(`${i + 1}. **${stop.label}**${micro} -- ${stop.one_line_role}. Surfaces: ${surfaces}.`);
  });
  lines.push('');
  lines.push('The underlying conceptual model has five steps that map onto those three stops:');
  lines.push('');
  map.concepts.forEach((c, i) => {
    lines.push(`${i + 1}. **${c.label}** -- ${c.one_line_role} (${c.host})`);
  });
  lines.push('');
  lines.push(`Machine-readable rail and concept map (surfaces, URLs, audiences): \`https://ainumbers.co/data/suite-map.json\``);
  return lines.join('\n');
}

// ── Agent tasks (LLMS-TXT-AGENTIC-1) ────────────────────────────────────────
// Fallback task lines: task -> tool/chain -> verify surface. One per showcase
// prompt in research/WEBMCP-AGENT-SHOWCASE-PROMPTS-2026-09-05.md §1-§5.
const FALLBACK_TASKS = [
  {
    id: 'cross-transport-determinism',
    task: 'Prove cross-transport determinism',
    path: 'run the same tool in the page (WebMCP) and on the remote MCP with identical inputs, then compare the two execution_hash values',
    verify: 'verify_execution_hash, then build_session_receipt and anchor the session root at https://anchor.ainumbers.co/mcp (OpenTimestamps)',
  },
  {
    id: 'mandated-agentic-commerce',
    task: 'Run agentic commerce under a signed policy',
    path: 'find_chain("agent commerce conformance"), sign a Work Mandate (OCG §22) with vc_issue, then run_chain with a synthetic over-cap cart and expect a recorded escalation',
    verify: 'the §21 gate replay on the returned ledger_url',
  },
  {
    id: 'zero-egress-evidence-pack',
    task: 'Produce a regulatory evidence pack without the data leaving the browser',
    path: 'run the four EMIR Refit validators (art-154/155/157/158) in-page on synthetic data, then send hashes only to build_evidence_pack',
    verify: 'anchor_batch (Sigstore TSA + OpenTimestamps) and the ledger fragment link',
  },
  {
    id: 'content-credentials',
    task: 'Check content credentials before publishing',
    path: 'validate a C2PA manifest plus AI Act Art. 50 marking (art-123/126/127), then run_chain("content-credential-verification")',
    verify: 'build_disclosure_manifest, verify_disclosure_inclusion, and anchor_hash (OpenTimestamps)',
  },
  {
    id: 'air-gapped-control-plane',
    task: 'Run an air-gapped workflow with a human release step',
    path: 'helmd (loopback-only MCP): workflow.dry_run then workflow.run, then artifact.verify',
    verify: 'evidence.export requires a consent ticket minted by a human in the Helm UI; the bundle verifies offline with helmd verify',
  },
];

// Fallback rules, from AGENT-REACH-BUILD-SPEC §3.4 (the kit.json verify rules).
const FALLBACK_RULES = [
  'Use synthetic data only.',
  'Verify with `verify_execution_hash` before trusting any result.',
  'Return a ledger link for any run you report.',
  'Never paste PII into any tool input.',
];

function loadTasks() {
  if (!existsSync(PROMPTS_PATH)) return FALLBACK_TASKS;
  let parsed;
  try {
    parsed = JSON.parse(readFileSync(PROMPTS_PATH, 'utf8'));
  } catch {
    return FALLBACK_TASKS;
  }
  // SSOT shapes accepted: a bare array, or the landed {prompts: [...]} envelope
  // (mcp/showcase-prompts.json, MCP-SHOWCASE-PROMPTS-1). verify_surface may be
  // a string or an array of verify-surface URLs.
  const prompts = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.prompts) ? parsed.prompts : null);
  if (!Array.isArray(prompts) || prompts.length === 0) return FALLBACK_TASKS;
  return prompts.map((p) => {
    const verify = Array.isArray(p.verify_surface) ? p.verify_surface.join('; ') : (p.verify_surface || '');
    return {
      id: p.id,
      task: p.title || p.id,
      path: p.one_line || '',
      verify,
    };
  });
}

function loadRules() {
  if (!existsSync(KIT_PATH)) return FALLBACK_RULES;
  const kit = JSON.parse(readFileSync(KIT_PATH, 'utf8'));
  const rules = kit.verify_rules || kit.rules;
  if (!Array.isArray(rules) || rules.length === 0) return FALLBACK_RULES;
  return rules;
}

export function renderAgentTasks() {
  const lines = [];
  lines.push('One line per showcase task: [task](the page or endpoint to open): what to run. Connect to `https://mcp.ainumbers.co/mcp`; browser pages expose the same tools via WebMCP. Re-verify any result at https://ledger.ainumbers.co/.');
  lines.push('');
  loadTasks().forEach((t) => {
    // ORA-STATIC-FIXES-1: markdown-link list lines. Link target = the most
    // specific verify-surface URL (a chaingraph page when one is named), else
    // the first URL, else the MCP endpoint.
    const urls = (String(t.verify).match(/https?:\/\/[^\s;,)]+/g) || []).map((u) => u.replace(/[.]+$/, ''));
    const url = urls.find((u) => u.includes('/chaingraph/')) || urls[0] || 'https://mcp.ainumbers.co/mcp';
    lines.push(`- [${t.task}](${url}): ${t.path}`);
  });
  lines.push('');
  lines.push(`Discovery: \`find_chain(query)\` for a named workflow, \`find_tool(query)\` for a single calculator, \`tools/list\` on the MCP endpoint for the live catalog.`);
  lines.push('');
  lines.push(`Agent rules: ${loadRules().join(' ')}`);
  return lines.join('\n');
}

export function renderInfraMap() {
  if (!existsSync(INFRA_REGISTRY_PATH)) {
    // Registry not on disk yet (fresh PR checkout before gen-infra-registry
    // runs): keep the sentinels EMPTY rather than emitting a stale hand list.
    return '';
  }
  const registry = JSON.parse(readFileSync(INFRA_REGISTRY_PATH, 'utf8'));
  const lines = [];
  lines.push(`Every non-tool page, derived from the page registry (category meta in each page's head) and rendered at https://ainumbers.co/infrastructure.html. ${registry.length} pages:`);
  lines.push('');
  const counts = new Map();
  for (const r of registry) counts.set(r.category, (counts.get(r.category) || 0) + 1);
  for (const cat of CATEGORY_ORDER) {
    if (!counts.has(cat)) continue;
    lines.push(`- **${CATEGORY_LABELS[cat]}** -> ${counts.get(cat)} page(s)`);
  }
  lines.push('');
  lines.push('Per-page detail (title, description, category, facts): `https://ainumbers.co/data/infra-registry.json`.');
  return lines.join('\n');
}

// EVREG-1: fixed block — the register's claim set is intentionally NOT read
// here (no file reads, no drift coupling). See the region constants above.
export function renderEvidenceRegister() {
  const lines = [];
  lines.push('Registered public numbers on this site carry a claim-level evidence entry binding them to their source surface, an as_of date, a review_by commitment, and a point-in-time snapshot of the exact source line.');
  lines.push('');
  lines.push('- Landing page (with per-claim snapshot links): `https://ainumbers.co/evidence/index.html`');
  lines.push('- Machine-readable register: `https://ainumbers.co/evidence/claims.json`');
  lines.push('- Per-claim snapshots: `https://ainumbers.co/source/<claim-id>.txt`');
  lines.push('');
  lines.push('If a page drifts from its snapshot, the register gate stays red until the claim is re-reviewed -- the register is reviewed forward, never silently rewritten.');
  return lines.join('\n');
}

// PRIVCLAIM-SITEWIDE-GENERATOR-SSOT-1: the privacy-stance sentences in llms.txt
// come from ONE exported table, so the font qualifier is edited in one PR-
// authorable place. Each entry is an inline marker region on its own line,
// `<!--PRIVACY-STANCE-<id>:start-->text<!--PRIVACY-STANCE-<id>:end-->`. The
// legacy sentence (still unmarked on main) is healed in place on first run,
// so the PR never touches llms.txt: main's regen writes the markers.
export const FONT_QUALIFIER = 'apart from the font request on page load';
export const PRIVACY_STANCE = [
  {
    id: 'OFFLINE',
    legacy: 'Zero PII. Zero server calls. Zero install.',
    text: `Zero PII. Zero server calls, ${FONT_QUALIFIER}. Zero install.`,
  },
  {
    id: 'CLIENT-ONLY',
    legacy: "No data leaves the user's tab.",
    text: `No tool data leaves the user's tab, ${FONT_QUALIFIER}.`,
  },
  {
    id: 'ZERO-PII',
    legacy: 'No tracking, no cookies, no analytics, no API calls after initial page load.',
    text: 'No tracking, no cookies, no analytics, no API calls after initial page load (fonts are fetched from Google on load, see https://ainumbers.co/privacy.html).',
  },
  {
    id: 'LEDGER',
    legacy: 'Zero transmission except user-initiated anchor call to anchor.ainumbers.co. No analytics, no tracking, no server.',
    text: `Zero transmission of artifact data except the user-initiated anchor call to anchor.ainumbers.co and the font request on page load. No analytics, no tracking, no server.`,
  },
];

const psStart = (id) => `<!--PRIVACY-STANCE-${id}:start-->`;
const psEnd = (id) => `<!--PRIVACY-STANCE-${id}:end-->`;

// Pure: returns the text with every privacy-stance region present and fresh.
// Throws when a region has neither markers nor its exact legacy sentence.
export function applyPrivacyStance(src) {
  let out = src;
  for (const e of PRIVACY_STANCE) {
    const s = psStart(e.id);
    const en = psEnd(e.id);
    assertMarkerRegion(out, s, en, `gen-estate-map (llms.txt PRIVACY-STANCE-${e.id})`, { allowZero: true });
    const block = `${s}${e.text}${en}`;
    const i = out.indexOf(s);
    if (i !== -1) {
      const j = out.indexOf(en, i) + en.length;
      out = out.slice(0, i) + block + out.slice(j);
    } else if (out.includes(e.legacy)) {
      out = out.replace(e.legacy, () => block);
    } else {
      throw new Error(`gen-estate-map: PRIVACY-STANCE-${e.id} has neither markers nor its legacy sentence in llms.txt`);
    }
  }
  return out;
}

function main() {
  const check = process.argv.includes('--check');
  const map = JSON.parse(readFileSync(MAP_PATH, 'utf8'));
  const body = renderEstateMap(map);
  const block = `${START}\n${body}\n${END}`;
  const agentBlock = `${AGENT_HEADING}\n${AGENT_START}\n${renderAgentTasks()}\n${AGENT_END}`;
  const infraBlock = `${INFRA_HEADING}\n${INFRA_START}\n${renderInfraMap()}\n${INFRA_END}`;
  const evidenceBlock = `${EVIDENCE_HEADING}\n${EVIDENCE_START}\n${renderEvidenceRegister()}\n${EVIDENCE_END}`;

  let src = readFileSync(LLMS_PATH, 'utf8');

  // MARKER-COUNT GUARDS (see scripts/_marker-region-lib.mjs): first-match
  // replaces let a duplicated sentinel silently ship a stale second copy of a
  // generated region. ESTATE-MAP: exactly one pair. AGENT-TASKS and INFRA-MAP:
  // at most one pair each (zero is valid — the insert path below heals a
  // first run).
  try {
    assertMarkerRegion(src, START, END, 'gen-estate-map (llms.txt ESTATE-MAP)');
    assertMarkerRegion(src, AGENT_START, AGENT_END, 'gen-estate-map (llms.txt AGENT-TASKS)', { allowZero: true });
    assertMarkerRegion(src, INFRA_START, INFRA_END, 'gen-estate-map (llms.txt INFRA-MAP)', { allowZero: true });
    assertMarkerRegion(src, EVIDENCE_START, EVIDENCE_END, 'gen-estate-map (llms.txt EVIDENCE-REGISTER)', { allowZero: true });
  } catch (e) {
    console.error('gen-estate-map: ' + e.message);
    process.exit(1);
  }

  const re = new RegExp(`${START}[\\s\\S]*?${END}`);
  if (!re.test(src)) {
    console.error(`gen-estate-map: sentinels ${START} / ${END} not found in llms.txt`);
    process.exit(1);
  }
  let next = src.replace(re, block);

  // AGENT-TASKS region: replace between sentinels; if the sentinels are not in
  // the file yet (first run after this generator ships), insert the whole
  // block right after the ESTATE-MAP region so one run heals main.
  const agentRe = new RegExp(`${AGENT_HEADING}\\n${AGENT_START}[\\s\\S]*?${AGENT_END}`);
  if (agentRe.test(next)) {
    next = next.replace(agentRe, agentBlock);
  } else {
    const anchor = next.indexOf(END);
    if (anchor === -1) {
      console.error('gen-estate-map: cannot locate ESTATE-MAP end to insert AGENT-TASKS block');
      process.exit(1);
    }
    const at = anchor + END.length;
    next = next.slice(0, at) + '\n\n' + agentBlock + next.slice(at);
  }

  // INFRA-MAP region (INFRA-PAGE-1): same insert-if-absent pattern as
  // AGENT-TASKS so one run heals main.
  const infraRe = new RegExp(`${INFRA_HEADING}\\n${INFRA_START}[\\s\\S]*?${INFRA_END}`);
  if (infraRe.test(next)) {
    next = next.replace(infraRe, infraBlock);
  } else {
    const at = next.indexOf(AGENT_END) + AGENT_END.length;
    next = next.slice(0, at) + '\n\n' + infraBlock + next.slice(at);
  }

  // EVIDENCE-REGISTER region (EVREG-1): same insert-if-absent pattern, after
  // the INFRA-MAP region, so one run heals main.
  const evidenceRe = new RegExp(`${EVIDENCE_HEADING}\\n${EVIDENCE_START}[\\s\\S]*?${EVIDENCE_END}`);
  if (evidenceRe.test(next)) {
    next = next.replace(evidenceRe, evidenceBlock);
  } else {
    const at = next.indexOf(INFRA_END) + INFRA_END.length;
    next = next.slice(0, at) + '\n\n' + evidenceBlock + next.slice(at);
  }

  try {
    next = applyPrivacyStance(next);
  } catch (e) {
    console.error('gen-estate-map: ' + e.message);
    process.exit(1);
  }

  if (check) {
    if (next !== src) {
      console.error('gen-estate-map --check: llms.txt is stale (estate map, agent tasks, infra map or evidence register). Run `node scripts/gen-estate-map.mjs`.');
      process.exit(1);
    }
    console.log('gen-estate-map --check: llms.txt estate map, agent tasks, infra map and evidence register are fresh.');
    return;
  }

  writeFileSync(LLMS_PATH, next);
  console.log('gen-estate-map: llms.txt estate map, agent tasks, infra map and evidence register regenerated.');
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
