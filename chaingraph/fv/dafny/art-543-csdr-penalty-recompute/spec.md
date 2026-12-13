# Proven properties

1. The model guarantees `o.decision_state == "ran"`.
2. The model guarantees `o.decision_reason == NoStr`.
3. The model guarantees `o.recompute_id == recompute_id_in`. Pins recompute_id.
4. The model guarantees `o.rate_table_version == RATE_TABLE_VERSION`. Pins the versioned RTS rate schedule echo.
5. The model guarantees `o.fail_count == |fails|`. Pins fail_count as the number of successfully determined fails.
6. The model guarantees `o.determinations == mapDeterminations(fails)`. Pins the ordered per-fail determinations from the caller-declared fails set.
7. The model guarantees `forall i :: 0 <= i < |o.determinations| ==> o.determinations[i].daily_rate_bps == rateOf(o.determinations[i].asset_class, o.determinations[i].penalty_type)`. Pins the RTS rate selection in every determination.
8. The model guarantees `forall i :: 0 <= i < |o.determinations| ==> o.determinations[i].penalty_amount == penaltyFromD(o.determinations[i])`. Pins gross less proportional partial-settlement credit.
9. The model guarantees `o.total_penalty_exposure == sumPenalty(o.determinations)`. Pins forward exposure as the sum over the declared set.
