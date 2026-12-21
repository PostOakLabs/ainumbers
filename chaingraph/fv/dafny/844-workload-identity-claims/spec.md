# Proven properties

Model provenance: model-written, text-only.

1. Pins refusal_codes, outside_findings, indeterminate_findings, exchange_checked, and signature_verified (always false without cryptographic verification).
2. Pins verdict in {INPUT_REFUSED, WITHIN_POLICY, OUTSIDE_POLICY, INDETERMINATE} from refusal, outside, and indeterminate finding lists.
3. Pins warnings as a deterministic function of verdict (empty iff WITHIN_POLICY).

## Notes

Scope note: The twin driver converts pp.policy, pp.subject_claims, and pp.exchanged_claims into a Dafny JVal tree and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 26 vectors; measured max divergence 0.
