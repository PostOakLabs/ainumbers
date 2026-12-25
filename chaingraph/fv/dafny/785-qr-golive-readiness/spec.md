# Proven properties

Partial proof.

No proved property fixes which gates appear in blocking_failures or conditions, the value of score_bp beyond its 0 to 10000 range, the contents of principles_summary, or the refusal reason except for an unknown profile.

For an entry in principles with a missing or unknown status, the model gives a different refusal reason text from the tool. Both refuse.

advisory_note and decision_support_note are fixed text filled by the driver, so they are not covered. The compliance_flags list is not compared.

The properties state that an output equals a rule written in the same model.

1. A refusal gives no verdict, score, phase, next phase or profile, no failures, conditions or principles, and a warn_count of 1.
2. A profile other than "qr_scheme" or "gov_payment_programme" is refused with the reason that the profile must be one of those.
3. An accepted result uses one of those two profiles, reports it only for "gov_payment_programme", and has at least one gate.
4. It reports a phase allowed for the profile and a go_threshold_bp of 9750.
5. The verdict is "NO_GO" exactly when there is a blocking failure, and it then lists no conditions.
6. Without blocking failures it is "GO" when score_bp is at or above 9750, and "GO_WITH_CONDITIONS" otherwise.
7. score_bp lies between 0 and 10000.
8. warn_count is at most 3, and at least 1 when there is a blocking failure.
9. Blocking failures and conditions each number no more than the profile's gates.
10. The principles summary has at most 1000 entries.
11. There is no next phase exactly when the phase is "cross_border" or "full_rollout".
