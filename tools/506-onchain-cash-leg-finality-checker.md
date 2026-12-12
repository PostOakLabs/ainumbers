# On-Chain Cash-Leg Finality Checker

Validate USDC/deposit-token cash-leg finality, reserve attestation, and GENIUS Act / MiCA compliance for Canton settlement. Emits a finality_verdict and GENIUS PPSI / MiCA EMT conformance flags.

- Page: https://ainumbers.co/tools/506-onchain-cash-leg-finality-checker.html
- Markdown twin: https://ainumbers.co/tools/506-onchain-cash-leg-finality-checker.md
- MCP tool: check_cash_leg_finality (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- cash_leg_type (string, required): Type of on-chain cash instrument.
- amount (number, required): Settlement amount in stated currency.
- currency (string, required)
- finality_model (string, required): Cash-leg finality mechanism. Assessed against CPMI-IOSCO PFMI Principles 8 and 12.
- jurisdiction (string, required): Regulatory jurisdiction. us → GENIUS Act reserve test (enacted, not yet effective until 2027-01-18); eu → MiCA Title III check.
- reserve_attestation_available (boolean, optional): Reported only. Never relaxes the reserve test.
- outstanding_tokens (number, optional): Payment stablecoins outstanding, in USD. Required for the US reserve test: reserves must be at least 1 to 1 against this figure.
- reserve_cash_usd (number, optional): Clause (i): US coins and currency, or money in a Federal Reserve Bank account, in USD.
- reserve_deposits_usd (number, optional): Clause (ii): demand or withdrawable-on-request deposits or insured shares at an insured depository institution, in USD.
- deposits_at_insured_institution (boolean, optional): Clause (ii) condition: the deposits sit at an insured depository institution. Required for clause (ii) amounts to count.
- reserve_treasuries_usd (number, optional): Clause (iii): Treasury bills, notes or bonds, in USD.
- treasuries_max_maturity_days (number, optional): Clause (iii) condition: longest remaining (or at-issue) maturity held, in days. Must be 93 or less for the amount to count.
- reserve_repo_usd (number, optional): Clause (iv): money received under overnight repurchase agreements with the issuer as seller, in USD.
- repo_overnight (boolean, optional): Clause (iv) condition: the repurchase agreements have an overnight maturity.
- repo_collateral_max_maturity_days (number, optional): Clause (iv) condition: longest maturity of the backing Treasury bills, in days. Must be 93 or less.
- reserve_reverse_repo_usd (number, optional): Clause (v): overnight reverse repurchase agreements with the issuer as purchaser, in USD.
- reverse_repo_overnight (boolean, optional): Clause (v) condition: overnight maturity, collateralised by Treasuries on an overnight basis.
- reverse_repo_overcollateralized (boolean, optional): Clause (v) condition: overcollateralised in line with standard market terms.
- reverse_repo_structure (string, optional): Clause (v) condition: how the reverse repo is cleared. Only tri_party, centrally_cleared and bilateral_creditworthy count.
- reserve_mmf_usd (number, optional): Clause (vi): registered investment company or registered Government money market fund shares, in USD.
- mmf_invested_solely_in_clauses_i_to_v (boolean, optional): Clause (vi) condition: invested solely in assets described in clauses (i) through (v).
- reserve_other_federal_usd (number, optional): Clause (vii): any other similarly liquid Federal Government-issued asset, in USD.
- other_federal_regulator_approved (boolean, optional): Clause (vii) condition: approved by the primary Federal payment stablecoin regulator.
- reserve_tokenized_usd (number, optional): Clause (viii): a reserve described in clause (i), (ii), (iii), (vi) or (vii) held in tokenized form, in USD.
- tokenized_complies_with_law (boolean, optional): Clause (viii) condition: the tokenized reserve complies with all applicable laws and regulations.
- tokenized_underlying_clause (string, optional): Clause (viii) condition: which underlying clause the tokenized reserve represents. Clauses (iv) and (v) are not tokenizable under (viii).
- reserve_other_usd (number, optional): Holdings outside clauses (i) through (viii). Any amount here fails the reserve test with a named finding.
- depeg_defined (boolean, optional)
- depeg_threshold (number, optional): Depeg circuit-breaker trigger % (default 0.5). >1.0 → DEPEG_THRESHOLD_WIDE.
- redemption_window (string, optional)

## Outputs

- verdict (string, optional)
- finality_flag (string, optional)
- genius_status (string, optional)
- mica_status (string, optional)
- compliance_flags (object, optional)
- mandate_type (string, optional)

## Sample

```json
{
  "finality_model": "atomic_dvp_bound",
  "jurisdiction": "us",
  "reserve_attestation_available": true,
  "outstanding_tokens": 1000000,
  "reserve_cash_usd": 600000,
  "reserve_deposits_usd": 0,
  "deposits_at_insured_institution": true,
  "reserve_treasuries_usd": 350000,
  "treasuries_max_maturity_days": 93,
  "reserve_repo_usd": 50000,
  "repo_overnight": true,
  "repo_collateral_max_maturity_days": 90,
  "reserve_reverse_repo_usd": 0,
  "reverse_repo_overnight": true,
  "reverse_repo_overcollateralized": true,
  "reverse_repo_structure": "tri_party",
  "reserve_mmf_usd": 0,
  "mmf_invested_solely_in_clauses_i_to_v": true,
  "reserve_other_federal_usd": 0,
  "other_federal_regulator_approved": false,
  "reserve_tokenized_usd": 0,
  "tokenized_complies_with_law": true,
  "tokenized_underlying_clause": "clause_iii",
  "reserve_other_usd": 0,
  "depeg_bps": 2,
  "redemption_window": "t0"
}
```

## Verify

Run the sample policy_parameters through MCP tool `check_cash_leg_finality` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
