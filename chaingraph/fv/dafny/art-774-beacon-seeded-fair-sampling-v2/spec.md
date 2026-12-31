# Proven properties

Partial proof.

It covers only inputs where no text field is given as a number that is not a whole number below 10^21 in size, alone or inside an array.

It does not cover these output fields: verdict and manual_review_required, and the result label of each transcript entry; the driver writes them from whether the request or the draw was refused.

When more than 50 draws are needed, the properties fix only that selected_indices are distinct, in range and as many as sample_size, and that draws_used is sample_size plus reduction_rejects; which values they take is not proved.

The hash itself is not proved: HMAC-SHA256 is supplied to the model from outside, and the properties hold for any such function. The proof does not show that the draw always finishes: if the supplied hash kept giving rejected values, the loop would not end. Every property holds only for a draw that finishes.

This is technical documentation, not audit or legal advice. The proof does not check that the beacon value is genuine.

The properties state that an output equals a rule written in the same model.

1. A request is refused exactly when it has a listed reason: an unknown beacon source, an empty round, a randomness or manifest hash that is not 64 lower case hex characters, another algorithm id, an item count outside 1 to 1000000, or a sample size below 1 or above the item count.
2. The source, round, randomness, manifest hash and algorithm id are returned as read, and the item count and sample size only when they are in range.
3. The seed is the HMAC of the manifest hash with the randomness, round and algorithm label.
4. The selected indices are distinct, each is below the item count, and there are exactly sample_size of them; draws_used is that number plus the rejected draws.
5. The transcript holds the first 50 draws at most, and is marked truncated when there were more.
6. Each transcript entry carries its draw number and HMAC value; a draw is accepted exactly when its first 32 bits are below the largest multiple of the remaining item count, and an accepted draw swaps to the position given by the remainder.
7. When the transcript is not truncated, the selected indices are exactly the ones obtained by replaying it.
