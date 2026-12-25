# Proven properties

Partial proof.

At exact half-cent ties the interest amounts, the forgiven amount and the retroactive credit can differ by one cent: a balance of 1 at 6.5 percent for 1 month gives 0.01 forgiven in the tool and 0 in the model.

The tool does not check that the person or the debt qualifies for any protection.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. original_rate_pct and loan_balance are the input when it is a finite number above 0, otherwise 0; capped_rate_pct is always 6 and excess_forgiven is always true.
2. exceeds_cap is true exactly when the rate is above 6; excess_rate_pct is then the rate less 6, to four decimals, and otherwise 0.
3. effective_rate_pct is the rate capped at 6, and it and scra_note are left out when both rate and balance are 0.
4. The interest totals are simple interest on the balance over the covered months at the original rate and at 6 percent, to cents; interest_delta_forgiven is their difference to cents, and retroactive_credit is that difference only when the rate is above 6.
5. is_pre_service_obligation, servicemember_notified and the fixed text fields follow from the inputs as the model states.
