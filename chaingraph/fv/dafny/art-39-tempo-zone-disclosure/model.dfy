// Target: art-39-tempo-zone-disclosure
// Model of compute(pp) over the raw input, tagged. No money/rate/amount field:
// every computed field is a bool or a verdict string; operator_name and
// use_case echo the raw value (any JavaScript type) or a string default.
// No float types, no axioms, no assume.

// A raw JavaScript value. Num carries String(x) (numbers and bigints); Num and
// Obj carry a handle so the driver can return the very same value when echoed.
datatype Raw = Undef | Null | Bool(b: bool) | Num(text: seq<char>, ref: nat) | Str(s: seq<char>) | Obj(ref: nat)

// The thirteen properties compute() reads from pp.
datatype Params = Params(
  opSeesAll: Raw, userSeesOwn: Raw, outsidersZK: Raw,
  tip403Allow: Raw, tip403Block: Raw, tip403Freeze: Raw, tip403Mainnet: Raw,
  amlTravel: Raw, amlSAR: Raw, amlOFAC: Raw, amlAudit: Raw,
  operatorName: Raw, useCase: Raw
)

// JavaScript !!v
function Truthy(v: Raw): bool
{
  match v
  case Undef => false
  case Null => false
  case Bool(b) => b
  case Num(t, _) => t != "0" && t != "NaN"
  case Str(s) => |s| > 0
  case Obj(_) => true
}

// JavaScript v ?? d
function Coalesce(v: Raw, d: Raw): Raw
{
  if v.Undef? || v.Null? then d else v
}

datatype Checks = Checks(
  AML_COVERAGE_MAINTAINED: bool,
  TIP403_CROSS_ZONE: bool,
  TRAVEL_RULE_COMPLIANT: bool,
  REGULATOR_AUDIT_CAPABLE: bool,
  SELECTIVE_DISCLOSURE_CONFIRMED: bool,
  COMPETITIVE_CONFIDENTIALITY: bool,
  OPERATOR_SEES_ALL: bool,
  TIP403_ALLOWLIST: bool,
  TIP403_BLOCKLIST: bool,
  TIP403_FREEZE: bool
)

datatype Out = Out(
  verdict: seq<char>,
  operator_name: Raw,
  use_case: Raw,
  checks: Checks
)

lemma DeMorgan(a: bool, b: bool)
  ensures !(a || b) == (!a && !b)
{
}

lemma NotNot(a: bool)
  ensures !!a == a
{
}

lemma AndImpliesLeft(a: bool, b: bool)
  ensures (a && b) ==> a
{
}

lemma OrImpliesRight(a: bool, b: bool)
  ensures b ==> (a || b)
{
}

method TwinCompute(i: Params) returns (o: Out)
  // SPEC S1
  ensures o.checks.AML_COVERAGE_MAINTAINED == (Truthy(i.opSeesAll) && (Truthy(i.amlOFAC) || Truthy(i.amlSAR)))
  // SPEC S2
  ensures o.checks.TIP403_CROSS_ZONE == (Truthy(i.tip403Allow) && Truthy(i.tip403Block) && Truthy(i.tip403Freeze) && Truthy(i.tip403Mainnet))
  // SPEC S3
  ensures o.checks.TRAVEL_RULE_COMPLIANT == Truthy(i.amlTravel)
  // SPEC S4
  ensures o.checks.REGULATOR_AUDIT_CAPABLE == Truthy(i.amlAudit)
  // SPEC S5
  ensures o.checks.SELECTIVE_DISCLOSURE_CONFIRMED == (Truthy(i.userSeesOwn) && Truthy(i.outsidersZK))
  // SPEC S6
  ensures o.checks.COMPETITIVE_CONFIDENTIALITY == Truthy(i.outsidersZK)
  // SPEC S7
  ensures o.checks.OPERATOR_SEES_ALL == Truthy(i.opSeesAll)
  // SPEC S8
  ensures o.checks.TIP403_ALLOWLIST == Truthy(i.tip403Allow)
  // SPEC S9
  ensures o.checks.TIP403_BLOCKLIST == Truthy(i.tip403Block)
  // SPEC S10
  ensures o.checks.TIP403_FREEZE == Truthy(i.tip403Freeze)
  // SPEC S11
  ensures o.verdict == (if (!o.checks.AML_COVERAGE_MAINTAINED || !o.checks.OPERATOR_SEES_ALL) then "INSUFFICIENT" else if !o.checks.TRAVEL_RULE_COMPLIANT then "PARTIAL_ATTESTATION" else "FULL_ATTESTATION")
  // SPEC S12
  ensures o.operator_name == (if i.operatorName.Undef? || i.operatorName.Null? then Str("") else i.operatorName)
  // SPEC S13
  ensures o.use_case == (if i.useCase.Undef? || i.useCase.Null? then Str("other") else i.useCase)
  // SPEC S14 (no helper functions: a JavaScript-falsy opSeesAll cannot attest)
  ensures (i.opSeesAll.Undef? || i.opSeesAll.Null? || i.opSeesAll == Bool(false) || i.opSeesAll == Str("") || (i.opSeesAll.Num? && (i.opSeesAll.text == "0" || i.opSeesAll.text == "NaN"))) ==> o.verdict == "INSUFFICIENT"
{
  var sees := Truthy(i.opSeesAll);
  var travel := Truthy(i.amlTravel);
  var zk := Truthy(i.outsidersZK);
  var allow := Truthy(i.tip403Allow);
  var block := Truthy(i.tip403Block);
  var freeze := Truthy(i.tip403Freeze);
  var cov := sees && (Truthy(i.amlOFAC) || Truthy(i.amlSAR));
  var cross := allow && block && freeze && Truthy(i.tip403Mainnet);
  var sel := Truthy(i.userSeesOwn) && zk;
  var hasFail := !cov || !sees;
  var hasWarn := !travel;
  var vd := if hasFail then "INSUFFICIENT" else if hasWarn then "PARTIAL_ATTESTATION" else "FULL_ATTESTATION";
  o := Out(vd, Coalesce(i.operatorName, Str("")), Coalesce(i.useCase, Str("other")),
           Checks(cov, cross, travel, Truthy(i.amlAudit), sel, zk, sees,
                  allow, block, freeze));
}

method TwinComputeFull(i: Params) returns (o: Out)
{
  o := TwinCompute(i);
}

method AssertSpec(i: Params)
{
  var o := TwinCompute(i);
  assert o.checks.AML_COVERAGE_MAINTAINED == (Truthy(i.opSeesAll) && (Truthy(i.amlOFAC) || Truthy(i.amlSAR)));
  assert o.checks.TIP403_CROSS_ZONE == (Truthy(i.tip403Allow) && Truthy(i.tip403Block) && Truthy(i.tip403Freeze) && Truthy(i.tip403Mainnet));
  assert o.checks.TRAVEL_RULE_COMPLIANT == Truthy(i.amlTravel);
  assert o.checks.REGULATOR_AUDIT_CAPABLE == Truthy(i.amlAudit);
  assert o.checks.SELECTIVE_DISCLOSURE_CONFIRMED == (Truthy(i.userSeesOwn) && Truthy(i.outsidersZK));
  assert o.checks.COMPETITIVE_CONFIDENTIALITY == Truthy(i.outsidersZK);
  assert o.checks.OPERATOR_SEES_ALL == Truthy(i.opSeesAll);
  assert o.checks.TIP403_ALLOWLIST == Truthy(i.tip403Allow);
  assert o.checks.TIP403_BLOCKLIST == Truthy(i.tip403Block);
  assert o.checks.TIP403_FREEZE == Truthy(i.tip403Freeze);
  assert o.verdict == (if (!o.checks.AML_COVERAGE_MAINTAINED || !o.checks.OPERATOR_SEES_ALL) then "INSUFFICIENT" else if !o.checks.TRAVEL_RULE_COMPLIANT then "PARTIAL_ATTESTATION" else "FULL_ATTESTATION");
  assert o.operator_name == (if i.operatorName.Undef? || i.operatorName.Null? then Str("") else i.operatorName);
  assert o.use_case == (if i.useCase.Undef? || i.useCase.Null? then Str("other") else i.useCase);
  assert (i.opSeesAll.Undef? || i.opSeesAll.Null? || i.opSeesAll == Bool(false) || i.opSeesAll == Str("") || (i.opSeesAll.Num? && (i.opSeesAll.text == "0" || i.opSeesAll.text == "NaN"))) ==> o.verdict == "INSUFFICIENT";
}
