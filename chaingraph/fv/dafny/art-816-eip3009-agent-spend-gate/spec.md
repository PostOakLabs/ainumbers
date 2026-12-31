# Proven properties

Partial proof.

The tool checks no signature and no hash. The values are taken as declared and no payment or wallet is checked. It covers only plain ASCII text, up to 512 characters and 32 levels of nesting. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given the supplied values, the spend checks, the decision and the covered fields follow the stated rules.
