# Proven properties

Warning: check that every activity is declared before relying on a result that lists no licence.

The properties state what each output is, in terms of rules written in the same model.

1. Refusal on an unknown profile or a missing activity object, with the refusal reason and warning, and empty result lists.
2. The regime status for a known profile, and that, for a known profile with an activity object, rejected inputs are listed exactly when a named activity value is present, not null and not a boolean.
3. Which licence classes are listed for the declared activities, and which classes are marked suppressed by an exclusion.
4. Which exclusions are considered and which are applied, which conflicts are reported, the transition note, and which warnings appear.
