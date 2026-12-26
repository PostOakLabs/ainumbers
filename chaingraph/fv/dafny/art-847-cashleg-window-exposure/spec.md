# Proven properties

Partial proof.

The tool only does arithmetic on the times, amounts and cash windows or calendar supplied to it; it does not check that they are correct or current, or that any payment rail is open. The proof's test harness sorts object keys and tells the model which numbers are not finite, not whole, or too large to be exact. Inputs nested deeper than about 20 levels were not in the compared inputs. The compliance_flags list was not compared.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. For an input the tool accepts, each output field (verdict, exposure seconds, principal-seconds, next cash window open and close, carry cost rounded half to even, weekend flag, warnings, calendar details, echoed inputs, funding rate and horizon) is the stated rule; a refused input gives exactly the stated error list, refusal code and empty results.
