// Target: art-711-sco60-crypto-asset-exposure-classifier-v2
// Model of compute(pp): refusal order, per-asset merge of long and short legs in
// first-appearance order, higher-of measurement, 1% and 2% cross-multiplied
// thresholds, excess, treatment, flags and gaps. The driver only converts JS
// values and shapes output; the percentage is returned as numerator and denominator.
// Not modelled: the constant scope_note.

datatype Slot = Slot(ok: bool, v: int)
datatype PosIn = PosIn(isObj: bool, nameIsString: bool, name: string, typePresent: bool, typeIsString: bool, holding: string, long: Slot, short: Slot)
datatype Input = Input(tier1: Slot, positionsIsArray: bool, positions: seq<PosIn>)
datatype Asset = Asset(name: string, holding: string, long: int, short: int)
datatype Counted = Counted(name: string, holding: string, long: int, short: int, counted: int)
datatype Out = Out(
  code: string, text: string, exposure: int, tier1: int, pctNum: int, pctDen: int, onePct: int, twoPct: int,
  crossed: bool, breached: bool, excess: int, treatment: string, weightApplied: bool, weight: int,
  precheck: bool, perAsset: seq<Counted>, gaps: seq<string>, warnings: seq<string>)

const CAP: int := 1000000000000
const MAX_POSITIONS: int := 10000
const WEIGHT: int := 1250
const TXT_TIER_RANGE: string := "bank_tier1_capital must be a non-negative integer of minor units within the 1e12 cap; zero or negative capital is outside the declared domain, never a zero-division verdict"
const TXT_TIER_ZERO: string := "bank_tier1_capital must be positive; zero capital would make every percentage of it degenerate and is refused rather than reported as 0% or Infinity"
const TXT_TIER_STEP: string := "bank_tier1_capital must be divisible by 100 minor units so that 1% and 2% of it and the excess amount are exact integers; a fractional-threshold verdict is never emitted"
const TXT_POS_EMPTY: string := "group2_positions must be a non-empty array of per-cryptoasset positions; an empty book cannot be assessed against the limit"
const TXT_POS_CAP: string := "group2_positions exceeds the 10000 position cap"
const TXT_ENTRY_OBJ: string := "every group2_positions entry must be an object naming a cryptoasset with absolute long and short legs"
const TXT_ENTRY_NAME: string := "every position needs a non-empty cryptoasset name"
const TXT_ENTRY_TYPE: string := "holding_type must be one of \'direct_cash\', \'direct_derivative\', \'indirect_fund\', \'indirect_etn\' when present"
const TXT_ENTRY_LEGS: string := "long_exposure and short_exposure must be non-negative integers within the 1e12 cap; send absolute leg values, already delta-adjusted for derivatives"
const TXT_OVERFLOW: string := "the aggregate Group 2 exposure would exceed the 1e12 minor-unit cap that keeps every threshold comparison inside exact integer arithmetic"

predicate IsAmount(s: Slot, max: int) { s.ok && 0 <= s.v <= max }
predicate TierOk(x: Input) { IsAmount(x.tier1, CAP) && x.tier1.v != 0 && x.tier1.v % 100 == 0 }
predicate ListOk(x: Input) { x.positionsIsArray && 0 < |x.positions| <= MAX_POSITIONS }
predicate KnownType(s: string) { s == "direct_cash" || s == "direct_derivative" || s == "indirect_fund" || s == "indirect_etn" }
predicate NameOk(p: PosIn) { p.nameIsString && |p.name| > 0 }
predicate TypeOk(p: PosIn) { !p.typePresent || (p.typeIsString && KnownType(p.holding)) }
predicate LegsOk(p: PosIn) { IsAmount(p.long, CAP) && IsAmount(p.short, CAP) }
predicate EntryOk(p: PosIn) { p.isObj && NameOk(p) && TypeOk(p) && LegsOk(p) }
predicate AllEntriesOk(ps: seq<PosIn>) { forall k :: 0 <= k < |ps| ==> EntryOk(ps[k]) }

function EntryText(p: PosIn): string {
  if !p.isObj then TXT_ENTRY_OBJ
  else if !NameOk(p) then TXT_ENTRY_NAME
  else if !TypeOk(p) then TXT_ENTRY_TYPE
  else TXT_ENTRY_LEGS
}

function FirstBad(ps: seq<PosIn>): nat
  decreases |ps|
{
  if |ps| == 0 then 0 else if !EntryOk(ps[0]) then 0 else 1 + FirstBad(ps[1..])
}

lemma FirstBadFacts(ps: seq<PosIn>)
  ensures FirstBad(ps) <= |ps|
  ensures FirstBad(ps) == |ps| <==> AllEntriesOk(ps)
  decreases |ps|
{
  if |ps| > 0 && EntryOk(ps[0]) {
    FirstBadFacts(ps[1..]);
    assert forall k :: 1 <= k < |ps| ==> ps[k] == ps[1..][k - 1];
    assert forall k :: 0 <= k < |ps[1..]| ==> ps[1..][k] == ps[k + 1];
  }
}

function TypeOf(p: PosIn): string { if p.typePresent then p.holding else "direct_cash" }

function SumLong(ps: seq<PosIn>, n: string): int
  decreases |ps|
{
  if |ps| == 0 then 0 else SumLong(ps[..|ps| - 1], n) + (if ps[|ps| - 1].name == n then ps[|ps| - 1].long.v else 0)
}

function SumShort(ps: seq<PosIn>, n: string): int
  decreases |ps|
{
  if |ps| == 0 then 0 else SumShort(ps[..|ps| - 1], n) + (if ps[|ps| - 1].name == n then ps[|ps| - 1].short.v else 0)
}

predicate HasName(ps: seq<PosIn>, n: string) { exists k :: 0 <= k < |ps| && ps[k].name == n }
predicate HasAsset(a: seq<Asset>, n: string) { exists i :: 0 <= i < |a| && a[i].name == n }

function FirstType(ps: seq<PosIn>, n: string): string
  decreases |ps|
{
  if |ps| == 0 then "direct_cash" else if ps[0].name == n then TypeOf(ps[0]) else FirstType(ps[1..], n)
}

function IndexOf(a: seq<Asset>, n: string): nat
  decreases |a|
{
  if |a| == 0 then 0 else if a[0].name == n then 0 else 1 + IndexOf(a[1..], n)
}

lemma IndexOfFacts(a: seq<Asset>, n: string)
  ensures IndexOf(a, n) <= |a|
  ensures IndexOf(a, n) < |a| ==> a[IndexOf(a, n)].name == n
  ensures IndexOf(a, n) == |a| ==> forall i :: 0 <= i < |a| ==> a[i].name != n
  decreases |a|
{
  if |a| > 0 && a[0].name != n {
    IndexOfFacts(a[1..], n);
    assert forall i :: 1 <= i < |a| ==> a[i] == a[1..][i - 1];
  }
}

function Add(a: seq<Asset>, p: PosIn): seq<Asset> {
  var i := IndexOf(a, p.name);
  if i < |a| then a[i := a[i].(long := a[i].long + p.long.v, short := a[i].short + p.short.v)]
  else a + [Asset(p.name, TypeOf(p), p.long.v, p.short.v)]
}

function Merge(ps: seq<PosIn>): seq<Asset>
  decreases |ps|
{
  if |ps| == 0 then [] else Add(Merge(ps[..|ps| - 1]), ps[|ps| - 1])
}

lemma FirstTypeSnoc(ps: seq<PosIn>, p: PosIn, n: string)
  ensures HasName(ps, n) ==> FirstType(ps + [p], n) == FirstType(ps, n)
  ensures !HasName(ps, n) && p.name == n ==> FirstType(ps + [p], n) == TypeOf(p)
  decreases |ps|
{
  if |ps| > 0 {
    assert (ps + [p])[1..] == ps[1..] + [p];
    assert (ps + [p])[0] == ps[0];
    FirstTypeSnoc(ps[1..], p, n);
    if ps[0].name != n {
      if HasName(ps, n) {
        var k :| 0 <= k < |ps| && ps[k].name == n;
        assert ps[1..][k - 1].name == n;
      }
      if HasName(ps[1..], n) {
        var k :| 0 <= k < |ps[1..]| && ps[1..][k].name == n;
        assert ps[k + 1].name == n;
      }
    }
  }
}

lemma SumAbsent(ps: seq<PosIn>, n: string)
  requires !HasName(ps, n)
  ensures SumLong(ps, n) == 0 && SumShort(ps, n) == 0
  decreases |ps|
{
  if |ps| > 0 {
    var q := ps[..|ps| - 1];
    assert ps[|ps| - 1].name != n;
    if HasName(q, n) {
      var k :| 0 <= k < |q| && q[k].name == n;
      assert ps[k].name == n;
    }
    SumAbsent(q, n);
  }
}

predicate Unique(a: seq<Asset>) { forall i, j :: 0 <= i < j < |a| ==> a[i].name != a[j].name }

predicate Faithful(a: seq<Asset>, ps: seq<PosIn>) {
  forall i {:trigger a[i]} :: 0 <= i < |a| ==>
    a[i].long == SumLong(ps, a[i].name) && a[i].short == SumShort(ps, a[i].name) && a[i].holding == FirstType(ps, a[i].name) && HasName(ps, a[i].name)
}

predicate Covers(a: seq<Asset>, ps: seq<PosIn>) { forall k {:trigger ps[k]} :: 0 <= k < |ps| ==> HasAsset(a, ps[k].name) }

lemma MergeFacts(ps: seq<PosIn>)
  ensures Unique(Merge(ps)) && Faithful(Merge(ps), ps) && Covers(Merge(ps), ps)
  decreases |ps|
{
  if |ps| == 0 {
    return;
  }
  var q := ps[..|ps| - 1];
  var p := ps[|ps| - 1];
  assert ps == q + [p];
  MergeFacts(q);
  var a := Merge(q);
  var i := IndexOf(a, p.name);
  IndexOfFacts(a, p.name);
  var b := Add(a, p);
  assert Merge(ps) == b;
  assert |b| >= |a| && forall j :: 0 <= j < |a| ==> b[j].name == a[j].name;
  forall n | HasName(q, n)
    ensures HasName(ps, n)
  {
    var k :| 0 <= k < |q| && q[k].name == n;
    assert ps[k].name == n;
  }
  assert HasName(ps, p.name) by {
    assert ps[|ps| - 1].name == p.name;
  }
  forall j | 0 <= j < |b|
    ensures b[j].long == SumLong(ps, b[j].name) && b[j].short == SumShort(ps, b[j].name) && b[j].holding == FirstType(ps, b[j].name) && HasName(ps, b[j].name)
  {
    FirstTypeSnoc(q, p, b[j].name);
    if j < |a| {
      assert HasName(q, a[j].name);
      if i < |a| && j != i {
        assert a[j].name != p.name;
      }
    } else {
      assert b[j].name == p.name;
      if HasName(q, p.name) {
        var k :| 0 <= k < |q| && q[k].name == p.name;
        assert HasAsset(a, q[k].name);
      }
      SumAbsent(q, p.name);
    }
  }
  forall k | 0 <= k < |ps|
    ensures HasAsset(b, ps[k].name)
  {
    if k < |q| {
      assert HasAsset(a, q[k].name);
      var j :| 0 <= j < |a| && a[j].name == q[k].name;
      assert b[j].name == ps[k].name;
    } else if i < |a| {
      assert b[i].name == ps[k].name;
    } else {
      assert b[|a|].name == ps[k].name;
    }
  }
}

function Count(a: seq<Asset>): seq<Counted> {
  seq(|a|, i requires 0 <= i < |a| => Counted(a[i].name, a[i].holding, a[i].long, a[i].short, if a[i].long >= a[i].short then a[i].long else a[i].short))
}

function Total(c: seq<Counted>): int
  decreases |c|
{
  if |c| == 0 then 0 else c[0].counted + Total(c[1..])
}

function Measured(x: Input): int { Total(Count(Merge(x.positions))) }

predicate Accepted(x: Input) { TierOk(x) && ListOk(x) && AllEntriesOk(x.positions) && Measured(x) <= CAP }

method TwinCompute(x: Input) returns (o: Out)
  ensures !IsAmount(x.tier1, CAP) ==> o.code == "REFUSED_BAD_TIER1" && o.text == TXT_TIER_RANGE
  ensures IsAmount(x.tier1, CAP) && x.tier1.v == 0 ==> o.code == "REFUSED_BAD_TIER1" && o.text == TXT_TIER_ZERO
  ensures IsAmount(x.tier1, CAP) && x.tier1.v % 100 != 0 ==> o.code == "REFUSED_BAD_TIER1" && o.text == TXT_TIER_STEP
  ensures TierOk(x) && (!x.positionsIsArray || |x.positions| < 1) ==> o.code == "REFUSED_BAD_POSITIONS" && o.text == TXT_POS_EMPTY
  ensures TierOk(x) && x.positionsIsArray && |x.positions| > MAX_POSITIONS ==> o.code == "REFUSED_BAD_POSITIONS" && o.text == TXT_POS_CAP
  ensures TierOk(x) && ListOk(x) && !AllEntriesOk(x.positions) ==> o.code == "REFUSED_BAD_POSITION_ENTRY"
  ensures TierOk(x) && ListOk(x) && FirstBad(x.positions) < |x.positions| ==> o.text == EntryText(x.positions[FirstBad(x.positions)])
  ensures TierOk(x) && ListOk(x) && AllEntriesOk(x.positions) && Measured(x) > CAP ==> o.code == "REFUSED_OVERFLOW_CAP" && o.text == TXT_OVERFLOW
  ensures |o.code| < 1 <==> Accepted(x)
  ensures |o.code| > 0 ==> |o.perAsset| < 1 && |o.gaps| < 1 && |o.warnings| < 1 && !o.crossed && !o.breached
  ensures |o.code| < 1 ==> o.tier1 == x.tier1.v
  ensures |o.code| < 1 ==> o.exposure == Total(o.perAsset)
  ensures |o.code| < 1 ==> o.exposure <= 1000000000000
  ensures |o.code| < 1 ==> o.onePct * 100 == o.tier1
  ensures |o.code| < 1 ==> o.twoPct * 100 == 2 * o.tier1
  ensures |o.code| < 1 ==> o.pctNum == o.exposure * 100 && o.pctDen == o.tier1
  ensures |o.code| < 1 ==> (o.crossed <==> o.exposure * 100 > o.tier1)
  ensures |o.code| < 1 ==> (o.breached <==> o.exposure * 100 > 2 * o.tier1)
  ensures |o.code| < 1 && o.breached ==> o.crossed
  ensures |o.code| < 1 && o.breached ==> o.excess == o.exposure && o.treatment == "whole_book"
  ensures |o.code| < 1 && o.crossed && !o.breached ==> o.excess == o.exposure - o.onePct && o.treatment == "excess_only"
  ensures |o.code| < 1 && !o.crossed ==> o.excess < 1 && o.treatment == "none"
  ensures |o.code| < 1 ==> (o.weightApplied <==> o.excess >= 1)
  ensures o.weight == 1250
  ensures |o.code| < 1 ==> (o.precheck <==> !o.breached)
  ensures |o.code| < 1 ==> (o.gaps == ["GROUP2_EXPOSURE_LIMIT_BREACHED"] <==> o.breached)
  ensures |o.code| < 1 && !o.breached ==> |o.gaps| < 1
  ensures |o.code| < 1 && !o.crossed ==> |o.warnings| < 1
  ensures |o.code| < 1 && o.crossed && !o.breached ==> o.warnings == ["SCO60_GROUP2_1PCT_THRESHOLD_CROSSED", "SUPERVISOR_NOTIFICATION_REQUIRED"]
  ensures |o.code| < 1 && o.breached ==> o.warnings == ["SCO60_GROUP2_1PCT_THRESHOLD_CROSSED", "SUPERVISOR_NOTIFICATION_REQUIRED", "SCO60_GROUP2_LIMIT_BREACHED", "DIS55_PRECHECK_FAIL"]
  ensures |o.code| < 1 ==> forall i, j {:trigger o.perAsset[i], o.perAsset[j]} :: 0 <= i < j < |o.perAsset| ==> o.perAsset[i].name != o.perAsset[j].name
  ensures forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].long == SumLong(x.positions, o.perAsset[i].name)
  ensures forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].short == SumShort(x.positions, o.perAsset[i].name)
  ensures forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].holding == FirstType(x.positions, o.perAsset[i].name)
  ensures forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> HasName(x.positions, o.perAsset[i].name)
  ensures forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].counted >= o.perAsset[i].long && o.perAsset[i].counted >= o.perAsset[i].short
  ensures forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].counted == o.perAsset[i].long || o.perAsset[i].counted == o.perAsset[i].short
  ensures |o.code| < 1 ==> forall k {:trigger x.positions[k]} :: 0 <= k < |x.positions| ==> exists i :: 0 <= i < |o.perAsset| && o.perAsset[i].name == x.positions[k].name
{
  var code, text := Refusal(x);
  FirstBadFacts(x.positions);
  if |code| > 0 {
    o := Out(code, text, 0, 0, 0, 0, 0, 0, false, false, 0, "", false, WEIGHT, false, [], [], []);
    return;
  }
  var tier1 := x.tier1.v;
  var merged := Merge(x.positions);
  var per := Count(merged);
  PerFacts(x.positions);
  var exposure := Total(per);
  var onePct := tier1 / 100;
  var twoPct := onePct * 2;
  var crossed := exposure * 100 > tier1;
  var breached := exposure * 100 > tier1 * 2;
  var excess := if breached then exposure else if crossed then exposure - onePct else 0;
  var treatment := if breached then "whole_book" else if crossed then "excess_only" else "none";
  var flags := (if crossed then ["SCO60_GROUP2_1PCT_THRESHOLD_CROSSED", "SUPERVISOR_NOTIFICATION_REQUIRED"] else []) +
    (if breached then ["SCO60_GROUP2_LIMIT_BREACHED", "DIS55_PRECHECK_FAIL"] else []);
  var gaps := if breached then ["GROUP2_EXPOSURE_LIMIT_BREACHED"] else [];
  o := Out("", "", exposure, tier1, exposure * 100, tier1, onePct, twoPct, crossed, breached, excess, treatment, excess > 0, WEIGHT, !breached, per, gaps, flags);
}

method Refusal(x: Input) returns (code: string, text: string)
  ensures !IsAmount(x.tier1, CAP) ==> code == "REFUSED_BAD_TIER1" && text == TXT_TIER_RANGE
  ensures IsAmount(x.tier1, CAP) && x.tier1.v == 0 ==> code == "REFUSED_BAD_TIER1" && text == TXT_TIER_ZERO
  ensures IsAmount(x.tier1, CAP) && x.tier1.v % 100 != 0 ==> code == "REFUSED_BAD_TIER1" && text == TXT_TIER_STEP
  ensures TierOk(x) && (!x.positionsIsArray || |x.positions| < 1) ==> code == "REFUSED_BAD_POSITIONS" && text == TXT_POS_EMPTY
  ensures TierOk(x) && x.positionsIsArray && |x.positions| > MAX_POSITIONS ==> code == "REFUSED_BAD_POSITIONS" && text == TXT_POS_CAP
  ensures TierOk(x) && ListOk(x) && !AllEntriesOk(x.positions) ==> code == "REFUSED_BAD_POSITION_ENTRY"
  ensures TierOk(x) && ListOk(x) && FirstBad(x.positions) < |x.positions| ==> text == EntryText(x.positions[FirstBad(x.positions)])
  ensures TierOk(x) && ListOk(x) && AllEntriesOk(x.positions) && Measured(x) > CAP ==> code == "REFUSED_OVERFLOW_CAP" && text == TXT_OVERFLOW
  ensures |code| < 1 <==> Accepted(x)
{
  FirstBadFacts(x.positions);
  if !IsAmount(x.tier1, CAP) {
    return "REFUSED_BAD_TIER1", TXT_TIER_RANGE;
  }
  if x.tier1.v == 0 {
    return "REFUSED_BAD_TIER1", TXT_TIER_ZERO;
  }
  if x.tier1.v % 100 != 0 {
    return "REFUSED_BAD_TIER1", TXT_TIER_STEP;
  }
  if !x.positionsIsArray || |x.positions| == 0 {
    return "REFUSED_BAD_POSITIONS", TXT_POS_EMPTY;
  }
  if |x.positions| > MAX_POSITIONS {
    return "REFUSED_BAD_POSITIONS", TXT_POS_CAP;
  }
  var bad := FirstBad(x.positions);
  if bad < |x.positions| {
    return "REFUSED_BAD_POSITION_ENTRY", EntryText(x.positions[bad]);
  }
  if Total(Count(Merge(x.positions))) > CAP {
    return "REFUSED_OVERFLOW_CAP", TXT_OVERFLOW;
  }
  return "", "";
}

lemma PerFacts(ps: seq<PosIn>)
  ensures var per := Count(Merge(ps)); forall i, j {:trigger per[i], per[j]} :: 0 <= i < j < |per| ==> per[i].name != per[j].name
  ensures var per := Count(Merge(ps)); forall i {:trigger per[i]} :: 0 <= i < |per| ==> per[i].long == SumLong(ps, per[i].name) && per[i].short == SumShort(ps, per[i].name) && per[i].holding == FirstType(ps, per[i].name) && HasName(ps, per[i].name)
  ensures var per := Count(Merge(ps)); forall k {:trigger ps[k]} :: 0 <= k < |ps| ==> exists i :: 0 <= i < |per| && per[i].name == ps[k].name
{
  MergeFacts(ps);
  var a := Merge(ps);
  var per := Count(a);
  assert |per| == |a|;
  assert forall i :: 0 <= i < |a| ==> per[i].name == a[i].name && per[i].long == a[i].long && per[i].short == a[i].short && per[i].holding == a[i].holding;
  forall k | 0 <= k < |ps|
    ensures exists i :: 0 <= i < |per| && per[i].name == ps[k].name
  {
    assert HasAsset(a, ps[k].name);
    var i :| 0 <= i < |a| && a[i].name == ps[k].name;
    assert per[i].name == ps[k].name;
  }
}

method TwinComputeFull(x: Input) returns (o: Out)
{
  o := TwinCompute(x);
}

method AssertSpec(x: Input) returns (o: Out)
{
  o := TwinCompute(x);
  assert !IsAmount(x.tier1, CAP) ==> o.code == "REFUSED_BAD_TIER1" && o.text == TXT_TIER_RANGE;
  assert IsAmount(x.tier1, CAP) && x.tier1.v == 0 ==> o.code == "REFUSED_BAD_TIER1" && o.text == TXT_TIER_ZERO;
  assert IsAmount(x.tier1, CAP) && x.tier1.v % 100 != 0 ==> o.code == "REFUSED_BAD_TIER1" && o.text == TXT_TIER_STEP;
  assert TierOk(x) && (!x.positionsIsArray || |x.positions| < 1) ==> o.code == "REFUSED_BAD_POSITIONS" && o.text == TXT_POS_EMPTY;
  assert TierOk(x) && x.positionsIsArray && |x.positions| > MAX_POSITIONS ==> o.code == "REFUSED_BAD_POSITIONS" && o.text == TXT_POS_CAP;
  assert TierOk(x) && ListOk(x) && !AllEntriesOk(x.positions) ==> o.code == "REFUSED_BAD_POSITION_ENTRY";
  assert TierOk(x) && ListOk(x) && FirstBad(x.positions) < |x.positions| ==> o.text == EntryText(x.positions[FirstBad(x.positions)]);
  assert TierOk(x) && ListOk(x) && AllEntriesOk(x.positions) && Measured(x) > CAP ==> o.code == "REFUSED_OVERFLOW_CAP" && o.text == TXT_OVERFLOW;
  assert |o.code| < 1 <==> Accepted(x);
  assert |o.code| > 0 ==> |o.perAsset| < 1 && |o.gaps| < 1 && |o.warnings| < 1 && !o.crossed && !o.breached;
  assert |o.code| < 1 ==> o.tier1 == x.tier1.v;
  assert |o.code| < 1 ==> o.exposure == Total(o.perAsset);
  assert |o.code| < 1 ==> o.exposure <= 1000000000000;
  assert |o.code| < 1 ==> o.onePct * 100 == o.tier1;
  assert |o.code| < 1 ==> o.twoPct * 100 == 2 * o.tier1;
  assert |o.code| < 1 ==> o.pctNum == o.exposure * 100 && o.pctDen == o.tier1;
  assert |o.code| < 1 ==> (o.crossed <==> o.exposure * 100 > o.tier1);
  assert |o.code| < 1 ==> (o.breached <==> o.exposure * 100 > 2 * o.tier1);
  assert |o.code| < 1 && o.breached ==> o.crossed;
  assert |o.code| < 1 && o.breached ==> o.excess == o.exposure && o.treatment == "whole_book";
  assert |o.code| < 1 && o.crossed && !o.breached ==> o.excess == o.exposure - o.onePct && o.treatment == "excess_only";
  assert |o.code| < 1 && !o.crossed ==> o.excess < 1 && o.treatment == "none";
  assert |o.code| < 1 ==> (o.weightApplied <==> o.excess >= 1);
  assert o.weight == 1250;
  assert |o.code| < 1 ==> (o.precheck <==> !o.breached);
  assert |o.code| < 1 ==> (o.gaps == ["GROUP2_EXPOSURE_LIMIT_BREACHED"] <==> o.breached);
  assert |o.code| < 1 && !o.breached ==> |o.gaps| < 1;
  assert |o.code| < 1 && !o.crossed ==> |o.warnings| < 1;
  assert |o.code| < 1 && o.crossed && !o.breached ==> o.warnings == ["SCO60_GROUP2_1PCT_THRESHOLD_CROSSED", "SUPERVISOR_NOTIFICATION_REQUIRED"];
  assert |o.code| < 1 && o.breached ==> o.warnings == ["SCO60_GROUP2_1PCT_THRESHOLD_CROSSED", "SUPERVISOR_NOTIFICATION_REQUIRED", "SCO60_GROUP2_LIMIT_BREACHED", "DIS55_PRECHECK_FAIL"];
  assert |o.code| < 1 ==> forall i, j {:trigger o.perAsset[i], o.perAsset[j]} :: 0 <= i < j < |o.perAsset| ==> o.perAsset[i].name != o.perAsset[j].name;
  assert forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].long == SumLong(x.positions, o.perAsset[i].name);
  assert forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].short == SumShort(x.positions, o.perAsset[i].name);
  assert forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].holding == FirstType(x.positions, o.perAsset[i].name);
  assert forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> HasName(x.positions, o.perAsset[i].name);
  assert forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].counted >= o.perAsset[i].long && o.perAsset[i].counted >= o.perAsset[i].short;
  assert forall i {:trigger o.perAsset[i]} :: 0 <= i < |o.perAsset| ==> o.perAsset[i].counted == o.perAsset[i].long || o.perAsset[i].counted == o.perAsset[i].short;
  assert |o.code| < 1 ==> forall k {:trigger x.positions[k]} :: 0 <= k < |x.positions| ==> exists i :: 0 <= i < |o.perAsset| && o.perAsset[i].name == x.positions[k].name;
}

// ---- witnesses from fixture vectors ----

function Pos(n: string, long: int, short: int): PosIn {
  PosIn(true, true, n, true, true, "direct_cash", Slot(true, long), Slot(true, short))
}

lemma WitnessLegsMergeBeforeHigherOf()
  ensures Merge([Pos("btc", 6, 9), Pos("btc", 3, 0)]) == [Asset("btc", "direct_cash", 9, 9)]
{
  var ps := [Pos("btc", 6, 9), Pos("btc", 3, 0)];
  assert ps[..1] == [Pos("btc", 6, 9)];
  assert ps[..1][..0] == [];
  assert Merge(ps[..1]) == [Asset("btc", "direct_cash", 6, 9)];
}

lemma WitnessHigherOfNotNetted()
  ensures Count([Asset("eth", "direct_cash", 6, 9)]) == [Counted("eth", "direct_cash", 6, 9, 9)]
{
}

// Constant scope statement carried in every result.
const SCOPE_NOTE: seq<char> := "Book-level Group 2 exposure-limit assessment. Legs are aggregated per cryptoasset and each asset is counted at the higher of its absolute long and short totals, never a netted figure; legs must already be delta-adjusted for derivatives. The caller owns the completeness of the book: every direct holding (cash and derivatives) and indirect holding (funds, ETF/ETN or similar) must be supplied as a position. Tier 1 capital is caller-supplied and must be a multiple of 100 minor units so the 1% and 2% thresholds and the excess amount are exact integers. The 1250% weight shown is the treatment of the excess (or, above the 2% hard limit, of the whole aggregate); the remainder keeps its own per-asset treatment, which this node does not classify. National implementation of the underlying standard varies; no adoption status is asserted."
