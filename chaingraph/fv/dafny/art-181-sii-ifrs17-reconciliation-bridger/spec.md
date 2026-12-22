# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.sii_best_estimate == sii_bel`.
2. The model guarantees `o.sii_risk_margin == sii_rm`.
3. The model guarantees `o.ifrs17_fcf == ifrs_fcf`.
4. The model guarantees `o.ifrs17_ra == ifrs_ra`.
5. The model guarantees `o.ifrs17_csm == ifrs_csm`.
6. The model guarantees `o.sii_technical_provisions == sii_bel + sii_rm`.
7. The model guarantees `o.ifrs17_insurance_contract_liabilities == ifrs_fcf + ifrs_ra + ifrs_csm`.
8. The model guarantees `o.bridge_delta == o.sii_technical_provisions - o.ifrs17_insurance_contract_liabilities`.
9. The model guarantees `o.bridge_within_tolerance == (if o.sii_technical_provisions > 0.0 then Abs(o.bridge_delta / o.sii_technical_provisions) <= 0.1 else true)`.
10. The model guarantees `o.relative_bridge_delta_pct == (if o.sii_technical_provisions > 0.0 then Round4(Abs(o.bridge_delta / o.sii_technical_provisions)) * 100.0 else 0.0)`.
11. The model guarantees `o.ra_vs_risk_margin_ratio_pct == (if sii_rm > 0.0 then Round4(ifrs_ra / sii_rm) * 100.0 else 0.0)`.
12. The model guarantees `o.bel_fcf_delta == sii_bel - ifrs_fcf`.
13. The model guarantees `o.rm_ra_delta == sii_rm - ifrs_ra`.
14. The model guarantees `o.compliance_flags == [ASSESSED] + (if o.bridge_within_tolerance then [WITHIN] else [OUTSIDE]) + (if ifrs_csm > 0.0 then [CSM_PRESENT] else []) + (if sii_rm > 0.0 && o.ra_vs_risk_margin_ratio_pct < 57.0 then [RA_BELOW] else [])`.

## Notes

Scope note: the twin driver calls TwinCompute directly. It converts each supplied value to a number and uses 0 when the value is not finite, the same coercion the kernel applies. Known divergence outside the vectors: the model works over exact numbers while the kernel uses floating point, so a value that lands on a half-unit rounding boundary can round differently. In a supplementary run of 3000 perturbed inputs the compared outputs differed on 3, each by one unit in the last rounded digit. The claim below covers only the replayed vectors. Mutation note: 32 of 32 scored mutants killed.
