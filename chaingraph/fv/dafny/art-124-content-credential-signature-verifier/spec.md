# Proven properties

Model provenance: model-written, text-only.

1. Pins signature_verified echo, caller_attested signature_verification label, alg echo, and alg_allowed against the approved signature algorithm allowlist.
2. Pins chain_trusted iff trust_anchor_match, cert_not_expired, and revocation_status == "good".
3. Pins verdict (ACCEPT iff signature_verified && alg_allowed && chain_trusted, else REFUSE), caveats, and compliance_flags.

## Notes

Scope note: The twin driver maps alg, signature_verified, trust_anchor_match, cert_not_expired, and revocation_status into RawIn and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 11 vectors; measured max divergence 0.
