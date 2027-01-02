# Compute HMDA Rate Spread

Computes the HMDA rate spread (APR minus APOR) per FFIEC methodology and reports it for every covered loan subject to Regulation Z, as 12 CFR 1003.4(a)(12)(i) requires. There is no threshold: spreads below 1.5 pp and negative spreads are reported. hmda_report_code is the spread to three decimals, or NA for assumptions, purchased covered loans, reverse mortgages and loans not subject to Regulation Z. Outputs rate_spread_pct, is_reportable and hmda_report_code. Table version: HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003. The four flags is_assumption, is_purchased_covered_loan, is_reverse_mortgage and subject_to_reg_z are optional in the schema but required to decide reportability: when any is absent the tool refuses and names it. A missing, blank or invalid APR or APOR is refused. Optional action_taken (1 to 8) gives NA for codes 3 to 7. Assumes a covered loan per 12 CFR 1003.3(c); the partial-exemption Exempt value is not modelled.

- Page: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html
- Markdown twin: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.md
- MCP tool: compute_hmda_rate_spread (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- action_taken (integer, optional): Optional. HMDA action taken code, 1 to 8. Codes 1, 2 and 8 can need the spread; 3 to 7 give NA. Blank assumes 1 (originated); use the actual code for filing.
- apor_pct (number, optional): APOR in percent for the comparable transaction: the most recent rate in effect on the rate-set date, for the matching fixed or variable type and term.
- apr_pct (number, optional): Disclosed Regulation Z APR, in percent. For approved but not accepted: the early-disclosure APR if no later one. Corrected APR: see comment 4(a)(12)-9.
- is_assumption (any, optional): type not evidenced by kernel source
- is_purchased_covered_loan (any, optional): type not evidenced by kernel source
- is_reverse_mortgage (any, optional): type not evidenced by kernel source
- lien_type (any, required): type not evidenced by kernel source
- lock_date (any, required): Rate-set date, YYYY-MM-DD; comment 4(a)(12)-5 covers resets, no lock, program changes and brokered loans. Recorded only: not validated, no APOR lookup.
- product_type (any, required): type not evidenced by kernel source
- subject_to_reg_z (any, optional): type not evidenced by kernel source

## Outputs

- action_taken (integer,null, optional)
- apor_pct (number, optional)
- apor_source_note (string, optional)
- apr_pct (number, optional)
- assumptions (array, optional)
- error (string, optional)
- hmda_report_code (string, optional)
- invalid (array, optional)
- is_assumption (boolean, optional)
- is_purchased_covered_loan (boolean, optional)
- is_reportable (boolean, optional)
- is_reverse_mortgage (boolean, optional)
- lien_type (string, optional)
- lock_date (string, optional)
- missing (array, optional)
- pii_note (string, optional)
- product_type (string, optional)
- rate_spread_pct (number, optional)
- reason (string, optional)
- refused (boolean, optional)
- regulatory_basis (string, optional)
- subject_to_reg_z (boolean, optional)
- table_source (string, optional)
- table_version (string, optional)

## Sample

```json
{
  "lien_type": "first",
  "product_type": "closed_end",
  "lock_date": "2026-01-15",
  "apr_pct": 7,
  "apor_pct": 5.5,
  "is_assumption": false,
  "is_purchased_covered_loan": false,
  "is_reverse_mortgage": false,
  "subject_to_reg_z": true
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_hmda_rate_spread` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
