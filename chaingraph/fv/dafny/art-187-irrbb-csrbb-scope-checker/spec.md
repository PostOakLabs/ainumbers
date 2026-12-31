# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.in_scope_amount == fvoci_afs_bonds + fair_value_loans + liquidity_buffer_bonds`.
2. The model guarantees `o.in_scope == (o.in_scope_amount > 0.0)`.
3. The model guarantees `o.csrbb_methodology_defined == method_defined`.
4. The model guarantees `o.csrbb_included_in_icaap == icaap_included`.
5. The model guarantees `o.gaps == (if o.in_scope && !method_defined then [GAP_METHOD] else []) + (if o.in_scope && !icaap_included then [GAP_ICAAP] else [])`.
6. The model guarantees `o.csrbb_conformant == (if o.in_scope then method_defined && icaap_included else true)`.
7. The model guarantees `o.compliance_flags == [SCOPE_CHECKED] + (if o.in_scope then [IN_SCOPE] else []) + (if o.csrbb_conformant then [CONFORMANT] else [GAP])`.

## Notes

Scope note: the twin driver calls TwinCompute directly. It converts the three exposure amounts with the same finite-number-or-zero rule as the kernel and builds exact decimals from the number text, so a number in exponent notation is not converted and the driver refuses it. The model's two gap constructors map to the kernel's own gap names (the methodology constructor to csrbb_methodology_defined, the other to csrbb_included_in_icaap); that mapping is output shaping and was checked against the kernel's gap strings. Twin note: only 3 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors. A further 3000 generated inputs were also run through the twin driver and the kernel on the current main bytes with 0 mismatches on every compared path.
