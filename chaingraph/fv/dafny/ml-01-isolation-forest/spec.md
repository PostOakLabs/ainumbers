# Proven properties

Partial proof.

How the trees are sampled, built and walked is part of the model and was tested by comparison, but no property states it. Some inputs are outside the proof, for example more than 1,000 trees, a transaction count or subsample size that is not a whole number, a negative contamination_rate or a value that reads as infinite. The wider comparison stayed within n_trees 100, n_transactions 1500 and a contamination_rate size of 1, so larger inputs were not compared. The random number generator, logarithm, power and rounding functions are supplied by the test harness and are not proved. The compliance_flags list is not covered. The transactions are synthetic, and a flag is not a finding of fraud.

Most of its properties state that an output equals a rule written in the same model.

1. Given the random numbers, logarithm, power and rounding functions supplied by the harness, the settings, the synthetic transactions, the score formula, the flagged count and rate, the mean, 95th percentile and highest scores, the verdict and the warnings follow the stated rules.
