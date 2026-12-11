# Proven properties

1. The model guarantees `o.composite_score == pctOf(2 * sumSeq(pc) + sumSeq(wc), 2 * (sumSeq(pc) + sumSeq(wc) + sumSeq(fc)))`. Pins composite_score; pctOf is Math.round(100 * got / max) as exact integer arithmetic, with the max == 0 case returning 100.
2. The model guarantees `o.composite_grade == gradeFor(o.composite_score)`. Pins composite_grade; thresholds A 90, B 78, C 62, D 45, else F.
3. The model guarantees `o.domain_scores == scoresOf(pc, wc, fc)`. Pins the five per_domain_scores.score values; each domain uses got = 2 * pass + warn, max = 2 * (pass + warn + fail), info checks excluded.
4. The model guarantees `o.pass_count == sumSeq(pc)`. Pins pass_count over all five domains.
5. The model guarantees `o.warn_count == sumSeq(wc)`. Pins warn_count over all five domains.
6. The model guarantees `o.fail_count == sumSeq(fc)`. Pins fail_count over all five domains.
7. The model guarantees `o.remediation_codes == fail_codes + warn_codes`. Pins the ordered fail-first then warn remediation codes.
8. The model guarantees `o.remediation_domains == fail_doms + warn_doms`. Pins remediation.domain as the first character of each check code.
9. The model guarantees `o.remediation_severities == repeatStr("fail", |fail_codes|) + repeatStr("warn", |warn_codes|)`.
10. The model guarantees `o.remediation_ranks == ranksOf(|fail_codes| + |warn_codes|)`.
11. The model guarantees `o.fail_count > 0 ==> |o.remediation_codes| > 0`. Follows from the driver passing |fail_codes| == sumSeq(fc).
