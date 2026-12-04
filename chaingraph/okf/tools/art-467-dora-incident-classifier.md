---
type: DecisionTool
title: "DORA Major-Incident Reporting Clock (2025/301 Art. 5 Stage Deadlines)"
description: "Computes the DORA 2025/301 Art. 5 report-stage deadline schedule from caller-declared timestamps: initial = min(classification + 4h, awareness + 24h), whichever earlier; intermediate = initial submission + 72h; final = one month from the intermediate submission or the latest updated intermediate (Regulation 1182/71 month arithmetic); weekend/bank-holiday extension to noon next working day, denied on initial/intermediate for credit institutions, CCPs, trading-venue operators, NIS2 essential/important and NCA-notified entities, kept on final. Upstream clock producer of dora-escalation-demo (art-467 feeds art-09; art-09 consumes this clock result). Does not classify; classification lives in art-09 (2024/1772 Art. 8(1)). Not legal advice."
resource: https://ainumbers.co/chaingraph/art-467-dora-incident-classifier.html
tags: ["attestation_mandate", "wave-74", "mcp:classify_dora_ict_incident_and_clock_deadlines"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-467-dora-incident-classifier.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-467-dora-incident-classifier.html
    title: "public tool page"
---

# DORA Major-Incident Reporting Clock (2025/301 Art. 5 Stage Deadlines)

> Exports a decision via MCP `classify_dora_ict_incident_and_clock_deadlines` — mandate type `attestation_mandate`.

**Context:** DORA (EU) 2022/2554 in force January 2025; incident-classification/reporting obligations are ongoing, not a one-time deadline.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-467-dora-incident-classifier.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** [DORA Major-Incident Classifier (2024/1772 Art. 8(1) Gateway)](./art-09-dora-incident-classifier.md)

## Attested computation

[executor + attester binding](../computations/art-467-dora-incident-classifier.md) — §10.2.
