# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Here 25 of 9,000 compared inputs differed: gini_coefficient or auc_roc in the sixth decimal (example: 0.226562 in the tool, 0.226563 in the proof), rwa and capital figures in the last digits of very large values, irb_vs_sa_saving and expected_loss_gbp in the last digit, and in one input the tool gave the low-performance warning and the proof did not, at the 0.7 limit. The exponential, logarithm, square root and normal distribution are taken as given. The loans are made-up test loans: it does not score any real borrower, does not validate any model and does not meet any capital rule by itself. Done by the test harness and not proved: choosing the preset and asset class, filling defaults, limiting the loan count, the verdict name, the warning text and the flags.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. When the generated loans include at least one default, the discrimination figures, portfolio probability of default, exposure, expected loss, the two risk weighted asset and capital figures, the saving, the counts, the low-performance mark and the verdict follow the stated rules; with no default the verdict is that there are not enough defaults.
