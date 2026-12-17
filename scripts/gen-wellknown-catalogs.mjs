#!/usr/bin/env node
/**
 * scripts/gen-wellknown-catalogs.mjs — AI-CATALOG-1 (AGENT-REACH-BUILD-SPEC §3.2)
 *
 * Emits BOTH well-known catalogs from one generator (generator law: one source,
 * two surfaces), derived from data/suite-map.json + .well-known/mcp.json +
 * .well-known/agent-card.json:
 *
 *   (a) .well-known/ai-catalog.json  — Google's Agentic Resource Discovery
 *       "AI Catalog" (application/ai-catalog+json; spec pinned and vendored at
 *       chaingraph/standard/vendor/ai-catalog.schema.json, which
 *       chaingraph/standard/schema-validate.mjs enforces).
 *   (b) .well-known/api-catalog      — RFC 9727 API Catalog as
 *       application/linkset+json (api-catalog → docs/openapi.json,
 *       service-doc → mcp.html).
 *   (c) .well-known/jwks.json        — the A2A Signed Agent Card's public key
 *       (A2A-CARD-SIGN-1, AGENT-REACH-BUILD-SPEC §3.8). Derived from the card's
 *       own signatures[] protected header `kid` (a did:key, the §16 fingerprint
 *       convention) — PUBLIC material only, no private key anywhere near this
 *       generator (the card is signed locally by scripts/sign-agent-card.mjs and
 *       committed; that commit is this file's input).
 *
 * DETERMINISM: no wall-clock values anywhere (the EXCLUDED list in
 * scripts/derived-artifacts.mjs bans non-idempotent wall-clock generators from
 * the derived set). Output is a pure function of the tracked inputs, so the
 * twice-run byte-identical idempotency proof (SO #35) holds by construction.
 *
 * Single-writer (SO #35): this generator is registered in
 * scripts/derived-artifacts.mjs (COVERED ids ai-catalog, api-catalog); the
 * files are written by derived-artifacts-regen.yml on main, never committed in
 * a PR.
 *
 * Usage:
 *   node scripts/gen-wellknown-catalogs.mjs          # write both files
 *   node scripts/gen-wellknown-catalogs.mjs --check  # freshness gate (exit 1 if stale or missing)
 */
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');

const SITE = 'https://ainumbers.co';
const OUT_AI = resolve(REPO, '.well-known', 'ai-catalog.json');
const OUT_ARD = resolve(REPO, '.well-known', 'ard.json'); // primary ARD path; ai-catalog.json = legacy copy, same bytes
const OUT_API = resolve(REPO, '.well-known', 'api-catalog');
const OUT_JWKS = resolve(REPO, '.well-known', 'jwks.json');

const mcp = JSON.parse(readFileSync(resolve(REPO, '.well-known', 'mcp.json'), 'utf8'));
const agentCard = JSON.parse(readFileSync(resolve(REPO, '.well-known', 'agent-card.json'), 'utf8'));
// suite-map.json is part of the declared input set (AGENT-REACH-BUILD-SPEC §3.2);
// it is read and its rail surfaces sanity-checked so a suite-map restructure that
// removes the surfaces these catalogs point at fails here rather than publishing
// a catalog full of dead URLs.
const suiteMap = JSON.parse(readFileSync(resolve(REPO, 'data', 'suite-map.json'), 'utf8'));
if (!Array.isArray(suiteMap.rail) || suiteMap.rail.length === 0)
  fail('data/suite-map.json has no rail[] surfaces — refusing to emit a dead catalog');

const suiteServer = mcp.servers.find((s) => s.id === 'ainumbers-fintech-suite');
const appsServer = mcp.servers.find((s) => s.id === 'ainumbers-apps');
if (!suiteServer || !appsServer) fail('.well-known/mcp.json is missing an expected server entry');

// webmcp.json is included ONLY if it exists (row §2: conditional entry). The
// existence probe makes the output a pure function of the tree, so idempotency
// still holds.
const webmcpExists = existsSync(resolve(REPO, '.well-known', 'webmcp.json'));

const entries = [
  {
    identifier: 'urn:air:ainumbers.co:mcp:apps',
    type: 'application/mcp-server-card+json',
    url: appsServer.endpoint_url,
    description: appsServer.description,
  },
  {
    identifier: 'urn:air:ainumbers.co:mcp:fintech-suite',
    type: 'application/mcp-server-card+json',
    url: suiteServer.server_url,
    description: suiteServer.description,
  },
  {
    identifier: 'urn:air:ainumbers.co:agent:openchain-graph-suite',
    type: 'application/a2a-agent-card+json',
    url: `${SITE}/.well-known/agent-card.json`,
  },
  {
    identifier: 'urn:air:ainumbers.co:api:openapi',
    type: 'application/openapi+json',
    url: `${SITE}/openapi.json`,
    description: 'OpenAPI description of the suite surfaces.',
  },
  {
    identifier: 'urn:air:ainumbers.co:doc:llms-txt',
    type: 'text/plain',
    url: mcp.llms_txt,
  },
  {
    identifier: 'urn:air:ainumbers.co:doc:llms-full-txt',
    type: 'text/plain',
    url: `${SITE}/llms-full.txt`,
  },
  {
    identifier: 'urn:air:ainumbers.co:mcp:anchor',
    type: 'application/mcp-server-card+json',
    url: 'https://anchor.ainumbers.co/mcp',
    description: 'Anchor MCP server (anchor-suite): anchors a SHA-256 hash to public timestamp authorities and verifies the binding later, with tools such as anchor_hash, verify_anchor_binding, anchor_batch and create_signature_envelope.',
  },
];
if (webmcpExists)
  entries.push({
    identifier: 'urn:air:ainumbers.co:agent:webmcp',
    type: 'application/webmcp+json',
    url: `${SITE}/.well-known/webmcp.json`,
    description: 'WebMCP page registrations (model context for browser agents).',
  });

// skills/index.json is emitted by gen-agent-skills.mjs (ordered before this
// generator); link it only when present so a partial checkout never gets a dead URL.
// A present-but-broken index is refused here (fail-closed) instead of being linked.
const SKILLS_INDEX_PATH = resolve(REPO, 'skills', 'index.json');
function skillsIndexProblems(text) {
  let idx;
  try { idx = JSON.parse(text); } catch (e) { return [`not valid JSON (${e.message})`]; }
  if (!idx || !Array.isArray(idx.skills) || idx.skills.length < 1) return ['skills[] is missing or empty'];
  const errs = [];
  for (const s of idx.skills) {
    if (!s || typeof s.name !== 'string' || !s.name) { errs.push('an entry has no name'); continue; }
    if (s.url !== `${SITE}/skills/${s.name}/SKILL.md`) errs.push(`"${s.name}" url is not ${SITE}/skills/${s.name}/SKILL.md`);
    if (typeof s.digest !== 'string' || !/^sha256:[0-9a-f]{64}$/.test(s.digest)) errs.push(`"${s.name}" digest is not sha256:<64 hex>`);
  }
  return errs;
}
if (existsSync(SKILLS_INDEX_PATH)) {
  const bad = skillsIndexProblems(readFileSync(SKILLS_INDEX_PATH, 'utf8'));
  if (bad.length) fail(`skills/index.json is present but invalid, refusing to link it: ${bad.join('; ')}`);
}
if (existsSync(SKILLS_INDEX_PATH))
  entries.push({
    identifier: 'urn:air:ainumbers.co:skills:catalog',
    type: 'application/agent-skills+json',
    url: `${SITE}/skills/index.json`,
    description: 'Discovery index of AINumbers Agent Skills (SKILL.md folders exported from mcp/showcase-prompts.json).',
  });

const aiCatalog = {
  specVersion: '1.0',
  host: {
    displayName: 'AINumbers',
    identifier: 'did:web:ainumbers.co',
    documentationUrl: `${SITE}/mcp.html`,
  },
  entries,
};

// RFC 9727 application/linkset+json. The `api-catalog` relation is the machine
// API description; `service-doc` is the human/service documentation. Serving
// the RFC 9727 `Link` header on HEAD requests is a Cloudflare header rule
// (Tim item, recorded in research/AGENT-REACH-MASTER-DISPATCH-2026-09-05.md).
const apiCatalog = {
  linkset: [
    {
      anchor: `${SITE}/.well-known/api-catalog`,
      item: [
        {
          href: `${SITE}/openapi.json`,
          rel: 'api-catalog',
          type: 'application/openapi+json',
        },
        {
          href: `${SITE}/mcp.html`,
          rel: 'service-doc',
          type: 'text/html',
        },
      ],
    },
  ],
};

// ORA-STATIC-FIXES-1: every entry carries displayName plus representativeQueries.
// The vendored schema sets additionalProperties:false on entries, so the queries
// ride in the schema-legal `extensions` object.
const ENTRY_META = {
  'urn:air:ainumbers.co:mcp:apps': ['AINumbers MCP Apps server', ['run a payments calculator over MCP', 'find a deterministic fintech tool by name']],
  'urn:air:ainumbers.co:mcp:fintech-suite': ['AINumbers fintech suite MCP server', ['recompute a hash-anchored workflow artifact', 'find the chain for a regulatory check']],
  'urn:air:ainumbers.co:agent:openchain-graph-suite': ['OpenChainGraph suite agent card', ['which agent skills verify an execution hash', 'discover OpenChainGraph agent capabilities']],
  'urn:air:ainumbers.co:api:openapi': ['AINumbers OpenAPI description', ['list every operation the AINumbers tools expose', 'OpenAPI index of the fintech MCP tools']],
  'urn:air:ainumbers.co:doc:llms-txt': ['AINumbers llms.txt', ['what does ainumbers.co offer to agents', 'overview of AINumbers tools and MCP endpoints']],
  'urn:air:ainumbers.co:doc:llms-full-txt': ['AINumbers llms-full.txt', ['full per-node list of AINumbers chains and tools', 'every OpenChainGraph node with its mandate deadline']],
  'urn:air:ainumbers.co:mcp:anchor': ['AINumbers Anchor MCP server', ['timestamp a SHA-256 hash with a public authority', 'verify an RFC 3161 anchor binding offline']],
  'urn:air:ainumbers.co:skills:catalog': ['AINumbers Agent Skills index', ['discover AINumbers Agent Skills', 'find a SKILL.md workflow for financial or compliance checks']],
  'urn:air:ainumbers.co:agent:webmcp': ['AINumbers WebMCP registrations', ['which AINumbers pages register WebMCP tools', 'browser agent tools on ainumbers.co']],
};
for (const e of entries) {
  const m = ENTRY_META[e.identifier];
  if (!m) fail('no ENTRY_META for ' + e.identifier);
  e.displayName = m[0];
  e.extensions = { representativeQueries: m[1] };
}

const aiText = JSON.stringify(aiCatalog, null, 2) + '\n';
const apiText = JSON.stringify(apiCatalog, null, 2) + '\n';

// ── .well-known/jwks.json (A2A-CARD-SIGN-1) ───────────────────────────────────
// The signed card's signatures[0].protected header carries `kid` = did:key:z…
// (multicodec ed25519-pub 0xed 0x01, base58btc — the rawPubkeyToDidKey
// convention). Decoding it back to the raw 32-byte public key is pure public
// math, so the JWKS is a deterministic function of the committed card.
const B58 = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
function b58decode(str) {
  // verbatim from chaingraph/kernels/_proof.mjs (single canon for did:key math)
  let zeros = 0; while (zeros < str.length && str[zeros] === '1') zeros++;
  const bytes = [0];
  for (let i = zeros; i < str.length; i++) {
    let carry = B58.indexOf(str[i]);
    if (carry < 0) throw new Error('bad base58 char');
    for (let j = 0; j < bytes.length; j++) { carry += bytes[j] * 58; bytes[j] = carry & 0xff; carry >>= 8; }
    while (carry) { bytes.push(carry & 0xff); carry >>= 8; }
  }
  const out = new Uint8Array(zeros + bytes.length);
  for (let k = 0; k < bytes.length; k++) out[zeros + bytes.length - 1 - k] = bytes[k];
  return out;
}
let jwksText = null;
{
  const sig = agentCard.signatures && agentCard.signatures[0];
  if (!sig || typeof sig.protected !== 'string')
    fail('.well-known/agent-card.json has no signatures[] — run scripts/sign-agent-card.mjs locally and commit the signed card (A2A-CARD-SIGN-1)');
  let kid;
  try {
    kid = JSON.parse(Buffer.from(sig.protected, 'base64url').toString('utf8')).kid;
  } catch {
    fail('agent-card signatures[0].protected is not decodable JSON');
  }
  if (typeof kid !== 'string' || !kid.startsWith('did:key:z'))
    fail(`agent-card signature kid is not a did:key (got ${JSON.stringify(kid).slice(0, 40)})`);
  const prefixed = b58decode(kid.slice('did:key:z'.length));
  if (prefixed.length !== 34 || prefixed[0] !== 0xed || prefixed[1] !== 0x01)
    fail('signature kid does not decode to a 32-byte Ed25519 multicodec key');
  const raw = prefixed.slice(2);
  const jwk = { kty: 'OKP', crv: 'Ed25519', kid, x: Buffer.from(raw).toString('base64url') };
  jwksText = JSON.stringify({ keys: [jwk] }, null, 2) + '\n';
}

function fail(msg) {
  console.error(`gen-wellknown-catalogs: ${msg}`);
  process.exit(1);
}

if (process.argv.includes('--check')) {
  let red = false;
  for (const [path, want, label] of [
    [OUT_AI, aiText, '.well-known/ai-catalog.json'],
    [OUT_ARD, aiText, '.well-known/ard.json'],
    [OUT_API, apiText, '.well-known/api-catalog'],
    [OUT_JWKS, jwksText, '.well-known/jwks.json'],
  ]) {
    if (!existsSync(path)) {
      console.error(`✗ ${label}: MISSING (main-side regen writes it; run without --check locally)`);
      red = true;
      continue;
    }
    const have = readFileSync(path, 'utf8');
    if (have === want) console.log(`✓ ${label} fresh`);
    else {
      console.error(`✗ ${label} STALE — regenerated bytes differ from disk`);
      red = true;
    }
  }
  process.exit(red ? 1 : 0);
}

writeFileSync(OUT_AI, aiText);
writeFileSync(OUT_ARD, aiText);
console.log(`wrote ${OUT_ARD}`);
console.log(`wrote ${resolve(REPO, '.well-known', 'ai-catalog.json')} (${aiCatalog.entries.length} entries)`);
writeFileSync(OUT_API, apiText);
console.log(`wrote ${OUT_API}`);
writeFileSync(OUT_JWKS, jwksText);
console.log(`wrote ${OUT_JWKS}`);
