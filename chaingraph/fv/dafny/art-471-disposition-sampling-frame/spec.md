# Proven properties

Partial proof.

It covers only inputs where the population is at least 1, sample_size is from 1 to the population (all of it when the tolerable rate is at or below the expected rate), rates are 0 to 100, confidence is 90, 95 or 99, and every reviewer name is non-empty, with at least one.

Most of its properties state that an output equals a rule written in the same model.

This tool draws a sample of dispositions for review from the figures the caller supplies. It does not check the population hash against any data and does not show that any review happened.

Rounding note: the tool divides binary numbers where the model divides exactly. Example: with an expected rate of 5 and a tolerable rate of 30 the tool shows an expansion factor of 1.2000000000000002 and the model 1.2. For populations too large for exact whole numbers (seen at 1e21), selected_indices and reviewer_workload can also differ through rounding. Differences are rounding: 16 are only in the last decimal places of the expansion factor, and one, with a population of 1e21, is also in selected_indices and reviewer_workload.

The properties state that an output equals a rule written in the same model.

1. The population size, confidence level and both deviation rates are returned as supplied, as are the population hash and the reviewer roster.
2. When plan_method is "full_census_fallback", the tolerable rate is at or below the expected rate, the sample size equals the population and there is no expansion factor.
3. When plan_method is "poisson_attribute_sampling", sample_size is at least 1.
4. Its expansion factor is then 1 if the expected rate is zero or less, 0 if the tolerable rate is zero or less, and otherwise 1 divided by one minus expected over tolerable.
5. interval is the population size divided by the sample size, rounded down, and is at least 1.
6. start_offset is at least 0 and below interval.
7. At least one index is selected and no more than sample_size.
8. Every selected index is at least 0 and below the population size, and no index is selected twice.
9. The workload has one entry per reviewer on the roster, in roster order.
10. Every index given to a reviewer is one of the selected indices.
