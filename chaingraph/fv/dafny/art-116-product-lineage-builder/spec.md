# Proven properties

Partial proof.

The model adds total_carbon with exact decimals and the tool does not, so it can differ in the last digit (carbon values 0.015 and -5e-7: the tool gives 0.014999, the model 0.015), when huge values cancel (5, 2.675, -1e300, 5, 1e300: the tool gives 0, the model 12.675) and on overflow. The supplied product records are taken as declared and are not checked. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given the supplied records, the lineage checks, totals and other covered fields follow the stated rules.
