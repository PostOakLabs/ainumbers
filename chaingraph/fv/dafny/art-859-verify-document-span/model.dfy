// Dafny model of compute() for art-859-verify-document-span (output_payload and compliance_flags).
// Text is a sequence of UTF-16 code units. A JSON number carries its exact value.
// parse is JSON.parse and num is Number() on a string that already matched a number grammar; both are parameters.
// The tool computes no SHA-256 itself: the caller supplies the document digest.

type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
datatype Parsed = PErr(msg: str) | POk(v: J)
datatype NumR = NotFinite | Finite(r: real)
datatype Out = Out(pointer: J, typ: J, profile: J, structural: str, verifiable: str, reason: str, detail: J, digestSplit: str, warnings: seq<str>, flags: seq<str>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const DIGEST_SPLIT: str := U("document sha256 and the published kernel digest list are supplied by the caller (page WebCrypto or worker); the kernel compares them and does not hash the document in-guest")

// ---- Objects and numbers ----

// ownGet(obj, key)
function Get(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function OrNull(v: Opt): J { if v.Some? then v.v else JNull }
predicate IsObj(v: Opt) { v.Some? && v.v.JObj? }
predicate IsStr(v: Opt) { v.Some? && v.v.JStr? }
// Number.isInteger(v) && v >= 0
predicate PlainInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && v.v.r >= 0.0 }
function Nat(n: nat): J { JNum(n as real) }

// ---- Text grammars ----

predicate IsDigit(c: int) { 48 <= c <= 57 }
function AllDigits(s: str): bool { if |s| == 0 then true else IsDigit(s[0]) && AllDigits(s[1..]) }
function AllHex(s: str): bool { if |s| == 0 then true else (IsDigit(s[0]) || 97 <= s[0] <= 102) && AllHex(s[1..]) }
predicate Hex64(s: str) { |s| == 64 && AllHex(s) }
// ^sha256:[0-9a-f]{64}$
predicate Sha256Ref(s: str) { |s| == 71 && s[..7] == U("sha256:") && Hex64(s[7..]) }
// Every ~ is followed by 0 or 1.
predicate Tildes(s: str)
  decreases |s|
{ if |s| == 0 then true else if s[0] == 126 then |s| > 1 && (s[1] == 48 || s[1] == 49) && Tildes(s[2..]) else Tildes(s[1..]) }
predicate PointerText(s: str) { |s| == 0 || (s[0] == 47 && Tildes(s)) }
function NoSlash(s: str): bool { if |s| == 0 then true else s[0] != 47 && s[0] != 92 && NoSlash(s[1..]) }
predicate SourceRefText(s: str) { |s| > 0 && NoSlash(s) }
function SkipDigits(s: str): str { if |s| > 0 && IsDigit(s[0]) then SkipDigits(s[1..]) else s }
function IdChars(s: str): bool { if |s| == 0 then true else (IsDigit(s[0]) || 97 <= s[0] <= 122 || s[0] == 45) && IdChars(s[1..]) }
// ^art-[0-9]+-[a-z0-9-]+$
predicate ToolIdText(s: str) {
  |s| > 4 && s[..4] == U("art-") && IsDigit(s[4])
  && (var t := SkipDigits(s[4..]); |t| > 1 && t[0] == 45 && IdChars(t[1..]))
}
function Unsigned(s: str): str { if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else s }
predicate IntegerText(s: str) { var a := Unsigned(s); |a| > 0 && AllDigits(a) }
predicate DecimalText(s: str) {
  var a := Unsigned(s);
  |a| > 0 && IsDigit(a[0]) && (var t := SkipDigits(a); t == [] || (t[0] == 46 && |t| > 1 && AllDigits(t[1..])))
}
predicate DateText(s: str) {
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == 45 && IsDigit(s[5]) && IsDigit(s[6]) && s[7] == 45 && IsDigit(s[8]) && IsDigit(s[9])
}

// ---- Normalization ----

datatype Norm = Refused(code: str) | Value(v: J)

function DaysInMonth(year: int, month: int): int {
  if month == 1 || month == 3 || month == 5 || month == 7 || month == 8 || month == 10 || month == 12 then 31
  else if month == 4 || month == 6 || month == 9 || month == 11 then 30
  else if year % 4 != 0 then 28 else if year % 100 != 0 then 29 else if year % 400 != 0 then 28 else 29
}
const MAX_SAFE: real := 9007199254740991.0

function Normalize(lex: str, rule: str, num: str -> NumR): Norm {
  if rule == U("string-exact") then Value(JStr(lex))
  else if rule == U("decimal-plain") then
    if !DecimalText(lex) then Refused(U("REFUSED_DECIMAL_GRAMMAR"))
    else if num(lex).NotFinite? then Refused(U("REFUSED_DECIMAL_NOT_FINITE"))
    else Value(JNum(num(lex).r))
  else if rule == U("integer-plain") then
    if !IntegerText(lex) then Refused(U("REFUSED_INTEGER_GRAMMAR"))
    else if num(lex).NotFinite? || num(lex).r != num(lex).r.Floor as real || num(lex).r > MAX_SAFE || num(lex).r < -MAX_SAFE then Refused(U("REFUSED_INTEGER_NOT_SAFE"))
    else Value(JNum(num(lex).r))
  else if rule == U("date-iso") then
    if !DateText(lex) then Refused(U("REFUSED_DATE_FORMAT"))
    else
      var year := (lex[0] - 48) * 1000 + (lex[1] - 48) * 100 + (lex[2] - 48) * 10 + (lex[3] - 48);
      var month := (lex[5] - 48) * 10 + (lex[6] - 48);
      var day := (lex[8] - 48) * 10 + (lex[9] - 48);
      if month < 1 || month > 12 || day < 1 || day > DaysInMonth(year, month) then Refused(U("REFUSED_DATE_NOT_CALENDAR"))
      else Value(JStr(lex))
  else Refused(U("REFUSED_NORMALIZATION_OFF_LIST"))
}
// Same JSON type and equal value, for strings and numbers only.
predicate Same(a: J, b: J) { (a.JStr? && b.JStr? && a.s == b.s) || (a.JNum? && b.JNum? && a.r == b.r) }

// ---- RFC 6901 pointer ----

datatype Res = Miss(why: str) | Hit(v: J)

function Decode(raw: str): Opt
  decreases |raw|
{
  if |raw| == 0 then Some(JStr([]))
  else if raw[0] == 126 then
    if |raw| > 1 && (raw[1] == 48 || raw[1] == 49) then
      var rest := Decode(raw[2..]);
      if rest.Some? && rest.v.JStr? then Some(JStr([if raw[1] == 48 then 126 else 47] + rest.v.s)) else None
    else None
  else
    var rest := Decode(raw[1..]);
    if rest.Some? && rest.v.JStr? then Some(JStr([raw[0]] + rest.v.s)) else None
}
function Split(s: str, cur: str): seq<str>
  decreases |s|
{ if |s| == 0 then [cur] else if s[0] == 47 then [cur] + Split(s[1..], []) else Split(s[1..], cur + [s[0]]) }
function DigitsValue(s: str): nat
  decreases |s|
{ if |s| == 0 then 0 else var d := s[|s| - 1] - 48; DigitsValue(s[..|s| - 1]) * 10 + (if d >= 0 then d else 0) }
function Walk(raws: seq<str>, cur: J): Res
  decreases |raws|
{
  if |raws| == 0 then Hit(cur)
  else
    var token := Decode(raws[0]);
    if token.None? || !token.v.JStr? then Miss(U("POINTER_ILL_FORMED"))
    else
      var k := token.v.s;
      match cur
      case JArr(a) => if |k| > 0 && AllDigits(k) && DigitsValue(k) < |a| then Walk(raws[1..], a[DigitsValue(k)]) else Miss(U("POINTER_MISS"))
      case JObj(o) => if Find(o, k).Some? then Walk(raws[1..], Find(o, k).v) else Miss(U("POINTER_MISS"))
      case _ => Miss(U("POINTER_MISS"))
}
function Resolve(pointer: Opt, doc: J): Res {
  if !IsStr(pointer) then Miss(U("POINTER_NOT_A_STRING"))
  else if pointer.v.s == [] then Hit(doc)
  else if pointer.v.s[0] != 47 then Miss(U("POINTER_ILL_FORMED"))
  else Walk(Split(pointer.v.s[1..], []), doc)
}

// ---- CSV (RFC 4180, the inlined bundle) ----

function ByteLength(s: str): nat
  decreases |s|
{
  if |s| == 0 then 0
  else if 55296 <= s[0] <= 56319 && |s| > 1 && 56320 <= s[1] <= 57343 then 4 + ByteLength(s[2..])
  else (if s[0] < 128 then 1 else if s[0] < 2048 then 2 else if s[0] < 65536 then 3 else 4) + ByteLength(s[1..])
}
const MAX_BYTES: int := 1000000
const MAX_ROWS: int := 10000
const MAX_COLS: int := 512

datatype Csv = CsvErr(error: str, info: J) | CsvOk(records: seq<seq<str>>)

function EndRecord(records: seq<seq<str>>, fields: seq<str>, last: str): Csv {
  var rec := fields + [last];
  if |rec| == 1 && rec[0] == [] then CsvOk(records)
  else if |records| > 0 && |rec| != |records[0]| then
    CsvErr(U("RAGGED_ROW"), JObj([(U("row_index"), Nat(|records|)), (U("expected"), Nat(|records[0]|)), (U("got"), Nat(|rec|))]))
  else if |rec| > MAX_COLS then
    CsvErr(U("TOO_MANY_COLUMNS"), JObj([(U("row_index"), Nat(|records|)), (U("max_cols"), Nat(MAX_COLS)), (U("got"), Nat(|rec|))]))
  else if |records| >= MAX_ROWS then CsvErr(U("TOO_MANY_ROWS"), JObj([(U("max_rows"), Nat(MAX_ROWS))]))
  else CsvOk(records + [rec])
}
function Scan(s: str, records: seq<seq<str>>, fields: seq<str>, field: str, quoted: bool, closed: bool, content: bool): Csv
  decreases |s|
{
  if |s| == 0 then
    if quoted then CsvErr(U("QUOTE_NOT_CLOSED"), JNull)
    else if field != [] || |fields| != 0 || content then EndRecord(records, fields, field)
    else CsvOk(records)
  else if quoted then
    if s[0] == 34 then
      if |s| > 1 && s[1] == 34 then Scan(s[2..], records, fields, field + [34], true, closed, content)
      else Scan(s[1..], records, fields, field, false, true, content)
    else Scan(s[1..], records, fields, field + [s[0]], true, closed, content)
  else if s[0] == 34 then
    if field != [] then CsvErr(U("QUOTE_IN_UNQUOTED_FIELD"), JNull) else Scan(s[1..], records, fields, field, true, false, true)
  else if s[0] == 44 then Scan(s[1..], records, fields + [field], [], false, false, true)
  else if s[0] == 13 then
    if |s| > 1 && s[1] == 10 then
      var done := EndRecord(records, fields, field);
      if done.CsvErr? then done else Scan(s[2..], done.records, [], [], false, false, false)
    else CsvErr(U("LONE_CR"), JNull)
  else if s[0] == 10 then
    var done := EndRecord(records, fields, field);
    if done.CsvErr? then done else Scan(s[1..], done.records, [], [], false, false, false)
  else if closed then CsvErr(U("CHAR_AFTER_QUOTE"), JNull)
  else Scan(s[1..], records, fields, field + [s[0]], false, false, true)
}
function StripBom(s: str): str { if |s| > 0 && s[0] == 65279 then s[1..] else s }
function ParseCsv(text: str): Csv {
  var body := StripBom(text);
  if ByteLength(body) > MAX_BYTES then CsvErr(U("INPUT_TOO_LARGE"), JNull)
  else if |body| == 0 then CsvOk([])
  else Scan(body, [], [], [], false, false, false)
}

// ---- Record shape ----

function Proof(rec: Opt): Opt { Get(rec, U("proof")) }
function Doc(rec: Opt): Opt { Get(Proof(rec), U("document")) }
function Locator(rec: Opt): Opt { Get(Proof(rec), U("locator")) }
function Extractor(rec: Opt): Opt { Get(Proof(rec), U("extractor")) }
function RowKey(rec: Opt): Opt { Get(Locator(rec), U("row_key")) }
predicate HasRowKey(rec: Opt) { RowKey(rec).Some? && !RowKey(rec).v.JNull? }
predicate NonEmptyStr(v: Opt) { IsStr(v) && |v.v.s| >= 1 }
predicate IsOneOf(v: Opt, a: str, b: str) { v == Some(JStr(a)) || v == Some(JStr(b)) }

function CsvLocatorShape(rec: Opt): str {
  if !PlainInt(Get(Locator(rec), U("record"))) then U("RECORD_SHAPE_LOCATOR_RECORD")
  else if !PlainInt(Get(Locator(rec), U("column"))) then U("RECORD_SHAPE_LOCATOR_COLUMN")
  else if !NonEmptyStr(Get(Locator(rec), U("header"))) then U("RECORD_SHAPE_LOCATOR_HEADER")
  else if !HasRowKey(rec) then []
  else if !IsObj(RowKey(rec)) then U("RECORD_SHAPE_ROW_KEY")
  else if !NonEmptyStr(Get(RowKey(rec), U("column"))) then U("RECORD_SHAPE_ROW_KEY_COLUMN")
  else if !IsStr(Get(RowKey(rec), U("value"))) then U("RECORD_SHAPE_ROW_KEY_VALUE")
  else []
}
function LocatorShape(rec: Opt): str {
  var scheme := Get(Locator(rec), U("scheme"));
  if scheme == Some(JStr(U("csv-rfc4180-cell"))) then CsvLocatorShape(rec)
  else if scheme == Some(JStr(U("json-pointer"))) then
    var p := Get(Locator(rec), U("pointer"));
    if IsStr(p) && PointerText(p.v.s) then [] else U("RECORD_SHAPE_LOCATOR_POINTER")
  else U("RECORD_SHAPE_LOCATOR_SCHEME")
}
predicate DigestField(v: Opt) { IsStr(v) && Hex64(v.v.s) }
predicate BytesField(v: Opt) { PlainInt(v) && v.v.r >= 1.0 }
predicate Listed(v: Opt) {
  v == Some(JStr(U("string-exact"))) || v == Some(JStr(U("decimal-plain"))) || v == Some(JStr(U("integer-plain"))) || v == Some(JStr(U("date-iso")))
}
// The empty text means the record has the right shape.
function Shape(rec: Opt): str {
  var p := Get(rec, U("pointer"));
  var sr := Get(rec, U("source_ref"));
  var id := Get(Extractor(rec), U("tool_id"));
  var kd := Get(Extractor(rec), U("kernel_digest"));
  if !IsObj(rec) then U("RECORD_SHAPE_NOT_AN_OBJECT")
  else if Get(rec, U("type")) != Some(JStr(U("document-span"))) then U("RECORD_SHAPE_TYPE")
  else if !(IsStr(p) && PointerText(p.v.s)) then U("RECORD_SHAPE_POINTER")
  else if !(IsStr(sr) && SourceRefText(sr.v.s)) then U("RECORD_SHAPE_SOURCE_REF")
  else if !IsObj(Proof(rec)) then U("RECORD_SHAPE_PROOF")
  else if Get(Proof(rec), U("profile")) != Some(JStr(U("ocg-document-span@1"))) then U("RECORD_SHAPE_PROFILE")
  else if !IsObj(Doc(rec)) then U("RECORD_SHAPE_DOCUMENT")
  else if !DigestField(Get(Doc(rec), U("sha256"))) then U("RECORD_SHAPE_DOCUMENT_DIGEST")
  else if !IsOneOf(Get(Doc(rec), U("media_type")), U("text/csv"), U("application/json")) then U("RECORD_SHAPE_MEDIA_TYPE")
  else if !BytesField(Get(Doc(rec), U("bytes"))) then U("RECORD_SHAPE_DOCUMENT_BYTES")
  else if !IsObj(Locator(rec)) then U("RECORD_SHAPE_LOCATOR")
  else if LocatorShape(rec) != [] then LocatorShape(rec)
  else if !IsObj(Extractor(rec)) then U("RECORD_SHAPE_EXTRACTOR")
  else if !(IsStr(id) && ToolIdText(id.v.s)) then U("RECORD_SHAPE_EXTRACTOR_TOOL_ID")
  else if !(IsStr(kd) && Sha256Ref(kd.v.s)) then U("RECORD_SHAPE_EXTRACTOR_DIGEST")
  else if !IsStr(Get(Proof(rec), U("lexical"))) then U("RECORD_SHAPE_LEXICAL")
  else if !Listed(Get(Proof(rec), U("normalization"))) then U("RECORD_SHAPE_NORMALIZATION")
  else []
}
function ShapePath(code: str): J {
  if code == U("RECORD_SHAPE_NOT_AN_OBJECT") then JObj([])
  else
    var path :=
      if code == U("RECORD_SHAPE_TYPE") then U("type") else if code == U("RECORD_SHAPE_POINTER") then U("pointer")
      else if code == U("RECORD_SHAPE_SOURCE_REF") then U("source_ref") else if code == U("RECORD_SHAPE_PROOF") then U("proof")
      else if code == U("RECORD_SHAPE_PROFILE") then U("proof.profile") else if code == U("RECORD_SHAPE_DOCUMENT") then U("proof.document")
      else if code == U("RECORD_SHAPE_DOCUMENT_DIGEST") then U("proof.document.sha256") else if code == U("RECORD_SHAPE_MEDIA_TYPE") then U("proof.document.media_type")
      else if code == U("RECORD_SHAPE_DOCUMENT_BYTES") then U("proof.document.bytes") else if code == U("RECORD_SHAPE_LOCATOR") then U("proof.locator")
      else if code == U("RECORD_SHAPE_LOCATOR_RECORD") then U("proof.locator.record") else if code == U("RECORD_SHAPE_LOCATOR_COLUMN") then U("proof.locator.column")
      else if code == U("RECORD_SHAPE_LOCATOR_HEADER") then U("proof.locator.header") else if code == U("RECORD_SHAPE_ROW_KEY") then U("proof.locator.row_key")
      else if code == U("RECORD_SHAPE_ROW_KEY_COLUMN") then U("proof.locator.row_key.column") else if code == U("RECORD_SHAPE_ROW_KEY_VALUE") then U("proof.locator.row_key.value")
      else if code == U("RECORD_SHAPE_LOCATOR_POINTER") then U("proof.locator.pointer") else if code == U("RECORD_SHAPE_LOCATOR_SCHEME") then U("proof.locator.scheme")
      else if code == U("RECORD_SHAPE_EXTRACTOR") then U("proof.extractor") else if code == U("RECORD_SHAPE_EXTRACTOR_TOOL_ID") then U("proof.extractor.tool_id")
      else if code == U("RECORD_SHAPE_EXTRACTOR_DIGEST") then U("proof.extractor.kernel_digest") else if code == U("RECORD_SHAPE_LEXICAL") then U("proof.lexical")
      else U("proof.normalization");
    JObj([(U("path"), JStr(path))])
}

// ---- Verification ----

datatype Verdict = Verdict(structural: str, verifiable: str, reason: str, detail: J)
function Bad(structural: str, reason: str, detail: J): Verdict { Verdict(structural, U("failed"), reason, detail) }
function Fail(reason: string, detail: seq<(str, J)>): Verdict { Bad(U("fail"), U(reason), JObj(detail)) }

function IndexOf(h: seq<str>, name: str): int
  ensures -1 <= IndexOf(h, name) < |h|
  ensures IndexOf(h, name) >= 0 ==> h[IndexOf(h, name)] == name
{ if |h| == 0 then -1 else if h[0] == name then 0 else var r := IndexOf(h[1..], name); if r < 0 then -1 else r + 1 }
// The first name seen before, as (first index, second index).
function Duplicate(h: seq<str>, i: nat): (int, int)
  requires i <= |h|
  ensures var d := Duplicate(h, i); d.1 >= 0 ==> 0 <= d.0 < d.1 < |h| && h[d.0] == h[d.1]
  decreases |h| - i
{
  if i == |h| then (-1, -1)
  else if IndexOf(h[..i], h[i]) >= 0 then (IndexOf(h[..i], h[i]), i)
  else Duplicate(h, i + 1)
}
function Occurrences(rows: seq<seq<str>>, k: nat, value: str): nat {
  if |rows| == 0 then 0 else (if k < |rows[0]| && rows[0][k] == value then 1 else 0) + Occurrences(rows[1..], k, value)
}

datatype Cell = Stop(verdict: Verdict) | Got(text: str)

function CsvCell(rec: Opt, text: str): Cell {
  var parsed := ParseCsv(text);
  if parsed.CsvErr? then Stop(Fail("CSV_PARSE_REFUSED", [(U("error"), JStr(parsed.error)), (U("detail"), parsed.info)]))
  else if |parsed.records| == 0 then Stop(Fail("CSV_NO_HEADER", []))
  else
    var header := parsed.records[0];
    var rows := parsed.records[1..];
    var dup := Duplicate(header, 0);
    var loc := Locator(rec);
    if dup.1 >= 0 then Stop(Fail("DUPLICATE_HEADER", [(U("column"), JStr(header[dup.0])), (U("first_index"), Nat(dup.0)), (U("duplicate_index"), Nat(dup.1))]))
    else if Get(loc, U("scheme")) != Some(JStr(U("csv-rfc4180-cell"))) then Stop(Fail("LOCATOR_SCHEME_MEDIA_TYPE_MISMATCH", []))
    else
      var ri := Get(loc, U("record"));
      var ci := Get(loc, U("column"));
      if !PlainInt(ri) || !PlainInt(ci) || ri.v.r.Floor >= |rows| || ci.v.r.Floor >= |header| then
        Stop(Fail("CELL_OUT_OF_RANGE", [(U("record"), OrNull(ri)), (U("column"), OrNull(ci)), (U("records"), Nat(|rows|)), (U("columns"), Nat(|header|))]))
      else
        var r := ri.v.r.Floor;
        var c := ci.v.r.Floor;
        if Some(JStr(header[c])) != Get(loc, U("header")) then
          Stop(Fail("HEADER_NAME_MISMATCH", [(U("declared"), OrNull(Get(loc, U("header")))), (U("actual"), JStr(header[c]))]))
        else
          var keyFail := if HasRowKey(rec) then RowKeyCheck(rec, header, rows, r) else Got([]);
          if keyFail.Stop? then keyFail
          else if c < |rows[r]| then Got(rows[r][c]) else Stop(Fail("CELL_OUT_OF_RANGE", []))
}
function RowKeyCheck(rec: Opt, header: seq<str>, rows: seq<seq<str>>, r: int): Cell
  requires 0 <= r < |rows|
{
  var col := Get(RowKey(rec), U("column"));
  var val := Get(RowKey(rec), U("value"));
  if !IsStr(col) || IndexOf(header, col.v.s) < 0 then Stop(Fail("ROW_KEY_COLUMN_NOT_IN_HEADER", [(U("column"), OrNull(col))]))
  else
    var k := IndexOf(header, col.v.s);
    var n := if IsStr(val) then Occurrences(rows, k, val.v.s) else 0;
    if n > 1 then Stop(Fail("ROW_KEY_AMBIGUOUS", [(U("column"), OrNull(col)), (U("value"), OrNull(val)), (U("occurrences"), Nat(n))]))
    else if n == 0 then Stop(Fail("ROW_KEY_NOT_FOUND", [(U("column"), OrNull(col)), (U("value"), OrNull(val))]))
    else if !(k < |rows[r]| && Some(JStr(rows[r][k])) == val) then Stop(Fail("ROW_KEY_VALUE_MISMATCH", [(U("record"), Nat(r)), (U("column"), OrNull(col))]))
    else Got([])
}
function JsType(v: J): str {
  match v
  case JNull => U("null")
  case JBool(_) => U("boolean")
  case JNum(_) => U("number")
  case JStr(_) => U("string")
  case _ => U("object")
}
function JsonCell(rec: Opt, text: str, parse: str -> Parsed): Cell {
  var doc := parse(text);
  if doc.PErr? then Stop(Fail("JSON_PARSE_REFUSED", [(U("error"), JStr(doc.msg))]))
  else if Get(Locator(rec), U("scheme")) != Some(JStr(U("json-pointer"))) then Stop(Fail("LOCATOR_SCHEME_MEDIA_TYPE_MISMATCH", []))
  else
    var res := Resolve(Get(Locator(rec), U("pointer")), doc.v);
    if res.Miss? then Stop(Fail("POINTER_MISS", [(U("pointer_reason"), JStr(res.why))]))
    else if !res.v.JStr? then Stop(Fail("POINTER_TARGET_NOT_STRING", [(U("js_type"), JStr(JsType(res.v)))]))
    else Got(res.v.s)
}
function Extract(rec: Opt, text: str, parse: str -> Parsed): Cell {
  if Get(Doc(rec), U("media_type")) == Some(JStr(U("text/csv"))) then CsvCell(rec, text) else JsonCell(rec, text, parse)
}

// The caller's arguments after the type checks.
datatype Args = Args(text: Opt, digest: Opt, policy: Opt, list: Opt)

function Lexical(rec: Opt): str { var l := Get(Proof(rec), U("lexical")); if IsStr(l) then l.v.s else [] }
function Rule(rec: Opt): str { var l := Get(Proof(rec), U("normalization")); if IsStr(l) then l.v.s else [] }
predicate InList(list: Opt, hex: str) { list.Some? && list.v.JArr? && JStr(hex) in list.v.a }
function KernelDigest(rec: Opt): str { var d := Get(Extractor(rec), U("kernel_digest")); if IsStr(d) then d.v.s else [] }

const PASSED: str := U("ALL_FOUR_STEPS_PASSED")

function Steps(rec: Opt, a: Args, policy: Opt, parse: str -> Parsed, num: str -> NumR): Verdict {
  var lex := Lexical(rec);
  var norm := Normalize(lex, Rule(rec), num);
  if a.text.None? then
    if policy.Some? && norm.Refused? then Bad(U("fail"), norm.code, JObj([]))
    else if policy.Some? && !Same(norm.v, policy.v) then Bad(U("pass"), U("STEP4_DIGEST_MISMATCH"), JObj([(U("from"), JStr(U("lexical-only")))]))
    else Verdict(U("pass"), U("external"), if policy.Some? then U("SELF_CONSISTENT_WITH_POLICY") else U("SELF_CONSISTENT_NO_POLICY"), JObj([]))
  else if a.digest != Get(Doc(rec), U("sha256")) then Fail("DOCUMENT_DIGEST_MISMATCH", [])
  else if !IsStr(a.text) then Fail("DOCUMENT_DIGEST_MISMATCH", [])
  else if Get(Doc(rec), U("bytes")) != Some(Nat(ByteLength(a.text.v.s))) then
    Fail("DOCUMENT_BYTES_MISMATCH", [(U("declared"), OrNull(Get(Doc(rec), U("bytes")))), (U("measured"), Nat(ByteLength(a.text.v.s)))])
  else
    var cell := Extract(rec, a.text.v.s, parse);
    if cell.Stop? then cell.verdict
    else if a.list.None? then Fail("DIGEST_LIST_UNAVAILABLE", [])
    else if |KernelDigest(rec)| < 7 || !InList(a.list, KernelDigest(rec)[7..]) then Fail("EXTRACTOR_DIGEST_UNKNOWN", [(U("digest"), JStr(KernelDigest(rec)))])
    else if cell.text != lex then Bad(U("pass"), U("LEXICAL_MISMATCH"), JObj([(U("extracted"), JStr(cell.text)), (U("recorded"), JStr(lex))]))
    else if norm.Refused? then Bad(U("fail"), norm.code, JObj([]))
    else if policy.None? then Verdict(U("pass"), U("external"), U("SELF_CONSISTENT_NO_POLICY"), JObj([]))
    else if !Same(norm.v, policy.v) then Bad(U("pass"), U("STEP4_DIGEST_MISMATCH"), JObj([(U("from"), JStr(U("document")))]))
    else Verdict(U("pass"), U("verified"), PASSED, JObj([]))
}

function Verify(rec: Opt, a: Args, parse: str -> Parsed, num: str -> NumR): Verdict {
  if Shape(rec) != [] then Bad(U("fail"), Shape(rec), ShapePath(Shape(rec)))
  else if a.policy.None? then Steps(rec, a, None, parse, num)
  else
    var res := Resolve(Get(rec, U("pointer")), a.policy.v);
    if res.Miss? then Fail("POINTER_NOT_IN_POLICY", [(U("pointer_reason"), JStr(res.why))])
    else if res.v.JStr? && Sha256Ref(res.v.s) then Fail("PRIVATE_INPUT_COMMITMENT_REFUSED", [])
    else Steps(rec, a, Some(res.v), parse, num)
}

// ---- compute ----

function Field(pp: Opt, k: string): Opt { Get(pp, U(k)) }
function AllDigests(a: seq<J>): bool { if |a| == 0 then true else a[0].JStr? && Hex64(a[0].s) && AllDigests(a[1..]) }
function Refusal(pp: Opt): str {
  var text := Field(pp, "document_text");
  var digest := Field(pp, "document_sha256_computed");
  var policy := Field(pp, "target_policy_parameters");
  var list := Field(pp, "published_kernel_digests");
  if !IsObj(pp) then U("REFUSED_INPUT_NOT_AN_OBJECT")
  else if Field(pp, "record").None? then U("REFUSED_INPUT_RECORD_ABSENT")
  else if text.Some? && !text.v.JStr? then U("REFUSED_INPUT_DOCUMENT_TEXT_TYPE")
  else if digest.Some? && !(digest.v.JStr? && Hex64(digest.v.s)) then U("REFUSED_INPUT_DOCUMENT_DIGEST")
  else if text.Some? && digest.None? then U("REFUSED_INPUT_DOCUMENT_DIGEST")
  else if policy.Some? && !policy.v.JObj? then U("REFUSED_INPUT_POLICY_TYPE")
  else if list.Some? && !(list.v.JArr? && AllDigests(list.v.a)) then U("REFUSED_INPUT_DIGEST_LIST_TYPE")
  else []
}
function Arguments(pp: Opt): Args {
  Args(Field(pp, "document_text"), Field(pp, "document_sha256_computed"), Field(pp, "target_policy_parameters"), Field(pp, "published_kernel_digests"))
}
function FlagsOf(verifiable: str): seq<str> {
  (if verifiable == U("failed") then [U("SPAN_FAILED")] else []) + (if verifiable == U("external") then [U("SPAN_EXTERNAL_NOT_CHECKED_AGAINST_DOCUMENT")] else [])
}
function Compute(pp: Opt, parse: str -> Parsed, num: str -> NumR): Out {
  if Refusal(pp) != [] then
    Out(JNull, JNull, JNull, U("fail"), U("failed"), Refusal(pp), JObj([]), DIGEST_SPLIT, [U("INPUT_REFUSED")], [U("INPUT_REFUSED")])
  else
    var rec := Field(pp, "record");
    var v := Verify(rec, Arguments(pp), parse, num);
    var flags := FlagsOf(v.verifiable);
    Out(OrNull(Get(rec, U("pointer"))), OrNull(Get(rec, U("type"))), OrNull(Get(Proof(rec), U("profile"))),
        v.structural, v.verifiable, v.reason, v.detail, DIGEST_SPLIT, flags, flags)
}

// ---- Specification ----

// The main claim: "verified" means all four steps held for this document, record and policy.
predicate AllFourSteps(pp: Opt, parse: str -> Parsed, num: str -> NumR) {
  var rec := Field(pp, "record");
  var text := Field(pp, "document_text");
  var policy := Field(pp, "target_policy_parameters");
  Refusal(pp) == [] && Shape(rec) == [] && IsStr(text) && policy.Some?
  // step 1: the supplied digest and the measured length bind the document to the record
  && Field(pp, "document_sha256_computed") == Get(Doc(rec), U("sha256"))
  && Get(Doc(rec), U("bytes")) == Some(Nat(ByteLength(text.v.s)))
  // step 2: a value was extracted, by an extractor on the published list
  && Extract(rec, text.v.s, parse).Got?
  && |KernelDigest(rec)| == 71 && InList(Field(pp, "published_kernel_digests"), KernelDigest(rec)[7..])
  // step 3: byte for byte
  && Extract(rec, text.v.s, parse).text == Lexical(rec)
  // step 4: the normalized value equals the policy value the record points at
  && Normalize(Lexical(rec), Rule(rec), num).Value?
  && Resolve(Get(rec, U("pointer")), policy.v).Hit?
  // and that policy value is not itself a private-input commitment
  && !(Resolve(Get(rec, U("pointer")), policy.v).v.JStr? && Sha256Ref(Resolve(Get(rec, U("pointer")), policy.v).v.s))
  && Same(Normalize(Lexical(rec), Rule(rec), num).v, Resolve(Get(rec, U("pointer")), policy.v).v)
}

lemma Words()
  ensures U("verified") != U("failed") && U("verified") != U("external") && U("failed") != U("external")
{
  assert |U("verified")| == 8 && |U("failed")| == 6 && |U("external")| == 8 && U("verified")[0] != U("external")[0];
}
lemma ShapeDigest(rec: Opt)
  requires Shape(rec) == []
  ensures |KernelDigest(rec)| == 71
{
  var kd := Get(Extractor(rec), U("kernel_digest"));
  assert |U("RECORD_SHAPE_NOT_AN_OBJECT")| > 0 && |U("RECORD_SHAPE_TYPE")| > 0 && |U("RECORD_SHAPE_POINTER")| > 0 && |U("RECORD_SHAPE_SOURCE_REF")| > 0;
  assert |U("RECORD_SHAPE_PROOF")| > 0 && |U("RECORD_SHAPE_PROFILE")| > 0 && |U("RECORD_SHAPE_DOCUMENT")| > 0 && |U("RECORD_SHAPE_DOCUMENT_DIGEST")| > 0;
  assert |U("RECORD_SHAPE_MEDIA_TYPE")| > 0 && |U("RECORD_SHAPE_DOCUMENT_BYTES")| > 0 && |U("RECORD_SHAPE_LOCATOR")| > 0 && |U("RECORD_SHAPE_EXTRACTOR")| > 0;
  assert |U("RECORD_SHAPE_EXTRACTOR_TOOL_ID")| > 0 && |U("RECORD_SHAPE_EXTRACTOR_DIGEST")| > 0;
  assert IsStr(kd) && Sha256Ref(kd.v.s);
}
lemma FailIsFailed(reason: string, detail: seq<(str, J)>)
  ensures Fail(reason, detail).verifiable == U("failed")
{ }
lemma KeyNeverPasses(rec: Opt, header: seq<str>, rows: seq<seq<str>>, r: int)
  requires 0 <= r < |rows|
  ensures var c := RowKeyCheck(rec, header, rows, r); c.Stop? ==> c.verdict.verifiable == U("failed")
{ }
lemma CsvNeverPasses(rec: Opt, text: str)
  ensures var c := CsvCell(rec, text); c.Stop? ==> c.verdict.verifiable == U("failed")
{
  var parsed := ParseCsv(text);
  if !parsed.CsvErr? && |parsed.records| > 0 {
    var header := parsed.records[0];
    var rows := parsed.records[1..];
    var ri := Get(Locator(rec), U("record"));
    if PlainInt(ri) && 0 <= ri.v.r.Floor < |rows| { KeyNeverPasses(rec, header, rows, ri.v.r.Floor); }
  }
}
lemma JsonNeverPasses(rec: Opt, text: str, parse: str -> Parsed)
  ensures var c := JsonCell(rec, text, parse); c.Stop? ==> c.verdict.verifiable == U("failed")
{
  forall reason: string, detail: seq<(str, J)> ensures Fail(reason, detail).verifiable == U("failed") { FailIsFailed(reason, detail); }
}
lemma CsvCellNeverPasses(rec: Opt, text: str, parse: str -> Parsed)
  ensures var c := Extract(rec, text, parse); c.Stop? ==> c.verdict.verifiable == U("failed")
{
  CsvNeverPasses(rec, text);
  JsonNeverPasses(rec, text, parse);
}
// The record shape stated as one condition, apart from the first-failure ladder that names the reason.
predicate WellFormed(rec: Opt) {
  IsObj(rec) && Get(rec, U("type")) == Some(JStr(U("document-span")))
  && IsStr(Get(rec, U("pointer"))) && PointerText(Get(rec, U("pointer")).v.s)
  && IsStr(Get(rec, U("source_ref"))) && SourceRefText(Get(rec, U("source_ref")).v.s)
  && IsObj(Proof(rec)) && Get(Proof(rec), U("profile")) == Some(JStr(U("ocg-document-span@1")))
  && IsObj(Doc(rec)) && DigestField(Get(Doc(rec), U("sha256")))
  && IsOneOf(Get(Doc(rec), U("media_type")), U("text/csv"), U("application/json")) && BytesField(Get(Doc(rec), U("bytes")))
  && IsObj(Locator(rec))
  && ((Get(Locator(rec), U("scheme")) == Some(JStr(U("csv-rfc4180-cell")))
       && PlainInt(Get(Locator(rec), U("record"))) && PlainInt(Get(Locator(rec), U("column"))) && NonEmptyStr(Get(Locator(rec), U("header")))
       && (HasRowKey(rec) ==> IsObj(RowKey(rec)) && NonEmptyStr(Get(RowKey(rec), U("column"))) && IsStr(Get(RowKey(rec), U("value")))))
      || (Get(Locator(rec), U("scheme")) == Some(JStr(U("json-pointer"))) && IsStr(Get(Locator(rec), U("pointer"))) && PointerText(Get(Locator(rec), U("pointer")).v.s)))
  && IsObj(Extractor(rec))
  && IsStr(Get(Extractor(rec), U("tool_id"))) && ToolIdText(Get(Extractor(rec), U("tool_id")).v.s)
  && IsStr(Get(Extractor(rec), U("kernel_digest"))) && Sha256Ref(Get(Extractor(rec), U("kernel_digest")).v.s)
  && IsStr(Get(Proof(rec), U("lexical"))) && Listed(Get(Proof(rec), U("normalization")))
}
lemma Schemes()
  ensures U("csv-rfc4180-cell") != U("json-pointer")
{ assert |U("csv-rfc4180-cell")| == 16 && |U("json-pointer")| == 12; }
lemma {:isolate_assertions} ShapeIsWellFormed(rec: Opt)
  ensures Shape(rec) == [] <==> WellFormed(rec)
{
  Schemes();
  assert |U("RECORD_SHAPE_NOT_AN_OBJECT")| > 0 && |U("RECORD_SHAPE_TYPE")| > 0 && |U("RECORD_SHAPE_POINTER")| > 0 && |U("RECORD_SHAPE_SOURCE_REF")| > 0;
  assert |U("RECORD_SHAPE_PROOF")| > 0 && |U("RECORD_SHAPE_PROFILE")| > 0 && |U("RECORD_SHAPE_DOCUMENT")| > 0 && |U("RECORD_SHAPE_DOCUMENT_DIGEST")| > 0;
  assert |U("RECORD_SHAPE_MEDIA_TYPE")| > 0 && |U("RECORD_SHAPE_DOCUMENT_BYTES")| > 0 && |U("RECORD_SHAPE_LOCATOR")| > 0 && |U("RECORD_SHAPE_EXTRACTOR")| > 0;
  assert |U("RECORD_SHAPE_EXTRACTOR_TOOL_ID")| > 0 && |U("RECORD_SHAPE_EXTRACTOR_DIGEST")| > 0 && |U("RECORD_SHAPE_LEXICAL")| > 0 && |U("RECORD_SHAPE_NORMALIZATION")| > 0;
  assert |U("RECORD_SHAPE_LOCATOR_RECORD")| > 0 && |U("RECORD_SHAPE_LOCATOR_COLUMN")| > 0 && |U("RECORD_SHAPE_LOCATOR_HEADER")| > 0 && |U("RECORD_SHAPE_LOCATOR_SCHEME")| > 0;
  assert |U("RECORD_SHAPE_ROW_KEY")| > 0 && |U("RECORD_SHAPE_ROW_KEY_COLUMN")| > 0 && |U("RECORD_SHAPE_ROW_KEY_VALUE")| > 0 && |U("RECORD_SHAPE_LOCATOR_POINTER")| > 0;
}
// A supplied document whose digest or length disagrees with the record never gets as far as extraction.
predicate Reaches(pp: Opt) {
  Refusal(pp) == [] && WellFormed(Field(pp, "record")) && Field(pp, "target_policy_parameters").None? && IsStr(Field(pp, "document_text"))
}

lemma Verified(pp: Opt, parse: str -> Parsed, num: str -> NumR)
  ensures Compute(pp, parse, num).verifiable == U("verified") <==> AllFourSteps(pp, parse, num)
{
  Words();
  if Refusal(pp) == [] {
    var rec := Field(pp, "record");
    if Shape(rec) == [] {
      ShapeDigest(rec);
      if IsStr(Field(pp, "document_text")) { CsvCellNeverPasses(rec, Field(pp, "document_text").v.s, parse); }
    }
  }
}

method TwinCompute(pp: Opt, parse: str -> Parsed, num: str -> NumR) returns (o: Out)
  ensures o.verifiable == U("verified") <==> AllFourSteps(pp, parse, num)
  ensures Refusal(pp) != [] ==> o.reason == Refusal(pp) && o.structural == U("fail") && o.verifiable == U("failed") && o.flags == [U("INPUT_REFUSED")] && o.pointer == JNull && o.typ == JNull && o.profile == JNull
  ensures Refusal(pp) == [] && Shape(Field(pp, "record")) != [] ==> o.structural == U("fail") && o.verifiable == U("failed") && o.reason == Shape(Field(pp, "record")) && o.detail == ShapePath(o.reason)
  ensures Refusal(pp) == [] ==> o.pointer == OrNull(Get(Field(pp, "record"), U("pointer"))) && o.typ == OrNull(Get(Field(pp, "record"), U("type"))) && o.profile == OrNull(Get(Proof(Field(pp, "record")), U("profile")))
  ensures Refusal(pp) == [] ==> o.flags == (if o.verifiable == U("failed") then [U("SPAN_FAILED")] else []) + (if o.verifiable == U("external") then [U("SPAN_EXTERNAL_NOT_CHECKED_AGAINST_DOCUMENT")] else [])
  ensures o.warnings == o.flags && o.digestSplit == DIGEST_SPLIT
  ensures o.verifiable == U("external") && Refusal(pp) == [] ==> o.structural == U("pass")
  ensures Refusal(pp) == [] ==> (WellFormed(Field(pp, "record")) <==> Shape(Field(pp, "record")) == [])
  ensures Reaches(pp) && Field(pp, "document_sha256_computed") != Get(Doc(Field(pp, "record")), U("sha256")) ==> o.reason == U("DOCUMENT_DIGEST_MISMATCH") && o.verifiable == U("failed")
  ensures Reaches(pp) && Field(pp, "document_sha256_computed") == Get(Doc(Field(pp, "record")), U("sha256")) && Get(Doc(Field(pp, "record")), U("bytes")) != Some(Nat(ByteLength(Field(pp, "document_text").v.s))) ==> o.reason == U("DOCUMENT_BYTES_MISMATCH") && o.verifiable == U("failed")
{
  o := Compute(pp, parse, num);
  Verified(pp, parse, num);
  Words();
  ShapeIsWellFormed(Field(pp, "record"));
  if Refusal(pp) == [] {
    var rec := Field(pp, "record");
    if Shape(rec) == [] && IsStr(Field(pp, "document_text")) { CsvCellNeverPasses(rec, Field(pp, "document_text").v.s, parse); }
  }
}
method TwinComputeFull(pp: Opt, parse: str -> Parsed, num: str -> NumR) returns (o: Out) { o := TwinCompute(pp, parse, num); }

method AssertSpec(pp: Opt, parse: str -> Parsed, num: str -> NumR) {
  var o := TwinCompute(pp, parse, num);
  assert o.verifiable == U("verified") <==> AllFourSteps(pp, parse, num);
  assert Refusal(pp) != [] ==> o.reason == Refusal(pp) && o.structural == U("fail") && o.verifiable == U("failed") && o.flags == [U("INPUT_REFUSED")] && o.pointer == JNull && o.typ == JNull && o.profile == JNull;
  assert Refusal(pp) == [] && Shape(Field(pp, "record")) != [] ==> o.structural == U("fail") && o.verifiable == U("failed") && o.reason == Shape(Field(pp, "record")) && o.detail == ShapePath(o.reason);
  assert Refusal(pp) == [] ==> o.pointer == OrNull(Get(Field(pp, "record"), U("pointer"))) && o.typ == OrNull(Get(Field(pp, "record"), U("type"))) && o.profile == OrNull(Get(Proof(Field(pp, "record")), U("profile")));
  assert Refusal(pp) == [] ==> o.flags == (if o.verifiable == U("failed") then [U("SPAN_FAILED")] else []) + (if o.verifiable == U("external") then [U("SPAN_EXTERNAL_NOT_CHECKED_AGAINST_DOCUMENT")] else []);
  assert o.warnings == o.flags && o.digestSplit == DIGEST_SPLIT;
  assert o.verifiable == U("external") && Refusal(pp) == [] ==> o.structural == U("pass");
  assert Refusal(pp) == [] ==> (WellFormed(Field(pp, "record")) <==> Shape(Field(pp, "record")) == []);
  assert Reaches(pp) && Field(pp, "document_sha256_computed") != Get(Doc(Field(pp, "record")), U("sha256")) ==> o.reason == U("DOCUMENT_DIGEST_MISMATCH") && o.verifiable == U("failed");
  assert Reaches(pp) && Field(pp, "document_sha256_computed") == Get(Doc(Field(pp, "record")), U("sha256")) && Get(Doc(Field(pp, "record")), U("bytes")) != Some(Nat(ByteLength(Field(pp, "document_text").v.s))) ==> o.reason == U("DOCUMENT_BYTES_MISMATCH") && o.verifiable == U("failed");
}

// ---- Witnesses ----

lemma WitnessCalendar()
  ensures DaysInMonth(2024, 2) == 29 && DaysInMonth(2023, 2) == 28 && DaysInMonth(1900, 2) == 28 && DaysInMonth(2000, 2) == 29 && DaysInMonth(2025, 4) == 30 && DaysInMonth(2025, 12) == 31
{ }
// Text grammars, byte counts and pointer decoding.
lemma WitnessGrammar()
  ensures DecimalText([45, 49, 46, 53]) && DecimalText([43, 55]) && !DecimalText([49, 46]) && !DecimalText([46, 53]) && !DecimalText([49, 101, 51]) && !DecimalText([])
  ensures IntegerText([45, 48]) && !IntegerText([45]) && !IntegerText([49, 46, 48])
  ensures Tildes([126, 48, 126, 49]) && !Tildes([126, 50]) && !Tildes([126]) && PointerText([]) && !PointerText([97]) && PointerText([47, 97])
  ensures NoSlash([97]) && !NoSlash([47]) && !NoSlash([92]) && !SourceRefText([])
  ensures AllHex([48, 57, 97, 102]) && !AllHex([103]) && !AllHex([65])
  ensures ByteLength([127]) == 1 && ByteLength([128]) == 2 && ByteLength([2048]) == 3 && ByteLength([55357, 56832]) == 4 && ByteLength([55357]) == 3
  ensures StripBom([65279, 97]) == [97] && StripBom([97]) == [97]
{
  assert [49, 46, 53][1..] == [46, 53] && [46, 53][1..] == [53] && [49, 46][1..] == [46] && [49, 101, 51][1..] == [101, 51] && [55][1..] == [];
  assert [126, 48, 126, 49][2..] == [126, 49] && [126, 49][2..] == [] && [47, 97][1..] == [97];
  assert [48, 57, 97, 102][1..] == [57, 97, 102] && [57, 97, 102][1..] == [97, 102] && [97, 102][1..] == [102] && [102][1..] == [];
  assert [55357, 56832][2..] == [];
}
lemma WitnessRecords()
  ensures EndRecord([], [], []) == CsvOk([])
  ensures EndRecord([], [[97]], [98]) == CsvOk([[[97], [98]]])
  ensures EndRecord([[[97], [98]]], [], [99]).CsvErr? && EndRecord([[[97], [98]]], [], [99]).error == U("RAGGED_ROW")
  ensures Occurrences([[[97]], [[98]], [[97]]], 0, [97]) == 2
  ensures IndexOf([[97], [98]], [98]) == 1 && IndexOf([[97]], [99]) == -1
{
  var none: seq<str> := [];
  var empty: str := [];
  assert none + [empty] == [empty];
  var f: seq<str> := [[97]];
  var l: str := [98];
  var rec: seq<str> := f + [l];
  assert rec == [[97], [98]] && |rec| == 2;
  var nothing: seq<seq<str>> := [];
  assert nothing + [rec] == [rec];
  assert EndRecord(nothing, f, l) == CsvOk([rec]);
  var rows: seq<seq<str>> := [[[97]], [[98]], [[97]]];
  assert rows[1..] == [[[98]], [[97]]] && rows[1..][1..] == [[[97]]] && rows[1..][1..][1..] == [];
  var h: seq<str> := [[97], [98]];
  assert h[1..] == [[98]];
}
