# Proven properties

Partial proof.

Known difference: the tool can silently turn a formatted amount into zero, and the model follows the tool; check amounts against the original records. It does not check the agreement terms, and judgment_required, rationale, the fund and date identifiers and the fixed scope texts are left out. Of 9000 compared inputs, 25, all with a decimal-places setting below 0, differ because the model gives no answer there; settings outside 0 to 6 are outside the model. On a further 31 inputs the tool throws an error and the model answers that the input is outside it. The proof's test harness turns the period days and year days into numbers and picks the default year length.

It does not cover these output fields: agreement_ref, as_of, fence, fund_id, judgment_required, not_proven, period_end, period_start, rationale, terms_version.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The management fee is the fee base times the rate times days over year days, using fixed-point arithmetic with 8 decimal places, only when the gate conditions hold.
2. The performance fee follows the stated hurdle, high-water-mark and carry rules, and is booked as payable or accrued by the realisation trigger.
