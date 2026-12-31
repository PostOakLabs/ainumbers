---
type: DecisionTool
title: "Parental Leave Income Gap"
description: "Estimate the household income gap during parental leave, week by week. Uses annual salary as a wage proxy and approximates six state paid-leave programs using rates and caps in force on January 1, 2026. Does not determine eligibility, apply all state minimums or payment rounding, or select later schedules. Refuses out-of-domain inputs."
resource: https://ainumbers.co/chaingraph/art-766-parental-leave-income-gap.html
tags: ["career_workforce", "wave-134", "mcp:parental_leave_income_gap"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-766-parental-leave-income-gap.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-766-parental-leave-income-gap.html
    title: "public tool page"
---

# Parental Leave Income Gap

> Exports a decision via MCP `parental_leave_income_gap` — mandate type `career_workforce`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-766-parental-leave-income-gap.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-766-parental-leave-income-gap.md) — §10.2.
