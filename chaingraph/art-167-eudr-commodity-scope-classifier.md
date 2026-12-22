# EUDR Commodity Scope Classifier

Screen selected EUDR Annex I HS headings and the Article 38 application date. The ordinary date is 30 December 2026. The date is 30 June 2027 only for an operator established by 31 December 2024 as a natural-person operator or as a micro or small undertaking acting as an operator, for a product outside the former EU Timber Regulation Annex. This does not determine Article 37 timber transitions or DDS, simplified-declaration or geolocation obligations.

- Page: https://ainumbers.co/chaingraph/art-167-eudr-commodity-scope-classifier.html
- Markdown twin: https://ainumbers.co/chaingraph/art-167-eudr-commodity-scope-classifier.md
- MCP tool: classify_eudr_commodity_scope (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- annual_balance_sheet_eur (number, optional): Optional. Historical balance sheet total in EUR for the 2024-12-31 size test. At most 5,000,000 counts as one criterion met; absent does not count.
- entity (any, optional): type not evidenced by kernel source
- entity_established_by_2024_12_31 (boolean, optional): Optional. True only if established by 2024-12-31 as a natural-person, micro or small operator. If absent or false, the screen uses 2026-12-30 in scope.
- eutr_annex_product (boolean, optional): Optional. Check the Annex to Reg. (EU) No 995/2010; false only if confirmed outside it. 4407, true or absent keep the in-scope date at 2026-12-30.
- hs_code (any, optional): type not evidenced by kernel source
- is_natural_person (boolean, optional): Optional. True for a natural-person operator. Skips only the size test; explicit operator role, 2024-12-31 establishment and non-EUTR status still apply.

## Outputs

- commodity (string, optional)
- dds_filing_required (boolean, optional)
- deadline (string, optional)
- due_diligence_required (boolean, optional)
- entity_role (string, optional)
- geo_exemption_eligible (boolean, optional)
- hs4_matched (string, optional)
- in_scope (boolean, optional)
- is_micro (boolean, optional)
- is_sme (boolean, optional)
- obligations (array, optional)

## Sample

```json
{
  "hs_code": "4407",
  "entity": {
    "entity_type": "operator",
    "employee_count": 500,
    "annual_turnover_eur": 80000000
  }
}
```

## Verify

Run the sample policy_parameters through MCP tool `classify_eudr_commodity_scope` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
