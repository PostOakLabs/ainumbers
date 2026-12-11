# Proven properties

1. The model guarantees `o.checks_run == 8`.
2. The model guarantees `o.failing_ids == failingIds(struct_ok, parent_ok, hash_ok, ttl_ok, scope_ok, spend_ok, hnp_ok, hnp_mode, issued_ok)`.
3. The model guarantees `o.warning_ids == warningIds(hnp_ok, hnp_mode)`.
4. The model guarantees `o.verdict == verdictOf(o.failing_ids, o.warning_ids)`.
5. The model guarantees `(o.verdict == "FAIL") == (|o.failing_ids| > 0)`.
6. The model guarantees `hnp_mode == 2 ==> "hnp" !in o.failing_ids && "hnp" !in o.warning_ids`.
7. The model guarantees `o.has_cart == has_cart`.
8. The model guarantees `o.human_not_present == intent_hnp`.
