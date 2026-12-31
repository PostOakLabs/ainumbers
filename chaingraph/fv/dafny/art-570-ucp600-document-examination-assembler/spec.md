# Proven properties

Partial proof. A quantity with decimals that is exactly 5% or 10% away from the credit can be wrongly refused, because of rounding in the tool. Example: a credit for 121.6 and an invoice for 127.68 is exactly 5% more, but the tool works out 5.000000000000011% and answers DISCREPANT. The proof follows the tool here.

It does not read or check any document; it uses only the values supplied. The findings list, the rejected_inputs list, the scope_note and clause_note texts and the compliance_flags list are not covered, although the verdict is. The test harness supplies JavaScript's conversion of values to numbers and to text.

It does not cover these output fields: clause_note, findings, rejected_inputs, scope_note.

Most of its properties state that an output equals a rule written in the same model.

1. The verdict, gate decision, presentation and examination dates, quantity and amount tolerances, insurance check, document cross-checks and draft rows follow the stated rules.
