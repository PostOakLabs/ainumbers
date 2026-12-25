# Proven properties

Partial proof.

Rounding note: for cash near 9 quadrillion minor units the tool loses the last digits of ending_cash_minor. Example: 9007199412945254 in the tool is 9007199412945260 in the model.

It does not cover these output fields: domain_errors, refusal_reason, scope_note.

It covers only inputs where cash, revenue and burn are 0 or above, growth_bp is -10000 or above, and horizon is between 1 and 60.

Most of its properties state that an output equals a rule written in the same model.

This tool projects a cash runway from the figures the caller supplies. It is not financial advice and does not check the figures.

The properties state that an output equals a rule written in the same model.

1. In the baseline simulation, month 1 revenue is revenue; each later month revenue is the previous month revenue multiplied by 10000 + growth_bp divided by 10000, rounded to the nearest integer with halves up; cash adds revenue minus burn each month.
2. runway_bp is the runway from the baseline simulation in basis points of a month, or empty when cash never drops below 0 within the horizon.
3. solvent is true exactly when runway_bp is empty.
4. breakeven_month is the first month in the baseline simulation where revenue is at or above burn, or empty when that never happens.
5. ending_cash is the cash at the end of the horizon in the baseline simulation.
6. baseline_meets is true when goal_type is "runway_months" and the runway is empty or at least goal_value months, when "solvent_through_horizon" and the runway is empty, when "breakeven_by_month" and breakeven_month is at or before goal_value, or otherwise when ending_cash is at or above goal_value.
