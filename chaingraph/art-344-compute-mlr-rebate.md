# MLR Rebate Calculator

Medical Loss Ratio numerator/denominator, credibility adjustment from the 45 CFR 158.232 Tables 1 and 2 on 3-year aggregate life-years (zeroed under 158.232(d)), 3-year aggregation per 158.220(b) with three-decimal MLR rounding per 158.221(a), de minimis per 158.243 (per group policy on the policyholder path, per subscriber otherwise), State higher standard per 158.211(a), and rebate calculation per 158.240.

- Page: https://ainumbers.co/chaingraph/art-344-compute-mlr-rebate.html
- Markdown twin: https://ainumbers.co/chaingraph/art-344-compute-mlr-rebate.md
- MCP tool: compute_mlr_rebate (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- earned_premium (number, optional)
- federal_taxes_fees (number, optional)
- incurred_claims (number, optional)
- market (any, required): type not evidenced by kernel source
- member_life_years (number, optional)
- prior_year_1_adjusted_mlr_pct (number, optional): Percentage value
- prior_year_1_earned_premium (number, optional)
- prior_year_2_adjusted_mlr_pct (number, optional): Percentage value
- prior_year_2_earned_premium (number, optional)
- prior_year_1_life_years (number, optional): Aggregate life-years for the 158.232(d) test
- prior_year_2_life_years (number, optional): Aggregate life-years for the 158.232(d) test
- average_deductible (number, optional): Table 2 factor input; absent elects 1.0 per 158.232(c)(2)
- preliminary_mlr_pct (number, optional): Current-year preliminary MLR per 158.232(f)
- prior_year_1_preliminary_mlr_pct (number, optional)
- prior_year_2_preliminary_mlr_pct (number, optional)
- state_mlr_standard_pct (number, optional): Used when higher than the federal figure per 158.211(a)
- rebate_recipient_count (number, optional): Policyholders or subscribers for the 158.243 test
- group_rebate_recipient (string, optional): policyholder or subscriber
- quality_improvement_expenditures (number, optional)
- reinsurance_recoveries (number, optional)
- reporting_year (number, optional)
- risk_adjustment_net (number, optional)
- risk_corridors_net (number, optional)
- state_taxes_fees (number, optional)

## Outputs

- adjusted_earned_premium (integer, optional)
- adjusted_incurred_claims (integer, optional)
- constants_version (string, optional)
- credibility_adjustment_pct_points (number, optional)
- aggregate_life_years (number, optional)
- aggregate_raw_mlr_pct (number, optional)
- base_credibility_factor_pct (number, optional)
- deductible_factor (number, optional)
- deductible_factor_basis (string, optional)
- credibility_adjustment_zeroed (boolean, optional)
- threshold_basis (string, optional)
- de_minimis_threshold_usd (number, optional)
- rebate_per_recipient (number, optional)
- unpaid_de_minimis_rebate (number, optional)
- credibility_tier (string, optional)
- current_year_adjusted_mlr_pct (number, optional)
- de_minimis (boolean, optional)
- market (string, optional)
- member_life_years (integer, optional)
- note (string, optional)
- raw_mlr_pct (number, optional)
- rebate_amount (number, optional)
- rebate_owed (boolean, optional)
- rebate_pct_points (integer, optional)
- regulatory_basis (string, optional)
- reporting_year (integer, optional)
- three_yr_average_mlr_pct (number, optional)
- threshold_pct (integer, optional)
- years_included_in_average (integer, optional)

## Sample

```json
{
  "market": "large_group",
  "reporting_year": 2026,
  "earned_premium": 5000000,
  "federal_taxes_fees": 150000,
  "state_taxes_fees": 50000,
  "incurred_claims": 4200000,
  "quality_improvement_expenditures": 60000,
  "reinsurance_recoveries": 0,
  "risk_adjustment_net": 0,
  "risk_corridors_net": 0,
  "member_life_years": 100000,
  "prior_year_1_adjusted_mlr_pct": null,
  "prior_year_1_earned_premium": 0,
  "prior_year_2_adjusted_mlr_pct": null,
  "prior_year_2_earned_premium": 0
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_mlr_rebate` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
