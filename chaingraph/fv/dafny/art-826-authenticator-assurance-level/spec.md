# Proven properties

Partial proof.

For missing or wrong-type values the model can give a different answer from the tool. In testing 20 of 3068 generated inputs differed, all in achieved_level. A level whose identifier is empty or not text gives an empty achieved level in the model, while the tool returns the identifier as given; where the identifier is missing, the model's achieved level is empty and the tool returns no achieved_level field at all.

It does not prove which lower level is reported as achieved, that a target meeting every criterion is reported as met, or the exact list of unmet criteria.

It covers only plain JSON values.

This rates a declared authenticator set only; it is not evidence that any authentication happened.

The properties state that an output equals a rule written in the same model.

1. The echoed framework, target level, level count, authenticator count, session flag and note.
2. A target reported as met has no undecidable or unmet criterion, at least one authenticator and at least one criterion, and is the achieved level.
3. When the framework or target cannot be used, the warnings are fixed and no criterion is evaluated.
4. The warnings for an insufficient definition, undeclared authenticators and a shortfall.
