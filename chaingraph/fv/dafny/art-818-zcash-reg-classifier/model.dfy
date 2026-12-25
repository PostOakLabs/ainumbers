// Privacy-feature coin regulatory treatment classifier model.

datatype OptStr = NoStr | BadStr | Str(s: string)
datatype OptBool = NoBool | BadBool | BoolVal(b: bool)

datatype EntityIn =
  | NoEntity
  | EntityIn(keys: seq<string>, role: OptStr, obliged_special: OptBool)

datatype PropsIn =
  | NoProps
  | PropsIn(
      keys: seq<string>,
      inbuilt_anon: OptBool,
      holders_ident: OptBool,
      tx_history_ident: OptBool,
      account_anon_or_obfusc: OptBool
    )

datatype Input =
  | NotAnObject
  | Input(
      keys: seq<string>,
      assessment_date: OptStr,
      coin_label: OptStr,
      entity: EntityIn,
      declared_properties: PropsIn
    )

datatype Refusal = Refusal(code: string, field: string, detail: string)

datatype RuleResult = RuleResult(
  rule_id: string,
  citation: string,
  applies_from: string,
  applies_from_citation: string,
  status: string,
  reason: string
)

datatype Output = Output(
  refused: bool,
  classification_scope: string,
  disclaimer: string,
  coin_label: string,
  assessment_date: string,
  declared_role: string,
  rules: seq<RuleResult>,
  rules_evaluated: nat,
  within_text_count: nat,
  not_yet_applicable_count: nat,
  refusals: seq<Refusal>,
  errors: seq<string>
)

const MICA_DATE_NUM: int := 20241230
const AMLR_DATE_NUM: int := 20270710
const AMLR_NO_DATE_NUM: int := 20290710

const MICA_DATE_STR: string := "2024-12-30"
const AMLR_DATE_STR: string := "2027-07-10"
const AMLR_NO_DATE_STR: string := "2029-07-10"

const LABEL_MAX: int := 64
const KEY_SCAN_MAX: int := 64

const DISCLAIMER: string := "technical documentation, not legal advice"
const SCOPE: string := "declared inputs placed against pinned Official Journal text; not a legal conclusion"

const R1_CITATION: string := "Regulation (EU) 2023/1114 Article 76(3)"
const R1_FROM_CIT: string := "Regulation (EU) 2023/1114 Article 149(2)"
const R2_CITATION: string := "Regulation (EU) 2024/1624 Article 79(1)"
const R2_FROM_CIT: string := "Regulation (EU) 2024/1624 Article 90"

const ROLES_DETAIL: string := "role must be one of casp_operating_trading_platform, casp_other, credit_or_financial_institution, other"

predicate IsDigit(c: char)
{
  '0' <= c <= '9'
}

function DigitVal(c: char): int
  requires IsDigit(c)
{
  (c as int) - ('0' as int)
}

function Parse2(a: char, b: char): int
  requires IsDigit(a) && IsDigit(b)
{
  DigitVal(a) * 10 + DigitVal(b)
}

function Parse4(a: char, b: char, c: char, d: char): int
  requires IsDigit(a) && IsDigit(b) && IsDigit(c) && IsDigit(d)
{
  DigitVal(a) * 1000 + DigitVal(b) * 100 + DigitVal(c) * 10 + DigitVal(d)
}

function DaysInMonth(y: int, m: int): int
{
  if m == 2 then
    if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else 31
}

predicate ValidDate(s: string)
{
  |s| == 10 &&
  IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
  s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) &&
  s[7] == '-' &&
  IsDigit(s[8]) && IsDigit(s[9]) &&
  var y := Parse4(s[0], s[1], s[2], s[3]);
  var m := Parse2(s[5], s[6]);
  var d := Parse2(s[8], s[9]);
  1900 <= y <= 2200 && 1 <= m <= 12 && 1 <= d <= DaysInMonth(y, m)
}

function DateToNum(s: string): int
  requires ValidDate(s)
{
  Parse4(s[0], s[1], s[2], s[3]) * 10000 + Parse2(s[5], s[6]) * 100 + Parse2(s[8], s[9])
}

predicate ValidLabel(s: string)
{
  1 <= |s| <= LABEL_MAX &&
  forall i {:trigger s[i]} :: 0 <= i < |s| ==> (s[i] as int) >= 32 && (s[i] as int) != 127
}

predicate ValidRole(r: string)
{
  r == "casp_operating_trading_platform" ||
  r == "casp_other" ||
  r == "credit_or_financial_institution" ||
  r == "other"
}

function TopKeysSet(): set<string>
{
  {"assessment_date", "coin_label", "declared_properties", "entity"}
}

function EntityKeysSet(): set<string>
{
  {"role", "obliged_entity_art_3_3_n_or_o"}
}

function PropKeysSet(): set<string>
{
  {
    "inbuilt_anonymisation_function",
    "holders_identifiable_by_platform_casp",
    "transaction_history_identifiable_by_platform_casp",
    "account_allows_anonymisation_or_obfuscation"
  }
}

function UnknownKeyRefusals(ks: seq<string>, allowed: set<string>, prefix: string): seq<Refusal>
{
  var cap := if |ks| > KEY_SCAN_MAX then KEY_SCAN_MAX else |ks|;
  UnknownKeyRefusalsPrefix(ks[..cap], allowed, prefix)
}

function UnknownKeyRefusalsPrefix(ks: seq<string>, allowed: set<string>, prefix: string): seq<Refusal>
{
  if |ks| == 0 then []
  else
    var prev := UnknownKeyRefusalsPrefix(ks[..|ks| - 1], allowed, prefix);
    var k := ks[|ks| - 1];
    if !(k in allowed) then prev + [Refusal("UNKNOWN_FIELD", prefix + k, "field is not part of the input schema")]
    else prev
}

function EntityRefusals(e: EntityIn): seq<Refusal>
{
  if e.NoEntity? then
    [Refusal("MISSING_OBJECT", "entity", "entity must be an object")]
  else
    UnknownKeyRefusals(e.keys, EntityKeysSet(), "entity.") +
    (if !(e.role.Str? && ValidRole(e.role.s)) then [Refusal("BAD_ROLE", "entity.role", ROLES_DETAIL)] else []) +
    (if e.obliged_special.BadBool? then [Refusal("NOT_BOOLEAN", "entity.obliged_entity_art_3_3_n_or_o", "must be true or false when present")] else [])
}

function PropsRefusals(p: PropsIn): seq<Refusal>
{
  if p.NoProps? then
    [Refusal("MISSING_OBJECT", "declared_properties", "declared_properties must be an object")]
  else
    UnknownKeyRefusals(p.keys, PropKeysSet(), "declared_properties.") +
    (if p.inbuilt_anon.BadBool? then [Refusal("NOT_BOOLEAN", "declared_properties.inbuilt_anonymisation_function", "must be true or false when present")] else []) +
    (if p.holders_ident.BadBool? then [Refusal("NOT_BOOLEAN", "declared_properties.holders_identifiable_by_platform_casp", "must be true or false when present")] else []) +
    (if p.tx_history_ident.BadBool? then [Refusal("NOT_BOOLEAN", "declared_properties.transaction_history_identifiable_by_platform_casp", "must be true or false when present")] else []) +
    (if p.account_anon_or_obfusc.BadBool? then [Refusal("NOT_BOOLEAN", "declared_properties.account_allows_anonymisation_or_obfuscation", "must be true or false when present")] else [])
}

function ValidateSpec(inp: Input): seq<Refusal>
{
  if inp.NotAnObject? then
    [Refusal("NOT_AN_OBJECT", "policy_parameters", "policy_parameters must be an object")]
  else
    UnknownKeyRefusals(inp.keys, TopKeysSet(), "") +
    (if !(inp.assessment_date.Str? && ValidDate(inp.assessment_date.s)) then [Refusal("BAD_DATE", "assessment_date", "assessment_date must be a real calendar date YYYY-MM-DD")] else []) +
    (if !(inp.coin_label.Str? && ValidLabel(inp.coin_label.s)) then [Refusal("BAD_LABEL", "coin_label", "coin_label must be a 1 to 64 character string without control characters")] else []) +
    EntityRefusals(inp.entity) +
    PropsRefusals(inp.declared_properties)
}

function OptBoolStr(x: OptBool): string
{
  if x == BoolVal(true) then "true"
  else if x == BoolVal(false) then "false"
  else "not declared"
}

function EvalR1Spec(dateNum: int, role: string, inbuilt: OptBool, holdersId: OptBool, txId: OptBool): RuleResult
{
  if dateNum < MICA_DATE_NUM then
    RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "NOT_YET_APPLICABLE",
      "assessment_date is before the date from which the text states the Regulation applies (" + MICA_DATE_STR + ")")
  else if role != "casp_operating_trading_platform" then
    RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "ROLE_NOT_ADDRESSED",
      "the paragraph addresses the operating rules of a trading platform for crypto-assets; the declared role is " + role)
  else if inbuilt != BoolVal(true) then
    RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "OUTSIDE_DECLARED_SCOPE",
      "inbuilt_anonymisation_function is " + OptBoolStr(inbuilt) + "; the paragraph is about crypto-assets that have an inbuilt anonymisation function")
  else if holdersId == BoolVal(true) && txId == BoolVal(true) then
    RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "WITHIN_TEXT_EXCEPTION_ON_DECLARED_INPUTS",
      "holders and transaction history are both declared identifiable by the platform operator, which is the condition in the paragraph's unless clause; the declaration is not verified here")
  else
    RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS",
      "inbuilt anonymisation function declared; holders identifiable is " + OptBoolStr(holdersId) + " and transaction history identifiable is " + OptBoolStr(txId) + ", so the unless clause is not declared met")
}

function EvalR2Spec(dateNum: int, role: string, special: OptBool, acctAnon: OptBool): RuleResult
{
  var isSpecial := special == BoolVal(true);
  var fromNum := if isSpecial then AMLR_NO_DATE_NUM else AMLR_DATE_NUM;
  var fromStr := if isSpecial then AMLR_NO_DATE_STR else AMLR_DATE_STR;
  if role == "other" then
    RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "ROLE_NOT_ADDRESSED",
      "the paragraph addresses credit institutions, financial institutions and crypto-asset service providers; the declared role is other")
  else if dateNum < fromNum then
    RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "NOT_YET_APPLICABLE",
      "assessment_date is before the date from which the text states the Regulation applies to this entity (" + fromStr + "); nothing here treats Article 79(1) as in force earlier")
  else if acctAnon != BoolVal(true) then
    RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "OUTSIDE_DECLARED_SCOPE",
      "account_allows_anonymisation_or_obfuscation is " + OptBoolStr(acctAnon))
  else
    RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS",
      "an account allowing anonymisation of the account holder, or anonymisation or increased obfuscation of transactions (including through anonymity-enhancing coins), is declared")
}

predicate IsWithinText(status: string)
{
  status == "WITHIN_TEXT_EXCEPTION_ON_DECLARED_INPUTS" ||
  status == "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS" ||
  status == "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS"
}

method ScanUnknownKeys(ks: seq<string>, allowed: set<string>, prefix: string) returns (res: seq<Refusal>)
  ensures res == UnknownKeyRefusals(ks, allowed, prefix)
{
  var cap := if |ks| > KEY_SCAN_MAX then KEY_SCAN_MAX else |ks|;
  res := [];
  var i := 0;
  while i < cap
    invariant 0 <= i <= cap
    invariant res == UnknownKeyRefusalsPrefix(ks[..i], allowed, prefix)
  {
    assert ks[..i + 1][..i] == ks[..i];
    if !(ks[i] in allowed) {
      res := res + [Refusal("UNKNOWN_FIELD", prefix + ks[i], "field is not part of the input schema")];
    }
    i := i + 1;
  }
  assert ks[..cap] == ks[..cap];
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.classification_scope == SCOPE && o.disclaimer == DISCLAIMER
  ensures o.refused == (|ValidateSpec(inp)| > 0)
  ensures o.refused ==> (o.coin_label == "" && o.assessment_date == "" && o.declared_role == "" && o.rules == [] && o.rules_evaluated == 0 && o.within_text_count == 0 && o.not_yet_applicable_count == 0 && o.refusals == ValidateSpec(inp) && o.errors == ["INPUT_REFUSED"])
  ensures !o.refused ==> (inp.Input? && inp.assessment_date.Str? && ValidDate(inp.assessment_date.s) && inp.coin_label.Str? && inp.entity.EntityIn? && inp.entity.role.Str? && inp.declared_properties.PropsIn?)
  ensures !o.refused ==> (o.coin_label == inp.coin_label.s && o.assessment_date == inp.assessment_date.s && o.declared_role == inp.entity.role.s && o.rules_evaluated == 2 && o.refusals == [])
  ensures !o.refused ==> o.rules == [EvalR1Spec(DateToNum(inp.assessment_date.s), inp.entity.role.s, inp.declared_properties.inbuilt_anon, inp.declared_properties.holders_ident, inp.declared_properties.tx_history_ident), EvalR2Spec(DateToNum(inp.assessment_date.s), inp.entity.role.s, inp.entity.obliged_special, inp.declared_properties.account_anon_or_obfusc)]
  ensures !o.refused ==> o.within_text_count == (if IsWithinText(o.rules[0].status) then 1 else 0) + (if IsWithinText(o.rules[1].status) then 1 else 0)
  ensures !o.refused ==> o.not_yet_applicable_count == (if o.rules[0].status == "NOT_YET_APPLICABLE" then 1 else 0) + (if o.rules[1].status == "NOT_YET_APPLICABLE" then 1 else 0)
  ensures !o.refused ==> o.errors == (if o.rules[0].status == "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS" then ["MICA_76_3_RESTRICTION_DECLARED"] else []) + (if o.rules[1].status == "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS" then ["AMLR_79_1_PROHIBITION_DECLARED"] else []) + (if o.rules[1].status == "NOT_YET_APPLICABLE" then ["AMLR_79_1_NOT_YET_APPLICABLE"] else [])
{
  if inp.NotAnObject? {
    o := Output(true, SCOPE, DISCLAIMER, "", "", "", [], 0, 0, 0,
      [Refusal("NOT_AN_OBJECT", "policy_parameters", "policy_parameters must be an object")], ["INPUT_REFUSED"]);
    return;
  }

  var refs := ScanUnknownKeys(inp.keys, TopKeysSet(), "");
  if !(inp.assessment_date.Str? && ValidDate(inp.assessment_date.s)) {
    refs := refs + [Refusal("BAD_DATE", "assessment_date", "assessment_date must be a real calendar date YYYY-MM-DD")];
  }
  if !(inp.coin_label.Str? && ValidLabel(inp.coin_label.s)) {
    refs := refs + [Refusal("BAD_LABEL", "coin_label", "coin_label must be a 1 to 64 character string without control characters")];
  }
  if inp.entity.NoEntity? {
    refs := refs + [Refusal("MISSING_OBJECT", "entity", "entity must be an object")];
  } else {
    var ek := ScanUnknownKeys(inp.entity.keys, EntityKeysSet(), "entity.");
    refs := refs + ek;
    if !(inp.entity.role.Str? && ValidRole(inp.entity.role.s)) {
      refs := refs + [Refusal("BAD_ROLE", "entity.role", ROLES_DETAIL)];
    }
    if inp.entity.obliged_special.BadBool? {
      refs := refs + [Refusal("NOT_BOOLEAN", "entity.obliged_entity_art_3_3_n_or_o", "must be true or false when present")];
    }
  }
  if inp.declared_properties.NoProps? {
    refs := refs + [Refusal("MISSING_OBJECT", "declared_properties", "declared_properties must be an object")];
  } else {
    var dk := ScanUnknownKeys(inp.declared_properties.keys, PropKeysSet(), "declared_properties.");
    refs := refs + dk;
    if inp.declared_properties.inbuilt_anon.BadBool? {
      refs := refs + [Refusal("NOT_BOOLEAN", "declared_properties.inbuilt_anonymisation_function", "must be true or false when present")];
    }
    if inp.declared_properties.holders_ident.BadBool? {
      refs := refs + [Refusal("NOT_BOOLEAN", "declared_properties.holders_identifiable_by_platform_casp", "must be true or false when present")];
    }
    if inp.declared_properties.tx_history_ident.BadBool? {
      refs := refs + [Refusal("NOT_BOOLEAN", "declared_properties.transaction_history_identifiable_by_platform_casp", "must be true or false when present")];
    }
    if inp.declared_properties.account_anon_or_obfusc.BadBool? {
      refs := refs + [Refusal("NOT_BOOLEAN", "declared_properties.account_allows_anonymisation_or_obfuscation", "must be true or false when present")];
    }
  }

  assert refs == ValidateSpec(inp);
  if |refs| > 0 {
    o := Output(true, SCOPE, DISCLAIMER, "", "", "", [], 0, 0, 0, refs, ["INPUT_REFUSED"]);
    return;
  }

  var dateNum := DateToNum(inp.assessment_date.s);
  var role := inp.entity.role.s;
  var props := inp.declared_properties;

  var r1: RuleResult;
  if dateNum < MICA_DATE_NUM {
    r1 := RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "NOT_YET_APPLICABLE",
      "assessment_date is before the date from which the text states the Regulation applies (" + MICA_DATE_STR + ")");
  } else if role != "casp_operating_trading_platform" {
    r1 := RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "ROLE_NOT_ADDRESSED",
      "the paragraph addresses the operating rules of a trading platform for crypto-assets; the declared role is " + role);
  } else if props.inbuilt_anon != BoolVal(true) {
    r1 := RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "OUTSIDE_DECLARED_SCOPE",
      "inbuilt_anonymisation_function is " + OptBoolStr(props.inbuilt_anon) + "; the paragraph is about crypto-assets that have an inbuilt anonymisation function");
  } else if props.holders_ident == BoolVal(true) && props.tx_history_ident == BoolVal(true) {
    r1 := RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "WITHIN_TEXT_EXCEPTION_ON_DECLARED_INPUTS",
      "holders and transaction history are both declared identifiable by the platform operator, which is the condition in the paragraph's unless clause; the declaration is not verified here");
  } else {
    r1 := RuleResult("R1", R1_CITATION, MICA_DATE_STR, R1_FROM_CIT, "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS",
      "inbuilt anonymisation function declared; holders identifiable is " + OptBoolStr(props.holders_ident) + " and transaction history identifiable is " + OptBoolStr(props.tx_history_ident) + ", so the unless clause is not declared met");
  }

  var isSpecial := inp.entity.obliged_special == BoolVal(true);
  var fromNum := if isSpecial then AMLR_NO_DATE_NUM else AMLR_DATE_NUM;
  var fromStr := if isSpecial then AMLR_NO_DATE_STR else AMLR_DATE_STR;
  var r2: RuleResult;
  if role == "other" {
    r2 := RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "ROLE_NOT_ADDRESSED",
      "the paragraph addresses credit institutions, financial institutions and crypto-asset service providers; the declared role is other");
  } else if dateNum < fromNum {
    r2 := RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "NOT_YET_APPLICABLE",
      "assessment_date is before the date from which the text states the Regulation applies to this entity (" + fromStr + "); nothing here treats Article 79(1) as in force earlier");
  } else if props.account_anon_or_obfusc != BoolVal(true) {
    r2 := RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "OUTSIDE_DECLARED_SCOPE",
      "account_allows_anonymisation_or_obfuscation is " + OptBoolStr(props.account_anon_or_obfusc));
  } else {
    r2 := RuleResult("R2", R2_CITATION, fromStr, R2_FROM_CIT, "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS",
      "an account allowing anonymisation of the account holder, or anonymisation or increased obfuscation of transactions (including through anonymity-enhancing coins), is declared");
  }

  var within: nat := (if IsWithinText(r1.status) then 1 else 0) + (if IsWithinText(r2.status) then 1 else 0);
  var notYet: nat := (if r1.status == "NOT_YET_APPLICABLE" then 1 else 0) + (if r2.status == "NOT_YET_APPLICABLE" then 1 else 0);

  var flags: seq<string> := [];
  if r1.status == "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS" { flags := flags + ["MICA_76_3_RESTRICTION_DECLARED"]; }
  var f1 := if r1.status == "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS" then ["MICA_76_3_RESTRICTION_DECLARED"] else [];
  assert flags == f1;
  if r2.status == "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS" { flags := flags + ["AMLR_79_1_PROHIBITION_DECLARED"]; }
  var f2 := f1 + (if r2.status == "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS" then ["AMLR_79_1_PROHIBITION_DECLARED"] else []);
  assert flags == f2;
  if r2.status == "NOT_YET_APPLICABLE" { flags := flags + ["AMLR_79_1_NOT_YET_APPLICABLE"]; }
  var f3 := f2 + (if r2.status == "NOT_YET_APPLICABLE" then ["AMLR_79_1_NOT_YET_APPLICABLE"] else []);
  assert flags == f3;

  o := Output(
    false, SCOPE, DISCLAIMER,
    inp.coin_label.s, inp.assessment_date.s, role,
    [r1, r2], 2, within, notYet, [], flags
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.classification_scope == SCOPE && o.disclaimer == DISCLAIMER;
  assert o.refused == (|ValidateSpec(inp)| > 0);
  if o.refused {
    assert o.coin_label == "" && o.assessment_date == "" && o.declared_role == "" && o.rules == [] && o.rules_evaluated == 0 && o.within_text_count == 0 && o.not_yet_applicable_count == 0 && o.refusals == ValidateSpec(inp) && o.errors == ["INPUT_REFUSED"];
  } else {
    assert o.coin_label == inp.coin_label.s && o.assessment_date == inp.assessment_date.s && o.declared_role == inp.entity.role.s && o.rules_evaluated == 2 && o.refusals == [];
    assert o.rules == [EvalR1Spec(DateToNum(inp.assessment_date.s), inp.entity.role.s, inp.declared_properties.inbuilt_anon, inp.declared_properties.holders_ident, inp.declared_properties.tx_history_ident), EvalR2Spec(DateToNum(inp.assessment_date.s), inp.entity.role.s, inp.entity.obliged_special, inp.declared_properties.account_anon_or_obfusc)];
    assert o.within_text_count == (if IsWithinText(o.rules[0].status) then 1 else 0) + (if IsWithinText(o.rules[1].status) then 1 else 0);
    assert o.not_yet_applicable_count == (if o.rules[0].status == "NOT_YET_APPLICABLE" then 1 else 0) + (if o.rules[1].status == "NOT_YET_APPLICABLE" then 1 else 0);
    assert o.errors == (if o.rules[0].status == "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS" then ["MICA_76_3_RESTRICTION_DECLARED"] else []) + (if o.rules[1].status == "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS" then ["AMLR_79_1_PROHIBITION_DECLARED"] else []) + (if o.rules[1].status == "NOT_YET_APPLICABLE" then ["AMLR_79_1_NOT_YET_APPLICABLE"] else []);
  }
}

lemma WitnessConstantsAndDates()
  ensures MICA_DATE_NUM == 20241230 && AMLR_DATE_NUM == 20270710 && AMLR_NO_DATE_NUM == 20290710
  ensures MICA_DATE_STR == "2024-12-30" && AMLR_DATE_STR == "2027-07-10" && AMLR_NO_DATE_STR == "2029-07-10"
  ensures LABEL_MAX == 64 && KEY_SCAN_MAX == 64
  ensures DISCLAIMER == "technical documentation, not legal advice"
  ensures SCOPE == "declared inputs placed against pinned Official Journal text; not a legal conclusion"
  ensures ValidDate("2024-02-29") && !ValidDate("2025-02-29") && !ValidDate("2025-04-31") && !ValidDate("1899-12-31")
  ensures ValidLabel("ZEC") && !ValidLabel("")
  ensures ValidRole("casp_operating_trading_platform") && ValidRole("casp_other") && ValidRole("credit_or_financial_institution") && ValidRole("other") && !ValidRole("unknown")
{}

lemma WitnessRules()
  ensures EvalR1Spec(20250101, "casp_operating_trading_platform", BoolVal(true), BoolVal(true), BoolVal(false)).status == "WITHIN_TEXT_RESTRICTION_ON_DECLARED_INPUTS"
  ensures EvalR1Spec(20241229, "casp_operating_trading_platform", BoolVal(true), BoolVal(false), BoolVal(false)).status == "NOT_YET_APPLICABLE"
  ensures EvalR2Spec(20270710, "casp_other", BoolVal(true), BoolVal(true)).status == "NOT_YET_APPLICABLE"
  ensures EvalR2Spec(20270710, "casp_other", BoolVal(false), BoolVal(true)).status == "WITHIN_TEXT_PROHIBITION_ON_DECLARED_INPUTS"
{}
