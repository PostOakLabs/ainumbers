// Target: art-450-model-inventory-entry
// Exact twin of compute(). No float types, no axioms.

datatype Tier = LIMITED | MODERATE | HIGH
datatype Field = F_NAME | F_OWNER | F_PURPOSE | F_DEVELOPMENT
datatype Flag = BUILT | MISSING | NO_VAL_DATE | AI_ML | HIGH_TIER
datatype Record = Record(
  model_name: seq<char>,
  model_owner: seq<char>,
  business_purpose: seq<char>,
  development_date: seq<char>,
  deployment_date: seq<char>,
  last_validation_date: seq<char>
)

datatype Out = Out(
  model_name: seq<char>,
  tier: Tier,
  tier_sum: int,
  materiality_score: int,
  complexity_score: int,
  usage_scope: seq<char>,
  third_party_vendor: bool,
  ai_ml_model: bool,
  completeness_score: int,
  missing_required_fields: seq<Field>,
  inventory_record: Record,
  compliance_flags: seq<Flag>
)

method TwinCompute(
  model_name: seq<char>,
  model_owner: seq<char>,
  business_purpose: seq<char>,
  development_date: seq<char>,
  deployment_date: seq<char>,
  last_validation_date: seq<char>,
  mat: int,
  cpl: int,
  usage_scope: seq<char>,
  third_party_vendor: bool,
  ai_ml_model: bool
) returns (o: Out)
  // R1
  ensures o.model_name == model_name
  // R2
  ensures o.inventory_record == Record(model_name, model_owner, business_purpose, development_date, deployment_date, last_validation_date)
  // R3
  ensures o.missing_required_fields == (if |model_name| == 0 then [F_NAME] else []) + (if |model_owner| == 0 then [F_OWNER] else []) + (if |business_purpose| == 0 then [F_PURPOSE] else []) + (if |development_date| == 0 then [F_DEVELOPMENT] else [])
  // R4
  ensures o.completeness_score == (4 - |o.missing_required_fields|) * 25
  // R5
  ensures o.materiality_score == mat
  // R6
  ensures o.complexity_score == cpl
  // R7
  ensures o.tier_sum == mat + cpl
  // R8
  ensures o.tier == (if o.tier_sum >= 6 then HIGH else if o.tier_sum >= 3 then MODERATE else LIMITED)
  // R9
  ensures o.usage_scope == (if |usage_scope| == 0 then "single_bu" else usage_scope)
  // R10
  ensures o.third_party_vendor == third_party_vendor
  // R10
  ensures o.ai_ml_model == ai_ml_model
  // R11
  ensures o.compliance_flags == [BUILT] + (if |o.missing_required_fields| > 0 then [MISSING] else []) + (if |last_validation_date| == 0 then [NO_VAL_DATE] else []) + (if ai_ml_model then [AI_ML] else []) + (if o.tier == HIGH then [HIGH_TIER] else [])
{
  var rec := Record(model_name, model_owner, business_purpose, development_date, deployment_date, last_validation_date);
  var missing: seq<Field> := [];
  if |model_name| == 0 { missing := missing + [F_NAME]; }
  if |model_owner| == 0 { missing := missing + [F_OWNER]; }
  if |business_purpose| == 0 { missing := missing + [F_PURPOSE]; }
  if |development_date| == 0 { missing := missing + [F_DEVELOPMENT]; }
  var completeness: int := (4 - |missing|) * 25;
  var sum: int := mat + cpl;
  var tier: Tier := if sum >= 6 then HIGH else if sum >= 3 then MODERATE else LIMITED;
  var usage: seq<char> := if |usage_scope| == 0 then "single_bu" else usage_scope;
  var flags: seq<Flag> := [BUILT];
  if |missing| > 0 { flags := flags + [MISSING]; }
  if |last_validation_date| == 0 { flags := flags + [NO_VAL_DATE]; }
  if ai_ml_model { flags := flags + [AI_ML]; }
  if tier == HIGH { flags := flags + [HIGH_TIER]; }
  o := Out(model_name, tier, sum, mat, cpl, usage, third_party_vendor, ai_ml_model,
           completeness, missing, rec, flags);
}

// Consumer: every postcondition is load-bearing.
method TwinPostconditionConsumer(
  model_name: seq<char>, model_owner: seq<char>, business_purpose: seq<char>,
  development_date: seq<char>, deployment_date: seq<char>, last_validation_date: seq<char>,
  mat: int, cpl: int, usage_scope: seq<char>, third_party_vendor: bool, ai_ml_model: bool
)
{
  var o := TwinCompute(model_name, model_owner, business_purpose, development_date,
                       deployment_date, last_validation_date, mat, cpl, usage_scope,
                       third_party_vendor, ai_ml_model);
  assert o.model_name == model_name;
  assert o.inventory_record == Record(model_name, model_owner, business_purpose, development_date, deployment_date, last_validation_date);
  assert o.missing_required_fields == (if |model_name| == 0 then [F_NAME] else []) + (if |model_owner| == 0 then [F_OWNER] else []) + (if |business_purpose| == 0 then [F_PURPOSE] else []) + (if |development_date| == 0 then [F_DEVELOPMENT] else []);
  assert o.completeness_score == (4 - |o.missing_required_fields|) * 25;
  assert o.materiality_score == mat;
  assert o.complexity_score == cpl;
  assert o.tier_sum == mat + cpl;
  assert o.tier == (if o.tier_sum >= 6 then HIGH else if o.tier_sum >= 3 then MODERATE else LIMITED);
  assert o.usage_scope == (if |usage_scope| == 0 then "single_bu" else usage_scope);
  assert o.third_party_vendor == third_party_vendor;
  assert o.ai_ml_model == ai_ml_model;
  assert o.compliance_flags == [BUILT] + (if |o.missing_required_fields| > 0 then [MISSING] else []) + (if |last_validation_date| == 0 then [NO_VAL_DATE] else []) + (if ai_ml_model then [AI_ML] else []) + (if o.tier == HIGH then [HIGH_TIER] else []);
}

method ConcretePins()
{
  var a := TwinCompute("VaR","Risk","capital","2025-01-01","2025-02-01","2026-01-01",4,4,"",true,true);
  assert a.tier == HIGH;
  assert a.tier_sum == 8;
  assert a.completeness_score == 100;
  assert a.usage_scope == "single_bu";
  assert a.compliance_flags == [BUILT, AI_ML, HIGH_TIER];
  var b := TwinCompute("","","","","","",0,0,"",false,false);
  assert b.missing_required_fields == [F_NAME, F_OWNER, F_PURPOSE, F_DEVELOPMENT];
  assert b.completeness_score == 0;
  assert b.compliance_flags == [BUILT, MISSING, NO_VAL_DATE];
  var c := TwinCompute("M","O","P","D","","",1,2,"multi_bu",false,false);
  assert c.tier == MODERATE;
  assert c.tier_sum == 3;
  assert c.completeness_score == 100;
}

// Additive raw-input repair for art-450. Every declaration below is new.
// RawNum and RawBool carry the JSON type tag and the String() rendering.
// All kernel-side input handling is decided here, not in the driver.
datatype RawNum = RawNum(tag: seq<char>, text: seq<char>)
datatype RawBool = RawBool(tag: seq<char>, text: seq<char>)

function isWs(c: char): bool
{
  var x := c as int;
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 || x == 160 || x == 0x1680
  || (x >= 0x2000 && x <= 0x200A) || x == 0x2028 || x == 0x2029 || x == 0x202F
  || x == 0x205F || x == 0x3000 || x == 0xFEFF
}

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function digitVal(c: char): int
{
  if isDigit(c) then (c as int) - ('0' as int) else 0
}

lemma DigitValNonneg(c: char)
  ensures 0 <= digitVal(c)
{
}

function digitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToInt(t, i + 1, end, acc * 10 + digitVal(t[i]))
}

lemma DigitsToIntNonneg(t: seq<char>, i: int, end: int, acc: int)
  requires 0 <= i <= end <= |t| && 0 <= acc
  ensures 0 <= digitsToInt(t, i, end, acc)
  decreases end - i
{
  if i < end {
    DigitValNonneg(t[i]);
    DigitsToIntNonneg(t, i + 1, end, acc * 10 + digitVal(t[i]));
  }
}

function findChar(t: seq<char>, ch: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= findChar(t, ch, i) < |t| || findChar(t, ch, i) == -1
{
  if i == |t| then -1 else if t[i] == ch then i else findChar(t, ch, i + 1)
}

function mantValid(t: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then seenDigit
  else if isDigit(t[i]) then mantValid(t, i + 1, seenDot, true)
  else if t[i] == '.' && !seenDot then mantValid(t, i + 1, true, seenDigit)
  else false
}

function expValid(t: seq<char>, i: int, seenDigit: bool): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then seenDigit
  else if isDigit(t[i]) then expValid(t, i + 1, true)
  else false
}

function expStart(t: seq<char>): int
  ensures 0 <= expStart(t) <= |t|
{
  if |t| > 0 && (t[0] == '+' || t[0] == '-') then 1 else 0
}

function expValue(e: seq<char>): int
{
  var start := expStart(e);
  var mag := digitsToInt(e, start, |e|, 0);
  if |e| > 0 && e[0] == '-' then -mag else mag
}

function pow10i(n: nat): int
  decreases n
  ensures 1 <= pow10i(n)
{
  if n == 0 then 1 else 10 * pow10i(n - 1)
}

function validNumText(t: seq<char>): bool
{
  var s := trimWs(t);
  if |s| == 0 then true
  else
    var body := if s[0] == '+' || s[0] == '-' then s[1..] else s;
    var e := findChar(body, 'e', 0);
    var eUp := findChar(body, 'E', 0);
    var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
    if mark < 0 then mantValid(body, 0, false, false)
    else mantValid(body[..mark], 0, false, false) &&
         mark + 1 < |body| &&
         expValid(body[mark + 1..], expStart(body[mark + 1..]), false)
}

function roundDecimal(t: seq<char>): int
{
  var s := trimWs(t);
  if |s| == 0 then 0
  else
    var neg := s[0] == '-';
    var body := if s[0] == '+' || s[0] == '-' then s[1..] else s;
    var e := findChar(body, 'e', 0);
    var eUp := findChar(body, 'E', 0);
    var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
    var mant := if mark < 0 then body else body[..mark];
    var ex := if mark < 0 then 0 else expValue(body[mark + 1..]);
    var dot := findChar(mant, '.', 0);
    var ip := if dot < 0 then mant else mant[..dot];
    var fp: seq<char> := if dot < 0 then [] else mant[dot + 1..];
    var all := digitsToInt(ip + fp, 0, |ip| + |fp|, 0);
    var scale := |fp| - ex;
    var q := if scale <= 0 then all * pow10i((-scale) as nat) else all / pow10i(scale as nat);
    var r := if scale <= 0 then 0 else all % pow10i(scale as nat);
    var d := pow10i((if scale <= 0 then 0 else scale) as nat);
    var rounded := if scale <= 0 then q else if 2 * r < d then q else q + 1;
    if neg then
      (if scale <= 0 then -q else if 2 * r <= d then -q else -(q + 1))
    else rounded
}

function digitsNonzero(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then false
  else if isDigit(t[i]) && t[i] != '0' then true else digitsNonzero(t, i + 1)
}

function numNonzero(s: seq<char>): bool
{
  var b := if |s| > 0 && (s[0] == '+' || s[0] == '-') then s[1..] else s;
  digitsNonzero(b, 0)
}

function roundRaw(r: RawNum): int
{
  if r.tag == "null" then 0
  else if r.tag == "boolean" then (if r.text == "true" then 1 else 0)
  else if validNumText(r.text) then roundDecimal(r.text)
  else 0
}

function clamp04Int(x: int): int
{
  if x < 0 then 0 else if x > 4 then 4 else x
}

function clamp04Raw(r: RawNum): int
{
  clamp04Int(roundRaw(r))
}

function rawTrue(r: RawBool): bool
{
  var s := trimWs(r.text);
  if r.tag == "undefined" || r.tag == "null" then false
  else if r.tag == "boolean" then s == "true"
  else if r.tag == "number" then
    (if s == "NaN" then false
     else if s == "Infinity" || s == "-Infinity" then true
     else numNonzero(s))
  else if r.tag == "string" then |r.text| > 0
  else true
}

function missingOf(fn: seq<char>, fo: seq<char>, fp: seq<char>, fd: seq<char>): seq<Field>
{
  (if |fn| == 0 then [F_NAME] else []) +
  (if |fo| == 0 then [F_OWNER] else []) +
  (if |fp| == 0 then [F_PURPOSE] else []) +
  (if |fd| == 0 then [F_DEVELOPMENT] else [])
}

function usageOf(u: seq<char>): seq<char>
{
  var t := trimWs(u);
  if |t| == 0 then "single_bu" else t
}

function flagsOf(miss: seq<Field>, lastValidation: seq<char>, ai: bool, tier: Tier): seq<Flag>
{
  [BUILT] +
  (if |miss| > 0 then [MISSING] else []) +
  (if |lastValidation| == 0 then [NO_VAL_DATE] else []) +
  (if ai then [AI_ML] else []) +
  (if tier == HIGH then [HIGH_TIER] else [])
}

lemma Clamp04Bounds(x: int)
  ensures 0 <= clamp04Int(x) <= 4
{
}

lemma MissingOfLength(fn: seq<char>, fo: seq<char>, fp: seq<char>, fd: seq<char>)
  ensures 0 <= |missingOf(fn, fo, fp, fd)| <= 4
{
}

lemma RawTrueBool(v: bool)
  ensures rawTrue(RawBool("boolean", if v then "true" else "false")) == v
{
}

method RawHelperConsumer()
{
  DigitValNonneg('7');
  assert 0 <= digitVal('7');
  DigitsToIntNonneg("25", 0, 2, 0);
  assert 0 <= digitsToInt("25", 0, 2, 0);
  Clamp04Bounds(7);
  assert 0 <= clamp04Int(7) <= 4;
  MissingOfLength("", "owner", "", "date");
  assert |missingOf("", "owner", "", "date")| == 2;
  RawTrueBool(true);
  assert rawTrue(RawBool("boolean", "true"));
  assert !rawTrue(RawBool("undefined", "undefined"));
  assert !rawTrue(RawBool("number", "0"));
  assert rawTrue(RawBool("number", "4"));
  assert rawTrue(RawBool("string", "false"));
}

method TwinComputeRaw(
  rawModelName: seq<char>,
  rawModelOwner: seq<char>,
  rawBusinessPurpose: seq<char>,
  rawDevelopmentDate: seq<char>,
  rawDeploymentDate: seq<char>,
  rawLastValidationDate: seq<char>,
  rawMat: RawNum,
  rawCpl: RawNum,
  rawUsageScope: seq<char>,
  rawThirdParty: RawBool,
  rawAiMl: RawBool
) returns (o: Out)
  // SPEC R1
  ensures o.model_name == trimWs(rawModelName)
  // SPEC R2
  ensures o.inventory_record == Record(trimWs(rawModelName), trimWs(rawModelOwner), trimWs(rawBusinessPurpose), trimWs(rawDevelopmentDate), trimWs(rawDeploymentDate), trimWs(rawLastValidationDate))
  // SPEC R3
  ensures o.missing_required_fields == missingOf(trimWs(rawModelName), trimWs(rawModelOwner), trimWs(rawBusinessPurpose), trimWs(rawDevelopmentDate))
  // SPEC R4
  ensures o.completeness_score == (4 - |o.missing_required_fields|) * 25
  // SPEC R5
  ensures o.materiality_score == clamp04Raw(rawMat)
  // SPEC R6
  ensures o.complexity_score == clamp04Raw(rawCpl)
  // SPEC R7
  ensures o.tier_sum == clamp04Raw(rawMat) + clamp04Raw(rawCpl)
  // SPEC R8
  ensures o.tier == (if o.tier_sum >= 6 then HIGH else if o.tier_sum >= 3 then MODERATE else LIMITED)
  // SPEC R9
  ensures o.usage_scope == usageOf(rawUsageScope)
  // SPEC R10
  ensures o.third_party_vendor == rawTrue(rawThirdParty)
  // SPEC R10
  ensures o.ai_ml_model == rawTrue(rawAiMl)
  // SPEC R11
  ensures o.compliance_flags == flagsOf(o.missing_required_fields, trimWs(rawLastValidationDate), rawTrue(rawAiMl), o.tier)
{
  var mn := trimWs(rawModelName);
  var mo := trimWs(rawModelOwner);
  var bp := trimWs(rawBusinessPurpose);
  var dd := trimWs(rawDevelopmentDate);
  var dep := trimWs(rawDeploymentDate);
  var lv := trimWs(rawLastValidationDate);
  var mat := clamp04Raw(rawMat);
  var cpl := clamp04Raw(rawCpl);
  var us := usageOf(rawUsageScope);
  var tp := rawTrue(rawThirdParty);
  var ai := rawTrue(rawAiMl);
  o := TwinCompute(mn, mo, bp, dd, dep, lv, mat, cpl, us, tp, ai);
}

method RawPostconditionConsumer(
  rawModelName: seq<char>, rawModelOwner: seq<char>, rawBusinessPurpose: seq<char>,
  rawDevelopmentDate: seq<char>, rawDeploymentDate: seq<char>, rawLastValidationDate: seq<char>,
  rawMat: RawNum, rawCpl: RawNum, rawUsageScope: seq<char>,
  rawThirdParty: RawBool, rawAiMl: RawBool
)
{
  var o := TwinComputeRaw(rawModelName, rawModelOwner, rawBusinessPurpose, rawDevelopmentDate,
                          rawDeploymentDate, rawLastValidationDate, rawMat, rawCpl, rawUsageScope,
                          rawThirdParty, rawAiMl);
  assert o.model_name == trimWs(rawModelName);
  assert o.inventory_record == Record(trimWs(rawModelName), trimWs(rawModelOwner), trimWs(rawBusinessPurpose), trimWs(rawDevelopmentDate), trimWs(rawDeploymentDate), trimWs(rawLastValidationDate));
  assert o.missing_required_fields == missingOf(trimWs(rawModelName), trimWs(rawModelOwner), trimWs(rawBusinessPurpose), trimWs(rawDevelopmentDate));
  assert o.completeness_score == (4 - |o.missing_required_fields|) * 25;
  assert o.materiality_score == clamp04Raw(rawMat);
  assert o.complexity_score == clamp04Raw(rawCpl);
  assert o.tier_sum == clamp04Raw(rawMat) + clamp04Raw(rawCpl);
  assert o.tier == (if o.tier_sum >= 6 then HIGH else if o.tier_sum >= 3 then MODERATE else LIMITED);
  assert o.usage_scope == usageOf(rawUsageScope);
  assert o.third_party_vendor == rawTrue(rawThirdParty);
  assert o.ai_ml_model == rawTrue(rawAiMl);
  assert o.compliance_flags == flagsOf(o.missing_required_fields, trimWs(rawLastValidationDate), rawTrue(rawAiMl), o.tier);
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw("VaR", "Risk", "capital", "2025-01-01", "2025-02-01", "2026-01-01",
                          RawNum("number", "4"), RawNum("number", "4"), "",
                          RawBool("boolean", "true"), RawBool("boolean", "true"));
  assert a.missing_required_fields == [];
  assert a.completeness_score == 100;
  assert a.tier_sum == 8 && a.tier == HIGH;
  assert a.usage_scope == "single_bu";
  assert a.compliance_flags == [BUILT, AI_ML, HIGH_TIER];

  var b := TwinComputeRaw(" M ", "", "  ", "2025-01-01", "", "",
                          RawNum("number", "0"), RawNum("number", "0"), "",
                          RawBool("undefined", "undefined"), RawBool("null", "null"));
  assert b.missing_required_fields == [F_OWNER, F_PURPOSE];
  assert b.completeness_score == 50;
  assert b.model_name == "M" && b.inventory_record.model_name == "M";
  assert !b.third_party_vendor && !b.ai_ml_model;
  assert b.compliance_flags == [BUILT, MISSING, NO_VAL_DATE];

  var c := TwinComputeRaw("", "", "", "", "", "",
                          RawNum("number", "1"), RawNum("number", "2"), "  ",
                          RawBool("number", "0"), RawBool("string", "false"));
  assert c.missing_required_fields == [F_NAME, F_OWNER, F_PURPOSE, F_DEVELOPMENT];
  assert c.completeness_score == 0;
  assert c.tier_sum == 3 && c.tier == MODERATE;
  assert c.usage_scope == "single_bu";
  assert !c.third_party_vendor && c.ai_ml_model;
  assert c.compliance_flags == [BUILT, MISSING, NO_VAL_DATE, AI_ML];

  var d := TwinComputeRaw("M", "O", "P", "D", "", "2026-01-01",
                          RawNum("number", "NaN"), RawNum("undefined", "undefined"), "multi_bu",
                          RawBool("boolean", "false"), RawBool("boolean", "false"));
  assert d.missing_required_fields == [];
  assert d.materiality_score == 0 && d.complexity_score == 0;
  assert d.tier_sum == 0 && d.tier == LIMITED;
  assert d.compliance_flags == [BUILT];
}

// ---- tagged raw input ----

// s(v) reads a missing or null value as the empty text.
function textOf(v: RawNum): seq<char>
{
  if v.tag == "null" || v.tag == "undefined" then "" else v.text
}

// Text read by Number() is modelled for short decimal text only.
predicate OddScore(r: RawNum)
{
  r.tag == "object" || r.tag == "array" ||
  (r.tag == "string" &&
    (|r.text| > 15 || exists i :: 0 <= i < |r.text| && r.text[i] in {'e', 'E', 'x', 'X', 'o', 'O', 'b', 'B'}))
}

predicate OddText(v: RawNum)
{
  v.tag == "object" || v.tag == "array"
}

predicate Outside(texts: seq<RawNum>, mat: RawNum, cpl: RawNum)
{
  OddScore(mat) || OddScore(cpl) || exists i :: 0 <= i < |texts| && OddText(texts[i])
}

method TwinComputeFull(texts: seq<RawNum>, mat: RawNum, cpl: RawNum, third: RawBool, ai: RawBool) returns (o: Out)
  requires |texts| == 7
{
  o := TwinComputeRaw(textOf(texts[0]), textOf(texts[1]), textOf(texts[2]), textOf(texts[3]), textOf(texts[4]), textOf(texts[5]),
                      mat, cpl, textOf(texts[6]), third, ai);
}
