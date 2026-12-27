# Proven properties

Partial proof.

Warning: draws that add up exactly to a cap can be called a breach by the tool, because its arithmetic rounds; the proof, in exact arithmetic, says no breach. Example: six draws of 0.01 against a cap of 0.06 are reported as a breach.

It does not check that the draws or the mandate are real, complete or authorised, or that any payment happened; it is not a payment control. draw_merkle_root is only a label made from the number of draws, not a hash of them. This proof covers the tool's logic in exact arithmetic; the tool itself uses ordinary computer arithmetic, which rounds. The test harness passes each number as its printed text and turns exact results back into ordinary numbers.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The draw list is read from the input and each draw's text form, the total drawn, the remaining envelope, the draw count and the cycle and cumulative checks follow the stated rules.
2. Each listed breach and the verdict follow the stated rules, and an input with no draws is reported as conforming with nothing drawn.
