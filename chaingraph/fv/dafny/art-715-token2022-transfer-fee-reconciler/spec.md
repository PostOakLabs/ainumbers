# Proven properties

Partial proof. With a 100 percent transfer fee and a maximum fee of 5,000, the informational minimum pre-fee amount for a zero net is shown as 5,000 instead of zero; when the net amount is zero, read the minimum pre-fee amount as zero. The fee, net amount and reconciliation result are not affected. The proof follows the tool here.

It does not check anything on a blockchain or that a transfer happened; it uses only the values supplied. The compliance_flags list is not covered. The test harness, not the proof, sets withheld_added to the same value as fee, and on a refusal fills in the empty fields and pairs the refusal code with its text.

Most of its properties state that an output equals a rule written in the same model.

1. The refusals, the fee schedule choice, fee, net amount, inverse amount, reconciliation, epoch warning and consumer view follow the stated rules in whole numbers.
