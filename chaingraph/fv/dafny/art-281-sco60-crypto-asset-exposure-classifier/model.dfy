// Dafny model of the SCO60 crypto-asset exposure classifier: classify a
// crypto-asset position into Group 1a, 1b, 2a or 2b, apply the
// infrastructure-risk add-on for Group 1, and check the Group 2 exposure
// limit against Tier 1 capital.
//
// Numeric inputs cross as a tagged slot: not a number, positive or negative
// infinity, or an exact rational taken from the decimal text of the value.
// A non-finite value counts as zero, as the kernel's finite guard does. A
// finite value larger in size than 9007199254740991 returns Outside.
// Booleans cross as true, false or other; only true counts. The
// classification crosses as (is-text, text). Exact arithmetic is used
// throughout. compliance_flags lives outside output_payload and is not
// modelled here.

datatype NumIn =
  | NNaN
  | NPosInf
  | NNegInf
  | NFin(r: real)

datatype RawB =
  | BTrue
  | BFalse
  | BOther

datatype MBool = NullB | BoolB(b: bool)

datatype MReal = NullR | RealR(r: real)

datatype Out = Out(
  classification: string,
  group: string,
  base_risk_weight_pct: int,
  infra_addon_pct_input: real,
  infra_addon_pct_applied: real,
  infra_addon_capped: bool,
  risk_weight_applied_pct: real,
  group2_exposure_pct_tier1: real,
  group2_limit_breached: MBool,
  group2_hard_limit_breached: MBool,
  group2b_treated_amount: MReal,
  group2_limit_indeterminate: bool,
  pillar3_precheck_pass: bool,
  gaps: seq<string>
)

datatype Result = Outside | Done(o: Out)

function G(n: NumIn): real
{
  match n
  case NFin(r) => r
  case _ => 0.0
}

function OutsideNum(n: NumIn): bool
{
  match n
  case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0
  case _ => false
}

function Cls(isStr: bool, t: string): string
{
  if isStr && (t == "tokenized_traditional" || t == "stablecoin_arte" || t == "unbacked_crypto" || t == "hedged_position") then t
  else "unbacked_crypto"
}

function Pct(t1: real, g2: real): real
{
  if t1 > 0.0 then (g2 / t1) * 100.0 else 0.0
}

function Indet(t1: real, g2: real): bool
{
  !(t1 > 0.0) && g2 > 0.0
}

function SoftBreach(t1: real, g2: real): bool
{
  t1 > 0.0 && (g2 / t1) * 100.0 > 1.0
}

function HardBreach(t1: real, g2: real): bool
{
  t1 > 0.0 && (g2 / t1) * 100.0 > 2.0
}

function GroupOf(cls: string, meets: bool, hedge: bool, t1: real, g2: real): string
{
  if cls == "tokenized_traditional" && meets then "1a"
  else if cls == "stablecoin_arte" && meets then "1b"
  else if cls == "hedged_position" && hedge && !HardBreach(t1, g2) then "2a"
  else "2b"
}

function AppliedOf(group: string, addon: real): real
{
  if group == "1a" || group == "1b" then (if addon < 150.0 then addon else 150.0) else 0.0
}

function CappedOf(group: string, addon: real): bool
{
  (group == "1a" || group == "1b") && addon > 150.0
}

function TreatedOf(t1: real, g2: real): MReal
{
  if Indet(t1, g2) then NullR
  else if HardBreach(t1, g2) then RealR(g2)
  else if SoftBreach(t1, g2) then RealR(g2 - t1 / 100.0)
  else RealR(0.0)
}

function GapsOf(t1: real, g2: real, capped: bool): seq<string>
{
  (if Indet(t1, g2) then ["TIER1_CAPITAL_MISSING_LIMIT_INDETERMINATE"] else [])
    + (if SoftBreach(t1, g2) then ["GROUP2_EXPOSURE_LIMIT_BREACHED"] else [])
    + (if HardBreach(t1, g2) then ["GROUP2_EXPOSURE_OVER_2PCT_ALL_GROUP2B"] else [])
    + (if capped then ["INFRA_ADDON_CAPPED_AT_LOCAL_MAX"] else [])
}

method TwinCompute(clsIsStr: bool, clsText: string, meets: RawB, hedge: RawB, addonIn: NumIn, g2In: NumIn, tier1In: NumIn) returns (res: Result)
  ensures res.Outside? <==> ((match addonIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match g2In case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match tier1In case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false))
  ensures !res.Outside? ==> res.o.classification == (if clsIsStr && (clsText == "tokenized_traditional" || clsText == "stablecoin_arte" || clsText == "unbacked_crypto" || clsText == "hedged_position") then clsText else "unbacked_crypto")
  ensures !res.Outside? ==> res.o.group == (if res.o.classification == "tokenized_traditional" && meets == BTrue then "1a" else if res.o.classification == "stablecoin_arte" && meets == BTrue then "1b" else if res.o.classification == "hedged_position" && hedge == BTrue && !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0) then "2a" else "2b")
  ensures !res.Outside? ==> res.o.base_risk_weight_pct == (if res.o.group == "2b" then 1250 else 100)
  ensures !res.Outside? ==> res.o.infra_addon_pct_input == (match addonIn case NFin(r) => r case _ => 0.0)
  ensures !res.Outside? ==> res.o.infra_addon_pct_applied == (if res.o.group == "1a" || res.o.group == "1b" then (if (match addonIn case NFin(r) => r case _ => 0.0) < 150.0 then (match addonIn case NFin(r) => r case _ => 0.0) else 150.0) else 0.0)
  ensures !res.Outside? ==> res.o.infra_addon_capped == ((res.o.group == "1a" || res.o.group == "1b") && (match addonIn case NFin(r) => r case _ => 0.0) > 150.0)
  ensures !res.Outside? ==> res.o.risk_weight_applied_pct == (res.o.base_risk_weight_pct as real) * (1.0 + res.o.infra_addon_pct_applied / 100.0)
  ensures !res.Outside? ==> res.o.group2_exposure_pct_tier1 == (if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 then ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 else 0.0)
  ensures !res.Outside? ==> res.o.group2_limit_breached == (if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then NullB else BoolB((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0))
  ensures !res.Outside? ==> res.o.group2_hard_limit_breached == (if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then NullB else BoolB((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0))
  ensures !res.Outside? ==> res.o.group2b_treated_amount == (if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then NullR else if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0 then RealR(match g2In case NFin(r) => r case _ => 0.0) else if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0 then RealR((match g2In case NFin(r) => r case _ => 0.0) - (match tier1In case NFin(r) => r case _ => 0.0) / 100.0) else RealR(0.0))
  ensures !res.Outside? ==> res.o.group2_limit_indeterminate == (!((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0)
  ensures !res.Outside? ==> res.o.pillar3_precheck_pass == (((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 || (match g2In case NFin(r) => r case _ => 0.0) <= 0.0) && !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0))
  ensures !res.Outside? ==> res.o.gaps == ((if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then ["TIER1_CAPITAL_MISSING_LIMIT_INDETERMINATE"] else []) + (if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0 then ["GROUP2_EXPOSURE_LIMIT_BREACHED"] else []) + (if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0 then ["GROUP2_EXPOSURE_OVER_2PCT_ALL_GROUP2B"] else []) + (if (res.o.group == "1a" || res.o.group == "1b") && (match addonIn case NFin(r) => r case _ => 0.0) > 150.0 then ["INFRA_ADDON_CAPPED_AT_LOCAL_MAX"] else []))
{
  if OutsideNum(addonIn) || OutsideNum(g2In) || OutsideNum(tier1In) {
    res := Outside;
  } else {
    var addon := G(addonIn);
    var g2 := G(g2In);
    var t1 := G(tier1In);
    var cls := Cls(clsIsStr, clsText);
    var grp := GroupOf(cls, meets == BTrue, hedge == BTrue, t1, g2);
    var applied := AppliedOf(grp, addon);
    var capped := CappedOf(grp, addon);
    var baseRw := if grp == "2b" then 1250 else 100;
    var rw := (baseRw as real) * (1.0 + applied / 100.0);
    var pct := Pct(t1, g2);
    var soft := SoftBreach(t1, g2);
    var hard := HardBreach(t1, g2);
    var ind := Indet(t1, g2);
    var lim: MBool := if ind then NullB else BoolB(soft);
    var hardLim: MBool := if ind then NullB else BoolB(hard);
    var pillar := !ind && !soft;
    res := Done(Out(cls, grp, baseRw, addon, applied, capped, rw, pct, lim, hardLim, TreatedOf(t1, g2), ind, pillar, GapsOf(t1, g2, capped)));
  }
}

method TwinComputeFull(clsIsStr: bool, clsText: string, meets: RawB, hedge: RawB, addonIn: NumIn, g2In: NumIn, tier1In: NumIn) returns (res: Result)
{
  res := TwinCompute(clsIsStr, clsText, meets, hedge, addonIn, g2In, tier1In);
}

method AssertSpec(clsIsStr: bool, clsText: string, meets: RawB, hedge: RawB, addonIn: NumIn, g2In: NumIn, tier1In: NumIn)
{
  var res := TwinCompute(clsIsStr, clsText, meets, hedge, addonIn, g2In, tier1In);
  assert res.Outside? <==> ((match addonIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match g2In case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match tier1In case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false));
  assert !res.Outside? ==> res.o.classification == (if clsIsStr && (clsText == "tokenized_traditional" || clsText == "stablecoin_arte" || clsText == "unbacked_crypto" || clsText == "hedged_position") then clsText else "unbacked_crypto");
  assert !res.Outside? ==> res.o.group == (if res.o.classification == "tokenized_traditional" && meets == BTrue then "1a" else if res.o.classification == "stablecoin_arte" && meets == BTrue then "1b" else if res.o.classification == "hedged_position" && hedge == BTrue && !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0) then "2a" else "2b");
  assert !res.Outside? ==> res.o.base_risk_weight_pct == (if res.o.group == "2b" then 1250 else 100);
  assert !res.Outside? ==> res.o.infra_addon_pct_input == (match addonIn case NFin(r) => r case _ => 0.0);
  assert !res.Outside? ==> res.o.infra_addon_pct_applied == (if res.o.group == "1a" || res.o.group == "1b" then (if (match addonIn case NFin(r) => r case _ => 0.0) < 150.0 then (match addonIn case NFin(r) => r case _ => 0.0) else 150.0) else 0.0);
  assert !res.Outside? ==> res.o.infra_addon_capped == ((res.o.group == "1a" || res.o.group == "1b") && (match addonIn case NFin(r) => r case _ => 0.0) > 150.0);
  assert !res.Outside? ==> res.o.risk_weight_applied_pct == (res.o.base_risk_weight_pct as real) * (1.0 + res.o.infra_addon_pct_applied / 100.0);
  assert !res.Outside? ==> res.o.group2_exposure_pct_tier1 == (if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 then ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 else 0.0);
  assert !res.Outside? ==> res.o.group2_limit_breached == (if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then NullB else BoolB((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0));
  assert !res.Outside? ==> res.o.group2_hard_limit_breached == (if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then NullB else BoolB((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0));
  assert !res.Outside? ==> res.o.group2b_treated_amount == (if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then NullR else if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0 then RealR(match g2In case NFin(r) => r case _ => 0.0) else if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0 then RealR((match g2In case NFin(r) => r case _ => 0.0) - (match tier1In case NFin(r) => r case _ => 0.0) / 100.0) else RealR(0.0));
  assert !res.Outside? ==> res.o.group2_limit_indeterminate == (!((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0);
  assert !res.Outside? ==> res.o.pillar3_precheck_pass == (((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 || (match g2In case NFin(r) => r case _ => 0.0) <= 0.0) && !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0));
  assert !res.Outside? ==> res.o.gaps == ((if !((match tier1In case NFin(r) => r case _ => 0.0) > 0.0) && (match g2In case NFin(r) => r case _ => 0.0) > 0.0 then ["TIER1_CAPITAL_MISSING_LIMIT_INDETERMINATE"] else []) + (if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 1.0 then ["GROUP2_EXPOSURE_LIMIT_BREACHED"] else []) + (if (match tier1In case NFin(r) => r case _ => 0.0) > 0.0 && ((match g2In case NFin(r) => r case _ => 0.0) / (match tier1In case NFin(r) => r case _ => 0.0)) * 100.0 > 2.0 then ["GROUP2_EXPOSURE_OVER_2PCT_ALL_GROUP2B"] else []) + (if (res.o.group == "1a" || res.o.group == "1b") && (match addonIn case NFin(r) => r case _ => 0.0) > 150.0 then ["INFRA_ADDON_CAPPED_AT_LOCAL_MAX"] else []));
}

lemma WitnessPublishedGroup1a()
  ensures (100.0 * (1.0 + 150.0 / 100.0)) == 250.0
  ensures (if 200.0 < 150.0 then 200.0 else 150.0) == 150.0
  ensures 200.0 > 150.0
{
}

lemma WitnessPublishedTwoPercent()
  ensures ((20000.0 / 1000000.0) * 100.0) == 2.0
  ensures ((20000.0 / 1000000.0) * 100.0 > 1.0) && !((20000.0 / 1000000.0) * 100.0 > 2.0)
  ensures (20000.0 - 1000000.0 / 100.0) == 10000.0
{
}

lemma WitnessPublishedIndeterminate()
  ensures !(0.0 > 0.0) && 5000.0 > 0.0
  ensures (if 0.0 > 0.0 then 1.0 else 0.0) == 0.0
  ensures !(0.0 > 0.0 && (5000.0 / 1.0) * 100.0 > 2.0)
{
}
