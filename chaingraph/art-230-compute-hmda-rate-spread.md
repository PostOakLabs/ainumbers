# Compute HMDA Rate Spread

Computes the HMDA rate spread (APR minus APOR) per FFIEC methodology and classifies against HMDA reportability thresholds: 1.5 pp (first lien), 3.5 pp (subordinate lien), 6.5 pp (HELOC). Outputs rate_spread_pct, lien classification, is_reportable flag, and HPML indicator (1.5 pp first / 3.5 pp sub, triggers escrow and appraisal requirements under TILA). Table version: FFIEC-RATE-SPREAD-METHODOLOGY-2023.

- Page: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html
- Markdown twin: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.md
- MCP tool: compute_hmda_rate_spread (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- action_taken (any, optional): type not evidenced by kernel source
- apor_pct (any, optional): Percentage value; type not evidenced by kernel source
- apr_pct (any, optional): Percentage value; type not evidenced by kernel source
- is_assumption (any, optional): type not evidenced by kernel source
- is_purchased_covered_loan (any, optional): type not evidenced by kernel source
- is_reverse_mortgage (any, optional): type not evidenced by kernel source
- lien_type (any, required): type not evidenced by kernel source
- lock_date (any, required): type not evidenced by kernel source
- product_type (any, required): type not evidenced by kernel source
- subject_to_reg_z (any, optional): type not evidenced by kernel source

## Outputs

- action_taken (integer,null, optional)
- apor_pct (number, optional)
- apor_source_note (string, optional)
- apr_pct (integer, optional)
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
