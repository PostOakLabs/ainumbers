# CSDR Cash-Penalty Calculator

Decision-support estimate for CSDR settlement fails. Applies a caller-selected rate from the Annex to Delegated Regulation (EU) 2017/389 to caller-supplied Article 7 market values on chargeable business days. For lack of cash, supply the settlement-currency central bank's official overnight credit rate and applicable day-count convention. Assumes unchanged values, partial fraction and cash rate where a single value is reused. Optional open fails are summed for the supplied durations; the tool does not forecast exposure, verify eligibility or issue a penalty notice.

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
- batch_items (array,null, optional)
- batch_total_exposure (number, optional)
- daily_rate_bps (number, optional)
- fail_days (number, optional)
- note (string, optional)
- notional (number, optional)
- partial_credit (number, optional)
- partial_settled_pct (number, optional)
- penalty_amount (number, optional)
- penalty_type (string, optional)
- rate_table_version (string, optional)
- reference (object, optional)
- reference_price (number, optional)
- warnings (array, optional)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `calculate_csdr_penalty` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
