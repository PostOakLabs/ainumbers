// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// ---- art-508 compute() ----

const MaxSafe: int := 9007199254740991
predicate NonEmpty(v: Opt) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
function Str(v: Opt, fallback: str): str { if NonEmpty(v) then Trim(v.v.s) else fallback }
function Arr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
predicate Given(v: Opt) { v.Some? && !v.v.JNull? }
function TypeOf(v: Opt): str {
  if v.None? then U("undefined") else match v.v
    case JBool(_) => U("boolean")
    case JNum(_, _) => U("number")
    case JStr(_) => U("string")
    case _ => U("object")
}
predicate ProtoName(s: str) {
  s in {U("__proto__"), U("constructor"), U("toString"), U("valueOf"), U("hasOwnProperty"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toLocaleString"),
    U("__defineGetter__"), U("__defineSetter__"), U("__lookupGetter__"), U("__lookupSetter__")}
}

// ---- parseAmount ----

datatype Parsed = Parsed(ok: bool, minor: int, reason: str, vtype: str)
function Bad(reason: str, vtype: str): Parsed { Parsed(false, 0, reason, vtype) }
predicate Digit(c: int) { 48 <= c <= 57 }
predicate Digits(s: str) { |s| > 0 && forall i | 0 <= i < |s| :: Digit(s[i]) }
function NatVal(s: str): int decreases |s| { if |s| == 0 then 0 else NatVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
function Strip(s: str): str decreases |s| { if |s| == 0 then [] else (if s[0] == 44 || s[0] == 32 then [] else [s[0]]) + Strip(s[1..]) }
function IndexOf(s: str, c: int): int decreases |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var r := IndexOf(s[1..], c); if r < 0 then -1 else r + 1 }
// /^-?\d+(\.\d{1,2})?$/ then whole * 100 + frac
function Decimal(s: str, vtype: str): Parsed {
  var neg := |s| > 0 && s[0] == 45;
  var body := if neg then s[1..] else s;
  var p := IndexOf(body, 46);
  var whole := if 0 <= p <= |body| then body[..p] else body;
  var fr := if 0 <= p < |body| then body[p + 1..] else [];
  if !(Digits(whole) && (p < 0 || (Digits(fr) && |fr| <= 2))) then Bad(U("not a decimal amount with at most two decimal places"), vtype)
  else
    var w := NatVal(whole);
    if w > MaxSafe then Bad(U("exceeds the safe integer range"), vtype)
    else
      var minor := w * 100 + (if |fr| == 0 then 0 else if |fr| == 1 then NatVal(fr) * 10 else NatVal(fr));
      if minor > MaxSafe || minor < -MaxSafe then Bad(U("exceeds the safe integer range in minor units"), vtype)
      else Parsed(true, if neg then -minor else minor, [], vtype)
}
const REDACTED: str := U("[redacted:")
function ParseAmount(v: Opt, minorMode: bool): Parsed {
  if v.Some? && v.v.JStr? && REDACTED <= v.v.s then
    var s := v.v.s;
    var t := if |s| - 1 >= |REDACTED| then s[|REDACTED|..|s| - 1] else [];
    Bad(if minorMode then U("expected a safe integer number of minor units")
        else if t == U("string") || t == U("number") then U("not a decimal amount with at most two decimal places")
        else U("expected a decimal amount, got ") + t, t)
  else if v.None? || v.v.JNull? || (v.v.JStr? && |v.v.s| == 0) then Bad(U("absent"), TypeOf(v))
  else if minorMode then
    (if v.v.JNum? && v.v.r == v.v.r.Floor as real && -MaxSafe <= v.v.r.Floor <= MaxSafe then Parsed(true, v.v.r.Floor, [], TypeOf(v))
     else Bad(U("expected a safe integer number of minor units"), TypeOf(v)))
  else if !v.v.JNum? && !v.v.JStr? then Bad(U("expected a decimal amount, got ") + TypeOf(v), TypeOf(v))
  else
    var s := Strip(Trim(if v.v.JNum? then v.v.t else v.v.s));
    if |s| == 0 then Bad(U("absent"), TypeOf(v)) else Decimal(s, TypeOf(v))
}

// ---- mapping ----

// MONEY_MEASURES, in order; index 0..4.
const MEASURES: seq<str> := [U("gross_premium"), U("brokerage"), U("coverholder_commission"), U("ceded"), U("net")]
const OTHERS: seq<str> := [U("policy_ref"), U("period"), U("inception_date"), U("currency"), U("sum_insured")]
datatype Col = Col(set_: bool, name: str)
function ColOf(m: Opt, key: str): Col { var v := Prop(m, key); if NonEmpty(v) then Col(true, Trim(v.v.s)) else Col(false, []) }
function Strings(a: seq<J>): seq<str> decreases |a| { if |a| == 0 then [] else (if NonEmpty(Some(a[0])) then [Trim(a[0].s)] else []) + Strings(a[1..]) }
datatype Mapping = Mapping(money: seq<Col>, ref: Col, period: Col, inception: Col, currency: Col, sum: Col, taxes: seq<str>)
function ReadMapping(pp: Opt): Mapping {
  var m := Prop(pp, U("field_mapping"));
  var t := Prop(m, U("taxes"));
  Mapping(seq(5, i requires 0 <= i < 5 => ColOf(m, MEASURES[i])), ColOf(m, U("policy_ref")), ColOf(m, U("period")), ColOf(m, U("inception_date")), ColOf(m, U("currency")), ColOf(m, U("sum_insured")),
    if NonEmpty(t) then [Trim(t.v.s)] else Strings(Arr(t)))
}
function Names(c: seq<Col>): seq<str> decreases |c| { if |c| == 0 then [] else (if c[0].set_ then [c[0].name] else []) + Names(c[1..]) }
// The mapped columns in the order of the mapping object, then the tax columns.
function MappedColumns(m: Mapping): seq<str> { Names(m.money + [m.ref, m.period, m.inception, m.currency, m.sum]) + m.taxes }
predicate MappingSupplied(m: Mapping) { |MappedColumns(m)| > 0 }

// ---- rows ----

datatype Rej = Rej(where: str, column: O, reason: str, vtype: str)
datatype Amount = Amount(v: int, rej: seq<Rej>, absent: seq<str>)
function Cell(row: Opt, col: Col, key: str, line: int, minorMode: bool): Amount {
  if !col.set_ then Amount(0, [], []) else
  var p := ParseAmount(Prop(row, col.name), minorMode);
  Amount(p.minor, if p.ok then [] else [Rej(U("rows[") + IntStr(line) + U("].") + key, OStr(col.name), p.reason, p.vtype)], if p.ok then [] else [key])
}
datatype Taxes = Taxes(cols: seq<(str, int)>, rej: seq<Rej>, absent: seq<str>)
function RowTaxes(row: Opt, cols: seq<str>, line: int, minorMode: bool): Taxes decreases |cols| {
  if |cols| == 0 then Taxes([], [], []) else
  var p := ParseAmount(Prop(row, cols[0]), minorMode);
  var r := RowTaxes(row, cols[1..], line, minorMode);
  Taxes([(cols[0], p.minor)] + r.cols,
    (if p.ok then [] else [Rej(U("rows[") + IntStr(line) + U("].taxes"), OStr(cols[0]), p.reason, p.vtype)]) + r.rej,
    (if p.ok then [] else [U("taxes:") + cols[0]]) + r.absent)
}
function TaxTotal(c: seq<(str, int)>): int decreases |c| { if |c| == 0 then 0 else c[0].1 + TaxTotal(c[1..]) }
function TextCell(row: Opt, col: Col): Col { if col.set_ then ColOf(row, col.name) else Col(false, []) }
function MoneyCol(m: Mapping, k: int): Col { if 0 <= k < |m.money| then m.money[k] else Col(false, []) }
datatype Row = Row(line: int, currency: str, v: seq<int>, sum: int, taxes: seq<(str, int)>, tax: int, ref: Col, period: Col, inception: Col, incType: str, absent: seq<str>, rej: seq<Rej>, unmapped: nat)
function CountUnmapped(o: seq<(str, J)>, cols: seq<str>): nat decreases |o| { if |o| == 0 then 0 else (if o[0].0 in cols then 0 else 1) + CountUnmapped(o[1..], cols) }
function ReadRow(raw: J, i: nat, m: Mapping, minorMode: bool, defaultCurrency: str, upper: str -> str): Row {
  var row := if raw.JObj? then Some(raw) else Some(JObj([]));
  var line := i + 1;
  var ccy := if m.currency.set_ && NonEmpty(Prop(row, m.currency.name)) then upper(Trim(Prop(row, m.currency.name).v.s)) else defaultCurrency;
  var c0 := Cell(row, MoneyCol(m, 0), MEASURES[0], line, minorMode) ;
  var c1 := Cell(row, MoneyCol(m, 1), MEASURES[1], line, minorMode);
  var c2 := Cell(row, MoneyCol(m, 2), MEASURES[2], line, minorMode);
  var c3 := Cell(row, MoneyCol(m, 3), MEASURES[3], line, minorMode);
  var c4 := Cell(row, MoneyCol(m, 4), MEASURES[4], line, minorMode);
  var t := RowTaxes(row, m.taxes, line, minorMode);
  var s := Cell(row, m.sum, U("sum_insured"), line, minorMode);
  var ref := TextCell(row, m.ref);
  var per := TextCell(row, m.period);
  var inc := TextCell(row, m.inception);
  var absent := c0.absent + c1.absent + c2.absent + c3.absent + c4.absent + t.absent + s.absent
    + (if m.ref.set_ && !ref.set_ then [U("policy_ref")] else [])
    + (if m.period.set_ && !per.set_ then [U("period")] else [])
    + (if m.inception.set_ && !inc.set_ then [U("inception_date")] else []);
  Row(line, ccy, [c0.v, c1.v, c2.v, c3.v, c4.v], s.v, t.cols, TaxTotal(t.cols), ref, per, inc, if m.inception.set_ then TypeOf(Prop(row, m.inception.name)) else [],
    absent, c0.rej + c1.rej + c2.rej + c3.rej + c4.rej + t.rej + s.rej, CountUnmapped(row.v.o, MappedColumns(m)))
}

// ---- authority ----

datatype Auth = Auth(supplied: bool, start: Col, end: Col, permitted: seq<str>, aggBasis: str, perBasis: str, agg: Parsed, aggGiven: bool, per: Parsed, perGiven: bool, limitCurrency: Col)
function UpperStrings(a: seq<J>, upper: str -> str): seq<str> decreases |a| { if |a| == 0 then [] else (if NonEmpty(Some(a[0])) then [upper(Trim(a[0].s))] else []) + UpperStrings(a[1..], upper) }
function ReadAuth(pp: Opt, m: Mapping, minorMode: bool, upper: str -> str): Auth {
  var raw := Prop(pp, U("binding_authority"));
  var a := if raw.Some? && raw.v.JObj? then raw else Some(JObj([]));
  var lc := Prop(a, U("limit_currency"));
  Auth(raw.Some? && raw.v.JObj? && |raw.v.o| > 0, ColOf(a, U("period_start")), ColOf(a, U("period_end")),
    UpperStrings(Arr(Prop(a, U("permitted_currencies"))), upper),
    Str(Prop(a, U("aggregate_basis")), U("gross_premium")),
    Str(Prop(a, U("per_risk_basis")), if m.sum.set_ then U("sum_insured") else U("gross_premium")),
    ParseAmount(Prop(a, U("aggregate_limit")), minorMode), Given(Prop(a, U("aggregate_limit"))),
    ParseAmount(Prop(a, U("per_risk_limit")), minorMode), Given(Prop(a, U("per_risk_limit"))),
    if NonEmpty(lc) then Col(true, upper(Trim(lc.v.s))) else Col(false, []))
}
function AuthRej(a: Auth): seq<Rej> {
  (if a.supplied && a.aggGiven && !a.agg.ok then [Rej(U("binding_authority.aggregate_limit"), ONull, a.agg.reason, a.agg.vtype)] else [])
  + (if a.supplied && a.perGiven && !a.per.ok then [Rej(U("binding_authority.per_risk_limit"), ONull, a.per.reason, a.per.vtype)] else [])
}
// values[per_risk_basis], or 0 for any other word.
function Measure(r: Row, basis: str): int {
  if basis == U("sum_insured") then r.sum
  else if |r.v| == 5 then
    (if basis == MEASURES[0] then r.v[0] else if basis == MEASURES[1] then r.v[1] else if basis == MEASURES[2] then r.v[2]
     else if basis == MEASURES[3] then r.v[3] else if basis == MEASURES[4] then r.v[4] else 0)
  else 0
}

predicate Before(a: str, b: str) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && Before(a[1..], b[1..]))) }
// /^\d{4}-\d{2}-\d{2}$/
predicate IsoDate(s: str) {
  |s| == 10 && s[4] == 45 && s[7] == 45 && Digit(s[0]) && Digit(s[1]) && Digit(s[2]) && Digit(s[3]) && Digit(s[5]) && Digit(s[6]) && Digit(s[8]) && Digit(s[9])
}
datatype Scope = Scope(line: int, ref: Col, reason: str, currency: str, date: Col)
function OutOfScope(r: Row, a: Auth): seq<Scope> {
  (if |a.permitted| > 0 && r.currency !in a.permitted then [Scope(r.line, r.ref, U("currency_not_permitted"), r.currency, Col(false, []))] else [])
  + (if r.inception.set_ && IsoDate(r.inception.name) then
      (if a.start.set_ && Before(r.inception.name, a.start.name) then [Scope(r.line, r.ref, U("before_authority_period"), r.currency, r.inception)]
       else if a.end.set_ && Before(a.end.name, r.inception.name) then [Scope(r.line, r.ref, U("after_authority_period"), r.currency, r.inception)] else [])
     else [])
}
function DateRej(r: Row, m: Mapping): seq<Rej> {
  if r.inception.set_ && !IsoDate(r.inception.name) then
    [Rej(U("rows[") + IntStr(r.line) + U("].inception_date"), OStr(m.inception.name), U("not an ISO calendar date of the form YYYY-MM-DD, so it could not be compared against the authority period"), r.incType)]
  else []
}
datatype Breach = Breach(aggregate: bool, line: int, ref: Col, currency: str, basis: str, measured: int, limit: int)
function PerRisk(rows: seq<Row>, a: Auth): seq<Breach> decreases |rows| {
  if |rows| == 0 then [] else
  (if a.per.ok && Measure(rows[0], a.perBasis) > a.per.minor then [Breach(false, rows[0].line, rows[0].ref, rows[0].currency, a.perBasis, Measure(rows[0], a.perBasis), a.per.minor)] else [])
  + PerRisk(rows[1..], a)
}

// ---- footing by currency ----

datatype Totals = Totals(currency: str, lines: nat, v: seq<int>, taxes: int, byCol: seq<(str, int)>)
function At(r: Row, k: int): int { if 0 <= k < |r.v| then r.v[k] else 0 }
function SumM(rows: seq<Row>, ccy: str, k: int): int decreases |rows| { if |rows| == 0 then 0 else (if rows[0].currency == ccy then At(rows[0], k) else 0) + SumM(rows[1..], ccy, k) }
function SumTax(rows: seq<Row>, ccy: str): int decreases |rows| { if |rows| == 0 then 0 else (if rows[0].currency == ccy then rows[0].tax else 0) + SumTax(rows[1..], ccy) }
function Count(rows: seq<Row>, ccy: str): nat decreases |rows| { if |rows| == 0 then 0 else (if rows[0].currency == ccy then 1 else 0) + Count(rows[1..], ccy) }
function ColSum(c: seq<(str, int)>, col: str): int decreases |c| { if |c| == 0 then 0 else (if c[0].0 == col then c[0].1 else 0) + ColSum(c[1..], col) }
function SumCol(rows: seq<Row>, ccy: str, col: str): int decreases |rows| { if |rows| == 0 then 0 else (if rows[0].currency == ccy then ColSum(rows[0].taxes, col) else 0) + SumCol(rows[1..], ccy, col) }
// Distinct values in order of first appearance.
function Distinct(s: seq<str>): seq<str> decreases |s| { if |s| == 0 then [] else var d := Distinct(s[..|s| - 1]); if s[|s| - 1] in d then d else d + [s[|s| - 1]] }
function Insert(x: str, s: seq<str>): seq<str> decreases |s| { if |s| == 0 then [x] else if Before(s[0], x) then [s[0]] + Insert(x, s[1..]) else [x] + s }
function Sort(s: seq<str>): seq<str> decreases |s| { if |s| == 0 then [] else Insert(s[0], Sort(s[1..])) }
function CcyList(rows: seq<Row>): seq<str> decreases |rows| { if |rows| == 0 then [] else [rows[0].currency] + CcyList(rows[1..]) }
function Currencies(rows: seq<Row>): seq<str> { Distinct(CcyList(rows)) }
function TotalsFor(rows: seq<Row>, ccy: str, taxCols: seq<str>): Totals {
  var cols := Sort(Distinct(taxCols));
  Totals(ccy, Count(rows, ccy), [SumM(rows, ccy, 0), SumM(rows, ccy, 1), SumM(rows, ccy, 2), SumM(rows, ccy, 3), SumM(rows, ccy, 4)], SumTax(rows, ccy),
    seq(|cols|, i requires 0 <= i < |cols| => (cols[i], SumCol(rows, ccy, cols[i]))))
}
function NetOf(t: Totals): int { if |t.v| == 5 then t.v[0] - (t.v[1] + t.v[2] + t.v[3] + t.taxes) else 0 }
function FindTotals(t: seq<Totals>, ccy: str): int decreases |t| { if |t| == 0 then -1 else if t[0].currency == ccy then 0 else var r := FindTotals(t[1..], ccy); if r < 0 then -1 else r + 1 }

// ---- aggregate utilisation ----

datatype Agg = Agg(assessed: bool, why: int, basis: str, currency: Col, limit: Col, limitV: int, consumed: int, bp: int, hasBp: bool, breached: bool, outside: bool)
function TruncDiv(a: int, b: int): int requires b > 0 { if a >= 0 then a / b else -((-a) / b) }
// b[aggregate_basis] on a currency bucket.
function Consumed(t: Totals, basis: str): int {
  if basis == U("taxes") then t.taxes else if basis == U("line_count") then t.lines
  else if |t.v| == 5 then
    (if basis == MEASURES[0] then t.v[0] else if basis == MEASURES[1] then t.v[1] else if basis == MEASURES[2] then t.v[2]
     else if basis == MEASURES[3] then t.v[3] else if basis == MEASURES[4] then t.v[4] else 0)
  else 0
}
function Aggregate(a: Auth, totals: seq<Totals>): Agg {
  var limit := if a.agg.ok then a.agg.minor else 0;
  var lc := if a.limitCurrency.set_ then a.limitCurrency else if |totals| == 1 then Col(true, totals[0].currency) else Col(false, []);
  if !a.agg.ok then Agg(false, 0, a.aggBasis, a.limitCurrency, Col(false, []), 0, 0, 0, false, false, false)
  else if !lc.set_ then Agg(false, 1, a.aggBasis, a.limitCurrency, Col(true, []), limit, 0, 0, false, false, false)
  else
    var k := FindTotals(totals, lc.name);
    var found := 0 <= k < |totals|;
    var consumed := if found then Consumed(totals[k], a.aggBasis) else 0;
    var product := consumed * 10000;
    var hasBp := limit > 0 && -MaxSafe <= product <= MaxSafe;
    Agg(true, if found then 3 else 2, a.aggBasis, lc, Col(true, []), limit, consumed, if limit > 0 && -MaxSafe <= product <= MaxSafe then TruncDiv(product, limit) else 0, hasBp, consumed > limit,
      found && (a.aggBasis == U("currency") || a.aggBasis == U("taxes_by_column") || ProtoName(a.aggBasis)))
}

// ---- asserted totals ----

datatype Diff = Diff(currency: str, measure: Col, inRows: bool, recomputed: int, asserted: int, hasAsserted: bool)
const ASSERTABLE: seq<str> := MEASURES + [U("taxes")]
function Recomputed(totals: seq<Totals>, ccy: str, m: int): int {
  var k := FindTotals(totals, ccy);
  if !(0 <= k < |totals|) || |totals[k].v| != 5 then 0
  else if m == 4 then NetOf(totals[k]) else if m == 5 then totals[k].taxes else if 0 <= m < 4 then totals[k].v[m] else 0
}
datatype Cmp = Cmp(diff: seq<Diff>, rej: seq<Rej>)
function OneAsserted(a: Opt, i: int, ccy: str, m: nat, totals: seq<Totals>, minorMode: bool): Cmp requires m <= 6 decreases 6 - m {
  if m == 6 then Cmp([], []) else
  var v := Prop(a, ASSERTABLE[m]);
  var r := OneAsserted(a, i, ccy, m + 1, totals, minorMode);
  if !Given(v) then r else
  var p := ParseAmount(v, minorMode);
  Cmp([Diff(ccy, Col(true, ASSERTABLE[m]), 0 <= FindTotals(totals, ccy) < |totals|, Recomputed(totals, ccy, m), p.minor, true)] + r.diff,
    (if p.ok then [] else [Rej(U("asserted_totals[") + IntStr(i) + U("].") + ASSERTABLE[m], ONull, p.reason, p.vtype)]) + r.rej)
}
datatype Rows2 = Rows2(diff: seq<Diff>, rej: seq<Rej>, seen: seq<str>)
function AllAsserted(a: seq<J>, i: nat, totals: seq<Totals>, minorMode: bool, defaultCurrency: str, upper: str -> str, acc: Rows2): Rows2 requires i <= |a| decreases |a| - i {
  if i == |a| then acc else
  var x := if a[i].JObj? then Some(a[i]) else Some(JObj([]));
  var c := Prop(x, U("currency"));
  var ccy := if NonEmpty(c) then upper(Trim(c.v.s)) else if |totals| == 1 then totals[0].currency else defaultCurrency;
  var r := OneAsserted(x, i, ccy, 0, totals, minorMode);
  AllAsserted(a, i + 1, totals, minorMode, defaultCurrency, upper, Rows2(acc.diff + r.diff, acc.rej + r.rej, acc.seen + [ccy]))
}
function UnnamedCcy(t: seq<Totals>, seen: seq<str>): seq<Diff> decreases |t| {
  if |t| == 0 then [] else (if t[0].currency in seen then [] else [Diff(t[0].currency, Col(false, []), true, if |t[0].v| == 5 then t[0].v[0] else 0, 0, false)]) + UnnamedCcy(t[1..], seen)
}
predicate Agrees(d: Diff) { d.hasAsserted && d.recomputed == d.asserted }

// ---- population ----

datatype Absent = Absent(line: int, ref: Col, measures: seq<str>)
function AbsentLines(rows: seq<Row>): seq<Absent> decreases |rows| { if |rows| == 0 then [] else (if |rows[0].absent| > 0 then [Absent(rows[0].line, rows[0].ref, rows[0].absent)] else []) + AbsentLines(rows[1..]) }
function Refs(rows: seq<Row>): seq<str> decreases |rows| { if |rows| == 0 then [] else (if rows[0].ref.set_ then [rows[0].ref.name] else []) + Refs(rows[1..]) }
function LinesOf(rows: seq<Row>, ref: str): seq<int> decreases |rows| { if |rows| == 0 then [] else (if rows[0].ref.set_ && rows[0].ref.name == ref then [rows[0].line] else []) + LinesOf(rows[1..], ref) }
function Periods(rows: seq<Row>): seq<str> decreases |rows| { if |rows| == 0 then [] else (if rows[0].period.set_ then [rows[0].period.name] else []) + Periods(rows[1..]) }
datatype Dup = Dup(ref: str, lines: seq<int>)
function Dups(rows: seq<Row>, refs: seq<str>): seq<Dup> decreases |refs| { if |refs| == 0 then [] else (var l := LinesOf(rows, refs[0]); if |l| > 1 then [Dup(refs[0], l)] else []) + Dups(rows, refs[1..]) }
function NotIn(a: seq<str>, b: seq<str>): seq<str> decreases |a| { if |a| == 0 then [] else (if a[0] in b then [] else [a[0]]) + NotIn(a[1..], b) }

// ---- compute ----

datatype Core = Core(period: str, cls: str, label_: str, version: str, pinned: bool, minorMode: bool, mapping: Mapping, rows: seq<Row>, auth: Auth,
  totals: seq<Totals>, agg: Agg, breaches: seq<Breach>, scope: seq<Scope>, dups: seq<Dup>, observed: seq<str>, expected: seq<str>, missing: seq<str>, unexpected: seq<str>,
  absent: seq<Absent>, defect: bool, state: str, diff: seq<Diff>, rejected: seq<Rej>, unmapped: nat, mismatch: bool, flags: seq<str>)
datatype Out = Outside | Result(c: Core)

function Params(pp: Opt): Opt { if Truthy(pp) then pp else Some(JObj([])) }
predicate MinorMode(pp: Opt) { Prop(Params(pp), U("amounts_in")) == Some(JStr(U("minor_units"))) }
function DefaultCurrency(pp: Opt, upper: str -> str): str { var v := Prop(Params(pp), U("default_currency")); if NonEmpty(v) then upper(Trim(v.v.s)) else U("UNSTATED") }
function RowsOf(pp: Opt, upper: str -> str): seq<Row> {
  var a := Arr(Prop(Params(pp), U("rows")));
  var m := ReadMapping(Params(pp));
  seq(|a|, i requires 0 <= i < |a| => ReadRow(a[i], i, m, MinorMode(pp), DefaultCurrency(pp, upper), upper))
}
predicate HasAsserted(pp: Opt) { Given(Prop(Params(pp), U("asserted_totals"))) }
function AssertedList(pp: Opt): seq<J> { var v := Prop(Params(pp), U("asserted_totals")); if !Given(v) then [] else if v.v.JArr? then v.v.a else [v.v] }
function Concat<T>(s: seq<seq<T>>): seq<T> decreases |s| { if |s| == 0 then [] else s[0] + Concat(s[1..]) }
predicate Mismatch(t: seq<Totals>, netMapped: bool) { netMapped && exists i | 0 <= i < |t| :: |t[i].v| == 5 && t[i].v[4] - NetOf(t[i]) != 0 }
function State(asserted: bool, diff: seq<Diff>): str {
  if !asserted then U("recompute_only")
  else if (forall i | 0 <= i < |diff| :: Agrees(diff[i])) && (exists i | 0 <= i < |diff| :: diff[i].hasAsserted) then U("matches") else U("differs")
}
function Flags(state: str, breach: bool, defect: bool, scope: bool, mismatch: bool, authority: bool, pinned: bool, mapped: bool, norows: bool, rejected: bool, unmapped: bool): seq<str> {
  [U("BDX_RECOMPUTED")]
  + [if state == U("recompute_only") then U("BDX_RECOMPUTE_ONLY") else if state == U("matches") then U("BDX_TOTALS_MATCH") else U("BDX_TOTALS_DIFFER")]
  + (if breach then [U("BDX_AUTHORITY_BREACH")] else []) + (if defect then [U("BDX_POPULATION_DEFECT")] else []) + (if scope then [U("BDX_OUT_OF_SCOPE_LINES")] else [])
  + (if mismatch then [U("BDX_NET_INTERNAL_MISMATCH")] else []) + (if !authority then [U("BDX_AUTHORITY_NOT_SUPPLIED")] else []) + (if !pinned then [U("BDX_STANDARD_NOT_PINNED")] else [])
  + (if !mapped then [U("BDX_MAPPING_ABSENT")] else []) + (if norows then [U("BDX_NO_ROWS")] else []) + (if rejected then [U("BDX_INPUTS_REJECTED")] else [])
  + (if unmapped then [U("BDX_UNMAPPED_COLUMNS_PRESENT")] else []) + (if breach || defect || state == U("differs") || mismatch then [U("ESCALATION_RAISED")] else [])
}
function SumUnmapped(rows: seq<Row>): nat decreases |rows| { if |rows| == 0 then 0 else rows[0].unmapped + SumUnmapped(rows[1..]) }

// Names that would reach Object.prototype members in the tool.
predicate IsOutside(m: Mapping, rows: seq<Row>, a: Auth) {
  (exists i | 0 <= i < |MappedColumns(m)| :: ProtoName(MappedColumns(m)[i]))
  || (exists i | 0 <= i < |rows| :: ProtoName(rows[i].currency) || (rows[i].ref.set_ && ProtoName(rows[i].ref.name)))
  || ProtoName(a.perBasis)
}
// upper is String.prototype.toUpperCase, a parameter.
function Compute(pp: Opt, upper: str -> str): Out {
  var p := Params(pp);
  var m := ReadMapping(p);
  var rows := RowsOf(pp, upper);
  var auth := ReadAuth(p, m, MinorMode(pp), upper);
  var ccys := Currencies(rows);
  var totals := seq(|ccys|, i requires 0 <= i < |ccys| => TotalsFor(rows, ccys[i], m.taxes));
  var agg := Aggregate(auth, totals);
  if IsOutside(m, rows, auth) || agg.outside then Outside else
  var breaches := PerRisk(rows, auth) + (if agg.assessed && agg.breached then [Breach(true, 0, Col(false, []), agg.currency.name, agg.basis, agg.consumed, agg.limitV)] else []);
  var scope := Concat(seq(|rows|, i requires 0 <= i < |rows| => OutOfScope(rows[i], auth)));
  var observed := Distinct(Periods(rows));
  var expected := Strings(Arr(Prop(p, U("expected_periods"))));
  var missing := NotIn(expected, observed);
  var unexpected := if |expected| > 0 then NotIn(observed, expected) else [];
  var dups := Dups(rows, Sort(Distinct(Refs(rows))));
  var absent := AbsentLines(rows);
  var defect := |dups| > 0 || |missing| > 0 || |absent| > 0;
  var cmp := AllAsserted(AssertedList(pp), 0, totals, MinorMode(pp), DefaultCurrency(pp, upper), upper, Rows2([], [], []));
  var diff := if HasAsserted(pp) then cmp.diff + UnnamedCcy(totals, cmp.seen) else [];
  var rejected := (if MappingSupplied(m) then [] else [Rej(U("field_mapping"), ONull, U("absent, so no column could be read and every measure foots to zero"), U("undefined"))])
    + AuthRej(auth) + Concat(seq(|rows|, i requires 0 <= i < |rows| => rows[i].rej + DateRej(rows[i], m))) + cmp.rej;
  var state := State(HasAsserted(pp), diff);
  var mismatch := Mismatch(totals, |m.money| == 5 && m.money[4].set_);
  var unmapped := SumUnmapped(rows);
  var pinned := NonEmpty(Prop(p, U("standard_label"))) && NonEmpty(Prop(p, U("standard_version")));
  Result(Core(Str(Prop(p, U("period_label")), U("UNSTATED")), Str(Prop(p, U("bordereau_class")), U("UNSTATED")),
    Str(Prop(p, U("standard_label")), U("UNSTATED")), Str(Prop(p, U("standard_version")), U("UNSTATED")), pinned, MinorMode(pp), m, rows, auth, totals, agg, breaches, scope,
    dups, observed, expected, missing, unexpected, absent, defect, state, diff, rejected, unmapped, mismatch,
    Flags(state, |breaches| > 0, defect, |scope| > 0, mismatch, auth.supplied, pinned, MappingSupplied(m), |rows| == 0, |rejected| > 0, unmapped > 0)))
}

// ---- Specification ----

function SumLines(t: seq<Totals>): int decreases |t| { if |t| == 0 then 0 else t[0].lines + SumLines(t[1..]) }
function SumField(t: seq<Totals>, k: int): int decreases |t| { if |t| == 0 then 0 else (if 0 <= k < |t[0].v| then t[0].v[k] else 0) + SumField(t[1..], k) }
function AllOf(rows: seq<Row>, k: int): int decreases |rows| { if |rows| == 0 then 0 else At(rows[0], k) + AllOf(rows[1..], k) }
function Over(rows: seq<Row>, ccys: seq<str>, k: int): int decreases |ccys| { if |ccys| == 0 then 0 else SumM(rows, ccys[0], k) + Over(rows, ccys[1..], k) }
function CountOver(rows: seq<Row>, ccys: seq<str>): int decreases |ccys| { if |ccys| == 0 then 0 else Count(rows, ccys[0]) + CountOver(rows, ccys[1..]) }
predicate NoDup(s: seq<str>) { forall i, j | 0 <= i < j < |s| :: s[i] != s[j] }

lemma DistinctOK(s: seq<str>)
  ensures NoDup(Distinct(s))
  ensures forall x :: x in Distinct(s) <==> x in s
  decreases |s|
{
  if |s| > 0 { DistinctOK(s[..|s| - 1]); assert s == s[..|s| - 1] + [s[|s| - 1]]; }
}
function Hit(ccys: seq<str>, c: str, x: int): int decreases |ccys| { if |ccys| == 0 then 0 else (if ccys[0] == c then x else 0) + Hit(ccys[1..], c, x) }
lemma HitOnce(ccys: seq<str>, c: str, x: int)
  requires NoDup(ccys)
  ensures Hit(ccys, c, x) == if c in ccys then x else 0
  decreases |ccys|
{
  if |ccys| > 0 {
    assert NoDup(ccys[1..]);
    HitOnce(ccys[1..], c, x);
    assert ccys == [ccys[0]] + ccys[1..];
    if ccys[0] == c { assert c !in ccys[1..]; }
  }
}
lemma OverEmpty(ccys: seq<str>, k: int)
  ensures Over([], ccys, k) == 0 && CountOver([], ccys) == 0
  decreases |ccys|
{ if |ccys| > 0 { OverEmpty(ccys[1..], k); } }
lemma OverStep(rows: seq<Row>, ccys: seq<str>, k: int)
  requires |rows| > 0
  ensures Over(rows, ccys, k) == Over(rows[1..], ccys, k) + Hit(ccys, rows[0].currency, At(rows[0], k))
  ensures CountOver(rows, ccys) == CountOver(rows[1..], ccys) + Hit(ccys, rows[0].currency, 1)
  decreases |ccys|
{ if |ccys| > 0 { OverStep(rows, ccys[1..], k); } }
lemma Conserve(rows: seq<Row>, ccys: seq<str>, k: int)
  requires NoDup(ccys) && forall i | 0 <= i < |rows| :: rows[i].currency in ccys
  ensures Over(rows, ccys, k) == AllOf(rows, k)
  ensures CountOver(rows, ccys) == |rows|
  decreases |rows|
{
  if |rows| == 0 { assert rows == []; OverEmpty(ccys, k); }
  else {
    assert forall i | 0 <= i < |rows[1..]| :: rows[1..][i] == rows[i + 1];
    Conserve(rows[1..], ccys, k);
    OverStep(rows, ccys, k);
    HitOnce(ccys, rows[0].currency, At(rows[0], k));
    HitOnce(ccys, rows[0].currency, 1);
  }
}
lemma TotalsSum(rows: seq<Row>, ccys: seq<str>, taxCols: seq<str>, t: seq<Totals>, k: int)
  requires |t| == |ccys| && forall i | 0 <= i < |t| :: t[i] == TotalsFor(rows, ccys[i], taxCols)
  requires 0 <= k < 5
  ensures SumField(t, k) == Over(rows, ccys, k) && SumLines(t) == CountOver(rows, ccys)
  decreases |t|
{
  if |t| > 0 {
    assert forall i | 0 <= i < |t[1..]| :: t[1..][i] == t[i + 1] && ccys[1..][i] == ccys[i + 1];
    TotalsSum(rows, ccys[1..], taxCols, t[1..], k);
    assert t[0] == TotalsFor(rows, ccys[0], taxCols);
  }
}

lemma CcyListOK(rows: seq<Row>)
  ensures forall r | 0 <= r < |rows| :: rows[r].currency in CcyList(rows)
  decreases |rows|
{
  if |rows| > 0 { CcyListOK(rows[1..]); assert forall r | 1 <= r < |rows| :: rows[r] == rows[1..][r - 1]; }
}
ghost predicate Footed(c: Core) {
  (forall i | 0 <= i < |c.totals| :: var t := c.totals[i];
    |t.v| == 5 && t.lines == Count(c.rows, t.currency) && (forall k | 0 <= k < 5 :: t.v[k] == SumM(c.rows, t.currency, k)) && t.taxes == SumTax(c.rows, t.currency))
  && (forall i, j | 0 <= i < j < |c.totals| :: c.totals[i].currency != c.totals[j].currency)
  && (forall r | 0 <= r < |c.rows| :: exists i | 0 <= i < |c.totals| :: c.totals[i].currency == c.rows[r].currency)
  && (forall k | 0 <= k < 5 :: SumField(c.totals, k) == AllOf(c.rows, k))
  && SumLines(c.totals) == |c.rows|
}
lemma FootedOK(c: Core, taxCols: seq<str>)
  requires var ccys := Currencies(c.rows); |c.totals| == |ccys| && forall i | 0 <= i < |ccys| :: c.totals[i] == TotalsFor(c.rows, ccys[i], taxCols)
  ensures Footed(c)
{
  var list := CcyList(c.rows);
  var ccys := Currencies(c.rows);
  DistinctOK(list);
  CcyListOK(c.rows);
  assert forall r | 0 <= r < |c.rows| :: c.rows[r].currency in ccys;
  forall r | 0 <= r < |c.rows| ensures exists i | 0 <= i < |c.totals| :: c.totals[i].currency == c.rows[r].currency {
    var i :| 0 <= i < |ccys| && ccys[i] == c.rows[r].currency;
    assert c.totals[i].currency == ccys[i];
  }
  forall k | 0 <= k < 5 ensures SumField(c.totals, k) == AllOf(c.rows, k) {
    TotalsSum(c.rows, ccys, taxCols, c.totals, k);
    Conserve(c.rows, ccys, k);
  }
  TotalsSum(c.rows, ccys, taxCols, c.totals, 0);
  Conserve(c.rows, ccys, 0);
}
// Every per-risk breach comes from a row over the limit, and every row over the limit has its breach.
ghost predicate PerRiskOK(rows: seq<Row>, a: Auth, b: seq<Breach>) {
  (forall x | x in b :: !x.aggregate && a.per.ok && x.limit == a.per.minor && x.measured > x.limit
    && exists r :: r in rows && r.line == x.line && Measure(r, a.perBasis) == x.measured)
  && (forall r | r in rows && a.per.ok && Measure(r, a.perBasis) > a.per.minor ::
    Breach(false, r.line, r.ref, r.currency, a.perBasis, Measure(r, a.perBasis), a.per.minor) in b)
}
lemma PerRiskLemma(rows: seq<Row>, a: Auth)
  ensures PerRiskOK(rows, a, PerRisk(rows, a))
  decreases |rows|
{
  if |rows| > 0 {
    PerRiskLemma(rows[1..], a);
    assert rows == [rows[0]] + rows[1..];
    assert forall r :: r in rows <==> r == rows[0] || r in rows[1..];
  }
}
ghost predicate AggOK(a: Auth, g: Agg) {
  (g.assessed ==> (a.agg.ok && g.limitV == a.agg.minor && (g.breached <==> g.consumed > g.limitV)
    && (g.hasBp ==> g.limitV > 0 && g.bp == TruncDiv(g.consumed * 10000, g.limitV))))
  && (!a.agg.ok ==> !g.assessed) && (!g.assessed ==> !g.breached)
}
ghost predicate FlagsOK(c: Core) {
  (U("BDX_AUTHORITY_BREACH") in c.flags <==> |c.breaches| > 0)
}
lemma FlagBreach(state: str, breach: bool, defect: bool, scope: bool, mismatch: bool, authority: bool, pinned: bool, mapped: bool, norows: bool, rejected: bool, unmapped: bool)
  ensures U("BDX_AUTHORITY_BREACH") in Flags(state, breach, defect, scope, mismatch, authority, pinned, mapped, norows, rejected, unmapped) <==> breach
{
  var x := U("BDX_AUTHORITY_BREACH");
  assert |x| == 20 && x[4] == 65;
  assert |U("BDX_RECOMPUTED")| == 14 && |U("BDX_RECOMPUTE_ONLY")| == 18 && |U("BDX_TOTALS_MATCH")| == 16 && |U("BDX_TOTALS_DIFFER")| == 17;
  assert |U("BDX_POPULATION_DEFECT")| == 21 && |U("BDX_OUT_OF_SCOPE_LINES")| == 22 && |U("BDX_NET_INTERNAL_MISMATCH")| == 25 && |U("BDX_AUTHORITY_NOT_SUPPLIED")| == 26;
  assert |U("BDX_STANDARD_NOT_PINNED")| == 23 && |U("BDX_MAPPING_ABSENT")| == 18 && |U("BDX_NO_ROWS")| == 11 && |U("BDX_INPUTS_REJECTED")| == 19;
  assert |U("BDX_UNMAPPED_COLUMNS_PRESENT")| == 28 && |U("ESCALATION_RAISED")| == 17;
}

method TwinCompute(pp: Opt, upper: str -> str) returns (o: Out)
  ensures o.Result? ==> o.c.rows == RowsOf(pp, upper)
  ensures o.Result? ==> Footed(o.c)
  ensures o.Result? ==> AggOK(o.c.auth, o.c.agg)
  ensures o.Result? ==> exists per :: PerRiskOK(o.c.rows, o.c.auth, per) && o.c.breaches == per + (if o.c.agg.assessed && o.c.agg.breached then [Breach(true, 0, Col(false, []), o.c.agg.currency.name, o.c.agg.basis, o.c.agg.consumed, o.c.agg.limitV)] else [])
  ensures o.Result? ==> FlagsOK(o.c)
  ensures o.Result? ==> (o.c.state == U("recompute_only") <==> !HasAsserted(pp))
  ensures o.Result? ==> (o.c.state == U("matches") <==> HasAsserted(pp) && (forall i | 0 <= i < |o.c.diff| :: Agrees(o.c.diff[i])) && exists i | 0 <= i < |o.c.diff| :: o.c.diff[i].hasAsserted)
  ensures o.Result? ==> (o.c.defect <==> |o.c.dups| > 0 || |o.c.missing| > 0 || |o.c.absent| > 0)
{
  o := Compute(pp, upper);
  if o.Result? {
    var c := o.c;
    FootedOK(c, ReadMapping(Params(pp)).taxes);
    PerRiskLemma(c.rows, c.auth);
    FlagBreach(c.state, |c.breaches| > 0, c.defect, |c.scope| > 0, c.mismatch, c.auth.supplied, c.pinned, MappingSupplied(c.mapping), |c.rows| == 0, |c.rejected| > 0, c.unmapped > 0);
    assert PerRiskOK(c.rows, c.auth, PerRisk(c.rows, c.auth));
    assert |U("recompute_only")| == 14 && |U("matches")| == 7 && |U("differs")| == 7;
    assert U("matches")[0] == 109 && U("differs")[0] == 100;
  }
}

method AssertSpec(pp: Opt, upper: str -> str) {
  hide *;
  var o := TwinCompute(pp, upper);
  assert o.Result? ==> o.c.rows == RowsOf(pp, upper);
  assert o.Result? ==> Footed(o.c);
  assert o.Result? ==> AggOK(o.c.auth, o.c.agg);
  assert o.Result? ==> exists per :: PerRiskOK(o.c.rows, o.c.auth, per) && o.c.breaches == per + (if o.c.agg.assessed && o.c.agg.breached then [Breach(true, 0, Col(false, []), o.c.agg.currency.name, o.c.agg.basis, o.c.agg.consumed, o.c.agg.limitV)] else []);
  assert o.Result? ==> FlagsOK(o.c);
  assert o.Result? ==> (o.c.state == U("recompute_only") <==> !HasAsserted(pp));
  assert o.Result? ==> (o.c.state == U("matches") <==> HasAsserted(pp) && (forall i | 0 <= i < |o.c.diff| :: Agrees(o.c.diff[i])) && exists i | 0 <= i < |o.c.diff| :: o.c.diff[i].hasAsserted);
  assert o.Result? ==> (o.c.defect <==> |o.c.dups| > 0 || |o.c.missing| > 0 || |o.c.absent| > 0);
}

// ---- Witnesses ----

lemma WitnessAmount()
  ensures ParseAmount(None, false).reason == U("absent") && !ParseAmount(None, false).ok
  ensures ParseAmount(Some(JNum(5.0, [53])), true) == Parsed(true, 5, [], U("number"))
  ensures !ParseAmount(Some(JBool(true)), false).ok && !ParseAmount(Some(JNum(0.5, [])), true).ok
{ }
lemma WitnessDecimal()
  ensures Decimal([49, 50, 46, 53], []) == Parsed(true, 1250, [], [])
  ensures Decimal([45, 51], []) == Parsed(true, -300, [], [])
  ensures !Decimal([49, 46, 50, 51, 52], []).ok && !Decimal([120], []).ok
{
  assert [49, 50, 46, 53][1..] == [50, 46, 53] && [50, 46, 53][1..] == [46, 53];
  assert IndexOf([49, 50, 46, 53], 46) == 2;
  assert [49, 50, 46, 53][..2] == [49, 50] && [49, 50, 46, 53][3..] == [53];
  assert [49, 50][..1] == [49] && [49][..0] == [] && [53][..0] == [] && [51][..0] == [];
  assert NatVal([49]) == 1 && NatVal([49, 50]) == 12 && NatVal([53]) == 5 && NatVal([51]) == 3;
  assert [45, 51][1..] == [51] && [51][1..] == [];
  assert IndexOf([51], 46) == -1;
  assert [49, 46, 50, 51, 52][1..] == [46, 50, 51, 52];
  assert IndexOf([49, 46, 50, 51, 52], 46) == 1;
  assert [49, 46, 50, 51, 52][2..] == [50, 51, 52] && [49, 46, 50, 51, 52][..1] == [49];
  assert IndexOf([120], 46) == -1 && !Digit([120][0]);
}
lemma WitnessMeasure()
  ensures forall r: Row :: Measure(r, U("sum_insured")) == r.sum
{ }
lemma WitnessText()
  ensures Before([97], [98]) && !Before([98], [97]) && Before([], [97])
  ensures IsoDate([50, 48, 50, 53, 45, 48, 49, 45, 48, 49]) && !IsoDate([50])
  ensures Strip([49, 44, 48, 32]) == [49, 48]
{ }

// ---- Rendering to the tool's output shape (pinned by the comparison, not by a property) ----

function Disp(m: int): str {
  var a := if m < 0 then -m else m;
  var frac := a % 100;
  (if m < 0 then [45] else []) + NatStr(a / 100) + [46, 48 + frac / 10, 48 + frac % 10]
}
function F(k: string, v: O): (str, O) { (U(k), v) }
function S(s: str): O { OStr(s) }
function Money(k: string, m: int): seq<(str, O)> { [(U(k + "_minor_units"), OInt(m)), (U(k + "_display"), S(Disp(m)))] }
function MaybeMoney(k: string, has: bool, m: int): seq<(str, O)> { [(U(k + "_minor_units"), if has then OInt(m) else ONull), (U(k + "_display"), if has then S(Disp(m)) else ONull)] }
function ColV(c: Col): O { if c.set_ then OStr(c.name) else ONull }
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function Ints(s: seq<int>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OInt(s[i]))) }
function TaxColO(p: (str, int)): O { OObj([F("column", S(p.0))] + Money("total", p.1)) }
function TotalsO(t: Totals, netMapped: bool): O {
  var v := if |t.v| == 5 then t.v else [0, 0, 0, 0, 0];
  var net := NetOf(t);
  OObj([F("currency", S(t.currency)), F("line_count", OInt(t.lines))] + Money("gross_premium", v[0]) + Money("brokerage", v[1]) + Money("coverholder_commission", v[2])
    + Money("taxes", t.taxes) + [F("taxes_by_column", OArr(MapO(TaxColO, t.byCol)))] + Money("ceded", v[3]) + Money("net_recomputed", net)
    + MaybeMoney("net_as_mapped", netMapped, v[4]) + MaybeMoney("net_internal_difference", netMapped, v[4] - net)
    + [F("net_agrees_internally", if netMapped then OBool(v[4] - net == 0) else ONull)])
}
const WHY: seq<str> := [
  U("No aggregate limit was supplied, so utilisation of the binding authority could not be assessed. The limit is held by the carrier and is deliberately not derived from the bordereau."),
  U("An aggregate limit was supplied but the currency it applies to was not, and the rows carry more than one currency. Utilisation is reported as not assessed rather than summed across currencies, which would not be a meaningful figure."),
  U("The aggregate limit names a currency that appears on none of the rows supplied, so nothing was consumed against it."),
  U("Utilisation is the recomputed total for the declared basis, measured against the aggregate limit the caller declared from the binding authority. The limit is carrier held and is never read from the bordereau.")]
function AggO(g: Agg): O {
  OObj([F("assessed", OBool(g.assessed)), F("reason", if 0 <= g.why < |WHY| then S(WHY[g.why]) else ONull), F("basis", S(g.basis)), F("limit_currency", ColV(g.currency))]
    + MaybeMoney("limit", g.limit.set_, g.limitV) + MaybeMoney("consumed", g.assessed, g.consumed)
    + [F("utilisation_basis_points", if g.hasBp then OInt(g.bp) else ONull), F("utilisation_display", if g.hasBp then S(Disp(g.bp) + U(" percent")) else ONull)]
    + MaybeMoney("headroom", g.assessed, g.limitV - g.consumed) + [F("breached", OBool(g.breached))])
}
function BreachO(b: Breach): O {
  OObj([F("scope", S(if b.aggregate then U("aggregate") else U("per_risk"))), F("line", if b.aggregate then ONull else OInt(b.line)), F("policy_ref", ColV(b.ref)),
    F("currency", S(b.currency)), F("basis", S(b.basis))] + Money("measured", b.measured) + Money("limit", b.limit) + Money("excess", b.measured - b.limit))
}
function ScopeO(s: Scope): O {
  OObj([F("line", OInt(s.line)), F("policy_ref", ColV(s.ref)), F("reason", S(s.reason)), F("currency", S(s.currency))] + (if s.date.set_ then [F("inception_date", S(s.date.name))] else []))
}
function DiffO(d: Diff): O {
  OObj([F("currency", S(d.currency)), F("measure", ColV(d.measure)), F("in_rows", OBool(d.inRows))] + Money("recomputed", d.recomputed)
    + MaybeMoney("asserted", d.hasAsserted, d.asserted) + MaybeMoney("difference", d.hasAsserted, d.recomputed - d.asserted) + [F("agrees", OBool(Agrees(d)))])
}
function DupO(d: Dup): O { OObj([F("policy_ref", S(d.ref)), F("occurrences", OInt(|d.lines|)), F("lines", Ints(d.lines))]) }
function AbsentO(a: Absent): O { OObj([F("line", OInt(a.line)), F("policy_ref", ColV(a.ref)), F("absent_measures", Strs(a.measures))]) }
function RejO(r: Rej): O { OObj([F("where", S(r.where)), F("column", r.column), F("reason", S(r.reason)), F("value_type", S(r.vtype))]) }
const MEASURE_KEYS: seq<str> := MEASURES + [U("taxes"), U("sum_insured"), U("policy_ref"), U("period"), U("inception_date"), U("currency")]
function MappedFlags(m: Mapping): seq<bool> {
  seq(|m.money|, i requires 0 <= i < |m.money| => m.money[i].set_) + [|m.taxes| > 0, m.sum.set_, m.ref.set_, m.period.set_, m.inception.set_, m.currency.set_]
}
function UnmappedKeys(keys: seq<str>, f: seq<bool>): seq<str> decreases |keys| {
  if |keys| == 0 || |f| == 0 then [] else (if f[0] then [] else [keys[0]]) + UnmappedKeys(keys[1..], f[1..])
}
function Render(c: Core): O {
  var netMapped := |c.mapping.money| == 5 && c.mapping.money[4].set_;
  var f := MappedFlags(c.mapping);
  OObj([F("period_label", S(c.period)), F("bordereau_class", S(c.cls)), F("standard_label", S(c.label_)), F("standard_version", S(c.version)), F("standard_pinned", OBool(c.pinned)),
    F("amounts_in", S(if c.minorMode then U("minor_units") else U("major_units"))), F("minor_unit_exponent", OInt(2)),
    F("mapped_columns", Strs(Sort(MappedColumns(c.mapping)))),
    F("measures_mapped", OObj(seq(if |f| <= |MEASURE_KEYS| then |f| else 0, i requires 0 <= i < |f| && i < |MEASURE_KEYS| => (MEASURE_KEYS[i], OBool(f[i]))))),
    F("unmapped_measures", Strs(Sort(UnmappedKeys(MEASURE_KEYS, f)))), F("line_count", OInt(|c.rows|)), F("unmapped_column_cells_ignored", OInt(c.unmapped)),
    F("currencies", OArr(seq(|c.totals|, i requires 0 <= i < |c.totals| => TotalsO(c.totals[i], netMapped)))), F("aggregate_utilisation", AggO(c.agg))]
    + MaybeMoney("per_risk_limit", c.auth.per.ok, c.auth.per.minor)
    + [F("per_risk_basis", S(c.auth.perBasis)), F("limit_breaches", OArr(MapO(BreachO, c.breaches))), F("out_of_scope_lines", OArr(MapO(ScopeO, c.scope))),
      F("duplicates", OArr(MapO(DupO, c.dups))), F("observed_periods", Strs(c.observed)), F("expected_periods", Strs(c.expected)), F("missing_periods", Strs(c.missing)),
      F("unexpected_periods", Strs(c.unexpected)), F("lines_with_absent_mapped_fields", OArr(MapO(AbsentO, c.absent))), F("population_defect", OBool(c.defect)),
      F("comparison_state", S(c.state)), F("diff", OArr(MapO(DiffO, c.diff))), F("rejected_inputs", OArr(MapO(RejO, c.rejected))), F("compliance_flags", Strs(c.flags))])
}
method TwinComputeFull(pp: Opt, upper: str -> str) returns (outside: bool, o: O) {
  var r := TwinCompute(pp, upper);
  outside, o := r.Outside?, ONull;
  if r.Result? { o := Render(r.c); }
}
