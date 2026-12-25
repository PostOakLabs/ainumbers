# Proven properties

Warning: missing data can give a good result. With no merchant details at all, the tool fills in default values and returns three of the four protocols as recommended. A value it does not recognise is not refused and can still earn points, and any non-empty text in the stack_card or stack_crypto field counts as yes, the word false included. The suitability notes on each protocol are fixed text that does not change its score, so a protocol can be recommended for a profile its own note rules out. The points are the tool's own choice and are not checked against any protocol's specification. Do not treat a recommendation as proof that a protocol suits or will work for a merchant.

The properties state that an output equals or satisfies a rule written in the same model.

1. There are four result rows, with each of UCP, ACP, x402 and TAP appearing exactly once.
2. Each protocol's score equals the points rule written out in the property for that protocol: fixed points for stated profile values, capped at 100.
3. Rows are ordered by score, highest first; equal scores are ordered UCP, ACP, x402, TAP.
4. The primary recommendation, its name and its score are those of the first row.
5. Each row's label is recommended at 70 or more, viable at 45 or more, marginal at 25 or more, and not_recommended below that.
6. Each row's name and suitability texts are the fixed texts for its protocol.
7. The viable list is the protocols scoring 45 or more and the recommended list those scoring 70 or more, both in row order.
8. Each of the eight profile fields is returned as supplied, or as its default when it is absent or null: custom, mixed, mid, moderate, global, api, false and false.
