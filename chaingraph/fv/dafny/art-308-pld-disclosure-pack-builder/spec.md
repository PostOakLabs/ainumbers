# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when there is at least one receipt and a window end that is set cannot be turned into text.
2. The product reference and alleged defect are echoed when given as text, and are null otherwise.
3. The disputed window is echoed when given as an object or list, and otherwise has a null start and end.
4. The trace digest counts and lists the non-empty text receipt hashes in sorted order, and is null when there are none.
5. The replay instruction is the fixed sentence filled from the receipt count, product and window, and is null with no receipts.
6. Each rebuttal trigger lists the hashes of the receipts that name it, in the order given.
7. There is a gap exactly when there are no receipts, and evidence is insufficient exactly then.
8. The anchor is echoed when set and is null otherwise.
9. [independent] With a gap the trace digest and replay instruction are null.
10. [independent] With a gap both rebuttal lists are empty.
11. [independent] Neither rebuttal list is longer than the receipt list.
