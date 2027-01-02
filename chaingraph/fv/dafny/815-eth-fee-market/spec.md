# Proven properties

Partial proof.

It covers only inputs made of ordinary JSON values with no negative zero.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The answer is a refusal with a single code when a check on the input fails; the checks are made in a fixed order: unknown fork, invalid fork parameters, values that are not non-negative integers, no section requested, 64-bit range, 256-bit range, gas used above the limit, gas target of zero, invalid blob gas used, reserve price without a parent base fee, and excess blob gas out of range. Otherwise the fees are computed.
2. The fork and its six parameters, the sorted list of overridden parameters and the parameter source are those given or the fork defaults.
3. A base fee result and a blob fee result are present exactly when the matching section is given.
4. The gas target is the parent gas limit divided by the elasticity multiplier, rounded down.
5. The base fee is unchanged when gas used equals the target; above the target it rises by the parent fee times the excess, divided by the target and then by the change denominator, at least 1; below the target it falls by the same expression.
6. The reported change is the new fee minus the parent fee, the direction matches its sign, the fee is not negative and the fall is at most the parent fee divided by the change denominator.
7. When a block gas limit is given it is valid exactly when it is within one 1024th of the parent limit, not including the ends, and at least 5000; an invalid one is reported in issues.
8. Target and maximum blob gas are 131072 times the target and maximum blob counts.
9. Excess blob gas is 0 below the target; otherwise it follows the reserve price rule or the ordinary rule, and it lies between 0 and parent excess plus parent blob gas used.
10. The blob base fees are the model's exponential function of the excess and are at least 1, the fee per blob is 131072 times the base fee, and the reserve price branch is taken exactly when 8192 times the parent base fee exceeds 131072 times the parent blob base fee.
