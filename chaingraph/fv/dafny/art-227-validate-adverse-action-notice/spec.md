# Proven properties

Partial proof.

It covers only inputs where no entry of reasons is null.

The properties state that an output equals a rule written in the same model.

1. reason_count is the number of reasons, capped at 8, and reason_count_valid is true when it is from 1 to 4.
2. fcra_required and credit_score_used are true only when the credit score input is the boolean true.
3. When a score was used, fcra_violations counts which of bureau information, right to copy and dispute right are not stated as true; otherwise it is 0.
4. Violations come in order: "REGB_NO_REASONS" if there are none, then one "CFPB_CIRC_2023_03_VAGUE_REASON" per vague reason code.
5. Vague codes are "z_other", "other", "z9", "z099", "z9_other", "unable_to_verify", "no_reason_given" and "insufficient_data", after trimming and lowercasing.
6. Violations follow for a creditor name, action taken or date not marked true, then each missing FCRA item when a score was used.
7. Warnings flag more than four reasons, then each reason whose source is not fico, vantagescore, ecoa_regulatory or proprietary_documented.
8. A reason without its own source takes reason_code_source, or "fico" when that is not supplied.
9. violation_count and warning_count are the lengths of those two lists.
10. The result is indeterminate when required fields are missing or blank and there are no violations.
11. The passing flag is true exactly when the result is not indeterminate and there are no violations.
12. An indeterminate result has verdict "INDETERMINATE" and lists the missing fields; otherwise both are empty.
13. action_taken is the trimmed supplied text, or "denied" for a null, false, zero or empty value; other non-text values give empty text.
14. The score is 0 with no reasons; otherwise it is 3 divided by the violation count plus 3, in ten-thousandths, rounded with halves up.
15. The regulatory basis, table version, table source and privacy note are fixed texts.
