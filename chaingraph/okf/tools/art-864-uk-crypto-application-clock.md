---
type: DecisionTool
title: "UK Crypto Application Clock"
description: "Where a firm's own declared dates sit against the UK cryptoasset application window, and which saving or transitional path follows. Given a regime snapshot id, an as-of timestamp with an offset, whether the firm carries on a UK cryptoasset activity today, an optional application-submitted timestamp, optional declared existing registrations and an optional due-soon day count, the node returns the window status at the as-of moment (before, open, in the closing minute, or closed), the time left while the window is open, the submission position (before the window opened, in the window, in the closing minute, or after the window), the provision path, docket records for window open, window close and full commencement in the shape the docket sweep node reads, and a fixed list of regime items to watch. The window runs from 09:00 BST on 30 September 2026 to 23:59 GMT on 28 February 2027, and the full commencement day is 25 October 2027, both from the pinned snapshot. Whether 23:59 includes the whole closing minute is not settled by the direction text, so a timestamp inside that minute is reported as indeterminate and routed to review rather than guessed. Timestamps are parsed with integer arithmetic; the offset is honoured. Declared registrations are echoed without any statement about whether they carry over. The node refuses an opinion, advice or prediction purpose, a different snapshot id, unknown fields (never echoing their values), naive or impossible timestamps and a submission later than the as-of moment. It reads only what the caller declares and never infers whether an activity is in scope. Fit read for the firm's own review; not an authorisation opinion, not legal advice, not a prediction of the FCA's decision. The snapshot carries a review-by date of 31 January 2027, after which the output is flagged for review."
resource: https://ainumbers.co/chaingraph/art-864-uk-crypto-application-clock.html
tags: ["compliance_control", "wave-154", "mcp:compute_uk_crypto_app_clock"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-864-uk-crypto-application-clock.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-864-uk-crypto-application-clock.html
    title: "public tool page"
---

# UK Crypto Application Clock

> Exports a decision via MCP `compute_uk_crypto_app_clock` — mandate type `compliance_control`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-864-uk-crypto-application-clock.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-864-uk-crypto-application-clock.md) — §10.2.
