// Dafny model of compute() for art-190-tabular-data-converter (output_payload and compliance_flags).
// Text is a sequence of UTF-16 code units. A JSON number carries the text JavaScript prints for it.
// Three host functions are parameters: sha (SHA-256 hex of UTF-8), parse (JSON.parse) and num
// (Number(s) printed back, or None when the result is not finite).

type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
datatype Parsed = PErr(msg: str) | POk(v: J)
datatype NumR = NotFinite | Finite(t: str)
// A table cell: a JSON value, or a member every object inherits (a function, or Object.prototype).
datatype Cell = V(j: J) | Fn(name: str) | Proto
datatype Row = Row(m: seq<(str, Cell)>)
datatype Table = Bad(msg: str) | Table(columns: seq<str>, rows: seq<Row>, warnings: seq<str>)
datatype Cv = CErr | COk(cell: Cell, warns: seq<str>)
datatype Ln = LErr(warns: seq<str>) | LOk(parts: seq<str>, warns: seq<str>)
datatype Res = RErr(msg: str, warns: seq<str>) | ROk(text: str, warns: seq<str>)
datatype Opts = Opts(delimiter: int, hasHeader: bool, coerceTypes: bool)
datatype Out = Out(converted: str, source: str, target: str, rowCount: int, columnCount: int, columns: seq<str>, warnings: seq<str>,
                   error: Opt, inputSha: str, outputSha: str, flags: seq<str>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- Small text functions ----

function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
predicate IsSpace(c: int) {
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimLeft(s: str): str { if |s| > 0 && IsSpace(s[0]) then TrimLeft(s[1..]) else s }
function TrimRight(s: str): str { if |s| > 0 && IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimRight(TrimLeft(s)) }
// Decimal text of a natural number.
function Nat(n: nat): str { if n < 10 then [48 + n] else Nat(n / 10) + [48 + n % 10] }
function Contains(s: str, c: int): bool { if |s| == 0 then false else s[0] == c || Contains(s[1..], c) }
function Repeat(c: int, n: nat): str { seq(n, i => c) }

// ---- Object keys in JavaScript order ----

predicate Digits(s: str) { forall i | 0 <= i < |s| :: 48 <= s[i] <= 57 }
function Val(s: str): int requires Digits(s) ensures Val(s) >= 0 { if |s| == 0 then 0 else Val(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
predicate IsIndex(s: str) { |s| >= 1 && |s| <= 10 && Digits(s) && (|s| == 1 || s[0] != 48) && Val(s) < 4294967295 }

function Find(m: seq<(str, Cell)>, k: str): int
  ensures -1 <= Find(m, k) < |m|
  ensures Find(m, k) >= 0 ==> m[Find(m, k)].0 == k
{
  if |m| == 0 then -1 else if m[0].0 == k then 0 else var r := Find(m[1..], k); if r < 0 then -1 else r + 1
}
// Where a new key goes: an array index goes before every larger index and every other key.
function InsertIndex(m: seq<(str, Cell)>, k: str, v: Cell): seq<(str, Cell)>
  requires IsIndex(k)
{
  if |m| == 0 then [(k, v)]
  else if IsIndex(m[0].0) && Val(m[0].0) < Val(k) then [m[0]] + InsertIndex(m[1..], k, v)
  else [(k, v)] + m
}
// o[k] = v on a plain object.
function Assign(m: seq<(str, Cell)>, k: str, v: Cell): seq<(str, Cell)> {
  if Find(m, k) >= 0 then m[Find(m, k) := (k, v)]
  else if IsIndex(k) then InsertIndex(m, k, v)
  else m + [(k, v)]
}
// The key "__proto__" sets the prototype instead of adding a member: only an object, array or null replaces it.
function Set(m: seq<(str, Cell)>, k: str, v: Cell): seq<(str, Cell)> {
  if k != U("__proto__") then Assign(m, k, v)
  else if v.V? && (v.j.JNull? || v.j.JObj? || v.j.JArr?) then Assign(m, k, v)
  else m
}
function Read(r: Row, k: str): Cell {
  if Find(r.m, k) >= 0 then r.m[Find(r.m, k)].1 else if k == U("__proto__") then Proto else V(JStr([]))
}

// ---- Cell to text ----

predicate FindKey(o: seq<(str, J)>, k: str) { exists i | 0 <= i < |o| :: o[i].0 == k }
// String(x) throws for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => FindKey(o, U("toString"))
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
predicate CellThrows(c: Cell) { c.V? && Throws(c.j) }
// String(v ?? '')
function CellText(c: Cell): str {
  match c
  case V(j) => if j.JNull? then [] else ToStr(j)
  case Fn(n) => U("function ") + (if n == U("constructor") then U("Object") else n) + U("() { [native code] }")
  case Proto => U("[object Object]")
}

// ---- CSV ----

function Normalize(s: str): str {
  if |s| == 0 then []
  else if s[0] == 13 then [10] + Normalize(if |s| > 1 && s[1] == 10 then s[2..] else s[1..])
  else [s[0]] + Normalize(s[1..])
}
// The character loop of parseCsv: the text left, the field and row being built, and whether inside quotes.
function Csv(s: str, d: int, field: str, row: seq<str>, quoted: bool): seq<seq<str>>
  decreases |s|
{
  if |s| == 0 then (if field != [] || |row| > 0 then [row + [field]] else [])
  else if quoted then
    if s[0] == 34 then
      if |s| > 1 && s[1] == 34 then Csv(s[2..], d, field + [34], row, true)
      else Csv(s[1..], d, field, row, false)
    else Csv(s[1..], d, field + [s[0]], row, true)
  else if s[0] == 34 then Csv(s[1..], d, field, row, true)
  else if s[0] == d then Csv(s[1..], d, [], row + [field], false)
  else if s[0] == 10 then [row + [field]] + Csv(s[1..], d, [], [], false)
  else Csv(s[1..], d, field + [s[0]], row, false)
}
function DropBlank(g: seq<seq<str>>): seq<seq<str>> {
  if |g| == 0 then [] else (if |g[0]| == 1 && g[0][0] == [] then [] else [g[0]]) + DropBlank(g[1..])
}

// ---- Markdown ----

function Split(s: str, c: int, cur: str): seq<str>
  decreases |s|
{
  if |s| == 0 then [cur] else if s[0] == c then [cur] + Split(s[1..], c, []) else Split(s[1..], c, cur + [s[0]])
}
function StripLead(s: str): str { var t := TrimLeft(s); if |t| > 0 && t[0] == 124 then t[1..] else s }
function StripTail(s: str): str { var t := TrimRight(s); if |t| > 0 && t[|t| - 1] == 124 then t[..|t| - 1] else s }
function Cells(line: str): str { StripTail(StripLead(line)) }
function MdRow(line: str): seq<str> { var p := Split(Cells(line), 124, []); seq(|p|, i requires 0 <= i < |p| => Trim(p[i])) }
predicate Dashes(s: str) { |s| >= 1 && forall i | 0 <= i < |s| :: s[i] == 45 }
// :?-+:?
predicate RuleCell(c: str) {
  var a := if |c| > 0 && c[0] == 58 then c[1..] else c;
  var b := if |a| > 0 && a[|a| - 1] == 58 then a[..|a| - 1] else a;
  Dashes(b)
}
// The separator line under a header: at least two rule cells between optional outer pipes.
predicate IsRule(line: str) { var p := MdRow(line); |p| >= 2 && forall i | 0 <= i < |p| :: RuleCell(p[i]) }
function MdGrid(lines: seq<str>): seq<seq<str>> {
  if |lines| == 0 then []
  else (if Trim(lines[0]) == [] || IsRule(lines[0]) then [] else [MdRow(lines[0])]) + MdGrid(lines[1..])
}

// ---- toTable ----

function Lookup(seen: map<str, int>, k: str): int { if k in seen then seen[k] else 0 }
function ColName(h: str, idx: nat): str { if h == [] then U("column_") + Nat(idx + 1) else h }
datatype Heads = Heads(columns: seq<str>, warnings: seq<str>)
function Dedupe(header: seq<str>, idx: nat, seen: map<str, int>): Heads
  decreases |header|
{
  if |header| == 0 then Heads([], [])
  else
    var name := ColName(header[0], idx);
    var n := Lookup(seen, name);
    if n != 0 then
      var renamed := name + U("_") + Nat(if n + 1 >= 0 then n + 1 else 0);
      var rest := Dedupe(header[1..], idx + 1, seen[name := n + 1]);
      Heads([renamed] + rest.columns, [U("duplicate header \"") + name + U("\" renamed to \"") + renamed + U("\"")] + rest.warnings)
    else
      var rest := Dedupe(header[1..], idx + 1, seen[name := 1]);
      Heads([name] + rest.columns, rest.warnings)
}
function GridCell(cells: seq<str>, i: int): str { if 0 <= i < |cells| then cells[i] else [] }
function GridRow(columns: seq<str>, cells: seq<str>, i: nat, acc: seq<(str, Cell)>): seq<(str, Cell)>
  decreases |columns| - i
{
  if i >= |columns| then acc else GridRow(columns, cells, i + 1, Set(acc, columns[i], V(JStr(GridCell(cells, i)))))
}
function Ragged(r: nat, got: nat, want: nat): str {
  U("row ") + Nat(r + 1) + U(" has ") + Nat(got) + U(" field(s), expected ") + Nat(want) + U(" (ragged row padded/truncated to header width)")
}
function RaggedWarnings(grid: seq<seq<str>>, r: nat, want: nat): seq<str>
  decreases |grid| - r
{
  if r >= |grid| then [] else (if |grid[r]| != want then [Ragged(r, |grid[r]|, want)] else []) + RaggedWarnings(grid, r + 1, want)
}
function FromGrid(grid: seq<seq<str>>, hasHeader: bool): Table {
  if |grid| == 0 then Table([], [], [])
  else
    var header := if hasHeader then grid[0] else seq(|grid[0]|, i => U("column_") + Nat(if i >= 0 then i + 1 else 0));
    var start := if hasHeader then 1 else 0;
    var h := Dedupe(header, 0, map[]);
    var rows := seq(|grid| - start, i requires 0 <= i < |grid| - start => Row(GridRow(h.columns, grid[i + start], 0, [])));
    Table(h.columns, rows, h.warnings + RaggedWarnings(grid, start, |h.columns|))
}

// Object.keys order for a parsed object is the order parse returns; columns are the union, first seen first.
function AddKeys(cols: seq<str>, o: seq<(str, J)>): seq<str>
  decreases |o|
{
  if |o| == 0 then cols else AddKeys(if o[0].0 in cols then cols else cols + [o[0].0], o[1..])
}
function Columns(items: seq<J>, cols: seq<str>): seq<str>
  decreases |items|
{
  if |items| == 0 then cols else Columns(items[1..], if items[0].JObj? then AddKeys(cols, items[0].o) else cols)
}
function Member(o: seq<(str, J)>, k: str): Opt { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Member(o[1..], k) }
predicate Inherited(k: str) {
  k == U("constructor") || k == U("__defineGetter__") || k == U("__defineSetter__") || k == U("hasOwnProperty") || k == U("__lookupGetter__")
  || k == U("__lookupSetter__") || k == U("isPrototypeOf") || k == U("propertyIsEnumerable") || k == U("toString") || k == U("valueOf") || k == U("toLocaleString")
}
predicate ArrayMethod(k: str) {
  k == U("at") || k == U("concat") || k == U("copyWithin") || k == U("fill") || k == U("find") || k == U("findIndex") || k == U("findLast") || k == U("findLastIndex") || k == U("lastIndexOf") || k == U("pop") || k == U("push") || k == U("reverse") || k == U("shift") || k == U("unshift") || k == U("slice") || k == U("sort") || k == U("splice") || k == U("includes") || k == U("indexOf") || k == U("join") || k == U("keys") || k == U("entries") || k == U("values") || k == U("forEach") || k == U("filter") || k == U("flat") || k == U("flatMap") || k == U("map") || k == U("every") || k == U("some") || k == U("reduce") || k == U("reduceRight") || k == U("toReversed") || k == U("toSorted") || k == U("toSpliced") || k == U("with") || k == U("toLocaleString") || k == U("toString")
}
// (c in obj) ? obj[c] : '' for an array item: elements, length and inherited members count.
function ArrCell(a: seq<J>, c: str): Cell {
  if IsIndex(c) && Val(c) < |a| then V(a[Val(c)])
  else if c == U("length") then V(JNum(Nat(|a|)))
  else if c == U("__proto__") then V(JArr([]))
  else if c == U("constructor") then Fn(U("Array"))
  else if ArrayMethod(c) || Inherited(c) then Fn(c)
  else V(JStr([]))
}
// (c in obj) ? obj[c] : ''
function ObjCell(item: J, c: str): Cell {
  if item.JArr? then ArrCell(item.a, c)
  else if !item.JObj? then V(JStr([]))
  else
    var m := Member(item.o, c);
    if m.Some? then V(m.v) else if c == U("__proto__") then Proto else if Inherited(c) then Fn(c) else V(JStr([]))
}
function ObjRow(columns: seq<str>, item: J, i: nat, acc: seq<(str, Cell)>): seq<(str, Cell)>
  decreases |columns| - i
{
  if i >= |columns| then acc else ObjRow(columns, item, i + 1, Set(acc, columns[i], ObjCell(item, columns[i])))
}

const NOT_ARRAY: str := U("JSON input must be an array of objects.")

function ToTable(data: str, source: str, o: Opts, parse: str -> Parsed): Table {
  if source == U("json") then
    var p := parse(if data == [] then U("[]") else data);
    if p.PErr? then Bad(U("JSON parse error: ") + p.msg)
    else if !p.v.JArr? then Bad(NOT_ARRAY)
    else
      var cols := Columns(p.v.a, []);
      Table(cols, seq(|p.v.a|, i requires 0 <= i < |p.v.a| => Row(ObjRow(cols, p.v.a[i], 0, []))), [])
  else if source == U("markdown_table") then FromGrid(MdGrid(Split(Normalize(data), 10, [])), o.hasHeader)
  else FromGrid(DropBlank(Csv(Normalize(data), o.delimiter, [], [], false)), o.hasHeader)
}

// ---- fromTable ----

// ^[+-]?(\d+(\.\d+)?|\.\d+)([eE][+-]?\d+)?$
function SkipDigits(s: str): str { if |s| > 0 && 48 <= s[0] <= 57 then SkipDigits(s[1..]) else s }
predicate Digits1(s: str) { |s| > 0 && 48 <= s[0] <= 57 }
function Sign(s: str): str { if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else s }
predicate Exponent(s: str) { s == [] || ((s[0] == 101 || s[0] == 69) && Digits1(Sign(s[1..])) && SkipDigits(Sign(s[1..])) == []) }
predicate Decimal(s: str) {
  var a := Sign(s);
  if Digits1(a) then
    var b := SkipDigits(a);
    if |b| > 0 && b[0] == 46 then Digits1(b[1..]) && Exponent(SkipDigits(b[1..])) else Exponent(b)
  else |a| > 0 && a[0] == 46 && Digits1(a[1..]) && Exponent(SkipDigits(a[1..]))
}
function CoerceWarning(v: str, n: str): str { U("coerced \"") + v + U("\" to number ") + n }
function CellVal(c: Cell, coerce: bool, num: str -> NumR): Cv {
  if coerce && c.V? && c.j.JStr? && Decimal(Trim(c.j.s)) && num(Trim(c.j.s)).Finite? then
    var n := num(Trim(c.j.s)).t;
    COk(V(JNum(n)), [CoerceWarning(c.j.s, n)])
  else COk(c, [])
}

function Digit(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function Hex4(c: int): str { if 0 <= c < 65536 then [92, 117, Digit(c / 4096), Digit(c / 256 % 16), Digit(c / 16 % 16), Digit(c % 16)] else [] }
predicate High(c: int) { 55296 <= c <= 56319 }
predicate Low(c: int) { 56320 <= c <= 57343 }
function Esc(s: str): str
  decreases |s|
{
  if |s| == 0 then []
  else
    var c := s[0];
    if c == 34 then [92, 34] + Esc(s[1..])
    else if c == 92 then [92, 92] + Esc(s[1..])
    else if c == 8 then [92, 98] + Esc(s[1..])
    else if c == 9 then [92, 116] + Esc(s[1..])
    else if c == 10 then [92, 110] + Esc(s[1..])
    else if c == 12 then [92, 102] + Esc(s[1..])
    else if c == 13 then [92, 114] + Esc(s[1..])
    else if 0 <= c < 32 then Hex4(c) + Esc(s[1..])
    else if High(c) && |s| > 1 && Low(s[1]) then [c, s[1]] + Esc(s[2..])
    else if High(c) || Low(c) then Hex4(c) + Esc(s[1..])
    else [c] + Esc(s[1..])
}
function Quote(s: str): str { [34] + Esc(s) + [34] }

// JSON.stringify(v, null, 2) at a given indent.
function Block(open: int, close: int, items: seq<str>, ind: nat): str {
  if |items| == 0 then [open, close]
  else [open, 10] + Repeat(32, ind + 2) + Join(items, [44, 10] + Repeat(32, ind + 2)) + [10] + Repeat(32, ind) + [close]
}
function Pretty(v: J, ind: nat): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t) => if t == U("Infinity") || t == U("-Infinity") then U("null") else t
  case JStr(s) => Quote(s)
  case JArr(a) => Block(91, 93, seq(|a|, i requires 0 <= i < |a| => Pretty(a[i], ind + 2)), ind)
  case JObj(o) => Block(123, 125, seq(|o|, i requires 0 <= i < |o| => Quote(o[i].0) + U(": ") + Pretty(o[i].1, ind + 2)), ind)
}

// The cells of one row in column order, converted; a throwing cell stops the row and keeps earlier warnings.
function Texts(r: Row, cols: seq<str>, coerce: bool, num: str -> NumR, md: bool, delim: int): Ln
  decreases |cols|
{
  if |cols| == 0 then LOk([], [])
  else
    var v := CellVal(Read(r, cols[0]), coerce, num);
    if CellThrows(v.cell) then LErr(v.warns)
    else
      var t := if md then MdCell(CellText(v.cell)) else CsvField(CellText(v.cell), delim);
      var rest := Texts(r, cols[1..], coerce, num, md, delim);
      if rest.LErr? then LErr(v.warns + rest.warns) else LOk([t] + rest.parts, v.warns + rest.warns)
}
function Lines(rows: seq<Row>, cols: seq<str>, coerce: bool, num: str -> NumR, md: bool, delim: int): Ln
  decreases |rows|
{
  if |rows| == 0 then LOk([], [])
  else
    var l := Texts(rows[0], cols, coerce, num, md, delim);
    if l.LErr? then LErr(l.warns)
    else
      var line := if md then U("| ") + Join(l.parts, U(" | ")) + U(" |") else Join(l.parts, [delim]);
      var rest := Lines(rows[1..], cols, coerce, num, md, delim);
      if rest.LErr? then LErr(l.warns + rest.warns) else LOk([line] + rest.parts, l.warns + rest.warns)
}

function Replace(s: str, c: int, with: str): str { if |s| == 0 then [] else (if s[0] == c then with else [s[0]]) + Replace(s[1..], c, with) }
function MdCell(s: str): str { Replace(Replace(Replace(s, 92, [92, 92]), 124, [92, 124]), 10, [32]) }
predicate NeedsQuote(s: str, delim: int) { Contains(s, delim) || Contains(s, 34) || Contains(s, 10) }
function CsvField(s: str, delim: int): str { if NeedsQuote(s, delim) then [34] + Replace(s, 34, [34, 34]) + [34] else s }

// One JSON object: the cells assigned in column order, then printed. Inherited functions are not printed.
function ObjOf(r: Row, cols: seq<str>, coerce: bool, num: str -> NumR, i: nat, acc: seq<(str, Cell)>): (seq<(str, Cell)>, seq<str>)
  decreases |cols| - i
{
  if i >= |cols| then (acc, [])
  else
    var v := CellVal(Read(r, cols[i]), coerce, num);
    var rest := ObjOf(r, cols, coerce, num, i + 1, Set(acc, cols[i], v.cell));
    (rest.0, v.warns + rest.1)
}
function Printed(m: seq<(str, Cell)>): seq<str> {
  if |m| == 0 then []
  else (if m[0].0 != U("__proto__") && m[0].1.V? then [Quote(m[0].0) + U(": ") + Pretty(m[0].1.j, 4)]
        else if m[0].0 != U("__proto__") && m[0].1.Proto? then [Quote(m[0].0) + U(": {}")]
        else []) + Printed(m[1..])
}
function JsonRows(rows: seq<Row>, cols: seq<str>, coerce: bool, num: str -> NumR): (seq<str>, seq<str>)
  decreases |rows|
{
  if |rows| == 0 then ([], [])
  else
    var o := ObjOf(rows[0], cols, coerce, num, 0, []);
    var rest := JsonRows(rows[1..], cols, coerce, num);
    ([Block(123, 125, Printed(o.0), 2)] + rest.0, o.1 + rest.1)
}

function NonEmpty(a: str, b: str, sep: str): str { Join((if a != [] then [a] else []) + (if b != [] then [b] else []), sep) }

function FromTable(cols: seq<str>, rows: seq<Row>, target: str, o: Opts, num: str -> NumR): Res {
  if target == U("json") then
    var j := JsonRows(rows, cols, o.coerceTypes, num);
    ROk(Block(91, 93, j.0, 0), j.1)
  else if target == U("markdown_table") then
    var head := U("| ") + Join(seq(|cols|, i requires 0 <= i < |cols| => MdCell(cols[i])), U(" | ")) + U(" |");
    var sep := U("| ") + Join(seq(|cols|, i => U("---")), U(" | ")) + U(" |");
    var l := Lines(rows, cols, o.coerceTypes, num, true, o.delimiter);
    if l.LErr? then RErr(U("Cannot convert object to primitive value"), l.warns)
    else ROk(Join([head, sep] + (if Join(l.parts, [10]) != [] then [Join(l.parts, [10])] else []), [10]), l.warns)
  else
    var head := Join(seq(|cols|, i requires 0 <= i < |cols| => CsvField(cols[i], o.delimiter)), [o.delimiter]);
    var l := Lines(rows, cols, o.coerceTypes, num, false, o.delimiter);
    if l.LErr? then RErr(U("Cannot convert object to primitive value"), l.warns)
    else ROk(NonEmpty(head, Join(l.parts, [10]), [10]), l.warns)
}

// ---- compute ----

function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Member(v.v.o, k) else None }
predicate Known(f: str) { f == U("csv") || f == U("json") || f == U("markdown_table") }
function Format(v: Opt, dflt: str): str { if v.Some? && v.v.JStr? && Known(v.v.s) then v.v.s else dflt }
function Options(pp: Opt): Opts {
  var o := Prop(pp, U("options"));
  var d := Prop(o, U("delimiter"));
  Opts(if d == Some(JStr(U(";"))) then 59 else if d == Some(JStr([9])) then 9 else 44,
       Prop(o, U("has_header")) != Some(JBool(false)), Prop(o, U("coerce_types")) == Some(JBool(true)))
}
function Data(pp: Opt): str { var d := Prop(pp, U("data")); if d.Some? && d.v.JStr? then d.v.s else [] }

function Compute(pp: Opt, sha: str -> str, parse: str -> Parsed, num: str -> NumR): Out {
  var data := Data(pp);
  var source := Format(Prop(pp, U("source_format")), U("csv"));
  var target := Format(Prop(pp, U("target_format")), U("json"));
  var o := Options(pp);
  var t := ToTable(data, source, o, parse);
  var r := if t.Bad? then RErr(t.msg, []) else FromTable(t.columns, t.rows, target, o, num);
  var converted := if r.ROk? then r.text else [];
  var columns := if t.Bad? then [] else t.columns;
  var warnings := (if t.Bad? then [] else t.warnings) + r.warns;
  var flags := (if r.ROk? then [U("TABULAR_CONVERSION_PERFORMED")] else [U("CONVERSION_ERROR")]) + (if |warnings| > 0 then [U("WARNINGS_PRESENT")] else []);
  Out(converted, source, target, if t.Bad? then 0 else |t.rows|, |columns|, columns, warnings,
      if r.RErr? then Some(JStr(r.msg)) else Some(JNull), sha(data), sha(converted), flags)
}

// ---- Specification ----

predicate SKnown(v: Opt) { v == Some(JStr(U("csv"))) || v == Some(JStr(U("json"))) || v == Some(JStr(U("markdown_table"))) }
function SFormat(pp: Opt, k: str, dflt: str): str { var v := Prop(pp, k); if SKnown(v) then v.v.s else dflt }
function SSource(pp: Opt): str { SFormat(pp, U("source_format"), U("csv")) }
function STarget(pp: Opt): str { SFormat(pp, U("target_format"), U("json")) }
function SOption(pp: Opt, k: str): Opt { Prop(Prop(pp, U("options")), k) }
function SDelim(pp: Opt): int { var d := SOption(pp, U("delimiter")); if d == Some(JStr([59])) then 59 else if d == Some(JStr([9])) then 9 else 44 }
function SOpts(pp: Opt): Opts { Opts(SDelim(pp), SOption(pp, U("has_header")) != Some(JBool(false)), SOption(pp, U("coerce_types")) == Some(JBool(true))) }
function STable(pp: Opt, parse: str -> Parsed): Table { ToTable(Data(pp), SSource(pp), SOpts(pp), parse) }
function SRender(pp: Opt, parse: str -> Parsed, num: str -> NumR): Res {
  var t := STable(pp, parse);
  if t.Bad? then RErr(t.msg, []) else FromTable(t.columns, t.rows, STarget(pp), SOpts(pp), num)
}
function SParse(pp: Opt, parse: str -> Parsed): Parsed { parse(if Data(pp) == [] then U("[]") else Data(pp)) }
function SGrid(pp: Opt): seq<seq<str>> {
  if SSource(pp) == U("markdown_table") then MdGrid(Split(Normalize(Data(pp)), 10, []))
  else DropBlank(Csv(Normalize(Data(pp)), SDelim(pp), [], [], false))
}

lemma DedupeLen(header: seq<str>, idx: nat, seen: map<str, int>)
  ensures |Dedupe(header, idx, seen).columns| == |header|
  decreases |header|
{
  if |header| > 0 {
    var name := ColName(header[0], idx);
    var n := Lookup(seen, name);
    DedupeLen(header[1..], idx + 1, seen[name := n + 1]);
    DedupeLen(header[1..], idx + 1, seen[name := 1]);
  }
}

lemma Shape(pp: Opt, parse: str -> Parsed)
  ensures SSource(pp) == U("json") && (SParse(pp, parse).PErr? || !SParse(pp, parse).v.JArr?) ==> STable(pp, parse).Bad?
  ensures SSource(pp) == U("json") && SParse(pp, parse).PErr? ==> STable(pp, parse).msg == U("JSON parse error: ") + SParse(pp, parse).msg
  ensures SSource(pp) == U("json") && SParse(pp, parse).POk? && !SParse(pp, parse).v.JArr? ==> STable(pp, parse).msg == NOT_ARRAY
  ensures SSource(pp) == U("json") && SParse(pp, parse).POk? && SParse(pp, parse).v.JArr? ==>
    STable(pp, parse).Table? && |STable(pp, parse).rows| == |SParse(pp, parse).v.a| && STable(pp, parse).columns == Columns(SParse(pp, parse).v.a, []) && STable(pp, parse).warnings == []
  ensures SSource(pp) != U("json") ==> STable(pp, parse).Table?
  ensures SSource(pp) != U("json") && |SGrid(pp)| == 0 ==> STable(pp, parse) == Table([], [], [])
  ensures SSource(pp) != U("json") && |SGrid(pp)| > 0 ==>
    |STable(pp, parse).rows| == |SGrid(pp)| - (if SOpts(pp).hasHeader then 1 else 0) && |STable(pp, parse).columns| == |SGrid(pp)[0]|
{
  if SSource(pp) != U("json") {
    assert SSource(pp) == U("markdown_table") || SSource(pp) == U("csv") by {
      var v := Prop(pp, U("source_format"));
    }
    var g := SGrid(pp);
    if |g| > 0 {
      var header := if SOpts(pp).hasHeader then g[0] else seq(|g[0]|, i => U("column_") + Nat(if i >= 0 then i + 1 else 0));
      DedupeLen(header, 0, map[]);
    }
  }
}

lemma Facts(pp: Opt, sha: str -> str, parse: str -> Parsed, num: str -> NumR)
  ensures var o := Compute(pp, sha, parse, num); o.source == SSource(pp) && o.target == STarget(pp)
  ensures var o := Compute(pp, sha, parse, num); o.inputSha == sha(Data(pp)) && o.outputSha == sha(o.converted)
  ensures var o := Compute(pp, sha, parse, num); o.error.Some? && (o.error.v == JNull <==> SRender(pp, parse, num).ROk?)
  ensures var o := Compute(pp, sha, parse, num); SRender(pp, parse, num).RErr? ==> o.converted == [] && o.error == Some(JStr(SRender(pp, parse, num).msg))
  ensures var o := Compute(pp, sha, parse, num); SRender(pp, parse, num).ROk? ==> o.converted == SRender(pp, parse, num).text
  ensures var o := Compute(pp, sha, parse, num); STable(pp, parse).Bad? ==> o.rowCount == 0 && o.columns == [] && o.warnings == []
  ensures var o := Compute(pp, sha, parse, num); STable(pp, parse).Table? ==> o.rowCount == |STable(pp, parse).rows| && o.columns == STable(pp, parse).columns && o.warnings == STable(pp, parse).warnings + SRender(pp, parse, num).warns
  ensures var o := Compute(pp, sha, parse, num); o.columnCount == |o.columns|
  ensures var o := Compute(pp, sha, parse, num); o.flags == [if o.error == Some(JNull) then U("TABULAR_CONVERSION_PERFORMED") else U("CONVERSION_ERROR")] + (if |o.warnings| > 0 then [U("WARNINGS_PRESENT")] else [])
{
  assert Format(Prop(pp, U("source_format")), U("csv")) == SSource(pp);
  assert Format(Prop(pp, U("target_format")), U("json")) == STarget(pp);
  assert U(";") == [59];
  assert Options(pp) == SOpts(pp);
}

method TwinCompute(pp: Opt, sha: str -> str, parse: str -> Parsed, num: str -> NumR) returns (o: Out)
  ensures o.source == SSource(pp) && o.target == STarget(pp)
  ensures o.inputSha == sha(Data(pp)) && o.outputSha == sha(o.converted)
  ensures o.error.Some? && (o.error.v == JNull <==> SRender(pp, parse, num).ROk?)
  ensures SRender(pp, parse, num).RErr? ==> o.converted == [] && o.error == Some(JStr(SRender(pp, parse, num).msg))
  ensures SRender(pp, parse, num).ROk? ==> o.converted == SRender(pp, parse, num).text
  ensures STable(pp, parse).Bad? ==> o.rowCount == 0 && o.columns == [] && o.warnings == []
  ensures STable(pp, parse).Table? ==> o.rowCount == |STable(pp, parse).rows| && o.columns == STable(pp, parse).columns && o.warnings == STable(pp, parse).warnings + SRender(pp, parse, num).warns
  ensures o.columnCount == |o.columns|
  ensures o.flags == [if o.error == Some(JNull) then U("TABULAR_CONVERSION_PERFORMED") else U("CONVERSION_ERROR")] + (if |o.warnings| > 0 then [U("WARNINGS_PRESENT")] else [])
  ensures SSource(pp) == U("json") && (SParse(pp, parse).PErr? || !SParse(pp, parse).v.JArr?) ==> o.converted == [] && o.rowCount == 0 && o.columns == [] && o.error.v.JStr?
  ensures SSource(pp) == U("json") && SParse(pp, parse).POk? && SParse(pp, parse).v.JArr? ==> o.rowCount == |SParse(pp, parse).v.a| && o.columns == Columns(SParse(pp, parse).v.a, [])
  ensures SSource(pp) != U("json") && |SGrid(pp)| > 0 ==> o.rowCount == |SGrid(pp)| - (if SOpts(pp).hasHeader then 1 else 0) && o.columnCount == |SGrid(pp)[0]|
  ensures SSource(pp) != U("json") && |SGrid(pp)| == 0 ==> o.rowCount == 0 && o.columnCount == 0
{
  o := Compute(pp, sha, parse, num);
  Facts(pp, sha, parse, num);
  Shape(pp, parse);
}
method TwinComputeFull(pp: Opt, sha: str -> str, parse: str -> Parsed, num: str -> NumR) returns (o: Out) { o := TwinCompute(pp, sha, parse, num); }

method AssertSpec(pp: Opt, sha: str -> str, parse: str -> Parsed, num: str -> NumR) {
  hide *;
  var o := TwinCompute(pp, sha, parse, num);
  assert o.source == SSource(pp) && o.target == STarget(pp);
  assert o.inputSha == sha(Data(pp)) && o.outputSha == sha(o.converted);
  assert o.error.Some? && (o.error.v == JNull <==> SRender(pp, parse, num).ROk?);
  assert SRender(pp, parse, num).RErr? ==> o.converted == [] && o.error == Some(JStr(SRender(pp, parse, num).msg));
  assert SRender(pp, parse, num).ROk? ==> o.converted == SRender(pp, parse, num).text;
  assert STable(pp, parse).Bad? ==> o.rowCount == 0 && o.columns == [] && o.warnings == [];
  assert STable(pp, parse).Table? ==> o.rowCount == |STable(pp, parse).rows| && o.columns == STable(pp, parse).columns && o.warnings == STable(pp, parse).warnings + SRender(pp, parse, num).warns;
  assert o.columnCount == |o.columns|;
  assert o.flags == [if o.error == Some(JNull) then U("TABULAR_CONVERSION_PERFORMED") else U("CONVERSION_ERROR")] + (if |o.warnings| > 0 then [U("WARNINGS_PRESENT")] else []);
  assert SSource(pp) == U("json") && (SParse(pp, parse).PErr? || !SParse(pp, parse).v.JArr?) ==> o.converted == [] && o.rowCount == 0 && o.columns == [] && o.error.v.JStr?;
  assert SSource(pp) == U("json") && SParse(pp, parse).POk? && SParse(pp, parse).v.JArr? ==> o.rowCount == |SParse(pp, parse).v.a| && o.columns == Columns(SParse(pp, parse).v.a, []);
  assert SSource(pp) != U("json") && |SGrid(pp)| > 0 ==> o.rowCount == |SGrid(pp)| - (if SOpts(pp).hasHeader then 1 else 0) && o.columnCount == |SGrid(pp)[0]|;
  assert SSource(pp) != U("json") && |SGrid(pp)| == 0 ==> o.rowCount == 0 && o.columnCount == 0;
}

// ---- Witnesses ----

// The RFC 4180 reader: quotes, doubled quotes, delimiters and line ends.
lemma WitnessCsv()
  ensures Csv([97, 44, 34, 98, 44, 34, 34, 10, 34, 10, 99], 44, [], [], false) == [[[97], [98, 44, 34, 10]], [[99]]]
  ensures Csv([97, 59, 10], 59, [], [], false) == [[[97], []]]
  ensures Normalize([13, 10, 13, 97]) == [10, 10, 97]
  ensures DropBlank([[[]], [[97]], [[], []]]) == [[[97]], [[], []]]
{
  var lf: str := [99];
  var nr: seq<str> := [];
  assert |lf| != 0 && nr + [lf] == [lf];
  assert Csv([], 44, lf, nr, false) == [[lf]];
  assert [99][0] == 99;
  assert [99][1..] == [];
  assert [] + [99] == [99];
  assert [] + [34] == [34];
  assert Csv([99], 44, [], [], false) == [[[99]]];
  assert [10, 99][0] == 10;
  assert [10, 99][1..] == [99];
  assert [10, 99][1] == 99;
  assert [10, 99][2..] == [];
  assert [[97]] + [[98, 44, 34, 10]] == [[97], [98, 44, 34, 10]];
  assert [98, 44, 34, 10] + [10] == [98, 44, 34, 10, 10];
  assert [98, 44, 34, 10] + [34] == [98, 44, 34, 10, 34];
  assert Csv([10, 99], 44, [98, 44, 34, 10], [[97]], false) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [34, 10, 99][0] == 34;
  assert [34, 10, 99][1..] == [10, 99];
  assert [34, 10, 99][1] == 10;
  assert [34, 10, 99][2..] == [99];
  assert [[97]] + [[98, 44, 34, 10]] == [[97], [98, 44, 34, 10]];
  assert [98, 44, 34, 10] + [34] == [98, 44, 34, 10, 34];
  assert [98, 44, 34, 10] + [34] == [98, 44, 34, 10, 34];
  assert Csv([34, 10, 99], 44, [98, 44, 34, 10], [[97]], true) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [10, 34, 10, 99][0] == 10;
  assert [10, 34, 10, 99][1..] == [34, 10, 99];
  assert [10, 34, 10, 99][1] == 34;
  assert [10, 34, 10, 99][2..] == [10, 99];
  assert [[97]] + [[98, 44, 34]] == [[97], [98, 44, 34]];
  assert [98, 44, 34] + [10] == [98, 44, 34, 10];
  assert [98, 44, 34] + [34] == [98, 44, 34, 34];
  assert Csv([10, 34, 10, 99], 44, [98, 44, 34], [[97]], true) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [34, 34, 10, 34, 10, 99][0] == 34;
  assert [34, 34, 10, 34, 10, 99][1..] == [34, 10, 34, 10, 99];
  assert [34, 34, 10, 34, 10, 99][1] == 34;
  assert [34, 34, 10, 34, 10, 99][2..] == [10, 34, 10, 99];
  assert [[97]] + [[98, 44]] == [[97], [98, 44]];
  assert [98, 44] + [34] == [98, 44, 34];
  assert [98, 44] + [34] == [98, 44, 34];
  assert Csv([34, 34, 10, 34, 10, 99], 44, [98, 44], [[97]], true) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [44, 34, 34, 10, 34, 10, 99][0] == 44;
  assert [44, 34, 34, 10, 34, 10, 99][1..] == [34, 34, 10, 34, 10, 99];
  assert [44, 34, 34, 10, 34, 10, 99][1] == 34;
  assert [44, 34, 34, 10, 34, 10, 99][2..] == [34, 10, 34, 10, 99];
  assert [[97]] + [[98]] == [[97], [98]];
  assert [98] + [44] == [98, 44];
  assert [98] + [34] == [98, 34];
  assert Csv([44, 34, 34, 10, 34, 10, 99], 44, [98], [[97]], true) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [98, 44, 34, 34, 10, 34, 10, 99][0] == 98;
  assert [98, 44, 34, 34, 10, 34, 10, 99][1..] == [44, 34, 34, 10, 34, 10, 99];
  assert [98, 44, 34, 34, 10, 34, 10, 99][1] == 44;
  assert [98, 44, 34, 34, 10, 34, 10, 99][2..] == [34, 34, 10, 34, 10, 99];
  assert [[97]] + [[]] == [[97], []];
  assert [] + [98] == [98];
  assert [] + [34] == [34];
  assert Csv([98, 44, 34, 34, 10, 34, 10, 99], 44, [], [[97]], true) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [34, 98, 44, 34, 34, 10, 34, 10, 99][0] == 34;
  assert [34, 98, 44, 34, 34, 10, 34, 10, 99][1..] == [98, 44, 34, 34, 10, 34, 10, 99];
  assert [34, 98, 44, 34, 34, 10, 34, 10, 99][1] == 98;
  assert [34, 98, 44, 34, 34, 10, 34, 10, 99][2..] == [44, 34, 34, 10, 34, 10, 99];
  assert [[97]] + [[]] == [[97], []];
  assert [] + [34] == [34];
  assert [] + [34] == [34];
  assert Csv([34, 98, 44, 34, 34, 10, 34, 10, 99], 44, [], [[97]], false) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [44, 34, 98, 44, 34, 34, 10, 34, 10, 99][0] == 44;
  assert [44, 34, 98, 44, 34, 34, 10, 34, 10, 99][1..] == [34, 98, 44, 34, 34, 10, 34, 10, 99];
  assert [44, 34, 98, 44, 34, 34, 10, 34, 10, 99][1] == 34;
  assert [44, 34, 98, 44, 34, 34, 10, 34, 10, 99][2..] == [98, 44, 34, 34, 10, 34, 10, 99];
  assert [] + [[97]] == [[97]];
  assert [97] + [44] == [97, 44];
  assert [97] + [34] == [97, 34];
  assert Csv([44, 34, 98, 44, 34, 34, 10, 34, 10, 99], 44, [97], [], false) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert [97, 44, 34, 98, 44, 34, 34, 10, 34, 10, 99][0] == 97;
  assert [97, 44, 34, 98, 44, 34, 34, 10, 34, 10, 99][1..] == [44, 34, 98, 44, 34, 34, 10, 34, 10, 99];
  assert [97, 44, 34, 98, 44, 34, 34, 10, 34, 10, 99][1] == 44;
  assert [97, 44, 34, 98, 44, 34, 34, 10, 34, 10, 99][2..] == [34, 98, 44, 34, 34, 10, 34, 10, 99];
  assert [] + [97] == [97];
  assert [] + [34] == [34];
  assert Csv([97, 44, 34, 98, 44, 34, 34, 10, 34, 10, 99], 44, [], [], false) == [[[97], [98, 44, 34, 10]], [[99]]];
  assert Csv([], 59, [], [], false) == [];
  assert [10][0] == 10;
  assert [10][1..] == [];
  assert [[97]] + [[]] == [[97], []];
  assert [] + [10] == [10];
  assert [] + [34] == [34];
  assert Csv([10], 59, [], [[97]], false) == [[[97], []]];
  assert [59, 10][0] == 59;
  assert [59, 10][1..] == [10];
  assert [59, 10][1] == 10;
  assert [59, 10][2..] == [];
  assert [] + [[97]] == [[97]];
  assert [97] + [59] == [97, 59];
  assert [97] + [34] == [97, 34];
  assert Csv([59, 10], 59, [97], [], false) == [[[97], []]];
  assert [97, 59, 10][0] == 97;
  assert [97, 59, 10][1..] == [59, 10];
  assert [97, 59, 10][1] == 59;
  assert [97, 59, 10][2..] == [10];
  assert [] + [97] == [97];
  assert [] + [34] == [34];
  assert Csv([97, 59, 10], 59, [], [], false) == [[[97], []]];
}
lemma MdRowIs(line: str, parts: seq<str>, want: seq<str>)
  requires Split(Cells(line), 124, []) == parts && |parts| == |want|
  requires forall i | 0 <= i < |parts| :: Trim(parts[i]) == want[i]
  ensures MdRow(line) == want
{ }
lemma WitnessMarkdown()
  ensures IsRule([124, 45, 45, 45, 124, 58, 45, 58, 124]) && !IsRule([124, 45, 124]) && !IsRule([124, 97, 124, 45, 124])
  ensures MdRow([32, 124, 32, 97, 32, 124, 98, 124, 32]) == [[97], [98]]
  ensures MdCell([92, 124, 10]) == [92, 92, 92, 124, 32]
{
  var a: str := [124, 45, 45, 45, 124, 58, 45, 58, 124];
  assert Cells(a) == [45, 45, 45, 124, 58, 45, 58];
  assert Split([], 124, [58, 45, 58]) == [[58, 45, 58]];
  assert [58][0] == 58;
  assert [58][1..] == [];
  assert [58, 45] + [58] == [58, 45, 58];
  assert Split([58], 124, [58, 45]) == [[58, 45, 58]];
  assert [45, 58][0] == 45;
  assert [45, 58][1..] == [58];
  assert [45, 58][1] == 58;
  assert [45, 58][2..] == [];
  assert [58] + [45] == [58, 45];
  assert Split([45, 58], 124, [58]) == [[58, 45, 58]];
  assert [58, 45, 58][0] == 58;
  assert [58, 45, 58][1..] == [45, 58];
  assert [58, 45, 58][1] == 45;
  assert [58, 45, 58][2..] == [58];
  assert [] + [58] == [58];
  assert Split([58, 45, 58], 124, []) == [[58, 45, 58]];
  assert [124, 58, 45, 58][0] == 124;
  assert [124, 58, 45, 58][1..] == [58, 45, 58];
  assert [124, 58, 45, 58][1] == 58;
  assert [124, 58, 45, 58][2..] == [45, 58];
  assert [45, 45, 45] + [124] == [45, 45, 45, 124];
  assert Split([124, 58, 45, 58], 124, [45, 45, 45]) == [[45, 45, 45], [58, 45, 58]];
  assert [45, 124, 58, 45, 58][0] == 45;
  assert [45, 124, 58, 45, 58][1..] == [124, 58, 45, 58];
  assert [45, 124, 58, 45, 58][1] == 124;
  assert [45, 124, 58, 45, 58][2..] == [58, 45, 58];
  assert [45, 45] + [45] == [45, 45, 45];
  assert Split([45, 124, 58, 45, 58], 124, [45, 45]) == [[45, 45, 45], [58, 45, 58]];
  assert [45, 45, 124, 58, 45, 58][0] == 45;
  assert [45, 45, 124, 58, 45, 58][1..] == [45, 124, 58, 45, 58];
  assert [45, 45, 124, 58, 45, 58][1] == 45;
  assert [45, 45, 124, 58, 45, 58][2..] == [124, 58, 45, 58];
  assert [45] + [45] == [45, 45];
  assert Split([45, 45, 124, 58, 45, 58], 124, [45]) == [[45, 45, 45], [58, 45, 58]];
  assert [45, 45, 45, 124, 58, 45, 58][0] == 45;
  assert [45, 45, 45, 124, 58, 45, 58][1..] == [45, 45, 124, 58, 45, 58];
  assert [45, 45, 45, 124, 58, 45, 58][1] == 45;
  assert [45, 45, 45, 124, 58, 45, 58][2..] == [45, 124, 58, 45, 58];
  assert [] + [45] == [45];
  assert Split([45, 45, 45, 124, 58, 45, 58], 124, []) == [[45, 45, 45], [58, 45, 58]];
  assert Split(Cells(a), 124, []) == [[45, 45, 45], [58, 45, 58]];
  MdRowIs(a, [[45, 45, 45], [58, 45, 58]], [[45, 45, 45], [58, 45, 58]]);
  var x: str := [45, 45, 45];
  var y: str := [58, 45, 58];
  assert y[1..] == [45, 58] && y[1..][..1] == [45];
  assert RuleCell(x) && RuleCell(y);
  var b: str := [124, 45, 124];
  assert Cells(b) == [45];
  assert Split([], 124, [45]) == [[45]];
  assert [45][0] == 45;
  assert [45][1..] == [];
  assert [] + [45] == [45];
  assert Split([45], 124, []) == [[45]];
  MdRowIs(b, [[45]], [[45]]);
  var c: str := [124, 97, 124, 45, 124];
  assert Cells(c) == [97, 124, 45];
  assert Split([], 124, [45]) == [[45]];
  assert [45][0] == 45;
  assert [45][1..] == [];
  assert [] + [45] == [45];
  assert Split([45], 124, []) == [[45]];
  assert [124, 45][0] == 124;
  assert [124, 45][1..] == [45];
  assert [124, 45][1] == 45;
  assert [124, 45][2..] == [];
  assert [97] + [124] == [97, 124];
  assert Split([124, 45], 124, [97]) == [[97], [45]];
  assert [97, 124, 45][0] == 97;
  assert [97, 124, 45][1..] == [124, 45];
  assert [97, 124, 45][1] == 124;
  assert [97, 124, 45][2..] == [45];
  assert [] + [97] == [97];
  assert Split([97, 124, 45], 124, []) == [[97], [45]];
  assert Split(Cells(c), 124, []) == [[97], [45]];
  MdRowIs(c, [[97], [45]], [[97], [45]]);
  assert !RuleCell([97]) by { assert !Dashes([97]) by { assert [97][0] != 45; } }
  assert MdRow(c)[0] == [97] && !RuleCell(MdRow(c)[0]);
  var d: str := [32, 124, 32, 97, 32, 124, 98, 124, 32];
  assert TrimLeft(d) == [124, 32, 97, 32, 124, 98, 124, 32];
  assert StripLead(d) == [32, 97, 32, 124, 98, 124, 32];
  assert Cells(d) == [32, 97, 32, 124, 98];
  assert Split([], 124, [98]) == [[98]];
  assert [98][0] == 98;
  assert [98][1..] == [];
  assert [] + [98] == [98];
  assert Split([98], 124, []) == [[98]];
  assert [124, 98][0] == 124;
  assert [124, 98][1..] == [98];
  assert [124, 98][1] == 98;
  assert [124, 98][2..] == [];
  assert [32, 97, 32] + [124] == [32, 97, 32, 124];
  assert Split([124, 98], 124, [32, 97, 32]) == [[32, 97, 32], [98]];
  assert [32, 124, 98][0] == 32;
  assert [32, 124, 98][1..] == [124, 98];
  assert [32, 124, 98][1] == 124;
  assert [32, 124, 98][2..] == [98];
  assert [32, 97] + [32] == [32, 97, 32];
  assert Split([32, 124, 98], 124, [32, 97]) == [[32, 97, 32], [98]];
  assert [97, 32, 124, 98][0] == 97;
  assert [97, 32, 124, 98][1..] == [32, 124, 98];
  assert [97, 32, 124, 98][1] == 32;
  assert [97, 32, 124, 98][2..] == [124, 98];
  assert [32] + [97] == [32, 97];
  assert Split([97, 32, 124, 98], 124, [32]) == [[32, 97, 32], [98]];
  assert [32, 97, 32, 124, 98][0] == 32;
  assert [32, 97, 32, 124, 98][1..] == [97, 32, 124, 98];
  assert [32, 97, 32, 124, 98][1] == 97;
  assert [32, 97, 32, 124, 98][2..] == [32, 124, 98];
  assert [] + [32] == [32];
  assert Split([32, 97, 32, 124, 98], 124, []) == [[32, 97, 32], [98]];
  assert Split(Cells(d), 124, []) == [[32, 97, 32], [98]];
  assert TrimLeft([32, 97, 32]) == [97, 32];
  MdRowIs(d, [[32, 97, 32], [98]], [[97], [98]]);
  var m: str := [92, 124, 10];
  assert Replace(m, 92, [92, 92]) == [92, 92, 124, 10];
  assert Replace([92, 92, 124, 10], 124, [92, 124]) == [92, 92, 92, 124, 10];
}
lemma WitnessQuoting()
  ensures CsvField([97, 34], 44) == [34, 97, 34, 34, 34] && CsvField([44], 44) == [34, 44, 34] && CsvField([44], 59) == [44] && CsvField([10], 44) == [34, 10, 34]
  ensures CellText(V(JNull)) == [] && CellText(Fn(U("constructor"))) == U("function Object() { [native code] }")
{ }
lemma WitnessNumbers()
  ensures Decimal([45, 49, 46, 53, 101, 43, 50]) && Decimal([46, 53]) && Decimal([43, 55])
  ensures !Decimal([49, 46]) && !Decimal([]) && !Decimal([49, 101]) && !Decimal([48, 120, 49]) && !Decimal([45]) && !Decimal([49, 32])
{ }
lemma WitnessHeaders()
  ensures Nat(0) == [48] && Nat(107) == [49, 48, 55]
  ensures Dedupe([[97], [], [97]], 0, map[]).columns == [[97], U("column_2"), [97, 95, 50]]
{
  var h: seq<str> := [[97], [], [97]];
  var c2: str := U("column_2");
  assert Nat(2) == [50];
  assert ColName([], 1) == c2;
  var m1: map<str, int> := map[][[97] := 1];
  var m2 := m1[c2 := 1];
  assert c2 != [97] && |c2| == 8;
  assert h[1..] == [[], [97]] && h[1..][1..] == [[97]] && h[1..][1..][1..] == [];
  assert Lookup(map[], [97]) == 0 && Lookup(m1, c2) == 0 && Lookup(m2, [97]) == 1;
  assert [97] + U("_") + Nat(2) == [97, 95, 50];
  assert Dedupe([[97]], 2, m2).columns == [[97, 95, 50]];
  assert Dedupe([[], [97]], 1, m1).columns == [c2, [97, 95, 50]];
}
lemma WitnessPretty()
  ensures Pretty(JNum(U("Infinity")), 0) == U("null") && Pretty(JNum(U("-Infinity")), 0) == U("null") && Pretty(JNum([49]), 0) == [49]
{ }
lemma WitnessArrayItem()
  ensures ArrCell([JNull], [48]) == V(JNull) && ArrCell([], [48]) == V(JStr([]))
  ensures ArrCell([], U("length")) == V(JNum([48])) && ArrCell([], U("constructor")) == Fn(U("Array")) && ArrCell([], U("push")) == Fn(U("push"))
{ }
// Added after a first mistake-test pass showed gaps.
lemma WitnessRules(num: str -> NumR)
  ensures IsSpace(13) && IsSpace(9) && !IsSpace(14)
  ensures !Decimal([97]) && !Decimal([43, 97])
  ensures CellVal(V(JStr([49])), false, num) == COk(V(JStr([49])), [])
  ensures InsertIndex([([49], V(JNull))], [50], V(JNull)) == [([49], V(JNull)), ([50], V(JNull))]
  ensures |RaggedWarnings([[[97], [98]]], 0, 1)| == 1
{
  assert Sign([97]) == [97];
  assert Sign([43, 97]) == [97] by { assert [43, 97][1..] == [97]; }
  var k1: str := [49];
  var k2: str := [50];
  assert k1[..0] == [] && k2[..0] == [];
  assert IsIndex(k1) && IsIndex(k2) && Val(k1) == 1 && Val(k2) == 2;
  var g: seq<seq<str>> := [[[97], [98]]];
  assert |g[0]| == 2;
  assert RaggedWarnings(g, 1, 1) == [];
}
lemma WitnessKeys()
  ensures Set(Set(Set([], [98], V(JNull)), [49, 48], V(JNull)), [50], V(JNull)) == [([50], V(JNull)), ([49, 48], V(JNull)), ([98], V(JNull))]
  ensures Set([], U("__proto__"), V(JStr([]))) == []
{ }
lemma WitnessRender()
  ensures Lines([Row([([97], V(JStr([49])))])], [[97]], false, x => NotFinite, false, 44) == LOk([[49]], [])
  ensures Block(91, 93, [], 0) == [91, 93] && Block(91, 93, [[49], [50]], 0) == [91, 10, 32, 32, 49, 44, 10, 32, 32, 50, 10, 93]
  ensures NonEmpty([97], [], [10]) == [97] && NonEmpty([97], [98], [10]) == [97, 10, 98]
{
  var r := Row([([97], V(JStr([49])))]);
  assert Read(r, [97]) == V(JStr([49]));
  var cols: seq<str> := [[97]];
  assert cols[1..] == [];
  assert CsvField([49], 44) == [49];
  assert Texts(r, cols, false, x => NotFinite, false, 44) == LOk([[49]], []);
  assert Join([[49]], [44]) == [49];
  var rows := [r];
  assert rows[1..] == [];
  assert Repeat(32, 2) == [32, 32] && Repeat(32, 0) == [];
  var none: seq<str> := [];
  assert Block(91, 93, none, 0) == [91, 93];
  var items: seq<str> := [[49], [50]];
  assert items[1..] == [[50]];
  assert Join(items, [44, 10, 32, 32]) == [49, 44, 10, 32, 32, 50];
  assert [44, 10] + Repeat(32, 2) == [44, 10, 32, 32];
  assert [91, 10] + [32, 32] + [49, 44, 10, 32, 32, 50] + [10] + [] + [93] == [91, 10, 32, 32, 49, 44, 10, 32, 32, 50, 10, 93];
  assert Block(91, 93, items, 0) == [91, 10, 32, 32, 49, 44, 10, 32, 32, 50, 10, 93];
  var one: seq<str> := [[97]];
  var two: seq<str> := [[97], [98]];
  assert Join(one, [10]) == [97];
  assert Join(two, [10]) == [97, 10, 98];
  assert one + [] == one;
}
