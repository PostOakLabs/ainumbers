# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.outcome == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).outcome`.
2. The model guarantees `o.po_number == (if po_number_null then NoStr else Str(po_number))`.
3. The model guarantees `o.receipt_id == (if gr_present && |receipt_id| > 0 then Str(receipt_id) else NoStr)`.
4. The model guarantees `o.lines == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).lines`.
5. The model guarantees `o.totals == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).totals`.
6. The model guarantees `o.hold_recommended == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).hold_recommended`.
7. The model guarantees `o.scope_note == SCOPE_NOTE`.

## Notes

Scope note: the model covers the accepted path only. The kernel's input-validation refusals are not modelled, and the twin driver returns domain_errors as an empty list. Outside the proof and not twin-compared: the mismatches list (codes and sentences), the duplicates list and domain_errors. The driver builds the mismatches list from the model's line verdicts and amount flags, and computes has_po (a non-empty string po_number and a purchase order object) before calling the model; both mirror the kernel's own lines and are not pinned by any clause. Model note: five byte-identical duplicate clauses of an earlier model were removed; the set of distinct requires and ensures lines is unchanged (16 distinct before and after). The twin driver carries one reviewed conversion fix (reading the tuple result). A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 4 vectors.
