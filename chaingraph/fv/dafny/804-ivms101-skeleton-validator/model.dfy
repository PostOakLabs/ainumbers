// Structural and code-list validation of an IVMS101 travel-rule payload
// supplied as a zero-PII skeleton. Every free-text leaf must be the literal
// "SYNTHETIC" or a length marker {"len": n}; code-list leaves are checked
// against the pinned enumerations and country list. The result is the sorted
// list of {path, rule_id, section} violations, the validity flag and the
// derived mirrors (rules checked, violation count, errors).
//
// Input is modelled as a JSON value: strings are seq<char>, integral numbers
// are exact ints, and every other scalar is kept only by its type tag. Paths
// and section identifiers are exact text. Case folding for code-list and
// identifier-type comparisons reproduces the tool's JavaScript toUpperCase
// mapping for every character whose upper-case form is ASCII, including
// multi-character expansions.

datatype JField = JField(key: seq<char>, val: JVal)

datatype JVal =
  JUndef
  | JNull
  | JBool(b: bool)
  | JInt(n: int)
  | JNonIntNum
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JObj(fields: seq<JField>)

datatype OptVal = NoVal | SomeVal(v: JVal)
datatype OptStr = NoStr | Str(s: seq<char>)

datatype Violation = Violation(path: seq<char>, rule: seq<char>, section: seq<char>)

datatype Out = Out(
  valid: bool,
  edition: seq<char>,
  declared: OptStr,
  rules: seq<seq<char>>,
  count: int,
  violations: seq<Violation>,
  errors: seq<seq<char>>
)

const PINNED_EDITION: seq<char> := "101.2023"
const EVAL_DATE: seq<char> := "2026-11-01"

const RULES: seq<seq<char>> := [
  "EDITION", "PII-REFUSAL", "REQUIRED", "CARD", "MAXLEN", "CODE", "PERSON-EXCL",
  "C1", "C2", "C3", "C4", "C5", "C6", "C7", "C8", "C9", "C10", "C11", "C12"
]

const V_EDITION: Violation := Violation("ivms101_edition", "EDITION", "5.3.18")
const V_PAYLOAD: Violation := Violation("payload", "CARD", "6")

const ISO3166: seq<seq<char>> := [
  "AD", "AE", "AF", "AG", "AI", "AL", "AM", "AO", "AQ", "AR", "AS", "AT", "AU", "AW", "AX", "AZ",
  "BA", "BB", "BD", "BE", "BF", "BG", "BH", "BI", "BJ", "BL", "BM", "BN", "BO", "BQ", "BR", "BS",
  "BT", "BV", "BW", "BY", "BZ", "CA", "CC", "CD", "CF", "CG", "CH", "CI", "CK", "CL", "CM", "CN",
  "CO", "CR", "CU", "CV", "CW", "CX", "CY", "CZ", "DE", "DJ", "DK", "DM", "DO", "DZ", "EC", "EE",
  "EG", "EH", "ER", "ES", "ET", "FI", "FJ", "FK", "FM", "FO", "FR", "GA", "GB", "GD", "GE", "GF",
  "GG", "GH", "GI", "GL", "GM", "GN", "GP", "GQ", "GR", "GS", "GT", "GU", "GW", "GY", "HK", "HM",
  "HN", "HR", "HT", "HU", "ID", "IE", "IL", "IM", "IN", "IO", "IQ", "IR", "IS", "IT", "JE", "JM",
  "JO", "JP", "KE", "KG", "KH", "KI", "KM", "KN", "KP", "KR", "KW", "KY", "KZ", "LA", "LB", "LC",
  "LI", "LK", "LR", "LS", "LT", "LU", "LV", "LY", "MA", "MC", "MD", "ME", "MF", "MG", "MH", "MK",
  "ML", "MM", "MN", "MO", "MP", "MQ", "MR", "MS", "MT", "MU", "MV", "MW", "MX", "MY", "MZ", "NA",
  "NC", "NE", "NF", "NG", "NI", "NL", "NO", "NP", "NR", "NU", "NZ", "OM", "PA", "PE", "PF", "PG",
  "PH", "PK", "PL", "PM", "PN", "PR", "PS", "PT", "PW", "PY", "QA", "RE", "RO", "RS", "RU", "RW",
  "SA", "SB", "SC", "SD", "SE", "SG", "SH", "SI", "SJ", "SK", "SL", "SM", "SN", "SO", "SR", "SS",
  "ST", "SV", "SX", "SY", "SZ", "TC", "TD", "TF", "TG", "TH", "TJ", "TK", "TL", "TM", "TN", "TO",
  "TR", "TT", "TV", "TW", "TZ", "UA", "UG", "UM", "US", "UY", "UZ", "VA", "VC", "VE", "VG", "VI",
  "VN", "VU", "WF", "WS", "YE", "YT", "ZA", "ZM", "ZW", "XX"
]

const NPNIT: seq<seq<char>> := ["ALIA", "BIRT", "MAID", "LEGL", "MISC"]
const LPNIT: seq<seq<char>> := ["LEGL", "SHRT", "TRAD"]
const ADDRT: seq<seq<char>> := ["HOME", "BIZZ", "GEOG"]
const NIT: seq<seq<char>> := ["ARNU", "CCPT", "RAID", "DRLC", "FIIN", "TXID", "SOCS", "IDCD", "LEIX", "MISC"]
const TRANSLIT: seq<seq<char>> := ["arab", "aran", "armn", "cyrl", "deva", "geor", "grek", "hani", "hebr", "kana", "kore", "thai", "othr"]
const PAYLOADVER: seq<seq<char>> := ["101", "101.2023"]

// ---- text helpers ----

function MemStr(x: seq<char>, xs: seq<seq<char>>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if x == xs[0] then true
  else MemStr(x, xs[1..])
}

// The tool upper-cases code-list and identifier-type strings with JavaScript
// toUpperCase; a character whose JavaScript upper-case form is ASCII-only can
// therefore match an ASCII code-list value through its full ASCII output.
function UpCharStr(c: char): seq<char>
{
  var n := c as int;
  if ('a' as int) <= n && n <= ('z' as int) then [((n - 32) as char)]
  else if n == 0x00DF then ['S', 'S']
  else if n == 0x0131 then ['I']
  else if n == 0x017F then ['S']
  else if n == 0xFB00 then ['F', 'F']
  else if n == 0xFB01 then ['F', 'I']
  else if n == 0xFB02 then ['F', 'L']
  else if n == 0xFB03 then ['F', 'F', 'I']
  else if n == 0xFB04 then ['F', 'F', 'L']
  else if n == 0xFB05 then ['S', 'T']
  else if n == 0xFB06 then ['S', 'T']
  else [c]
}

function UpperStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else UpCharStr(s[0]) + UpperStr(s[1..])
}

function StrCmp(a: seq<char>, b: seq<char>): int
  decreases |a| + |b|
{
  if |a| == 0 && |b| == 0 then 0
  else if |a| == 0 then -1
  else if |b| == 0 then 1
  else if (a[0] as int) < (b[0] as int) then -1
  else if (a[0] as int) > (b[0] as int) then 1
  else StrCmp(a[1..], b[1..])
}

function DigitChar(n: int): char
  requires 0 <= n < 10
{
  if n == 0 then '0'
  else if n == 1 then '1'
  else if n == 2 then '2'
  else if n == 3 then '3'
  else if n == 4 then '4'
  else if n == 5 then '5'
  else if n == 6 then '6'
  else if n == 7 then '7'
  else if n == 8 then '8'
  else '9'
}

function NatStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatStr(n / 10) + [DigitChar(n % 10)]
}

function IntStr(n: int): seq<char>
{
  if n < 0 then "-" + NatStr(-n) else NatStr(n)
}

function IsDigitC(c: char): bool
{
  ('0' as int) <= (c as int) && (c as int) <= ('9' as int)
}

function DigitVal(c: char): int
{
  (c as int) - 48
}

function DateShape(s: seq<char>): bool
{
  if |s| != 10 then false
  else IsDigitC(s[0]) && IsDigitC(s[1]) && IsDigitC(s[2]) && IsDigitC(s[3]) &&
       s[4] == '-' && IsDigitC(s[5]) && IsDigitC(s[6]) && s[7] == '-' &&
       IsDigitC(s[8]) && IsDigitC(s[9])
}

function IsLeap(y: int): bool
{
  y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
}

function DaysInMonth(y: int, m: int): int
{
  if m == 1 then 31
  else if m == 2 then (if IsLeap(y) then 29 else 28)
  else if m == 3 then 31
  else if m == 4 then 30
  else if m == 5 then 31
  else if m == 6 then 30
  else if m == 7 then 31
  else if m == 8 then 31
  else if m == 9 then 30
  else if m == 10 then 31
  else if m == 11 then 30
  else if m == 12 then 31
  else 0
}

function IsRA(s: seq<char>): bool
{
  if |s| != 8 then false
  else s[0] == 'R' && s[1] == 'A' && IsDigitC(s[2]) && IsDigitC(s[3]) &&
       IsDigitC(s[4]) && IsDigitC(s[5]) && IsDigitC(s[6]) && IsDigitC(s[7])
}

// ---- JSON accessors ----

function LookupFields(fields: seq<JField>, i: int, k: seq<char>): OptVal
  requires 0 <= i <= |fields|
  decreases |fields| - i
{
  if i >= |fields| then NoVal
  else if fields[i].key == k then SomeVal(fields[i].val)
  else LookupFields(fields, i + 1, k)
}

function GetProp(o: JVal, k: seq<char>): OptVal
{
  match o
  case JObj(fields) => LookupFields(fields, 0, k)
  case _ => NoVal
}

function GetVal(o: JVal, k: seq<char>): JVal
{
  match GetProp(o, k)
  case SomeVal(v) => v
  case NoVal => JUndef
}

function IsObjV(v: JVal): bool
{
  match v
  case JObj(_) => true
  case _ => false
}

function IsArrV(v: JVal): bool
{
  match v
  case JArr(_) => true
  case _ => false
}

function IsUndefV(v: JVal): bool
{
  v.JUndef?
}

function IsNullV(v: JVal): bool
{
  v.JNull?
}

function IsIntV(v: JVal): bool
{
  match v
  case JInt(_) => true
  case _ => false
}

function ArrItems(v: JVal): seq<JVal>
{
  match v
  case JArr(items) => items
  case _ => []
}

function AbsentForWalk(v: JVal): bool
{
  IsUndefV(v) || IsNullV(v)
}

function DefinedProp(o: JVal, k: seq<char>): bool
{
  !IsUndefV(GetVal(o, k))
}

function EditionOf(pp: JVal): seq<char>
{
  match GetVal(pp, "ivms101_edition")
  case JStr(s) => s
  case _ => ""
}

function PayloadOf(pp: JVal): JVal
{
  GetVal(pp, "payload")
}

// ---- leaf checks ----

function LeafCheck(v: JVal, p: seq<char>, maxLen: int): seq<Violation>
{
  match v
  case JStr(s) =>
    if s == "SYNTHETIC" then [] else [Violation(p, "PII-REFUSAL", "skeleton-contract")]
  case JObj(fields) =>
    if |fields| == 1 && fields[0].key == "len" then (
      match fields[0].val
      case JInt(n) =>
        if n >= 1 then (
          if n > maxLen then [Violation(p, "MAXLEN", "5.3")] else []
        ) else [Violation(p, "PII-REFUSAL", "skeleton-contract")]
      case _ => [Violation(p, "PII-REFUSAL", "skeleton-contract")]
    ) else [Violation(p, "PII-REFUSAL", "skeleton-contract")]
  case _ => [Violation(p, "PII-REFUSAL", "skeleton-contract")]
}

function LeafArr(items: seq<JVal>, p: seq<char>, i: int, maxLen: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else LeafCheck(items[i], p + "[" + IntStr(i) + "]", maxLen) + LeafArr(items, p, i + 1, maxLen)
}

function MemUpperStr(x: seq<char>, xs: seq<seq<char>>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if x == UpperStr(xs[0]) then true
  else MemUpperStr(x, xs[1..])
}

function CodeListCheck(v: JVal, p: seq<char>, codes: seq<seq<char>>, sec: seq<char>): seq<Violation>
{
  match v
  case JStr(s) =>
    if MemUpperStr(UpperStr(s), codes) then [] else [Violation(p, "CODE", sec)]
  case _ => [Violation(p, "CODE", sec)]
}

function CodeArr(items: seq<JVal>, p: seq<char>, i: int, codes: seq<seq<char>>, sec: seq<char>): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else CodeListCheck(items[i], p + "[" + IntStr(i) + "]", codes, sec) + CodeArr(items, p, i + 1, codes, sec)
}

function IsoCheck(v: JVal, p: seq<char>): seq<Violation>
{
  match v
  case JStr(s) =>
    if MemStr(s, ISO3166) then [] else [Violation(p, "C3", "5.2.1.2")]
  case _ => [Violation(p, "C3", "5.2.1.2")]
}

function RACheck(v: JVal, p: seq<char>): seq<Violation>
{
  match v
  case JStr(s) =>
    if s == "SYNTHETIC" || IsRA(s) then [] else [Violation(p, "C10", "5.2.1.2")]
  case _ => [Violation(p, "C10", "5.2.1.2")]
}

function DateCheck(v: JVal, p: seq<char>): seq<Violation>
{
  match v
  case JStr(s) =>
    if |s| != 10 then [Violation(p, "CARD", "5.3.11")]
    else if !DateShape(s) then [Violation(p, "CARD", "5.3.11")]
    else
      var y := DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 + DigitVal(s[3]);
      var m := DigitVal(s[5]) * 10 + DigitVal(s[6]);
      var d := DigitVal(s[8]) * 10 + DigitVal(s[9]);
      if m < 1 || m > 12 || d < 1 || d > DaysInMonth(y, m) then [Violation(p, "CARD", "5.3.11")]
      else if StrCmp(s, EVAL_DATE) >= 0 then [Violation(p, "C2", "5.2.7.2")]
      else []
  case _ => [Violation(p, "CARD", "5.3.11")]
}

// ---- schema field checks ----

function WalkStrField(obj: JVal, base: seq<char>, key: seq<char>, minM: int, maxLen: int, sec: seq<char>): seq<Violation>
{
  var p := base + "." + key;
  var v := GetVal(obj, key);
  if AbsentForWalk(v) then
    if minM >= 1 then [Violation(p, "REQUIRED", sec)] else []
  else
    LeafCheck(v, p, maxLen)
}

function WalkCodeField(obj: JVal, base: seq<char>, key: seq<char>, minM: int, iso: bool, codes: seq<seq<char>>, codeSec: seq<char>, sec: seq<char>): seq<Violation>
{
  var p := base + "." + key;
  var v := GetVal(obj, key);
  if AbsentForWalk(v) then
    if minM >= 1 then [Violation(p, "REQUIRED", sec)] else []
  else if iso then IsoCheck(v, p)
  else CodeListCheck(v, p, codes, codeSec)
}

function WalkRAField(obj: JVal, base: seq<char>, key: seq<char>): seq<Violation>
{
  var p := base + "." + key;
  var v := GetVal(obj, key);
  if AbsentForWalk(v) then [] else RACheck(v, p)
}

function WalkDateField(obj: JVal, base: seq<char>, key: seq<char>, minM: int, sec: seq<char>): seq<Violation>
{
  var p := base + "." + key;
  var v := GetVal(obj, key);
  if AbsentForWalk(v) then
    if minM >= 1 then [Violation(p, "REQUIRED", sec)] else []
  else
    DateCheck(v, p)
}

function WalkIntField(obj: JVal, base: seq<char>, key: seq<char>, minM: int, sec: seq<char>): seq<Violation>
{
  var p := base + "." + key;
  var v := GetVal(obj, key);
  if AbsentForWalk(v) then
    if minM >= 1 then [Violation(p, "REQUIRED", sec)] else []
  else if IsIntV(v) then []
  else [Violation(p, "CARD", "5.3.16")]
}

// ---- nested component walkers ----

function WalkNPNameId(obj: JVal, base: seq<char>): seq<Violation>
{
  WalkStrField(obj, base, "primaryIdentifier", 1, 100, "5.2.4.1") +
  WalkStrField(obj, base, "secondaryIdentifier", 0, 100, "5.2.4.1") +
  WalkCodeField(obj, base, "naturalPersonNameIdentifierType", 1, false, NPNIT, "5.3.9", "5.2.4.1")
}

function WalkNPNameIdLocal(obj: JVal, base: seq<char>): seq<Violation>
{
  WalkStrField(obj, base, "primaryIdentifier", 1, 100, "5.2.5.1") +
  WalkStrField(obj, base, "secondaryIdentifier", 0, 100, "5.2.5.1") +
  WalkCodeField(obj, base, "nameIdentifierType", 1, false, NPNIT, "5.3.9", "5.2.5.1")
}

function WalkLPNameId(obj: JVal, base: seq<char>): seq<Violation>
{
  WalkStrField(obj, base, "legalPersonName", 1, 100, "5.2.11.1") +
  WalkCodeField(obj, base, "legalPersonNameIdentifierType", 1, false, LPNIT, "5.3.10", "5.2.11.1")
}

function WalkLPNameIdLocal(obj: JVal, base: seq<char>): seq<Violation>
{
  WalkStrField(obj, base, "legalPersonName", 1, 100, "5.2.12.1") +
  WalkCodeField(obj, base, "legalPersonNameIdentifierType", 1, false, LPNIT, "5.3.10", "5.2.12.1")
}

function WalkNPNameIdArr(items: seq<JVal>, base: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkNPNameId(items[i], ip) else [Violation(ip, "CARD", "5.2.3.1")];
    here + WalkNPNameIdArr(items, base, i + 1)
}

function WalkNPNameIdLocalArr(items: seq<JVal>, base: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkNPNameIdLocal(items[i], ip) else [Violation(ip, "CARD", "5.2.3.1")];
    here + WalkNPNameIdLocalArr(items, base, i + 1)
}

function WalkLPNameIdArr(items: seq<JVal>, base: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkLPNameId(items[i], ip) else [Violation(ip, "CARD", "5.2.10.1")];
    here + WalkLPNameIdArr(items, base, i + 1)
}

function WalkLPNameIdLocalArr(items: seq<JVal>, base: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkLPNameIdLocal(items[i], ip) else [Violation(ip, "CARD", "5.2.10.1")];
    here + WalkLPNameIdLocalArr(items, base, i + 1)
}

function WalkNPName(obj: JVal, base: seq<char>): seq<Violation>
{
  var n1 := GetVal(obj, "nameIdentifier");
  var p1 := base + ".nameIdentifier";
  var v1 := if AbsentForWalk(n1) then [Violation(p1, "REQUIRED", "5.2.3.1")]
            else if !IsArrV(n1) then [Violation(p1, "CARD", "5.2.3.1")]
            else if |ArrItems(n1)| < 1 then [Violation(p1, "CARD", "5.2.3.1")]
            else WalkNPNameIdArr(ArrItems(n1), p1, 0);
  var n2 := GetVal(obj, "localNameIdentifier");
  var p2 := base + ".localNameIdentifier";
  var v2 := if AbsentForWalk(n2) then []
            else if !IsArrV(n2) then [Violation(p2, "CARD", "5.2.3.1")]
            else WalkNPNameIdLocalArr(ArrItems(n2), p2, 0);
  var n3 := GetVal(obj, "phoneticNameIdentifier");
  var p3 := base + ".phoneticNameIdentifier";
  var v3 := if AbsentForWalk(n3) then []
            else if !IsArrV(n3) then [Violation(p3, "CARD", "5.2.3.1")]
            else WalkNPNameIdLocalArr(ArrItems(n3), p3, 0);
  v1 + v2 + v3
}

function WalkLPName(obj: JVal, base: seq<char>): seq<Violation>
{
  var n1 := GetVal(obj, "nameIdentifier");
  var p1 := base + ".nameIdentifier";
  var v1 := if AbsentForWalk(n1) then [Violation(p1, "REQUIRED", "5.2.10.1")]
            else if !IsArrV(n1) then [Violation(p1, "CARD", "5.2.10.1")]
            else if |ArrItems(n1)| < 1 then [Violation(p1, "CARD", "5.2.10.1")]
            else WalkLPNameIdArr(ArrItems(n1), p1, 0);
  var n2 := GetVal(obj, "localNameIdentifier");
  var p2 := base + ".localNameIdentifier";
  var v2 := if AbsentForWalk(n2) then []
            else if !IsArrV(n2) then [Violation(p2, "CARD", "5.2.10.1")]
            else WalkLPNameIdLocalArr(ArrItems(n2), p2, 0);
  var n3 := GetVal(obj, "phoneticNameIdentifier");
  var p3 := base + ".phoneticNameIdentifier";
  var v3 := if AbsentForWalk(n3) then []
            else if !IsArrV(n3) then [Violation(p3, "CARD", "5.2.10.1")]
            else WalkLPNameIdLocalArr(ArrItems(n3), p3, 0);
  v1 + v2 + v3
}

function WalkAddress(obj: JVal, base: seq<char>): seq<Violation>
{
  var al := GetVal(obj, "addressLine");
  var alp := base + ".addressLine";
  var alVs := if AbsentForWalk(al) then []
              else if !IsArrV(al) then [Violation(alp, "CARD", "5.2.6.1")]
              else if |ArrItems(al)| > 7 then [Violation(alp, "CARD", "5.2.6.1")]
              else LeafArr(ArrItems(al), alp, 0, 70);
  WalkCodeField(obj, base, "addressType", 1, false, ADDRT, "5.3.12", "5.2.6.1") +
  WalkStrField(obj, base, "department", 0, 50, "5.2.6.1") +
  WalkStrField(obj, base, "subDepartment", 0, 70, "5.2.6.1") +
  WalkStrField(obj, base, "streetName", 0, 70, "5.2.6.1") +
  WalkStrField(obj, base, "buildingNumber", 0, 16, "5.2.6.1") +
  WalkStrField(obj, base, "buildingName", 0, 35, "5.2.6.1") +
  WalkStrField(obj, base, "floor", 0, 70, "5.2.6.1") +
  WalkStrField(obj, base, "postBox", 0, 16, "5.2.6.1") +
  WalkStrField(obj, base, "room", 0, 70, "5.2.6.1") +
  WalkStrField(obj, base, "postCode", 0, 16, "5.2.6.1") +
  WalkStrField(obj, base, "townName", 1, 35, "5.2.6.1") +
  WalkStrField(obj, base, "townLocationName", 0, 35, "5.2.6.1") +
  WalkStrField(obj, base, "districtName", 0, 35, "5.2.6.1") +
  WalkStrField(obj, base, "countrySubDivision", 0, 35, "5.2.6.1") +
  alVs +
  WalkCodeField(obj, base, "country", 1, true, [], "5.2.1.2", "5.2.6.1")
}

function WalkDob(obj: JVal, base: seq<char>): seq<Violation>
{
  WalkDateField(obj, base, "dateOfBirth", 1, "5.2.7.1") +
  WalkStrField(obj, base, "placeOfBirth", 1, 70, "5.2.7.1")
}

function WalkNatId(obj: JVal, base: seq<char>): seq<Violation>
{
  WalkStrField(obj, base, "nationalIdentifier", 1, 35, "5.2.8.1") +
  WalkCodeField(obj, base, "nationalIdentifierType", 1, false, NIT, "5.3.15", "5.2.8.1") +
  WalkCodeField(obj, base, "countryOfIssue", 0, true, [], "5.2.1.2", "5.2.8.1") +
  WalkRAField(obj, base, "registrationAuthority")
}

function WalkAddressArr(items: seq<JVal>, base: seq<char>, elemSec: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkAddress(items[i], ip) else [Violation(ip, "CARD", elemSec)];
    here + WalkAddressArr(items, base, elemSec, i + 1)
}

function WalkNaturalPerson(obj: JVal, base: seq<char>): seq<Violation>
{
  var nv := GetVal(obj, "name");
  var np := base + ".name";
  var nameVs := if AbsentForWalk(nv) then [Violation(np, "REQUIRED", "5.2.2.1")]
                else if !IsObjV(nv) then [Violation(np, "CARD", "5.2.2.1")]
                else WalkNPName(nv, np);
  var av := GetVal(obj, "geographicAddress");
  var ap := base + ".geographicAddress";
  var addrVs := if AbsentForWalk(av) then []
                else if !IsArrV(av) then [Violation(ap, "CARD", "5.2.2.1")]
                else WalkAddressArr(ArrItems(av), ap, "5.2.2.1", 0);
  var iv := GetVal(obj, "nationalIdentification");
  var ip := base + ".nationalIdentification";
  var natVs := if AbsentForWalk(iv) then []
               else if !IsObjV(iv) then [Violation(ip, "CARD", "5.2.2.1")]
               else WalkNatId(iv, ip);
  var dv := GetVal(obj, "dateAndPlaceOfBirth");
  var dp := base + ".dateAndPlaceOfBirth";
  var dobVs := if AbsentForWalk(dv) then []
               else if !IsObjV(dv) then [Violation(dp, "CARD", "5.2.2.1")]
               else WalkDob(dv, dp);
  nameVs + addrVs + natVs +
  WalkStrField(obj, base, "customerIdentification", 0, 50, "5.2.2.1") +
  dobVs +
  WalkCodeField(obj, base, "countryOfResidence", 0, true, [], "5.2.1.2", "5.2.2.1")
}

function WalkLegalPerson(obj: JVal, base: seq<char>): seq<Violation>
{
  var nv := GetVal(obj, "name");
  var np := base + ".name";
  var nameVs := if AbsentForWalk(nv) then [Violation(np, "REQUIRED", "5.2.9.1")]
                else if !IsObjV(nv) then [Violation(np, "CARD", "5.2.9.1")]
                else WalkLPName(nv, np);
  var av := GetVal(obj, "geographicAddress");
  var ap := base + ".geographicAddress";
  var addrVs := if AbsentForWalk(av) then []
                else if !IsArrV(av) then [Violation(ap, "CARD", "5.2.9.1")]
                else WalkAddressArr(ArrItems(av), ap, "5.2.9.1", 0);
  var iv := GetVal(obj, "nationalIdentification");
  var ip := base + ".nationalIdentification";
  var natVs := if AbsentForWalk(iv) then []
               else if !IsObjV(iv) then [Violation(ip, "CARD", "5.2.9.1")]
               else WalkNatId(iv, ip);
  nameVs + addrVs +
  WalkStrField(obj, base, "customerIdentification", 0, 50, "5.2.9.1") +
  natVs +
  WalkCodeField(obj, base, "countryOfRegistration", 0, true, [], "5.2.1.2", "5.2.9.1")
}

function WalkPerson(obj: JVal, base: seq<char>): seq<Violation>
{
  var nv := GetVal(obj, "naturalPerson");
  var np := base + ".naturalPerson";
  var natVs := if AbsentForWalk(nv) then []
               else if !IsObjV(nv) then [Violation(np, "CARD", "5.2.1.1")]
               else WalkNaturalPerson(nv, np);
  var lv := GetVal(obj, "legalPerson");
  var lp := base + ".legalPerson";
  var legVs := if AbsentForWalk(lv) then []
               else if !IsObjV(lv) then [Violation(lp, "CARD", "5.2.1.1")]
               else WalkLegalPerson(lv, lp);
  var an := GetVal(obj, "accountNumber");
  var anp := base + ".accountNumber";
  var accVs := if AbsentForWalk(an) then []
               else if !IsArrV(an) then [Violation(anp, "CARD", "5.2.1.1")]
               else LeafArr(ArrItems(an), anp, 0, 512);
  natVs + legVs + accVs
}

function WalkPersonArr(items: seq<JVal>, base: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkPerson(items[i], ip) else [Violation(ip, "CARD", "6")];
    here + WalkPersonArr(items, base, i + 1)
}

function WalkIntermediary(obj: JVal, base: seq<char>): seq<Violation>
{
  var iv := GetVal(obj, "intermediaryVASP");
  var ip := base + ".intermediaryVASP";
  var vaspVs := if AbsentForWalk(iv) then [Violation(ip, "REQUIRED", "5.2.13.1")]
                else if !IsObjV(iv) then [Violation(ip, "CARD", "5.2.13.1")]
                else WalkPerson(iv, ip);
  vaspVs + WalkIntField(obj, base, "sequence", 1, "5.2.13.1")
}

function WalkIntermediaryArr(items: seq<JVal>, base: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ip := base + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then WalkIntermediary(items[i], ip) else [Violation(ip, "CARD", "6")];
    here + WalkIntermediaryArr(items, base, i + 1)
}

function WalkPayloadMetadata(obj: JVal, base: seq<char>): seq<Violation>
{
  var tm := GetVal(obj, "transliterationMethod");
  var tmp := base + ".transliterationMethod";
  var tmVs := if AbsentForWalk(tm) then []
              else if !IsArrV(tm) then [Violation(tmp, "CARD", "6")]
              else CodeArr(ArrItems(tm), tmp, 0, TRANSLIT, "5.3.17");
  tmVs + WalkCodeField(obj, base, "payloadVersion", 1, false, PAYLOADVER, "5.3.18", "6")
}

function WalkPayload(obj: JVal, base: seq<char>): seq<Violation>
{
  var ov := GetVal(obj, "originator");
  var op := base + ".originator";
  var origVs := if AbsentForWalk(ov) then [Violation(op, "REQUIRED", "6")]
                else if !IsArrV(ov) then [Violation(op, "CARD", "6")]
                else if |ArrItems(ov)| < 1 then [Violation(op, "CARD", "6")]
                else WalkPersonArr(ArrItems(ov), op, 0);
  var bv := GetVal(obj, "beneficiary");
  var bp := base + ".beneficiary";
  var benVs := if AbsentForWalk(bv) then [Violation(bp, "REQUIRED", "6")]
               else if !IsArrV(bv) then [Violation(bp, "CARD", "6")]
               else if |ArrItems(bv)| < 1 then [Violation(bp, "CARD", "6")]
               else WalkPersonArr(ArrItems(bv), bp, 0);
  var o1 := GetVal(obj, "originatingVASP");
  var p1 := base + ".originatingVASP";
  var o1Vs := if AbsentForWalk(o1) then []
              else if !IsObjV(o1) then [Violation(p1, "CARD", "6")]
              else WalkPerson(o1, p1);
  var o2 := GetVal(obj, "beneficiaryVASP");
  var p2 := base + ".beneficiaryVASP";
  var o2Vs := if AbsentForWalk(o2) then []
              else if !IsObjV(o2) then [Violation(p2, "CARD", "6")]
              else WalkPerson(o2, p2);
  var tv := GetVal(obj, "transferPath");
  var tp := base + ".transferPath";
  var tpVs := if AbsentForWalk(tv) then []
              else if !IsArrV(tv) then [Violation(tp, "CARD", "6")]
              else WalkIntermediaryArr(ArrItems(tv), tp, 0);
  var mv := GetVal(obj, "payloadMetadata");
  var mp := base + ".payloadMetadata";
  var metaVs := if AbsentForWalk(mv) then [Violation(mp, "REQUIRED", "6")]
                else if !IsObjV(mv) then [Violation(mp, "CARD", "6")]
                else WalkPayloadMetadata(mv, mp);
  origVs + benVs + o1Vs + o2Vs + tpVs + metaVs
}

// ---- cross-entity checks ----

function TypeUpper(ni: JVal): OptStr
{
  match GetVal(ni, "nationalIdentifierType")
  case JStr(s) => Str(UpperStr(s))
  case _ => NoStr
}

function NatIdCross(ni: JVal, base: seq<char>): seq<Violation>
{
  if !IsObjV(ni) then []
  else
    var t := TypeUpper(ni);
    var c7 := match t
      case Str(s) => if MemStr(s, ["RAID", "MISC", "LEIX", "TXID"]) then [] else [Violation(base + ".nationalIdentification.nationalIdentifierType", "C7", "5.2.8.2")]
      case NoStr => [];
    var ci := GetVal(ni, "countryOfIssue");
    var c9a := if !IsUndefV(ci) && !IsNullV(ci) then [Violation(base + ".nationalIdentification.countryOfIssue", "C9", "5.2.8.2")] else [];
    var ra := GetVal(ni, "registrationAuthority");
    var raPresent := !IsUndefV(ra) && !IsNullV(ra);
    var c9b := if t == Str("LEIX") then (
        if raPresent then [Violation(base + ".nationalIdentification.registrationAuthority", "C9", "5.2.8.2")] else []
      ) else if t != NoStr && !raPresent then [Violation(base + ".nationalIdentification.registrationAuthority", "C9", "5.2.8.2")] else [];
    var c11 := if t == Str("LEIX") then (
      var nid := GetVal(ni, "nationalIdentifier");
      if IsObjV(nid) then (
        match GetVal(nid, "len")
        case JInt(n) => if n != 20 then [Violation(base + ".nationalIdentification.nationalIdentifier", "C11", "5.2.8.2")] else []
        case _ => []
      ) else []
    ) else [];
    c7 + c9a + c9b + c11
}

function AddrTypeIs(a: JVal, allowed: seq<seq<char>>): bool
{
  match GetVal(a, "addressType")
  case JStr(s) => MemStr(s, allowed)
  case _ => false
}

function AnyAddrType(items: seq<JVal>, allowed: seq<seq<char>>, i: int): bool
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then false
  else if AddrTypeIs(items[i], allowed) then true
  else AnyAddrType(items, allowed, i + 1)
}

function AddrOk(o: JVal, allowed: seq<seq<char>>): bool
{
  match GetVal(o, "geographicAddress")
  case JArr(items) => AnyAddrType(items, allowed, 0)
  case _ => false
}

function NameIdArray(o: JVal): seq<JVal>
{
  match GetVal(o, "name")
  case JObj(_) => (
    match GetVal(GetVal(o, "name"), "nameIdentifier")
    case JArr(items) => items
    case _ => []
  )
  case _ => []
}

function HasLeglType(items: seq<JVal>, field: seq<char>, i: int): bool
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then false
  else
    var ok := if IsObjV(items[i]) then (
      match GetVal(items[i], field)
      case JStr(s) => UpperStr(s) == "LEGL"
      case _ => false
    ) else false;
    if ok then true else HasLeglType(items, field, i + 1)
}

function AddressCrossArr(items: seq<JVal>, baseArr: seq<char>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var ap := baseArr + "[" + IntStr(i) + "]";
    var a := items[i];
    var here := if !IsObjV(a) then []
      else
        var hasLine := match GetVal(a, "addressLine")
          case JArr(xs) => |xs| >= 1
          case _ => false;
        var hasStreet := DefinedProp(a, "streetName") && (DefinedProp(a, "buildingName") || DefinedProp(a, "buildingNumber"));
        if !hasLine && !hasStreet then [Violation(ap, "C8", "5.2.6.2")] else [];
    here + AddressCrossArr(items, baseArr, i + 1)
}

function AddressCross(holder: JVal, base: seq<char>, personKey: seq<char>): seq<Violation>
{
  match GetVal(holder, "geographicAddress")
  case JArr(items) => AddressCrossArr(items, base + "." + personKey + ".geographicAddress", 0)
  case _ => []
}

function PersonCheck(person: JVal, base: seq<char>, isOrig: bool): seq<Violation>
{
  var np := GetVal(person, "naturalPerson");
  var lp := GetVal(person, "legalPerson");
  var hasNp := IsObjV(np);
  var hasLp := IsObjV(lp);
  var excl := if (hasNp && hasLp) || (!hasNp && !hasLp) then [Violation(base, "PERSON-EXCL", "5.2.1.1")] else [];
  var npVs := if hasNp then (
    var c1 := if isOrig then (
      if AddrOk(np, ["GEOG", "HOME", "BIZZ"]) || DefinedProp(np, "customerIdentification") || DefinedProp(np, "nationalIdentification") || DefinedProp(np, "dateAndPlaceOfBirth") then [] else [Violation(base + ".naturalPerson", "C1", "5.2.1.2")]
    ) else [];
    var c6 := if HasLeglType(NameIdArray(np), "naturalPersonNameIdentifierType", 0) then [] else [Violation(base + ".naturalPerson.name.nameIdentifier", "C6", "5.2.3.2")];
    c1 + c6
  ) else [];
  var lpVs := if hasLp then (
    var c4 := if isOrig then (
      if AddrOk(lp, ["GEOG"]) || DefinedProp(lp, "customerIdentification") || DefinedProp(lp, "nationalIdentification") then [] else [Violation(base + ".legalPerson", "C4", "5.2.1.2")]
    ) else [];
    var c5 := if HasLeglType(NameIdArray(lp), "legalPersonNameIdentifierType", 0) then [] else [Violation(base + ".legalPerson.name.nameIdentifier", "C5", "5.2.10.2")];
    var niVs := NatIdCross(GetVal(lp, "nationalIdentification"), base + ".legalPerson");
    c4 + c5 + niVs
  ) else [];
  var c8 := if hasNp then AddressCross(np, base, "naturalPerson")
            else if hasLp then AddressCross(lp, base, "legalPerson") else [];
  excl + npVs + lpVs + c8
}

function PersonCrossArr(items: seq<JVal>, baseName: seq<char>, isOrig: bool, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var base := "payload." + baseName + "[" + IntStr(i) + "]";
    var here := if IsObjV(items[i]) then PersonCheck(items[i], base, isOrig) else [];
    here + PersonCrossArr(items, baseName, isOrig, i + 1)
}

function TransferSeqOne(el: JVal, i: int): seq<Violation>
{
  var sp := "payload.transferPath[" + IntStr(i) + "].sequence";
  match GetVal(el, "sequence")
  case JInt(n) => if n != i then [Violation(sp, "C12", "5.2.13.2")] else []
  case _ => [Violation(sp, "C12", "5.2.13.2")]
}

function TransferSeqArr(items: seq<JVal>, i: int): seq<Violation>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then []
  else
    var here := if IsObjV(items[i]) then TransferSeqOne(items[i], i) else [];
    here + TransferSeqArr(items, i + 1)
}

function CrossChecks(payload: JVal): seq<Violation>
{
  var ov := GetVal(payload, "originator");
  var origVs := if IsArrV(ov) then PersonCrossArr(ArrItems(ov), "originator", true, 0) else [];
  var bv := GetVal(payload, "beneficiary");
  var benVs := if IsArrV(bv) then PersonCrossArr(ArrItems(bv), "beneficiary", false, 0) else [];
  var o1 := GetVal(payload, "originatingVASP");
  var o1Vs := if AbsentForWalk(o1) then []
              else if IsObjV(o1) then PersonCheck(o1, "payload.originatingVASP[0]", false) else [];
  var o2 := GetVal(payload, "beneficiaryVASP");
  var o2Vs := if AbsentForWalk(o2) then []
              else if IsObjV(o2) then PersonCheck(o2, "payload.beneficiaryVASP[0]", false) else [];
  var tv := GetVal(payload, "transferPath");
  var tpVs := if IsArrV(tv) then TransferSeqArr(ArrItems(tv), 0) else [];
  origVs + benVs + o1Vs + o2Vs + tpVs
}

// ---- ordering and output mirrors ----

function LessV(a: Violation, b: Violation): bool
{
  var c := StrCmp(a.path, b.path);
  if c != 0 then c < 0
  else StrCmp(a.rule, b.rule) < 0
}

function InsertV(v: Violation, xs: seq<Violation>): seq<Violation>
  decreases |xs|
{
  if |xs| == 0 then [v]
  else if LessV(v, xs[0]) then [v] + xs
  else [xs[0]] + InsertV(v, xs[1..])
}

function SortV(xs: seq<Violation>): seq<Violation>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertV(xs[0], SortV(xs[1..]))
}

function RawViolations(pp: JVal): seq<Violation>
{
  var edition := EditionOf(pp);
  if edition != PINNED_EDITION then [V_EDITION]
  else
    var payload := PayloadOf(pp);
    if !IsObjV(payload) then [V_PAYLOAD]
    else WalkPayload(payload, "payload") + CrossChecks(payload)
}

function SortedViolations(pp: JVal): seq<Violation>
{
  var edition := EditionOf(pp);
  if edition != PINNED_EDITION then [V_EDITION]
  else
    var payload := PayloadOf(pp);
    if !IsObjV(payload) then [V_PAYLOAD]
    else SortV(WalkPayload(payload, "payload") + CrossChecks(payload))
}

function ErrorsOf(vs: seq<Violation>): seq<seq<char>>
  decreases |vs|
{
  if |vs| == 0 then []
  else [vs[0].rule + "@" + vs[0].path] + ErrorsOf(vs[1..])
}

function DeclaredOf(edition: seq<char>): OptStr
{
  if edition == "" then NoStr else Str(edition)
}

// ---- lemmas ----

lemma ErrorsOfCorrect(vs: seq<Violation>)
  ensures |ErrorsOf(vs)| == |vs|
  ensures forall i :: 0 <= i < |vs| ==> ErrorsOf(vs)[i] == vs[i].rule + "@" + vs[i].path
  decreases |vs|
{
  if |vs| > 0 {
    ErrorsOfCorrect(vs[1..]);
    assert ErrorsOf(vs) == [vs[0].rule + "@" + vs[0].path] + ErrorsOf(vs[1..]);
    assert forall i :: 0 <= i < |vs| ==> ErrorsOf(vs)[i] == vs[i].rule + "@" + vs[i].path;
  }
}

lemma EditionMismatchIsRefused()
  ensures RawViolations(JObj([JField("ivms101_edition", JStr("101"))])) == [V_EDITION]
{
}

lemma MissingPayloadIsRefused()
  ensures RawViolations(JObj([JField("ivms101_edition", JStr("101.2023"))])) == [V_PAYLOAD]
{
}

lemma LeapDateAccepted()
  ensures DateCheck(JStr("2024-02-29"), "payload.dateOfBirth") == []
{
}

lemma NonLeapDateRejected()
  ensures DateCheck(JStr("2023-02-29"), "payload.dateOfBirth") == [Violation("payload.dateOfBirth", "CARD", "5.3.11")]
{
}

// ---- published contract ----

method TwinCompute(pp: JVal) returns (o: Out)
  ensures o.edition == PINNED_EDITION
  ensures EditionOf(pp) != "" || o.declared == NoStr
  ensures EditionOf(pp) != "" ==> o.declared == Str(EditionOf(pp))
  ensures o.rules == RULES
  ensures o.valid == (o.count == 0)
  ensures o.count == |o.violations|
  ensures |o.errors| == |o.violations|
  ensures forall i :: 0 <= i < |o.errors| ==> o.errors[i] == o.violations[i].rule + "@" + o.violations[i].path
  ensures EditionOf(pp) != PINNED_EDITION ==> o.violations == [V_EDITION]
  ensures (EditionOf(pp) == PINNED_EDITION && !IsObjV(PayloadOf(pp))) ==> o.violations == [V_PAYLOAD]
{
  var edition := EditionOf(pp);
  var vs := SortedViolations(pp);
  ErrorsOfCorrect(vs);
  var errs := ErrorsOf(vs);
  o := Out(|vs| == 0, PINNED_EDITION, DeclaredOf(edition), RULES, |vs|, vs, errs);
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert o.edition == PINNED_EDITION;
  assert EditionOf(pp) != "" || o.declared == NoStr;
  assert EditionOf(pp) != "" ==> o.declared == Str(EditionOf(pp));
  assert o.rules == RULES;
  assert o.valid == (o.count == 0);
  assert o.count == |o.violations|;
  assert |o.errors| == |o.violations|;
  assert forall i :: 0 <= i < |o.errors| ==> o.errors[i] == o.violations[i].rule + "@" + o.violations[i].path;
  assert EditionOf(pp) != PINNED_EDITION ==> o.violations == [V_EDITION];
  assert (EditionOf(pp) == PINNED_EDITION && !IsObjV(PayloadOf(pp))) ==> o.violations == [V_PAYLOAD];
}
