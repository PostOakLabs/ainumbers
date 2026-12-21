// Target: art-329-tvm-bond-duration
// Exact-rational twin of compute(). Domain: ppy >= 1, n >= 1, periodic yield > -1.
// The kernel's Taylor exp/ln power is modeled only on its exact integer-period
// branch. Day-count convention is a pre-classified echo, no date arithmetic.

datatype Flag = YearsNotPositive | NonPositivePrice
datatype Out = Out(
  price: real, macaulay_duration_years: real, modified_duration_years: real,
  face_value: real, coupon_rate_pct: real, ytm_pct: real, years_to_maturity: real,
  periods_per_year: nat, num_periods: nat, day_count_convention: seq<char>, flags: seq<Flag>)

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

function WtRec(c: real, face: real, bi: real, t: nat, n: nat): real
  requires 1 <= t && t <= n
  decreases n - t
{
  if t == n then (t as real) * FlowAmt(c, face, t, n) * Pow(bi, t)
  else (t as real) * FlowAmt(c, face, t, n) * Pow(bi, t) + WtRec(c, face, bi, t + 1, n)
}

function RawPrice(c: real, face: real, bi: real, n: nat): real
  requires 1 <= n
{
  PriceRec(c, face, bi, 1, n)
}

function RawWeighted(c: real, face: real, bi: real, n: nat): real
  requires 1 <= n
{
  WtRec(c, face, bi, 1, n)
}

function BaseInv(y: real): real
  requires y > -1.0
{
  1.0 / (1.0 + y)
}

function RawMacaulay(price: real, weighted: real, ppy: nat): real
  requires ppy >= 1
{
  (if price != 0.0 then weighted / price else 0.0) / (ppy as real)
}

function RawModified(mac: real, y: real): real
  requires y > -1.0
{
  mac / (1.0 + y)
}

method TwinCompute(face: real, couponPct: real, ytmPct: real, years: real,
                   ppy: nat, dcc: seq<char>, n: nat, y: real) returns (o: Out)
  requires ppy >= 1
  requires n >= 1
  requires y > -1.0
  ensures o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct // R1
  ensures o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy // R1
  ensures o.day_count_convention == dcc // R1
  ensures o.num_periods == (if years > 0.0 then n else 0) // R5
  ensures o.price == Round2(if years > 0.0
                            then RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n)
                            else 0.0) // R2
  ensures o.macaulay_duration_years == Round6(if years > 0.0
      then RawMacaulay(RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n),
                       RawWeighted(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), ppy)
      else 0.0) // R3
  ensures o.modified_duration_years == Round6(if years > 0.0
      then RawModified(RawMacaulay(RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n),
                                   RawWeighted(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), ppy), y)
      else 0.0) // R3
  ensures o.flags == (if years <= 0.0 then [YearsNotPositive] else []) +
    (if years > 0.0 && RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n) <= 0.0
     then [NonPositivePrice] else []) // R5,R6
{
  var c := face * (couponPct / 100.0) / (ppy as real);
  var bi := BaseInv(y);
  var rp := if years > 0.0 then RawPrice(c, face, bi, n) else 0.0;
  var rw := if years > 0.0 then RawWeighted(c, face, bi, n) else 0.0;
  var mac := if years > 0.0 then RawMacaulay(rp, rw, ppy) else 0.0;
  var mod := if years > 0.0 then RawModified(mac, y) else 0.0;
  var flags: seq<Flag> := if years <= 0.0 then [YearsNotPositive] else [];
  if years > 0.0 && rp <= 0.0 { flags := flags + [NonPositivePrice]; }
  o := Out(Round2(rp), Round6(mac), Round6(mod), Round2(face), couponPct, ytmPct,
           if years < 0.0 then 0.0 else years, ppy, if years > 0.0 then n else 0, dcc, flags);
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(face: real, couponPct: real, ytmPct: real, years: real,
                                 ppy: nat, dcc: seq<char>, n: nat, y: real)
  requires ppy >= 1
  requires n >= 1
  requires y > -1.0
{
  var o := TwinCompute(face, couponPct, ytmPct, years, ppy, dcc, n, y);
  assert o.face_value == Round2(face) && o.coupon_rate_pct == couponPct && o.ytm_pct == ytmPct; // R1
  assert o.years_to_maturity == (if years < 0.0 then 0.0 else years) && o.periods_per_year == ppy; // R1
  assert o.day_count_convention == dcc; // R1
  assert o.num_periods == (if years > 0.0 then n else 0); // R5
  assert o.price == Round2(if years > 0.0
      then RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n) else 0.0); // R2
  assert o.macaulay_duration_years == Round6(if years > 0.0
      then RawMacaulay(RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n),
                       RawWeighted(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), ppy)
      else 0.0); // R3
  assert o.modified_duration_years == Round6(if years > 0.0
      then RawModified(RawMacaulay(RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n),
                                   RawWeighted(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n), ppy), y)
      else 0.0); // R3
  assert o.flags == (if years <= 0.0 then [YearsNotPositive] else []) +
    (if years > 0.0 && RawPrice(face * (couponPct / 100.0) / (ppy as real), face, BaseInv(y), n) <= 0.0
     then [NonPositivePrice] else []); // R5,R6
}

// Additive raw repair, part 454. The kernel reads six raw pp fields. Every
// default, the finiteness-neighbour presence test, the periods-per-year round
// and clamp, the years sign clamp, the period count and the yield division
// are decided here rather than in the driver.

function RoundInt(v: real): int
{
  (v + 0.5).Floor
}

function FaceOf(hasFace: bool, rawFace: real): real
{
  if hasFace then rawFace else 1000.0
}

function CouponOf(hasCoupon: bool, rawCoupon: real): real
{
  if hasCoupon then rawCoupon else 0.0
}

function YtmOf(hasYtm: bool, rawYtm: real): real
{
  if hasYtm then rawYtm else 0.0
}

function YearsOf(hasYears: bool, rawYears: real): real
{
  if hasYears then rawYears else 0.0
}

function YearsClampedOf(hasYears: bool, rawYears: real): real
{
  if YearsOf(hasYears, rawYears) < 0.0 then 0.0 else YearsOf(hasYears, rawYears)
}

function PpyRawOf(hasPpy: bool, rawPpy: real): real
{
  if hasPpy then rawPpy else 2.0
}

function PpyIntOf(hasPpy: bool, rawPpy: real): int
{
  if RoundInt(PpyRawOf(hasPpy, rawPpy)) < 1 then 1 else RoundInt(PpyRawOf(hasPpy, rawPpy))
}

function PpyOf(hasPpy: bool, rawPpy: real): nat
{
  PpyIntOf(hasPpy, rawPpy) as nat
}

function NRawOf(hasYears: bool, rawYears: real, hasPpy: bool, rawPpy: real): real
{
  YearsClampedOf(hasYears, rawYears) * (PpyOf(hasPpy, rawPpy) as real)
}

function NIntOf(hasYears: bool, rawYears: real, hasPpy: bool, rawPpy: real): int
{
  if RoundInt(NRawOf(hasYears, rawYears, hasPpy, rawPpy)) < 1 then 1
  else RoundInt(NRawOf(hasYears, rawYears, hasPpy, rawPpy))
}

function NOf(hasYears: bool, rawYears: real, hasPpy: bool, rawPpy: real): nat
{
  NIntOf(hasYears, rawYears, hasPpy, rawPpy) as nat
}

function YieldOf(hasYtm: bool, rawYtm: real, hasPpy: bool, rawPpy: real): real
{
  YtmOf(hasYtm, rawYtm) / 100.0 / (PpyOf(hasPpy, rawPpy) as real)
}

function DccOf(rawDcc: seq<char>): seq<char>
{
  if |rawDcc| == 0 then "30/360" else rawDcc
}

lemma PpyBridge(hasPpy: bool, rawPpy: real)
  ensures PpyOf(hasPpy, rawPpy) >= 1
{
}

lemma NBridge(hasYears: bool, rawYears: real, hasPpy: bool, rawPpy: real)
  ensures NOf(hasYears, rawYears, hasPpy, rawPpy) >= 1
{
}

method TwinComputeRaw(hasFace: bool, rawFace: real,
                      hasCoupon: bool, rawCoupon: real,
                      hasYtm: bool, rawYtm: real,
                      hasYears: bool, rawYears: real,
                      hasPpy: bool, rawPpy: real,
                      rawDcc: seq<char>) returns (o: Out)
  requires YieldOf(hasYtm, rawYtm, hasPpy, rawPpy) > -1.0
  // SPEC R1
  ensures o.face_value == Round2(FaceOf(hasFace, rawFace)) &&
          o.coupon_rate_pct == CouponOf(hasCoupon, rawCoupon) &&
          o.ytm_pct == YtmOf(hasYtm, rawYtm) &&
          o.years_to_maturity == YearsClampedOf(hasYears, rawYears) &&
          o.periods_per_year == PpyOf(hasPpy, rawPpy)
  // SPEC R1
  ensures o.day_count_convention == DccOf(rawDcc)
  // SPEC R5
  ensures o.num_periods == (if YearsOf(hasYears, rawYears) > 0.0
                            then NOf(hasYears, rawYears, hasPpy, rawPpy) else 0)
  // SPEC R2
  ensures o.price == Round2(if YearsOf(hasYears, rawYears) > 0.0
      then RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                    FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                    NOf(hasYears, rawYears, hasPpy, rawPpy))
      else 0.0)
  // SPEC R3
  ensures o.macaulay_duration_years == Round6(if YearsOf(hasYears, rawYears) > 0.0
      then RawMacaulay(RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                NOf(hasYears, rawYears, hasPpy, rawPpy)),
                       RawWeighted(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                   FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                   NOf(hasYears, rawYears, hasPpy, rawPpy)),
                       PpyOf(hasPpy, rawPpy))
      else 0.0)
  // SPEC R3
  ensures o.modified_duration_years == Round6(if YearsOf(hasYears, rawYears) > 0.0
      then RawModified(RawMacaulay(RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                            FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                            NOf(hasYears, rawYears, hasPpy, rawPpy)),
                                   RawWeighted(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                               FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                               NOf(hasYears, rawYears, hasPpy, rawPpy)),
                                   PpyOf(hasPpy, rawPpy)),
                         YieldOf(hasYtm, rawYtm, hasPpy, rawPpy))
      else 0.0)
  // SPEC R5,R6
  ensures o.flags == (if YearsOf(hasYears, rawYears) <= 0.0 then [YearsNotPositive] else []) +
    (if YearsOf(hasYears, rawYears) > 0.0 &&
        RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                 FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                 NOf(hasYears, rawYears, hasPpy, rawPpy)) <= 0.0
     then [NonPositivePrice] else [])
{
  PpyBridge(hasPpy, rawPpy);
  NBridge(hasYears, rawYears, hasPpy, rawPpy);
  var faceVal := FaceOf(hasFace, rawFace);
  var couponVal := CouponOf(hasCoupon, rawCoupon);
  var ytmVal := YtmOf(hasYtm, rawYtm);
  var yearsVal := YearsOf(hasYears, rawYears);
  var ppyVal := PpyOf(hasPpy, rawPpy);
  var dccVal := DccOf(rawDcc);
  var nVal := NOf(hasYears, rawYears, hasPpy, rawPpy);
  var yVal := YieldOf(hasYtm, rawYtm, hasPpy, rawPpy);
  o := TwinCompute(faceVal, couponVal, ytmVal, yearsVal, ppyVal, dccVal, nVal, yVal);
}

// Consumer: verbatim mirrors of every TwinComputeRaw postcondition.
method RawPostconditionConsumer(hasFace: bool, rawFace: real,
                                hasCoupon: bool, rawCoupon: real,
                                hasYtm: bool, rawYtm: real,
                                hasYears: bool, rawYears: real,
                                hasPpy: bool, rawPpy: real,
                                rawDcc: seq<char>)
  requires YieldOf(hasYtm, rawYtm, hasPpy, rawPpy) > -1.0
{
  PpyBridge(hasPpy, rawPpy);
  NBridge(hasYears, rawYears, hasPpy, rawPpy);
  var o := TwinComputeRaw(hasFace, rawFace, hasCoupon, rawCoupon, hasYtm, rawYtm,
                          hasYears, rawYears, hasPpy, rawPpy, rawDcc);
  assert o.face_value == Round2(FaceOf(hasFace, rawFace)) &&
         o.coupon_rate_pct == CouponOf(hasCoupon, rawCoupon) &&
         o.ytm_pct == YtmOf(hasYtm, rawYtm) &&
         o.years_to_maturity == YearsClampedOf(hasYears, rawYears) &&
         o.periods_per_year == PpyOf(hasPpy, rawPpy); // SPEC R1
  assert o.day_count_convention == DccOf(rawDcc); // SPEC R1
  assert o.num_periods == (if YearsOf(hasYears, rawYears) > 0.0
                           then NOf(hasYears, rawYears, hasPpy, rawPpy) else 0); // SPEC R5
  assert o.price == Round2(if YearsOf(hasYears, rawYears) > 0.0
      then RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                    FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                    NOf(hasYears, rawYears, hasPpy, rawPpy))
      else 0.0); // SPEC R2
  assert o.macaulay_duration_years == Round6(if YearsOf(hasYears, rawYears) > 0.0
      then RawMacaulay(RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                NOf(hasYears, rawYears, hasPpy, rawPpy)),
                       RawWeighted(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                   FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                   NOf(hasYears, rawYears, hasPpy, rawPpy)),
                       PpyOf(hasPpy, rawPpy))
      else 0.0); // SPEC R3
  assert o.modified_duration_years == Round6(if YearsOf(hasYears, rawYears) > 0.0
      then RawModified(RawMacaulay(RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                            FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                            NOf(hasYears, rawYears, hasPpy, rawPpy)),
                                   RawWeighted(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                                               FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                                               NOf(hasYears, rawYears, hasPpy, rawPpy)),
                                   PpyOf(hasPpy, rawPpy)),
                         YieldOf(hasYtm, rawYtm, hasPpy, rawPpy))
      else 0.0); // SPEC R3
  assert o.flags == (if YearsOf(hasYears, rawYears) <= 0.0 then [YearsNotPositive] else []) +
    (if YearsOf(hasYears, rawYears) > 0.0 &&
        RawPrice(FaceOf(hasFace, rawFace) * (CouponOf(hasCoupon, rawCoupon) / 100.0) / (PpyOf(hasPpy, rawPpy) as real),
                 FaceOf(hasFace, rawFace), BaseInv(YieldOf(hasYtm, rawYtm, hasPpy, rawPpy)),
                 NOf(hasYears, rawYears, hasPpy, rawPpy)) <= 0.0
     then [NonPositivePrice] else []); // SPEC R5,R6
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(true, 1000.0, true, 5.0, true, 4.0, true, 5.0, false, 2.0, "30/360");
  var b := TwinComputeRaw(false, 0.0, false, 0.0, false, 0.0, false, 0.0, false, 0.0, "");
  var c := TwinComputeRaw(true, 500.0, true, 6.0, true, 3.0, true, 2.0, true, 4.0, "ACT/365");
  var d := TwinComputeRaw(true, 1000.0, true, 0.0, true, 4.0, true, 5.0, true, 2.0, "ACT/360");
}
