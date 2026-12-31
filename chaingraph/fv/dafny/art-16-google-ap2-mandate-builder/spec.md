# Proven properties

The tool is a local checklist. It does not check that a mandate follows the AP2 v0.2 wire format.

The properties state that an output equals a rule written in the same model.

1. The credential type, stage, issuer, subject, mandate type and merchant.
2. For a closed stage, the checkout reference and amount; for an open payment mandate, the maximum amount; otherwise the allowed merchant.
3. The model fixes the verification-method text and sets `has_proof` to true; neither establishes a signature or authorizes a payment.

The conversion step reads a missing input object as empty. It is tested, not proved.
