# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. The actions are all entries of all action assertions, in order.
3. The source types are those of the actions, in order of first appearance.
4. The unrecognised types are the source types outside the known list.
5. The training opt out is the boolean of the first training assertion, otherwise not asserted.
6. The note is fixed.
7. [independent] No source type is listed twice.
8. [independent] Every unrecognised type is a listed type and not a known one.
9. [independent] There are never more source types than actions, nor more unrecognised types than source types.
10. [independent] The opt out answer is a boolean or not asserted.
