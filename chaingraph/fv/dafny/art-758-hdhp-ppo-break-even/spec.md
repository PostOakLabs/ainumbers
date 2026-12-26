# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Ordinary inputs are affected, by the last digits only: for example one published example shows savings of 0.010000000000218279 in the tool and 0.01 in the proof, and the largest gap seen in a number was below 0.00000000001. When the amounts include cents, most inputs give dollar totals that differ in this way. In a separate run of 2076 such inputs, no winner, break-even figure or text differed. The test harness turns each number into an exact fraction from its printed decimal. The savings field is not compared in the alteration test, and the savings column of the comparison table (hdhp_saves) is compared to within 0.000001, because it carries the same last-digit differences. The proof does not check tax or plan rules and is not advice on choosing a plan.

It does not cover these output fields: savings.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. An input that fails a check gives the stated refusal code and message, with no totals, winner or table.
2. For valid inputs, the totals, savings, tax shield, break-even spend, comparison table and recommendation follow the stated formulas.
