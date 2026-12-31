# Proven properties

The proof uses exact arithmetic and the tool uses ordinary computer arithmetic, so on the tested inputs the money fields differed by at most 0.01 and pct_of_invoice by at most 0.0001. No tested input changed any text field.

The properties state that an output equals a rule written in the same model.

1. The country codes, the echoed rates and the rounded amounts for foreign exchange, method, tax, document and reconciliation costs.
2. The total cost and the cost as a percentage of the invoice (zero when the invoice is not positive).
3. The fixed basis and disambiguation texts.
