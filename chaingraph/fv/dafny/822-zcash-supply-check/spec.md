# Proven properties

This tool checks a claimed Zcash supply against pool balances pasted in by the caller. It reads no chain and verifies nothing on a network.

Known limit: the tool only knows four of the five Zcash value pools. It refuses any balance list that includes the lockbox (deferred) pool that the network has carried since the NU6 upgrade, and without that pool a correct total supply looks like a mismatch.

Known limit: a claimed total that leaves out the lockbox pool is still reported as conserved when it equals the sum of the four known pools, so a figure that is too low by the lockbox balance passes. Check total supply against all five pools as defined in ZIP 2001.

It covers only inputs made of plain JSON values with no negative zero; the conversion step sets other inputs aside.

The properties state that an output equals a rule written in the same model.

1. The tool refuses for each of its six stated reasons exactly when that condition holds and no earlier one does, and a refused result names the field or fields at fault.
2. For an accepted input the pools and claimed supply are the supplied numbers, the total is the sum of the four pools and the difference is total minus claim.
3. The negative pools are those below zero, and the verdict is negative pool balance, supply mismatch or conserved in that order.
4. The issues list states the mismatch and each negative pool, and manual review is asked exactly when there is one.
5. The method name and the evidence record are fixed or follow from whether the input was refused.
