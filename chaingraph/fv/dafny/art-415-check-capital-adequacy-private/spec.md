# Proven properties

Partial proof.

Rounding first: a capital ratio exactly on the minimum, or exactly on the minimum plus 2.5 points, can fall on the wrong side in the tool. Example: eligible capital 29, risk-weighted assets 100, minimum 29: the tool says below_minimum, the exact answer is adequately_capitalized. The standard comparison sees only regulatory_minimum_pct. The verdict was compared by a separate script with the tool's buildArtifact function: 8,100 distinct inputs (6,100 with private figures, 2,000 without), 0 differences apart from 8 inputs where rounding alone changes the verdict (above_minimum in 4, tier in 8). Numbers larger in size than 9007199254740991 are outside the proof. The commitments, salts, hash, regime and compliance_flags are not modelled. It does not check that the capital or risk-weighted asset figures are correct.

The standard comparison does not see these output fields: above_minimum, note, not_legal_advice, pii_note, regulatory_basis, tier; they were compared only by the separate script.

Most of its properties state that an output equals a rule written in the same model.

1. Given the private figures, the above-minimum result, the tier and the fixed texts follow the stated rules in exact arithmetic; without them the public result carries no verdict.
