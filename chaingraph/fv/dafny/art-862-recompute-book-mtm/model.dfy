// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
const MaxSafe: int := 9007199254740991
const Forbidden: seq<string> := ["__proto__", "constructor", "prototype"]
const ScopeKeys: seq<string> := ["fetch_mark", "valuation_model", "nav_per_share", "shares_outstanding"]
const Levels: seq<string> := ["L1", "L2", "L3", "not_declared"]
datatype MStr = NoStr | SomeStr(s: str)
datatype Row = Row(id: str, ref: MStr, q: int, qs: int, cost: int, price: int, ps: int, cur: str, asof: str, lbl: str, level: str, hash: MStr, mv: int, pnl: int, age: int, stale: bool)
datatype Bucket = Bucket(count: int, mv: int)
datatype Agg = Agg(count: int, mv: int, cost: int, pnl: int, long: int, short: int, stale: int, staleCount: int, l1: Bucket, l2: Bucket, l3: Bucket, nd: Bucket)
datatype Out = Refused(code: string, detail: str, pid: MStr)
             | Ok(book: MStr, cur: str, exp: int, asof: str, window: int, rows: seq<Row>, agg: Agg, staleIds: seq<str>)
datatype Err = NoErr | Err(code: string, msg: string)
datatype IntR = I(n: int) | IBad(code: string, msg: string)
datatype TsR = At(t: int) | TBad(code: string, msg: string)
datatype PosR = R(row: Row) | Rej(code: string, detail: str, pid: MStr)
datatype WalkR = Rows(rows: seq<Row>) | Stop(code: string, detail: str, pid: MStr)

function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
predicate In(k: str, names: seq<string>) { exists i | 0 <= i < |names| :: k == U(names[i]) }

function ScanKeys(m: seq<(str, J)>): Err {
  if |m| == 0 then NoErr
  else if In(m[0].0, Forbidden) then Err("KEY_FORBIDDEN", ": reserved key name")
  else if In(m[0].0, ScopeKeys) then Err("SCOPE_REQUEST", ": fetch, model and NAV requests are out of scope")
  else ScanKeys(m[1..])
}
function ReadInt(v: J, lo: int, hi: int): IntR {
  if !v.JNum? then IBad("INPUT_TYPE", ": integer required")
  else if v.r != v.r.Floor as real then IBad("INPUT_TYPE", ": integer required")
  else if v.r.Floor > MaxSafe || v.r.Floor < -MaxSafe then IBad("UNSAFE_INTEGER", ": beyond 2^53-1")
  else if v.r.Floor < lo || v.r.Floor > hi then IBad("INPUT_TYPE", ": out of range")
  else I(v.r.Floor)
}
function ReadString(v: J, maxLen: int): Err {
  if !v.JStr? then Err("INPUT_TYPE", ": string required")
  else if |v.s| < 1 || |v.s| > maxLen then Err("INPUT_TYPE", ": length out of range")
  else NoErr
}
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate Shape(s: str) {
  |s| == 20 && s[4] == 45 && s[7] == 45 && s[10] == 84 && s[13] == 58 && s[16] == 58 && s[19] == 90
  && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && IsDigit(s[5]) && IsDigit(s[6]) && IsDigit(s[8]) && IsDigit(s[9])
  && IsDigit(s[11]) && IsDigit(s[12]) && IsDigit(s[14]) && IsDigit(s[15]) && IsDigit(s[17]) && IsDigit(s[18])
}
function Two(s: str, i: int): int requires 0 <= i && i + 1 < |s| { (s[i] - 48) * 10 + (s[i + 1] - 48) }
function DaysInMonth(y: int, m: int): int {
  if m == 2 then (if y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}
function Days(y: int, mo: int, d: int): int {
  var yy := if mo <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var doy := (153 * (mo + (if mo > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function Clock(days: int, hh: int, mi: int, ss: int): int { days * 86400 + hh * 3600 + mi * 60 + ss }
function ReadTs(v: J): TsR {
  if !v.JStr? then TBad("INPUT_TYPE", ": string required")
  else if !Shape(v.s) then TBad("DATE_INVALID", ": not YYYY-MM-DDTHH:MM:SSZ")
  else
    var y := Two(v.s, 0) * 100 + Two(v.s, 2);
    var mo := Two(v.s, 5); var d := Two(v.s, 8); var hh := Two(v.s, 11); var mi := Two(v.s, 14); var ss := Two(v.s, 17);
    if y < 1 || mo < 1 || mo > 12 || d < 1 || d > DaysInMonth(y, mo) || hh > 23 || mi > 59 || ss > 59 then TBad("DATE_INVALID", ": impossible calendar date or time")
    else At(Clock(Days(y, mo, d), hh, mi, ss))
}
predicate Upper3(s: str) { |s| == 3 && 65 <= s[0] <= 90 && 65 <= s[1] <= 90 && 65 <= s[2] <= 90 }
predicate IsHash(s: str) {
  |s| == 71 && s[..7] == U("sha256:") && forall i | 7 <= i < 71 :: 48 <= s[i] <= 57 || 97 <= s[i] <= 102
}
function Pow10(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10(n - 1) }
function At_(i: nat, tail: string): str { U("positions[") + NatStr(i) + U("]") + U(tail) }

function Position(p: J, i: nat, asOf: int, window: int, book: str, seen: seq<str>): PosR {
  if !p.JObj? then Rej("INPUT_TYPE", At_(i, ": object required"), NoStr)
  else if ScanKeys(p.o).Err? then Rej(ScanKeys(p.o).code, At_(i, ScanKeys(p.o).msg), NoStr)
  else var vid := Get(p, "position_id");
  if vid.None? then Rej("INPUT_MISSING", At_(i, ".position_id"), NoStr)
  else if ReadString(vid.v, 64).Err? then Rej(ReadString(vid.v, 64).code, At_(i, ".position_id") + U(ReadString(vid.v, 64).msg), NoStr)
  else var id := vid.v.s;
  if In(id, Forbidden) then Rej("KEY_FORBIDDEN", At_(i, ".position_id: reserved name"), NoStr)
  else if id in seen then Rej("DUPLICATE_POSITION_ID", At_(i, ".position_id: repeated"), SomeStr(id))
  else var vref := Get(p, "instrument_ref");
  if vref.Some? && ReadString(vref.v, 128).Err? then Rej(ReadString(vref.v, 128).code, At_(i, ".instrument_ref") + U(ReadString(vref.v, 128).msg), NoStr)
  else var ref := if vref.Some? then SomeStr(vref.v.s) else NoStr;
  var vq := Get(p, "quantity");
  if vq.None? then Rej("INPUT_MISSING", At_(i, ".quantity"), SomeStr(id))
  else var q := ReadInt(vq.v, -MaxSafe, MaxSafe);
  if q.IBad? then Rej(q.code, At_(i, ".quantity") + U(q.msg), NoStr)
  else var vqs := Get(p, "quantity_scale");
  if vqs.None? then Rej("INPUT_MISSING", At_(i, ".quantity_scale"), SomeStr(id))
  else var qs := ReadInt(vqs.v, 0, 9);
  if qs.IBad? then Rej(qs.code, At_(i, ".quantity_scale") + U(qs.msg), NoStr)
  else var vc := Get(p, "cost_basis_minor");
  if vc.None? then Rej("INPUT_MISSING", At_(i, ".cost_basis_minor"), SomeStr(id))
  else var c := ReadInt(vc.v, -MaxSafe, MaxSafe);
  if c.IBad? then Rej(c.code, At_(i, ".cost_basis_minor") + U(c.msg), NoStr)
  else var vm := Get(p, "mark");
  if vm.None? then Rej("INPUT_MISSING", At_(i, ".mark"), SomeStr(id))
  else Mark(vm.v, i, asOf, window, book, id, ref, q.n, qs.n, c.n)
}
function Mark(mk: J, i: nat, asOf: int, window: int, book: str, id: str, ref: MStr, q: int, qs: int, cost: int): PosR {
  if !mk.JObj? then Rej("INPUT_TYPE", At_(i, ".mark: object required"), SomeStr(id))
  else if ScanKeys(mk.o).Err? then Rej(ScanKeys(mk.o).code, At_(i, ".mark") + U(ScanKeys(mk.o).msg), NoStr)
  else var vp := Get(mk, "price_minor");
  if vp.None? then Rej("INPUT_MISSING", At_(i, ".mark.price_minor"), SomeStr(id))
  else var price := ReadInt(vp.v, 0, MaxSafe);
  if price.IBad? then Rej(price.code, At_(i, ".mark.price_minor") + U(price.msg), NoStr)
  else var vps := Get(mk, "price_scale");
  if vps.None? then Rej("INPUT_MISSING", At_(i, ".mark.price_scale"), SomeStr(id))
  else var ps := ReadInt(vps.v, 0, 9);
  if ps.IBad? then Rej(ps.code, At_(i, ".mark.price_scale") + U(ps.msg), NoStr)
  else var vcur := Get(mk, "currency");
  if vcur.None? then Rej("INPUT_MISSING", At_(i, ".mark.currency"), SomeStr(id))
  else if !vcur.v.JStr? then Rej("INPUT_TYPE", At_(i, ".mark.currency: string required"), SomeStr(id))
  else if vcur.v.s != book then Rej("CURRENCY_MIX", At_(i, ".mark.currency differs from book_currency"), SomeStr(id))
  else var va := Get(mk, "as_of");
  if va.None? then Rej("INPUT_MISSING", At_(i, ".mark.as_of"), SomeStr(id))
  else var ts := ReadTs(va.v);
  if ts.TBad? then Rej(ts.code, At_(i, ".mark.as_of") + U(ts.msg), NoStr)
  else if ts.t > asOf then Rej("MARK_AFTER_AS_OF", At_(i, ".mark.as_of is later than as_of"), SomeStr(id))
  else var vl := Get(mk, "source_label");
  if vl.None? then Rej("INPUT_MISSING", At_(i, ".mark.source_label"), SomeStr(id))
  else if ReadString(vl.v, 128).Err? then Rej(ReadString(vl.v, 128).code, At_(i, ".mark.source_label") + U(ReadString(vl.v, 128).msg), NoStr)
  else var lv := Get(mk, "level");
  if lv.None? || lv.v.JNull? then Rej("LEVEL_UNDECLARED", At_(i, ".mark.level"), SomeStr(id))
  else if !lv.v.JStr? || !In(lv.v.s, Levels) then Rej("INPUT_TYPE", At_(i, ".mark.level: not one of the allowed levels"), SomeStr(id))
  else var vh := Get(mk, "source_artifact_hash");
  if vh.Some? && !(vh.v.JStr? && IsHash(vh.v.s)) then Rej("INPUT_TYPE", At_(i, ".mark.source_artifact_hash: sha256:<64 hex> required"), SomeStr(id))
  else var hash := if vh.Some? then SomeStr(vh.v.s) else NoStr;
  Value(i, id, ref, q, qs, cost, price.n, ps.n, vcur.v.s, va.v.s, vl.v.s, lv.v.s, hash, asOf - ts.t, window)
}
function Value(i: nat, id: str, ref: MStr, q: int, qs: int, cost: int, price: int, ps: int, cur: str, asof: str, lbl: str, level: str, hash: MStr, age: int, window: int): PosR {
  var numer := q * price;
  var denom := Pow10(qs + ps);
  if denom == 0 || numer % denom != 0 then Rej("ROUNDING_REQUIRED", At_(i, ": quantity times price is not a whole number of minor units"), SomeStr(id))
  else var mv := numer / denom;
  if mv > MaxSafe || mv < -MaxSafe then Rej("UNSAFE_INTEGER", At_(i, ".market_value_minor: beyond 2^53-1"), SomeStr(id))
  else var pnl := mv - cost;
  if pnl > MaxSafe || pnl < -MaxSafe then Rej("UNSAFE_INTEGER", At_(i, ".unrealised_pnl_minor: beyond 2^53-1"), SomeStr(id))
  else R(Row(id, ref, q, qs, cost, price, ps, cur, asof, lbl, level, hash, mv, pnl, age, age > window))
}
function Walk(ps: seq<J>, i: nat, asOf: int, window: int, book: str, seen: seq<str>): WalkR
  requires i <= |ps|
  decreases |ps| - i
{
  if i == |ps| then Rows([])
  else var r := Position(ps[i], i, asOf, window, book, seen);
  if r.Rej? then Stop(r.code, r.detail, r.pid)
  else var rest := Walk(ps, i + 1, asOf, window, book, seen + [r.row.id]);
  if rest.Stop? then rest else Rows([r.row] + rest.rows)
}
function Sum(rows: seq<Row>, f: Row -> int): int { if |rows| == 0 then 0 else f(rows[0]) + Sum(rows[1..], f) }
function Mv(r: Row): int { r.mv }
function Cost(r: Row): int { r.cost }
function LongMv(r: Row): int { if r.q > 0 then r.mv else 0 }
function ShortMv(r: Row): int { if r.q < 0 then r.mv else 0 }
function StaleMv(r: Row): int { if r.stale then r.mv else 0 }
function StaleOne(r: Row): int { if r.stale then 1 else 0 }
function LevelOne(l: string): Row -> int { (r: Row) => if r.level == U(l) then 1 else 0 }
function LevelMv(l: string): Row -> int { (r: Row) => if r.level == U(l) then r.mv else 0 }
function StaleIds(rows: seq<Row>): seq<str> {
  if |rows| == 0 then [] else (if rows[0].stale then [rows[0].id] else []) + StaleIds(rows[1..])
}
function BucketOf(rows: seq<Row>, l: string): Bucket { Bucket(Sum(rows, LevelOne(l)), Sum(rows, LevelMv(l))) }
function Unsafe(x: int): bool { x > MaxSafe || x < -MaxSafe }
function UnsafeAt(path: string): Out { Refused("UNSAFE_INTEGER", U(path) + U(": beyond 2^53-1"), NoStr) }
function Totals(book: MStr, cur: str, exp: int, asof: str, window: int, rows: seq<Row>): Out {
  var mv := Sum(rows, Mv); var cost := Sum(rows, Cost); var long := Sum(rows, LongMv); var short := Sum(rows, ShortMv); var stale := Sum(rows, StaleMv);
  var l1 := BucketOf(rows, "L1"); var l2 := BucketOf(rows, "L2"); var l3 := BucketOf(rows, "L3"); var nd := BucketOf(rows, "not_declared");
  if Unsafe(mv) then UnsafeAt("aggregates.total_market_value_minor")
  else if Unsafe(cost) then UnsafeAt("aggregates.total_cost_basis_minor")
  else if Unsafe(mv - cost) then UnsafeAt("aggregates.total_unrealised_pnl_minor")
  else if Unsafe(long) then UnsafeAt("aggregates.long_market_value_minor")
  else if Unsafe(short) then UnsafeAt("aggregates.short_market_value_minor")
  else if Unsafe(stale) then UnsafeAt("aggregates.stale_market_value_minor")
  else if Unsafe(l1.mv) then UnsafeAt("aggregates.by_level.L1")
  else if Unsafe(l2.mv) then UnsafeAt("aggregates.by_level.L2")
  else if Unsafe(l3.mv) then UnsafeAt("aggregates.by_level.L3")
  else if Unsafe(nd.mv) then UnsafeAt("aggregates.by_level.not_declared")
  else Ok(book, cur, exp, asof, window, rows, Agg(|rows|, mv, cost, mv - cost, long, short, stale, Sum(rows, StaleOne), l1, l2, l3, nd), StaleIds(rows))
}
function Fail(code: string, detail: string): Out { Refused(code, U(detail), NoStr) }
function Model(pp: J): Out {
  if !pp.JObj? then Fail("INPUT_TYPE", "policy_parameters: object required")
  else if ScanKeys(pp.o).Err? then Refused(ScanKeys(pp.o).code, U("policy_parameters") + U(ScanKeys(pp.o).msg), NoStr)
  else var vb := Get(pp, "book_id");
  if vb.Some? && ReadString(vb.v, 64).Err? then Refused(ReadString(vb.v, 64).code, U("book_id") + U(ReadString(vb.v, 64).msg), NoStr)
  else var vc := Get(pp, "book_currency");
  if vc.None? then Fail("INPUT_MISSING", "book_currency")
  else if !(vc.v.JStr? && Upper3(vc.v.s)) then Fail("INPUT_TYPE", "book_currency: three uppercase letters required")
  else var ve := Get(pp, "minor_unit_exponent");
  if ve.None? then Fail("INPUT_MISSING", "minor_unit_exponent")
  else var e := ReadInt(ve.v, 0, 6);
  if e.IBad? then Refused(e.code, U("minor_unit_exponent") + U(e.msg), NoStr)
  else var va := Get(pp, "as_of");
  if va.None? then Fail("INPUT_MISSING", "as_of")
  else var ts := ReadTs(va.v);
  if ts.TBad? then Refused(ts.code, U("as_of") + U(ts.msg), NoStr)
  else var vw := Get(pp, "staleness_window_seconds");
  if vw.None? then Fail("INPUT_MISSING", "staleness_window_seconds")
  else var w := ReadInt(vw.v, 0, MaxSafe);
  if w.IBad? then Refused(w.code, U("staleness_window_seconds") + U(w.msg), NoStr)
  else var vp := Get(pp, "positions");
  if vp.None? then Fail("INPUT_MISSING", "positions")
  else if !vp.v.JArr? then Fail("INPUT_TYPE", "positions: array required")
  else if |vp.v.a| < 1 || |vp.v.a| > 1000 then Fail("POSITION_COUNT", "positions: 1 to 1000 required")
  else var walk := Walk(vp.v.a, 0, ts.t, w.n, vc.v.s, []);
  if walk.Stop? then Refused(walk.code, walk.detail, walk.pid)
  else Totals(if vb.Some? then SomeStr(vb.v.s) else NoStr, vc.v.s, e.n, va.v.s, w.n, walk.rows)
}
const NotProven: seq<string> := [
  "Marks, timestamps, source labels and levels are caller-declared and asserted; this node does not fetch, check or classify them.",
  "Mark accuracy is not proven.",
  "Level correctness is not proven: a declared L1 is the caller's claim, never verified here.",
  "Source independence is not proven.",
  "Completeness of the position list is not proven.",
  "Cost-basis correctness is not proven (no lot or FIFO logic).",
  "FX is not handled: a mark in any currency other than the book currency is refused.",
  "Accruals are not included.",
  "The level 3 sensitivity disclosure a reporting entity may owe is not produced.",
  "The staleness window is the caller's declared policy, not a rule of any standard."
]
const Fence: string := "Marks, timestamps, source labels and levels are declared by the caller and asserted; this node never fetches or checks them. It recomputes arithmetic over declared inputs only. It is not a fair-value measurement, not a valuation-model choice, not a level classification, not fund NAV, not P&L attribution, not a financial-reporting disclosure, and not advice. A declared L1 is the caller's claim."
const Framework: string := "None implemented. Citations are informative metadata on the node; the node carries a declared level and recomputes arithmetic only."
function Errors(o: Out): seq<string> { if o.Refused? then [o.code] else [] }
function Flag(on: bool, name: string): seq<string> { if on then [name] else [] }
function Warnings(o: Out): seq<string> {
  if o.Refused? then ["BMTM_REFUSED"]
  else Flag(o.agg.staleCount > 0, "BMTM_STALE_MARKS_PRESENT") + Flag(o.agg.l3.count > 0, "BMTM_LEVEL3_PRESENT") + Flag(o.agg.nd.count > 0, "BMTM_LEVEL_NOT_DECLARED_PRESENT")
}

// SPEC
// The calendar rule written a second way: whole years since 1970, leap days, then days before the month.
function LeapsThrough(y: int): int { y / 4 - y / 100 + y / 400 }
function Before(m: int): int {
  if m == 1 then 0 else if m == 2 then 31 else if m == 3 then 59 else if m == 4 then 90 else if m == 5 then 120 else if m == 6 then 151
  else if m == 7 then 181 else if m == 8 then 212 else if m == 9 then 243 else if m == 10 then 273 else if m == 11 then 304 else 334
}
function Calendar(y: int, m: int, d: int): int {
  365 * (y - 1970) + LeapsThrough(y - 1) - LeapsThrough(1969) + Before(m) + (if m > 2 && y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) then 1 else 0) + d - 1
}
lemma Eras(y: int)
  requires 0 <= y
  ensures (y / 400) * 146097 + (y - (y / 400) * 400) * 365 + (y - (y / 400) * 400) / 4 - (y - (y / 400) * 400) / 100 == 365 * y + LeapsThrough(y)
{
}
lemma EarlyMonths(y: int, m: int, d: int)
  requires 1 <= y && 1 <= m <= 2
  ensures Days(y, m, d) == Calendar(y, m, d)
{
  hide LeapsThrough; Eras(y - 1) by { reveal LeapsThrough; }
}
lemma LateMonths(y: int, m: int, d: int)
  requires 1 <= y && 3 <= m <= 12
  ensures Days(y, m, d) == Calendar(y, m, d)
{
  Eras(y);
  assert LeapsThrough(y) == LeapsThrough(y - 1) + (if y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) then 1 else 0);
}
lemma DaysRule(y: int, m: int, d: int)
  requires 1 <= y && 1 <= m <= 12
  ensures Days(y, m, d) == Calendar(y, m, d)
{
  if m <= 2 { EarlyMonths(y, m, d); } else { LateMonths(y, m, d); }
}
predicate Banned(k: str) { k == U("__proto__") || k == U("constructor") || k == U("prototype") }
predicate Scope(k: str) { k == U("fetch_mark") || k == U("valuation_model") || k == U("nav_per_share") || k == U("shares_outstanding") }
predicate LevelName(k: str) { k == U("L1") || k == U("L2") || k == U("L3") || k == U("not_declared") }
predicate Figures(s: str, a: int, n: int) requires 0 <= a && 0 <= n && a + n <= |s| { forall i | a <= i < a + n :: '0' as int <= s[i] <= '9' as int }
function Pair(s: str, i: int): int requires 0 <= i && i + 1 < |s| { 10 * (s[i] - 48) + s[i + 1] - 48 }
function Num(v: Opt): int { if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }
function Txt(v: Opt): str { if v.Some? && v.v.JStr? then v.v.s else [] }
predicate Whole(v: Opt, lo: int, hi: int) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && lo <= v.v.r.Floor <= hi }
predicate Text(v: Opt, max: int) { v.Some? && v.v.JStr? && 1 <= |v.v.s| <= max }
predicate Clean(m: seq<(str, J)>) { forall i | 0 <= i < |m| :: !Banned(m[i].0) && !Scope(m[i].0) }
function Mk(p: J): J { var m := Get(p, "mark"); if m.Some? then m.v else JNull }
predicate Leap(y: int) { y % 400 == 0 || (y % 4 == 0 && y % 100 != 0) }
function Length(y: int, m: int): int { if m in {1, 3, 5, 7, 8, 10, 12} then 31 else if m in {4, 6, 9, 11} then 30 else if Leap(y) then 29 else 28 }
predicate Stamp(v: Opt) {
  v.Some? && v.v.JStr? && |v.v.s| == 20
  && var s := v.v.s;
  s[4] == '-' as int && s[7] == '-' as int && s[10] == 'T' as int && s[13] == ':' as int && s[16] == ':' as int && s[19] == 'Z' as int
  && Figures(s, 0, 4) && Figures(s, 5, 2) && Figures(s, 8, 2) && Figures(s, 11, 2) && Figures(s, 14, 2) && Figures(s, 17, 2)
  && 1 <= 100 * Pair(s, 0) + Pair(s, 2) && 1 <= Pair(s, 5) <= 12 && 1 <= Pair(s, 8) <= Length(100 * Pair(s, 0) + Pair(s, 2), Pair(s, 5))
  && Pair(s, 11) <= 23 && Pair(s, 14) <= 59 && Pair(s, 17) <= 59
}
// Seconds since 1970-01-01T00:00:00Z of a well formed stamp.
function When(v: Opt): int {
  if Stamp(v) then var s := v.v.s; 86400 * Calendar(100 * Pair(s, 0) + Pair(s, 2), Pair(s, 5), Pair(s, 8)) + 3600 * Pair(s, 11) + 60 * Pair(s, 14) + Pair(s, 17) else 0
}
predicate Digest(s: str) {
  |s| == 71 && s[0] == 's' as int && s[1] == 'h' as int && s[2] == 'a' as int && s[3] == '2' as int && s[4] == '5' as int && s[5] == '6' as int && s[6] == ':' as int
  && forall i | 7 <= i < 71 :: ('0' as int <= s[i] <= '9' as int) || ('a' as int <= s[i] <= 'f' as int)
}
function Ten(n: int): int decreases n { if n <= 0 then 1 else Ten(n - 1) * 10 }
function SMv(r: Row): int { r.mv }
function SCost(r: Row): int { r.cost }
function SLong(r: Row): int { if r.q > 0 then r.mv else 0 }
function SShort(r: Row): int { if r.q < 0 then r.mv else 0 }
function SStale(r: Row): int { if r.stale then r.mv else 0 }
function SStaleOne(r: Row): int { if r.stale then 1 else 0 }
function SOne(l: string): Row -> int { (r: Row) => if r.level == U(l) then 1 else 0 }
function SLevel(l: string): Row -> int { (r: Row) => if r.level == U(l) then r.mv else 0 }
// The same figures taken straight from the input positions.
function IMv(p: J): int { if Ten(Num(Get(p, "quantity_scale")) + Num(Get(Mk(p), "price_scale"))) == 0 then 0 else Num(Get(p, "quantity")) * Num(Get(Mk(p), "price_minor")) / Ten(Num(Get(p, "quantity_scale")) + Num(Get(Mk(p), "price_scale"))) }
function ICost(p: J): int { Num(Get(p, "cost_basis_minor")) }
function ILong(p: J): int { if Num(Get(p, "quantity")) > 0 then IMv(p) else 0 }
function IShort(p: J): int { if Num(Get(p, "quantity")) < 0 then IMv(p) else 0 }
function IStale(asOf: int, window: int): J -> int { (p: J) => if asOf - When(Get(Mk(p), "as_of")) > window then IMv(p) else 0 }
function ILevel(l: string): J -> int { (p: J) => if Txt(Get(Mk(p), "level")) == U(l) then IMv(p) else 0 }
function Add(ps: seq<J>, f: J -> int): int { if |ps| == 0 then 0 else Add(ps[..|ps| - 1], f) + f(ps[|ps| - 1]) }
lemma AddMatches(ps: seq<J>, g: J -> int, rows: seq<Row>, f: Row -> int)
  requires |ps| == |rows| && forall k | 0 <= k < |ps| :: g(ps[k]) == f(rows[k])
  ensures Add(ps, g) == Total(rows, f)
  decreases |ps|
{
  if |ps| > 0 { AddMatches(ps[..|ps| - 1], g, rows[..|rows| - 1], f); }
}
predicate SafeInputs(ps: seq<J>, asOf: int, window: int) {
  Within(Add(ps, IMv)) && Within(Add(ps, ICost)) && Within(Add(ps, IMv) - Add(ps, ICost)) && Within(Add(ps, ILong)) && Within(Add(ps, IShort))
  && Within(Add(ps, IStale(asOf, window))) && Within(Add(ps, ILevel("L1"))) && Within(Add(ps, ILevel("L2"))) && Within(Add(ps, ILevel("L3"))) && Within(Add(ps, ILevel("not_declared")))
}
function Positions(pp: J): seq<J> { var v := Get(pp, "positions"); if v.Some? && v.v.JArr? then v.v.a else [] }
// Every rule one position has to meet, and what its row has to hold.
predicate RowRules(p: J, asOf: int, book: str) {
  p.JObj? && Clean(p.o) && Text(Get(p, "position_id"), 64) && !Banned(Txt(Get(p, "position_id")))
  && (Get(p, "instrument_ref").Some? ==> Text(Get(p, "instrument_ref"), 128))
  && Whole(Get(p, "quantity"), -9007199254740991, 9007199254740991) && Whole(Get(p, "quantity_scale"), 0, 9)
  && Whole(Get(p, "cost_basis_minor"), -9007199254740991, 9007199254740991)
  && Mk(p).JObj? && Clean(Mk(p).o) && Whole(Get(Mk(p), "price_minor"), 0, 9007199254740991) && Whole(Get(Mk(p), "price_scale"), 0, 9)
  && Get(Mk(p), "currency").Some? && Get(Mk(p), "currency").v == JStr(book)
  && Get(Mk(p), "as_of").Some? && Stamp(Get(Mk(p), "as_of")) && When(Get(Mk(p), "as_of")) <= asOf
  && Text(Get(Mk(p), "source_label"), 128)
  && Get(Mk(p), "level").Some? && Get(Mk(p), "level").v.JStr? && LevelName(Get(Mk(p), "level").v.s)
  && (Get(Mk(p), "source_artifact_hash").Some? ==> Get(Mk(p), "source_artifact_hash").v.JStr? && Digest(Get(Mk(p), "source_artifact_hash").v.s))
}
function Product(p: J): int { Num(Get(p, "quantity")) * Num(Get(Mk(p), "price_minor")) }
function Scale(p: J): int { Ten(Num(Get(p, "quantity_scale")) + Num(Get(Mk(p), "price_scale"))) }
predicate ValueRules(p: J) {
  Scale(p) > 0 && Product(p) % Scale(p) == 0
  && -9007199254740991 <= Product(p) / Scale(p) <= 9007199254740991
  && -9007199254740991 <= Product(p) / Scale(p) - Num(Get(p, "cost_basis_minor")) <= 9007199254740991
}
predicate Holds(r: Row, p: J, asOf: int, window: int) {
  r.id == Txt(Get(p, "position_id")) && r.q == Num(Get(p, "quantity")) && r.qs == Num(Get(p, "quantity_scale"))
  && r.cost == Num(Get(p, "cost_basis_minor")) && r.price == Num(Get(Mk(p), "price_minor")) && r.ps == Num(Get(Mk(p), "price_scale"))
  && r.cur == Txt(Get(Mk(p), "currency")) && r.asof == Txt(Get(Mk(p), "as_of")) && r.lbl == Txt(Get(Mk(p), "source_label")) && r.level == Txt(Get(Mk(p), "level"))
  && r.ref == (if Get(p, "instrument_ref").Some? then SomeStr(Txt(Get(p, "instrument_ref"))) else NoStr)
  && r.hash == (if Get(Mk(p), "source_artifact_hash").Some? then SomeStr(Txt(Get(Mk(p), "source_artifact_hash"))) else NoStr)
  && r.mv * Scale(p) == Product(p)
  && r.pnl == r.mv - r.cost
  && r.age == asOf - When(Get(Mk(p), "as_of"))
  && (r.stale <==> r.age > window)
}
// Sums written from the last row backwards.
function Total(rows: seq<Row>, f: Row -> int): int { if |rows| == 0 then 0 else Total(rows[..|rows| - 1], f) + f(rows[|rows| - 1]) }
lemma SumIsTotal(rows: seq<Row>, f: Row -> int, g: Row -> int)
  requires forall r :: f(r) == g(r)
  ensures Sum(rows, f) == Total(rows, g)
  decreases |rows|
{
  if |rows| > 1 {
    var init := rows[..|rows| - 1];
    SumIsTotal(rows[1..], f, g);
    SumIsTotal(init, f, g);
    SumIsTotal(init[1..], f, g);
    assert init[1..] == rows[1..][..|rows| - 2];
  }
}
predicate Ids(rows: seq<Row>) { forall i, j | 0 <= i < j < |rows| :: rows[i].id != rows[j].id }
predicate Fresh(ps: seq<J>) { forall i, j | 0 <= i < j < |ps| :: Txt(Get(ps[i], "position_id")) != Txt(Get(ps[j], "position_id")) }
lemma PowPositive(n: int)
  ensures Pow10(n) >= 1 && Pow10(n) == Ten(n)
  decreases n
{
  if n > 0 { PowPositive(n - 1); }
}
lemma Divides(n: int, d: int)
  requires d > 0 && n % d == 0
  ensures (n / d) * d == n
{
}
lemma StampFacts(v: J)
  ensures ReadTs(v).At? <==> Stamp(Some(v))
  ensures ReadTs(v).At? ==> ReadTs(v).t == When(Some(v))
{
  if v.JStr? && Shape(v.s) {
    var s := v.s;
    var y := Two(s, 0) * 100 + Two(s, 2);
    if 1 <= y && 1 <= Two(s, 5) <= 12 { DaysRule(y, Two(s, 5), Two(s, 8)); }
  }
}
lemma RowFacts(p: J, i: nat, asOf: int, window: int, book: str, seen: seq<str>)
  requires Position(p, i, asOf, window, book, seen).R?
  ensures RowRules(p, asOf, book) && ValueRules(p) && Holds(Position(p, i, asOf, window, book, seen).row, p, asOf, window)
  ensures Position(p, i, asOf, window, book, seen).row.id !in seen
  ensures var r := Position(p, i, asOf, window, book, seen).row; -9007199254740991 <= r.mv <= 9007199254740991 && -9007199254740991 <= r.pnl <= 9007199254740991
{
  Names(Txt(Get(p, "position_id")));
  if Get(Mk(p), "level").Some? && Get(Mk(p), "level").v.JStr? { Names(Get(Mk(p), "level").v.s); }
  if Get(Mk(p), "source_artifact_hash").Some? && Get(Mk(p), "source_artifact_hash").v.JStr? { Hashes(Get(Mk(p), "source_artifact_hash").v.s); }
  if p.JObj? { ScanClean(p.o); }
  if Mk(p).JObj? { ScanClean(Mk(p).o); }
  PowPositive(Num(Get(p, "quantity_scale")) + Num(Get(Mk(p), "price_scale")));
  StampFacts(Get(Mk(p), "as_of").v);
  var r := Position(p, i, asOf, window, book, seen).row;
  Divides(r.q * r.price, Pow10(r.qs + r.ps));
}
lemma RowAccepted(p: J, i: nat, asOf: int, window: int, book: str, seen: seq<str>)
  requires RowRules(p, asOf, book) && ValueRules(p) && Txt(Get(p, "position_id")) !in seen
  ensures Position(p, i, asOf, window, book, seen).R?
  ensures Position(p, i, asOf, window, book, seen).row.id == Txt(Get(p, "position_id"))
{
  Names(Txt(Get(p, "position_id")));
  if Get(Mk(p), "level").Some? && Get(Mk(p), "level").v.JStr? { Names(Get(Mk(p), "level").v.s); }
  if Get(Mk(p), "source_artifact_hash").Some? && Get(Mk(p), "source_artifact_hash").v.JStr? { Hashes(Get(Mk(p), "source_artifact_hash").v.s); }
  PowPositive(Num(Get(p, "quantity_scale")) + Num(Get(Mk(p), "price_scale")));
  StampFacts(Get(Mk(p), "as_of").v);
  ScanClean(p.o);
  ScanClean(Mk(p).o);
}
lemma Names(k: str)
  ensures In(k, Forbidden) <==> Banned(k)
  ensures In(k, ScopeKeys) <==> Scope(k)
  ensures In(k, Levels) <==> LevelName(k)
{
  if Banned(k) { assert k == U(Forbidden[0]) || k == U(Forbidden[1]) || k == U(Forbidden[2]); }
  if Scope(k) { assert k == U(ScopeKeys[0]) || k == U(ScopeKeys[1]) || k == U(ScopeKeys[2]) || k == U(ScopeKeys[3]); }
  if LevelName(k) { assert k == U(Levels[0]) || k == U(Levels[1]) || k == U(Levels[2]) || k == U(Levels[3]); }
}
lemma Hashes(s: str)
  ensures IsHash(s) <==> Digest(s)
{
  if |s| == 71 {
    assert s[..7] == U("sha256:") <==> s[0] == 's' as int && s[1] == 'h' as int && s[2] == 'a' as int && s[3] == '2' as int && s[4] == '5' as int && s[5] == '6' as int && s[6] == ':' as int by {
      var p := s[..7];
      assert p[0] == s[0] && p[1] == s[1] && p[2] == s[2] && p[3] == s[3] && p[4] == s[4] && p[5] == s[5] && p[6] == s[6];
    }
  }
}
lemma ScanClean(m: seq<(str, J)>)
  ensures ScanKeys(m).NoErr? <==> Clean(m)
{
  if |m| > 0 {
    Names(m[0].0);
    ScanClean(m[1..]);
    assert forall i | 0 <= i < |m| - 1 :: m[1..][i] == m[i + 1];
    assert forall i | 1 <= i < |m| :: m[i] == m[1..][i - 1];
  }
}
predicate RowOk(r: Row, p: J, asOf: int, window: int, book: str) {
  RowRules(p, asOf, book) && ValueRules(p) && Holds(r, p, asOf, window) && -9007199254740991 <= r.mv <= 9007199254740991 && -9007199254740991 <= r.pnl <= 9007199254740991
}
lemma WalkFacts(ps: seq<J>, i: nat, asOf: int, window: int, book: str, seen: seq<str>)
  requires i <= |ps| && Walk(ps, i, asOf, window, book, seen).Rows?
  ensures |Walk(ps, i, asOf, window, book, seen).rows| == |ps| - i && Ids(Walk(ps, i, asOf, window, book, seen).rows)
  ensures forall k | 0 <= k < |ps| - i :: Walk(ps, i, asOf, window, book, seen).rows[k].id !in seen
  ensures forall k | i <= k < |ps| :: RowOk(Walk(ps, i, asOf, window, book, seen).rows[k - i], ps[k], asOf, window, book)
  decreases |ps| - i
{
  hide Position, RowRules, ValueRules, Holds;
  if i < |ps| {
    var r := Position(ps[i], i, asOf, window, book, seen);
    RowFacts(ps[i], i, asOf, window, book, seen);
    WalkFacts(ps, i + 1, asOf, window, book, seen + [r.row.id]);
    var rest := Walk(ps, i + 1, asOf, window, book, seen + [r.row.id]).rows;
    var rows := Walk(ps, i, asOf, window, book, seen).rows;
    assert rows == [r.row] + rest;
    forall k | i <= k < |ps| ensures RowOk(rows[k - i], ps[k], asOf, window, book) {
      if k > i { assert rows[k - i] == rest[k - (i + 1)]; }
    }
    forall k | 0 <= k < |rows| ensures rows[k].id !in seen {
      if k > 0 { assert rows[k] == rest[k - 1]; assert rest[k - 1].id !in seen + [r.row.id]; }
    }
    forall a, b | 0 <= a < b < |rows| ensures rows[a].id != rows[b].id {
      assert rows[b] == rest[b - 1] && rest[b - 1].id !in seen + [r.row.id];
      if a > 0 { assert rows[a] == rest[a - 1]; }
    }
  }
}
lemma WalkAccepts(ps: seq<J>, i: nat, asOf: int, window: int, book: str, seen: seq<str>)
  requires i <= |ps| && Fresh(ps)
  requires forall k | i <= k < |ps| :: RowRules(ps[k], asOf, book) && ValueRules(ps[k]) && Txt(Get(ps[k], "position_id")) !in seen
  ensures Walk(ps, i, asOf, window, book, seen).Rows?
  decreases |ps| - i
{
  if i < |ps| {
    RowAccepted(ps[i], i, asOf, window, book, seen);
    WalkAccepts(ps, i + 1, asOf, window, book, seen + [Txt(Get(ps[i], "position_id"))]);
  }
}
predicate HeadRules(pp: J) {
  pp.JObj? && Clean(pp.o) && (Get(pp, "book_id").Some? ==> Text(Get(pp, "book_id"), 64))
  && Get(pp, "book_currency").Some? && Get(pp, "book_currency").v.JStr? && Upper3(Get(pp, "book_currency").v.s)
  && Whole(Get(pp, "minor_unit_exponent"), 0, 6)
  && Get(pp, "as_of").Some? && Stamp(Get(pp, "as_of"))
  && Whole(Get(pp, "staleness_window_seconds"), 0, 9007199254740991)
  && Get(pp, "positions").Some? && Get(pp, "positions").v.JArr? && 1 <= |Positions(pp)| <= 1000
}
predicate AllRows(pp: J) {
  Fresh(Positions(pp)) && forall k | 0 <= k < |Positions(pp)| :: RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[k])
}
predicate Within(x: int) { -9007199254740991 <= x <= 9007199254740991 }
predicate SafeSums(a: Agg) {
  Within(a.mv) && Within(a.cost) && Within(a.pnl) && Within(a.long) && Within(a.short) && Within(a.stale)
  && Within(a.l1.mv) && Within(a.l2.mv) && Within(a.l3.mv) && Within(a.nd.mv)
}
lemma HeadFacts(pp: J)
  requires Model(pp).Ok?
  ensures HeadRules(pp)
  ensures var o := Model(pp); var w := Walk(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []);
    w.Rows? && o == Totals(if Get(pp, "book_id").Some? then SomeStr(Txt(Get(pp, "book_id"))) else NoStr, Txt(Get(pp, "book_currency")), Num(Get(pp, "minor_unit_exponent")), Txt(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), w.rows)
{
  hide Walk, Totals, ScanKeys;
  assert pp.JObj?;
  assert ScanKeys(pp.o).NoErr?;
  ScanClean(pp.o);
  StampFacts(Get(pp, "as_of").v);
  var vp := Get(pp, "positions");
  assert vp.Some? && vp.v.JArr? && Positions(pp) == vp.v.a;
}
lemma Facts(pp: J)
  requires Model(pp).Ok?
  ensures HeadRules(pp) && AllRows(pp) && |Model(pp).rows| == |Positions(pp)| && SafeSums(Model(pp).agg)
  ensures Model(pp).window == Num(Get(pp, "staleness_window_seconds")) && Model(pp).exp == Num(Get(pp, "minor_unit_exponent"))
  ensures Model(pp).cur == Txt(Get(pp, "book_currency")) && Model(pp).asof == Txt(Get(pp, "as_of"))
  ensures forall k | 0 <= k < |Model(pp).rows| :: Holds(Model(pp).rows[k], Positions(pp)[k], When(Get(pp, "as_of")), Model(pp).window)
  ensures forall k | 0 <= k < |Model(pp).rows| :: Within(Model(pp).rows[k].mv) && Within(Model(pp).rows[k].pnl)
  ensures Ids(Model(pp).rows)
{
  HeadFacts(pp);
  hide Model, Position, ReadTs, RowRules, ValueRules, Holds;
  var o := Model(pp);
  var ps := Positions(pp);
  var t := When(Get(pp, "as_of"));
  var w := Num(Get(pp, "staleness_window_seconds"));
  var cur := Txt(Get(pp, "book_currency"));
  WalkFacts(ps, 0, t, w, cur, []);
  assert o.rows == Walk(ps, 0, t, w, cur, []).rows;
  forall k | 0 <= k < |ps|
    ensures RowRules(ps[k], t, cur) && ValueRules(ps[k]) && Holds(o.rows[k], ps[k], t, w) && Within(o.rows[k].mv) && Within(o.rows[k].pnl)
  {
    assert RowOk(o.rows[k - 0], ps[k], t, w, cur);
  }
  forall i, j | 0 <= i < j < |ps| ensures Txt(Get(ps[i], "position_id")) != Txt(Get(ps[j], "position_id")) {
    assert Holds(o.rows[i], ps[i], t, w) && Holds(o.rows[j], ps[j], t, w);
    reveal Holds;
  }
}
lemma SumFacts(rows: seq<Row>)
  ensures Sum(rows, Mv) == Total(rows, SMv) && Sum(rows, Cost) == Total(rows, SCost) && Sum(rows, LongMv) == Total(rows, SLong)
  ensures Sum(rows, ShortMv) == Total(rows, SShort) && Sum(rows, StaleMv) == Total(rows, SStale) && Sum(rows, StaleOne) == Total(rows, SStaleOne)
{
  SumIsTotal(rows, Mv, SMv); SumIsTotal(rows, Cost, SCost); SumIsTotal(rows, LongMv, SLong); SumIsTotal(rows, ShortMv, SShort); SumIsTotal(rows, StaleMv, SStale); SumIsTotal(rows, StaleOne, SStaleOne);
}
lemma LevelFacts(rows: seq<Row>, l: string)
  ensures BucketOf(rows, l) == Bucket(Total(rows, SOne(l)), Total(rows, SLevel(l)))
{
  SumIsTotal(rows, LevelOne(l), SOne(l)); SumIsTotal(rows, LevelMv(l), SLevel(l));
}
lemma StaleList(rows: seq<Row>)
  ensures forall s :: s in StaleIds(rows) <==> exists k :: 0 <= k < |rows| && rows[k].stale && rows[k].id == s
  ensures |StaleIds(rows)| == Sum(rows, StaleOne)
{
  if |rows| > 0 {
    StaleList(rows[1..]);
    forall s ensures s in StaleIds(rows) <==> exists k :: 0 <= k < |rows| && rows[k].stale && rows[k].id == s {
      if s in StaleIds(rows[1..]) {
        var k :| 0 <= k < |rows[1..]| && rows[1..][k].stale && rows[1..][k].id == s;
        assert rows[k + 1] == rows[1..][k];
      }
      if exists k :: 0 <= k < |rows| && rows[k].stale && rows[k].id == s {
        var k :| 0 <= k < |rows| && rows[k].stale && rows[k].id == s;
        if k > 0 { assert rows[1..][k - 1] == rows[k]; }
      }
    }
  }
}
lemma Complete(pp: J)
  requires HeadRules(pp) && AllRows(pp)
  ensures Model(pp).Ok? || Model(pp).code == "UNSAFE_INTEGER"
  ensures var rows := Walk(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []);
    rows.Rows? && Model(pp) == Totals(if Get(pp, "book_id").Some? then SomeStr(Txt(Get(pp, "book_id"))) else NoStr, Txt(Get(pp, "book_currency")), Num(Get(pp, "minor_unit_exponent")), Txt(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), rows.rows)
{
  ScanClean(pp.o);
  StampFacts(Get(pp, "as_of").v);
  WalkAccepts(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []);
}

function HeadCode(pp: J): string {
  if !pp.JObj? then "INPUT_TYPE"
  else if !Clean(pp.o) then FirstKey(pp.o)
  else if Get(pp, "book_id").Some? && !Text(Get(pp, "book_id"), 64) then "INPUT_TYPE"
  else if Get(pp, "book_currency").None? then "INPUT_MISSING"
  else if !(Get(pp, "book_currency").v.JStr? && Upper3(Get(pp, "book_currency").v.s)) then "INPUT_TYPE"
  else if !Whole(Get(pp, "minor_unit_exponent"), 0, 6) then IntCode(Get(pp, "minor_unit_exponent"))
  else if !Stamp(Get(pp, "as_of")) then TsCode(Get(pp, "as_of"))
  else if !Whole(Get(pp, "staleness_window_seconds"), 0, 9007199254740991) then IntCode(Get(pp, "staleness_window_seconds"))
  else if Get(pp, "positions").None? then "INPUT_MISSING"
  else if !Get(pp, "positions").v.JArr? then "INPUT_TYPE"
  else "POSITION_COUNT"
}
function FirstKey(m: seq<(str, J)>): string { if |m| == 0 then "" else if Banned(m[0].0) then "KEY_FORBIDDEN" else if Scope(m[0].0) then "SCOPE_REQUEST" else FirstKey(m[1..]) }
function IntCode(v: Opt): string {
  if v.None? then "INPUT_MISSING" else if v.v.JNum? && v.v.r == v.v.r.Floor as real && !(-9007199254740991 <= v.v.r.Floor <= 9007199254740991) then "UNSAFE_INTEGER" else "INPUT_TYPE"
}
function TsCode(v: Opt): string { if v.None? then "INPUT_MISSING" else if !v.v.JStr? then "INPUT_TYPE" else "DATE_INVALID" }
// The first rule one position breaks, in the order the tool checks them.
function RowCode(p: J, asOf: int, book: str, dup: bool): string {
  var m := Mk(p);
  if !p.JObj? then "INPUT_TYPE"
  else if !Clean(p.o) then FirstKey(p.o)
  else if Get(p, "position_id").None? then "INPUT_MISSING"
  else if !Text(Get(p, "position_id"), 64) then "INPUT_TYPE"
  else if Banned(Txt(Get(p, "position_id"))) then "KEY_FORBIDDEN"
  else if dup then "DUPLICATE_POSITION_ID"
  else if Get(p, "instrument_ref").Some? && !Text(Get(p, "instrument_ref"), 128) then "INPUT_TYPE"
  else if !Whole(Get(p, "quantity"), -9007199254740991, 9007199254740991) then IntCode(Get(p, "quantity"))
  else if !Whole(Get(p, "quantity_scale"), 0, 9) then IntCode(Get(p, "quantity_scale"))
  else if !Whole(Get(p, "cost_basis_minor"), -9007199254740991, 9007199254740991) then IntCode(Get(p, "cost_basis_minor"))
  else if Get(p, "mark").None? then "INPUT_MISSING"
  else if !m.JObj? then "INPUT_TYPE"
  else if !Clean(m.o) then FirstKey(m.o)
  else if !Whole(Get(m, "price_minor"), 0, 9007199254740991) then IntCode(Get(m, "price_minor"))
  else if !Whole(Get(m, "price_scale"), 0, 9) then IntCode(Get(m, "price_scale"))
  else if Get(m, "currency").None? then "INPUT_MISSING"
  else if !Get(m, "currency").v.JStr? then "INPUT_TYPE"
  else if Get(m, "currency").v.s != book then "CURRENCY_MIX"
  else if !Stamp(Get(m, "as_of")) then TsCode(Get(m, "as_of"))
  else if When(Get(m, "as_of")) > asOf then "MARK_AFTER_AS_OF"
  else if Get(m, "source_label").None? then "INPUT_MISSING"
  else if !Text(Get(m, "source_label"), 128) then "INPUT_TYPE"
  else if Get(m, "level").None? || Get(m, "level").v.JNull? then "LEVEL_UNDECLARED"
  else if !(Get(m, "level").v.JStr? && LevelName(Get(m, "level").v.s)) then "INPUT_TYPE"
  else if Get(m, "source_artifact_hash").Some? && !(Get(m, "source_artifact_hash").v.JStr? && Digest(Get(m, "source_artifact_hash").v.s)) then "INPUT_TYPE"
  else if !(Scale(p) > 0 && Product(p) % Scale(p) == 0) then "ROUNDING_REQUIRED"
  else "UNSAFE_INTEGER"
}
lemma FirstKeyIs(m: seq<(str, J)>)
  ensures ScanKeys(m).Err? ==> ScanKeys(m).code == FirstKey(m)
{
  if |m| > 0 { Names(m[0].0); FirstKeyIs(m[1..]); }
}
lemma HeadRefusal(pp: J)
  requires !HeadRules(pp)
  ensures Model(pp).Refused? && Model(pp).code == HeadCode(pp)
{
  if pp.JObj? {
    ScanClean(pp.o); FirstKeyIs(pp.o);
    if Get(pp, "as_of").Some? { StampFacts(Get(pp, "as_of").v); }
  }
}
lemma RowRefusal(p: J, i: nat, asOf: int, window: int, book: str, seen: seq<str>)
  requires Position(p, i, asOf, window, book, seen).Rej?
  ensures Position(p, i, asOf, window, book, seen).code == RowCode(p, asOf, book, Txt(Get(p, "position_id")) in seen)
{
  Names(Txt(Get(p, "position_id")));
  if Get(Mk(p), "level").Some? && Get(Mk(p), "level").v.JStr? { Names(Get(Mk(p), "level").v.s); }
  if Get(Mk(p), "source_artifact_hash").Some? && Get(Mk(p), "source_artifact_hash").v.JStr? { Hashes(Get(Mk(p), "source_artifact_hash").v.s); }
  if p.JObj? {
    ScanClean(p.o); FirstKeyIs(p.o);
    if Mk(p).JObj? {
      ScanClean(Mk(p).o); FirstKeyIs(Mk(p).o);
      if Get(Mk(p), "as_of").Some? { StampFacts(Get(Mk(p), "as_of").v); }
    }
    PowPositive(Num(Get(p, "quantity_scale")) + Num(Get(Mk(p), "price_scale")));
  }
}
predicate Repeats(ps: seq<J>, k: int) requires 0 <= k < |ps| { exists j | 0 <= j < k :: Txt(Get(ps[j], "position_id")) == Txt(Get(ps[k], "position_id")) }
predicate GoodBefore(pp: J, k: int) requires 0 <= k <= |Positions(pp)| {
  Fresh(Positions(pp)[..k]) && forall j | 0 <= j < k :: RowRules(Positions(pp)[j], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[j])
}
lemma FirstBad(pp: J, k: nat)
  requires HeadRules(pp) && k < |Positions(pp)| && GoodBefore(pp, k)
  requires !(RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[k]) && !Repeats(Positions(pp), k))
  ensures Model(pp).Refused? && Model(pp).code == RowCode(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency")), Repeats(Positions(pp), k))
{
  var ps := Positions(pp); var t := When(Get(pp, "as_of")); var w := Num(Get(pp, "staleness_window_seconds")); var cur := Txt(Get(pp, "book_currency"));
  hide RowRules, ValueRules, RowCode, Position, Model, Walk;
  WalkStopsFrom(ps, k, t, w, cur);
  ScanClean(pp.o);
  StampFacts(Get(pp, "as_of").v);
  reveal Model;
}
lemma WalkStopsFrom(ps: seq<J>, k: nat, asOf: int, window: int, book: str)
  requires k < |ps| && Fresh(ps[..k]) && forall j | 0 <= j < k :: RowRules(ps[j], asOf, book) && ValueRules(ps[j])
  requires !(RowRules(ps[k], asOf, book) && ValueRules(ps[k]) && !Repeats(ps, k))
  ensures Walk(ps, 0, asOf, window, book, []).Stop?
  ensures Walk(ps, 0, asOf, window, book, []).code == RowCode(ps[k], asOf, book, Repeats(ps, k))
{
  hide RowRules, ValueRules, RowCode, Walk;
  assert !Repeats(ps, k) ==> Txt(Get(ps[k], "position_id")) !in [];
  WalkStopsAt(ps, 0, k, asOf, window, book, []);
}
lemma WalkStopsAt(ps: seq<J>, i: nat, k: nat, asOf: int, window: int, book: str, seen: seq<str>)
  requires i <= k < |ps| && Fresh(ps[..k]) && |seen| == i && forall j | 0 <= j < i :: seen[j] == Txt(Get(ps[j], "position_id"))
  requires forall j | 0 <= j < k :: RowRules(ps[j], asOf, book) && ValueRules(ps[j])
  requires !(RowRules(ps[k], asOf, book) && ValueRules(ps[k]) && !Repeats(ps, k))
  ensures Walk(ps, i, asOf, window, book, seen).Stop?
  ensures Walk(ps, i, asOf, window, book, seen).code == RowCode(ps[k], asOf, book, Repeats(ps, k))
  decreases k - i
{
  hide Position, RowRules, ValueRules, RowCode;
  var r := Position(ps[i], i, asOf, window, book, seen);
  if i < k {
    var id := Txt(Get(ps[i], "position_id"));
    assert id !in seen by {
      forall j | 0 <= j < i ensures seen[j] != id { assert ps[..k][j] == ps[j] && ps[..k][i] == ps[i]; }
    }
    RowAccepted(ps[i], i, asOf, window, book, seen);
    WalkStopsAt(ps, i + 1, k, asOf, window, book, seen + [id]);
  } else {
    var id := Txt(Get(ps[k], "position_id"));
    assert id in seen <==> Repeats(ps, k) by {
      if id in seen { var j :| 0 <= j < |seen| && seen[j] == id; }
      if Repeats(ps, k) { var j :| 0 <= j < k && Txt(Get(ps[j], "position_id")) == id; assert seen[j] == id; }
    }
    if r.R? { RowFacts(ps[i], i, asOf, window, book, seen); assert false; }
    RowRefusal(ps[i], i, asOf, window, book, seen);
  }
}
lemma InputSums(pp: J, rows: seq<Row>, asOf: int, window: int)
  requires |rows| == |Positions(pp)| && forall k | 0 <= k < |rows| :: Holds(rows[k], Positions(pp)[k], asOf, window)
  ensures var ps := Positions(pp);
    Add(ps, IMv) == Total(rows, SMv) && Add(ps, ICost) == Total(rows, SCost) && Add(ps, ILong) == Total(rows, SLong) && Add(ps, IShort) == Total(rows, SShort)
    && Add(ps, IStale(asOf, window)) == Total(rows, SStale)
    && Add(ps, ILevel("L1")) == Total(rows, SLevel("L1")) && Add(ps, ILevel("L2")) == Total(rows, SLevel("L2"))
    && Add(ps, ILevel("L3")) == Total(rows, SLevel("L3")) && Add(ps, ILevel("not_declared")) == Total(rows, SLevel("not_declared"))
{
  var ps := Positions(pp);
  forall k | 0 <= k < |ps| ensures IMv(ps[k]) == rows[k].mv {
    assert Holds(rows[k], ps[k], asOf, window);
    PowPositive(rows[k].qs + rows[k].ps);
    Exact(rows[k].mv, Scale(ps[k]), Product(ps[k]));
  }
  AddMatches(ps, IMv, rows, SMv); AddMatches(ps, ICost, rows, SCost); AddMatches(ps, ILong, rows, SLong); AddMatches(ps, IShort, rows, SShort);
  AddMatches(ps, IStale(asOf, window), rows, SStale);
  AddMatches(ps, ILevel("L1"), rows, SLevel("L1")); AddMatches(ps, ILevel("L2"), rows, SLevel("L2"));
  AddMatches(ps, ILevel("L3"), rows, SLevel("L3")); AddMatches(ps, ILevel("not_declared"), rows, SLevel("not_declared"));
}
lemma NonNeg(x: int, d: int)
  requires x >= 0 && d >= 0
  ensures x * d >= 0
{
}
lemma Exact(a: int, d: int, n: int)
  requires d > 0 && a * d == n
  ensures n / d == a
{
  var q := n / d; var r := n % d;
  assert n == q * d + r;
  assert (a - q) * d == r;
  if a > q { NonNeg(a - q - 1, d); assert (a - q) * d == (a - q - 1) * d + d; }
  if a < q { NonNeg(q - a - 1, d); assert (q - a) * d == (q - a - 1) * d + d; assert (a - q) * d == -((q - a) * d); }
}
lemma OkHeader(pp: J)
  ensures Model(pp).Ok? ==> pp.JObj? && Clean(pp.o)
  ensures Model(pp).Ok? ==> Upper3(Model(pp).cur) && Model(pp).cur == Txt(Get(pp, "book_currency")) && Model(pp).asof == Txt(Get(pp, "as_of"))
  ensures Model(pp).Ok? ==> 0 <= Model(pp).exp <= 6 && Model(pp).exp == Num(Get(pp, "minor_unit_exponent"))
  ensures Model(pp).Ok? ==> 0 <= Model(pp).window <= 9007199254740991 && Model(pp).window == Num(Get(pp, "staleness_window_seconds"))
  ensures Model(pp).Ok? ==> 1 <= |Model(pp).rows| <= 1000 && |Model(pp).rows| == |Positions(pp)|
  ensures Model(pp).Ok? ==> HeadRules(pp)
{
  if Model(pp).Ok? { Facts(pp); }
}
lemma OkRows(pp: J)
  ensures Model(pp).Ok? ==> |Model(pp).rows| == |Positions(pp)|
  ensures Model(pp).Ok? ==> forall k | 0 <= k < |Model(pp).rows| :: RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Model(pp).cur)
  ensures Model(pp).Ok? ==> forall k | 0 <= k < |Model(pp).rows| :: Model(pp).rows[k].mv * Scale(Positions(pp)[k]) == Num(Get(Positions(pp)[k], "quantity")) * Num(Get(Mk(Positions(pp)[k]), "price_minor"))
  ensures Model(pp).Ok? ==> forall k | 0 <= k < |Model(pp).rows| :: Model(pp).rows[k].pnl == Model(pp).rows[k].mv - Num(Get(Positions(pp)[k], "cost_basis_minor")) && Within(Model(pp).rows[k].mv) && Within(Model(pp).rows[k].pnl)
  ensures Model(pp).Ok? ==> forall k | 0 <= k < |Model(pp).rows| :: Model(pp).rows[k].age == When(Get(pp, "as_of")) - When(Get(Mk(Positions(pp)[k]), "as_of")) && Model(pp).rows[k].age >= 0
  ensures Model(pp).Ok? ==> forall k | 0 <= k < |Model(pp).rows| :: (Model(pp).rows[k].stale <==> Model(pp).rows[k].age > Model(pp).window)
  ensures Model(pp).Ok? ==> forall k | 0 <= k < |Model(pp).rows| :: Holds(Model(pp).rows[k], Positions(pp)[k], When(Get(pp, "as_of")), Model(pp).window)
  ensures Model(pp).Ok? ==> Ids(Model(pp).rows)
  ensures Model(pp).Ok? ==> forall s :: s in Model(pp).staleIds <==> exists k :: 0 <= k < |Model(pp).rows| && Model(pp).rows[k].stale && Model(pp).rows[k].id == s
{
  var o := Model(pp);
  if o.Ok? {
    Facts(pp);
    hide Model, RowRules, ValueRules, When;
    StaleList(o.rows); SumIsTotal(o.rows, StaleOne, SStaleOne);
  }
}
lemma TotalsAre(book: MStr, cur: str, exp: int, asof: str, window: int, rows: seq<Row>)
  ensures var o := Totals(book, cur, exp, asof, window, rows); o.Ok? ==> o.rows == rows && o.staleIds == StaleIds(rows) && o.agg == Agg(|rows|, Sum(rows, Mv), Sum(rows, Cost), Sum(rows, Mv) - Sum(rows, Cost), Sum(rows, LongMv), Sum(rows, ShortMv), Sum(rows, StaleMv), Sum(rows, StaleOne), BucketOf(rows, "L1"), BucketOf(rows, "L2"), BucketOf(rows, "L3"), BucketOf(rows, "not_declared"))
{
  hide *;
  reveal Totals, UnsafeAt;
}
// Each total in the answer, as the sum it is built from.
lemma AggIs(pp: J)
  requires Model(pp).Ok?
  ensures var o := Model(pp); o.agg.mv == Sum(o.rows, Mv) && o.agg.cost == Sum(o.rows, Cost) && o.agg.pnl == o.agg.mv - o.agg.cost && o.agg.count == |o.rows|
  ensures var o := Model(pp); o.agg.long == Sum(o.rows, LongMv) && o.agg.short == Sum(o.rows, ShortMv) && o.agg.stale == Sum(o.rows, StaleMv) && o.agg.staleCount == Sum(o.rows, StaleOne)
  ensures var o := Model(pp); o.agg.l1 == BucketOf(o.rows, "L1") && o.agg.l2 == BucketOf(o.rows, "L2") && o.agg.l3 == BucketOf(o.rows, "L3") && o.agg.nd == BucketOf(o.rows, "not_declared")
  ensures Model(pp).staleIds == StaleIds(Model(pp).rows)
{
  HeadFacts(pp);
  hide *;
  TotalsAre(if Get(pp, "book_id").Some? then SomeStr(Txt(Get(pp, "book_id"))) else NoStr, Txt(Get(pp, "book_currency")), Num(Get(pp, "minor_unit_exponent")), Txt(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Walk(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []).rows);
}
// The same totals, added up from the positions supplied.
lemma FromInputs(pp: J)
  requires Model(pp).Ok?
  ensures var o := Model(pp); var ps := Positions(pp); var t := When(Get(pp, "as_of"));
    |o.rows| == |ps| && Add(ps, IMv) == Total(o.rows, SMv) && Add(ps, ICost) == Total(o.rows, SCost) && Add(ps, ILong) == Total(o.rows, SLong) && Add(ps, IShort) == Total(o.rows, SShort)
    && Add(ps, IStale(t, o.window)) == Total(o.rows, SStale)
    && Add(ps, ILevel("L1")) == Total(o.rows, SLevel("L1")) && Add(ps, ILevel("L2")) == Total(o.rows, SLevel("L2"))
    && Add(ps, ILevel("L3")) == Total(o.rows, SLevel("L3")) && Add(ps, ILevel("not_declared")) == Total(o.rows, SLevel("not_declared"))
{
  Facts(pp);
  hide *;
  InputSums(pp, Model(pp).rows, When(Get(pp, "as_of")), Model(pp).window);
}
lemma OkSums(pp: J)
  ensures Model(pp).Ok? ==> Model(pp).agg.pnl == Model(pp).agg.mv - Model(pp).agg.cost
  ensures Model(pp).Ok? ==> SafeSums(Model(pp).agg)
  ensures Model(pp).Ok? ==> Model(pp).agg.count == |Positions(pp)| && Model(pp).agg.mv == Add(Positions(pp), IMv) && Model(pp).agg.cost == Add(Positions(pp), ICost)
  ensures Model(pp).Ok? ==> Model(pp).agg.long == Add(Positions(pp), ILong) && Model(pp).agg.short == Add(Positions(pp), IShort)
  ensures Model(pp).Ok? ==> Model(pp).agg.stale == Add(Positions(pp), IStale(When(Get(pp, "as_of")), Model(pp).window)) && Model(pp).agg.staleCount == Total(Model(pp).rows, SStaleOne)
{
  if Model(pp).Ok? {
    Facts(pp); AggIs(pp); FromInputs(pp);
    hide *;
    SumFacts(Model(pp).rows); StaleList(Model(pp).rows);
  }
}
lemma OkBuckets(pp: J)
  ensures Model(pp).Ok? ==> Model(pp).agg.l1 == Bucket(Total(Model(pp).rows, SOne("L1")), Add(Positions(pp), ILevel("L1"))) && Model(pp).agg.l2 == Bucket(Total(Model(pp).rows, SOne("L2")), Add(Positions(pp), ILevel("L2")))
  ensures Model(pp).Ok? ==> Model(pp).agg.l3 == Bucket(Total(Model(pp).rows, SOne("L3")), Add(Positions(pp), ILevel("L3"))) && Model(pp).agg.nd == Bucket(Total(Model(pp).rows, SOne("not_declared")), Add(Positions(pp), ILevel("not_declared")))
{
  if Model(pp).Ok? {
    AggIs(pp); FromInputs(pp);
    hide *;
    LevelFacts(Model(pp).rows, "L1"); LevelFacts(Model(pp).rows, "L2"); LevelFacts(Model(pp).rows, "L3"); LevelFacts(Model(pp).rows, "not_declared");
  }
}
lemma OnlyGood(pp: J)
  requires Model(pp).Ok?
  ensures HeadRules(pp) && AllRows(pp) && SafeInputs(Positions(pp), When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")))
{
  Facts(pp); AggIs(pp); FromInputs(pp);
  hide *;
  reveal SafeInputs, SafeSums;
  SumFacts(Model(pp).rows);
  LevelFacts(Model(pp).rows, "L1"); LevelFacts(Model(pp).rows, "L2"); LevelFacts(Model(pp).rows, "L3"); LevelFacts(Model(pp).rows, "not_declared");
}
lemma GoodRows(pp: J) returns (rows: seq<Row>)
  requires HeadRules(pp) && AllRows(pp)
  ensures Walk(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []) == Rows(rows) && |rows| == |Positions(pp)|
  ensures forall k | 0 <= k < |rows| :: Holds(rows[k], Positions(pp)[k], When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")))
{
  Complete(pp);
  rows := Walk(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []).rows;
  WalkFacts(Positions(pp), 0, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")), []);
  forall k | 0 <= k < |rows| ensures Holds(rows[k], Positions(pp)[k], When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds"))) {
    assert RowOk(rows[k - 0], Positions(pp)[k], When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")), Txt(Get(pp, "book_currency")));
  }
}
lemma AllGood(pp: J)
  requires HeadRules(pp) && AllRows(pp) && SafeInputs(Positions(pp), When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")))
  ensures Model(pp).Ok?
{
  var rows := GoodRows(pp);
  Complete(pp);
  hide Model, RowRules, ValueRules, When, HeadRules, AllRows, Walk;
  InputSums(pp, rows, When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")));
  SumFacts(rows); LevelFacts(rows, "L1"); LevelFacts(rows, "L2"); LevelFacts(rows, "L3"); LevelFacts(rows, "not_declared");
}
lemma Acceptance(pp: J)
  ensures Model(pp).Ok? <==> HeadRules(pp) && AllRows(pp) && SafeInputs(Positions(pp), When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")))
{
  hide Model, HeadRules, AllRows, SafeInputs, When;
  if Model(pp).Ok? { OnlyGood(pp); }
  if HeadRules(pp) && AllRows(pp) && SafeInputs(Positions(pp), When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds"))) { AllGood(pp); }
}
lemma Codes(pp: J)
  ensures !HeadRules(pp) ==> Model(pp).Refused? && Model(pp).code == HeadCode(pp)
  ensures HeadRules(pp) && AllRows(pp) && Model(pp).Refused? ==> Model(pp).code == "UNSAFE_INTEGER" && Model(pp).pid == NoStr
  ensures HeadRules(pp) ==> forall k | 0 <= k < |Positions(pp)| && GoodBefore(pp, k) && !(RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[k]) && !Repeats(Positions(pp), k)) :: Model(pp).Refused? && Model(pp).code == RowCode(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency")), Repeats(Positions(pp), k))
{
  if !HeadRules(pp) { HeadRefusal(pp); }
  else {
    if AllRows(pp) { Complete(pp); }
    forall k | 0 <= k < |Positions(pp)| && GoodBefore(pp, k) && !(RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[k]) && !Repeats(Positions(pp), k))
      ensures Model(pp).Refused? && Model(pp).code == RowCode(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency")), Repeats(Positions(pp), k))
    { FirstBad(pp, k); }
  }
}
lemma Flags(pp: J)
  ensures Model(pp).Refused? ==> Errors(Model(pp)) == [Model(pp).code] && Warnings(Model(pp)) == ["BMTM_REFUSED"]
  ensures Model(pp).Ok? ==> Errors(Model(pp)) == []
  ensures Model(pp).Ok? ==> ("BMTM_STALE_MARKS_PRESENT" in Warnings(Model(pp)) <==> exists k | 0 <= k < |Model(pp).rows| :: Model(pp).rows[k].stale)
  ensures Model(pp).Ok? ==> ("BMTM_LEVEL3_PRESENT" in Warnings(Model(pp)) <==> Total(Model(pp).rows, SOne("L3")) > 0) && ("BMTM_LEVEL_NOT_DECLARED_PRESENT" in Warnings(Model(pp)) <==> Total(Model(pp).rows, SOne("not_declared")) > 0)
  ensures "BMTM_RECOMPUTED" !in Warnings(Model(pp)) && |Warnings(Model(pp))| <= 3
{
  var o := Model(pp);
  if o.Ok? {
    AggIs(pp);
    hide *;
    reveal Warnings, Errors, Flag;
    SumFacts(o.rows); StaleList(o.rows); LevelFacts(o.rows, "L3"); LevelFacts(o.rows, "not_declared");
    if o.agg.staleCount > 0 { assert o.staleIds[0] in o.staleIds; }
    if exists k | 0 <= k < |o.rows| :: o.rows[k].stale { var k :| 0 <= k < |o.rows| && o.rows[k].stale; assert o.rows[k].id in o.staleIds; }
  }
}
method TwinCompute(pp: J) returns (o: Out, errors: seq<string>, warnings: seq<string>)
  // limits on the book header
  ensures o.Ok? ==> Upper3(o.cur) && o.cur == Txt(Get(pp, "book_currency")) && o.asof == Txt(Get(pp, "as_of"))
  ensures o.Ok? ==> 0 <= o.exp <= 6 && o.exp == Num(Get(pp, "minor_unit_exponent"))
  ensures o.Ok? ==> 0 <= o.window <= 9007199254740991 && o.window == Num(Get(pp, "staleness_window_seconds"))
  ensures o.Ok? ==> 1 <= |o.rows| <= 1000 && |o.rows| == |Positions(pp)|
  // per position
  ensures o.Ok? ==> forall k | 0 <= k < |o.rows| :: RowRules(Positions(pp)[k], When(Get(pp, "as_of")), o.cur)
  ensures o.Ok? ==> forall k | 0 <= k < |o.rows| :: o.rows[k].mv * Scale(Positions(pp)[k]) == Num(Get(Positions(pp)[k], "quantity")) * Num(Get(Mk(Positions(pp)[k]), "price_minor"))
  ensures o.Ok? ==> forall k | 0 <= k < |o.rows| :: o.rows[k].pnl == o.rows[k].mv - Num(Get(Positions(pp)[k], "cost_basis_minor")) && Within(o.rows[k].mv) && Within(o.rows[k].pnl)
  ensures o.Ok? ==> forall k | 0 <= k < |o.rows| :: o.rows[k].age == When(Get(pp, "as_of")) - When(Get(Mk(Positions(pp)[k]), "as_of")) && o.rows[k].age >= 0
  ensures o.Ok? ==> forall k | 0 <= k < |o.rows| :: (o.rows[k].stale <==> o.rows[k].age > o.window)
  ensures o.Ok? ==> forall k | 0 <= k < |o.rows| :: Holds(o.rows[k], Positions(pp)[k], When(Get(pp, "as_of")), o.window)
  ensures o.Ok? ==> Ids(o.rows)
  // sums and counts
  ensures o.Ok? ==> o.agg.pnl == o.agg.mv - o.agg.cost
  ensures o.Ok? ==> forall s :: s in o.staleIds <==> exists k :: 0 <= k < |o.rows| && o.rows[k].stale && o.rows[k].id == s
  ensures o.Ok? ==> SafeSums(o.agg)
  // the other direction: inputs that meet every rule are never refused for anything but an unsafe total
  // header refusals, in the order the tool checks them
  // sums and counts, taken from the input positions
  ensures o.Ok? ==> o.agg.count == |Positions(pp)| && o.agg.mv == Add(Positions(pp), IMv) && o.agg.cost == Add(Positions(pp), ICost)
  ensures o.Ok? ==> o.agg.long == Add(Positions(pp), ILong) && o.agg.short == Add(Positions(pp), IShort)
  ensures o.Ok? ==> o.agg.stale == Add(Positions(pp), IStale(When(Get(pp, "as_of")), o.window)) && o.agg.staleCount == Total(o.rows, SStaleOne)
  ensures o.Ok? ==> o.agg.l1 == Bucket(Total(o.rows, SOne("L1")), Add(Positions(pp), ILevel("L1"))) && o.agg.l2 == Bucket(Total(o.rows, SOne("L2")), Add(Positions(pp), ILevel("L2")))
  ensures o.Ok? ==> o.agg.l3 == Bucket(Total(o.rows, SOne("L3")), Add(Positions(pp), ILevel("L3"))) && o.agg.nd == Bucket(Total(o.rows, SOne("not_declared")), Add(Positions(pp), ILevel("not_declared")))
  // accepted exactly when every rule holds and every total over the inputs is a safe integer
  ensures o.Ok? <==> HeadRules(pp) && AllRows(pp) && SafeInputs(Positions(pp), When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")))
  // refusal codes
  ensures !HeadRules(pp) ==> o.Refused? && o.code == HeadCode(pp)
  ensures HeadRules(pp) && AllRows(pp) && o.Refused? ==> o.code == "UNSAFE_INTEGER" && o.pid == NoStr
  ensures HeadRules(pp) ==> forall k | 0 <= k < |Positions(pp)| && GoodBefore(pp, k) && !(RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[k]) && !Repeats(Positions(pp), k)) :: o.Refused? && o.code == RowCode(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency")), Repeats(Positions(pp), k))
  // flags
  ensures o.Refused? ==> errors == [o.code] && warnings == ["BMTM_REFUSED"]
  ensures o.Ok? ==> errors == []
  ensures o.Ok? ==> ("BMTM_STALE_MARKS_PRESENT" in warnings <==> exists k | 0 <= k < |o.rows| :: o.rows[k].stale)
  ensures o.Ok? ==> ("BMTM_LEVEL3_PRESENT" in warnings <==> Total(o.rows, SOne("L3")) > 0) && ("BMTM_LEVEL_NOT_DECLARED_PRESENT" in warnings <==> Total(o.rows, SOne("not_declared")) > 0)
  ensures "BMTM_RECOMPUTED" !in warnings && |warnings| <= 3
{
  o := Model(pp);
  errors := Errors(o); warnings := Warnings(o);
  OkHeader(pp); OkRows(pp); OkSums(pp); OkBuckets(pp); Acceptance(pp); Codes(pp); Flags(pp);
}

method AssertSpec(pp: J) {
  hide *;
  var o, errors, warnings := TwinCompute(pp);
  assert o.Ok? ==> Upper3(o.cur) && o.cur == Txt(Get(pp, "book_currency")) && o.asof == Txt(Get(pp, "as_of"));
  assert o.Ok? ==> 0 <= o.exp <= 6 && o.exp == Num(Get(pp, "minor_unit_exponent"));
  assert o.Ok? ==> 0 <= o.window <= 9007199254740991 && o.window == Num(Get(pp, "staleness_window_seconds"));
  assert o.Ok? ==> 1 <= |o.rows| <= 1000 && |o.rows| == |Positions(pp)|;
  assert o.Ok? ==> forall k | 0 <= k < |o.rows| :: RowRules(Positions(pp)[k], When(Get(pp, "as_of")), o.cur);
  assert o.Ok? ==> forall k | 0 <= k < |o.rows| :: o.rows[k].mv * Scale(Positions(pp)[k]) == Num(Get(Positions(pp)[k], "quantity")) * Num(Get(Mk(Positions(pp)[k]), "price_minor"));
  assert o.Ok? ==> forall k | 0 <= k < |o.rows| :: o.rows[k].pnl == o.rows[k].mv - Num(Get(Positions(pp)[k], "cost_basis_minor")) && Within(o.rows[k].mv) && Within(o.rows[k].pnl);
  assert o.Ok? ==> forall k | 0 <= k < |o.rows| :: o.rows[k].age == When(Get(pp, "as_of")) - When(Get(Mk(Positions(pp)[k]), "as_of")) && o.rows[k].age >= 0;
  assert o.Ok? ==> forall k | 0 <= k < |o.rows| :: (o.rows[k].stale <==> o.rows[k].age > o.window);
  assert o.Ok? ==> forall k | 0 <= k < |o.rows| :: Holds(o.rows[k], Positions(pp)[k], When(Get(pp, "as_of")), o.window);
  assert o.Ok? ==> Ids(o.rows);
  assert o.Ok? ==> o.agg.pnl == o.agg.mv - o.agg.cost;
  assert o.Ok? ==> forall s :: s in o.staleIds <==> exists k :: 0 <= k < |o.rows| && o.rows[k].stale && o.rows[k].id == s;
  assert o.Ok? ==> SafeSums(o.agg);
  assert o.Ok? ==> o.agg.count == |Positions(pp)| && o.agg.mv == Add(Positions(pp), IMv) && o.agg.cost == Add(Positions(pp), ICost);
  assert o.Ok? ==> o.agg.long == Add(Positions(pp), ILong) && o.agg.short == Add(Positions(pp), IShort);
  assert o.Ok? ==> o.agg.stale == Add(Positions(pp), IStale(When(Get(pp, "as_of")), o.window)) && o.agg.staleCount == Total(o.rows, SStaleOne);
  assert o.Ok? ==> o.agg.l1 == Bucket(Total(o.rows, SOne("L1")), Add(Positions(pp), ILevel("L1"))) && o.agg.l2 == Bucket(Total(o.rows, SOne("L2")), Add(Positions(pp), ILevel("L2")));
  assert o.Ok? ==> o.agg.l3 == Bucket(Total(o.rows, SOne("L3")), Add(Positions(pp), ILevel("L3"))) && o.agg.nd == Bucket(Total(o.rows, SOne("not_declared")), Add(Positions(pp), ILevel("not_declared")));
  assert o.Ok? <==> HeadRules(pp) && AllRows(pp) && SafeInputs(Positions(pp), When(Get(pp, "as_of")), Num(Get(pp, "staleness_window_seconds")));
  assert !HeadRules(pp) ==> o.Refused? && o.code == HeadCode(pp);
  assert HeadRules(pp) && AllRows(pp) && o.Refused? ==> o.code == "UNSAFE_INTEGER" && o.pid == NoStr;
  assert HeadRules(pp) ==> forall k | 0 <= k < |Positions(pp)| && GoodBefore(pp, k) && !(RowRules(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency"))) && ValueRules(Positions(pp)[k]) && !Repeats(Positions(pp), k)) :: o.Refused? && o.code == RowCode(Positions(pp)[k], When(Get(pp, "as_of")), Txt(Get(pp, "book_currency")), Repeats(Positions(pp), k));
  assert o.Refused? ==> errors == [o.code] && warnings == ["BMTM_REFUSED"];
  assert o.Ok? ==> errors == [];
  assert o.Ok? ==> ("BMTM_STALE_MARKS_PRESENT" in warnings <==> exists k | 0 <= k < |o.rows| :: o.rows[k].stale);
  assert o.Ok? ==> ("BMTM_LEVEL3_PRESENT" in warnings <==> Total(o.rows, SOne("L3")) > 0) && ("BMTM_LEVEL_NOT_DECLARED_PRESENT" in warnings <==> Total(o.rows, SOne("not_declared")) > 0);
  assert "BMTM_RECOMPUTED" !in warnings && |warnings| <= 3;
}

lemma ExampleCalendar()
{
  assert Days(1970, 1, 1) == 0;
  assert Days(2026, 6, 30) == 20634;
  assert Days(2000, 3, 1) == 11017;
  assert DaysInMonth(2024, 2) == 29 && DaysInMonth(1900, 2) == 28 && DaysInMonth(2000, 2) == 29 && DaysInMonth(2026, 2) == 28;
  assert DaysInMonth(2026, 4) == 30 && DaysInMonth(2026, 6) == 30 && DaysInMonth(2026, 9) == 30 && DaysInMonth(2026, 11) == 30 && DaysInMonth(2026, 12) == 31;
  assert Clock(1, 2, 3, 4) == 93784;
}

lemma ExampleLimits()
{
  assert ReadInt(JNum(6.0, []), 0, 6) == I(6);
  assert ReadInt(JNum(7.0, []), 0, 6).IBad?;
  assert ReadInt(JNum(9007199254740991.0, []), 0, MaxSafe).I?;
  assert ReadInt(JNum(9007199254740992.0, []), 0, MaxSafe).code == "UNSAFE_INTEGER";
  assert ReadString(JStr([65]), 1).NoErr?;
  assert ReadString(JStr([65, 66]), 1).Err? && ReadString(JStr([]), 1).Err?;
  assert Pow10(3) == 1000;
  assert Unsafe(9007199254740992) && !Unsafe(9007199254740991) && !Unsafe(-9007199254740991) && Unsafe(-9007199254740992);
  assert NatStr(0) == [48] && NatStr(9) == [57] && NatStr(10) == [49, 48] && NatStr(999) == [57, 57, 57];
}
