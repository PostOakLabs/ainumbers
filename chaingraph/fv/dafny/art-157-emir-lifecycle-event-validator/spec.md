# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when there is no input, the prior state cannot be turned into text, or it names a property every object inherits.
2. The action type and prior state are echoed, as null when absent.
3. An action is legal exactly when it is in the list for the prior state.
4. Each of the prior states none, open and terminated has its fixed list of allowed actions, and any other state has none.
5. [independent] An action is legal exactly when the echoed action is in the echoed allowed list.
6. [independent] Nothing is legal when nothing is allowed.
7. [independent] No state allows more than five actions.
