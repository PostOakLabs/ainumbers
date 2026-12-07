# Private-Input Reserves Cover Outstanding Check

Pilot private-input predicate: 16 committed reserve slots, tagged by the eight GENIUS Act 4(a)(1)(A) categories, must cover the committed payment stablecoins outstanding. OCG section 25: inputs are sha256-salted@1 commitments, the receipt holds only the yes/no verdict. Integer only, no haircut, witness is 16 slots of 20 digits. Not proof reserves exist, are unencumbered, approved, or free of 4(a)(2) rehypothecation, nor the Act monthly report. Proof deferred; result is a preview, not a receipt.

- Page: https://ainumbers.co/chaingraph/art-809-check-reserves-cover-outstanding-private.html
- Markdown twin: https://ainumbers.co/chaingraph/art-809-check-reserves-cover-outstanding-private.md
- MCP tool: check_reserves_cover_private (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- reserves (array, required): private: held by the data owner, computed locally, never transmitted. Exactly 16 reserve slots; category 00 is empty (amount all zeros).
- outstanding (object, required): private: supplied by the data owner, computed locally, never transmitted. Payment stablecoins outstanding.
- reserves_salt (string, required): private: held by the data owner, computed locally, never transmitted. Hex salt for the reserves commitment, 64+ chars, differs from outstanding_salt.
- outstanding_salt (string, required): private: held by the data owner, computed locally, never transmitted. Hex salt for the outstanding commitment, 64+ chars, differs from reserves_salt.
- unit (string, required): Public label for the minor unit, 1 to 16 letters, digits or underscores.
- as_of (string, required): Public statement date, YYYY-MM-DD.

## Outputs

- as_of (string, required)
- basis (string, required)
- not_legal_advice (string, required)
- privacy_note (string, required)
- reserves_cover_outstanding (boolean, required)
- unit (string, required)

## Sample

```json
{
  "reserves_commitment": "sha256:664c25bf9c80224db5a7c60381848bc9c7873fa5eaed7c89ef961edcb274e627",
  "outstanding_commitment": "sha256:4fd2372a5f01790e4056e22d5e2e2f326f08db6df20767bfc87d23472bf106cb",
  "unit": "USD_cents",
  "as_of": "2026-10-31",
  "citation": "GENIUS Act (Pub. L. 119-27) section 4(a)(1)(A): reserves backing outstanding payment stablecoins on an at least 1 to 1 basis, in the reserve categories listed in (i) to (viii)."
}
```

## Verify

Run the sample policy_parameters through MCP tool `check_reserves_cover_private` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.

## Covered

Obligations of the cited rule text that this tool implements, each with test vectors on both the passing and the refusing side:

- O1: a permitted payment stablecoin issuer must maintain identifiable reserves backing its outstanding payment stablecoins on an at least 1 to 1 basis

## Not covered

Obligations of the cited rule text that this tool does not implement:

- O2: which assets may occupy a slot is a declared input: the predicate sums slot totals and never inspects asset type, so the coins-and-currency category has no kernel-side test
- O3: the predicate sums slot totals and never inspects asset type, so the demand-deposit category has no kernel-side test
- O4: the predicate sums slot totals and never inspects asset type or maturity, so the 93-day Treasury category has no kernel-side test
- O5: repo transactions are not modeled: the predicate sums slot totals and never inspects the backing arrangement
- O6: reverse-repo structures (tri-party, centrally cleared, bilateral creditworthiness) are not modeled: the predicate sums slot totals only
- O7: government money market fund holdings are not modeled: the predicate sums slot totals and never inspects fund registration or underlying assets
- O8: regulator-approved additional assets are not modeled: the predicate has no approval channel, slots are tagged by the fixed eight categories
- O9: tokenized-form legality is not modeled: tokenized slots are summed like any other and no compliance check exists
