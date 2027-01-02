# Proven properties

Partial proof.

The name similarity scores are not proved: the test driver works them out with a copy of the tool's own method. The proof covers only sorting the scores into match, close match and no match, the counts and the match rate.

At exact rounding ties the match rate can differ by 0.1: 23 matches out of 80 gives 28.7 in the tool and 28.8 in the model.

It covers only inputs the driver can pass to the model.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each score is sorted into match, close match or no match by the two thresholds.
2. The total and the three counts are the numbers of scores in each class, and the match rate follows from them.
