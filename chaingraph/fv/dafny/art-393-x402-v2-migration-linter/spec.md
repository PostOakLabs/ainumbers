# Proven properties

1. The model guarantees `o.v1c == (if v1h0 then 1 else 0) + (if v1h1 then 1 else 0)`. Pins deprecated_headers_found length; X-PAYMENT and X-PAYMENT-RESPONSE.
2. The model guarantees `o.v2c == (if v2h0 then 1 else 0) + (if v2h1 then 1 else 0) + (if v2h2 then 1 else 0)`. Pins v2_headers_found length; PAYMENT-REQUIRED/SIGNATURE/RESPONSE.
3. The model guarantees `o.inferred == inferredVersion(o.v1c, o.v2c)`. Pins output_payload.inferred_wire_version; 2 only when v2 headers present and no v1, else 1.
4. The model guarantees `o.declared == decl`. Pins output_payload.declared_protocol_version, the parsed version or none.
5. The model guarantees `o.versionUnparseable == versionUnparseable`. Pins the X402_PROTOCOL_VERSION_UNPARSEABLE gate.
6. The model guarantees `o.bodyIssue == bodyDeliveryIssue(bodyHasAccepts, bodySingle, prHeader)`. Pins the v1 body-based-delivery error when no PAYMENT-REQUIRED header.
7. The model guarantees `o.bodySingle == bodySingle`. Pins the single-requirements warn flag.
8. The model guarantees `o.bodyAccepts == bodyHasAccepts`. Pins the accepts-array pass flag.
9. The model guarantees `o.networkPresent == networkPresent`. Pins the network-id presence.
10. The model guarantees `o.networkCaip2 == networkCaip2`. Pins the CAIP-2 format flag.
11. The model guarantees `o.mixed == (o.v1c > 0 && o.v2c > 0)`. Pins MIGRATION_INCOMPLETE and the mixed-header error.
12. The model guarantees `o.declaredMismatch == (!declaredMatches(decl, o.inferred))`. Pins the declared-vs-wire warn.
13. The model guarantees `o.nothing == (o.v1c == 0 && o.v2c == 0 && !bodyPresent)`. Pins the nothing-to-lint error.
14. The model guarantees `o.errors == (if versionUnparseable then 1 else 0) + o.v1c + (if o.bodyIssue then 1 else 0) + (if o.mixed then 1 else 0) + (if o.nothing then 1 else 0)`. Pins output_payload.errors count.
15. The model guarantees `o.warnings == (if bodySingle then 1 else 0) + (if networkPresent && !networkCaip2 then 1 else 0) + (if o.declaredMismatch then 1 else 0)`. Pins output_payload.warnings count.
16. The model guarantees `o.passes == (if o.v2c > 0 then 1 else 0) + (if bodyHasAccepts then 1 else 0) + (if networkPresent && networkCaip2 then 1 else 0)`. Pins output_payload.passes count.
17. The model guarantees `o.score == scoreOf(o.errors, o.warnings)`. Pins output_payload.score; 100 - errors*15 - warnings*4 clamped to [0,100].
