# Proven properties

Partial proof.

It covers only inputs where corporate_action_type, record_date and reference_id are plain ASCII text (apart from surrounding spaces), absent or not text.

The tool can show a cash entitlement one cent different from the proved result, because ordinary computer arithmetic rounds. Example: 1 share at a rate of 10.075 gives 10.07 in the tool and 10.08 in the proved result. The field affected is cash_entitlement.

What is not checked: who holds the position or whether it was held on the record date, eligibility, withholding tax, where the rate comes from, and whether the record date is a real calendar date (2026-13-45 is accepted).

Known limit: a position quantity sent as null counts as 0, and the entitlement is computed with no missing-quantity error.

The properties state that an output equals a rule written in the same model.

1. Text inputs are trimmed of surrounding spaces and count as empty when not text; the action type is read in capital letters.
2. violations lists, in this order, the errors for the action type, position quantity, ratio or rate and record date, each with its fixed code and message.
3. The action type is an error when it is not DVCA, DVSE, RHDI, SPLF or SPLR.
4. The position quantity is an error when it is not a finite number or is below 0; the ratio or rate is an error when it is not a finite number or is not above 0.
5. The record date is an error when empty, or not ten characters in the form of four digits, a hyphen, two digits, a hyphen and two digits.
6. error_count is the number of errors, and entitlement_computed is true exactly when there are none.
7. corporate_action_type is the action type when it is valid, else UNKNOWN.
8. entitlement_mode is CASH for DVCA and SHARES for the other types, and empty when nothing is computed.
9. cash_entitlement is quantity times rate, rounded half up to the cent, only for a computed DVCA.
10. For a computed share action, whole_shares is quantity times ratio rounded down and fractional_shares is the rest rounded half up to two decimals.
11. fractional_shares_present is true exactly when fractional_shares is above 0.
12. reference_id is the trimmed reference when not empty.
13. The mandate basis, guidance, privacy and advice notes, table version and table source are fixed texts.
