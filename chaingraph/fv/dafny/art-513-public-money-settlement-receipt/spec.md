# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

The tool rounds fees, expected credit and the discrepancy to whole cents before it compares. For amounts with more than two decimals, at_par can therefore be true when the unrounded discrepancy is slightly over the 0.01 limit: up to 0.015 was seen for amounts with up to three decimals, and less than 0.000000001 more for longer ones; for example 150.173 collected, fees of 2.13 and 2.195, and 145.859 credited, which is 0.011 off. In some of these cases the tool's computer arithmetic also rounds a cent differently from the model, and at_par is then true in the tool and false in the model. No difference was found in 150000 inputs in whole cents.

For zero or false in a text field, list entries that are not objects, or amounts above 9007199254740991, the model can give a different answer from the tool.

The driver turns text fields into trimmed text and amounts into exact numbers the way the tool does; this is done outside the model.

This is technical documentation, not accounting or legal advice. The receipt reads the declared payment, fees and rails; it confirms no settlement.

The properties state that an output equals a rule written in the same model.

1. payment_ref, declared_revenue_code, treasury_account_credited, currency, reconciliation_window and as_of are the supplied text, or null when empty.
2. payer_class is citizen, business or agency and then valid; any other value is invalid and shown as given, or unstated when blank.
3. Attribution uses the first revenue table row matching the declared code, ignoring rows with a blank code, and returns that row's ministry.
4. Collected, credited and fee amounts below zero count as zero, and a blank fee type shows as unspecified.
5. total_fees_itemised is the fee total rounded to cents, expected_credit is the amount collected less that total, and at_par_discrepancy is the amount credited less expected_credit, each rounded to cents.
6. at_par is true exactly when at_par_discrepancy is at most 0.01 in either direction.
7. Each rail is listed with its name, whether that name is ach, rtgs, cbdc, card or other, its settlement reference, finality basis and settled state.
8. single_settlement_status shows single settlement when exactly one rail has settled, double-count risk when more than one has, and unresolved otherwise.
9. reconciled is true exactly when the exceptions list is empty.
10. exceptions records missing references and fields, an unknown payer class, an empty revenue table, unresolved attribution, zero amounts, a credit above or short of expected beyond the tolerance, and the rail problems.
