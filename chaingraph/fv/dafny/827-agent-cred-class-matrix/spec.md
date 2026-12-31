# Proven properties

Model provenance: model-written, text-only.

1. pins output_payload.matrix. Dafny: the matrix is the five credential classes in the kernel's fixed CLASSES order, one row per class, with the five cells scope, expiry, replay_protection, revocability and learn. Ensures o.matrix == m.
2. pins output_payload.rail_acceptance_summary.present. Dafny: the rail acceptance summary is present exactly when the rail verdict is a well formed art-133 object with three rail objects, boolean accepted fields, gap arrays, a boolean any_accepted equal to the OR of the three accepted flags. Ensures o.present == presentIn.
3. pins rail_acceptance_summary.any_accepted. Dafny: when the summary is present, any_accepted is the declared boolean, which the kernel has already checked against the derived OR. Ensures o.anyaccept == anyIn.
4. pins rail_acceptance_summary.accepted_rails. Dafny: when the summary is present, accepted_rails lists the accepted rail names in RAILS order. Ensures o.accepted == acceptedIn.
5. pins rail_acceptance_summary.gap_counts. Dafny: when the summary is present, gap_counts are the three array lengths in RAILS order. Ensures o.gaps == gapsIn.
6. pins rail_acceptance_summary.consumed_from. Dafny: when the summary is present, consumed_from is the fixed crosswalk id; when absent, the summary has only present false. Ensures o.source == sourceIn.
7. pins output_payload.manual_review_required. The model echoes its modeled review list and does not prove the tool's entries or order (see the claim). Ensures o.review == reviewIn.
8. pins output_payload.matrix length. Dafny: the matrix always has exactly five rows, whatever the declaration state. Ensures |o.matrix| == 5.
9. pins rail_acceptance_summary.accepted_rails length. Dafny: the accepted rail list is echoed unchanged. Ensures |o.accepted| == |acceptedIn|.
10. pins output_payload.manual_review_required length. The model echoes the supplied list length and does not prove the tool's count (see the claim). Ensures |o.review| == |reviewIn|.

## Notes

Scope note: the twin driver calls TwinComputeFull with raw presence/type tags and class keys; all rail, closed-set, refusal, and review decisions live in Dafny. Mutation scores TwinCompute and function bodies only. Twin note: 4 vectors (thin); measured max divergence 0.
