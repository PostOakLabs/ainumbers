// Target: art-331-tvm-convexity
// Exact-rational twin of compute(). Domain: ppy >= 1, n >= 1, y > -1.
// Closed-form bond convexity; the Taylor exp/ln power branch is outside scope.

datatype OptR = NoR | SomeR(v: real)
datatype Flag = YearsNotPositive | NonPositivePrice
datatype Out = Out(
  convexity: real, price: real, face_value: real, coupon_rate_pct: real, ytm_pct: real,
  years_to_maturity: real, periods_per_year: nat, num_periods: nat,
  convexity_price_adjustment_pct: OptR, flags: seq<Flag>)

function Pow(b: real, n: nat): real
  decreases n
{
  if n == 0 then 1.0 else b * Pow(b, n - 1)
}

lemma PowPos(b: real, n: nat)
  requires b > 0.0
  ensures Pow(b, n) > 0.0
  decreases n
{
  if n > 0 { PowPos(b, n - 1); }
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function FlowAmt(c: real, face: real, t: nat, n: nat): real
{
  if t == n then c + face else c
}

function PriceRec(c: real, face: real, bi: real, t: nat, n: nat): real
  requires 1 <= t && t <= n
  decreases n - t
{
  if t == n then FlowAmt(c, face, t, n) * Pow(bi, t)
  else FlowAmt(c, face, t, n) * Pow(bi, t) + PriceRec(c, face, bi, t + 1, n)
}

function MomentRec(c: real, face: real, bi: real, t: nat, n: nat): real
  requires 1 <= t && t <= n
  decreases n - t
{
  if t == n then FlowAmt(c, face, t, n) * (t as real) * ((t + 1) as real) * Pow(bi, t + 2)
  else FlowAmt(c, face, t, n) * (t as real) * ((t + 1) as real) * Pow(bi, t + 2) + MomentRec(c, face, bi, t + 1, n)
}

function CouponOf(face: real, couponPct: real, ppy: nat): real
  requires ppy >= 1
{
  face * (couponPct / 100.0) / (ppy as real)
}

function PriceAt(face: real, couponPct: real, ppy: nat, y: real, n: nat): real
  requires ppy >= 1 && n >= 1 && y > -1.0
{
  RawPrice(CouponOf(face, couponPct, ppy), face, y, n)
}

function RawPrice(c: real, face: real, y: real, n: nat): real
  requires 1 <= n
  requires y > -1.0
{
  PriceRec(c, face, 1.0 / (1.0 + y), 1, n)
}

function MomentAt(face: real, couponPct: real, ppy: nat, y: real, n: nat): real
  requires ppy >= 1 && n >= 1 && y > -1.0
{
  MomentRec(CouponOf(face, couponPct, ppy), face, 1.0 / (1.0 + y), 1, n)
}

function RawConvexity(price: real, second: real, ppy: nat): real
  requires ppy >= 1
{
  (if price != 0.0 then second / price else 0.0) / (ppy as real) / (ppy as real)
}

function AdjOf(hasShock: bool, shockBp: real, convexityYears: real): OptR
{
  if hasShock then SomeR(Round6(0.5 * convexityYears * (shockBp / 10000.0) * (shockBp / 10000.0) * 100.0)) else NoR
}

method TwinCompute(face: real, couponPct: real, ytmPct: real, years: real,
                   ppy: nat, n: nat, y: real, hasShock: bool, shockBp: real) returns (o: Out)
  requires ppy >= 1
  requires n >= 1
  requires y > -1.0
  ensures o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct // R1
  ensures o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy // R1
  ensures o.num_periods == (if years > 0.0 then n else 0) // R5
  ensures o.price == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0) // R2
  ensures o.convexity == Round6(if years > 0.0 then RawConvexity(PriceAt(face, couponPct, ppy, y, n), MomentAt(face, couponPct, ppy, y, n), ppy) else 0.0) // R3
  ensures o.convexity_price_adjustment_pct == AdjOf(hasShock, shockBp, if years > 0.0 then RawConvexity(PriceAt(face, couponPct, ppy, y, n), MomentAt(face, couponPct, ppy, y, n), ppy) else 0.0) // R4
  ensures o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && PriceAt(face, couponPct, ppy, y, n) <= 0.0 then [NonPositivePrice] else []) // R5,R6
{
  var rp := if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0;
  var rw := if years > 0.0 then MomentAt(face, couponPct, ppy, y, n) else 0.0;
  var cv := if years > 0.0 then RawConvexity(rp, rw, ppy) else 0.0;
  var flags: seq<Flag> := if years <= 0.0 then [YearsNotPositive] else [];
  if years > 0.0 && rp <= 0.0 { flags := flags + [NonPositivePrice]; }
  o := Out(Round6(cv), Round2(rp), Round2(face), couponPct, ytmPct,
           if years < 0.0 then 0.0 else years, ppy, if years > 0.0 then n else 0,
           AdjOf(hasShock, shockBp, cv), flags);
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(face: real, couponPct: real, ytmPct: real, years: real,
                                 ppy: nat, n: nat, y: real, hasShock: bool, shockBp: real)
  requires ppy >= 1
  requires n >= 1
  requires y > -1.0
{
  var o := TwinCompute(face, couponPct, ytmPct, years, ppy, n, y, hasShock, shockBp);
  assert o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct; // R1
  assert o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy; // R1
  assert o.num_periods == (if years > 0.0 then n else 0); // R5
  assert o.price == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0); // R2
  assert o.convexity == Round6(if years > 0.0 then RawConvexity(PriceAt(face, couponPct, ppy, y, n), MomentAt(face, couponPct, ppy, y, n), ppy) else 0.0); // R3
  assert o.convexity_price_adjustment_pct == AdjOf(hasShock, shockBp, if years > 0.0 then RawConvexity(PriceAt(face, couponPct, ppy, y, n), MomentAt(face, couponPct, ppy, y, n), ppy) else 0.0); // R4
  assert o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && PriceAt(face, couponPct, ppy, y, n) <= 0.0 then [NonPositivePrice] else []); // R5,R6
}

// Additive raw repair, part 432. Every numeric kernel field arrives as a
// supplied flag and a finite number. yield_shock_bp arrives as an OptR so the
// existence test is decided inside Dafny. All defaults, finiteness coercions,
// roundings, clamps, the period count and the yield division are decided here.

function FaceOf(hasValue: bool, val: real): real
{
  if hasValue then val else 1000.0
}

function CouponPctOf(hasValue: bool, val: real): real
{
  if hasValue then val else 0.0
}

function YtmPctOf(hasValue: bool, val: real): real
{
  if hasValue then val else 0.0
}

function YearsInputOf(hasValue: bool, val: real): real
{
  if hasValue then val else 0.0
}

function PpyInputOf(hasValue: bool, val: real): real
{
  if hasValue then val else 2.0
}

function HasShockOf(bp: OptR): bool
{
  bp != NoR
}

function ShockBpOf(bp: OptR): real
{
  if bp == NoR then 0.0 else bp.v
}

function YearsOf(rawYears: real): real
{
  if rawYears < 0.0 then 0.0 else rawYears
}

function PpyOf(rawPpy: real): nat
{
  var k := (rawPpy + 0.5).Floor;
  if k < 1 then 1 else (k as nat)
}

function CountOf(years: real, ppy: nat): nat
{
  var k := (years * (ppy as real) + 0.5).Floor;
  if k < 1 then 1 else (k as nat)
}

function YieldOf(ytmPct: real, ppy: nat): real
  requires ppy >= 1
{
  ytmPct / 100.0 / (ppy as real)
}

function RawYears(hasYears: bool, rawYears: real): real
{
  YearsOf(YearsInputOf(hasYears, rawYears))
}

function RawPpy(hasPpy: bool, rawPpy: real): nat
{
  PpyOf(PpyInputOf(hasPpy, rawPpy))
}

function RawCount(hasYears: bool, rawYears: real, hasPpy: bool, rawPpy: real): nat
{
  CountOf(RawYears(hasYears, rawYears), RawPpy(hasPpy, rawPpy))
}

function RawYield(hasYtm: bool, rawYtmPct: real, hasPpy: bool, rawPpy: real): real
{
  YieldOf(YtmPctOf(hasYtm, rawYtmPct), RawPpy(hasPpy, rawPpy))
}

lemma RawPpyBridge(rawPpy: real)
  ensures PpyOf(rawPpy) >= 1
{
}

lemma RawCountBridge(years: real, ppy: nat)
  requires ppy >= 1
  ensures CountOf(years, ppy) >= 1
{
}

method TwinComputeRaw(hasFace: bool, rawFace: real,
                      hasCoupon: bool, rawCouponPct: real,
                      hasYtm: bool, rawYtmPct: real,
                      hasYears: bool, rawYears: real,
                      hasPpy: bool, rawPpy: real,
                      shock: OptR) returns (o: Out)
  requires RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy) > -1.0
  // SPEC R1
  ensures o.face_value == Round2(FaceOf(hasFace, rawFace)) && o.coupon_rate_pct == CouponPctOf(hasCoupon, rawCouponPct) && o.ytm_pct == YtmPctOf(hasYtm, rawYtmPct)
  // SPEC R1
  ensures o.years_to_maturity == RawYears(hasYears, rawYears) && o.periods_per_year == RawPpy(hasPpy, rawPpy)
  // SPEC R5
  ensures o.num_periods == (if RawYears(hasYears, rawYears) > 0.0 then RawCount(hasYears, rawYears, hasPpy, rawPpy) else 0)
  // SPEC R2
  ensures o.price == Round2(if RawYears(hasYears, rawYears) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)) else 0.0)
  // SPEC R3
  ensures o.convexity == Round6(if RawYears(hasYears, rawYears) > 0.0 then RawConvexity(PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), MomentAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), RawPpy(hasPpy, rawPpy)) else 0.0)
  // SPEC R4
  ensures o.convexity_price_adjustment_pct == AdjOf(HasShockOf(shock), ShockBpOf(shock), if RawYears(hasYears, rawYears) > 0.0 then RawConvexity(PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), MomentAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), RawPpy(hasPpy, rawPpy)) else 0.0)
  // SPEC R5,R6
  ensures o.flags == (if RawYears(hasYears, rawYears) <= 0.0 then [YearsNotPositive] else []) + (if RawYears(hasYears, rawYears) > 0.0 && PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)) <= 0.0 then [NonPositivePrice] else [])
{
  var face := FaceOf(hasFace, rawFace);
  var couponPct := CouponPctOf(hasCoupon, rawCouponPct);
  var ytmPct := YtmPctOf(hasYtm, rawYtmPct);
  var years := RawYears(hasYears, rawYears);
  var ppy := RawPpy(hasPpy, rawPpy);
  var n := CountOf(years, ppy);
  var y := RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy);
  var hasShock := HasShockOf(shock);
  var shockBp := ShockBpOf(shock);
  RawPpyBridge(PpyInputOf(hasPpy, rawPpy));
  RawCountBridge(years, ppy);
  assert ppy >= 1;
  assert n >= 1;
  assert y > -1.0;
  assert years == RawYears(hasYears, rawYears);
  assert ppy == RawPpy(hasPpy, rawPpy);
  assert n == RawCount(hasYears, rawYears, hasPpy, rawPpy);
  assert y == RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy);
  o := TwinCompute(face, couponPct, ytmPct, years, ppy, n, y, hasShock, shockBp);
}

method RawPostconditionConsumer(hasFace: bool, rawFace: real,
                                hasCoupon: bool, rawCouponPct: real,
                                hasYtm: bool, rawYtmPct: real,
                                hasYears: bool, rawYears: real,
                                hasPpy: bool, rawPpy: real,
                                shock: OptR)
  requires RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy) > -1.0
{
  RawPpyBridge(PpyInputOf(hasPpy, rawPpy));
  RawCountBridge(RawYears(hasYears, rawYears), RawPpy(hasPpy, rawPpy));
  var o := TwinComputeRaw(hasFace, rawFace, hasCoupon, rawCouponPct, hasYtm, rawYtmPct, hasYears, rawYears, hasPpy, rawPpy, shock);
  assert o.face_value == Round2(FaceOf(hasFace, rawFace)) && o.coupon_rate_pct == CouponPctOf(hasCoupon, rawCouponPct) && o.ytm_pct == YtmPctOf(hasYtm, rawYtmPct);
  assert o.years_to_maturity == RawYears(hasYears, rawYears) && o.periods_per_year == RawPpy(hasPpy, rawPpy);
  assert o.num_periods == (if RawYears(hasYears, rawYears) > 0.0 then RawCount(hasYears, rawYears, hasPpy, rawPpy) else 0);
  assert o.price == Round2(if RawYears(hasYears, rawYears) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)) else 0.0);
  assert o.convexity == Round6(if RawYears(hasYears, rawYears) > 0.0 then RawConvexity(PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), MomentAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), RawPpy(hasPpy, rawPpy)) else 0.0);
  assert o.convexity_price_adjustment_pct == AdjOf(HasShockOf(shock), ShockBpOf(shock), if RawYears(hasYears, rawYears) > 0.0 then RawConvexity(PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), MomentAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)), RawPpy(hasPpy, rawPpy)) else 0.0);
  assert o.flags == (if RawYears(hasYears, rawYears) <= 0.0 then [YearsNotPositive] else []) + (if RawYears(hasYears, rawYears) > 0.0 && PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), RawPpy(hasPpy, rawPpy), RawYield(hasYtm, rawYtmPct, hasPpy, rawPpy), RawCount(hasYears, rawYears, hasPpy, rawPpy)) <= 0.0 then [NonPositivePrice] else []);
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(true, 1000.0, true, 5.0, true, 8.0, true, 5.0, true, 2.0, NoR);
  assert a.face_value == Round2(1000.0) && a.coupon_rate_pct == 5.0 && a.ytm_pct == 8.0;
  assert a.years_to_maturity == 5.0 && a.periods_per_year == 2 && a.num_periods == 10;
  assert a.convexity_price_adjustment_pct == NoR;

  var b := TwinComputeRaw(true, 1000.0, true, 5.0, true, 8.0, true, -3.0, true, 2.0, NoR);
  assert b.years_to_maturity == 0.0 && b.price == 0.0 && b.num_periods == 0;
  assert b.flags == [YearsNotPositive];

  var c := TwinComputeRaw(false, 0.0, false, 0.0, false, 0.0, false, 0.0, false, 0.0, NoR);
  assert c.face_value == Round2(1000.0) && c.coupon_rate_pct == 0.0 && c.ytm_pct == 0.0;
  assert c.years_to_maturity == 0.0 && c.periods_per_year == 2 && c.num_periods == 0;

  var d := TwinComputeRaw(true, 1000.0, true, 5.0, true, 4.0, true, 10.0, true, 0.0, NoR);
  assert d.periods_per_year == 1 && d.years_to_maturity == 10.0;

  var e := TwinComputeRaw(true, 1000.0, true, 5.0, true, 8.0, true, 5.0, true, 2.0, SomeR(25.0));
  assert e.convexity_price_adjustment_pct != NoR;
}
