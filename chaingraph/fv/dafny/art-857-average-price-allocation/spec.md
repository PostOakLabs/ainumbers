# Proven properties

Partial proof.

It covers only inputs made of plain objects, lists, text, true or false, null and finite numbers.

It does not fix these values: the average price and rounded average price (only their decimal format), total_minor and each account's amount before the residual as computed from the fill prices, which currency gets which minor-unit exponent, which refusals are listed for an object input, and the note.

The properties state that an output equals a rule written in the same model.

1. The result is either ALLOCATION_COMPUTED, exactly when there are no refusals, or INPUT_REFUSED.
2. A refused input gives the single warning INPUT_REFUSED, no allocations, and no totals, residual, average prices or identity result.
3. An input that is not an object is refused as the wrong type, with no currency, side or basis.
4. A reported side or currency is the supplied one; buy is labelled cost and sell is labelled proceeds; the minor-unit exponent is 0, 2, 3 or 4.
5. A computed result reports a currency, side, basis and residual rule; rounded places, when the basis is a rounded average, are between 0 and 8.
6. A residual account is named exactly when the rule is assign_largest; then nothing is left unallocated, and otherwise the whole residual is left unallocated.
7. The average price has 8 decimal places and a rounded average price has the requested number.
8. total_shares equals both the sum of fill quantities and the sum of allocated shares.
9. The account amounts plus the unallocated residual equal total_minor, and identity_holds is true.
10. The residual is total_minor minus the sum of the amounts before the residual; only the residual account's amount is changed by it.
11. There is one allocation per supplied allocation, with that account and share count; accounts are valid and not repeated.
12. A residual account is the first of those with the most shares.
13. The warnings say whether a non-zero residual was assigned or left unallocated, and whether any account amount is negative; a computed result has at most two.
