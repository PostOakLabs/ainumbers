# Proven properties

Known limit: the tool checks that the required inputs are present, not that they have the right type, and it does not check that each constituent has a security_id.

The properties state what each output is, in terms of rules written in the same model.

1. The first missing required input.
2. The index identifier, date and criteria reference as given, or null. The constituents, reduced to security_id, name, sector and country, with missing ones as null. The constituent count, and the universe size when it is a finite number, null otherwise.
3. The fixed statements of what is not proven, the fence text and the regulatory framework text.
