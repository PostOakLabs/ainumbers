# Proven properties

Partial proof.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

This proof does not check any token, grant or endpoint. The tool does not contact the revocation endpoint (it only checks that the text starts with http:// or https://), does not check what a scope permits and does not read a real token. audit_pass is computed only from the values supplied.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When max_token_age_s is a fraction and the token age equals it exactly, the tool can report rotation overdue (rotation_ok and audit_pass false) where the proved rule passes: with token_created_unix 1700046694.474, now_unix 1700046694.674 and max_token_age_s 0.2 the tool reads an age just above 0.2. token_age_s can also differ in its last digits.

At extreme sizes the tool can pass where the proved rule fails: with token_created_unix 1e308, now_unix 7 and max_token_age_s -1e308 the tool reports rotation_ok true and the model false.

A tool name that is not text is copied back into ungated_tools by the test harness, not by the model.

The properties state that an output equals a rule written in the same model.

1. token_age_s is now_unix minus token_created_unix when both are finite numbers, and null otherwise.
2. revocable is true exactly when revocation_endpoint is text that starts with http:// or https://.
3. ungated_tools lists, in order, each grant that has no non-empty scopes list, by its tool name, or by a # position marker when there is no name.
4. scopes_ok is true exactly when there is at least one grant and ungated_tools is empty.
5. rotation_ok is false only when the age exceeds max_token_age_s (3600 when not supplied) and no next token is present; with no age, or a limit that is not a number, rotation is not due.
6. audit_pass is true exactly when scopes_ok, revocable and rotation_ok are all true.
