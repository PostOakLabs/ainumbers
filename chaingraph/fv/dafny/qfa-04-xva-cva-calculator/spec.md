# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic apart from those steps where the test harness supplies the computer's rounding. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Here 322 of 9,000 compared inputs differed, in cva, peak_epe and peak_epe_pct_notional, almost all only in the last digits of very large values; example: peak_epe 2.7303150484634754e+56 in the tool and 2.730315048463477e+56 in the proof. One cva differed by one cent. The random walk, exponential, logarithm, square root and cosine are taken as given. The test harness also supplies the computer's rounding when adding up positive and negative exposure along the simulated paths, and that rounding is not proved. It does not check that the simulation or the presets describe any real trade, and it is not a regulatory CVA capital calculation. Done by the test harness and not proved: choosing the preset, filling defaults, scaling percentages and basis points, limiting paths and steps, the rating name, the basis labels and the flags.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The credit, debit and funding value adjustments, their total, the peak exposure, its share of notional and the risk rating follow the stated rules applied to the simulated paths.
