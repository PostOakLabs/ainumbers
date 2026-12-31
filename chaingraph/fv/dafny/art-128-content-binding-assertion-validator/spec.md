# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool compares the content hashes and fields the caller supplies. It does not read any asset, detect any watermark or verify any signature, manifest or identity, and its verdict words describe only that comparison.

The properties state that an output equals a rule written in the same model.

1. binding_type echoes the supplied value, and is null when binding_type is absent or null.
2. hard_binding_matches is true exactly when binding_type is string "hard" or "both", asset_bytes_hash and claimed_hard_binding_hash are strings of length 71 starting "sha256:" with 64 lowercase hex digits, and they are equal.
3. tamper_evident is true exactly when the hard_binding_matches condition holds.
4. soft_binding_present is true exactly when binding_type is string "soft" or "both" and soft_binding_identifier_present is boolean true.
5. When the hard condition holds, verdict is "TAMPER_EVIDENT".
6. When the hard condition fails and soft_binding_present holds, verdict is "SOFT_BINDING_ONLY".
7. When both the hard condition and the soft condition fail, verdict is "UNBOUND".
8. Other binding_type values, including other letter cases, count as neither hard nor soft, and a non-boolean soft_binding_identifier_present does not count as present.
