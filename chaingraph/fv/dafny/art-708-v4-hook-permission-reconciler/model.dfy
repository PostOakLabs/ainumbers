// Target: art-708-v4-hook-permission-reconciler
// Dafny model. Model of compute(pp)'s valid-path output_payload over
// exact values. Bits are int, flags are a datatype with status codes, and
// nullable values use the Maybe* datatypes. NO float types anywhere.
// The driver validates the address, the 14 declared booleans, the fee and the
// source string, then passes the low 14 bits, the declaration vector and the
// two fee facts. Dafny decides flag status, mismatch counts, the first failing
// v4-core rule and the dynamic-fee reconciliation. Status and rule codes are
// rendered as strings by the driver.

datatype MaybeStr = NoStr | JustStr(s: seq<char>)
datatype MaybeBool = NoBool | JustBool(b: bool)
datatype MaybeInt = NoInt | JustInt(n: int)

datatype FlagOut = FlagOut(bit: int, declared: bool, actual: bool, status: int)

datatype Out = Out(
  bits: int,
  flags: seq<FlagOut>,
  mismatches: seq<FlagOut>,
  mismatch_count: int,
  rule_code: int,
  valid_hook_address: bool,
  declared_dynamic: MaybeBool,
  fee_dynamic: MaybeBool,
  agrees: MaybeBool,
  pool_fee: MaybeInt,
  declaration_source: MaybeStr,
  v4_core_commit: seq<char>
)

const V4_CORE_COMMIT: seq<char> := "a7cf038cd568801a79a9b4cf92cd5b52c95c8585"
const BITS: seq<int> := [13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0]
const MATCH: int := 0
const DECLARED_NOT_SET: int := 1
const SET_NOT_DECLARED: int := 2
const DYNAMIC_FEE_FLAG: int := 8388608

function pow2(n: int): int
  requires 0 <= n
  ensures pow2(n) > 0
  decreases n
{
  if n == 0 then 1 else 2 * pow2(n - 1)
}

function bitAt(bits: int, bit: int): bool
  requires 0 <= bits
  requires 0 <= bit <= 13
{
  (bits / pow2(bit)) % 2 == 1
}

function statusFor(declared: bool, actual: bool): int
{
  if declared == actual then MATCH
  else if declared then DECLARED_NOT_SET
  else SET_NOT_DECLARED
}

function flagsFrom(bits: int, declared: seq<bool>, i: int): seq<FlagOut>
  requires 0 <= bits
  requires |declared| == 14
  requires 0 <= i <= 14
  decreases 14 - i
{
  if i == 14 then []
  else [FlagOut(BITS[i], declared[i], bitAt(bits, BITS[i]), statusFor(declared[i], bitAt(bits, BITS[i])))]
       + flagsFrom(bits, declared, i + 1)
}

function mismatchesOf(fs: seq<FlagOut>): seq<FlagOut>
  decreases |fs|
{
  if |fs| == 0 then []
  else (if fs[0].status != MATCH then [fs[0]] else []) + mismatchesOf(fs[1..])
}

function poolDynamicFor(fee: MaybeInt): bool
{
  match fee {
    case NoInt => false
    case JustInt(n) => (n / DYNAMIC_FEE_FLAG) % 2 == 1
  }
}

function ruleCode(bits: int, zero_addr: bool, pool_dynamic: bool): int
  requires 0 <= bits
{
  if !bitAt(bits, 7) && bitAt(bits, 3) then 1
  else if !bitAt(bits, 6) && bitAt(bits, 2) then 2
  else if !bitAt(bits, 10) && bitAt(bits, 1) then 3
  else if !bitAt(bits, 8) && bitAt(bits, 0) then 4
  else if zero_addr && pool_dynamic then 5
  else if !zero_addr && bits == 0 && !pool_dynamic then 6
  else 0
}

function agreesFor(declared_dynamic: MaybeBool, pool_present: bool, pool_dynamic: bool): MaybeBool
{
  match declared_dynamic {
    case NoBool => NoBool
    case JustBool(d) => if pool_present then JustBool(d == pool_dynamic) else NoBool
  }
}

lemma RuleCodeRange(bits: int, zero_addr: bool, pool_dynamic: bool)
  requires 0 <= bits
  ensures 0 <= ruleCode(bits, zero_addr, pool_dynamic) <= 6
{
}

method TwinCompute(
  bits_in: int,
  declared_in: seq<bool>,
  zero_addr: bool,
  pool_present: bool,
  pool_fee_in: MaybeInt,
  declared_dynamic_in: MaybeBool,
  declaration_source_in: MaybeStr
) returns (o: Out)
  requires 0 <= bits_in <= 16383
  requires |declared_in| == 14
  // SPEC S1
  ensures o.bits == bits_in
  // SPEC S2
  ensures o.flags == flagsFrom(bits_in, declared_in, 0)
  // SPEC S3
  ensures o.mismatches == mismatchesOf(o.flags)
  // SPEC S4
  ensures o.mismatch_count == |o.mismatches|
  // SPEC S5
  ensures o.rule_code == ruleCode(bits_in, zero_addr, poolDynamicFor(pool_fee_in))
  // SPEC S6
  ensures o.valid_hook_address == (o.rule_code == 0)
  // SPEC S7
  ensures o.fee_dynamic == (if pool_present then JustBool(poolDynamicFor(pool_fee_in)) else NoBool)
  // SPEC S8
  ensures o.agrees == agreesFor(declared_dynamic_in, pool_present, poolDynamicFor(pool_fee_in))
  // SPEC S9
  ensures o.declared_dynamic == declared_dynamic_in
  // SPEC S10
  ensures o.pool_fee == pool_fee_in
  // SPEC S11
  ensures o.declaration_source == declaration_source_in
  // SPEC S12
  ensures o.v4_core_commit == V4_CORE_COMMIT
  // SPEC S13
  ensures o.valid_hook_address ==> o.rule_code == 0
{
  var dyn: bool := poolDynamicFor(pool_fee_in);
  var fs := flagsFrom(bits_in, declared_in, 0);
  var ms := mismatchesOf(fs);
  RuleCodeRange(bits_in, zero_addr, dyn);
  o := Out(bits_in, fs, ms, |ms|, ruleCode(bits_in, zero_addr, dyn),
           ruleCode(bits_in, zero_addr, dyn) == 0,
           declared_dynamic_in,
           if pool_present then JustBool(dyn) else NoBool,
           agreesFor(declared_dynamic_in, pool_present, dyn),
           pool_fee_in, declaration_source_in, V4_CORE_COMMIT);
}

method AssertSpec(
  bits_in: int,
  declared_in: seq<bool>,
  zero_addr: bool,
  pool_present: bool,
  pool_fee_in: MaybeInt,
  declared_dynamic_in: MaybeBool,
  declaration_source_in: MaybeStr
)
  requires 0 <= bits_in <= 16383
  requires |declared_in| == 14
{
  var o := TwinCompute(bits_in, declared_in, zero_addr, pool_present,
                       pool_fee_in, declared_dynamic_in, declaration_source_in);
  assert o.bits == bits_in;
  assert o.flags == flagsFrom(bits_in, declared_in, 0);
  assert o.mismatches == mismatchesOf(o.flags);
  assert o.mismatch_count == |o.mismatches|;
  assert o.valid_hook_address == (o.rule_code == 0);
  assert o.declared_dynamic == declared_dynamic_in;
  assert o.pool_fee == pool_fee_in;
  assert o.declaration_source == declaration_source_in;
  assert o.v4_core_commit == V4_CORE_COMMIT;
  assert o.valid_hook_address ==> o.rule_code == 0;
}
