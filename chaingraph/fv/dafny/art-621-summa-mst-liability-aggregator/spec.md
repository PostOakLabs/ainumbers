# Proven properties

1. The model guarantees `o.error == errorFor(invalid_max_balance, leaves_not_array, no_leaves, too_many_leaves, bad_leaf_id, bad_leaf_balance, negative_balance, balance_exceeds)`.
2. The model guarantees `o.valid == (o.error == E_NONE)`.
3. The model guarantees `o.error_index == (if o.valid then NoInt else SomeInt(first_bad_index))`. When the whole submission is rejected the tool may have no leaf index (see the claim).
4. The model guarantees `o.leaf_count == leaf_count`.
5. The model guarantees `o.padded_leaf_count == (if o.valid then SomeInt(nextPow2(leaf_count)) else NoInt)`.
6. The model guarantees `o.tree_depth == (if o.valid then SomeInt(depthOf(nextPow2(leaf_count))) else NoInt)`.
7. The model guarantees `o.root_sum == (if o.valid then SomeInt(balance_sum) else NoInt)`.
8. The model guarantees `o.proof_count == (if o.valid then leaf_count else 0)`. When the whole submission is rejected the tool may omit the leaf count (see the claim).
