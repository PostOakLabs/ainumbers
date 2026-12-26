# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are per_record[].within_tolerance, recomputed_value, abs_diff, rel_diff, aggregate.count_out_of_tolerance, max_abs_diff, mean_abs_diff, verdict and failing_segments. The draft run compared 6,003 inputs, found 45 that differ and explained each as rounding with a script. Example: intercept 0.1 plus 1 times 0.2 against a reported 0.3 with an absolute tolerance just under the double error: the tool finds the record outside the tolerance and the exact sum is within it.

It covers only inputs the driver can pass to the model.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The model is not replicable when the transform is not linear or logistic, or a needed part is missing, and then no per record results are given.
2. Otherwise each record gets a recomputed value, its differences from the reported value and whether it is within tolerance.
3. The verdict is replicated exactly when every record is within tolerance, and the totals and failing segments follow the model.
