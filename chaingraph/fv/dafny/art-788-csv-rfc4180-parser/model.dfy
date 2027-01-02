// Dafny model of compute() for art-788-csv-rfc4180-parser.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MRec = NoRec | ARec(r: seq<seq<int>>)
datatype Detail = NoDetail | Ragged(row: int, expected: int, got: int) | TooCols(row: int, maxc: int, got: int) | TooRows(maxr: int)
datatype Col = Col(index: int, name: MText, nonEmpty: int, empty: int, minLen: int, maxLen: int)
datatype MSum = NoSum | Sum(cols: seq<Col>)
datatype MExp = NoExp | Exp(rows: seq<seq<seq<int>>>)
datatype IFlags = PFlags(bom: bool, lf: bool) | EFlags(sanitize: bool, prefixed: int)
datatype Out = Out(ok: bool, error: MText, detail: Detail, header: MRec, records: seq<seq<seq<int>>>, errors: seq<seq<int>>, summary: MSum, exp: MExp,
  serialized: MText, iflags: IFlags, maxBytes: int, maxRows: int, maxCols: int, bytesUsed: int, rowsUsed: int, colsUsed: int, note: seq<int>)

const OK_NOTE: seq<int> := U("RFC 4180 parse over the inlined _csv bundle: quoted fields, embedded CRLF, doubled quotes, BOM stripped and flagged, declared byte/row/column caps with structured refusals, header map, per-column summary. All values are strings; numeric parsing belongs to downstream money kernels. CSV-injection guard (OWASP formula-prefix rule) applied to export-echoed values when sanitize_export is true.")
function RefNote(e: seq<int>): seq<int> { U("Structured refusal: ") + e + [0x20, 0x2014] + U(" the input is refused whole, never partially parsed.") }

// ---- JavaScript Number(value) for JSON values, kept exact (strings of at most 15 code units; see the notes). ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - '0' as int) }
function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int ensures -1 <= IndexOf(s, c) < |s| decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
// An exponent above 1000 is held at 1001: on at most 15 code units the value is then either 0, or past the largest double, or a positive fraction below 1.
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => (var p0 := DigitsVal(digs); var p := if p0 > 1000 then 1001 else p0; Pow10Pos(p); if !neg && p0 > 1000 && x != 0.0 then PInf else Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real)))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}

// The smallest exact value that Number() rounds to Infinity: 2^1024 - 2^970.
const DOUBLE_OVERFLOW: int := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792

// safeInt: Number(v) when it is a positive integer, else the default.
opaque function SafeInt(v: Opt, d: int): int {
  if v.None? then d
  else match ToNumber(v.v)
    case Fin(r) => if r.Floor as real == r && r > 0.0 && r < DOUBLE_OVERFLOW as real then r.Floor else d
    case _ => d
}
function SafeBool(v: Opt, d: bool): bool { if v.Some? && v.v.JBool? then v.v.b else d }

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key) }
// pp || {}: a missing or falsy pp, and any value that is not an object, has none of the named members.
function Get(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None }

// ---- UTF-8 byte length (unpaired surrogates count 3, as U+FFFD) ----
opaque function Utf8From(s: seq<int>, i: nat, acc: int): int requires i <= |s| decreases |s| - i {
  if i == |s| then acc
  else
    var c := s[i];
    if 0xD800 <= c <= 0xDBFF then
      if i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF then Utf8From(s, i + 2, acc + 4) else Utf8From(s, i + 1, acc + 3)
    else if 0xDC00 <= c <= 0xDFFF then Utf8From(s, i + 1, acc + 3)
    else Utf8From(s, i + 1, acc + (if c < 0x80 then 1 else if c < 0x800 then 2 else if c < 0x10000 then 3 else 4))
}

// ---- RFC 4180 parse, one forward pass with one code unit of lookahead ----
datatype St = St(records: seq<seq<seq<int>>>, fields: seq<seq<int>>, field: seq<int>, inQ: bool, jcq: bool, rowHas: bool, lf: bool)
datatype PRes = POk(recs: seq<seq<seq<int>>>, lf: bool) | PErr(err: seq<int>, detail: Detail, recs: seq<seq<seq<int>>>, lf: bool)
datatype ERes = EOk(recs: seq<seq<seq<int>>>) | EErr(err: seq<int>, detail: Detail)

function EndRecord(records: seq<seq<seq<int>>>, fields: seq<seq<int>>, last: seq<int>, maxRows: int, maxCols: int): ERes {
  var rec := fields + [last];
  if |rec| == 1 && rec[0] == [] then EOk(records)
  else if |records| > 0 && |rec| != |records[0]| then EErr(U("RAGGED_ROW"), Ragged(|records|, |records[0]|, |rec|))
  else if |rec| > maxCols then EErr(U("TOO_MANY_COLUMNS"), TooCols(|records|, maxCols, |rec|))
  else if |records| >= maxRows then EErr(U("TOO_MANY_ROWS"), TooRows(maxRows))
  else EOk(records + [rec])
}

opaque function Loop(b: seq<int>, i: nat, s: St, maxRows: int, maxCols: int): PRes requires i <= |b| decreases |b| - i {
  if i == |b| then
    if s.inQ then PErr(U("QUOTE_NOT_CLOSED"), NoDetail, s.records, s.lf)
    else if s.field != [] || s.fields != [] || s.rowHas then
      match EndRecord(s.records, s.fields, s.field, maxRows, maxCols)
      case EOk(r) => POk(r, s.lf)
      case EErr(e, d) => PErr(e, d, s.records, s.lf)
    else POk(s.records, s.lf)
  else
    var c := b[i];
    if s.inQ then
      if c == 0x22 then
        if i + 1 < |b| && b[i + 1] == 0x22 then Loop(b, i + 2, s.(field := s.field + [0x22]), maxRows, maxCols)
        else Loop(b, i + 1, s.(inQ := false, jcq := true), maxRows, maxCols)
      else Loop(b, i + 1, s.(field := s.field + [c]), maxRows, maxCols)
    else if c == 0x22 then
      if s.field != [] then PErr(U("QUOTE_IN_UNQUOTED_FIELD"), NoDetail, s.records, s.lf)
      else Loop(b, i + 1, s.(inQ := true, rowHas := true, jcq := false), maxRows, maxCols)
    else if c == 0x2C then Loop(b, i + 1, s.(fields := s.fields + [s.field], field := [], jcq := false, rowHas := true), maxRows, maxCols)
    else if c == 0x0D then
      if i + 1 < |b| && b[i + 1] == 0x0A then
        match EndRecord(s.records, s.fields, s.field, maxRows, maxCols)
        case EOk(r) => Loop(b, i + 2, St(r, [], [], false, false, false, s.lf), maxRows, maxCols)
        case EErr(e, d) => PErr(e, d, s.records, s.lf)
      else PErr(U("LONE_CR"), NoDetail, s.records, s.lf)
    else if c == 0x0A then
      match EndRecord(s.records, s.fields, s.field, maxRows, maxCols)
      case EOk(r) => Loop(b, i + 1, St(r, [], [], false, false, false, true), maxRows, maxCols)
      case EErr(e, d) => PErr(e, d, s.records, true)
    else if s.jcq then PErr(U("CHAR_AFTER_QUOTE"), NoDetail, s.records, s.lf)
    else Loop(b, i + 1, s.(field := s.field + [c], rowHas := true), maxRows, maxCols)
}

// ---- column summary, CSV-injection guard, export serialization ----
function Cell(rec: seq<seq<int>>, c: int): seq<int> { if 0 <= c < |rec| then rec[c] else [] }
function Stats(rows: seq<seq<seq<int>>>, c: int, i: nat, ne: int, e: int, mn: int, mx: int): (int, int, int, int) requires i <= |rows| decreases |rows| - i {
  if i == |rows| then (ne, e, if mn == -1 then 0 else mn, mx)
  else
    var v := Cell(rows[i], c);
    if v == [] then Stats(rows, c, i + 1, ne, e + 1, mn, mx)
    else Stats(rows, c, i + 1, ne + 1, e, if mn == -1 || |v| < mn then |v| else mn, if |v| > mx then |v| else mx)
}
function Columns(hdr: MRec, rows: seq<seq<seq<int>>>, width: nat, c: nat): seq<Col> requires c <= width decreases width - c {
  if c == width then []
  else
    var st := Stats(rows, c, 0, 0, 0, -1, 0);
    [Col(c, if hdr.ARec? then AText(Cell(hdr.r, c)) else NoText, st.0, st.1, st.2, st.3)] + Columns(hdr, rows, width, c + 1)
}

predicate Risk(v: seq<int>) { |v| > 0 && (v[0] == 0x3D || v[0] == 0x2B || v[0] == 0x2D || v[0] == 0x40 || v[0] == 0x09 || v[0] == 0x0D) }
function Sanitize(v: seq<int>): seq<int> { if Risk(v) then [0x27] + v else v }
function SanRow(r: seq<seq<int>>): seq<seq<int>> decreases |r| { if |r| == 0 then [] else [Sanitize(r[0])] + SanRow(r[1..]) }
function SanRows(rs: seq<seq<seq<int>>>): seq<seq<seq<int>>> decreases |rs| { if |rs| == 0 then [] else [SanRow(rs[0])] + SanRows(rs[1..]) }
function RiskRow(r: seq<seq<int>>): nat decreases |r| { if |r| == 0 then 0 else (if Risk(r[0]) then 1 else 0) + RiskRow(r[1..]) }
function RiskCount(rs: seq<seq<seq<int>>>): nat decreases |rs| { if |rs| == 0 then 0 else RiskRow(rs[0]) + RiskCount(rs[1..]) }

predicate NeedsQuote(s: seq<int>) { exists k :: 0 <= k < |s| && (s[k] == 0x22 || s[k] == 0x2C || s[k] == 0x0D || s[k] == 0x0A) }
function DoubleQuotes(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else (if s[0] == 0x22 then [0x22, 0x22] else [s[0]]) + DoubleQuotes(s[1..]) }
function SerField(raw: seq<int>): seq<int> {
  var s := Sanitize(raw);
  if Risk(raw) || NeedsQuote(s) then [0x22] + DoubleQuotes(s) + [0x22] else s
}
function SerRow(r: seq<seq<int>>): seq<int> decreases |r| { if |r| == 0 then [] else if |r| == 1 then SerField(r[0]) else SerField(r[0]) + [0x2C] + SerRow(r[1..]) }
function SerRows(rs: seq<seq<seq<int>>>): seq<int> decreases |rs| { if |rs| == 0 then [] else if |rs| == 1 then SerRow(rs[0]) else SerRow(rs[0]) + [0x0D, 0x0A] + SerRows(rs[1..]) }

function Refusal(e: seq<int>, d: Detail, hdr: bool, recs: seq<seq<seq<int>>>, fl: IFlags, mb: int, mr: int, mc: int, bytes: int): Out {
  Out(false, AText(e), d, if hdr && |recs| > 0 then ARec(recs[0]) else NoRec, if hdr then (if |recs| > 0 then recs[1..] else []) else recs, [e], NoSum, NoExp, NoText, fl,
    mb, mr, mc, bytes, |recs|, if |recs| > 0 then |recs[0]| else 0, RefNote(e))
}

opaque function Accepted(hdr: bool, summ: bool, san: bool, recs: seq<seq<seq<int>>>, bom: bool, lf: bool, empty: bool, mb: int, mr: int, mc: int, bytes: int): Out {
  var header := if hdr && |recs| > 0 then ARec(recs[0]) else NoRec;
  var data := if hdr && |recs| > 0 then recs[1..] else recs;
  var width := if header.ARec? then |header.r| else if |data| > 0 then |data[0]| else 0;
  var cols := if header.ARec? then |header.r| else if |recs| > 0 then |recs[0]| else 0;
  var flags0 := (if bom then [U("BOM_STRIPPED")] else []) + (if lf then [U("BARE_LF_TERMINATORS")] else []) + (if empty then [U("EMPTY_INPUT")] else []);
  var count := if san then RiskCount(data) else 0;
  var ex := SanRows(data);
  var flags := flags0 + (if san && count > 0 then [U("CSV_INJECTION_PREFIXED")] else []) + (if !san && RiskCount(data) > 0 then [U("CSV_INJECTION_RISK_UNSANITIZED")] else []);
  Out(true, NoText, NoDetail, header, data, flags, if summ then Sum(Columns(header, data, width, 0)) else NoSum, if san then Exp(ex) else NoExp,
    if san then AText(SerRows(ex) + [0x0D, 0x0A]) else NoText, EFlags(san, count), mb, mr, mc, bytes, |data|, cols, OK_NOTE)
}

opaque function Compute(pp: Opt): Out {
  var hdr := SafeBool(Get(pp, U("header")), true);
  var summ := SafeBool(Get(pp, U("summarize")), true);
  var san := SafeBool(Get(pp, U("sanitize_export")), false);
  var mb := SafeInt(Get(pp, U("max_bytes")), 1000000);
  var mr := SafeInt(Get(pp, U("max_rows")), 10000);
  var mc := SafeInt(Get(pp, U("max_cols")), 512);
  var cv := Get(pp, U("csv_text"));
  if !(cv.Some? && cv.v.JStr?) then Refusal(U("NOT_A_STRING"), NoDetail, hdr, [], PFlags(false, false), mb, mr, mc, 0)
  else
    var t := cv.v.s;
    var bom := |t| > 0 && t[0] == 0xFEFF;
    var body := if bom then t[1..] else t;
    var bytes := Utf8From(body, 0, 0);
    if bytes > mb then Refusal(U("INPUT_TOO_LARGE"), NoDetail, hdr, [], PFlags(bom, false), mb, mr, mc, bytes)
    else if |body| == 0 then Accepted(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0)
    else match Loop(body, 0, St([], [], [], false, false, false, false), mr, mc)
      case POk(recs, lf) => Accepted(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes)
      case PErr(e, d, recs, lf) => Refusal(e, d, hdr, recs, PFlags(bom, lf), mb, mr, mc, bytes)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.ok <==> o.error.NoText?
  ensures !o.ok ==> o.errors == [o.error.t] && o.summary.NoSum? && o.exp.NoExp? && o.serialized.NoText? && o.iflags.PFlags? && o.note == SRefusalNote(o.error.t)
  ensures o.ok ==> o.detail.NoDetail? && o.iflags.EFlags? && o.rowsUsed == |o.records| && o.note == SOkNote()
  ensures o.error == AText(U("NOT_A_STRING")) <==> !SIsText(pp)
  ensures o.bytesUsed == (if SIsText(pp) then SU8(SBody(pp)) else 0)
  ensures o.error == AText(U("INPUT_TOO_LARGE")) <==> o.bytesUsed > o.maxBytes
  ensures SCapOk(SMem(pp, U("max_bytes")), 1000000, o.maxBytes) && SCapOk(SMem(pp, U("max_rows")), 10000, o.maxRows) && SCapOk(SMem(pp, U("max_cols")), 512, o.maxCols)
  ensures o.maxBytes >= 1 && o.maxRows >= 1 && o.maxCols >= 1
  ensures forall k :: 0 <= k < |o.records| ==> |o.records[k]| == o.colsUsed
  ensures (o.header.ARec? ==> |o.header.r| == o.colsUsed) && o.colsUsed <= o.maxCols && (o.colsUsed == 0 <==> o.header.NoRec? && o.records == [])
  ensures |o.records| + (if o.header.ARec? then 1 else 0) <= o.maxRows
  ensures !o.ok ==> o.rowsUsed == |o.records| + (if o.header.ARec? then 1 else 0)
  ensures !SFlag(SMem(pp, U("header")), true) ==> o.header.NoRec?
  ensures SFlag(SMem(pp, U("header")), true) && o.header.NoRec? ==> o.records == []
  ensures o.detail.Ragged? ==> o.error == AText(U("RAGGED_ROW")) && o.detail.expected == o.colsUsed && o.detail.got != o.colsUsed && o.detail.row == o.rowsUsed
  ensures o.detail.TooCols? ==> o.error == AText(U("TOO_MANY_COLUMNS")) && o.detail.maxc == o.maxCols && o.detail.got > o.maxCols && o.detail.row == o.rowsUsed
  ensures o.detail.TooRows? ==> o.error == AText(U("TOO_MANY_ROWS")) && o.detail.maxr == o.maxRows && o.rowsUsed == o.maxRows
  ensures !o.ok && o.detail.NoDetail? ==> o.error in {AText(U("NOT_A_STRING")), AText(U("INPUT_TOO_LARGE")), AText(U("QUOTE_NOT_CLOSED")), AText(U("QUOTE_IN_UNQUOTED_FIELD")), AText(U("LONE_CR")), AText(U("CHAR_AFTER_QUOTE"))}
  ensures o.error == AText(U("QUOTE_NOT_CLOSED")) || o.error == AText(U("QUOTE_IN_UNQUOTED_FIELD")) || o.error == AText(U("CHAR_AFTER_QUOTE")) ==> 0x22 in SBody(pp)
  ensures o.error == AText(U("LONE_CR")) ==> 0x0D in SBody(pp)
  ensures 0x22 !in SBody(pp) ==> (forall k, j :: 0 <= k < |o.records| && 0 <= j < |o.records[k]| ==> SNoSep(o.records[k][j])) && (o.header.ARec? ==> forall j :: 0 <= j < |o.header.r| ==> SNoSep(o.header.r[j]))
  ensures (o.ok && U("BARE_LF_TERMINATORS") in o.errors) || (o.iflags.PFlags? && o.iflags.lf) ==> 0x0A in SBody(pp)
  ensures o.ok ==> (U("BOM_STRIPPED") in o.errors <==> SBomOf(pp)) && (U("EMPTY_INPUT") in o.errors <==> SBody(pp) == [])
  ensures o.iflags.PFlags? ==> (o.iflags.bom <==> SBomOf(pp))
  ensures SIsText(pp) && SBody(pp) != [] && SNoSep(SBody(pp)) && o.bytesUsed <= o.maxBytes ==> o.ok && (if SFlag(SMem(pp, U("header")), true) then o.header == ARec([SBody(pp)]) && o.records == [] else o.records == [[SBody(pp)]])
  ensures o.ok ==> (o.summary.Sum? <==> SFlag(SMem(pp, U("summarize")), true)) && (o.exp.Exp? <==> SFlag(SMem(pp, U("sanitize_export")), false)) && (o.serialized.AText? <==> o.exp.Exp?) && (o.iflags.EFlags? && o.iflags.sanitize <==> o.exp.Exp?)
  ensures o.summary.Sum? ==> |o.summary.cols| == o.colsUsed && forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].index == k && o.summary.cols[k].name == (if o.header.ARec? && k < |o.header.r| then AText(o.header.r[k]) else NoText)
  ensures o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].nonEmpty == SNE(o.records, k) && o.summary.cols[k].nonEmpty + o.summary.cols[k].empty == |o.records|
  ensures o.summary.Sum? ==> forall k, r :: 0 <= k < |o.summary.cols| && r in o.records && k < |r| && r[k] != [] ==> o.summary.cols[k].minLen <= |r[k]| <= o.summary.cols[k].maxLen
  ensures o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty == 0 ==> o.summary.cols[k].minLen == 0 && o.summary.cols[k].maxLen == 0
  ensures o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty > 0 ==> (exists r :: r in o.records && k < |r| && |r[k]| == o.summary.cols[k].maxLen) && (exists r :: r in o.records && k < |r| && r[k] != [] && |r[k]| == o.summary.cols[k].minLen)
  ensures o.exp.Exp? ==> |o.exp.rows| == |o.records| && forall i :: 0 <= i < |o.records| ==> |o.exp.rows[i]| == |o.records[i]| && forall j :: 0 <= j < |o.records[i]| ==> o.exp.rows[i][j] == SSan(o.records[i][j])
  ensures o.ok && o.iflags.EFlags? ==> o.iflags.prefixed == (if o.exp.Exp? then SChanged(o.records, o.exp.rows) else 0) && (U("CSV_INJECTION_PREFIXED") in o.errors <==> o.iflags.prefixed > 0)
  ensures o.ok ==> (U("CSV_INJECTION_RISK_UNSANITIZED") in o.errors <==> o.exp.NoExp? && exists i, j :: 0 <= i < |o.records| && 0 <= j < |o.records[i]| && SRisky(o.records[i][j]))
  ensures o.serialized.AText? && o.exp.Exp? ==> o.serialized.t == SLines(o.exp.rows)
{
  Core1(pp);
  Core2(pp);
  Core3(pp);
  Core4(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.ok <==> o.error.NoText?;
  assert !o.ok ==> o.errors == [o.error.t] && o.summary.NoSum? && o.exp.NoExp? && o.serialized.NoText? && o.iflags.PFlags? && o.note == SRefusalNote(o.error.t);
  assert o.ok ==> o.detail.NoDetail? && o.iflags.EFlags? && o.rowsUsed == |o.records| && o.note == SOkNote();
  assert o.error == AText(U("NOT_A_STRING")) <==> !SIsText(pp);
  assert o.bytesUsed == (if SIsText(pp) then SU8(SBody(pp)) else 0);
  assert o.error == AText(U("INPUT_TOO_LARGE")) <==> o.bytesUsed > o.maxBytes;
  assert SCapOk(SMem(pp, U("max_bytes")), 1000000, o.maxBytes) && SCapOk(SMem(pp, U("max_rows")), 10000, o.maxRows) && SCapOk(SMem(pp, U("max_cols")), 512, o.maxCols);
  assert o.maxBytes >= 1 && o.maxRows >= 1 && o.maxCols >= 1;
  assert forall k :: 0 <= k < |o.records| ==> |o.records[k]| == o.colsUsed;
  assert (o.header.ARec? ==> |o.header.r| == o.colsUsed) && o.colsUsed <= o.maxCols && (o.colsUsed == 0 <==> o.header.NoRec? && o.records == []);
  assert |o.records| + (if o.header.ARec? then 1 else 0) <= o.maxRows;
  assert !o.ok ==> o.rowsUsed == |o.records| + (if o.header.ARec? then 1 else 0);
  assert !SFlag(SMem(pp, U("header")), true) ==> o.header.NoRec?;
  assert SFlag(SMem(pp, U("header")), true) && o.header.NoRec? ==> o.records == [];
  assert o.detail.Ragged? ==> o.error == AText(U("RAGGED_ROW")) && o.detail.expected == o.colsUsed && o.detail.got != o.colsUsed && o.detail.row == o.rowsUsed;
  assert o.detail.TooCols? ==> o.error == AText(U("TOO_MANY_COLUMNS")) && o.detail.maxc == o.maxCols && o.detail.got > o.maxCols && o.detail.row == o.rowsUsed;
  assert o.detail.TooRows? ==> o.error == AText(U("TOO_MANY_ROWS")) && o.detail.maxr == o.maxRows && o.rowsUsed == o.maxRows;
  assert !o.ok && o.detail.NoDetail? ==> o.error in {AText(U("NOT_A_STRING")), AText(U("INPUT_TOO_LARGE")), AText(U("QUOTE_NOT_CLOSED")), AText(U("QUOTE_IN_UNQUOTED_FIELD")), AText(U("LONE_CR")), AText(U("CHAR_AFTER_QUOTE"))};
  assert o.error == AText(U("QUOTE_NOT_CLOSED")) || o.error == AText(U("QUOTE_IN_UNQUOTED_FIELD")) || o.error == AText(U("CHAR_AFTER_QUOTE")) ==> 0x22 in SBody(pp);
  assert o.error == AText(U("LONE_CR")) ==> 0x0D in SBody(pp);
  assert 0x22 !in SBody(pp) ==> (forall k, j :: 0 <= k < |o.records| && 0 <= j < |o.records[k]| ==> SNoSep(o.records[k][j])) && (o.header.ARec? ==> forall j :: 0 <= j < |o.header.r| ==> SNoSep(o.header.r[j]));
  assert (o.ok && U("BARE_LF_TERMINATORS") in o.errors) || (o.iflags.PFlags? && o.iflags.lf) ==> 0x0A in SBody(pp);
  assert o.ok ==> (U("BOM_STRIPPED") in o.errors <==> SBomOf(pp)) && (U("EMPTY_INPUT") in o.errors <==> SBody(pp) == []);
  assert o.iflags.PFlags? ==> (o.iflags.bom <==> SBomOf(pp));
  assert SIsText(pp) && SBody(pp) != [] && SNoSep(SBody(pp)) && o.bytesUsed <= o.maxBytes ==> o.ok && (if SFlag(SMem(pp, U("header")), true) then o.header == ARec([SBody(pp)]) && o.records == [] else o.records == [[SBody(pp)]]);
  assert o.ok ==> (o.summary.Sum? <==> SFlag(SMem(pp, U("summarize")), true)) && (o.exp.Exp? <==> SFlag(SMem(pp, U("sanitize_export")), false)) && (o.serialized.AText? <==> o.exp.Exp?) && (o.iflags.EFlags? && o.iflags.sanitize <==> o.exp.Exp?);
  assert o.summary.Sum? ==> |o.summary.cols| == o.colsUsed && forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].index == k && o.summary.cols[k].name == (if o.header.ARec? && k < |o.header.r| then AText(o.header.r[k]) else NoText);
  assert o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].nonEmpty == SNE(o.records, k) && o.summary.cols[k].nonEmpty + o.summary.cols[k].empty == |o.records|;
  assert o.summary.Sum? ==> forall k, r :: 0 <= k < |o.summary.cols| && r in o.records && k < |r| && r[k] != [] ==> o.summary.cols[k].minLen <= |r[k]| <= o.summary.cols[k].maxLen;
  assert o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty == 0 ==> o.summary.cols[k].minLen == 0 && o.summary.cols[k].maxLen == 0;
  assert o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty > 0 ==> (exists r :: r in o.records && k < |r| && |r[k]| == o.summary.cols[k].maxLen) && (exists r :: r in o.records && k < |r| && r[k] != [] && |r[k]| == o.summary.cols[k].minLen);
  assert o.exp.Exp? ==> |o.exp.rows| == |o.records| && forall i :: 0 <= i < |o.records| ==> |o.exp.rows[i]| == |o.records[i]| && forall j :: 0 <= j < |o.records[i]| ==> o.exp.rows[i][j] == SSan(o.records[i][j]);
  assert o.ok && o.iflags.EFlags? ==> o.iflags.prefixed == (if o.exp.Exp? then SChanged(o.records, o.exp.rows) else 0) && (U("CSV_INJECTION_PREFIXED") in o.errors <==> o.iflags.prefixed > 0);
  assert o.ok ==> (U("CSV_INJECTION_RISK_UNSANITIZED") in o.errors <==> o.exp.NoExp? && exists i, j :: 0 <= i < |o.records| && 0 <= j < |o.records[i]| && SRisky(o.records[i][j]));
  assert o.serialized.AText? && o.exp.Exp? ==> o.serialized.t == SLines(o.exp.rows);
}

// ---- Specification helpers, written independently of the functions above ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1) }
opaque function SMem(pp: Opt, key: seq<int>): Opt { match pp case Some(JObj(ps)) => SFind(ps, key) case _ => None }
opaque predicate SIsText(pp: Opt) { match SMem(pp, U("csv_text")) case Some(JStr(_)) => true case _ => false }
opaque function SText(pp: Opt): seq<int> { match SMem(pp, U("csv_text")) case Some(JStr(t)) => t case _ => [] }
opaque predicate SBomOf(pp: Opt) { SIsText(pp) && |SText(pp)| >= 1 && SText(pp)[0] == 0xFEFF }
opaque function SBody(pp: Opt): seq<int> { var t := SText(pp); if SBomOf(pp) && |t| >= 1 then t[1..] else t }

// UTF-8 length: a high surrogate followed by a low one is 4 bytes; any other surrogate is 3 (U+FFFD).
opaque function SU8(s: seq<int>): int decreases |s| {
  if s == [] then 0
  else if |s| >= 2 && 0xD800 <= s[0] < 0xDC00 && 0xDC00 <= s[1] < 0xE000 then 4 + SU8(s[2..])
  else (if s[0] >= 0x10000 then 4 else if 0xD800 <= s[0] < 0xE000 || s[0] >= 0x800 then 3 else if s[0] >= 0x80 then 2 else 1) + SU8(s[1..])
}

opaque function SFlag(v: Opt, d: bool): bool { match v case Some(JBool(b)) => b case _ => d }

// A cap: absent, null, false or an object keeps the default; true is 1; a JSON number up to 2^53 is used when it is a positive whole number.
opaque predicate SCapOk(v: Opt, d: int, got: int) {
  match v
  case None => got == d
  case Some(JNull) => got == d
  case Some(JBool(b)) => got == (if b then 1 else d)
  case Some(JObj(_)) => got == d
  case Some(JNum(r)) => (r > 0.0 && r == r.Floor as real && r <= 9007199254740992.0 ==> got == r.Floor) && (r <= 0.0 || r != r.Floor as real ==> got == d)
  case _ => true
}

opaque predicate SNoSep(v: seq<int>) { forall k :: 0 <= k < |v| ==> v[k] != 0x22 && v[k] != 0x2C && v[k] != 0x0D && v[k] != 0x0A }

opaque function SRefusalNote(e: seq<int>): seq<int> { U("Structured refusal: ") + e + U(" ") + [0x2014] + U(" the input is refused whole, never partially parsed.") }
opaque function SOkNote(): seq<int> { U("RFC 4180 parse over the inlined _csv bundle: quoted fields, embedded CRLF, doubled quotes, BOM stripped and flagged, declared byte/row/column caps with structured refusals, header map, per-column summary. All values are strings; numeric parsing belongs to downstream money kernels. CSV-injection guard (OWASP formula-prefix rule) applied to export-echoed values when sanitize_export is true.") }

// Number of rows whose k-th value is not empty, counted from the last row back.
opaque function SNE(rows: seq<seq<seq<int>>>, k: int): int decreases |rows| {
  if rows == [] then 0 else SNE(rows[..|rows| - 1], k) + (if 0 <= k < |rows[|rows| - 1]| && rows[|rows| - 1][k] != [] then 1 else 0)
}

// OWASP formula prefix: a value starting with = + - @ TAB or CR.
opaque predicate SRisky(v: seq<int>) { |v| >= 1 && v[0] in {0x3D, 0x2B, 0x2D, 0x40, 0x09, 0x0D} }
opaque function SSan(v: seq<int>): seq<int> { if SRisky(v) then [0x27] + v else v }

// Number of positions where two tables differ.
opaque function SChanged(a: seq<seq<seq<int>>>, b: seq<seq<seq<int>>>): int decreases |a| {
  if a == [] || b == [] then 0 else SChangedRow(a[0], b[0]) + SChanged(a[1..], b[1..])
}
opaque function SChangedRow(a: seq<seq<int>>, b: seq<seq<int>>): int decreases |a| {
  if a == [] || b == [] then 0 else (if a[0] != b[0] then 1 else 0) + SChangedRow(a[1..], b[1..])
}

// RFC 4180 writing of values that need no formula prefix: quote a value holding a quote, comma, CR or LF, doubling its quotes.
opaque function SDQ(v: seq<int>): seq<int> decreases |v| { if v == [] then [] else (if v[0] == 0x22 then [0x22, 0x22] else [v[0]]) + SDQ(v[1..]) }
opaque function SFieldT(v: seq<int>): seq<int> { if SNoSep(v) then v else [0x22] + SDQ(v) + [0x22] }
opaque function SRowT(r: seq<seq<int>>): seq<int> decreases |r| { if r == [] then [] else if |r| == 1 then SFieldT(r[0]) else SFieldT(r[0]) + [0x2C] + SRowT(r[1..]) }
opaque function SJoin(rs: seq<seq<seq<int>>>): seq<int> decreases |rs| { if rs == [] then [] else if |rs| == 1 then SRowT(rs[0]) else SRowT(rs[0]) + [0x0D, 0x0A] + SJoin(rs[1..]) }
opaque function SLines(rs: seq<seq<seq<int>>>): seq<int> { SJoin(rs) + [0x0D, 0x0A] }

// ---- Lemmas tying the model's functions to the specification helpers ----

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>) ensures Lookup(ps, key) == SFind(ps, key) decreases |ps| { reveal SFind(); if ps != [] { FindSame(ps[1..], key); } }
lemma MemSame(pp: Opt, key: seq<int>) ensures Get(pp, key) == SMem(pp, key) { reveal SMem(); if pp.Some? && pp.v.JObj? { FindSame(pp.v.o, key); } }

lemma U8Same(s: seq<int>, i: nat, acc: int) requires i <= |s| ensures Utf8From(s, i, acc) == acc + SU8(s[i..]) decreases |s| - i {
  reveal SU8(), Utf8From();
  if i < |s| {
    var t := s[i..];
    assert t[0] == s[i] && t[1..] == s[i + 1..];
    if i + 1 < |s| { assert t[1] == s[i + 1] && t[2..] == s[i + 2..]; }
    if 0xD800 <= s[i] <= 0xDBFF && i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF { U8Same(s, i + 2, acc + 4); }
    else if 0xD800 <= s[i] <= 0xDFFF { U8Same(s, i + 1, acc + 3); }
    else { U8Same(s, i + 1, acc + (if s[i] < 0x80 then 1 else if s[i] < 0x800 then 2 else if s[i] < 0x10000 then 3 else 4)); }
  }
}

lemma CapFacts(v: Opt, d: int) requires d >= 1 ensures SafeInt(v, d) >= 1 && SCapOk(v, d, SafeInt(v, d)) {
  reveal SCapOk(), SafeInt();
  if v.Some? && v.v.JNum? { var r := v.v.r; if r > 0.0 && r == r.Floor as real { assert r.Floor >= 1; } }
  if v.Some? && v.v.JBool? { assert (1.0).Floor == 1; }
}

lemma ErrDistinct()
  ensures U("RAGGED_ROW") != U("LONE_CR") && U("TOO_MANY_COLUMNS") != U("LONE_CR") && U("TOO_MANY_ROWS") != U("LONE_CR")
  ensures U("RAGGED_ROW") != U("QUOTE_NOT_CLOSED") && U("RAGGED_ROW") != U("QUOTE_IN_UNQUOTED_FIELD") && U("RAGGED_ROW") != U("CHAR_AFTER_QUOTE")
  ensures U("TOO_MANY_COLUMNS") != U("QUOTE_NOT_CLOSED") && U("TOO_MANY_COLUMNS") != U("QUOTE_IN_UNQUOTED_FIELD") && U("TOO_MANY_COLUMNS") != U("CHAR_AFTER_QUOTE")
  ensures U("TOO_MANY_ROWS") != U("QUOTE_NOT_CLOSED") && U("TOO_MANY_ROWS") != U("QUOTE_IN_UNQUOTED_FIELD") && U("TOO_MANY_ROWS") != U("CHAR_AFTER_QUOTE")
  ensures U("LONE_CR") != U("QUOTE_NOT_CLOSED") && U("LONE_CR") != U("QUOTE_IN_UNQUOTED_FIELD") && U("LONE_CR") != U("CHAR_AFTER_QUOTE")
  ensures U("NOT_A_STRING") != U("INPUT_TOO_LARGE") && U("RAGGED_ROW") != U("TOO_MANY_COLUMNS") && U("RAGGED_ROW") != U("TOO_MANY_ROWS") && U("TOO_MANY_COLUMNS") != U("TOO_MANY_ROWS")
  ensures U("QUOTE_NOT_CLOSED") != U("NOT_A_STRING") && U("QUOTE_NOT_CLOSED") != U("INPUT_TOO_LARGE")
  ensures U("QUOTE_IN_UNQUOTED_FIELD") != U("NOT_A_STRING") && U("QUOTE_IN_UNQUOTED_FIELD") != U("INPUT_TOO_LARGE")
  ensures U("CHAR_AFTER_QUOTE") != U("NOT_A_STRING") && U("CHAR_AFTER_QUOTE") != U("INPUT_TOO_LARGE")
  ensures U("LONE_CR") != U("NOT_A_STRING") && U("LONE_CR") != U("INPUT_TOO_LARGE")
  ensures U("RAGGED_ROW") != U("NOT_A_STRING") && U("RAGGED_ROW") != U("INPUT_TOO_LARGE")
  ensures U("TOO_MANY_COLUMNS") != U("NOT_A_STRING") && U("TOO_MANY_COLUMNS") != U("INPUT_TOO_LARGE")
  ensures U("TOO_MANY_ROWS") != U("NOT_A_STRING") && U("TOO_MANY_ROWS") != U("INPUT_TOO_LARGE")
{
  assert U("RAGGED_ROW")[0] == 'R' as int && U("LONE_CR")[0] == 'L' as int && U("TOO_MANY_COLUMNS")[0] == 'T' as int && U("TOO_MANY_ROWS")[0] == 'T' as int;
  assert U("QUOTE_NOT_CLOSED")[0] == 'Q' as int && U("QUOTE_IN_UNQUOTED_FIELD")[0] == 'Q' as int && U("CHAR_AFTER_QUOTE")[0] == 'C' as int;
  assert U("NOT_A_STRING")[0] == 'N' as int && U("INPUT_TOO_LARGE")[0] == 'I' as int;
  assert |U("TOO_MANY_COLUMNS")| == 16 && |U("TOO_MANY_ROWS")| == 13;
}

lemma FlagDistinct()
  ensures U("BOM_STRIPPED") != U("BARE_LF_TERMINATORS") && U("BOM_STRIPPED") != U("EMPTY_INPUT") && U("BARE_LF_TERMINATORS") != U("EMPTY_INPUT")
  ensures U("BOM_STRIPPED") != U("CSV_INJECTION_PREFIXED") && U("BOM_STRIPPED") != U("CSV_INJECTION_RISK_UNSANITIZED")
  ensures U("BARE_LF_TERMINATORS") != U("CSV_INJECTION_PREFIXED") && U("BARE_LF_TERMINATORS") != U("CSV_INJECTION_RISK_UNSANITIZED")
  ensures U("EMPTY_INPUT") != U("CSV_INJECTION_PREFIXED") && U("EMPTY_INPUT") != U("CSV_INJECTION_RISK_UNSANITIZED")
  ensures U("CSV_INJECTION_PREFIXED") != U("CSV_INJECTION_RISK_UNSANITIZED")
{
  assert U("BOM_STRIPPED")[1] == 'O' as int && U("BARE_LF_TERMINATORS")[1] == 'A' as int && U("EMPTY_INPUT")[0] == 'E' as int && U("BOM_STRIPPED")[0] == 'B' as int;
  assert U("CSV_INJECTION_PREFIXED")[0] == 'C' as int && U("CSV_INJECTION_RISK_UNSANITIZED")[0] == 'C' as int;
  assert U("CSV_INJECTION_PREFIXED")[14] == 'P' as int && U("CSV_INJECTION_RISK_UNSANITIZED")[14] == 'R' as int;
}

predicate RecsOk(rs: seq<seq<seq<int>>>, mr: int, mc: int) {
  |rs| <= mr && (forall k :: 0 <= k < |rs| ==> |rs[k]| == |rs[0]| && |rs[k]| >= 1) && (|rs| > 0 ==> |rs[0]| <= mc)
}
predicate CleanRow(r: seq<seq<int>>) { forall j :: 0 <= j < |r| ==> SNoSep(r[j]) }
predicate CleanRecs(rs: seq<seq<seq<int>>>) { forall k :: 0 <= k < |rs| ==> CleanRow(rs[k]) }
predicate DetOk(e: seq<int>, d: Detail, recs: seq<seq<seq<int>>>, mr: int, mc: int) {
  match d
  case NoDetail => e == U("QUOTE_NOT_CLOSED") || e == U("QUOTE_IN_UNQUOTED_FIELD") || e == U("CHAR_AFTER_QUOTE") || e == U("LONE_CR")
  case Ragged(row, ex, got) => e == U("RAGGED_ROW") && |recs| > 0 && row == |recs| && ex == |recs[0]| && got != ex
  case TooCols(row, maxc, got) => e == U("TOO_MANY_COLUMNS") && row == |recs| && maxc == mc && got > mc
  case TooRows(maxr) => e == U("TOO_MANY_ROWS") && maxr == mr && |recs| == mr
}

lemma EndFacts(records: seq<seq<seq<int>>>, fields: seq<seq<int>>, last: seq<int>, mr: int, mc: int)
  requires RecsOk(records, mr, mc)
  ensures var r := EndRecord(records, fields, last, mr, mc); r.EOk? ==> RecsOk(r.recs, mr, mc) && (r.recs == records || r.recs == records + [fields + [last]])
  ensures var r := EndRecord(records, fields, last, mr, mc); r.EErr? ==> r.detail != NoDetail && DetOk(r.err, r.detail, records, mr, mc)
{ }

lemma LoopFacts(b: seq<int>, i: nat, s: St, mr: int, mc: int)
  requires i <= |b| && RecsOk(s.records, mr, mc)
  requires s.lf ==> 0x0A in b
  requires s.inQ || s.jcq ==> 0x22 in b
  requires 0x22 !in b ==> CleanRecs(s.records) && CleanRow(s.fields) && SNoSep(s.field)
  ensures var r := Loop(b, i, s, mr, mc); RecsOk(r.recs, mr, mc) && (r.lf ==> 0x0A in b) && (0x22 !in b ==> CleanRecs(r.recs))
  ensures var r := Loop(b, i, s, mr, mc); r.PErr? ==> DetOk(r.err, r.detail, r.recs, mr, mc) && (r.detail.NoDetail? && r.err == U("LONE_CR") ==> 0x0D in b) && (r.detail.NoDetail? && r.err != U("LONE_CR") ==> 0x22 in b)
  decreases |b| - i
{
  reveal SNoSep(), Loop();
  ErrDistinct();
  if i == |b| {
    if !s.inQ && (s.field != [] || s.fields != [] || s.rowHas) { EndFacts(s.records, s.fields, s.field, mr, mc); }
  } else {
    var c := b[i];
    assert c in b;
    if s.inQ {
      if c == 0x22 {
        if i + 1 < |b| && b[i + 1] == 0x22 { LoopFacts(b, i + 2, s.(field := s.field + [0x22]), mr, mc); } else { LoopFacts(b, i + 1, s.(inQ := false, jcq := true), mr, mc); }
      } else { LoopFacts(b, i + 1, s.(field := s.field + [c]), mr, mc); }
    } else if c == 0x22 {
      if s.field == [] { LoopFacts(b, i + 1, s.(inQ := true, rowHas := true, jcq := false), mr, mc); }
    } else if c == 0x2C {
      LoopFacts(b, i + 1, s.(fields := s.fields + [s.field], field := [], jcq := false, rowHas := true), mr, mc);
    } else if c == 0x0D {
      if i + 1 < |b| && b[i + 1] == 0x0A {
        EndFacts(s.records, s.fields, s.field, mr, mc);
        var e := EndRecord(s.records, s.fields, s.field, mr, mc);
        if e.EOk? { LoopFacts(b, i + 2, St(e.recs, [], [], false, false, false, s.lf), mr, mc); }
      }
    } else if c == 0x0A {
      EndFacts(s.records, s.fields, s.field, mr, mc);
      var e := EndRecord(s.records, s.fields, s.field, mr, mc);
      if e.EOk? { LoopFacts(b, i + 1, St(e.recs, [], [], false, false, false, true), mr, mc); }
    } else if !s.jcq {
      LoopFacts(b, i + 1, s.(field := s.field + [c], rowHas := true), mr, mc);
    }
  }
}

lemma PlainLoop(b: seq<int>, i: nat, mr: int, mc: int)
  requires 0 < |b| && i <= |b| && SNoSep(b) && mr >= 1 && mc >= 1
  ensures Loop(b, i, St([], [], b[..i], false, false, i > 0, false), mr, mc) == POk([[b]], false)
  decreases |b| - i
{
  reveal SNoSep(), Loop();
  if i == |b| { assert b[..i] == b; assert [] + [b] == [b]; assert EndRecord([], [], b, mr, mc) == EOk([[b]]); } else { assert b[..i] + [b[i]] == b[..i + 1]; PlainLoop(b, i + 1, mr, mc); }
}

lemma StatsInv(rows: seq<seq<seq<int>>>, c: nat, i: nat, ne: int, e: int, mn: int, mx: int)
  requires i <= |rows| && ne == SNE(rows[..i], c) && ne + e == i && ne >= 0 && e >= 0
  requires ne == 0 ==> mn == -1 && mx == 0 && forall j :: 0 <= j < i ==> Cell(rows[j], c) == []
  requires forall j :: 0 <= j < i && Cell(rows[j], c) != [] ==> mn <= |Cell(rows[j], c)| <= mx
  requires ne > 0 ==> (exists j :: 0 <= j < i && Cell(rows[j], c) != [] && |Cell(rows[j], c)| == mn) && (exists j :: 0 <= j < i && Cell(rows[j], c) != [] && |Cell(rows[j], c)| == mx)
  ensures var st := Stats(rows, c, i, ne, e, mn, mx); st.0 == SNE(rows, c) && st.0 + st.1 == |rows| && (st.0 == 0 ==> st.2 == 0 && st.3 == 0)
  ensures var st := Stats(rows, c, i, ne, e, mn, mx); forall j :: 0 <= j < |rows| && Cell(rows[j], c) != [] ==> st.2 <= |Cell(rows[j], c)| <= st.3
  ensures var st := Stats(rows, c, i, ne, e, mn, mx); st.0 > 0 ==> (exists j :: 0 <= j < |rows| && Cell(rows[j], c) != [] && |Cell(rows[j], c)| == st.2) && (exists j :: 0 <= j < |rows| && Cell(rows[j], c) != [] && |Cell(rows[j], c)| == st.3)
  decreases |rows| - i
{
  if i == |rows| { assert rows[..i] == rows; }
  else {
    reveal SNE();
    assert rows[..i + 1][..i] == rows[..i] && rows[..i + 1][i] == rows[i];
    assert SNE(rows[..i + 1], c) == SNE(rows[..i], c) + (if Cell(rows[i], c) != [] then 1 else 0);
    var v := Cell(rows[i], c);
    if v == [] { StatsInv(rows, c, i + 1, ne, e + 1, mn, mx); }
    else {
      var mn2 := if mn == -1 || |v| < mn then |v| else mn;
      var mx2 := if |v| > mx then |v| else mx;
      if ne > 0 {
        var j1 :| 0 <= j1 < i && Cell(rows[j1], c) != [] && |Cell(rows[j1], c)| == mn;
        var j2 :| 0 <= j2 < i && Cell(rows[j2], c) != [] && |Cell(rows[j2], c)| == mx;
        assert mn >= 1;
        var w1 := if mn2 == |v| then i else j1;
        var w2 := if mx2 == |v| then i else j2;
        assert 0 <= w1 < i + 1 && Cell(rows[w1], c) != [] && |Cell(rows[w1], c)| == mn2;
        assert 0 <= w2 < i + 1 && Cell(rows[w2], c) != [] && |Cell(rows[w2], c)| == mx2;
      } else {
        assert mn2 == |v| && mx2 == |v|;
        assert Cell(rows[i], c) != [] && |Cell(rows[i], c)| == mn2;
      }
      StatsInv(rows, c, i + 1, ne + 1, e, mn2, mx2);
    }
  }
}

lemma ColsFrom(h: MRec, rows: seq<seq<seq<int>>>, w: nat, c: nat)
  requires c <= w && (h.ARec? ==> |h.r| == w)
  ensures |Columns(h, rows, w, c)| == w - c
  ensures forall k :: c <= k < w ==> Columns(h, rows, w, c)[k - c] == (var st := Stats(rows, k, 0, 0, 0, -1, 0); Col(k, if h.ARec? then AText(h.r[k]) else NoText, st.0, st.1, st.2, st.3))
  decreases w - c
{ if c < w { ColsFrom(h, rows, w, c + 1); } }

lemma ColsFacts(h: MRec, rows: seq<seq<seq<int>>>, w: nat)
  requires (h.ARec? ==> |h.r| == w) && (forall k :: 0 <= k < |rows| ==> |rows[k]| == w)
  ensures var cs := Columns(h, rows, w, 0); |cs| == w && forall k :: 0 <= k < |cs| ==> cs[k].index == k && cs[k].name == (if h.ARec? then AText(h.r[k]) else NoText)
  ensures var cs := Columns(h, rows, w, 0); forall k :: 0 <= k < |cs| ==> cs[k].nonEmpty == SNE(rows, k) && cs[k].nonEmpty + cs[k].empty == |rows|
  ensures var cs := Columns(h, rows, w, 0); forall k, r :: 0 <= k < |cs| && r in rows && k < |r| && r[k] != [] ==> cs[k].minLen <= |r[k]| <= cs[k].maxLen
  ensures var cs := Columns(h, rows, w, 0); forall k :: 0 <= k < |cs| && cs[k].nonEmpty == 0 ==> cs[k].minLen == 0 && cs[k].maxLen == 0
  ensures var cs := Columns(h, rows, w, 0); forall k :: 0 <= k < |cs| && cs[k].nonEmpty > 0 ==> (exists r :: r in rows && k < |r| && |r[k]| == cs[k].maxLen) && (exists r :: r in rows && k < |r| && r[k] != [] && |r[k]| == cs[k].minLen)
{
  ColsFrom(h, rows, w, 0);
  var cs := Columns(h, rows, w, 0);
  forall k | 0 <= k < w
    ensures cs[k].index == k && cs[k].name == (if h.ARec? then AText(h.r[k]) else NoText)
    ensures cs[k].nonEmpty == SNE(rows, k) && cs[k].nonEmpty + cs[k].empty == |rows| && (cs[k].nonEmpty == 0 ==> cs[k].minLen == 0 && cs[k].maxLen == 0)
    ensures forall r :: r in rows && k < |r| && r[k] != [] ==> cs[k].minLen <= |r[k]| <= cs[k].maxLen
    ensures cs[k].nonEmpty > 0 ==> (exists r :: r in rows && k < |r| && |r[k]| == cs[k].maxLen) && (exists r :: r in rows && k < |r| && r[k] != [] && |r[k]| == cs[k].minLen)
  {
    assert cs[k - 0] == cs[k];
    reveal SNE();
    assert rows[..0] == [];
    StatsInv(rows, k, 0, 0, 0, -1, 0);
    assert cs[k - 0] == cs[k];
    forall r | r in rows && k < |r| && r[k] != [] ensures cs[k].minLen <= |r[k]| <= cs[k].maxLen { var j :| 0 <= j < |rows| && rows[j] == r; assert Cell(rows[j], k) == r[k]; }
    if cs[k].nonEmpty > 0 {
      var j1 :| 0 <= j1 < |rows| && Cell(rows[j1], k) != [] && |Cell(rows[j1], k)| == cs[k].maxLen;
      var j2 :| 0 <= j2 < |rows| && Cell(rows[j2], k) != [] && |Cell(rows[j2], k)| == cs[k].minLen;
      assert rows[j1] in rows && rows[j2] in rows;
    }
  }
}

lemma RiskSame(v: seq<int>) ensures Risk(v) == SRisky(v) && Sanitize(v) == SSan(v) && !Risk(Sanitize(v)) && (Sanitize(v) != v <==> Risk(v)) { reveal SRisky(), SSan(); if Risk(v) { assert |[0x27] + v| != |v|; } }

lemma SanRowFacts(r: seq<seq<int>>) ensures |SanRow(r)| == |r| && forall j :: 0 <= j < |r| ==> SanRow(r)[j] == Sanitize(r[j]) decreases |r| { if r != [] { SanRowFacts(r[1..]); } }
lemma SanFacts(rs: seq<seq<seq<int>>>) ensures |SanRows(rs)| == |rs| && forall i :: 0 <= i < |rs| ==> SanRows(rs)[i] == SanRow(rs[i]) decreases |rs| { if rs != [] { SanFacts(rs[1..]); } }

lemma CountRow(r: seq<seq<int>>) ensures RiskRow(r) == SChangedRow(r, SanRow(r)) && (RiskRow(r) > 0 <==> exists j :: 0 <= j < |r| && SRisky(r[j])) decreases |r| {
  reveal SChangedRow();
  if r != [] { CountRow(r[1..]); RiskSame(r[0]); forall j | 1 <= j < |r| ensures r[1..][j - 1] == r[j] { } if RiskRow(r[1..]) > 0 { var j :| 0 <= j < |r[1..]| && SRisky(r[1..][j]); assert SRisky(r[j + 1]); } }
}
lemma CountAll(rs: seq<seq<seq<int>>>) ensures RiskCount(rs) == SChanged(rs, SanRows(rs)) && (RiskCount(rs) > 0 <==> exists i, j :: 0 <= i < |rs| && 0 <= j < |rs[i]| && SRisky(rs[i][j])) decreases |rs| {
  reveal SChanged();
  if rs != [] {
    CountAll(rs[1..]); CountRow(rs[0]);
    if RiskCount(rs[1..]) > 0 { var i, j :| 0 <= i < |rs[1..]| && 0 <= j < |rs[1..][i]| && SRisky(rs[1..][i][j]); assert SRisky(rs[i + 1][j]); }
    if RiskRow(rs[0]) > 0 { var j :| 0 <= j < |rs[0]| && SRisky(rs[0][j]); }
    if exists i, j :: 0 <= i < |rs| && 0 <= j < |rs[i]| && SRisky(rs[i][j]) {
      var i, j :| 0 <= i < |rs| && 0 <= j < |rs[i]| && SRisky(rs[i][j]);
      if i > 0 { assert rs[1..][i - 1] == rs[i]; }
    }
  }
}

lemma DQSame(v: seq<int>) ensures DoubleQuotes(v) == SDQ(v) decreases |v| { reveal SDQ(); if v != [] { DQSame(v[1..]); } }
lemma FieldSame(v: seq<int>) requires !Risk(v) ensures SerField(v) == SFieldT(v) {
  reveal SFieldT(), SNoSep(); DQSame(v);
  assert NeedsQuote(v) <==> !SNoSep(v);
}
lemma RowSame(r: seq<seq<int>>) requires forall j :: 0 <= j < |r| ==> !Risk(r[j]) ensures SerRow(r) == SRowT(r) decreases |r| {
  reveal SRowT();
  if r != [] { FieldSame(r[0]); RowSame(r[1..]); }
}
lemma RowsSame(rs: seq<seq<seq<int>>>) requires forall i, j :: 0 <= i < |rs| && 0 <= j < |rs[i]| ==> !Risk(rs[i][j]) ensures SerRows(rs) == SJoin(rs) decreases |rs| {
  reveal SJoin();
  if rs != [] { RowSame(rs[0]); RowsSame(rs[1..]); }
}
lemma SerFacts(rs: seq<seq<seq<int>>>) ensures SerRows(SanRows(rs)) + [0x0D, 0x0A] == SLines(SanRows(rs)) {
  reveal SLines();
  SanFacts(rs);
  var ex := SanRows(rs);
  forall i, j | 0 <= i < |ex| && 0 <= j < |ex[i]| ensures !Risk(ex[i][j]) { SanRowFacts(rs[i]); RiskSame(rs[i][j]); }
  RowsSame(ex);
}

lemma Core1(pp: Opt)
  ensures var o := Compute(pp); o.ok <==> o.error.NoText?
  ensures var o := Compute(pp); !o.ok ==> o.errors == [o.error.t] && o.summary.NoSum? && o.exp.NoExp? && o.serialized.NoText? && o.iflags.PFlags? && o.note == SRefusalNote(o.error.t)
  ensures var o := Compute(pp); o.ok ==> o.detail.NoDetail? && o.iflags.EFlags? && o.rowsUsed == |o.records| && o.note == SOkNote()
  ensures var o := Compute(pp); o.error == AText(U("NOT_A_STRING")) <==> !SIsText(pp)
  ensures var o := Compute(pp); o.bytesUsed == (if SIsText(pp) then SU8(SBody(pp)) else 0)
  ensures var o := Compute(pp); o.error == AText(U("INPUT_TOO_LARGE")) <==> o.bytesUsed > o.maxBytes
  ensures var o := Compute(pp); SCapOk(SMem(pp, U("max_bytes")), 1000000, o.maxBytes) && SCapOk(SMem(pp, U("max_rows")), 10000, o.maxRows) && SCapOk(SMem(pp, U("max_cols")), 512, o.maxCols)
  ensures var o := Compute(pp); o.maxBytes >= 1 && o.maxRows >= 1 && o.maxCols >= 1
{
  reveal Compute();
  reveal SIsText(), SText(), SBomOf(), SBody(), SFlag(), SRefusalNote(), SOkNote(), SSan();
  MemSame(pp, U("header")); MemSame(pp, U("summarize")); MemSame(pp, U("sanitize_export")); MemSame(pp, U("csv_text"));
  MemSame(pp, U("max_bytes")); MemSame(pp, U("max_rows")); MemSame(pp, U("max_cols"));
  var hdr := SafeBool(Get(pp, U("header")), true);
  var summ := SafeBool(Get(pp, U("summarize")), true);
  var san := SafeBool(Get(pp, U("sanitize_export")), false);
  var mb := SafeInt(Get(pp, U("max_bytes")), 1000000);
  var mr := SafeInt(Get(pp, U("max_rows")), 10000);
  var mc := SafeInt(Get(pp, U("max_cols")), 512);
  CapFacts(Get(pp, U("max_bytes")), 1000000); CapFacts(Get(pp, U("max_rows")), 10000); CapFacts(Get(pp, U("max_cols")), 512);
  ErrDistinct(); FlagDistinct();
  assert U(" ") + [0x2014] == [0x20, 0x2014];
  var cv := Get(pp, U("csv_text"));
  if cv.Some? && cv.v.JStr? {
    var t := cv.v.s;
    var bom := |t| > 0 && t[0] == 0xFEFF;
    var body := if bom then t[1..] else t;
    assert body == SBody(pp) && bom == SBomOf(pp);
    U8Same(body, 0, 0); assert body[0..] == body;
    var bytes := Utf8From(body, 0, 0);
    if bytes > mb {
    } else if |body| == 0 {
      reveal SU8();
      AccFacts(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsB(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsC(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0);
    } else {
      var init := St([], [], [], false, false, false, false);
      reveal SNoSep();
      LoopFacts(body, 0, init, mr, mc);
      if SNoSep(body) { PlainLoop(body, 0, mr, mc); assert body[..0] == []; }
      match Loop(body, 0, init, mr, mc)
      case POk(recs, lf) => AccFacts(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsB(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsC(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes);
      case PErr(e, d, recs, lf) => RefFacts(e, d, hdr, recs, PFlags(bom, lf), mb, mr, mc, bytes);
    }
  }
}

lemma Core2(pp: Opt)
  ensures var o := Compute(pp); o.ok <==> o.error.NoText?
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.records| ==> |o.records[k]| == o.colsUsed
  ensures var o := Compute(pp); (o.header.ARec? ==> |o.header.r| == o.colsUsed) && o.colsUsed <= o.maxCols && (o.colsUsed == 0 <==> o.header.NoRec? && o.records == [])
  ensures var o := Compute(pp); |o.records| + (if o.header.ARec? then 1 else 0) <= o.maxRows
  ensures var o := Compute(pp); !o.ok ==> o.rowsUsed == |o.records| + (if o.header.ARec? then 1 else 0)
  ensures var o := Compute(pp); !SFlag(SMem(pp, U("header")), true) ==> o.header.NoRec?
  ensures var o := Compute(pp); SFlag(SMem(pp, U("header")), true) && o.header.NoRec? ==> o.records == []
  ensures var o := Compute(pp); o.detail.Ragged? ==> o.error == AText(U("RAGGED_ROW")) && o.detail.expected == o.colsUsed && o.detail.got != o.colsUsed && o.detail.row == o.rowsUsed
  ensures var o := Compute(pp); o.detail.TooCols? ==> o.error == AText(U("TOO_MANY_COLUMNS")) && o.detail.maxc == o.maxCols && o.detail.got > o.maxCols && o.detail.row == o.rowsUsed
  ensures var o := Compute(pp); o.detail.TooRows? ==> o.error == AText(U("TOO_MANY_ROWS")) && o.detail.maxr == o.maxRows && o.rowsUsed == o.maxRows
  ensures var o := Compute(pp); !o.ok && o.detail.NoDetail? ==> o.error in {AText(U("NOT_A_STRING")), AText(U("INPUT_TOO_LARGE")), AText(U("QUOTE_NOT_CLOSED")), AText(U("QUOTE_IN_UNQUOTED_FIELD")), AText(U("LONE_CR")), AText(U("CHAR_AFTER_QUOTE"))}
{
  reveal Compute();
  reveal SIsText(), SText(), SBomOf(), SBody(), SFlag(), SRefusalNote(), SOkNote(), SSan();
  MemSame(pp, U("header")); MemSame(pp, U("summarize")); MemSame(pp, U("sanitize_export")); MemSame(pp, U("csv_text"));
  MemSame(pp, U("max_bytes")); MemSame(pp, U("max_rows")); MemSame(pp, U("max_cols"));
  var hdr := SafeBool(Get(pp, U("header")), true);
  var summ := SafeBool(Get(pp, U("summarize")), true);
  var san := SafeBool(Get(pp, U("sanitize_export")), false);
  var mb := SafeInt(Get(pp, U("max_bytes")), 1000000);
  var mr := SafeInt(Get(pp, U("max_rows")), 10000);
  var mc := SafeInt(Get(pp, U("max_cols")), 512);
  CapFacts(Get(pp, U("max_bytes")), 1000000); CapFacts(Get(pp, U("max_rows")), 10000); CapFacts(Get(pp, U("max_cols")), 512);
  ErrDistinct(); FlagDistinct();
  assert U(" ") + [0x2014] == [0x20, 0x2014];
  var cv := Get(pp, U("csv_text"));
  if cv.Some? && cv.v.JStr? {
    var t := cv.v.s;
    var bom := |t| > 0 && t[0] == 0xFEFF;
    var body := if bom then t[1..] else t;
    assert body == SBody(pp) && bom == SBomOf(pp);
    U8Same(body, 0, 0); assert body[0..] == body;
    var bytes := Utf8From(body, 0, 0);
    if bytes > mb {
    } else if |body| == 0 {
      reveal SU8();
      AccFacts(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsB(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsC(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0);
    } else {
      var init := St([], [], [], false, false, false, false);
      reveal SNoSep();
      LoopFacts(body, 0, init, mr, mc);
      if SNoSep(body) { PlainLoop(body, 0, mr, mc); assert body[..0] == []; }
      match Loop(body, 0, init, mr, mc)
      case POk(recs, lf) => AccFacts(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsB(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsC(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes);
      case PErr(e, d, recs, lf) => RefFacts(e, d, hdr, recs, PFlags(bom, lf), mb, mr, mc, bytes);
    }
  }
}

lemma Core3(pp: Opt)
  ensures var o := Compute(pp); o.ok <==> o.error.NoText?
  ensures var o := Compute(pp); o.error == AText(U("QUOTE_NOT_CLOSED")) || o.error == AText(U("QUOTE_IN_UNQUOTED_FIELD")) || o.error == AText(U("CHAR_AFTER_QUOTE")) ==> 0x22 in SBody(pp)
  ensures var o := Compute(pp); o.error == AText(U("LONE_CR")) ==> 0x0D in SBody(pp)
  ensures var o := Compute(pp); 0x22 !in SBody(pp) ==> (forall k, j :: 0 <= k < |o.records| && 0 <= j < |o.records[k]| ==> SNoSep(o.records[k][j])) && (o.header.ARec? ==> forall j :: 0 <= j < |o.header.r| ==> SNoSep(o.header.r[j]))
  ensures var o := Compute(pp); (o.ok && U("BARE_LF_TERMINATORS") in o.errors) || (o.iflags.PFlags? && o.iflags.lf) ==> 0x0A in SBody(pp)
  ensures var o := Compute(pp); o.ok ==> (U("BOM_STRIPPED") in o.errors <==> SBomOf(pp)) && (U("EMPTY_INPUT") in o.errors <==> SBody(pp) == [])
  ensures var o := Compute(pp); o.iflags.PFlags? ==> (o.iflags.bom <==> SBomOf(pp))
  ensures var o := Compute(pp); SIsText(pp) && SBody(pp) != [] && SNoSep(SBody(pp)) && o.bytesUsed <= o.maxBytes ==> o.ok && (if SFlag(SMem(pp, U("header")), true) then o.header == ARec([SBody(pp)]) && o.records == [] else o.records == [[SBody(pp)]])
  ensures var o := Compute(pp); o.ok ==> (o.summary.Sum? <==> SFlag(SMem(pp, U("summarize")), true)) && (o.exp.Exp? <==> SFlag(SMem(pp, U("sanitize_export")), false)) && (o.serialized.AText? <==> o.exp.Exp?) && (o.iflags.EFlags? && o.iflags.sanitize <==> o.exp.Exp?)
{
  reveal Compute();
  reveal SIsText(), SText(), SBomOf(), SBody(), SFlag(), SRefusalNote(), SOkNote(), SSan();
  MemSame(pp, U("header")); MemSame(pp, U("summarize")); MemSame(pp, U("sanitize_export")); MemSame(pp, U("csv_text"));
  MemSame(pp, U("max_bytes")); MemSame(pp, U("max_rows")); MemSame(pp, U("max_cols"));
  var hdr := SafeBool(Get(pp, U("header")), true);
  var summ := SafeBool(Get(pp, U("summarize")), true);
  var san := SafeBool(Get(pp, U("sanitize_export")), false);
  var mb := SafeInt(Get(pp, U("max_bytes")), 1000000);
  var mr := SafeInt(Get(pp, U("max_rows")), 10000);
  var mc := SafeInt(Get(pp, U("max_cols")), 512);
  CapFacts(Get(pp, U("max_bytes")), 1000000); CapFacts(Get(pp, U("max_rows")), 10000); CapFacts(Get(pp, U("max_cols")), 512);
  ErrDistinct(); FlagDistinct();
  assert U(" ") + [0x2014] == [0x20, 0x2014];
  var cv := Get(pp, U("csv_text"));
  if cv.Some? && cv.v.JStr? {
    var t := cv.v.s;
    var bom := |t| > 0 && t[0] == 0xFEFF;
    var body := if bom then t[1..] else t;
    assert body == SBody(pp) && bom == SBomOf(pp);
    U8Same(body, 0, 0); assert body[0..] == body;
    var bytes := Utf8From(body, 0, 0);
    if bytes > mb {
    } else if |body| == 0 {
      reveal SU8();
      AccFacts(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsB(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsC(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0);
    } else {
      var init := St([], [], [], false, false, false, false);
      reveal SNoSep();
      LoopFacts(body, 0, init, mr, mc);
      if SNoSep(body) { PlainLoop(body, 0, mr, mc); assert body[..0] == []; }
      match Loop(body, 0, init, mr, mc)
      case POk(recs, lf) => AccFacts(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsB(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsC(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes);
      case PErr(e, d, recs, lf) => RefFacts(e, d, hdr, recs, PFlags(bom, lf), mb, mr, mc, bytes);
    }
  }
}

lemma Core4(pp: Opt)
  ensures var o := Compute(pp); o.ok <==> o.error.NoText?
  ensures var o := Compute(pp); o.summary.Sum? ==> |o.summary.cols| == o.colsUsed && forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].index == k && o.summary.cols[k].name == (if o.header.ARec? && k < |o.header.r| then AText(o.header.r[k]) else NoText)
  ensures var o := Compute(pp); o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].nonEmpty == SNE(o.records, k) && o.summary.cols[k].nonEmpty + o.summary.cols[k].empty == |o.records|
  ensures var o := Compute(pp); o.summary.Sum? ==> forall k, r :: 0 <= k < |o.summary.cols| && r in o.records && k < |r| && r[k] != [] ==> o.summary.cols[k].minLen <= |r[k]| <= o.summary.cols[k].maxLen
  ensures var o := Compute(pp); o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty == 0 ==> o.summary.cols[k].minLen == 0 && o.summary.cols[k].maxLen == 0
  ensures var o := Compute(pp); o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty > 0 ==> (exists r :: r in o.records && k < |r| && |r[k]| == o.summary.cols[k].maxLen) && (exists r :: r in o.records && k < |r| && r[k] != [] && |r[k]| == o.summary.cols[k].minLen)
  ensures var o := Compute(pp); o.exp.Exp? ==> |o.exp.rows| == |o.records| && forall i :: 0 <= i < |o.records| ==> |o.exp.rows[i]| == |o.records[i]| && forall j :: 0 <= j < |o.records[i]| ==> o.exp.rows[i][j] == SSan(o.records[i][j])
  ensures var o := Compute(pp); o.ok && o.iflags.EFlags? ==> o.iflags.prefixed == (if o.exp.Exp? then SChanged(o.records, o.exp.rows) else 0) && (U("CSV_INJECTION_PREFIXED") in o.errors <==> o.iflags.prefixed > 0)
  ensures var o := Compute(pp); o.ok ==> (U("CSV_INJECTION_RISK_UNSANITIZED") in o.errors <==> o.exp.NoExp? && exists i, j :: 0 <= i < |o.records| && 0 <= j < |o.records[i]| && SRisky(o.records[i][j]))
  ensures var o := Compute(pp); o.serialized.AText? && o.exp.Exp? ==> o.serialized.t == SLines(o.exp.rows)
{
  reveal Compute();
  reveal SIsText(), SText(), SBomOf(), SBody(), SFlag(), SRefusalNote(), SOkNote(), SSan();
  MemSame(pp, U("header")); MemSame(pp, U("summarize")); MemSame(pp, U("sanitize_export")); MemSame(pp, U("csv_text"));
  MemSame(pp, U("max_bytes")); MemSame(pp, U("max_rows")); MemSame(pp, U("max_cols"));
  var hdr := SafeBool(Get(pp, U("header")), true);
  var summ := SafeBool(Get(pp, U("summarize")), true);
  var san := SafeBool(Get(pp, U("sanitize_export")), false);
  var mb := SafeInt(Get(pp, U("max_bytes")), 1000000);
  var mr := SafeInt(Get(pp, U("max_rows")), 10000);
  var mc := SafeInt(Get(pp, U("max_cols")), 512);
  CapFacts(Get(pp, U("max_bytes")), 1000000); CapFacts(Get(pp, U("max_rows")), 10000); CapFacts(Get(pp, U("max_cols")), 512);
  ErrDistinct(); FlagDistinct();
  assert U(" ") + [0x2014] == [0x20, 0x2014];
  var cv := Get(pp, U("csv_text"));
  if cv.Some? && cv.v.JStr? {
    var t := cv.v.s;
    var bom := |t| > 0 && t[0] == 0xFEFF;
    var body := if bom then t[1..] else t;
    assert body == SBody(pp) && bom == SBomOf(pp);
    U8Same(body, 0, 0); assert body[0..] == body;
    var bytes := Utf8From(body, 0, 0);
    if bytes > mb {
    } else if |body| == 0 {
      reveal SU8();
      AccFacts(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsB(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0); AccFactsC(hdr, summ, san, [], bom, false, true, mb, mr, mc, 0);
    } else {
      var init := St([], [], [], false, false, false, false);
      reveal SNoSep();
      LoopFacts(body, 0, init, mr, mc);
      if SNoSep(body) { PlainLoop(body, 0, mr, mc); assert body[..0] == []; }
      match Loop(body, 0, init, mr, mc)
      case POk(recs, lf) => AccFacts(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsB(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes); AccFactsC(hdr, summ, san, recs, bom, lf, false, mb, mr, mc, bytes);
      case PErr(e, d, recs, lf) => RefFacts(e, d, hdr, recs, PFlags(bom, lf), mb, mr, mc, bytes);
    }
  }
}


lemma RefFacts(e: seq<int>, d: Detail, hdr: bool, recs: seq<seq<seq<int>>>, fl: IFlags, mb: int, mr: int, mc: int, bytes: int)
  requires RecsOk(recs, mr, mc) && mr >= 1 && mc >= 1
  ensures var o := Refusal(e, d, hdr, recs, fl, mb, mr, mc, bytes); (forall k :: 0 <= k < |o.records| ==> |o.records[k]| == o.colsUsed) && (o.header.ARec? ==> |o.header.r| == o.colsUsed) && o.colsUsed <= o.maxCols && (o.colsUsed == 0 <==> o.header.NoRec? && o.records == [])
  ensures var o := Refusal(e, d, hdr, recs, fl, mb, mr, mc, bytes); |o.records| + (if o.header.ARec? then 1 else 0) == |recs| && (CleanRecs(recs) ==> (forall k, j :: 0 <= k < |o.records| && 0 <= j < |o.records[k]| ==> SNoSep(o.records[k][j])) && (o.header.ARec? ==> forall j :: 0 <= j < |o.header.r| ==> SNoSep(o.header.r[j])))
{
  var o := Refusal(e, d, hdr, recs, fl, mb, mr, mc, bytes);
  if hdr && |recs| > 0 { forall k | 0 <= k < |o.records| ensures o.records[k] == recs[k + 1] { } }
}

lemma AccFacts(hdr: bool, summ: bool, san: bool, recs: seq<seq<seq<int>>>, bom: bool, lf: bool, empty: bool, mb: int, mr: int, mc: int, bytes: int)
  requires RecsOk(recs, mr, mc) && mr >= 1 && mc >= 1
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.iflags.EFlags? && o == Out(true, NoText, NoDetail, o.header, o.records, o.errors, o.summary, o.exp, o.serialized, EFlags(san, o.iflags.prefixed), mb, mr, mc, bytes, |o.records|, o.colsUsed, OK_NOTE)
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.header == (if hdr && |recs| > 0 then ARec(recs[0]) else NoRec) && o.records == (if hdr && |recs| > 0 then recs[1..] else recs) && (o.summary.Sum? <==> summ) && (o.exp.Exp? <==> san) && (o.serialized.AText? <==> san)
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); (forall k :: 0 <= k < |o.records| ==> |o.records[k]| == o.colsUsed) && (o.header.ARec? ==> |o.header.r| == o.colsUsed) && o.colsUsed <= o.maxCols && (o.colsUsed == 0 <==> o.header.NoRec? && o.records == [])
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); |o.records| + (if o.header.ARec? then 1 else 0) == |recs| && (CleanRecs(recs) ==> (forall k, j :: 0 <= k < |o.records| && 0 <= j < |o.records[k]| ==> SNoSep(o.records[k][j])) && (o.header.ARec? ==> forall j :: 0 <= j < |o.header.r| ==> SNoSep(o.header.r[j])))
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); (U("BOM_STRIPPED") in o.errors <==> bom) && (U("EMPTY_INPUT") in o.errors <==> empty) && (U("BARE_LF_TERMINATORS") in o.errors <==> lf)
{
  reveal Accepted();
  var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes);
  var data := o.records;
  if hdr && |recs| > 0 { forall k | 0 <= k < |data| ensures data[k] == recs[k + 1] { } }
  FlagDistinct();
  CountAll(data);
}

lemma AccFactsB(hdr: bool, summ: bool, san: bool, recs: seq<seq<seq<int>>>, bom: bool, lf: bool, empty: bool, mb: int, mr: int, mc: int, bytes: int)
  requires RecsOk(recs, mr, mc) && mr >= 1 && mc >= 1
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.summary.Sum? ==> |o.summary.cols| == o.colsUsed && forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].index == k && o.summary.cols[k].name == (if o.header.ARec? && k < |o.header.r| then AText(o.header.r[k]) else NoText)
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| ==> o.summary.cols[k].nonEmpty == SNE(o.records, k) && o.summary.cols[k].nonEmpty + o.summary.cols[k].empty == |o.records|
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.summary.Sum? ==> forall k, r :: 0 <= k < |o.summary.cols| && r in o.records && k < |r| && r[k] != [] ==> o.summary.cols[k].minLen <= |r[k]| <= o.summary.cols[k].maxLen
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty == 0 ==> o.summary.cols[k].minLen == 0 && o.summary.cols[k].maxLen == 0
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.summary.Sum? ==> forall k :: 0 <= k < |o.summary.cols| && o.summary.cols[k].nonEmpty > 0 ==> (exists r :: r in o.records && k < |r| && |r[k]| == o.summary.cols[k].maxLen) && (exists r :: r in o.records && k < |r| && r[k] != [] && |r[k]| == o.summary.cols[k].minLen)
{
  reveal Accepted();
  var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes);
  var data := o.records;
  if hdr && |recs| > 0 { forall k | 0 <= k < |data| ensures data[k] == recs[k + 1] { } }
  ColsFacts(o.header, data, o.colsUsed);
}

lemma AccFactsC(hdr: bool, summ: bool, san: bool, recs: seq<seq<seq<int>>>, bom: bool, lf: bool, empty: bool, mb: int, mr: int, mc: int, bytes: int)
  requires RecsOk(recs, mr, mc) && mr >= 1 && mc >= 1
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.exp.Exp? ==> |o.exp.rows| == |o.records| && forall i :: 0 <= i < |o.records| ==> |o.exp.rows[i]| == |o.records[i]| && forall j :: 0 <= j < |o.records[i]| ==> o.exp.rows[i][j] == SSan(o.records[i][j])
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.iflags.EFlags? && o.iflags.prefixed == (if o.exp.Exp? then SChanged(o.records, o.exp.rows) else 0) && (U("CSV_INJECTION_PREFIXED") in o.errors <==> o.iflags.prefixed > 0)
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); (U("CSV_INJECTION_RISK_UNSANITIZED") in o.errors <==> o.exp.NoExp? && exists i, j :: 0 <= i < |o.records| && 0 <= j < |o.records[i]| && SRisky(o.records[i][j]))
  ensures var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes); o.serialized.AText? && o.exp.Exp? ==> o.serialized.t == SLines(o.exp.rows)
{
  reveal Accepted();
  var o := Accepted(hdr, summ, san, recs, bom, lf, empty, mb, mr, mc, bytes);
  var data := o.records;
  FlagDistinct();
  SanFacts(data);
  forall i | 0 <= i < |data| ensures |SanRows(data)[i]| == |data[i]| && forall j :: 0 <= j < |data[i]| ==> SanRows(data)[i][j] == SSan(data[i][j]) { SanRowFacts(data[i]); forall j | 0 <= j < |data[i]| { RiskSame(data[i][j]); } }
  CountAll(data);
  SerFacts(data);
}


// ---- Witness lemmas ----

// "a" CR "b": a CR not followed by LF is refused, with the first record still open.
lemma WitnessLoneCR()
  ensures Compute(Some(JObj([(U("csv_text"), JStr([0x61, 0x0D, 0x62]))]))).error == AText(U("LONE_CR"))
{
  var pp := Some(JObj([(U("csv_text"), JStr([0x61, 0x0D, 0x62]))]));
  reveal Compute(), Loop(), Utf8From(), SafeInt();
  assert U("csv_text") != U("header") && U("csv_text") != U("summarize") && U("csv_text") != U("sanitize_export") by { assert U("csv_text")[1] == 's' as int && U("header")[1] == 'e' as int && U("summarize")[1] == 'u' as int && U("sanitize_export")[1] == 'a' as int; }
  assert U("csv_text") != U("max_bytes") && U("csv_text") != U("max_rows") && U("csv_text") != U("max_cols") by { assert U("csv_text")[0] == 'c' as int && U("max_bytes")[0] == 'm' as int && U("max_rows")[0] == 'm' as int && U("max_cols")[0] == 'm' as int; }
  var b: seq<int> := [0x61, 0x0D, 0x62];
  assert Utf8From(b, 0, 0) == 3;
  var s1 := St([], [], [0x61], false, false, true, false);
  assert Loop(b, 0, St([], [], [], false, false, false, false), 10000, 512) == Loop(b, 1, s1, 10000, 512);
  assert Loop(b, 1, s1, 10000, 512) == PErr(U("LONE_CR"), NoDetail, [], false);
}

// "a" LF "b" with max_rows 1: the header record counts against max_rows, so the second record is refused.
lemma WitnessHeaderCountsAsRow()
  ensures Compute(Some(JObj([(U("csv_text"), JStr([0x61, 0x0A, 0x62])), (U("max_rows"), JNum(1.0))]))).error == AText(U("TOO_MANY_ROWS"))
{
  reveal Compute(), Loop(), Utf8From(), SafeInt();
  assert U("csv_text") != U("header") && U("csv_text") != U("summarize") && U("csv_text") != U("sanitize_export") by { assert U("csv_text")[1] == 's' as int && U("header")[1] == 'e' as int && U("summarize")[1] == 'u' as int && U("sanitize_export")[1] == 'a' as int; }
  assert U("csv_text") != U("max_bytes") && U("csv_text") != U("max_rows") && U("csv_text") != U("max_cols") by { assert U("csv_text")[0] == 'c' as int && U("max_bytes")[0] == 'm' as int && U("max_rows")[0] == 'm' as int && U("max_cols")[0] == 'm' as int; }
  assert U("max_rows") != U("header") && U("max_rows") != U("summarize") && U("max_rows") != U("sanitize_export") && U("max_rows") != U("max_bytes") && U("max_rows") != U("max_cols") by { assert U("max_rows")[4] == 'r' as int && U("max_bytes")[4] == 'b' as int && U("max_cols")[4] == 'c' as int && U("header")[0] == 'h' as int && U("summarize")[0] == 's' as int && U("sanitize_export")[0] == 's' as int; }
  assert (1.0).Floor == 1;
  var b: seq<int> := [0x61, 0x0A, 0x62];
  assert Utf8From(b, 0, 0) == 3;
  var s1 := St([], [], [0x61], false, false, true, false);
  var e0: seq<int> := []; assert e0 + [0x61] == [0x61];
  assert Loop(b, 0, St([], [], [], false, false, false, false), 1, 512) == Loop(b, 1, s1, 1, 512);
  var s2 := St([[[0x61]]], [], [], false, false, false, true);
  var e1: seq<seq<int>> := []; assert e1 + [[0x61]] == [[0x61]];
  var e2: seq<seq<seq<int>>> := []; assert e2 + [[[0x61]]] == [[[0x61]]];
  assert EndRecord([], [], [0x61], 1, 512) == EOk([[[0x61]]]);
  assert Loop(b, 1, s1, 1, 512) == Loop(b, 2, s2, 1, 512);
  var s3 := St([[[0x61]]], [], [0x62], false, false, true, true);
  assert Loop(b, 2, s2, 1, 512) == Loop(b, 3, s3, 1, 512);
  assert EndRecord([[[0x61]]], [], [0x62], 1, 512) == EErr(U("TOO_MANY_ROWS"), TooRows(1));
  assert Loop(b, 3, s3, 1, 512) == PErr(U("TOO_MANY_ROWS"), TooRows(1), [[[0x61]]], true);
}
