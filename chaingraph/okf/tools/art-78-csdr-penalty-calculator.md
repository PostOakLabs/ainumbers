---
type: DecisionTool
title: "CSDR Cash-Penalty Calculator"
description: "Decision-support estimate for CSDR settlement fails. Applies a caller-selected rate from the Annex to Delegated Regulation (EU) 2017/389 to caller-supplied Article 7 market values on chargeable business days. For lack of cash, supply the settlement-currency central bank's official overnight credit rate and applicable day-count convention. Assumes unchanged values, partial fraction and cash rate where a single value is reused. Optional open fails are summed for the supplied durations; the tool does not forecast exposure, verify eligibility or issue a penalty notice."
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
