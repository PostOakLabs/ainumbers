# Proven properties

1. The model guarantees `o.open == countOpen(diffs)`.
2. The model guarantees `o.closed__unresponded == countClosedUnresponded(diffs, resp)`.
3. The model guarantees `o.missed == missedIds(ids, diffs, resp)`.
4. The model guarantees `o.days__to__next__close == nextDaysOf(diffs, resp)`.
5. The model guarantees `o.overall == overallFor(ids, diffs, resp)`.
6. The model guarantees `(o.overall == OVERALL_ATTENTION_REQUIRED) ==> o.closed__unresponded > 0`.

## Notes

Twin replay note: Dafny compiles double-underscore field names to quadruple-underscore names in the generated code, while the twin driver read the double-underscore names. The driver was wrapped in a Proxy that maps the names. The model and this specification are unchanged.
