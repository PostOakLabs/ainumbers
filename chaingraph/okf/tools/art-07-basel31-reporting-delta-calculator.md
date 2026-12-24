---
type: DecisionTool
title: "Basel 3.1 Reporting Delta Calculator"
description: "Simulates RWA changes across six synthetic credit asset classes and reports CET1 before and after. The kernel tests a single floor on the modeled total using a caller-declared factor or the selected year and EU CRR3, BCBS or UK PRA schedule. It does not model PRA OF-ADJ, the EU/BCBS transitional caps or full regulatory TREA. The capital estimate is 8% of any modeled RWA increase, not a regulatory capital shortfall. UK PRA PS1/26 takes effect on 1 January 2027."
resource: https://ainumbers.co/chaingraph/art-07-basel31-reporting-delta-calculator.html
tags: ["capital_assessment", "wave-2", "mcp:compute_basel31_delta"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-07-basel31-reporting-delta-calculator.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-07-basel31-reporting-delta-calculator.html
    title: "public tool page"
---

# Basel 3.1 Reporting Delta Calculator

> Exports a decision via MCP `compute_basel31_delta` — mandate type `capital_assessment`.

**Deadline:** 2027-01-01 — UK PRA PS1/26 Basel 3.1 go-live — January 1, 2027

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-07-basel31-reporting-delta-calculator.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** [Basel RWA Scenario Modeler](./sim-03-basel-rwa-scenario-modeler.md), [AP2 Prompt Template Generator](./ptg-01-ap2-prompt-template-generator.md)

## Attested computation

[executor + attester binding](../computations/art-07-basel31-reporting-delta-calculator.md) — §10.2.
