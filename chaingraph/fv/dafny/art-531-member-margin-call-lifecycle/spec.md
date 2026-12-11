# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.current_state == (if funded.SomeI? then "funded" else if escalated.SomeI? then "escalated" else if disputed.SomeI? then "disputed" else if confirmed.SomeI? then "confirmed" else "issued")`.
2. The model guarantees `o.elapsed_to_funded_minutes == (if funded.SomeI? && issued.SomeI? then SomeI(funded.v - issued.v) else NoneI)`.
3. The model guarantees `o.elapsed_to_asof_minutes == (if asof.SomeI? && issued.SomeI? then SomeI(asof.v - issued.v) else NoneI)`.
4. The model guarantees `o.met_within_sla == (if o.current_state == "funded" && o.elapsed_to_funded_minutes.SomeI? && sla.SomeI? then SomeB(o.elapsed_to_funded_minutes.v <= sla.v) else NoneB)`.
5. The model guarantees `o.sequence_valid == ((confirmed.NoneI? || issued.NoneI? || confirmed.v >= issued.v) && (funded.NoneI? || issued.NoneI? || funded.v >= issued.v) && (funded.NoneI? || confirmed.NoneI? || funded.v >= confirmed.v) && (disputed.NoneI? || issued.NoneI? || disputed.v >= issued.v) && (escalated.NoneI? || disputed.NoneI? || escalated.v >= disputed.v) && (asof.NoneI? || issued.NoneI? || asof.v >= issued.v))`.
6. The model guarantees `o.overdue == ((o.current_state == "issued" || o.current_state == "confirmed" || o.current_state == "disputed") && o.elapsed_to_asof_minutes.SomeI? && sla.SomeI? && o.elapsed_to_asof_minutes.v > sla.v)`.
7. The model guarantees `o.attested == (o.current_state == "funded" && o.met_within_sla == SomeB(true) && o.sequence_valid)`. Pins attested.
8. The model guarantees `o.suggested_gate_route == (if o.attested then "end" else if o.current_state == "disputed" || o.current_state == "escalated" || o.overdue then "escalate" else "hold")`. Pins suggested_gate_route.
9. The model guarantees `o.amount_minor_units == amount_minor_units && o.amount_display == Display(amount_minor_units)`. Pins amount_minor_units, amount_display.
10. The model guarantees `o.call_id == call_id && o.member_ref == member_ref && o.currency == currency && o.sla_minutes == sla && o.issued_at == issued && o.as_of == asof && o.confirmed_at == confirmed && o.funded_at == funded && o.disputed_at == disputed && o.escalated_at == escalated && o.dispute_reason == dispute_reason && o.rejected_input_count == 0`. Pins call_id, member_ref, currency, sla_minutes, issued_at, as_of, confirmed_at, funded_at, disputed_at, escalated_at, dispute_reason, rejected_inputs.length.
11. The model guarantees `(o.sequence_error_count == 0) == o.sequence_valid`. From pass A only; survives only if gates keep it (pins sequence_errors.length).
12. The model guarantees `o.suggested_gate_route == "end" ==> o.attested`. From pass B only; survives only if gates keep it.
13. The model guarantees `o.overdue ==> !o.attested`. From pass B only; survives only if gates keep it.

## Notes

Twin note: sequence_errors and rejected_inputs are compared by length only, so the element content of those two fields is not twin-checked. Output dates are formatted from the model minute values with the JavaScript Date object; the formatted strings equal the kernel strings on all 4 vectors.
