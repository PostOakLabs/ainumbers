# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.sequence == seqs`.
2. The model guarantees `o.margins == mars`.
3. The model guarantees `o.all_cutoffs_met == met`.
4. The model guarantees `o.trace_parts == parts`.
5. The model guarantees `o.overall == verdict`.
6. The model guarantees `o.indeterminate == indet`.
7. The model guarantees `met ==> verdict == "FUNDING_SEQUENCED"`.
8. The model guarantees `!met ==> verdict == "CUTOFF_MISSED"`.
9. The model guarantees `indet ==> |o.sequence| == |seqs|`.

## Notes

Twin note: the twin driver trims input strings before the model sees them. The kernel trims the same four inputs (currency, cutoff time, settle date, confirm time), so no decision differs. Three witness margins were corrected from 120 to 100 (a 16:00 cutoff minus a 14:20 confirm time is 100 minutes). The twin runner compares margins_minutes only by its string form. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 4 vectors.
