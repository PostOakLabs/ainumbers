# Proven properties

Partial proof.

It covers only inputs where packs is not empty, each pack name is non-empty and unique, no usage list repeats a component, and changed_component is not empty.

Most of its properties state that an output equals a rule written in the same model.

The tool refuses inputs outside those limits, and also names made only of spaces.

This is technical documentation. The map reads only the usage lists the caller declares; it scans no repository.

The properties state that an output equals a rule written in the same model.

1. impact_count is the number of entries in impacted.
2. overall is IMPACT_MAPPED when impact_count is above 0, and NO_IMPACT otherwise.
3. impacted holds the names of exactly the packs whose uses list includes changed_component, in the order of packs.
4. No pack name appears twice in impacted.
5. trace is changed_component followed by a fixed phrase for none, one or two usage lists, and for three or more by a phrase with the count.
