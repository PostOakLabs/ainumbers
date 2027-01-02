// Target: art-486-cscf-control-applicability
//
// Model of compute(pp) over exact values. Counts/coverage are ints/reals; strings
// are seq<char>. Control matrix is policy-supplied input; kernel sorts by
// control_number lexicographically before processing. No float types.
// Round-to-cents equivalent used as roundPct = floor(v*100+1/2)/100 over real.

function {:opaque} roundPct(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundPctNonneg(x: real)
  requires x >= 0.0
  ensures roundPct(x) >= 0.0
{
  reveal roundPct();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

datatype Control = Control(control_number: seq<char>, tier: seq<char>, applicable: bool, evidence_ref: seq<char>, has_evidence_ref: bool)
datatype Status = Status(not_applicable: bool, na_reason: seq<char>, has_na_reason: bool, implemented: bool, evidence_provided: bool)
datatype Evidence = Evidence(control_number: seq<char>, tier: seq<char>, evidence_ref: seq<char>, has_evidence_ref: bool, evidence_provided: bool)
datatype Gap = Gap(control_number: seq<char>, tier: seq<char>, evidence_ref: seq<char>, has_evidence_ref: bool)
datatype NA = NA(control_number: seq<char>, reason: seq<char>)

datatype Out = Out(
  applicable_mandatory_count: int,
  applicable_advisory_count: int,
  mandatory_coverage_pct: real,
  advisory_coverage_pct: real,
  mandatory_gap_count: int,
  overall_status: seq<char>,
  gap_list: seq<Gap>,
  evidence_index: seq<Evidence>,
  not_applicable_set: seq<NA>
)

predicate IsTier(t: seq<char>) { t == "mandatory" || t == "advisory" }

function coveragePct(implemented: int, applicable: int, na: int): real
{
  var denom := applicable - na;
  if denom > 0 then roundPct(((implemented as real) / (denom as real)) * 100.0) else 100.0
}

method TwinCompute(
  controls: seq<Control>,
  statuses: seq<Status>
) returns (o: Out)
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> IsTier(controls[i].tier)
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  requires forall i :: 0 <= i < |statuses| ==> statuses[i].not_applicable ==> statuses[i].has_na_reason && |statuses[i].na_reason| > 0
  // SPEC S5
  ensures |o.evidence_index| == |o.gap_list| + |o.not_applicable_set| + CountImplemented(controls, statuses)
  // SPEC S9
  ensures o.applicable_mandatory_count == CountTotal(controls, statuses, "mandatory")
  ensures o.applicable_advisory_count == CountTotal(controls, statuses, "advisory")
  // SPEC S10
  ensures o.mandatory_coverage_pct == coveragePct(CountImplementedTier(controls, statuses, "mandatory"), CountTotal(controls, statuses, "mandatory"), CountNa(controls, statuses, "mandatory"))
  ensures o.advisory_coverage_pct == coveragePct(CountImplementedTier(controls, statuses, "advisory"), CountTotal(controls, statuses, "advisory"), CountNa(controls, statuses, "advisory"))
  // SPEC S11
  ensures o.mandatory_gap_count == CountGapTier(controls, statuses, "mandatory")
  ensures o.overall_status == (if o.mandatory_gap_count == 0 then "compliant" else "gaps_present")
  // SPEC S6/S7/S8 shape
  ensures |o.gap_list| == CountGap(controls, statuses)
  ensures |o.not_applicable_set| == CountNaAll(controls, statuses)
  ensures |o.evidence_index| == CountApplicable(controls)
  // SPEC-S S6
  ensures o.evidence_index == BuildEvs(controls, statuses, |controls|)
  // SPEC-S S7
  ensures o.not_applicable_set == BuildNas(controls, statuses, |controls|)
  // SPEC-S S8
  ensures o.gap_list == BuildGaps(controls, statuses, |controls|)
  // SPEC-S S12
  ensures |o.gap_list| + |o.not_applicable_set| + CountImplemented(controls, statuses) == CountApplicable(controls)
  // Behavioural additions
  ensures o.applicable_mandatory_count + o.applicable_advisory_count == |o.evidence_index|
  ensures EvidenceTierCount(o.evidence_index, "mandatory") == o.applicable_mandatory_count
  ensures EvidenceTierCount(o.evidence_index, "advisory") == o.applicable_advisory_count
  ensures GapTierFromSeq(o.gap_list, "mandatory") + GapTierFromSeq(o.gap_list, "advisory") == |o.gap_list|
  ensures forall k :: 0 <= k < |o.gap_list| ==> |o.gap_list[k].control_number| > 0
  ensures forall k :: 0 <= k < |o.evidence_index| ==> |o.evidence_index[k].control_number| > 0
  ensures forall k :: 0 <= k < |o.not_applicable_set| ==> |o.not_applicable_set[k].control_number| > 0
  ensures forall k :: 0 <= k < |o.not_applicable_set| ==> |o.not_applicable_set[k].reason| > 0
{
  var mt := 0; var mi := 0; var mna := 0;
  var at := 0; var ai := 0; var ana := 0;
  var gaps: seq<Gap> := [];
  var ev: seq<Evidence> := [];
  var nas: seq<NA> := [];
  var i := 0;
  while i < |controls|
    invariant 0 <= i <= |controls|
    invariant mt == CountTotalPrefix(controls, statuses, "mandatory", i)
    invariant at == CountTotalPrefix(controls, statuses, "advisory", i)
    invariant mi == CountImplementedTierPrefix(controls, statuses, "mandatory", i)
    invariant ai == CountImplementedTierPrefix(controls, statuses, "advisory", i)
    invariant mna == CountNaPrefix(controls, statuses, "mandatory", i)
    invariant ana == CountNaPrefix(controls, statuses, "advisory", i)
    invariant |gaps| == CountGapPrefix(controls, statuses, i)
    invariant |nas| == CountNaAllPrefix(controls, statuses, i)
    invariant |ev| == CountApplicablePrefix(controls, i)
    invariant |ev| == |gaps| + |nas| + CountImplementedPrefix(controls, statuses, i)
    invariant gaps == BuildGaps(controls, statuses, i)
    invariant nas == BuildNas(controls, statuses, i)
    invariant ev == BuildEvs(controls, statuses, i)
  {
    var c := controls[i];
    var s := statuses[i];
    if c.applicable {
      ev := ev + [Evidence(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref, s.evidence_provided)];
      if s.not_applicable {
        nas := nas + [NA(c.control_number, s.na_reason)];
        if c.tier == "mandatory" { mt := mt + 1; mna := mna + 1; } else { at := at + 1; ana := ana + 1; }
      } else {
        if c.tier == "mandatory" { mt := mt + 1; } else { at := at + 1; }
        if s.implemented {
          if c.tier == "mandatory" { mi := mi + 1; } else { ai := ai + 1; }
        } else {
          gaps := gaps + [Gap(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref)];
        }
      }
    }
    i := i + 1;
  }
  var mg := CountGapTier(controls, statuses, "mandatory");
  assert mg == CountGapTierPrefix(controls, statuses, "mandatory", |controls|);
  // bridge mandatory gap count
  mg := GapTierFromSeq(gaps, "mandatory");
  o := Out(mt, at, coveragePct(mi, mt, mna), coveragePct(ai, at, ana), mg, if mg == 0 then "compliant" else "gaps_present", gaps, ev, nas);
  CountTotalAll(controls, statuses, "mandatory");
  CountTotalAll(controls, statuses, "advisory");
  CountImplementedTierAll(controls, statuses, "mandatory");
  CountImplementedTierAll(controls, statuses, "advisory");
  CountNaAllLemma(controls, statuses, "mandatory");
  CountNaAllLemma(controls, statuses, "advisory");
  CountGapAll(controls, statuses);
  CountNaAllSet(controls, statuses);
  CountApplicableAll(controls);
  CountImplementedAll(controls, statuses);
  GapTierCountLemma(controls, statuses, "mandatory", gaps);
  TotalSplitPrefix(controls, statuses, |controls|);
  EvidenceTierCountBuildEvs(controls, statuses, "mandatory", |controls|);
  EvidenceTierCountBuildEvs(controls, statuses, "advisory", |controls|);
  BuildGapsTiers(controls, statuses, |controls|);
  BuildGapsControlNumbers(controls, statuses, |controls|);
  BuildEvsControlNumbers(controls, statuses, |controls|);
  BuildNasControlNumbers(controls, statuses, |controls|);
  BuildNasReasons(controls, statuses, |controls|);
  assert forall k :: 0 <= k < |gaps| ==> IsTier(gaps[k].tier);
  GapTierSum(gaps);
}

function CountApplicablePrefix(controls: seq<Control>, n: int): int
  requires 0 <= n <= |controls|
{ if n == 0 then 0 else CountApplicablePrefix(controls, n - 1) + (if controls[n-1].applicable then 1 else 0) }
function CountApplicable(controls: seq<Control>): int { CountApplicablePrefix(controls, |controls|) }

function CountTotalPrefix(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountTotalPrefix(controls, statuses, tier, n - 1) + (if controls[n-1].applicable && controls[n-1].tier == tier then 1 else 0) }
function CountTotal(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>): int
  requires |controls| == |statuses|
{ CountTotalPrefix(controls, statuses, tier, |controls|) }

function CountNaPrefix(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountNaPrefix(controls, statuses, tier, n - 1) + (if controls[n-1].applicable && controls[n-1].tier == tier && statuses[n-1].not_applicable then 1 else 0) }
function CountNa(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>): int
  requires |controls| == |statuses|
{ CountNaPrefix(controls, statuses, tier, |controls|) }

function CountImplementedTierPrefix(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountImplementedTierPrefix(controls, statuses, tier, n - 1) + (if controls[n-1].applicable && controls[n-1].tier == tier && !statuses[n-1].not_applicable && statuses[n-1].implemented then 1 else 0) }
function CountImplementedTier(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>): int
  requires |controls| == |statuses|
{ CountImplementedTierPrefix(controls, statuses, tier, |controls|) }

function CountImplementedPrefix(controls: seq<Control>, statuses: seq<Status>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountImplementedPrefix(controls, statuses, n - 1) + (if controls[n-1].applicable && !statuses[n-1].not_applicable && statuses[n-1].implemented then 1 else 0) }
function CountImplemented(controls: seq<Control>, statuses: seq<Status>): int
  requires |controls| == |statuses|
{ CountImplementedPrefix(controls, statuses, |controls|) }

function CountGapPrefix(controls: seq<Control>, statuses: seq<Status>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountGapPrefix(controls, statuses, n - 1) + (if controls[n-1].applicable && !statuses[n-1].not_applicable && !statuses[n-1].implemented then 1 else 0) }
function CountGap(controls: seq<Control>, statuses: seq<Status>): int
  requires |controls| == |statuses|
{ CountGapPrefix(controls, statuses, |controls|) }

function CountGapTierPrefix(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountGapTierPrefix(controls, statuses, tier, n - 1) + (if controls[n-1].applicable && controls[n-1].tier == tier && !statuses[n-1].not_applicable && !statuses[n-1].implemented then 1 else 0) }
function CountGapTier(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>): int
  requires |controls| == |statuses|
{ CountGapTierPrefix(controls, statuses, tier, |controls|) }

function CountNaAllPrefix(controls: seq<Control>, statuses: seq<Status>, n: int): int
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{ if n == 0 then 0 else CountNaAllPrefix(controls, statuses, n - 1) + (if controls[n-1].applicable && statuses[n-1].not_applicable then 1 else 0) }
function CountNaAll(controls: seq<Control>, statuses: seq<Status>): int
  requires |controls| == |statuses|
{ CountNaAllPrefix(controls, statuses, |controls|) }

function GapTierFromSeq(gaps: seq<Gap>, tier: seq<char>): int
{ if |gaps| == 0 then 0 else GapTierFromSeq(gaps[..|gaps|-1], tier) + (if gaps[|gaps|-1].tier == tier then 1 else 0) }
function EvidenceTierCount(evs: seq<Evidence>, tier: seq<char>): int
{ if |evs| == 0 then 0 else EvidenceTierCount(evs[..|evs|-1], tier) + (if evs[|evs|-1].tier == tier then 1 else 0) }

lemma CountTotalAll(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>)
  requires |controls| == |statuses|
  ensures CountTotal(controls, statuses, tier) == CountTotalPrefix(controls, statuses, tier, |controls|)
{}
lemma CountImplementedTierAll(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>)
  requires |controls| == |statuses|
  ensures CountImplementedTier(controls, statuses, tier) == CountImplementedTierPrefix(controls, statuses, tier, |controls|)
{}
lemma CountNaAllLemma(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>)
  requires |controls| == |statuses|
  ensures CountNa(controls, statuses, tier) == CountNaPrefix(controls, statuses, tier, |controls|)
{}
lemma CountGapAll(controls: seq<Control>, statuses: seq<Status>)
  requires |controls| == |statuses|
  ensures CountGap(controls, statuses) == CountGapPrefix(controls, statuses, |controls|)
{}
lemma CountNaAllSet(controls: seq<Control>, statuses: seq<Status>)
  requires |controls| == |statuses|
  ensures CountNaAll(controls, statuses) == CountNaAllPrefix(controls, statuses, |controls|)
{}
lemma CountApplicableAll(controls: seq<Control>)
  ensures CountApplicable(controls) == CountApplicablePrefix(controls, |controls|)
{}
lemma CountImplementedAll(controls: seq<Control>, statuses: seq<Status>)
  requires |controls| == |statuses|
  ensures CountImplemented(controls, statuses) == CountImplementedPrefix(controls, statuses, |controls|)
{}

lemma GapTierCountLemma(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, gaps: seq<Gap>)
  requires |controls| == |statuses|
  requires |gaps| == CountGapPrefix(controls, statuses, |controls|)
  requires gaps == BuildGaps(controls, statuses, |controls|)
  ensures GapTierFromSeq(gaps, tier) == CountGapTier(controls, statuses, tier)
{
  GapTierCountPrefixLemma(controls, statuses, tier, |controls|);
}

function BuildGaps(controls: seq<Control>, statuses: seq<Status>, n: int): seq<Gap>
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{
  if n == 0 then []
  else BuildGaps(controls, statuses, n - 1) + (if controls[n-1].applicable && !statuses[n-1].not_applicable && !statuses[n-1].implemented then [Gap(controls[n-1].control_number, controls[n-1].tier, controls[n-1].evidence_ref, controls[n-1].has_evidence_ref)] else [])
}

function BuildNas(controls: seq<Control>, statuses: seq<Status>, n: int): seq<NA>
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{
  if n == 0 then []
  else BuildNas(controls, statuses, n - 1) + (if controls[n-1].applicable && statuses[n-1].not_applicable then [NA(controls[n-1].control_number, statuses[n-1].na_reason)] else [])
}

function BuildEvs(controls: seq<Control>, statuses: seq<Status>, n: int): seq<Evidence>
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
{
  if n == 0 then []
  else BuildEvs(controls, statuses, n - 1) + (if controls[n-1].applicable then [Evidence(controls[n-1].control_number, controls[n-1].tier, controls[n-1].evidence_ref, controls[n-1].has_evidence_ref, statuses[n-1].evidence_provided)] else [])
}

lemma GapTierCountPrefixLemma(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  ensures GapTierFromSeq(BuildGaps(controls, statuses, n), tier) == CountGapTierPrefix(controls, statuses, tier, n)
{
  if n == 0 {
  } else {
    GapTierCountPrefixLemma(controls, statuses, tier, n - 1);
    var gs := BuildGaps(controls, statuses, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    if c.applicable && !s.not_applicable && !s.implemented {
      var g := Gap(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref);
      assert BuildGaps(controls, statuses, n) == gs + [g];
      assert GapTierFromSeq(gs + [g], tier) == GapTierFromSeq(gs, tier) + (if g.tier == tier then 1 else 0);
    } else {
      assert BuildGaps(controls, statuses, n) == gs;
    }
  }
}

// Make loop maintain build-gap equality by strengthening invariant through a lemma-assisted assertion style in code;
// simpler to recompute mg from gaps in code and prove equivalence to spec function via BuildGaps equality.
lemma BuildGapsEq(controls: seq<Control>, statuses: seq<Status>, n: int, gaps: seq<Gap>)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires |gaps| == CountGapPrefix(controls, statuses, n)
  requires gaps == BuildGaps(controls, statuses, n)
  ensures GapTierFromSeq(gaps, "mandatory") == CountGapTierPrefix(controls, statuses, "mandatory", n)
{
  GapTierCountPrefixLemma(controls, statuses, "mandatory", n);
}

lemma EvidenceTierCountAppend(xs: seq<Evidence>, e: Evidence, tier: seq<char>)
  ensures EvidenceTierCount(xs + [e], tier) == EvidenceTierCount(xs, tier) + (if e.tier == tier then 1 else 0)
{
  assert (xs + [e])[..|xs + [e]| - 1] == xs;
  assert (xs + [e])[|xs + [e]| - 1] == e;
}

lemma EvidenceTierCountBuildEvs(controls: seq<Control>, statuses: seq<Status>, tier: seq<char>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  ensures EvidenceTierCount(BuildEvs(controls, statuses, n), tier) == CountTotalPrefix(controls, statuses, tier, n)
{
  if n > 0 {
    EvidenceTierCountBuildEvs(controls, statuses, tier, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    var prev := BuildEvs(controls, statuses, n - 1);
    if c.applicable {
      var e := Evidence(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref, s.evidence_provided);
      assert BuildEvs(controls, statuses, n) == prev + [e];
      EvidenceTierCountAppend(prev, e, tier);
      assert e.tier == c.tier;
    } else {
      assert BuildEvs(controls, statuses, n) == prev;
    }
  }
}

lemma TotalSplitPrefix(controls: seq<Control>, statuses: seq<Status>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> IsTier(controls[i].tier)
  ensures CountTotalPrefix(controls, statuses, "mandatory", n) + CountTotalPrefix(controls, statuses, "advisory", n) == CountApplicablePrefix(controls, n)
{
  if n > 0 {
    TotalSplitPrefix(controls, statuses, n - 1);
    var c := controls[n-1];
    assert IsTier(c.tier);
    if c.applicable {
      if c.tier == "mandatory" {
        assert CountTotalPrefix(controls, statuses, "mandatory", n) == CountTotalPrefix(controls, statuses, "mandatory", n - 1) + 1;
        assert CountTotalPrefix(controls, statuses, "advisory", n) == CountTotalPrefix(controls, statuses, "advisory", n - 1);
        assert CountApplicablePrefix(controls, n) == CountApplicablePrefix(controls, n - 1) + 1;
      } else {
        assert c.tier == "advisory";
        assert CountTotalPrefix(controls, statuses, "mandatory", n) == CountTotalPrefix(controls, statuses, "mandatory", n - 1);
        assert CountTotalPrefix(controls, statuses, "advisory", n) == CountTotalPrefix(controls, statuses, "advisory", n - 1) + 1;
        assert CountApplicablePrefix(controls, n) == CountApplicablePrefix(controls, n - 1) + 1;
      }
    } else {
      assert CountTotalPrefix(controls, statuses, "mandatory", n) == CountTotalPrefix(controls, statuses, "mandatory", n - 1);
      assert CountTotalPrefix(controls, statuses, "advisory", n) == CountTotalPrefix(controls, statuses, "advisory", n - 1);
      assert CountApplicablePrefix(controls, n) == CountApplicablePrefix(controls, n - 1);
    }
  }
}

lemma GapTierFromSeqAppend(xs: seq<Gap>, g: Gap, tier: seq<char>)
  ensures GapTierFromSeq(xs + [g], tier) == GapTierFromSeq(xs, tier) + (if g.tier == tier then 1 else 0)
{
  assert (xs + [g])[..|xs + [g]| - 1] == xs;
  assert (xs + [g])[|xs + [g]| - 1] == g;
}

lemma GapTierSum(gaps: seq<Gap>)
  requires forall k :: 0 <= k < |gaps| ==> IsTier(gaps[k].tier)
  ensures GapTierFromSeq(gaps, "mandatory") + GapTierFromSeq(gaps, "advisory") == |gaps|
{
  if |gaps| > 0 {
    var init := gaps[..|gaps|-1];
    var g := gaps[|gaps|-1];
    assert gaps == init + [g];
    assert forall k :: 0 <= k < |init| ==> IsTier(init[k].tier);
    GapTierSum(init);
    GapTierFromSeqAppend(init, g, "mandatory");
    GapTierFromSeqAppend(init, g, "advisory");
    assert IsTier(g.tier);
    assert (if g.tier == "mandatory" then 1 else 0) + (if g.tier == "advisory" then 1 else 0) == 1;
  }
}

lemma BuildGapsTiers(controls: seq<Control>, statuses: seq<Status>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> IsTier(controls[i].tier)
  ensures forall k :: 0 <= k < |BuildGaps(controls, statuses, n)| ==> IsTier(BuildGaps(controls, statuses, n)[k].tier)
{
  if n > 0 {
    BuildGapsTiers(controls, statuses, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    var prev := BuildGaps(controls, statuses, n - 1);
    if c.applicable && !s.not_applicable && !s.implemented {
      var g := Gap(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref);
      assert BuildGaps(controls, statuses, n) == prev + [g];
      assert g.tier == c.tier;
      assert IsTier(g.tier);
    } else {
      assert BuildGaps(controls, statuses, n) == prev;
    }
  }
}

lemma BuildGapsControlNumbers(controls: seq<Control>, statuses: seq<Status>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  ensures forall k :: 0 <= k < |BuildGaps(controls, statuses, n)| ==> |BuildGaps(controls, statuses, n)[k].control_number| > 0
{
  if n > 0 {
    BuildGapsControlNumbers(controls, statuses, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    var prev := BuildGaps(controls, statuses, n - 1);
    if c.applicable && !s.not_applicable && !s.implemented {
      var g := Gap(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref);
      assert BuildGaps(controls, statuses, n) == prev + [g];
      assert g.control_number == c.control_number;
    } else {
      assert BuildGaps(controls, statuses, n) == prev;
    }
  }
}

lemma BuildEvsControlNumbers(controls: seq<Control>, statuses: seq<Status>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  ensures forall k :: 0 <= k < |BuildEvs(controls, statuses, n)| ==> |BuildEvs(controls, statuses, n)[k].control_number| > 0
{
  if n > 0 {
    BuildEvsControlNumbers(controls, statuses, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    var prev := BuildEvs(controls, statuses, n - 1);
    if c.applicable {
      var e := Evidence(c.control_number, c.tier, c.evidence_ref, c.has_evidence_ref, s.evidence_provided);
      assert BuildEvs(controls, statuses, n) == prev + [e];
      assert e.control_number == c.control_number;
    } else {
      assert BuildEvs(controls, statuses, n) == prev;
    }
  }
}

lemma BuildNasControlNumbers(controls: seq<Control>, statuses: seq<Status>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  ensures forall k :: 0 <= k < |BuildNas(controls, statuses, n)| ==> |BuildNas(controls, statuses, n)[k].control_number| > 0
{
  if n > 0 {
    BuildNasControlNumbers(controls, statuses, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    var prev := BuildNas(controls, statuses, n - 1);
    if c.applicable && s.not_applicable {
      var na := NA(c.control_number, s.na_reason);
      assert BuildNas(controls, statuses, n) == prev + [na];
      assert na.control_number == c.control_number;
    } else {
      assert BuildNas(controls, statuses, n) == prev;
    }
  }
}

lemma BuildNasReasons(controls: seq<Control>, statuses: seq<Status>, n: int)
  requires 0 <= n <= |controls|
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |statuses| ==> statuses[i].not_applicable ==> statuses[i].has_na_reason && |statuses[i].na_reason| > 0
  ensures forall k :: 0 <= k < |BuildNas(controls, statuses, n)| ==> |BuildNas(controls, statuses, n)[k].reason| > 0
{
  if n > 0 {
    BuildNasReasons(controls, statuses, n - 1);
    var c := controls[n-1]; var s := statuses[n-1];
    var prev := BuildNas(controls, statuses, n - 1);
    if c.applicable && s.not_applicable {
      var na := NA(c.control_number, s.na_reason);
      assert BuildNas(controls, statuses, n) == prev + [na];
      assert na.reason == s.na_reason;
      assert |s.na_reason| > 0;
    } else {
      assert BuildNas(controls, statuses, n) == prev;
    }
  }
}

method AssertStrengthened(controls: seq<Control>, statuses: seq<Status>)
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> IsTier(controls[i].tier)
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  requires forall i :: 0 <= i < |statuses| ==> statuses[i].not_applicable ==> statuses[i].has_na_reason && |statuses[i].na_reason| > 0
{
  var o := TwinCompute(controls, statuses);
  // SPEC S5
  assert |o.evidence_index| == |o.gap_list| + |o.not_applicable_set| + CountImplemented(controls, statuses);
  // SPEC S9
  assert o.applicable_mandatory_count == CountTotal(controls, statuses, "mandatory");
  assert o.applicable_advisory_count == CountTotal(controls, statuses, "advisory");
  // SPEC S10
  assert o.mandatory_coverage_pct == coveragePct(CountImplementedTier(controls, statuses, "mandatory"), CountTotal(controls, statuses, "mandatory"), CountNa(controls, statuses, "mandatory"));
  assert o.advisory_coverage_pct == coveragePct(CountImplementedTier(controls, statuses, "advisory"), CountTotal(controls, statuses, "advisory"), CountNa(controls, statuses, "advisory"));
  // SPEC S11
  assert o.mandatory_gap_count == CountGapTier(controls, statuses, "mandatory");
  assert o.overall_status == (if o.mandatory_gap_count == 0 then "compliant" else "gaps_present");
  // SPEC S6/S7/S8 shape
  assert |o.gap_list| == CountGap(controls, statuses);
  assert |o.not_applicable_set| == CountNaAll(controls, statuses);
  assert |o.evidence_index| == CountApplicable(controls);
  // SPEC-S S6
  assert o.evidence_index == BuildEvs(controls, statuses, |controls|);
  // SPEC-S S7
  assert o.not_applicable_set == BuildNas(controls, statuses, |controls|);
  // SPEC-S S8
  assert o.gap_list == BuildGaps(controls, statuses, |controls|);
  // SPEC-S S12
  assert |o.gap_list| + |o.not_applicable_set| + CountImplemented(controls, statuses) == CountApplicable(controls);
}

method TwinComputeFull(
  controls: seq<Control>,
  statuses: seq<Status>
) returns (o: Out)
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> IsTier(controls[i].tier)
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  requires forall i :: 0 <= i < |statuses| ==> statuses[i].not_applicable ==> statuses[i].has_na_reason && |statuses[i].na_reason| > 0
{
  o := TwinCompute(controls, statuses);
}

method AssertSpec(controls: seq<Control>, statuses: seq<Status>)
  requires |controls| == |statuses|
  requires forall i :: 0 <= i < |controls| ==> IsTier(controls[i].tier)
  requires forall i :: 0 <= i < |controls| ==> |controls[i].control_number| > 0
  requires forall i :: 0 <= i < |statuses| ==> statuses[i].not_applicable ==> statuses[i].has_na_reason && |statuses[i].na_reason| > 0
{
  var o := TwinCompute(controls, statuses);
  // SPEC S5
  assert |o.evidence_index| == |o.gap_list| + |o.not_applicable_set| + CountImplemented(controls, statuses);
  // SPEC S9
  assert o.applicable_mandatory_count == CountTotal(controls, statuses, "mandatory");
  assert o.applicable_advisory_count == CountTotal(controls, statuses, "advisory");
  // SPEC S10
  assert o.mandatory_coverage_pct == coveragePct(CountImplementedTier(controls, statuses, "mandatory"), CountTotal(controls, statuses, "mandatory"), CountNa(controls, statuses, "mandatory"));
  assert o.advisory_coverage_pct == coveragePct(CountImplementedTier(controls, statuses, "advisory"), CountTotal(controls, statuses, "advisory"), CountNa(controls, statuses, "advisory"));
  // SPEC S11
  assert o.mandatory_gap_count == CountGapTier(controls, statuses, "mandatory");
  assert o.overall_status == (if o.mandatory_gap_count == 0 then "compliant" else "gaps_present");
  // SPEC S6/S7/S8 shape
  assert |o.gap_list| == CountGap(controls, statuses);
  assert |o.not_applicable_set| == CountNaAll(controls, statuses);
  assert |o.evidence_index| == CountApplicable(controls);
  // SPEC-S S6
  assert o.evidence_index == BuildEvs(controls, statuses, |controls|);
  // SPEC-S S7
  assert o.not_applicable_set == BuildNas(controls, statuses, |controls|);
  // SPEC-S S8
  assert o.gap_list == BuildGaps(controls, statuses, |controls|);
  // SPEC-S S12
  assert |o.gap_list| + |o.not_applicable_set| + CountImplemented(controls, statuses) == CountApplicable(controls);
  // Behavioural additions
  assert o.applicable_mandatory_count + o.applicable_advisory_count == |o.evidence_index|;
  assert EvidenceTierCount(o.evidence_index, "mandatory") == o.applicable_mandatory_count;
  assert EvidenceTierCount(o.evidence_index, "advisory") == o.applicable_advisory_count;
  assert GapTierFromSeq(o.gap_list, "mandatory") + GapTierFromSeq(o.gap_list, "advisory") == |o.gap_list|;
  assert forall k :: 0 <= k < |o.gap_list| ==> |o.gap_list[k].control_number| > 0;
  assert forall k :: 0 <= k < |o.evidence_index| ==> |o.evidence_index[k].control_number| > 0;
  assert forall k :: 0 <= k < |o.not_applicable_set| ==> |o.not_applicable_set[k].control_number| > 0;
  assert forall k :: 0 <= k < |o.not_applicable_set| ==> |o.not_applicable_set[k].reason| > 0;
}
