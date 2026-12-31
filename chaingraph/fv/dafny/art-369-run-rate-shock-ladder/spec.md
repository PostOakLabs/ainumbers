# Proven properties

Partial proof.

It does not cover these output fields: preset_shocks.delta_nii (the driver sets it to null).

It covers only inputs where the gaps, the income gap and the preset shocks are not text, lists or objects, a preset name is not a number, list or object, and repricing_gaps is not null.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. The ladder has eight parallel shocks, up and down 100, 200, 300 and 400 basis points; each delta_eve is minus the sum of each gap times its duration (0.04, 0.5, 2, 4, 7.5 and 15) times the shock over 10000, rounded to two decimals with halves up.
2. Each ladder delta_nii is the 12 month net interest income gap times the shock over 10000, rounded the same way.
3. preset_shocks has one row for each distinct preset name (blank and "__proto__" left out), in first-seen order, using the last entry with that name; the short shock applies to the first three buckets and the long shock to the last three.
4. worst_scenario and worst_delta_eve are the name and value of the smallest delta_eve among the ladder steps and presets, keeping the first on a tie: numeric preset names first, then the ladder steps, then other presets; a preset named like a ladder step replaces that step's value.
5. total_net_gap is the sum of the six gaps, and nii_12m_gap is the supplied gap rounded to two decimals; a missing or null value counts as 0.
6. buckets_used, magnitudes_bps and convention are fixed values.
