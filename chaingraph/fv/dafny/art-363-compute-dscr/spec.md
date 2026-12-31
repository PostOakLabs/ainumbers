# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.basic_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR((((ebitda / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
2. The model guarantees `o.cash_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(((((ebitda - max0(capexR) - max0(taxesR)) / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
3. The model guarantees `o.fcf_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(((((ebitda - max0(capexR) - wc - max0(taxesR)) / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
4. The model guarantees `o.fccr == (if (max0(interestR) + max0(leasesR) + max0(principalR)) > 0.0 then SomeR(((((ebitda + max0(leasesR)) / (max0(interestR) + max0(leasesR) + max0(principalR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
5. The model guarantees `o.icr_ebit_basis == (if max0(interestR) > 0.0 then SomeR((((ebit / max0(interestR)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
6. The model guarantees `o.icr_ebitda_basis == (if max0(interestR) > 0.0 then SomeR((((ebitda / max0(interestR)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
7. The model guarantees `o.net_leverage == (if ebitda > 0.0 then SomeR(((((max0(totalDebtR) - max0(cashR)) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
8. The model guarantees `o.gross_leverage == (if ebitda > 0.0 then SomeR((((max0(totalDebtR) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR)`.
9. The model guarantees `o.total_debt_service_musd == ((((max0(interestR) + max0(principalR) + max0(revolverR)) * 100.0 + 0.5).Floor as real) / 100.0)`.
10. The model guarantees `o.lender_assessment == Assess(LENDERS, 0, (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(ebitda / (max0(interestR) + max0(principalR) + max0(revolverR))) else NoneR), (if max0(interestR) > 0.0 then SomeR(ebitda / max0(interestR)) else NoneR))`.
11. The model guarantees `o.compliance_flags == (if (max0(interestR) + max0(principalR) + max0(revolverR)) <= 0.0 then [ZeroDenom] else []) + (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 && ebitda / (max0(interestR) + max0(principalR) + max0(revolverR)) < 1.0 then [BelowOne] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which applies every default and sign clamp from a supplied-finite flag and a value per field; the driver passes only whether a finite number was supplied and the number, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Known divergence outside the vectors: the model works over exact numbers while the kernel uses floating point, so a value that lands on a half-unit rounding boundary can round differently. In a supplementary run of 3000 perturbed inputs the compared outputs differed on 9, each by one unit in the last rounded digit. The claim below covers only the replayed vectors. Mutation note: 31 of 31 scored mutants killed.
