# Proven properties

Model provenance: model-written, text-only.

1. ensures o.verdict == (if readinesspct >= 95.0 then "READY" else (if readinesspct >= 80.0 then "PARTIAL" else "NOT_READY")). Dafny: The verdict is READY at a readiness percentage of 95 or more, PARTIAL from 80 up to but not including 95, and NOT_READY below 80.
2. ensures o.readinesspct == readinesspct. Dafny: The reported readiness percentage is the computed pass rate, echoed unchanged.
3. ensures o.batchsummary.total == total. Dafny: The batch summary total is the count of input records.
4. ensures o.batchsummary.passed == passed. Dafny: The batch summary pass count is the number of records with status PASS.
5. ensures o.batchsummary.warned == warned. Dafny: The batch summary warn count is the number of records with status WARN.
6. ensures o.batchsummary.failed == failed. Dafny: The batch summary fail count is the number of records with status FAIL.
7. ensures o.batchsummary.truncationrisk == truncationrisk. Dafny: The batch summary truncation_risk count is the number of records carrying truncation risk.
8. ensures o.failingrecords == failingrecords. Dafny: The failing_records array is the capped list of non-PASS records (at most the first 20), each with index, name, country, status, issues and truncation_risk.
9. ensures o.complianceflags == complianceflags. Dafny: The compliance flags are the readiness bucket flag, TRUNCATION_RISK_DETECTED when any record has truncation risk, and RECORDS_FAILING_VALIDATION when any record FAILs; compliance_flags lives outside output_payload.
10. ensures (readinesspct >= 95.0) ==> (o.verdict == "READY"). Dafny: A readiness percentage of 95 or more implies the verdict is READY.
11. ensures (readinesspct >= 80.0 && readinesspct < 95.0) ==> (o.verdict == "PARTIAL"). Dafny: A readiness percentage of at least 80 and below 95 implies the verdict is PARTIAL.
12. ensures readinesspct < 80.0 ==> (o.verdict == "NOT_READY"). Dafny: A readiness percentage below 80 implies the verdict is NOT_READY.
13. ensures o.batchsummary.total == |records|. Dafny: The total is the number of input records.
14. ensures o.batchsummary.passed == PassCount(records, strictness, trunc_threshold). Dafny: The pass count is the number of records with no issues, where a record is checked for required nm/ctry/twn (trimmed empty means missing), the country allowlist after trim and uppercase (a present non-empty raw country not in the list adds INVALID_COUNTRY_CODE, while a present empty country does not), the LIMITS loop nm/strt/bldg/pst/twn/ctry with raw lengths (over the limit adds FIELD_EXCEEDS_LIMIT:<field>:<len>><limit> and sets truncation_risk; at or above limit*trunc_threshold sets truncation_risk without an issue), and the GB/US/DE/FR/NL postcode rules on the trimmed country and postcode, where an invalid format is reported only in strict mode and a missing postcode for a rule country adds MISSING_REQUIRED_POSTCODE; strict mode also adds MISSING_STREET for a blank street.
15. ensures o.batchsummary.warned == WarnCount(records, strictness, trunc_threshold). Dafny: The warn count is the number of records with issues but no MISSING_ or INVALID_COUNTRY issue, which makes the record WARN.
16. ensures o.batchsummary.failed == FailCount(records, strictness, trunc_threshold). Dafny: The fail count is the number of records with at least one MISSING_ or INVALID_COUNTRY issue, which makes the record FAIL.
17. ensures o.batchsummary.truncationrisk == TruncCount(records, trunc_threshold). Dafny: The truncation_risk count is the number of records with any field over its limit or at or above limit*trunc_threshold.
18. ensures o.failingrecords == FailingRecords(records, strictness, trunc_threshold). Dafny: The failing_records array is the first 20 non-PASS records, each carrying the record index, the name rec.nm ?? '(blank)', the country rec.ctry ?? '(blank)', the status, the issue list and the truncation_risk flag.
19. ensures o.readinesspct == (if |records| == 0 then 0.0 else ReadinessPct(PassCount(records, strictness, trunc_threshold), |records|)). Dafny: The readiness percentage is pass/total*100 rounded half-up to two decimals, or 0 when there are no records.
20. ensures o.complianceflags == FlagsOf(PassCount(records, strictness, trunc_threshold), |records|, TruncCount(records, trunc_threshold), FailCount(records, strictness, trunc_threshold), (if |records| == 0 then 0.0 else ReadinessPct(PassCount(records, strictness, trunc_threshold), |records|))). Dafny: The compliance flags are the readiness bucket flag, plus TRUNCATION_RISK_DETECTED when the truncation count is above 0, plus RECORDS_FAILING_VALIDATION when the fail count is above 0.
21. ensures o.verdict == VerdictOf(o.readinesspct). Dafny: The verdict follows the 95/80 thresholds on the reported readiness percentage.

## Notes

Scope note: the twin driver calls TwinComputeWithDefaults, which delegates to TwinComputeFull so defaults live in Dafny. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
