# Proven properties

1. The model guarantees `o.ack__days == ackDayNumber - receiptDayNumber`.
2. The model guarantees `o.ack__within__7 == (ackDayNumber - receiptDayNumber <= ACK_WINDOW_DAYS)`.
3. The model guarantees `o.followup__day == receiptDayNumber + basis`.
4. The model guarantees `o.overall == overallFor(ackDayNumber - receiptDayNumber)`.
5. The model guarantees `(o.overall == OVERALL_CLOCKS_COMPLIANT) == o.ack__within__7`.

## Notes

Twin replay note: Dafny compiles double-underscore field names to quadruple-underscore names in the generated code, while the twin driver read the double-underscore names. The driver was wrapped in a Proxy that maps the names. The model and this specification are unchanged.
