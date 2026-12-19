---
type: DecisionTool
title: "CSDR Cash-Penalty Calculator"
description: "Flagship. Computes the CSDR cash penalty for a settlement fail: selects the daily rate from the Annex of Commission Delegated Regulation (EU) 2017/389 as in force (liquid shares 1 bp/day, illiquid shares 0.5, SME growth market instruments excluding debt 0.25, sovereign-type debt 0.10, other debt 0.20, SME growth market debt 0.15, all other instruments including ETFs 0.5; lack of cash = the official overnight credit rate of the central bank issuing the settlement currency, floored at 0, supplied by the caller with a declared day-count basis), applies fail duration and the reference price (per business day when daily_reference_prices is given, per Art 3), credits partial settlement, and projects forward penalty exposure over an open-fails set. An asset class outside these nine values is refused."
resource: https://ainumbers.co/chaingraph/art-78-csdr-penalty-calculator.html
tags: ["compliance_mandate", "wave-17", "mcp:calculate_csdr_penalty"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-78-csdr-penalty-calculator.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-78-csdr-penalty-calculator.html
    title: "public tool page"
---

# CSDR Cash-Penalty Calculator

> Exports a decision via MCP `calculate_csdr_penalty` — mandate type `compliance_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-78-csdr-penalty-calculator.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** [T+1 Settlement Readiness Diagnostic](./art-77-t1-settlement-readiness-diagnostic.md)

**Feeds:** [Buy-In Exposure Modeler](./art-83-buy-in-exposure-modeler.md), [Settlement Efficiency KPI Engine](./art-84-settlement-efficiency-kpi.md), [Agent-Action Audit-Trail Aggregator](./cry-05-agent-action-audit-trail-aggregator.md)

## Attested computation

[executor + attester binding](../computations/art-78-csdr-penalty-calculator.md) — §10.2.
