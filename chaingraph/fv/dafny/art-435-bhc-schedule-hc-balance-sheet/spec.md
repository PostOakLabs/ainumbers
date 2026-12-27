# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. An amount ending in half a cent can differ by one cent: 1.005 gives 1.00 in the tool and 1.01 in exact arithmetic. In a run of the amounts 0.005, 0.015 and so on up to 99.995, 572 of 10,000 differed; totals that include such an amount can differ too.

It does not check that any amount is true or complete, and it is not a filing or a check of FR Y-9C instructions; the line codes are not verified against the current form. Very large amounts are outside the proof. The test harness, not the proof, turns each input into a number, text and true or false mark as JavaScript would, and turns cent counts back into dollars.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Entity, period, form, schedule and line codes are fixed as stated, and each asset, liability and equity line is its input rounded to cents, with a missing or non-number amount taken as zero.
2. The totals, the difference between assets and liabilities plus equity, and the balanced mark follow the stated rules.
