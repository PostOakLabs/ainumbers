# Proven properties

Model provenance: model-written, text-only.

1. lumpSum is the claimant supplied lump-sum figure, default 0 when the raw figure is not a finite number. Dafny: ensures o.lump_sum == lump_d
2. annuityPV is the present value of twelve times the monthly single-life payment over the stated horizon at the stated discount rate with the optional flat COLA. Dafny: ensures o.annuity_pv == pv_d
3. breakEvenRate is computed by 60 bisection steps; the raw contract only ties the two returned rates together (see the claim). Dafny: ensures o.break_even_rate == rate_d
4. breakEvenAge is the first undiscounted crossing age, or null when no age in the 61-step window crosses the lump sum. Dafny: ensures o.break_even_age == age_d
5. recommendation is annuity when the present value is strictly above the lump sum and lump_sum otherwise. Dafny: ensures o.recommendation == rec_d
6. survivorOptionCostMonthly is the single-life monthly payment minus the joint-survivor monthly payment. Dafny: ensures o.survivor_option_cost_monthly == cost_d
7. survivorPct is the supplied 50, 75 or 100 value and defaults to 50 for any other value. Dafny: ensures o.survivor_pct == spct_d
8. colaApplied echoes the strict boolean cola toggle, true only for the boolean true. Dafny: ensures o.cola_applied == cola_d
9. reinvestmentRequiredReturn repeats the returned break-even rate; this does not prove it solves the present-value equation (see the claim). Dafny: ensures o.reinvestment_required_return == rate_d
10. the annuity label is tied to the strict present-value comparison rather than to an independently supplied string. Dafny: ensures (o.recommendation == "annuity") == (pv_d > lump_d)

## Notes

Scope note: the twin driver calls TwinComputeFull, which passes raw JSON type tags and exact rationals into Dafny so defaults and checks live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and twin replay, not by mutation. Coercions: non-number or non-finite numbers map to tag 'o' with value 0. Twin note: 3 vectors (thin); measured max divergence 1.1641532182693481e-10 (within 1e-6 tolerance) on the current main kernel.
