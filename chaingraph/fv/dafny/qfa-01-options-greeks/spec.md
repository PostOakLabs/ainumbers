# Proven properties

Partial proof.

This proof does not show that this pricing formula fits any contract or market, that the inputs are correct, or that any figure is right for a trade or a capital charge. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. In a test of 9,000 inputs, 98 differed in d1, d2 or price: d1 and d2 in the last digits at values above a billion, and the price in 2 inputs. Example: spot 100, strike 100, 90 days, volatility 20, rate 1, dividend yield -1, call. There d2 is exactly zero mathematically, where the tool's normal-curve formula switches branch, and the tool gives price 4.211847 while the model gives 4.211858. The test harness supplies the exponential, logarithm and square root. It turns the inputs into numbers (days over 365, percentages over 100, missing dividend yield as 0, missing type as call), passes a number that is not finite as 0 with a mark saying so, writes the negative_volatility_invalid error result when the model refuses, and turns the band number into LOW, MODERATE or HIGH.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. For a priced case, the price, delta, gamma, vega, rho, theta, d1 and d2 equal the formulas written in the model, with the exponential, logarithm and square root taken as given, then rounded to six places.
2. Cases with zero time, zero volatility or unusable inputs follow the separate rules stated in the model, and the delta risk band follows the 0.3 and 0.7 limits.
