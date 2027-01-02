# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Reading numbers and dates and the power function are taken as given. composite can differ by 0.000001. Receipts are merged on issuer_id and receipt_hash joined with ::, so two different receipts can be merged; a later invalid duplicate replaces a valid one; a future-dated receipt weighs more than a current one; an empty score counts as 0. The tool throws an error on some inputs.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. When the tool does not throw, self-issued receipts are counted, kept receipts have distinct keys and come from the in-scope receipts of others, the weights and clamped scores follow the stated rules, each dimension and the composite are within 0.000001 of the stated weighted means, the empty case gives zeros, and the flags follow the stated rules.
