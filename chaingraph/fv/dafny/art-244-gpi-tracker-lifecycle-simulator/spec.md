# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. The statuses are the trimmed, upper-cased input text, and the description, terminal, settled and rejected values follow the current status.
3. The transition result and its reason follow the fixed transition table.
4. The service-level result and note follow the 24 hour rule.
5. The allowed next statuses, positive hours and amount, issue list and fixed texts follow from the inputs.
6. [independent] A valid transition goes to a status in the allowed list.
7. [independent] A terminal status has no valid transition and no allowed next status.
8. [independent] A breach only arises from accepted-in-settlement moving to credit completed.
9. [independent] A settled payment is terminal.
10. [independent] An invalid transition always has at least one issue.
