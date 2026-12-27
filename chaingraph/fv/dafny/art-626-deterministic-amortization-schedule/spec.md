# Proven properties

Partial proof.

The test harness supplies the rounding function that the model applies at each step, rounding the way the computer does. That rounding is not proved, and the results hold for whatever rounding is supplied. So a half cent can round down: principal 102.50 at 12% a year for one monthly period is exactly 1.025 interest, and both tool and proof give 1.02, not 1.03. In one-period monthly runs at 12% with principal 0.50 to 2,549.50 in steps of 1.00, 45 of 2,550 half-cent cases came out below the half-up cent in the tool. A period given as null stops the test harness, while the tool can still answer when it never reads the periods, for example with an unknown convention; where the tool reads them it stops too. Such inputs were left out of the comparison count. It does not check that the loan terms or payments are true or that any accounting standard is met, and it is not accounting or lending advice. The test harness, not the proof, turns the input into the model's values.

Most of its properties state that an output equals a rule written in the same model.

1. The payment rows, balances, the solved rate, the status codes and any final adjustment follow the stated rules for the supported conventions.
2. A revised schedule is worked out only as the stated rules allow, and an unsupported mode is refused.
