# Proven properties

Partial proof.

The tool only works out how many of the declared weights are needed to reach the declared quorum. It does not check that the validators, weights or quorum are those of any real network, and its result is not a security assessment.

Outside these limits, the tool's computer arithmetic can miss a set of validators that exactly reaches the quorum, and meets_floor can then be true when it should be false.

Inside these limits, colluding_share_pct and stake_hhi can still differ from exact arithmetic by 0.01. For example, the tool can report 78.97 where exact rounding gives 78.98.

The tool's own sorting step is not proved: the proof takes the validators in the order given.

It does not cover these output fields: rationale.

It covers only inputs where validators are listed heaviest to lightest, weights are whole numbers (zero or more) with a total of at most 90 trillion, and quorum_pct is a whole number.

The properties state that an output equals a rule written in the same model.

1. quorum_pct_valid is true exactly when quorum_pct is above 0 and at most 100.
2. total_validators is the number of weights and min_colluding_floor is returned as used.
3. total_stake_weight is the sum of the weights and is not negative.
4. When the quorum cannot be reached, min_colluding_validators is empty, colluding_stake_weight and colluding_share_pct are 0, and meets_floor is false.
5. When the quorum can be reached, total stake is above zero and min_colluding_validators is between 1 and the number of validators.
6. The reported colluding stake times 100 is at least total stake times quorum_pct.
7. No shorter run of validators from the start of the list reaches the quorum.
8. colluding_share_pct is colluding stake as a percentage of total stake, rounded to two decimals.
9. With total stake above zero, stake_hhi is the sum of squared stake shares times 10000, rounded to two decimals.
10. meets_floor is true exactly when the quorum can be reached and min_colluding_validators is at least min_colluding_floor.
11. A valid quorum_pct with at least one validator and total stake above zero means the quorum can be reached.
