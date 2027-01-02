# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when there is no input object, or a mapping input cannot be read or converted.
2. The function name, mapping profile, profile version and message type follow the input or their defaults.
3. The arguments, bindings, unmapped fields, conversions and warnings are those of applying the binding rule to each ABI input in order.
4. The mapping is ok exactly when there is at least one ABI input and none is unmapped.
5. The draft profile is always marked as pinned.
6. [independent] There is exactly one argument for each ABI input.
7. [independent] An ok mapping never comes with a warning or an unmapped field.
