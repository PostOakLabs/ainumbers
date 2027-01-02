# Proven properties

This tool reconciles a bank statement from the figures the caller supplies. It does not check that the statement is genuine or complete, or that the required figures were supplied.

Rounding note: the tool rounds with binary numbers, and an amount with more than two decimal places (some currencies use three) can be rounded down by the tool where exact arithmetic rounds up, which can change the balance result. Example: opening balance 0, one credit of 1.005 and closing balance 1.01 give a credit sum of 1 and FAILED_BALANCE in the tool, while exact arithmetic gives 1.01 and the balance passes. Testing found differences only for amounts with more than two decimals or totals of ten trillion or more.

The properties state that an output equals a rule written in the same model.

1. The opening and closing balances are the supplied numbers.
2. The credit and debit sums are the running totals, rounded to two decimals at each step, of the entries marked as credit and debit.
3. The calculated closing balance is opening plus credits less debits rounded to two decimals, the variance is the closing balance less that figure rounded to two decimals, and the balance passes exactly when the variance is between -0.005 and 0.005.
4. The total, structured and unstructured counts count the entries, and the match rate is the structured share in percent rounded to two decimals, or 100 with no entries.
5. The status is failed balance when the balance does not pass, otherwise clean from a match rate of 90, partial match from 70 and low match rate below that.
6. The day count convention is the supplied one when it is one of the three accepted and ACT/360 otherwise.
7. Every entry falls in a listed bucket, bucket names do not repeat, and each bucket count and amount is the count and total of its entries.
