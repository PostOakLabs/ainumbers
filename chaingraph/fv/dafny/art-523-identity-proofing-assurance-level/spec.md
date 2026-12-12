# Proven properties

1. The model guarantees `o.criteria_evaluated == countVerdicts(o.target_verdicts).evaluated`. Pins criteria_evaluated as the number of target-level criteria classified.
2. The model guarantees `o.criteria_met == countVerdicts(o.target_verdicts).met`. Pins criteria_met as the number of well-formed criteria whose best evidence meets min_strength.
3. The model guarantees `o.criteria_shortfall_count == countVerdicts(o.target_verdicts).short`. Pins criteria_shortfall_count, distinct from undecidable.
4. The model guarantees `o.criteria_undecidable_count == countVerdicts(o.target_verdicts).undec`. Pins criteria_undecidable_count for criteria the definition cannot express.
5. The model guarantees `o.target_met == (o.target_level_found && o.levels_defined > 0 && levelPasses(countVerdicts(o.target_verdicts)))`. Pins target_met: a non-vacuous decidable level with no shortfall, vacuous level counts as met.
6. The model guarantees `o.achieved_level == (if o.target_met then Str(target) else if o.target_level_found then lastPassing(prefixTo(levels, targetIndex(levels, target, target_present)), evs) else NoStr)`. Pins achieved_level and the highest fully-met fallback below target.
7. The model guarantees `o.target_verdicts == (if o.target_level_found then verdictsFor(criteriaAt(levels, targetIndex(levels, target, target_present)), evs) else [])`. Pins the per-criterion classification used for shortfall and undecidable.
8. The model guarantees `o.target_level_found == (targetIndex(levels, target, target_present) >= 0)`. Pins target_level_found by exact level_id lookup, not by parsed tier names.
9. The model guarantees `o.levels_defined == |levels|`. Pins levels_defined.
10. The model guarantees `o.evidence_item_count == |evs|`. Pins evidence_item_count.
11. The model guarantees `o.framework_id == framework_id`. Pins framework_id echo.
12. The model guarantees `o.framework_version == framework_version`. Pins framework_version echo.
13. The model guarantees `o.declared_target_level == declared_target_level`. Pins declared_target_level echo.
14. The model guarantees `o.as_of == as_of`. Pins as_of echo, carried through unread.
15. The model guarantees `o.criteria_evaluated == o.criteria_met + o.criteria_shortfall_count + o.criteria_undecidable_count`. Every classified criterion lands in exactly one bucket.
