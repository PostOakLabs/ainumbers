# CSDR Cash-Penalty Calculator

Flagship. Computes the CSDR cash penalty for a settlement fail: selects the daily rate from the Annex of Commission Delegated Regulation (EU) 2017/389 as in force (liquid shares 1 bp/day, illiquid shares 0.5, SME growth market instruments excluding debt 0.25, sovereign-type debt 0.10, other debt 0.20, SME growth market debt 0.15, all other instruments including ETFs 0.5; lack of cash = the official overnight credit rate of the central bank issuing the settlement currency, floored at 0, supplied by the caller with a declared day-count basis), applies fail duration and the reference price (per business day when daily_reference_prices is given, per Art 3), credits partial settlement, and projects forward penalty exposure over an open-fails set. An asset class outside these nine values is refused.

- Page: https://ainumbers.co/chaingraph/art-78-csdr-penalty-calculator.html
- Markdown twin: https://ainumbers.co/chaingraph/art-78-csdr-penalty-calculator.md
- MCP tool: calculate_csdr_penalty (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- fail (any, optional): type not evidenced by kernel source
- open_fails (any, optional): type not evidenced by kernel source
- rate_table_version (any, optional): type not evidenced by kernel source

## Outputs

- asset_class (string, optional)
- batch_detail (string, optional)
- batch_total_exposure (integer, optional)
- daily_rate_bps (integer, optional)
- fail_days (integer, optional)
- note (string, optional)
- notional (integer, optional)
- partial_credit (integer, optional)
- partial_settled_pct (integer, optional)
- penalty_amount (integer, optional)
- penalty_type (string, optional)
- rate_table_version (string, optional)
- reference (object, optional)
- reference_price (integer, optional)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `calculate_csdr_penalty` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
