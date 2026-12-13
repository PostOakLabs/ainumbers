---
type: DecisionTool
title: "GENIUS Act Reserve-Disclosure Conformance Monitor"
description: "Checks a monthly PPSI reserve disclosure against statute-derived GENIUS Act S.394 §4 requirements: 1:1 reserve coverage arithmetic and attestation presence/timeliness. For issuer_regulator OCC it applies the OCC final rule (12 CFR 15.11, 91 FR 67000, effective 2027-01-18): the attestation deadline is the last day of the month following the period end (date-only; the rule noon cut-off is not evaluated) and, when reserve_lines are supplied, four composition verdicts (eligible categories, 93-day maturity, 5% demand-deposit floor, 40% per-counterparty limit). issuer_regulator is required: pass null for the legacy 30-day window, under which composition reads INDETERMINATE without affecting the overall result. Verdict per requirement (MET/NOT_MET/INDETERMINATE). Only the OCC rule is evaluated; issuers of other regulators (FDIC, NCUA, FinCEN, Treasury) are not evaluated here. Never claims compliance certification. Cross-links the shipped pre-issuance precheck_reserve_attestation (art-06) and the fuller check_genius_reserve_disclosure (art-275)."
resource: https://ainumbers.co/chaingraph/art-582-genius-reserve-disclosure-conformance-monitor.html
tags: ["compliance_mandate", "wave-55", "mcp:check_genius_reserve_disclosure_conformance"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-582-genius-reserve-disclosure-conformance-monitor.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-582-genius-reserve-disclosure-conformance-monitor.html
    title: "public tool page"
---

# GENIUS Act Reserve-Disclosure Conformance Monitor

> Exports a decision via MCP `check_genius_reserve_disclosure_conformance` — mandate type `compliance_mandate`.

**Deadline:** 2027-01-18 — GENIUS Act effective date is the earlier of 18 Jan 2027 or 120 days after final implementing regulations publish; the statutory 18 Jul 2026 rulemaking deadline was missed. The OCC final rule now exists (OCC, Implementing the GENIUS Act final rule, 91 FR 67000, FR Doc. 2026-21706, published 2026-10-23, effective 2027-01-18). Only the OCC rule is evaluated here; other regulators' rules are not evaluated and no claim is made about their status.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-582-genius-reserve-disclosure-conformance-monitor.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-582-genius-reserve-disclosure-conformance-monitor.md) — §10.2.
