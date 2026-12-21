# Proven properties

Model provenance: model-written, text-only.

1. pins output_payload.tolerance_pct (echo of the input, default 1.0). Dafny: ensures tolerance_pct == tol
2. pins total_expected (round of the sum of expected_commission). Dafny: ensures total_expected == te
3. pins total_stated (round of the sum of stated_commission). Dafny: ensures total_stated == ts
4. pins discrepancy_amount (round(total_stated - total_expected)). Dafny: ensures discrepancy_amount == td
5. pins discrepancy_pct (total discrepancy as a percentage of total_expected). Dafny: ensures discrepancy_pct == pct
6. pins line_count (one row per statement line). Dafny: ensures line_count == |line_results|
7. pins line_results.length. Dafny: ensures |line_results| == |lines|
8. pins has_discrepancy (kernel: total_discrepancy_pct > tolerance_pct). Dafny: ensures has_discrepancy == false <==> tolerance_pct >= discrepancy_pct
9. pins discrepancy_classification (WITHIN_TOLERANCE / RATE_ERROR / SPLIT_ERROR / MIXED). Dafny: ensures discrepancy_classification == cls
10. pins every per line field: agent_id, gross_premium, commission_rate_pct, split_pct, expected_commission, stated_commission, discrepancy_amount, discrepancy_pct, within_tolerance, discrepancy_type. Dafny: ensures line_results == buildOuts(lines, decs, tol)
11. pins table_version. Dafny: ensures table_version == "COMMISSION-RECONCILIATION-V2024"
12. pins table_source. Dafny: ensures table_source == "Carrier commission reconciliation standard: gross_premium * commission_rate_pct * split_pct/100; ICM Commission Reconciliation Best Practices 2024; AICPA Industry Best Practices for Insurance Commission Accounting."
13. pins regulatory_basis. Dafny: ensures regulatory_basis == "ASC 606 (Revenue from Contracts with Customers): agent commissions are variable consideration; discrepancies require investigation and potential revision of estimated transaction price. AFP Commission Management Survey 2024: 3-7% of commission payments contain material discrepancies. ZERO PII: premium amounts, rates, and split percentages only."
14. pins pii_note. Dafny: ensures pii_note == "ZERO PII: gross premium amounts, commission rates, and split percentages only. No agent name, SSN, NPN, policyholder, or personal data enters this kernel."
15. pins not_legal_advice. Dafny: ensures not_legal_advice == "Not accounting or legal advice. Commission reconciliation results require review by qualified CPAs before financial statement adjustments."

## Notes

Scope note: the twin driver calls TwinComputeRaw; absent statement_lines becomes an empty sequence in JS and exact decimal-to-rational conversion is done in JS. Mutation scores TwinCompute and function bodies only. Twin note: 2 vectors (thin); measured max divergence 0.
