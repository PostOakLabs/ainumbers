# Proven properties

This tool marks metadata invalid when only the list of supported scopes is missing, although the rules do not require that list.

The properties state that an output equals a rule written in the same model.

1. The resource check, the number of authorization servers and scopes, and the bearer method check.
2. The model sets the `metadata_valid` flag when its four checks pass and the missing list is empty; this is not an authorization or protocol conformance decision.
