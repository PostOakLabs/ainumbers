# Proven properties

Partial proof.

When a change is exactly at a materiality threshold, the tool's computer arithmetic can put it just below, so the row is marked not material and no explanation is asked for. Example: a move from 854711 to 1025653.20 with a 20 percent threshold is not material in the tool and is material in the model. The same happens with an amount threshold: a move from 9384.92 to 9431.06 with a threshold of 46.14 is not material in the tool and is material in the model. The fields affected are is_material, requires_explanation, the material and explanation counts, all_material_explained, abs_change, pct_change, contribution and total_abs_movement.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

This tool compares two reporting periods supplied by the caller and marks material movements. It files nothing and does not check the figures or the explanations.

The properties state that an output equals a rule written in the same model.

1. Text fields are trimmed, and the dates and policy version are empty when nothing is left.
2. Cells are keyed by their trimmed line item; a cell with no key is skipped and a later value replaces an earlier one.
3. There is one variance row for each key, with the prior and current values where present.
4. The change is current less prior, and the percentage change is that change over the size of the prior value when the prior value is not zero.
5. A row is material when its change or percentage change reaches a threshold above zero, and it needs an explanation when material and none is listed.
6. Rows are sorted by the size of the change, largest first, and ranked from 1.
7. The summary counts the rows, the material rows and the rows needing explanation, adds the size of the movements, and says whether all material rows are explained.
8. The note text is fixed.
