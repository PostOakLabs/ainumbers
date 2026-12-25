# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool composes a summary for a GloBE information return from the figures the caller supplies. It files nothing and is not tax advice.

A conversion step reads the supplied values before the model runs. That step is tested, not proved.

Rounding note: the tool multiplies binary numbers where the model multiplies exactly. Example: a top-up tax of 71.12 at a share of 0.3 gives 21.336000000000002 in the tool and 21.336 in the model.

The properties state that an output equals a rule written in the same model.

1. The group name, fiscal year and schema version are those the model reads from the input.
2. The jurisdiction rows, total top-up tax and the counts of rows with deemed zero and rows not evaluated follow the model's rules.
3. The summary text and flags follow the model's rules, and the result is never marked submittable.
4. The model declines inputs too large for it.
