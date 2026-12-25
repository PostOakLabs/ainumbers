# Proven properties

Partial proof.

It does not cover these output fields: boundary_note, ratios.cet1_min_pct, ratios.slr_min_pct, ratios.tier1_min_pct, ratios.total_capital_min_pct, taxonomy_note.

It covers only inputs where tier1_capital_usd is supplied as a number.

Known limit: if the method 1 surcharge is sent as a negative number or as text together with a separate leverage buffer value, the calculator ignores the surcharge without a warning and tests against the buffer value instead, so the enhanced leverage check can pass when the surcharge should have set a higher requirement.

Known limit: the surcharge must be sent as a fraction (0.02 for 2 percent). If 2 is sent, the calculator accepts it, reports a required leverage ratio of 103 percent and flags a false shortfall.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields affected are cet1_capital_usd, additional_tier1_capital_usd, tier1_capital_usd, tier2_capital_usd, total_capital_usd, total_rwa_usd, total_leverage_exposure_usd, ratios.cet1_ratio_pct, ratios.tier1_ratio_pct, ratios.total_capital_ratio_pct and ratios.supplementary_leverage_ratio_pct. Example: the tool can report a tier 1 capital of 653108950.43 where the proved result is 653108950.44.

The properties state that an output equals a rule written in the same model.

1. The entity id, reporting period and constants version are returned, and the report form, schedule and final rule citation are fixed texts.
2. is_gsib is returned as true or false, and the enhanced leverage buffer applies only when it is true.
3. The capital, risk-weighted asset and leverage exposure amounts are returned rounded to two places.
4. total_capital_usd is tier 1 plus tier 2 capital, rounded to two places.
5. The CET1 and tier 1 ratios are those capital amounts divided by total risk-weighted assets, rounded to six places, or 0 when those assets are not above 0.
6. The total capital ratio is total_capital_usd divided by total risk-weighted assets, rounded to six places, or 0 when those assets are not above 0.
7. The supplementary leverage ratio is tier 1 capital divided by total leverage exposure, rounded to six places, or 0 when the exposure is not above 0.
8. Each of the four minimum checks passes exactly when its rounded ratio is at least the minimum.
9. For a GSIB the buffer is half the method 1 surcharge rounded to six places; without a surcharge it is the declared buffer; for others it is 0.
10. The required leverage ratio, reported only for a GSIB that declares a surcharge or a buffer, is the minimum plus the buffer, rounded to six places.
11. A GSIB that declares neither is refused with a named message and fails the enhanced leverage check; an institution that is not a GSIB passes it; otherwise it passes exactly when the leverage ratio is at least the required ratio.
12. The buffer source and the surcharge are reported from the values declared.
