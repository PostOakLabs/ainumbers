---
type: DecisionTool
title: "Compute HMDA Rate Spread"
description: "Computes the HMDA rate spread (APR minus APOR) per FFIEC methodology and reports it for every covered loan subject to Regulation Z, as 12 CFR 1003.4(a)(12)(i) requires. There is no threshold: spreads below 1.5 pp and negative spreads are reported. hmda_report_code is the spread to three decimals, or NA for assumptions, purchased covered loans, reverse mortgages and loans not subject to Regulation Z. Outputs rate_spread_pct, is_reportable and hmda_report_code. Table version: HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003. The four flags is_assumption, is_purchased_covered_loan, is_reverse_mortgage and subject_to_reg_z are optional in the schema but required to decide reportability: when any is absent the tool refuses and names it. A missing, blank or invalid APR or APOR is refused. Optional action_taken (1 to 8) gives NA for codes 3 to 7. Assumes a covered loan per 12 CFR 1003.3(c); the partial-exemption Exempt value is not modelled."
resource: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html
tags: ["compliance_mandate", "wave-39", "mcp:compute_hmda_rate_spread"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-230-compute-hmda-rate-spread.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html
    title: "public tool page"
---

# Compute HMDA Rate Spread

> Exports a decision via MCP `compute_hmda_rate_spread` — mandate type `compliance_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** [Compute Disparate Impact Metrics](./art-229-compute-disparity-metrics.md)

## Attested computation

[executor + attester binding](../computations/art-230-compute-hmda-rate-spread.md) — §10.2.
