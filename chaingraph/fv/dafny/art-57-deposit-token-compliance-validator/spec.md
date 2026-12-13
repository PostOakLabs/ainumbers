# Proven properties

1. The model guarantees `o.classification == classify(tc, rr, lr)`.
2. The model guarantees `o.classification__grade == gradeFor(passCount(rr, lr, er, ir))`.
3. The model guarantees `o.pass__count == passCount(rr, lr, er, ir)`.
4. The model guarantees `o.redemption__code == rr`.
5. The model guarantees `o.liability__code == lr`.
6. The model guarantees `o.eligibility__code == er`.
7. The model guarantees `o.insurance__code == ir`.
8. The model guarantees `(o.classification == CLASS_DEPOSIT_CONFIRMED) ==> (o.redemption__code == 0 && o.liability__code == 0)`.

## Notes

Twin replay note: Dafny compiles double-underscore field names to quadruple-underscore names in the generated code, while the twin driver read the double-underscore names. The driver was wrapped in a Proxy that maps the names. The model and this specification are unchanged.
