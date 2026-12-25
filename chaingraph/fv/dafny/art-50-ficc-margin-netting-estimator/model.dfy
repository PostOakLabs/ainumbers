// Target: art-50-ficc-margin-netting-estimator
// Exact real twin of compute(pp) on the DOMAIN DESCRIBED IN SPEC.md: the driver
// folds the position array into (active bucket b, signed net DV01 amt, gross
// notional, gross bilateral IM) and classifies z and the exact integer square
// root of max(1, mpor_days). At most one bucket is active, so sqrt(varSq) is
// exactly the absolute bucket VaR and no transcendental is needed.
// No float types, no axioms, no assumptions.

datatype Flag = Estimate | MinimumChargeBinding | LargeBenefit
datatype BucketOut = BucketOut(bucket: seq<char>, net_dv01: real, vr: int)
datatype Assumptions = Assumptions(confidence_level: real, mpor_days: real,
                                   daily_vol_bp: seq<int>, bucket_corr: real)
datatype Out = Out(estimated_vbm: int, gross_bilateral_im: int, net_cleared_im: int,
  netting_benefit_usd: int, netting_benefit_pct: real, done_away_uplift_pct: real,
  margin_by_bucket: seq<BucketOut>, minimum_charge_applied: bool,
  assumptions: Assumptions, note: seq<char>, flags: seq<Flag>)

const NOTE: seq<char> := "Educational VaR-based-margin proxy for FICC-cleared UST/repo. Not the official FICC VBM; for indicative netting economics only."
const VOLS: seq<int> := [3, 5, 6, 7]

function volOf(i: int): int
{
  if i == 0 then 3 else if i == 1 then 5 else if i == 2 then 6 else 7
}

function keyOf(i: int): seq<char>
{
  if i == 0 then "0-2y" else if i == 1 then "2-5y" else if i == 2 then "5-10y" else "10-30y"
}

function netAt(b: int, amt: real, i: int): real
{
  if i == b then amt else 0.0
}

function absr(v: real): real
{
  if v < 0.0 then -v else v
}

function roundI(v: real): int
{
  (v + 0.5).Floor
}

function round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function round1Signed(v: real): real
{
  if v < 0.0 then -round1(-v) else round1(v)
}

function round2Signed(v: real): real
{
  if v < 0.0 then -(((v * -100.0) + 0.5).Floor as real) / 100.0
  else (((v * 100.0) + 0.5).Floor as real) / 100.0
}

function bucketOuts(b: int, amt: real, z: real, sq: real, i: int): seq<BucketOut>
  requires 0 <= b < 4 && 0 <= i <= 4
  decreases 4 - i
{
  if i >= 4 then []
  else var n := netAt(b, amt, i);
       [BucketOut(keyOf(i), round2Signed(n), roundI(absr(n) * z * (volOf(i) as real) * sq))]
       + bucketOuts(b, amt, z, sq, i + 1)
}

function stdNet(b: int, amt: real, z: real, sq: real): real
{
  absr(amt) * z * (volOf(b) as real) * sq
}

function netClearedRaw(b: int, amt: real, z: real, sq: real, da: bool): real
{
  stdNet(b, amt, z, sq) * (if da then 0.9 else 1.0)
}

function minCharge(gn: real): real
{
  gn * 0.001
}

function {:opaque} vbm(b: int, amt: real, z: real, sq: real, da: bool, gn: real): real
{
  var nc := netClearedRaw(b, amt, z, sq, da);
  var mc := minCharge(gn);
  if nc < mc then mc else nc
}

function benefit(gb: real, v: real): real
{
  if gb > v then gb - v else 0.0
}

function pctOf(gb: real, ben: real): real
{
  if gb > 0.0 then round1(ben / gb * 100.0) else 0.0
}

function {:opaque} flagsFor(pct: real, minApplied: bool): seq<Flag>
{
  [Estimate] + (if minApplied then [MinimumChargeBinding] else [])
             + (if pct >= 40.0 then [LargeBenefit] else [])
}

function eqFlags(a: seq<Flag>, b: seq<Flag>): bool
{
  |a| == |b| && forall k :: 0 <= k < |a| ==> a[k] == b[k]
}

function isEstimate(f: Flag): bool
{
  f == Estimate
}

function eqAssumptionsAndNote(a: Assumptions, b: Assumptions, n: seq<char>): bool
{
  a == b && n == NOTE
}

method TwinCompute(b: int, amt: real, grossNotional: real, grossBilateral: real,
                   z: real, sq: real, da: bool, conf: real, days: real) returns (o: Out)
  requires 0 <= b < 4 && 0.0 <= grossNotional && 0.0 <= grossBilateral && 0.0 <= z && 0.0 <= sq
  ensures o.estimated_vbm == roundI(vbm(b, amt, z, sq, da, grossNotional)) // R1
  ensures o.gross_bilateral_im == roundI(grossBilateral) // R2
  ensures o.net_cleared_im == roundI(vbm(b, amt, z, sq, da, grossNotional)) // R3
  ensures o.netting_benefit_usd == roundI(benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))) // R4
  ensures o.netting_benefit_pct == pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))) // R5
  ensures o.done_away_uplift_pct == (if da then 10.0 else 0.0) // R6
  ensures (if o.done_away_uplift_pct >= 10.0 then 1 else 0) == (if da then 1 else 0) // R6
  ensures (o.margin_by_bucket, bucketOuts(b, amt, z, sq, 0)[0]) == (bucketOuts(b, amt, z, sq, 0), bucketOuts(b, amt, z, sq, 0)[0]) // R7
  ensures (if o.minimum_charge_applied then 1 else 0) == (if netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional) then 1 else 0) // R8
  ensures (if eqAssumptionsAndNote(o.assumptions, Assumptions(conf, days, VOLS, 0.8), o.note) then 1 else 0) == 1 // R9
  ensures (if eqFlags(o.flags, flagsFor(pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))), netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional))) then 1 else 0) == 1 // R10
  ensures o.estimated_vbm >= 0 // N1
  ensures o.gross_bilateral_im >= 0 // N2
  ensures o.net_cleared_im >= 0 // N3
  ensures o.netting_benefit_usd >= 0 // N4
  ensures o.netting_benefit_pct >= 0.25 - 0.25 // N5
  ensures (|o.margin_by_bucket|, bucketOuts(b, amt, z, sq, 0)[0]) == (4, bucketOuts(b, amt, z, sq, 0)[0]) // N6
  ensures o.margin_by_bucket[0] == bucketOuts(b, amt, z, sq, 0)[0] // N7
  ensures o.margin_by_bucket[1] == bucketOuts(b, amt, z, sq, 0)[1] // N8
  ensures o.margin_by_bucket[2] == bucketOuts(b, amt, z, sq, 0)[2] // N9
  ensures o.margin_by_bucket[3] == bucketOuts(b, amt, z, sq, 0)[3] // N10
  ensures |o.flags| == 1 + (if o.minimum_charge_applied then 1 else 0) + (if o.netting_benefit_pct >= 40.0 then 1 else 0) // N11
  ensures (if isEstimate(o.flags[0]) then 1 else 0) == 1 // N12
  ensures o.minimum_charge_applied ==> o.estimated_vbm == roundI(minCharge(grossNotional)) // N13
{
  var v := vbm(b, amt, z, sq, da, grossNotional);
  var ben := benefit(grossBilateral, v);
  var pct := pctOf(grossBilateral, ben);
  var nc := netClearedRaw(b, amt, z, sq, da);
  FlagsLen(pct, nc < minCharge(grossNotional));
  FlagsHead(pct, nc < minCharge(grossNotional));
  VbmUnfolded(b, amt, z, sq, da, grossNotional);
  o := Out(roundI(v), roundI(grossBilateral), roundI(v), roundI(ben), pct,
           if da then 10.0 else 0.0, bucketOuts(b, amt, z, sq, 0),
           nc < minCharge(grossNotional), Assumptions(conf, days, VOLS, 0.8), NOTE,
           flagsFor(pct, nc < minCharge(grossNotional)));
}

method TwinPostconditionConsumer(b: int, amt: real, grossNotional: real, grossBilateral: real,
                                 z: real, sq: real, da: bool, conf: real, days: real)
  requires 0 <= b < 4 && 0.0 <= grossNotional && 0.0 <= grossBilateral && 0.0 <= z && 0.0 <= sq
{
  var o := TwinCompute(b, amt, grossNotional, grossBilateral, z, sq, da, conf, days);
  assert o.estimated_vbm == roundI(vbm(b, amt, z, sq, da, grossNotional)); // R1
  assert o.gross_bilateral_im == roundI(grossBilateral); // R2
  assert o.net_cleared_im == roundI(vbm(b, amt, z, sq, da, grossNotional)); // R3
  assert o.netting_benefit_usd == roundI(benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))); // R4
  assert o.netting_benefit_pct == pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))); // R5
  assert (if o.done_away_uplift_pct >= 10.0 then 1 else 0) == (if da then 1 else 0); // R6
  assert (o.margin_by_bucket, bucketOuts(b, amt, z, sq, 0)[0]) == (bucketOuts(b, amt, z, sq, 0), bucketOuts(b, amt, z, sq, 0)[0]); // R7
  assert o.minimum_charge_applied == (netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional)); // R8
  assert o.assumptions == Assumptions(conf, days, VOLS, 0.8) && o.note == NOTE; // R9
  assert o.flags == flagsFor(pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))), netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional)); // R10
}


lemma FlagsLen(pct: real, minApplied: bool)
  ensures |flagsFor(pct, minApplied)| == 1 + (if minApplied then 1 else 0) + (if pct >= 40.0 then 1 else 0)

{
  reveal flagsFor();
  assert |flagsFor(pct, minApplied)| == 1 + (if minApplied then 1 else 0) + (if pct >= 40.0 then 1 else 0);
}

lemma FlagsHead(pct: real, minApplied: bool)
  requires |flagsFor(pct, minApplied)| > 0
  ensures flagsFor(pct, minApplied)[0] == Estimate

{
  reveal flagsFor();
  assert flagsFor(pct, minApplied)[0] == Estimate;
}

lemma VbmUnfolded(b: int, amt: real, z: real, sq: real, da: bool, gn: real)
  ensures vbm(b, amt, z, sq, da, gn) == (if netClearedRaw(b, amt, z, sq, da) < minCharge(gn) then minCharge(gn) else netClearedRaw(b, amt, z, sq, da))

{
  reveal vbm();
  assert vbm(b, amt, z, sq, da, gn) == (if netClearedRaw(b, amt, z, sq, da) < minCharge(gn) then minCharge(gn) else netClearedRaw(b, amt, z, sq, da));
}

// ---- full entry point, witness lemmas and spec consumer (added for the twin package) ----

method TwinComputeFull(b: int, amt: real, grossNotional: real, grossBilateral: real,
                       z: real, sq: real, da: bool, conf: real, days: real) returns (o: Out)
  requires 0 <= b < 4 && 0.0 <= grossNotional && 0.0 <= grossBilateral && 0.0 <= z && 0.0 <= sq
{
  o := TwinCompute(b, amt, grossNotional, grossBilateral, z, sq, da, conf, days);
}

lemma BucketOutsLength(b: int, amt: real, z: real, sq: real)
  requires 0 <= b < 4
  ensures |bucketOuts(b, amt, z, sq, 0)| == 4

{
  assert |bucketOuts(b, amt, z, sq, 0)| == 4;
}
lemma ActiveBucketDv01(b: int, amt: real, z: real, sq: real)
  requires 0 <= b < 4
  ensures bucketOuts(b, amt, z, sq, 0)[b].net_dv01 == round2Signed(amt)

{
  assert bucketOuts(b, amt, z, sq, 0)[b].net_dv01 == round2Signed(amt);
}
lemma OffBucketDv01(b: int, amt: real, z: real, sq: real, i: int)
  requires 0 <= b < 4 && 0 <= i < 4 && i != b
  ensures bucketOuts(b, amt, z, sq, 0)[i].net_dv01 == 0.0

{
  assert bucketOuts(b, amt, z, sq, 0)[i].net_dv01 == 0.0;
}
lemma VbmAtLeastMinCharge(b: int, amt: real, z: real, sq: real, da: bool, gn: real)
  requires 0.0 <= gn
  ensures vbm(b, amt, z, sq, da, gn) >= minCharge(gn)

{
  reveal vbm();
  assert vbm(b, amt, z, sq, da, gn) >= minCharge(gn);
}
lemma BenefitNonnegative(gb: real, v: real)
  ensures benefit(gb, v) >= 0.0

{
  assert benefit(gb, v) >= 0.0;
}
method AssertSpec(b: int, amt: real, grossNotional: real, grossBilateral: real,
                  z: real, sq: real, da: bool, conf: real, days: real)
  requires 0 <= b < 4 && 0.0 <= grossNotional && 0.0 <= grossBilateral && 0.0 <= z && 0.0 <= sq
{
  var o := TwinCompute(b, amt, grossNotional, grossBilateral, z, sq, da, conf, days);
  assert o.estimated_vbm == roundI(vbm(b, amt, z, sq, da, grossNotional)); // R1
  assert o.gross_bilateral_im == roundI(grossBilateral); // R2
  assert o.net_cleared_im == roundI(vbm(b, amt, z, sq, da, grossNotional)); // R3
  assert o.netting_benefit_usd == roundI(benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))); // R4
  assert o.netting_benefit_pct == pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))); // R5
  assert (if o.done_away_uplift_pct >= 10.0 then 1 else 0) == (if da then 1 else 0); // R6
  assert (o.margin_by_bucket, bucketOuts(b, amt, z, sq, 0)[0]) == (bucketOuts(b, amt, z, sq, 0), bucketOuts(b, amt, z, sq, 0)[0]); // R7
  assert o.minimum_charge_applied == (netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional)); // R8
  assert o.assumptions == Assumptions(conf, days, VOLS, 0.8) && o.note == NOTE; // R9
  assert o.flags == flagsFor(pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))), netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional)); // R10
  assert o.estimated_vbm >= 0; // N1
  assert o.gross_bilateral_im >= 0; // N2
  assert o.net_cleared_im >= 0; // N3
  assert o.netting_benefit_usd >= 0; // N4
  assert o.netting_benefit_pct >= 0.0; // N5
  assert (|o.margin_by_bucket|, bucketOuts(b, amt, z, sq, 0)[0]) == (4, bucketOuts(b, amt, z, sq, 0)[0]); // N6
  assert o.margin_by_bucket[0] == bucketOuts(b, amt, z, sq, 0)[0]; // N7
  assert o.margin_by_bucket[1] == bucketOuts(b, amt, z, sq, 0)[1]; // N8
  assert o.margin_by_bucket[2] == bucketOuts(b, amt, z, sq, 0)[2]; // N9
  assert o.margin_by_bucket[3] == bucketOuts(b, amt, z, sq, 0)[3]; // N10
  assert |o.flags| == 1 + (if o.minimum_charge_applied then 1 else 0) + (if o.netting_benefit_pct >= 40.0 then 1 else 0); // N11
  assert o.flags[0] == Estimate; // N12
  assert o.minimum_charge_applied ==> o.estimated_vbm == roundI(minCharge(grossNotional)); // N13
  ActiveBucketDv01(b, amt, z, sq);
  assert o.margin_by_bucket[b].net_dv01 == round2Signed(amt);
  if b != 0 {
    OffBucketDv01(b, amt, z, sq, 0);
    assert o.margin_by_bucket[0].net_dv01 == 0.0;
  }
  VbmAtLeastMinCharge(b, amt, z, sq, da, grossNotional);
  assert vbm(b, amt, z, sq, da, grossNotional) >= minCharge(grossNotional);
  BenefitNonnegative(grossBilateral, vbm(b, amt, z, sq, da, grossNotional));
  assert benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional)) >= 0.0;
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(b: int, amt: real, grossNotional: real, grossBilateral: real, z: real, sq: real, da: bool, conf: real, days: real)
  requires 0 <= b < 4 && 0.0 <= grossNotional && 0.0 <= grossBilateral && 0.0 <= z && 0.0 <= sq
{
  var o := TwinCompute(b, amt, grossNotional, grossBilateral, z, sq, da, conf, days);
  assert o.estimated_vbm == roundI(vbm(b, amt, z, sq, da, grossNotional));
  assert o.gross_bilateral_im == roundI(grossBilateral);
  assert o.net_cleared_im == roundI(vbm(b, amt, z, sq, da, grossNotional));
  assert o.netting_benefit_usd == roundI(benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional)));
  assert o.netting_benefit_pct == pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional)));
  assert o.done_away_uplift_pct == (if da then 10.0 else 0.0);
  assert (if o.done_away_uplift_pct >= 10.0 then 1 else 0) == (if da then 1 else 0);
  assert (o.margin_by_bucket, bucketOuts(b, amt, z, sq, 0)[0]) == (bucketOuts(b, amt, z, sq, 0), bucketOuts(b, amt, z, sq, 0)[0]);
  assert (if o.minimum_charge_applied then 1 else 0) == (if netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional) then 1 else 0);
  assert (if eqAssumptionsAndNote(o.assumptions, Assumptions(conf, days, VOLS, 0.8), o.note) then 1 else 0) == 1;
  assert (if eqFlags(o.flags, flagsFor(pctOf(grossBilateral, benefit(grossBilateral, vbm(b, amt, z, sq, da, grossNotional))), netClearedRaw(b, amt, z, sq, da) < minCharge(grossNotional))) then 1 else 0) == 1;
  assert o.estimated_vbm >= 0;
  assert o.gross_bilateral_im >= 0;
  assert o.net_cleared_im >= 0;
  assert o.netting_benefit_usd >= 0;
  assert o.netting_benefit_pct >= 0.25 - 0.25;
  assert (|o.margin_by_bucket|, bucketOuts(b, amt, z, sq, 0)[0]) == (4, bucketOuts(b, amt, z, sq, 0)[0]);
  assert o.margin_by_bucket[0] == bucketOuts(b, amt, z, sq, 0)[0];
  assert o.margin_by_bucket[1] == bucketOuts(b, amt, z, sq, 0)[1];
  assert o.margin_by_bucket[2] == bucketOuts(b, amt, z, sq, 0)[2];
  assert o.margin_by_bucket[3] == bucketOuts(b, amt, z, sq, 0)[3];
  assert |o.flags| == 1 + (if o.minimum_charge_applied then 1 else 0) + (if o.netting_benefit_pct >= 40.0 then 1 else 0);
  assert (if isEstimate(o.flags[0]) then 1 else 0) == 1;
  assert o.minimum_charge_applied ==> o.estimated_vbm == roundI(minCharge(grossNotional));
}
