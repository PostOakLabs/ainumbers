// Target: art-581-emir3-simm-approval-scope-classifier
// Dafny model. Model of compute(pp)'s output_payload over exact bools
// and seq<char>. NO float types anywhere, and NO SIMM methodology content.
// Inputs are POST-DEFAULTS/POST-COERCION by the driver where applicable.

datatype Verdict = InScope | OutOfScope | Indeterminate

const DEFAULT_DATE: seq<char> := "2026-08-07"
const ONBOARDING_CLOSE: seq<char> := "2026-08-31"
const METHODOLOGY: seq<char> := "deliberately_absent"

function isDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function digitVal(c: char): int
{
  if c == '0' then 0 else if c == '1' then 1 else if c == '2' then 2
  else if c == '3' then 3 else if c == '4' then 4 else if c == '5' then 5
  else if c == '6' then 6 else if c == '7' then 7 else if c == '8' then 8
  else if c == '9' then 9 else 0
}

function validDate(s: seq<char>): bool
{
  if |s| != 10 then false else
    isDigit(s[0]) && isDigit(s[1]) && isDigit(s[2]) && isDigit(s[3]) &&
    s[4] == '-' && isDigit(s[5]) && isDigit(s[6]) && s[7] == '-' &&
    isDigit(s[8]) && isDigit(s[9])
}

function safeDate(s: seq<char>): seq<char>
{
  if validDate(s) then s else DEFAULT_DATE
}

function dateYear(s: seq<char>): int
  requires validDate(s)
{
  1000 * digitVal(s[0]) + 100 * digitVal(s[1]) + 10 * digitVal(s[2]) + digitVal(s[3])
}

function dateMonth(s: seq<char>): int
  requires validDate(s)
{
  10 * digitVal(s[5]) + digitVal(s[6])
}

function dateDay(s: seq<char>): int
  requires validDate(s)
{
  10 * digitVal(s[8]) + digitVal(s[9])
}

function afterClose(s: seq<char>): bool
  requires validDate(s)
{
  var y := dateYear(s);
  var m := dateMonth(s);
  var d := dateDay(s);
  y > 2026 || (y == 2026 && (m > 8 || (m == 8 && d > 31)))
}

function safeModelType(s: seq<char>): seq<char>
{
  if s == "isda_simm" || s == "internal_model" || s == "none" then s else "none"
}

function safeModelStatus(s: seq<char>): seq<char>
{
  if s == "new_application" || s == "modification" || s == "already_authorised" || s == "not_applicable" then s else "not_applicable"
}

function ncaVerdict(subject: bool, mt: seq<char>, ms: seq<char>, ca: bool): Verdict
{
  var facts := subject && mt != "none" && (ms == "new_application" || ms == "modification");
  if !facts then OutOfScope
  else if !ca then Indeterminate
  else InScope
}

function ebaVerdict(mt: seq<char>): Verdict
{
  if mt == "isda_simm" then InScope else OutOfScope
}

function annualVerdict(mt: seq<char>, ms: seq<char>): Verdict
{
  if mt == "isda_simm" && ms == "already_authorised" then InScope
  else if mt == "isda_simm" && ms == "new_application" then Indeterminate
  else OutOfScope
}

function onboardingVerdict(mt: seq<char>, ms: seq<char>, d: seq<char>): Verdict
  requires validDate(d)
{
  if mt != "isda_simm" || ms == "not_applicable" then OutOfScope
  else if afterClose(d) then Indeterminate
  else InScope
}

datatype Out = Out(
  v1: Verdict,
  v2: Verdict,
  v3: Verdict,
  v4: Verdict,
  counterparty: seq<char>,
  subject: bool,
  model_type: seq<char>,
  model_status: seq<char>,
  ca_declared: bool,
  date: seq<char>,
  methodology: seq<char>,
  isda_endorsement: bool
)

lemma SafeDateIsValid(s: seq<char>)
  ensures validDate(safeDate(s))
{
  if validDate(s) {
  } else {
  }
}

lemma VerdictHelpers()
  ensures validDate("2026-08-07") && !validDate("26-08-07")
  ensures safeDate("") == DEFAULT_DATE
  ensures dateYear("2026-08-07") == 2026
  ensures dateMonth("2026-08-07") == 8
  ensures dateDay("2026-08-07") == 7
  ensures !afterClose("2026-08-07")
  ensures afterClose("2026-09-01")
  ensures safeModelType("bogus") == "none"
  ensures safeModelStatus("bogus") == "not_applicable"
  ensures ncaVerdict(true, "isda_simm", "new_application", true) == InScope
  ensures ncaVerdict(true, "isda_simm", "new_application", false) == Indeterminate
  ensures ncaVerdict(true, "isda_simm", "already_authorised", true) == OutOfScope
  ensures ebaVerdict("isda_simm") == InScope
  ensures ebaVerdict("internal_model") == OutOfScope
  ensures annualVerdict("isda_simm", "new_application") == Indeterminate
  ensures annualVerdict("isda_simm", "already_authorised") == InScope
  ensures onboardingVerdict("isda_simm", "new_application", "2026-08-07") == InScope
  ensures onboardingVerdict("isda_simm", "new_application", "2026-09-01") == Indeterminate
{
}

method TwinCompute(
  counterparty_echo: seq<char>, subject: bool,
  model_type: seq<char>, model_status: seq<char>,
  ca_declared: bool, date: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.v1 == ncaVerdict(subject, safeModelType(model_type), safeModelStatus(model_status), ca_declared)
  // SPEC S2
  ensures o.v2 == ebaVerdict(safeModelType(model_type))
  // SPEC S3
  ensures o.v3 == annualVerdict(safeModelType(model_type), safeModelStatus(model_status))
  // SPEC S4
  ensures o.v4 == onboardingVerdict(safeModelType(model_type), safeModelStatus(model_status), safeDate(date))
  // SPEC S5
  ensures o.counterparty == counterparty_echo
  // SPEC S6
  ensures o.subject == subject
  // SPEC S7
  ensures o.model_type == safeModelType(model_type)
  // SPEC S8
  ensures o.model_status == safeModelStatus(model_status)
  // SPEC S9
  ensures o.ca_declared == ca_declared
  // SPEC S10
  ensures o.date == safeDate(date)
  // SPEC S11
  ensures o.methodology == METHODOLOGY
  // SPEC S12
  ensures o.isda_endorsement == false
  // CANDIDATE S13
  ensures o.v1 == Indeterminate ==> o.ca_declared == false
{
  SafeDateIsValid(date);
  var mt := safeModelType(model_type);
  var ms := safeModelStatus(model_status);
  var d := safeDate(date);
  var v1 := ncaVerdict(subject, mt, ms, ca_declared);
  var v2 := ebaVerdict(mt);
  var v3 := annualVerdict(mt, ms);
  var v4 := onboardingVerdict(mt, ms, d);
  o := Out(v1, v2, v3, v4, counterparty_echo, subject, mt, ms, ca_declared, d, METHODOLOGY, false);
}

method AssertSpec(
  counterparty_echo: seq<char>, subject: bool,
  model_type: seq<char>, model_status: seq<char>,
  ca_declared: bool, date: seq<char>
)
{
  var o := TwinCompute(counterparty_echo, subject, model_type, model_status, ca_declared, date);
  assert o.v1 == ncaVerdict(subject, safeModelType(model_type), safeModelStatus(model_status), ca_declared);
  assert o.v2 == ebaVerdict(safeModelType(model_type));
  assert o.v3 == annualVerdict(safeModelType(model_type), safeModelStatus(model_status));
  assert o.v4 == onboardingVerdict(safeModelType(model_type), safeModelStatus(model_status), safeDate(date));
  assert o.counterparty == counterparty_echo;
  assert o.subject == subject;
  assert o.model_type == safeModelType(model_type);
  assert o.model_status == safeModelStatus(model_status);
  assert o.ca_declared == ca_declared;
  assert o.date == safeDate(date);
  assert o.methodology == METHODOLOGY;
  assert o.isda_endorsement == false;
  assert o.v1 == Indeterminate ==> o.ca_declared == false;
  SafeDateIsValid(date);
  VerdictHelpers();
}
