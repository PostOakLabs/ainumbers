// Dafny model for art-689-pack-dependency-map (v1.0.0)
// Direct (depth-1) membership mapping over declared pack -> component usage lists.
// Strengthened: exact single-line inline ensures for every output field including trace and order.

datatype Pack = Pack(pack: string, uses: seq<string>)

datatype Output = Output(
  impacted: seq<string>,
  impact_count: int,
  trace: string,
  overall: string
)

function Contains(xs: seq<string>, s: string): bool
{
  exists i {:trigger xs[i]} :: 0 <= i < |xs| && xs[i] == s
}

function FilterImpacted(packs: seq<Pack>, c: string): seq<string>
{
  if |packs| == 0 then []
  else FilterImpacted(packs[..|packs|-1], c) + (if Contains(packs[|packs|-1].uses, c) then [packs[|packs|-1].pack] else [])
}

function {:opaque} AllDistinct(xs: seq<string>): bool
{
  forall i, j :: 0 <= i < j < |xs| ==> xs[i] != xs[j]
}

function {:opaque} ValidPacks(packs: seq<Pack>): bool
{
  |packs| > 0 &&
  (forall i {:trigger packs[i]} :: 0 <= i < |packs| ==> |packs[i].pack| > 0 && AllDistinct(packs[i].uses)) &&
  (forall i, j :: 0 <= i < j < |packs| ==> packs[i].pack != packs[j].pack)
}

function DigitChar(d: int): char
  requires 0 <= d < 10
{
  ('0' as int + d) as char
}

function IntToStr(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else IntToStr(n / 10) + [DigitChar(n % 10)]
}

function {:opaque} FormatTrace(changedComponent: string, count: int): string
  requires count >= 0
  ensures count == 0 ==> FormatTrace(changedComponent, count) == changedComponent + " does not appear in any declared usage list"
  ensures count == 1 ==> FormatTrace(changedComponent, count) == changedComponent + " appears in one declared usage list"
  ensures count == 2 ==> FormatTrace(changedComponent, count) == changedComponent + " appears in both declared usage lists"
  ensures count >= 3 ==> FormatTrace(changedComponent, count) == changedComponent + " appears in all " + IntToStr(count) + " declared usage lists"
{
  if count == 0 then
    changedComponent + " does not appear in any declared usage list"
  else if count == 1 then
    changedComponent + " appears in one declared usage list"
  else if count == 2 then
    changedComponent + " appears in both declared usage lists"
  else
    changedComponent + " appears in all " + IntToStr(count) + " declared usage lists"
}

method TwinCompute(packs: seq<Pack>, changedComponent: string) returns (o: Output)
  requires ValidPacks(packs)
  requires |changedComponent| > 0
  ensures o.impact_count == |o.impacted|
  ensures o.overall == (if o.impact_count > 0 then "IMPACT_MAPPED" else "NO_IMPACT")
  ensures forall p :: p in o.impacted ==> (exists i {:trigger packs[i]} :: 0 <= i < |packs| && packs[i].pack == p && Contains(packs[i].uses, changedComponent))
  ensures forall i {:trigger packs[i]} :: 0 <= i < |packs| && Contains(packs[i].uses, changedComponent) ==> packs[i].pack in o.impacted
  ensures forall i, j :: 0 <= i < j < |o.impacted| ==> o.impacted[i] != o.impacted[j]
  ensures o.impacted == FilterImpacted(packs, changedComponent)
  ensures o.trace == (if o.impact_count == 0 then changedComponent + " does not appear in any declared usage list" else if o.impact_count == 1 then changedComponent + " appears in one declared usage list" else if o.impact_count == 2 then changedComponent + " appears in both declared usage lists" else changedComponent + " appears in all " + IntToStr(o.impact_count) + " declared usage lists")
{
  reveal ValidPacks();
  reveal AllDistinct();

  var impacted: seq<string> := [];
  var i := 0;
  while i < |packs|
    invariant 0 <= i <= |packs|
    invariant |impacted| <= i
    invariant impacted == FilterImpacted(packs[..i], changedComponent)
    invariant forall p :: p in impacted ==> (exists k {:trigger packs[k]} :: 0 <= k < i && packs[k].pack == p && Contains(packs[k].uses, changedComponent))
    invariant forall k {:trigger packs[k]} :: 0 <= k < i && Contains(packs[k].uses, changedComponent) ==> packs[k].pack in impacted
    invariant forall a, b :: 0 <= a < b < |impacted| ==> impacted[a] != impacted[b]
  {
    assert packs[..i + 1][..i] == packs[..i];
    if Contains(packs[i].uses, changedComponent) {
      assert forall q :: q in impacted ==> q != packs[i].pack;
      impacted := impacted + [packs[i].pack];
    }
    i := i + 1;
  }
  assert packs[..|packs|] == packs;

  var impactCount := |impacted|;
  var trace := FormatTrace(changedComponent, impactCount);
  var overall := if impactCount > 0 then "IMPACT_MAPPED" else "NO_IMPACT";

  o := Output(impacted, impactCount, trace, overall);
}

method TwinComputeFull(packs: seq<Pack>, changedComponent: string) returns (o: Output)
  requires ValidPacks(packs)
  requires |changedComponent| > 0
{
  o := TwinCompute(packs, changedComponent);
}

lemma WitnessFormatTraceAllBranches()
  ensures FormatTrace("kern-weather", 0) == "kern-weather does not appear in any declared usage list"
  ensures FormatTrace("kern-ledger", 1) == "kern-ledger appears in one declared usage list"
  ensures FormatTrace("kern-date", 2) == "kern-date appears in both declared usage lists"
  ensures FormatTrace("kern-x", 3) == "kern-x appears in all 3 declared usage lists"
{
  assert "kern-weather" + " does not appear in any declared usage list" == "kern-weather does not appear in any declared usage list";
  assert "kern-ledger" + " appears in one declared usage list" == "kern-ledger appears in one declared usage list";
  assert "kern-date" + " appears in both declared usage lists" == "kern-date appears in both declared usage lists";
  assert "kern-x" + " appears in all " + IntToStr(3) + " declared usage lists" == "kern-x appears in all 3 declared usage lists";
}

lemma WitnessIntToStrMultiDigit()
  ensures IntToStr(0) == "0"
  ensures IntToStr(3) == "3"
  ensures IntToStr(12) == "12"
{
}

method AssertSpec()
{
  var packs := [
    Pack("exam-readiness", ["kern-roll", "kern-date"]),
    Pack("close-center", ["kern-date"])
  ];
  assert ValidPacks(packs) by {
    reveal ValidPacks();
    reveal AllDistinct();
  }
  assert packs[0].uses[1] == "kern-date";
  assert packs[1].uses[0] == "kern-date";
  var oHit := TwinCompute(packs, "kern-date");
  assert oHit.impact_count == |oHit.impacted|;
  assert oHit.overall == "IMPACT_MAPPED";
  assert "exam-readiness" in oHit.impacted && "close-center" in oHit.impacted;

  assert !Contains(packs[0].uses, "kern-weather") && !Contains(packs[1].uses, "kern-weather");
  var oMiss := TwinCompute(packs, "kern-weather");
  if |oMiss.impacted| > 0 {
    assert oMiss.impacted[0] in oMiss.impacted;
    assert false;
  }
  assert oMiss.impact_count == 0;
  assert oMiss.overall == "NO_IMPACT";
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(packs: seq<Pack>, changedComponent: string)
  requires ValidPacks(packs)
  requires |changedComponent| > 0
{
  var o := TwinCompute(packs, changedComponent);
  assert o.impact_count == |o.impacted|;
  assert o.overall == (if o.impact_count > 0 then "IMPACT_MAPPED" else "NO_IMPACT");
  assert forall p :: p in o.impacted ==> (exists i {:trigger packs[i]} :: 0 <= i < |packs| && packs[i].pack == p && Contains(packs[i].uses, changedComponent));
  assert forall i {:trigger packs[i]} :: 0 <= i < |packs| && Contains(packs[i].uses, changedComponent) ==> packs[i].pack in o.impacted;
  assert forall i, j :: 0 <= i < j < |o.impacted| ==> o.impacted[i] != o.impacted[j];
  assert o.impacted == FilterImpacted(packs, changedComponent);
  assert o.trace == (if o.impact_count == 0 then changedComponent + " does not appear in any declared usage list" else if o.impact_count == 1 then changedComponent + " appears in one declared usage list" else if o.impact_count == 2 then changedComponent + " appears in both declared usage lists" else changedComponent + " appears in all " + IntToStr(o.impact_count) + " declared usage lists");
}
