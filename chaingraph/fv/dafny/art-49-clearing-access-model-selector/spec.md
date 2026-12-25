# Proven properties

Partial proof.

It does not cover these output fields: cfo_memo.

It covers only inputs where the number fields are given as plain numbers, not text or lists, and num_executing_dealers is a whole number.

Most of its properties state that an output equals a rule written in the same model.

Number fields given as text, such as 1e3 or 0x10, can give a different result in the tool. The fields that can then change are model_scores (blended, cost_score, exec_score, eligible), annual_cost_by_model, im_estimate_by_model, netting_efficiency_pct, eligibility_gates and collateral_in_lieu (eligible, lien_required_usd, pledged_collateral_value, collateral_sufficient, annual_funding_savings_usd).

model_scores blended can differ from the tool by up to 0.3 and exec_score by 1, because the tool's computer arithmetic rounds exact halves differently from the model. recommended_model did not differ in any compared input.

The cfo_memo text is not covered: the driver does not produce it. The compliance_flags list is not compared.

The properties state that an output equals a rule written in the same model.

1. recommended_model is the eligible model with the highest unrounded blended score among MD, DSW, DSA and ADA; a tie goes to the earlier one in that order.
2. The blended score weights cost score 0.4, execution score 0.25, margin score 0.25 and operations score 0.1.
3. Cost and operations scores run from 100 for the cheapest model to 0 for the dearest, rounded to whole numbers; equal values all score 100.
4. Execution score is each model's execution factor times 100, cut by a factor of 0.7 without wanted flexibility and 0.85 with fewer than 3 dealers.
5. The margin score is one minus the margin multiplier times one minus netting, divided by 0.3, times 100, rounded.
6. model_scores lists, per model, the blended score to one decimal, the cost score, the execution score and whether the model is eligible.
7. MD is eligible only for a bank or nonbank dealer whose fee base, cash plus 250 times repo, is above 50000000000.
8. Margin for each model is repo plus cash over 250, at 1 percent, times its margin multiplier and one minus its netting.
9. Netting is the model's own rate, plus, for DSA and ADA, 5 percent per dealer up to 30 percent.
10. Annual cost adds the fee base fee, margin times the margin funding rate, a capital charge when capital constrained, and the model's fixed operations cost.
11. annual_cost_by_model and im_estimate_by_model give each model's annual cost and margin, rounded to whole numbers.
12. execution_access_score is the recommended model's execution factor times 100, without the flexibility or dealer adjustments.
13. netting_efficiency_pct is the recommended model's netting as a percentage, rounded to one decimal place.
14. The segregation recommendation is segregated for a money market fund; otherwise a stated preference is returned as given, including an empty one.
15. With no preference, it is non-segregated when ADA is recommended and segregated otherwise.
16. eligibility_gates is empty when direct membership is eligible, and otherwise holds "DIRECT_MEMBERSHIP_INELIGIBLE".
17. Collateral-in-lieu is eligible when selected and repo is above zero, and its lien is the recommended model's margin estimate.
18. Collateral is sufficient when eligible and the pledged value is at or above the lien; savings are then the lien times the margin funding rate, rounded, else zero.
19. The note is a fixed educational disclaimer about access-model economics.
