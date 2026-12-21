# Proven properties

Model provenance: model-written, text-only.

1. pins output_payload.verdict (kernel: failCount/warnCount ternary). Dafny: the verdict is fail when at least one check fails, warn when no check fails but at least one warns, and pass otherwise. Ensures o.verdict == (if fail_count > 0 then "fail" else (if warn_count > 0 then "warn" else "pass")).
2. pins output_payload.pass_count. Dafny: pass_count is the number of checks whose status is pass. Ensures o.pass_count == pass_count.
3. pins output_payload.fail_count. Dafny: fail_count is the number of checks whose status is fail. Ensures o.fail_count == fail_count.
4. pins output_payload.warn_count. Dafny: warn_count is the number of checks whose status is warn. Ensures o.warn_count == warn_count.
5. pins output_payload.extension_declared (kernel: !!ext). Dafny: extension_declared is true exactly when an extension with an x402 URI was found in capabilities.extensions, and extensions is an array. Ensures o.extension_declared == extension_declared.
6. pins output_payload.payment_authority_scope_present. Dafny: payment_authority_scope_present is true exactly when the found extension has a payment_authority object with a truthy scope. An empty array scope is truthy in the kernel even though SCOPE-02 fails it. Ensures o.scope_present == scope_present.
7. pins output_payload.settlement_rail_bound (kernel: !!rail). Dafny: settlement_rail_bound is true exactly when the found extension has a settlement_rail object. Ensures o.rail_bound == rail_bound.
8. pins output_payload.checks codes and statuses. Dafny: checks is the concatenation of the extension, scope, rail, payload-lint and consistency check groups in the kernel's fixed order, each with its decided status. Ensures o.checks == checks.
9. implication over output_payload.verdict and fail_count. Dafny: a fail verdict occurs exactly when fail_count is positive. Ensures (o.verdict == "fail") == (fail_count > 0).
10. implication over output_payload.verdict and the two counts. Dafny: a warn verdict occurs exactly when fail_count is zero and warn_count is positive. Ensures (o.verdict == "warn") == (fail_count == 0 && warn_count > 0).
11. implication over output_payload.verdict and the two counts. Dafny: a pass verdict occurs exactly when both fail_count and warn_count are zero. Ensures (o.verdict == "pass") == (fail_count == 0 && warn_count == 0).

## Notes

Scope note: the twin driver calls TwinComputeFull and uses parseFloat only to convert number or numeric-string slots with NaN tagged; all trim, case-folding, and validation logic lives in Dafny. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
