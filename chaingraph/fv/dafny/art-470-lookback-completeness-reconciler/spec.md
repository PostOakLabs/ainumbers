# Proven properties

Missing periods or record counts can still give a complete result. With no periods at all the tool reports complete with 100 per cent coverage, and a missing or unreadable count is taken as zero. Known difference: the Complete result does not establish that source and extract populations reconcile. Obtain an independent source count for every period, verify the snapshot and resolve or document count differences before relying on the extract, and check the scope and evidence required by the actual order. An extract larger than the source is reported as complete with coverage above 100. Huge counts that add past about 1.8e308 are shown as Infinity; the proof does not cover these.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are periods.coverage_pct, overall_coverage_pct, total_source_record_count, total_extract_record_count, periods.duplicate_count, total_duplicate_count, verifiable_source_count, periods.gap_count, verifiable_extract_count. In the comparison run 681 of 6000 distinct inputs differed, all explained by rounding. Example: a source count of 800 with an extract of 57 shows coverage 7.12 where exact arithmetic gives 7.13.

The properties state that an output equals a rule written in the same model.

1. There is one result per declared period, with its label, and the period count matches.
2. The source, extract and duplicate-removed counts are the declared numbers cut to whole non-negative values, with the stated fallbacks; duplicates and gaps are the positive differences.
3. Coverage is the extract as a percentage of the source, rounded to 2 places, or 0 or 100 when the source is zero.
4. A period with no snapshot is unverifiable; otherwise a gap makes it incomplete, otherwise duplicates are noted, otherwise it is complete.
5. The totals, the verifiable totals and overall coverage follow from the period rows.
6. The gap list and the unverifiable list hold exactly the labels of those periods, in order, and the overall status follows them.
