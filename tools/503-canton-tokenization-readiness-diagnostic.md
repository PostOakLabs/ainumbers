# Canton Tokenization Readiness Diagnostic

12-question weighted diagnostic across six readiness domains for Canton Network pilots: settlement ops, custody, cash-leg, privacy, AML/KYA, and capital. Routes to the correct workflow chain based on gap scores.

- Page: https://ainumbers.co/tools/503-canton-tokenization-readiness-diagnostic.html
- Markdown twin: https://ainumbers.co/tools/503-canton-tokenization-readiness-diagnostic.md
- MCP tool: diagnose_canton_readiness (endpoint https://mcp.ainumbers.co/mcp)

## Outputs

- domain_scores (object,null, required)
- gaps (array, required)
- missing_answers (array, optional)
- total_score (number,null, required)
- verdict (string, required)

## Sample

```json
{
  "q1": "yes",
  "q2": "yes",
  "q3": "no",
  "q4": "no",
  "q5": "no",
  "q6": "no",
  "q7": "no",
  "q8": "no",
  "q9": "no",
  "q10": "no",
  "q11": "no",
  "q12": "no"
}
```

## Verify

Run the sample policy_parameters through MCP tool `diagnose_canton_readiness` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
