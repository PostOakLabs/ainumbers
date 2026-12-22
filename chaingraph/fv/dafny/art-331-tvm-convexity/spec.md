# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct`.
2. The model guarantees `o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy`.
3. The model guarantees `o.num_periods == (if years > 0.0 then n else 0)`.
4. The model guarantees `o.price == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0)`.
5. The model guarantees `o.convexity == Round6(if years > 0.0 then RawConvexity(PriceAt(face, couponPct, ppy, y, n), MomentAt(face, couponPct, ppy, y, n), ppy) else 0.0)`.
6. The model guarantees `o.convexity_price_adjustment_pct == AdjOf(hasShock, shockBp, if years > 0.0 then RawConvexity(PriceAt(face, couponPct, ppy, y, n), MomentAt(face, couponPct, ppy, y, n), ppy) else 0.0)`.
7. The model guarantees `o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && PriceAt(face, couponPct, ppy, y, n) <= 0.0 then [NonPositivePrice] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides the six kernel defaults, the finiteness coercions, the roundings, the period count and the yield division from a supplied flag and a value per field, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector, so the float-twin evidence is thin. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. History note: against the previous raw-layer round, one witness assertion changed (the period count for zero years went from 1 to 0, matching the kernel rule that zero years gives zero periods) and one comment number changed. Mutation note: 16 of 16 scored mutants killed.
