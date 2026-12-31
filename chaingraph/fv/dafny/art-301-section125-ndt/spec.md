# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool works out cafeteria plan nondiscrimination ratios from the counts and amounts the caller supplies. It is not tax or legal advice and does not check the figures.

Rounding note: the tool divides binary numbers where the model divides exactly, so a ratio can differ in its last decimal places. Example: an average benefit of 0.06 against 255 gives 0.0002352941176470588 in the tool and 0.00023529411764705883 in the model.

The properties state that an output equals a rule written in the same model.

1. The eligibility, benefits and concentration ratios are the model's divisions of the supplied figures, and are empty when a required count is missing.
2. The thresholds are fixed at 0.7 for eligibility, 1 for benefits and 0.25 for concentration, and each pass result tests its ratio against its threshold.
3. All tests pass exactly when eligibility, benefits and concentration each pass.
4. A missing required count is reported as such, with its own flag.
5. The model declines inputs whose values or ratios are too large for it.
