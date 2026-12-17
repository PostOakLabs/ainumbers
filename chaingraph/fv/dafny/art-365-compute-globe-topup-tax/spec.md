# Proven properties

1. The model guarantees `o.sbie == sbieOf(payroll_u, assets_u, payroll_rate_u)`.
2. The model guarantees `o.income_net_sbie == max0(income_u - o.sbie)`.
3. The model guarantees `o.etr_rounded == (if income_u > 0 then r6div(taxes_u, income_u) else 0)`.
4. The model guarantees `o.below_min == (income_u > 0 && taxes_u * 100 < 15 * income_u)`.
5. The model guarantees `o.top_up_rate == (if o.below_min then r6rate(150000, taxes_u, income_u) else 0)`.
6. The model guarantees `o.top_up_amount == r6mul(o.income_net_sbie, o.top_up_rate)`.
7. The model guarantees `o.qdmtt_collected == (if qdmtt_enacted then minInt(o.top_up_amount, r6mul(o.income_net_sbie, qdmtt_rate_u)) else 0)`.
8. The model guarantees `o.iir_collected == (if sbs_applies then 0 else max0(o.top_up_amount - o.qdmtt_collected))`.
9. The model guarantees `o.utpr_collected == 0`.
10. The model guarantees `sbs_applies ==> o.qdmtt_collected == (if qdmtt_enacted then minInt(o.top_up_amount, r6mul(o.income_net_sbie, qdmtt_rate_u)) else 0)`.

## Notes

Model note: the earlier TwinCompute method is kept unchanged in the model, but its fixed lines pin a flat 5 percent assets rate and a zero top-up rate at zero income, both unlike the kernel. The twin does not call it, and it must not be read as matching the kernel. The twin compares the model method TwinComputeAtRate, which takes the kernel schedule rate as an input.
