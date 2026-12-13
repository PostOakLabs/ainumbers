# Proven properties

1. The model guarantees `o.domain_pass == (isDomain(src) && isDomain(dst))`. Pins checks.0.pass, the 13 CCTP v2 domain matrix.
2. The model guarantees `o.fast_warn == (transfer_mode_in == "fast" && !isFastPair(src, dst))`.
3. The model guarantees `o.hook_warn == hasHook`. Pins checks.2.warn; hasHook is the driver's trimmed hook_payload test.
4. The model guarantees `o.v1_warn == usingV1`. Pins checks.3.warn.
5. The model guarantees `o.lp_warn == (transfer_mode_in == "fast" && notional > 1000000.0)`.
6. The model guarantees `o.travel_warn == (notional >= 3000.0)`. Pins checks.5.warn; inclusive $3,000 threshold.
7. The model guarantees `o.fail_count == (if o.domain_pass then 0 else 1)`. Pins output_payload.fail_count; only the domain check is a hard fail.
8. The model guarantees `o.warn_count == b2i(o.fast_warn) + b2i(o.hook_warn) + b2i(o.v1_warn) + b2i(o.lp_warn) + b2i(o.travel_warn)`. Pins output_payload.warn_count.
9. The model guarantees `o.verdict == verdictOf(o.fail_count, o.warn_count)`. Pins output_payload.verdict.
10. The model guarantees `o.grade == gradeOf(o.fail_count, o.warn_count)`. Pins output_payload.grade, the A to F ladder.
11. The model guarantees `o.notional == notional`. Pins output_payload.notional_usd.
12. The model guarantees `o.source_domain == (if |src| > 0 then src else source_domain_in)`. Pins output_payload.source_domain; src is the normalized value.
13. The model guarantees `o.dest_domain == (if |dst| > 0 then dst else dest_domain_in)`. Pins output_payload.dest_domain.
14. The model guarantees `o.transfer_mode == transfer_mode_in`. Pins output_payload.transfer_mode echo.
15. The model guarantees `o.fail_count <= 1`. From FailBound; survives only if gates keep it.
16. The model guarantees `o.verdict == "PASS" ==> o.grade == "A"`. From GradeVerdict; survives only if gates keep it.

## Notes

Twin replay note: the twin driver returned an object holding both the output payload and the compliance flags, while the compare paths address the output payload directly. Two lines were appended to the driver so that it returns the output payload. The model and the compare file are unchanged, and verification passes without the adaptation.
