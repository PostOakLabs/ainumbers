# Proven properties

1. The model guarantees `o.cet1_r == round2(cet1)`. Pins output_payload.cet1_capital_usd.
2. The model guarantees `o.additional_r == round2(additional)`. Pins output_payload.additional_tier1_capital_usd.
3. The model guarantees `o.tier1_r == round2(tier1)`. Pins output_payload.tier1_capital_usd, including the caller's tier1 fallback resolved by the driver.
4. The model guarantees `o.tier2_r == round2(tier2)`. Pins output_payload.tier2_capital_usd.
5. The model guarantees `o.total_capital_r == round2(tier1 + tier2)`. Pins output_payload.total_capital_usd via the kernel r2(tier1 + tier2).
6. The model guarantees `o.rwa_r == round2(rwa)`. Pins output_payload.total_rwa_usd.
7. The model guarantees `o.leverage_r == round2(leverage)`. Pins output_payload.total_leverage_exposure_usd.
8. The model guarantees `o.cet1_ratio == pct(cet1, rwa)`. Pins ratios.cet1_ratio_pct, exact rational division rounded to six decimals.
9. The model guarantees `o.tier1_ratio == pct(tier1, rwa)`. Pins ratios.tier1_ratio_pct.
10. The model guarantees `o.total_ratio == pct(o.total_capital_r, rwa)`. Pins ratios.total_capital_ratio_pct over the rounded total.
11. The model guarantees `o.slr == pct(tier1, leverage)`. Pins ratios.supplementary_leverage_ratio_pct.
12. The model guarantees `o.eslr_applicable == isGsib`. Pins eslr.applicable.
13. The model guarantees `o.required_slr == round6(slrMin + eslrBuffer)`. Pins eslr.required_slr_pct; driver emits null when not applicable.
14. The model guarantees `o.cet1_pass == (o.cet1_ratio >= cet1Min)`. Pins ratios.cet1_pass.
15. The model guarantees `o.tier1_pass == (o.tier1_ratio >= tier1Min)`. Pins ratios.tier1_pass.
16. The model guarantees `o.total_pass == (o.total_ratio >= totalMin)`. Pins ratios.total_capital_pass.
17. The model guarantees `o.slr_pass == (o.slr >= slrMin)`. Pins ratios.slr_pass.
18. The model guarantees `o.eslr_pass == (!isGsib || o.slr >= o.required_slr)`. Pins eslr.pass, including the eSLR buffer for GSIBs.
19. The model guarantees `o.flag_rwa_nonpositive == (rwa <= 0.0)`. Pins CALLRCR_RWA_NONPOSITIVE.
20. The model guarantees `o.flag_tier1_lt_cet1 == (tier1 < cet1)`. Pins CALLRCR_TIER1_LESS_THAN_CET1.
21. The model guarantees `o.flag_total_lt_tier1 == (o.total_capital_r < tier1)`. Pins CALLRCR_TOTAL_LESS_THAN_TIER1.
22. The model guarantees `!isGsib ==> o.eslr_pass`. A non-GSIB has no eSLR buffer test.
23. The model guarantees `o.flag_rwa_nonpositive ==> (o.cet1_ratio == 0.0 && o.tier1_ratio == 0.0)`. Pct returns zero when the denominator is not positive.
24. The model guarantees `o.flag_rwa_nonpositive ==> o.total_ratio <= 0.0`.
