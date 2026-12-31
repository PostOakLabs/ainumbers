# Proven properties

Model provenance: model-written, text-only.

1. pins output_payload.compliant (kernel: compliant = total_gaps === 0 && self_certification_present). Dafny: ensures o.compliant == (gapCount(app, appr, fin) == 0 && self_cert), where gapCount is the sum of the three stage gap lists and self_cert is the boolean self_certification_present
2. pins output_payload.completeness_grade. Dafny: ensures o.completeness_grade == gradeOf(gapCount(app, appr, fin)), with gradeOf 0 -> "A", 1 -> "B", 2-3 -> "C", 4-6 -> "D", else "F"
3. pins output_payload.gap_count. Dafny: ensures o.gap_count == gapCount(app, appr, fin)
4. pins output_payload.elements_checked. Dafny: ensures o.elements_checked == 14, the fixed 5 + 5 + 4 required-element total
5. pins output_payload.application_stage. Dafny: ensures o.application_stage == stageOut(application_elements, REQUIRED_APPLICATION_ELEMENTS), where stageOut carries the per-required-element status and the ordered gap list
6. pins output_payload.approval_stage. Dafny: ensures o.approval_stage == stageOut(approval_elements, REQUIRED_APPROVAL_ELEMENTS)
7. pins output_payload.final_stage. Dafny: ensures o.final_stage == stageOut(final_elements, REQUIRED_FINAL_ELEMENTS)
8. pins output_payload.self_certification_present. Dafny: ensures o.self_certification_present == self_cert, the coerced boolean input
9. pins output_payload.rescission presence (null when the date is unparseable). Dafny: ensures final_date_valid == (o.rescission != NoResc), where final_date_valid is parseOptStr(final_date) being Some
10. pins output_payload.rescission.final_disclosure_date, .third_business_day and .earliest_permitted_disbursement_date, and the fixed note. Dafny: ensures final_date_valid ==> o.rescission == Resc(Resc4(final_date, thirdDay(start, hol), thirdDay(start, hol) + 1, RESC_NOTE)), where start is the parsed day count and hol the parsed holiday day counts; the model carries day counts and the driver renders them with the kernel's isoFromDayCount
11. pins the FINAL_DISCLOSURE_DATE_UNPARSEABLE flag condition. Dafny: ensures !final_date_valid == o.has_unparseable_flag
12. pins the APPLICATION_DISCLOSURE_ELEMENTS_INCOMPLETE flag condition. Dafny: ensures o.has_application_flag == (|app.gaps| > 0)
13. pins the APPROVAL_DISCLOSURE_ELEMENTS_INCOMPLETE flag condition. Dafny: ensures o.has_approval_flag == (|appr.gaps| > 0)
14. pins the FINAL_DISCLOSURE_ELEMENTS_INCOMPLETE flag condition. Dafny: ensures o.has_final_flag == (|fin.gaps| > 0)
15. pins the SELF_CERTIFICATION_FORM_MISSING flag condition. Dafny: ensures o.has_self_cert_flag == !self_cert
16. pins output_payload.federal_idr_out_of_scope. Dafny: ensures o.federal_idr_out_of_scope == true
17. pins output_payload.federal_idr_note. Dafny: ensures o.federal_idr_note == FED_IDR_NOTE
18. pins output_payload.disambiguation. Dafny: ensures o.disambiguation == DISAMBIG
19. pins output_payload.table_version. Dafny: ensures o.table_version == TABLE_VERSION
20. pins output_payload.table_source. Dafny: ensures o.table_source == TABLE_SOURCE
21. pins output_payload.regulatory_basis. Dafny: ensures o.regulatory_basis == REG_BASIS

## Notes

Scope note: the twin driver calls TwinComputeRaw and renders day counts to ISO dates using the kernel civilFromDays inverse; all checks, defaults, and !! coercion match the kernel in Dafny. Mutation scores TwinCompute and function bodies only. Twin note: 5 vectors (thin); measured max divergence 0.
