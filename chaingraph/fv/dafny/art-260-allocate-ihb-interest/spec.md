# Proven properties

Partial proof.

The tool ignores start and end dates: only the days value is read, and missing days count as 1. It covers at most 512 accounts; more are outside this proof. The computer's rounding is supplied by the test harness and is not proved. The table_source, regulatory_basis, pii_note and not_legal_advice texts and the compliance_flags list are not covered. The balances and rates are taken as declared. This is not tax, transfer pricing or legal advice.

It does not cover these output fields: not_legal_advice, pii_note, regulatory_basis, table_source.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding supplied by the harness, the interest allocations, the totals and the covered fields follow the stated rules.
