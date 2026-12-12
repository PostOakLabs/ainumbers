# Ijarah IMBT Rental Schedule

Computes a month-by-month rental schedule for an ijarah lease that ends with the lessee owning the asset, against one pinned authority profile: the Malaysian regulator's Ijarah policy document, paragraphs 14, 16 and 22. Rental is fixed at inception on a fixed basis, a benchmark basis or a hybrid of the two; a benchmark-determined rental requires a floor and a cap and every benchmark-determined component is clamped into them; a rental revision without a declared mutual agreement is refused as a unilateral increase. Ownership-risk maintenance and takaful cost lines are shown as lessor lines, takaful is required unless a declared conventional-insurance circumstance is supplied with its own cost line, and a schedule with neither is refused. An optional total-loss event models the two branches: with a proven lessee fault the rent continues and restoration sits with the lessee; without it the rent stops from the loss month and takaful proceeds belong to the lessor. Ownership transfer is output as a separate post-lease event by sale at a declared price, conditional hibah, or wa'd to hibah; a wa'd to purchase triggered by anything other than default or breach of terms is refused. Amounts are integer minor units with round-half-even per month. Out of scope in v1: forward ijarah, sub-lease, leaseback, advance or deferred rental timing, and any authority other than the pinned profile, which is refused by name. Outputs are arithmetic and rule checks against the cited text, not a fatwa, Shariah certification, legal opinion or regulatory approval.

- Page: https://ainumbers.co/chaingraph/art-856-ijarah-imbt-schedule.html
- Markdown twin: https://ainumbers.co/chaingraph/art-856-ijarah-imbt-schedule.md
- MCP tool: compute_ijarah_imbt_schedule (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- authority (string,null, optional)
- asset_cost_minor_units (integer, required)
- tenor_months (integer, required)
- rental_basis (string, required)
- transfer_mode (string, required)
- margin_bp (integer,null, optional)
- floor_rental_minor_units (integer,null, optional)
- cap_rental_minor_units (integer,null, optional)
- benchmark_path_bp (array,null, optional)
- fixed_component_minor_units (integer,null, optional)
- maintenance_minor_units_per_month (integer,null, optional)
- takaful_minor_units_per_month (integer,null, optional)
- insurance_minor_units_per_month (integer,null, optional)
- conventional_insurance_exception (string,null, optional)
- total_loss_month (integer,null, optional)
- lessee_fault (boolean,null, optional)
- takaful_recovery_minor_units (integer,null, optional)
- transfer_price_minor_units (integer,null, optional)
- wad_purchase_trigger (string,null, optional)
- mutual_revision_agreed (boolean,null, optional)
- rental_revisions (array,null, optional)

## Outputs

- asset_cost_minor_units (string,null, required)
- authority (string,null, required)
- domain_errors (array, required)
- exception_used (object,null, required)
- mutual_revision_agreed (boolean,null, required)
- not_a_shariah_ruling (boolean, required)
- refusal_code (string,null, required)
- rental_basis (string,null, required)
- rounding_rule (string,null, required)
- schedule (array, required)
- tenor_months (number,null, required)
- total_loss (object,null, required)
- totals (object,null, required)
- transfer (object,null, required)
- valid_input (boolean, required)
- warnings (array, required)

## Sample

```json
{
  "asset_cost_minor_units": 100000000,
  "tenor_months": 60,
  "rental_basis": "fixed",
  "margin_bp": 315,
  "maintenance_minor_units_per_month": 25000,
  "takaful_minor_units_per_month": 40000,
  "transfer_mode": "sale",
  "transfer_price_minor_units": 1000000
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_ijarah_imbt_schedule` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
