# Proven properties

This tool works out a fee conversion against the pool figures the caller supplies. It does not read any chain, move any funds or check that the pool or the tokens exist.

The properties state that an output equals a rule written in the same model.

1. The fee and validator tokens are the model's reading of the supplied tokens.
2. A conversion is accepted exactly when the input is well formed, the validator reserve is not zero and the output amount times 10000 is at most the reserve times the maximum utilization.
3. For well formed input the liquidity fee and the pool utilization follow the model's amount rules, and with a positive reserve the utilization is the output amount times 10000 divided by the reserve, rounded down.
4. An accepted conversion reports the output amount and no reason; a refused well formed one reports no output amount and the insufficient liquidity reason.
5. Input that is not well formed reports no output, fee, utilization, maximum or note, and the malformed input reason.
