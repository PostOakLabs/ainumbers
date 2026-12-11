# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.exec_state == execState`.
2. The model guarantees `o.gate_policy == gate`. Pins auto_pass only for MET.
3. The model guarantees `o.overall_status == overall`. Pins FAILED over PENDING over MET precedence.
4. The model guarantees `o.elected == elected`. Pins the declared exception echo.
5. The model guarantees `o.retainage == retention`. Pins the declared retainage boolean, null when undeclared.
6. The model guarantees `o.issue_date == issueS`. Pins the declared issue date echo.
7. The model guarantees `o.as_of_date == asOfS`. Pins the declared evaluation date echo.
8. The model guarantees `o.gross == gross`. Pins gross proceeds in minor units.
9. The model guarantees `o.de_minimis == demi`. Pins the declared de minimis echo, null when not declared.
10. The model guarantees `o.de_minimis_cap == demicap`. Pins the lesser of 3 percent of gross and 15000000, never clamped.
11. The model guarantees `o.total == total`. Pins the sum of valid expenditure rows.
12. The model guarantees `o.milestones == ms`. Pins each milestone date, percentage, required amount, cumulative spend and verdict.
13. The model guarantees `o.rejected_count == rejected`. Pins the count of rejected inputs.
14. The model guarantees `o.error == err`. Pins the required-input and declaration refusals.
15. The model guarantees `!validSelected(elected) ==> o.overall_status == "PENDING"`.
16. The model guarantees `!validSelected(elected) ==> o.gate_policy == "review_required"`.
17. The model guarantees `!validSelected(elected) ==> o.exec_state == "did_not_run"`.
18. The model guarantees `!validSelected(elected) ==> |o.milestones| == 0`.

## Notes

Twin note: the supplied value inside each rejected_inputs record is set by the driver from a model flag (null or an empty string), so the content of supplied is not twin-checked. The driver formats the model date key into a calendar string only. The twin runner compares milestones and rejected_inputs only by their string form. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors.
