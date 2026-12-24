# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.gross_revenue_day == Units(model, calls, avg) * price`.
2. The model guarantees `o.settlement_cost_day == (if batch && bs > 1.0 then (Txs(calls, bs) as real) * perTx else calls * perTx)`.
3. The model guarantees `o.batch_savings_pct == (if batch && bs > 1.0 && calls * perTx > 0.0 then ((((1.0 - ((Txs(calls, bs) as real) * perTx) / (calls * perTx)) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0)`.
4. The model guarantees `o.take_and_infra_day == o.gross_revenue_day * (rate / 100.0) + infra`.
5. The model guarantees `o.net_margin_day == o.gross_revenue_day - o.settlement_cost_day - o.take_and_infra_day`.
6. The model guarantees `o.net_margin_pct == (if o.gross_revenue_day > 0.0 then ((((o.net_margin_day / o.gross_revenue_day) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0)`.
7. The model guarantees `o.breakeven_calls_day == (if price * (1.0 - rate / 100.0) - o.settlement_cost_day / (if calls != 0.0 then calls else 1.0) > 0.0 then SomeInt(CeilR(infra / (price * (1.0 - rate / 100.0) - o.settlement_cost_day / (if calls != 0.0 then calls else 1.0)))) else NoInt)`.
8. The model guarantees `o.sensitivity == SensOf(BATCH_SIZES, 0, calls, perTx, o.gross_revenue_day, o.take_and_infra_day)`.
9. The model guarantees `o.rail == rail && o.batch == batch && o.batch_size == bs && o.currency == "USDC" && o.model == model && o.unit_price_minor == price`. Describes the older USDC-only entry point, not every tool result (see the claim).
10. The model guarantees `o.flags == (if priceMissing then [Unmetered] else []) + (if o.net_margin_pct < 0.0 then [NegativeMargin] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides every kernel default, the pricing-model token mapping, the missing-price test, the batch threshold and the zero-call divide guard from presence flags and values, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector, so the float-twin evidence is thin. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. Mutation note: 33 of 34 scored mutants killed.
