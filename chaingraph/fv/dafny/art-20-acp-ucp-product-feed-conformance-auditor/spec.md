# Proven properties

Partial proof.

It covers only inputs where the payload is an object or list, not JSON text, and the payload type is not a list, an object or the name of a built-in object member.

Most of its properties state that an output equals a rule written in the same model.

The driver takes the payload from the payload field, or the whole input when that field is absent; this choice is made outside the model.

This is technical documentation, not legal advice. The tool checks that listed fields are present and have the expected kind of value, not that the values are correct.

The properties state that an output equals a rule written in the same model.

1. The payload type is product and the audit target is both when they are absent or null, and both are returned.
2. A protocol score is produced exactly when the audit target names that protocol or is both; it is three quarters of the rounded percentage of required fields that pass plus one quarter of the rounded percentage of other fields that pass, rounded to a whole number.
3. critical_gaps counts the absent required fields of the audited protocols.
4. warnings counts fields present with the wrong kind of value and, in strict mode, absent optional fields, over the audited protocols.
5. Each missing list names, in field list order, the absent required fields of that protocol.
6. The verdict is non_conformant when there is a critical gap, otherwise conformant_with_warnings when there is a warning, otherwise conformant.
