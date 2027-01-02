# Proven properties

This proof does not cover the tool's freshness flag. That flag can say FRESHNESS_OK even when the tool has marked the evidence as insufficient. Read the findings, not the flag.

The properties state that an output equals a rule written in the same model.

1. The outputs as_of, stale_controls, cert_expiry, cert_expired, cert_expiring_within_days and insufficient_evidence follow from the inputs by the rules written in the model.
2. [independent] The stale count equals the length of the stale list and never exceeds the number of controls.
3. [independent] Every receipt listed as stale is more than 90 days old.
4. [independent] An expired certificate is never also reported as expiring.
5. [independent] Without an as-of date nothing is reported stale.
