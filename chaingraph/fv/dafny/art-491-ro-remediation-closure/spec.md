# Proven properties

1. The model guarantees `o.closed_count == closed_in`. Pins output_payload.closed_count.
2. The model guarantees `o.overdue_count == overdue_in`. Pins output_payload.overdue_count.
3. The model guarantees `o.open_count == open_in`. Pins output_payload.open_count.
4. The model guarantees `o.total == closed_in + overdue_in + open_in`. Pins output_payload.notification_count.
5. The model guarantees `o.coverage == (if o.total == 0 then NoInt else IntVal(roundHundredths(closed_in * 10000, o.total)))`. Pins output_payload.closure_coverage_pct; null when the notification set is empty.
6. The model guarantees `o.readiness == readinessVerdict(o.total, o.overdue_count)`.
7. The model guarantees `o.readiness == "READY" ==> o.overdue_count == 0`. Monotone verdict direction; survives if gates keep it.
