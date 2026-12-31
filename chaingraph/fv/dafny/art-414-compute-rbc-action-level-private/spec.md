# Proven properties

Partial proof.

Warning: the tool can choose a more severe action level than exact arithmetic when the capital ratio falls exactly on a rounding edge, half of one hundredth of a percent below a limit (69.995%, 99.995%, 149.995% or 199.995%). Example: with total adjusted capital 69,995 and authorized control level 100,000 the exact ratio is 69.995%, which rounds half up to 70.00% and gives AUTHORIZED_CONTROL; the tool's number arithmetic gives 69.99% and MANDATORY_CONTROL. The proof uses exact arithmetic with half-up rounding, so it does not describe the tool at these edges. The tool also rounds the ratio to two decimals before comparing it, so a ratio such as 69.996% is treated as 70.00%; the proof includes that step. The standard comparison sees only table_version. The rest was compared by a separate script with the tool's buildArtifact function: 10,500 distinct inputs (8,000 with private figures, 2,500 without). Of the inputs with private figures, 76 had the difference described above, which changes the action level, its label and its description together, and there were no others. Numbers larger in size than 9007199254740991 are outside the proof. The commitment, salt's effect on it, hash, insurer_type and compliance_flags are not modelled. It does not check that the capital or control level figures are correct.

The standard comparison does not see these output fields: action_level_code, action_level_description, action_level_label, not_legal_advice, note, pii_note, regulatory_basis; they were compared only by the separate script.

Most of its properties state that an output equals a rule written in the same model.

1. Given the private figures, the action level, its label and description, the fixed texts and the salt refusal follow the stated rules in exact arithmetic; without them the public result carries no verdict.
