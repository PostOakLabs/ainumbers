# Proven properties

Missing data can produce a good result. A missing or unreadable group notional counts as zero, so the group shows as out of scope. A missing or unreadable margin estimate counts as zero, so that counterparty is not above the threshold and no gap is listed for it. An empty counterparty list gives no gaps.

A figure above about 1e306 is shown as Infinity, which the proof does not cover. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are counterparties.estimated_im_eur, aana_group_eur. In the comparison run 541 of 6000 distinct inputs differed, all explained by rounding. Example: a group notional of 1.005 is shown as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. The group is in scope when the notional is above 8,000,000,000, and a counterparty is over the threshold when the group is in scope and its margin estimate is above 50,000,000.
2. Each counterparty row: identifier, rounded margin estimate, documentation status, custodian flag and grade.
3. The counterparty count, the number over the threshold, the overall grade and the remediation list.
4. The shown notional and the two thresholds.
