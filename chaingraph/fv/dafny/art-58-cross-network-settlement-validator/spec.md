# Proven properties

1. The model guarantees `o.verdict == verdictOf(mech)`. Pins output_payload.atomicity_verdict; 4 = atomic, 2 or 3 = partial, otherwise at-risk.
2. The model guarantees `o.cash_asset_mismatch == (cash_present && asset_present && cash_rank > asset_rank)`. Pins the cash to asset finality finding.
3. The model guarantees `o.fx_cash_mismatch == (fx_present && cash_present && fx_rank > cash_rank)`. Pins the fx to cash finality finding.
4. The model guarantees `o.unconditional_findings == (if o.verdict == "atomic" then 0 else empty_conditional_legs)`. Uses supplied leg summaries only (see the claim).
5. The model guarantees `o.finding_count == (if o.cash_asset_mismatch then 1 else 0) + (if o.fx_cash_mismatch then 1 else 0) + o.unconditional_findings`. Uses supplied leg summaries only (see the claim).
6. The model guarantees `o.settlement_risk_window_sec == riskWindow(o.verdict, timeout_sec)`. Uses whole-second timeouts; the tool also accepts fractional timeouts (see the claim).
7. The model guarantees `o.pvp_check == pvpCheck(pvp_required, mech)`. Pins output_payload.pvp_check.
8. The model guarantees `o.exposure_code == exposureCode(o.verdict)`. Pins residual_exposure class: 0 none, 1 limited, 2 open.
9. The model guarantees `o.non_atomic_flag == (o.verdict == "at-risk")`. Pins NON_ATOMIC_CROSS_NETWORK.
10. The model guarantees `o.finality_mismatch_flag == (o.cash_asset_mismatch || o.fx_cash_mismatch)`. Pins FINALITY_MISMATCH_ACROSS_LEGS.
11. The model guarantees `o.pvp_flag == (o.pvp_check == "PVP_AT_RISK")`. Pins PVP_NOT_GUARANTEED.
12. The model guarantees `o.pfmi_p12_flag == (o.verdict == "partial" || o.verdict == "at-risk")`. Pins PFMI_P12_DVP_RISK.
