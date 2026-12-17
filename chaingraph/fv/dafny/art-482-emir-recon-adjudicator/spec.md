# Proven properties

1. The model guarantees `o.verdicts == verdictsOf(no_firm, has_break)`. Pins trades[i].computed_verdict; UNMATCHED with no firm record, else DISPUTED with any non-suppressed break, else MATCHED.
2. The model guarantees `|o.verdicts| == |tr_status|`.
3. The model guarantees `o.disagrees == disagreesOf(o.verdicts, tr_status)`. Pins trades[i].verdict_disagrees_with_tr; the computed verdict is compared with the TR stated status.
4. The model guarantees `o.trade_count == |no_firm|`. Pins trade_count; only TR trades with a non-empty uti are counted.
5. The model guarantees `o.tr_matched_count == countStatus(tr_status, "MATCHED")`. Pins tr_matched_count from the TR stated status, not the computed verdict.
6. The model guarantees `o.tr_disputed_count == countStatus(tr_status, "DISPUTED")`. Pins tr_disputed_count from the TR stated status.
7. The model guarantees `o.disagree_count == countTrue(o.disagrees)`. Pins verdict_disagrees_with_tr_count.
8. The model guarantees `o.break_count == sumSeq(break_counts)`. Pins break_count from the per-trade non-suppressed disagreement count.
9. The model guarantees `o.as_of_date == optFrom(as_of_present, as_of_in)`. Pins as_of_date; the driver maps a non-string to null.
10. The model guarantees `o.table_version == versionOrUnversioned(table_present, table_in)`. Pins field_tolerance_table_version; the kernel default is UNVERSIONED.
11. The model guarantees `o.trade_count == |o.verdicts|`. Every counted TR trade has exactly one computed verdict.
