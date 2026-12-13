# Proven properties

1. The model guarantees `o.is_large_plan == (pc_valid && participant_count >= 100)`. Pins output_payload.is_large_plan; invalid count coerces to 0.
2. The model guarantees `o.pc_invalid == (!pc_valid || participant_count < 0)`. Pins the PARTICIPANT_COUNT_INVALID ERROR issue.
3. The model guarantees `o.sched_h == o.is_large_plan`. Pins the large-plan H schedule.
4. The model guarantees `o.sched_i == !o.is_large_plan`. Pins the small-plan I schedule.
5. The model guarantees `o.sched_c == (o.is_large_plan && svc_over_5000)`. Pins the C schedule.
6. The model guarantees `o.sched_g == (o.is_large_plan && has_pii)`. Pins the G schedule.
7. The model guarantees `o.sched_a == has_insurance`. Pins the A schedule.
8. The model guarantees `o.sched_mb == (plan_type == "defined_benefit" && is_multiemployer)`. Pins MB.
9. The model guarantees `o.sched_sb == (plan_type == "defined_benefit" && !is_multiemployer)`. Pins SB.
10. The model guarantees `o.sched_r == (plan_type == "defined_benefit" || plan_type == "defined_contribution")`. Pins R; welfare plans get no R.
11. The model guarantees `o.arithmetic_present == (o.is_large_plan && figures_valid)`. Pins whether arithmetic_tie is an object or null.
12. The model guarantees `o.figures_incomplete == (o.is_large_plan && !figures_valid)`. Pins the SCHEDULE_H_FIGURES_INCOMPLETE ERROR issue.
13. The model guarantees `o.expected_ending == round2(beginning + net_income - distributions)`. Pins arithmetic_tie.expected_ending_assets at 2dp.
14. The model guarantees `o.ties == (absR(o.expected_ending - ending) <= 0.01)`. Pins arithmetic_tie.ties with the declared TIE_TOLERANCE.
15. The model guarantees `o.tie_mismatch == (o.arithmetic_present && !o.ties)`. Pins the SCHEDULE_H_ARITHMETIC_MISMATCH ERROR issue.
16. The model guarantees `o.pye_invalid == !plan_year_end_valid`. Pins the PLAN_YEAR_END_INVALID ERROR issue.
17. The model guarantees `o.error_count == b2i(o.pc_invalid) + b2i(o.figures_incomplete) + b2i(o.tie_mismatch) + b2i(o.pye_invalid)`. Pins output_payload.error_count.
18. The model guarantees `o.warning_count == 0`. Pins output_payload.warning_count; every issue in the kernel is severity ERROR.
19. The model guarantees `o.compliant == (o.error_count == 0)`. Pins output_payload.compliant.
20. The model guarantees `o.applicable_deadline == (if !plan_year_end_valid then "" else (if extension_filed then extended_deadline else filing_deadline))`. Pins the Form 5558 selection; empty seq is the kernel's null.
21. The model guarantees `o.pc_invalid ==> !o.is_large_plan`. From S1 and S2; survives only if gates keep it.

## Notes

Twin replay note: the twin driver returned an object holding both the output payload and the compliance flags, while the compare paths address the output payload directly. Two lines were appended to the driver so that it returns the output payload. The model and the compare file are unchanged, and verification passes without the adaptation.
