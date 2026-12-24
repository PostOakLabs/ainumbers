# Proven properties

1. The model guarantees `o.missing_mandatory == (countFalse(mandatoryPresent) > 0)`.
2. The model guarantees `o.invalid_isin == (isin != NoStr && !validIsin(isin))`. Pins INVALID_ISIN; an absent ISIN is not flagged.
3. The model guarantees `o.invalid_bic == (countBadBics(bics) > 0)`.
4. The model guarantees `o.date_before == (isSese023 && datesPresent && settleDate < tradeDate)`. For `sese.023` with both dates present, the model's predicate tests whether the settlement date text is a proper prefix of the trade date text; it is not a chronological comparison.
5. The model guarantees `o.missing_qty == (needsQty && !qtyPresent)`. Pins the MISSING_QUANTITY WARNING for sese.023 and sese.024.
6. The model guarantees `o.has_error == (o.missing_mandatory || o.invalid_isin || o.invalid_bic || o.date_before)`. Pins the ERROR branch of status.
7. The model guarantees `o.status == (if o.has_error then "FAIL" else (if o.missing_qty then "WARN" else "PASS"))`. Pins results[i].status for an in-scope message.
8. The model guarantees `o.issue_count == countFalse(mandatoryPresent) + b2i(o.invalid_isin) + countBadBics(bics) + b2i(o.date_before) + b2i(o.missing_qty)`. Pins the per-message contribution to total_issues.
9. The model guarantees `o.has_error ==> o.status == "FAIL"`. From S7; survives only if gates keep it.
10. The model guarantees `o.missing_mandatory ==> countFalse(mandatoryPresent) > 0`.
11. The model guarantees `o.invalid_bic ==> countBadBics(bics) > 0`.
12. The model guarantees `o.invalid_isin ==> o.has_error`.
13. The model guarantees `o.date_before ==> o.has_error`.
14. The model guarantees `o.missing_mandatory ==> o.has_error`.
15. The model guarantees `o.invalid_bic ==> o.has_error`.
16. The model guarantees `o.status == "PASS" ==> !o.has_error`.
17. The model guarantees `!o.has_error && o.missing_qty ==> o.status == "WARN"`.

## Notes

Model edit note: two commented-out ensures blocks were deleted from the model. Each removed clause already exists as an active ensures clause in the same contract, and every active line is byte-identical to the earlier file. The removed comments and their active equivalents are listed in DEADCOMMENT-DISCLOSURE.json beside the model.
