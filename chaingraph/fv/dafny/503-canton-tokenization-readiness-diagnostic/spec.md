# Proven properties

The properties state what each output is, in terms of rules written in the same model.

1. The verdict is INDETERMINATE exactly when at least one of q1 to q12 is not the text yes, partial or no.
2. When the verdict is INDETERMINATE, the total score and domain scores are null, there are no gaps, and missing_answers lists the unanswered question ids in order.
3. When all twelve are answered, there is no missing_answers list.
4. Each domain score is the sum over its two questions of 10, 9, 9, 7, 7.5 and 7.5 for each yes (settlement operations, custody eligibility, cash leg, privacy disclosure, AML and KYA, capital governance); partial and no add nothing.
5. The total score is the sum of the six domain scores.
6. The gaps are, in that order, the domains scoring below 10, 9, 9, 7, 7.5 and 7.5.
7. The grade is A from 85, B from 70, C from 55, D from 40, E from 25, and F below.
