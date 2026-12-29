# Proven properties

Partial proof.

It does not check signatures, hashes or who may sign, and a result with nothing flagged does not mean a payload is safe to sign. It copies the tool's format checks only. Of each check, only the name and the result are covered. Outside the proof: nesting beyond 32 levels, lists or objects beyond 512 entries, more than 32,768 values in all, texts or keys beyond 4,096 characters, unusual JavaScript objects, and some rare type declarations (field names with path punctuation, array-valued type declarations and field names that match built-in JavaScript object names). The compliance_flags list is not covered.

It does not cover these output fields: checks.field_path, checks.observed, checks.policy, checks.severity, display, handoffs, scope_note, signature_form, warnings.

Most of its properties state that an output equals a rule written in the same model.

1. For typed data, raw hash, EIP-7702 tuple and unrecognized modes, the mode, the eight classification fields, the 36 checks with their results, the not-evaluated list, the evaluated and flagged counts and the overall policy result follow the stated rules; an unrecognized mode gives an empty check list and an INDETERMINATE result.
