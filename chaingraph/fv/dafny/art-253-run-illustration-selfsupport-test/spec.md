# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.account_value_yr15 == AvAt(account, 14) && o.account_value_yr20 == AvAt(account, 19)`.
2. The model guarantees `o.self_support_yr15_pass == PassOf(AvAt(account, 14)) && o.self_support_yr20_pass == PassOf(AvAt(account, 19))`.
3. The model guarantees `o.self_support_pass == OverallPass(AvAt(account, 14), AvAt(account, 19))`.
4. The model guarantees `o.lapse_adjusted_av_yr20 == AdjustedOf(AvAt(account, 19), lapseRates)`.
5. The model guarantees `o.lapse_support_flag == LapseFlagOf(AvAt(account, 19), lapseRates)`.
6. The model guarantees `o.total_premiums == Round2(Sum(premiums, 0)) && o.total_coi == Round2(Sum(coi, 0))`.
7. The model guarantees `o.total_expenses == Round2(Sum(expenses, 0)) && o.total_interest == Round2(Sum(interest, 0))`.
8. The model guarantees `o.cumulative_net == Round2(Sum(premiums, 0) + Sum(interest, 0) - Sum(coi, 0) - Sum(expenses, 0))`.
9. The model guarantees `o.illustration_valid == (OverallPass(AvAt(account, 14), AvAt(account, 19)) == SomeB(true) && !LapseFlagOf(AvAt(account, 19), lapseRates))`.
10. The model guarantees `o.face_amount == face && o.policy_years_provided == |account|`.
11. The model guarantees `o.issues == IssuesOf(PassOf(AvAt(account, 14)), PassOf(AvAt(account, 19)), LapseFlagOf(AvAt(account, 19), lapseRates), AvAt(account, 14), AvAt(account, 19), face)`.

## Notes

Scope note: the twin driver calls TwinCompute directly; the mutation scorer scores TwinCompute and function bodies. Twin note: 2 vectors, so the float-twin evidence is limited to those 2 golden vectors; both match the kernel on the current main bytes. Mutation note: 25 of 25 scored mutants killed (rate 1).
