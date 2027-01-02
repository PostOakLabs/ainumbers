# Proven properties

The tool classifies the two values the caller supplies. It does not read any chain, so it does not show that a contract holds those values.

The hash function is the tool's own, passed to the model unchanged. The hash itself is not proved.

The properties state that an output equals a rule written in the same model.

1. The four known slot values are each derived from the hash of their label.
2. The declared slot and storage value are the supplied 32-byte values in one standard written form, and are empty when not well formed.
3. When either value is missing or malformed the result is indeterminate, with a single finding saying why.
4. Otherwise the matched role is the first of implementation, admin, beacon and rollback whose slot equals the declared slot.
5. An address is taken from the storage value only when its first 24 digits are zero and the word is not all zeros, and its checksummed form follows the hash.
6. The overall result, the two findings and the summary line follow from the role and the shape of the storage value.
7. The list of things not proven and the scope note are fixed.
