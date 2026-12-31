# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct`.
2. The model guarantees `o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy`.
3. The model guarantees `o.day_count_convention == dcc`.
4. The model guarantees `o.num_periods == (if years > 0.0 then n else 0)`.
5. The model guarantees `o.price == Round2(if years > 0.0 then RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n) else 0.0)`.
6. The model guarantees `o.macaulay_duration_years == Round6(if years > 0.0 then RawMacaulay(RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), RawWeighted(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), ppy) else 0.0)`.
7. The model guarantees `o.modified_duration_years == Round6(if years > 0.0 then RawModified(RawMacaulay(RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), RawWeighted(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), ppy), y) else 0.0)`.
8. The model guarantees `o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n) <= 0.0 then [NonPositivePrice] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides the kernel defaults, period count, yield division, and day-count fallback in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector (weak), so the float-twin evidence is thin; it matches the kernel on the current main bytes. Mutation note: 23 of 23 scored mutants killed (rate 1).
