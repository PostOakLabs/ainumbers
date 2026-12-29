// Dafny model of the output_payload of the private-input RBC action-level tool, in both modes.
// Private figures supplied (the input carries rbc_components or salt): the input is the private
// witness given to buildArtifact. The total adjusted capital and the authorized control level are
// read from rbc_components, the ratio of capital to control level is taken as a percentage and
// rounded to two decimals with halves rounded up, and the action level is picked from the fixed
// ladder: below 70 mandatory control, 70 to 100 authorized control, 100 to 150 regulatory action,
// 150 to 200 company action, 200 and above no action. A ratio whose control level is zero or less
// is taken as zero. The salt must be a hex string of at least 64 characters, otherwise the call
// refuses. A finite figure larger in size than 9007199254740991 returns Outside.
// No private figures supplied (the input is the policy parameters only): the verdict is not
// recomputable there, so both tier fields are null, table_version is the input's table_version
// unless that is missing or null (then the fixed version), and a fixed note takes the place of
// the verdict texts.
// Numbers cross as tagged slots: not a number, positive or negative infinity, or an exact rational
// taken from the decimal text of the value. A non-finite value counts as zero, as the finite
// guards do. Exact arithmetic is used throughout. Text in JSON values is UTF-16 code units.
//
// Rounding: the ratio percentage is rounded half up to hundredths before it is compared with a
// limit L (70, 100, 150, 200). Rounding up to L happens exactly when the unrounded percentage is
// at least L - 0.005, so the limit tests below compare tac * 100 with (L - 0.005) * acl.

datatype J =
  | JNull
  | JBool(b: bool)
  | JNum(r: real)
  | JNaN
  | JPosInf
  | JNegInf
  | JStr(s: seq<int>)
  | JArr(a: seq<J>)
  | JObj(o: seq<(seq<int>, J)>)

datatype JSlot = Missing | Present(v: J)

datatype NumIn =
  | NNaN
  | NPosInf
  | NNegInf
  | NFin(r: real)

datatype Out = Out(
  action_level_code: string,
  action_level_label: string,
  action_level_description: string,
  table_version: string,
  regulatory_basis: string,
  pii_note: string,
  not_legal_advice: string
)

datatype Pub = Pub(
  pub_code: J,
  pub_label: J,
  pub_table: J,
  pub_note: string
)

datatype Result = Outside | Refused(code: string) | Done(o: Out) | Public(p: Pub)

// Text written in the model as a string literal, as UTF-16 code units.
function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

const TABLE_VERSION: string := "NAIC-RBC-ACTION-LEVELS-2024"
const BASIS: string := "NAIC RBC Model Laws #312 (life), #315 (P&C), #315H (health). Verdict proves the committed capital figures map to this action-level tier — the underlying dollar amounts are never disclosed (OCG Standard §25 ocg-private-input@1)."
const PII_NOTE: string := "ZERO PII disclosed: total adjusted capital and authorized control level are a private witness, never present in policy_parameters or output_payload. Only the action-level tier is public."
const NOT_ADVICE: string := "Not legal or actuarial advice. RBC action level determinations require review by a qualified actuary and the applicable state insurance department."
const NOTE: string := "Private-input node: tier is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs."
const SALT_MESSAGE: string := "salt must be a hex string of at least 256 bits (64 hex chars)"

// A finite figure counts when its size is above 9007199254740991.
function OutsideNum(v: NumIn): bool
{
  match v
  case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0
  case _ => false
}

// Total adjusted capital: only a non-null object rbc_components supplies it, and a non-finite
// value counts as zero.
function TacOf(ciIsObj: bool, v: NumIn): real
{
  if ciIsObj then (match v case NFin(r) => r case _ => 0.0) else 0.0
}

// Authorized control level: read the same way as total adjusted capital.
function AclOf(ciIsObj: bool, v: NumIn): real
{
  if ciIsObj then (match v case NFin(r) => r case _ => 0.0) else 0.0
}

// The ratio in hundredths of a percent, rounded half up to a whole number:
// Math.round((tac / acl) * 100 * 100). Zero when acl is zero or negative. Used to show the
// rounding step on example figures.
function HundrethsOf(tac: real, acl: real): int
{
  if acl > 0.0 then ((tac * 10000.0 / acl) + 0.5).Floor else 0
}

predicate HexChar(c: int)
{
  (48 <= c <= 57) || (65 <= c <= 70) || (97 <= c <= 102)
}

predicate SaltOk(v: JSlot)
{
  match v
  case Missing => false
  case Present(x) => x.JStr? && |x.s| >= 64 && (forall i :: 0 <= i < |x.s| ==> HexChar(x.s[i]))
}

// table_version echoed by the policy-only part: the input's value unless missing or null.
function PubTableOf(s: JSlot): J
{
  match s
  case Missing => JStr(U(TABLE_VERSION))
  case Present(v) => if v.JNull? then JStr(U(TABLE_VERSION)) else v
}

method TwinCompute(priv: bool, ciIsObj: bool, tacIn: NumIn, aclIn: NumIn, salt: JSlot, ppTable: JSlot) returns (res: Result)
  ensures res.Outside? <==> (priv && (match salt case Missing => false case Present(x) => x.JStr? && |x.s| >= 64 && (forall i :: 0 <= i < |x.s| ==> (48 <= x.s[i] <= 57) || (65 <= x.s[i] <= 70) || (97 <= x.s[i] <= 102))) && ((match tacIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match aclIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false)))
  ensures res.Refused? <==> (priv && !(match salt case Missing => false case Present(x) => x.JStr? && |x.s| >= 64 && (forall i :: 0 <= i < |x.s| ==> (48 <= x.s[i] <= 57) || (65 <= x.s[i] <= 70) || (97 <= x.s[i] <= 102))))
  ensures res.Refused? ==> res.code == "salt must be a hex string of at least 256 bits (64 hex chars)"
  ensures res.Public? <==> !priv
  ensures res.Done? ==> (var tac := if ciIsObj then (match tacIn case NFin(r) => r case _ => 0.0) else 0.0; var acl := if ciIsObj then (match aclIn case NFin(r) => r case _ => 0.0) else 0.0; res.o.action_level_code == (if !(acl > 0.0) then "MANDATORY_CONTROL" else if tac * 100.0 < (70.0 - 0.005) * acl then "MANDATORY_CONTROL" else if tac * 100.0 < (100.0 - 0.005) * acl then "AUTHORIZED_CONTROL" else if tac * 100.0 < (150.0 - 0.005) * acl then "REGULATORY_ACTION" else if tac * 100.0 < (200.0 - 0.005) * acl then "COMPANY_ACTION" else "NO_ACTION"))
  ensures res.Done? ==> (var tac := if ciIsObj then (match tacIn case NFin(r) => r case _ => 0.0) else 0.0; var acl := if ciIsObj then (match aclIn case NFin(r) => r case _ => 0.0) else 0.0; res.o.action_level_label == (if !(acl > 0.0) then "Mandatory Control Level" else if tac * 100.0 < (70.0 - 0.005) * acl then "Mandatory Control Level" else if tac * 100.0 < (100.0 - 0.005) * acl then "Authorized Control Level" else if tac * 100.0 < (150.0 - 0.005) * acl then "Regulatory Action Level" else if tac * 100.0 < (200.0 - 0.005) * acl then "Company Action Level" else "No Action Level"))
  ensures res.Done? ==> (var tac := if ciIsObj then (match tacIn case NFin(r) => r case _ => 0.0) else 0.0; var acl := if ciIsObj then (match aclIn case NFin(r) => r case _ => 0.0) else 0.0; res.o.action_level_description == (if !(acl > 0.0) then "Regulatory takeover authority. State must take action to protect policyholders." else if tac * 100.0 < (70.0 - 0.005) * acl then "Regulatory takeover authority. State must take action to protect policyholders." else if tac * 100.0 < (100.0 - 0.005) * acl then "State authorized but not required to take control." else if tac * 100.0 < (150.0 - 0.005) * acl then "Detailed corrective action plan required; state can examine/require action." else if tac * 100.0 < (200.0 - 0.005) * acl then "Company must file RBC plan with comprehensive corrective strategy." else "Above 200% ACL — no NAIC regulatory action required."))
  ensures res.Done? ==> res.o.table_version == "NAIC-RBC-ACTION-LEVELS-2024"
  ensures res.Done? ==> res.o.regulatory_basis == "NAIC RBC Model Laws #312 (life), #315 (P&C), #315H (health). Verdict proves the committed capital figures map to this action-level tier — the underlying dollar amounts are never disclosed (OCG Standard §25 ocg-private-input@1)."
  ensures res.Done? ==> res.o.pii_note == "ZERO PII disclosed: total adjusted capital and authorized control level are a private witness, never present in policy_parameters or output_payload. Only the action-level tier is public."
  ensures res.Done? ==> res.o.not_legal_advice == "Not legal or actuarial advice. RBC action level determinations require review by a qualified actuary and the applicable state insurance department."
  ensures res.Public? ==> res.p.pub_code == JNull
  ensures res.Public? ==> res.p.pub_label == JNull
  ensures res.Public? ==> res.p.pub_table == (match ppTable case Missing => JStr(U("NAIC-RBC-ACTION-LEVELS-2024")) case Present(v) => if v.JNull? then JStr(U("NAIC-RBC-ACTION-LEVELS-2024")) else v)
  ensures res.Public? ==> res.p.pub_note == "Private-input node: tier is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs."
{
  if !priv {
    res := Public(Pub(JNull, JNull, PubTableOf(ppTable), NOTE));
  } else if !SaltOk(salt) {
    res := Refused(SALT_MESSAGE);
  } else if OutsideNum(tacIn) || OutsideNum(aclIn) {
    res := Outside;
  } else {
    var tac := TacOf(ciIsObj, tacIn);
    var acl := AclOf(ciIsObj, aclIn);
    var code := if !(acl > 0.0) then "MANDATORY_CONTROL" else if tac * 100.0 < (70.0 - 0.005) * acl then "MANDATORY_CONTROL" else if tac * 100.0 < (100.0 - 0.005) * acl then "AUTHORIZED_CONTROL" else if tac * 100.0 < (150.0 - 0.005) * acl then "REGULATORY_ACTION" else if tac * 100.0 < (200.0 - 0.005) * acl then "COMPANY_ACTION" else "NO_ACTION";
    var lbl := if !(acl > 0.0) then "Mandatory Control Level" else if tac * 100.0 < (70.0 - 0.005) * acl then "Mandatory Control Level" else if tac * 100.0 < (100.0 - 0.005) * acl then "Authorized Control Level" else if tac * 100.0 < (150.0 - 0.005) * acl then "Regulatory Action Level" else if tac * 100.0 < (200.0 - 0.005) * acl then "Company Action Level" else "No Action Level";
    var dsc := if !(acl > 0.0) then "Regulatory takeover authority. State must take action to protect policyholders." else if tac * 100.0 < (70.0 - 0.005) * acl then "Regulatory takeover authority. State must take action to protect policyholders." else if tac * 100.0 < (100.0 - 0.005) * acl then "State authorized but not required to take control." else if tac * 100.0 < (150.0 - 0.005) * acl then "Detailed corrective action plan required; state can examine/require action." else if tac * 100.0 < (200.0 - 0.005) * acl then "Company must file RBC plan with comprehensive corrective strategy." else "Above 200% ACL — no NAIC regulatory action required.";
    res := Done(Out(code, lbl, dsc, TABLE_VERSION, BASIS, PII_NOTE, NOT_ADVICE));
  }
}

method TwinComputeFull(priv: bool, ciIsObj: bool, tacIn: NumIn, aclIn: NumIn, salt: JSlot, ppTable: JSlot) returns (res: Result)
{
  res := TwinCompute(priv, ciIsObj, tacIn, aclIn, salt, ppTable);
}

method AssertSpec(priv: bool, ciIsObj: bool, tacIn: NumIn, aclIn: NumIn, salt: JSlot, ppTable: JSlot)
{
  hide *;
  var res := TwinCompute(priv, ciIsObj, tacIn, aclIn, salt, ppTable);
  assert res.Outside? <==> (priv && (match salt case Missing => false case Present(x) => x.JStr? && |x.s| >= 64 && (forall i :: 0 <= i < |x.s| ==> (48 <= x.s[i] <= 57) || (65 <= x.s[i] <= 70) || (97 <= x.s[i] <= 102))) && ((match tacIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match aclIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false)));
  assert res.Refused? <==> (priv && !(match salt case Missing => false case Present(x) => x.JStr? && |x.s| >= 64 && (forall i :: 0 <= i < |x.s| ==> (48 <= x.s[i] <= 57) || (65 <= x.s[i] <= 70) || (97 <= x.s[i] <= 102))));
  assert res.Refused? ==> res.code == "salt must be a hex string of at least 256 bits (64 hex chars)";
  assert res.Public? <==> !priv;
  assert res.Done? ==> (var tac := if ciIsObj then (match tacIn case NFin(r) => r case _ => 0.0) else 0.0; var acl := if ciIsObj then (match aclIn case NFin(r) => r case _ => 0.0) else 0.0; res.o.action_level_code == (if !(acl > 0.0) then "MANDATORY_CONTROL" else if tac * 100.0 < (70.0 - 0.005) * acl then "MANDATORY_CONTROL" else if tac * 100.0 < (100.0 - 0.005) * acl then "AUTHORIZED_CONTROL" else if tac * 100.0 < (150.0 - 0.005) * acl then "REGULATORY_ACTION" else if tac * 100.0 < (200.0 - 0.005) * acl then "COMPANY_ACTION" else "NO_ACTION"));
  assert res.Done? ==> (var tac := if ciIsObj then (match tacIn case NFin(r) => r case _ => 0.0) else 0.0; var acl := if ciIsObj then (match aclIn case NFin(r) => r case _ => 0.0) else 0.0; res.o.action_level_label == (if !(acl > 0.0) then "Mandatory Control Level" else if tac * 100.0 < (70.0 - 0.005) * acl then "Mandatory Control Level" else if tac * 100.0 < (100.0 - 0.005) * acl then "Authorized Control Level" else if tac * 100.0 < (150.0 - 0.005) * acl then "Regulatory Action Level" else if tac * 100.0 < (200.0 - 0.005) * acl then "Company Action Level" else "No Action Level"));
  assert res.Done? ==> (var tac := if ciIsObj then (match tacIn case NFin(r) => r case _ => 0.0) else 0.0; var acl := if ciIsObj then (match aclIn case NFin(r) => r case _ => 0.0) else 0.0; res.o.action_level_description == (if !(acl > 0.0) then "Regulatory takeover authority. State must take action to protect policyholders." else if tac * 100.0 < (70.0 - 0.005) * acl then "Regulatory takeover authority. State must take action to protect policyholders." else if tac * 100.0 < (100.0 - 0.005) * acl then "State authorized but not required to take control." else if tac * 100.0 < (150.0 - 0.005) * acl then "Detailed corrective action plan required; state can examine/require action." else if tac * 100.0 < (200.0 - 0.005) * acl then "Company must file RBC plan with comprehensive corrective strategy." else "Above 200% ACL — no NAIC regulatory action required."));
  assert res.Done? ==> res.o.table_version == "NAIC-RBC-ACTION-LEVELS-2024";
  assert res.Done? ==> res.o.regulatory_basis == "NAIC RBC Model Laws #312 (life), #315 (P&C), #315H (health). Verdict proves the committed capital figures map to this action-level tier — the underlying dollar amounts are never disclosed (OCG Standard §25 ocg-private-input@1).";
  assert res.Done? ==> res.o.pii_note == "ZERO PII disclosed: total adjusted capital and authorized control level are a private witness, never present in policy_parameters or output_payload. Only the action-level tier is public.";
  assert res.Done? ==> res.o.not_legal_advice == "Not legal or actuarial advice. RBC action level determinations require review by a qualified actuary and the applicable state insurance department.";
  assert res.Public? ==> res.p.pub_code == JNull;
  assert res.Public? ==> res.p.pub_label == JNull;
  assert res.Public? ==> res.p.pub_table == (match ppTable case Missing => JStr(U("NAIC-RBC-ACTION-LEVELS-2024")) case Present(v) => if v.JNull? then JStr(U("NAIC-RBC-ACTION-LEVELS-2024")) else v);
  assert res.Public? ==> res.p.pub_note == "Private-input node: tier is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs.";
}

// ---- Witness lemmas ----

// Published figures: 300,000,000 against 100,000,000 is 300.00 percent, no action.
lemma WitnessNoAction()
  ensures 300000000.0 * 100.0 >= (200.0 - 0.005) * 100000000.0
  ensures HundrethsOf(300000000.0, 100000000.0) == 30000
{
}

// Published figures: 180,000,000 against 100,000,000 is 180.00 percent, company action.
lemma WitnessCompanyAction()
  ensures 180000000.0 * 100.0 >= (150.0 - 0.005) * 100000000.0 && 180000000.0 * 100.0 < (200.0 - 0.005) * 100000000.0
  ensures HundrethsOf(180000000.0, 100000000.0) == 18000
{
}

// The limits exactly on and just either side: 70.00 is authorized control, 69.99 is mandatory
// control, 100.00 is regulatory action, 150.00 is company action, 200.00 is no action.
lemma WitnessLimits()
  ensures 70.0 * 100.0 >= (70.0 - 0.005) * 100.0 && 70.0 * 100.0 < (100.0 - 0.005) * 100.0
  ensures 69.99 * 100.0 < (70.0 - 0.005) * 100.0
  ensures 99.99 * 100.0 >= (70.0 - 0.005) * 100.0 && 99.99 * 100.0 < (100.0 - 0.005) * 100.0
  ensures 100.0 * 100.0 >= (100.0 - 0.005) * 100.0 && 100.0 * 100.0 < (150.0 - 0.005) * 100.0
  ensures 149.99 * 100.0 < (150.0 - 0.005) * 100.0
  ensures 150.0 * 100.0 >= (150.0 - 0.005) * 100.0 && 150.0 * 100.0 < (200.0 - 0.005) * 100.0
  ensures 199.99 * 100.0 < (200.0 - 0.005) * 100.0
  ensures 200.0 * 100.0 >= (200.0 - 0.005) * 100.0
{
}

// Rounding lifts a ratio just below a limit onto it: 69.995 percent rounds half up to 70.00.
lemma WitnessRoundingLift()
  ensures HundrethsOf(69.995, 100.0) == 7000
  ensures 69.995 * 100.0 == (70.0 - 0.005) * 100.0
  ensures 69.995 * 100.0 >= (70.0 - 0.005) * 100.0 && 69.995 * 100.0 < (100.0 - 0.005) * 100.0
  ensures 69.994 * 100.0 < (70.0 - 0.005) * 100.0
  ensures HundrethsOf(69995.0, 100000.0) == 7000
{
}

// A zero or negative control level gives a zero ratio, which is mandatory control.
lemma WitnessZeroControlLevel()
  ensures HundrethsOf(100.0, 0.0) == 0
  ensures HundrethsOf(100.0, -5.0) == 0
  ensures !(0.0 > 0.0)
{
}

lemma WitnessSalt()
  ensures SaltOk(Present(JStr(seq(64, _ => 49))))
  ensures SaltOk(Present(JStr(seq(64, _ => 65))))
  ensures !SaltOk(Present(JStr(seq(63, _ => 49))))
  ensures !SaltOk(Present(JStr(seq(64, _ => 103))))
  ensures !SaltOk(Missing)
  ensures !SaltOk(Present(JNull))
{
  var g := seq(64, _ => 103);
  assert |g| == 64 && g[0] == 103 && !HexChar(103);
}

lemma WitnessNoPrivateFigures()
  ensures PubTableOf(Missing) == JStr(U("NAIC-RBC-ACTION-LEVELS-2024"))
  ensures PubTableOf(Present(JNull)) == JStr(U("NAIC-RBC-ACTION-LEVELS-2024"))
  ensures PubTableOf(Present(JNum(5.0))) == JNum(5.0)
  ensures PubTableOf(Present(JStr(U("OTHER")))) == JStr(U("OTHER"))
{
}
