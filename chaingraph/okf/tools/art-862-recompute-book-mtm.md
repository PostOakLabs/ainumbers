---
type: DecisionTool
title: "Recompute Book MTM"
description: "Trading-book market value and unrealised P&L recomputed from marks the caller declares. For a declared book (currency, minor-unit exponent, as-of time, staleness window in seconds) and up to 1,000 positions, each with a signed integer quantity and scale, a signed cost basis in book minor units and a declared mark (price and scale, currency, timestamp, source label, level L1, L2, L3 or not_declared), it returns exact per-position market value, unrealised P&L as market value minus cost basis, mark age and a stale flag, plus book totals, long and short market value, stale market value and per-level buckets. Integer arithmetic only, with no floating point: a quantity times price that is not a whole number of minor units is refused, never rounded. A mark in another currency, a future mark, an undeclared level, a duplicate position id or a request to fetch a mark, run a valuation model or compute NAV is refused with a named code and null numerics. A mark older than the declared window stays in every total and is listed. Short positions carry negative quantity and negative cost, so a falling price on a short is a positive P&L. The staleness window is the caller's own policy, not a rule of any standard. The level is carried exactly as declared and never inferred; a declared L1 is the caller's claim. Informative references, to paragraph numbers only, in the EU-endorsed IFRS text: IFRS 13 paragraphs 9 and 24 (fair value as an exit price), 72 and 73 (the three-level hierarchy), 76 and 77 (Level 1), 81 and 82 (Level 2), 86 and 87 (Level 3), 93(b) (the level is disclosed per measurement), and IFRS 9 paragraph 5.7.1 (gains and losses on fair-valued instruments are recognised in profit or loss, with exceptions). The node implements none of these paragraphs. It is not a fair-value measurement, a valuation-model choice, a level classification, fund NAV, P&L attribution or a financial-reporting disclosure, and it is not advice."
resource: https://ainumbers.co/chaingraph/art-862-recompute-book-mtm.html
tags: ["attestation_mandate", "wave-154", "mcp:recompute_book_mtm"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-862-recompute-book-mtm.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-862-recompute-book-mtm.html
    title: "public tool page"
---

# Recompute Book MTM

> Exports a decision via MCP `recompute_book_mtm` — mandate type `attestation_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-862-recompute-book-mtm.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-862-recompute-book-mtm.md) — §10.2.
