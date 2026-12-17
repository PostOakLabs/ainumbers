# Proven properties

1. The model guarantees `o.royalty == (sale * bps) / 10000`. Pins computed_royalty_amount: the exact floored BigInt quotient (Dafny int division on non-negative operands is the same floor).
2. The model guarantees `o.range_verdict == rangeVerdictOf(bps)`. Pins findings.0.verdict on the accepted branch: CONSISTENT when bps <= 10000 else INCONSISTENT.
3. The model guarantees `o.match_verdict == matchVerdictOf(claim_has, claim, o.royalty)`. Pins findings.1.verdict: absent claim is INDETERMINATE, equal claim is CONSISTENT, otherwise INCONSISTENT.
4. The model guarantees `o.overall == overallOf(o.valid, o.range_verdict, o.match_verdict)`. Pins overall_determination: any INCONSISTENT wins, else any INDETERMINATE wins, else CONSISTENT.
5. The model guarantees `o.valid == (sale_ok && bps_ok && claim_ok)`. Pins the validation gate: a malformed supplied claim also makes the whole result indeterminate.
6. The model guarantees `o.sale_price == (if sale_ok then Str(sale_str) else NoStr)`. Pins sale_price echo, null when unparseable or absent.
7. The model guarantees `o.bps_echo == (if bps_ok then Str(bps_str) else NoStr)`. Pins royalty_fraction_bps echo, null when unparseable or absent.
8. The model guarantees `o.claim_echo == (if claim_has then Str(claim_str) else NoStr)`. Pins claimed_royalty_amount echo, null when absent or not accepted.
9. The model guarantees `o.receiver == (if receiver_ok then Str(receiver) else NoStr)`. Pins receiver echo, null when absent or blank.
10. The model guarantees `o.pct_echo == (if o.valid then Str(pct) else NoStr)`. Pins effective_royalty_pct, null on the indeterminate branch.
11. The model guarantees `o.valid ==> ((o.range_verdict == "INCONSISTENT") == (bps > 10000))`. Restates S2 on the accepted branch, kept only if gates want it.
