// Model of the authorised-participant redemption stress: the count of active
// participants, a concentration class, the secondary-market liquidity flag and the
// list of structural dependencies.
//
// Inputs arrive as tagged values. A participant list that is not a list, a null
// depth or credit record, and objects carrying their own conversion members are
// outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(ownConversion: bool)

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(own) => !own
  case _ => true
}

datatype Ap = ApRecord(active: J) | ApOther

datatype Aps = ApsAbsent | ApsList(items: seq<Ap>) | ApsOther

datatype Vol = VolNotNumber | VolFinite(value: real) | VolNaN | VolPosInf | VolNegInf

predicate IsActive(a: Ap)
{
  a.ApRecord? && a.active == J.JBool(true)
}

function Flags(a: Aps): seq<bool>
{
  match a
  case ApsList(xs) => seq(|xs|, i requires 0 <= i < |xs| => IsActive(xs[i]))
  case _ => []
}

function VolumeValue(v: Vol): real
{
  match v
  case VolFinite(x) => x
  case VolNegInf => 0.0
  case _ => 100000.0
}

function Obligor(v: J): seq<char>
{
  if v.JNull? then "RHJ" else Elem(v)
}

predicate InDomain(a: Aps, depthIsNull: bool, creditIsNull: bool, obligor: J)
{
  !a.ApsOther? && !depthIsNull && !creditIsNull && Converts(obligor)
}

function CountTrue(a: seq<bool>, i: int): int
  requires 0 <= i <= |a|
  decreases |a| - i
{
  if i >= |a| then 0 else (if a[i] then 1 else 0) + CountTrue(a, i + 1)
}

function Contains(d: seq<seq<char>>, x: seq<char>): bool
  decreases |d|
{
  |d| > 0 && (d[0] == x || Contains(d[1..], x))
}

lemma CountTrueBounds(a: seq<bool>, i: int)
  requires 0 <= i <= |a|
  ensures 0 <= CountTrue(a, i) <= |a| - i
  decreases |a| - i
{
  if i < |a| {
    CountTrueBounds(a, i + 1);
    if a[i] {
      assert CountTrue(a, i) == 1 + CountTrue(a, i + 1);
    } else {
      assert CountTrue(a, i) == CountTrue(a, i + 1);
    }
  } else {
    assert CountTrue(a, i) == 0;
  }
}

lemma ContainsAppend(d: seq<seq<char>>, x: seq<char>)
  ensures Contains(d + [x], x)
  decreases |d|
{
  if |d| == 0 {
    assert d + [x] == [x];
  } else {
    assert (d + [x])[0] == d[0];
    assert (d + [x])[1..] == d[1..] + [x];
    ContainsAppend(d[1..], x);
  }
}

lemma CountTrueMono(a: seq<bool>, i: int)
  requires 0 <= i <= |a|
  ensures CountTrue(a, i) >= 0
{
  CountTrueBounds(a, i);
}

datatype Out = Out(
  ap_count: int,
  concentration_risk: seq<char>,
  redemption_path: seq<char>,
  redemption_reachable_for_non_ap: bool,
  premium_discount_exposure: bool,
  issuer_credit_exposure_distinct: bool,
  liquidity_flag: seq<char>,
  structural_dependencies: seq<seq<char>>,
  verdict: seq<char>,
  not_investment_advice: seq<char>
)

method TwinCompute(
  activeFlags: seq<bool>,
  volumeKnown: bool,
  dailyVolume: real,
  obligor: seq<char>
) returns (o: Out)
  ensures o.ap_count == CountTrue(activeFlags, 0)
  ensures o.ap_count <= 1 ==> o.concentration_risk == "SINGLE_AP_CONCENTRATION"
  ensures o.ap_count > 1 && o.ap_count <= 3 ==> o.concentration_risk == "ELEVATED"
  ensures o.ap_count > 3 ==> o.concentration_risk == "DIVERSIFIED"
  ensures o.premium_discount_exposure == (o.concentration_risk == "SINGLE_AP_CONCENTRATION")
  ensures o.redemption_path == "secondary_market_only"
  ensures o.redemption_reachable_for_non_ap == false
  ensures o.issuer_credit_exposure_distinct == true
  ensures !volumeKnown ==> o.liquidity_flag == "UNKNOWN"
  ensures volumeKnown && dailyVolume < 100000.0 ==> o.liquidity_flag == "THIN"
  ensures volumeKnown && dailyVolume >= 100000.0 ==> o.liquidity_flag == "ADEQUATE"
  ensures o.verdict == "STRESS_ENUMERATED"
  ensures o.concentration_risk == "SINGLE_AP_CONCENTRATION" ==> Contains(o.structural_dependencies, "sole_AP_market_making_dependency")
  ensures "non_AP_holders_cannot_redeem_directly_from_RHJ" in o.structural_dependencies
  ensures "issuer_credit_exposure_to_" + obligor + "_distinct_from_underlying_equity" in o.structural_dependencies
  ensures o.liquidity_flag == "THIN" ==> Contains(o.structural_dependencies, "thin_secondary_market_depth")
  ensures |o.structural_dependencies| >= 2
  ensures o.not_investment_advice == "This node enumerates structural dependency only. It does not recommend a position."
  ensures o.ap_count >= 0
{
  var n: int := CountTrue(activeFlags, 0);
  var risk: seq<char>;
  if n <= 1 {
    risk := "SINGLE_AP_CONCENTRATION";
  } else if n <= 3 {
    risk := "ELEVATED";
  } else {
    risk := "DIVERSIFIED";
  }
  assert n <= 1 ==> risk == "SINGLE_AP_CONCENTRATION";
  assert n > 1 && n <= 3 ==> risk == "ELEVATED";
  assert n > 3 ==> risk == "DIVERSIFIED";
  var prem: bool := risk == "SINGLE_AP_CONCENTRATION";
  var reachable: bool := false;
  var lflag: seq<char>;
  if !volumeKnown {
    lflag := "UNKNOWN";
  } else if dailyVolume < 100000.0 {
    lflag := "THIN";
  } else {
    lflag := "ADEQUATE";
  }
  assert !volumeKnown ==> lflag == "UNKNOWN";
  assert volumeKnown && dailyVolume < 100000.0 ==> lflag == "THIN";
  assert volumeKnown && dailyVolume >= 100000.0 ==> lflag == "ADEQUATE";
  var deps: seq<seq<char>> := [];
  if prem {
    var d0 := deps;
    deps := deps + ["sole_AP_market_making_dependency"];
    ContainsAppend(d0, "sole_AP_market_making_dependency");
  }
  var d1 := deps;
  deps := deps + ["non_AP_holders_cannot_redeem_directly_from_RHJ"];
  ContainsAppend(d1, "non_AP_holders_cannot_redeem_directly_from_RHJ");
  var issuerDep: seq<char> := "issuer_credit_exposure_to_" + obligor + "_distinct_from_underlying_equity";
  var d2 := deps;
  deps := deps + [issuerDep];
  ContainsAppend(d2, issuerDep);
  if lflag == "THIN" {
    var d3 := deps;
    deps := deps + ["thin_secondary_market_depth"];
    ContainsAppend(d3, "thin_secondary_market_depth");
  }
  assert Contains(deps, "non_AP_holders_cannot_redeem_directly_from_RHJ");
  assert Contains(deps, issuerDep);
  assert prem ==> Contains(deps, "sole_AP_market_making_dependency");
  assert lflag == "THIN" ==> Contains(deps, "thin_secondary_market_depth");
  assert |deps| >= 2;
  assert "non_AP_holders_cannot_redeem_directly_from_RHJ" in deps;
  assert "issuer_credit_exposure_to_" + obligor + "_distinct_from_underlying_equity" in deps;
  CountTrueBounds(activeFlags, 0);
  o := Out(n, risk, "secondary_market_only", reachable, prem, true, lflag, deps,
           "STRESS_ENUMERATED",
           "This node enumerates structural dependency only. It does not recommend a position.");
}

method TwinComputeFull(aps: Aps, volume: Vol, obligor: J) returns (o: Out)
{
  o := TwinCompute(Flags(aps), !volume.VolNotNumber?, VolumeValue(volume), Obligor(obligor));
}

method AssertSpec(activeFlags: seq<bool>, volumeKnown: bool, dailyVolume: real, obligor: seq<char>)
{
  var o := TwinCompute(activeFlags, volumeKnown, dailyVolume, obligor);
  assert o.ap_count == CountTrue(activeFlags, 0);
  assert o.ap_count <= 1 ==> o.concentration_risk == "SINGLE_AP_CONCENTRATION";
  assert o.ap_count > 1 && o.ap_count <= 3 ==> o.concentration_risk == "ELEVATED";
  assert o.ap_count > 3 ==> o.concentration_risk == "DIVERSIFIED";
  assert o.premium_discount_exposure == (o.concentration_risk == "SINGLE_AP_CONCENTRATION");
  assert o.redemption_path == "secondary_market_only";
  assert o.redemption_reachable_for_non_ap == false;
  assert o.issuer_credit_exposure_distinct == true;
  assert !volumeKnown ==> o.liquidity_flag == "UNKNOWN";
  assert volumeKnown && dailyVolume < 100000.0 ==> o.liquidity_flag == "THIN";
  assert volumeKnown && dailyVolume >= 100000.0 ==> o.liquidity_flag == "ADEQUATE";
  assert o.verdict == "STRESS_ENUMERATED";
  assert o.concentration_risk == "SINGLE_AP_CONCENTRATION" ==> Contains(o.structural_dependencies, "sole_AP_market_making_dependency");
  assert "non_AP_holders_cannot_redeem_directly_from_RHJ" in o.structural_dependencies;
  assert "issuer_credit_exposure_to_" + obligor + "_distinct_from_underlying_equity" in o.structural_dependencies;
  assert o.liquidity_flag == "THIN" ==> Contains(o.structural_dependencies, "thin_secondary_market_depth");
  assert |o.structural_dependencies| >= 2;
  assert o.not_investment_advice == "This node enumerates structural dependency only. It does not recommend a position.";
  assert o.ap_count >= 0;
}
