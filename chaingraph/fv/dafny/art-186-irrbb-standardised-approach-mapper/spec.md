# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.deposit_category == catName(cat)`.
2. The model guarantees `o.core_deposit_pct_input == core_input`.
3. The model guarantees `o.core_deposit_pct_applied == (if core_input > coreCap(cat) then coreCap(cat) else core_input)`.
4. The model guarantees `o.core_capped == (core_input > coreCap(cat))`.
5. The model guarantees `o.maturity_cap_years == maturityCap(cat)`.
6. The model guarantees `o.behavioural_mortgage_prepay_pct == prepay`.
7. The model guarantees `o.behavioural_option_addon_required == (prepay > 0.0)`.
8. The model guarantees `o.flags == ["IRRBB_STANDARDISED_MAPPED"] + (if o.core_capped then ["IRRBB_NMD_CORE_CAPPED"] else []) + (if o.behavioural_option_addon_required then ["IRRBB_BEHAVIOURAL_ADDON_REQUIRED"] else [])`.

## Notes

Scope note: the twin driver calls TwinCompute directly. It converts each value to a number (0 when not finite, as the kernel does) and maps the category text to a model category, with unknown text going to the Other category. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. History note: the earlier version is kept as the base and four lemmas were added, none removed. Mutation note: 14 of 14 scored mutants killed.
