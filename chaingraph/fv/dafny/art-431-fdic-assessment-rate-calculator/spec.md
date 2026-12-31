# Proven properties

Partial proof.

It covers only inputs where no supplied or computed figure is larger in size than 9007199254740991.

The calculator can apply an unsecured debt adjustment larger than the rule allows (at most 5 basis points or half the initial base rate, whichever is less), so its quarterly estimate can be too low. This proof does not check that limit.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields affected are estimated_quarterly_assessment_musd and rate_floor_or_cap_applied (with its flag) and the two-decimal rounding of the reported rates and amounts. Example: with a base rate of 25, adjustments of 1.1 and 84.7 and a cap of 110.8, the tool reports that the floor or cap changed the rate, and the proved result says it did not. A value of 1.005 can be shown as 1 by the tool and 1.01 here.

The properties state that an output equals a rule written in the same model.

1. When a numeric field the tool reads cannot be converted to a number, the calculation stops with an error.
2. rate_schedule_version is returned when it is non-empty text, and is empty otherwise.
3. total_score is the supplied score held between 0 and 100 and rounded to two decimal places; a missing score counts as 0.
4. The base rate comes from the bracket with the lowest max_score at or above the score; a bracket without a max_score ranks above all numbered ones.
5. If no bracket covers the score, one with the highest max_score is used; brackets whose base rate cannot be read as a number are ignored.
6. The unsecured debt and brokered deposit adjustments are reported rounded to two places.
7. total_rate_bp is the base rate plus both adjustments, raised to the floor, then limited to any cap, and rounded to two places.
8. The floor defaults to 0; a missing cap means no cap, while a cap given as null counts as 0.
9. Without a usable base rate, base_rate_bp and total_rate_bp are empty.
10. The floor, cap and assessment base are reported rounded to two places; a negative assessment base counts as 0.
11. rate_floor_or_cap_applied is true exactly when the floor or cap changed the adjusted rate.
12. The quarterly assessment is the assessment base times the unrounded total rate divided by 40000, rounded to two places, or empty without a rate.
13. The rulemaking banner and the method note are fixed texts.
