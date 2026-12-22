# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. The network and reason code are echoed when they are text, otherwise empty.
3. Each of the three evidence elements is present, missing or unbound according to its digest and the transaction it is bound to.
4. The prior transaction test passes with at least two matching prior transactions, fails with a shorter match, and does not apply without any.
5. The result is ready exactly when all three elements are present and the prior transaction test does not fail.
6. The missing elements list names each element that is not satisfied.
7. The evidence is insufficient exactly when all three elements are missing.
8. The fixed note that this is not a prediction of winning is always returned.
9. [independent] Exactly three evidence elements are always reported.
10. [independent] A ready result never comes with a missing element.
