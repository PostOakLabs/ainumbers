// Target: art-496-l1-continuous-fee-runway
//
// Model of compute(pp) over exact reals: Dafny `real` IS the rationals.
// Money, rates, amounts are `real`; month counters and day offsets are `int`;
// strings are `seq<char>`. NO float types anywhere.
// Inputs are the resolved (nonnegative, defaulted, capped) values; the twin
// driver performs the kernel's nonNeg/default/min guards before the call.
// Math.round(v*30.4375) is floor(v*30.4375 + 1/2) over exact reals.
// months_to_depletion = -1 sentinel means the kernel's null.
// Clause ids S1-S24 are AGREED; S25 is CANDIDATE (not carried: exact refill
// sum formula is derivable only from the code, not from node.json/manifest).

function MaxReal(a: real, b: real): real
{
  if a >= b then a else b
}

function MinReal(a: real, b: real): real
{
  if a <= b then a else b
}

function roundDays(m: int): int
{
  ((m as real * 30.4375) + 0.5).Floor
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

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

lemma MultGeOne(pct: real)
  requires pct >= 0.0
  ensures 1.0 + pct / 100.0 >= 1.0
{
  assert pct / 100.0 >= 0.0;
}

datatype Out = Out(
  validatorCount: real,
  feeRate: real,
  growthPct: real,
  infraAnnual: real,
  balance: real,
  asOf: int,
  targetMonths: int,
  horizonMonths: int,
  feeRateDefaulted: bool,
  annualTco: real,
  feeComponentAnnual: real,
  infraComponentAnnual: real,
  monthsToDepletion: int,
  depletionOffsetDays: int,
  refillAmountRequired: real,
  runwayFlag: seq<char>
)

method TwinCompute(
  validatorCount: real,
  feeRate: real,
  growthPct: real,
  infraAnnual: real,
  balance: real,
  asOf: int,
  targetMonths: int,
  horizonMonths: int,
  feeRateDefaulted: bool
) returns (o: Out)
  requires validatorCount >= 0.0
  requires feeRate >= 0.0
  requires growthPct >= 0.0
  requires infraAnnual >= 0.0
  requires balance >= 0.0
  requires 0 <= targetMonths <= 1200
  requires 0 <= horizonMonths <= 1200
  // SPEC S1
  ensures o.validatorCount == validatorCount
  // SPEC S2
  ensures o.feeRate == feeRate
  // SPEC S3
  ensures o.growthPct == growthPct
  // SPEC S4
  ensures o.infraAnnual == infraAnnual
  // SPEC S5
  ensures o.balance == balance
  // SPEC S6
  ensures o.asOf == asOf
  // SPEC S7
  ensures o.targetMonths == targetMonths
  // SPEC S8
  ensures o.horizonMonths == horizonMonths
  // SPEC S9
  ensures o.feeRateDefaulted == feeRateDefaulted
  // SPEC S10
  ensures o.feeComponentAnnual == validatorCount * feeRate * 12.0
  // SPEC S11
  ensures o.infraComponentAnnual == infraAnnual
  // SPEC S12
  ensures o.annualTco == o.feeComponentAnnual + o.infraComponentAnnual
  // SPEC S13
  ensures o.monthsToDepletion == -1 || (0 <= o.monthsToDepletion && o.monthsToDepletion <= horizonMonths)
  // SPEC S14
  ensures o.monthsToDepletion == 0 ==> (balance <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0))
  // SPEC S15
  ensures o.monthsToDepletion > 0 ==> o.depletionOffsetDays == roundDays(o.monthsToDepletion)
  // SPEC S16
  ensures o.monthsToDepletion == 0 ==> o.depletionOffsetDays == 0
  // SPEC S17
  ensures o.monthsToDepletion == -1 ==> o.depletionOffsetDays == -1
  // SPEC S18
  ensures (balance <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0)) ==> o.runwayFlag == "L1_BALANCE_EXHAUSTED"
  // SPEC S19
  ensures o.runwayFlag == "L1_BALANCE_EXHAUSTED" ==> o.monthsToDepletion == 0
  // SPEC S20
  ensures o.runwayFlag == "L1_RUNWAY_SHORT" ==> (o.monthsToDepletion != -1 && o.monthsToDepletion < targetMonths)
  // SPEC S21
  ensures (o.monthsToDepletion > 0 && o.monthsToDepletion < targetMonths) ==> o.runwayFlag == "L1_RUNWAY_SHORT"
  // SPEC S22
  ensures o.runwayFlag == "L1_RUNWAY_OK" ==> !(balance <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0)) && (o.monthsToDepletion == -1 || o.monthsToDepletion >= targetMonths)
  // SPEC S23
  ensures o.refillAmountRequired >= 0.0
  // SPEC S24
  ensures (validatorCount == 0.0 && feeRate == 0.0 && infraAnnual == 0.0) ==> o.monthsToDepletion == -1
{
  var feeComp := validatorCount * feeRate * 12.0;
  var infraComp := infraAnnual;
  var annual := feeComp + infraComp;
  var hasBurn := feeComp > 0.0 || infraComp > 0.0;
  var monthlyInfra := infraAnnual / 12.0;
  var mult := 1.0 + growthPct / 100.0;
  MultGeOne(growthPct);
  assert mult >= 1.0;

  var mtd: int := -1;
  var offset: int := -1;

  if (balance <= 0.0 && hasBurn) {
    mtd := 0;
    offset := 0;
  } else if (!(validatorCount == 0.0 && feeRate == 0.0 && infraAnnual == 0.0)) {
    var bal: real := balance;
    var rate: real := feeRate;
    var t: int := 0;
    while (t < horizonMonths)
      invariant 0 <= t <= horizonMonths
      invariant mtd == -1 || (1 <= mtd <= horizonMonths)
      invariant bal <= balance
      invariant rate >= 0.0
    {
      if (t > 0 && t % 12 == 0) {
        rate := rate * mult;
        MulNonneg(rate, mult);
      }
      var cost: real := validatorCount * rate + monthlyInfra;
      MulNonneg(validatorCount, rate);
      assert cost >= 0.0;
      if (cost > 0.0) {
        bal := bal - cost;
        if (bal <= 0.0) {
          mtd := t + 1;
          offset := roundDays(mtd);
          break;
        }
      }
      t := t + 1;
    }
  }

  var flag: seq<char>;
  if (balance <= 0.0 && hasBurn) {
    flag := "L1_BALANCE_EXHAUSTED";
  } else if (mtd != -1 && mtd < targetMonths) {
    flag := "L1_RUNWAY_SHORT";
  } else {
    flag := "L1_RUNWAY_OK";
  }

  var refillSum: real := 0.0;
  var rrate: real := feeRate;
  var r: int := 0;
  while (r < targetMonths)
    invariant 0 <= r <= targetMonths
    invariant rrate >= 0.0
    invariant refillSum >= 0.0
  {
    if (r > 0 && r % 12 == 0) {
      rrate := rrate * mult;
      MulNonneg(rrate, mult);
    }
    var rcost: real := validatorCount * rrate + monthlyInfra;
    MulNonneg(validatorCount, rrate);
    assert rcost >= 0.0;
    refillSum := refillSum + rcost;
    r := r + 1;
  }
  var refill := MaxReal(0.0, refillSum - balance);

  o := Out(validatorCount, feeRate, growthPct, infraAnnual, balance, asOf,
           targetMonths, horizonMonths, feeRateDefaulted, annual, feeComp,
           infraComp, mtd, offset, refill, flag);
}

method AssertS1(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.validatorCount == vc;
}

method AssertS2(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.feeRate == fr;
}

method AssertS3(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.growthPct == gp;
}

method AssertS4(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.infraAnnual == ia;
}

method AssertS5(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.balance == bal;
}

method AssertS6(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.asOf == ao;
}

method AssertS7(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.targetMonths == tm;
}

method AssertS8(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.horizonMonths == hm;
}

method AssertS9(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.feeRateDefaulted == fd;
}

method AssertS10(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.feeComponentAnnual == vc * fr * 12.0;
}

method AssertS11(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.infraComponentAnnual == ia;
}

method AssertS12(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.annualTco == o.feeComponentAnnual + o.infraComponentAnnual;
}

method AssertS13(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.monthsToDepletion == -1 || (0 <= o.monthsToDepletion && o.monthsToDepletion <= hm);
}

method AssertS14(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.monthsToDepletion == 0 ==> (bal <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0));
}

method AssertS15(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.monthsToDepletion > 0 ==> o.depletionOffsetDays == roundDays(o.monthsToDepletion);
}

method AssertS16(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.monthsToDepletion == 0 ==> o.depletionOffsetDays == 0;
}

method AssertS17(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.monthsToDepletion == -1 ==> o.depletionOffsetDays == -1;
}

method AssertS18(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert (bal <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0)) ==> o.runwayFlag == "L1_BALANCE_EXHAUSTED";
}

method AssertS19(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.runwayFlag == "L1_BALANCE_EXHAUSTED" ==> o.monthsToDepletion == 0;
}

method AssertS20(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.runwayFlag == "L1_RUNWAY_SHORT" ==> (o.monthsToDepletion != -1 && o.monthsToDepletion < tm);
}

method AssertS21(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert (o.monthsToDepletion > 0 && o.monthsToDepletion < tm) ==> o.runwayFlag == "L1_RUNWAY_SHORT";
}

method AssertS22(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.runwayFlag == "L1_RUNWAY_OK" ==> !(bal <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0)) && (o.monthsToDepletion == -1 || o.monthsToDepletion >= tm);
}

method AssertS23(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert o.refillAmountRequired >= 0.0;
}

method AssertS24(vc: real, fr: real, gp: real, ia: real, bal: real, ao: int, tm: int, hm: int, fd: bool)
  requires vc >= 0.0 && fr >= 0.0 && gp >= 0.0 && ia >= 0.0 && bal >= 0.0
  requires 0 <= tm <= 1200 && 0 <= hm <= 1200
{
  var o := TwinCompute(vc, fr, gp, ia, bal, ao, tm, hm, fd);
  assert (vc == 0.0 && fr == 0.0 && ia == 0.0) ==> o.monthsToDepletion == -1;
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(validatorCount: real, feeRate: real, growthPct: real, infraAnnual: real, balance: real, asOf: int, targetMonths: int, horizonMonths: int, feeRateDefaulted: bool)
  requires validatorCount >= 0.0
  requires feeRate >= 0.0
  requires growthPct >= 0.0
  requires infraAnnual >= 0.0
  requires balance >= 0.0
  requires 0 <= targetMonths <= 1200
  requires 0 <= horizonMonths <= 1200
{
  var o := TwinCompute(validatorCount, feeRate, growthPct, infraAnnual, balance, asOf, targetMonths, horizonMonths, feeRateDefaulted);
  assert o.validatorCount == validatorCount;
  assert o.feeRate == feeRate;
  assert o.growthPct == growthPct;
  assert o.infraAnnual == infraAnnual;
  assert o.balance == balance;
  assert o.asOf == asOf;
  assert o.targetMonths == targetMonths;
  assert o.horizonMonths == horizonMonths;
  assert o.feeRateDefaulted == feeRateDefaulted;
  assert o.feeComponentAnnual == validatorCount * feeRate * 12.0;
  assert o.infraComponentAnnual == infraAnnual;
  assert o.annualTco == o.feeComponentAnnual + o.infraComponentAnnual;
  assert o.monthsToDepletion == -1 || (0 <= o.monthsToDepletion && o.monthsToDepletion <= horizonMonths);
  assert o.monthsToDepletion == 0 ==> (balance <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0));
  assert o.monthsToDepletion > 0 ==> o.depletionOffsetDays == roundDays(o.monthsToDepletion);
  assert o.monthsToDepletion == 0 ==> o.depletionOffsetDays == 0;
  assert o.monthsToDepletion == -1 ==> o.depletionOffsetDays == -1;
  assert (balance <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0)) ==> o.runwayFlag == "L1_BALANCE_EXHAUSTED";
  assert o.runwayFlag == "L1_BALANCE_EXHAUSTED" ==> o.monthsToDepletion == 0;
  assert o.runwayFlag == "L1_RUNWAY_SHORT" ==> (o.monthsToDepletion != -1 && o.monthsToDepletion < targetMonths);
  assert (o.monthsToDepletion > 0 && o.monthsToDepletion < targetMonths) ==> o.runwayFlag == "L1_RUNWAY_SHORT";
  assert o.runwayFlag == "L1_RUNWAY_OK" ==> !(balance <= 0.0 && (o.feeComponentAnnual > 0.0 || o.infraComponentAnnual > 0.0)) && (o.monthsToDepletion == -1 || o.monthsToDepletion >= targetMonths);
  assert o.refillAmountRequired >= 0.0;
  assert (validatorCount == 0.0 && feeRate == 0.0 && infraAnnual == 0.0) ==> o.monthsToDepletion == -1;
}
