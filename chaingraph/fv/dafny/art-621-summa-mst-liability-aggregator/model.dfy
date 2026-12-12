// Target: art-621-summa-mst-liability-aggregator
// Mechanical proof model; no human wrote the spec.
//
// SHA-256, UTF-8 and the numeric proof paths are resolved in the driver.
// Dafny decides the mandatory input range-check outcome, the padded tree
// shape, the root sum and the number of inclusion proofs. MAX_LEAVES is 16.
// nextPow2 and depthOf are total case functions over the declared finite
// domain 1..16 so they can appear in an ensures expression unconditionally.

datatype OptInt = NoInt | SomeInt(v: int)

const E_NONE: seq<char> := ""
const E_INVALID_MAX_BALANCE: seq<char> := "invalid_max_balance"
const E_LEAVES_NOT_ARRAY: seq<char> := "leaves_not_array"
const E_NO_LEAVES: seq<char> := "no_leaves"
const E_TOO_MANY_LEAVES: seq<char> := "too_many_leaves"
const E_INVALID_LEAF_ID: seq<char> := "invalid_leaf_id"
const E_INVALID_LEAF_BALANCE: seq<char> := "invalid_leaf_balance"
const E_NEGATIVE_BALANCE: seq<char> := "negative_balance"
const E_BALANCE_EXCEEDS_MAX_BALANCE: seq<char> := "balance_exceeds_max_balance"

function errorFor(
  invalid_max_balance: bool, leaves_not_array: bool, no_leaves: bool, too_many_leaves: bool,
  bad_leaf_id: bool, bad_leaf_balance: bool, negative_balance: bool, balance_exceeds: bool
): seq<char>
{
  if invalid_max_balance then E_INVALID_MAX_BALANCE
  else if leaves_not_array then E_LEAVES_NOT_ARRAY
  else if no_leaves then E_NO_LEAVES
  else if too_many_leaves then E_TOO_MANY_LEAVES
  else if bad_leaf_id then E_INVALID_LEAF_ID
  else if bad_leaf_balance then E_INVALID_LEAF_BALANCE
  else if negative_balance then E_NEGATIVE_BALANCE
  else if balance_exceeds then E_BALANCE_EXCEEDS_MAX_BALANCE
  else E_NONE
}

function nextPow2(n: int): int
{
  if n <= 1 then 1
  else if n <= 2 then 2
  else if n <= 4 then 4
  else if n <= 8 then 8
  else 16
}

function depthOf(p: int): int
{
  if p <= 1 then 0
  else if p <= 2 then 1
  else if p <= 4 then 2
  else if p <= 8 then 3
  else 4
}

lemma TreeShapeSamples()
  ensures nextPow2(1) == 1 && depthOf(nextPow2(1)) == 0
  ensures nextPow2(3) == 4 && depthOf(nextPow2(3)) == 2
  ensures nextPow2(16) == 16 && depthOf(nextPow2(16)) == 4
{
}

datatype Out = Out(
  valid: bool,
  error: seq<char>,
  error_index: OptInt,
  leaf_count: int,
  padded_leaf_count: OptInt,
  tree_depth: OptInt,
  root_sum: OptInt,
  proof_count: int
)

method TwinCompute(
  invalid_max_balance: bool, leaves_not_array: bool, no_leaves: bool, too_many_leaves: bool,
  bad_leaf_id: bool, bad_leaf_balance: bool, negative_balance: bool, balance_exceeds: bool,
  first_bad_index: int, leaf_count: int, balance_sum: int, max_balance: int
) returns (o: Out)
  requires 0 <= leaf_count <= 16
  requires 0 <= balance_sum
  requires 0 <= max_balance
  requires 0 <= first_bad_index
  // SPEC S1
  ensures o.error == errorFor(invalid_max_balance, leaves_not_array, no_leaves, too_many_leaves, bad_leaf_id, bad_leaf_balance, negative_balance, balance_exceeds)
  // SPEC S2
  ensures o.valid == (o.error == E_NONE)
  // SPEC S3
  ensures o.error_index == (if o.valid then NoInt else SomeInt(first_bad_index))
  // SPEC S4
  ensures o.leaf_count == leaf_count
  // SPEC S5
  ensures o.padded_leaf_count == (if o.valid then SomeInt(nextPow2(leaf_count)) else NoInt)
  // SPEC S6
  ensures o.tree_depth == (if o.valid then SomeInt(depthOf(nextPow2(leaf_count))) else NoInt)
  // SPEC S7
  ensures o.root_sum == (if o.valid then SomeInt(balance_sum) else NoInt)
  // SPEC S8
  ensures o.proof_count == (if o.valid then leaf_count else 0)
{
  var err := errorFor(invalid_max_balance, leaves_not_array, no_leaves, too_many_leaves,
    bad_leaf_id, bad_leaf_balance, negative_balance, balance_exceeds);
  var ok := err == E_NONE;
  var idx: OptInt := if ok then NoInt else SomeInt(first_bad_index);
  var padded: OptInt := if ok then SomeInt(nextPow2(leaf_count)) else NoInt;
  var depth: OptInt := if ok then SomeInt(depthOf(nextPow2(leaf_count))) else NoInt;
  var rsum: OptInt := if ok then SomeInt(balance_sum) else NoInt;
  var pc := if ok then leaf_count else 0;
  o := Out(ok, err, idx, leaf_count, padded, depth, rsum, pc);
}

method AssertSpec()
{
  var a := TwinCompute(false, false, false, false, false, false, false, false, 0, 1, 5000000, 1000000000000000);
  assert a.valid;
  assert a.error == E_NONE;
  assert a.error_index == NoInt;
  assert a.padded_leaf_count == SomeInt(1);
  assert a.tree_depth == SomeInt(0);
  assert a.root_sum == SomeInt(5000000);
  assert a.proof_count == 1;

  var b := TwinCompute(false, false, false, false, false, false, false, false, 0, 3, 600, 1000000000000000);
  assert b.valid;
  assert b.padded_leaf_count == SomeInt(4);
  assert b.tree_depth == SomeInt(2);
  assert b.root_sum == SomeInt(600);
  assert b.proof_count == 3;

  var c := TwinCompute(false, false, false, false, false, false, true, false, 2, 3, 600, 1000000000000000);
  assert !c.valid;
  assert c.error == E_NEGATIVE_BALANCE;
  assert c.error_index == SomeInt(2);
  assert c.padded_leaf_count == NoInt;
  assert c.tree_depth == NoInt;
  assert c.root_sum == NoInt;
  assert c.proof_count == 0;
  TreeShapeSamples();
}
