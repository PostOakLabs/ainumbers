---
type: DecisionTool
title: "Solo 401(k) vs. SEP-IRA Optimizer"
description: "Estimates contributions for a self-employed person comparing a Solo 401(k), an ordinary employer-funded SEP-IRA, and a SIMPLE IRA using the selected 2026 or 2027 dollar limits. The SEP estimate uses 20% of net self-employment profit after the estimated deductible half of self-employment tax, up to the annual SEP dollar cap. The Solo 401(k) estimate excludes modeled eligible catch-up from the section 415(c) dollar calculation. The SIMPLE estimate uses the general salary-reduction limit and a 2% nonelective employer contribution. Outputs name the largest modeled amount and the modeled binding limits. This is not a contribution or deduction limit determination: the model uses a flat SE-tax rate, does not apply the Social Security wage base or the $400 SE-tax floor, and does not implement the reduced Solo employer rate, the section 415(c) compensation test, the annual compensation cap, full outside-plan coordination, Roth catch-up rules, or SARSEP rules. Tax savings are illustrative at the rate entered, not a deduction calculation. Amounts use floor-rounded integer cents."
resource: https://ainumbers.co/chaingraph/art-764-solo-401k-vs-sep-ira.html
tags: ["compensation_assessment", "wave-134", "mcp:compare_solo401k_sep_simple"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-764-solo-401k-vs-sep-ira.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-764-solo-401k-vs-sep-ira.html
    title: "public tool page"
---

# Solo 401(k) vs. SEP-IRA Optimizer

> Exports a decision via MCP `compare_solo401k_sep_simple` — mandate type `compensation_assessment`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-764-solo-401k-vs-sep-ira.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-764-solo-401k-vs-sep-ira.md) — §10.2.
