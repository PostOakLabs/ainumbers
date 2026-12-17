---
type: DecisionTool
title: "Stripe Payout to GL and Bank Tie-Out"
description: "Ties each automatic Stripe payout to the balance transactions it settles, then to the bank deposit and the GL clearing credit you declare for it. An internal tie-out aid: a deterministic recalculation that flags variances. Input is a balance transaction export in one currency, up to 5,000 rows and 500 payouts, with ids, reporting category, amount, fee and net in integer minor units, and each row's automatic payout id. For every payout it checks five identities: net equals amount minus fee on each row; the batch's summed net equals the payout amount; the payout's own balance transaction, when present, mirrors the payout amount; the bank deposit equals the payout; the GL clearing credit equals the payout. It reports RECONCILED, VARIANCE with each broken identity and its delta in minor units, INDETERMINATE when rows, totals or a known reporting category are missing or you declare a payout failed or canceled (the optional payout_status input; a reversal row alone does not decide it), or REFUSED with a named code. Missing input never yields RECONCILED. It also breaks each payout's gross amounts into charges, refunds, disputes, reserve holds and releases, fee rows and other, so a refund or dispute that lands after a payout shows in the next one. Report CSVs give gross, fee and net in major units; the page converts them exactly and refuses extra decimals. Floats, numeric strings, a row whose declared currency differs from the run currency (a row that omits its currency is not checked), duplicate ids, and fields shaped like names, emails, addresses or card details are refused. The reconciliation rules are this node's design choices: Stripe publishes the data schema (docs.stripe.com/api/balance_transactions/object, docs.stripe.com/reports/reporting-categories, docs.stripe.com/reports/payout-reconciliation, read 2026-12-04), not a reconciliation method. It never calls Stripe, takes no API keys and moves no money. It is not tax-notice, penalty-abatement or audit evidence, not an accounting opinion and not advice."
resource: https://ainumbers.co/chaingraph/art-865-stripe-payout-gl-recon.html
tags: ["attestation_mandate", "wave-155", "mcp:reconcile_stripe_payout_gl"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-865-stripe-payout-gl-recon.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-865-stripe-payout-gl-recon.html
    title: "public tool page"
---

# Stripe Payout to GL and Bank Tie-Out

> Exports a decision via MCP `reconcile_stripe_payout_gl` — mandate type `attestation_mandate`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-865-stripe-payout-gl-recon.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-865-stripe-payout-gl-recon.md) — §10.2.
