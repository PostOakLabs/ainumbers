datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
datatype Out = Out(vuln_reporting_ready: bool, gaps: seq<string>)
datatype Result = TypeFault | Ok(d: Out)

function Count(b: bool): nat { if b then 1 else 0 }
// The tool keeps, in this order, every check whose value is not exactly true.
function Gaps(pp: J): seq<string> {
  (if Get(pp, "actively_exploited_detection") != JB(true) then ["actively_exploited_detection"] else [])
  + (if Get(pp, "early_warning_24h_process") != JB(true) then ["early_warning_24h_process"] else [])
  + (if Get(pp, "notification_72h_process") != JB(true) then ["notification_72h_process"] else [])
  + (if Get(pp, "csirt_enisa_endpoint_configured") != JB(true) then ["csirt_enisa_endpoint_configured"] else [])
  + (if Get(pp, "coordinated_disclosure_policy") != JB(true) then ["coordinated_disclosure_policy"] else [])
}
function Ready(gaps: seq<string>): bool { |gaps| == 0 }

method TwinCompute(pp: J) returns (o: Result)
  ensures o.TypeFault? <==> pp.JU? || pp.JN?
  ensures o.Ok? ==> (o.d.vuln_reporting_ready <==> Get(pp, "actively_exploited_detection") == JB(true) && Get(pp, "early_warning_24h_process") == JB(true) && Get(pp, "notification_72h_process") == JB(true) && Get(pp, "csirt_enisa_endpoint_configured") == JB(true) && Get(pp, "coordinated_disclosure_policy") == JB(true))
  ensures o.Ok? ==> ("actively_exploited_detection" in o.d.gaps <==> Get(pp, "actively_exploited_detection") != JB(true))
  ensures o.Ok? ==> ("early_warning_24h_process" in o.d.gaps <==> Get(pp, "early_warning_24h_process") != JB(true))
  ensures o.Ok? ==> ("notification_72h_process" in o.d.gaps <==> Get(pp, "notification_72h_process") != JB(true))
  ensures o.Ok? ==> ("csirt_enisa_endpoint_configured" in o.d.gaps <==> Get(pp, "csirt_enisa_endpoint_configured") != JB(true))
  ensures o.Ok? ==> ("coordinated_disclosure_policy" in o.d.gaps <==> Get(pp, "coordinated_disclosure_policy") != JB(true))
  ensures o.Ok? ==> |o.d.gaps| == Count(Get(pp, "actively_exploited_detection") != JB(true)) + Count(Get(pp, "early_warning_24h_process") != JB(true)) + Count(Get(pp, "notification_72h_process") != JB(true)) + Count(Get(pp, "csirt_enisa_endpoint_configured") != JB(true)) + Count(Get(pp, "coordinated_disclosure_policy") != JB(true))
  ensures o.Ok? ==> forall g :: g in o.d.gaps ==> g == "actively_exploited_detection" || g == "early_warning_24h_process" || g == "notification_72h_process" || g == "csirt_enisa_endpoint_configured" || g == "coordinated_disclosure_policy"
  ensures o.Ok? && |o.d.gaps| == 5 ==> o.d.gaps == ["actively_exploited_detection", "early_warning_24h_process", "notification_72h_process", "csirt_enisa_endpoint_configured", "coordinated_disclosure_policy"]
{
  if pp.JU? || pp.JN? { return TypeFault; }
  var gaps := Gaps(pp);
  Names();
  o := Ok(Out(Ready(gaps), gaps));
}
lemma Names()
  ensures "actively_exploited_detection" != "early_warning_24h_process" && "actively_exploited_detection" != "notification_72h_process" && "actively_exploited_detection" != "csirt_enisa_endpoint_configured" && "actively_exploited_detection" != "coordinated_disclosure_policy"
  ensures "early_warning_24h_process" != "notification_72h_process" && "early_warning_24h_process" != "csirt_enisa_endpoint_configured" && "early_warning_24h_process" != "coordinated_disclosure_policy"
  ensures "notification_72h_process" != "csirt_enisa_endpoint_configured" && "notification_72h_process" != "coordinated_disclosure_policy" && "csirt_enisa_endpoint_configured" != "coordinated_disclosure_policy"
{
  assert "actively_exploited_detection"[0] == 'a'; assert "early_warning_24h_process"[0] == 'e'; assert "notification_72h_process"[0] == 'n';
  assert "csirt_enisa_endpoint_configured"[1] == 's'; assert "coordinated_disclosure_policy"[1] == 'o';
}

lemma ExampleAllMissing()
  ensures |Gaps(JO([], map[]))| == 5 && !Ready(Gaps(JO([], map[])))
  ensures Count(true) == 1 && Count(false) == 0 && Ready([])
{ }
lemma ExampleNotExactlyTrue()
  ensures |Gaps(JO([], map["actively_exploited_detection" := JS("true")]))| == 5
{ }

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.TypeFault? <==> pp.JU? || pp.JN?;
  assert o.Ok? ==> (o.d.vuln_reporting_ready <==> Get(pp, "actively_exploited_detection") == JB(true) && Get(pp, "early_warning_24h_process") == JB(true) && Get(pp, "notification_72h_process") == JB(true) && Get(pp, "csirt_enisa_endpoint_configured") == JB(true) && Get(pp, "coordinated_disclosure_policy") == JB(true));
  assert o.Ok? ==> ("actively_exploited_detection" in o.d.gaps <==> Get(pp, "actively_exploited_detection") != JB(true));
  assert o.Ok? ==> ("early_warning_24h_process" in o.d.gaps <==> Get(pp, "early_warning_24h_process") != JB(true));
  assert o.Ok? ==> ("notification_72h_process" in o.d.gaps <==> Get(pp, "notification_72h_process") != JB(true));
  assert o.Ok? ==> ("csirt_enisa_endpoint_configured" in o.d.gaps <==> Get(pp, "csirt_enisa_endpoint_configured") != JB(true));
  assert o.Ok? ==> ("coordinated_disclosure_policy" in o.d.gaps <==> Get(pp, "coordinated_disclosure_policy") != JB(true));
  assert o.Ok? ==> |o.d.gaps| == Count(Get(pp, "actively_exploited_detection") != JB(true)) + Count(Get(pp, "early_warning_24h_process") != JB(true)) + Count(Get(pp, "notification_72h_process") != JB(true)) + Count(Get(pp, "csirt_enisa_endpoint_configured") != JB(true)) + Count(Get(pp, "coordinated_disclosure_policy") != JB(true));
  assert o.Ok? ==> forall g :: g in o.d.gaps ==> g == "actively_exploited_detection" || g == "early_warning_24h_process" || g == "notification_72h_process" || g == "csirt_enisa_endpoint_configured" || g == "coordinated_disclosure_policy";
  assert o.Ok? && |o.d.gaps| == 5 ==> o.d.gaps == ["actively_exploited_detection", "early_warning_24h_process", "notification_72h_process", "csirt_enisa_endpoint_configured", "coordinated_disclosure_policy"];
}
