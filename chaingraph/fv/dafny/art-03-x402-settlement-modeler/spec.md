# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.recommended_rail == RailId(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile))`.
2. The model guarantees `o.finality_sec == Finality(BestInPrefix(5, amount, gasTier, payType, finalReq, cbProfile), finalReq)`.
3. The model guarantees `o.eligible_rails == IdSeq(SortedEligible(5, amount, gasTier, payType, finalReq, cbProfile))`.
4. The model guarantees `o.per_tx_fee_usd == RoundTo(PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier), 10000.0)`.
5. The model guarantees `o.monthly_cost_usd == RoundTo(PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real), 100.0)`.
6. The model guarantees `forall i :: 0 <= i < 5 ==> (Elig(i, amount, payType, finalReq) == EligCondition(i, amount, payType, finalReq))`. Pins eligible_rails, recommended_rail.
7. The model guarantees `forall i :: 0 <= i < 5 ==> (Score(i, amount, gasTier, payType, finalReq, cbProfile) == PerTx(i, amount, gasTier) * 10.0 + (Finality(i, finalReq) as real) / 3600.0 + (if !Elig(i, amount, payType, finalReq) then 10000.0 else 0.0) + (if cbProfile == 2 && RiskNone(i) then -2.0 else 0.0))`.
8. The model guarantees `0.0 <= o.per_tx_fee_usd`.
9. The model guarantees `0.0 <= o.monthly_cost_usd`.
10. The model guarantees `o.per_tx_fee_usd - 1.0 / 20000.0 <= PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier)`.
11. The model guarantees `PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) <= o.per_tx_fee_usd + 1.0 / 20000.0`.
12. The model guarantees `o.monthly_cost_usd - 1.0 / 200.0 <= PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real)`.
13. The model guarantees `PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real) <= o.monthly_cost_usd + 1.0 / 200.0`.

## Notes

Model note: three clauses of an earlier model were removed because each restated another clause by definition (the recommended rail, the finality seconds and the eligible rails were each stated twice, once through the winner index and once through its definition). Input defaults and the four enum classifications are decided inside the model. The twin driver reports whether each field was supplied and passes its raw value; it carries one reviewed conversion fix (the model returns a pair and the driver reads its second element). Twin note: only 3 vectors, none with an unsupplied or odd-type field. The driver rounds monthly_volume with Math.round and builds exact decimals from the JavaScript number text, so exponent-notation numbers are not converted. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors.
