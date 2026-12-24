# Proven properties

Model provenance: model-written, text-only.

1. TwinCompute postcondition. Dafny: ensures o.total_flows == n
2. TwinCompute postcondition. Dafny: ensures o.consents_active == cActive
3. TwinCompute postcondition. Dafny: ensures o.consents_failed == cFailed
4. TwinCompute postcondition. Dafny: ensures o.consents_expired == cExpired
5. TwinCompute postcondition. Dafny: ensures o.consents_revoked == cRevoked
6. TwinCompute postcondition. Dafny: ensures o.stage_redirect == fRedir
7. TwinCompute postcondition. Dafny: ensures o.stage_auth == fAuth
8. TwinCompute postcondition. Dafny: ensures o.stage_token == fToken
9. TwinCompute postcondition. Exact unrounded ratio in the model; the tool rounds for display (see the claim). Dafny: ensures o.success_rate == divR(cActive as real, n as real)
10. TwinCompute postcondition. Exact unrounded ratio in the model; the tool rounds for display (see the claim). Dafny: ensures o.mean_fsm_steps == divR(totalSteps as real, n as real)
11. TwinCompute postcondition. Dafny: ensures o.verdict == verdictFor(divR(cActive as real, n as real))
12. TwinCompute postcondition. Dafny: ensures o.regulatory_regime == regimeOf(regime)
13. TwinCompute postcondition. Dafny: ensures o.sca_band == scaBandFor(divR(cActive as real, n as real))
14. TwinCompute postcondition. Dafny: ensures o.regime_band == regimeBandFor(regime)
15. TwinCompute postcondition. Dafny: ensures o.auth_elevated == (divR(fAuth as real, n as real) > 0.10)

## Notes

Scope note: the twin driver calls TwinComputeFull and converts exact rationals to JS numbers for output shaping only. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
