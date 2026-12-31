// Target: art-540-por-liabilities-composer
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money/rates/ratios are `real`; flags are `bool`; determination and the
// attestation source are `seq<char>`. NO float types anywhere.
// Inputs are the post-normalised fields: the twin driver performs the kernel's
// `??`/Boolean/safeNum/s()/trim defaulting before calling TwinCompute.
// r4(v) = floor(v*S + 1/2)/S with S=10000 (round-to-cents shape), and
// Round4Mono is the required exact-real monotonicity lemma.
// Null outputs are encoded as explicit bool flags plus real/seq sentinels.
// Clause ids: S1-S10,S13,S14 AGREED; S11,S12 replaced with the current kernel's
// rule: the composite verdict compares the EXACT ratio sum/reportedNum (< 1 =>
// LIABILITIES_UNDERCOVERED), while round4 is applied only to the displayed
// reserve_to_liability_ratio field. This is the 99999.5/100000 -> 0.999995 case.

// IEEE-754 binary64 round-to-nearest-even over exact rationals (no float type).
// Unit is the spacing of the 53-bit grid that holds x (x > 0).
function Unit53(x: real, u: real, fuel: nat): real
  requires u > 0.0
  ensures Unit53(x, u, fuel) > 0.0
  decreases fuel
{
  if fuel == 0 then u
  else if x / u >= 9007199254740992.0 then Unit53(x, u * 2.0, fuel - 1)
  else if x / u < 4503599627370496.0 then Unit53(x, u / 2.0, fuel - 1)
  else u
}

function HalfEven(q: real): int
{
  if q - (q.Floor as real) > 0.5 then q.Floor + 1
  else if q - (q.Floor as real) < 0.5 then q.Floor
  else if q.Floor % 2 == 0 then q.Floor
  else q.Floor + 1
}

function {:opaque} RoundDouble(x: real): real
{
  if x == 0.0 then 0.0
  else if x > 0.0 then
    var u := Unit53(x, 1.0, 2200);
    (HalfEven(x / u) as real) * u
  else
    var u := Unit53(-x, 1.0, 2200);
    -((HalfEven((-x) / u) as real) * u)
}

lemma RoundDoubleWitness()
  ensures RoundDouble(9007199254740993.0) == 9007199254740992.0
  ensures RoundDouble(9007199254740995.0) == 9007199254740996.0
  ensures RoundDouble(-9007199254740993.0) == -9007199254740992.0
  ensures RoundDouble(18014398509481990.0) == 18014398509481992.0
  ensures RoundDouble(4503599627370496.0) == 4503599627370496.0
  ensures RoundDouble(0.0) == 0.0
{
  reveal RoundDouble();
}

// Math.round: nearest integer, halves toward +infinity.
function JsRound(v: real): int
{
  (v + 0.5).Floor
}

// The kernel's r4 applied to the double quotient: q is the double nearest
// sum / reportedNum, then Math.round(q * 10000) / 10000 in double arithmetic.
function {:opaque} KernelR4(q: real): real
{
  RoundDouble((JsRound(RoundDouble(RoundDouble(q) * 10000.0)) as real) / 10000.0)
}

lemma KernelR4Witness()
  // Math.round rounds halves toward +infinity.
  ensures JsRound(2.5) == 3 && JsRound(-2.5) == -2 && JsRound(2.4) == 2
{
  reveal KernelR4();
  reveal RoundDouble();
}

function {:opaque} round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

datatype Out = Out(
  composite_determination: seq<char>,
  ratio_null: bool,
  reserve_to_liability_ratio: real,
  inclusion_verified: bool,
  computed_root_sum: real,
  reported_out_null: bool,
  reported_total_liabilities_musd: real,
  attestation_source: seq<char>,
  attestation_null: bool,
  por_input_supplied: bool
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round4Mono(a: real, b: real)
  requires a <= b
  ensures round4(a) <= round4(b)
{
  reveal round4();
  assert a * 10000.0 + 0.5 <= b * 10000.0 + 0.5;
  FloorMono(a * 10000.0 + 0.5, b * 10000.0 + 0.5);
}

lemma Round4Nonneg(x: real)
  requires 0.0 <= x
  ensures 0.0 <= round4(x)
{
  reveal round4();
  assert 0 <= (x * 10000.0 + 0.5).Floor;
}

method TwinCompute(
  porInputSupplied: bool,
  inclusionVerifiedIn: bool,
  computedRootSum: real,
  reportedSupplied: bool,
  reportedNum: real,
  attestationSource: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.por_input_supplied == porInputSupplied
  // SPEC S2
  ensures o.inclusion_verified == (if porInputSupplied then inclusionVerifiedIn else false)
  // SPEC S3
  ensures o.computed_root_sum == (if porInputSupplied then computedRootSum else 0.0)
  // SPEC S4
  ensures o.reported_out_null == !(reportedSupplied && reportedNum > 0.0)
  // SPEC S5
  ensures !o.reported_out_null ==> o.reported_total_liabilities_musd == reportedNum
  // SPEC S6
  ensures o.ratio_null == o.reported_out_null
  // SPEC S7
  ensures !o.ratio_null ==> o.reserve_to_liability_ratio == KernelR4(o.computed_root_sum / reportedNum)
  // SPEC S8
  ensures o.composite_determination == "LIABILITIES_INPUT_MISSING" || o.composite_determination == "INCLUSION_FAILED" || o.composite_determination == "LIABILITIES_UNDERCOVERED" || o.composite_determination == "INCLUSION_AND_LIABILITIES_CONSISTENT"
  // SPEC S9
  ensures o.ratio_null ==> o.composite_determination == "LIABILITIES_INPUT_MISSING"
  // SPEC S10
  ensures !o.ratio_null && !o.inclusion_verified ==> o.composite_determination == "INCLUSION_FAILED"
  // CANDIDATE S11 (verdict compares the quotient, not the displayed value; sum/reportedNum < 1 exactly when the double quotient is)
  ensures !o.ratio_null && o.inclusion_verified && computedRootSum / reportedNum < 1.0 ==> o.composite_determination == "LIABILITIES_UNDERCOVERED"
  // CANDIDATE S12 (corrected: verdict compares the EXACT ratio sum/reportedNum, not the round4 display value)
  ensures !o.ratio_null && o.inclusion_verified && computedRootSum / reportedNum >= 1.0 ==> o.composite_determination == "INCLUSION_AND_LIABILITIES_CONSISTENT"
  // SPEC S13
  ensures o.attestation_source == attestationSource
  // SPEC S14
  ensures o.attestation_null == (|attestationSource| == 0)
{
  var inc := if porInputSupplied then inclusionVerifiedIn else false;
  var sum := if porInputSupplied then computedRootSum else 0.0;
  var supplied := reportedSupplied && reportedNum > 0.0;
  var repOut: real := if supplied then reportedNum else 0.0;
  var ratioNull := !supplied;
  var ratio: real := 0.0;
  if supplied {
    assert reportedNum > 0.0;
    ratio := KernelR4(sum / reportedNum);
  }
  var det: seq<char> := "LIABILITIES_INPUT_MISSING";
  if (!ratioNull) {
    if (!inc) {
      det := "INCLUSION_FAILED";
    } else if (sum / reportedNum < 1.0) {
      // verdict compares the EXACT ratio (kernel: exactRatio < 1); `ratio` is round4 display-only
      det := "LIABILITIES_UNDERCOVERED";
    } else {
      det := "INCLUSION_AND_LIABILITIES_CONSISTENT";
    }
  }
  var attNull := |attestationSource| == 0;
  o := Out(det, ratioNull, ratio, inc, sum, !supplied, repOut, attestationSource, attNull, porInputSupplied);
}

method TwinComputeFull(
  porInputSupplied: bool,
  inclusionVerifiedIn: bool,
  computedRootSum: real,
  reportedSupplied: bool,
  reportedNum: real,
  attestationSource: seq<char>
) returns (o: Out)
{
  o := TwinCompute(porInputSupplied, inclusionVerifiedIn, computedRootSum, reportedSupplied, reportedNum, attestationSource);
}

method AssertSpec(
  porInputSupplied: bool,
  inclusionVerifiedIn: bool,
  computedRootSum: real,
  reportedSupplied: bool,
  reportedNum: real,
  attestationSource: seq<char>
)
{
  var o := TwinCompute(porInputSupplied, inclusionVerifiedIn, computedRootSum, reportedSupplied, reportedNum, attestationSource);
  assert o.por_input_supplied == porInputSupplied;
  assert o.inclusion_verified == (if porInputSupplied then inclusionVerifiedIn else false);
  assert o.computed_root_sum == (if porInputSupplied then computedRootSum else 0.0);
  assert o.reported_out_null == !(reportedSupplied && reportedNum > 0.0);
  assert !o.reported_out_null ==> o.reported_total_liabilities_musd == reportedNum;
  assert o.ratio_null == o.reported_out_null;
  assert !o.ratio_null ==> o.reserve_to_liability_ratio == KernelR4(o.computed_root_sum / reportedNum);
  assert o.composite_determination == "LIABILITIES_INPUT_MISSING" || o.composite_determination == "INCLUSION_FAILED" || o.composite_determination == "LIABILITIES_UNDERCOVERED" || o.composite_determination == "INCLUSION_AND_LIABILITIES_CONSISTENT";
  assert o.ratio_null ==> o.composite_determination == "LIABILITIES_INPUT_MISSING";
  assert !o.ratio_null && !o.inclusion_verified ==> o.composite_determination == "INCLUSION_FAILED";
  assert !o.ratio_null && o.inclusion_verified && computedRootSum / reportedNum < 1.0 ==> o.composite_determination == "LIABILITIES_UNDERCOVERED";
  assert !o.ratio_null && o.inclusion_verified && computedRootSum / reportedNum >= 1.0 ==> o.composite_determination == "INCLUSION_AND_LIABILITIES_CONSISTENT";
  assert o.attestation_source == attestationSource;
  assert o.attestation_null == (|attestationSource| == 0);
}
