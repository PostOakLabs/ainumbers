# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.det_parsed == det_present`.
2. The model guarantees `o.hash_wf == hash_wf`.
3. The model guarantees `o.bank.deadline_given == (bank_app && det_present)`.
4. The model guarantees `o.bank.completed_given == (bank_app && bank_comp_present)`.
5. The model guarantees `o.bank.completed_late == lateOf(bank_app, det_present, bank_comp_present, bank_comp_after)`.
6. The model guarantees `o.bank.item_state == stateOf(bank_app, bank_comp_present)`.
7. The model guarantees `o.bank.exception_code == excCodeOf(bank_app, det_present, bank_comp_present, o.bank.completed_late, bank_eval_after)`.
8. The model guarantees `o.sec.deadline_given == (sec_app && det_present)`.
9. The model guarantees `o.sec.completed_given == (sec_app && sec_comp_present)`.
10. The model guarantees `o.sec.completed_late == lateOf(sec_app, det_present, sec_comp_present, sec_comp_after)`.
11. The model guarantees `o.sec.item_state == stateOf(sec_app, sec_comp_present)`.
12. The model guarantees `o.sec.exception_code == excCodeOf(sec_app, det_present, sec_comp_present, o.sec.completed_late, sec_eval_after)`.
13. The model guarantees `o.nydfs.deadline_given == (nydfs_app && det_present)`.
14. The model guarantees `o.nydfs.completed_given == (nydfs_app && nydfs_comp_present)`.
15. The model guarantees `o.nydfs.completed_late == lateOf(nydfs_app, det_present, nydfs_comp_present, nydfs_comp_after)`.
16. The model guarantees `o.nydfs.item_state == stateOf(nydfs_app, nydfs_comp_present)`.
17. The model guarantees `o.nydfs.exception_code == excCodeOf(nydfs_app, det_present, nydfs_comp_present, o.nydfs.completed_late, nydfs_eval_after)`.

## Notes

Model note: the business-day walk, the federal holiday calendar, daylight-saving offsets and the evidence-hash shape check are decided inside the model. The twin driver converts ISO text to epoch milliseconds and back, passes the raw evidence hash, derives the bank applicability flag as the same three-way OR the kernel uses, and composes the exception message strings from the model's codes. Twin note: besides the 4 vectors, the twin was run against the kernel on 3000 generated cases spread over 2024 to 2031 (determination, evaluation and completion times, scope flags, valid and invalid hashes) with 0 mismatches on every compared path. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 4 vectors.
