// art-103-mar-crypto-surveillance-readiness — strengthened Dafny model from kernels-origin.
// Scores 4 MAR-crypto surveillance arrangements (0/50/100 each), exact single-line ensures.

datatype OptStr = NoneStr | SomeStr(v: string)

datatype Input = Input(
  ppaet_arrangements: OptStr,
  stor_templates: OptStr,
  insider_lists: OptStr,
  manipulation_detection: OptStr,
  asset_scope_len: nat
)

datatype ArrangementScores = ArrangementScores(
  ppaet: int,
  stor: int,
  insider_list: int,
  manipulation: int
)

datatype Output = Output(
  surveillance_grade: string,
  composite_pct: int,
  arrangement_scores: ArrangementScores,
  ppaet_status: string,
  stor_ready: bool,
  assets_in_scope: nat,
  gaps: seq<string>,
  mar_rts_note: string,
  reference_version: string,
  note: string
)

const MAR_RTS_NOTE: string := "ESMA MAR-crypto RTS finalised 17 Dec 2024 (ESMA70-472101844-4975). Arts 86-92 MiCA Reg. (EU) 2023/1114."
const REF_VERSION: string := "2026-06"
const NOTE: string := "Assessed on synthetic order/trade configuration only. No real transaction data. Decision-support draft."

function {:opaque} ScoreArrangement(val: string, readyVal: string, partialVal: string): int
  ensures ScoreArrangement(val, readyVal, partialVal) == (if val == readyVal then 100 else if val == partialVal then 50 else 0)
{
  if val == readyVal then 100
  else if val == partialVal then 50
  else 0
}

function {:opaque} RoundDiv4(sum: int): int
  requires sum >= 0
  ensures RoundDiv4(sum) == (sum + 2) / 4
{
  (sum + 2) / 4
}

function {:opaque} GradeForPct(pct: int): string
  ensures GradeForPct(pct) == (if pct >= 88 then "A" else if pct >= 72 then "B" else if pct >= 56 then "C" else if pct >= 40 then "D" else "F")
{
  if pct >= 88 then "A"
  else if pct >= 72 then "B"
  else if pct >= 56 then "C"
  else if pct >= 40 then "D"
  else "F"
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.ppaet_status == (if inp.ppaet_arrangements.SomeStr? then inp.ppaet_arrangements.v else "none")
  ensures o.arrangement_scores.ppaet == (if o.ppaet_status == "in-place" then 100 else if o.ppaet_status == "partial" then 50 else 0)
  ensures o.arrangement_scores.stor == (var s := if inp.stor_templates.SomeStr? then inp.stor_templates.v else "none"; if s == "ready" then 100 else if s == "partial" then 50 else 0)
  ensures o.arrangement_scores.insider_list == (var s := if inp.insider_lists.SomeStr? then inp.insider_lists.v else "none"; if s == "maintained" then 100 else if s == "partial" then 50 else 0)
  ensures o.arrangement_scores.manipulation == (var s := if inp.manipulation_detection.SomeStr? then inp.manipulation_detection.v else "none"; if s == "in-place" then 100 else if s == "partial" then 50 else 0)
  ensures o.composite_pct == (o.arrangement_scores.ppaet + o.arrangement_scores.stor + o.arrangement_scores.insider_list + o.arrangement_scores.manipulation + 2) / 4
  ensures o.surveillance_grade == (if o.composite_pct >= 88 then "A" else if o.composite_pct >= 72 then "B" else if o.composite_pct >= 56 then "C" else if o.composite_pct >= 40 then "D" else "F")
  ensures o.stor_ready == (inp.stor_templates.SomeStr? && inp.stor_templates.v == "ready")
  ensures o.assets_in_scope == inp.asset_scope_len
  ensures o.gaps == (if o.arrangement_scores.ppaet < 75 then ["ppaet"] else []) + (if o.arrangement_scores.stor < 75 then ["stor"] else []) + (if o.arrangement_scores.insider_list < 75 then ["insider_list"] else []) + (if o.arrangement_scores.manipulation < 75 then ["manipulation"] else [])
  ensures o.mar_rts_note == MAR_RTS_NOTE && o.reference_version == REF_VERSION && o.note == NOTE
{
  var ppaetStr := if inp.ppaet_arrangements.SomeStr? then inp.ppaet_arrangements.v else "none";
  var storStr := if inp.stor_templates.SomeStr? then inp.stor_templates.v else "none";
  var insStr := if inp.insider_lists.SomeStr? then inp.insider_lists.v else "none";
  var manipStr := if inp.manipulation_detection.SomeStr? then inp.manipulation_detection.v else "none";

  var sP := ScoreArrangement(ppaetStr, "in-place", "partial");
  var sS := ScoreArrangement(storStr, "ready", "partial");
  var sI := ScoreArrangement(insStr, "maintained", "partial");
  var sM := ScoreArrangement(manipStr, "in-place", "partial");

  var pct := RoundDiv4(sP + sS + sI + sM);
  var grade := GradeForPct(pct);
  var storReady := storStr == "ready";

  var gaps: seq<string> := [];
  if sP < 75 { gaps := gaps + ["ppaet"]; }
  var g1 := if sP < 75 then ["ppaet"] else [];
  assert gaps == g1;
  if sS < 75 { gaps := gaps + ["stor"]; }
  var g2 := g1 + (if sS < 75 then ["stor"] else []);
  assert gaps == g2;
  if sI < 75 { gaps := gaps + ["insider_list"]; }
  var g3 := g2 + (if sI < 75 then ["insider_list"] else []);
  assert gaps == g3;
  if sM < 75 { gaps := gaps + ["manipulation"]; }
  var g4 := g3 + (if sM < 75 then ["manipulation"] else []);
  assert gaps == g4;

  o := Output(
    grade, pct,
    ArrangementScores(sP, sS, sI, sM),
    ppaetStr,
    storReady,
    inp.asset_scope_len,
    gaps,
    MAR_RTS_NOTE, REF_VERSION, NOTE
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.stor_ready == (inp.stor_templates.SomeStr? && inp.stor_templates.v == "ready");
  assert o.surveillance_grade == GradeForPct(o.composite_pct);
}

lemma WitnessAllReady()
  ensures RoundDiv4(400) == 100 && GradeForPct(100) == "A"
{}

lemma WitnessHalfRounding()
  ensures RoundDiv4(150) == 38 && GradeForPct(38) == "F"
{}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.ppaet_status == (if inp.ppaet_arrangements.SomeStr? then inp.ppaet_arrangements.v else "none");
  assert o.arrangement_scores.ppaet == (if o.ppaet_status == "in-place" then 100 else if o.ppaet_status == "partial" then 50 else 0);
  assert o.arrangement_scores.stor == (var s := if inp.stor_templates.SomeStr? then inp.stor_templates.v else "none"; if s == "ready" then 100 else if s == "partial" then 50 else 0);
  assert o.arrangement_scores.insider_list == (var s := if inp.insider_lists.SomeStr? then inp.insider_lists.v else "none"; if s == "maintained" then 100 else if s == "partial" then 50 else 0);
  assert o.arrangement_scores.manipulation == (var s := if inp.manipulation_detection.SomeStr? then inp.manipulation_detection.v else "none"; if s == "in-place" then 100 else if s == "partial" then 50 else 0);
  assert o.composite_pct == (o.arrangement_scores.ppaet + o.arrangement_scores.stor + o.arrangement_scores.insider_list + o.arrangement_scores.manipulation + 2) / 4;
  assert o.surveillance_grade == (if o.composite_pct >= 88 then "A" else if o.composite_pct >= 72 then "B" else if o.composite_pct >= 56 then "C" else if o.composite_pct >= 40 then "D" else "F");
  assert o.stor_ready == (inp.stor_templates.SomeStr? && inp.stor_templates.v == "ready");
  assert o.assets_in_scope == inp.asset_scope_len;
  assert o.gaps == (if o.arrangement_scores.ppaet < 75 then ["ppaet"] else []) + (if o.arrangement_scores.stor < 75 then ["stor"] else []) + (if o.arrangement_scores.insider_list < 75 then ["insider_list"] else []) + (if o.arrangement_scores.manipulation < 75 then ["manipulation"] else []);
  assert o.mar_rts_note == MAR_RTS_NOTE && o.reference_version == REF_VERSION && o.note == NOTE;
}
