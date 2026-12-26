# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. Lower-casing is also supplied by the proof's test harness. Nested values are not compared by their contents, so do not rely on a match for them. agent_id is trimmed and hex case is ignored, and a malformed address is dropped without a finding. The tool throws an error on some inputs.

It does not cover these output fields: agent_id_handling, not_proven, scope_note.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The input is refused with the listed reasons or the tool throws when stated; otherwise the field names of both entries are listed once each in order, each field is compared by the stated matching rules, and the address checksum findings, the verdicts and the flags follow the stated rules.
