# Proven properties

Missing data can produce a pass. A p-value that is missing or unreadable counts as not significant, and a missing or unreadable effect size or premium figure counts as zero, so the result can be PASS. If both the p-value and the effect size are left out, the tool returns EMPTY_INPUT with no bias detected even when a premium figure above the limit is supplied. A figure above about 1e306 is shown as Infinity, which the proof does not cover.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are marginal_effect_pct, premium_per_1000_above_avg_pct. In the comparison run 160 of 6000 distinct inputs differed, all explained by rounding. Example: an effect size of 1.005 is shown as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. The significance, effect-size and premium flags at their limits (p below 0.05, size at least 5).
2. Bias is detected when significance and effect size both hold, or the premium flag holds; the result text and remediation flag follow it.
3. The shown p-value, effect size and premium figure, rounded, and the three thresholds.
4. The action list, the test context, the model type text and the attestation year.
