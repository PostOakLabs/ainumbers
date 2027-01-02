# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. It covers whole-number position, scenario and risk-class counts only; the tool also accepts some other values, and those are outside the proof. The seeded random draws, the square root, natural log and cosine functions and pi are supplied by the test harness and are not proved. The harness also applies the input defaults, turns the verdict and status codes into their text, builds the compliance flag list and copies the position count, scenario count and confidence level. The tool can give negative zero where the proof gives zero. This is the tool's own simulation diagnostic, not a test against an independent profit and loss series or a finding on desk eligibility.

It covers only inputs whose position, scenario and risk-class counts are whole numbers; a risk-class count below 1 is raised to 1 before the proved step.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Given the draws and math functions, the expected shortfall figures, surcharge, convergence ratio and status, capital, floor, binding flag and per-horizon figures follow the stated formulas.
2. The verdict is chosen from the convergence status and the floor comparison by the stated three-way rule.
