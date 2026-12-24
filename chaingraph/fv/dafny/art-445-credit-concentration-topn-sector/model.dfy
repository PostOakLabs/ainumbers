// Model of the credit concentration check: exposures with a non-empty name are totalled, listed
// largest first, rolled up by sector, scored with a Herfindahl-Hirschman index and compared with
// the declared single-name and sector limits. Numbers are exact rationals. Objects carrying their
// own toString key, and numeric text with an exponent above 400, are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real, t: seq<char>) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA(items: seq<J>) | JO(keys: seq<seq<char>>, vals: seq<J>)

// Result of the JavaScript Number conversion: a finite value or not finite (NaN, Infinity).
datatype NumR = Fin(r: real) | NonFin

function Field(keys: seq<seq<char>>, vals: seq<J>, k: seq<char>): J
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JU else if keys[0] == k then vals[0] else Field(keys[1..], vals[1..], k)
}
function Get(v: J, k: seq<char>): J { if v.JO? then Field(v.keys, v.vals, k) else JU }

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x, t) => x != 0.0
  case JNaN => false
  case JInf(n) => true
  case JS(s) => s != []
  case JA(a) => true
  case JO(k, w) => true
}

// The JavaScript String conversion.
function Str(v: J): seq<char>
  decreases v
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(x, t) => t
  case JNaN => "NaN"
  case JInf(n) => if n then "-Infinity" else "Infinity"
  case JS(s) => s
  case JA(a) => Join(a)
  case JO(k, w) => "[object Object]"
}
function Join(a: seq<J>): seq<char>
  decreases a
{
  if |a| == 0 then []
  else
    var head := if a[0].JU? || a[0].JN? then [] else Str(a[0]);
    if |a| == 1 then head else head + "," + Join(a[1..])
}

// An object carrying its own toString key makes the conversion throw; such values are outside the model.
predicate Plain(v: J)
  decreases v
{
  match v
  case JA(a) => forall i :: 0 <= i < |a| ==> Plain(a[i])
  case JO(k, w) => "toString" !in k
  case _ => true
}

predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c as int == 11 || c as int == 12 || c as int == 160 ||
  c as int == 5760 || (8192 <= c as int <= 8202) || c as int == 8232 || c as int == 8233 || c as int == 8239 ||
  c as int == 8287 || c as int == 12288 || c as int == 65279
}
function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s
}
function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}
function Trim(s: seq<char>): seq<char> { TrimRight(TrimLeft(s)) }

// Text to number, following the JavaScript numeric string grammar.
function DigitVal(c: char): int
{
  if '0' <= c <= '9' then c as int - '0' as int
  else if 'a' <= c <= 'f' then c as int - 'a' as int + 10
  else if 'A' <= c <= 'F' then c as int - 'A' as int + 10
  else 99
}
function DigitRun(s: seq<char>, base: int): nat
  ensures DigitRun(s, base) <= |s|
  decreases |s|
{
  if |s| > 0 && DigitVal(s[0]) < base then 1 + DigitRun(s[1..], base) else 0
}
function IntVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else IntVal(s[..|s| - 1], base) * base + DigitVal(s[|s| - 1])
}
function Pow10(n: nat): real
  ensures Pow10(n) >= 1.0
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}
const MaxDouble: real := 17976931348623157.0 * Pow10(292)

// NumBig marks an exponent too large to model.
datatype Parsed = PNum(n: NumR) | PBig

function Signed(neg: bool, m: real): Parsed
{
  if m > MaxDouble then PNum(NonFin) else PNum(Fin(if neg then -m else m))
}
function Decimal(s: seq<char>): Parsed
{
  var neg := |s| > 0 && s[0] == '-';
  var u := if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s;
  if u == "Infinity" then PNum(NonFin) else
  var ni := DigitRun(u, 10);
  var ip := u[..ni];
  var r1 := u[ni..];
  var dot := |r1| > 0 && r1[0] == '.';
  var r2 := if dot then r1[1..] else r1;
  var nf := if dot then DigitRun(r2, 10) else 0;
  var fp := r2[..nf];
  var r3 := r2[nf..];
  if ni == 0 && nf == 0 then PNum(NonFin) else
  var mant := (IntVal(ip, 10) as real) + (IntVal(fp, 10) as real) / Pow10(nf);
  if |r3| == 0 then Signed(neg, mant) else
  if r3[0] != 'e' && r3[0] != 'E' then PNum(NonFin) else
  var e0 := r3[1..];
  var eneg := |e0| > 0 && e0[0] == '-';
  var ed := if |e0| > 0 && (e0[0] == '-' || e0[0] == '+') then e0[1..] else e0;
  if |ed| == 0 || DigitRun(ed, 10) != |ed| then PNum(NonFin) else
  var e := IntVal(ed, 10);
  if e > 400 || e < 0 then PBig else
  Signed(neg, if eneg then mant / Pow10(e) else mant * Pow10(e))
}
function StrNum(s: seq<char>): Parsed
{
  var t := Trim(s);
  if |t| == 0 then PNum(Fin(0.0))
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X' || t[1] == 'o' || t[1] == 'O' || t[1] == 'b' || t[1] == 'B') then
    var base := if t[1] == 'x' || t[1] == 'X' then 16 else if t[1] == 'o' || t[1] == 'O' then 8 else 2;
    var d := t[2..];
    if |d| == 0 || DigitRun(d, base) != |d| then PNum(NonFin) else Signed(false, IntVal(d, base) as real)
  else Decimal(t)
}
// The JavaScript Number conversion of a value.
function Parse(v: J): Parsed
{
  match v
  case JU => PNum(NonFin)
  case JN => PNum(Fin(0.0))
  case JB(b) => PNum(Fin(if b then 1.0 else 0.0))
  case JNum(x, t) => PNum(Fin(x))
  case JNaN => PNum(NonFin)
  case JInf(n) => PNum(NonFin)
  case JS(s) => StrNum(s)
  case JA(a) => StrNum(Str(v))
  case JO(k, w) => PNum(NonFin)
}
// Number(v), replaced by zero when it is not finite.
function Num0(v: J): real
{
  var p := Parse(v);
  if p.PNum? && p.n.Fin? then p.n.r else 0.0
}
predicate Numeric(v: J) { Plain(v) && (!(v.JS? || v.JA?) || Parse(v).PNum?) }

// Math.round(v * 100) / 100 in exact arithmetic.
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

datatype Rec = Rec(name: seq<char>, sector: seq<char>, amount: real)
datatype Row = Row(name: seq<char>, sector: seq<char>, amount: real, pct_of_portfolio: real)
datatype Sec = Sec(sector: seq<char>, amount: real, pct_of_portfolio: real)
datatype NameB = NameB(name: seq<char>, pct_of_portfolio: real)
datatype SecB = SecB(sector: seq<char>, pct_of_portfolio: real)
datatype Opt = None | Some(v: seq<char>)

datatype Out = Out(portfolio_total: real, top_n: int, single_name_limit_pct: real, sector_limit_pct: real,
  top_n_exposures: seq<Row>, sector_totals: seq<Sec>, single_name_hhi: real, sector_hhi: real,
  single_name_breaches: seq<NameB>, sector_breaches: seq<SecB>, worst_single_name: Opt, worst_sector: Opt)

// String(x || '').trim()
function Text(v: J): seq<char> { if Truthy(v) then Trim(Str(v)) else [] }
function SectorOf(v: J): seq<char> { if Text(v) == [] then "unclassified" else Text(v) }
function RecOf(e: J): Rec { Rec(Text(Get(e, "name")), SectorOf(Get(e, "sector")), Num0(Get(e, "amount"))) }

// The exposures with a non-empty name, in input order.
function Kept(a: seq<J>): seq<Rec>
  decreases |a|
{
  if |a| == 0 then []
  else
    var r := RecOf(a[|a| - 1]);
    Kept(a[..|a| - 1]) + (if r.name != [] then [r] else [])
}
function Exposures(pp: J): seq<J>
{
  var v := Get(pp, "exposures");
  if v.JA? then v.items else []
}

predicate InDomain(pp: J)
{
  Numeric(Get(pp, "top_n")) && Numeric(Get(pp, "single_name_limit_pct")) && Numeric(Get(pp, "sector_limit_pct")) &&
  (forall e <- Exposures(pp) :: Plain(Get(e, "name")) && Plain(Get(e, "sector")) && Numeric(Get(e, "amount")))
}

// Math.max(0, Math.trunc(Number(v) || 5)); a negative value gives 0 either way.
function TopN(v: J): nat
{
  var x := Num0(v);
  if x == 0.0 then 5 else if x < 0.0 then 0 else x.Floor
}
function Limit(v: J, d: real): real { if Num0(v) == 0.0 then d else Num0(v) }

function Amounts(r: seq<Rec>): seq<real> { seq(|r|, i requires 0 <= i < |r| => r[i].amount) }
function Sum(k: seq<real>): real
  decreases |k|
{
  if |k| == 0 then 0.0 else Sum(k[..|k| - 1]) + k[|k| - 1]
}
function Pct(amount: real, total: real): real { if total > 0.0 then Round2((amount / total) * 100.0) else 0.0 }
function Sq(x: real): real { x * x }
function SumSq(k: seq<real>, total: real): real
  requires total > 0.0
  decreases |k|
{
  if |k| == 0 then 0.0 else SumSq(k[..|k| - 1], total) + Sq(k[|k| - 1] / total)
}
function Hhi(k: seq<real>, total: real): real { if total > 0.0 then Round2(SumSq(k, total) * 10000.0) else 0.0 }

// Number of the first n keys that are at least v.
function CountGE(k: seq<real>, v: real, n: nat): nat
  requires n <= |k|
  ensures CountGE(k, v, n) <= n
  decreases n
{
  if n == 0 then 0 else CountGE(k, v, n - 1) + (if k[n - 1] >= v then 1 else 0)
}
// Place of entry j among the first n keys when sorted largest first, ties in input order.
function Rank(k: seq<real>, j: nat, n: nat): nat
  requires j < |k| && n <= |k|
  ensures Rank(k, j, n) <= n
  ensures j < n ==> Rank(k, j, n) < n
  decreases n
{
  if n == 0 then 0 else Rank(k, j, n - 1) + (if k[n - 1] > k[j] || (k[n - 1] == k[j] && n - 1 < j) then 1 else 0)
}
lemma RankBelow(k: seq<real>, j: nat, n: nat)
  requires j < |k| && n <= |k|
  ensures Rank(k, j, n) + (if j < n then 1 else 0) <= CountGE(k, k[j], n)
  decreases n
{
  if n > 0 { RankBelow(k, j, n - 1); }
}
lemma RankAbove(k: seq<real>, j: nat, n: nat, v: real)
  requires j < |k| && n <= |k| && k[j] < v
  ensures CountGE(k, v, n) <= Rank(k, j, n)
  decreases n
{
  if n > 0 { RankAbove(k, j, n - 1, v); }
}

// Indices of the first n keys in sorted order.
function Order(k: seq<real>, n: nat): seq<nat>
  requires n <= |k|
  ensures |Order(k, n)| == n
  ensures forall i :: 0 <= i < n ==> Order(k, n)[i] < n
  decreases n
{
  if n == 0 then []
  else
    var a := Order(k, n - 1);
    var p := CountGE(k, k[n - 1], n - 1);
    a[..p] + [n - 1] + a[p..]
}
lemma OrderRank(k: seq<real>, n: nat)
  requires n <= |k|
  ensures forall j :: 0 <= j < n ==> Order(k, n)[Rank(k, j, n)] == j
  decreases n
{
  if n > 0 {
    var m := n - 1;
    OrderRank(k, m);
    var a := Order(k, m);
    var p := CountGE(k, k[m], m);
    forall j | 0 <= j < n
      ensures Order(k, n)[Rank(k, j, n)] == j
    {
      if j < m {
        if k[j] >= k[m] {
          RankBelow(k, j, m);
          CountMono(k, k[j], k[m], m);
          assert Rank(k, j, n) == Rank(k, j, m);
          RankUnder(k, j, m, k[m]);
          assert Rank(k, j, m) < p;
        } else {
          RankAbove(k, j, m, k[m]);
          assert Rank(k, j, n) == Rank(k, j, m) + 1;
        }
      } else {
        RankLast(k, m, m);
        assert Rank(k, m, n) == p;
      }
    }
  }
}
lemma CountMono(k: seq<real>, lo: real, hi: real, n: nat)
  requires n <= |k| && lo >= hi
  ensures CountGE(k, lo, n) <= CountGE(k, hi, n)
  decreases n
{
  if n > 0 { CountMono(k, lo, hi, n - 1); }
}
lemma RankUnder(k: seq<real>, j: nat, n: nat, v: real)
  requires j < n <= |k| && k[j] >= v
  ensures Rank(k, j, n) < CountGE(k, v, n)
{
  RankBelow(k, j, n);
  CountMono(k, k[j], v, n);
}
lemma RankLast(k: seq<real>, x: nat, n: nat)
  requires x < |k| && n <= x
  ensures Rank(k, x, n) == CountGE(k, k[x], n)
  decreases n
{
  if n > 0 { RankLast(k, x, n - 1); }
}
lemma RankInRange(k: seq<real>)
  ensures forall j :: 0 <= j < |k| ==> Order(k, |k|)[Rank(k, j, |k|)] == j
{
  OrderRank(k, |k|);
}

function RowOf(r: Rec, total: real): Row { Row(r.name, r.sector, r.amount, Pct(r.amount, total)) }
function Sorted(r: seq<Rec>, total: real): seq<Row>
{
  var o := Order(Amounts(r), |r|);
  seq(|r|, i requires 0 <= i < |r| => RowOf(r[o[i]], total))
}

// Sectors in order of first appearance.
function Sectors(r: seq<Rec>): seq<seq<char>>
  decreases |r|
{
  if |r| == 0 then []
  else
    var s := Sectors(r[..|r| - 1]);
    if r[|r| - 1].sector in s then s else s + [r[|r| - 1].sector]
}
function SectorSum(r: seq<Rec>, s: seq<char>): real
  decreases |r|
{
  if |r| == 0 then 0.0 else SectorSum(r[..|r| - 1], s) + (if r[|r| - 1].sector == s then r[|r| - 1].amount else 0.0)
}
function SecOf(r: seq<Rec>, s: seq<char>, total: real): Sec { Sec(s, Round2(SectorSum(r, s)), Pct(SectorSum(r, s), total)) }
function SecKeys(r: seq<Rec>): seq<real>
{
  var s := Sectors(r);
  seq(|s|, i requires 0 <= i < |s| => Round2(SectorSum(r, s[i])))
}
function SortedSecs(r: seq<Rec>, total: real): seq<Sec>
{
  var s := Sectors(r);
  var o := Order(SecKeys(r), |s|);
  seq(|s|, i requires 0 <= i < |s| => SecOf(r, s[o[i]], total))
}
function SecAmounts(s: seq<Sec>): seq<real> { seq(|s|, i requires 0 <= i < |s| => s[i].amount) }

function CountOverNames(r: seq<Rec>, total: real, lim: real): nat
  ensures CountOverNames(r, total, lim) <= |r|
  decreases |r|
{
  if |r| == 0 then 0 else CountOverNames(r[..|r| - 1], total, lim) + (if Pct(r[|r| - 1].amount, total) > lim then 1 else 0)
}
lemma PctMono(a: real, b: real, total: real)
  requires a <= b
  ensures Pct(a, total) <= Pct(b, total)
{
  if total > 0.0 {
    assert (a / total) * 100.0 <= (b / total) * 100.0 by {
      assert a / total <= b / total by { assert (b / total - a / total) * total == b - a; }
    }
    var x := (a / total) * 100.0 * 100.0 + 0.5;
    var y := (b / total) * 100.0 * 100.0 + 0.5;
    assert x <= y;
    assert x.Floor <= y.Floor;
  }
}
// Every row ranked at or ahead of an over-limit row is over the limit too.
lemma OverPrefix(r: seq<Rec>, total: real, lim: real, j: nat, n: nat)
  requires j < |r| && n <= |r| && Pct(r[j].amount, total) > lim
  ensures Rank(Amounts(r), j, n) + (if j < n then 1 else 0) <= CountOverNames(r[..n], total, lim)
  decreases n
{
  if n > 0 {
    OverPrefix(r, total, lim, j, n - 1);
    assert r[..n][..n - 1] == r[..n - 1];
    if Amounts(r)[n - 1] >= Amounts(r)[j] { PctMono(r[j].amount, r[n - 1].amount, total); }
  }
}

function CountOverSecs(s: seq<Sec>, lim: real): nat
  decreases |s|
{
  if |s| == 0 then 0 else CountOverSecs(s[..|s| - 1], lim) + (if s[|s| - 1].pct_of_portfolio > lim then 1 else 0)
}
function OverSecs(s: seq<Sec>, lim: real): seq<SecB>
  ensures |OverSecs(s, lim)| == CountOverSecs(s, lim)
  decreases |s|
{
  if |s| == 0 then []
  else
    var x := s[|s| - 1];
    OverSecs(s[..|s| - 1], lim) + (if x.pct_of_portfolio > lim then [SecB(x.sector, x.pct_of_portfolio)] else [])
}
lemma OverSecsAt(s: seq<Sec>, lim: real)
  ensures forall i :: 0 <= i < |s| && s[i].pct_of_portfolio > lim ==> CountOverSecs(s[..i], lim) < |OverSecs(s, lim)| && OverSecs(s, lim)[CountOverSecs(s[..i], lim)] == SecB(s[i].sector, s[i].pct_of_portfolio)
  decreases |s|
{
  if |s| > 0 {
    var p := s[..|s| - 1];
    OverSecsAt(p, lim);
    forall i | 0 <= i < |s| && s[i].pct_of_portfolio > lim
      ensures CountOverSecs(s[..i], lim) < |OverSecs(s, lim)| && OverSecs(s, lim)[CountOverSecs(s[..i], lim)] == SecB(s[i].sector, s[i].pct_of_portfolio)
    {
      if i < |s| - 1 { assert p[..i] == s[..i]; assert p[i] == s[i]; } else { assert s[..i] == p; }
    }
  }
}

function TopOf(pp: J, k: seq<Rec>): nat { if TopN(Get(pp, "top_n")) < |k| then TopN(Get(pp, "top_n")) else |k| }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.portfolio_total == Round2(Sum(Amounts(Kept(Exposures(pp)))))
  ensures o.top_n == (if Num0(Get(pp, "top_n")) == 0.0 then 5 else if Num0(Get(pp, "top_n")) < 0.0 then 0 else Num0(Get(pp, "top_n")).Floor)
  ensures o.single_name_limit_pct == (if Num0(Get(pp, "single_name_limit_pct")) == 0.0 then 10.0 else Num0(Get(pp, "single_name_limit_pct")))
  ensures o.sector_limit_pct == (if Num0(Get(pp, "sector_limit_pct")) == 0.0 then 25.0 else Num0(Get(pp, "sector_limit_pct")))
  ensures |o.top_n_exposures| == (if o.top_n < |Kept(Exposures(pp))| then o.top_n else |Kept(Exposures(pp))|)
  ensures var k := Kept(Exposures(pp)); forall j :: 0 <= j < |k| && Rank(Amounts(k), j, |k|) < |o.top_n_exposures| ==> o.top_n_exposures[Rank(Amounts(k), j, |k|)] == Row(k[j].name, k[j].sector, k[j].amount, if o.portfolio_total > 0.0 then Round2((k[j].amount / o.portfolio_total) * 100.0) else 0.0)
  ensures |o.sector_totals| == |Sectors(Kept(Exposures(pp)))|
  ensures var k := Kept(Exposures(pp)); forall d :: 0 <= d < |Sectors(k)| && Rank(SecKeys(k), d, |Sectors(k)|) < |o.sector_totals| ==> o.sector_totals[Rank(SecKeys(k), d, |Sectors(k)|)] == Sec(Sectors(k)[d], Round2(SectorSum(k, Sectors(k)[d])), if o.portfolio_total > 0.0 then Round2((SectorSum(k, Sectors(k)[d]) / o.portfolio_total) * 100.0) else 0.0)
  ensures o.single_name_hhi == (if o.portfolio_total > 0.0 then Round2(SumSq(Amounts(Kept(Exposures(pp))), o.portfolio_total) * 10000.0) else 0.0)
  ensures o.sector_hhi == (if o.portfolio_total > 0.0 then Round2(SumSq(SecAmounts(o.sector_totals), o.portfolio_total) * 10000.0) else 0.0)
  ensures |o.single_name_breaches| == CountOverNames(Kept(Exposures(pp)), o.portfolio_total, o.single_name_limit_pct)
  ensures var k := Kept(Exposures(pp)); forall j :: 0 <= j < |k| && Pct(k[j].amount, o.portfolio_total) > o.single_name_limit_pct ==> Rank(Amounts(k), j, |k|) < |o.single_name_breaches| && o.single_name_breaches[Rank(Amounts(k), j, |k|)] == NameB(k[j].name, Pct(k[j].amount, o.portfolio_total))
  ensures |o.sector_breaches| == CountOverSecs(o.sector_totals, o.sector_limit_pct)
  ensures forall i :: 0 <= i < |o.sector_totals| && o.sector_totals[i].pct_of_portfolio > o.sector_limit_pct ==> CountOverSecs(o.sector_totals[..i], o.sector_limit_pct) < |o.sector_breaches| && o.sector_breaches[CountOverSecs(o.sector_totals[..i], o.sector_limit_pct)] == SecB(o.sector_totals[i].sector, o.sector_totals[i].pct_of_portfolio)
  ensures |Kept(Exposures(pp))| == 0 ==> o.worst_single_name == None
  ensures var k := Kept(Exposures(pp)); forall j :: 0 <= j < |k| && Rank(Amounts(k), j, |k|) == 0 ==> o.worst_single_name == Some(k[j].name)
  ensures o.worst_sector == (if |o.sector_totals| > 0 then Some(o.sector_totals[0].sector) else None)
{
  hide Num0, Kept, Exposures, Sum, SumSq, Rank, Order, CountGE, SectorSum, Sectors, Round2;
  var k := Kept(Exposures(pp));
  var total := Round2(Sum(Amounts(k)));
  var tn := TopN(Get(pp, "top_n"));
  var sl := Limit(Get(pp, "single_name_limit_pct"), 10.0);
  var cl := Limit(Get(pp, "sector_limit_pct"), 25.0);
  var sorted := Sorted(k, total);
  var secs := SortedSecs(k, total);
  var m := CountOverNames(k, total, sl);
  var nb := seq(m, i requires 0 <= i < m => NameB(sorted[i].name, sorted[i].pct_of_portfolio));
  o := Out(total, tn, sl, cl, sorted[..TopOf(pp, k)], secs, Hhi(Amounts(k), total), Hhi(SecAmounts(secs), total),
    nb, OverSecs(secs, cl),
    if |sorted| > 0 then Some(sorted[0].name) else None,
    if |secs| > 0 then Some(secs[0].sector) else None);
  RankInRange(Amounts(k));
  RankInRange(SecKeys(k));
  OverSecsAt(secs, cl);
  forall d | 0 <= d < |Sectors(k)| && Rank(SecKeys(k), d, |Sectors(k)|) < |secs|
    ensures secs[Rank(SecKeys(k), d, |Sectors(k)|)] == SecOf(k, Sectors(k)[d], total)
  {
    assert |SecKeys(k)| == |Sectors(k)|;
    assert Order(SecKeys(k), |Sectors(k)|)[Rank(SecKeys(k), d, |Sectors(k)|)] == d;
  }
  forall j | 0 <= j < |k| && Pct(k[j].amount, total) > sl
    ensures Rank(Amounts(k), j, |k|) < m && nb[Rank(Amounts(k), j, |k|)] == NameB(k[j].name, Pct(k[j].amount, total))
  {
    OverPrefix(k, total, sl, j, |k|);
    assert k[..|k|] == k;
    var r := Rank(Amounts(k), j, |k|);
    assert Order(Amounts(k), |k|)[r] == j;
    assert sorted[r] == RowOf(k[j], total);
    assert nb[r] == NameB(sorted[r].name, sorted[r].pct_of_portfolio);
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  reveal Amounts, SecKeys;
  var o := TwinCompute(pp);
  assert o.portfolio_total == Round2(Sum(Amounts(Kept(Exposures(pp)))));
  assert o.top_n == (if Num0(Get(pp, "top_n")) == 0.0 then 5 else if Num0(Get(pp, "top_n")) < 0.0 then 0 else Num0(Get(pp, "top_n")).Floor);
  assert o.single_name_limit_pct == (if Num0(Get(pp, "single_name_limit_pct")) == 0.0 then 10.0 else Num0(Get(pp, "single_name_limit_pct")));
  assert o.sector_limit_pct == (if Num0(Get(pp, "sector_limit_pct")) == 0.0 then 25.0 else Num0(Get(pp, "sector_limit_pct")));
  assert |o.top_n_exposures| == (if o.top_n < |Kept(Exposures(pp))| then o.top_n else |Kept(Exposures(pp))|);
  assert (var k := Kept(Exposures(pp)); forall j :: 0 <= j < |k| && Rank(Amounts(k), j, |k|) < |o.top_n_exposures| ==> o.top_n_exposures[Rank(Amounts(k), j, |k|)] == Row(k[j].name, k[j].sector, k[j].amount, if o.portfolio_total > 0.0 then Round2((k[j].amount / o.portfolio_total) * 100.0) else 0.0));
  assert |o.sector_totals| == |Sectors(Kept(Exposures(pp)))|;
  assert (var k := Kept(Exposures(pp)); forall d :: 0 <= d < |Sectors(k)| && Rank(SecKeys(k), d, |Sectors(k)|) < |o.sector_totals| ==> o.sector_totals[Rank(SecKeys(k), d, |Sectors(k)|)] == Sec(Sectors(k)[d], Round2(SectorSum(k, Sectors(k)[d])), if o.portfolio_total > 0.0 then Round2((SectorSum(k, Sectors(k)[d]) / o.portfolio_total) * 100.0) else 0.0));
  assert o.single_name_hhi == (if o.portfolio_total > 0.0 then Round2(SumSq(Amounts(Kept(Exposures(pp))), o.portfolio_total) * 10000.0) else 0.0);
  assert o.sector_hhi == (if o.portfolio_total > 0.0 then Round2(SumSq(SecAmounts(o.sector_totals), o.portfolio_total) * 10000.0) else 0.0);
  assert |o.single_name_breaches| == CountOverNames(Kept(Exposures(pp)), o.portfolio_total, o.single_name_limit_pct);
  assert (var k := Kept(Exposures(pp)); forall j :: 0 <= j < |k| && Pct(k[j].amount, o.portfolio_total) > o.single_name_limit_pct ==> Rank(Amounts(k), j, |k|) < |o.single_name_breaches| && o.single_name_breaches[Rank(Amounts(k), j, |k|)] == NameB(k[j].name, Pct(k[j].amount, o.portfolio_total)));
  assert |o.sector_breaches| == CountOverSecs(o.sector_totals, o.sector_limit_pct);
  assert forall i :: 0 <= i < |o.sector_totals| && o.sector_totals[i].pct_of_portfolio > o.sector_limit_pct ==> CountOverSecs(o.sector_totals[..i], o.sector_limit_pct) < |o.sector_breaches| && o.sector_breaches[CountOverSecs(o.sector_totals[..i], o.sector_limit_pct)] == SecB(o.sector_totals[i].sector, o.sector_totals[i].pct_of_portfolio);
  assert |Kept(Exposures(pp))| == 0 ==> o.worst_single_name == None;
  assert (var k := Kept(Exposures(pp)); forall j :: 0 <= j < |k| && Rank(Amounts(k), j, |k|) == 0 ==> o.worst_single_name == Some(k[j].name));
  assert o.worst_sector == (if |o.sector_totals| > 0 then Some(o.sector_totals[0].sector) else None);
}
