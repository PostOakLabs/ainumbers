---
type: DecisionTool
title: "ISO AMT Exposure Modeler"
description: "AMT liability from an ISO exercise spread using the 2026 exemption amounts and phase-out thresholds, ported from ApexLogics Apex #109 (AL-116). For shares, strike price, FMV at exercise, ordinary income, other AMT preference items and a single/mfj filing status, the node computes the ISO spread (an AMT preference under IRC sec. 56(b)(3)), AMTI, the phased-out exemption (90100/140200 reduced by 50 percent above 500000/1000000 per IRC sec. 55(d)(4)(A)(ii), which overrides sec. 55(d)(2)'s 25 percent base rate for tax years beginning after Dec. 31, 2025), tentative minimum tax at 26/28 percent split at the 244500 breakpoint, the regular tax on taxable income (the gross ordinary-income input minus the 2026 standard deduction of 16100 single / 32200 mfj, Rev. Proc. 2025-32 sec. 4.14(1), IRC sec. 63(b)(1)) over the Rev. Proc. 2025-32 brackets, the AMT owed as the excess of TMT over regular tax, the credit generated, the maximum shares exercisable without triggering AMT (fixed 60-iteration binary search over 0..shares x 10) and a 5-step exercise-quantity scenario ladder. The node assumes the standard deduction: ordinary income is entered gross, before the deduction, AMTI deliberately takes no deduction (IRC sec. 56(b)(1)(D)), and itemized deductions and the other sec. 63(b) deductions are not modelled. Tax years 2026 and 2027 are covered (2027 from Rev. Proc. 2026-35 sections 3.01, 3.11 and 3.15); tax_year is optional, omitted means 2026, and any other year is refused with year_not_in_table. Unknown filing_status or a non-finite input is refused with a named code, never a silent guess. Apex folds MFS into its single option and models the credit as the full AMT owed; both are Apex-value-kept report items (payload DIFFERS.md D2, D6), flagged in the kernel, never silently diverged."
resource: https://ainumbers.co/chaingraph/art-759-iso-amt-exposure-modeler.html
tags: ["consumer_finance", "wave-134", "mcp:estimate_iso_amt_exposure"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-759-iso-amt-exposure-modeler.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-759-iso-amt-exposure-modeler.html
    title: "public tool page"
---

# ISO AMT Exposure Modeler

> Exports a decision via MCP `estimate_iso_amt_exposure` — mandate type `consumer_finance`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-759-iso-amt-exposure-modeler.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-759-iso-amt-exposure-modeler.md) — §10.2.
