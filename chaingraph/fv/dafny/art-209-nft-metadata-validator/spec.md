# Proven properties

Model provenance: model-written, text-only.

1. pins output_payload.valid. Dafny: valid is the metadata verdict, true exactly when name, description and image pass and the image is a recognised URI. Dafny: ensures o.valid == (mode == 0 && name_ok && desc_ok && image_ok && image_is_url)
2. pins output_payload.required_pass. Dafny: required_pass is the same verdict as valid. Dafny: ensures o.required_pass == o.valid
3. pins output_payload.all_pass. Dafny: all_pass requires every pushed check to pass, including external_url, attributes shape and license, but ignores warn flags. Dafny: ensures o.all_pass == (mode == 0 && name_ok && desc_ok && image_ok && ext_ok && (attr_is_array || !attr_present) && structure_ok && license_found)
4. pins output_payload.fail_count. Dafny: fail_count counts the checks whose pass is false, or 1 on a parse error and 0 on empty input. Dafny: ensures o.fail_count == (if mode == 0 then boolInt(!name_ok) + boolInt(!desc_ok) + boolInt(!image_ok) + boolInt(!ext_ok) + boolInt(attr_present && !attr_is_array) + (if structure_counted then boolInt(!structure_ok) else 0) + boolInt(!license_found) else if mode == 2 then 1 else 0)
5. pins output_payload.warn_count. Dafny: warn_count counts only the flags set by the image URI, external_url URI, animation_url URI, attributes type and license checks. Dafny: ensures o.warn_count == (if mode == 0 then boolInt(image_ok && !image_is_url) + boolInt(ext_ok && !ext_is_url) + boolInt(anim_ok && !anim_is_url) + boolInt(attr_present && !attr_is_array) + boolInt(!license_found) else 0)
6. pins output_payload.field_count. Dafny: field_count is the number of keys on the metadata object, or 0 on empty input and parse error. Dafny: ensures o.field_count == (if mode == 0 then field_count else 0)
7. pins output_payload.disclaimer. Dafny: the normal path uses the long disclaimer and both early returns use the short one. Dafny: ensures o.disclaimer == (if mode == 0 then DISCLAIMER_MAIN else DISCLAIMER_EMPTY)
8. Dafny: an empty or unparseable metadata object can never be valid. Dafny: ensures mode != 0 ==> !o.valid
9. Dafny: a missing or empty name forces the verdict false. Dafny: ensures !name_ok ==> !o.valid
10. Dafny: a missing or non-string description forces the verdict false. Dafny: ensures !desc_ok ==> !o.valid
11. Dafny: an image that is absent or not a recognised URI forces the verdict false. Dafny: ensures !image_is_url ==> !o.valid
12. Dafny: a missing license forces all_pass false, though it leaves valid alone. Dafny: ensures !license_found ==> !o.all_pass
13. Dafny: a missing external_url forces all_pass false. Dafny: ensures !ext_ok ==> !o.all_pass
14. Dafny: attributes present but not an array forces all_pass false. Dafny: ensures (attr_present && !attr_is_array) ==> !o.all_pass
15. Dafny: a true verdict implies the three required decisions. Dafny: ensures o.valid ==> (name_ok && desc_ok && image_is_url)
16. Dafny: all_pass implies the normal path and every required decision. Dafny: ensures o.all_pass ==> (mode == 0 && name_ok && desc_ok && image_ok && license_found)
17. pins output_payload.checks length. Dafny: the check list has 0 entries on empty input, 1 on parse error, and 7 or 8 on the normal path depending on whether an attribute structure check was pushed. Dafny: ensures |o.checks| == (if mode == 1 then 0 else if mode == 2 then 1 else 7 + boolInt(structure_counted))

## Notes

Scope note: the twin driver calls TwinComputeFull with raw type/presence tags; all metadata validation lives in Dafny. Mutation scores TwinCompute and function bodies only. Twin note: 4 vectors (thin); measured max divergence 0.
