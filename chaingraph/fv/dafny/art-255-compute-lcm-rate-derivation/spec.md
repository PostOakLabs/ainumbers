# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.pure_loss_cost == pure && o.lae_pct == lae && o.fixed_expense_pct == fixedExp && o.variable_exp_pct == variableExp && o.profit_pct == profit`.
2. The model guarantees `o.complement_loss_cost == complement && o.credibility_z == clamp01(zRaw)`.
3. The model guarantees `o.credibility_weighted_loss_cost == CwOf(pure, complement, zRaw)`.
4. The model guarantees `o.total_loading == Round4(TotalLoad(lae, fixedExp, variableExp, profit))`.
5. The model guarantees `o.lcm_denominator == Round4(DenOf(lae, fixedExp, variableExp, profit))`.
6. The model guarantees `o.denominator_valid == (DenOf(lae, fixedExp, variableExp, profit) > 0.0)`.
7. The model guarantees `o.lcm == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(LcmOf(DenOf(lae, fixedExp, variableExp, profit))) else NoneR)`.
8. The model guarantees `o.indicated_rate == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(IndOf(CwOf(pure, complement, zRaw), LcmOf(DenOf(lae, fixedExp, variableExp, profit)))) else NoneR)`.
9. The model guarantees `o.pure_loss_cost_loaded == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(PllOf(pure, LcmOf(DenOf(lae, fixedExp, variableExp, profit)))) else NoneR)`.
10. The model guarantees `o.current_rate == (if currentRateHas then SomeR(currentRate) else NoneR)`.
11. The model guarantees `o.rate_change_pct == (if currentRateHas && currentRate > 0.0 && DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(RcOf(IndOf(CwOf(pure, complement, zRaw), LcmOf(DenOf(lae, fixedExp, variableExp, profit))), currentRate)) else NoneR)`.
12. The model guarantees `o.rate_change_direction == DirectionOf(o.rate_change_pct)`.
13. The model guarantees `o.issues == IssuesOf(pure, lae, fixedExp, variableExp, profit, zRaw)`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which applies all eight defaults, the credibility clamp, the loading threshold and the issue classification from a supplied-finite flag and a value per field, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Known divergence outside the vectors: the model works over exact numbers while the kernel uses floating point, so a value that lands on a half-unit rounding boundary can round differently. In a supplementary run of 3000 perturbed inputs the compared outputs differed on 15, each by one unit in the last rounded digit. The claim below covers only the replayed vectors. Mutation note: 19 of 19 scored mutants killed.
