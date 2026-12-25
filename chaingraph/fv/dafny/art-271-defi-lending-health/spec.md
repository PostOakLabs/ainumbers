# Proven properties

Partial proof.

It covers only inputs where no numeric field has a magnitude above 9007199254740991 and no computed ratio overflows.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. Raw inputs carry kind, truthiness, lowercased string and a Number conversion result; ConversionError marks a numeric conversion that fails.
2. TypeError is true when protocol is truthy and not a string, or when any of the six numeric fields collateral_value_usd, debt_value_usd, collateral_price_usd, liquidation_threshold_pct, liquidation_bonus_pct, collateral_amount fails number conversion.
3. Outside is true when TypeError is false and some raw number has finite magnitude above 9007199254740991.0, or a computed ratio, health factor, LTV, liquidation base or distance base overflows beyond Max64.
4. Payload is true exactly when TypeError is false and Outside is false.
5. In Payload, protocol is the lowercased protocol string when protocol is truthy, else "aave".
6. Protocol rows give threshold, bonus, ratio mode and mechanism: morpho 86.0 and 3.5 with mev_auction, fluid 90.0 and 2.0 with continuous, both non-ratio.
7. sky is 170.0 and 13.0 with dutch_auction in ratio mode; liquity_v2 is 110.0 and 10.0 with dutch_auction in ratio mode; aave is 83.0 and 5.0 with fixed_bonus.
8. constructor or __proto__ gives NonNumeric threshold and bonus, non-ratio mode, and Absent mechanism and note.
9. liquidation_threshold_pct is clamped between 1.0 and 500.0 and liquidation_bonus_pct to at least 0.0; non-finite values become NonNumeric; defaults come from the protocol row.
10. collateral_price_usd p is max(0.000001, value or 0.0), where a non-finite or absent input uses the default 2000.0.
11. collateral_amount a is max(0.0, value or 0.0), where a non-finite or absent input uses the default collateral divided by price.
12. In Payload, collateral_value_usd is the input value, or 10000.0 when absent or non-finite, clamped at 0.0, rounded half up to two decimals as floor(v * 100 + 0.5) / 100; debt_value_usd does the same with default 5000.0.
13. In Payload, health_factor is 9999.0 when debt is 0.0 or less, else 0.0 when threshold is non-numeric, else the health formula rounded half up to six decimals twice.
14. The Aave-style formula is collateral times threshold divided by 100.0 then divided by debt; ratio mode is collateral divided by debt times 100.0 then divided by threshold.
15. health_status is "SAFE" when Hf is at least 2.0, "WATCH" when at least 1.25, "WARNING" when at least 1.0, else "LIQUIDATABLE".
16. current_ltv_pct is debt divided by collateral times 100.0 rounded half up to four decimals when both are positive, else 0.0.
17. liquidation_threshold_pct is the threshold value rounded half up to four decimals when finite, else 0.0.
18. liquidation_bonus_pct is the bonus value rounded half up to four decimals when finite, else 0.0.
19. liquidation_price_usd is NonNumeric when amount or debt is 0.0 or less; else Finite of the liquidation price formula rounded half up to six decimals, using 0.0 when threshold is non-numeric.
20. The liquidation price is debt times threshold divided by 100.0 then divided by amount in ratio mode, else debt divided by amount times threshold divided by 100.0.
21. distance_to_liquidation_pct is NonNumeric when amount or debt is 0.0 or less; else Finite of price minus liquidation price divided by price times 100.0, rounded half up to four decimals.
22. buffer_to_liquidation_pct is max(0.0, (Hf - 1.0) / max(0.001, Hf) * 100.0) rounded half up to four decimals.
23. borrow_capacity_usd is 0.0 when threshold is non-numeric; else the larger of 0.0 and collateral times threshold over 100.0 minus debt (or collateral divided by threshold over 100.0 in ratio mode), rounded half up to two decimals.
24. liquidation_penalty_usd is debt times bonus divided by 100.0 rounded half up to two decimals.
25. liquidation_mechanism and liquidation_mechanism_note are the mechanism and note texts of the protocol row, which are Absent for constructor or __proto__.
26. table_version is "DEFI-LENDING-PROTOCOLS-2024".
27. table_source, regulatory_basis, pii_note and not_financial_advice equal their fixed constant texts.
28. flags starts with LIQUIDATABLE when Hf is under 1.0, CRITICAL_RISK under 1.1, HIGH_LIQUIDATION_RISK under 1.25, ELEVATED_RISK under 1.5, else empty.
29. flags then adds ABOVE_LIQ_THRESHOLD when threshold is finite, ratio mode is off, and current_ltv_pct is above the threshold value.
