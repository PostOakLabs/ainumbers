# Proven properties

Partial proof.

For missing or wrong-type values the model can give a different answer from the tool. In testing 725 of 6000 compared inputs differed, each with a missing or wrong-type value, and only in ppaet_status or assets_in_scope.

Most of its properties state that an output equals a rule written in the same model.

Known limit of the tool: it gives its top grade, A, when three of its four arrangements are fully in place and the fourth only partly, because the score is rounded up to the threshold; the partial one still appears in gaps.

assets_in_scope is not covered: the driver counts the asset_scope entries outside the model. The driver also turns any supplied arrangement value into text.

This is technical documentation, not legal or regulatory advice. The assessment reads declared statuses only.

The properties state that an output equals a rule written in the same model.

1. ppaet_status is the supplied ppaet_arrangements value, or none when none is supplied.
2. The PPAET score is 100 for in-place, 50 for partial and 0 otherwise.
3. The STOR score is 100 when stor_templates is ready, 50 when partial and 0 otherwise.
4. The insider list score is 100 for maintained, 50 for partial and 0 otherwise.
5. The manipulation detection score is 100 for in-place, 50 for partial and 0 otherwise.
6. composite_pct is the average of the four scores, rounded to a whole number with halves rounded up.
7. The grade is A at 88 or more, B at 72, C at 56, D at 40, and F below 40.
8. stor_ready is true exactly when stor_templates is ready.
9. gaps lists, in order, each of ppaet, stor, insider_list and manipulation whose score is below 75.
10. The regulatory reference note, reference version and decision-support note are fixed texts.
