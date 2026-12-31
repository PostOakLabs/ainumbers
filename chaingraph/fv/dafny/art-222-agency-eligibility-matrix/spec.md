# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.max_ltv_pct == Round2(MaxLtv(purpose, occ, units))`, `o.max_cltv_pct == Round2(MaxCltv(purpose, occ, units))`, `o.max_hcltv_pct == Round2(MaxCltv(purpose, occ, units))`, and `o.max_dti_pct == Round2(if uw == UManual then 45.0 else 50.0)`.
2. The model guarantees `o.fails` collects every violated FICO, LTV, CLTV, HCLTV, DTI, housing-DTI, second-home unit, and investment cash-out LTV rule.
3. The model guarantees `o.eligible == (o.fails == [])` and `o.eligible_flag == (if o.eligible then "ELIGIBLE" else "INELIGIBLE")`.
4. The model guarantees `o.checks` records each rule row (`fico_minimum`, `ltv`, `cltv`, `hcltv`, `dti_total`, and `dti_housing` for manual underwriting).
5. The model guarantees `o.underwriting_type == uwText`, `o.product_notes`, `o.constants == ConstantsTwin()`, and `o.flags`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which maps missing text to empty string and non-finite numbers to NoNum while all defaults, clamps, and classifications live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 2 vectors (thin); both match the kernel on the current main bytes. Mutation note: 29 of 29 scored mutants killed (rate 1).
