# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when a value it has to read cannot be turned into text.
2. Identifiers and roles are the trimmed text of the values given.
3. An artifact is listed when it has both a tool id and an execution hash, otherwise it is listed as malformed with a reason.
4. An exception is listed when it has an item id, and is undisposed when it has no disposition.
5. The partner gate status is fixed at review required.
6. [independent] The artifact and exception counts equal the lengths of their lists.
7. [independent] Disposed plus undisposed exceptions equal the exception count.
8. [independent] Listed plus malformed artifacts equal the number of artifacts given.
9. [independent] Every listed artifact has both values.
