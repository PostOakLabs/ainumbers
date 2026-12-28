# Proven properties

Partial proof.

Warning: the tool rounds the gap to 4 decimals before testing the 0.01 percent tolerance, so a gap slightly over the limit counts as within it (example: a published 500050.2 against a recomputed 500000 is 0.01004 percent apart and passes). The computer's rounding is supplied by the test harness and is not proved. The hash is not proved; the proof takes it as given and covers the logic around it. No custodian, chain or account is checked: all figures are taken as declared. The compliance_flags list is not covered.

It does not cover these output fields: determination_note, findings.detail, not_proven, regulatory_framework.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding and the hash values supplied by the harness, the reserve checks, the findings, the verdict and the covered fields follow the stated rules.
