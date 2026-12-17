# Compute HMDA Rate Spread

Computes the HMDA rate spread (APR minus APOR) per FFIEC methodology and reports it for every covered loan subject to Regulation Z, as 12 CFR 1003.4(a)(12)(i) requires. There is no threshold: spreads below 1.5 pp and negative spreads are reported. hmda_report_code is the spread to three decimals, or NA for assumptions, purchased covered loans, reverse mortgages, loans not subject to Regulation Z and action taken codes 3 to 7. NA describes the rate-spread field only; it is not a ruling that the transaction is outside HMDA. The four flags is_assumption, is_purchased_covered_loan, is_reverse_mortgage and subject_to_reg_z are optional in the schema but required to decide reportability: when any is absent the tool refuses and names it, because reportability cannot be decided without it (12 CFR 1003.3(c) / 1003.4(a)(12)). A missing, blank or invalid APR or APOR is refused, and APR and APOR both zero is refused. Assumes a covered loan per 12 CFR 1003.3(c); the partial-exemption Exempt value is not modelled. Table version: HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003.

- Page: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html
- Markdown twin: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.md
- MCP tool: compute_hmda_rate_spread (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- action_taken (integer, optional): Optional HMDA action taken code, 1 to 8. The rate spread is reported only for 1, 2 and 8; codes 3 to 7 give NA. When absent the loan is assumed originated (code 1). An invalid code is refused.
- apor_pct (number, optional): Average prime offer rate as a percentage. Required to compute; a missing, blank, non-numeric or negative value is refused, and APR and APOR both zero is refused.
- apr_pct (number, optional): APR as a percentage. Required to compute; a missing, blank, non-numeric or negative value is refused, never read as zero.
- is_assumption (boolean, optional): True if the transaction is an assumption. Required to decide reportability; when absent the tool refuses.
- is_purchased_covered_loan (boolean, optional): True if the loan is a purchased covered loan. Required to decide reportability; when absent the tool refuses.
- is_reverse_mortgage (boolean, optional): True if the loan is a reverse mortgage. Required to decide reportability; when absent the tool refuses.
- lien_type (any, required): type not evidenced by kernel source
- lock_date (any, required): type not evidenced by kernel source
- product_type (any, required): type not evidenced by kernel source
- subject_to_reg_z (boolean, optional): True if the loan is subject to Regulation Z (12 CFR part 1026); false gives NA. Required to decide reportability; when absent the tool refuses.

## Outputs

- action_taken (integer or null, optional)
- apor_pct (number, optional)
- apor_source_note (string, optional)
- apr_pct (integer, optional)
- assumptions (array, optional)
- error (string, optional): present only on a refusal
- hmda_report_code (string, optional)
- invalid (array, optional): present only on a refusal
- is_assumption (boolean, optional)
- is_purchased_covered_loan (boolean, optional)
- is_reportable (boolean, optional)
- is_reverse_mortgage (boolean, optional)
- lien_type (string, optional)
- lock_date (string, optional)
- missing (array, optional): present only on a refusal, names each absent input
- pii_note (string, optional)
- product_type (string, optional)
- rate_spread_pct (number, optional)
- reason (string, optional): present only on a refusal
- refused (boolean, optional): true only when an absent or invalid input is refused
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
