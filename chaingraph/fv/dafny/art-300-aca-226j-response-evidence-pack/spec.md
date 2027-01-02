# Proven properties

Partial proof.

It checks no attestation, signature or identity, contacts no agency and makes no payment. It is not tax or legal advice.

Most of its properties state that an output equals a rule written in the same model.

This tool assembles a response evidence pack from the figures and results the caller supplies.

The properties state that an output equals a rule written in the same model.

1. letter_date is the supplied letter date when it is a string, and empty otherwise.
2. The response window is always 30 days, with a fixed source note that marks it as a draft figure.
3. response_deadline is the letter date plus 30 days, and is empty whenever any error is reported.
4. recomputed_exposure_annual is empty on error; otherwise it is the ESRP result's controlling_exposure_annual, or 0 if that is not a finite number.
5. irs_asserted_esrp_annual is the supplied figure when it is a finite number, and empty otherwise.
6. exposure_delta is the recomputed exposure minus the asserted figure, computed in double-precision arithmetic, and is empty on error.
7. disputed_employee_count is the length of the disputed employee list, or 0 when no list is supplied.
8. Attestation is "closed" only when name, title and timestamp are all non-blank strings, and "pending_named_human_closure" otherwise; the trimmed values are returned.
9. The error is "missing_or_malformed_letter_date" when the letter date is absent or not a usable year-month-day date.
10. Otherwise it is "missing_irs_asserted_esrp_annual" when the asserted figure is not a finite number.
11. Otherwise it is "missing_upstream_affordability_or_esrp_result" when either upstream result is not an object, and empty when none applies.
