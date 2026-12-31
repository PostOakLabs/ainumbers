# Proven properties

Model provenance: model-written, text-only.

1. pins all six dim_scores[k].score. Dafny: ensures o.dim_tenths == [d_settlement_asset, d_network, d_asset_leg, d_issuer, d_liquidity, d_controls]
2. pins all six dim_scores[k].grade, graded on the unrounded score. Dafny: ensures o.dim_grades == gradesOf(o.dim_tenths)
3. pins overall_score; weights 25/20/15/15/15/10 in hundredths over the already-rounded dimension scores, then toFixed(1) half up, which is (2 n + 100) / 200. Dafny: ensures o.overall_tenths == overallTenthsOf(o.dim_tenths)
4. pins overall_grade, graded on the rounded overall score. Dafny: ensures o.overall_grade == gradeForTenths(o.overall_tenths)
5. pins primary_recommendation; lowest dimension score wins, earliest dimension wins a tie (the stable sort of the six keys). Dafny: ensures o.primary == routeFor(minIdx(o.dim_tenths))
6. pins secondary_recommendations: three conditional pushes, the includes dedupe, the rank-2 fallback and the trailing wts-audit-pack. Dafny: ensures o.secondary == secondary(issuer_present, atom_unsync, net_not_single, asset_present, o.primary, routeFor(secondIdx(o.dim_tenths)))
7. pins remediation_checklist; a dimension is listed exactly when its grade is D or F, in dimension order, with its action string. Dafny: ensures o.checklist == checklistOf(o.dim_grades)
8. pins finality_flag; the string only when finality_regime is "unclear". Dafny: ensures o.finality_flag == finalityFlag(finality_unclear)
9. pins the six scores from the raw answers; an unknown answer, or a non-string, scores 0. Dafny: ensures o.dim_tenths == [125 * (cashLegScore + finalityScore), 125 * (networkScore + atomicityScore), 125 * (assetLegScore + eligibilityScore), 125 * (issuerScore + hoursScore), 250 * liquidityScore, 250 * reconScore]
10. pins the six grades from the raw answers. Dafny: ensures o.dim_grades == gradesOf(o.dim_tenths)
11. pins overall_grade from the raw answers. Dafny: ensures o.overall_grade == gradeForTenths(overallTenthsOf(o.dim_tenths))
12. pins primary_recommendation from the raw answers. Dafny: ensures o.primary == routeFor(minIdx(o.dim_tenths))
13. pins remediation_checklist from the raw answers. Dafny: ensures o.checklist == checklistOf(o.dim_grades)
14. pins finality_flag from the raw answer string, not from a caller decision. Dafny: ensures o.finality_flag == finalityFlag(finality_regime == "unclear")

## Notes

Scope note: the twin driver calls TwinComputeFull with raw JSON values; all checks and diagnostics live in Dafny. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
