# EUDI Wallet Credential-Acceptance Readiness Checker

Educational EUDI Wallet readiness screening for synthetic PID, QEAA and EAA inputs against ARF v1.4 reference indicators. Flags selected input checks and gives conditional acceptance rules as reference; it does not verify credentials or determine compliance. Member-state wallet provision Dec 2026; Dec 2027 acceptance deadline for covered private relying parties.

- Page: https://ainumbers.co/chaingraph/art-13-eudi-wallet-credential-readiness-checker.html
- Markdown twin: https://ainumbers.co/chaingraph/art-13-eudi-wallet-credential-readiness-checker.md
- MCP tool: check_eudi_readiness (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- credential_type (string, required)
- format (string, required)
- issuer_country (string, optional)
- claims (object, optional)
- sd (boolean, optional)
- pop (boolean, optional)
- rev (boolean, optional)
- accred (any, optional)

## Outputs

- acceptance_ready (boolean, required)
- check_results (array, required)
- credential_type (string, required)
- fail_count (number, required)
- format (string, required)
- gaps (array, required)
- issuer_country (string, required)
- readiness_score (number, required)
- verdict (string, required)

## Sample

```json
{
  "credential_type": "eaa",
  "format": "sd_jwt_vc",
  "issuer_country": "DE",
  "sd": true,
  "pop": true,
  "rev": true
}
```

## Verify

Run the sample policy_parameters through MCP tool `check_eudi_readiness` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
