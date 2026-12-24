# Proven properties

A break that was seen before but has no first-seen date is aged from the evaluation date, so its age shows as 0 days. An escalation period given as null counts as 0 days, not as missing. Missing data can give a calm result. With no current break set the tool reports no breaks. A break without a text break_key is dropped without a message. Without a readable evaluation date no age is worked out and nothing is marked breached, and without an escalation period there is no escalation clock at all.

The properties state that an output equals a rule written in the same model.

1. The list of current breaks equals the rule written in the model: one entry for each current break that has a text break_key, in input order, with its status, first-seen date, age, ageing bucket, recurrence count and escalation clock.
2. The list of newly closed breaks is one entry for each prior break key that is not in the current set, with its identifiers and first-seen date.
3. No newly closed key appears in the current set, and a newly opened break has recurrence count 1.
4. The total, newly opened, persisting and newly closed counts are the counts of those lists, and the total is the newly opened plus the persisting.
5. The escalation-breached count is the number of current breaks whose deadline has passed at the evaluation date, and it is never above the total.
6. A negative escalation period is reported as outside the model.
7. The evaluation date is the declared text or none, the note is fixed text, and the model never stops with an error.

Not covered: date text in forms the model does not read, and escalation days, bucket day limits or recurrence counts that are not whole numbers of at most six digits, or are negative for escalation days.
