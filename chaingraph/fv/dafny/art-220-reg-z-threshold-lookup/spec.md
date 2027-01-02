# Proven properties

Known limits of the tool: when no table is given, the tool answers for the QM points-and-fees table. A year that is missing or is not a number is answered as 2026, an empty or null year is read as 0, and a year with decimals is rounded to the nearest whole year. Check the table and year shown in the result before relying on the figures.

This is technical documentation, not legal advice. The tool returns figures stored in the tool; check them against the current published rule.

The properties state that an output equals a rule written in the same model.

1. The year is the number read from the input, or 2026 when that is not a finite number, rounded half up to a whole number.
2. The table is the supplied table value as text, or qm_points_fees when the value is missing or empty.
3. The error is unknown_table for a table other than qm_points_fees, hoepa, hpml and card_penalty, year_not_in_table for one of those tables with a year outside 2021 to 2026, and absent otherwise.
4. For a known table and year, the citation and the effective date are those of the stored row for that table and year, and the card penalty table also returns that row's note.
5. The threshold figures returned are the named values of the stored row for that table and year, and none are returned for an unknown table or year.
6. The list of valid tables is returned exactly when the table is unknown, and the list of years 2021 to 2026 exactly when the table is known.
7. The note lists the supported tables for an unknown table, states the years held for a year outside them, and otherwise asks the reader to verify the latest rule.
8. The regulatory basis is returned exactly for a known table and year.
