# IRRBB EVE Shock Calculator

Calculate Delta Economic Value of Equity (EVE) under the 6 BCBS d368 / EBA standardised IRRBB shock scenarios (parallel up, parallel down, short up, short down, steepener, flattener), recalibrated effective 1 Jan 2026. Duration-based sensitivity over 6 standardised repricing time buckets using the currency-specific BCBS SRP31.90 Table 2 shock sizes with the SRP31.91 exponential short/long shapes (x = 4). Returns per-scenario delta_eve, worst_scenario, and worst_delta_eve. Root node of the irrbb-supervisory-outlier-test chain. BCBS d368 (2024 recalibration). NaN-safe. Zero network, zero PII.

- Page: https://ainumbers.co/chaingraph/art-183-irrbb-eve-shock-calculator.html
- Markdown twin: https://ainumbers.co/chaingraph/art-183-irrbb-eve-shock-calculator.md
- MCP tool: calculate_irrbb_eve_shocks (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- currency (string, optional): Currency code. Required unless declared_shock_sizes_bps is given. Codes in BCBS SRP31.90 Table 2 use the tabulated shock sizes; case and surrounding whitespace are ignored.
- declared_shock_sizes_bps (object, optional): Shock sizes in bps (parallel, short, long); needed only when currency is not one of the 21 in BCBS SRP31.90 Table 2.
- repricing_gaps (object, optional): Net repricing cash-flow gap per standardised time bucket, keyed on_1m, m1_y1, y1_y3, y3_y5, y5_y10, y10_plus. Missing or non-finite bucket values are read as 0; any other keys are ignored.

## Outputs

- buckets_used (array, optional)
- reference_parallel_shock_bps (integer, optional)
- shocks (object, optional)
- total_net_gap (integer, optional)
- worst_delta_eve (number, optional)
- worst_scenario (string, optional)

## Sample

```json
{
  "currency": "USD",
  "repricing_gaps": {
    "on_1m": 500,
    "m1_y1": 800,
    "y1_y3": -300,
    "y3_y5": 1200,
    "y5_y10": -400,
    "y10_plus": 200
  }
}
```

## Verify

Run the sample policy_parameters through MCP tool `calculate_irrbb_eve_shocks` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
