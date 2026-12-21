# Proven properties

Model provenance: model-written, text-only.

1. Pins constant metadata outputs: transitional_end_date, reference_version, state_specific_notes, note, decision_date_semantics, and member_state_periods_note.
2. Pins as_of validation and extras activation: extras_active holds iff status is active and as_of is present; authorisation_status and declared_decision_date mirror valid inputs.
3. Pins decision domain and routing: decision is one of unresolved, wind-down, file, transitional-expired, authorised, or must-cease, with unresolved iff as_of is absent or status is invalid.
4. Pins window_months, warnings (bounded at length <= 3), file_by_preconditions, effective_end_date, end_reason, and decision_label as deterministic functions of the inputs.

## Notes

Scope note: The twin driver converts policy_parameters (supporting both nested inputs and top-level fields, applying the kernel undefined default for existing_registration) and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 23 vectors; measured max divergence 0.
