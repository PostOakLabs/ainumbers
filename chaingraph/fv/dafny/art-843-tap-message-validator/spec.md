# Proven properties

Partial proof.

Not covered: warnings, messages[].unexpected_fields, messages[].name_hash_checks and compliance_flags. Inputs above 1,024 values in total are outside the proof. The text-pattern, date and sort-order checks are supplied by the test harness and are not proved. A message that passes is not proof that the sender, recipient or payment is genuine or permitted.

It does not cover these output fields: messages.name_hash_checks, messages.unexpected_fields, warnings.

Most of its properties state that an output equals a rule written in the same model.

1. Given the text-pattern, date and sort-order checks supplied by the harness, the message validation results and the covered fields follow the stated rules.
