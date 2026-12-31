// Solvency II SCR/MCR coverage ratio and own-funds tiering model (exact rational arithmetic with 2-decimal rounding).

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)

datatype Input = Input(
  eligible_own_funds: OptRat,
  tier1_unrestricted: OptRat,
  tier1_restricted: OptRat,
  tier2: OptRat,
  tier3: OptRat,
  scr: OptRat,
  mcr: OptRat
)

datatype Output = Output(
  scr_coverage_ratio: Rat,
  mcr_coverage_ratio: Rat,
  scr_breached: bool,
  mcr_breached: bool,
  tiering_ok: bool,
  tier1_unrestricted_pct_of_scr: Rat,
  tier1_total_pct_of_scr: Rat,
  tier3_pct_of_scr: Rat,
  tier1_total_limit_ok: bool,
  tier3_limit_ok: bool,
  tier2_tier3_pct_of_scr: Rat,
  tier2_tier3_limit_ok: bool,
  tier1_restricted_pct_of_tier1: Rat,
  tier1_restricted_share_ok: bool,
  eligible_own_funds: Rat,
  scr: Rat,
  mcr: Rat
)

const ROUND2_SCALE: PosInt := 100
const BREACH_PCT: int := 100
const T1_TOTAL_MULT: int := 2
const T3_NUM_MULT: int := 100
const T3_SCR_MULT: int := 15
const T2_T3_MULT: int := 2
const T1_RESTR_MULT: int := 5

function OptRatOrZero(x: OptRat): Rat
{
  if x.SomeRat? then x.r else Rat(0, 1)
}

function {:opaque} RatAdd(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function {:opaque} RatScale(a: Rat, k: int): Rat
{
  Rat(a.num * k, a.den)
}

predicate {:opaque} RatGe(a: Rat, b: Rat) { a.num * b.den >= b.num * a.den }
predicate {:opaque} RatLe(a: Rat, b: Rat) { a.num * b.den <= b.num * a.den }
predicate {:opaque} RatLt(a: Rat, b: Rat) { a.num * b.den < b.num * a.den }

function {:opaque} Round2(r: Rat): Rat
{
  Rat((2 * r.num * ROUND2_SCALE + r.den) / (2 * r.den), ROUND2_SCALE)
}

function {:opaque} PctOf(num: Rat, den: Rat): Rat
{
  if den.num > 0 then Round2(Rat(num.num * den.den * 100, num.den * den.num))
  else Rat(0, 1)
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.eligible_own_funds == OptRatOrZero(inp.eligible_own_funds)
  ensures o.scr == OptRatOrZero(inp.scr) && o.mcr == OptRatOrZero(inp.mcr)
  ensures o.scr_coverage_ratio == PctOf(o.eligible_own_funds, o.scr)
  ensures o.mcr_coverage_ratio == PctOf(o.eligible_own_funds, o.mcr)
  ensures o.tier1_unrestricted_pct_of_scr == PctOf(OptRatOrZero(inp.tier1_unrestricted), o.scr)
  ensures o.tier1_total_pct_of_scr == PctOf(RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)), o.scr)
  ensures o.tier2_tier3_pct_of_scr == PctOf(RatAdd(OptRatOrZero(inp.tier2), OptRatOrZero(inp.tier3)), o.scr)
  ensures o.tier3_pct_of_scr == PctOf(OptRatOrZero(inp.tier3), o.scr)
  ensures o.tier1_restricted_pct_of_tier1 == PctOf(OptRatOrZero(inp.tier1_restricted), RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)))
  ensures o.tier1_total_limit_ok == (o.scr.num > 0 && RatGe(RatScale(RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)), T1_TOTAL_MULT), o.scr))
  ensures o.tier3_limit_ok == (if o.scr.num > 0 then RatLt(RatScale(OptRatOrZero(inp.tier3), T3_NUM_MULT), RatScale(o.scr, T3_SCR_MULT)) else true)
  ensures o.tier2_tier3_limit_ok == (if o.scr.num > 0 then RatLe(RatScale(RatAdd(OptRatOrZero(inp.tier2), OptRatOrZero(inp.tier3)), T2_T3_MULT), o.scr) else true)
  ensures o.tier1_restricted_share_ok == (var t1t := RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)); if t1t.num > 0 then RatLt(RatScale(OptRatOrZero(inp.tier1_restricted), T1_RESTR_MULT), t1t) else true)
  ensures o.scr_breached == (o.scr.num > 0 && o.scr_coverage_ratio.num < BREACH_PCT * o.scr_coverage_ratio.den)
  ensures o.mcr_breached == (o.mcr.num > 0 && o.mcr_coverage_ratio.num < BREACH_PCT * o.mcr_coverage_ratio.den)
  ensures o.tiering_ok == (o.tier1_total_limit_ok && o.tier3_limit_ok && o.tier2_tier3_limit_ok && o.tier1_restricted_share_ok)
{
  var own := OptRatOrZero(inp.eligible_own_funds);
  var t1u := OptRatOrZero(inp.tier1_unrestricted);
  var t1r := OptRatOrZero(inp.tier1_restricted);
  var t2 := OptRatOrZero(inp.tier2);
  var t3 := OptRatOrZero(inp.tier3);
  var scr := OptRatOrZero(inp.scr);
  var mcr := OptRatOrZero(inp.mcr);

  var t1t := RatAdd(t1u, t1r);
  var t23 := RatAdd(t2, t3);

  var scrRatio := PctOf(own, scr);
  var mcrRatio := PctOf(own, mcr);
  var t1uPct := PctOf(t1u, scr);
  var t1tPct := PctOf(t1t, scr);
  var t23Pct := PctOf(t23, scr);
  var t3Pct := PctOf(t3, scr);
  var t1rPct := PctOf(t1r, t1t);

  var t1tOk := scr.num > 0 && RatGe(RatScale(t1t, T1_TOTAL_MULT), scr);
  var t3Ok := if scr.num > 0 then RatLt(RatScale(t3, T3_NUM_MULT), RatScale(scr, T3_SCR_MULT)) else true;
  var t23Ok := if scr.num > 0 then RatLe(RatScale(t23, T2_T3_MULT), scr) else true;
  var t1rOk := if t1t.num > 0 then RatLt(RatScale(t1r, T1_RESTR_MULT), t1t) else true;

  var scrBreach := scr.num > 0 && scrRatio.num < BREACH_PCT * scrRatio.den;
  var mcrBreach := mcr.num > 0 && mcrRatio.num < BREACH_PCT * mcrRatio.den;
  var tierOk := t1tOk && t3Ok && t23Ok && t1rOk;

  o := Output(
    scrRatio, mcrRatio, scrBreach, mcrBreach, tierOk,
    t1uPct, t1tPct, t3Pct, t1tOk, t3Ok, t23Pct, t23Ok,
    t1rPct, t1rOk, own, scr, mcr
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  var own := OptRatOrZero(inp.eligible_own_funds);
  var t1u := OptRatOrZero(inp.tier1_unrestricted);
  var t1r := OptRatOrZero(inp.tier1_restricted);
  var t2 := OptRatOrZero(inp.tier2);
  var t3 := OptRatOrZero(inp.tier3);
  var scr := OptRatOrZero(inp.scr);
  var mcr := OptRatOrZero(inp.mcr);
  var t1t := RatAdd(t1u, t1r);
  var t23 := RatAdd(t2, t3);
  assert o.eligible_own_funds == own && o.scr == scr && o.mcr == mcr;
  assert o.scr_coverage_ratio == PctOf(own, scr) && o.mcr_coverage_ratio == PctOf(own, mcr);
  assert o.tier1_unrestricted_pct_of_scr == PctOf(t1u, scr) && o.tier1_total_pct_of_scr == PctOf(t1t, scr);
  assert o.tier2_tier3_pct_of_scr == PctOf(t23, scr) && o.tier3_pct_of_scr == PctOf(t3, scr);
  assert o.tier1_restricted_pct_of_tier1 == PctOf(t1r, t1t);
  assert o.tier1_total_limit_ok == (scr.num > 0 && RatGe(RatScale(t1t, T1_TOTAL_MULT), scr));
  assert o.tier3_limit_ok == (if scr.num > 0 then RatLt(RatScale(t3, T3_NUM_MULT), RatScale(scr, T3_SCR_MULT)) else true);
  assert o.tier2_tier3_limit_ok == (if scr.num > 0 then RatLe(RatScale(t23, T2_T3_MULT), scr) else true);
  assert o.tier1_restricted_share_ok == (if t1t.num > 0 then RatLt(RatScale(t1r, T1_RESTR_MULT), t1t) else true);
  assert o.scr_breached == (scr.num > 0 && o.scr_coverage_ratio.num < BREACH_PCT * o.scr_coverage_ratio.den);
  assert o.mcr_breached == (mcr.num > 0 && o.mcr_coverage_ratio.num < BREACH_PCT * o.mcr_coverage_ratio.den);
  assert o.tiering_ok == (o.tier1_total_limit_ok && o.tier3_limit_ok && o.tier2_tier3_limit_ok && o.tier1_restricted_share_ok);
}

lemma WitnessConstantsAndHelpers()
  ensures ROUND2_SCALE == 100 && BREACH_PCT == 100
  ensures T1_TOTAL_MULT == 2 && T3_NUM_MULT == 100 && T3_SCR_MULT == 15 && T2_T3_MULT == 2 && T1_RESTR_MULT == 5
  ensures OptRatOrZero(NoRat) == Rat(0, 1) && OptRatOrZero(SomeRat(Rat(7, 2))) == Rat(7, 2)
  ensures RatAdd(Rat(1, 2), Rat(1, 3)) == Rat(5, 6)
  ensures RatScale(Rat(3, 2), 5) == Rat(15, 2)
  ensures RatGe(Rat(1, 1), Rat(1, 1)) && !RatGe(Rat(1, 2), Rat(1, 1))
  ensures RatLe(Rat(1, 1), Rat(1, 1)) && !RatLe(Rat(3, 2), Rat(1, 1))
  ensures RatLt(Rat(1, 2), Rat(1, 1)) && !RatLt(Rat(1, 1), Rat(1, 1))
{
  reveal RatAdd();
  reveal RatScale();
  reveal RatGe();
  reveal RatLe();
  reveal RatLt();
}

lemma WitnessRoundingAndPct()
  ensures PctOf(Rat(29, 1), Rat(20000, 1)) == Rat(15, 100)
  ensures PctOf(Rat(1500, 1), Rat(1000, 1)) == Rat(15000, 100)
  ensures PctOf(Rat(100, 1), Rat(0, 1)) == Rat(0, 1)
  ensures Round2(Rat(5, 1000)) == Rat(1, 100)
  ensures Round2(Rat(-5, 1000)) == Rat(0, 100)
  ensures Round2(Rat(-6, 1000)) == Rat(-1, 100)
{
  reveal Round2();
  reveal PctOf();
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.eligible_own_funds == OptRatOrZero(inp.eligible_own_funds);
  assert o.scr == OptRatOrZero(inp.scr) && o.mcr == OptRatOrZero(inp.mcr);
  assert o.scr_coverage_ratio == PctOf(o.eligible_own_funds, o.scr);
  assert o.mcr_coverage_ratio == PctOf(o.eligible_own_funds, o.mcr);
  assert o.tier1_unrestricted_pct_of_scr == PctOf(OptRatOrZero(inp.tier1_unrestricted), o.scr);
  assert o.tier1_total_pct_of_scr == PctOf(RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)), o.scr);
  assert o.tier2_tier3_pct_of_scr == PctOf(RatAdd(OptRatOrZero(inp.tier2), OptRatOrZero(inp.tier3)), o.scr);
  assert o.tier3_pct_of_scr == PctOf(OptRatOrZero(inp.tier3), o.scr);
  assert o.tier1_restricted_pct_of_tier1 == PctOf(OptRatOrZero(inp.tier1_restricted), RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)));
  assert o.tier1_total_limit_ok == (o.scr.num > 0 && RatGe(RatScale(RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)), T1_TOTAL_MULT), o.scr));
  assert o.tier3_limit_ok == (if o.scr.num > 0 then RatLt(RatScale(OptRatOrZero(inp.tier3), T3_NUM_MULT), RatScale(o.scr, T3_SCR_MULT)) else true);
  assert o.tier2_tier3_limit_ok == (if o.scr.num > 0 then RatLe(RatScale(RatAdd(OptRatOrZero(inp.tier2), OptRatOrZero(inp.tier3)), T2_T3_MULT), o.scr) else true);
  assert o.tier1_restricted_share_ok == (var t1t := RatAdd(OptRatOrZero(inp.tier1_unrestricted), OptRatOrZero(inp.tier1_restricted)); if t1t.num > 0 then RatLt(RatScale(OptRatOrZero(inp.tier1_restricted), T1_RESTR_MULT), t1t) else true);
  assert o.scr_breached == (o.scr.num > 0 && o.scr_coverage_ratio.num < BREACH_PCT * o.scr_coverage_ratio.den);
  assert o.mcr_breached == (o.mcr.num > 0 && o.mcr_coverage_ratio.num < BREACH_PCT * o.mcr_coverage_ratio.den);
  assert o.tiering_ok == (o.tier1_total_limit_ok && o.tier3_limit_ok && o.tier2_tier3_limit_ok && o.tier1_restricted_share_ok);
}
