# Proven properties

1. The model guarantees `o.ruleSet == ruleSet`.
2. The model guarantees `o.docCount == docCount`.
3. The model guarantees `o.discrepancyCount == discrepancyTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit, expiredDocs, periodOverrun, badFormatDocs, lcPresent, amountDocs)`.
4. The model guarantees `o.criticalCount == criticalTotal(ruleSet, expiredDocs, periodOverrun)`.
5. The model guarantees `o.majorCount == majorTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit)`.
6. The model guarantees `o.verdict == (if o.discrepancyCount == 0 then "compliant" else "discrepant")`.
7. The model guarantees `o.expiryCheck == (if expiredDocs > 0 then "expired" else "within_period")`.
8. The model guarantees `o.amountCheck == (if !(invPresent && amtPresent) then "no_lc_amount" else (if invOverAmt then "exceeds" else "within"))`.
9. The model guarantees `0 <= o.criticalCount`.
10. The model guarantees `0 <= o.majorCount`.
11. The model guarantees `o.criticalCount + o.majorCount <= o.discrepancyCount`.

## Notes

Model note: two witness lemma declarations were changed to `method` because they call methods; no ensures, requires or SPEC line was lost.
