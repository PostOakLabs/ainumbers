# Proven properties

Partial proof.

The standard comparison sees only unit. The verdict was compared by a separate script with the tool's buildArtifact function: 10,500 distinct inputs (8,000 with private figures, 2,500 without), 0 differences. The commitments, salts' effect on them, hash and compliance_flags are not modelled; salts are checked only for format and reuse. It does not check that the reserves exist, that the reported amounts are true, or that they are complete.

The standard comparison does not see these output fields: as_of, basis, not_legal_advice, note, privacy_note, reserves_cover_outstanding; they were compared only by the separate script.

Most of its properties state that an output equals a rule written in the same model.

1. Given the private figures, the cover result, the input checks, the refusal codes and the fixed texts follow the stated rules; without them the public result carries no verdict.
