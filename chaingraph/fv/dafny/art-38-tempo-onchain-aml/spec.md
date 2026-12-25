# Proven properties

Known limit of the tool: it is not a sanctions or AML screening. It compares party names with a short built-in test list and applies its own simple rules, so a PASS does not clear a transfer or a batch. Check the total before relying on a batch result, and use a real screening and Travel Rule process. This is technical documentation, not legal advice.

The tool cites no legal provision for its thresholds or flags. A batch of inputs that the tool cannot process stops it with an error.

The properties state that an output equals a rule written in the same model.

1. The total is the number of transfers in the list the tool reads, and there is one result for each of them.
2. The escalate, flag and pass counts are the numbers of transfers with a name hit, with no hit but at least one flag, and with neither.
3. The three counts are not negative, none is larger than the total, and they add up to the total.
4. The batch verdict is ESCALATE when the escalate count is above zero, otherwise FLAG when the flag count is above zero, otherwise PASS.
5. Each threshold is the supplied value as the tool converts it to a number, with the defaults 3000 for the Travel Rule and 5000 for suspicious activity reporting.
6. Each result carries the transfer's tx_ref, or null when there is none.
7. Each result's amount is the transfer's amount_usd as the tool converts it to a number.
8. A result's hit field is true exactly when the originator or beneficiary name, as the tool normalises it, contains one of the three test entries built into the tool.
9. The Travel Rule status is NOT_REQUIRED below the Travel Rule threshold; otherwise it is INCOMPLETE when any of the two party names or two provider fields is missing or blank, and COMPLETE when none is.
10. The flags are, in order: TRAVEL_RULE_INCOMPLETE when the status is INCOMPLETE; STRUCTURING_INDICATOR for an amount from 9000 up to but not including 10000; UNUSUAL_TRANSACTION when there is no memo and the amount is 5000 or more; MISSING_IDENTITY when either party name is blank or one of the tool's unknown markers; EDD_NO_MEMO when mode is edd and there is no memo.
11. The suspicious activity field is SAR_REQUIRED on a name hit, otherwise SAR_RECOMMENDED when the amount reaches the reporting threshold and the flags include STRUCTURING_INDICATOR or MISSING_IDENTITY, otherwise NOT_REQUIRED.
12. A result's verdict is ESCALATE on a name hit, otherwise FLAG when it has at least one flag, otherwise PASS.
