# Proven properties

1. The model guarantees `o.reason_count == reasonCount(beacon_source, beacon_round, beacon_randomness, item_manifest_hash, algorithm_id, item_count, sample_size)`. Counts modeled input checks after cleanup (see the claim).
2. The model guarantees `o.reason_count >= 0`. Pins reasons.length as a count, not a sentinel.
3. The model guarantees `o.verdict_derived == (o.reason_count == 0 && |o.selected| == sample_size)`. Pins verdict DERIVED iff inputs clean AND the walk filled the sample.
4. The model guarantees `o.reason_count > 0 ==> |o.selected| == 0`. Pins the early return: no selection is derived from bad inputs.
5. The model guarantees `o.reason_count > 0 ==> |o.accepted| == 0`. Pins the early return for the transcript too.
6. The model guarantees `o.draws_used == |o.accepted|`. Pins draws_used as the transcript length.
7. The model guarantees `distinct(o.selected)`. Pins no-replacement: the same index is never selected twice.
8. The model guarantees `|o.selected| == countTrue(o.accepted)`. Pins the count only, not identity or order of selected rows (see the claim).
9. The model guarantees `|o.selected| <= |o.accepted|`. Pins that a rejection never adds a selection.
10. The model guarantees `|o.selected| <= sample_size`. Pins the stop-at-sample_size bound.
11. The model guarantees `o.reason_count == 0 ==> (|o.selected| == sample_size || o.draws_used == item_count * 10)`. Pins the two loop exit conditions.
12. The model guarantees `o.draws_used <= item_count * 10`. Pins the MAX_DRAWS hard cap (item_count * 10).
13. The model guarantees `forall j :: 0 <= j < |o.accepted| ==> memberOf(o.selected, cand[j])`. Pins that no drawn candidate vanishes: it is selected, or it was already selected.
14. The model guarantees `(o.verdict_derived == false && o.reason_count == 0) ==> o.draws_used == item_count * 10`. Pins DRAW_CAP_EXHAUSTED: INDETERMINATE on clean inputs only by exhausting the cap.
15. The model guarantees `|o.accepted| > 0 ==> o.accepted[0]`.
16. The model guarantees `|o.accepted| > 0 ==> countTrue(o.accepted[..|o.accepted| - 1]) < sample_size`.
17. The model guarantees `|o.selected| > 0 ==> o.selected[0] == cand[0]`.

## Notes

Model note: the inputs of the witness lemmas were changed to meet a precondition. Every original assert line is kept verbatim.
