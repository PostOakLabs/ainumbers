# Proven properties

1. The model guarantees `o.fund_id == fund_id`. Pins the supplied fund_id echo.
2. The model guarantees `o.valuation_date == valuation_date`. Pins the supplied valuation_date echo.
3. The model guarantees `o.error_kind == structuralKind(|fund_id| == 0, |valuation_date| == 0, |security_ids|, shares_valid)`. Pins structural_error with the kernel's precedence; driver formats the message.
4. The model guarantees `o.holding_count == |security_ids|`. Pins output_payload.holding_count.
5. The model guarantees `o.missing_count == countMissing(security_ids)`. Pins the missing-security-id count behind POSITIONS_MISSING_SECURITY_ID.
6. The model guarantees `o.invalid_count == countInvalid(qty_valid)`. Pins the invalid-quantity count behind POSITIONS_QUANTITY_INVALID.
7. The model guarantees `o.shares_valid == shares_valid`. Pins shares_outstanding nullability.
8. The model guarantees `o.shares_outstanding == shares_outstanding`. Pins the exact declared shares_outstanding value when present.
9. The model guarantees `o.flag_recorded == (o.error_kind == 0)`. Pins POSITIONS_RECORDED versus POSITIONS_STRUCTURAL_ERROR.
10. The model guarantees `o.flag_missing_id == (o.error_kind == 0 && o.missing_count > 0)`. Pins the soft missing-security-id flag.
11. The model guarantees `o.flag_invalid_qty == (o.error_kind == 0 && o.invalid_count > 0)`. Pins the soft invalid-quantity flag.
12. The model guarantees `o.flag_supplied_not_verified == (o.error_kind == 0)`. Pins POSITIONS_INPUTS_SUPPLIED_NOT_VERIFIED.
13. The model guarantees `o.missing_count <= o.holding_count`. From the MissingBound lemma.
14. The model guarantees `o.invalid_count <= o.holding_count`. From the InvalidBound lemma.

## Notes

Twin replay note: the compare file originally listed one extra output path (compliance_flags) that lies outside the replayed output payload. That one path was removed from the compare file before the replay. The model and this specification are unchanged.
