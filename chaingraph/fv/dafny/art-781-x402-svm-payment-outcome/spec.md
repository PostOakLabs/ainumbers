# Proven properties

Partial proof.

Not covered: signature_checks, instruction_summary, note, detail, domain_errors, and each verdict's question, readings and evidence text. The test harness supplies SHA-256, the curve check and Ed25519; all are taken as given, not proved. It does not check that a transaction was sent, settled or final, and it is not a payment control.

It does not cover these output fields: detail, domain_errors, instruction_summary, note, signature_checks, verdicts.evidence, verdicts.question, verdicts.reference_reading, verdicts.spec_reading.

Most of its properties state that an output equals a rule written in the same model.

1. Each clause's verdict, the clause counts, the matched transfers, the net received and the echoed requirements follow the stated rules, given the supplied hash and curve functions. The clause names, their order and leaving out the signature clause when no signatures are supplied are tested, not proved.
