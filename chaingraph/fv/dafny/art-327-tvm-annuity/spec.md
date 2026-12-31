# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.solved_for == solve`.
2. The model guarantees `o.due == (ty == 1)`.
3. The model guarantees `o.rate_pct == ratePct && o.nper == nper`.
4. The model guarantees `o.annuity_factor == Round6(RawAf(ratePct / 100.0, nper, ty))`.
5. The model guarantees `o.pv == (if solve == SolvePV then Round2(RawPv(fv0, pmt0, RawAf(ratePct / 100.0, nper, ty), Disc(ratePct / 100.0, nper))) else Round2(pv0))`.
6. The model guarantees `o.fv == (if solve == SolveFV then Round2(RawFv(pv0, pmt0, RawAf(ratePct / 100.0, nper, ty), Growth(ratePct / 100.0, nper))) else Round2(fv0))`.
7. The model guarantees `o.pmt == (if solve == SolvePMT then Round2(RawPmt(pv0, fv0, RawAf(ratePct / 100.0, nper, ty), Disc(ratePct / 100.0, nper))) else Round2(pmt0))`.
8. The model guarantees `o.flags == (if nper == 0 then [NperNotPositive] else []) + (if solve == SolvePMT && RawAf(ratePct / 100.0, nper, ty) == 0.0 then [AnnuityFactorZeroCannotSolvePmt] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides the kernel defaults, the solve-for token check, the due flag, the rate threshold and the period clamp from a supplied flag and a value per field, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 2 vectors, so the float-twin evidence is thin. The two vectors also match the kernel on the current main bytes. A supplementary run on perturbed inputs did not finish, because the exact-number model becomes very slow for large period counts, so no wider divergence figure is claimed. Mutation note: 12 of 12 scored mutants killed.
