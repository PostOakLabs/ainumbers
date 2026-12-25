# Proven properties

This is technical documentation, not legal or certification advice. The tool builds a test plan from the profile and participants supplied; it runs no test and connects to no payment system.

The properties state that an output equals a rule written in the same model.

1. A refused request returns 10 fields and a successful one 11.
2. A refusal gives the code in lower case as "error", its "detail" text, and one "domain_errors" entry with the code and that text.
3. On a refusal scheme_profile is null, and phases, matrix, cases and excluded_pairs are empty lists.
4. On a refusal counts and exit_criteria are empty objects.
5. A successful result echoes scheme_profile, and profile_currency is "242" for "fjqr", "986" for "pix_brcode" and null for "generic".
6. phases is domestic and cross_border when link_profiles is supplied, and domestic only otherwise.
7. matrix lists each pair's phase, presenter, payer and case_ids, sorted by phase and then pair.
8. cases lists each case's case_id, phase, pair, kind, expected_verdict, rule_ref, detail and source, sorted by case_id; a missing detail or source is null.
9. counts gives, for each phase, the total number of cases and the number of each kind, with kinds in the order they first appear.
10. excluded_pairs gives each excluded pair with its reason and phase, sorted by pair, and excluded_pair_count is the number of them.
11. exit_criteria gives each phase a description and sets all_mandatory_cases_passed and no_open_severity_1_defect to true as the stated exit conditions.
12. case_id_scheme says each id is "UAT- + FNV-1a-32 of (phase|pair|kind|detail); stable and content-derived".
13. participant_note is a fixed note on pseudonymous participant codes and on describing negative cases as mutations.
