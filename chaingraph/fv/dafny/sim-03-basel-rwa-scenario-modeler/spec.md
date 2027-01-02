# Proven properties

Partial proof.

The last digit can differ: sacr_rwa_bn, floor_rwa_bn, firb_floored_bn and airb_floored_bn differed from the tool by at most 0.001 on some altered inputs, for example floor_rwa_bn 49.227 from the tool against 49.228 here. The exp, log, square root and power functions are supplied by the test harness and are not proved. The harness also supplies the SA risk weights, the PD multipliers, the preset portfolio mixes and the 50 to 2000 limit on scenario count, and turns the proved yes/no results into the verdict and warning names. Inputs that give a non-finite or non-numeric value are outside the proof. The compliance_flags list is not covered. This is a scenario model, not a regulatory capital calculation.

Most of its properties state that an output equals a rule written in the same model.

1. Given the exp, log, square root and power functions and the risk weight tables supplied by the harness, the risk-weighted asset figures, the output floor, the simulation percentiles and the covered fields follow the stated rules, within the differences named below.
