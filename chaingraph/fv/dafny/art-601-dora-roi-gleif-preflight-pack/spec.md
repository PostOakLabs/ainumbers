# Proven properties

1. The model guarantees `o.scope_note == SCOPE_NOTE`. Pins output_payload.scope_note, the constant preparation-aid disclaimer.
2. The model guarantees `o.roi_linked == linkedOf(roi_hash, roi_tool_id)`.
3. The model guarantees `o.roi_execution_hash == roi_hash`. Pins dora_roi_artifact_ref.execution_hash echo.
4. The model guarantees `o.roi_tool_id == roi_tool_id`. Pins dora_roi_artifact_ref.tool_id echo.
5. The model guarantees `o.counterparty_count == |cp_ids|`. Pins output_payload.counterparty_count.
6. The model guarantees `o.all_snapshots_captured == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then NoB else YesB(allCaptured(cp_missing)))`. Pins rollup.all_snapshots_captured, null on the early return.
7. The model guarantees `o.any_relationship_violation == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then NoB else YesB(anyViolation(cp_present)))`. Pins rollup.any_relationship_violation, null on the early return.
8. The model guarantees `o.counterparties_missing_snapshot == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then [] else missingIds(cp_ids, cp_missing))`. On early exit the tool can omit this field (see the claim).
9. The model guarantees `o.counterparties_with_violations == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then [] else violationIds(cp_ids, cp_present))`. On early exit the tool can omit this field (see the claim).
10. The model guarantees `o.error == (if !linkedOf(roi_hash, roi_tool_id) then ERR_MISSING_REF else (if |cp_ids| == 0 then ERR_NO_CP else ""))`. Pins output_payload.error, empty string is null.
11. The model guarantees `o.attestation_closed == attClosed(att_name, att_title, att_signed_at)`. Pins the named-human closure decision.
12. The model guarantees `o.attestation_status == (if o.attestation_closed then ATTEST_CLOSED else ATTEST_PENDING)`. Pins attestation.status.
13. The model guarantees `(o.error == "") == (!earlyExit(roi_hash, roi_tool_id, |cp_ids|))`. Derived from S2 and S10.
14. The model guarantees `(o.any_relationship_violation == YesB(true)) ==> |o.counterparties_with_violations| > 0`. From the AnyViolationMatchesList lemma.
15. The model guarantees `o.counterparty_count >= 0`.
