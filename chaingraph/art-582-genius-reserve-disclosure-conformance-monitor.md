# GENIUS Act Reserve-Disclosure Conformance Monitor

Checks a monthly PPSI reserve disclosure against statute-derived GENIUS Act S.394 §4 requirements: 1:1 reserve coverage arithmetic and attestation presence/timeliness. For issuer_regulator OCC it applies the OCC final rule (12 CFR 15.11, 91 FR 67000, effective 2027-01-18): the attestation deadline is the last day of the month following the period end (date-only; the rule noon cut-off is not evaluated) and, when reserve_lines are supplied, four composition verdicts (eligible categories, 93-day maturity, 5% demand-deposit floor, 40% per-counterparty limit) computed from the 15.11 category and conditions each reserve line declares: an unknown category is refused by name (UNKNOWN_RESERVE_CATEGORY) and never read as NOT_MET, and the (b)(4) repo backing, (b)(5) reverse repo collateral and tri-party, centrally cleared or bilateral form, (b)(8) tokenized underlying and (d) custodian conditions are inputs on the line (reserve_lines fields: category and amount_usd required; optional counterparty_id, remaining_maturity_days, overnight, backing_treasury_bills_93d, collateral_treasury_overnight, counterparty_type tri_party, centrally_cleared or bilateral, issuer_creditworthiness_determination, mmf_invests_solely_eligible, occ_approved, tokenized_underlying_category, custodian_held, custodian_identifies_issuer, custodian_commits_section_10, custodian_due_diligence_done). For a period ending before 2027-01-18 (the rule effective date) no OCC-rule verdict is emitted: the attestation and composition verdicts read INDETERMINATE labelled OCC rule not yet effective for this period. issuer_regulator is required: pass null for the legacy 30-day window, under which composition reads INDETERMINATE without affecting the overall result. Verdict per requirement (MET/NOT_MET/INDETERMINATE). Only the OCC rule is evaluated; issuers of other regulators (FDIC, NCUA, FinCEN, Treasury) are not evaluated here. Never claims compliance certification. Cross-links the shipped pre-issuance precheck_reserve_attestation (art-06) and the fuller check_genius_reserve_disclosure (art-275).

- Page: https://ainumbers.co/chaingraph/art-582-genius-reserve-disclosure-conformance-monitor.html
- Markdown twin: https://ainumbers.co/chaingraph/art-582-genius-reserve-disclosure-conformance-monitor.md
- MCP tool: check_genius_reserve_disclosure_conformance (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- attestation_date (any, optional): type not evidenced by kernel source
- attestation_present (boolean, required)
- examiner_name (any, optional): type not evidenced by kernel source
- examiner_registered (boolean, required)
- issuer_regulator (any, required): type not evidenced by kernel source
- onchain_supply_check (any, optional): type not evidenced by kernel source
- outstanding_tokens_reported (number, optional)
- period_end_date (any, optional): type not evidenced by kernel source
- report_period (any, optional): type not evidenced by kernel source
- reserve_lines (any, optional): type not evidenced by kernel source
- token_price (number, optional)
- total_reserves_usd (number, optional): Amount in US dollars

## Outputs

- attestation_date (string, optional)
- attestation_present (boolean, optional)
- coverage_ratio_pct (string, optional)
- days_after_period_end (string, optional)
- examiner_name (string, optional)
- examiner_registered (boolean, optional)
- onchain_supply_check (object, optional)
- overall_determination (string, optional)
- period_end_date (string, optional)
- report_period (string, optional)
- requirement_verdicts (array, optional)
- reserve_shortfall_usd (string, optional)
- scope_note (string, optional)
- statutory_attestation_window_days (integer, optional)
- total_liabilities_usd (integer, optional)
- total_reserves_usd (integer, optional)
- issuer_regulator (string, optional)
- attestation_deadline_date (string, optional)
- attestation_deadline_span_days (integer, optional)
- composition_in_overall (boolean, optional)
- reserve_lines_total_usd (number, optional)
- occ_rule_status (string, optional)
- composition_refusal (string, optional)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `check_genius_reserve_disclosure_conformance` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
