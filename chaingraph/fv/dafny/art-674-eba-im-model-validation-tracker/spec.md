# Proven properties

1. The model guarantees `o.approved == countWhere(sts, 1)`.
2. The model guarantees `o.pending == countWhere(sts, 0)`.
3. The model guarantees `o.pending__ids == idsWhere(ids, sts, 0)`. Covers accepted entries only, not input validation (see the claim).
4. The model guarantees `o.pending__ages == agesWhere(ages, sts, 0)`. Echoes supplied ages for accepted entries only (see the claim).
5. The model guarantees `o.overall == overallFor(sts, ages)`. Covers accepted entries only (see the claim).
6. The model guarantees `(o.overall == OVERALL_TRACKING_EMPTY) ==> (o.approved == 0 && o.pending == 0)`.

## Notes

Twin replay note: Dafny compiles double-underscore field names to quadruple-underscore names in the generated code, while the twin driver read the double-underscore names. The driver was wrapped in a Proxy that maps the names. The model and this specification are unchanged.
