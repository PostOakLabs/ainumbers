# Proven properties

Partial proof.

The computer's rounding is supplied by the test harness and is not proved. The random draws are supplied too: the harness copies the tool's number generator and decides how many draws are taken and in what order, using the seed, transaction count (held between 10 and 2000), chaos and ratio settings; none of that is proved. A result that lands almost exactly on a limit can differ. The input_guards field and the compliance_flags list are not covered. This is a simulation and says nothing about real agent behaviour.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding and the random draws supplied by the harness, the simulated transactions, the policy decisions, the totals and the covered fields follow the stated rules.
