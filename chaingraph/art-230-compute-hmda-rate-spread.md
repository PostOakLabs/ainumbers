# Compute HMDA Rate Spread

Computes the HMDA rate spread (APR minus APOR) per FFIEC methodology and classifies against HMDA reportability thresholds: 1.5 pp (first lien), 3.5 pp (subordinate lien), 6.5 pp (HELOC). Outputs rate_spread_pct, lien classification, is_reportable flag, and HPML indicator (1.5 pp first / 3.5 pp sub, triggers escrow and appraisal requirements under TILA). Table version: FFIEC-RATE-SPREAD-METHODOLOGY-2023.

- Page: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.html
- Markdown twin: https://ainumbers.co/chaingraph/art-230-compute-hmda-rate-spread.md
- MCP tool: compute_hmda_rate_spread (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- apor_pct (number, optional): Percentage value
- apr_pct (number, optional): Percentage value
- is_assumption (boolean, optional): True if the loan is an assumption; the rate-spread field is then NA.
- is_purchased_covered_loan (boolean, optional): True if the loan is a purchased covered loan; the rate-spread field is then NA.
- is_reverse_mortgage (boolean, optional): True if the loan is a reverse mortgage; the rate-spread field is then NA.
- lien_type (any, required): type not evidenced by kernel source
- lock_date (any, required): type not evidenced by kernel source
- product_type (any, required): type not evidenced by kernel source
- subject_to_reg_z (boolean, optional): True if the loan is subject to Regulation Z (12 CFR part 1026). When false the rate-spread field is NA.

## Outputs

- apor_pct (number, optional)
- apor_source_note (string, optional)
- apr_pct (integer, optional)
- hmda_report_code (string, optional)
- is_assumption (boolean, optional)
- is_purchased_covered_loan (boolean, optional)
- is_reportable (boolean, optional)
- is_reverse_mortgage (boolean, optional)
- lien_type (string, optional)
- lock_date (string, optional)
- pii_note (string, optional)
- product_type (string, optional)
- rate_spread_pct (number, optional)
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
  "apor_pct": 5.5
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_hmda_rate_spread` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
