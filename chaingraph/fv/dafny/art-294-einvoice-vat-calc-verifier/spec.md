# Proven properties

Partial proof.

Warning: the tool can mark a correct invoice as not consistent. When a line's VAT is exactly half a cent, computer rounding can take it down instead of up. For example, net 2.90 at 5% is exactly 0.145: an invoice stating VAT of 0.15 is reported not consistent, because the tool works out 0.14, while one stating 0.14 is reported consistent. The proof uses exact arithmetic and gives 0.15. In one-line invoices with net 0.01 to 200.00 at 5, 7, 10, 19, 20 and 21 percent, stating the exact half-up VAT, 237 of 120,000 were reported not consistent; all were among the 3,600 half-cent cases.

When an asserted amount is text that is not a number, or a VAT category holds unusual characters, the subtotal differences and the consistent mark can differ: the tool can report not consistent where the proof reports consistent. It does not check that the invoice is true or meets any e-invoicing format, and it is not tax advice. The test harness, not the proof, turns the input into the model's values.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Line VAT, the subtotals by category and rate, their differences from the asserted amounts, the tax and grand total differences, the consistent mark and the flags follow the stated rules.
