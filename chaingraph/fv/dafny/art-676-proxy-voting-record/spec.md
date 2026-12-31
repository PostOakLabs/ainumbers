# Proven properties

1. The model guarantees `o.entitled__shares == sumShares(shares)`. Exact integer sum in the model; very large totals can round in the tool (see the claim).
2. The model guarantees `o.instruction__within__deadline == (daysBefore >= 0)`.
3. The model guarantees `o.days__before__deadline == daysBefore`.
4. The model guarantees `o.overall == overallFor(daysBefore >= 0)`.
5. The model guarantees `(o.overall == OVERALL_VOTE_RECORDED) == o.instruction__within__deadline`.

## Notes

Twin replay note: Dafny compiles double-underscore field names to quadruple-underscore names in the generated code, while the twin driver read the double-underscore names. The driver was wrapped in a Proxy that maps the names. The model and this specification are unchanged.
