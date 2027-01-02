# Proven properties

The proof covers feature values within the 32-bit integer range only. The tool accepts larger numbers without a warning and can give a wrong decision for them.

The model scored is a synthetic demonstration model. The result is not a regulatory credit decision, and the tool does not check where the feature values came from.

The properties state that an output equals a rule written in the same model.

1. Each of the ten features is turned into a whole number the way the tool does it, with 0 for anything that is not a usable number.
2. For features within the 32-bit range, the accumulator is the fixed bias of -2964619 plus the ten features each multiplied by its fixed weight.
3. The decision is 1 exactly when the accumulator is above 0.
4. The threshold is 0, the feature count 10, the method static-linear and the weight size 8 bits.
