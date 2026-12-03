// Target: 505-tokenized-collateral-eligibility-checker
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money/notionals/adjusted values are `real`; haircuts and asset/tier codes are
// `int`. NO float types. asset class, DTC verdict and HQLA tier are
// post-classified by the twin driver into integer enumerations;
// transfer_restrictions is reduced to a single `restricted: bool`.
// +x.toFixed(2) is exact-real round-half-up floor(v*100+1/2)/100, opaque so the
// rounding lemmas are load-bearing. base_haircut=null is modeled by the pair
// (baseHaircut, baseHaircutNull); the driver emits null when the flag is set.
// The stated properties cover classification, haircut bounds, and rounding.
// Each property is stated and proved below.

const UST: int := 0
const AGENCY_MBS: int := 1
const IG_CORP: int := 2
const EQUITY: int := 3
const TOKENIZED_DEPOSIT: int := 4
const STABLECOIN: int := 5
const MMF: int := 6
const GILT: int := 7
const EU_SOVEREIGN: int := 8
const OTHER: int := 9
const CANTON_DTC: int := 10
const DTC_CUSTODIED: int := 11

const DTC_ELIGIBLE: int := 0
const FED_ELIGIBLE_VERIFY: int := 1
const INELIGIBLE_DTC: int := 2

const HQLA_L1: int := 0
const HQLA_L2A: int := 1
const HQLA_L2B: int := 2
const NON_HQLA: int := 3

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function isMmf(a: int): bool
{
  a == MMF
}

function dtcStatus(a: int): int
{
  if a == UST || a == CANTON_DTC || a == DTC_CUSTODIED then DTC_ELIGIBLE
  else if a == GILT || a == EU_SOVEREIGN || a == AGENCY_MBS then FED_ELIGIBLE_VERIFY
  else if a == TOKENIZED_DEPOSIT || a == STABLECOIN then INELIGIBLE_DTC
  else DTC_ELIGIBLE
}

function dtcOf(a: int): int
{
  if isMmf(a) then INELIGIBLE_DTC else dtcStatus(a)
}

function inL1(a: int): bool
{
  a == UST || a == GILT || a == EU_SOVEREIGN
}

function hqlaTier(a: int): int
{
  if inL1(a) then HQLA_L1
  else if a == AGENCY_MBS then HQLA_L2A
  else if a == IG_CORP || a == EQUITY then HQLA_L2B
  else NON_HQLA
}

function tierOf(a: int): int
{
  if isMmf(a) then NON_HQLA else hqlaTier(a)
}

function baseHaircut(a: int): int
{
  if inL1(a) then 0
  else if a == AGENCY_MBS then 15
  else if a == IG_CORP || a == EQUITY then 50
  else 0
}

function baseHaircutNull(a: int): bool
{
  hqlaTier(a) == NON_HQLA
}

function nullOf(a: int): bool
{
  isMmf(a) || baseHaircutNull(a)
}

function haircutAdj(restricted: bool): int
{
  if restricted then 5 else 0
}

function minInt(a: int, b: int): int
{
  if a <= b then a else b
}

function finalHaircut(a: int, restricted: bool): int
{
  if isMmf(a) then haircutAdj(restricted)
  else if baseHaircutNull(a) then haircutAdj(restricted)
  else minInt(baseHaircut(a) + haircutAdj(restricted), 100)
}

function adjustedRaw(notional: real, a: int, restricted: bool): real
{
  notional * (1.0 - (finalHaircut(a, restricted) as real) / 100.0)
}

datatype Out = Out(
  dtcStatus: int,
  hqlaTier: int,
  baseHaircut: int,
  baseHaircutNull: bool,
  haircutAdj: int,
  finalHaircut: int,
  adjustedValue: real
)

// ---------------- rounding / arithmetic glue ----------------
lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma MulNonneg(a: real, b: real)
  requires a >= 0.0
  requires b >= 0.0
  ensures a * b >= 0.0
{
  assert a * b == b * a;
  MulLeMonoLeft(b, 0.0, a);
}

lemma Round2Nonneg(x: real)
  requires 0.0 <= x
  ensures 0.0 <= round2(x)
{
  reveal round2();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma AdjRawNonneg(notional: real, a: int, restricted: bool)
  requires 0.0 <= notional
  ensures 0.0 <= adjustedRaw(notional, a, restricted)
{
  FinalHaircutBounds(a, restricted);
  var fh := finalHaircut(a, restricted);
  assert 0 <= fh <= 100;
  assert 0.0 <= 1.0 - (fh as real) / 100.0 <= 1.0;
  MulNonneg(notional, 1.0 - (fh as real) / 100.0);
}

// ---------------- M3: haircut bounds ----------------
lemma FinalHaircutBounds(a: int, restricted: bool)
  ensures 0 <= finalHaircut(a, restricted) <= 100
{
  var adj := haircutAdj(restricted);
  assert adj == 0 || adj == 5;
  if isMmf(a) || baseHaircutNull(a) {
    assert finalHaircut(a, restricted) == adj;
  } else {
    var b := baseHaircut(a);
    assert b == 0 || b == 15 || b == 50;
    assert finalHaircut(a, restricted) == minInt(b + adj, 100);
    assert 0 <= b + adj <= 100;
  }
}

lemma NonNullHaircutGeBase(a: int, restricted: bool)
  ensures !nullOf(a) ==> finalHaircut(a, restricted) >= baseHaircut(a)
{
  if nullOf(a) {
  } else {
    var adj := haircutAdj(restricted);
    var b := baseHaircut(a);
    assert adj == 0 || adj == 5;
    assert adj >= 0;
    assert b >= 0 && b <= 100;
    assert finalHaircut(a, restricted) == minInt(b + adj, 100);
    if b + adj <= 100 {
      assert minInt(b + adj, 100) == b + adj;
    } else {
      assert minInt(b + adj, 100) == 100;
    }
  }
}

// ---------------- compiled twin ----------------
method TwinCompute(a: int, notional: real, restricted: bool) returns (o: Out)
  // SPEC S1
  ensures o.dtcStatus == dtcOf(a)
  // SPEC S2
  ensures o.hqlaTier == tierOf(a)
  // SPEC S3
  ensures o.baseHaircutNull == nullOf(a)
  // SPEC S4
  ensures o.baseHaircut == baseHaircut(a)
  // SPEC S5
  ensures o.haircutAdj == haircutAdj(restricted)
  // SPEC S6
  ensures o.finalHaircut == finalHaircut(a, restricted)
  // SPEC S7
  ensures o.adjustedValue == round2(notional * (1.0 - (o.finalHaircut as real) / 100.0))
  // SPEC S8
  ensures (dtcOf(a) == FED_ELIGIBLE_VERIFY) <==> (a == GILT || a == EU_SOVEREIGN || a == AGENCY_MBS)
  // SPEC S9
  ensures (dtcOf(a) == INELIGIBLE_DTC) <==> (a == MMF || a == TOKENIZED_DEPOSIT || a == STABLECOIN)
  // SPEC S10
  ensures dtcOf(a) == DTC_ELIGIBLE || dtcOf(a) == FED_ELIGIBLE_VERIFY || dtcOf(a) == INELIGIBLE_DTC
  // SPEC S11
  ensures (tierOf(a) == HQLA_L1) <==> (a == UST || a == GILT || a == EU_SOVEREIGN)
  // SPEC S12
  ensures 0 <= o.finalHaircut <= 100
  // SPEC S13
  ensures o.haircutAdj == 0 || o.haircutAdj == 5
  // SPEC S14
  ensures 0.0 <= notional ==> 0.0 <= o.adjustedValue
  // Additional proven property
  ensures !o.baseHaircutNull ==> o.finalHaircut >= o.baseHaircut
  // Additional proven property
  ensures o.baseHaircutNull <==> o.hqlaTier == NON_HQLA
{
  assert (dtcOf(a) == FED_ELIGIBLE_VERIFY) <==> (a == GILT || a == EU_SOVEREIGN || a == AGENCY_MBS);
  assert (dtcOf(a) == INELIGIBLE_DTC) <==> (a == MMF || a == TOKENIZED_DEPOSIT || a == STABLECOIN);
  assert dtcOf(a) == DTC_ELIGIBLE || dtcOf(a) == FED_ELIGIBLE_VERIFY || dtcOf(a) == INELIGIBLE_DTC;
  assert (tierOf(a) == HQLA_L1) <==> (a == UST || a == GILT || a == EU_SOVEREIGN);
  assert nullOf(a) <==> tierOf(a) == NON_HQLA;
  assert haircutAdj(restricted) == 0 || haircutAdj(restricted) == 5;
  FinalHaircutBounds(a, restricted);
  NonNullHaircutGeBase(a, restricted);
  if 0.0 <= notional {
    AdjRawNonneg(notional, a, restricted);
    Round2Nonneg(adjustedRaw(notional, a, restricted));
  }
  var fh := finalHaircut(a, restricted);
  o := Out(dtcOf(a), tierOf(a), baseHaircut(a), nullOf(a), haircutAdj(restricted), fh,
           round2(notional * (1.0 - (fh as real) / 100.0)));
}

// Spec-consumer: makes TwinCompute's postconditions load-bearing for the
// verify-only mutation gate. Each assert is a reconciled spec clause.
method TwinPostconditionConsumer(a: int, notional: real, restricted: bool)
{
  var o := TwinCompute(a, notional, restricted);
  assert o.dtcStatus == dtcOf(a);
  assert o.hqlaTier == tierOf(a);
  assert o.baseHaircutNull == nullOf(a);
  assert o.baseHaircut == baseHaircut(a);
  assert o.haircutAdj == haircutAdj(restricted);
  assert o.finalHaircut == finalHaircut(a, restricted);
  assert o.adjustedValue == round2(notional * (1.0 - (o.finalHaircut as real) / 100.0));
  assert (dtcOf(a) == FED_ELIGIBLE_VERIFY) <==> (a == GILT || a == EU_SOVEREIGN || a == AGENCY_MBS);
  assert (dtcOf(a) == INELIGIBLE_DTC) <==> (a == MMF || a == TOKENIZED_DEPOSIT || a == STABLECOIN);
  assert dtcOf(a) == DTC_ELIGIBLE || dtcOf(a) == FED_ELIGIBLE_VERIFY || dtcOf(a) == INELIGIBLE_DTC;
  assert (tierOf(a) == HQLA_L1) <==> (a == UST || a == GILT || a == EU_SOVEREIGN);
  assert 0 <= o.finalHaircut <= 100;
  assert o.haircutAdj == 0 || o.haircutAdj == 5;
  assert 0.0 <= notional ==> 0.0 <= o.adjustedValue;
  assert !o.baseHaircutNull ==> o.finalHaircut >= o.baseHaircut;
  assert o.baseHaircutNull <==> o.hqlaTier == NON_HQLA;
}
