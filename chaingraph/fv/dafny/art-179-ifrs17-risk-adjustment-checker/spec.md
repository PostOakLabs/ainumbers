# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.technique_ok == (technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other")`.
2. The model guarantees `o.confidence_disclosed == (if technique == "VaR" || technique == "CTE" then confidence_level > 0.0 && confidence_level <= 100.0 else disclosed)`.
3. The model guarantees `o.onerous_properly_handled == (!onerous_identified || loss_recognized)`.
4. The model guarantees `o.gaps_code == (if !(technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other") then 1 else 0) + (if !disclosed then 2 else 0) + (if (technique == "VaR" || technique == "CTE") && !o.confidence_disclosed then 4 else 0) + (if ra_amount <= 0.0 then 8 else 0) + (if !(!onerous_identified || loss_recognized) then 16 else 0)`.
5. The model guarantees `o.ra_valid == (o.gaps_code == 0)`.
6. The model guarantees `o.ra_amount == ra_amount`.
7. The model guarantees `o.confidence_level_pct == confidence_level`.
8. The model guarantees `o.disclosed == disclosed`.
9. The model guarantees `o.onerous_contracts_identified == onerous_identified`.
10. The model guarantees `o.loss_component_recognized == loss_recognized`.
11. The model guarantees `o.technique == technique`.
12. The model guarantees `o.ra_valid ==> (o.technique_ok && disclosed && o.confidence_disclosed && o.onerous_properly_handled && ra_amount > 0.0)`.

## Notes

Scope note: the twin driver calls TwinCompute directly. It converts each value to a number (0 when not finite, as the kernel does), reads booleans as strictly true, and passes the technique text. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. History note: this is a lemma-round model; the earlier version is kept as the base and four lemmas plus their helper functions were added, none removed. Mutation note: 23 of 23 scored mutants killed.
