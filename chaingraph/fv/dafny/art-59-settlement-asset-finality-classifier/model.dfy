// Target: art-59-settlement-asset-finality-classifier
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// This kernel has no money/rate arithmetic and no rounding: the computed
// values are integer codes (asset tier, designation modifier, singleness,
// gap flags, regime, recommendation) plus presentation strings filled in by
// the twin driver. NO float types appear here.
// The twin driver performs every string default/classification before calling
// TwinCompute; R1-R5 are the codomain of those classifications.
// Decision functions are opaque ghost mirrors; TwinCompute pins each output
// to its mirror and the AGREED SPEC clauses are proved by the lemmas below.
// The stated properties are proved below.

function base(asset: int): int
{
  if asset == 0 then 1
  else if asset == 1 then 2
  else if asset == 2 then 3
  else if asset == 3 then 3
  else if asset == 4 then 2
  else 4
}

function modOf(desig: int): int
{
  if desig == 0 then -1
  else if desig == 1 then 0
  else if desig == 2 then 0
  else if desig == 3 then 1
  else if desig == 4 then 2
  else 1
}

function clamp(t: int): int
{
  if t < 1 then 1 else if t > 4 then 4 else t
}

function regimeCode(jur: int): int
{
  if jur == 0 then 0 else if jur == 1 then 1 else if jur == 2 then 2 else 3
}

function {:opaque} tierOf(asset: int, desig: int): int
{
  clamp(base(asset) + modOf(desig))
}

function {:opaque} singOf(single: int): int
{
  if single == 0 then 0 else if single == 1 then 1 else 2
}

function {:opaque} gapWrappedOf(mech: int): bool
{
  mech == 0
}

function {:opaque} gapNoDesigOf(desig: int): bool
{
  desig == 3 || desig == 4
}

function {:opaque} gapEmtOf(asset: int, desig: int): bool
{
  asset == 3 && desig != 0
}

function {:opaque} gapSingOf(single: int): bool
{
  singOf(single) == 2
}

function {:opaque} regimeOf(jur: int): int
{
  regimeCode(jur)
}

function {:opaque} recommendationOf(tier: int): int
{
  tier
}

function {:opaque} assetClassOf(asset: int): int
{
  asset
}

datatype Out = Out(
  tier: int,
  singleness: int,
  gap_wrapped: bool,
  gap_no_designation: bool,
  gap_emt: bool,
  gap_singleness: bool,
  regime: int,
  recommendation: int,
  asset_class: int
)

lemma TierBounds(a: int, d: int)
  ensures 1 <= tierOf(a, d) <= 4
{
  reveal tierOf();
  assert base(a) + modOf(d) >= 0;
  assert 1 <= clamp(base(a) + modOf(d));
  assert clamp(base(a) + modOf(d)) <= 4;
}

lemma TierCases(a: int, d: int)
  ensures (tierOf(a, d) == 1) <==> (base(a) + modOf(d) <= 1)
  ensures (tierOf(a, d) == 2) <==> (base(a) + modOf(d) == 2)
  ensures (tierOf(a, d) == 3) <==> (base(a) + modOf(d) == 3)
  ensures (tierOf(a, d) == 4) <==> (base(a) + modOf(d) >= 4)
{
  reveal tierOf();
  assert base(a) + modOf(d) >= 0;
  assert (base(a) + modOf(d) <= 1) ==> clamp(base(a) + modOf(d)) == 1;
  assert (base(a) + modOf(d) == 2) ==> clamp(base(a) + modOf(d)) == 2;
  assert (base(a) + modOf(d) == 3) ==> clamp(base(a) + modOf(d)) == 3;
  assert (base(a) + modOf(d) >= 4) ==> clamp(base(a) + modOf(d)) == 4;
  assert clamp(base(a) + modOf(d)) == 1 ==> base(a) + modOf(d) <= 1;
  assert clamp(base(a) + modOf(d)) == 4 ==> base(a) + modOf(d) >= 4;
}

lemma SingCases(s: int)
  requires 0 <= s <= 3
  ensures (singOf(s) == 0) <==> (s == 0)
  ensures (singOf(s) == 1) <==> (s == 1)
  ensures (singOf(s) == 2) <==> (s == 2 || s == 3)
  ensures singOf(s) == 0 || singOf(s) == 1 || singOf(s) == 2
{
  reveal singOf();
}

lemma GapCases(m: int, d: int, a: int, s: int)
  requires 0 <= s <= 3
  ensures gapWrappedOf(m) <==> (m == 0)
  ensures gapNoDesigOf(d) <==> (d == 3 || d == 4)
  ensures gapEmtOf(a, d) <==> (a == 3 && d != 0)
  ensures gapSingOf(s) <==> (singOf(s) == 2)
  ensures gapSingOf(s) <==> (s == 2 || s == 3)
{
  reveal gapWrappedOf();
  reveal gapNoDesigOf();
  reveal gapEmtOf();
  reveal gapSingOf();
  SingCases(s);
}

lemma RegimeCases(j: int)
  ensures regimeOf(j) == regimeCode(j)
{
  reveal regimeOf();
}

method TwinCompute(
  asset: int,
  desig: int,
  single: int,
  mech: int,
  jur: int
) returns (o: Out)
  requires 0 <= asset <= 5
  requires 0 <= desig <= 5
  requires 0 <= single <= 3
  requires 0 <= mech <= 1
  requires 0 <= jur <= 3
  ensures o.tier == tierOf(asset, desig)
  ensures o.singleness == singOf(single)
  ensures o.gap_wrapped == gapWrappedOf(mech)
  ensures o.gap_no_designation == gapNoDesigOf(desig)
  ensures o.gap_emt == gapEmtOf(asset, desig)
  ensures o.gap_singleness == gapSingOf(single)
  ensures o.regime == regimeOf(jur)
  ensures o.recommendation == recommendationOf(o.tier)
  ensures o.asset_class == assetClassOf(asset)
  // SPEC S1
  ensures o.tier == clamp(base(asset) + modOf(desig))
  // SPEC S2
  ensures 1 <= o.tier <= 4
  // SPEC S3
  ensures (o.tier == 1) <==> (base(asset) + modOf(desig) <= 1)
  // SPEC S4
  ensures (o.tier == 2) <==> (base(asset) + modOf(desig) == 2)
  // SPEC S5
  ensures (o.tier == 3) <==> (base(asset) + modOf(desig) == 3)
  // SPEC S6
  ensures (o.tier == 4) <==> (base(asset) + modOf(desig) >= 4)
  // SPEC S7
  ensures (o.tier == 1) ==> (o.tier != 2 && o.tier != 3 && o.tier != 4)
  // SPEC S8
  ensures (o.singleness == 0) <==> (single == 0)
  // SPEC S9
  ensures (o.singleness == 1) <==> (single == 1)
  // SPEC S10
  ensures (o.singleness == 2) <==> (single == 2 || single == 3)
  // SPEC S11
  ensures o.gap_wrapped <==> (mech == 0)
  // SPEC S12
  ensures o.gap_no_designation <==> (desig == 3 || desig == 4)
  // SPEC S13
  ensures o.gap_emt <==> (asset == 3 && desig != 0)
  // SPEC S14
  ensures o.gap_singleness <==> (o.singleness == 2)
  // SPEC S15
  ensures o.regime == regimeCode(jur)
  // SPEC S16
  ensures o.recommendation == o.tier
  // SPEC S17
  ensures o.asset_class == asset
  // Additional proven property
  ensures (o.tier == 2) ==> (o.tier != 1 && o.tier != 3 && o.tier != 4)
  // Additional proven property
  ensures (o.tier == 3) ==> (o.tier != 1 && o.tier != 2 && o.tier != 4)
  // Additional proven property
  ensures (o.tier == 4) ==> (o.tier != 1 && o.tier != 2 && o.tier != 3)
  // Additional proven property
  ensures o.singleness == 0 || o.singleness == 1 || o.singleness == 2
{
  TierBounds(asset, desig);
  TierCases(asset, desig);
  SingCases(single);
  GapCases(mech, desig, asset, single);
  RegimeCases(jur);
  var tier := tierOf(asset, desig);
  var singleness := singOf(single);
  var gapWrapped := gapWrappedOf(mech);
  var gapNoDesignation := gapNoDesigOf(desig);
  var gapEmt := gapEmtOf(asset, desig);
  var gapSingleness := gapSingOf(single);
  var regime := regimeOf(jur);
  o := Out(tier, singleness, gapWrapped, gapNoDesignation, gapEmt, gapSingleness, regime, tier, asset);
  assert recommendationOf(tier) == tier by {
    reveal recommendationOf();
  }
  assert assetClassOf(asset) == asset by {
    reveal assetClassOf();
  }
}

// Spec consumer: every reconciled clause (and every ghost-mirror pin) is
// asserted from the method call, so dropping or weakening any ensures clause
// makes this compiled method fail verification.
method TwinPostconditionConsumer(
  asset: int,
  desig: int,
  single: int,
  mech: int,
  jur: int
)
  requires 0 <= asset <= 5
  requires 0 <= desig <= 5
  requires 0 <= single <= 3
  requires 0 <= mech <= 1
  requires 0 <= jur <= 3
{
  var o := TwinCompute(asset, desig, single, mech, jur);
  assert o.tier == tierOf(asset, desig);
  assert o.singleness == singOf(single);
  assert o.gap_wrapped == gapWrappedOf(mech);
  assert o.gap_no_designation == gapNoDesigOf(desig);
  assert o.gap_emt == gapEmtOf(asset, desig);
  assert o.gap_singleness == gapSingOf(single);
  assert o.regime == regimeOf(jur);
  assert o.recommendation == recommendationOf(o.tier);
  assert o.asset_class == assetClassOf(asset);
  assert o.tier == clamp(base(asset) + modOf(desig));
  assert 1 <= o.tier <= 4;
  assert (o.tier == 1) <==> (base(asset) + modOf(desig) <= 1);
  assert (o.tier == 2) <==> (base(asset) + modOf(desig) == 2);
  assert (o.tier == 3) <==> (base(asset) + modOf(desig) == 3);
  assert (o.tier == 4) <==> (base(asset) + modOf(desig) >= 4);
  assert (o.tier == 1) ==> (o.tier != 2 && o.tier != 3 && o.tier != 4);
  assert (o.singleness == 0) <==> (single == 0);
  assert (o.singleness == 1) <==> (single == 1);
  assert (o.singleness == 2) <==> (single == 2 || single == 3);
  assert o.gap_wrapped <==> (mech == 0);
  assert o.gap_no_designation <==> (desig == 3 || desig == 4);
  assert o.gap_emt <==> (asset == 3 && desig != 0);
  assert o.gap_singleness <==> (o.singleness == 2);
  assert o.regime == regimeCode(jur);
  assert o.recommendation == o.tier;
  assert o.asset_class == asset;
  assert (o.tier == 2) ==> (o.tier != 1 && o.tier != 3 && o.tier != 4);
  assert (o.tier == 3) ==> (o.tier != 1 && o.tier != 2 && o.tier != 4);
  assert (o.tier == 4) ==> (o.tier != 1 && o.tier != 2 && o.tier != 3);
  assert o.singleness == 0 || o.singleness == 1 || o.singleness == 2;
}
