# Proven properties

Partial proof.

When the cushion falls exactly on half a cent, the tool's computer arithmetic can round it down, so the cushion is one cent lower than in the model. A one-cent shortage can then be reported as balanced, or a balanced account as a one-cent surplus. Example: starting balance 1.30, no payments, disbursements of 0.38, 0.38 and 0.40 and a cushion fraction of 0.125 give balanced in the tool and a shortage of 0.01 in the model.

Near half a cent the tool can also round the cushion up, one cent higher than in the model. A balanced account can then be reported as a one-cent shortage, or a one-cent surplus as balanced. The new_monthly_escrow_payment and monthly spread amounts can also differ by one cent when they fall on half a cent.

It covers only inputs where the starting balance, monthly payment and disbursements are in whole cents. With fractions of a cent, the tool and the model can differ by more than one cent.

Known limit: the calculator can label a projected negative balance a deficiency even when today's balance is positive, and it uses the entered current payment for its projection.

The properties state that an output equals a rule written in the same model.

1. There are thirteen trial balances: the starting balance rounded to cents, then each month the previous balance plus the payment minus that month's disbursement, rounded to cents.
2. The low point is the smallest of the twelve monthly balances, reported with the first month that reaches it.
3. total_annual_disbursements is the sum of the twelve disbursements, rounded to cents.
4. The cushion fraction is the supplied one, or one sixth when none is given; it is capped at one sixth and is not below 0.
5. cushion_target is the cushion fraction times total annual disbursements, rounded to cents, and spread_vs_target is the low point minus that target.
6. The status is deficiency when the low point is below 0, otherwise shortage when the spread is below 0, surplus when it is above 0, and balanced otherwise.
7. The deficiency, shortage and surplus amounts follow the status and are never negative.
8. The monthly deficiency amount is the deficiency divided by 24 and the monthly shortage amount is the shortage divided by 12, rounded to cents.
9. A shortage spread is required when the status is shortage and the shortage is at least the monthly payment; a surplus refund is required when the surplus is at least 50.
10. new_monthly_escrow_payment is total annual disbursements divided by 12, rounded to cents.
11. The starting balance and monthly payment are returned rounded to cents, and the regulatory basis and note are fixed texts.
