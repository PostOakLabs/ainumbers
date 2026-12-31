// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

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

function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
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

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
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

// ---- JSON values as the driver passes them; a number is the exact value of its shortest decimal form. ----
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Max(a: real, b: real): real { if a >= b then a else b }
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
// A property read: only an object has these keys (pp || {} and c || {} read as an empty object).
function F(v: Opt<J>, k: seq<int>): Opt<J> { match v case Some(JObj(o)) => Get(o, k) case _ => None }
predicate Truthy(j: J) {
  match j case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case JArr(_) => true case JObj(_) => true
}
// Number(v) of a read value (undefined is NaN).
function NumberOf(v: Opt<J>): Num { match v case None => NaN case Some(j) => ToNumber(j) }
function SafeNum(v: Opt<J>, d: real): real { match NumberOf(v) case Fin(r) => r case _ => d }
function ApexCoerce(v: Opt<J>, d: real): real {
  if v == None || v == Some(JNull) || v == Some(JStr([])) then d else match NumberOf(v) case Fin(r) => r case _ => 0.0
}
// Math.round(v * 10^k) / 10^k
function Rnd(v: real, f: real): real requires f > 0.0 { ((v * f + 0.5).Floor as real) / f }
function R2(v: real): real { Rnd(v, 100.0) }
function R1(v: real): real { Rnd(v, 10.0) }
function R6(v: real): real { Rnd(v, 1000000.0) }

// ---- isIsoDate ----
predicate IsD(c: int) { 48 <= c <= 57 }
function Dg(c: int): int { c - 48 }
function DaysIn(y: int, m: int): int {
  var leap := (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  if m == 2 then (if leap then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}
predicate IsoDate(v: Opt<J>) {
  v.Some? && v.v.JStr? && |v.v.s| == 10 && v.v.s[4] == 45 && v.v.s[7] == 45
  && (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsD(v.v.s[i]))
  && 1 <= Dg(v.v.s[5]) * 10 + Dg(v.v.s[6]) <= 12 && 1 <= Dg(v.v.s[8]) * 10 + Dg(v.v.s[9])
  && Dg(v.v.s[8]) * 10 + Dg(v.v.s[9]) <= DaysIn(Dg(v.v.s[0]) * 1000 + Dg(v.v.s[1]) * 100 + Dg(v.v.s[2]) * 10 + Dg(v.v.s[3]), Dg(v.v.s[5]) * 10 + Dg(v.v.s[6]))
}

// ---- rows ----
datatype BE = NoBE | BE(x: real)
datatype Row = Row(idx: int, name: J, hours: real, rate: real, err: real, build: real, sub: real,
                   value: real, rec: real, bm: real, tco: real, net: real, be: BE, keep: bool, hn: real)
opaque function MkRow(idx: int, c0: J, hc: real, hz: int, wk: real): Row requires hz >= 1 {
  var c := Some(if Truthy(c0) then c0 else JObj([]));
  var nm := F(c, U("name"));
  var hours := Max(0.0, SafeNum(F(c, U("hours_saved_per_week")), 0.0));
  var rate := Max(0.0, SafeNum(F(c, U("loaded_hourly_rate_usd")), 0.0));
  var err := Max(0.0, SafeNum(F(c, U("error_cost_avoided_usd_month")), 0.0));
  var build := Max(0.0, SafeNum(F(c, U("build_cost_usd")), 0.0));
  var sub := Max(0.0, SafeNum(F(c, U("subscription_usd_month")), 0.0));
  var value := hours * wk * rate + err;
  var rec := sub * (1.0 + hc);
  var bm := build / (hz as real);
  var tco := rec + bm;
  var net := value - tco;
  var recoverable := value - rec;
  Row(idx, if nm.Some? && Truthy(nm.v) then nm.v else JStr(U("Unnamed candidate")), hours, rate, err, build, sub,
      value, rec, bm, tco, net, if recoverable > 0.0 then BE(build / recoverable) else NoBE, net >= 0.0, value * (hz as real) - (build + rec * (hz as real)))
}
function MkRows(cs: seq<J>, hc: real, hz: int, wk: real): (rs: seq<Row>) requires hz >= 1
  ensures |rs| == |cs| && forall k :: 0 <= k < |cs| ==> rs[k] == MkRow(k, cs[k], hc, hz, wk)
  decreases |cs|
{ if |cs| == 0 then [] else MkRows(cs[..|cs| - 1], hc, hz, wk) + [MkRow(|cs| - 1, cs[|cs| - 1], hc, hz, wk)] }

// stable sort, descending by net (Array.prototype.sort with b.net - a.net)
function Insert(x: Row, s: seq<Row>): (r: seq<Row>) ensures |r| == |s| + 1 decreases |s| { if |s| == 0 then [x] else if s[0].net < x.net then [x] + s else [s[0]] + Insert(x, s[1..]) }
function SortDesc(rs: seq<Row>): (r: seq<Row>) ensures |r| == |rs| decreases |rs| { if |rs| == 0 then [] else Insert(rs[|rs| - 1], SortDesc(rs[..|rs| - 1])) }
predicate Ordered(s: seq<Row>) { forall i, j :: 0 <= i < j < |s| ==> s[i].net > s[j].net || (s[i].net == s[j].net && s[i].idx < s[j].idx) }
lemma InsertOk(x: Row, s: seq<Row>)
  requires Ordered(s) && forall y :: y in s ==> y.idx < x.idx
  ensures Ordered(Insert(x, s)) && multiset(Insert(x, s)) == multiset(s) + multiset{x} && |Insert(x, s)| == |s| + 1
  decreases |s|
{
  if |s| > 0 && !(s[0].net < x.net) {
    InsertOk(x, s[1..]);
    assert s == [s[0]] + s[1..];
    var t := Insert(x, s[1..]);
    var r := [s[0]] + t;
    assert Insert(x, s) == r;
    forall j | 1 <= j < |r| ensures r[0].net > r[j].net || (r[0].net == r[j].net && r[0].idx < r[j].idx) {
      var y := t[j - 1];
      assert y in multiset(t);
      if y != x {
        assert y in multiset(s[1..]);
        var k :| 0 <= k < |s[1..]| && s[1..][k] == y;
        assert s[k + 1] == y;
      }
    }
    forall i, j | 1 <= i < j < |r| ensures r[i].net > r[j].net || (r[i].net == r[j].net && r[i].idx < r[j].idx) {
      assert r[i] == t[i - 1] && r[j] == t[j - 1];
    }
  }
}
predicate IdxUp(rs: seq<Row>) { forall i, j :: 0 <= i < j < |rs| ==> rs[i].idx < rs[j].idx }
lemma SortOk(rs: seq<Row>)
  requires IdxUp(rs)
  ensures Ordered(SortDesc(rs)) && multiset(SortDesc(rs)) == multiset(rs) && |SortDesc(rs)| == |rs|
  decreases |rs|
{
  if |rs| > 0 {
    var n := |rs| - 1;
    SortOk(rs[..n]);
    forall y | y in SortDesc(rs[..n]) ensures y.idx < rs[n].idx {
      assert y in multiset(rs[..n]);
      var k :| 0 <= k < n && rs[k] == y;
    }
    InsertOk(rs[n], SortDesc(rs[..n]));
    assert rs == rs[..n] + [rs[n]];
  }
}

// the first row (in ranked order) with the smallest breakeven; stable sort ascending, [0]
function Fastest(s: seq<Row>): (r: Opt<Row>) ensures r.Some? ==> r.v.be.BE? decreases |s| {
  if |s| == 0 then None
  else var rest := Fastest(s[1..]);
    if s[0].be.NoBE? then rest
    else if rest.Some? && rest.v.be.x < s[0].be.x then rest else Some(s[0])
}
lemma FastestOk(s: seq<Row>)
  ensures Fastest(s).Some? <==> exists k :: 0 <= k < |s| && s[k].be.BE?
  ensures Fastest(s).Some? ==> exists k :: 0 <= k < |s| && s[k] == Fastest(s).v && s[k].be.BE? && (forall j :: 0 <= j < |s| && s[j].be.BE? ==> s[j].be.x >= s[k].be.x) && (forall j :: 0 <= j < k && s[j].be.BE? ==> s[j].be.x > s[k].be.x)
  decreases |s|
{
  if |s| > 0 {
    FastestOk(s[1..]);
    var rest := Fastest(s[1..]);
    if rest.Some? {
      var k :| 0 <= k < |s[1..]| && s[1..][k] == rest.v && s[1..][k].be.BE? && (forall j :: 0 <= j < |s[1..]| && s[1..][j].be.BE? ==> s[1..][j].be.x >= s[1..][k].be.x) && (forall j :: 0 <= j < k && s[1..][j].be.BE? ==> s[1..][j].be.x > s[1..][k].be.x);
      assert s[k + 1] == rest.v;
      if s[0].be.BE? && !(rest.v.be.x < s[0].be.x) {
        assert s[0] == Fastest(s).v;
        forall j | 0 <= j < |s| && s[j].be.BE? ensures s[j].be.x >= s[0].be.x { if j > 0 { assert s[j] == s[1..][j - 1]; } }
      } else {
        forall j | 0 <= j < |s| && s[j].be.BE? ensures s[j].be.x >= s[k + 1].be.x { if j > 0 { assert s[j] == s[1..][j - 1]; } }
        forall j | 0 <= j < k + 1 && s[j].be.BE? ensures s[j].be.x > s[k + 1].be.x { if j > 0 { assert s[j] == s[1..][j - 1]; } }
      }
    } else {
      forall j | 1 <= j < |s| ensures s[j].be.NoBE? { assert s[j] == s[1..][j - 1]; }
    }
  }
}

function Names(s: seq<Row>): seq<J> decreases |s| { if |s| == 0 then [] else [s[0].name] + Names(s[1..]) }
function Keepers(s: seq<Row>, keep: bool): seq<Row> decreases |s| { if |s| == 0 then [] else (if s[0].keep == keep then [s[0]] else []) + Keepers(s[1..], keep) }
function SumNet(s: seq<Row>): real decreases |s| { if |s| == 0 then 0.0 else s[0].net + SumNet(s[1..]) }
function SumHours(s: seq<Row>): real decreases |s| { if |s| == 0 then 0.0 else s[0].hours + SumHours(s[1..]) }
function SumHn(s: seq<Row>): real decreases |s| { if |s| == 0 then 0.0 else s[0].hn + SumHn(s[1..]) }

datatype Echo = Echo(name: J, hours: real, rate: real, err: real, build: real, sub: real)
datatype Shaped = Shaped(name: J, value: real, rec: real, bm: real, tco: real, net: real, be1: Opt<real>, be6: Opt<real>, call: seq<int>, hn: real)
function EchoOf(x: Row): Echo { Echo(x.name, R2(x.hours), R2(x.rate), R2(x.err), R2(x.build), R2(x.sub)) }
function ShapeOf(x: Row): Shaped {
  Shaped(x.name, R2(x.value), R2(x.rec), R2(x.bm), R2(x.tco), R2(x.net), if x.be.BE? then Some(R1(x.be.x)) else None,
    if x.be.BE? then Some(R6(x.be.x)) else None, if x.keep then U("BUILD") else U("SKIP"), R2(x.hn))
}

datatype Out = Out(asof: Opt<seq<int>>, hc: real, hz: int, wk: real, haircutPct: real, weeksPct: real,
  rows: seq<Row>, rk: seq<Row>, cands: seq<Echo>, ranked: seq<Shaped>, keepers: seq<J>, droppers: seq<J>,
  netKeep: real, netAll: real, hours: real, hnKeep: real, hnAll: real, best: Opt<J>, fastest: Opt<J>, fastestMonths: Opt<real>,
  verdict: seq<int>, flags: seq<seq<int>>, note: seq<int>, basis: seq<int>)

function NOTE_EMPTY(): seq<int> { U("No candidates supplied. The Apex page alerts \"Add at least one automation candidate to rank.\" and returns without rendering results.") }
function NOTE_FULL(): seq<int> { U("value_mo = hours_saved_wk*weeks_per_month*loaded_rate + error_cost_mo. tco_mo = subscription_mo*(1+haircut_pct/100) + build_cost/horizon_months. net_mo = value_mo - tco_mo. breakeven_months = build_cost/(value_mo - recurring_with_haircut_mo), null when that denominator is not positive. horizon_net = value_mo*horizon_months - (build_cost + recurring_with_haircut_mo*horizon_months), which equals net_mo*horizon_months. The maintenance haircut applies to the subscription only, never to the amortised build. hours_reclaimed_wk sums hours over BUILD candidates only. Ranking is descending net_mo; ties preserve input order (Array.prototype.sort stability, ES2019).") }
function BASIS(): seq<int> { U("none ") + [0x2014] + U(" pure gross-dollar payback arithmetic over user estimates; no tax or regulatory premise") }

function Cands(pp: Opt<J>): seq<J> { var c := F(pp, U("candidates")); if c.Some? && c.v.JArr? then c.v.a else [] }
function RawH(pp: Opt<J>): real { ApexCoerce(F(pp, U("maintenance_haircut_pct")), 20.0) }
function RawZ(pp: Opt<J>): real { ApexCoerce(F(pp, U("horizon_months")), 24.0) }
function RawW(pp: Opt<J>): real { ApexCoerce(F(pp, U("weeks_per_month")), 4.33) }
function MaxI(a: int, b: int): int { if a >= b then a else b }

function HC(pp: Opt<J>): real { Max(0.0, RawH(pp)) / 100.0 }
function HZ(pp: Opt<J>): (h: int) ensures h >= 1 { MaxI(1, (RawZ(pp) + 0.5).Floor) }
function WK(pp: Opt<J>): real { Max(1.0, RawW(pp)) }
function F0(pp: Opt<J>): seq<seq<int>> {
  (if RawH(pp) < 0.0 then [U("HAIRCUT_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) < 1.0 then [U("HORIZON_CLAMPED_TO_FLOOR")] else [])
  + (if RawZ(pp) != RawZ(pp).Floor as real then [U("HORIZON_ROUNDED_TO_WHOLE_MONTHS")] else []) + (if RawW(pp) < 1.0 then [U("WEEKS_PER_MONTH_CLAMPED_TO_FLOOR")] else [])
}
function AsOf(pp: Opt<J>): Opt<seq<int>> { if IsoDate(F(pp, U("as_of"))) then Some(F(pp, U("as_of")).v.s) else None }
function EchoList(rows: seq<Row>): (r: seq<Echo>) ensures |r| == |rows| && forall i :: 0 <= i < |rows| ==> r[i] == EchoOf(rows[i]) {
  seq(|rows|, i requires 0 <= i < |rows| => EchoOf(rows[i]))
}
function ShapeList(rk: seq<Row>): (r: seq<Shaped>) ensures |r| == |rk| && forall i :: 0 <= i < |rk| ==> r[i] == ShapeOf(rk[i]) {
  seq(|rk|, i requires 0 <= i < |rk| => ShapeOf(rk[i]))
}
opaque function FullOut(asof: Opt<seq<int>>, hc: real, hz: int, wk: real, f0: seq<seq<int>>, rows: seq<Row>): Out requires |rows| > 0 {
  var rk := SortDesc(rows);
  var ks := Keepers(rk, true);
  var fa := Fastest(rk);
  Out(asof, hc, hz, wk, R2(hc * 100.0), R2(wk), rows, rk, EchoList(rows), ShapeList(rk), Names(ks), Names(Keepers(rk, false)),
      R2(SumNet(ks)), R2(SumNet(rk)), R1(SumHours(ks)), R2(SumHn(ks)), R2(SumHn(rk)),
      Some(rk[0].name), if fa.Some? then Some(fa.v.name) else None, if fa.Some? then Some(R1(fa.v.be.x)) else None,
      if |ks| == |rk| then U("ALL_CLEAR") else if |ks| > 0 then U("MIXED_LIST") else U("NO_CANDIDATE_CLEARS"),
      f0 + (if fa.None? then [U("NO_CANDIDATE_BREAKS_EVEN")] else []), NOTE_FULL(), BASIS())
}
opaque function Compute(pp: Opt<J>): Out {
  var rows := MkRows(Cands(pp), HC(pp), HZ(pp), WK(pp));
  if |rows| == 0 then
    Out(AsOf(pp), HC(pp), HZ(pp), WK(pp), R2(HC(pp) * 100.0), R2(WK(pp)), [], [], [], [], [], [], 0.0, 0.0, 0.0, 0.0, 0.0, None, None, None,
        U("NO_CANDIDATE_CLEARS"), F0(pp) + [U("NO_CANDIDATES")], NOTE_EMPTY(), BASIS())
  else FullOut(AsOf(pp), HC(pp), HZ(pp), WK(pp), F0(pp), rows)
}

// ---- specification helpers, separate from the model's functions ----
// JavaScript truthiness, written apart from the model's: null, false, 0 and "" are falsy.
predicate STruthy(j: J) { !(j.JNull? || j == JBool(false) || j == JNum(0.0) || j == JStr([])) }
// a calendar date written YYYY-MM-DD, written apart from the model's check
predicate SpecIso(v: Opt<J>) {
  v.Some? && v.v.JStr? && |v.v.s| == 10 && var s := v.v.s;
  s[4] == 45 && s[7] == 45 && (forall i | i in {0, 1, 2, 3, 5, 6, 8, 9} :: 48 <= s[i] <= 57)
  && var y := (s[0] - 48) * 1000 + (s[1] - 48) * 100 + (s[2] - 48) * 10 + (s[3] - 48); var m := (s[5] - 48) * 10 + (s[6] - 48); var d := (s[8] - 48) * 10 + (s[9] - 48);
  1 <= m <= 12 && 1 <= d && d <= (if m == 2 then (if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28) else if m in {4, 6, 9, 11} then 30 else 31)
}
lemma IsoEq(v: Opt<J>) ensures IsoDate(v) == SpecIso(v) { }
lemma TruthyEq(j: J) ensures Truthy(j) == STruthy(j) { }
function SpecName(c: J): J {
  match c
  case JObj(o) => (match Get(o, U("name")) case Some(n) => if STruthy(n) then n else JStr(U("Unnamed candidate")) case None => JStr(U("Unnamed candidate")))
  case _ => JStr(U("Unnamed candidate"))
}
// Number(c[k]) when it is finite, else 0; a falsy or non-object candidate has no fields.
function SpecNum(c: J, k: seq<int>): real {
  match c
  case JObj(o) => (match Get(o, k) case Some(v) => (match ToNumber(v) case Fin(r) => r case _ => 0.0) case None => 0.0)
  case _ => 0.0
}
function SpecNames(s: seq<Row>, keep: bool): seq<J> decreases |s| { if |s| == 0 then [] else if s[0].keep == keep then [s[0].name] + SpecNames(s[1..], keep) else SpecNames(s[1..], keep) }
// sum of net (0), hours (1) or horizon net (2) over the BUILD rows (onlyKeep) or all rows
function SpecSum(s: seq<Row>, what: int, onlyKeep: bool): real decreases |s| {
  if |s| == 0 then 0.0
  else (if onlyKeep && !s[0].keep then 0.0 else if what == 0 then s[0].net else if what == 1 then s[0].hours else s[0].hn) + SpecSum(s[1..], what, onlyKeep)
}
lemma NamesEq(s: seq<Row>, keep: bool) ensures Names(Keepers(s, keep)) == SpecNames(s, keep) decreases |s| {
  if |s| > 0 {
    NamesEq(s[1..], keep);
    if s[0].keep == keep { assert Keepers(s, keep) == [s[0]] + Keepers(s[1..], keep); assert ([s[0]] + Keepers(s[1..], keep))[1..] == Keepers(s[1..], keep); }
    else { assert Keepers(s, keep) == Keepers(s[1..], keep); }
  }
}
lemma SumEq(s: seq<Row>)
  ensures SumNet(Keepers(s, true)) == SpecSum(s, 0, true) && SumNet(s) == SpecSum(s, 0, false) && SumHours(Keepers(s, true)) == SpecSum(s, 1, true)
  ensures SumHn(Keepers(s, true)) == SpecSum(s, 2, true) && SumHn(s) == SpecSum(s, 2, false)
  decreases |s|
{
  if |s| > 0 {
    SumEq(s[1..]);
    if s[0].keep { assert Keepers(s, true) == [s[0]] + Keepers(s[1..], true); assert ([s[0]] + Keepers(s[1..], true))[1..] == Keepers(s[1..], true); }
    else { assert Keepers(s, true) == Keepers(s[1..], true); }
  }
}
lemma RowFacts(k: int, c: J, hc: real, hz: int, wk: real) requires hz >= 1
  ensures var r := MkRow(k, c, hc, hz, wk); r.idx == k && r.name == SpecName(c) && r.hours == Max(0.0, SpecNum(c, U("hours_saved_per_week"))) && r.rate == Max(0.0, SpecNum(c, U("loaded_hourly_rate_usd"))) && r.err == Max(0.0, SpecNum(c, U("error_cost_avoided_usd_month"))) && r.build == Max(0.0, SpecNum(c, U("build_cost_usd"))) && r.sub == Max(0.0, SpecNum(c, U("subscription_usd_month")))
  ensures var r := MkRow(k, c, hc, hz, wk); r.value == r.hours * wk * r.rate + r.err && r.rec == r.sub * (1.0 + hc) && r.bm * (hz as real) == r.build && r.tco == r.rec + r.bm && r.net == r.value - r.tco
  ensures var r := MkRow(k, c, hc, hz, wk); (if r.value - r.rec > 0.0 then r.be.BE? && r.be.x * (r.value - r.rec) == r.build else r.be.NoBE?) && r.keep == (r.net >= 0.0) && r.hn == r.net * (hz as real)
{
  reveal MkRow();
  var c1 := if Truthy(c) then c else JObj([]); var nm := F(Some(c1), U("name")); if nm.Some? { TruthyEq(nm.v); }
  var r := MkRow(k, c, hc, hz, wk);
  if r.value - r.rec > 0.0 { DivMul(r.build, r.value - r.rec); }
  DivMul(r.build, hz as real);
}
lemma DivMul(a: real, b: real) requires b != 0.0 ensures (a / b) * b == a { }


lemma Parts(pp: Opt<J>)
  ensures var o := Compute(pp); var rows := MkRows(Cands(pp), HC(pp), HZ(pp), WK(pp)); o.rows == rows && o.hc == HC(pp) && o.hz == HZ(pp) && o.wk == WK(pp) && o.asof == AsOf(pp) && o.haircutPct == R2(HC(pp) * 100.0) && o.weeksPct == R2(WK(pp)) && o.cands == EchoList(rows) && o.basis == BASIS()
  ensures var o := Compute(pp); var rows := MkRows(Cands(pp), HC(pp), HZ(pp), WK(pp)); |rows| == 0 ==> o.rk == [] && o.ranked == [] && o.keepers == [] && o.droppers == [] && o.netKeep == 0.0 && o.netAll == 0.0 && o.hours == 0.0 && o.hnKeep == 0.0 && o.hnAll == 0.0 && o.best == None && o.fastest == None && o.fastestMonths == None && o.verdict == U("NO_CANDIDATE_CLEARS") && o.flags == F0(pp) + [U("NO_CANDIDATES")] && o.note == NOTE_EMPTY()
  ensures var o := Compute(pp); var rows := MkRows(Cands(pp), HC(pp), HZ(pp), WK(pp)); |rows| > 0 ==> o == FullOut(AsOf(pp), HC(pp), HZ(pp), WK(pp), F0(pp), rows)
{ reveal Compute(); reveal FullOut(); }
lemma FullParts(asof: Opt<seq<int>>, hc: real, hz: int, wk: real, f0: seq<seq<int>>, rows: seq<Row>) requires |rows| > 0
  ensures var o := FullOut(asof, hc, hz, wk, f0, rows); var rk := SortDesc(rows); var ks := Keepers(rk, true); var fa := Fastest(rk); o.rows == rows && o.rk == rk && o.ranked == ShapeList(rk) && o.keepers == Names(ks) && o.droppers == Names(Keepers(rk, false)) && o.netKeep == R2(SumNet(ks)) && o.netAll == R2(SumNet(rk)) && o.hours == R1(SumHours(ks)) && o.hnKeep == R2(SumHn(ks)) && o.hnAll == R2(SumHn(rk))
  ensures var o := FullOut(asof, hc, hz, wk, f0, rows); var rk := SortDesc(rows); var ks := Keepers(rk, true); var fa := Fastest(rk); o.best == Some(rk[0].name) && o.fastest == (if fa.Some? then Some(fa.v.name) else None) && o.fastestMonths == (if fa.Some? then Some(R1(fa.v.be.x)) else None) && o.verdict == (if |ks| == |rk| then U("ALL_CLEAR") else if |ks| > 0 then U("MIXED_LIST") else U("NO_CANDIDATE_CLEARS")) && o.flags == f0 + (if fa.None? then [U("NO_CANDIDATE_BREAKS_EVEN")] else []) && o.note == NOTE_FULL()
{ reveal FullOut(); }

lemma Globals(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures |o.rows| == |Cands(pp)| && |o.rk| == |o.rows| && |o.cands| == |o.rows| && |o.ranked| == |o.rows|
  ensures o.hc == Max(0.0, RawH(pp)) / 100.0 && o.wk == Max(1.0, RawW(pp)) && o.hz == (if RawZ(pp) + 0.5 < 2.0 then 1 else (RawZ(pp) + 0.5).Floor) && o.haircutPct == R2(o.hc * 100.0) && o.weeksPct == R2(o.wk)
  ensures o.flags == (if RawH(pp) < 0.0 then [U("HAIRCUT_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) < 1.0 then [U("HORIZON_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) != RawZ(pp).Floor as real then [U("HORIZON_ROUNDED_TO_WHOLE_MONTHS")] else []) + (if RawW(pp) < 1.0 then [U("WEEKS_PER_MONTH_CLAMPED_TO_FLOOR")] else []) + (if |o.rows| == 0 then [U("NO_CANDIDATES")] else if o.fastest.None? then [U("NO_CANDIDATE_BREAKS_EVEN")] else [])
  ensures o.asof == (if SpecIso(F(pp, U("as_of"))) then Some(F(pp, U("as_of")).v.s) else None)
  ensures o.note == (if |o.rows| == 0 then NOTE_EMPTY() else NOTE_FULL()) && o.basis == BASIS()
{
  Parts(pp); IsoEq(F(pp, U("as_of")));
  var rows := MkRows(Cands(pp), HC(pp), HZ(pp), WK(pp));
  if |rows| > 0 { FullParts(AsOf(pp), HC(pp), HZ(pp), WK(pp), F0(pp), rows); }
}

predicate RowOk(r: Row, hc: real, hz: int, wk: real) {
  r.value == r.hours * wk * r.rate + r.err && r.rec == r.sub * (1.0 + hc) && r.bm * (hz as real) == r.build && r.tco == r.rec + r.bm && r.net == r.value - r.tco
  && (if r.value - r.rec > 0.0 then r.be.BE? && r.be.x * (r.value - r.rec) == r.build else r.be.NoBE?) && r.keep == (r.net >= 0.0) && r.hn == r.net * (hz as real)
}
lemma RowOkFacts(k: int, c: J, hc: real, hz: int, wk: real) requires hz >= 1 ensures RowOk(MkRow(k, c, hc, hz, wk), hc, hz, wk) { RowFacts(k, c, hc, hz, wk); }
lemma RowsG(cs: seq<J>, hc: real, hz: int, wk: real, rows: seq<Row>, cands: seq<Echo>) requires hz >= 1 && rows == MkRows(cs, hc, hz, wk) && cands == EchoList(rows)
  ensures forall k :: 0 <= k < |rows| ==> rows[k].idx == k && rows[k].name == SpecName(cs[k]) && rows[k].hours == Max(0.0, SpecNum(cs[k], U("hours_saved_per_week"))) && rows[k].rate == Max(0.0, SpecNum(cs[k], U("loaded_hourly_rate_usd"))) && rows[k].err == Max(0.0, SpecNum(cs[k], U("error_cost_avoided_usd_month"))) && rows[k].build == Max(0.0, SpecNum(cs[k], U("build_cost_usd"))) && rows[k].sub == Max(0.0, SpecNum(cs[k], U("subscription_usd_month")))
  ensures forall k :: 0 <= k < |rows| ==> rows[k].value == rows[k].hours * wk * rows[k].rate + rows[k].err && rows[k].rec == rows[k].sub * (1.0 + hc) && rows[k].bm * (hz as real) == rows[k].build && rows[k].tco == rows[k].rec + rows[k].bm && rows[k].net == rows[k].value - rows[k].tco
  ensures forall k :: 0 <= k < |rows| ==> (if rows[k].value - rows[k].rec > 0.0 then rows[k].be.BE? && rows[k].be.x * (rows[k].value - rows[k].rec) == rows[k].build else rows[k].be.NoBE?)
  ensures forall k :: 0 <= k < |rows| ==> rows[k].keep == (rows[k].net >= 0.0) && rows[k].hn == rows[k].net * (hz as real)
  ensures forall k :: 0 <= k < |rows| ==> cands[k] == Echo(rows[k].name, R2(rows[k].hours), R2(rows[k].rate), R2(rows[k].err), R2(rows[k].build), R2(rows[k].sub))
{
  forall k | 0 <= k < |rows| ensures (rows[k].idx == k && rows[k].name == SpecName(cs[k]) && rows[k].hours == Max(0.0, SpecNum(cs[k], U("hours_saved_per_week"))) && rows[k].rate == Max(0.0, SpecNum(cs[k], U("loaded_hourly_rate_usd"))) && rows[k].err == Max(0.0, SpecNum(cs[k], U("error_cost_avoided_usd_month"))) && rows[k].build == Max(0.0, SpecNum(cs[k], U("build_cost_usd"))) && rows[k].sub == Max(0.0, SpecNum(cs[k], U("subscription_usd_month")))) && (rows[k].value == rows[k].hours * wk * rows[k].rate + rows[k].err && rows[k].rec == rows[k].sub * (1.0 + hc) && rows[k].bm * (hz as real) == rows[k].build && rows[k].tco == rows[k].rec + rows[k].bm && rows[k].net == rows[k].value - rows[k].tco) && ((if rows[k].value - rows[k].rec > 0.0 then rows[k].be.BE? && rows[k].be.x * (rows[k].value - rows[k].rec) == rows[k].build else rows[k].be.NoBE?)) && (rows[k].keep == (rows[k].net >= 0.0) && rows[k].hn == rows[k].net * (hz as real)) { RowFacts(k, cs[k], hc, hz, wk); }
}
lemma PartsRows(pp: Opt<J>) ensures var o := Compute(pp); o.hz >= 1 && o.rows == MkRows(Cands(pp), o.hc, o.hz, o.wk) && o.cands == EchoList(o.rows) { Parts(pp); }
lemma Rows(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures |o.rows| == |Cands(pp)| && |o.cands| == |o.rows|
  ensures forall k :: 0 <= k < |o.rows| ==> o.rows[k].idx == k && o.rows[k].name == SpecName(Cands(pp)[k]) && o.rows[k].hours == Max(0.0, SpecNum(Cands(pp)[k], U("hours_saved_per_week"))) && o.rows[k].rate == Max(0.0, SpecNum(Cands(pp)[k], U("loaded_hourly_rate_usd"))) && o.rows[k].err == Max(0.0, SpecNum(Cands(pp)[k], U("error_cost_avoided_usd_month"))) && o.rows[k].build == Max(0.0, SpecNum(Cands(pp)[k], U("build_cost_usd"))) && o.rows[k].sub == Max(0.0, SpecNum(Cands(pp)[k], U("subscription_usd_month")))
  ensures forall k :: 0 <= k < |o.rows| ==> o.rows[k].value == o.rows[k].hours * o.wk * o.rows[k].rate + o.rows[k].err && o.rows[k].rec == o.rows[k].sub * (1.0 + o.hc) && o.rows[k].bm * (o.hz as real) == o.rows[k].build && o.rows[k].tco == o.rows[k].rec + o.rows[k].bm && o.rows[k].net == o.rows[k].value - o.rows[k].tco
  ensures forall k :: 0 <= k < |o.rows| ==> (if o.rows[k].value - o.rows[k].rec > 0.0 then o.rows[k].be.BE? && o.rows[k].be.x * (o.rows[k].value - o.rows[k].rec) == o.rows[k].build else o.rows[k].be.NoBE?)
  ensures forall k :: 0 <= k < |o.rows| ==> o.rows[k].keep == (o.rows[k].net >= 0.0) && o.rows[k].hn == o.rows[k].net * (o.hz as real)
  ensures forall k :: 0 <= k < |o.rows| ==> o.cands[k] == Echo(o.rows[k].name, R2(o.rows[k].hours), R2(o.rows[k].rate), R2(o.rows[k].err), R2(o.rows[k].build), R2(o.rows[k].sub))
{
  PartsRows(pp);
  RowsG(Cands(pp), o.hc, o.hz, o.wk, o.rows, o.cands);
}

lemma {:vcs_split_on_every_assert} RankG(a: Opt<seq<int>>, hc: real, hz: int, wk: real, f0: seq<seq<int>>, rows: seq<Row>, o: Out) requires |rows| > 0 && IdxUp(rows) && o == FullOut(a, hc, hz, wk, f0, rows)
  ensures |o.rk| == |rows| && |o.ranked| == |rows|
  ensures multiset(o.rk) == multiset(o.rows)
  ensures forall i, j :: 0 <= i < j < |o.rk| ==> o.rk[i].net > o.rk[j].net || (o.rk[i].net == o.rk[j].net && o.rk[i].idx < o.rk[j].idx)
  ensures forall i :: 0 <= i < |o.rk| ==> o.ranked[i] == Shaped(o.rk[i].name, R2(o.rk[i].value), R2(o.rk[i].rec), R2(o.rk[i].bm), R2(o.rk[i].tco), R2(o.rk[i].net), if o.rk[i].be.BE? then Some(R1(o.rk[i].be.x)) else None, if o.rk[i].be.BE? then Some(R6(o.rk[i].be.x)) else None, if o.rk[i].keep then U("BUILD") else U("SKIP"), R2(o.rk[i].hn))
  ensures o.keepers == SpecNames(o.rk, true) && o.droppers == SpecNames(o.rk, false)
  ensures o.netKeep == R2(SpecSum(o.rk, 0, true)) && o.netAll == R2(SpecSum(o.rk, 0, false)) && o.hours == R1(SpecSum(o.rk, 1, true)) && o.hnKeep == R2(SpecSum(o.rk, 2, true)) && o.hnAll == R2(SpecSum(o.rk, 2, false))
  ensures o.best == (if |o.rk| > 0 then Some(o.rk[0].name) else None)
  ensures o.fastest.Some? <==> (exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE?)
  ensures o.fastest.Some? ==> exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE? && o.fastest == Some(o.rk[k].name) && o.fastestMonths == Some(R1(o.rk[k].be.x)) && (forall j :: 0 <= j < |o.rk| && o.rk[j].be.BE? ==> o.rk[j].be.x >= o.rk[k].be.x) && (forall j :: 0 <= j < k && o.rk[j].be.BE? ==> o.rk[j].be.x > o.rk[k].be.x)
  ensures o.fastest.None? ==> o.fastestMonths.None?
  ensures o.verdict == (if |o.rk| > 0 && forall k :: 0 <= k < |o.rk| ==> o.rk[k].keep then U("ALL_CLEAR") else if exists k :: 0 <= k < |o.rk| && o.rk[k].keep then U("MIXED_LIST") else U("NO_CANDIDATE_CLEARS"))
{
  SortOk(rows);
  FullParts(a, hc, hz, wk, f0, rows);
  var rk := SortDesc(rows);
  NamesEq(rk, true); NamesEq(rk, false); SumEq(rk);
  FastestOk(rk);
  if forall k :: 0 <= k < |rk| ==> rk[k].keep {
    KeepAll(rk);
  } else if exists k :: 0 <= k < |rk| && rk[k].keep {
    var k :| 0 <= k < |rk| && rk[k].keep; KeepSome(rk, k); KeepFewer(rk, k);
  } else {
    KeepNone(rk);
  }
}
lemma PartsO(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.hz >= 1 && o.rows == MkRows(Cands(pp), o.hc, o.hz, o.wk) && o.cands == EchoList(o.rows) && o.asof == AsOf(pp)
  ensures |o.rows| == 0 ==> o.rk == [] && o.ranked == [] && o.keepers == [] && o.droppers == [] && o.netKeep == 0.0 && o.netAll == 0.0 && o.hours == 0.0 && o.hnKeep == 0.0 && o.hnAll == 0.0 && o.best == None && o.fastest == None && o.fastestMonths == None && o.verdict == U("NO_CANDIDATE_CLEARS")
  ensures |o.rows| > 0 ==> o == FullOut(o.asof, o.hc, o.hz, o.wk, F0(pp), o.rows)
{ Parts(pp); }
lemma Ranking(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures |o.rows| == |Cands(pp)| && |o.rk| == |o.rows| && |o.cands| == |o.rows| && |o.ranked| == |o.rows|
  ensures multiset(o.rk) == multiset(o.rows)
  ensures forall i, j :: 0 <= i < j < |o.rk| ==> o.rk[i].net > o.rk[j].net || (o.rk[i].net == o.rk[j].net && o.rk[i].idx < o.rk[j].idx)
  ensures forall i :: 0 <= i < |o.rk| ==> o.ranked[i] == Shaped(o.rk[i].name, R2(o.rk[i].value), R2(o.rk[i].rec), R2(o.rk[i].bm), R2(o.rk[i].tco), R2(o.rk[i].net), if o.rk[i].be.BE? then Some(R1(o.rk[i].be.x)) else None, if o.rk[i].be.BE? then Some(R6(o.rk[i].be.x)) else None, if o.rk[i].keep then U("BUILD") else U("SKIP"), R2(o.rk[i].hn))
  ensures o.keepers == SpecNames(o.rk, true) && o.droppers == SpecNames(o.rk, false)
  ensures o.netKeep == R2(SpecSum(o.rk, 0, true)) && o.netAll == R2(SpecSum(o.rk, 0, false)) && o.hours == R1(SpecSum(o.rk, 1, true)) && o.hnKeep == R2(SpecSum(o.rk, 2, true)) && o.hnAll == R2(SpecSum(o.rk, 2, false))
  ensures o.best == (if |o.rk| > 0 then Some(o.rk[0].name) else None)
  ensures o.fastest.Some? <==> (exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE?)
  ensures o.fastest.Some? ==> exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE? && o.fastest == Some(o.rk[k].name) && o.fastestMonths == Some(R1(o.rk[k].be.x)) && (forall j :: 0 <= j < |o.rk| && o.rk[j].be.BE? ==> o.rk[j].be.x >= o.rk[k].be.x) && (forall j :: 0 <= j < k && o.rk[j].be.BE? ==> o.rk[j].be.x > o.rk[k].be.x)
  ensures o.fastest.None? ==> o.fastestMonths.None?
  ensures o.verdict == (if |o.rk| > 0 && forall k :: 0 <= k < |o.rk| ==> o.rk[k].keep then U("ALL_CLEAR") else if exists k :: 0 <= k < |o.rk| && o.rk[k].keep then U("MIXED_LIST") else U("NO_CANDIDATE_CLEARS"))
{
  PartsO(pp, o);
  RowsG(Cands(pp), o.hc, o.hz, o.wk, o.rows, o.cands);
  if |o.rows| > 0 { RankG(o.asof, o.hc, o.hz, o.wk, F0(pp), o.rows, o); }
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures |o.rows| == |Cands(pp)| && |o.rk| == |o.rows| && |o.cands| == |o.rows| && |o.ranked| == |o.rows|
  ensures o.hc == Max(0.0, RawH(pp)) / 100.0 && o.wk == Max(1.0, RawW(pp)) && o.hz == (if RawZ(pp) + 0.5 < 2.0 then 1 else (RawZ(pp) + 0.5).Floor) && o.haircutPct == R2(o.hc * 100.0) && o.weeksPct == R2(o.wk)
  ensures forall k :: 0 <= k < |o.rows| ==> o.rows[k].idx == k && o.rows[k].name == SpecName(Cands(pp)[k]) && o.rows[k].hours == Max(0.0, SpecNum(Cands(pp)[k], U("hours_saved_per_week"))) && o.rows[k].rate == Max(0.0, SpecNum(Cands(pp)[k], U("loaded_hourly_rate_usd"))) && o.rows[k].err == Max(0.0, SpecNum(Cands(pp)[k], U("error_cost_avoided_usd_month"))) && o.rows[k].build == Max(0.0, SpecNum(Cands(pp)[k], U("build_cost_usd"))) && o.rows[k].sub == Max(0.0, SpecNum(Cands(pp)[k], U("subscription_usd_month")))
  ensures forall k :: 0 <= k < |o.rows| ==> o.rows[k].value == o.rows[k].hours * o.wk * o.rows[k].rate + o.rows[k].err && o.rows[k].rec == o.rows[k].sub * (1.0 + o.hc) && o.rows[k].bm * (o.hz as real) == o.rows[k].build && o.rows[k].tco == o.rows[k].rec + o.rows[k].bm && o.rows[k].net == o.rows[k].value - o.rows[k].tco
  ensures forall k :: 0 <= k < |o.rows| ==> (if o.rows[k].value - o.rows[k].rec > 0.0 then o.rows[k].be.BE? && o.rows[k].be.x * (o.rows[k].value - o.rows[k].rec) == o.rows[k].build else o.rows[k].be.NoBE?)
  ensures forall k :: 0 <= k < |o.rows| ==> o.rows[k].keep == (o.rows[k].net >= 0.0) && o.rows[k].hn == o.rows[k].net * (o.hz as real)
  ensures forall k :: 0 <= k < |o.rows| ==> o.cands[k] == Echo(o.rows[k].name, R2(o.rows[k].hours), R2(o.rows[k].rate), R2(o.rows[k].err), R2(o.rows[k].build), R2(o.rows[k].sub))
  ensures multiset(o.rk) == multiset(o.rows)
  ensures forall i, j :: 0 <= i < j < |o.rk| ==> o.rk[i].net > o.rk[j].net || (o.rk[i].net == o.rk[j].net && o.rk[i].idx < o.rk[j].idx)
  ensures forall i :: 0 <= i < |o.rk| ==> o.ranked[i] == Shaped(o.rk[i].name, R2(o.rk[i].value), R2(o.rk[i].rec), R2(o.rk[i].bm), R2(o.rk[i].tco), R2(o.rk[i].net), if o.rk[i].be.BE? then Some(R1(o.rk[i].be.x)) else None, if o.rk[i].be.BE? then Some(R6(o.rk[i].be.x)) else None, if o.rk[i].keep then U("BUILD") else U("SKIP"), R2(o.rk[i].hn))
  ensures o.keepers == SpecNames(o.rk, true) && o.droppers == SpecNames(o.rk, false)
  ensures o.netKeep == R2(SpecSum(o.rk, 0, true)) && o.netAll == R2(SpecSum(o.rk, 0, false)) && o.hours == R1(SpecSum(o.rk, 1, true)) && o.hnKeep == R2(SpecSum(o.rk, 2, true)) && o.hnAll == R2(SpecSum(o.rk, 2, false))
  ensures o.best == (if |o.rk| > 0 then Some(o.rk[0].name) else None)
  ensures o.fastest.Some? <==> (exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE?)
  ensures o.fastest.Some? ==> exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE? && o.fastest == Some(o.rk[k].name) && o.fastestMonths == Some(R1(o.rk[k].be.x)) && (forall j :: 0 <= j < |o.rk| && o.rk[j].be.BE? ==> o.rk[j].be.x >= o.rk[k].be.x) && (forall j :: 0 <= j < k && o.rk[j].be.BE? ==> o.rk[j].be.x > o.rk[k].be.x)
  ensures o.fastest.None? ==> o.fastestMonths.None?
  ensures o.verdict == (if |o.rk| > 0 && forall k :: 0 <= k < |o.rk| ==> o.rk[k].keep then U("ALL_CLEAR") else if exists k :: 0 <= k < |o.rk| && o.rk[k].keep then U("MIXED_LIST") else U("NO_CANDIDATE_CLEARS"))
  ensures o.flags == (if RawH(pp) < 0.0 then [U("HAIRCUT_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) < 1.0 then [U("HORIZON_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) != RawZ(pp).Floor as real then [U("HORIZON_ROUNDED_TO_WHOLE_MONTHS")] else []) + (if RawW(pp) < 1.0 then [U("WEEKS_PER_MONTH_CLAMPED_TO_FLOOR")] else []) + (if |o.rows| == 0 then [U("NO_CANDIDATES")] else if o.fastest.None? then [U("NO_CANDIDATE_BREAKS_EVEN")] else [])
  ensures o.asof == (if SpecIso(F(pp, U("as_of"))) then Some(F(pp, U("as_of")).v.s) else None)
  ensures o.note == (if |o.rows| == 0 then NOTE_EMPTY() else NOTE_FULL()) && o.basis == BASIS()
{
  o := Compute(pp);
  Globals(pp, o); Rows(pp, o); Ranking(pp, o);
}

lemma KeepAll(s: seq<Row>) requires forall k :: 0 <= k < |s| ==> s[k].keep ensures |Keepers(s, true)| == |s| decreases |s| { if |s| > 0 { KeepAll(s[1..]); } }
lemma KeepNone(s: seq<Row>) requires forall k :: 0 <= k < |s| ==> !s[k].keep ensures |Keepers(s, true)| == 0 decreases |s| { if |s| > 0 { KeepNone(s[1..]); } }
lemma KeepLe(s: seq<Row>) ensures |Keepers(s, true)| <= |s| decreases |s| { if |s| > 0 { KeepLe(s[1..]); } }
lemma KeepSome(s: seq<Row>, k: int) requires 0 <= k < |s| && s[k].keep ensures |Keepers(s, true)| > 0 decreases |s| { if k > 0 { KeepSome(s[1..], k - 1); } }
lemma KeepFewer(s: seq<Row>, k: int) requires 0 <= k < |s| ensures (exists j :: 0 <= j < |s| && !s[j].keep) ==> |Keepers(s, true)| < |s| decreases |s| {
  if |s| > 0 { KeepLe(s[1..]); if exists j :: 1 <= j < |s| && !s[j].keep { var j :| 1 <= j < |s| && !s[j].keep; assert !s[1..][j - 1].keep; KeepFewer(s[1..], 0); } }
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{ hide *; reveal F, SpecIso, U;
  var o := TwinCompute(pp);
  assert |o.rows| == |Cands(pp)| && |o.rk| == |o.rows| && |o.cands| == |o.rows| && |o.ranked| == |o.rows|;
  assert o.hc == Max(0.0, RawH(pp)) / 100.0 && o.wk == Max(1.0, RawW(pp)) && o.hz == (if RawZ(pp) + 0.5 < 2.0 then 1 else (RawZ(pp) + 0.5).Floor) && o.haircutPct == R2(o.hc * 100.0) && o.weeksPct == R2(o.wk);
  assert forall k :: 0 <= k < |o.rows| ==> o.rows[k].idx == k && o.rows[k].name == SpecName(Cands(pp)[k]) && o.rows[k].hours == Max(0.0, SpecNum(Cands(pp)[k], U("hours_saved_per_week"))) && o.rows[k].rate == Max(0.0, SpecNum(Cands(pp)[k], U("loaded_hourly_rate_usd"))) && o.rows[k].err == Max(0.0, SpecNum(Cands(pp)[k], U("error_cost_avoided_usd_month"))) && o.rows[k].build == Max(0.0, SpecNum(Cands(pp)[k], U("build_cost_usd"))) && o.rows[k].sub == Max(0.0, SpecNum(Cands(pp)[k], U("subscription_usd_month")));
  assert forall k :: 0 <= k < |o.rows| ==> o.rows[k].value == o.rows[k].hours * o.wk * o.rows[k].rate + o.rows[k].err && o.rows[k].rec == o.rows[k].sub * (1.0 + o.hc) && o.rows[k].bm * (o.hz as real) == o.rows[k].build && o.rows[k].tco == o.rows[k].rec + o.rows[k].bm && o.rows[k].net == o.rows[k].value - o.rows[k].tco;
  assert forall k :: 0 <= k < |o.rows| ==> (if o.rows[k].value - o.rows[k].rec > 0.0 then o.rows[k].be.BE? && o.rows[k].be.x * (o.rows[k].value - o.rows[k].rec) == o.rows[k].build else o.rows[k].be.NoBE?);
  assert forall k :: 0 <= k < |o.rows| ==> o.rows[k].keep == (o.rows[k].net >= 0.0) && o.rows[k].hn == o.rows[k].net * (o.hz as real);
  assert forall k :: 0 <= k < |o.rows| ==> o.cands[k] == Echo(o.rows[k].name, R2(o.rows[k].hours), R2(o.rows[k].rate), R2(o.rows[k].err), R2(o.rows[k].build), R2(o.rows[k].sub));
  assert multiset(o.rk) == multiset(o.rows);
  assert forall i, j :: 0 <= i < j < |o.rk| ==> o.rk[i].net > o.rk[j].net || (o.rk[i].net == o.rk[j].net && o.rk[i].idx < o.rk[j].idx);
  assert forall i :: 0 <= i < |o.rk| ==> o.ranked[i] == Shaped(o.rk[i].name, R2(o.rk[i].value), R2(o.rk[i].rec), R2(o.rk[i].bm), R2(o.rk[i].tco), R2(o.rk[i].net), if o.rk[i].be.BE? then Some(R1(o.rk[i].be.x)) else None, if o.rk[i].be.BE? then Some(R6(o.rk[i].be.x)) else None, if o.rk[i].keep then U("BUILD") else U("SKIP"), R2(o.rk[i].hn));
  assert o.keepers == SpecNames(o.rk, true) && o.droppers == SpecNames(o.rk, false);
  assert o.netKeep == R2(SpecSum(o.rk, 0, true)) && o.netAll == R2(SpecSum(o.rk, 0, false)) && o.hours == R1(SpecSum(o.rk, 1, true)) && o.hnKeep == R2(SpecSum(o.rk, 2, true)) && o.hnAll == R2(SpecSum(o.rk, 2, false));
  assert o.best == (if |o.rk| > 0 then Some(o.rk[0].name) else None);
  assert o.fastest.Some? <==> (exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE?);
  assert o.fastest.Some? ==> exists k :: 0 <= k < |o.rk| && o.rk[k].be.BE? && o.fastest == Some(o.rk[k].name) && o.fastestMonths == Some(R1(o.rk[k].be.x)) && (forall j :: 0 <= j < |o.rk| && o.rk[j].be.BE? ==> o.rk[j].be.x >= o.rk[k].be.x) && (forall j :: 0 <= j < k && o.rk[j].be.BE? ==> o.rk[j].be.x > o.rk[k].be.x);
  assert o.fastest.None? ==> o.fastestMonths.None?;
  assert o.verdict == (if |o.rk| > 0 && forall k :: 0 <= k < |o.rk| ==> o.rk[k].keep then U("ALL_CLEAR") else if exists k :: 0 <= k < |o.rk| && o.rk[k].keep then U("MIXED_LIST") else U("NO_CANDIDATE_CLEARS"));
  assert o.flags == (if RawH(pp) < 0.0 then [U("HAIRCUT_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) < 1.0 then [U("HORIZON_CLAMPED_TO_FLOOR")] else []) + (if RawZ(pp) != RawZ(pp).Floor as real then [U("HORIZON_ROUNDED_TO_WHOLE_MONTHS")] else []) + (if RawW(pp) < 1.0 then [U("WEEKS_PER_MONTH_CLAMPED_TO_FLOOR")] else []) + (if |o.rows| == 0 then [U("NO_CANDIDATES")] else if o.fastest.None? then [U("NO_CANDIDATE_BREAKS_EVEN")] else []);
  assert o.asof == (if SpecIso(F(pp, U("as_of"))) then Some(F(pp, U("as_of")).v.s) else None);
  assert o.note == (if |o.rows| == 0 then NOTE_EMPTY() else NOTE_FULL()) && o.basis == BASIS();
}

// Witness: a half cent rounds up and 0.125 shows as 0.13, as Math.round does; one candidate (1 hour, $30, 4.33 weeks) is worth 129.9 a month.
lemma WitnessRound()
  ensures R2(0.125) == 0.13 && R2(-0.125) == -0.12 && R1(129.95) == 130.0
  ensures MkRow(0, JObj([(U("hours_saved_per_week"), JNum(1.0)), (U("loaded_hourly_rate_usd"), JNum(30.0))]), 0.2, 24, 4.33).value == 129.9
{
  reveal MkRow();
}
// Witness: two rows with the same net keep their input order, and a later row with a larger net moves ahead.
lemma WitnessStable()
  ensures var a := Row(0, JNull, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 5.0, NoBE, true, 0.0);
          var b := Row(1, JNull, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 5.0, NoBE, true, 0.0);
          var c := Row(2, JNull, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 7.0, BE(1.0), true, 0.0);
          SortDesc([a, b, c]) == [c, a, b] && Fastest([c, a, b]) == Some(c)
{
  var a := Row(0, JNull, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 5.0, NoBE, true, 0.0);
  var b := Row(1, JNull, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 5.0, NoBE, true, 0.0);
  var c := Row(2, JNull, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 7.0, BE(1.0), true, 0.0);
  assert [a, b, c][..2] == [a, b]; assert [a, b][..1] == [a]; assert [a][..0] == [];
  assert SortDesc([a]) == [a];
  assert Insert(b, [a]) == [a] + Insert(b, []) == [a, b];
  assert SortDesc([a, b]) == [a, b];
  assert Insert(c, [a, b]) == [c, a, b];
  assert Fastest([b]) == None; assert [c, a, b][1..] == [a, b]; assert [a, b][1..] == [b];
  assert Fastest([a, b]) == None;
}
