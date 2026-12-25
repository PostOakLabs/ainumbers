# Proven properties

Warning: a clean batch does not prove that no party is listed. Matching is exact, not fuzzy, so a listed party can be missed. Before relying on a result, check that the name list is current, complete and filled in, and that every transfer names its parties.

The properties state that an output equals or satisfies a rule written in the same model.

1. The transfer count is the number of entries in transfers when that is a list, otherwise zero, and there is one result row per transfer, numbered in order.
2. A row has an originator hit exactly when a flagged-name list is supplied and the originator is text that, after trimming and lower-casing, is not empty and equals some flagged entry treated the same way; the beneficiary rule is the same. Each hit carries the name as supplied, there is at most one per side, and the originator comes first.
3. The purpose code is accepted exactly when it is one of SALA, SUPP, TRAD, INTC, GDDS, SVCS, TAXS, DIVI or LOAN.
4. A row's status is hit when it has a hit; otherwise flagged_purpose_code when the code is not accepted; otherwise clean.
5. The coverage gaps are exactly the fixed messages for a missing flagged-name list and for an empty batch, in that order.
6. The batch is clean exactly when there is no coverage gap and every row is clean.
7. The profile is the supplied non-empty text, otherwise sli-batch-screen-v1.
