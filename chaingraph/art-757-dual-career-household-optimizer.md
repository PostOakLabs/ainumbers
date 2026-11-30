# Dual-Career Household Optimizer

Dual-career household decision aid ported from ApexLogics Apex #92 (AL-99). Three coupled legs in one pass: (Tab 1) childcare break-even; total annual childcare from a per-child cost times child count, the gross salary at which a partner's after-tax contribution covers it (cost / (1 - combined effective tax rate/100)), the partner's after-tax net contribution, and the household after-tax income with both partners working versus one; (Tab 2) sabbatical true cost; direct income lost over the months out, lost employer 401k match on it, and a 10-year compounding opportunity cost of the reduced contribution track net of the direct loss already counted; (Tab 3) relocation; nominal household change between cities plus a cost-of-living-adjusted restatement of the destination household in origin dollars (origin COL / dest COL), and a heuristic re-employment break-even of 3 months of search per $10,000 of the lower-earning partner's pay cut. Tax above or at 100%, a zero-current household, or a zero destination COL return null legs with a DIV_ZERO_GUARD flag instead of the page's Infinity/NaN. The city cost-of-living index is the Apex page's own select table (UNGROUNDED, user-overridable); the BLS CES 2024 banner vintage is informational only; no numeric vintage constant enters the arithmetic (payload DIFFERS.md Rows 1-3, CITES.md U1).

- Page: https://ainumbers.co/chaingraph/art-757-dual-career-household-optimizer.html
- Markdown twin: https://ainumbers.co/chaingraph/art-757-dual-career-household-optimizer.md
- MCP tool: dual_career_optimizer (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- partnerASalary (number, required): Partner A gross salary, USD/yr (default 110000).
- partnerBSalary (number, required): Partner B gross salary, USD/yr (default 75000).
- combinedTaxRate (number, optional): Combined effective tax rate, percent (default 28; >=100 guards to null legs).
- annualChildcareCost (number, optional): Annual childcare cost per child, USD/yr (default 25000).
- numChildren (integer, optional): Children in childcare (default 1).
- sabbaticalSalary (number, required): Stepping-down partner salary, USD/yr (default 95000).
- sabbaticalReduction (number, optional): Work reduction, percent (default 100).
- sabbaticalMonths (number, optional): Sabbatical duration, months (default 12).
- match401k (number, optional): Employer 401k match, percent (default 4).
- incomeGrowthRate (number, optional): Annual growth rate, percent, for the 10-year opportunity leg (default 3).
- geoACurrentSalary (number, required): Partner A current salary, USD/yr (default 110000).
- geoANewSalary (number, required): Partner A post-move salary, USD/yr (default 120000).
- geoBCurrentSalary (number, optional): Partner B current salary, USD/yr (default 75000).
- geoBNewSalary (number, optional): Partner B post-move salary, USD/yr; 0 = no job lined up (default 65000).
- geoOriginCity (number, optional): Origin city COL index, NYC = 100 (default 100).
- geoDestCity (number, optional): Destination city COL index (default 75).
- asOf (string, optional): Explicit determinism parameter (ISO date/datetime); optional.

## Outputs

- tab1 (object, optional)
- tab2 (object, optional)
- tab3 (object, optional)
- compliance_flags (array, optional)
- warnings (array, optional)

## Sample

```json
{
  "partnerASalary": 110000,
  "partnerBSalary": 75000,
  "combinedTaxRate": 28,
  "annualChildcareCost": 25000,
  "numChildren": 1,
  "sabbaticalSalary": 95000,
  "sabbaticalReduction": 100,
  "sabbaticalMonths": 12,
  "match401k": 4,
  "incomeGrowthRate": 3,
  "geoACurrentSalary": 110000,
  "geoANewSalary": 120000,
  "geoBCurrentSalary": 75000,
  "geoBNewSalary": 65000,
  "geoOriginCity": 100,
  "geoDestCity": 75,
  "asOf": "2026-10-14"
}
```

## Verify

Run the sample policy_parameters through MCP tool `dual_career_optimizer` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
