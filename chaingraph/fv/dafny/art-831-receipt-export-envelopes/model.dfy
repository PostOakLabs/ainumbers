// Model of the receipt export: the receipt members are validated in order, and a
// valid receipt yields an OpenLineage run event and a CloudEvents envelope with a
// run identifier derived from the execution hash; any failed check refuses both.
//
// The raw parameter object is tagged by value kind. Outside the modelled domain:
// a chain depth written in exponent form.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

datatype Input = Input(namespace: seq<char>, name: seq<char>)
datatype RunRec = RunRec(runId: seq<char>)
datatype JobRec = JobRec(namespace: seq<char>, name: seq<char>)
datatype LineageRec = LineageRec(
  eventType: seq<char>,
  eventTime: seq<char>,
  run: RunRec,
  job: JobRec,
  inputs: seq<Input>,
  outputs: seq<Input>,
  producer: seq<char>,
  schemaURL: seq<char>
)
datatype DataRec = DataRec(
  tool_id: seq<char>,
  execution_hash: seq<char>,
  parent_hashes: seq<seq<char>>,
  parent_tool_ids: seq<seq<char>>,
  chain_depth: int,
  policy_parameters_hash: seq<char>
)
datatype EnvelopeRec = EnvelopeRec(
  specversion: seq<char>,
  id: seq<char>,
  source: seq<char>,
  type_e: seq<char>,
  time: seq<char>,
  datacontenttype: seq<char>,
  data: DataRec
)
datatype MaybeLineage = NoLineage | SomeLineage(lineage_event: LineageRec)
datatype MaybeEnvelope = NoEnvelope | SomeEnvelope(event_envelope: EnvelopeRec)
datatype Out = Out(
  status: seq<char>,
  event_time: seq<char>,
  lineage_event: MaybeLineage,
  event_envelope: MaybeEnvelope,
  domain_errors: seq<seq<char>>,
  refused_field: seq<char>,
  reason: seq<char>
)
datatype Refusal = NoRefusal | Refusal(field: seq<char>, reason: seq<char>)

const PRODUCER: seq<char> := "https://github.com/OpenLineage/OpenLineage/blob/1.55.0/spec/OpenLineage.json"
const SCHEMA_URL: seq<char> := "https://raw.githubusercontent.com/OpenLineage/OpenLineage/1.55.0/spec/OpenLineage.json"
const EVENT_TYPE: seq<char> := "co.ainumbers.ocg.receipt.v1"
const SPECVERSION: seq<char> := "1.0"
const DATACONTENTTYPE: seq<char> := "application/json"

predicate isHexChar(c: char) { ('0' <= c && c <= '9') || ('a' <= c && c <= 'f') }
predicate isHexCharU(c: char) { isHexChar(c) || ('A' <= c && c <= 'F') }
predicate isDig(c: char) { '0' <= c && c <= '9' }
predicate isAlpha(c: char) { ('A' <= c && c <= 'Z') || ('a' <= c && c <= 'z') }
function digVal(c: char): int { if isDig(c) then c as int - '0' as int else 0 }
function slice(v: seq<char>, a: int, b: int): seq<char> {
  if 0 <= a && a <= b && b <= |v| then v[a..b] else ""
}

function allHexAt(s: seq<char>, i: nat): bool
  decreases |s| - i
{
  if i >= |s| then true else isHexChar(s[i]) && allHexAt(s, i + 1)
}
function isHex64(s: seq<char>): bool { |s| == 64 && allHexAt(s, 0) }
predicate isNonEmpty(s: seq<char>) { |s| > 0 }

function idxOf(s: seq<char>, target: char, i: nat): int
  decreases |s| - i
{
  if i >= |s| then -1 else if s[i] == target then i as int else idxOf(s, target, i + 1)
}

function allDigRange(s: seq<char>, a: int, b: int): bool
  decreases b - a
{
  if b <= a then true else if a < 0 || b > |s| then false else isDig(s[a]) && allDigRange(s, a + 1, b)
}
function digAt(s: seq<char>, i: int): int { if 0 <= i && i < |s| && isDig(s[i]) then digVal(s[i]) else 0 }
function twoNum(s: seq<char>, i: int): int { digAt(s, i) * 10 + digAt(s, i + 1) }
function fourNum(s: seq<char>): int { digAt(s, 0) * 1000 + digAt(s, 1) * 100 + digAt(s, 2) * 10 + digAt(s, 3) }
predicate isLeap(y: int) { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
function dimOf(m: int, y: int): int {
  if m == 2 then (if isLeap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}
function skipFrac(s: seq<char>, i: nat): nat
  decreases |s| - i
{
  if i >= |s| then i else if isDig(s[i]) then skipFrac(s, i + 1) else i
}
function tzStart(s: seq<char>): int {
  if |s| < 20 then -1 else if s[19] != '.' then 19 else if |s| <= 20 then -1 else skipFrac(s, 20) as int
}
function portOkAt(s: seq<char>, i: nat): bool
  decreases |s| - i
{
  if i >= |s| then true else isDig(s[i]) && portOkAt(s, i + 1)
}
function portOk(s: seq<char>): bool { portOkAt(s, 0) }

function isTimestamp(s: seq<char>): bool {
  var k := tzStart(s);
  |s| >= 20 &&
  allDigRange(s, 0, 4) && s[4] == '-' &&
  allDigRange(s, 5, 7) && s[7] == '-' &&
  allDigRange(s, 8, 10) &&
  (s[10] == 'T' || s[10] == 't') &&
  allDigRange(s, 11, 13) && s[13] == ':' &&
  allDigRange(s, 14, 16) && s[16] == ':' &&
  allDigRange(s, 17, 19) &&
  (if s[19] == '.' then k > 20 else true) &&
  k >= 0 && k < |s| &&
  (((s[k] == 'Z' || s[k] == 'z') && k == |s| - 1) ||
   ((s[k] == '+' || s[k] == '-') && |s| == k + 6 &&
     allDigRange(s, k + 1, k + 3) && allDigRange(s, k + 4, k + 6))) &&
  var mo := twoNum(s, 5);
  var da := twoNum(s, 8);
  var hh := twoNum(s, 11);
  var mm := twoNum(s, 14);
  var ss := twoNum(s, 17);
  mo >= 1 && mo <= 12 && hh <= 23 && mm <= 59 && ss <= 60 &&
  da >= 1 && da <= dimOf(mo, fourNum(s)) &&
  ((s[k] != '+' && s[k] != '-') || (twoNum(s, k + 1) <= 23 && twoNum(s, k + 4) <= 59))
}

predicate uriAsciiOk(c: char) {
  var n := c as int;
  0x21 <= n <= 0x7e && n != 34 && n != 60 && n != 62 && n != 123 && n != 125 &&
  n != 124 && n != 92 && n != 94 && n != 96
}
function uriAsciiAllAt(s: seq<char>, i: nat): bool
  decreases |s| - i
{
  if i >= |s| then true else uriAsciiOk(s[i]) && uriAsciiAllAt(s, i + 1)
}
function uriAsciiAll(s: seq<char>): bool { uriAsciiAllAt(s, 0) }
predicate isSubDelim(c: char) {
  var n := c as int;
  n == 33 || n == 36 || n == 38 || n == 39 || n == 40 || n == 41 ||
  n == 42 || n == 43 || n == 44 || n == 59 || n == 61
}
predicate isUnreserved(c: char) {
  isDig(c) || isAlpha(c) || c == '-' || c == '.' || c == '_' || c == '~'
}
predicate classCharOk(c: char, mode: nat) {
  if c == '%' then true
  else if isUnreserved(c) || isSubDelim(c) then true
  else if mode >= 1 && c == ':' then true
  else if mode >= 2 && (c == '@' || c == '/') then true
  else mode >= 3 && c == '?'
}
function classOkAt(s: seq<char>, i: nat, mode: nat): bool
  decreases |s| - i
{
  if i >= |s| then true
  else if s[i] == '%' then
    i + 2 < |s| && isHexCharU(s[i + 1]) && isHexCharU(s[i + 2]) && classOkAt(s, i + 3, mode)
  else classCharOk(s[i], mode) && classOkAt(s, i + 1, mode)
}
function classOk(s: seq<char>, mode: nat): bool { classOkAt(s, 0, mode) }
function schemeTailOk(s: seq<char>, i: nat): bool
  decreases |s| - i
{
  if i >= |s| then true else (isAlpha(s[i]) || isDig(s[i]) || s[i] == '+' || s[i] == '-' || s[i] == '.') && schemeTailOk(s, i + 1)
}
function isScheme(s: seq<char>): bool { |s| > 0 && isAlpha(s[0]) && schemeTailOk(s, 1) }

function SplitAt(s: seq<char>, sep: char, cur: seq<char>, i: nat): seq<seq<char>>
  decreases |s| - i
{
  if i >= |s| then [cur]
  else if s[i] == sep then [cur] + SplitAt(s, sep, [], i + 1)
  else SplitAt(s, sep, cur + [s[i]], i + 1)
}

predicate Octet(p: seq<char>)
{
  (|p| == 1 && isDig(p[0])) ||
  (|p| == 2 && '1' <= p[0] <= '9' && isDig(p[1])) ||
  (|p| == 3 && p[0] == '1' && isDig(p[1]) && isDig(p[2])) ||
  (|p| == 3 && p[0] == '2' && '0' <= p[1] <= '4' && isDig(p[2])) ||
  (|p| == 3 && p[0] == '2' && p[1] == '5' && '0' <= p[2] <= '5')
}

predicate isIPv4(s: seq<char>)
{
  var p := SplitAt(s, '.', [], 0);
  |p| == 4 && Octet(p[0]) && Octet(p[1]) && Octet(p[2]) && Octet(p[3])
}

predicate H16(p: seq<char>) { 1 <= |p| <= 4 && forall i :: 0 <= i < |p| ==> isHexCharU(p[i]) }

// number of 16 bit groups, or -1
function GroupsFrom(parts: seq<seq<char>>, allowV4: bool): int
  decreases |parts|
{
  if |parts| == 0 then 0
  else
    var here := if allowV4 && |parts| == 1 && '.' in parts[0] then (if isIPv4(parts[0]) then 2 else -1)
                else if H16(parts[0]) then 1 else -1;
    var rest := GroupsFrom(parts[1..], allowV4);
    if here < 0 || rest < 0 then -1 else here + rest
}

function Groups(s: seq<char>, allowV4: bool): int
{
  if |s| == 0 then 0 else GroupsFrom(SplitAt(s, ':', [], 0), allowV4)
}

function DoubleColon(s: seq<char>, i: nat): int
  decreases |s| - i
{
  if i + 1 >= |s| then -1 else if s[i] == ':' && s[i + 1] == ':' then i else DoubleColon(s, i + 1)
}

predicate isIPv6(s: seq<char>)
{
  |s| > 0 && (forall i :: 0 <= i < |s| ==> isHexCharU(s[i]) || s[i] == ':' || s[i] == '.') &&
  (forall i :: 0 <= i < |s| - 2 ==> !(s[i] == ':' && s[i + 1] == ':' && s[i + 2] == ':')) &&
  var d := DoubleColon(s, 0);
  if d < 0 then Groups(s, true) == 8
  else
    DoubleColon(s, d + 1) < 0 &&
    var a := Groups(slice(s, 0, d), false);
    var b := Groups(slice(s, d + 2, |s|), true);
    a >= 0 && b >= 0 && a + b <= 7
}

predicate isIPvFuture(s: seq<char>)
{
  |s| > 0 && (s[0] == 'v' || s[0] == 'V') &&
  var dot := idxOf(s, '.', 1);
  1 < dot < |s| - 1 &&
  (forall i :: 1 <= i < dot ==> isHexCharU(s[i])) &&
  (forall i :: dot < i < |s| ==> isUnreserved(s[i]) || isSubDelim(s[i]) || s[i] == ':')
}

predicate BracketRest(r: seq<char>) { r == "" || (r[0] == ':' && portOk(r[1..])) }

function isAuthority(a: seq<char>): bool {
  var at := idxOf(a, '@', 0);
  var hp := if at >= 0 then slice(a, at + 1, |a|) else a;
  var userOk := at < 0 || classOk(slice(a, 0, at), 1);
  if !userOk then false
  else if |hp| > 0 && hp[0] == '[' then
    var close := idxOf(hp, ']', 1);
    close > 1 && (isIPv6(slice(hp, 1, close)) || isIPvFuture(slice(hp, 1, close))) && BracketRest(slice(hp, close + 1, |hp|))
  else
    var colon := idxOf(hp, ':', 0);
    var host := if colon >= 0 then slice(hp, 0, colon) else hp;
    var port := if colon >= 0 then slice(hp, colon + 1, |hp|) else "";
    classOk(host, 0) && portOk(port)
}
function isUriReference(s: seq<char>): bool {
  if |s| == 0 then false else
  var hash := idxOf(s, '#', 0);
  var rest0 := if hash >= 0 then slice(s, 0, hash) else s;
  var qm := idxOf(rest0, '?', 0);
  var rest1 := if qm >= 0 then slice(rest0, 0, qm) else rest0;
  var colon := idxOf(rest1, ':', 0);
  var slash := idxOf(rest1, '/', 0);
  var hasScheme := colon >= 0 && (slash < 0 || colon < slash);
  var afterScheme := if hasScheme then slice(rest1, colon + 1, |rest1|) else rest1;
  var hasAuth := |afterScheme| >= 2 && afterScheme[0] == '/' && afterScheme[1] == '/';
  var authEnd := idxOf(afterScheme, '/', 2);
  var auth := if hasAuth then (if authEnd >= 0 then slice(afterScheme, 2, authEnd) else slice(afterScheme, 2, |afterScheme|)) else "";
  var pathRest := if hasAuth then (if authEnd >= 0 then slice(afterScheme, authEnd, |afterScheme|) else "") else afterScheme;
  uriAsciiAll(s) &&
  (hash < 0 || classOk(slice(s, hash + 1, |s|), 3)) &&
  (qm < 0 || classOk(slice(rest0, qm + 1, |rest0|), 3)) &&
  (!hasScheme || isScheme(slice(rest1, 0, colon))) &&
  (!hasAuth || isAuthority(auth)) &&
  classOk(pathRest, 2)
}

function hexVal(c: char): int {
  if isDig(c) then digVal(c)
  else if 'a' <= c && c <= 'f' then c as int - 'a' as int + 10
  else 0
}
function variantNibble(c: char): char {
  var nv := hexVal(c) % 4 + 8;
  if nv == 8 then '8' else if nv == 9 then '9' else if nv == 10 then 'a' else 'b'
}
function runIdFromHash(h: seq<char>): seq<char> {
  if |h| < 32 then "" else
  var H := h[0..32];
  var H2 := H[12 := '8'];
  var H3 := H2[16 := variantNibble(H[16])];
  H3[0..8] + "-" + H3[8..12] + "-" + H3[12..16] + "-" + H3[16..20] + "-" + H3[20..32]
}

function inputsFrom(ph: seq<seq<char>>, ns: seq<char>, i: nat): seq<Input>
  decreases |ph| - i
{
  if i >= |ph| then [] else [Input(ns, ph[i])] + inputsFrom(ph, ns, i + 1)
}
function inputsOf(ph: seq<seq<char>>, ns: seq<char>): seq<Input> { inputsFrom(ph, ns, 0) }
function allHex64At(ph: seq<seq<char>>, i: nat): bool
  decreases |ph| - i
{
  if i >= |ph| then true else isHex64(ph[i]) && allHex64At(ph, i + 1)
}
function allNonEmptyAt(pt: seq<seq<char>>, i: nat): bool
  decreases |pt| - i
{
  if i >= |pt| then true else isNonEmpty(pt[i]) && allNonEmptyAt(pt, i + 1)
}

function refusalOf(shapeOk: bool, tool_id: seq<char>, namespace: seq<char>, source: seq<char>,
                   event_time: seq<char>, exec_hash: seq<char>, pp_hash: seq<char>,
                   ph: seq<seq<char>>, pti: seq<seq<char>>, chain_depth: int): Refusal
{
  if !shapeOk then Refusal("receipt", "pp.receipt must be a JSON object carrying the receipt to export.") else
  if !isNonEmpty(tool_id) then Refusal("tool_id", "tool_id must be a non-empty string.") else
  if !isNonEmpty(namespace) then Refusal("namespace", "namespace must be a non-empty string.") else
  if !isUriReference(source) then Refusal("source", "source must be a well-formed URI-reference (printable ASCII, valid percent-escapes, no whitespace or control characters).") else
  if !isTimestamp(event_time) then Refusal("event_time", "event_time must be a well-formed timestamp with date, time, optional fractional seconds and an offset.") else
  if !isHex64(exec_hash) then Refusal("execution_hash", "execution_hash must be a 64-character lowercase hex digest.") else
  if !isHex64(pp_hash) then Refusal("policy_parameters_hash", "policy_parameters_hash must be a 64-character lowercase hex digest.") else
  if !allHex64At(ph, 0) then Refusal("parent_hashes", "parent_hashes must be an array of 64-character lowercase hex digests.") else
  if !allNonEmptyAt(pti, 0) then Refusal("parent_tool_ids", "parent_tool_ids must be an array of non-empty strings.") else
  if |ph| != |pti| then Refusal("parent_tool_ids", "parent_hashes and parent_tool_ids must have the same length (one id per parent hash).") else
  if chain_depth < 0 then Refusal("chain_depth", "chain_depth must be a non-negative integer.") else
  NoRefusal
}
function refusalField(r: Refusal): seq<char> {
  match r { case NoRefusal => "" case Refusal(f, _) => f }
}
function refusalReason(r: Refusal): seq<char> {
  match r { case NoRefusal => "" case Refusal(_, why) => why }
}

datatype Decision = Decision(
  status: seq<char>,
  event_time: seq<char>,
  has_lineage: bool,
  lin_eventType: seq<char>,
  lin_eventTime: seq<char>,
  lin_runId: seq<char>,
  lin_jobNamespace: seq<char>,
  lin_jobName: seq<char>,
  lin_inputs: seq<Input>,
  lin_outputs: seq<Input>,
  lin_producer: seq<char>,
  lin_schemaURL: seq<char>,
  has_envelope: bool,
  env_specversion: seq<char>,
  env_id: seq<char>,
  env_source: seq<char>,
  env_type: seq<char>,
  env_time: seq<char>,
  env_datacontenttype: seq<char>,
  env_data: DataRec,
  domain_errors: seq<seq<char>>,
  refused_field: seq<char>,
  reason: seq<char>
)

function lineageOf(m: MaybeLineage): LineageRec {
  match m {
    case NoLineage => LineageRec("", "", RunRec(""), JobRec("", ""), [], [], "", "")
    case SomeLineage(l) => l
  }
}
function envelopeOf(m: MaybeEnvelope): EnvelopeRec {
  match m {
    case NoEnvelope => EnvelopeRec("", "", "", "", "", "", DataRec("", "", [], [], 0, ""))
    case SomeEnvelope(e) => e
  }
}

const REQUIRED: seq<seq<char>> := ["tool_id", "namespace", "source", "event_time", "policy_parameters_hash", "parent_hashes", "parent_tool_ids", "execution_hash", "chain_depth"]

function Receipt(pp: J): J { Get(pp, "receipt") }

predicate StringList(v: J) { v.JArr? && forall i :: 0 <= i < |v.items| ==> v.items[i].JStr? }

function Strings(v: J): seq<seq<char>>
{
  if StringList(v) then seq(|v.items|, i requires 0 <= i < |v.items| => if v.items[i].JStr? then v.items[i].s else "") else []
}

function TextOf(v: J): seq<char> { if v.JStr? then v.s else "" }

function FirstMissing(r: J, i: nat): int
  decreases |REQUIRED| - i
{
  if i >= |REQUIRED| then -1 else if !Has(r, REQUIRED[i]) then i else FirstMissing(r, i + 1)
}

predicate AllDigits(s: seq<char>) { |s| > 0 && forall i :: 0 <= i < |s| ==> isDig(s[i]) }

function NatOf(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else NatOf(s[..|s| - 1]) * 10 + digVal(s[|s| - 1])
}

// number texts in exponent form with a positive exponent are large integers
predicate BigInteger(v: J) { v.JNum? && !AllDigits(v.text) && idxOf(v.text, '+', 0) >= 0 }

predicate InDomain(pp: J) { !BigInteger(Get(Receipt(pp), "chain_depth")) }

function RefusalOf(pp: J): Refusal
{
  var r := Receipt(pp);
  if !r.JObj? then Refusal("receipt", "pp.receipt must be a JSON object carrying the receipt to export.")
  else
    var m := FirstMissing(r, 0);
    if 0 <= m < |REQUIRED| then Refusal(REQUIRED[m], "receipt member is missing; export is fail-closed.")
    else
      var ph := Get(r, "parent_hashes");
      var pti := Get(r, "parent_tool_ids");
      var depth := Get(r, "chain_depth");
      // a member of the wrong kind reads as empty text, which fails the same check
      var fields := refusalOf(true, TextOf(Get(r, "tool_id")), TextOf(Get(r, "namespace")), TextOf(Get(r, "source")),
        TextOf(Get(r, "event_time")), TextOf(Get(r, "execution_hash")), TextOf(Get(r, "policy_parameters_hash")), [], [], 0);
      if fields != NoRefusal then fields
      else if !StringList(ph) || !allHex64At(Strings(ph), 0) then Refusal("parent_hashes", "parent_hashes must be an array of 64-character lowercase hex digests.")
      else if !StringList(pti) || !allNonEmptyAt(Strings(pti), 0) then Refusal("parent_tool_ids", "parent_tool_ids must be an array of non-empty strings.")
      else if |Strings(ph)| != |Strings(pti)| then Refusal("parent_tool_ids", "parent_hashes and parent_tool_ids must have the same length (one id per parent hash).")
      else if !(depth.JNum? && AllDigits(depth.text)) then Refusal("chain_depth", "chain_depth must be a non-negative integer.")
      else NoRefusal
}

function DecisionOf(pp: J): Decision
{
  var rej := RefusalOf(pp);
  if rej == NoRefusal then
    var r := Receipt(pp);
    var tool := TextOf(Get(r, "tool_id"));
    var ns := TextOf(Get(r, "namespace"));
    var hash := TextOf(Get(r, "execution_hash"));
    var when_ := TextOf(Get(r, "event_time"));
    var ph := Strings(Get(r, "parent_hashes"));
    var dat := DataRec(tool, hash, ph, Strings(Get(r, "parent_tool_ids")), NatOf(TextOf2(Get(r, "chain_depth"))), TextOf(Get(r, "policy_parameters_hash")));
    Decision("exported", when_, true, "COMPLETE", when_, runIdFromHash(hash), ns, tool,
             inputsOf(ph, ns), [], PRODUCER, SCHEMA_URL, true, SPECVERSION, hash, TextOf(Get(r, "source")), EVENT_TYPE,
             when_, DATACONTENTTYPE, dat, [], "", "")
  else
    var why := refusalReason(rej);
    Decision("refused", "", false, "", "", "", "", "", [], [], "", "", false, "", "", "", "", "", "",
             DataRec("", "", [], [], 0, ""), [why], refusalField(rej), why)
}

function TextOf2(v: J): seq<char> { if v.JNum? then v.text else "" }

lemma NonObjectReceiptIsRefused(pp: J)
  requires !Receipt(pp).JObj?
  ensures refusalField(RefusalOf(pp)) == "receipt"
{
}

lemma EmptyReceiptNamesFirstMember(pp: J)
  requires Receipt(pp) == JObj([])
  ensures refusalField(RefusalOf(pp)) == "tool_id"
{
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.status == (if RefusalOf(pp) == NoRefusal then "exported" else "refused")
  ensures o.refused_field == refusalField(RefusalOf(pp))
  ensures o.reason == refusalReason(RefusalOf(pp))
  ensures o.event_time == (if RefusalOf(pp) == NoRefusal then TextOf(Get(Receipt(pp), "event_time")) else "")
  ensures o.domain_errors == (if RefusalOf(pp) == NoRefusal then [] else [o.reason])
  ensures RefusalOf(pp) == NoRefusal ==> lineageOf(o.lineage_event).eventType == "COMPLETE"
  ensures RefusalOf(pp) == NoRefusal ==> lineageOf(o.lineage_event).run.runId == runIdFromHash(TextOf(Get(Receipt(pp), "execution_hash")))
  ensures RefusalOf(pp) == NoRefusal ==> lineageOf(o.lineage_event).inputs == inputsOf(Strings(Get(Receipt(pp), "parent_hashes")), TextOf(Get(Receipt(pp), "namespace")))
  ensures RefusalOf(pp) == NoRefusal ==> envelopeOf(o.event_envelope).id == TextOf(Get(Receipt(pp), "execution_hash"))
  ensures RefusalOf(pp) == NoRefusal ==> envelopeOf(o.event_envelope).source == TextOf(Get(Receipt(pp), "source"))
  ensures RefusalOf(pp) == NoRefusal ==> envelopeOf(o.event_envelope).data == DataRec(TextOf(Get(Receipt(pp), "tool_id")), TextOf(Get(Receipt(pp), "execution_hash")), Strings(Get(Receipt(pp), "parent_hashes")), Strings(Get(Receipt(pp), "parent_tool_ids")), NatOf(TextOf2(Get(Receipt(pp), "chain_depth"))), TextOf(Get(Receipt(pp), "policy_parameters_hash")))
  ensures RefusalOf(pp) != NoRefusal ==> o.lineage_event == NoLineage
  ensures RefusalOf(pp) != NoRefusal ==> o.event_envelope == NoEnvelope
{
  var d := DecisionOf(pp);
  var lin := if d.has_lineage then SomeLineage(LineageRec(d.lin_eventType, d.lin_eventTime, RunRec(d.lin_runId),
      JobRec(d.lin_jobNamespace, d.lin_jobName), d.lin_inputs, d.lin_outputs, d.lin_producer, d.lin_schemaURL)) else NoLineage;
  var env := if d.has_envelope then SomeEnvelope(EnvelopeRec(d.env_specversion, d.env_id, d.env_source, d.env_type,
      d.env_time, d.env_datacontenttype, d.env_data)) else NoEnvelope;
  o := Out(d.status, d.event_time, lin, env, d.domain_errors, d.refused_field, d.reason);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.status == (if RefusalOf(pp) == NoRefusal then "exported" else "refused");
  assert o.refused_field == refusalField(RefusalOf(pp));
  assert o.reason == refusalReason(RefusalOf(pp));
  assert o.event_time == (if RefusalOf(pp) == NoRefusal then TextOf(Get(Receipt(pp), "event_time")) else "");
  assert o.domain_errors == (if RefusalOf(pp) == NoRefusal then [] else [o.reason]);
  assert RefusalOf(pp) == NoRefusal ==> lineageOf(o.lineage_event).eventType == "COMPLETE";
  assert RefusalOf(pp) == NoRefusal ==> lineageOf(o.lineage_event).run.runId == runIdFromHash(TextOf(Get(Receipt(pp), "execution_hash")));
  assert RefusalOf(pp) == NoRefusal ==> lineageOf(o.lineage_event).inputs == inputsOf(Strings(Get(Receipt(pp), "parent_hashes")), TextOf(Get(Receipt(pp), "namespace")));
  assert RefusalOf(pp) == NoRefusal ==> envelopeOf(o.event_envelope).id == TextOf(Get(Receipt(pp), "execution_hash"));
  assert RefusalOf(pp) == NoRefusal ==> envelopeOf(o.event_envelope).source == TextOf(Get(Receipt(pp), "source"));
  assert RefusalOf(pp) == NoRefusal ==> envelopeOf(o.event_envelope).data == DataRec(TextOf(Get(Receipt(pp), "tool_id")), TextOf(Get(Receipt(pp), "execution_hash")), Strings(Get(Receipt(pp), "parent_hashes")), Strings(Get(Receipt(pp), "parent_tool_ids")), NatOf(TextOf2(Get(Receipt(pp), "chain_depth"))), TextOf(Get(Receipt(pp), "policy_parameters_hash")));
  assert RefusalOf(pp) != NoRefusal ==> o.lineage_event == NoLineage;
  assert RefusalOf(pp) != NoRefusal ==> o.event_envelope == NoEnvelope;
}
