# Proven properties

1. The model guarantees `o.continuity_verdict == verdictFor(o.gaps)`. Pins CONTINUOUS versus GAP_DETECTED over the declared sequence window.
2. The model guarantees `o.window_start == window_start_in && o.window_end == window_end_in`. Pins the bounded window echoes.
3. The model guarantees `o.continuity_mechanism == mechanism_in`. Pins the validated mechanism echo.
4. The model guarantees `o.gaps == gapsFrom(sequence_start, sequence_end, observed)`. Pins position-level gap enumeration.
5. The model guarantees `o.gap_count == |o.gaps|`. Pins gap_count from the enumerated gaps.
6. The model guarantees `o.undecidable == []`. Pins the empty undecidable list on the bounded enumeration path.
7. The model guarantees `o.covered == !(o.transaction_events_logged > 0 && o.privileged_events_logged == 0)`.
8. The model guarantees `o.retention_conforms == (o.declared_days >= o.required_days)`.
9. The model guarantees `o.known_gap_candidates_reconciled == detectCandidates(candidates, o.gaps)`. Pins declared gap candidates against the detected positions.
