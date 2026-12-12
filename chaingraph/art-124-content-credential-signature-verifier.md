# Content Credential Signature Verifier

Deterministic policy core over a caller-attested signature result. Fail-closed on required inputs and allowlisted: alg and revocation_status are required, and the revocation attestation is an allowlist, so only the exact string 'good' accepts ('revoked', a case variant, 'unknown', an empty or junk string, an absent, null or non-string value refuses with REVOCATION_STATUS_NOT_GOOD); cert_not_expired must be the exact boolean true; the verdict also requires the declared alg to be on the allowlist, so a signature over an unlisted algorithm is refused rather than merely flagged. The caller performs the COSE_Sign1 signature check over the manifest bytes with the declared alg (Ed25519/ES256/ES384/PS256) and attests the outcome via the required signature_verified input; the kernel does not re-verify. Trust-anchor membership, cert validity window, and revocation status are caller-supplied policy inputs: zero network, no OCSP. Emits ACCEPT or REFUSE verdict. The signature caveat travels inside the hashed output_payload (signature_verification: caller_attested); full in-guest verification returns in a separate accelerated-guest row.

- Page: https://ainumbers.co/chaingraph/art-124-content-credential-signature-verifier.html
- Markdown twin: https://ainumbers.co/chaingraph/art-124-content-credential-signature-verifier.md
- MCP tool: verify_content_credential_signature (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- alg (string, required)
- signature_verified (boolean, required): result of the caller's signature check over the manifest bytes with the declared alg; the kernel does not re-verify
- trust_anchor_match (boolean, required)
- cert_not_expired (boolean, optional): expiry attestation; only the exact boolean true supports chain trust, and an absent, null, numeric or string value refuses
- revocation_status (string, required): allowlist: only the exact value 'good' can accept; 'revoked', 'unknown', empty or junk strings refuse with REVOCATION_STATUS_NOT_GOOD

## Outputs

- signature_verified (boolean, optional)
- signature_verification (string, optional)
- caveats (array, optional)
- chain_trusted (boolean, optional)
- alg (string,null, optional)
- alg_allowed (boolean, optional)
- verdict (string, optional)

## Sample

```json
{
  "alg": "Ed25519",
  "signature_verified": true,
  "trust_anchor_match": true,
  "cert_not_expired": true,
  "revocation_status": "good"
}
```

## Verify

Run the sample policy_parameters through MCP tool `verify_content_credential_signature` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
