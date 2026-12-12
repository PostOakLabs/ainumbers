# Proven properties

1. The model guarantees `o.dim_tenths == dimTenthsOf(sums, cnts)`. Pins every dim_scores[k].score as tenths; score = round(100 * (sum / cnt) / 4, 1), so tenths = floor((500 * sum + cnt) / (2 * cnt)).
2. The model guarantees `o.dim_grades == gradesOf(o.dim_tenths)`. Pins every dim_scores[k].grade; A 85, B 70, C 55, D 40, else F on the score.
3. The model guarantees `o.overall_tenths == overallTenthsOf(o.dim_tenths)`. Pins overall_score as tenths; weights 25/20/20/15/10/10 in hundredths applied to already-rounded dimension scores.
4. The model guarantees `o.overall_grade == gradeForTenths(o.overall_tenths)`. Pins overall_grade with the same A-F thresholds.
5. The model guarantees `o.primary == routeFor(minIdx(o.dim_tenths))`. Pins primary_recommendation; the first minimum dimension drives routing, stable in rail/receipt/autonomy/recon/metering/risk order.
6. The model guarantees `o.secondary == secondary_in`. Pins secondary_recommendations; the driver mirrors the JS dedupe and rank-2 fallback in plain JS.
7. The model guarantees `o.rem_dims == remDimsOf(o.dim_grades) && o.rem_grades == remGradesOf(o.dim_grades)`.
8. The model guarantees `o.hnp_flag == hnpFlag(hnp_unbounded)`. Pins hnp_risk_flag; CRITICAL text only for unbounded HNP autonomy.
9. The model guarantees `|o.dim_tenths| == 6 && |o.dim_grades| == 6`. The six weighted dimensions are always all present.
