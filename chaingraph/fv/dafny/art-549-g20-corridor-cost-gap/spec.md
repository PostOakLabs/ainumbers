# Proven properties

1. The model guarantees `o.year == yearFrom(year_in)`. Pins target_year; only 2027 and 2030 are accepted, all other inputs become null.
2. The model guarantees `o.target_any == targetAny(year_in) && o.target_global == targetGlobal(year_in)`.
3. The model guarantees `o.target_scope == targetScope(year_in) && o.target_basis == targetBasis(year_in)`.
4. The model guarantees `o.gap == gapOf(observed_bps, year_in)`. Pins gap_bps = observed_cost_bps - target_any_corridor_bps, with no division anywhere.
5. The model guarantees `o.meets == meetsOf(o.gap)`. Pins meets_target; true exactly when gap_bps <= 0.
6. The model guarantees `o.any_display == optFrom(yearValid(year_in), any_display_in)`.
7. The model guarantees `o.global_display == optFrom(yearValid(year_in), global_display_in)`.
8. The model guarantees `o.gap_display == optFrom(yearValid(year_in), gap_display_in)`.
9. The model guarantees `o.insufficient == !inputsOk(send_present, recv_present, basis_present, year_in)`. Pins the input sufficiency used by the compliance flag; an invalid cost defaults to 0 but is reported in rejected_inputs.
10. The model guarantees `o.as_of == optFrom(as_of_present, as_of_in) && o.send == optFrom(send_present, send_in)`.
11. The model guarantees `o.recv == optFrom(recv_present, recv_in) && o.basis == optFrom(basis_present, basis_in)`.
12. The model guarantees `o.observed == observed_bps && o.observed_display == observed_display_in`.
13. The model guarantees `yearValid(year_in) ==> o.target_any != NoInt`. A declared target year always resolves to a named any-corridor ceiling.
