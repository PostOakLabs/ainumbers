// art-34-tempo-fit-diagnostic — strengthened Dafny model.
// 12 questions (yes=4, partial=2, no=0) across 4 dimensions (max 12 each, total 48).
// Tie-break order: agent > payments > commerce > issue.

datatype DimResult = DimResult(
  id: string,
  dim_label: string,
  chain: string,
  score: int,
  max: int,
  pct: int
)

datatype Input = Input(
  q1: string, q2: string, q3: string,
  q4: string, q5: string, q6: string,
  q7: string, q8: string, q9: string,
  q10: string, q11: string, q12: string
)

datatype Output = Output(
  verdict: string,
  total_score: int,
  total_max: int,
  total_pct: int,
  primary_chain: string,
  primary_dim: string,
  dim_results: seq<DimResult>
)

const DIM_MAX: int := 12
const TOTAL_MAX: int := 48

function {:opaque} ScoreQ(v: string): int
  ensures ScoreQ(v) in {0, 2, 4}
{
  if v == "yes" then 4
  else if v == "partial" then 2
  else 0
}

function {:opaque} RoundPct(num: int, den: int): int
  requires 0 <= num <= den && den > 0
  ensures RoundPct(num, den) == (num * 200 + den) / (2 * den)
{
  (num * 200 + den) / (2 * den)
}

function {:opaque} GradeFor(score: int): string
{
  if score >= 40 then "A"
  else if score >= 30 then "B"
  else if score >= 20 then "C"
  else if score >= 12 then "D"
  else "F"
}

function {:opaque} PickPrimaryId(sIssue: int, sPay: int, sAgent: int, sComm: int): string
{
  // Tie-break order: agent > payments > commerce > issue
  if sAgent >= sPay && sAgent >= sComm && sAgent >= sIssue then "agent"
  else if sPay >= sComm && sPay >= sIssue then "payments"
  else if sComm >= sIssue then "commerce"
  else "issue"
}

function {:opaque} ChainForDim(id: string): string
{
  match id
  case "issue" => "tempo-issuance"
  case "payments" => "tempo-payments"
  case "agent" => "tempo-mpp-agent"
  case _ => "tempo-agentic-checkout"
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures |o.dim_results| == 4
  ensures o.dim_results[0] == DimResult("issue", "Stablecoin Issuance", "tempo-issuance", ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3), DIM_MAX, RoundPct(ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3), DIM_MAX))
  ensures o.dim_results[1] == DimResult("payments", "Payment Rails", "tempo-payments", ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6), DIM_MAX, RoundPct(ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6), DIM_MAX))
  ensures o.dim_results[2] == DimResult("agent", "Agent Payments (MPP)", "tempo-mpp-agent", ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9), DIM_MAX, RoundPct(ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9), DIM_MAX))
  ensures o.dim_results[3] == DimResult("commerce", "Merchant Commerce", "tempo-agentic-checkout", ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12), DIM_MAX, RoundPct(ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12), DIM_MAX))
  ensures o.total_max == TOTAL_MAX
  ensures o.total_score == o.dim_results[0].score + o.dim_results[1].score + o.dim_results[2].score + o.dim_results[3].score
  ensures o.total_pct == (o.total_score * 200 + TOTAL_MAX) / (2 * TOTAL_MAX)
  ensures o.verdict == GradeFor(o.total_score)
  ensures o.primary_dim == PickPrimaryId(o.dim_results[0].score, o.dim_results[1].score, o.dim_results[2].score, o.dim_results[3].score)
  ensures o.primary_chain == ChainForDim(o.primary_dim)
{
  var sIssue := ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3);
  var sPay := ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6);
  var sAgent := ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9);
  var sComm := ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12);

  var dims := [
    DimResult("issue", "Stablecoin Issuance", "tempo-issuance", sIssue, DIM_MAX, RoundPct(sIssue, DIM_MAX)),
    DimResult("payments", "Payment Rails", "tempo-payments", sPay, DIM_MAX, RoundPct(sPay, DIM_MAX)),
    DimResult("agent", "Agent Payments (MPP)", "tempo-mpp-agent", sAgent, DIM_MAX, RoundPct(sAgent, DIM_MAX)),
    DimResult("commerce", "Merchant Commerce", "tempo-agentic-checkout", sComm, DIM_MAX, RoundPct(sComm, DIM_MAX))
  ];

  var total := sIssue + sPay + sAgent + sComm;
  var pct := RoundPct(total, TOTAL_MAX);
  var pDim := PickPrimaryId(sIssue, sPay, sAgent, sComm);
  var pChain := ChainForDim(pDim);
  o := Output(GradeFor(total), total, TOTAL_MAX, pct, pChain, pDim, dims);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input)
{
  hide *;
  reveal DIM_MAX, RoundPct, ScoreQ, TOTAL_MAX;
  var o := TwinCompute(inp);
  assert |o.dim_results| == 4;
  assert o.dim_results[0] == DimResult("issue", "Stablecoin Issuance", "tempo-issuance", ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3), DIM_MAX, RoundPct(ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3), DIM_MAX));
  assert o.dim_results[1] == DimResult("payments", "Payment Rails", "tempo-payments", ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6), DIM_MAX, RoundPct(ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6), DIM_MAX));
  assert o.dim_results[2] == DimResult("agent", "Agent Payments (MPP)", "tempo-mpp-agent", ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9), DIM_MAX, RoundPct(ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9), DIM_MAX));
  assert o.dim_results[3] == DimResult("commerce", "Merchant Commerce", "tempo-agentic-checkout", ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12), DIM_MAX, RoundPct(ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12), DIM_MAX));
  assert o.total_max == TOTAL_MAX;
  assert o.total_score == o.dim_results[0].score + o.dim_results[1].score + o.dim_results[2].score + o.dim_results[3].score;
  assert o.total_pct == (o.total_score * 200 + TOTAL_MAX) / (2 * TOTAL_MAX);
  assert o.verdict == GradeFor(o.total_score);
  assert o.primary_dim == PickPrimaryId(o.dim_results[0].score, o.dim_results[1].score, o.dim_results[2].score, o.dim_results[3].score);
  assert o.primary_chain == ChainForDim(o.primary_dim);
}

lemma WitnessTieBreakAgentFirst()
  ensures PickPrimaryId(12, 12, 12, 12) == "agent"
  ensures ChainForDim("agent") == "tempo-mpp-agent"
{
  reveal PickPrimaryId();
  reveal ChainForDim();
}

lemma WitnessGrades()
  ensures GradeFor(40) == "A"
  ensures GradeFor(30) == "B"
  ensures GradeFor(20) == "C"
  ensures GradeFor(12) == "D"
  ensures GradeFor(11) == "F"
{
  reveal GradeFor();
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert |o.dim_results| == 4;
  assert o.dim_results[0] == DimResult("issue", "Stablecoin Issuance", "tempo-issuance", ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3), DIM_MAX, RoundPct(ScoreQ(inp.q1) + ScoreQ(inp.q2) + ScoreQ(inp.q3), DIM_MAX));
  assert o.dim_results[1] == DimResult("payments", "Payment Rails", "tempo-payments", ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6), DIM_MAX, RoundPct(ScoreQ(inp.q4) + ScoreQ(inp.q5) + ScoreQ(inp.q6), DIM_MAX));
  assert o.dim_results[2] == DimResult("agent", "Agent Payments (MPP)", "tempo-mpp-agent", ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9), DIM_MAX, RoundPct(ScoreQ(inp.q7) + ScoreQ(inp.q8) + ScoreQ(inp.q9), DIM_MAX));
  assert o.dim_results[3] == DimResult("commerce", "Merchant Commerce", "tempo-agentic-checkout", ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12), DIM_MAX, RoundPct(ScoreQ(inp.q10) + ScoreQ(inp.q11) + ScoreQ(inp.q12), DIM_MAX));
  assert o.total_max == TOTAL_MAX;
  assert 0 <= o.total_score <= TOTAL_MAX;
  assert o.total_score == o.dim_results[0].score + o.dim_results[1].score + o.dim_results[2].score + o.dim_results[3].score;
  assert o.total_pct == (o.total_score * 200 + TOTAL_MAX) / (2 * TOTAL_MAX);
  assert o.verdict == GradeFor(o.total_score);
  assert o.primary_dim == PickPrimaryId(o.dim_results[0].score, o.dim_results[1].score, o.dim_results[2].score, o.dim_results[3].score);
  assert o.primary_chain == ChainForDim(o.primary_dim);
}
