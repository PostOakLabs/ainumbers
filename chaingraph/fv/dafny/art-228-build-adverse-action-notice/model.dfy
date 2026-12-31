// art-228-build-adverse-action-notice: exact model of compute(), the Regulation B adverse action notice composer.
// The raw input arrives tagged; a number carries its JavaScript string form and its value (used only to order ranks).
// Out of domain: a null factor entry (the tool throws), text used where a number is read, an array or object
// used where a number is read, non-ASCII text in an upper-cased or lower-cased field, a reason code that names
// an Object member, and text with an unpaired surrogate.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>, val: real) | JStr(s: seq<char>) | JOdd
           | JArr(items: seq<J>) | JObj(keys: seq<seq<char>>, vals: seq<J>)

datatype Num = Num(text: seq<char>, val: real)

function UpChar(c: char): char
{
  if c == 'a' then 'A' else if c == 'b' then 'B' else if c == 'c' then 'C'
  else if c == 'd' then 'D' else if c == 'e' then 'E' else if c == 'f' then 'F'
  else if c == 'g' then 'G' else if c == 'h' then 'H' else if c == 'i' then 'I'
  else if c == 'j' then 'J' else if c == 'k' then 'K' else if c == 'l' then 'L'
  else if c == 'm' then 'M' else if c == 'n' then 'N' else if c == 'o' then 'O'
  else if c == 'p' then 'P' else if c == 'q' then 'Q' else if c == 'r' then 'R'
  else if c == 's' then 'S' else if c == 't' then 'T' else if c == 'u' then 'U'
  else if c == 'v' then 'V' else if c == 'w' then 'W' else if c == 'x' then 'X'
  else if c == 'y' then 'Y' else if c == 'z' then 'Z' else c
}

function LoChar(c: char): char
{
  if c == 'A' then 'a' else if c == 'B' then 'b' else if c == 'C' then 'c'
  else if c == 'D' then 'd' else if c == 'E' then 'e' else if c == 'F' then 'f'
  else if c == 'G' then 'g' else if c == 'H' then 'h' else if c == 'I' then 'i'
  else if c == 'J' then 'j' else if c == 'K' then 'k' else if c == 'L' then 'l'
  else if c == 'M' then 'm' else if c == 'N' then 'n' else if c == 'O' then 'o'
  else if c == 'P' then 'p' else if c == 'Q' then 'q' else if c == 'R' then 'r'
  else if c == 'S' then 's' else if c == 'T' then 't' else if c == 'U' then 'u'
  else if c == 'V' then 'v' else if c == 'W' then 'w' else if c == 'X' then 'x'
  else if c == 'Y' then 'y' else if c == 'Z' then 'z' else c
}

function Upper(s: seq<char>): seq<char>
{
  if |s| == 0 then [] else [UpChar(s[0])] + Upper(s[1..])
}

function Lower(s: seq<char>): seq<char>
{
  if |s| == 0 then [] else [LoChar(s[0])] + Lower(s[1..])
}

const ACTION_PREFIX: seq<char> := "We have taken the following action on your application: "
const HEADER_SUFFIX: seq<char> := " -- Adverse Action Notice"
const ECOA_STATEMENT: seq<char> := "The federal Equal Credit Opportunity Act prohibits creditors from discriminating against credit applicants on the basis of race, color, religion, national origin, sex, marital status, age, because all or part of the applicant's income derives from any public assistance program, or because the applicant has in good faith exercised any right under the Consumer Credit Protection Act. The federal agency that administers compliance with this law concerning this creditor is: [Insert applicable federal agency]."
const FREE_COPY: seq<char> := "You have the right to obtain a free copy of your consumer report from the consumer reporting agency named above, if you request it no later than 60 days after you receive this notice."
const DISPUTE: seq<char> := "If you find that any information in the consumer report used in making this credit decision is inaccurate, you have the right to dispute the matter with the reporting agency."
const NOTICE_TYPE: seq<char> := "adverse_action"
const REGULATION: seq<char> := "Reg B §1002.9 (12 CFR Part 1002); FCRA §615(a) (15 USC §1681m)"
const RETENTION: seq<char> := "ECOA Reg B §1002.12: 25-month record retention for credit application files"
const ANCHOR: seq<char> := "Anchor this execution receipt at anchor.ainumbers.co to create durable, timestamped evidence per Reg B §1002.12(b)(4)"
const REG_BASIS: seq<char> := "Reg B §1002.9 (12 CFR Part 1002); ECOA 15 USC §1691(d); FCRA §615(a) 15 USC §1681m(a); CFPB Circular 2022-03; CFPB Circular 2023-03"
const TABLE_VERSION: seq<char> := "REG-B-NOTICE-BUILDER-2024-CFPB-CIRC-2023-03"
const TABLE_SOURCE: seq<char> := "CFPB Circular 2022-03 (Aug 2022); CFPB Circular 2023-03 (Sep 2023); FICO public reason codes (myFICO.com); VantageScore public reason codes (vantagescore.com)"
const PII_NOTE: seq<char> := "All inputs are processed locally in your browser. No data is transmitted. Use synthetic placeholders only."

function FallbackDesc(code: seq<char>, source: seq<char>): seq<char>
{
  "Reason code " + code + " (" + (if |source| == 0 then "unspecified source" else source) + ")"
}

function FicoDesc(code: seq<char>): seq<char>
{
  if code == "01" then "Amount owed on accounts is too high"
  else if code == "02" then "Level of delinquency on accounts"
  else if code == "03" then "Too few bank revolving accounts"
  else if code == "04" then "Too many bank or national revolving accounts"
  else if code == "05" then "Too many accounts with balances"
  else if code == "06" then "Too many consumer finance company accounts"
  else if code == "07" then "Account payment history is too new to rate"
  else if code == "08" then "Too many recent inquiries in the last 12 months"
  else if code == "09" then "Too many accounts recently opened"
  else if code == "10" then "Proportion of balances to credit limits too high on bank revolving or other revolving accounts"
  else if code == "11" then "Amount owed on revolving accounts is too high"
  else if code == "12" then "Length of time revolving accounts have been established"
  else if code == "13" then "Time since delinquency is too recent or unknown"
  else if code == "14" then "Length of time accounts have been established"
  else if code == "15" then "Lack of recent bank revolving information"
  else if code == "16" then "Lack of recent revolving account information"
  else if code == "17" then "No recent non-mortgage balance information"
  else if code == "18" then "Number of accounts with delinquency"
  else if code == "19" then "Too few accounts currently paid as agreed"
  else if code == "20" then "Length of time since derogatory public record or collection is too short"
  else if code == "21" then "Amount past due on accounts"
  else if code == "22" then "Serious delinquency, derogatory public record, or collection filed"
  else if code == "23" then "Number of bank or national revolving accounts with balances"
  else if code == "24" then "No recent revolving balances"
  else if code == "25" then "Length of time installment loans have been established"
  else if code == "26" then "Number of revolving accounts"
  else if code == "27" then "Number of established accounts"
  else if code == "28" then "Number of open accounts (installment, revolving, mortgage, consumer finance)"
  else if code == "29" then "No recent bankcard balances"
  else if code == "30" then "Time since most recent account opening is too short"
  else if code == "31" then "Too few accounts with recent payment information"
  else if code == "32" then "Lack of recent installment loan information"
  else if code == "33" then "Proportion of loan balances to loan amounts is too high"
  else if code == "34" then "Amount owed on delinquent accounts"
  else if code == "38" then "Serious delinquency"
  else if code == "39" then "Serious delinquency and public record or collection filed"
  else if code == "40" then "Derogatory public record or collection filed"
  else ""
}

function VsDesc(code: seq<char>): seq<char>
{
  if code == "VS001" then "The proportion of balances to credit limits on bank revolving or other revolving accounts is too high"
  else if code == "VS002" then "The proportion of balances to credit limits on revolving bank accounts is too high"
  else if code == "VS003" then "Payment history: delinquency"
  else if code == "VS004" then "Age/length of credit history is too short"
  else if code == "VS005" then "Too many accounts with recent delinquencies"
  else if code == "VS006" then "Too few accounts with no late payments"
  else if code == "VS007" then "Too many inquiries in the past 12 months"
  else if code == "VS008" then "Proportion of balance to high credit on bank card accounts"
  else if code == "VS009" then "Too many open accounts"
  else if code == "VS010" then "Amount owed on accounts is too high"
  else if code == "VS011" then "Time since most recent public record is too recent or unknown"
  else if code == "VS012" then "Accounts with derogatory status"
  else if code == "VS013" then "Number of recent inquiries"
  else if code == "VS014" then "Length of time since delinquency is too recent or unknown"
  else if code == "VS015" then "Number of accounts with delinquency"
  else ""
}

function Describe(code: seq<char>, source: seq<char>): seq<char>
{
  var s := Lower(source);
  if s == "fico" || s == "" then
    (if FicoDesc(code) == "" then FallbackDesc(code, s) else FicoDesc(code))
  else if s == "vantagescore" then
    (if VsDesc(code) == "" then FallbackDesc(code, s) else VsDesc(code))
  else FallbackDesc(code, s)
}

datatype Reason = Reason(rank: Num, code: seq<char>, source: seq<char>, description: seq<char>, shap_value: Num)
datatype NoticeReason = NoticeReason(position: int, code: seq<char>, source: seq<char>, description: seq<char>)
datatype Score = Score(score: Num, score_source: seq<char>, score_range: seq<char>, score_date: seq<char>, key_factors: seq<seq<char>>)
datatype Rights = Rights(cra_name: seq<char>, cra_address: seq<char>, cra_phone: seq<char>, free_copy_statement: seq<char>, dispute_statement: seq<char>)

datatype Out = Out(
  header: seq<char>, applicant: seq<char>, date: seq<char>, action_statement: seq<char>,
  reasons: seq<NoticeReason>, ecoa_statement: seq<char>,
  has_score: bool, disclosure: Score, rights: Rights,
  resolved_reasons: seq<Reason>,
  notice_type: seq<char>, action_taken: seq<char>, reason_count: int, reason_codes: seq<seq<char>>,
  credit_score_disclosed: bool, fcra_rights_included: bool, ecoa_rights_included: bool,
  regulation: seq<char>, retention_requirement: seq<char>, anchor_recommendation: seq<char>,
  compliance_flags_raised: int, regulatory_basis: seq<char>, table_version: seq<char>, table_source: seq<char>, pii_note: seq<char>
)

const ProtoNames: seq<seq<char>> := ["constructor", "toString", "toLocaleString", "valueOf", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable", "__proto__", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"]

function Lookup(ks: seq<seq<char>>, vs: seq<J>, k: seq<char>): J
  decreases |ks|
{
  if |ks| == 0 || |vs| == 0 then JUndef else if ks[0] == k then vs[0] else Lookup(ks[1..], vs[1..], k)
}

function Get(o: J, k: seq<char>): J
{
  if o.JObj? then Lookup(o.keys, o.vals, k) else JUndef
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != "0" && t != "NaN"
  case JStr(s) => s != ""
  case _ => true
}

function Or(v: J, w: J): J
{
  if Truthy(v) then v else w
}

predicate Space(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && Space(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && Space(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function SafeStr(v: J): seq<char>
{
  if v.JStr? then TrimRight(TrimLeft(v.s)) else ""
}

predicate Ascii(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> s[i] as int < 128
}

function Digit(d: int): char
  requires 0 <= d <= 9
{
  "0123456789"[d]
}

function NatNum(n: nat): Num
  requires n < 1000
{
  if n < 10 then Num([Digit(n)], n as real) else Num([Digit(n / 100), Digit(n / 10 % 10), Digit(n % 10)], n as real)
}

predicate NonFinite(t: seq<char>)
{
  t == "NaN" || t == "Infinity" || t == "-Infinity"
}

// Number(v) for the shapes in the domain, with the default for a non-finite result
function SafeNum(v: J, def: Num): Num
{
  match v
  case JNull => Num("0", 0.0)
  case JBool(b) => if b then Num("1", 1.0) else Num("0", 0.0)
  case JNum(t, x) => if NonFinite(t) then def else Num(t, x)
  case JStr(s) => if s == "" then Num("0", 0.0) else def
  case _ => def
}

predicate NumSafe(v: J)
{
  v.JUndef? || v.JNull? || v.JBool? || v.JNum? || (v.JStr? && v.s == "")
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

function Factors(pp: J): seq<J>
{
  var v := Get(pp, "factor_codes");
  if !v.JArr? then [] else if |v.items| <= 4 then v.items else v.items[..4]
}

function CodeOf(f: J): seq<char>
{
  SafeStr(Or(Get(f, "code"), f))
}

function SourceOf(pp: J, f: J): seq<char>
{
  SafeStr(Or(Get(f, "source"), Or(Get(pp, "reason_code_source"), JStr("fico"))))
}

predicate FactorSafe(pp: J, f: J)
{
  !f.JUndef? && !f.JNull? && NumSafe(Get(f, "rank")) && NumSafe(Get(f, "shap_value")) &&
  Ascii(SourceOf(pp, f)) && CodeOf(f) !in ProtoNames
}

function ActionTaken(pp: J): seq<char>
{
  SafeStr(Or(Get(pp, "action_taken"), JStr("denied")))
}

predicate InModel(pp: J)
{
  Clean(pp) && Ascii(ActionTaken(pp)) &&
  NumSafe(Get(pp, "credit_score")) && NumSafe(Get(pp, "score_range_low")) && NumSafe(Get(pp, "score_range_high")) &&
  forall i :: 0 <= i < |Factors(pp)| ==> FactorSafe(pp, Factors(pp)[i])
}

function ResolveOne(pp: J, f: J, i: nat): Reason
  requires i < 4
{
  var code := CodeOf(f);
  var source := SourceOf(pp, f);
  Reason(SafeNum(Get(f, "rank"), NatNum(i + 1)), code, source, Describe(code, source), SafeNum(Get(f, "shap_value"), Num("0", 0.0)))
}

function Resolve(pp: J): seq<Reason>
{
  var fs := Factors(pp);
  seq(|fs|, i requires 0 <= i < |fs| => ResolveOne(pp, fs[i], i))
}

// stable insertion by rank, ties keep input order
function Insert(r: Reason, xs: seq<Reason>): (out: seq<Reason>)
  decreases |xs|
  ensures |out| == |xs| + 1
  ensures multiset(out) == multiset(xs) + multiset{r}
{
  if |xs| == 0 then [r]
  else if r.rank.val <= xs[0].rank.val then [r] + xs
  else
    assert xs == [xs[0]] + xs[1..];
    [xs[0]] + Insert(r, xs[1..])
}

function SortReasons(xs: seq<Reason>): (out: seq<Reason>)
  decreases |xs|
  ensures |out| == |xs|
  ensures multiset(out) == multiset(xs)
{
  if |xs| == 0 then []
  else
    assert xs == [xs[0]] + xs[1..];
    Insert(xs[0], SortReasons(xs[1..]))
}

predicate Sorted(xs: seq<Reason>)
{
  forall i, j :: 0 <= i < j < |xs| ==> xs[i].rank.val <= xs[j].rank.val
}

lemma InsertSortedSorted(r: Reason, xs: seq<Reason>)
  requires Sorted(xs)
  ensures Sorted(Insert(r, xs))
  decreases |xs|
{
  if |xs| > 0 && !(r.rank.val <= xs[0].rank.val) {
    InsertSortedSorted(r, xs[1..]);
    var tail := Insert(r, xs[1..]);
    forall j | 0 <= j < |tail|
      ensures xs[0].rank.val <= tail[j].rank.val
    {
      assert tail[j] in multiset(tail);
      if tail[j] != r {
        assert tail[j] in multiset(xs[1..]);
        var k :| 0 <= k < |xs[1..]| && xs[1..][k] == tail[j];
        assert xs[k + 1] == tail[j];
      }
    }
    assert Insert(r, xs) == [xs[0]] + tail;
  }
}

lemma SortSorted(xs: seq<Reason>)
  ensures Sorted(SortReasons(xs))
  decreases |xs|
{
  if |xs| > 0 {
    SortSorted(xs[1..]);
    InsertSortedSorted(xs[0], SortReasons(xs[1..]));
  }
}

function Notice(rs: seq<Reason>): seq<NoticeReason>
{
  seq(|rs|, i requires 0 <= i < |rs| => NoticeReason(i + 1, rs[i].code, rs[i].source, rs[i].description))
}

function Descriptions(rs: seq<Reason>): seq<seq<char>>
{
  seq(|rs|, i requires 0 <= i < |rs| => rs[i].description)
}

function Codes(rs: seq<Reason>): seq<seq<char>>
{
  seq(|rs|, i requires 0 <= i < |rs| => rs[i].code)
}

method TwinCompute(pp: J) returns (ood: bool, o: Out)
  ensures forall i, j :: 0 <= i < j < |o.resolved_reasons| ==> o.resolved_reasons[i].rank.val <= o.resolved_reasons[j].rank.val
  ensures o.resolved_reasons == SortReasons(Resolve(pp))
  ensures o.reasons == Notice(o.resolved_reasons)
  ensures o.reason_count == |Factors(pp)| && o.reason_count <= 4
  ensures o.reason_codes == Codes(o.resolved_reasons)
  ensures o.header == SafeStr(Or(Get(pp, "creditor_name"), JStr("[Creditor Name]"))) + HEADER_SUFFIX
  ensures o.applicant == SafeStr(Or(Get(pp, "applicant_name_placeholder"), JStr("Applicant")))
  ensures o.date == SafeStr(Get(pp, "date_of_action"))
  ensures o.action_statement == ACTION_PREFIX + Upper(ActionTaken(pp))
  ensures o.action_taken == ActionTaken(pp)
  ensures o.ecoa_statement == ECOA_STATEMENT
  ensures o.has_score == (Get(pp, "credit_score_used") == JBool(true))
  ensures o.disclosure.score == SafeNum(Get(pp, "credit_score"), Num("0", 0.0))
  ensures o.disclosure.score_source == SafeStr(Get(pp, "credit_score_source"))
  ensures o.disclosure.score_range == SafeNum(Get(pp, "score_range_low"), Num("300", 300.0)).text + " to " + SafeNum(Get(pp, "score_range_high"), Num("850", 850.0)).text
  ensures o.disclosure.score_date == o.date
  ensures o.disclosure.key_factors == Descriptions(o.resolved_reasons)
  ensures o.rights == Rights(SafeStr(Get(pp, "credit_bureau_name")), SafeStr(Get(pp, "credit_bureau_address")), SafeStr(Get(pp, "credit_bureau_phone")), FREE_COPY, DISPUTE)
  ensures o.credit_score_disclosed == o.has_score
  ensures o.fcra_rights_included == o.has_score
  ensures o.ecoa_rights_included
  ensures o.compliance_flags_raised == (if |Factors(pp)| == 0 then 1 else 0)
  ensures o.notice_type == NOTICE_TYPE && o.regulation == REGULATION && o.retention_requirement == RETENTION && o.anchor_recommendation == ANCHOR
  ensures o.regulatory_basis == REG_BASIS && o.table_version == TABLE_VERSION && o.table_source == TABLE_SOURCE && o.pii_note == PII_NOTE
{
  ood := !InModel(pp);
  var rs := SortReasons(Resolve(pp));
  SortSorted(Resolve(pp));
  var date := SafeStr(Get(pp, "date_of_action"));
  var used := Get(pp, "credit_score_used") == JBool(true);
  var score := Score(SafeNum(Get(pp, "credit_score"), Num("0", 0.0)), SafeStr(Get(pp, "credit_score_source")),
    SafeNum(Get(pp, "score_range_low"), Num("300", 300.0)).text + " to " + SafeNum(Get(pp, "score_range_high"), Num("850", 850.0)).text, date, Descriptions(rs));
  var rights := Rights(SafeStr(Get(pp, "credit_bureau_name")), SafeStr(Get(pp, "credit_bureau_address")), SafeStr(Get(pp, "credit_bureau_phone")), FREE_COPY, DISPUTE);
  o := Out(
    SafeStr(Or(Get(pp, "creditor_name"), JStr("[Creditor Name]"))) + HEADER_SUFFIX,
    SafeStr(Or(Get(pp, "applicant_name_placeholder"), JStr("Applicant"))),
    date, ACTION_PREFIX + Upper(ActionTaken(pp)), Notice(rs), ECOA_STATEMENT,
    used, score, rights, rs,
    NOTICE_TYPE, ActionTaken(pp), |rs|, Codes(rs), used, used, true,
    REGULATION, RETENTION, ANCHOR,
    (if |rs| == 0 then 1 else 0), REG_BASIS, TABLE_VERSION, TABLE_SOURCE, PII_NOTE);
}

method TwinComputeFull(pp: J) returns (ood: bool, o: Out)
{
  ood, o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var ood, o := TwinCompute(pp);
  assert forall i, j :: 0 <= i < j < |o.resolved_reasons| ==> o.resolved_reasons[i].rank.val <= o.resolved_reasons[j].rank.val;
  assert o.resolved_reasons == SortReasons(Resolve(pp));
  assert o.reasons == Notice(o.resolved_reasons);
  assert o.reason_count == |Factors(pp)| && o.reason_count <= 4;
  assert o.reason_codes == Codes(o.resolved_reasons);
  assert o.header == SafeStr(Or(Get(pp, "creditor_name"), JStr("[Creditor Name]"))) + HEADER_SUFFIX;
  assert o.applicant == SafeStr(Or(Get(pp, "applicant_name_placeholder"), JStr("Applicant")));
  assert o.date == SafeStr(Get(pp, "date_of_action"));
  assert o.action_statement == ACTION_PREFIX + Upper(ActionTaken(pp));
  assert o.action_taken == ActionTaken(pp);
  assert o.ecoa_statement == ECOA_STATEMENT;
  assert o.has_score == (Get(pp, "credit_score_used") == JBool(true));
  assert o.disclosure.score == SafeNum(Get(pp, "credit_score"), Num("0", 0.0));
  assert o.disclosure.score_source == SafeStr(Get(pp, "credit_score_source"));
  assert o.disclosure.score_range == SafeNum(Get(pp, "score_range_low"), Num("300", 300.0)).text + " to " + SafeNum(Get(pp, "score_range_high"), Num("850", 850.0)).text;
  assert o.disclosure.score_date == o.date;
  assert o.disclosure.key_factors == Descriptions(o.resolved_reasons);
  assert o.rights == Rights(SafeStr(Get(pp, "credit_bureau_name")), SafeStr(Get(pp, "credit_bureau_address")), SafeStr(Get(pp, "credit_bureau_phone")), FREE_COPY, DISPUTE);
  assert o.credit_score_disclosed == o.has_score;
  assert o.fcra_rights_included == o.has_score;
  assert o.ecoa_rights_included;
  assert o.compliance_flags_raised == (if |Factors(pp)| == 0 then 1 else 0);
  assert o.notice_type == NOTICE_TYPE && o.regulation == REGULATION && o.retention_requirement == RETENTION && o.anchor_recommendation == ANCHOR;
  assert o.regulatory_basis == REG_BASIS && o.table_version == TABLE_VERSION && o.table_source == TABLE_SOURCE && o.pii_note == PII_NOTE;
}

lemma {:isolate_assertions} DescribeCases()
  ensures Describe("01", "fico") == "Amount owed on accounts is too high"
  ensures Describe("VS003", "VantageScore") == "Payment history: delinquency"
  ensures Describe("99", "x") == "Reason code 99 (x)"
{
  assert Lower("e") == "e";
  assert Lower("re") == "re";
  assert Lower("ore") == "ore";
  assert Lower("core") == "core";
  assert Lower("Score") == "score";
  assert Lower("eScore") == "escore";
  assert Lower("geScore") == "gescore";
  assert Lower("ageScore") == "agescore";
  assert Lower("tageScore") == "tagescore";
  assert Lower("ntageScore") == "ntagescore";
  assert Lower("antageScore") == "antagescore";
  assert Lower("VantageScore") == "vantagescore";
  assert Lower("x") == "x";
  assert Lower("o") == "o";
  assert Lower("co") == "co";
  assert Lower("ico") == "ico";
  assert Lower("fico") == "fico";
  assert VsDesc("VS003") == "Payment history: delinquency";
}

lemma TrimCases()
  ensures SafeStr(JStr(" a ")) == "a" && SafeStr(JBool(true)) == ""
{
}
