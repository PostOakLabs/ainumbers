# Proven properties

Partial proof.

The tool errs on the strict side at the rate limit: when covered taxes are exactly 16 or 17 percent of profit (the FY2025 and FY2026 rates), it can fail the simplified rate test where exact arithmetic passes it. For example, profit_before_tax_eur 1543790 with simplified_covered_taxes 262444.3 and fiscal_year 2026 fails in the tool and passes exactly. When this happens, safe_harbour_met, deemed_zero_topup and passing_test_ids can change.

In testing with amounts in cents up to about 30 trillion EUR it never passed a case that exact arithmetic fails.

It does not cover these output fields: passing_test_ids, tests.inputs, tests.reasoning, tests.test_id.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. fiscal_year is returned as supplied.
2. The de minimis test passes only when revenue is below the revenue threshold and profit is below the profit threshold, each reported separately.
3. nonpositive_profit is true when profit is zero or less.
4. A simplified effective tax rate is defined only when profit is above zero and a rate is supplied; it is then taxes divided by profit, and otherwise 0.
5. The simplified rate test passes when profit is zero or less; otherwise it fails without a supplied rate, and passes when taxes divided by profit is at or above that rate.
6. The routine profits test passes when profit is at or below sbie.
7. safe_harbour_met is true exactly when the de minimis, simplified rate or routine profits test passes.
8. deemed_zero_topup is always the same as safe_harbour_met.
9. passing_test_count is how many of the three tests pass, so it is between 0 and 3.
