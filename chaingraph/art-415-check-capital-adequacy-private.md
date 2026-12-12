# Private-Input Capital Adequacy Check

Checks a privately held eligible-capital and risk-weighted-assets figure against a pinned regulatory minimum (Basel III/3.1 CET1, or Solvency II SCR coverage), emitting only an above/below-minimum verdict and tier without disclosing capital or RWA. Carries an OCG Standard §25 ocg-private-input@1 declaration: the capital inputs are committed via sha256-salted@1 in policy_parameters.capital_inputs_commitment, never in the clear. Private-input variant of compute_basel31_delta (art-07) / calculate_solvency2_scr_ratio (art-180); use those public-input kernels when disclosure of the capital figures is acceptable; use this one when it is not. The above/below-minimum verdict is public and the capital inputs are not in the receipt. Hiding holds only if the proof is generated where the inputs live; a server that is handed the inputs has seen them.

- Page: https://ainumbers.co/chaingraph/art-415-check-capital-adequacy-private.html
- Markdown twin: https://ainumbers.co/chaingraph/art-415-check-capital-adequacy-private.md
- MCP tool: check_capital_adequacy_private (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- capital_inputs (object, required): PRIVATE witness: capital figures in one currency unit. Never appears in the artifact; only its salted commitment does.
- salt (string, required): Hex salt of at least 64 characters (256 bits) for the sha256-salted@1 commitment.
- regime (string, required): Required. Only us_capital_rules is modelled; Solvency II and any other regime are named refusals.
- entity_class (string, required): Required. standard = not subject to 12 CFR 225.8 or 238.170 (Table 1, 2.5 percent plus countercyclical buffer). scb_holding_company = subject to 225.8 or 238.170 (requires scb_pct and gsib_surcharge_pct).
- ccyb_pct (number, optional): Applicable countercyclical capital buffer amount in percent of risk-weighted assets. Defaults to 0.
- scb_pct (number, optional): Stress capital buffer requirement in percent (12 CFR 225.8 / 238.170; floor 2.5). Required for scb_holding_company, refused for standard.
- gsib_surcharge_pct (number, optional): GSIB surcharge in percent (0 if none). Required for scb_holding_company, refused for standard.
- capital_directive (boolean, optional): True if the institution is subject to a written agreement, order, capital directive or prompt corrective action directive (blocks well capitalized). Defaults to false.

## Outputs

- verdict (string, optional)
- refusal_code (string,null, optional)
- refusal_detail (string,null, optional)
- above_minimum (boolean,null, optional)
- tier (string,null, optional)
- pca_category (string,null, optional)
- payout_band (string,null, optional)
- max_payout_ratio_pct (number,null, optional)
- payout_table (string,null, optional)
- buffer_requirement_pct (number,null, optional)
- minimum_cet1_pct (number, optional)
- minimum_tier1_pct (number, optional)
- minimum_total_pct (number, optional)
- regulatory_basis (string, optional)
- scope_note (string, optional)
- pii_note (string, optional)
- not_legal_advice (string, optional)

## Sample

```json
{
  "capital_inputs_commitment": "sha256:9d1fda46166c72f4d41a685cbcf1b1e9cda7583eeb042bbc7d73ef4555b2712e",
  "regulatory_citation": "US capital rules: 12 CFR 217.11 (Board), 3.11 (OCC), 324.11 (FDIC) capital conservation buffer and payout bands; 12 CFR 6.4, 208.43, 324.403 prompt corrective action; 12 CFR 225.8 and 238.170 stress capital buffer (eCFR as of 2026-12-09).",
  "regime": "us_capital_rules",
  "entity_class": "standard",
  "ccyb_pct": 0,
  "scb_pct": null,
  "gsib_surcharge_pct": null,
  "capital_directive": false
}
```

## Verify

Run the sample policy_parameters through MCP tool `check_capital_adequacy_private` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
