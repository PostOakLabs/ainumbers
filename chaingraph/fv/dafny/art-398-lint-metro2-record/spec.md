# Proven properties

1. The model guarantees `o.error_count == error_count_in`. Pins issues.filter(severity === "ERROR").length (kernel line 457).
2. The model guarantees `o.warning_count == warning_count_in`. Pins issues.filter(severity === "WARNING").length (kernel line 458).
3. The model guarantees `o.compliant == (o.error_count == 0)`. Pins compliant (kernel line 459).
4. The model guarantees `o.score == max0(100 - 20 * o.error_count - 5 * o.warning_count)`. Pins metro2_subset_score (kernel line 478, max with 0).
5. The model guarantees `o.delinquent == is_delinquent_in`. Pins is_delinquent_status (kernel line 421, status_valid and delinquent code set).
6. The model guarantees `o.obsolete == (dofd_present && dofd_valid && date_reported_valid && !dofd_after && age_present && age_days_in > FCRA_DAYS)`.
7. The model guarantees `o.age == (if age_present then IntVal(age_days_in) else NoInt)`. Pins field_status.date_of_first_delinquency.age_days, null when not computed.
8. The model guarantees `o.codes == issue_codes`. Pins the ordered list of issue codes emitted by the kernel.
9. The model guarantees `o.field_flags == field_flags`. Pins the 16 presence/validity flags behind field_status.
10. The model guarantees `o.compliant ==> o.error_count == 0`. Follows from S3.
11. The model guarantees `o.obsolete ==> o.age != NoInt`. Obsolescence is only computed from an actual day count.
