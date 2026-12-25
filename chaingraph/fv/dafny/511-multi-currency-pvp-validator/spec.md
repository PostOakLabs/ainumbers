# Proven properties

Partial proof.

It does not cover these output fields: atomicity_type (the default and lower-casing are done by the driver), legs (their values are not fixed by a proved property).

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The values of each leg (converted amount, reference rate and rate flag) are not fixed by any proved property; they are checked by comparison and at a few example values only.

Found in testing: when the implied rate is exactly 20 percent away from the reference rate, the tool can raise the rate flag and answer CONDITIONAL where exact arithmetic answers PASS.

The properties state that an output equals a rule written in the same model.

1. leg_count is the number of output legs, and is between 0 and 4.
2. total_notional_usd is the sum of notional_usd over the output legs.
3. saccr_fx_addon_usd is total_notional_usd multiplied by 0.04, rounded to 2 decimal places with halves rounded up.
4. atomicity_type, has_unwind_procedure and has_canton_leg are passed through from the values given to the model.
5. pfmi_p12_status is "PFMI_P12_COMPLIANT" when atomicity_type is "atomic_pvp" and has_canton_leg is true, "CONDITIONAL" when atomicity_type is "atomic_pvp" and has_canton_leg is false or "sequential_pvp", otherwise "NON_COMPLIANT".
6. herstatt_risk_status is "HERSTATT_RISK_ELIMINATED" when atomicity_type is "atomic_pvp" and has_canton_leg is true, "HERSTATT_RISK_REDUCED" when it is "atomic_pvp" and has_canton_leg is false, "HERSTATT_RISK_RESIDUAL" when it is "sequential_pvp", otherwise "HERSTATT_RISK_PRESENT".
7. finality_status is "FINALITY_CONFIRMED" when finality_type is "irrevocable_realtime", "FINALITY_EOD" when it is "irrevocable_eod", "FINALITY_PROVISIONAL" when it is "provisional", and empty otherwise.
8. When atomicity_type is "free_payment", verdict is "FAIL".
9. When atomicity_type is "atomic_pvp", has_canton_leg is true, finality_type is "irrevocable_realtime", has_unwind_procedure is true and no leg has rate_flag "PVP_RATE_IMPLAUSIBLE", verdict is "PASS".
10. verdict is "PASS", "CONDITIONAL" or "FAIL".
11. verdict is "PASS" only when finality_type is "irrevocable_realtime" and has_unwind_procedure is true.
12. verdict is "FAIL" only when pfmi_p12_status is "NON_COMPLIANT" and herstatt_risk_status is "HERSTATT_RISK_PRESENT".
13. pfmi_p12_status is "PFMI_P12_COMPLIANT" exactly when herstatt_risk_status is "HERSTATT_RISK_ELIMINATED".
