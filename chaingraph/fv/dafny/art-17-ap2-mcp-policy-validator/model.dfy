// art-17-ap2-mcp-policy-validator: exact model of compute(), the Policy Mandate field-set validator.
// The raw input arrives tagged: numbers as their JavaScript string form, text as code points.
// Scores are kept in eighteenths of a point: 110 per required field, 180 for a listed mandate_type,
// 90 for each 5-point term, 27 per valid date (cap 90). Score = (clamped + 9) / 18.
// Out of domain: text with an unpaired surrogate, a value whose string conversion meets an object
// with its own toString member, and a 60-unit cut that splits a surrogate pair.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JOdd
           | JArr(items: seq<J>) | JObj(keys: seq<seq<char>>, vals: seq<J>)

datatype Row = Row(field: seq<char>, status: seq<char>, detail: seq<char>)

datatype Out = Out(
  validated_payload_tool_id: J,
  compliance_score: int,
  deprecated_fields_found: seq<seq<char>>,
  agent_deployment_recommended: bool,
  field_results: seq<Row>,
  note: seq<char>
)

const RequiredNames: seq<seq<char>> := ["mandate_id", "issued_at", "issued_by", "tool_id", "tool_version", "mandate_type", "jurisdiction", "payload", "audit_metadata"]
const MandateTypes: seq<seq<char>> := ["payment_policy", "aml_rule", "kyc_requirement", "routing_policy", "compliance_control", "risk_parameter", "credit_assessment", "fx_policy", "scheme_rule", "disclosure_template", "fee_schedule_mandate", "velocity_rule_mandate", "incident_classification_mandate", "routing_policy_mandate", "agent_guardrail_mandate"]
const DeprecatedNames: seq<seq<char>> := ["output_payload", "audit_signature", "policy_parameters", "ap2_version_1_0_0"]
const AuditKeys: seq<seq<char>> := ["client_side_executed", "zero_pii_verified", "deterministic_run"]
const DateKeys: seq<seq<char>> := ["issued_at", "valid_from", "valid_until", "last_reviewed"]
const RetiredDetail: seq<char> := "ap2_version is retired and ignored (CONTRACT 3.1, A3.2); its value is not validated and carries no penalty. Remove it."
const NoteText: seq<char> := "Validates a caller-supplied payload against the AINumbers Unified Build Contract v1.0 Policy Mandate field set. Distinct from Google\U{2019}s external AP2 payments protocol."

function Lookup(ks: seq<seq<char>>, vs: seq<J>, k: seq<char>): (r: J)
  decreases |ks|
{
  if |ks| == 0 || |vs| == 0 then JUndef else if ks[0] == k then vs[0] else Lookup(ks[1..], vs[1..], k)
}

function Get(o: J, k: seq<char>): J
{
  if o.JObj? then Lookup(o.keys, o.vals, k) else JUndef
}

predicate Has(o: J, k: seq<char>)
{
  o.JObj? && k in o.keys
}

function PayloadOf(pp: J): J
{
  if Get(pp, "payload").JObj? then Get(pp, "payload") else JObj([], [])
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => s != ""
  case _ => true
}

predicate Clean(v: J)
  decreases v
{
  match v
  case JOdd => false
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Clean(xs[i])
  case JObj(_, vs) => forall i :: 0 <= i < |vs| ==> Clean(vs[i])
  case _ => true
}

// true when the JavaScript string conversion of v does not throw
predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(ks, _) => "toString" !in ks
  case _ => true
}

function Str(v: J): seq<char>
  decreases v, 0
{
  match v
  case JUndef => "undefined"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JOdd => ""
  case JArr(xs) => Join(xs, ",")
  case JObj(_, _) => "[object Object]"
}

function Join(xs: seq<J>, sep: seq<char>): seq<char>
  decreases xs, 1
{
  if |xs| == 0 then ""
  else
    var head := if xs[0].JUndef? || xs[0].JNull? then "" else Str(xs[0]);
    if |xs| == 1 then head else head + sep + Join(xs[1..], sep)
}

function Digit(d: int): char
  requires 0 <= d <= 9
{
  "0123456789"[d]
}

function NatStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function Width(c: char): int
{
  if c as int >= 0x10000 then 2 else 1
}

function Units(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else Width(s[0]) + Units(s[1..])
}

// number of code points taken by a cut at `room` UTF-16 units
function Fit(s: seq<char>, room: int): (n: nat)
  decreases |s|
  ensures n <= |s|
{
  if |s| == 0 || Width(s[0]) > room then 0 else 1 + Fit(s[1..], room - Width(s[0]))
}

predicate CutSplits(s: seq<char>)
{
  Units(s) > 60 && Units(s[..Fit(s, 60)]) != 60
}

function Quoted(s: seq<char>): seq<char>
{
  "\"" + s[..Fit(s, 60)] + (if Units(s) > 60 then "\U{2026}" else "") + "\""
}

predicate Present(obj: J, k: seq<char>)
{
  Has(obj, k) && !Get(obj, k).JNull? && !(Get(obj, k).JStr? && Get(obj, k).s == "")
}

predicate IsObject(v: J)
{
  v.JArr? || v.JObj?
}

function KeyCount(v: J): nat
{
  if v.JArr? then |v.items| else if v.JObj? then |v.keys| else 0
}

function FieldDetail(field: seq<char>, v: J): seq<char>
{
  if field == "jurisdiction" then (if v.JArr? then "Array: [" + Join(v.items, ", ") + "]" else Str(v))
  else if field == "payload" || field == "audit_metadata" then (if IsObject(v) then "Object with " + NatStr(KeyCount(v)) + " key(s)" else Str(v))
  else if v.JStr? then Quoted(v.s)
  else if IsObject(v) then "Object / Array"
  else Str(v)
}

predicate FieldSafe(field: seq<char>, v: J)
{
  if field == "jurisdiction" then (v.JArr? ==> Converts(v))
  else if field == "payload" || field == "audit_metadata" then true
  else v.JStr? ==> !CutSplits(v.s)
}

function RequiredRow(obj: J, i: int): Row
  requires 0 <= i < 9
{
  var f := RequiredNames[i];
  if Present(obj, f) then Row(f, "PASS", FieldDetail(f, Get(obj, f)))
  else Row(f, "MISSING", "Required field is missing. Add \"" + f + "\" to your AP2 payload.")
}

function RequiredRows(obj: J): seq<Row>
{
  seq(9, i requires 0 <= i < 9 => RequiredRow(obj, i))
}

function RetiredRows(obj: J): seq<Row>
{
  if Has(obj, "ap2_version") then [Row("ap2_version", "WARN", RetiredDetail)] else []
}

predicate MandateValid(obj: J)
{
  var v := Get(obj, "mandate_type");
  Truthy(v) && v.JStr? && v.s in MandateTypes
}

function MandateRows(obj: J): seq<Row>
{
  var v := Get(obj, "mandate_type");
  if !Truthy(v) then []
  else if MandateValid(obj) then [Row("mandate_type (enum)", "PASS", "\"" + Str(v) + "\" is a valid mandate_type value.")]
  else [Row("mandate_type (enum)", "FAIL", "\"" + Str(v) + "\" is not a valid mandate_type. See valid values in schema reference.")]
}

predicate AuditIsObject(obj: J)
{
  var m := Get(obj, "audit_metadata");
  Truthy(m) && IsObject(m)
}

function AuditRow(m: J, i: int): Row
  requires 0 <= i < 3
{
  var v := Get(m, AuditKeys[i]);
  var name := "audit_metadata." + AuditKeys[i];
  if v == JBool(true) then Row(name, "PASS", "Set to true.")
  else if v == JBool(false) then Row(name, "FAIL", "Must be true for UBC compliance (currently false).")
  else Row(name, "MISSING", "Missing from audit_metadata.")
}

function TypeName(v: J): seq<char>
{
  if v.JStr? then "string" else if v.JNum? then "number" else if v.JBool? then "boolean" else "object"
}

function AuditRows(obj: J): seq<Row>
{
  var m := Get(obj, "audit_metadata");
  if AuditIsObject(obj) then [AuditRow(m, 0), AuditRow(m, 1), AuditRow(m, 2)]
  else if Truthy(m) then [Row("audit_metadata (structure)", "FAIL", "audit_metadata must be an object, not a " + TypeName(m))]
  else []
}

function AuditTrue(obj: J, i: int): int
  requires 0 <= i < 3
{
  if AuditIsObject(obj) && Get(Get(obj, "audit_metadata"), AuditKeys[i]) == JBool(true) then 1 else 0
}

function AuditCount(obj: J): int
{
  AuditTrue(obj, 0) + AuditTrue(obj, 1) + AuditTrue(obj, 2)
}

predicate Digits(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9'
}

predicate Offset(s: seq<char>)
{
  s == "" || s == "Z" ||
  (|s| == 6 && (s[0] == '+' || s[0] == '-') && Digits(s[1..3]) && s[3] == ':' && Digits(s[4..6]))
}

function DigitRun(s: seq<char>): (n: nat)
  decreases |s|
  ensures n <= |s|
{
  if |s| == 0 || !('0' <= s[0] <= '9') then 0 else 1 + DigitRun(s[1..])
}

predicate Zone(s: seq<char>)
{
  if |s| > 0 && s[0] == '.' then DigitRun(s[1..]) >= 1 && Offset(s[1 + DigitRun(s[1..])..])
  else Offset(s)
}

predicate IsoText(s: seq<char>)
{
  |s| >= 10 && Digits(s[0..4]) && s[4] == '-' && Digits(s[5..7]) && s[7] == '-' && Digits(s[8..10]) &&
  (|s| == 10 ||
   (|s| >= 19 && s[10] == 'T' && Digits(s[11..13]) && s[13] == ':' && Digits(s[14..16]) && s[16] == ':' && Digits(s[17..19]) && Zone(s[19..])))
}

predicate DateOk(obj: J, k: seq<char>)
{
  var v := Get(obj, k);
  v.JStr? && IsoText(v.s)
}

function DateRow(obj: J, k: seq<char>): seq<Row>
{
  var v := Get(obj, k);
  if !Truthy(v) then []
  else if DateOk(obj, k) then [Row(k + " (ISO 8601)", "PASS", "Valid ISO 8601: \"" + Str(v) + "\"")]
  else [Row(k + " (ISO 8601)", "FAIL", "\"" + Str(v) + "\" is not a valid ISO 8601 date/datetime.")]
}

function DateRows(obj: J): seq<Row>
{
  DateRow(obj, "issued_at") + DateRow(obj, "valid_from") + DateRow(obj, "valid_until") + DateRow(obj, "last_reviewed")
}

function DateOne(obj: J, k: seq<char>): int
{
  if DateOk(obj, k) then 1 else 0
}

function DateCount(obj: J): int
{
  DateOne(obj, "issued_at") + DateOne(obj, "valid_from") + DateOne(obj, "valid_until") + DateOne(obj, "last_reviewed")
}

predicate AgentOk(obj: J)
{
  var v := Get(obj, "agent_instructions");
  v.JArr? && |v.items| > 0
}

function AgentRows(obj: J): seq<Row>
{
  var v := Get(obj, "agent_instructions");
  if !Truthy(v) then []
  else if AgentOk(obj) then [Row("agent_instructions", "PASS", "Array with " + NatStr(|v.items|) + " instruction(s).")]
  else [Row("agent_instructions", "FAIL", "Must be a non-empty array of strings.")]
}

predicate TwoCaps(s: seq<char>)
{
  |s| == 2 && 'A' <= s[0] <= 'Z' && 'A' <= s[1] <= 'Z'
}

predicate JurisdictionOk(obj: J)
{
  var v := Get(obj, "jurisdiction");
  v.JArr? && |v.items| > 0 && forall i :: 0 <= i < |v.items| ==> TwoCaps(Str(v.items[i]))
}

function JurisdictionRows(obj: J): seq<Row>
{
  var v := Get(obj, "jurisdiction");
  if !Truthy(v) then []
  else if JurisdictionOk(obj) then [Row("jurisdiction (ISO 3166-1)", "PASS", "Valid country codes: " + Join(v.items, ", "))]
  else [Row("jurisdiction (ISO 3166-1)", "WARN", "Some jurisdiction values may not be ISO 3166-1 alpha-2 codes.")]
}

function Found(obj: J, i: int): seq<seq<char>>
  requires 0 <= i <= 4
  decreases 4 - i
{
  if i == 4 then [] else (if Has(obj, DeprecatedNames[i]) then [DeprecatedNames[i]] else []) + Found(obj, i + 1)
}

function DeprecatedRow(f: seq<char>): Row
{
  Row("\U{26A0} " + f + " (DEPRECATED)", "FAIL", "\"" + f + "\" is a deprecated AP2 field and must be removed. See UBC \U{00A7}3.1.")
}

function DeprecatedRows(found: seq<seq<char>>): seq<Row>
{
  seq(|found|, i requires 0 <= i < |found| => DeprecatedRow(found[i]))
}

function PresentOne(obj: J, i: int): int
  requires 0 <= i < 9
{
  if Present(obj, RequiredNames[i]) then 1 else 0
}

function PresentCount(obj: J): int
{
  PresentOne(obj, 0) + PresentOne(obj, 1) + PresentOne(obj, 2) + PresentOne(obj, 3) + PresentOne(obj, 4) + PresentOne(obj, 5) + PresentOne(obj, 6) + PresentOne(obj, 7) + PresentOne(obj, 8)
}

function Points(obj: J): int
{
  110 * PresentCount(obj)
  + (if MandateValid(obj) then 180 else 0)
  + 90 * AuditCount(obj)
  + (if 27 * DateCount(obj) > 90 then 90 else 27 * DateCount(obj))
  + (if AgentOk(obj) then 90 else 0)
  + (if JurisdictionOk(obj) then 90 else 0)
  - 90 * |Found(obj, 0)|
}

function ScoreOf(p: int): int
{
  if p < 0 then 0 else if p > 1800 then 100 else (p + 9) / 18
}

predicate InModel(pp: J)
{
  var obj := PayloadOf(pp);
  Clean(obj) &&
  (forall i :: 0 <= i < 9 ==> Present(obj, RequiredNames[i]) ==> FieldSafe(RequiredNames[i], Get(obj, RequiredNames[i]))) &&
  (Truthy(Get(obj, "mandate_type")) ==> Converts(Get(obj, "mandate_type"))) &&
  (forall i :: 0 <= i < 4 ==> Truthy(Get(obj, DateKeys[i])) ==> Converts(Get(obj, DateKeys[i]))) &&
  (Truthy(Get(obj, "jurisdiction")) ==> Converts(Get(obj, "jurisdiction")))
}

function ToolId(obj: J): J
{
  if Truthy(Get(obj, "tool_id")) then Get(obj, "tool_id") else JNull
}

method TwinCompute(pp: J) returns (ood: bool, o: Out)
  ensures ood == !InModel(pp)
  ensures o.validated_payload_tool_id == ToolId(PayloadOf(pp))
  ensures o.compliance_score == ScoreOf(Points(PayloadOf(pp)))
  ensures 0 <= o.compliance_score <= 100
  ensures o.deprecated_fields_found == Found(PayloadOf(pp), 0)
  ensures o.agent_deployment_recommended == (o.compliance_score >= 80)
  ensures o.field_results == RequiredRows(PayloadOf(pp)) + RetiredRows(PayloadOf(pp)) + MandateRows(PayloadOf(pp)) + AuditRows(PayloadOf(pp)) + DateRows(PayloadOf(pp)) + AgentRows(PayloadOf(pp)) + JurisdictionRows(PayloadOf(pp)) + DeprecatedRows(o.deprecated_fields_found)
  ensures o.note == NoteText
  ensures PayloadOf(pp) == JObj([], []) ==> o.compliance_score == 0 && |o.field_results| == 9 && o.validated_payload_tool_id == JNull
{
  var obj := PayloadOf(pp);
  ood := !InModel(pp);
  var found := Found(obj, 0);
  var score := ScoreOf(Points(obj));
  var rows := RequiredRows(obj) + RetiredRows(obj) + MandateRows(obj) + AuditRows(obj) + DateRows(obj) + AgentRows(obj) + JurisdictionRows(obj) + DeprecatedRows(found);
  o := Out(ToolId(obj), score, found, score >= 80, rows, NoteText);
}

method TwinComputeFull(pp: J) returns (ood: bool, o: Out)
{
  ood, o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var ood, o := TwinCompute(pp);
  assert ood == !InModel(pp);
  assert o.validated_payload_tool_id == ToolId(PayloadOf(pp));
  assert o.compliance_score == ScoreOf(Points(PayloadOf(pp)));
  assert 0 <= o.compliance_score <= 100;
  assert o.deprecated_fields_found == Found(PayloadOf(pp), 0);
  assert o.agent_deployment_recommended == (o.compliance_score >= 80);
  assert o.field_results == RequiredRows(PayloadOf(pp)) + RetiredRows(PayloadOf(pp)) + MandateRows(PayloadOf(pp)) + AuditRows(PayloadOf(pp)) + DateRows(PayloadOf(pp)) + AgentRows(PayloadOf(pp)) + JurisdictionRows(PayloadOf(pp)) + DeprecatedRows(o.deprecated_fields_found);
  assert o.note == NoteText;
  assert PayloadOf(pp) == JObj([], []) ==> o.compliance_score == 0 && |o.field_results| == 9 && o.validated_payload_tool_id == JNull;
}

// Weights of the score terms and the row each input shape produces.
lemma ScoreSteps()
  ensures ScoreOf(9 * 110) == 55
  ensures ScoreOf(180) == 10
  ensures ScoreOf(90) == 5
  ensures ScoreOf(27) == 2 && ScoreOf(54) == 3 && ScoreOf(81) == 5
  ensures ScoreOf(-360) == 0 && ScoreOf(2000) == 100
{
}

lemma DateFormat()
  ensures IsoText("2026-01-31")
  ensures IsoText("2026-01-31T10:20:30Z")
  ensures !IsoText("2026-1-31")
  ensures !IsoText("2026-01-31T10:20Z")
{
}

lemma DeprecatedRowText(f: seq<char>)
  ensures DeprecatedRow(f).status == "FAIL"
{
}
