# Proven properties

Partial proof.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

Known limit of the tool: it points users to bulletin section numbers that do not exist in the NAIC AI bulletin and presents its own six scoring areas as if NAIC defined them. The wrong references do not change the readiness score.

This is technical documentation, not legal advice.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. A score written as text very close to a half can therefore differ: with governance_score '1.4999999999999999999', audit_score 0 and the other four scores 3, the tool scores the first as 2 and reports GREEN, while the model scores it 1 and reports YELLOW.

The properties state that an output equals a rule written in the same model.

1. Each of the six scores is the supplied value read as a number, rounded to a whole number and held between 0 and 3, or 0 when it is not a finite number; its status is NOT_STARTED, PLANNING, PARTIAL or IMPLEMENTED.
2. total_score is the sum of the six scores and max_score is 18.
3. readiness_pct is the total as a percentage of 18, rounded to a whole number.
4. The tier is GREEN from 78 percent, YELLOW from 44 percent and otherwise RED, labelled EXAM_READY, IN_PROGRESS or SIGNIFICANT_GAPS.
5. gaps lists, in order, each dimension that scores below 2.
6. do_now names an action for governance, data governance and audit when each scores below 2, adds a counsel action below 44 percent, and gives one documentation action when none of these apply.
7. The adopted states note, the exam pilot note, the regulatory basis and the two table fields are the tool's fixed texts.
