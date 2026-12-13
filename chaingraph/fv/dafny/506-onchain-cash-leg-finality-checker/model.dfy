// Target: 506-onchain-cash-leg-finality-checker
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Exact-rational model of compute(pp). Money/rates/pcts are `real`, codes are
// `int`, booleans are `bool`. NO float types. String classification and
// defaulting live in the twin driver: finality_model -> fm code
// 0=atomic_dvp_bound, 1=conditional_irrevocable, 2=standard_blockchain,
// 3=traditional_wire, 4=unknown/default; jurisdiction -> isUS; redemption_window
// -> t2. The golden +x.toFixed(1) is exact round1 = floor(v*10+1/2)/10 for
// nonneg v (symmetric for negatives), marked opaque so rounding is load-bearing.
// The stated properties cover finality classification and rounding.

function {:opaque} round1(v: real): real
{
  if v >= 0.0 then ((v * 10.0 + 0.5).Floor as real) / 10.0
  else -(((-v) * 10.0 + 0.5).Floor as real) / 10.0
}

function finalityFlag(fm: int): int
{
  if fm == 0 then 0 else if fm == 1 then 1 else if fm == 2 then 2 else if fm == 3 then 3 else 2
}

function finalityPass(fm: int): bool
{
  fm != 3
}

function geniusFail(isUS: bool, reserve: bool, c: real, t: real, r: real): bool
{
  isUS && !reserve && c + t + r < 95.0
}

function depegWide(d: real): bool
{
  d > 100.0
}

function micaGap(t2: bool): bool
{
  t2
}

function hasCritical(fm: int, isUS: bool, reserve: bool, c: real, t: real, r: real): bool
{
  fm == 3 || geniusFail(isUS, reserve, c, t, r)
}

function hasGaps(dw: bool, mg: bool): bool
{
  dw || mg
}

function verdictOf(hc: bool, hg: bool): int
{
  if hc then 2 else if hg then 1 else 0
}

datatype Out = Out(
  verdict: int,
  finality_flag: int,
  finality_pass: bool,
  has_critical: bool,
  has_gaps: bool,
  genius_sum: real,
  depeg_wide: bool,
  mica_gap: bool
)

lemma Round1Nonneg(v: real)
  requires 0.0 <= v
  ensures 0.0 <= round1(v)
{
  reveal round1();
  assert 0.0 <= v * 10.0 + 0.5;
  assert 0 <= (v * 10.0 + 0.5).Floor;
}

lemma VerdictCriticalIff(hc: bool, hg: bool)
  ensures (verdictOf(hc, hg) == 2) == hc
{
}

method TwinCompute(fm: int, isUS: bool, reserve: bool, c: real, t: real, r: real, d: real, t2: bool) returns (o: Out)
  requires true
  // SPEC S1
  ensures o.finality_flag == finalityFlag(fm)
  // SPEC S2
  ensures o.finality_pass == finalityPass(fm)
  // SPEC S3
  ensures o.genius_sum == round1(c + t + r)
  // SPEC S4
  ensures o.depeg_wide == depegWide(d)
  // SPEC S5
  ensures o.mica_gap == micaGap(t2)
  // SPEC S6
  ensures o.has_critical == hasCritical(fm, isUS, reserve, c, t, r)
  // SPEC S7
  ensures o.has_gaps == (o.depeg_wide || o.mica_gap)
  // SPEC S8
  ensures o.verdict == verdictOf(o.has_critical, o.has_gaps)
  // Additional proven property
  ensures (o.verdict == 2) == o.has_critical
  // Additional proven property
  ensures (o.verdict == 1) == (!o.has_critical && o.has_gaps)
  // Additional proven property
  ensures (o.verdict == 0) == (!o.has_critical && !o.has_gaps)
  // Additional proven property
  ensures o.finality_pass == false ==> o.verdict == 2
  // Additional proven property
  ensures o.depeg_wide ==> o.verdict != 0
  // Additional proven property
  ensures o.mica_gap ==> o.verdict != 0
{
  var hc := hasCritical(fm, isUS, reserve, c, t, r);
  var dw := depegWide(d);
  var mg := micaGap(t2);
  var hg := hasGaps(dw, mg);
  VerdictCriticalIff(hc, hg);
  if 0.0 <= c + t + r {
    Round1Nonneg(c + t + r);
  }
  var vd := verdictOf(hc, hg);
  o := Out(vd, finalityFlag(fm), finalityPass(fm), hc, hg, round1(c + t + r), dw, mg);
}

method TwinPostconditionConsumer(fm: int, isUS: bool, reserve: bool, c: real, t: real, r: real, d: real, t2: bool)
  requires true
{
  var o := TwinCompute(fm, isUS, reserve, c, t, r, d, t2);
  assert o.finality_flag == finalityFlag(fm);
  assert o.finality_pass == finalityPass(fm);
  assert o.genius_sum == round1(c + t + r);
  assert o.depeg_wide == depegWide(d);
  assert o.mica_gap == micaGap(t2);
  assert o.has_critical == hasCritical(fm, isUS, reserve, c, t, r);
  assert o.has_gaps == (o.depeg_wide || o.mica_gap);
  assert o.verdict == verdictOf(o.has_critical, o.has_gaps);
  assert (o.verdict == 2) == o.has_critical;
  assert (o.verdict == 1) == (!o.has_critical && o.has_gaps);
  assert (o.verdict == 0) == (!o.has_critical && !o.has_gaps);
  assert o.finality_pass == false ==> o.verdict == 2;
  assert o.depeg_wide ==> o.verdict != 0;
  assert o.mica_gap ==> o.verdict != 0;
}
