# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct`.
2. The model guarantees `o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy`.
3. The model guarantees `o.shock_size_bp == bpSize`.
4. The model guarantees `o.price == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0)`.
5. The model guarantees `o.price_up_shock == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y + shock, n) else 0.0)`.
6. The model guarantees `o.price_down_shock == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y - shock, n) else 0.0)`.
7. The model guarantees `o.dv01 == Round6(if years > 0.0 then RawDv01(PriceAt(face, couponPct, ppy, y - shock, n), PriceAt(face, couponPct, ppy, y + shock, n)) else 0.0)`.
8. The model guarantees `o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && PriceAt(face, couponPct, ppy, y, n) <= 0.0 then [NonPositivePrice] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides the six kernel defaults, the sign clamp, the two half-up roundings with their lower clamps and both yield divisions from a supplied flag and a value per field, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector, so the float-twin evidence is thin. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. Mutation note: 20 of 21 scored mutants killed.
