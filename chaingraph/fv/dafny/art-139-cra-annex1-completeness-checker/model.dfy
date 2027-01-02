// Dafny model of compute() for art-139-cra-annex1-completeness-checker.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units. JSON objects keep their key order.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype Out = Out(annex1_complete: bool, gaps: seq<seq<int>>, conformity_route: J)

const ROUTES: seq<seq<int>> := [U("self_assessment"), U("eu_type_examination"), U("full_quality_assurance")]

predicate RouteOk(route: Opt) {
  route.Some? && route.v.JStr? && route.v.s in ROUTES
}

// v !== true
function Gap(name: seq<int>, v: Opt): seq<seq<int>> {
  if v == Some(JBool(true)) then [] else [name]
}

// Position of each gap name in the kernel's fixed order.
function Rank(g: seq<int>): int {
  if g == U("sbom_present") then 0
  else if g == U("sbom_machine_readable") then 1
  else if g == U("top_level_deps_covered") then 2
  else if g == U("vuln_handling_policy_present") then 3
  else if g == U("secure_by_default") then 4
  else if g == U("conformity_route") then 5
  else 6
}

function Compute(sbo0: Opt, sbo1: Opt, top2: Opt, vul3: Opt, sec4: Opt, route: Opt): Out {
  var gaps := Gap(U("sbom_present"), sbo0) + Gap(U("sbom_machine_readable"), sbo1) + Gap(U("top_level_deps_covered"), top2) + Gap(U("vuln_handling_policy_present"), vul3) + Gap(U("secure_by_default"), sec4) + (if RouteOk(route) then [] else [U("conformity_route")]);
  Out(|gaps| == 0, gaps, if RouteOk(route) then route.v else JNull)
}

method TwinCompute(sbo0: Opt, sbo1: Opt, top2: Opt, vul3: Opt, sec4: Opt, route: Opt) returns (o: Out)
  ensures sbo0 == Some(JBool(true)) ==> U("sbom_present") !in o.gaps
  ensures sbo1 == Some(JBool(true)) ==> U("sbom_machine_readable") !in o.gaps
  ensures top2 == Some(JBool(true)) ==> U("top_level_deps_covered") !in o.gaps
  ensures vul3 == Some(JBool(true)) ==> U("vuln_handling_policy_present") !in o.gaps
  ensures sec4 == Some(JBool(true)) ==> U("secure_by_default") !in o.gaps
  ensures sbo0 != Some(JBool(true)) ==> U("sbom_present") in o.gaps
  ensures sbo1 != Some(JBool(true)) ==> U("sbom_machine_readable") in o.gaps
  ensures top2 != Some(JBool(true)) ==> U("top_level_deps_covered") in o.gaps
  ensures vul3 != Some(JBool(true)) ==> U("vuln_handling_policy_present") in o.gaps
  ensures sec4 != Some(JBool(true)) ==> U("secure_by_default") in o.gaps
  ensures (route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> U("conformity_route") !in o.gaps
  ensures (route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> o.conformity_route == route.v
  ensures !(route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> |o.gaps| > 0 && o.gaps[|o.gaps| - 1] == U("conformity_route")
  ensures !(route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> o.conformity_route == JNull
  ensures o.annex1_complete <==> |o.gaps| == 0
  ensures forall i, j :: 0 <= i < j < |o.gaps| ==> Rank(o.gaps[i]) < Rank(o.gaps[j])
  ensures forall i :: 0 <= i < |o.gaps| ==> Rank(o.gaps[i]) <= 5
  ensures |o.gaps| <= 6
{
  assert |U("conformity_route")| != |U("eu_type_examination")|;
  assert |U("conformity_route")| != |U("full_quality_assurance")|;
  assert |U("conformity_route")| != |U("sbom_machine_readable")|;
  assert |U("conformity_route")| != |U("sbom_present")|;
  assert |U("conformity_route")| != |U("secure_by_default")|;
  assert |U("conformity_route")| != |U("self_assessment")|;
  assert |U("conformity_route")| != |U("top_level_deps_covered")|;
  assert |U("conformity_route")| != |U("vuln_handling_policy_present")|;
  assert |U("eu_type_examination")| != |U("full_quality_assurance")|;
  assert |U("eu_type_examination")| != |U("sbom_machine_readable")|;
  assert |U("eu_type_examination")| != |U("sbom_present")|;
  assert |U("eu_type_examination")| != |U("secure_by_default")|;
  assert |U("eu_type_examination")| != |U("self_assessment")|;
  assert |U("eu_type_examination")| != |U("top_level_deps_covered")|;
  assert |U("eu_type_examination")| != |U("vuln_handling_policy_present")|;
  assert |U("full_quality_assurance")| != |U("sbom_machine_readable")|;
  assert |U("full_quality_assurance")| != |U("sbom_present")|;
  assert |U("full_quality_assurance")| != |U("secure_by_default")|;
  assert |U("full_quality_assurance")| != |U("self_assessment")|;
  assert U("full_quality_assurance")[0] != U("top_level_deps_covered")[0];
  assert |U("full_quality_assurance")| != |U("vuln_handling_policy_present")|;
  assert |U("sbom_machine_readable")| != |U("sbom_present")|;
  assert |U("sbom_machine_readable")| != |U("secure_by_default")|;
  assert |U("sbom_machine_readable")| != |U("self_assessment")|;
  assert |U("sbom_machine_readable")| != |U("top_level_deps_covered")|;
  assert |U("sbom_machine_readable")| != |U("vuln_handling_policy_present")|;
  assert |U("sbom_present")| != |U("secure_by_default")|;
  assert |U("sbom_present")| != |U("self_assessment")|;
  assert |U("sbom_present")| != |U("top_level_deps_covered")|;
  assert |U("sbom_present")| != |U("vuln_handling_policy_present")|;
  assert |U("secure_by_default")| != |U("self_assessment")|;
  assert |U("secure_by_default")| != |U("top_level_deps_covered")|;
  assert |U("secure_by_default")| != |U("vuln_handling_policy_present")|;
  assert |U("self_assessment")| != |U("top_level_deps_covered")|;
  assert |U("self_assessment")| != |U("vuln_handling_policy_present")|;
  assert |U("top_level_deps_covered")| != |U("vuln_handling_policy_present")|;
  o := Compute(sbo0, sbo1, top2, vul3, sec4, route);
}

method TwinComputeFull(sbo0: Opt, sbo1: Opt, top2: Opt, vul3: Opt, sec4: Opt, route: Opt) returns (o: Out)
{
  o := TwinCompute(sbo0, sbo1, top2, vul3, sec4, route);
}

method AssertSpec(sbo0: Opt, sbo1: Opt, top2: Opt, vul3: Opt, sec4: Opt, route: Opt)
{
  var o := TwinCompute(sbo0, sbo1, top2, vul3, sec4, route);
  assert sbo0 == Some(JBool(true)) ==> U("sbom_present") !in o.gaps;
  assert sbo1 == Some(JBool(true)) ==> U("sbom_machine_readable") !in o.gaps;
  assert top2 == Some(JBool(true)) ==> U("top_level_deps_covered") !in o.gaps;
  assert vul3 == Some(JBool(true)) ==> U("vuln_handling_policy_present") !in o.gaps;
  assert sec4 == Some(JBool(true)) ==> U("secure_by_default") !in o.gaps;
  assert sbo0 != Some(JBool(true)) ==> U("sbom_present") in o.gaps;
  assert sbo1 != Some(JBool(true)) ==> U("sbom_machine_readable") in o.gaps;
  assert top2 != Some(JBool(true)) ==> U("top_level_deps_covered") in o.gaps;
  assert vul3 != Some(JBool(true)) ==> U("vuln_handling_policy_present") in o.gaps;
  assert sec4 != Some(JBool(true)) ==> U("secure_by_default") in o.gaps;
  assert (route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> U("conformity_route") !in o.gaps;
  assert (route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> o.conformity_route == route.v;
  assert !(route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> |o.gaps| > 0 && o.gaps[|o.gaps| - 1] == U("conformity_route");
  assert !(route.Some? && route.v.JStr? && (route.v.s == U("self_assessment") || route.v.s == U("eu_type_examination") || route.v.s == U("full_quality_assurance"))) ==> o.conformity_route == JNull;
  assert o.annex1_complete <==> |o.gaps| == 0;
  assert forall i, j :: 0 <= i < j < |o.gaps| ==> Rank(o.gaps[i]) < Rank(o.gaps[j]);
  assert forall i :: 0 <= i < |o.gaps| ==> Rank(o.gaps[i]) <= 5;
  assert |o.gaps| <= 6;
}

// Witness: all five items true with a listed route is complete.
lemma WitnessComplete()
  ensures var o := Compute(Some(JBool(true)), Some(JBool(true)), Some(JBool(true)), Some(JBool(true)), Some(JBool(true)), Some(JStr(U("self_assessment")))); o.annex1_complete && o.gaps == [] && o.conformity_route == JStr(U("self_assessment"))
{
  assert U("full_quality_assurance")[0] != U("top_level_deps_covered")[0];
}

// Witness: the second published test case lists four gaps in the kernel's order.
lemma WitnessPublished()
  ensures Compute(Some(JBool(true)), Some(JBool(false)), Some(JBool(false)), Some(JBool(false)), Some(JBool(true)), Some(JStr(U("invalid_route")))).gaps == [U("sbom_machine_readable"), U("top_level_deps_covered"), U("vuln_handling_policy_present"), U("conformity_route")]
{
  assert U("full_quality_assurance")[0] != U("top_level_deps_covered")[0];
}

// Witness: the string "true" is not true, and a missing route is a gap.
lemma WitnessTruthyText()
  ensures var o := Compute(Some(JStr(U("true"))), Some(JBool(true)), Some(JBool(true)), Some(JBool(true)), Some(JBool(true)), None); o.gaps == [U("sbom_present"), U("conformity_route")] && o.conformity_route == JNull
{
  assert U("full_quality_assurance")[0] != U("top_level_deps_covered")[0];
}
