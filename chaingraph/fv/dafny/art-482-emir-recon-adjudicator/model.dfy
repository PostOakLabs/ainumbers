// Target: art-482-emir-recon-adjudicator
// Dafny model. Model of compute(pp)'s decision layer over exact ints
// and exact strings. The driver resolves the policy field/tolerance table and
// emits per-trade no_firm / has_break / tr_status / break_count inputs.
// Dafny decides the verdict, TR disagreement and aggregate counts.
// NO float types anywhere.

datatype OptStr = NoStr | Str(s: seq<char>)

function verdictFor(noFirm: bool, hasBreak: bool): seq<char>
{
  if noFirm then "UNMATCHED" else (if hasBreak then "DISPUTED" else "MATCHED")
}

function verdictsOf(nf: seq<bool>, hb: seq<bool>): seq<seq<char>>
  requires |nf| == |hb|
  decreases |nf|
{
  if |nf| == 0 then [] else [verdictFor(nf[0], hb[0])] + verdictsOf(nf[1..], hb[1..])
}

function disagreesOf(vs: seq<seq<char>>, ts: seq<seq<char>>): seq<bool>
  requires |vs| == |ts|
  decreases |vs|
{
  if |vs| == 0 then [] else [(vs[0] != ts[0])] + disagreesOf(vs[1..], ts[1..])
}

function countStatus(ts: seq<seq<char>>, target: seq<char>): int
  decreases |ts|
{
  if |ts| == 0 then 0
  else (if ts[0] == target then 1 else 0) + countStatus(ts[1..], target)
}

function countTrue(bs: seq<bool>): int
  decreases |bs|
{
  if |bs| == 0 then 0 else (if bs[0] then 1 else 0) + countTrue(bs[1..])
}

function sumSeq(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else s[0] + sumSeq(s[1..])
}

function optFrom(present: bool, s: seq<char>): OptStr
{
  if present then Str(s) else NoStr
}

function versionOrUnversioned(present: bool, s: seq<char>): seq<char>
{
  if present then s else "UNVERSIONED"
}

lemma LenVerdicts(nf: seq<bool>, hb: seq<bool>)
  requires |nf| == |hb|
  ensures |verdictsOf(nf, hb)| == |nf|
  decreases |nf|
{
  if |nf| > 0 { LenVerdicts(nf[1..], hb[1..]); }
}

datatype Out = Out(
  as_of_date: OptStr,
  table_version: seq<char>,
  trade_count: int,
  tr_matched_count: int,
  tr_disputed_count: int,
  disagree_count: int,
  break_count: int,
  verdicts: seq<seq<char>>,
  disagrees: seq<bool>
)

lemma VerdictExamples()
  ensures verdictFor(true, false) == "UNMATCHED"
  ensures verdictFor(false, true) == "DISPUTED"
  ensures verdictFor(false, false) == "MATCHED"
  ensures versionOrUnversioned(false, "") == "UNVERSIONED"
  ensures versionOrUnversioned(true, "V1") == "V1"
  ensures optFrom(false, "") == NoStr
  ensures countStatus(["MATCHED", "DISPUTED", "OTHER"], "MATCHED") == 1
  ensures countTrue([true, false, true]) == 2
  ensures disagreesOf(["MATCHED", "DISPUTED"], ["MATCHED", "MATCHED"]) == [false, true]
{
}

method TwinCompute(
  no_firm: seq<bool>, has_break: seq<bool>, tr_status: seq<seq<char>>,
  break_counts: seq<int>,
  as_of_present: bool, as_of_in: seq<char>,
  table_present: bool, table_in: seq<char>
) returns (o: Out)
  requires |no_firm| == |has_break| && |no_firm| == |tr_status| && |no_firm| == |break_counts|
  // SPEC S1
  ensures o.verdicts == verdictsOf(no_firm, has_break)
  ensures |o.verdicts| == |tr_status|
  // SPEC S2
  ensures o.disagrees == disagreesOf(o.verdicts, tr_status)
  // SPEC S3
  ensures o.trade_count == |no_firm|
  // SPEC S4
  ensures o.tr_matched_count == countStatus(tr_status, "MATCHED")
  // SPEC S5
  ensures o.tr_disputed_count == countStatus(tr_status, "DISPUTED")
  // SPEC S6
  ensures o.disagree_count == countTrue(o.disagrees)
  // SPEC S7
  ensures o.break_count == sumSeq(break_counts)
  // SPEC S8
  ensures o.as_of_date == optFrom(as_of_present, as_of_in)
  // SPEC S9
  ensures o.table_version == versionOrUnversioned(table_present, table_in)
  // CANDIDATE S10
  ensures o.trade_count == |o.verdicts|
{
  var vs := verdictsOf(no_firm, has_break);
  LenVerdicts(no_firm, has_break);
  var ds := disagreesOf(vs, tr_status);
  o := Out(optFrom(as_of_present, as_of_in), versionOrUnversioned(table_present, table_in), |no_firm|,
           countStatus(tr_status, "MATCHED"), countStatus(tr_status, "DISPUTED"),
           countTrue(ds), sumSeq(break_counts), vs, ds);
}

method AssertSpec()
{
  var nf := [false, false];
  var hb := [false, true];
  var ts := ["MATCHED", "MATCHED"];
  var bc := [0, 1];
  var o := TwinCompute(nf, hb, ts, bc, true, "2026-07-27", true, "ESMA74-PHASE2");
  assert o.verdicts == ["MATCHED", "DISPUTED"];
  assert o.trade_count == 2;
  assert o.tr_matched_count == 2;
  assert o.tr_disputed_count == 0;
  assert o.break_count == 1;
  assert o.as_of_date == Str("2026-07-27");
  assert o.table_version == "ESMA74-PHASE2";
  VerdictExamples();
}

// Contract consumer: re-derives decision-layer facts from TwinCompute's
// postconditions with general symbolic inputs. Each new ensures depends on
// at least two callee postconditions, so weakening one target line is caught.
method TwinComputeContract482(
  no_firm: seq<bool>, has_break: seq<bool>, tr_status: seq<seq<char>>,
  break_counts: seq<int>,
  as_of_present: bool, as_of_in: seq<char>,
  table_present: bool, table_in: seq<char>
) returns (o: Out)
  requires |no_firm| == |has_break| && |no_firm| == |tr_status| && |no_firm| == |break_counts|
  // SPEC S11
  ensures o.verdicts == verdictsOf(no_firm, has_break) && o.trade_count == |no_firm|
  // SPEC S14
  ensures |o.verdicts| == |tr_status|
  // SPEC S12
  ensures o.disagrees == disagreesOf(o.verdicts, tr_status) && o.disagree_count == countTrue(o.disagrees)
  // SPEC S13
  ensures o.trade_count == |o.verdicts| && |o.verdicts| == |tr_status|
{
  o := TwinCompute(no_firm, has_break, tr_status, break_counts, as_of_present, as_of_in, table_present, table_in);
  LenVerdicts(no_firm, has_break);
  assert |o.verdicts| == |no_firm|;
  assert |o.verdicts| == |tr_status|;
}
