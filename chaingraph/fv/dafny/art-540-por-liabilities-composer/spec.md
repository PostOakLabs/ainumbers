# Proven properties

Partial proof.

It does not cover these output fields: formula, not_proven, note, regulatory_framework.

The tool does not check the inclusion proof itself or audit the liabilities figure: it takes inclusion_verified and the reported total as given.

Halfway rounding follows the stored computer value: for computed_root.sum 1.00185 and reported_total_liabilities_musd 1 the ratio is 1.0018, where decimal arithmetic would give 1.0019.

The properties state that an output equals a rule written in the same model.

1. por_input_supplied records whether a proof of reserves input was supplied.
2. Without that input, inclusion_verified is false and computed_root_sum is 0; with it, both take the supplied values.
3. The reported liabilities figure is empty unless a number above zero is supplied; then reported_total_liabilities_musd is that number.
4. The reserve to liability ratio is empty exactly when the reported liabilities figure is empty.
5. Otherwise the ratio is computed_root_sum divided by reported liabilities, rounded to four decimal places in floating-point arithmetic.
6. composite_determination is "LIABILITIES_INPUT_MISSING", "INCLUSION_FAILED", "LIABILITIES_UNDERCOVERED" or "INCLUSION_AND_LIABILITIES_CONSISTENT".
7. With no ratio it is "LIABILITIES_INPUT_MISSING"; otherwise, if inclusion is not verified, it is "INCLUSION_FAILED".
8. With inclusion verified, it is "LIABILITIES_UNDERCOVERED" when the unrounded ratio is below 1, and "INCLUSION_AND_LIABILITIES_CONSISTENT" at 1 or above.
9. attestation_source is returned as supplied, and attestation_null is true exactly when it is empty.
