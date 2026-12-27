# Proven properties

Partial proof.

613 of 9,000 compared inputs differ because the tool works out 1 minus the confidence level in ordinary computer arithmetic, so at unusual confidence levels it can pick the next simulated path compared with exact arithmetic. Example: confidence_level 0.1 with 100 paths gives mc_var_pct -0.037189 in the tool and -0.035896 in the proof. The risk band label never differed. Exp, log, square root, sine, cosine and power are taken as given, so it does not show that the simulated figures are statistically right, and it is not investment or risk advice. The test harness also supplies the computer's rounding at some steps, when building the correlation factor and when adding up each simulated path's profit and loss, and that rounding is not proved. The test harness supplies those functions, applies the defaults and limits on asset count and path count, rejects unsupported inputs, maps the band number to its name, builds compliance_flags (not compared) and copies conf_level, holding_period and n_paths.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The Monte Carlo and parametric value at risk and expected shortfall, the portfolio volatility, the money figures and the risk band follow the stated rules, given the maths functions.
2. The tail mark is set when expected shortfall is more than 1.5 times value at risk.
