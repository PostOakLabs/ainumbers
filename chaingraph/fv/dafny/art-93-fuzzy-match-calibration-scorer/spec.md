# Proven properties

Partial proof.

It screens no person or entity, checks no sanctions list and is not a sanctions compliance determination.

Rounding note: the tool rounds binary numbers, so the last digit of a metric can differ. Example: an f1 of 0.1666 in the tool is 0.1667 in the model.

Most of its properties state that an output equals a rule written in the same model.

This tool scores synthetic name pairs that the caller supplies and labels.

The similarity score of each pair is worked out by the test driver and is not proved.

The output fields reference_version and wolfsberg_note are fixed texts that the test driver fills in; they are not in the model.

The properties state that an output equals a rule written in the same model.

1. pairs_evaluated counts the pairs that have two names.
2. The confusion matrix counts the valid pairs by predicted and actual match.
3. fpr, recall and precision are the usual ratios of those counts, rounded to four places, and 0 when there is nothing to divide by.
4. f1 is worked out from the rounded precision and recall, rounded to four places, and is 0 when they are both 0.
5. calibration_grade is A, B, C, D or F by fixed f1 limits of 0.90, 0.80, 0.65 and 0.50.
6. The assessed threshold is the supplied one held between 0 and 1, and the recommended threshold is the one from 0.60 to 0.95 in steps of 0.05 with the highest F1, the lowest on a tie.
7. With no pairs there are no metrics, the grade is F and the note says no pairs were provided.
8. The four counts add up to the number of valid pairs.
