# Proven properties

Partial proof.

It covers only inputs made of plain JSON values with no negative zero, and whose amounts stay within the whole numbers that ordinary computer arithmetic holds exactly; the conversion step and the model set other inputs aside.

Most of its properties state that an output equals a rule written in the same model.

This tool checks declared settlement-asset balances and movements against a backing ratio. It does not verify any balance or reserve.

The properties state that an output equals a rule written in the same model.

1. The answer counts the supplied buffers and movements and takes each balance, limit and movement from the input.
2. The required backing is the value in circulation times the backing ratio, rounded down, and the backing model is either vacuous or segregated, with the backing test applied only to the segregated model.
3. The before and after backing flags state whether the total balance meets the required amount.
4. When buffer identifiers are distinct, each closing balance is the opening balance plus the movements in minus the movements out.
5. A reported breaking movement is an applied movement with a floor or backing reason; when movements are applied and none is reported, the closing total still meets the requirement.
6. The listed margins follow the model rule and the thinnest buffer has the smallest margin.
7. The idle amount is not negative and its cost is the amount times the idle rate, rounded down; the crossing cost is the number of crossings times the declared cost per crossing.
8. The displayed amounts and the date are formed from the matching values, and an invalid backing ratio or idle cost rate is listed among the rejected inputs.
