# Proven properties

Partial proof.

471 of 9,000 compared inputs differ. 390 are because the tool works out 1 minus the confidence level in ordinary computer arithmetic, so at unusual confidence levels it can pick the next simulated path compared with exact arithmetic. Examples: confidence_level 0.1 with 100 paths gives stressed_var_pct 0.269902 in the tool and 0.278363 in the proof; confidence_level 0.01 with 100 paths gives 0.168088 and 0.223747. The other 81 come from rounding at the loss cap, half-way rounding of recovery days and last digits. The verdict label never differed. Log, square root and cosine are taken as given. It does not check that the scenarios or their shocks are realistic or current, and it is not investment or risk advice. The test harness supplies those functions, applies presets, defaults and the path limit, rejects unsupported inputs, assembles scenario_details with their names, builds warnings and scenario_losses from them, copies the worst loss into max_drawdown and builds compliance_flags (not compared).

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The loss for each of the six stored scenarios, the choice of worst scenario, the normal and stressed value at risk and expected shortfall, the stress multiplier, the verdict, the capital band and the recovery days follow the stated rules, given the maths functions.
