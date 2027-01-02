// art-227-validate-adverse-action-notice — Dafny model.
// Reg B §1002.9 + CFPB Circular 2023-03 + FCRA §615(a); exact single-line ensures.

datatype RawVal =
  | RVNull
  | RVBool(b: bool)
  | RVNum(nonzero: bool)
  | RVStr(s: string)
  | RVOther

datatype RawReason = RawReason(
  raw_val: RawVal,
  code_val: RawVal,
  source_val: RawVal
)

datatype ViolationItem = ViolationItem(code: string, rule: string, message: string)
datatype WarningItem =
  | WarnWithRule(code: string, rule: string, message: string)
  | WarnNoRule(code: string, message: string)

datatype Input = Input(
  reasons_val: RawVal,
  reasons: seq<RawReason>,
  action_taken: RawVal,
  reason_code_source: RawVal,
  credit_score_used: RawVal,
  notice_includes_creditor_name: RawVal,
  notice_includes_action_taken: RawVal,
  notice_includes_date: RawVal,
  notice_includes_fcra_rights: RawVal,
  notice_includes_credit_bureau_info: RawVal,
  notice_includes_right_to_copy: RawVal,
  notice_includes_dispute_right: RawVal
)

datatype Output = Output(
  indeterminate: bool,
  compliant: bool,
  violation_count: nat,
  warning_count: nat,
  violations: seq<ViolationItem>,
  warnings: seq<WarningItem>,
  reason_count: nat,
  reason_count_valid: bool,
  fcra_required: bool,
  fcra_violations: nat,
  action_taken: string,
  credit_score_used: bool,
  compliance_score_x10000: int,
  verdict: string,
  missing_required_fields: seq<string>,
  regulatory_basis: string,
  table_version: string,
  table_source: string,
  pii_note: string
)

const REGULATORY_BASIS: string := "Reg B §1002.9(a)(2)(i) (12 CFR Part 1002); ECOA 15 USC §1691(d); FCRA §615(a) 15 USC §1681m(a); CFPB Circular 2022-03; CFPB Circular 2023-03"
const TABLE_VERSION: string := "REG-B-ADVERSE-ACTION-2024-CFPB-CIRC-2023-03"
const TABLE_SOURCE: string := "CFPB Circular 2022-03 (Aug 2022); CFPB Circular 2023-03 (Sep 2023); 12 CFR §1002.9; 15 USC §1681m"
const PII_NOTE: string := "All inputs are processed locally in your browser. No data is transmitted. Do not enter real personal data."

function IsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (11 as char) || c == (12 as char) || c == (160 as char)
}

function TrimLeft(s: string): string
{
  if |s| == 0 then ""
  else if IsWs(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: string): string
{
  if |s| == 0 then ""
  else if IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function TrimStr(s: string): string
{
  TrimRight(TrimLeft(s))
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function ToLowerStr(s: string): string
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

function IsTruthy(v: RawVal): bool
{
  match v
  case RVNull => false
  case RVBool(b) => b
  case RVNum(nz) => nz
  case RVStr(s) => |s| > 0
  case RVOther => true
}

function SafeStr(v: RawVal): string
{
  match v
  case RVStr(s) => TrimStr(s)
  case _ => ""
}

function SafeBool(v: RawVal): bool
{
  match v
  case RVBool(b) => b
  case _ => false
}

function IsFilled(v: RawVal): bool
{
  match v
  case RVNull => false
  case RVStr(s) => TrimStr(s) != ""
  case _ => true
}

function NatToStr(n: nat): string
{
  if n < 10 then ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"][n]
  else NatToStr(n / 10) + ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"][n % 10]
}

function {:opaque} IsProhibitedVague(code: string): bool
  ensures IsProhibitedVague(code) == (code in {"z_other", "other", "z9", "z099", "z9_other", "unable_to_verify", "no_reason_given", "insufficient_data"})
{
  code in {
    "z_other", "other", "z9", "z099", "z9_other",
    "unable_to_verify", "no_reason_given", "insufficient_data"
  }
}

function {:opaque} IsValidReasonSource(src: string): bool
  ensures IsValidReasonSource(src) == (src in {"fico", "vantagescore", "ecoa_regulatory", "proprietary_documented"})
{
  src in {"fico", "vantagescore", "ecoa_regulatory", "proprietary_documented"}
}

function {:opaque} ComplianceScoreX10000(reasonCount: nat, violCount: nat): int
  ensures ComplianceScoreX10000(reasonCount, violCount) == (if reasonCount == 0 then 0 else (60000 + violCount + 3) / (2 * (violCount + 3)))
{
  if reasonCount == 0 then 0
  else
    var den := violCount + 3;
    (60000 + den) / (2 * den)
}

function CapReasons(rs: seq<RawReason>): seq<RawReason>
{
  if |rs| > 8 then rs[..8] else rs
}

function EffectiveReasonCode(r: RawReason): string
{
  ToLowerStr(SafeStr(if IsTruthy(r.code_val) then r.code_val else r.raw_val))
}

function EffectiveReasonSource(r: RawReason, defSrc: string): string
{
  ToLowerStr(if IsTruthy(r.source_val) then SafeStr(r.source_val) else defSrc)
}

function ResolveActionTaken(inp: Input): string
{
  SafeStr(if IsTruthy(inp.action_taken) then inp.action_taken else RVStr("denied"))
}

function ResolveDefaultSource(inp: Input): string
{
  SafeStr(if IsTruthy(inp.reason_code_source) then inp.reason_code_source else RVStr("fico"))
}

function ReasonViolations(rs: seq<RawReason>): seq<ViolationItem>
{
  if |rs| == 0 then []
  else
    var idx := |rs|;
    var code := EffectiveReasonCode(rs[idx - 1]);
    ReasonViolations(rs[..idx - 1]) +
    (if IsProhibitedVague(code) then
      [ViolationItem(
        "CFPB_CIRC_2023_03_VAGUE_REASON",
        "CFPB Circular 2023-03",
        "Reason code '" + code + "' at position " + NatToStr(idx) + " is a prohibited vague/checklist code under CFPB Circular 2023-03."
      )]
    else [])
}

function ReasonWarnings(rs: seq<RawReason>, defSrc: string): seq<WarningItem>
{
  if |rs| == 0 then []
  else
    var idx := |rs|;
    var src := EffectiveReasonSource(rs[idx - 1], defSrc);
    ReasonWarnings(rs[..idx - 1], defSrc) +
    (if !IsValidReasonSource(src) then
      [WarnNoRule(
        "REASON_SOURCE_UNKNOWN",
        "Reason at position " + NatToStr(idx) + " has unrecognized source '" + src + "'; confirm it maps to a public reason-code registry."
      )]
    else [])
}

function ExpectedMissingFields(inp: Input): seq<string>
{
  (if !IsFilled(inp.action_taken) then ["action_taken"] else []) +
  (if !IsFilled(inp.credit_score_used) then ["credit_score_used"] else []) +
  (if !IsFilled(inp.notice_includes_action_taken) then ["notice_includes_action_taken"] else []) +
  (if !IsFilled(inp.notice_includes_credit_bureau_info) then ["notice_includes_credit_bureau_info"] else []) +
  (if !IsFilled(inp.notice_includes_creditor_name) then ["notice_includes_creditor_name"] else []) +
  (if !IsFilled(inp.notice_includes_date) then ["notice_includes_date"] else []) +
  (if !IsFilled(inp.notice_includes_dispute_right) then ["notice_includes_dispute_right"] else []) +
  (if !IsFilled(inp.notice_includes_fcra_rights) then ["notice_includes_fcra_rights"] else []) +
  (if !IsFilled(inp.notice_includes_right_to_copy) then ["notice_includes_right_to_copy"] else []) +
  (if !IsFilled(inp.reason_code_source) then ["reason_code_source"] else []) +
  (if !IsFilled(inp.reasons_val) then ["reasons"] else [])
}

method {:isolate_assertions} TwinCompute(inp: Input) returns (o: Output)
  ensures o.reason_count == (if |inp.reasons| > 8 then 8 else |inp.reasons|)
  ensures o.reason_count_valid == (1 <= o.reason_count <= 4)
  ensures o.fcra_required == SafeBool(inp.credit_score_used)
  ensures o.fcra_violations == (if SafeBool(inp.credit_score_used) then (if !SafeBool(inp.notice_includes_credit_bureau_info) then 1 else 0) + (if !SafeBool(inp.notice_includes_right_to_copy) then 1 else 0) + (if !SafeBool(inp.notice_includes_dispute_right) then 1 else 0) else 0)
  ensures o.violations == (if |CapReasons(inp.reasons)| == 0 then [ViolationItem("REGB_NO_REASONS", "Reg B §1002.9(a)(2)", "Notice must state specific reasons for adverse action.")] else []) + ReasonViolations(CapReasons(inp.reasons)) + (if !SafeBool(inp.notice_includes_creditor_name) then [ViolationItem("REGB_MISSING_CREDITOR_NAME", "Reg B §1002.9(a)(2)(i)", "Notice must include creditor name and address.")] else []) + (if !SafeBool(inp.notice_includes_action_taken) then [ViolationItem("REGB_MISSING_ACTION_TAKEN", "Reg B §1002.9(a)(2)(i)", "Notice must state the action taken.")] else []) + (if !SafeBool(inp.notice_includes_date) then [ViolationItem("REGB_MISSING_DATE", "Reg B §1002.9(a)(2)(i)", "Notice must include the date of the action.")] else []) + (if SafeBool(inp.credit_score_used) && !SafeBool(inp.notice_includes_credit_bureau_info) then [ViolationItem("FCRA_615A_MISSING_CRA_INFO", "FCRA §615(a)", "Credit report was used; notice must include CRA name, address, and phone number.")] else []) + (if SafeBool(inp.credit_score_used) && !SafeBool(inp.notice_includes_right_to_copy) then [ViolationItem("FCRA_615A_MISSING_FREE_COPY_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to free copy within 60 days.")] else []) + (if SafeBool(inp.credit_score_used) && !SafeBool(inp.notice_includes_dispute_right) then [ViolationItem("FCRA_615A_MISSING_DISPUTE_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to dispute inaccurate information with CRA.")] else [])
  ensures o.warnings == (if |CapReasons(inp.reasons)| > 4 then [WarnWithRule("REGB_REASON_COUNT_EXCEEDED", "Reg B §1002.9(b)(2), comment 9(b)(2)-1", "Official comment 9(b)(2)-1: the regulation does not mandate a specific number of reasons, but disclosure of more than four reasons is not likely to be helpful to the applicant; notice lists " + NatToStr(|CapReasons(inp.reasons)|) + ".")] else []) + ReasonWarnings(CapReasons(inp.reasons), ResolveDefaultSource(inp))
  ensures o.violation_count == |o.violations|
  ensures o.warning_count == |o.warnings|
  ensures o.indeterminate == (|ExpectedMissingFields(inp)| > 0 && o.violation_count == 0)
  ensures o.compliant == (!o.indeterminate && o.violation_count == 0)
  ensures o.verdict == (if o.indeterminate then "INDETERMINATE" else "")
  ensures o.missing_required_fields == (if o.indeterminate then ExpectedMissingFields(inp) else [])
  ensures o.action_taken == (if IsTruthy(inp.action_taken) then SafeStr(inp.action_taken) else "denied")
  ensures o.credit_score_used == SafeBool(inp.credit_score_used)
  ensures o.compliance_score_x10000 == (if o.reason_count == 0 then 0 else (60000 + o.violation_count + 3) / (2 * (o.violation_count + 3)))
  ensures o.regulatory_basis == "Reg B §1002.9(a)(2)(i) (12 CFR Part 1002); ECOA 15 USC §1691(d); FCRA §615(a) 15 USC §1681m(a); CFPB Circular 2022-03; CFPB Circular 2023-03"
  ensures o.table_version == "REG-B-ADVERSE-ACTION-2024-CFPB-CIRC-2023-03"
  ensures o.table_source == "CFPB Circular 2022-03 (Aug 2022); CFPB Circular 2023-03 (Sep 2023); 12 CFR §1002.9; 15 USC §1681m"
  ensures o.pii_note == "All inputs are processed locally in your browser. No data is transmitted. Do not enter real personal data."
{
  var rs := CapReasons(inp.reasons);
  var rc := |rs|;
  var actionTaken := if IsTruthy(inp.action_taken) then SafeStr(inp.action_taken) else "denied";
  var defSrc := if IsTruthy(inp.reason_code_source) then SafeStr(inp.reason_code_source) else "fico";
  var csUsed := SafeBool(inp.credit_score_used);
  var incCreditor := SafeBool(inp.notice_includes_creditor_name);
  var incAction := SafeBool(inp.notice_includes_action_taken);
  var incDate := SafeBool(inp.notice_includes_date);
  var incCra := SafeBool(inp.notice_includes_credit_bureau_info);
  var incCopy := SafeBool(inp.notice_includes_right_to_copy);
  var incDispute := SafeBool(inp.notice_includes_dispute_right);

  var vPre: seq<ViolationItem> := if rc == 0 then [ViolationItem("REGB_NO_REASONS", "Reg B §1002.9(a)(2)", "Notice must state specific reasons for adverse action.")] else [];
  var wPre: seq<WarningItem> := if rc > 4 then [WarnWithRule("REGB_REASON_COUNT_EXCEEDED", "Reg B §1002.9(b)(2), comment 9(b)(2)-1", "Official comment 9(b)(2)-1: the regulation does not mandate a specific number of reasons, but disclosure of more than four reasons is not likely to be helpful to the applicant; notice lists " + NatToStr(rc) + ".")] else [];
  var viols: seq<ViolationItem> := vPre;
  var warns: seq<WarningItem> := wPre;

  var i := 0;
  while i < rc
    invariant 0 <= i <= rc
    invariant viols == vPre + ReasonViolations(rs[..i])
    invariant warns == wPre + ReasonWarnings(rs[..i], defSrc)
  {
    assert rs[..i + 1][..i] == rs[..i];
    var r := rs[i];
    var code := ToLowerStr(SafeStr(if IsTruthy(r.code_val) then r.code_val else r.raw_val));
    if IsProhibitedVague(code) {
      viols := viols + [ViolationItem(
        "CFPB_CIRC_2023_03_VAGUE_REASON",
        "CFPB Circular 2023-03",
        "Reason code '" + code + "' at position " + NatToStr(i + 1) + " is a prohibited vague/checklist code under CFPB Circular 2023-03."
      )];
    }
    var src := ToLowerStr(if IsTruthy(r.source_val) then SafeStr(r.source_val) else defSrc);
    if !IsValidReasonSource(src) {
      warns := warns + [WarnNoRule(
        "REASON_SOURCE_UNKNOWN",
        "Reason at position " + NatToStr(i + 1) + " has unrecognized source '" + src + "'; confirm it maps to a public reason-code registry."
      )];
    }
    i := i + 1;
  }
  assert rs[..rc] == rs;

  var v0 := viols;
  if !incCreditor { viols := viols + [ViolationItem("REGB_MISSING_CREDITOR_NAME", "Reg B §1002.9(a)(2)(i)", "Notice must include creditor name and address.")]; }
  var v1 := v0 + (if !incCreditor then [ViolationItem("REGB_MISSING_CREDITOR_NAME", "Reg B §1002.9(a)(2)(i)", "Notice must include creditor name and address.")] else []);
  assert viols == v1;
  if !incAction { viols := viols + [ViolationItem("REGB_MISSING_ACTION_TAKEN", "Reg B §1002.9(a)(2)(i)", "Notice must state the action taken.")]; }
  var v2 := v1 + (if !incAction then [ViolationItem("REGB_MISSING_ACTION_TAKEN", "Reg B §1002.9(a)(2)(i)", "Notice must state the action taken.")] else []);
  assert viols == v2;
  if !incDate { viols := viols + [ViolationItem("REGB_MISSING_DATE", "Reg B §1002.9(a)(2)(i)", "Notice must include the date of the action.")]; }
  var v3 := v2 + (if !incDate then [ViolationItem("REGB_MISSING_DATE", "Reg B §1002.9(a)(2)(i)", "Notice must include the date of the action.")] else []);
  assert viols == v3;

  var fcraV: nat := 0;
  if csUsed {
    if !incCra { viols := viols + [ViolationItem("FCRA_615A_MISSING_CRA_INFO", "FCRA §615(a)", "Credit report was used; notice must include CRA name, address, and phone number.")]; fcraV := fcraV + 1; }
    if !incCopy { viols := viols + [ViolationItem("FCRA_615A_MISSING_FREE_COPY_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to free copy within 60 days.")]; fcraV := fcraV + 1; }
    if !incDispute { viols := viols + [ViolationItem("FCRA_615A_MISSING_DISPUTE_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to dispute inaccurate information with CRA.")]; fcraV := fcraV + 1; }
  }
  var v4 := v3 + (if csUsed && !incCra then [ViolationItem("FCRA_615A_MISSING_CRA_INFO", "FCRA §615(a)", "Credit report was used; notice must include CRA name, address, and phone number.")] else []);
  var v5 := v4 + (if csUsed && !incCopy then [ViolationItem("FCRA_615A_MISSING_FREE_COPY_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to free copy within 60 days.")] else []);
  var v6 := v5 + (if csUsed && !incDispute then [ViolationItem("FCRA_615A_MISSING_DISPUTE_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to dispute inaccurate information with CRA.")] else []);
  assert viols == v6;

  var mf: seq<string> := [];
  if !IsFilled(inp.action_taken) { mf := mf + ["action_taken"]; }
  var m1 := if !IsFilled(inp.action_taken) then ["action_taken"] else [];
  assert mf == m1;
  if !IsFilled(inp.credit_score_used) { mf := mf + ["credit_score_used"]; }
  var m2 := m1 + (if !IsFilled(inp.credit_score_used) then ["credit_score_used"] else []);
  assert mf == m2;
  if !IsFilled(inp.notice_includes_action_taken) { mf := mf + ["notice_includes_action_taken"]; }
  var m3 := m2 + (if !IsFilled(inp.notice_includes_action_taken) then ["notice_includes_action_taken"] else []);
  assert mf == m3;
  if !IsFilled(inp.notice_includes_credit_bureau_info) { mf := mf + ["notice_includes_credit_bureau_info"]; }
  var m4 := m3 + (if !IsFilled(inp.notice_includes_credit_bureau_info) then ["notice_includes_credit_bureau_info"] else []);
  assert mf == m4;
  if !IsFilled(inp.notice_includes_creditor_name) { mf := mf + ["notice_includes_creditor_name"]; }
  var m5 := m4 + (if !IsFilled(inp.notice_includes_creditor_name) then ["notice_includes_creditor_name"] else []);
  assert mf == m5;
  if !IsFilled(inp.notice_includes_date) { mf := mf + ["notice_includes_date"]; }
  var m6 := m5 + (if !IsFilled(inp.notice_includes_date) then ["notice_includes_date"] else []);
  assert mf == m6;
  if !IsFilled(inp.notice_includes_dispute_right) { mf := mf + ["notice_includes_dispute_right"]; }
  var m7 := m6 + (if !IsFilled(inp.notice_includes_dispute_right) then ["notice_includes_dispute_right"] else []);
  assert mf == m7;
  if !IsFilled(inp.notice_includes_fcra_rights) { mf := mf + ["notice_includes_fcra_rights"]; }
  var m8 := m7 + (if !IsFilled(inp.notice_includes_fcra_rights) then ["notice_includes_fcra_rights"] else []);
  assert mf == m8;
  if !IsFilled(inp.notice_includes_right_to_copy) { mf := mf + ["notice_includes_right_to_copy"]; }
  var m9 := m8 + (if !IsFilled(inp.notice_includes_right_to_copy) then ["notice_includes_right_to_copy"] else []);
  assert mf == m9;
  if !IsFilled(inp.reason_code_source) { mf := mf + ["reason_code_source"]; }
  var m10 := m9 + (if !IsFilled(inp.reason_code_source) then ["reason_code_source"] else []);
  assert mf == m10;
  if !IsFilled(inp.reasons_val) { mf := mf + ["reasons"]; }
  var m11 := m10 + (if !IsFilled(inp.reasons_val) then ["reasons"] else []);
  assert mf == m11;
  assert mf == ExpectedMissingFields(inp);

  var indet := |mf| > 0 && |viols| == 0;
  var comp := !indet && |viols| == 0;
  var score := ComplianceScoreX10000(rc, |viols|);
  var verd := if indet then "INDETERMINATE" else "";

  o := Output(
    indet, comp, |viols|, |warns|, viols, warns,
    rc, 1 <= rc <= 4, csUsed, fcraV,
    actionTaken, csUsed, score, verd,
    if indet then mf else [],
    REGULATORY_BASIS, TABLE_VERSION, TABLE_SOURCE, PII_NOTE
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.reason_count == (if |inp.reasons| > 8 then 8 else |inp.reasons|);
  assert o.reason_count_valid == (1 <= o.reason_count <= 4);
  assert o.indeterminate == (|ExpectedMissingFields(inp)| > 0 && o.violation_count == 0);
  assert o.action_taken == (if IsTruthy(inp.action_taken) then SafeStr(inp.action_taken) else "denied");
  assert o.regulatory_basis == REGULATORY_BASIS;
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.pii_note == PII_NOTE;
}

lemma WitnessComplianceScore()
  ensures ComplianceScoreX10000(1, 0) == 10000 && ComplianceScoreX10000(1, 1) == 7500 && ComplianceScoreX10000(0, 1) == 0
{}

lemma WitnessVagueCodes()
  ensures IsProhibitedVague("z_other") && IsProhibitedVague("insufficient_data") && !IsProhibitedVague("dti_high")
{}

lemma WitnessNormalization()
  ensures EffectiveReasonCode(RawReason(RVStr(" Z9 "), RVNull, RVNull)) == "z9"
  ensures EffectiveReasonCode(RawReason(RVOther, RVStr("Z9"), RVNull)) == "z9"
  ensures !IsFilled(RVNull) && !IsFilled(RVStr("  ")) && IsFilled(RVStr("x"))
{
  assert TrimLeft(" Z9 ") == "Z9 ";
  assert TrimRight("Z9 ") == "Z9";
  assert TrimStr(" Z9 ") == "Z9";
  assert ToLowerStr("Z9") == "z9";
  assert TrimLeft("  ") == "";
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.reason_count == (if |inp.reasons| > 8 then 8 else |inp.reasons|);
  assert o.reason_count_valid == (1 <= o.reason_count <= 4);
  assert o.fcra_required == SafeBool(inp.credit_score_used);
  assert o.fcra_violations == (if SafeBool(inp.credit_score_used) then (if !SafeBool(inp.notice_includes_credit_bureau_info) then 1 else 0) + (if !SafeBool(inp.notice_includes_right_to_copy) then 1 else 0) + (if !SafeBool(inp.notice_includes_dispute_right) then 1 else 0) else 0);
  assert o.violations == (if |CapReasons(inp.reasons)| == 0 then [ViolationItem("REGB_NO_REASONS", "Reg B §1002.9(a)(2)", "Notice must state specific reasons for adverse action.")] else []) + ReasonViolations(CapReasons(inp.reasons)) + (if !SafeBool(inp.notice_includes_creditor_name) then [ViolationItem("REGB_MISSING_CREDITOR_NAME", "Reg B §1002.9(a)(2)(i)", "Notice must include creditor name and address.")] else []) + (if !SafeBool(inp.notice_includes_action_taken) then [ViolationItem("REGB_MISSING_ACTION_TAKEN", "Reg B §1002.9(a)(2)(i)", "Notice must state the action taken.")] else []) + (if !SafeBool(inp.notice_includes_date) then [ViolationItem("REGB_MISSING_DATE", "Reg B §1002.9(a)(2)(i)", "Notice must include the date of the action.")] else []) + (if SafeBool(inp.credit_score_used) && !SafeBool(inp.notice_includes_credit_bureau_info) then [ViolationItem("FCRA_615A_MISSING_CRA_INFO", "FCRA §615(a)", "Credit report was used; notice must include CRA name, address, and phone number.")] else []) + (if SafeBool(inp.credit_score_used) && !SafeBool(inp.notice_includes_right_to_copy) then [ViolationItem("FCRA_615A_MISSING_FREE_COPY_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to free copy within 60 days.")] else []) + (if SafeBool(inp.credit_score_used) && !SafeBool(inp.notice_includes_dispute_right) then [ViolationItem("FCRA_615A_MISSING_DISPUTE_RIGHT", "FCRA §615(a)", "Credit report was used; notice must state right to dispute inaccurate information with CRA.")] else []);
  assert o.warnings == (if |CapReasons(inp.reasons)| > 4 then [WarnWithRule("REGB_REASON_COUNT_EXCEEDED", "Reg B §1002.9(b)(2), comment 9(b)(2)-1", "Official comment 9(b)(2)-1: the regulation does not mandate a specific number of reasons, but disclosure of more than four reasons is not likely to be helpful to the applicant; notice lists " + NatToStr(|CapReasons(inp.reasons)|) + ".")] else []) + ReasonWarnings(CapReasons(inp.reasons), ResolveDefaultSource(inp));
  assert o.violation_count == |o.violations|;
  assert o.warning_count == |o.warnings|;
  assert o.indeterminate == (|ExpectedMissingFields(inp)| > 0 && o.violation_count == 0);
  assert o.compliant == (!o.indeterminate && o.violation_count == 0);
  assert o.verdict == (if o.indeterminate then "INDETERMINATE" else "");
  assert o.missing_required_fields == (if o.indeterminate then ExpectedMissingFields(inp) else []);
  assert o.action_taken == (if IsTruthy(inp.action_taken) then SafeStr(inp.action_taken) else "denied");
  assert o.credit_score_used == SafeBool(inp.credit_score_used);
  assert o.compliance_score_x10000 == (if o.reason_count == 0 then 0 else (60000 + o.violation_count + 3) / (2 * (o.violation_count + 3)));
  assert o.regulatory_basis == "Reg B §1002.9(a)(2)(i) (12 CFR Part 1002); ECOA 15 USC §1691(d); FCRA §615(a) 15 USC §1681m(a); CFPB Circular 2022-03; CFPB Circular 2023-03";
  assert o.table_version == "REG-B-ADVERSE-ACTION-2024-CFPB-CIRC-2023-03";
  assert o.table_source == "CFPB Circular 2022-03 (Aug 2022); CFPB Circular 2023-03 (Sep 2023); 12 CFR §1002.9; 15 USC §1681m";
  assert o.pii_note == "All inputs are processed locally in your browser. No data is transmitted. Do not enter real personal data.";
}
