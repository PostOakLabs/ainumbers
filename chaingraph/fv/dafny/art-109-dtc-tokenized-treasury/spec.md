# Proven properties

The properties state that an output equals a rule written in the same model.

1. The model fixes the custody, eligibility, lifecycle, template and collateral flags from the supplied inputs; it does not independently verify those inputs or establish legal eligibility.
2. The model fixes the `dvp_ready` flag from its custody and eligibility checks; it does not establish that a settlement can occur.
3. The model fixes the issuance-readiness label from its verdict rule; the label does not certify that all listed checks passed or that issuance can proceed.

The conversion step reads a missing input object as empty. It was not compared with the tool.
