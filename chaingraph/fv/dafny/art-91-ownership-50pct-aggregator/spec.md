# Proven properties

Partial proof.

Rounding first: holdings that add up to exactly 50% can come out just below 50% in the tool, so an entity that is at 50% is reported as not blocked. Example: A is listed and owns B through two stakes of 0.02% and 49.98%; the tool reports B as not blocked, the exact answer is blocked. Ownership loops can go the other way: S owns 50% of X, X owns 50% of Y and Y owns 100% of X; the tool reports Y as blocked at 50%, the proof's model stays just under and says not blocked. If an edge has no usable percentage, the tool gives the entity it points to no indirect ownership at all, so it can be reported as not blocked. Shown percentages can differ in the last digit, for example 20.8 from the tool against 20.81. Outside the proof: a node that is not an object or has no text id; an edge that is not an object or whose from or to is not text; an id equal to a name every JavaScript object has, such as constructor or toString; lists or a graph of the wrong shape; thresholds that are not finite or are larger in size than 9007199254740991. Only the ofac_50, eu_50 and bis_50 thresholds are echoed. The compliance_flags list is not covered. It does not check that the supplied ownership or listing data is true or current.

Most of its properties state that an output equals a rule written in the same model.

1. The entity verdicts, ownership percentages, blocked lists, controlling paths, counts, echoed thresholds and the refusal conditions follow the stated rules in exact arithmetic.
