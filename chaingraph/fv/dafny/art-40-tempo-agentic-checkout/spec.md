# Proven properties

Warning: the tool does not check payment values and fills in missing fields with defaults. Check every payment field before use.

An unknown protocol does not always fall back to Manual ISO 20022 as the tool says.

The properties state that an output equals a rule written in the same model.

1. The checked outputs follow from the input by the rules written in the model.
2. A text or list memo never exceeds 32 characters or entries.
3. Both generated addresses have 22 characters and start with 0x.
4. A truncated text memo is the start of the raw reference.
5. A short non-empty text reference is kept unchanged.
6. A numeric or boolean protocol, or an ordinary object, gets the manual binding.
