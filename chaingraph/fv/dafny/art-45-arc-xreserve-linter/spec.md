# Proven properties

Partial proof.

The tool only checks declared values against a fixed list of rules. It does not check that reserves, custody, attestations or contracts exist or are as declared, and a pass is not a compliance approval.

When the reserve percentages add up to exactly 0.01 away from 100, the tool's computer arithmetic can accept a total that the exact rule refuses. This can change verdict, grade, fail_count and checks.

It does not cover these output fields: compliance_flags.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. Numeric inputs convert to extended numbers with missing and null as 0.0 and infinities and NaN kept; boolean inputs treat missing and null as false; missing attestation_cadence counts as "quarterly".
2. yield warning is WNull when is_us_ppsi is null; otherwise WBool(false) when is_us_ppsi is boolean false; otherwise from yield_enabled_in: WNull when null, WBool(false) when missing, else its boolean.
3. A warning counts as truthy only when it is WBool(true).
4. checks has eight Check entries in this order: reserve_sum, us_issuers_only, genius_yield, mica_art54, usyc_ceiling, cctp_domains, attestation_cadence, role_segregation.
5. reserve_sum passes when the absolute value of usdc plus usyc plus other minus 100.0 is below 0.01, and its warn is always false.
6. us_issuers_only passes exactly when us_issuers_only_in is true, with warn false.
7. genius_yield passes when the yield warning is not truthy, and its warn field is the yield warning value.
8. mica_art54 passes when is_eu_emt is false or reserve_segregated is true, and warns when is_eu_emt is true and reserve_segregated is false.
9. usyc_ceiling passes when usyc_pct is at most 80.0, and warns when usyc_pct is above 60.0 and at most 80.0.
10. cctp_domains passes when cctp_domains is at least 2.0, and warns when cctp_domains equals 1.0.
11. attestation_cadence passes when the cadence is "daily", "weekly" or "monthly", and warns when it does not pass and is not "none".
12. role_segregation passes exactly when mint_role_segregated_in is true, with warn false.
13. Each Check also carries a message text for its pass, warn or fail case and a cite text naming the source.
14. fail_count counts checks with pass false and warn not WBool(true).
15. warn_count counts checks whose warn is WBool(true).
16. verdict is "PASS" when fail_count and warn_count are both 0, "WARN" when fail_count is 0 and warn_count is above 0, else "FAIL".
17. grade is "A" for 0 fails and 0 warns, "B" for 0 fails and at most 1 warn, "C" for 0 fails and at most 3 warns, "D" for 1 fail, "E" for 2 fails, else "F".
