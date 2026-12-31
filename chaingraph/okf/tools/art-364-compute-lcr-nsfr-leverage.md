---
type: DecisionTool
title: "LCR / NSFR / Leverage Ratio Calculator"
description: "Basel III point-in-time calculator for LCR (BCBS 238), NSFR (BCBS 295) and the leverage ratio (LEV20). It uses caller-supplied eligible Tier 1 capital and leverage exposure. Under LEV40.1–40.2 and RBC40.4 Table 1, the Basel G-SIB leverage buffer is 50% of the applicable risk-based HLA rate: 0.50%, 0.75%, 1.00%, 1.25% or 1.75% for buckets 1–5. For a known non-G-SIB, use 0 or omit the bucket. The kernel returns INDETERMINATE for a supplied bucket that is not an integer number from 0 to 5. Results compare modeled thresholds only; they do not determine regulatory compliance, distribution restrictions under LEV40.3–40.5, or US, UK or EU requirements. Single-scenario calculation, not the Monte Carlo liquidity stress simulation."
resource: https://ainumbers.co/chaingraph/art-364-compute-lcr-nsfr-leverage.html
tags: ["compliance_mandate", "wave-62", "mcp:compute_lcr_nsfr_leverage"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-364-compute-lcr-nsfr-leverage.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-364-compute-lcr-nsfr-leverage.html
    title: "public tool page"
---

# LCR / NSFR / Leverage Ratio Calculator

> Exports a decision via MCP `compute_lcr_nsfr_leverage` — mandate type `compliance_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-364-compute-lcr-nsfr-leverage.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-364-compute-lcr-nsfr-leverage.md) — §10.2.
