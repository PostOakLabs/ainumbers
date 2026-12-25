# Proven properties

Partial proof.

It covers only inputs where send_amount, provider_fee, fx_rate_used and fx_rate_mid have at most six decimal places and are no larger in size than 1000000000, and from_country and to_country are plain ASCII text or absent.

The tool can report that the 3 percent target is met when the proved result says it is not. This happens when the total cost falls exactly half way between two four-decimal values just above 3. Example: a send amount of 38 and a fee of 1.140019 cost 3.00005 percent; the tool shows 3 and meets_sdg_target true, and the proved result is 3.0001 and false. In testing, a total of exactly 3 percent was always reported as meeting the target.

Other rounding: cost figures can differ by 0.01 and percentages by 0.0001 (total_cost_pct, fx_margin_pct, cost_at_200_usd, cost_at_500_usd, vs_rpw_benchmark, vs_smart_avg, vs_sdg_target).

What is not checked: whether the fee and rates entered are true, whether the built-in World Bank figures are correct or current, and who the sender or recipient is.

Known limit: when either rate is missing or not above 0, the exchange rate margin counts as 0, so the total cost can be understated and the target reported as met.

The properties state that an output equals a rule written in the same model.

1. corridor is from_country, a hyphen, then to_country.
2. from_country and to_country are returned in capital letters, US and MX when absent; service_name is returned as given, or empty.
3. send_amount is returned as given, or 200 when missing.
4. fee_pct is the fee as a percentage of the send amount, rounded half up to 4 decimal places, and 0 when the send amount is not above 0.
5. fx_margin_pct is the mid rate minus the used rate, divided by the mid rate, as a percentage rounded half up to 4 places; it is 0 when that is negative or either rate is not above 0.
6. total_cost_pct is fee_pct plus fx_margin_pct.
7. rpw_benchmark_pct is the matching table row's average for a 200 dollar send when the send amount is at most 350, else its average for 500; without a matching row it is 6.36.
8. rpw_corridor_avg_200, rpw_corridor_avg_500 and rpw_service_count come from the matching table row and are empty without one.
9. smart_global_avg_pct is always 6.36 and sdg_target_pct always 3.
10. vs_rpw_benchmark, vs_smart_avg and vs_sdg_target are total_cost_pct minus the benchmark, minus 6.36 and minus 3.
11. meets_sdg_target is true exactly when total_cost_pct is at most 3.
12. cost_at_200_usd and cost_at_500_usd are the total cost percentage of 200 and of 500 dollars, rounded half up to the cent, and empty when the send amount is not above 0.
13. The guidance text, table version, table source, regulatory basis and privacy note are fixed texts.
