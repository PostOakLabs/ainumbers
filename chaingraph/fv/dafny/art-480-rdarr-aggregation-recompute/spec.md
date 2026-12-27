# Proven properties

Partial proof.

A large part of the work is done by the test harness and is not proved: it reads amounts and exchange rates from text into fixed-point numbers, applies the defaults, turns node identifiers into tokens, decides which lines net together (netting_key and line_count), rounds the values to the chosen decimal places and formats them, and fills in node labels and parent identifiers, base_currency and the rounding settings. It does not check that any extract, hierarchy or reported figure is real or complete. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given the parsed amounts, rates, node tokens and netting groups, the recomputed figure, the difference, the line counts, the rows and their order, the gross and net totals per group and the fixed fields follow the stated rules.
