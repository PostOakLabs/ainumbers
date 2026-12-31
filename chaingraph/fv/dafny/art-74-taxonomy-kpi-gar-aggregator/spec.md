# Proven properties

Partial proof.

It covers only inputs where activities and gar_numerator_items are lists without empty entries (the item list matters only for financial undertakings), the NACE code, alignment verdict and entity type are not infinite numbers, and all figures and percentages are finite and within the range the model can express.

Most of its properties state that an output equals a rule written in the same model.

Known limit of the tool: it divides the green asset ratio by the field called total assets instead of the separately supplied covered assets figure. Neither figure determines the right disclosure perimeter.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When green_asset_ratio lands on a half unit of its second decimal, the tool can give a result 0.01 away from the one proved here, for example 25.05 in the tool and 25.06 in the model.

The driver reads an empty activity or item as having no fields and turns each aligned marker into true or false outside the model.

This is technical documentation, not legal advice.

The properties state that an output equals a rule written in the same model.

1. kpi_breakdown has one row for each activity, with its NACE code, alignment verdict, whether it counts as aligned, and its turnover, capex and opex as numbers, 0 when absent.
2. An activity counts as aligned exactly when its verdict text starts with ALIGNED.
3. activity_count is the number of activities and aligned_count the number of aligned rows.
4. Each aligned percentage for turnover, capex and opex is the aligned sum as a percentage of the total sum, rounded to 2 decimals, and 0 when the total is not above 0.
5. For a credit institution or insurer, green_asset_ratio is the sum of the aligned item amounts as a percentage of total_assets, rounded to 2 decimals, and gar_detail carries that sum, total_assets, covered_assets and a fixed basis text; otherwise both are null.
6. entity_type is non-financial when absent, and the reference and note texts are fixed.
