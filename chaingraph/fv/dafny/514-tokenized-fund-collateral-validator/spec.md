# Proven properties

Partial proof.

When a money market fund's nav sits exactly on a limit, the tool's computer arithmetic can treat it as past the limit, so eligibility is INELIGIBLE in the tool and ELIGIBLE in the model. Example: an sec_inst_prime_mmf with nav 1.0001 or 0.9999, or an eu_lvnav fund with nav 1.002 or 0.998, that meets the other limits.

It is not legal, regulatory or collateral eligibility advice, checks no fund data and moves no collateral.

Most of its properties state that an output equals a rule written in the same model.

This tool applies stated limits to fund figures that the caller supplies.

When a percentage field holds a nested empty list, the tool can report INELIGIBLE and the model ELIGIBLE.

The properties state that an output equals a rule written in the same model.

1. eligibility is "INELIGIBLE" when collateral_use is the string "repo_collateral".
2. eligibility is "INELIGIBLE" when fund_type is "sec_govt_mmf", "sec_retail_prime_mmf" or "sec_inst_prime_mmf" and daily_liquid_assets_pct is below 25.0 or weekly_liquid_assets_pct is below 50.0.
3. eligibility is "INELIGIBLE" when fund_type is "sec_inst_prime_mmf" and nav differs from 1.0 by less than 0.0001.
4. eligibility is "INELIGIBLE" when fund_type is "eu_cnav", "eu_lvnav" or "eu_vnav" and daily_liquid_assets_pct is below 7.5 for "eu_vnav" or below 10.0 otherwise.
5. eligibility is "INELIGIBLE" when fund_type is "eu_cnav", "eu_lvnav" or "eu_vnav" and weekly_liquid_assets_pct is below 15.0 for "eu_vnav" or below 30.0 otherwise.
6. eligibility is "INELIGIBLE" when fund_type is "eu_lvnav" and nav differs from 1.0 by more than 0.0020.
7. Otherwise eligibility is "ELIGIBLE_WITH_CONDITIONS" when collateral_use is "im_derivative" or "vm_derivative", else "ELIGIBLE".
8. A below comparison is true for a finite value under the limit or negative infinity; NaN and absent numeric inputs make it false.
9. Numeric inputs follow JavaScript Number rules: absent daily, weekly or nav gives NaN; null gives 0.0; booleans give 1.0 or 0.0; strings are trimmed and parsed as decimal, hex, octal, binary, Infinity or NaN.
10. haircut_applied is 0.0 when fund_type is "sec_govt_mmf", "other_govt_fund" or "eu_cnav", else 0.10.
11. adjusted_collateral_value is total_fund_value (0.0 when absent or non-finite) times 1.0 for those three fund types or 0.9 otherwise, rounded half up to two decimals as floor(v * 100 + 0.5) / 100.
12. hqla_tier is always "NON_HQLA".
13. Missing or non-string fund_type or collateral_use counts as empty text, which matches no listed fund type or use.
