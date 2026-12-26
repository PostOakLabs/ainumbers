# Proven properties

Partial proof.

Faults in the tool, kept by the proof: a mistyped per_risk_basis or aggregate_basis silently measures every figure as 0, so no breach is raised although the aggregate is reported as assessed; a policy_ref of "constructor" makes the tool throw; aggregate_basis "line_count" uses the number of lines as if it were money. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Amounts near or above 9,000,000,000,000,000 minor units can differ in the last digits (for example a recomputed display of 90071992548409.92 in the tool and 90071992548409.91 in the proof).

It does not cover these output fields: basis, comparison_basis, no_standard_claim, note, pii_note, rationale, recompute_only_note.

The explanation texts called detail inside the result lists are supplied by the test harness, copied from the tool. The model does not produce them and they are not proved.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each row is assigned to one currency, and the totals, per-risk and aggregate limit breaches, duplicates, out-of-scope lines and the comparison with asserted totals follow the stated rules.
