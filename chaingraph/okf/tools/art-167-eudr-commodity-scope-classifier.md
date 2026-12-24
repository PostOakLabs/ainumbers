---
type: DecisionTool
title: "EUDR Commodity Scope Classifier"
description: "Screen selected EUDR Annex I HS headings and the Article 38 application date. The ordinary date is 30 December 2026. The date is 30 June 2027 only for an operator established by 31 December 2024 as a natural-person operator or as a micro or small undertaking acting as an operator, for a product outside the former EU Timber Regulation Annex. This does not determine Article 37 timber transitions or DDS, simplified-declaration or geolocation obligations."
resource: https://ainumbers.co/chaingraph/art-167-eudr-commodity-scope-classifier.html
tags: ["compliance_mandate", "wave-30", "mcp:classify_eudr_commodity_scope"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-167-eudr-commodity-scope-classifier.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-167-eudr-commodity-scope-classifier.html
    title: "public tool page"
---

# EUDR Commodity Scope Classifier

> Exports a decision via MCP `classify_eudr_commodity_scope` — mandate type `compliance_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-167-eudr-commodity-scope-classifier.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** [EUDR Geolocation Plot Validator](./art-166-eudr-geolocation-plot-validator.md)

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-167-eudr-commodity-scope-classifier.md) — §10.2.
