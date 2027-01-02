# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Ordinary loans are affected: on a 200000 loan at 7.5 percent over 360 monthly payments with a temporary buydown, row 84 shows principal 250.51 in the tool and 250.50 in the proof, and the largest gap seen on ordinary inputs was 0.10 in a schedule row. Outside ordinary inputs the gap can be very large: with note rates or margins of 1000 percent or more, or rate-change entries that are not objects, the tool and the proof can give very different payments and schedules. Before the model runs, the proof's test harness turns each numeric input into a number as JavaScript does (so the text 200000 becomes a number and empty text becomes 0), drops one that does not become a finite number, and fills in empty rate-change and buydown entries; that step is not proved.

It does not cover these output fields: note, rate_reset_log, regulatory_basis, schedule_digest. The tool adds schedule_digest after the calculation proved here.

It covers only inputs where the interest-only months are fewer than the number of payments; the model itself limits that number to the payments less one before the proved step, so no input is left out.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Every schedule the model builds has one row per payment and, if it has any rows, ends on a balance of zero.
2. In every row the payment equals interest plus principal, and the balance plus principal equals the balance before it.
3. Only a balloon loan has a remaining balloon amount, and interest-only periods repay no principal.
