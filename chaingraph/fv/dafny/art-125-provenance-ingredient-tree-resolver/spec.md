# Proven properties

Model provenance: model-written, text-only.

1. Pins `root_ok` to `active_manifest_hash` being a string starting with `"sha256:"`, and pins `depth` to the ingredient array length (`|edges|`).
2. Pins `edges` and `broken_edges` position by position: an ingredient is resolved iff `redacted == true` or both `hashed_uri` is a non-empty string and `nested_manifest_hash` starts with `"sha256:"`; unresolved ingredients record `"NO_HASHED_URI"` or `"NO_NESTED_MANIFEST_HASH"` in `broken_edges`, and an absent `relationship` defaults to `"parentOf"`.
3. Pins `tree_intact == (root_ok && |broken_edges| == 0)` and `compliance_flags` (`"PROVENANCE_TREE_ASSESSED"`, then `"PROVENANCE_TREE_INTACT"` or `"PROVENANCE_TREE_BROKEN"`, plus `"MALFORMED_ACTIVE_MANIFEST_HASH"` iff `!root_ok`).
4. Pins raw-slot conversion in `TwinComputeFull` (`ConvRoot`, `ConvIngred`, `ConvIngredients`), preserving `redacted` pass-through per position.

## Notes

Scope note: The twin driver observes `typeof` and nullishness only, converts `active_manifest_hash` and `ingredients` into `RawPP`/`RawIngred` slots, and calls `TwinComputeFull` once. A non-string, non-null value for `hashed_uri` or `relationship` maps to the absent slot (`NoText`, rendered as `null` or `"parentOf"`). Mutation scores `TwinCompute` and function bodies only. Twin note: 3 vectors; measured max divergence 0.
