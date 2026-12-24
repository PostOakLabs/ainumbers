# Proven properties

1. The model guarantees `o.fico_eligible == (fico >= 500)`. Pins output_payload.fico_eligible.
2. The model guarantees `o.max_ltv == maxLtv(fico)`. Pins output_payload.max_ltv_pct; 96.5 at 580+, 90 at 500-579, 0 below 500.
3. The model guarantees `o.ltv_eligible == (base == 0.0 || ltv <= o.max_ltv)`. Pins output_payload.ltv_eligible; zero base is treated as eligible.
4. The model guarantees `o.fha_eligible == (o.fico_eligible && o.ltv_eligible)`. Pins output_payload.fha_eligible, the eligible_base conjunction.
5. The model guarantees `o.ufmip_amount == r2(base * 0.0175)`. Pins output_payload.ufmip.amount.
6. The model guarantees `o.ufmip_rate_pct == 1.75`. Pins output_payload.ufmip.rate_pct, r4(0.0175*100).
7. The model guarantees `o.rate == annualRate(base, ltv, term)`. This uses the model's own rate table, which can differ from the tool (see the claim).
8. The model guarantees `o.annual_rate_pct == r4(o.rate * 100.0)`. This uses the model's rate table and is not guaranteed to match the tool.
9. The model guarantees `o.annual_amount == r2(base * o.rate)`. This uses the model's rate table and is not guaranteed to match the tool.
10. The model guarantees `o.monthly_amount == r4(o.annual_amount / 12.0)`. This uses the model's rate table and is not guaranteed to match the tool.
11. The model guarantees `o.duration == (if ltv <= 90.0 then "11_years" else "life_of_loan")`. Pins output_payload.annual_mip.duration.
12. The model guarantees `o.front_ok == ((front == 0.0 || front <= 31.0) || (front > 31.0 && front <= 40.0))`. Pins output_payload.dti.front_dti_ok, guideline or compensating factor.
13. The model guarantees `o.back_ok == ((back == 0.0 || back <= 43.0) || (back > 43.0 && back <= 57.0))`. Pins output_payload.dti.back_dti_ok.
14. The model guarantees `o.comp_factors == ((!(front == 0.0 || front <= 31.0) && (front > 31.0 && front <= 40.0)) || (!(back == 0.0 || back <= 43.0) && (back > 43.0 && back <= 57.0)))`. Pins output_payload.dti.compensating_factors_needed.
15. The model guarantees `o.front_actual == r2(front)`. Pins output_payload.dti.front_end_actual_pct.
16. The model guarantees `o.back_actual == r2(back)`. Pins output_payload.dti.back_end_actual_pct.
17. The model guarantees `o.base == base`. Pins output_payload echo of the resolved base loan.
18. The model guarantees `o.ltv == ltv`. Pins the resolved LTV echo.
19. The model guarantees `o.term == term`. Pins the resolved term_years echo.
20. The model guarantees `o.fico == fico`. Pins the resolved fico_score echo.
