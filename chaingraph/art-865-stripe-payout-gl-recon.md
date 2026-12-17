# Stripe Payout to GL and Bank Tie-Out

Ties each automatic Stripe payout to the balance transactions it settles, then to the bank deposit and the GL clearing credit you declare for it. An internal tie-out aid: a deterministic recalculation that flags variances. Input is a balance transaction export in one currency, up to 5,000 rows and 500 payouts, with ids, reporting category, amount, fee and net in integer minor units, and each row's automatic payout id. For every payout it checks five identities: net equals amount minus fee on each row; the batch's summed net equals the payout amount; the payout's own balance transaction, when present, mirrors the payout amount; the bank deposit equals the payout; the GL clearing credit equals the payout. It reports RECONCILED, VARIANCE with each broken identity and its delta in minor units, INDETERMINATE when rows, totals or a known reporting category are missing or you declare a payout failed or canceled (the optional payout_status input; a reversal row alone does not decide it), or REFUSED with a named code. Missing input never yields RECONCILED. It also breaks each payout's gross amounts into charges, refunds, disputes, reserve holds and releases, fee rows and other, so a refund or dispute that lands after a payout shows in the next one. Report CSVs give gross, fee and net in major units; the page converts them exactly and refuses extra decimals. Floats, numeric strings, a row whose declared currency differs from the run currency (a row that omits its currency is not checked), duplicate ids, and fields shaped like names, emails, addresses or card details are refused. The reconciliation rules are this node's design choices: Stripe publishes the data schema (docs.stripe.com/api/balance_transactions/object, docs.stripe.com/reports/reporting-categories, docs.stripe.com/reports/payout-reconciliation, read 2026-12-04), not a reconciliation method. It never calls Stripe, takes no API keys and moves no money. It is not tax-notice, penalty-abatement or audit evidence, not an accounting opinion and not advice.

- Page: https://ainumbers.co/chaingraph/art-865-stripe-payout-gl-recon.html
- Markdown twin: https://ainumbers.co/chaingraph/art-865-stripe-payout-gl-recon.md
- MCP tool: reconcile_stripe_payout_gl (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- currency (string, required): Three lowercase letters, the one currency of the run (as on the Stripe object).
- run_label (string, optional): Optional label, echoed. A present null is refused.
- transactions (array, required): 1 to 5,000 balance transaction rows. Ids and amounts only.
- payouts (array, required): 1 to 500 declared payouts.

## Outputs

- currency (string,null, required)
- errors (array, required)
- fence (string, required)
- not_proven (array, required)
- orphan_transaction_ids (array,null, required)
- payouts (array,null, required)
- refusal (null,object, required)
- run_label (string,null, required)
- status (string, required)
- totals (object,null, required)
- warnings (array, required)

## Sample

```json
{
  "currency": "usd",
  "run_label": "synth-2026-11",
  "transactions": [
    {
      "balance_transaction_id": "txn_A1",
      "automatic_payout_id": "po_A",
      "reporting_category": "charge",
      "amount": 10000,
      "fee": 320,
      "net": 9680,
      "type": "charge",
      "currency": "usd",
      "available_on": "2026-11-03"
    },
    {
      "balance_transaction_id": "txn_A2",
      "automatic_payout_id": "po_A",
      "reporting_category": "charge",
      "amount": 5000,
      "fee": 175,
      "net": 4825,
      "type": "payment"
    },
    {
      "balance_transaction_id": "txn_A3",
      "automatic_payout_id": "po_A",
      "reporting_category": "fee",
      "amount": -1500,
      "fee": 0,
      "net": -1500,
      "type": "stripe_fee"
    }
  ],
  "payouts": [
    {
      "payout_id": "po_A",
      "payout_amount": 13005,
      "bank_deposit_total": 13005,
      "gl_clearing_total": 13005
    }
  ]
}
```

## Verify

Run the sample policy_parameters through MCP tool `reconcile_stripe_payout_gl` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
