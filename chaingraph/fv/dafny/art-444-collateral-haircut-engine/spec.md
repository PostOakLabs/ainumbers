# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Of 9000 compared inputs, 12 differ by one cent through rounding, for example on a market value ending in .5. A further 696 differ, sometimes materially, when a haircut table row or an asset class is malformed (a missing or non-number haircut_pct, or an asset class or maturity bucket that is not text): the model then classifies items differently, so it does not describe the tool on such inputs. On a further 52 inputs, where a list holds a null, the tool throws an error and the model returns an answer. The proof's test harness turns number-like text into numbers and supplies the square root. The note text is left out.

It does not cover these output fields: note.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each collateral item and the exposure are classified by the first matching haircut row, with unlisted assets and overrides handled by the stated rules; haircuts are scaled and held between 0 and 100 percent.
2. The collateral total is the sum of the items, and net exposure is the adjusted exposure less that total, or zero.
