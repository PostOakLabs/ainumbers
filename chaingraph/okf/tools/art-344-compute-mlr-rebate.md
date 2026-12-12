---
type: DecisionTool
title: "MLR Rebate Calculator"
description: "Medical Loss Ratio numerator/denominator, credibility adjustment from the 45 CFR 158.232 Tables 1 and 2 on 3-year aggregate life-years (zeroed under 158.232(d)), 3-year aggregation per 158.220(b) with three-decimal MLR rounding per 158.221(a), de minimis per 158.243 (per group policy on the policyholder path, per subscriber otherwise), State higher standard per 158.211(a), and rebate calculation per 158.240."
resource: https://ainumbers.co/chaingraph/art-344-compute-mlr-rebate.html
tags: ["compliance_mandate", "wave-60", "mcp:compute_mlr_rebate"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-344-compute-mlr-rebate.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-344-compute-mlr-rebate.html
    title: "public tool page"
---

# MLR Rebate Calculator

> Exports a decision via MCP `compute_mlr_rebate` — mandate type `compliance_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-344-compute-mlr-rebate.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-344-compute-mlr-rebate.md) — §10.2.
