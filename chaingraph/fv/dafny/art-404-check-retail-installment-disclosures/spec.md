# Proven properties

Partial proof.

It covers only inputs where no amount, tolerance or markup is text, a list or an object, the payment count is not a list or object, any source or digest is text, and inputs and dealer_participation are not null.

This tool compares disclosed retail installment figures with figures recomputed from the inputs the caller supplies. It is not a legal compliance determination and does not check that a schedule digest matches any schedule.

The properties state that an output equals a rule written in the same model.

1. The amount financed, principal, interest, total of payments and finance charge are their formulas in whole cents.
2. Each of the three tie-outs is given exactly when a disclosed figure is supplied, and is within tolerance exactly when its difference in cents does not exceed the tolerance.
3. The result is compliant exactly when every given tie-out is within tolerance and the digest has the sha256 prefix.
4. The source, digest, markup, reserve, payment count and note fields are read from the inputs as the model states, and the note texts are fixed.
