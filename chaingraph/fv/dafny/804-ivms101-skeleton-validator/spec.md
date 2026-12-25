# Proven properties

Partial proof.

This tool checks the shape and code values of a skeleton travel-rule data record. It does not verify any person or identity and is not a compliance determination.

The properties state that an output equals a rule written in the same model.

1. The answer always carries the pinned edition and the list of rules checked, and echoes the declared edition when one is given.
2. The record is reported valid exactly when the violation count is zero, the count equals the number of violations, and each error text is the rule and path of the matching violation.
3. When the declared edition is not the pinned one, the only violation is the edition violation.
4. When the edition is the pinned one and the payload is not an object, the only violation is the payload violation.
