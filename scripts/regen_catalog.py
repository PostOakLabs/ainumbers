#!/usr/bin/env python3
"""
regen_catalog.py — Regenerate mcp/catalog.json from the per-tool manifests and
sync every machine/human count file. SSOT = manifests/*.manifest.json.

Run from the repo root:  python scripts/regen_catalog.py
Idempotent. Never hand-edit mcp/catalog.json — edit a manifest and re-run this.

What it writes:
  mcp/catalog.json          — full regen (1 entry per manifest)
  mcp/server.json           — tool_count + description + last_updated
  .well-known/mcp.json      — tool_count + description
  llms.txt                  — tool/hub counts + date line
  index.html                — suite-wide registry header + "All Tools" filter count

Reference: BUILD_PROMPT_new-tools_2026-05-31.md Section 5 (catalog generator spec).
"""
import json, glob, os, re, sys, datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)

BASE_URL = "https://ainumbers.co"
TODAY = datetime.date.today().isoformat()   # e.g. 2026-06-02

SECONDARY_MCP_ENDPOINTS = [
    {
        "id": "anchor-suite",
        "name": "anchor-suite",
        "description": "Anchor MCP server (anchor-suite): anchors a SHA-256 hash to public timestamp authorities and verifies the binding later.",
        "url": "https://anchor.ainumbers.co/mcp",
        "execution_model": "mcp-anchor",
        "license": "CC BY 4.0",
        "publisher": "Post Oak Labs",
        "tools": [
            "anchor_batch",
            "upgrade_ots_proof",
            "list_anchor_authorities",
            "anchor_hash",
            "verify_anchor_binding",
            "create_signature_envelope",
            "verify_signature_envelope",
            "verify_escalation_closure",
        ],
    },
]


# ── GENERATOR-NOOP-STABILITY-1 ────────────────────────────────────────────────
# The single write path for every file this script emits. It closes two churn
# classes that made an SO #28 regen conflict with every concurrent PR:
#
#   1. LINE ENDINGS. `open(path, 'w')` is TEXT mode, so on Windows Python
#      translates every '\n' to '\r\n'. This repo pins LF (.gitattributes:
#      `* text=auto eol=lf`), so a clean checkout has zero CR bytes and a single
#      regen from a Windows session rewrote all 7 files this script owns —
#      index.html, tools.html, llms.txt, sitemap-adjacent MCP descriptors —
#      end to end, CRLF. Whole-file rewrites of exactly the shared, high-traffic
#      derived surfaces SO #35 is about. `newline=''` disables the translation,
#      so output is LF on Windows and Linux alike.
#
#   2. DATE STAMPS. Three fields here carry date.today(): catalog.json
#      "generated", server.json "last_updated", and llms.txt's "Tool count as
#      of" line. They change once per DAY by construction, so two PRs
#      regenerated on different days conflicted on files whose substantive
#      content was identical. `prior_date` preserves the stamp already on disk
#      when the candidate output is otherwise byte-identical to it — the stamp
#      then means "when these counts last changed", which is a fact, instead of
#      "when someone last ran the generator", which was not one.
#
# Returns True if it actually wrote. An unchanged file is left ALONE (mtime
# included), never rewritten with its own bytes.
def write_stable(path, new_text, prior_date=None):
    try:
        with open(path, encoding='utf-8', newline='') as f:
            old = f.read()
    except FileNotFoundError:
        old = None
    if old is not None:
        if old == new_text:
            return False
        # Substituting the on-disk date back into the candidate and getting the
        # on-disk file byte-for-byte proves the date was the ONLY difference.
        if prior_date and prior_date != TODAY and new_text.replace(TODAY, prior_date) == old:
            return False
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(new_text)
    return True


def dump_json_stable(path, obj, prior_date=None):
    return write_stable(path, json.dumps(obj, indent=2, ensure_ascii=True) + '\n', prior_date)


def read_json(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


# ── natural sort key so 01 < 02 < 10 < 100 and named/rbe/pf slugs group sensibly ──
def natkey(slug):
    return [int(t) if t.isdigit() else t for t in re.split(r'(\d+)', slug)]

def derive_name(tool_id):
    n = re.sub(r'[^a-z0-9]+', '_', tool_id.lower()).strip('_')
    return n or 'tool'

# ── ORA-INDEX-CONTACTPOINT-GEN-1 ──────────────────────────────────────────────
# index.html is main-only (derived), so the homepage Organization JSON-LD
# contactPoint is written here, not by hand in a PR. Idempotent: the author
# line is rewritten to carry exactly CONTACTPOINT_JSON before "sameAs", whether
# or not it already has a contactPoint. Every other byte of the line is kept.
CONTACTPOINT_JSON = ('"contactPoint":{"@type":"ContactPoint","contactType":"customer support",'
                     '"email":"contact@ainumbers.co","url":"https://ainumbers.co/contact.html"}')
AUTHOR_ANCHOR_RE = re.compile(
    r'^(?P<head>[ \t]*"author": \{"@type":"Organization","name":"Post Oak Labs"[^\n]*?)'
    r'(?:,"contactPoint":\{[^{}\n]*\})?'
    r'(?P<tail>,"sameAs":[^\n]*)$', re.M)
AUTHOR_LINE_RE = re.compile(
    r'^[ \t]*"author": \{"@type":"Organization","name":"Post Oak Labs"', re.M)


def apply_contactpoint(html):
    """Return html with the author contactPoint set. ValueError on 0 or >1 anchors."""
    n_lines = len(AUTHOR_LINE_RE.findall(html))
    matches = list(AUTHOR_ANCHOR_RE.finditer(html))
    if n_lines != 1 or len(matches) != 1:
        raise ValueError(f"contactPoint anchor: expected exactly 1 author line, "
                         f"found {n_lines} author / {len(matches)} sameAs-anchored")
    return AUTHOR_ANCHOR_RE.sub(
        lambda m: f"{m.group('head')},{CONTACTPOINT_JSON}{m.group('tail')}", html, count=1)


def self_test_contactpoint():
    base = ('<script type="application/ld+json">\n{\n  "author": {"@type":"Organization",'
            '"name":"Post Oak Labs","url":"https://postoaklabs.com","email":"contact@postoaklabs.com"%s'
            ',"sameAs":["https://x.com/postoaklabs"]},\n  "x": 1\n}\n</script>\n')
    plain = base % ''
    has_cp = base % (',' + CONTACTPOINT_JSON)
    stale_cp = base % ',"contactPoint":{"@type":"ContactPoint","email":"old@example.com"}'
    once = apply_contactpoint(plain)
    assert apply_contactpoint(once) == once, "not idempotent"
    assert apply_contactpoint(has_cp) == once, "existing contactPoint did not converge"
    assert apply_contactpoint(stale_cp) == once, "stale contactPoint did not converge"
    assert once == has_cp, "output differs from expected bytes"
    assert '"email":"contact@postoaklabs.com"' in once, "author email changed"
    assert once.index('"contactPoint"') < once.index('"sameAs"'), "contactPoint not before sameAs"
    for bad, label in ((plain.replace('"author"', '"authorX"'), 'missing'), (plain + plain, 'duplicated')):
        try:
            apply_contactpoint(bad)
        except ValueError:
            continue
        raise AssertionError(f"{label} anchor did not refuse")
    print("regen_catalog contactPoint self-test PASS")
    return 0


# ── ABOUT-INDEX-WORDING-GEN-1 ─────────────────────────────────────────────────
# index.html is main-only (derived), so the three catalog wording lines are
# rewritten here, not by hand in a PR. Each old string occurs 0 or 1 times
# (already-new input converges); more than once refuses. Other bytes are kept.
WORDING_REPLACEMENTS = (
    ("The full server-side catalog is callable over MCP", "The full catalog is callable over MCP"),
    ("the full server-side catalog becomes callable", "the full catalog becomes callable"),
    ("every server-side compute tool registered as", "every compute tool registered as"),
)


def apply_wording(html):
    """Return html with the catalog wording applied. ValueError on >1 occurrence."""
    for old, new in WORDING_REPLACEMENTS:
        n = html.count(old)
        if n > 1:
            raise ValueError(f"wording anchor {old!r}: expected 0 or 1 occurrence, found {n}")
        html = html.replace(old, new)
    return html


def self_test_wording():
    old = ('<p>The full server-side catalog is callable over MCP.</p>\n'
           '<li>the full server-side catalog becomes callable</li>\n'
           '<li>every server-side compute tool registered as x</li>\n')
    new = ('<p>The full catalog is callable over MCP.</p>\n'
           '<li>the full catalog becomes callable</li>\n'
           '<li>every compute tool registered as x</li>\n')
    once = apply_wording(old)
    assert once == new, "output differs from expected bytes"
    assert apply_wording(once) == once, "not idempotent"
    assert apply_wording(new) == new, "already-new input did not converge"
    mixed = old.replace('The full server-side catalog is callable over MCP', 'The full catalog is callable over MCP')
    assert apply_wording(mixed) == new, "partially-new input did not converge"
    assert 'server-side' not in once, "server-side left behind"
    for old_s, _ in WORDING_REPLACEMENTS:
        try:
            apply_wording(old + old_s)
        except ValueError:
            continue
        raise AssertionError(f"duplicate anchor {old_s!r} did not refuse")
    print("regen_catalog wording self-test PASS")
    return 0


# ── HOMEPAGE-AGENT-BAND-1231 ──────────────────────────────────────────────────
# index.html is main-only (derived), so the homepage agent-setup band is written
# here from a static partial (scripts/partials/index-agent-band.html), not by
# hand in a PR. The partial holds three parts (css, html, js). Each is placed at
# a fixed anchor and replaced in place when already present, so the pass is
# idempotent and a changed partial converges. 0 or >1 anchors refuse.
BAND_PARTIAL = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                            'partials', 'index-agent-band.html')
BAND_CSS_RE = re.compile(r'(?:/\* Agent setup band \*/.*?\n\n)?(?=/\* ROOT-FOOTER-CSS:START)', re.S)
BAND_HTML_RE = re.compile(r'(?:<section class="agent-band".*?</section>\n\n)?(?=</main>)', re.S)
BAND_JS_RE = re.compile(r'(?:\n<script>\n// Agent setup copy:.*?</script>\n)?(?=</body>)', re.S)


def load_band_parts(path=BAND_PARTIAL):
    with open(path, encoding='utf-8', newline='') as f:
        text = f.read().replace('\r\n', '\n')
    chunks = re.split(r'<!--BAND-PART:(\w+)-->\n', text)
    parts = dict(zip(chunks[1::2], chunks[2::2]))
    for k in ('css', 'html', 'js'):
        if not parts.get(k, '').strip():
            raise ValueError(f"band partial: missing part {k!r}")
    if parts.get('end', None) is None:
        raise ValueError("band partial: missing end marker")
    return parts


def apply_agent_band(html, parts):
    """Return html carrying the band css, section and script. ValueError on 0 or >1 anchors."""
    for anchor in ('/* ROOT-FOOTER-CSS:START', '</main>', '</body>'):
        n = html.count(anchor)
        if n != 1:
            raise ValueError(f"agent band anchor {anchor!r}: expected exactly 1, found {n}")
    html = BAND_CSS_RE.sub(lambda m: parts['css'] + '\n', html, count=1)
    html = BAND_HTML_RE.sub(lambda m: parts['html'] + '\n', html, count=1)
    html = BAND_JS_RE.sub(lambda m: '\n' + parts['js'], html, count=1)
    return html


def self_test_agent_band():
    parts = load_band_parts()
    base = ('<style>\n.x{}\n\n/* ROOT-FOOTER-CSS:START (x) */\n</style>\n<main>\n<p>a</p>\n\n</main>\n'
            '<script>\nvar a=1;\n</script>\n</body>\n</html>\n')
    once = apply_agent_band(base, parts)
    assert apply_agent_band(once, parts) == once, "not idempotent"
    assert once.count('class="agent-band"') == 1 and once.count('/* Agent setup band */') == 1
    assert once.count('// Agent setup copy:') == 1, "script duplicated"
    assert once.index('.agent-band{') < once.index('ROOT-FOOTER-CSS:START'), "css not before footer css"
    assert once.index('<section class="agent-band"') < once.index('</main>'), "section not inside main"
    assert once.index('// Agent setup copy:') < once.index('</body>'), "script not before body end"
    assert 'Fetch and follow the instructions at https://ainumbers.co/agent-setup.txt' in once
    stale = once.replace('Set up your AI assistant', 'Old heading')
    assert apply_agent_band(stale, parts) == once, "stale band did not converge"
    for bad, label in ((base.replace('</main>', ''), 'no main'), (base + base, 'duplicated')):
        try:
            apply_agent_band(bad, parts)
        except ValueError:
            continue
        raise AssertionError(f"{label} anchor did not refuse")
    print("regen_catalog agent-band self-test PASS")
    return 0


def main():
    if '--self-test-agent-band' in sys.argv:
        return self_test_agent_band()
    if '--check-agent-band' in sys.argv:
        with open('index.html', encoding='utf-8', newline='') as _f:
            _cur = _f.read()
        if apply_agent_band(_cur, load_band_parts()) == _cur:
            print("agent band: index.html already carries it")
        else:
            print("agent band: WOULD write the agent-setup band into index.html")
        return 0
    if '--self-test-contactpoint' in sys.argv:
        return self_test_contactpoint()
    if '--self-test-wording' in sys.argv:
        return self_test_wording()
    if '--check-wording' in sys.argv:
        with open('index.html', encoding='utf-8', newline='') as _f:
            _cur = _f.read()
        _new = apply_wording(_cur)
        if _new == _cur:
            print("wording: index.html already carries it")
        else:
            _n = sum(_cur.count(o) for o, _ in WORDING_REPLACEMENTS)
            print(f"wording: WOULD rewrite {_n} line(s) in index.html")
        return 0
    check_only = '--check-contactpoint' in sys.argv
    if check_only:
        with open('index.html', encoding='utf-8', newline='') as _f:
            _cur = _f.read()
        if apply_contactpoint(_cur) == _cur:
            print("contactPoint: index.html already carries it")
        else:
            print("contactPoint: WOULD write the author contactPoint into index.html")
        return 0
    man_files = sorted(
        [f for f in glob.glob('manifests/*.manifest.json') if 'DELETE' not in f],
        key=lambda f: natkey(os.path.basename(f)[:-len('.manifest.json')])
    )

    entries = []
    seen_names = {}
    derived = []      # slugs whose mcp_tool_definition.name was missing (short-form manifests)
    missing_html = [] # slugs whose tool HTML is absent
    parse_fail = []

    for f in man_files:
        slug = os.path.basename(f)[:-len('.manifest.json')]   # e.g. 274-mcp-tool-definition-linter
        try:
            man = json.load(open(f, encoding='utf-8'))
        except Exception as e:
            parse_fail.append((slug, str(e))); continue

        # GRADE-FIX-CATALOG-DEPRECATED-1: a manifest whose ChainGraph node shard is
        # marked "deprecated" advertises a tool the MCP worker does not serve (the
        # worker's generator skips status === 'deprecated'). Skip it here too, so
        # the public catalog lists only tools the server answers. Nothing wider:
        # every other status (planned, live, …) keeps its entry; manifests with no
        # shard behave exactly as before.
        _tool_id = man.get('tool_id', slug)
        _shard_path = os.path.join('chaingraph', 'graph', 'nodes', _tool_id + '.json')
        if os.path.exists(_shard_path):
            try:
                if read_json(_shard_path).get('status') == 'deprecated':
                    continue
            except Exception:
                pass  # unreadable shard: keep the entry, same as no shard

        mtd = man.get('mcp_tool_definition') or {}
        name = mtd.get('name')
        if not name:
            name = derive_name(man.get('tool_id', slug))
            derived.append(slug)

        # Page surface per manifest class (FLAG-CONSUMER-TIERB-1 leg d): node manifests live
        # at /chaingraph/<slug>.html — the previous unconditional /tools/ prefix produced urls
        # that resolve nowhere. The manifest's own execution.entry is authoritative when it
        # names an HTML page; node identity comes from the node shard existing (the SSOT for
        # "is this a ChainGraph node"), NOT from the category field (early node manifests
        # omitted it).
        entry = (man.get('execution') or {}).get('entry') or ''
        if entry.endswith('.html'):
            page_path = entry
        elif os.path.exists(os.path.join('chaingraph', 'graph', 'nodes', slug + '.json')):
            page_path = f"chaingraph/{slug}.html"
        else:
            page_path = f"tools/{slug}.html"

        # guarantee global uniqueness of the catalog `name`
        if name in seen_names:
            base = name; i = 2
            while f"{base}_{i}" in seen_names:
                i += 1
            name = f"{base}_{i}"
        seen_names[name] = slug

        description = mtd.get('description') or man.get('description', '')
        input_schema = mtd.get('inputSchema') or man.get('input_schema') or {"type": "object"}

        # CATALOG-DEADURL-GATE-1 (audit XSRF-4): a manifest whose resolved page
        # is absent from disk is honestly page-less (a kernel-shard interim
        # state, or an orphaned manifest) — omit the url field rather than
        # ship a dead one.
        if not os.path.exists(page_path):
            page_path = None
            missing_html.append(slug)

        metadata = {
            "tool_id": man.get('tool_id', slug),
            "category": man.get('category', ''),
            "tags": man.get('tags', []),
        }
        if page_path is not None:
            metadata["url"] = f"{BASE_URL}/{page_path.replace(os.sep, '/')}"
        metadata.update({
            "ap2_export": bool(man.get('ap2_export', False)),
            "execution_type": "browser-reference",
            "version": man.get('version', '1.0.0'),
            # AIN Bridge v1.0 (2026-06-06): prefill deep-link capability signal.
            # Prefill tools accept {url}#in=<base64url(JSON of {element_id: value})>[&run=1]
            "prefill": bool(man.get('prefill', False)),
        })

        entries.append({
            "name": name,
            "description": description,
            "inputSchema": input_schema,
            "metadata": metadata,
        })

    n = len(entries)
    n_tools = len(glob.glob('tools/*.html'))
    n_hubs  = len(glob.glob('guides/*-hub.html'))

    cat_desc = (f"{n} client-side fintech tools covering ISO 20022, A2A payments, "
                f"CFPB §1033, EU AI Act, DORA, AML/KYC, BaaS, DLT, agentic payments "
                f"(AP2, ACP, x402, Visa TAP, Mastercard Agent Pay), and MCP developer tooling. "
                f"All tools run in the browser — execution_type is browser-reference: "
                f"provide the URL and inputs to the user for interactive use.")

    catalog = {
        "schema_version": "mcp-catalog-v1",
        "server_id": "ainumbers-fintech-suite",
        "name": "AINumbers Fintech Intelligence Suite",
        "description": cat_desc,
        "base_url": BASE_URL,
    "generated": TODAY,
    "tool_count": n,
    "tools": entries,
    "secondary_endpoints": SECONDARY_MCP_ENDPOINTS,
}

    try:
        _prior_generated = read_json('mcp/catalog.json').get('generated')
    except Exception:
        _prior_generated = None
    dump_json_stable('mcp/catalog.json', catalog, prior_date=_prior_generated)

    # ── get mcp.live from counts.mjs (SSOT) via subprocess ──
    import subprocess as _sp
    _counts_result = _sp.run(['node', 'scripts/counts.mjs'], capture_output=True, text=True, cwd=ROOT)
    _counts = json.loads(_counts_result.stdout) if _counts_result.returncode == 0 else {}
    mcp_live = _counts.get('mcp.live', n)   # fallback to n if counts.mjs fails

    # ── mcp/server.json ──
    sj = read_json('mcp/server.json')
    _prior_last_updated = sj.get('last_updated')
    # tool_count = n_tools (count of tools/*.html = browser tools), NOT n (manifest count). The MCP
    # registry descriptor + every public meta/og/schema tag advertise the browser-tool count; the
    # extra manifests are derived/short-form with no page. verify-counts.mjs gates this field against
    # tools.browser, so writing n here re-introduced count drift on every catalog regen (the per-wave
    # "--fix server.json/mcp.json" churn). Keep regen and verify-counts in agreement = no drift.
    sj['tool_count'] = n_tools
    sj['last_updated'] = TODAY
    # HUB-COUNT-STALE-SURFACES-1: this sentence is now THE template line for BOTH
    # server.json descriptions — the variable is written to mcp/server.json below
    # AND to its .well-known/mcp/server.json twin in the next block, so the two
    # registry descriptors can never disagree again (the twin's hand-authored
    # description had frozen at 501 while its own tool_count said 590).
    sj['description'] = server_desc = (f"{n_tools} browser-based fintech intelligence tools built by Post Oak Labs. "
                         f"Covers ISO 20022, A2A payments, open banking (CFPB §1033 / PSD3), "
                         f"EU AI Act, DORA, AML/KYC, BaaS, DLT/tokenization, cross-border FX, "
                         f"real-time payments, e-invoicing (Peppol/ViDA), agentic payment protocols "
                         f"(AP2, ACP, x402, Visa TAP, Mastercard Agent Pay), and MCP developer tooling. "
                         f"All tools are client-side — zero PII, zero server calls apart from the font request on page load.")
    dump_json_stable('mcp/server.json', sj, prior_date=_prior_last_updated)

    # ── .well-known/mcp/server.json (HUB-COUNT-STALE-SURFACES-1) ──
    # The well-known twin previously had NO description writer anywhere: the file
    # was hand-authored once and its description went stale while
    # verify-counts.mjs's ATTR_RULES kept repairing only its tool_count. Its
    # description is now emitted from the SAME server_desc template line just
    # above (one writer, one sentence). Its tool_count stays owned by
    # verify-counts.mjs (ATTR_RULE; the file is declared in the 'counts' COVERED
    # entry) — this block deliberately touches the description field only.
    # Declared in derived-artifacts.mjs 'catalog' artifacts[]/writes[] per SO #47.
    wksj_path = os.path.join('.well-known', 'mcp', 'server.json')
    if os.path.exists(wksj_path):
        wksj = read_json(wksj_path)
        wksj['description'] = server_desc
        dump_json_stable(wksj_path, wksj)

    # ── .well-known/mcp.json ──
    wk = read_json('.well-known/mcp.json')
    for s in wk.get('servers', []):
        if s.get('id') == 'ainumbers-fintech-suite':
            s['tool_count'] = n_tools   # browser-tool count, not manifest count — see server.json note above
            s['description'] = (f"{n_tools} browser-based fintech tools — ISO 20022, A2A, CFPB §1033, "
                                f"EU AI Act, DORA, AML/KYC, BaaS, DLT, agentic payments (AP2, ACP, x402, "
                                f"Visa TAP, Mastercard Agent Pay), and MCP developer tooling.")
        elif s.get('id') == 'ainumbers-apps':
            s['tool_count'] = mcp_live
            s['description'] = (f"Live MCP endpoint ({mcp_live} tools) — chainable OCG compute nodes, "
                                 f"flagship browser tool widgets, and catalog search. "
                                 f"Streamable HTTP at https://mcp.ainumbers.co/mcp, no auth.")
    declared_ids = {e['id'] for e in SECONDARY_MCP_ENDPOINTS}
    wk['servers'] = [s for s in wk.get('servers', []) if s.get('id') not in declared_ids]
    for e in SECONDARY_MCP_ENDPOINTS:
        wk['servers'].append({
            "id": e['id'],
            "name": e['name'],
            "description": e['description'],
            "endpoint_url": e['url'],
            "execution_model": e['execution_model'],
            "tool_count": len(e['tools']),
            "tools": e['tools'],
            "license": e['license'],
            "publisher": e['publisher'],
        })
    dump_json_stable('.well-known/mcp.json', wk)


    # ── llms.txt (text — targeted replacements) ──
    with open('llms.txt', encoding='utf-8', newline='') as _f:
        llms = _f.read()
    _m = re.search(r"Tool count as of ([0-9-]+):", llms)
    _prior_llms_date = _m.group(1) if _m else None
    # regex-based so the script works regardless of the previous counts
    llms = re.sub(r"suite of \d+ browser-based fintech tools", f"suite of {n_tools} browser-based fintech tools", llms)
    llms = re.sub(r"tool grid \(\d+ tools\)", f"tool grid ({n_tools} tools)", llms)
    llms = re.sub(r"→ \d+ integration hubs", f"→ {n_hubs} integration hubs", llms)
    llms = re.sub(r"`/guides/\*` → \d+ integration hubs", f"`/guides/*` → {n_hubs} integration hubs", llms)
    llms = re.sub(r"→ \d+ individual standalone fintech utilities", f"→ {n_tools} individual standalone fintech utilities", llms)
    llms = re.sub(r"Tool count as of [0-9-]+: \d+ tools in `/tools/`, \d+ hubs in `/guides/`[^\n]*",
                  f"Tool count as of {TODAY}: {n_tools} tools in `/tools/`, {n_hubs} hubs in `/guides/` "
                  f"({n} with MCP manifests in `/mcp/catalog.json`).", llms)
    repl = []
    for a, b in repl:
        llms = llms.replace(a, b)
    write_stable('llms.txt', llms, prior_date=_prior_llms_date)

    # ── tools.html (catalog spoke — registry header + filter count) ──
    import re as _re
    with open('tools.html', encoding='utf-8', newline='') as _f:
        thtml = _f.read()
    thtml = thtml.replace("Suite-Wide Tool Manifest Registry · 265 tools",
                          f"Suite-Wide Tool Manifest Registry · {n} tools")
    thtml = _re.sub(r'<span class="filter-count" id="fc-all">\d+</span>',
                    f'<span class="filter-count" id="fc-all">{n_tools}</span>', thtml)
    # COPYROT-SWEEP-1 (ROOT-9): the search box's static placeholder carried a fossil
    # "Search 440+ tools…" that only runtime JS corrected; crawlers/no-JS saw the stale
    # value. Derive it from the count at generation like every other tools.html count.
    thtml = _re.sub(r'placeholder="Search \d+\+ tools',
                    f'placeholder="Search {n_tools}+ tools', thtml)
    # ── tools.html <head> + JSON-LD counts (HUB-COUNT-STALE-SURFACES-1) ──
    # The whole head was frozen bytes from migrate_catalog.py's one-time split:
    # nothing rewrote its counts, so the suite's own tool index advertised 484
    # (title = SERP/tab string; JSON-LD numberOfItems = machine claim) while the
    # registry said 590, and verify-counts reported "All counts in sync" over it.
    # Every slot below is now derived from n_tools at generation, exactly like
    # the registry header and filter count above; scripts/lib/count-rules.mjs
    # gates each slot with tools.browser ATTR_RULES (attribute/JSON contexts —
    # a COUNT comment cannot live in <title> (RCDATA) or a meta/JSON value).
    thtml = _re.sub(r'(<title>All )\d+( Fintech Tools \| AINumbers\.co</title>)',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'(content="Browse all )\d+( free, open-source fintech tools by Post Oak Labs)',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'(<meta property="og:title" content="All )\d+( Fintech Tools \| AINumbers\.co")',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'(content=")\d+( free browser-based fintech tools by Post Oak Labs\. '
                    r'31 categories with live search and filters\. Zero PII\. No install\.")',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'(<meta name="twitter:title" content="All )\d+( Fintech Tools \| AINumbers\.co")',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'(content=")\d+( free browser-based fintech tools by Post Oak Labs\. '
                    r'31 categories with live search\. Zero PII\. No install\.")',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'("name": "All )\d+( Fintech Tools \| AINumbers\.co")',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'("description": ")\d+( free, open-source fintech tools by Post Oak Labs\. '
                    r'31 categories including)',
                    rf'\g<1>{n_tools}\g<2>', thtml)
    thtml = _re.sub(r'("numberOfItems": )\d+', rf'\g<1>{n_tools}', thtml)
    write_stable('tools.html', thtml)

    # ── index.html (hub spoke — preserve sentinel format in "Browse all N tools" CTA) ──
    with open('index.html', encoding='utf-8', newline='') as _f:
        ihtml = _f.read()
    ihtml = _re.sub(r'Browse all (?:<!--COUNT:tools\.browser-->\d+<!--/COUNT-->|\d+) tools →',
                    f'Browse all <!--COUNT:tools.browser-->{n_tools}<!--/COUNT--> tools →', ihtml)
    # ORA-INDEX-CONTACTPOINT-GEN-1: author contactPoint (exits non-zero on 0 or >1 anchors)
    ihtml = apply_contactpoint(ihtml)
    # ABOUT-INDEX-WORDING-GEN-1: catalog wording (exits non-zero on >1 occurrence)
    ihtml = apply_wording(ihtml)
    # HOMEPAGE-AGENT-BAND-1231: static agent-setup band from the partial
    ihtml = apply_agent_band(ihtml, load_band_parts())
    write_stable('index.html', ihtml)

    # ── report ──
    print(f"catalog.json regenerated: {n} entries (tool_count={n})")
    print(f"unique names: {len(seen_names)}  ->  {'OK' if len(seen_names)==n else 'MISMATCH'}")
    print(f"actual tool HTMLs: {n_tools} | hub pages: {n_hubs} | manifest-backed (catalog): {n}")
    print(f"server.json / .well-known/mcp.json tool_count -> {n}; llms.txt + tools.html + index.html counts synced")
    if parse_fail:
        print(f"\n!! PARSE FAILURES ({len(parse_fail)}):")
        for s, e in parse_fail: print(f"   {s}: {e}")
    if derived:
        print(f"\n!! SHORT-FORM MANIFESTS — derived a fallback name (add a proper mcp_tool_definition) ({len(derived)}):")
        for s in derived: print(f"   {s}")
    if missing_html:
        print(f"\n!! MANIFESTS WITH NO RESOLVABLE PAGE — url OMITTED, honest absence ({len(missing_html)}):")
        for s in missing_html: print(f"   {s}")
    if n_tools != n:
        print(f"\n!! NOTE: {n_tools} tool HTMLs exist but only {n} have manifests "
              f"({n_tools-n} tools are not MCP-discoverable). Add manifests to close the gap.")

    # hard invariant from the build prompt
    assert len(seen_names) == n, "name uniqueness invariant failed"
    return 0

if __name__ == "__main__":
    sys.exit(main())
