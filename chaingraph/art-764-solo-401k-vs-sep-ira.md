# Solo 401(k) vs. SEP-IRA Optimizer

Estimates contributions for a self-employed person comparing a Solo 401(k), an ordinary employer-funded SEP-IRA, and a SIMPLE IRA using the selected 2026 or 2027 dollar limits. The SEP estimate uses 20% of net self-employment profit after the estimated deductible half of self-employment tax, up to the annual SEP dollar cap. The Solo 401(k) estimate excludes modeled eligible catch-up from the section 415(c) dollar calculation. The SIMPLE estimate uses the general salary-reduction limit and a 2% nonelective employer contribution. Outputs name the largest modeled amount and the modeled binding limits. This is not a contribution or deduction limit determination: the model uses a flat SE-tax rate, does not apply the Social Security wage base or the $400 SE-tax floor, and does not implement the reduced Solo employer rate, the section 415(c) compensation test, the annual compensation cap, full outside-plan coordination, Roth catch-up rules, or SARSEP rules. Tax savings are illustrative at the rate entered, not a deduction calculation. Amounts use floor-rounded integer cents.

- Page: https://ainumbers.co/chaingraph/art-764-solo-401k-vs-sep-ira.html
- Markdown twin: https://ainumbers.co/chaingraph/art-764-solo-401k-vs-sep-ira.md
- MCP tool: compare_solo401k_sep_simple (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- tax_year (integer, required): Four-digit tax year selecting the pinned IRS limit table (2026 and 2027). An input, never a clock; other years are refused.
- net_income_usd_cents (integer, required): Net self-employment profit in integer cents, 1..20000000000. Zero is refused (Apex silently defaulted 0 to 120000; DIFFERS D2).
- age (integer, required): Age at end of tax year, 18..120. Decides the 414(v) and SECURE 2.0 catch-up bands; band edges pinned by boundary fixtures.
- marginal_rate_bp (integer, required): Marginal rate in basis points of one, 0..10000 (2400 = 24%). Zero is honoured; Apex coerced 0 to 24% (DIFFERS D5).
- existing_employer_plan (boolean, required): Boolean. Echoed and flagged, never used in the arithmetic (Apex read it and ignored it; DIFFERS D4).
- existing_deferrals_cents (integer, required): Elective deferrals already made to an outside employer plan this year, 0..72000000; reduces 402(g) deferral room.

## Sample

```json
{
  "tax_year": 2026,
  "net_income_usd_cents": 24000000,
  "age": 55,
  "marginal_rate_bp": 3200,
  "existing_employer_plan": true,
  "existing_deferrals_cents": 1000000
}
```

## Verify

Run the sample policy_parameters through MCP tool `compare_solo401k_sep_simple` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
