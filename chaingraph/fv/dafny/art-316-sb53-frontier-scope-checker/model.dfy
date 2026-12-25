// Model of compute(pp) for the frontier scope checker, over exact rationals.
// compute_flops is text. The tool reads it with Number(), and the model takes the decimal
// that String() prints for that number. The bar is 10^26. A compute_flops value that reads
// as Infinity or -Infinity, and a revenue figure that is not finite or is beyond
// 9007199254740991, are Outside. Text that reads as no number is not at the bar.

function Obligations(frontier: bool, large: bool): seq<seq<char>>
{
  if !frontier then []
  else if !large then
    ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary"]
  else
    ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary",
     "frontier_ai_safety_framework_publication", "annual_framework_update",
     "incident_reporting_oes", "whistleblower_protection_channels"]
}

datatype Out = Out(
  is_frontier_model: bool,
  is_large_frontier_developer: bool,
  obligation_set: seq<seq<char>>,
  compute_flops: seq<char>,
  flop_threshold: seq<char>,
  large_developer_revenue_threshold_usd: real,
  statute_citation: seq<char>
)

lemma ObligationsEmptyIffNotFrontier(frontier: bool, large: bool)
  requires large ==> frontier
  ensures (Obligations(frontier, large) == []) <==> !frontier
{
  if !frontier {
    assert !large;
  }
}

lemma ObligationsShape(frontier: bool, large: bool)
  requires large ==> frontier
  ensures frontier ==> (Obligations(frontier, large) == ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary"] || Obligations(frontier, large) == ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary", "frontier_ai_safety_framework_publication", "annual_framework_update", "incident_reporting_oes", "whistleblower_protection_channels"])
{
}

// A number as the tool holds it: finite, no number, or an infinity.
datatype Num = Q(q: real) | NotNum | PlusInf | MinusInf
// A raw field: text with the value Number() gives it, a number, or anything else.
datatype Raw = Text(s: seq<char>, read: Num) | Number(n: Num) | Other
datatype Input = Input(flops: Raw, revenue: Raw)
datatype Result = Outside | Inside(o: Out)

// compute_flops counts only when it is text; revenue counts only when it is a number.
function FlopsText(i: Input): seq<char> { if i.flops.Text? then i.flops.s else "0" }
function Flops(i: Input): real { if i.flops.Text? && i.flops.read.Q? then i.flops.read.q else 0.0 }
function Revenue(i: Input): real { if i.revenue.Number? && i.revenue.n.Q? then i.revenue.n.q else 0.0 }

// The whole decision as a pure function, so witness lemmas can call it.
function Compute(
  flops: real,
  annual_revenue_usd: real,
  compute_flops_str: seq<char>
): Out
{
  var frontier := flops >= 100000000000000000000000000.0;
  var large := frontier && annual_revenue_usd >= 500000000.0;
  var obs := Obligations(frontier, large);
  Out(frontier, large, obs, compute_flops_str, "1e26", 500000000.0, "Cal. SB 53 (Transparency in Frontier Artificial Intelligence Act), eff. 2026-01-01")
}

method TwinCompute(inp: Input) returns (r: Result)
  ensures r.Outside? <==> ((inp.flops.Text? && (inp.flops.read.PlusInf? || inp.flops.read.MinusInf?)) || (inp.revenue.Number? && (!inp.revenue.n.Q? || inp.revenue.n.q > 9007199254740991.0 || inp.revenue.n.q < -9007199254740991.0)))
  ensures r.Inside? ==> (r.o.is_frontier_model == (Flops(inp) >= 100000000000000000000000000.0))
  ensures r.Inside? ==> (r.o.is_large_frontier_developer == (Flops(inp) >= 100000000000000000000000000.0 && Revenue(inp) >= 500000000.0))
  ensures r.Inside? ==> (r.o.is_large_frontier_developer ==> r.o.is_frontier_model)
  ensures r.Inside? ==> r.o.obligation_set == (if !r.o.is_frontier_model then [] else if !r.o.is_large_frontier_developer then ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary"] else ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary", "frontier_ai_safety_framework_publication", "annual_framework_update", "incident_reporting_oes", "whistleblower_protection_channels"])
  ensures r.Inside? ==> r.o.compute_flops == FlopsText(inp)
  ensures r.Inside? ==> r.o.flop_threshold == "1e26"
  ensures r.Inside? ==> r.o.large_developer_revenue_threshold_usd == 500000000.0
  ensures r.Inside? ==> r.o.statute_citation == "Cal. SB 53 (Transparency in Frontier Artificial Intelligence Act), eff. 2026-01-01"
{
  if (inp.flops.Text? && (inp.flops.read.PlusInf? || inp.flops.read.MinusInf?))
    || (inp.revenue.Number? && (!inp.revenue.n.Q? || inp.revenue.n.q > 9007199254740991.0 || inp.revenue.n.q < -9007199254740991.0)) {
    r := Outside;
  } else {
    r := Inside(Compute(Flops(inp), Revenue(inp), FlopsText(inp)));
  }
}

// The whole decision in one call: the raw values in, the result out.
method TwinComputeFull(inp: Input) returns (r: Result)
{
  r := TwinCompute(inp);
}

// Every property restated on the result of one call.
method AssertSpec(inp: Input)
{
  var r := TwinCompute(inp);
  assert r.Outside? <==> ((inp.flops.Text? && (inp.flops.read.PlusInf? || inp.flops.read.MinusInf?)) || (inp.revenue.Number? && (!inp.revenue.n.Q? || inp.revenue.n.q > 9007199254740991.0 || inp.revenue.n.q < -9007199254740991.0)));
  assert r.Inside? ==> (r.o.is_frontier_model == (Flops(inp) >= 100000000000000000000000000.0));
  assert r.Inside? ==> (r.o.is_large_frontier_developer == (Flops(inp) >= 100000000000000000000000000.0 && Revenue(inp) >= 500000000.0));
  assert r.Inside? ==> (r.o.is_large_frontier_developer ==> r.o.is_frontier_model);
  assert r.Inside? ==> r.o.obligation_set == (if !r.o.is_frontier_model then [] else if !r.o.is_large_frontier_developer then ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary"] else ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary", "frontier_ai_safety_framework_publication", "annual_framework_update", "incident_reporting_oes", "whistleblower_protection_channels"]);
  assert r.Inside? ==> r.o.compute_flops == FlopsText(inp);
  assert r.Inside? ==> r.o.flop_threshold == "1e26";
  assert r.Inside? ==> r.o.large_developer_revenue_threshold_usd == 500000000.0;
  assert r.Inside? ==> r.o.statute_citation == "Cal. SB 53 (Transparency in Frontier Artificial Intelligence Act), eff. 2026-01-01";
}

// Concrete examples: below the bar, exactly on the bar, frontier but not large,
// large, and the revenue threshold exactly met.
lemma BelowBar()
{
  var o := Compute(1000000000000000000000000.0, 200000000.0, "1e24");
  assert !o.is_frontier_model;
  assert o.obligation_set == [];
  assert o.compute_flops == "1e24";
}

lemma ExactlyOnBar()
{
  var o := Compute(100000000000000000000000000.0, 0.0, "1e26");
  assert o.is_frontier_model;
  assert !o.is_large_frontier_developer;
  assert o.obligation_set == ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary"];
}

lemma FrontierNotLarge()
{
  var o := Compute(200000000000000000000000000.0, 100000000.0, "2e26");
  assert o.is_frontier_model;
  assert !o.is_large_frontier_developer;
  assert o.obligation_set == ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary"];
}

lemma Large()
{
  var o := Compute(500000000000000000000000000.0, 600000000.0, "5e26");
  assert o.is_large_frontier_developer;
  assert o.obligation_set == ["transparency_report_pre_deployment", "catastrophic_risk_assessment_summary", "frontier_ai_safety_framework_publication", "annual_framework_update", "incident_reporting_oes", "whistleblower_protection_channels"];
}

lemma RevenueThresholdExact()
{
  var o := Compute(200000000000000000000000000.0, 500000000.0, "2e26");
  assert o.is_large_frontier_developer;
  assert |o.obligation_set| == 6;
}
