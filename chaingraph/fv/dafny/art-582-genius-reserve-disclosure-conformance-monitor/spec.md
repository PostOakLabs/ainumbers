# Proven properties

1. The model guarantees `o.coverage_verdict == coverageVerdictFor(tokens_positive, ratio_at_least_one)`. Pins requirement_verdicts.0.verdict: tokens <= 0 gives INDETERMINATE, ratio >= 1 gives MET, else NOT_MET (kernel lines 420 to 433).
2. The model guarantees `o.attestation_verdict == attestationVerdictFor(attestation_present, dates_available, days_after_present, days_after, examiner_registered, window_days)`. Pins requirement_verdicts.1.verdict: absence gives NOT_MET, missing or unparsable or negative dates give INDETERMINATE, unregistered or late gives NOT_MET, else MET (kernel lines 438 to 461).
3. The model guarantees `o.overall == overallFor(o.coverage_verdict, o.attestation_verdict)`. Pins overall_determination: NOT_MET beats INDETERMINATE beats MET (kernel lines 469 to 473).
4. The model guarantees `o.coverage_ratio_pct == (if coverage_ratio_present then RealVal(coverage_ratio_pct) else NoReal)`. Pins coverage_ratio_pct, null when tokens <= 0 (kernel lines 419 to 425).
5. The model guarantees `o.reserves == reserves`. Pins total_reserves_usd echo after Number parsing (kernel line 409 and line 500).
6. The model guarantees `o.liabilities == liabilities`. Pins total_liabilities_usd = tokens * price (kernel lines 407 to 416 and line 501).
7. The model guarantees `o.shortfall == (if shortfall_present then RealVal(shortfall) else NoReal)`. Pins reserve_shortfall_usd, null when tokens <= 0 (kernel lines 419 to 426 and line 502).
8. The model guarantees `o.days_after_period_end == (if days_after_present then IntVal(days_after) else NoInt)`. Pins days_after_period_end, null when attestation is absent or dates are unavailable (kernel lines 437 to 445 and line 507).
9. The model guarantees `o.onchain_match == (if onchain_match_present then BoolVal(onchain_match) else NoBool)`. Pins onchain_supply_check.match, informational only (kernel lines 476 to 483).
10. The model guarantees `o.onchain_delta == (if onchain_delta_present then RealVal(onchain_delta) else NoReal)`. Pins onchain_supply_check.delta, informational only (kernel lines 476 to 482).
11. The model guarantees `o.window_days == window_days`. Pins statutory_attestation_window_days = 30 (kernel line 378 and line 508).
12. The model guarantees `o.report_period == report_period`. Pins report_period echo after null default (kernel line 405 and line 497).
13. The model guarantees `o.overall == "NOT_MET" ==> (o.coverage_verdict == "NOT_MET" || o.attestation_verdict == "NOT_MET")`. Follows from S3, survives only if gates keep it.
