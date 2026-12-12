# Proven properties

1. The model guarantees `o.integrity_result == (if digest_ok then "pass" else "fail")`. Pins element_checklist.integrity_ref.result from the well-formed sha256 digest.
2. The model guarantees `o.singularity_result == (if has_platform && assertion then "pass" else if has_platform || assertion then "partial" else "fail")`. Pins singularity result: pass only with both a named platform and an asserted flag.
3. The model guarantees `o.chain_result == (if |orig_holder| > 0 && malformed_count == 0 && |o.overlaps| == 0 then "pass" else "fail")`. Pins chain_continuity from the anchored holder, malformed count and overlaps.
4. The model guarantees `o.exclusive_result == (if malformed_count == 0 && |o.overlaps| == 0 then "pass" else "fail")`. Pins exclusive_control result.
5. The model guarantees `o.overall == overallVerdict(digest_ok, has_platform && assertion, |orig_holder| > 0 && malformed_count == 0 && |o.overlaps| == 0, malformed_count == 0 && |o.overlaps| == 0)`. Pins overall_verdict as the conjunction of the four elements.
6. The model guarantees `o.overlaps == walked(evs, orig_holder).overlaps`. Pins every flagged event and its OVERLAPPING_CONTROL_CLAIM or UNKNOWN_PARTY_TRANSFER code.
7. The model guarantees `o.valid_chain_events == walked(evs, orig_holder).links`. Pins the number of events that extended the accepted chain.
8. The model guarantees `o.final_holder == walked(evs, orig_holder).current`. Pins chain_summary.final_holder.
9. The model guarantees `o.intervals == finalIntervals(walked(evs, orig_holder))`. Pins holder_intervals including the final open interval.
10. The model guarantees `o.total_events == total_events`. Pins chain_summary.total_events before partitioning.
11. The model guarantees `o.malformed_count == malformed_count`. Pins chain_summary.malformed_event_count.
12. The model guarantees `o.overlap_count == |o.overlaps|`. Pins chain_summary.overlap_event_count from the same overlap list.
13. The model guarantees `o.final_interval_open == true`. Pins the always-open final interval flag.
14. The model guarantees `o.document_digest == digest_echo`. Pins document_digest echo, null when empty.
15. The model guarantees `o.platform_identity == platform_echo`. Pins platform_identity echo, null when empty.
16. The model guarantees `o.valid_chain_events <= |evs|`. No more chain links than sorted valid events.
