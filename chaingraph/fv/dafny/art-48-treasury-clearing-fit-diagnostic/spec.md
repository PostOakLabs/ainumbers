# Proven properties

Partial proof.

Odd inputs are not covered: when a choice field holds a built-in property name such as constructor, toString or __proto__, the tool gives no score and can list different secondary recommendations, while the model gives a normal answer.

The properties state that an output equals a rule written in the same model.

1. The scope, access, margin, capital and operations scores are each that dimension's point total divided by 2, times 25, rounded to one decimal place.
2. The liquidity score is its point total times 25, rounded to one decimal place.
3. Each dimension grade uses its unrounded score: "A" at 85 or more, "B" at 70, "C" at 55, "D" at 40, and "F" below 40.
4. The overall score weights the rounded scope and access scores at 20 percent each and the other four at 15 percent, rounded to one decimal place.
5. overall_grade applies the same letter cut-offs to the overall score.
6. The primary recommendation follows the lowest dimension score, taking the first in order scope, access, margin, capital, operations, liquidity on a tie.
7. A lowest scope or access score gives "tcm-access-model", margin "tcm-repo-margin", capital "tcm-capital-relief", operations "tcm-onboarding" and liquidity "tcm-liquidity".
8. Secondary recommendations start with "tcm-cross-margin" unless cross hedges are "none", then add "tcm-collateral" for "bilateral" or "both" repo activity.
9. The route for the second-lowest dimension is then added, unless it is already listed or is the primary recommendation.
10. The remediation checklist lists, in dimension order, each dimension graded "D" or "F" with its grade.
11. compliance_deadline is "2027-06-30" when the primary product is "repo" and "2026-12-31" otherwise.
12. Cash activity is in scope when it is not "none" and no exemption applies; repo activity follows the same rule.
13. The exemption is returned as supplied, the recommended CCP is always "FICC", and the cash and repo deadlines are always "2026-12-31" and "2027-06-30".
14. Flags, in order, are added for access "none", execution breadth of 3 or more, any cross hedge, and an overall grade of "D" or "F".
15. Then come the deadline flag for the product, a claimed exemption flag, and "OUT_OF_SCOPE" when neither cash nor repo is in scope.
16. ccp_note and note are fixed texts.
