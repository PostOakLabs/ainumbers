# Proven properties

Partial proof.

Known difference in the tool: if you set the allowed error or the allowed share of bad periods to zero, the check quietly uses 10% and 20% instead and can still show a pass; a missing or unreadable predicted or actual value is treated as zero. The mean error can also differ in the last cent: 6.16 in the tool against 6.17 in the proof. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. It does not check that the predicted or actual values are true or that a model is fit for use. The test harness, not the proof, converts inputs as JavaScript would.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each period's error and breach mark, the breach periods, the mean and worst error, the breach rate and the outcome status follow the stated rules.
2. A limit of zero is replaced by 10 percent or 20 percent, as the tool does.
