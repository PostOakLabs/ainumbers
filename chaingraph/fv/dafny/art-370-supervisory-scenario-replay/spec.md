# Proven properties

1. The model guarantees `o.scenario == scenario_name`. Pins the baseline versus severely_adverse selection echo.
2. The model guarantees `o.capitals == capitalsFrom(starting_capital_cents, losses, ppnrs, tax_bp, distribution_cents)`. Pins the 13-quarter fixed-point capital walk.
3. The model guarantees `o.nets == netsFrom(losses, ppnrs, tax_bp)`. Pins quarterly PPNR less non-negative loss less tax.
4. The model guarantees `o.ending_capital_cents == lastOr(o.capitals, starting_capital_cents)`. Pins ending capital from the final walked quarter.
5. The model guarantees `o.trough_capital_cents == minOr(o.capitals, starting_capital_cents)`. Pins trough capital including the starting point.
6. The model guarantees `o.trough_index == troughIndex(o.capitals, starting_capital_cents)`. Pins the first strict-new-trough quarter, or -1 for none.
7. The model guarantees `o.ratios_scaled == mapRatios(o.capitals, rwa_mn) && o.trough_ratio_scaled == ratioScaled(o.trough_capital_cents, rwa_mn)`. Pins four-decimal capital ratios from exact cents.
