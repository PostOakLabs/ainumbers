# HPML Definition and Escrow Requirement Test

Tests whether a closed-end consumer credit transaction secured by a principal dwelling is a Higher-Priced Mortgage Loan per Reg Z §1026.35(a)(1): APOR+1.5pp first lien, APOR+2.5pp first-lien jumbo, APOR+3.5pp subordinate lien, structural Dodd-Frank thresholds unchanged since 2014. It then applies the §1026.35(b)(1) escrow requirement for first-lien HPMLs together with every exemption §1026.35(b)(2) provides. The small-creditor exemption at §1026.35(b)(2)(iii) is implemented as the four-condition conjunctive test comment 35(b)(2)(iii)-1 describes, including leg (D), under which neither the creditor nor its affiliate maintains an escrow account for any serviced extension of consumer credit secured by real property or a dwelling, subject to the (D)(1) window for applications received on or after 2010-04-01 and before 2021-06-17 and the (D)(2) post-consummation accommodations for distressed consumers. Leg (B) counts no more than 2,000 covered transactions secured by first liens that were sold, assigned or otherwise transferred to another person, or that were subject at consummation to a commitment to be acquired, taken for the creditor and its affiliates together as §1026.32(b)(5) defines affiliate; portfolio-retained loans fall outside that count. Leg (C) tests total assets against the annually indexed limit, carried as a dated table entry (CY2026 $2,785,000,000, comment 35(b)(2)(iii)-1.iii.E) with a caller-supplied versioned-parameter override, never a hardcoded figure. Legs (A), (B) and (C) each carry the look-back stated inline in those paragraphs: the preceding calendar year, or either of the two preceding calendar years where the application was received before April 1 of the current calendar year, satisfied if either candidate year qualifies. §1026.35(b)(2)(ii) is implemented as the limited exemption it is: insurance premiums need not be included in escrow for dwellings in a condominium, planned unit development or other common interest community whose governing association maintains a master policy, and comment 35(b)(2)(ii)-1 requires the property-tax escrow regardless. Also implemented: the five categorical exemptions at §1026.35(b)(2)(i)(A) to (E), including the PACE transaction added by 90 FR 2501 (2025-01-10); the insured depository institution and insured credit union alternative path at §1026.35(b)(2)(vi), with CY2026 assets of $12,485,000,000 or less counted for the institution alone, no more than 1,000 first-lien principal-dwelling covered transactions counted for creditor and affiliates including portfolio, plus §1026.35(b)(2)(iii)(A) and (D); and the §1026.35(b)(2)(v) commitment-to-acquire override, which requires an escrow account notwithstanding either exemption path where the acquiring person does not itself satisfy one. The §1026.35(b)(2)(iv) rural and underserved determination is a declared boundary rather than a computed one: it turns on census-block and county datasets that are not inputs here, so leg (A) is taken as a caller attestation. Any exemption leg the supplied inputs cannot answer denies the exemption and raises manual_review_required, so an unevidenced exemption is never granted. Consumes art-220 (lookup_reg_z_thresholds) for the pinned HPML threshold table. For HOEPA high-cost triggers (APOR+6.5pp/8.5pp) use test_hoepa_high_cost (art-234), not this node.

- Page: https://ainumbers.co/chaingraph/art-235-test-hpml-escrow.html
- Markdown twin: https://ainumbers.co/chaingraph/art-235-test-hpml-escrow.md
- MCP tool: test_hpml_escrow (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- apr_pct (number, optional)
- apor_pct (number, optional)
- lien_type (string, optional)
- is_jumbo (boolean, optional)
- year (number, optional)
- application_received_date (any, optional)
- application_received_before_april_1 (any, optional)
- rural_or_underserved_preceding_year (boolean, optional)
- rural_or_underserved_next_to_last_year (any, optional)
- first_lien_covered_txns_sold_or_transferred_count (number, optional)
- first_lien_covered_txns_sold_or_transferred_count_next_to_last_year (any, optional)
- creditor_and_affiliate_total_assets (number, optional)
- creditor_and_affiliate_total_assets_next_to_last_year (any, optional)
- threshold_parameters (any, optional)
- maintains_escrow_for_serviced_loans (boolean, optional)
- serviced_escrows_within_carve_outs (boolean, optional)
- carve_out_pre_june_2021_first_lien_hpml_escrows (any, optional)
- carve_out_distressed_consumer_accommodation_escrows (any, optional)
- creditor_is_insured_depository_or_credit_union (any, optional)
- insured_institution_total_assets (any, optional)
- insured_institution_total_assets_next_to_last_year (any, optional)
- first_lien_principal_dwelling_covered_txns_count (any, optional)
- first_lien_principal_dwelling_covered_txns_count_next_to_last_year (any, optional)
- subject_to_commitment_to_be_acquired (any, optional)
- acquiring_person_satisfies_exemption_conditions (any, optional)
- property_in_common_interest_community_with_master_policy (any, optional)

## Outputs

- apor_pct (number, required)
- apr_pct (number, required)
- apr_spread_pct (number, required)
- carve_out_window (object, required)
- categorical_exemption (null,string, required)
- compliance_notes (array, required)
- consumes (string, required)
- escrow_exemption (null,string, required)
- escrow_exemption_basis (null,string, required)
- escrow_insurance_premiums_required (boolean, required)
- escrow_limited_exemption (null,string, required)
- escrow_limited_exemption_basis (null,string, required)
- escrow_property_taxes_required (boolean, required)
- escrow_required (boolean, required)
- forward_commitment_override_applied (boolean, required)
- input_contract_version (string, required)
- insured_institution_test (object, required)
- is_hpml (boolean, required)
- is_jumbo (boolean, required)
- lien_type (string, required)
- look_back (object, required)
- manual_review_required (boolean, required)
- note (string, required)
- retired_input_keys_present (array, required)
- small_originator_test (object, required)
- spread_threshold_basis (string, required)
- spread_threshold_pct (number, required)
- table_version (string, required)
- year (number, required)

## Sample

```json
{
  "apr_pct": 7.5,
  "apor_pct": 5.5,
  "lien_type": "first",
  "is_jumbo": false,
  "year": 2026,
  "rural_or_underserved_preceding_year": true,
  "first_lien_covered_txns_sold_or_transferred_count": 120,
  "creditor_and_affiliate_total_assets": 900000000,
  "maintains_escrow_for_serviced_loans": true,
  "serviced_escrows_within_carve_outs": false
}
```

## Verify

Run the sample policy_parameters through MCP tool `test_hpml_escrow` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
