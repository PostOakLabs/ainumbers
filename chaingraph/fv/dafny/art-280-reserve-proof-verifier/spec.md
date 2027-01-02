# Proven properties

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. A pass shows only that one customer entry is included in the declared tree; it does not show that all liabilities are in the tree or that reserves are unencumbered. Without a round object there is no staleness or deviation check. With fractional balances the tool adds in ordinary computer arithmetic, so it can accept a proof whose exact total differs from the declared root total.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are reserve_proof_determination, inclusion_verified, root_hash_match, sum_verified, computed_root, deviation_pct and deviation_breach. In the comparison run 45 of 6000 distinct inputs differed through rounding.

The properties state that an output equals a rule written in the same model.

1. The tool fails on the same inputs, and the exchange name and fixed texts are as stated.
2. A path of more than 40 steps is a structural error and no root is computed.
3. The leaf hash is the hash of the user id and balance; the computed root is the fold of the path steps with that hash function, and its total is the sum of the balances when all are finite and of safe size.
4. The root hash match, the total match, inclusion and the determination (STRUCTURAL_ERROR, FAIL, WARN or PASS) follow from them.
5. Round staleness, the deviation percentage (to 4 places, within safe size) and the deviation breach follow from the round figures.
6. The storage-proof composition field is composed exactly when a verified result is supplied.
