# Proven properties

Partial proof.

It covers only inputs within the size limit the model sets for flows, dates and rate.

Most of its properties state that an output equals a rule written in the same model.

This tool computes the net present value of cash flows the caller supplies. It is not investment advice and does not check the figures.

Before the model runs, a conversion step splits dates into parts, reads amounts, times and the rate as numbers, and passes on the error a missing flow entry causes. That step is tested, not proved.

The properties state that an output equals a rule written in the same model.

1. An accepted result reports the present value of the model's discounting rule rounded to two decimals, the rate as a percentage, the number of cash flows and the undiscounted total to two decimals.
2. The mode is dates or periods, with the matching day count convention, and the basis and note texts are fixed.
3. The model declines inputs larger than its size limit.
