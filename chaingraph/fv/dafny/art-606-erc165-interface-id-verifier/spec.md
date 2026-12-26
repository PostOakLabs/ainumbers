# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The proof's test harness turns each signature into bytes and takes the first four bytes of the hash. All white space is removed before hashing, type aliases are not rewritten and repeated entries cancel each other, so give bare canonical types, each signature once. The tool throws an error on some inputs.

It does not cover these output fields: not_proven, scope_note.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each entry is accepted or listed as malformed, each accepted signature gets the selector of its text with white space removed, the interface id is the XOR of those selectors, repeated entries are listed, and the claim check, the overall verdict, the known-standard name and the flags follow the stated rules.
