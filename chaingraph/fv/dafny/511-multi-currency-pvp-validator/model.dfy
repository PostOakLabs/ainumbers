// Target: 511-multi-currency-pvp-validator
// Exact-rational Dafny twin of compute(). Self-contained; no include.
// No float types, no verification escapes. All FX/rounding decisions live here.

datatype MaybeReal = NoReal | YesReal(v: real)
datatype MaybeStr  = NoStr  | YesStr(s: string)
datatype LegIn = LegIn(ccy_sold: string, ccy_bought: string, notional: real, implied: MaybeReal)
datatype MaybeLeg = NoLeg | YesLeg(leg: LegIn)
datatype LegOut = LegOut(
  ccy_sold: string,
  ccy_bought: string,
  notional: real,
  implied_rate: MaybeReal,
  ref_rate: MaybeReal,
  notional_usd: real,
  rate_flag: MaybeStr
)
datatype Out = Out(
  verdict: string,
  pfmi_p12_status: string,
  herstatt_risk_status: string,
  finality_status: MaybeStr,
  atomicity_type: string,
  has_unwind_procedure: bool,
  has_canton_leg: bool,
  total_notional_usd: real,
  saccr_fx_addon_usd: real,
  leg_count: int,
  legs: seq<LegOut>
)

// --- FX reference table (USD base, mid-2025) ---

function fxKnown(c: string): bool
{
  c == "USD" || c == "EUR" || c == "GBP" || c == "JPY" || c == "CHF" || c == "HKD" || c == "SGD"
}

function fxRate(c: string): real
{
  if c == "USD" then 1.0
  else if c == "EUR" then 0.920
  else if c == "GBP" then 0.790
  else if c == "JPY" then 154.00
  else if c == "CHF" then 0.900
  else if c == "HKD" then 7.780
  else if c == "SGD" then 1.340
  else 1.0
}

function refQuot(sold: string, bought: string): real
{
  fxRate(sold) / fxRate(bought)
}

function absDiff(a: real, b: real): real
{
  if a >= b then a - b else b - a
}

// --- load-bearing rounding contracts ---

function {:opaque} round2(x: real): real
  ensures round2(x) == ((x * 100.0 + 0.5).Floor as real) / 100.0
{
  ((x * 100.0 + 0.5).Floor as real) / 100.0
}

function {:opaque} round6(x: real): real
  ensures round6(x) == ((x * 1000000.0 + 0.5).Floor as real) / 1000000.0
{
  ((x * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

// --- per-leg decisions, all in Dafny ---

function rateBad(sold: string, bought: string, imp: MaybeReal): bool
{
  if !fxKnown(sold) || !fxKnown(bought) then false
  else match imp
    case NoReal => false
    case YesReal(v) => v > 0.0 && absDiff(v, refQuot(sold, bought)) / refQuot(sold, bought) > 0.20
}

function usdOf(notional: real, ccy: string): real
{
  if fxKnown(ccy) then notional / fxRate(ccy) else notional
}

function legRef(sold: string, bought: string): MaybeReal
{
  if fxKnown(sold) && fxKnown(bought) then YesReal(round6(refQuot(sold, bought))) else NoReal
}

function legFlag(sold: string, bought: string, imp: MaybeReal): MaybeStr
{
  if rateBad(sold, bought, imp) then YesStr("PVP_RATE_IMPLAUSIBLE") else NoStr
}

function computeLeg(inp: LegIn): LegOut
{
  LegOut(inp.ccy_sold, inp.ccy_bought, inp.notional, inp.implied,
         legRef(inp.ccy_sold, inp.ccy_bought),
         round2(usdOf(inp.notional, inp.ccy_sold)),
         legFlag(inp.ccy_sold, inp.ccy_bought, inp.implied))
}

function activeLegs(l0: MaybeLeg, l1: MaybeLeg, l2: MaybeLeg, l3: MaybeLeg): seq<LegIn>
{
  (if l0.NoLeg? then [] else [l0.leg]) +
  (if l1.NoLeg? then [] else [l1.leg]) +
  (if l2.NoLeg? then [] else [l2.leg]) +
  (if l3.NoLeg? then [] else [l3.leg])
}

function computeLegs(ins: seq<LegIn>): seq<LegOut>
  decreases |ins|
{
  if |ins| == 0 then [] else [computeLeg(ins[0])] + computeLegs(ins[1..])
}

lemma ComputeLegsLength(ins: seq<LegIn>)
  decreases |ins|
  ensures |computeLegs(ins)| == |ins|
{
  if |ins| > 0 {
    ComputeLegsLength(ins[1..]);
  }
}

lemma ActiveLegsBound(l0: MaybeLeg, l1: MaybeLeg, l2: MaybeLeg, l3: MaybeLeg)
  ensures |activeLegs(l0, l1, l2, l3)| <= 4
{
}

function sumUSD(ls: seq<LegOut>): real
  decreases |ls|
{
  if |ls| == 0 then 0.0 else ls[0].notional_usd + sumUSD(ls[1..])
}

function anyBadRate(ls: seq<LegOut>): bool
  decreases |ls|
{
  if |ls| == 0 then false
  else ls[0].rate_flag == YesStr("PVP_RATE_IMPLAUSIBLE") || anyBadRate(ls[1..])
}

// --- status and verdict decisions ---

function pfmiOf(a: string, canton: bool): string
{
  if a == "atomic_pvp" && canton then "PFMI_P12_COMPLIANT"
  else if a == "atomic_pvp" && !canton then "CONDITIONAL"
  else if a == "sequential_pvp" then "CONDITIONAL"
  else "NON_COMPLIANT"
}

function herstattOf(a: string, canton: bool): string
{
  if a == "atomic_pvp" && canton then "HERSTATT_RISK_ELIMINATED"
  else if a == "atomic_pvp" && !canton then "HERSTATT_RISK_REDUCED"
  else if a == "sequential_pvp" then "HERSTATT_RISK_RESIDUAL"
  else "HERSTATT_RISK_PRESENT"
}

function finalityOf(f: string): MaybeStr
{
  if f == "irrevocable_realtime" then YesStr("FINALITY_CONFIRMED")
  else if f == "irrevocable_eod" then YesStr("FINALITY_EOD")
  else if f == "provisional" then YesStr("FINALITY_PROVISIONAL")
  else NoStr
}

function residual(a: string, canton: bool, f: string, unwind: bool, ls: seq<LegOut>): bool
{
  (a == "atomic_pvp" && !canton) ||
  a == "sequential_pvp" ||
  f == "irrevocable_eod" || f == "provisional" ||
  (f != "irrevocable_realtime" && f != "irrevocable_eod" && f != "provisional") ||
  !unwind || anyBadRate(ls)
}

function verdictOf(a: string, res: bool): string
{
  if a == "free_payment" then "FAIL"
  else if res then "CONDITIONAL"
  else "PASS"
}

// --- scored entry point ---

method TwinCompute(
  l0: MaybeLeg, l1: MaybeLeg, l2: MaybeLeg, l3: MaybeLeg,
  atomicity_type: string, finality_type: string,
  has_unwind_procedure: bool, canton_leg: bool
) returns (o: Out)
  ensures o.leg_count == |o.legs|
  ensures 0 <= o.leg_count && o.leg_count <= 4
  ensures o.total_notional_usd == sumUSD(o.legs)
  ensures o.saccr_fx_addon_usd == round2(o.total_notional_usd * 0.04)
  ensures o.atomicity_type == atomicity_type
  ensures o.has_unwind_procedure == has_unwind_procedure
  ensures o.has_canton_leg == canton_leg
  ensures atomicity_type == "atomic_pvp" && canton_leg ==> o.pfmi_p12_status == "PFMI_P12_COMPLIANT"
  ensures atomicity_type == "atomic_pvp" && canton_leg ==> o.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED"
  ensures atomicity_type == "atomic_pvp" && !canton_leg ==> o.pfmi_p12_status == "CONDITIONAL"
  ensures atomicity_type == "atomic_pvp" && !canton_leg ==> o.herstatt_risk_status == "HERSTATT_RISK_REDUCED"
  ensures atomicity_type == "sequential_pvp" ==> o.pfmi_p12_status == "CONDITIONAL"
  ensures atomicity_type == "sequential_pvp" ==> o.herstatt_risk_status == "HERSTATT_RISK_RESIDUAL"
  ensures atomicity_type != "atomic_pvp" && atomicity_type != "sequential_pvp" ==> o.pfmi_p12_status == "NON_COMPLIANT"
  ensures atomicity_type != "atomic_pvp" && atomicity_type != "sequential_pvp" ==> o.herstatt_risk_status == "HERSTATT_RISK_PRESENT"
  ensures finality_type == "irrevocable_realtime" ==> o.finality_status == YesStr("FINALITY_CONFIRMED")
  ensures finality_type == "irrevocable_eod" ==> o.finality_status == YesStr("FINALITY_EOD")
  ensures finality_type == "provisional" ==> o.finality_status == YesStr("FINALITY_PROVISIONAL")
  ensures finality_type != "irrevocable_realtime" && finality_type != "irrevocable_eod" && finality_type != "provisional" ==> o.finality_status == NoStr
  ensures atomicity_type == "free_payment" ==> o.verdict == "FAIL"
  ensures atomicity_type == "atomic_pvp" && canton_leg && finality_type == "irrevocable_realtime" && has_unwind_procedure && !anyBadRate(o.legs) ==> o.verdict == "PASS"
  ensures o.verdict == "PASS" || o.verdict == "CONDITIONAL" || o.verdict == "FAIL"
  ensures o.verdict == "PASS" ==> finality_type == "irrevocable_realtime" && has_unwind_procedure
  ensures o.verdict == "FAIL" ==> o.pfmi_p12_status == "NON_COMPLIANT"
  ensures o.verdict == "FAIL" ==> o.herstatt_risk_status == "HERSTATT_RISK_PRESENT"
  ensures o.pfmi_p12_status == "PFMI_P12_COMPLIANT" ==> o.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED"
  ensures o.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED" ==> o.pfmi_p12_status == "PFMI_P12_COMPLIANT"
{
  var ins := activeLegs(l0, l1, l2, l3);
  ActiveLegsBound(l0, l1, l2, l3);
  ComputeLegsLength(ins);
  var ls := computeLegs(ins);
  var tot := sumUSD(ls);
  var res := residual(atomicity_type, canton_leg, finality_type, has_unwind_procedure, ls);
  o := Out(
    verdictOf(atomicity_type, res),
    pfmiOf(atomicity_type, canton_leg),
    herstattOf(atomicity_type, canton_leg),
    finalityOf(finality_type),
    atomicity_type,
    has_unwind_procedure,
    canton_leg,
    tot,
    round2(tot * 0.04),
    |ls|,
    ls
  );
}

// Wrapper: single delegated call, no contract of its own.
method TwinComputeFull(
  l0: MaybeLeg, l1: MaybeLeg, l2: MaybeLeg, l3: MaybeLeg,
  atomicity_type: string, finality_type: string,
  has_unwind_procedure: bool, canton_leg: bool
) returns (o: Out)
{
  o := TwinCompute(l0, l1, l2, l3, atomicity_type, finality_type,
                   has_unwind_procedure, canton_leg);
}

// --- non-vacuous concrete witness lemmas ---

lemma WitnessMinimalAtomicCanton()
  ensures pfmiOf("atomic_pvp", true) == "PFMI_P12_COMPLIANT"
  ensures herstattOf("atomic_pvp", true) == "HERSTATT_RISK_ELIMINATED"
  ensures finalityOf("irrevocable_realtime") == YesStr("FINALITY_CONFIRMED")
  ensures verdictOf("atomic_pvp", false) == "PASS"
  ensures refQuot("USD", "EUR") == 1.0 / 0.920
  ensures round6(refQuot("USD", "EUR")) == 1.086957
  ensures round2(1000000.0) == 1000000.0
{
}

lemma WitnessFreePaymentResidual()
  ensures pfmiOf("free_payment", true) == "NON_COMPLIANT"
  ensures herstattOf("free_payment", true) == "HERSTATT_RISK_PRESENT"
  ensures finalityOf("irrevocable_eod") == YesStr("FINALITY_EOD")
  ensures residual("free_payment", true, "irrevocable_eod", false, []) == true
  ensures verdictOf("free_payment", true) == "FAIL"
  ensures verdictOf("sequential_pvp", true) == "CONDITIONAL"
  ensures anyBadRate([LegOut("USD", "EUR", 1.0, YesReal(0.92), YesReal(1.086957), 1.0,
                              YesStr("PVP_RATE_IMPLAUSIBLE"))]) == true
{
}

lemma WitnessRateBridge()
  ensures rateBad("USD", "EUR", YesReal(0.92)) == false
  ensures rateBad("USD", "EUR", YesReal(1.5)) == true
  ensures rateBad("USD", "XYZ", YesReal(1.5)) == false
  ensures legRef("USD", "EUR") == YesReal(1.086957)
  ensures legFlag("USD", "EUR", YesReal(0.92)) == NoStr
  ensures legFlag("USD", "EUR", YesReal(1.5)) == YesStr("PVP_RATE_IMPLAUSIBLE")
  ensures usdOf(1000000.0, "USD") == 1000000.0
{
}

// Contract consumer: mirrors every published postcondition on arbitrary inputs.
method AssertSpec(
  l0: MaybeLeg, l1: MaybeLeg, l2: MaybeLeg, l3: MaybeLeg,
  atomicity_type: string, finality_type: string,
  has_unwind_procedure: bool, canton_leg: bool
)
{
  var o := TwinCompute(l0, l1, l2, l3, atomicity_type, finality_type,
                       has_unwind_procedure, canton_leg);
  assert o.leg_count == |o.legs|;
  assert |o.legs| == o.leg_count;
  assert 0 <= o.leg_count;
  assert o.leg_count <= 4;
  assert o.total_notional_usd == sumUSD(o.legs);
  assert sumUSD(o.legs) == o.total_notional_usd;
  assert o.saccr_fx_addon_usd == round2(o.total_notional_usd * 0.04);
  assert o.atomicity_type == atomicity_type;
  assert atomicity_type == o.atomicity_type;
  assert o.has_unwind_procedure == has_unwind_procedure;
  assert has_unwind_procedure == o.has_unwind_procedure;
  assert o.has_canton_leg == canton_leg;
  assert canton_leg == o.has_canton_leg;
  if atomicity_type == "atomic_pvp" && canton_leg {
    assert o.pfmi_p12_status == "PFMI_P12_COMPLIANT";
    assert o.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED";
  }
  if atomicity_type == "atomic_pvp" && !canton_leg {
    assert o.pfmi_p12_status == "CONDITIONAL";
    assert o.herstatt_risk_status == "HERSTATT_RISK_REDUCED";
  }
  if atomicity_type == "sequential_pvp" {
    assert o.pfmi_p12_status == "CONDITIONAL";
    assert o.herstatt_risk_status == "HERSTATT_RISK_RESIDUAL";
  }
  if atomicity_type != "atomic_pvp" && atomicity_type != "sequential_pvp" {
    assert o.pfmi_p12_status == "NON_COMPLIANT";
    assert o.herstatt_risk_status == "HERSTATT_RISK_PRESENT";
  }
  if finality_type == "irrevocable_realtime" { assert o.finality_status == YesStr("FINALITY_CONFIRMED"); }
  if finality_type == "irrevocable_eod" { assert o.finality_status == YesStr("FINALITY_EOD"); }
  if finality_type == "provisional" { assert o.finality_status == YesStr("FINALITY_PROVISIONAL"); }
  if finality_type != "irrevocable_realtime" && finality_type != "irrevocable_eod" && finality_type != "provisional" {
    assert o.finality_status == NoStr;
  }
  if atomicity_type == "free_payment" { assert o.verdict == "FAIL"; }
  if atomicity_type == "atomic_pvp" && canton_leg && finality_type == "irrevocable_realtime" && has_unwind_procedure && !anyBadRate(o.legs) {
    assert o.verdict == "PASS";
  }
  assert o.verdict == "PASS" || o.verdict == "CONDITIONAL" || o.verdict == "FAIL";
  if o.verdict == "PASS" { assert finality_type == "irrevocable_realtime" && has_unwind_procedure; }
  if o.verdict == "FAIL" {
    assert o.pfmi_p12_status == "NON_COMPLIANT";
    assert o.herstatt_risk_status == "HERSTATT_RISK_PRESENT";
  }
  if o.pfmi_p12_status == "PFMI_P12_COMPLIANT" { assert o.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED"; }
  if o.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED" { assert o.pfmi_p12_status == "PFMI_P12_COMPLIANT"; }
}

// Concrete replay of the golden vector plus branch witnesses.
method AssertSpecConcrete()
{
  var g := TwinCompute(
    YesLeg(LegIn("USD", "EUR", 1000000.0, YesReal(0.92))),
    NoLeg, NoLeg, NoLeg,
    "atomic_pvp", "irrevocable_realtime", true, true);
  assert g.pfmi_p12_status == "PFMI_P12_COMPLIANT";
  assert g.herstatt_risk_status == "HERSTATT_RISK_ELIMINATED";
  assert g.finality_status == YesStr("FINALITY_CONFIRMED");
  assert g.atomicity_type == "atomic_pvp";
  assert g.has_unwind_procedure && g.has_canton_leg;
  assert 0 <= g.leg_count && g.leg_count <= 4;
  assert g.total_notional_usd == sumUSD(g.legs);
  assert g.saccr_fx_addon_usd == round2(g.total_notional_usd * 0.04);

  var f := TwinCompute(NoLeg, NoLeg, NoLeg, NoLeg,
                       "free_payment", "irrevocable_eod", false, false);
  assert f.verdict == "FAIL";
  assert f.pfmi_p12_status == "NON_COMPLIANT";
  assert f.herstatt_risk_status == "HERSTATT_RISK_PRESENT";
  assert f.finality_status == YesStr("FINALITY_EOD");
  assert 0 <= f.leg_count && f.leg_count <= 4;
  assert f.total_notional_usd == sumUSD(f.legs);

  var s := TwinCompute(
    YesLeg(LegIn("USD", "EUR", 1000000.0, YesReal(1.5))),
    NoLeg, NoLeg, NoLeg,
    "sequential_pvp", "provisional", false, true);
  assert s.verdict == "CONDITIONAL";
  assert s.pfmi_p12_status == "CONDITIONAL";
  assert s.herstatt_risk_status == "HERSTATT_RISK_RESIDUAL";
  assert s.finality_status == YesStr("FINALITY_PROVISIONAL");
}

lemma WitnessGoldenVectorTotals()
  ensures |activeLegs(YesLeg(LegIn("USD", "EUR", 1000000.0, YesReal(0.92))), NoLeg, NoLeg, NoLeg)| == 1
  ensures sumUSD(computeLegs(activeLegs(YesLeg(LegIn("USD", "EUR", 1000000.0, YesReal(0.92))), NoLeg, NoLeg, NoLeg))) == 1000000.0
  ensures computeLeg(LegIn("USD", "EUR", 1000000.0, YesReal(0.92))).ref_rate == YesReal(1.086957)
  ensures computeLeg(LegIn("USD", "EUR", 1000000.0, YesReal(0.92))).notional_usd == 1000000.0
  ensures computeLeg(LegIn("USD", "EUR", 1000000.0, YesReal(0.92))).rate_flag == NoStr
  ensures sumUSD(computeLegs(activeLegs(NoLeg, NoLeg, NoLeg, NoLeg))) == 0.0
{
}
