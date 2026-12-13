---
type: DecisionTool
title: "DORA Major-Incident Classifier (2024/1772 Art. 8(1) Gateway)"
description: "Classifies an ICT-related incident as major or not-major under Commission Delegated Regulation (EU) 2024/1772 Art. 8(1): critical services (Art. 6) AND either the Art. 9(5)(b) successful-malicious-access condition or two or more of the other Art. 9(1)-(6) materiality thresholds, with their absolute and relative limbs, Art. 8(2) recurring-incident aggregation, and DORA Art. 18(1)(a)-(f) labels in statutory order. Consumes the 2025/301 clock result from art-467 (art-467 feeds art-09) and marks it binding only on a major determination; a caller-declared clock result of the same shape keeps it usable standalone; an origin mismatch yields not_evaluable stages, never silent precedence. Fast, deterministic."
resource: https://ainumbers.co/chaingraph/art-09-dora-incident-classifier.html
tags: ["infrastructure_mandate", "wave-1", "mcp:classify_dora_incident"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-09-dora-incident-classifier.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-09-dora-incident-classifier.html
    title: "public tool page"
---

# DORA Major-Incident Classifier (2024/1772 Art. 8(1) Gateway)

> Exports a decision via MCP `classify_dora_incident` — mandate type `infrastructure_mandate`.

**Context:** DORA (EU) 2022/2554 in force January 2025

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-09-dora-incident-classifier.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** [DORA Readiness Diagnostic](./art-29-dora-readiness-diagnostic.md), [DORA Major-Incident Reporting Clock (2025/301 Art. 5 Stage Deadlines)](./art-467-dora-incident-classifier.md)

**Feeds:** [DORA ICT Cascade Simulator](./pnr-01-dora-ict-cascade-simulator.md), [AP2 Prompt Template Generator](./ptg-01-ap2-prompt-template-generator.md)

## Attested computation

[executor + attester binding](../computations/art-09-dora-incident-classifier.md) — §10.2.
