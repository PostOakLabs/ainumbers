# Basel 3.1 Reporting Delta Calculator

Simulates RWA changes across six synthetic credit asset classes and reports CET1 before and after. The kernel tests a single floor on the modeled total using a caller-declared factor or the selected year and EU CRR3, BCBS or UK PRA schedule. It does not model PRA OF-ADJ, the EU/BCBS transitional caps or full regulatory TREA. The capital estimate is 8% of any modeled RWA increase, not a regulatory capital shortfall. UK PRA PS1/26 takes effect on 1 January 2027.

- Page: https://ainumbers.co/chaingraph/art-07-basel31-reporting-delta-calculator.html
- Markdown twin: https://ainumbers.co/chaingraph/art-07-basel31-reporting-delta-calculator.md
- MCP tool: compute_basel31_delta (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- preset (any, optional)
- ead_bn (any, optional)
- approach (any, optional)
- cet1_ratio (any, optional)
- mix (any, optional)
- output_floor_factor (number, optional)
- output_floor_jurisdiction (string, optional)
- reporting_year (integer, optional)

## Outputs

- asset_class_summary (array, required)
- basel31_rwa_bn (number, required)
- capital_shortfall_bn (number, required)
- cet1_ratio_basel31_pct (number, required)
- cet1_ratio_current_pct (number, required)
- compliance_flags (array, required)
- current_rwa_bn (number, required)
- floor_rwa_bn (null,number, required)
- output_floor_binding (boolean, required)
- output_floor_factor (null,number, required)
- output_floor_source (null,string, required)
- rwa_delta_bn (number, required)
- rwa_delta_pct (number, required)
- standardised_rwa_bn (number, required)
- unfloored_rwa_bn (number, required)
- verdict (string, required)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_basel31_delta` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
