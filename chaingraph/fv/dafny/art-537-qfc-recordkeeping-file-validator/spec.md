# Proven properties

Warning: an empty file checked against control totals of zero passes (auto_pass). The tool checks the shape of the rows and ties four totals; it does not check that the file is complete, and it holds no table of contract-type or currency codes.

The properties state that an output equals a rule written in the same model.

1. supplied_row_count is the number of entries of file_records, and every row either conforms or has exactly one error; position_count is the number of conforming rows.
2. file_structure_errors has one entry per failing row, in row order, with the row reference, the position identifier and the first missing or malformed field (position_id for a repeated position), and the stated reason, which for a repeat names the earlier conforming row.
3. distinct_counterparty_count is the number of different counterparty identifiers on conforming rows.
4. The notional and collateral totals are the sums over conforming rows, added in row order as the tool adds them, and are the exact sums when these are below 2^53.
5. control_totals_supplied is true exactly when control_totals is an object, which is then echoed.
6. Without control totals there are no mismatches and no gate policy, and the execution state is did_not_run with its reason. With them the state is ran, and the gate is review_required if any row has an error, otherwise escalate if any total does not tie, otherwise auto_pass.
7. mismatches lists, in a fixed field order, exactly those of the four control totals that are missing, malformed or different from the file total, with both values and the reason; totals_mismatch is true exactly when the list is not empty.
8. as_of_date, institution_ref, every sentence of the rationale and the fixed texts follow from the input by the rules written in the model.
