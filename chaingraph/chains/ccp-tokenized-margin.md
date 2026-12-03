# CCP Tokenized-Margin Acceptance Evidence

Three-step composed evidence chain for a clearing member posting tokenized collateral as margin to a central counterparty. Step 1 applies the caller's versioned acceptable-collateral haircut table, for example a CCP's published schedule, to the tokenized items and returns the haircut-adjusted collateral total and net exposure. Step 2 builds the conditional-relief collateral receipt: a per-condition PASS/FAIL/UNDECIDABLE verdict against the caller's own versioned condition set, such as the CFTC tokenized-collateral guidance, a CFTC no-action letter or the SEC staff no-action letter to DTC, plus a version-staleness check, the applicable capital charge and the revocation-exposure figure. Step 3 compares two central counterparties' published quantitative disclosures. Every input is caller-asserted: the chain shows the declared conditions were checked against the declared facts, not that the facts are true.

- Page: https://ainumbers.co/chaingraph/chains/ccp-tokenized-margin.html
- Markdown twin: https://ainumbers.co/chaingraph/chains/ccp-tokenized-margin.md

## Workflow chain: CCP Tokenized-Margin Acceptance Evidence

Three-step composed evidence chain for a clearing member posting tokenized collateral as margin to a central counterparty. Step 1 applies the caller's versioned acceptable-collateral haircut table, for example a CCP's published schedule, to the tokenized items and returns the haircut-adjusted collateral total and net exposure. Step 2 builds the conditional-relief collateral receipt: a per-condition PASS/FAIL/UNDECIDABLE verdict against the caller's own versioned condition set, such as the CFTC tokenized-collateral guidance, a CFTC no-action letter or the SEC staff no-action letter to DTC, plus a version-staleness check, the applicable capital charge and the revocation-exposure figure. Step 3 compares two central counterparties' published quantitative disclosures. Every input is caller-asserted: the chain shows the declared conditions were checked against the declared facts, not that the facts are true.

Domain: Digital-Asset Rails

### Steps

1. art-444-collateral-haircut-engine
   collateral_adjusted_total and net_exposure report the haircut-adjusted collateral value under the caller's versioned haircut table.
2. art-514-conditional-relief-collateral-receipt
   all_conditions_met and applicable_capital_charge record whether every declared relief condition held for the accepted collateral before the CCP disclosure comparison.
3. art-528-cross-ccp-pqd-comparator
   fully_available_field_count and source_citations are the chain output: the published CCP disclosure fields compared alongside the acceptance evidence.

### Chain verify

Run the workflow through the MCP server (run_chain at https://mcp.ainumbers.co/mcp) and check each step receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.

### Ask your agent

Question: Were the relief conditions evidenced against the version of the letter this tokenized collateral was accepted under?
Run the AINumbers MCP tool `run_chain` with {"chain":"ccp-tokenized-margin"} and read `art-514-conditional-relief-collateral-receipt.version_stale`.
Re-run with `inputs` for `art-514-conditional-relief-collateral-receipt`, reusing the values that result echoed, with `relied_on_version` set to "CFTC-25-39-2025-01-01". Compare the same field.
Verify: call `verify_execution_hash` (https://mcp.ainumbers.co/mcp) with `claimed_hash` set to `composite_execution_hash` and the full `composite_artifact`.
Ledger, for a human re-check: https://ledger.ainumbers.co/
PII rule: send synthetic or anonymised inputs only. The MCP server runs these kernels and logs no payloads.
Chain page: https://ainumbers.co/chaingraph/chains/ccp-tokenized-margin.html
