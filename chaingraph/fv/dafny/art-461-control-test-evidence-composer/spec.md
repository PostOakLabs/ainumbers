# Proven properties

Partial proof.

It covers only inputs that hold no whole number larger than 9007199254740991 in size anywhere.

Most of its properties state that an output equals a rule written in the same model.

The driver turns each identifier and result into text and reads a sample or test result field that is not a list as empty; this is done outside the model.

This is technical documentation, not audit or legal advice. The tool reconciles the sample and results it is given; it does not judge how severe a deficiency is or whether the control is effective in fact.

The properties state that an output equals a rule written in the same model.

1. control_id, population_hash, reporting_period and tester_id are the supplied text with surrounding spaces removed, or null when empty.
2. sample_size counts the sample items that have an identifier, and tested_count counts those that have a result.
3. missing_results lists sample identifiers with no result, and extra_results lists result identifiers that are not in the sample.
4. coverage_complete is true exactly when the sample is not empty and no result is missing.
5. pass_count, fail_count and exception_count count the sample items recorded as pass or fail, read without regard to letter case, with the last record for an identifier deciding; exception_count equals fail_count.
6. exception_rate is the exception count divided by the sample size, or 0 for an empty sample.
7. tolerable_exception_count is the supplied figure rounded down, and 0 when it is not positive or not a finite number.
8. within_tolerance is true exactly when coverage is complete and the exceptions do not exceed the tolerable count.
9. test_conclusion is incomplete without full coverage, otherwise operating_effectively within tolerance and exception_noted above it.
10. deficiency is null when there are no exceptions, and otherwise lists them with classification pending and no reason code.
11. tester_role, gate_status and the severity note are the tool's fixed texts.
