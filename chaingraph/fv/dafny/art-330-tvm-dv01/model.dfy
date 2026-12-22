// Target: art-330-tvm-dv01
// Exact-rational twin of compute(). Domain: ppy >= 1, n >= 1, y +/- shock > -1.
// DV01 is the kernel's exact closed-form central-difference full reprice at
// y +/- shock; no convergence loop and no modified-duration approximation.

datatype Flag = YearsNotPositive | NonPositivePrice
datatype Out = Out(
  dv01: real, price: real, price_up_shock: real, price_down_shock: real,
  shock_size_bp: real, face_value: real, coupon_rate_pct: real, ytm_pct: real,
  years_to_maturity: real, periods_per_year: nat, flags: seq<Flag>)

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

function RawPrice(c: real, face: real, y: real, n: nat): real
  requires 1 <= n
  requires y > -1.0
{
  PriceRec(c, face, 1.0 / (1.0 + y), 1, n)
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

function RawDv01(priceDown: real, priceUp: real): real
{
  (priceDown - priceUp) / 2.0
}

method TwinCompute(face: real, couponPct: real, ytmPct: real, years: real,
                   ppy: nat, n: nat, y: real, shock: real, bpSize: real) returns (o: Out)
  requires ppy >= 1
  requires n >= 1
  requires y - shock > -1.0
  requires y + shock > -1.0
  ensures o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct // R1
  ensures o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy // R1
  ensures o.shock_size_bp == bpSize // R1
  ensures o.price == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0) // R2
  ensures o.price_up_shock == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y + shock, n) else 0.0) // R2
  ensures o.price_down_shock == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y - shock, n) else 0.0) // R2
  ensures o.dv01 == Round6(if years > 0.0 then RawDv01(PriceAt(face, couponPct, ppy, y - shock, n), PriceAt(face, couponPct, ppy, y + shock, n)) else 0.0) // R3
  ensures o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && PriceAt(face, couponPct, ppy, y, n) <= 0.0 then [NonPositivePrice] else []) // R5,R6
{
  var rp := if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0;
  var ru := if years > 0.0 then PriceAt(face, couponPct, ppy, y + shock, n) else 0.0;
  var rd := if years > 0.0 then PriceAt(face, couponPct, ppy, y - shock, n) else 0.0;
  var dv := if years > 0.0 then RawDv01(rd, ru) else 0.0;
  var flags: seq<Flag> := if years <= 0.0 then [YearsNotPositive] else [];
  if years > 0.0 && rp <= 0.0 { flags := flags + [NonPositivePrice]; }
  o := Out(Round6(dv), Round2(rp), Round2(ru), Round2(rd), bpSize, Round2(face),
           couponPct, ytmPct, if years < 0.0 then 0.0 else years, ppy, flags);
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(face: real, couponPct: real, ytmPct: real, years: real,
                                 ppy: nat, n: nat, y: real, shock: real, bpSize: real)
  requires ppy >= 1
  requires n >= 1
  requires y - shock > -1.0
  requires y + shock > -1.0
{
  var o := TwinCompute(face, couponPct, ytmPct, years, ppy, n, y, shock, bpSize);
  assert o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct; // R1
  assert o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy; // R1
  assert o.shock_size_bp == bpSize; // R1
  assert o.price == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y, n) else 0.0); // R2
  assert o.price_up_shock == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y + shock, n) else 0.0); // R2
  assert o.price_down_shock == Round2(if years > 0.0 then PriceAt(face, couponPct, ppy, y - shock, n) else 0.0); // R2
  assert o.dv01 == Round6(if years > 0.0 then RawDv01(PriceAt(face, couponPct, ppy, y - shock, n), PriceAt(face, couponPct, ppy, y + shock, n)) else 0.0); // R3
  assert o.flags == (if years <= 0.0 then [YearsNotPositive] else []) + (if years > 0.0 && PriceAt(face, couponPct, ppy, y, n) <= 0.0 then [NonPositivePrice] else []); // R5,R6
}

// Additive raw repair, part 414. Every numeric field arrives as a pair:
// a boolean saying that a finite number was supplied, and the value. All six
// kernel defaults, the sign clamp, the two half-up roundings and their lower
// clamps, and both yield divisions are decided here. The driver only converts.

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

function BpSizeOf(hasValue: bool, val: real): real
{
  if hasValue then val else 1.0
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
  requires ppy >= 1
{
  var k := (years * (ppy as real) + 0.5).Floor;
  if k < 1 then 1 else (k as nat)
}

function YieldOf(ytmPct: real, ppy: nat): real
  requires ppy >= 1
{
  ytmPct / 100.0 / (ppy as real)
}

function ShockOf(bpSize: real, ppy: nat): real
  requires ppy >= 1
{
  (bpSize / 10000.0) / (ppy as real)
}

lemma RawYieldBridge(ytmPct: real, rawPpy: real, bpSize: real)
  requires YieldOf(ytmPct, PpyOf(rawPpy)) - ShockOf(bpSize, PpyOf(rawPpy)) > -1.0
  requires YieldOf(ytmPct, PpyOf(rawPpy)) + ShockOf(bpSize, PpyOf(rawPpy)) > -1.0
  ensures PpyOf(rawPpy) >= 1
  ensures YieldOf(ytmPct, PpyOf(rawPpy)) > -1.0
{
}

method RawYieldBridgeConsumer(ytmPct: real, rawPpy: real, bpSize: real)
  requires YieldOf(ytmPct, PpyOf(rawPpy)) - ShockOf(bpSize, PpyOf(rawPpy)) > -1.0
  requires YieldOf(ytmPct, PpyOf(rawPpy)) + ShockOf(bpSize, PpyOf(rawPpy)) > -1.0
{
  RawYieldBridge(ytmPct, rawPpy, bpSize);
  assert PpyOf(rawPpy) >= 1;
  assert YieldOf(ytmPct, PpyOf(rawPpy)) > -1.0;
}

method TwinComputeRaw(hasFace: bool, rawFace: real,
                      hasCoupon: bool, rawCouponPct: real,
                      hasYtm: bool, rawYtmPct: real,
                      hasYears: bool, rawYears: real,
                      hasPpy: bool, rawPpy: real,
                      hasBp: bool, rawBpSize: real) returns (o: Out)
  requires YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) - ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))) > -1.0
  requires YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) + ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))) > -1.0
  // SPEC R1
  ensures o.face_value == Round2(FaceOf(hasFace, rawFace)) && o.coupon_rate_pct == CouponPctOf(hasCoupon, rawCouponPct) && o.ytm_pct == YtmPctOf(hasYtm, rawYtmPct)
  // SPEC R1
  ensures o.years_to_maturity == YearsOf(YearsInputOf(hasYears, rawYears)) && o.periods_per_year == PpyOf(PpyInputOf(hasPpy, rawPpy))
  // SPEC R1
  ensures o.shock_size_bp == BpSizeOf(hasBp, rawBpSize)
  // SPEC R2
  ensures o.price == Round2(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) else 0.0)
  // SPEC R2
  ensures o.price_up_shock == Round2(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) + ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) else 0.0)
  // SPEC R2
  ensures o.price_down_shock == Round2(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) - ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) else 0.0)
  // SPEC R3
  ensures o.dv01 == Round6(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then RawDv01(PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) - ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))), PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) + ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy))))) else 0.0)
  // SPEC R5,R6
  ensures o.flags == (if YearsOf(YearsInputOf(hasYears, rawYears)) <= 0.0 then [YearsNotPositive] else []) + (if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 && PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) <= 0.0 then [NonPositivePrice] else [])
{
  var face := FaceOf(hasFace, rawFace);
  var coupon := CouponPctOf(hasCoupon, rawCouponPct);
  var ytm := YtmPctOf(hasYtm, rawYtmPct);
  var years := YearsOf(YearsInputOf(hasYears, rawYears));
  var ppy := PpyOf(PpyInputOf(hasPpy, rawPpy));
  var bp := BpSizeOf(hasBp, rawBpSize);
  var n := CountOf(years, ppy);
  var y := YieldOf(ytm, ppy);
  var shock := ShockOf(bp, ppy);
  RawYieldBridge(ytm, PpyInputOf(hasPpy, rawPpy), bp);
  o := TwinCompute(face, coupon, ytm, years, ppy, n, y, shock, bp);
}

method RawPostconditionConsumer(hasFace: bool, rawFace: real,
                                hasCoupon: bool, rawCouponPct: real,
                                hasYtm: bool, rawYtmPct: real,
                                hasYears: bool, rawYears: real,
                                hasPpy: bool, rawPpy: real,
                                hasBp: bool, rawBpSize: real)
  requires YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) - ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))) > -1.0
  requires YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) + ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))) > -1.0
{
  var o := TwinComputeRaw(hasFace, rawFace, hasCoupon, rawCouponPct, hasYtm, rawYtmPct, hasYears, rawYears, hasPpy, rawPpy, hasBp, rawBpSize);
  assert o.face_value == Round2(FaceOf(hasFace, rawFace)) && o.coupon_rate_pct == CouponPctOf(hasCoupon, rawCouponPct) && o.ytm_pct == YtmPctOf(hasYtm, rawYtmPct);
  assert o.years_to_maturity == YearsOf(YearsInputOf(hasYears, rawYears)) && o.periods_per_year == PpyOf(PpyInputOf(hasPpy, rawPpy));
  assert o.shock_size_bp == BpSizeOf(hasBp, rawBpSize);
  assert o.price == Round2(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) else 0.0);
  assert o.price_up_shock == Round2(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) + ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) else 0.0);
  assert o.price_down_shock == Round2(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) - ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) else 0.0);
  assert o.dv01 == Round6(if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 then RawDv01(PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) - ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))), PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))) + ShockOf(BpSizeOf(hasBp, rawBpSize), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy))))) else 0.0);
  assert o.flags == (if YearsOf(YearsInputOf(hasYears, rawYears)) <= 0.0 then [YearsNotPositive] else []) + (if YearsOf(YearsInputOf(hasYears, rawYears)) > 0.0 && PriceAt(FaceOf(hasFace, rawFace), CouponPctOf(hasCoupon, rawCouponPct), PpyOf(PpyInputOf(hasPpy, rawPpy)), YieldOf(YtmPctOf(hasYtm, rawYtmPct), PpyOf(PpyInputOf(hasPpy, rawPpy))), CountOf(YearsOf(YearsInputOf(hasYears, rawYears)), PpyOf(PpyInputOf(hasPpy, rawPpy)))) <= 0.0 then [NonPositivePrice] else []);
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(true, 1000.0, true, 5.0, true, 4.0, true, 10.0, true, 2.0, true, 1.0);
  assert a.face_value == Round2(1000.0) && a.coupon_rate_pct == 5.0 && a.ytm_pct == 4.0;
  assert a.years_to_maturity == 10.0 && a.periods_per_year == 2 && a.shock_size_bp == 1.0;

  var b := TwinComputeRaw(true, 1000.0, true, 5.0, true, 4.0, true, -3.0, true, 2.0, true, 1.0);
  assert b.years_to_maturity == 0.0 && b.price == 0.0 && b.flags == [YearsNotPositive];

  var c := TwinComputeRaw(true, 1000.0, true, 5.0, true, 4.0, true, 3.0, true, 0.0, true, 1.0);
  assert c.periods_per_year == 1 && c.years_to_maturity == 3.0;

  var d := TwinComputeRaw(false, 0.0, false, 0.0, false, 0.0, false, 0.0, false, 0.0, false, 0.0);
  assert d.face_value == Round2(1000.0) && d.coupon_rate_pct == 0.0 && d.ytm_pct == 0.0;
  assert d.years_to_maturity == 0.0 && d.periods_per_year == 2 && d.shock_size_bp == 1.0;
}
