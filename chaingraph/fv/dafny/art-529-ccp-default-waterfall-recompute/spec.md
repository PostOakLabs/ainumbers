# Proven properties

Partial proof.

The standard comparison sees only loss_amount_minor_units. The rest was compared by a separate script with the tool's buildArtifact function: 7,223 distinct inputs (6,100 with private figures, 1,123 without), 0 differences. Currency upper-casing covers plain English letters only; other letters are not modelled. Infinite or not-a-number values given as numbers are outside the proof. The commitments, salts' effect on them, hash and compliance_flags are not modelled. It does not check that the loss, resource or stage figures are correct or that the stage order matches any clearing house rulebook.

The standard comparison does not see these output fields: assessment_powers_cap_declared, assessment_powers_cap_minor_units, breach, ccp_skin_in_game_display, ccp_skin_in_game_minor_units, currency, loss_amount_display, loss_fully_absorbed, note, provenance, rationale, recomputed, rejected_inputs, residual_display, residual_minor_units, steps, waterfall_structure; they were compared only by the separate script.

Most of its properties state that an output equals a rule written in the same model.

1. Given the private figures, the waterfall steps, residual, breach result, rejected inputs, fixed texts and salt refusal follow the stated rules; without them the public result carries no verdict.
