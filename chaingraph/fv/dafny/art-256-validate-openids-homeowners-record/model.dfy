// Target: art-256-validate-openids-homeowners-record
// New-kernel batch for Dafny on WorkBuddy, part 570, written 2026-12-11.
// Exact-value twin of compute(pp). Text is seq<char>, counters are int, money is
// real. No float type appears anywhere. The raw record arrives as a small
// recursive value tree (RawVal / Field) that the driver builds from typeof and
// Array.isArray observations only. Every presence test, membership test, date
// comparison, flatten, lookup, count and message is computed in this file.
//
// Stated limits (same list as the report). A policy_type given as a non-string
// truthy value is modelled as absent (the kernel stringifies it). A payment_plan
// or construction_type given as a non-string truthy value makes the kernel throw
// and is modelled as absent here. A coverage limit given as an array, an object
// or a numeric string is modelled as non-numeric (Number() coerces the first
// two). Date.parse is modelled for the ISO yyyy-mm-dd form only. Flattening is
// bounded by fuel, which counts nodes visited rather than depth.

const STANDARD_VERSION: seq<char> := "openIDS-Homeowners-v1.0"
const TABLE_SOURCE: seq<char> := "openIDS Homeowners Data Standard v1.0, AAIS / Linux Foundation, November 2025. Available at openids.org. Apache-2.0 licensed."
const REG_BASIS: seq<char> := "openIDS Homeowners Data Standard v1.0 (AAIS / Linux Foundation, November 2025). First open (Apache-2.0) homeowners insurance data standard. NOT an ACORD validator -- ACORD XML/AL3 is membership-licensed and not reproduced here."
const PII_NOTE: seq<char> := "ZERO PII: structural/field validation only. Record content is inspected for field presence and type; personal data is flagged as a warning, not stored or logged."
const NOT_LEGAL_ADVICE: seq<char> := "Not legal or insurance regulatory advice. Insurance record format compliance must be verified by licensed insurance professionals and applicable state DOI requirements."
const DATE_MSG: seq<char> := "policy.effective_date must be before policy.expiration_date"
const QUOTE: seq<char> := ['"']

const S_POLICY: seq<char> := "policy"
const S_LOCATION: seq<char> := "insured_location"
const S_COVERAGE: seq<char> := "coverage"
const S_PREMIUM: seq<char> := "premium"

const REQ_POLICY: seq<seq<char>> := ["policy_number", "effective_date", "expiration_date", "policy_type"]
const REQ_LOCATION: seq<seq<char>> := ["street_address", "city", "state", "zip_code", "construction_type"]
const REQ_COVERAGE: seq<seq<char>> := ["dwelling_limit", "other_structures_limit", "personal_property_limit", "liability_limit"]
const REQ_PREMIUM: seq<seq<char>> := ["annual_premium", "payment_plan"]

const VALID_POLICY_TYPES: seq<seq<char>> := ["HO-1", "HO-2", "HO-3", "HO-4", "HO-5", "HO-6", "HO-7", "HO-8", "DP-1", "DP-2", "DP-3"]
const VALID_PAYMENT_PLANS: seq<seq<char>> := ["annual", "semi-annual", "quarterly", "monthly", "escrow"]
const VALID_CONSTRUCTION_TYPES: seq<seq<char>> := ["frame", "masonry", "superior", "mixed", "manufactured", "modular"]

// The JSON record as a value tree. RVundef exists because hasOwnProperty plus
// "!== null && !== ''" treats an undefined own property as present, and
// Number(undefined) is not finite.
datatype Field = Field(name: seq<char>, value: RawVal)
datatype RawVal =
  RVnull
  | RVundef
  | RVstr(s: seq<char>)
  | RVnum(r: real)
  | RVbool(b: bool)
  | RVobj(fields: seq<Field>)

datatype MaybeVal = MNo | MYes(v: RawVal)
datatype MaybeReal = RNo | RYes(r: real)
datatype MaybeStr = SNo | SYes(s: seq<char>)
datatype MaybeInt = INo | IYes(i: int)
datatype MaybeDate = DNo | DYes(day: int)

datatype SecRes = SecRes(present: bool, field_errors: seq<seq<char>>)
datatype SectionResults = SectionResults(
  policy: SecRes,
  insured_location: SecRes,
  coverage: SecRes,
  premium: SecRes
)

// The DECISION values, computed by decOf from the raw record.
datatype Dec = Dec(
  s_policy: bool,
  s_location: bool,
  s_coverage: bool,
  s_premium: bool,
  fe_policy: seq<seq<char>>,
  fe_location: seq<seq<char>>,
  fe_coverage: seq<seq<char>>,
  fe_premium: seq<seq<char>>,
  pt_bad: MaybeStr,
  date_bad: bool,
  pp_bad: MaybeStr,
  ct_bad: MaybeStr,
  cov_bad: seq<seq<char>>,
  ratio_pct: MaybeInt,
  pii: seq<seq<char>>
)

datatype Out = Out(
  record_valid: bool,
  standard_version: seq<char>,
  sections_present: int,
  sections_required: int,
  section_results: SectionResults,
  errors: seq<seq<char>>,
  warnings: seq<seq<char>>,
  pii_fields_found: seq<seq<char>>,
  error_count: int,
  warning_count: int,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  pii_note: seq<char>,
  not_legal_advice: seq<char>
)

// ---- characters, dates -----------------------------------------------------

function digVal(c: char): int
{
  if c == '0' then 0
  else if c == '1' then 1
  else if c == '2' then 2
  else if c == '3' then 3
  else if c == '4' then 4
  else if c == '5' then 5
  else if c == '6' then 6
  else if c == '7' then 7
  else if c == '8' then 8
  else if c == '9' then 9
  else -1
}

function twoDig(s: seq<char>, i: int): int
  requires 0 <= i && i + 1 < |s|
{
  var a := digVal(s[i]);
  var b := digVal(s[i + 1]);
  if a < 0 || b < 0 then -1 else a * 10 + b
}

function fourDig(s: seq<char>, i: int): int
  requires 0 <= i && i + 3 < |s|
{
  var a := digVal(s[i]);
  var b := digVal(s[i + 1]);
  var c := digVal(s[i + 2]);
  var d := digVal(s[i + 3]);
  if a < 0 || b < 0 || c < 0 || d < 0 then -1 else ((a * 10 + b) * 10 + c) * 10 + d
}

// ISO yyyy-mm-dd only. The day number y*372 + m*31 + d orders exactly as the
// date does (372 = 12*31), so comparing day numbers is comparing timestamps.
function parseDate(s: seq<char>): MaybeDate
{
  if |s| != 10 then DNo
  else if s[4] != '-' || s[7] != '-' then DNo
  else
    var y := fourDig(s, 0);
    var m := twoDig(s, 5);
    var dd := twoDig(s, 8);
    if y < 0 || m < 1 || m > 12 || dd < 1 || dd > 31 then DNo
    else DYes(y * 372 + m * 31 + dd)
}

function dateBad(eff: MaybeDate, exp: MaybeDate): bool
{
  match eff
  case DNo => false
  case DYes(a) => (match exp
                   case DNo => false
                   case DYes(b) => a >= b)
}

// ---- strings ---------------------------------------------------------------

function inList(ss: seq<seq<char>>, s: seq<char>): bool
  decreases |ss|
{
  if |ss| == 0 then false
  else if ss[0] == s then true
  else inList(ss[1..], s)
}

function lowerChar(c: char): char
{
  if c == 'A' then 'a' else if c == 'B' then 'b' else if c == 'C' then 'c'
  else if c == 'D' then 'd' else if c == 'E' then 'e' else if c == 'F' then 'f'
  else if c == 'G' then 'g' else if c == 'H' then 'h' else if c == 'I' then 'i'
  else if c == 'J' then 'j' else if c == 'K' then 'k' else if c == 'L' then 'l'
  else if c == 'M' then 'm' else if c == 'N' then 'n' else if c == 'O' then 'o'
  else if c == 'P' then 'p' else if c == 'Q' then 'q' else if c == 'R' then 'r'
  else if c == 'S' then 's' else if c == 'T' then 't' else if c == 'U' then 'u'
  else if c == 'V' then 'v' else if c == 'W' then 'w' else if c == 'X' then 'x'
  else if c == 'Y' then 'y' else if c == 'Z' then 'z'
  else c
}

function lowerStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [lowerChar(s[0])] + lowerStr(s[1..])
}

function contains(hay: seq<char>, needle: seq<char>): bool
  decreases |hay|
{
  if |needle| == 0 then true
  else if |hay| < |needle| then false
  else if hay[0..|needle|] == needle then true
  else contains(hay[1..], needle)
}

function isPiiKey(k: seq<char>): bool
{
  contains(k, "ssn") || contains(k, "social_security") || contains(k, "tax_id")
  || contains(k, "date_of_birth") || contains(k, "dob") || contains(k, "drivers_license")
  || contains(k, "credit_score") || contains(k, "income")
}

// ---- lookups ---------------------------------------------------------------

function findEntry(fs: seq<Field>, name: seq<char>): MaybeVal
  decreases |fs|
{
  if |fs| == 0 then MNo
  else if fs[0].name == name then MYes(fs[0].value)
  else findEntry(fs[1..], name)
}

function fieldsOf(v: RawVal): seq<Field>
{
  match v
  case RVobj(fs) => fs
  case _ => []
}

function sectionFields(rec: seq<Field>, name: seq<char>): seq<Field>
{
  match findEntry(rec, name)
  case MNo => []
  case MYes(v) => fieldsOf(v)
}

// present = own key exists AND value is not null AND typeof value is object.
function sectionPresent(rec: seq<Field>, name: seq<char>): bool
{
  match findEntry(rec, name)
  case MNo => false
  case MYes(v) => v.RVobj?
}

// hasField = own key exists AND value is not null AND value is not "".
function hasField(fs: seq<Field>, name: seq<char>): bool
{
  match findEntry(fs, name)
  case MNo => false
  case MYes(v) => (match v
                   case RVnull => false
                   case RVstr(s) => s != ""
                   case _ => true)
}

// Number(v) restricted to the modelled domain. "" is 0 in JavaScript, which the
// empty-string case keeps; a non-empty numeric string is out of scope.
function numOf(v: RawVal): MaybeReal
{
  match v
  case RVnum(r) => RYes(r)
  case RVbool(b) => RYes(if b then 1.0 else 0.0)
  case RVstr(s) => if s == "" then RYes(0.0) else RNo
  case _ => RNo
}

// The value used by the other_structures ratio: undefined, null and NaN all
// fail the kernel's "> 0" test, so they all come back as RNo.
function limitNum(fc: seq<Field>, name: seq<char>): MaybeReal
{
  match findEntry(fc, name)
  case MNo => RNo
  case MYes(v) => (match v
                   case RVnull => RNo
                   case RVundef => RNo
                   case _ => numOf(v))
}

// A truthy string. Non-strings are out of the modelled domain for the three
// closed value lists (the kernel would stringify them).
function truthyStr(v: RawVal): MaybeStr
{
  match v
  case RVstr(s) => if s == "" then SNo else SYes(s)
  case _ => SNo
}

function ptBad(fp: seq<Field>): MaybeStr
{
  match findEntry(fp, "policy_type")
  case MNo => SNo
  case MYes(v) => (match truthyStr(v)
                   case SNo => SNo
                   case SYes(s) => if inList(VALID_POLICY_TYPES, s) then SNo else SYes(s))
}

function ppBad(fm: seq<Field>): MaybeStr
{
  match findEntry(fm, "payment_plan")
  case MNo => SNo
  case MYes(v) => (match truthyStr(v)
                   case SNo => SNo
                   case SYes(s) => if inList(VALID_PAYMENT_PLANS, lowerStr(s)) then SNo else SYes(s))
}

function ctBad(fl: seq<Field>): MaybeStr
{
  match findEntry(fl, "construction_type")
  case MNo => SNo
  case MYes(v) => (match truthyStr(v)
                   case SNo => SNo
                   case SYes(s) => if inList(VALID_CONSTRUCTION_TYPES, lowerStr(s)) then SNo else SYes(s))
}

function dateBadOf(fp: seq<Field>): bool
{
  match findEntry(fp, "effective_date")
  case MNo => false
  case MYes(ve) => (match findEntry(fp, "expiration_date")
                    case MNo => false
                    case MYes(vx) => (match truthyStr(ve)
                                      case SNo => false
                                      case SYes(se) => (match truthyStr(vx)
                                                        case SNo => false
                                                        case SYes(sx) => dateBad(parseDate(se), parseDate(sx)))))
}

function fieldErrs(fs: seq<Field>, req: seq<seq<char>>, i: int): seq<seq<char>>
  requires 0 <= i <= |req|
  decreases |req| - i
{
  if i >= |req| then []
  else (if hasField(fs, req[i]) then [] else [req[i]]) + fieldErrs(fs, req, i + 1)
}

// The kernel skips undefined and null limits, and errors on any other value
// whose Number() is not finite or is negative.
function limitBad(fc: seq<Field>, name: seq<char>): bool
{
  match findEntry(fc, name)
  case MNo => false
  case MYes(v) => (match v
                   case RVnull => false
                   case RVundef => false
                   case _ => (match numOf(v)
                              case RNo => true
                              case RYes(r) => r < 0.0))
}

function covErrs(fc: seq<Field>, req: seq<seq<char>>, i: int): seq<seq<char>>
  requires 0 <= i <= |req|
  decreases |req| - i
{
  if i >= |req| then []
  else (if limitBad(fc, req[i]) then [req[i]] else []) + covErrs(fc, req, i + 1)
}

// ratio*100 formatted with toFixed(0): exact half-up on the rational value.
function ratioPct(fc: seq<Field>): MaybeInt
{
  match limitNum(fc, "dwelling_limit")
  case RNo => INo
  case RYes(dv) => (match limitNum(fc, "other_structures_limit")
                    case RNo => INo
                    case RYes(ov) => (if dv > 0.0 && ov > 0.0 then
                                        (if ov / dv > 0.5 then IYes((ov / dv * 100.0 + 0.5).Floor) else INo)
                                      else INo))
}

function charOfDigit(d: int): char
  requires 0 <= d && d < 10
{
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2'
  else if d == 3 then '3' else if d == 4 then '4' else if d == 5 then '5'
  else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8'
  else '9'
}

function intStrFuel(n: int, fuel: nat): seq<char>
  decreases fuel
{
  if fuel == 0 then ""
  else if n < 0 then "-" + intStrFuel(-n, fuel - 1)
  else if n < 10 then [charOfDigit(n)]
  else intStrFuel(n / 10, fuel - 1) + [charOfDigit(n % 10)]
}

// ---- flattening and PII ----------------------------------------------------

function flatKeys(v: RawVal, prefix: seq<char>, fuel: nat): seq<seq<char>>
  decreases fuel
{
  if fuel == 0 then []
  else
    match v
    case RVobj(fs) => flatFields(fs, prefix, fuel - 1)
    case _ => []
}

// typeof null is "object", and _flatKeys(null) returns [], so a null value
// contributes no key. Arrays reach here as objects with index-string names.
function flatFields(fs: seq<Field>, prefix: seq<char>, fuel: nat): seq<seq<char>>
  decreases fuel
{
  if fuel == 0 || |fs| == 0 then []
  else
    var full := if prefix == "" then fs[0].name else prefix + "." + fs[0].name;
    var head := (match fs[0].value
                 case RVobj(inner) => flatKeys(RVobj(inner), full, fuel - 1)
                 case RVnull => []
                 case _ => [full]);
    head + flatFields(fs[1..], prefix, fuel - 1)
}

function filterPii(ks: seq<seq<char>>, i: int): seq<seq<char>>
  requires 0 <= i <= |ks|
  decreases |ks| - i
{
  if i >= |ks| then []
  else (if isPiiKey(lowerStr(ks[i])) then [ks[i]] else []) + filterPii(ks, i + 1)
}

function piiOf(rec: RawVal, fuel: nat): seq<seq<char>>
{
  filterPii(flatKeys(rec, "", fuel), 0)
}

// ---- messages --------------------------------------------------------------

function feMsgs(section: seq<char>, fe: seq<seq<char>>, i: int): seq<seq<char>>
  requires 0 <= i <= |fe|
  decreases |fe| - i
{
  if i >= |fe| then []
  else [section + "." + fe[i] + " is required"] + feMsgs(section, fe, i + 1)
}

// One message per recorded field error, which is what makes the error count of
// a section with field errors computable.
lemma FeMsgsLength(section: seq<char>, fe: seq<seq<char>>, i: int)
  requires 0 <= i <= |fe|
  ensures |feMsgs(section, fe, i)| == |fe| - i
  decreases |fe| - i
{
  if i < |fe| {
    FeMsgsLength(section, fe, i + 1);
  }
}

function sectionErrs(name: seq<char>, present: bool, fe: seq<seq<char>>): seq<seq<char>>
{
  if present then feMsgs(name, fe, 0) else ["Missing required section: " + name]
}

function ptErrs(v: MaybeStr): seq<seq<char>>
{
  match v
  case SNo => []
  case SYes(s) => ["policy.policy_type " + QUOTE + s + QUOTE + " not in openIDS v1.0 allowed values: HO-1, HO-2, HO-3, HO-4, HO-5, HO-6, HO-7, HO-8, DP-1, DP-2, DP-3"]
}

function ppErrs(v: MaybeStr): seq<seq<char>>
{
  match v
  case SNo => []
  case SYes(s) => ["premium.payment_plan " + QUOTE + s + QUOTE + " not in openIDS v1.0 allowed values: annual, semi-annual, quarterly, monthly, escrow"]
}

function covMsgErrs(fs: seq<seq<char>>, i: int): seq<seq<char>>
  requires 0 <= i <= |fs|
  decreases |fs| - i
{
  if i >= |fs| then []
  else ["coverage." + fs[i] + " must be a non-negative number"] + covMsgErrs(fs, i + 1)
}

function joinComma(ss: seq<seq<char>>, i: int): seq<char>
  requires 0 <= i <= |ss|
  decreases |ss| - i
{
  if i >= |ss| then ""
  else if i == |ss| - 1 then ss[i]
  else ss[i] + ", " + joinComma(ss, i + 1)
}

function piiWarn(ps: seq<seq<char>>): seq<seq<char>>
{
  if |ps| == 0 then [] else ["PII fields detected (should not appear in openIDS record): " + joinComma(ps, 0)]
}

function ctWarn(v: MaybeStr): seq<seq<char>>
{
  match v
  case SNo => []
  case SYes(s) => ["insured_location.construction_type " + QUOTE + s + QUOTE + " not in standard set: frame, masonry, superior, mixed, manufactured, modular"]
}

function ratioWarn(v: MaybeInt): seq<seq<char>>
{
  match v
  case INo => []
  case IYes(p) => ["coverage.other_structures_limit is " + intStrFuel(p, 20) + "% of dwelling_limit; typical openIDS v1.0 guidance is ≤10%"]
}

// ---- the three derived views of Dec ---------------------------------------

function errorsOf(d: Dec): seq<seq<char>>
{
  sectionErrs(S_POLICY, d.s_policy, d.fe_policy)
  + sectionErrs(S_LOCATION, d.s_location, d.fe_location)
  + sectionErrs(S_COVERAGE, d.s_coverage, d.fe_coverage)
  + sectionErrs(S_PREMIUM, d.s_premium, d.fe_premium)
  + ptErrs(d.pt_bad)
  + (if d.date_bad then [DATE_MSG] else [])
  + ppErrs(d.pp_bad)
  + covMsgErrs(d.cov_bad, 0)
}

function warningsOf(d: Dec): seq<seq<char>>
{
  ctWarn(d.ct_bad) + ratioWarn(d.ratio_pct) + piiWarn(d.pii)
}

function presentCount(d: Dec): int
{
  (if d.s_policy then 1 else 0) + (if d.s_location then 1 else 0)
  + (if d.s_coverage then 1 else 0) + (if d.s_premium then 1 else 0)
}

function resultsOf(d: Dec): SectionResults
{
  SectionResults(
    SecRes(d.s_policy, d.fe_policy),
    SecRes(d.s_location, d.fe_location),
    SecRes(d.s_coverage, d.fe_coverage),
    SecRes(d.s_premium, d.fe_premium))
}

// ---- every check, lookup and decision of compute(pp) ----------------------

function decOf(rec: RawVal, fuel: nat): Dec
{
  var rf := fieldsOf(rec);
  var fp := sectionFields(rf, S_POLICY);
  var fl := sectionFields(rf, S_LOCATION);
  var fc := sectionFields(rf, S_COVERAGE);
  var fm := sectionFields(rf, S_PREMIUM);
  var sp := sectionPresent(rf, S_POLICY);
  var sl := sectionPresent(rf, S_LOCATION);
  var sc := sectionPresent(rf, S_COVERAGE);
  var sm := sectionPresent(rf, S_PREMIUM);
  Dec(sp, sl, sc, sm,
      (if sp then fieldErrs(fp, REQ_POLICY, 0) else []),
      (if sl then fieldErrs(fl, REQ_LOCATION, 0) else []),
      (if sc then fieldErrs(fc, REQ_COVERAGE, 0) else []),
      (if sm then fieldErrs(fm, REQ_PREMIUM, 0) else []),
      ptBad(fp), dateBadOf(fp), ppBad(fm), ctBad(fl),
      covErrs(fc, REQ_COVERAGE, 0), ratioPct(fc), piiOf(rec, fuel))
}

// ---- the contract ----------------------------------------------------------

method TwinCompute(d: Dec) returns (o: Out)
  // SPEC S1
  ensures o.record_valid == (|errorsOf(d)| == 0)
  // SPEC S2
  ensures o.error_count <= |errorsOf(d)|
  ensures |errorsOf(d)| <= o.error_count
  // SPEC S3
  ensures o.warning_count <= |warningsOf(d)|
  ensures |warningsOf(d)| <= o.warning_count
  // SPEC S4
  ensures o.sections_present <= presentCount(d)
  ensures presentCount(d) <= o.sections_present
  // SPEC S5
  ensures o.sections_required <= 4
  ensures 4 <= o.sections_required
  // SPEC S6
  ensures o.errors == errorsOf(d)
  // SPEC S7
  ensures o.warnings == warningsOf(d)
  // SPEC S8
  ensures o.pii_fields_found == d.pii
  // SPEC S9
  ensures o.section_results == resultsOf(d)
  // SPEC S10-S14
  ensures o.standard_version == STANDARD_VERSION && o.table_source == TABLE_SOURCE
         && o.regulatory_basis == REG_BASIS && o.pii_note == PII_NOTE
         && o.not_legal_advice == NOT_LEGAL_ADVICE
{
  var es := errorsOf(d);
  var ws := warningsOf(d);
  o := Out(|es| == 0, STANDARD_VERSION, presentCount(d), 4, resultsOf(d), es, ws, d.pii,
           |es|, |ws|, TABLE_SOURCE, REG_BASIS, PII_NOTE, NOT_LEGAL_ADVICE);
}

// The raw entry point: performs every check, lookup, sum and decision through
// decOf, then hands the decisions to TwinCompute once.
method TwinComputeFull(rec: RawVal, fuel: nat) returns (o: Out)
  // SPEC S1
  ensures o.record_valid == (|errorsOf(decOf(rec, fuel))| == 0)
  // SPEC S2
  ensures o.error_count <= |errorsOf(decOf(rec, fuel))|
  ensures |errorsOf(decOf(rec, fuel))| <= o.error_count
  // SPEC S4
  ensures o.sections_present <= presentCount(decOf(rec, fuel))
  ensures presentCount(decOf(rec, fuel)) <= o.sections_present
  // SPEC S6
  ensures o.errors == errorsOf(decOf(rec, fuel))
{
  var d := decOf(rec, fuel);
  o := TwinCompute(d);
}

// The raw entry point's contract consumer. A method body is opaque at a call
// site, so a dropped or weakened line above leaves one of these unprovable.
method AssertSpecRaw(rec: RawVal, fuel: nat)
{
  var o := TwinComputeFull(rec, fuel);
  assert o.record_valid == (|errorsOf(decOf(rec, fuel))| == 0);
  assert o.error_count <= |errorsOf(decOf(rec, fuel))|;
  assert |errorsOf(decOf(rec, fuel))| <= o.error_count;
  assert o.sections_present <= presentCount(decOf(rec, fuel));
  assert presentCount(decOf(rec, fuel)) <= o.sections_present;
  assert o.errors == errorsOf(decOf(rec, fuel));
}

method AssertSpec(d: Dec)
{
  var o := TwinCompute(d);
  assert o.record_valid == (|errorsOf(d)| == 0);
  assert o.error_count <= |errorsOf(d)|;
  assert |errorsOf(d)| <= o.error_count;
  assert o.warning_count <= |warningsOf(d)|;
  assert |warningsOf(d)| <= o.warning_count;
  assert o.sections_present <= presentCount(d);
  assert presentCount(d) <= o.sections_present;
  assert o.sections_required <= 4;
  assert 4 <= o.sections_required;
  assert o.errors == errorsOf(d);
  assert o.warnings == warningsOf(d);
  assert o.pii_fields_found == d.pii;
  assert o.section_results == resultsOf(d);
  assert o.standard_version == STANDARD_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REG_BASIS;
  assert o.pii_note == PII_NOTE;
  assert o.not_legal_advice == NOT_LEGAL_ADVICE;
}

lemma SectionShape(d: Dec)
{
  var r := resultsOf(d);
  assert r.policy.present == d.s_policy;
}

method Witness()
{
  var o1 := TwinComputeFull(RVobj([]), 64);
  assert !o1.record_valid;
  assert o1.error_count == 4;
  assert o1.sections_present == 0;
  var o2 := TwinComputeFull(RVobj([Field("coverage", RVobj([]))]), 64);
  FeMsgsLength("coverage", fieldErrs([], REQ_COVERAGE, 0), 0);
  assert o2.error_count == 7;
  assert o2.sections_present == 1;
}
