# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

Found in testing: when an employee count or turnover is given as text with more digits than a computer number holds, right at a size threshold, the tool rounds it onto the threshold and can report a lower class (out of scope instead of important, or important instead of essential), or a higher one, than the exact rule.

The properties state that an output equals a rule written in the same model.

1. sector_code is sorted into Annex I, Annex II or neither by the tool's two sector lists, and the given text is repeated in the output.
2. employee_count is the given value read as a number and rounded down, and annual_turnover_eur is the given value read as a number; each is 0 when it is not a finite number of 0 or more.
3. automatic_essential is true exactly when the dns, qts or pecn flag is true.
4. An automatic case is ESSENTIAL, as is an ANNEX_I sector with at least 250 employees or turnover above 50000000.
5. Otherwise an ANNEX_I sector is IMPORTANT with 50 to 249 employees, or turnover above 10000000 and at most 50000000.
6. An ANNEX_II sector is IMPORTANT with at least 50 employees or turnover above 10000000; every other case is OUT_OF_SCOPE.
7. classification_basis names which of these rules applied, in the same order, or NO_BASIS when the entity is out of scope.
8. annex is NONE when out of scope and I for automatic cases; otherwise it is II for ANNEX_II sectors and I for others.
9. ESSENTIAL entities get art21_max_eur 10000000 and art21_pct_turnover 0.02; IMPORTANT ones 7000000 and 0.014; out of scope ones zero for both.
10. An automatic essential case therefore gets at least 10000000 and at least 0.02.
11. compliance_flags holds SCOPE_ASSESSED and the classification flag, plus AUTO_FLAG for automatic cases, so always at least two entries.
