#!/usr/bin/env node
/**
 * gen-agent-kit.mjs — AIN-AGENT-KIT-1 (AGENT-REACH-BUILD-SPEC §3.4)
 *
 * Emits every host artifact of the estate's agent kit from ONE hand-written
 * input, `agent-kit/kit.json` (generator law: hand-copies drift; anything on
 * more than one surface is emitted from one source).
 *
 * Emitted set (all deterministic — sorted JSON keys, LF newlines, fixed zip
 * mtime 2026-01-01T00:00:00Z, store-only zip with sorted entries):
 *   agent-kit/skill/SKILL.md                                 (AgentSkills)
 *   agent-kit/openclaw/openclaw.mcp.json                     (OpenClaw fragment)
 *   agent-kit/claude-plugin/.claude-plugin/plugin.json       (Claude/Cowork plugin)
 *   agent-kit/claude-plugin/skills/ainumbers/SKILL.md        (plugin-embedded skill)
 *   agent-kit/claude-plugin/commands/<prompt-id>.md          (five slash commands)
 *   agent-kit/gemini/gemini-extension.json                   (Gemini CLI extension)
 *   agent-kit/cursor.mcp.json                                (Cursor config)
 *   agent-kit/vscode.mcp.json                                (VS Code config)
 *   agent-kit/goose-deeplink.txt                             (Goose deeplink)
 *   agent-kit/ainumbers-skill.zip                            (skill bundle for import)
 *
 * No external library and no npm (SO #10): the zip is written by a minimal
 * store-only writer below (node builtins only, CRC-32 implemented locally).
 *
 * Freshness is enforced by scripts/check-agent-kit.mjs (regenerate to temp,
 * byte-compare), wired into preflight.mjs after the copy-hallmarks gate.
 * Determinism proof: two consecutive generations are byte-identical (sha256
 * quoted in the row's PR).
 */

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';

// `--out <dir>` redirects emission (used by check-agent-kit.mjs to regenerate
// into a temp dir for the byte-compare; default writes into the repo tree).
const outArgIdx = process.argv.indexOf('--out');
const outRoot = outArgIdx !== -1 ? resolve(process.argv[outArgIdx + 1]) : null;

const repoRoot = outRoot ?? resolve(dirname(fileURLToPath(import.meta.url)), '..');
const kitDir = outRoot
  ? resolve(dirname(fileURLToPath(import.meta.url)), '..', 'agent-kit') // kit source always from the real repo
  : join(repoRoot, 'agent-kit');
const kit = JSON.parse(readFileSync(join(kitDir, 'kit.json'), 'utf8'));

// Prompt bodies come from the SSOT (AGENT-REACH-BUILD-SPEC §3.3: prompts.html,
// the worker's prompts/list and the agent kit render the same file). kit.json
// references the five ids; MCP-SHOWCASE-PROMPTS-1 (#1730) landed the SSOT, so
// the earlier TODO-SSOT embedded-bodies stage is resolved and must NOT return.
const ssotPath = join(dirname(fileURLToPath(import.meta.url)), '..', kit.prompts_ssot.file);
const ssotParsed = JSON.parse(readFileSync(ssotPath, 'utf8'));
// Both published shapes accepted (mirrors gen-estate-map.mjs loadTasks): a bare
// array of prompt objects, or the {prompts: [...]} envelope.
const ssotPrompts = Array.isArray(ssotParsed) ? ssotParsed : ssotParsed.prompts;
if (!Array.isArray(ssotPrompts)) {
  console.error('gen-agent-kit: ' + kit.prompts_ssot.file + ' has neither an array nor a prompts[] envelope');
  process.exit(1);
}
const ssotById = new Map(ssotPrompts.map((p) => [p.id, p]));
if (kit.prompts_ssot.ids.length !== 5 || !kit.prompts_ssot.ids.every((id) => ssotById.has(id))) {
  console.error('gen-agent-kit: kit.json prompts_ssot.ids must list exactly the five ids present in ' + kit.prompts_ssot.file);
  process.exit(1);
}
const prompts = kit.prompts_ssot.ids.map((id) => ssotById.get(id));
const MCP_URL = kit.estate.mcp_url;

// --- determinism helpers -----------------------------------------------------

/** Stringify with recursively sorted object keys (arrays keep order). */
function sortedStringify(value, indent = 2) {
  const seen = new WeakSet();
  function sort(v) {
    if (v === null || typeof v !== 'object') return v;
    if (seen.has(v)) throw new Error('cycle in kit data');
    seen.add(v);
    if (Array.isArray(v)) return v.map(sort);
    const out = {};
    for (const k of Object.keys(v).sort()) out[k] = sort(v[k]);
    return out;
  }
  return JSON.stringify(sort(value), null, indent) + '\n';
}

// --- minimal store-only zip writer (node builtins, no dependencies) ----------

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

/**
 * Build a store-only (no compression) zip. Fixed DOS mtime
 * 2026-01-01T00:00:00Z, entries sorted by name — byte-identical output for
 * identical inputs, verified by check-agent-kit.mjs.
 */
function buildStoreZip(entries) {
  const FIXED_DOS_TIME = 0x0000; // 00:00:00
  const FIXED_DOS_DATE = ((2026 - 1980) << 9) | (1 << 5) | 1; // 2026-01-01
  const enc = (s) => Buffer.from(s, 'utf8');
  const locals = [];
  const centrals = [];
  let offset = 0;
  for (const name of entries.map((e) => e.name).sort()) {
    const data = entries.find((e) => e.name === name).data;
    const nameBuf = enc(name);
    const crc = crc32(data);
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4); // version needed
    local.writeUInt16LE(0, 6); // flags
    local.writeUInt16LE(0, 8); // method: store
    local.writeUInt16LE(FIXED_DOS_TIME, 10);
    local.writeUInt16LE(FIXED_DOS_DATE, 12);
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(data.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(nameBuf.length, 26);
    local.writeUInt16LE(0, 28);
    locals.push(local, nameBuf, data);
    const central = Buffer.alloc(46);
    central.writeUInt32LE(0x02014b50, 0);
    central.writeUInt16LE(20, 4);
    central.writeUInt16LE(20, 6);
    central.writeUInt16LE(0, 8);
    central.writeUInt16LE(0, 10);
    central.writeUInt16LE(FIXED_DOS_TIME, 12);
    central.writeUInt16LE(FIXED_DOS_DATE, 14);
    central.writeUInt32LE(crc, 16);
    central.writeUInt32LE(data.length, 20);
    central.writeUInt32LE(data.length, 24);
    central.writeUInt16LE(nameBuf.length, 28);
    central.writeUInt32LE(offset, 42);
    centrals.push(central, nameBuf);
    offset += 30 + nameBuf.length + data.length;
  }
  const centralSize = centrals.reduce((n, b) => n + b.length, 0);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(entries.length, 8);
  end.writeUInt16LE(entries.length, 10);
  end.writeUInt32LE(centralSize, 12);
  end.writeUInt32LE(offset, 16);
  return Buffer.concat([...locals, ...centrals, end]);
}

// --- artifact builders -------------------------------------------------------

const SKILL_BODY = `${kit.name}: the AINumbers deterministic compliance estate over MCP.

Find the right tool with find_chain / find_tool, run it, verify the artifact
with verify_execution_hash before trusting any verdict, and hand back the
ledger link so a human can re-verify without contacting anyone.

Rules (binding, from kit.json):
${kit.verify_rules.map((r) => `- ${r}`).join('\n')}

Surfaces: MCP ${MCP_URL} · anchor MCP ${kit.estate.anchor_mcp_url}
Ledger ${kit.estate.ledger_url} · catalog ${kit.estate.llms_txt}

Deep links follow the fragment-only contract in kit.json (deeplink_contract):
#p=v1.<base64url(gzip(JSON policy_parameters))> plus optional &run=1.

Showcase prompts: ${prompts.map((p) => p.id).join(', ')} (bodies: ${kit.prompts_ssot.file}).
`;

/** AgentSkills frontmatter — the field list check-agent-kit.mjs validates. */
function skillMd() {
  const description =
    `${kit.description} Rules: synthetic data only; verify with verify_execution_hash ` +
    `before trusting; return a ledger link; never paste PII. MCP: ${MCP_URL}`;
  if (description.length > 1024) throw new Error('SKILL.md description exceeds 1024 chars');
  return [
    '---',
    `name: ${kit.name}`,
    `description: ${description}`,
    `license: ${kit.license}`,
    'metadata:',
    '  openclaw:',
    '    requires:',
    '      bins: []',
    '---',
    '',
    `# ${kit.title} agent skill`,
    '',
    SKILL_BODY,
  ].join('\n');
}

function mcpServerBlock() {
  return { mcpServers: { [kit.name]: { type: 'http', url: MCP_URL } } };
}

function pluginJson() {
  return {
    name: kit.name,
    version: kit.kit_version,
    description: kit.description,
    author: { name: 'Post Oak Labs' },
    homepage: kit.estate.site,
    license: kit.license,
  };
}

function geminiExtension() {
  return {
    name: kit.name,
    version: kit.kit_version,
    description: kit.description,
    mcpServers: { [kit.name]: { httpUrl: MCP_URL } },
    contextFileName: 'ainumbers-context.md',
  };
}

function cursorMcp() {
  return mcpServerBlock();
}

function vscodeMcp() {
  return {
    servers: {
      [kit.name]: { type: 'http', url: MCP_URL },
    },
  };
}

function gooseDeeplink() {
  // AGENT-REACH-BUILD-SPEC §3.5 static anchor (emitted here as copy-paste text;
  // the mcp.html/start.html link blocks belong to MCP-INSTALL-LINKS-1).
  const description = 'Deterministic regulatory compliance tools with verifyable receipts';
  return [
    'Goose: paste this deeplink into a browser or run `goose extension install` equivalents:',
    `goose://extension?url=${encodeURIComponent(MCP_URL)}&type=streamable_http&id=${kit.name}&name=${kit.title}&description=${encodeURIComponent(description)}`,
    '',
  ].join('\n');
}

function commandMd(prompt) {
  return [
    '---',
    `description: ${prompt.one_line}`,
    '---',
    '',
    `# ${prompt.title}`,
    '',
    prompt.body,
    '',
    '---',
    '',
    'Finish by stating the execution_hash you received and the ledger link a human can verify it at.',
    '',
  ].join('\n');
}

// --- AINUMBERS-SKILLS-PLUGIN-1: marketplace, license, .mcp.json, extra skills --

/** Extra plugin skills. Hand-written bodies live here (one source), emitted once. */
const EXTRA_SKILLS = [
  {
    name: 'receipt-labelling',
    description:
      'How to label an AINumbers receipt. An execution_hash proves that fixed inputs produced a fixed output under a named kernel; ' +
      'it does not prove the inputs were true, the policy was right, or anyone approved the result. Use when quoting, summarising or relaying a receipt.',
    body: [
      '# Receipt labelling',
      '',
      'An AINumbers receipt carries an execution_hash. Quote it with the label below so a reader knows what it covers.',
      '',
      '## What the hash proves',
      '- The same policy_parameters and the same output_payload hash to the same value on any machine.',
      '- The result came from the named kernel and version, so anyone can recompute it and compare.',
      '- The artifact was not edited after the hash was taken. Any changed byte changes the hash.',
      '',
      '## What the hash leaves open',
      '- Whether the input figures were true. The kernel computes on what it was given.',
      '- Whether the policy parameters suit the reader\'s situation or the governing rule.',
      '- Whether a person reviewed, approved or signed the result.',
      '- Any statement about when the run happened, unless a separate time anchor is attached.',
      '',
      '## How to word it',
      '- Say "recomputed receipt" after you have run verify_execution_hash and it matched.',
      '- Say "unverified receipt" when you only copied the hash from somewhere.',
      '- Give the hash, the tool name and the ledger link together, so the reader can re-check offline.',
      '- Keep the verdict and the receipt label in separate sentences. The label describes the run; the verdict describes the numbers.',
      '',
    ].join('\n'),
  },
  {
    name: 'no-held-credentials',
    description:
      'AINumbers is verify-only. It holds no keys, tokens or accounts for the user and signs nothing on their behalf. ' +
      'Use when a task asks the agent to paste a secret, connect an account, or sign or send something through AINumbers tools.',
    body: [
      '# No held credentials',
      '',
      'The AINumbers MCP server at ' + MCP_URL + ' needs no sign-in. It computes receipts from the inputs in the request and returns them.',
      '',
      '## What this means for the agent',
      '- Never ask the user for an API key, seed phrase, private key, password or bearer token for any AINumbers tool.',
      '- Never put a secret into policy_parameters or any tool argument. Arguments are echoed into the receipt.',
      '- Use synthetic or already public data. Do not paste personal data.',
      '- If a task needs a signature or a funds movement, say so and hand the receipt back to the user. AINumbers verifies; it does not sign or send.',
      '',
      '## Checking the claim',
      '- Run verify_execution_hash on any receipt before relying on it.',
      '- Link the ledger entry so the user can re-verify without contacting anyone.',
      '',
    ].join('\n'),
  },
];

function extraSkillMd(s) {
  if (s.description.length > 1024) throw new Error(`${s.name} description exceeds 1024 chars`);
  return [
    '---',
    `name: ${s.name}`,
    `description: ${s.description}`,
    `license: ${kit.license}`,
    'metadata:',
    '  openclaw:',
    '    requires:',
    '      bins: []',
    '---',
    '',
    s.body,
  ].join('\n');
}

function marketplaceJson() {
  return {
    name: kit.name,
    owner: { name: 'Post Oak Labs' },
    metadata: { description: kit.description },
    plugins: [
      { name: kit.name, source: './', description: kit.description, version: kit.kit_version, license: kit.license },
    ],
  };
}

function licenseText() {
  return [
    'Creative Commons Attribution 4.0 International (CC BY 4.0)',
    '',
    `Copyright Post Oak Labs. The content of this plugin (${kit.name}) is licensed under CC BY 4.0.`,
    'You may share and adapt it for any purpose, including commercially, if you give appropriate credit,',
    'link to the license, and indicate if changes were made.',
    '',
    'Full legal code: https://creativecommons.org/licenses/by/4.0/legalcode',
    'Summary: https://creativecommons.org/licenses/by/4.0/',
    '',
  ].join('\n');
}

// --- emit --------------------------------------------------------------------

const emitted = new Map(); // repo-relative path -> Buffer

function emit(relPath, content) {
  emitted.set(relPath, Buffer.isBuffer(content) ? content : Buffer.from(content, 'utf8'));
}

emit('agent-kit/skill/SKILL.md', skillMd());
emit('agent-kit/openclaw/openclaw.mcp.json', sortedStringify(mcpServerBlock()));
emit('agent-kit/claude-plugin/.claude-plugin/plugin.json', sortedStringify(pluginJson()));
emit('agent-kit/claude-plugin/skills/ainumbers/SKILL.md', skillMd());
for (const p of prompts) emit(`agent-kit/claude-plugin/commands/${p.id}.md`, commandMd(p));
emit('agent-kit/gemini/gemini-extension.json', sortedStringify(geminiExtension()));
emit('agent-kit/cursor.mcp.json', sortedStringify(cursorMcp()));
emit('agent-kit/vscode.mcp.json', sortedStringify(vscodeMcp()));
emit('agent-kit/goose-deeplink.txt', gooseDeeplink());
emit(
  'agent-kit/ainumbers-skill.zip',
  buildStoreZip([{ name: 'SKILL.md', data: Buffer.from(skillMd(), 'utf8') }]),
);

emit('agent-kit/claude-plugin/.claude-plugin/marketplace.json', sortedStringify(marketplaceJson()));
emit('agent-kit/claude-plugin/LICENSE', licenseText());
emit('agent-kit/claude-plugin/.mcp.json', sortedStringify(mcpServerBlock()));
for (const s of EXTRA_SKILLS) emit(`agent-kit/claude-plugin/skills/${s.name}/SKILL.md`, extraSkillMd(s));

// agent-skills discovery index (v0.2.0 shape). Digests are computed here from the
// exact emitted SKILL.md bytes; check-agent-kit.mjs recomputes them independently.
const SITE = String(kit.estate.site).replace(/\/+$/, '');
const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');
const indexSkills = [
  { name: kit.name, path: 'agent-kit/skill/SKILL.md', description: kit.description },
  ...EXTRA_SKILLS.map((s) => ({
    name: s.name,
    path: `agent-kit/claude-plugin/skills/${s.name}/SKILL.md`,
    description: s.description,
  })),
].map((s) => ({
  name: s.name,
  type: 'skill-md',
  description: s.description,
  url: `${SITE}/${s.path}`,
  digest: `sha256:${sha256(emitted.get(s.path))}`,
}));
emit(
  '.well-known/agent-skills/index.json',
  sortedStringify({ $schema: 'https://schemas.agentskills.io/discovery/0.2.0/schema.json', skills: indexSkills }),
);

for (const [rel, buf] of [...emitted].sort()) {
  const abs = join(repoRoot, rel);
  mkdirSync(dirname(abs), { recursive: true });
  writeFileSync(abs, buf);
  console.log(`gen-agent-kit: wrote ${rel} (${buf.length} bytes)`);
}
console.log(`gen-agent-kit: ${emitted.size} artifacts from agent-kit/kit.json`);
