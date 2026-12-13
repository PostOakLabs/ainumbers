// Target: 508-repo-haircut-collateral-calculator
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money, rates, haircuts and margins are `real`; counts/enum codes are `int`.
// NO float types. collateral/tenor/counterparty strings are post-classified by
// the twin driver into int codes; +x.toFixed(2) is exact-real round-half-up
// floor(v*100+1/2)/100, marked opaque so the rounding lemmas are load-bearing.
// The stated properties cover haircut calculation and rounding.

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function baseHaircutOf(coll: int): real
{
  if coll == 0 then 4.0
  else if coll == 1 then 8.0
  else if coll == 2 then 6.0
  else if coll == 3 then 4.0
  else if coll == 4 then 4.0
  else if coll == 5 then 4.0
  else 4.0
}

function isSovereign(coll: int): bool
{
  coll == 0 || coll == 1 || coll == 4 || coll == 5
}

function floorOf(coll: int): real
{
  if isSovereign(coll) then 0.5 else 2.0
}

function legacyAdjOf(tenor: int, crossBorder: bool, cp: int, concPct: real): real
{
  (if tenor == 4 || tenor == 5 then 2.0 else 0.0)
  + (if crossBorder then 1.0 else 0.0)
  + (if cp == 1 then 1.0 else 0.0)
  + 1.5
  + (if concPct > 20.0 then 2.0 else 0.0)
}

function cantonAdjOf(tenor: int, crossBorder: bool, cp: int, concPct: real): real
{
  legacyAdjOf(tenor, crossBorder, cp, concPct) - 1.5
}

function finalHaircut(raw: real, floor: real): real
{
  if raw >= floor then raw else floor
}

function tierOf(h: real): seq<char>
{
  if h <= 4.0 then "teal" else if h <= 6.0 then "warn" else "red"
}

datatype Out = Out(
  base_haircut: real,
  d349_floor: real,
  legacy_haircut: real,
  canton_haircut: real,
  weekend_saving: real,
  active_haircut: real,
  initial_margin: real,
  vm_threshold: real,
  tier: seq<char>
)

// ---------------- rounding glue ----------------
lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  reveal round2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

lemma Round2Nonneg(x: real)
  requires 0.0 <= x
  ensures 0.0 <= round2(x)
{
  reveal round2();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma Round2Zero()
  ensures round2(0.0) == 0.0
{
  reveal round2();
}

lemma Round2OfThreeHalves()
  ensures round2(3.0 / 2.0) == 3.0 / 2.0
{
  reveal round2();
}

// ---------------- table / adjustment glue ----------------
lemma BaseHaircutBounds(coll: int)
  requires 0 <= coll <= 6
  ensures 4.0 <= baseHaircutOf(coll) <= 8.0
{
}

lemma FloorBound(coll: int)
  requires 0 <= coll <= 6
  ensures floorOf(coll) <= 2.0
{
}

lemma CantonAdjNonneg(tenor: int, crossBorder: bool, cp: int, concPct: real)
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures 0.0 <= cantonAdjOf(tenor, crossBorder, cp, concPct)
{
}

lemma LegacyAboveFloor(coll: int, tenor: int, crossBorder: bool, cp: int, concPct: real)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures floorOf(coll) < baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct)
{
  BaseHaircutBounds(coll);
  FloorBound(coll);
  CantonAdjNonneg(tenor, crossBorder, cp, concPct);
}

lemma CantonAboveFloor(coll: int, tenor: int, crossBorder: bool, cp: int, concPct: real)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures floorOf(coll) < baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct)
{
  BaseHaircutBounds(coll);
  FloorBound(coll);
  CantonAdjNonneg(tenor, crossBorder, cp, concPct);
}

lemma SavingIsConstant(coll: int, tenor: int, crossBorder: bool, cp: int, concPct: real)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))
        - finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) == 3.0 / 2.0
{
  LegacyAboveFloor(coll, tenor, crossBorder, cp, concPct);
  CantonAboveFloor(coll, tenor, crossBorder, cp, concPct);
}

lemma SavingRoundedConstant(coll: int, tenor: int, crossBorder: bool, cp: int, concPct: real)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures round2(finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))
               - finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))) == 3.0 / 2.0
{
  SavingIsConstant(coll, tenor, crossBorder, cp, concPct);
  Round2OfThreeHalves();
}

lemma FloorPositive(coll: int)
  requires 0 <= coll <= 6
  ensures 0.0 < floorOf(coll)
{
}

lemma FinalHaircutNonneg(raw: real, fl: real)
  requires 0.0 < fl
  requires 0.0 < raw
  ensures 0.0 <= finalHaircut(raw, fl)
{
}

lemma ActiveNonneg(coll: int, tenor: int, crossBorder: bool, cp: int, canton247: bool, concPct: real)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures 0.0 <= (if canton247 then finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))
                  else finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)))
{
  BaseHaircutBounds(coll);
  FloorPositive(coll);
  CantonAdjNonneg(tenor, crossBorder, cp, concPct);
  assert 0.0 < baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct);
  assert legacyAdjOf(tenor, crossBorder, cp, concPct) == cantonAdjOf(tenor, crossBorder, cp, concPct) + 3.0 / 2.0;
  if canton247 {
    FinalHaircutNonneg(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll));
  } else {
    assert 0.0 < baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct);
    FinalHaircutNonneg(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll));
  }
}

lemma LegacyGeCanton(coll: int, tenor: int, crossBorder: bool, cp: int, concPct: real)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  ensures finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))
       >= finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))
{
  LegacyAboveFloor(coll, tenor, crossBorder, cp, concPct);
  CantonAboveFloor(coll, tenor, crossBorder, cp, concPct);
}

lemma TierDecisionTable(h: real)
  ensures (tierOf(h) == "teal") == (h <= 4.0)
  ensures (tierOf(h) == "warn") == (4.0 < h && h <= 6.0)
  ensures (tierOf(h) == "red") == (6.0 < h)
{
}

lemma MulNonneg(a: real, b: real)
  requires 0.0 <= a
  requires 0.0 <= b
  ensures 0.0 <= a * b
{
  assert a * b == b * a;
}

lemma MarginNonneg(notional: real, active: real)
  requires 0.0 <= notional
  requires 0.0 <= active
  ensures 0.0 <= round2(notional * active / 100.0)
{
  MulNonneg(notional, active);
  Round2Nonneg(notional * active / 100.0);
}

// ---------------- compiled twin ----------------
method TwinCompute(
  coll: int,
  notional: real,
  tenor: int,
  crossBorder: bool,
  cp: int,
  canton247: bool,
  concPct: real
) returns (o: Out)
  requires 0 <= coll <= 6
  requires 0.0 <= notional
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  // SPEC S1
  ensures o.base_haircut == baseHaircutOf(coll)
  // SPEC S2
  ensures o.d349_floor == floorOf(coll)
  // SPEC S3
  ensures o.legacy_haircut == finalHaircut(o.base_haircut + legacyAdjOf(tenor, crossBorder, cp, concPct), o.d349_floor)
  // SPEC S4
  ensures o.canton_haircut == finalHaircut(o.base_haircut + cantonAdjOf(tenor, crossBorder, cp, concPct), o.d349_floor)
  // SPEC S5
  ensures o.weekend_saving == round2(o.legacy_haircut - o.canton_haircut)
  // SPEC S6
  ensures o.active_haircut == (if canton247 then o.canton_haircut else o.legacy_haircut)
  // SPEC S7
  ensures o.initial_margin == round2(notional * o.active_haircut / 100.0)
  // SPEC S8
  ensures o.vm_threshold == round2(notional / 500.0)
  // SPEC S9
  ensures o.tier == tierOf(o.active_haircut)
  // Additional proven property
  ensures o.weekend_saving == 3.0 / 2.0
{
  var base := baseHaircutOf(coll);
  var fl := floorOf(coll);
  var la := legacyAdjOf(tenor, crossBorder, cp, concPct);
  var ca := cantonAdjOf(tenor, crossBorder, cp, concPct);
  var legacy := finalHaircut(base + la, fl);
  var canton := finalHaircut(base + ca, fl);
  var saving := round2(legacy - canton);
  var active := if canton247 then canton else legacy;
  var im := round2(notional * active / 100.0);
  var vm := round2(notional / 500.0);

  SavingRoundedConstant(coll, tenor, crossBorder, cp, concPct);
  assert saving == 3.0 / 2.0;
  TierDecisionTable(active);
  LegacyGeCanton(coll, tenor, crossBorder, cp, concPct);
  ActiveNonneg(coll, tenor, crossBorder, cp, canton247, concPct);
  assert 0.0 <= active;
  MarginNonneg(notional, active);

  o := Out(base, fl, legacy, canton, saving, active, im, vm, tierOf(active)); assert notional * o.active_haircut / 100.0 == notional * active / 100.0;
}

// Spec-consumer: makes TwinCompute's postconditions load-bearing for the
// verify-only mutation gate. Each assert is a reconciled spec clause.
method TwinPostconditionConsumer(
  coll: int,
  notional: real,
  tenor: int,
  crossBorder: bool,
  cp: int,
  canton247: bool,
  concPct: real
)
  requires 0 <= coll <= 6
  requires 0.0 <= notional
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
{
  var o := TwinCompute(coll, notional, tenor, crossBorder, cp, canton247, concPct);
  assert o.base_haircut == baseHaircutOf(coll);
  assert o.d349_floor == floorOf(coll);
  assert o.legacy_haircut == finalHaircut(o.base_haircut + legacyAdjOf(tenor, crossBorder, cp, concPct), o.d349_floor);
  assert o.canton_haircut == finalHaircut(o.base_haircut + cantonAdjOf(tenor, crossBorder, cp, concPct), o.d349_floor);
  assert o.weekend_saving == round2(o.legacy_haircut - o.canton_haircut);
  assert o.active_haircut == (if canton247 then o.canton_haircut else o.legacy_haircut);
  assert o.initial_margin == round2(notional * o.active_haircut / 100.0);
  assert o.vm_threshold == round2(notional / 500.0);
  assert o.tier == tierOf(o.active_haircut);
  assert o.weekend_saving == 3.0 / 2.0;
  TierDecisionTable(o.active_haircut);
  assert (o.tier == "teal") == (o.active_haircut <= 4.0);
  assert (o.tier == "warn") == (4.0 < o.active_haircut && o.active_haircut <= 6.0);
  assert (o.tier == "red") == (6.0 < o.active_haircut);
  LegacyGeCanton(coll, tenor, crossBorder, cp, concPct);
  assert o.legacy_haircut >= o.canton_haircut;
  Round2Nonneg(notional / 500.0);
  assert 0.0 <= o.vm_threshold;
  ActiveNonneg(coll, tenor, crossBorder, cp, canton247, concPct);
  assert 0.0 <= o.active_haircut;
  MarginNonneg(notional, o.active_haircut);
  assert 0.0 <= o.initial_margin;
}

// Lemma-consumer: re-asserts each lemma's own fixed claim so that dropping or
// weakening a lemma postcondition is a verify error. No new spec claims.
method LemmaConsumer(
  coll: int,
  tenor: int,
  crossBorder: bool,
  cp: int,
  canton247: bool,
  concPct: real,
  notional: real,
  a: real,
  b: real,
  raw: real,
  fl: real,
  h: real
)
  requires 0 <= coll <= 6
  requires 0 <= tenor <= 6
  requires 0 <= cp <= 2
  requires 0.0 <= notional
  requires 0.0 <= a
  requires a <= b
  requires 0.0 < fl
  requires 0.0 < raw
{
  FloorMono(a, b);
  assert a.Floor <= b.Floor;
  Round2Mono(a, b);
  assert round2(a) <= round2(b);
  Round2Nonneg(b);
  assert 0.0 <= round2(b);
  Round2Zero();
  assert round2(0.0) == 0.0;
  Round2OfThreeHalves();
  assert round2(3.0 / 2.0) == 3.0 / 2.0;
  BaseHaircutBounds(coll);
  assert 4.0 <= baseHaircutOf(coll) <= 8.0;
  FloorBound(coll);
  assert floorOf(coll) <= 2.0;
  CantonAdjNonneg(tenor, crossBorder, cp, concPct);
  assert 0.0 <= cantonAdjOf(tenor, crossBorder, cp, concPct);
  LegacyAboveFloor(coll, tenor, crossBorder, cp, concPct);
  assert floorOf(coll) < baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct);
  CantonAboveFloor(coll, tenor, crossBorder, cp, concPct);
  assert floorOf(coll) < baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct);
  SavingIsConstant(coll, tenor, crossBorder, cp, concPct);
  assert finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) - finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) == 3.0 / 2.0;
  SavingRoundedConstant(coll, tenor, crossBorder, cp, concPct);
  assert round2(finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) - finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll))) == 3.0 / 2.0;
  LegacyGeCanton(coll, tenor, crossBorder, cp, concPct);
  assert finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) >= finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll));
  FloorPositive(coll);
  assert 0.0 < floorOf(coll);
  FinalHaircutNonneg(raw, fl);
  assert 0.0 <= finalHaircut(raw, fl);
  ActiveNonneg(coll, tenor, crossBorder, cp, canton247, concPct);
  assert 0.0 <= (if canton247 then finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) else finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)));
  TierDecisionTable(h);
  assert (tierOf(h) == "teal") == (h <= 4.0);
  assert (tierOf(h) == "warn") == (4.0 < h && h <= 6.0);
  assert (tierOf(h) == "red") == (6.0 < h);
  MulNonneg(a, b);
  assert 0.0 <= a * b;
  var active := if canton247 then finalHaircut(baseHaircutOf(coll) + cantonAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll)) else finalHaircut(baseHaircutOf(coll) + legacyAdjOf(tenor, crossBorder, cp, concPct), floorOf(coll));
  assert 0.0 <= active;
  MarginNonneg(notional, active);
  assert 0.0 <= round2(notional * active / 100.0);
}
