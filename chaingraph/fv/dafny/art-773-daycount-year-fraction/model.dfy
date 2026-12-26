// Dafny model of compute() for art-773-daycount-year-fraction (output_payload).
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Dates and day counts are exact integers; the year fraction is an exact rational.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
datatype Date = Date(y: int, m: int, d: int)
datatype R1 = R1(date: Opt<seq<int>>, rolled: bool, refusal: Opt<seq<int>>)
datatype RP = RP(s: R1, e: R1)
// Year-fraction result: thrown, refused with a code, or numerator over denominator before reduction.
datatype FR = FThrow | FRef(code: seq<int>) | FOk(n: int, d: int)
datatype Res = Throws | Out(mode: Opt<seq<int>>, start: J, end: J, frac: Opt<(int, int)>, fv: Opt<real>, parts: Opt<seq<(int, int)>>,
  bdays: Opt<int>, rolls: Opt<seq<RP>>, refusal: Opt<seq<int>>, caveats: seq<seq<int>>, note: seq<int>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const CONVS: seq<seq<int>> := [U("UNIT_PERIOD"), U("30_360_US"), U("30E_360"), U("30E_360_ISDA"), U("ACT_360"), U("ACT_365F"), U("ACT_ACT_ISDA"), U("ACT_ACT_ICMA"), U("BUS_252")]
const ROLLS: seq<seq<int>> := [U("following"), U("modified_following"), U("preceding")]
const NOTE_MODE: seq<int> := U("mode must be one of the nine declared day-count modes: the seven _amort modes plus ACT_ACT_ICMA and BUS_252.")
const NOTE_REF: seq<int> := U("structured refusal: the declared inputs are outside the mode's domain; no fraction is silently defaulted (defect D3 discipline).")
const NOTE_OK: seq<int> := U("fraction is the exact gcd-reduced integer rational {num, den}; fraction_value is the declared single-division float convenience form. Round once, after multiplying.")

// ---- shared helpers: JSON access, Number(), integer text, gcd, Julian Day Number ----
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt<J> decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function G(x: Opt<J>, k: string): Opt<J> { if x.Some? && x.v.JObj? then Lookup(x.v.o, U(k)) else None }
predicate Nullish(x: Opt<J>) { x.None? || x.v.JNull? }
function Echo(x: Opt<J>): J { if x.None? then JNull else x.v }

datatype Num = Fin(r: real) | PInf | NInf | NaN
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029 || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0 else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base); if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int ensures -1 <= IndexOf(s, c) < |s| decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
function Mantissa(m: seq<int>): Opt<real> {
  var dot := IndexOf(m, 46);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some(DigitsVal(m) as real) else None)
  else var ip := m[..dot]; var fp := m[dot + 1..];
    if |ip| + |fp| > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None
}
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else var e1 := IndexOf(s, 101); var e2 := IndexOf(s, 69); var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some(x) => Fin(x) case None => NaN)
    else var m := s[..e]; var ex := s[e + 1..]; var neg := |ex| > 0 && ex[0] == 45;
      var digs := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
      if IndexOf(m, 101) >= 0 || IndexOf(m, 69) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m) case None => NaN case Some(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function StrNum(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == 45 then Neg(Unsigned(s[1..])) else if s[0] == 43 then Unsigned(s[1..]) else Unsigned(s)
}
// Number(v) for a JSON value; inside an array, String() of the one element.
function ToNum(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ElemNum(a[0]) else NaN
}
function ElemNum(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ElemNum(a[0]) else NaN
}

function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function Pad2(n: int): seq<int> { (if n < 10 then [48] else []) + IntText(n) }

opaque function Gcd(a: nat, b: nat): nat decreases b { if b == 0 then a else Gcd(b, a % b) }
function Abs(x: int): nat { if x < 0 then -x else x }
// rational(): gcd-reduced, a zero numerator becomes 0/1.
opaque function Reduce(n: int, d: int): (int, int) { var g := Gcd(Abs(n), Abs(d)); var h := if g == 0 then 1 else g; (n / h, d / h) }

opaque function Quot(n: int, d: int): real { if d == 0 then 0.0 else n as real / d as real }

function Jdn(y: int, m: int, d: int): int {
  var a := (14 - m) / 12; var yy := y + 4800 - a; var mm := m + 12 * a - 3;
  d + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400 - 32045
}
function Inv(j: int): Date {
  var a := j + 32044; var b := (4 * a + 3) / 146097; var c := a - (146097 * b) / 4; var dd := (4 * c + 3) / 1461;
  var e := c - (1461 * dd) / 4; var mm := (5 * e + 2) / 153;
  Date(100 * b + dd - 4800 + mm / 10, mm + 3 - 12 * (mm / 10), e - (153 * mm + 2) / 5 + 1)
}
function JdnOf(x: Date): int { Jdn(x.y, x.m, x.d) }
function Weekday(j: int): int { (j + 1) % 7 }
function IsoOf(x: Date): seq<int> { (if x.y < 10 then U("000") else if x.y < 100 then U("00") else if x.y < 1000 then U("0") else []) + IntText(x.y) + [45] + Pad2(x.m) + [45] + Pad2(x.d) }
function DateText(x: Date): seq<int> { IntText(x.y) + [45] + Pad2(x.m) + [45] + Pad2(x.d) }

// ---- the model: compute() as the kernel writes it ----
// String(v) where it can match the date pattern: a string, or a one-element array holding one.
function Txt(v: Opt<J>): Opt<seq<int>> { if v.None? then None else TxtJ(v.v) }
function TxtJ(v: J): Opt<seq<int>> { match v case JStr(s) => Some(s) case JArr(a) => if |a| == 1 then TxtJ(a[0]) else None case _ => None }
function ParseISO(v: Opt<J>): Opt<Date> {
  var t := Txt(v);
  if t.None? then None
  else var s := t.v;
    if !(|s| == 10 && s[4] == 45 && s[7] == 45 && AllDigits(s[0..4]) && AllDigits(s[5..7]) && AllDigits(s[8..10])) then None
    else var y := DigitsVal(s[0..4]); var mo := DigitsVal(s[5..7]); var d := DigitsVal(s[8..10]);
      if !(mo >= 1 && mo <= 12) then None else if !(d >= 1 && d <= 31) then None else Some(Date(y, mo, d))
}
predicate IsLeap(y: int) { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
function DaysInMonth(y: int, m: int): int { if m == 2 && IsLeap(y) then 29 else [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][if 1 <= m <= 12 then m - 1 else 0] }
function YLen(y: int): int { if IsLeap(y) then 366 else 365 }
function Actual(a: Date, b: Date): int { JdnOf(b) - JdnOf(a) }
predicate Truthy(x: Opt<J>) {
  x.Some? && match x.v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case _ => true
}
predicate IntIn06(w: J) { w.JNum? && w.r == w.r.Floor as real && 0.0 <= w.r <= 6.0 }
function NormCal(cal: Opt<J>): Opt<seq<int>> {
  if cal.None? || !(cal.v.JArr? || cal.v.JObj?) then Some(U("REFUSED_NO_CALENDAR"))
  else var h := G(cal, "holidays"); var w := G(cal, "weekend");
    if !Nullish(h) && (!h.v.JArr? || |h.v.a| > 5000) then Some(U("REFUSED_NO_CALENDAR"))
    else if !Nullish(w) && (!w.v.JArr? || exists i :: 0 <= i < |w.v.a| && !IntIn06(w.v.a[i])) then Some(U("REFUSED_NO_CALENDAR"))
    else None
}
predicate IsBD(j: int, cal: Opt<J>) {
  var w := G(cal, "weekend"); var h := G(cal, "holidays");
  !(w.Some? && w.v.JArr? && JNum(Weekday(j) as real) in w.v.a) && !(h.Some? && h.v.JArr? && JStr(IsoOf(Inv(j))) in h.v.a)
}
function BWalk(j: int, end: int, cal: Opt<J>, n: int): int decreases end - j
{
  if j < end then BWalk(j + 1, end, cal, if IsBD(j + 1, cal) then n + 1 else n) else n
}
opaque function BusDays(a: Date, b: Date, cal: Opt<J>): Opt<int> {
  var j := JdnOf(a); var end := JdnOf(b); if end - j > 366000 then None else Some(BWalk(j, end, cal, 0))
}
function Icma(sch: seq<J>, i: nat, d1: Date, d2: Date, f: int): FR decreases |sch| - i
{
  if i >= |sch| then FRef(U("REFUSED_SCHEDULE_RANGE"))
  else if sch[i].JNull? then FThrow
  else var ps := ParseISO(G(Some(sch[i]), "start")); var pe := ParseISO(G(Some(sch[i]), "end"));
    if ps.None? || pe.None? then FRef(U("REFUSED_BAD_DATE"))
    else if Actual(ps.v, pe.v) <= 0 then FRef(U("REFUSED_DATE_ORDER"))
    else if Actual(ps.v, d1) >= 0 && Actual(d2, pe.v) >= 0 then FOk(Actual(d1, d2), Actual(ps.v, pe.v) * f)
    else Icma(sch, i + 1, d1, d2, f)
}
function D30(a: Date, b: Date, D1: int, D2: int): FR { FOk(360 * (b.y - a.y) + 30 * (b.m - a.m) + (D2 - D1), 360) }
function Fraction(mode: seq<int>, pp: Opt<J>, d1: Date, d2: Date): FR {
  if mode == U("30_360_US") then var D1 := if d1.d == 31 then 30 else d1.d; D30(d1, d2, D1, if d2.d == 31 && D1 > 29 then 30 else d2.d)
  else if mode == U("30E_360") then D30(d1, d2, if d1.d == 31 then 30 else d1.d, if d2.d == 31 then 30 else d2.d)
  else if mode == U("30E_360_ISDA") then
    var feb1 := d1.m == 2 && d1.d == DaysInMonth(d1.y, 2); var feb2 := d2.m == 2 && d2.d == DaysInMonth(d2.y, 2) && !Truthy(G(pp, "is_termination"));
    D30(d1, d2, if feb1 || d1.d == 31 then 30 else d1.d, if feb2 || d2.d == 31 then 30 else d2.d)
  else if mode == U("ACT_360") then FOk(Actual(d1, d2), 360)
  else if mode == U("ACT_365F") then FOk(Actual(d1, d2), 365)
  else if mode == U("ACT_ACT_ISDA") then
    (if d1.y == d2.y then FOk(Actual(d1, d2), YLen(d1.y))
     else var a := Actual(d1, Date(d1.y + 1, 1, 1)); var b := Actual(Date(d2.y, 1, 1), d2); var da := YLen(d1.y); var db := YLen(d2.y);
       FOk(a * db + b * da + (d2.y - d1.y - 1) * da * db, da * db))
  else if mode == U("ACT_ACT_ICMA") then
    var sch := G(pp, "schedule"); var fq := G(pp, "frequency");
    if !(sch.Some? && sch.v.JArr?) || |sch.v.a| == 0 then FRef(U("REFUSED_SCHEDULE_REQUIRED"))
    else if |sch.v.a| > 1200 then FRef(U("REFUSED_SCHEDULE_TOO_LONG"))
    else var f := if Nullish(fq) then 2 else if fq.v.JNum? && fq.v.r in {1.0, 2.0, 4.0, 12.0} then fq.v.r.Floor else 0;
      if f == 0 then FRef(U("REFUSED_BAD_FREQUENCY")) else Icma(sch.v.a, 0, d1, d2, f)
  else if mode == U("BUS_252") then
    var cal := G(pp, "calendar"); var r := NormCal(cal);
    if r.Some? then FRef(r.v) else var n := BusDays(d1, d2, cal); if n.None? then FRef(U("REFUSED_DATE_OUT_OF_RANGE")) else FOk(n.v, 252)
  else
    var uf := G(pp, "unit_fraction"); var f := if Nullish(uf) then Fin(1.0) else ToNum(uf.v);
    if !(f.Fin? && f.r > 0.0 && f.r <= 1.0) then FRef(U("REFUSED_BAD_UNIT_FRACTION")) else FOk((f.r * 1000000000.0 + 0.5).Floor, 1000000000)
}
opaque function FracOf(pp: Opt<J>): FR
  ensures FracOf(pp).FOk? ==> G(pp, "mode").Some? && G(pp, "mode").v.JStr? && ParseISO(G(pp, "start")).Some? && ParseISO(G(pp, "end")).Some?
{
  var mode := G(pp, "mode");
  if !(mode.Some? && mode.v.JStr? && mode.v.s in CONVS) then FRef(U("REFUSED_UNKNOWN_CONVENTION"))
  else var d1 := ParseISO(G(pp, "start")); var d2 := ParseISO(G(pp, "end"));
    if d1.None? || d2.None? || d1.v.d > DaysInMonth(d1.v.y, d1.v.m) || d2.v.d > DaysInMonth(d2.v.y, d2.v.m) then FRef(U("REFUSED_BAD_DATE"))
    else if Actual(d1.v, d2.v) < 0 then FRef(U("REFUSED_DATE_ORDER"))
    else Fraction(mode.v.s, pp, d1.v, d2.v)
}
function FullYears(y: int, y2: int, acc: seq<(int, int)>): seq<(int, int)> decreases y2 - y
{
  if y < y2 then FullYears(y + 1, y2, acc + [(YLen(y), YLen(y))]) else acc
}
opaque function Parts(d1: Date, d2: Date): seq<(int, int)> {
  if d1.y == d2.y then [(Actual(d1, d2), YLen(d1.y))]
  else FullYears(d1.y + 1, d2.y, [(Actual(d1, Date(d1.y + 1, 1, 1)), YLen(d1.y))]) + [(Actual(Date(d2.y, 1, 1), d2), YLen(d2.y))]
}
function RWalk(j: int, dir: int, steps: int, cal: Opt<J>): (int, int) decreases 400 - steps
{
  if !IsBD(j, cal) && steps < 400 then RWalk(j + dir, dir, steps + 1, cal) else (j, steps)
}
function Roll(x: Opt<Date>, conv: seq<int>, cal: Opt<J>): R1 {
  if x.None? then R1(None, false, Some(U("REFUSED_BAD_DATE")))
  else var c := NormCal(cal);
    if c.Some? then R1(None, false, c)
    else var j0 := JdnOf(x.v);
      if IsBD(j0, cal) then R1(Some(DateText(x.v)), false, None)
      else var w := RWalk(j0, if conv == U("preceding") then -1 else 1, 0, cal);
        if !IsBD(w.0, cal) then R1(None, false, Some(U("REFUSED_ROLL_UNBOUNDED")))
        else if conv == U("modified_following") && Inv(w.0).m != x.v.m then
          var b := RWalk(j0, -1, 0, cal);
          if !IsBD(b.0, cal) then R1(None, false, Some(U("REFUSED_ROLL_UNBOUNDED"))) else R1(Some(DateText(Inv(b.0))), true, None)
        else R1(Some(DateText(Inv(w.0))), true, None)
}
opaque function RollsOf(pp: Opt<J>, i: nat, acc: seq<RP>): seq<RP> decreases 3 - i
{
  if i < 3 then RollsOf(pp, i + 1, acc + [RP(Roll(ParseISO(G(pp, "start")), ROLLS[i], G(pp, "calendar")), Roll(ParseISO(G(pp, "end")), ROLLS[i], G(pp, "calendar")))]) else acc
}
opaque function LastRef(rs: seq<RP>, cur: Opt<seq<int>>): Opt<seq<int>> decreases |rs|
{
  if |rs| == 0 then cur else LastRef(rs[1..], if rs[0].e.refusal.Some? then rs[0].e.refusal else if rs[0].s.refusal.Some? then rs[0].s.refusal else cur)
}
function RefPayload(pp: Opt<J>, code: seq<int>, note: seq<int>): Res {
  var m := G(pp, "mode");
  Out(if m.Some? && m.v.JStr? then Some(m.v.s) else None, Echo(G(pp, "start")), Echo(G(pp, "end")), None, None, None, None, None, Some(code), [code], note)
}
opaque function Compute(pp0: Opt<J>): Res {
  var pp := if Truthy(pp0) then pp0 else Some(JObj([]));
  var r := FracOf(pp);
  if r.FThrow? then Throws
  else if r.FRef? && r.code == U("REFUSED_UNKNOWN_CONVENTION") then RefPayload(pp, r.code, NOTE_MODE)
  else if r.FRef? then RefPayload(pp, r.code, NOTE_REF)
  else
    var mode := G(pp, "mode").v.s; var d1 := ParseISO(G(pp, "start")).v; var d2 := ParseISO(G(pp, "end")).v;
    var rolls := if Nullish(G(pp, "calendar")) then None else Some(RollsOf(pp, 0, []));
    var rr := if rolls.None? then None else LastRef(rolls.v, None);
    Out(Some(mode), Echo(G(pp, "start")), Echo(G(pp, "end")), Some(Reduce(r.n, r.d)), Some(Quot(r.n, r.d)),
      if mode == U("ACT_ACT_ISDA") then Some(Parts(d1, d2)) else None,
      if mode == U("BUS_252") then BusDays(d1, d2, G(pp, "calendar")) else None,
      rolls, None, if rr.Some? then [rr.v] else [],
      if rr.Some? then NOTE_OK + U(" Roll output carries a structured refusal (") + rr.v + U("); fraction output above is unaffected.") else NOTE_OK)
}

// ==== Specification: the same rules written apart from the model ====
function SpPp(pp: Opt<J>): Opt<J> { if pp.None? then Some(JObj([])) else match pp.v case JNull => Some(JObj([])) case JBool(b) => if b then pp else Some(JObj([])) case JNum(r) => if r == 0.0 then Some(JObj([])) else pp case JStr(s) => if s == [] then Some(JObj([])) else pp case _ => pp }
function SpMode(pp: Opt<J>): Opt<seq<int>> { var m := G(pp, "mode"); if m.Some? && m.v.JStr? && exists k :: 0 <= k < |CONVS| && CONVS[k] == m.v.s then Some(m.v.s) else None }
// The text a value's String() gives when that text can be a date: unwrap one-element arrays down to a string.
function SpText(v: J): Opt<seq<int>> { if v.JStr? then Some(v.s) else if v.JArr? && |v.a| == 1 then SpText(v.a[0]) else None }
predicate SpShape(s: seq<int>) { |s| == 10 && (forall i :: 0 <= i < 10 ==> (if i == 4 || i == 7 then s[i] == 45 else 48 <= s[i] <= 57)) }
function SpNum(s: seq<int>, lo: int, hi: int): int requires 0 <= lo <= hi <= |s| decreases hi - lo { if lo == hi then 0 else SpNum(s, lo, hi - 1) * 10 + s[hi - 1] - 48 }
// parseISODate: the pattern, a month 1..12 and a day 1..31 (no month-length test).
function SpLoose(v: Opt<J>): Opt<Date> {
  if v.None? || SpText(v.v).None? || !SpShape(SpText(v.v).v) then None
  else var s := SpText(v.v).v; var x := Date(SpNum(s, 0, 4), SpNum(s, 5, 7), SpNum(s, 8, 10));
    if 1 <= x.m <= 12 && 1 <= x.d <= 31 then Some(x) else None
}
function SpMonthLen(y: int, m: int): int { if m == 2 then (if y % 400 == 0 || (y % 4 == 0 && y % 100 != 0) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
function SpYear(y: int): int { SpMonthLen(y, 2) + 337 }
// A date that also fits its month.
function SpDate(v: Opt<J>): Opt<Date> { var x := SpLoose(v); if x.Some? && x.v.d <= SpMonthLen(x.v.y, x.v.m) then x else None }
function SpDays(a: Date, b: Date): int { Jdn(b.y, b.m, b.d) - Jdn(a.y, a.m, a.d) }
function Cap31(d: int): int { if d == 31 then 30 else d }
predicate SpFebEnd(x: Date) { x.m == 2 && x.d == SpMonthLen(x.y, 2) }
function SpCal(pp: Opt<J>): Opt<seq<int>> {
  var cal := G(pp, "calendar"); var h := G(cal, "holidays"); var w := G(cal, "weekend");
  if !(cal.Some? && (cal.v.JArr? || cal.v.JObj?)) then Some(U("REFUSED_NO_CALENDAR"))
  else if h.Some? && !h.v.JNull? && !(h.v.JArr? && |h.v.a| <= 5000) then Some(U("REFUSED_NO_CALENDAR"))
  else if w.Some? && !w.v.JNull? && !(w.v.JArr? && forall i :: 0 <= i < |w.v.a| ==> w.v.a[i].JNum? && w.v.a[i].r.Floor as real == w.v.a[i].r && 0.0 <= w.v.a[i].r <= 6.0) then Some(U("REFUSED_NO_CALENDAR"))
  else None
}
// A business day: its weekday is not a listed weekend day and its date text is not a listed holiday.
predicate SpBD(j: int, cal: Opt<J>) {
  var w := G(cal, "weekend"); var h := G(cal, "holidays");
  (w.None? || !w.v.JArr? || forall k :: 0 <= k < |w.v.a| ==> w.v.a[k] != JNum(((j + 1) % 7) as real)) && (h.None? || !h.v.JArr? || forall k :: 0 <= k < |h.v.a| ==> h.v.a[k] != JStr(IsoOf(Inv(j))))
}
// Business days in (lo, hi].
ghost function SpCount(lo: int, hi: int, cal: Opt<J>): int decreases hi - lo { if hi <= lo then 0 else (if SpBD(lo + 1, cal) then 1 else 0) + SpCount(lo + 1, hi, cal) }
ghost function SpIcma(sch: seq<J>, d1: Date, d2: Date, f: int): FR decreases |sch| {
  if sch == [] then FRef(U("REFUSED_SCHEDULE_RANGE"))
  else if sch[0] == JNull then FThrow
  else var p := G(Some(sch[0]), "start"); var q := G(Some(sch[0]), "end");
    if SpLoose(p).None? || SpLoose(q).None? then FRef(U("REFUSED_BAD_DATE"))
    else if SpDays(SpLoose(p).v, SpLoose(q).v) < 1 then FRef(U("REFUSED_DATE_ORDER"))
    else if SpDays(SpLoose(p).v, d1) >= 0 && SpDays(d2, SpLoose(q).v) >= 0 then FOk(SpDays(d1, d2), f * SpDays(SpLoose(p).v, SpLoose(q).v))
    else SpIcma(sch[1..], d1, d2, f)
}
// The year fraction before reduction, or the refusal, for each mode.
ghost function SpFrac(pp: Opt<J>): FR {
  var m := SpMode(pp); var a := SpDate(G(pp, "start")); var b := SpDate(G(pp, "end"));
  if m.None? then FRef(U("REFUSED_UNKNOWN_CONVENTION"))
  else if a.None? || b.None? then FRef(U("REFUSED_BAD_DATE"))
  else if SpDays(a.v, b.v) < 0 then FRef(U("REFUSED_DATE_ORDER"))
  else var x := a.v; var z := b.v; var dy := 360 * (z.y - x.y) + 30 * (z.m - x.m);
    if m.v == U("30_360_US") then FOk(dy + (if z.d == 31 && x.d >= 30 then 30 else z.d) - Cap31(x.d), 360)
    else if m.v == U("30E_360") then FOk(dy + Cap31(z.d) - Cap31(x.d), 360)
    else if m.v == U("30E_360_ISDA") then FOk(dy + (if SpFebEnd(z) && !Truthy(G(pp, "is_termination")) then 30 else Cap31(z.d)) - (if SpFebEnd(x) then 30 else Cap31(x.d)), 360)
    else if m.v == U("ACT_360") then FOk(SpDays(x, z), 360)
    else if m.v == U("ACT_365F") then FOk(SpDays(x, z), 365)
    else if m.v == U("ACT_ACT_ISDA") && x.y == z.y then FOk(SpDays(x, z), SpYear(x.y))
    else if m.v == U("ACT_ACT_ISDA") then FOk(SpDays(x, Date(x.y + 1, 1, 1)) * SpYear(z.y) + SpDays(Date(z.y, 1, 1), z) * SpYear(x.y) + (z.y - x.y - 1) * SpYear(x.y) * SpYear(z.y), SpYear(x.y) * SpYear(z.y))
    else if m.v == U("ACT_ACT_ICMA") then
      var s := G(pp, "schedule"); var f := G(pp, "frequency");
      if s.None? || !s.v.JArr? || s.v.a == [] then FRef(U("REFUSED_SCHEDULE_REQUIRED"))
      else if |s.v.a| > 1200 then FRef(U("REFUSED_SCHEDULE_TOO_LONG"))
      else if !(f.None? || f == Some(JNull) || f == Some(JNum(1.0)) || f == Some(JNum(2.0)) || f == Some(JNum(4.0)) || f == Some(JNum(12.0))) then FRef(U("REFUSED_BAD_FREQUENCY"))
      else SpIcma(s.v.a, x, z, if f.None? || f == Some(JNull) then 2 else f.v.r.Floor)
    else if m.v == U("BUS_252") then
      (if SpCal(pp).Some? then FRef(SpCal(pp).v) else if SpDays(x, z) > 366000 then FRef(U("REFUSED_DATE_OUT_OF_RANGE")) else FOk(SpCount(Jdn(x.y, x.m, x.d), Jdn(z.y, z.m, z.d), G(pp, "calendar")), 252))
    else var u := G(pp, "unit_fraction"); var v := if u.None? || u.v.JNull? then Fin(1.0) else ToNum(u.v);
      if v.Fin? && 0.0 < v.r <= 1.0 then FOk((1000000000.0 * v.r + 0.5).Floor, 1000000000) else FRef(U("REFUSED_BAD_UNIT_FRACTION"))
}
function SpFull(y: int, y2: int): seq<(int, int)> decreases y2 - y { if y >= y2 then [] else [(SpYear(y), SpYear(y))] + SpFull(y + 1, y2) }
// fractionParts: the days in each calendar year over that year's length.
function SpParts(x: Date, z: Date): seq<(int, int)> {
  if x.y == z.y then [(SpDays(x, z), SpYear(x.y))] else [(SpDays(x, Date(x.y + 1, 1, 1)), SpYear(x.y))] + SpFull(x.y + 1, z.y) + [(SpDays(Date(z.y, 1, 1), z), SpYear(z.y))]
}
// The least k from k0 up to 400 for which the day k steps away (forward or back) is a business day.
ghost function SpFind(j0: int, fwd: bool, k: int, cal: Opt<J>): Opt<int> decreases 401 - k {
  if k > 400 then None else if SpBD(if fwd then j0 + k else j0 - k, cal) then Some(k) else SpFind(j0, fwd, k + 1, cal)
}
ghost function SpRoll(x: Date, conv: seq<int>, pp: Opt<J>): R1 {
  var cal := G(pp, "calendar"); var j0 := Jdn(x.y, x.m, x.d); var fwd := conv != U("preceding");
  var k := SpFind(j0, fwd, 1, cal); var back := SpFind(j0, false, 1, cal);
  if SpCal(pp).Some? then R1(None, false, SpCal(pp))
  else if SpBD(j0, cal) then R1(Some(DateText(x)), false, None)
  else if k.None? then R1(None, false, Some(U("REFUSED_ROLL_UNBOUNDED")))
  else if conv == U("modified_following") && Inv(j0 + k.v).m != x.m then (if back.None? then R1(None, false, Some(U("REFUSED_ROLL_UNBOUNDED"))) else R1(Some(DateText(Inv(j0 - back.v))), true, None))
  else R1(Some(DateText(Inv(if fwd then j0 + k.v else j0 - k.v))), true, None)
}
ghost function SpRolls(pp: Opt<J>): seq<RP> {
  var a0 := SpDate(G(pp, "start")); var b0 := SpDate(G(pp, "end"));
  if a0.None? || b0.None? then [] else var a := a0.v; var b := b0.v;
  [RP(SpRoll(a, U("following"), pp), SpRoll(b, U("following"), pp)), RP(SpRoll(a, U("modified_following"), pp), SpRoll(b, U("modified_following"), pp)), RP(SpRoll(a, U("preceding"), pp), SpRoll(b, U("preceding"), pp))]
}
// The last refusal met, reading the rolls in order and each start before its end.
function SpLast(rs: seq<RP>): Opt<seq<int>> decreases |rs| {
  if rs == [] then None else var r := rs[|rs| - 1]; if r.e.refusal.Some? then r.e.refusal else if r.s.refusal.Some? then r.s.refusal else SpLast(rs[..|rs| - 1])
}

// ==== Lemmas: the model equals the specification ====
lemma LTxt(v: J) ensures TxtJ(v) == SpText(v) { if v.JArr? && |v.a| == 1 { LTxt(v.a[0]); } }
lemma LNum(s: seq<int>, lo: int, hi: int) requires 0 <= lo <= hi <= |s| && AllDigits(s[lo..hi]) ensures DigitsVal(s[lo..hi]) == SpNum(s, lo, hi) decreases hi - lo
{
  if lo < hi { assert s[lo..hi][..hi - lo - 1] == s[lo..hi - 1]; assert AllDigits(s[lo..hi - 1]); LNum(s, lo, hi - 1); }
}
lemma LShape(s: seq<int>) ensures (|s| == 10 && s[4] == 45 && s[7] == 45 && AllDigits(s[0..4]) && AllDigits(s[5..7]) && AllDigits(s[8..10])) <==> SpShape(s)
{
  if |s| == 10 {
    if SpShape(s) { assert forall i :: 0 <= i < 4 ==> s[0..4][i] == s[i]; assert forall i :: 0 <= i < 2 ==> s[5..7][i] == s[5 + i] && s[8..10][i] == s[8 + i]; }
    if s[4] == 45 && s[7] == 45 && AllDigits(s[0..4]) && AllDigits(s[5..7]) && AllDigits(s[8..10]) {
      forall i | 0 <= i < 10 ensures (if i == 4 || i == 7 then s[i] == 45 else 48 <= s[i] <= 57) {
        if i < 4 { assert s[0..4][i] == s[i]; } else if 4 < i < 7 { assert s[5..7][i - 5] == s[i]; } else if 7 < i { assert s[8..10][i - 8] == s[i]; }
      }
    }
  }
}
lemma LParse(v: Opt<J>) ensures ParseISO(v) == SpLoose(v)
{
  if v.Some? { LTxt(v.v); var t := TxtJ(v.v); if t.Some? { LShape(t.v); if SpShape(t.v) { LNum(t.v, 0, 4); LNum(t.v, 5, 7); LNum(t.v, 8, 10); } } }
}
lemma LDim(y: int, m: int) requires 1 <= m <= 12 ensures DaysInMonth(y, m) == SpMonthLen(y, m) && YLen(y) == SpYear(y) { }
lemma LCal(pp: Opt<J>) ensures NormCal(G(pp, "calendar")) == SpCal(pp) { }
lemma LBD(j: int, cal: Opt<J>) ensures IsBD(j, cal) == SpBD(j, cal) { }
lemma LCount(j: int, end: int, cal: Opt<J>, n: int) ensures BWalk(j, end, cal, n) == n + SpCount(j, end, cal) decreases end - j
{
  LBD(j + 1, cal); if j < end { LCount(j + 1, end, cal, if IsBD(j + 1, cal) then n + 1 else n); }
}
lemma LIcma(sch: seq<J>, i: nat, d1: Date, d2: Date, f: int) requires i <= |sch| ensures Icma(sch, i, d1, d2, f) == SpIcma(sch[i..], d1, d2, f) decreases |sch| - i
{
  if i < |sch| { LParse(G(Some(sch[i]), "start")); LParse(G(Some(sch[i]), "end")); assert sch[i..][1..] == sch[i + 1..]; LIcma(sch, i + 1, d1, d2, f); }
}
lemma LIcmaPos(sch: seq<J>, d1: Date, d2: Date, f: int) requires f >= 1 ensures SpIcma(sch, d1, d2, f).FOk? ==> SpIcma(sch, d1, d2, f).d >= 1 decreases |sch|
{
  if sch != [] && sch[0] != JNull {
    var p := G(Some(sch[0]), "start"); var q := G(Some(sch[0]), "end");
    if SpLoose(p).Some? && SpLoose(q).Some? { var x := SpDays(SpLoose(p).v, SpLoose(q).v); if x >= 1 { assert f * x >= x; } }
    LIcmaPos(sch[1..], d1, d2, f);
  }
}
lemma LDpos(pp: Opt<J>) ensures SpFrac(pp).FOk? ==> SpFrac(pp).d >= 1
{
  var s := G(pp, "schedule"); var f := G(pp, "frequency"); var a := SpDate(G(pp, "start")); var b := SpDate(G(pp, "end"));
  if s.Some? && s.v.JArr? && a.Some? && b.Some? { LIcmaPos(s.v.a, a.v, b.v, if f.None? || f == Some(JNull) then 2 else if f.Some? && f.v.JNum? && f.v.r >= 1.0 then f.v.r.Floor else 1); }
}
lemma LFrac(pp: Opt<J>) ensures FracOf(pp) == SpFrac(pp)
{
  reveal FracOf(); reveal BusDays();
  LParse(G(pp, "start")); LParse(G(pp, "end")); LCal(pp);
  var a := SpLoose(G(pp, "start")); var b := SpLoose(G(pp, "end"));
  if a.Some? && b.Some? {
    LDim(a.v.y, a.v.m); LDim(b.v.y, b.v.m); LDim(a.v.y, 2); LDim(b.v.y, 2);
    LCount(JdnOf(a.v), JdnOf(b.v), G(pp, "calendar"), 0);
    var s := G(pp, "schedule"); var f := G(pp, "frequency");
    if s.Some? && s.v.JArr? { var fq := if Nullish(f) then 2 else if f.v.JNum? then f.v.r.Floor else 0; LIcma(s.v.a, 0, a.v, b.v, fq); assert s.v.a[0..] == s.v.a; }
  }
}
lemma LFull(y: int, y2: int, acc: seq<(int, int)>) ensures FullYears(y, y2, acc) == acc + SpFull(y, y2) decreases y2 - y
{
  if y < y2 { LDim(y, 2); LFull(y + 1, y2, acc + [(YLen(y), YLen(y))]); assert acc + [(YLen(y), YLen(y))] + SpFull(y + 1, y2) == acc + ([(SpYear(y), SpYear(y))] + SpFull(y + 1, y2)); }
}
lemma LParts(x: Date, z: Date) ensures Parts(x, z) == SpParts(x, z) { reveal Parts(); LDim(x.y, 2); LDim(z.y, 2); LFull(x.y + 1, z.y, [(Actual(x, Date(x.y + 1, 1, 1)), YLen(x.y))]); }
lemma LFind(j0: int, fwd: bool, k: int, cal: Opt<J>) requires 0 <= k <= 400
  ensures var w := RWalk(if fwd then j0 + k else j0 - k, if fwd then 1 else -1, k, cal); var f := SpFind(j0, fwd, k, cal); (IsBD(w.0, cal) <==> f.Some?) && (f.Some? ==> w.0 == (if fwd then j0 + f.v else j0 - f.v))
  decreases 400 - k
{
  var jk := if fwd then j0 + k else j0 - k; LBD(jk, cal);
  if !IsBD(jk, cal) && k < 400 { LFind(j0, fwd, k + 1, cal); }
}
lemma LRoll(x: Date, conv: seq<int>, pp: Opt<J>) requires conv == U("following") || conv == U("modified_following") || conv == U("preceding")
  ensures Roll(Some(x), conv, G(pp, "calendar")) == SpRoll(x, conv, pp)
{
  var cal := G(pp, "calendar"); var j0 := JdnOf(x); LCal(pp); LBD(j0, cal);
  LFind(j0, conv != U("preceding"), 0, cal); LFind(j0, false, 0, cal);
}
lemma LRolls(pp: Opt<J>) requires SpDate(G(pp, "start")).Some? && SpDate(G(pp, "end")).Some? ensures RollsOf(pp, 0, []) == SpRolls(pp)
{
  reveal RollsOf();
  LParse(G(pp, "start")); LParse(G(pp, "end"));
  var a := SpDate(G(pp, "start")).v; var b := SpDate(G(pp, "end")).v;
  LRoll(a, U("following"), pp); LRoll(b, U("following"), pp); LRoll(a, U("modified_following"), pp); LRoll(b, U("modified_following"), pp); LRoll(a, U("preceding"), pp); LRoll(b, U("preceding"), pp);
  var cal := G(pp, "calendar"); var r0 := RP(Roll(Some(a), ROLLS[0], cal), Roll(Some(b), ROLLS[0], cal)); var r1 := RP(Roll(Some(a), ROLLS[1], cal), Roll(Some(b), ROLLS[1], cal)); var r2 := RP(Roll(Some(a), ROLLS[2], cal), Roll(Some(b), ROLLS[2], cal));
  assert RollsOf(pp, 0, []) == RollsOf(pp, 1, [r0]); assert RollsOf(pp, 1, [r0]) == RollsOf(pp, 2, [r0, r1]); assert RollsOf(pp, 2, [r0, r1]) == RollsOf(pp, 3, [r0, r1, r2]);
}
function Pick(r: RP, cur: Opt<seq<int>>): Opt<seq<int>> { if r.e.refusal.Some? then r.e.refusal else if r.s.refusal.Some? then r.s.refusal else cur }
lemma LLast(rs: seq<RP>) requires |rs| == 3 ensures LastRef(rs, None) == SpLast(rs)
{
  reveal LastRef();
  var c0 := Pick(rs[0], None); var c1 := Pick(rs[1], c0); var c2 := Pick(rs[2], c1);
  assert rs[1..][0] == rs[1] && rs[1..][1..] == rs[2..] && rs[2..][0] == rs[2] && rs[2..][1..] == [];
  assert LastRef(rs, None) == LastRef(rs[1..], c0); assert LastRef(rs[1..], c0) == LastRef(rs[2..], c1); assert LastRef(rs[2..], c1) == LastRef([], c2) == c2;
  assert rs[..1] == [rs[0]] && rs[..2] == [rs[0], rs[1]] && [rs[0], rs[1]][..1] == [rs[0]] && [rs[0]][..0] == [];
  assert SpLast([rs[0]]) == Pick(rs[0], SpLast([])); assert SpLast([rs[0], rs[1]]) == Pick(rs[1], SpLast([rs[0]])); assert SpLast(rs) == Pick(rs[2], SpLast(rs[..2]));
}
lemma LGcd(a: nat, b: nat) requires a > 0 || b > 0 ensures Gcd(a, b) > 0 && a % Gcd(a, b) == 0 && b % Gcd(a, b) == 0 decreases b
{
  reveal Gcd();
  if b > 0 {
    var r := a % b; LGcd(b, r); var g := Gcd(b, r);
    var kb := b / g; var kr := r / g; var q := a / b;
    assert b == g * kb; assert r == g * kr; assert a == b * q + r;
    assert a == g * (kb * q + kr) by { calc { a; b * q + r; (g * kb) * q + g * kr; g * (kb * q) + g * kr; g * (kb * q + kr); } }
    MulMod(g, kb * q + kr);
  }
}
lemma MulMod(g: int, x: int) requires g > 0 ensures (g * x) % g == 0
{
  var y := g * x; var q := y / g; var r := y % g; assert y == g * q + r && 0 <= r < g;
  assert g * (x - q) == r by { calc { g * (x - q); g * x - g * q; r; } }
  if x - q >= 1 { assert g * (x - q) >= g * 1; } else if x - q <= -1 { assert g * (x - q) <= g * -1; }
}
lemma LQuot(n: int, d: int) requires d >= 1 ensures Quot(n, d) * (d as real) == n as real { reveal Quot(); }
lemma LQuot2(n: int, d: int, a: int, b: int) requires d >= 1 && a * d == n * b ensures Quot(n, d) * (b as real) == a as real
{
  reveal Quot(); var x := n as real / d as real;
  assert (a as real) * (d as real) == (n as real) * (b as real) by { assert (a * d) as real == (n * b) as real; }
  calc { x * (b as real); (n as real * b as real) / d as real; (a as real * d as real) / d as real; a as real; }
}
lemma LReduce(n: int, d: int) requires d >= 1 ensures Reduce(n, d).1 >= 1 && Reduce(n, d).0 * d == n * Reduce(n, d).1
{
  reveal Reduce();
  LGcd(Abs(n), d); var g := Gcd(Abs(n), d); var p := n / g; var q := d / g;
  assert n % g == 0 by { if n < 0 { assert (-n) % g == 0; assert n == g * (-((-n) / g)); MulMod(g, -((-n) / g)); } }
  assert n == g * p; assert d == g * q; assert q >= 1;
  assert p * d == n * q by { calc { p * d; p * (g * q); (g * p) * q; n * q; } }
}

// ==== One lemma per clause, each revealing Compute ====
lemma C1(pp: Opt<J>) ensures var o := Compute(pp); var F := SpFrac(SpPp(pp)); (o.Throws? <==> F.FThrow?) && (!o.Throws? ==> o.refusal == (if F.FRef? then Some(F.code) else None) && (!F.FOk? ==> o.frac.None? && o.fv.None? && o.parts.None? && o.bdays.None? && o.rolls.None?))
{ reveal Compute(); LFrac(SpPp(pp)); }
lemma C2(pp: Opt<J>) ensures var o := Compute(pp); var q := SpPp(pp); var m := G(q, "mode"); !o.Throws? ==> o.mode == (if m.Some? && m.v.JStr? then Some(m.v.s) else None) && o.start == Echo(G(q, "start")) && o.end == Echo(G(q, "end"))
{ reveal Compute(); LFrac(SpPp(pp)); }
lemma LBusName() ensures var m := U("BUS_252"); m != U("30_360_US") && m != U("30E_360") && m != U("30E_360_ISDA") && m != U("ACT_360") && m != U("ACT_365F") && m != U("ACT_ACT_ISDA") && m != U("ACT_ACT_ICMA") && m != U("UNIT_PERIOD")
{ var m := U("BUS_252"); assert m[0] == 66 && U("30_360_US")[0] != 66 && U("30E_360")[0] != 66 && U("30E_360_ISDA")[0] != 66 && U("ACT_360")[0] != 66 && U("ACT_365F")[0] != 66 && U("ACT_ACT_ISDA")[0] != 66 && U("ACT_ACT_ICMA")[0] != 66 && U("UNIT_PERIOD")[0] != 66; }
lemma C3(pp: Opt<J>) ensures var o := Compute(pp); var F := SpFrac(SpPp(pp)); F.FOk? ==> o.Out? && o.frac == Some(Reduce(F.n, F.d)) && o.fv == Some(Quot(F.n, F.d))
{ reveal Compute(); LFrac(SpPp(pp)); }
lemma C4(pp: Opt<J>) ensures var o := Compute(pp); o.Out? && o.fv.Some? ==> o.frac.Some? && o.frac.v.1 >= 1 && o.fv.v * (o.frac.v.1 as real) == o.frac.v.0 as real
{
  C1(pp); C3(pp); var q := SpPp(pp); LDpos(q); var F := SpFrac(q);
  if F.FOk? { LReduce(F.n, F.d); var r := Reduce(F.n, F.d); LQuot2(F.n, F.d, r.0, r.1); }
}
lemma C5(pp: Opt<J>) ensures var o := Compute(pp); var q := SpPp(pp); SpFrac(q).FOk? ==> o.Out? && o.parts == (if SpMode(q) == Some(U("ACT_ACT_ISDA")) then Some(SpParts(SpDate(G(q, "start")).v, SpDate(G(q, "end")).v)) else None)
{ reveal Compute(); var q := SpPp(pp); LFrac(q); LParse(G(q, "start")); LParse(G(q, "end")); if SpFrac(q).FOk? { LParts(SpDate(G(q, "start")).v, SpDate(G(q, "end")).v); } }
lemma LBus(pp: Opt<J>) ensures var m := G(pp, "mode"); var a := ParseISO(G(pp, "start")); var b := ParseISO(G(pp, "end")); FracOf(pp).FOk? && m.Some? && m.v.JStr? && m.v.s == U("BUS_252") && a.Some? && b.Some? ==> BusDays(a.v, b.v, G(pp, "calendar")) == Some(FracOf(pp).n)
{
  reveal FracOf(); reveal BusDays(); LBusName();
}
lemma C6(pp: Opt<J>) ensures var o := Compute(pp); var F := SpFrac(SpPp(pp)); F.FOk? ==> o.Out? && o.bdays == (if SpMode(SpPp(pp)) == Some(U("BUS_252")) then Some(F.n) else None)
{ reveal Compute(); var q := SpPp(pp); LFrac(q); LBus(q); LParse(G(q, "start")); LParse(G(q, "end")); }
lemma C7(pp: Opt<J>) ensures var o := Compute(pp); o.Out? && o.bdays.Some? ==> o.frac.Some? && o.frac.v.0 * 252 == o.bdays.v * o.frac.v.1
{
  C1(pp); C6(pp); C3(pp); LBusName(); LDpos(SpPp(pp)); var q := SpPp(pp); var F := SpFrac(q);
  if Compute(pp).Out? && Compute(pp).bdays.Some? { LReduce(F.n, F.d); var r := Reduce(F.n, F.d); assert F.d == 252; }
}
lemma C8(pp: Opt<J>) ensures var o := Compute(pp); var q := SpPp(pp); SpFrac(q).FOk? ==> o.Out? && o.rolls == (if Nullish(G(q, "calendar")) then None else Some(SpRolls(q)))
{ reveal Compute(); var q := SpPp(pp); LFrac(q); if SpFrac(q).FOk? && !Nullish(G(q, "calendar")) { LRolls(q); } }
lemma C9(pp: Opt<J>) ensures var o := Compute(pp); var F := SpFrac(SpPp(pp)); !o.Throws? ==> o.caveats == (if F.FRef? then [F.code] else if o.rolls.Some? && SpLast(o.rolls.v).Some? then [SpLast(o.rolls.v).v] else [])
{ reveal Compute(); var q := SpPp(pp); LFrac(q); if SpFrac(q).FOk? && !Nullish(G(q, "calendar")) { LRolls(q); LLast(SpRolls(q)); } }
lemma C10(pp: Opt<J>) ensures var o := Compute(pp); var F := SpFrac(SpPp(pp)); !o.Throws? ==> o.note == (if F.FRef? && F.code == U("REFUSED_UNKNOWN_CONVENTION") then NOTE_MODE else if F.FRef? then NOTE_REF else if o.caveats == [] then NOTE_OK else NOTE_OK + U(" Roll output carries a structured refusal (") + o.caveats[0] + U("); fraction output above is unaffected."))
{ reveal Compute(); LFrac(SpPp(pp)); }

lemma Witness1() ensures Reduce(90, 360) == (1, 4) && Reduce(0, 252) == (0, 1) && Reduce(181, 360) == (181, 360)
{ reveal Gcd(); reveal Reduce(); assert Gcd(90, 360) == Gcd(360, 90) == Gcd(90, 0) == 90; assert Gcd(0, 252) == Gcd(252, 0) == 252; assert Gcd(181, 360) == Gcd(360, 181) == Gcd(181, 179) == Gcd(179, 2) == Gcd(2, 1) == Gcd(1, 0) == 1; }
lemma Witness2() ensures Jdn(2000, 1, 1) == 2451545 && Weekday(2451545) == 6 && DateText(Date(5, 3, 9)) == [53, 45, 48, 51, 45, 48, 57] && SpMonthLen(1900, 2) == 28 && SpMonthLen(2000, 2) == 29 && SpYear(2023) == 365
{ assert NatText(5) == [53]; assert NatText(3) == [51]; assert NatText(9) == [57]; assert Pad2(3) == [48, 51]; assert Pad2(9) == [48, 57]; }

method TwinCompute(pp: Opt<J>) returns (o: Res)
  ensures o.Throws? <==> SpFrac(SpPp(pp)).FThrow?
  ensures !o.Throws? ==> o.refusal == (if SpFrac(SpPp(pp)).FRef? then Some(SpFrac(SpPp(pp)).code) else None)
  ensures !o.Throws? && !SpFrac(SpPp(pp)).FOk? ==> o.frac.None? && o.fv.None? && o.parts.None? && o.bdays.None? && o.rolls.None?
  ensures !o.Throws? ==> o.mode == (var m := G(SpPp(pp), "mode"); if m.Some? && m.v.JStr? then Some(m.v.s) else None)
  ensures !o.Throws? ==> o.start == Echo(G(SpPp(pp), "start"))
  ensures !o.Throws? ==> o.end == Echo(G(SpPp(pp), "end"))
  ensures SpFrac(SpPp(pp)).FOk? ==> o.frac == Some(Reduce(SpFrac(SpPp(pp)).n, SpFrac(SpPp(pp)).d))
  ensures SpFrac(SpPp(pp)).FOk? ==> o.fv == Some(Quot(SpFrac(SpPp(pp)).n, SpFrac(SpPp(pp)).d))
  ensures o.Out? && o.fv.Some? ==> o.frac.Some? && o.frac.v.1 >= 1 && o.fv.v * (o.frac.v.1 as real) == o.frac.v.0 as real
  ensures SpFrac(SpPp(pp)).FOk? ==> o.parts == (if SpMode(SpPp(pp)) == Some(U("ACT_ACT_ISDA")) then Some(SpParts(SpDate(G(SpPp(pp), "start")).v, SpDate(G(SpPp(pp), "end")).v)) else None)
  ensures SpFrac(SpPp(pp)).FOk? ==> o.bdays == (if SpMode(SpPp(pp)) == Some(U("BUS_252")) then Some(SpFrac(SpPp(pp)).n) else None)
  ensures o.Out? && o.bdays.Some? ==> o.frac.Some? && o.frac.v.0 * 252 == o.bdays.v * o.frac.v.1
  ensures SpFrac(SpPp(pp)).FOk? ==> o.rolls == (if Nullish(G(SpPp(pp), "calendar")) then None else Some(SpRolls(SpPp(pp))))
  ensures !o.Throws? ==> o.caveats == (if SpFrac(SpPp(pp)).FRef? then [SpFrac(SpPp(pp)).code] else if o.rolls.Some? && SpLast(o.rolls.v).Some? then [SpLast(o.rolls.v).v] else [])
  ensures !o.Throws? ==> o.note == (if SpFrac(SpPp(pp)).FRef? && SpFrac(SpPp(pp)).code == U("REFUSED_UNKNOWN_CONVENTION") then NOTE_MODE else if SpFrac(SpPp(pp)).FRef? then NOTE_REF else if o.caveats == [] then NOTE_OK else NOTE_OK + U(" Roll output carries a structured refusal (") + o.caveats[0] + U("); fraction output above is unaffected."))
{
  o := Compute(pp);
  C1(pp); C2(pp); C3(pp); C4(pp); C5(pp); C6(pp); C7(pp); C8(pp); C9(pp); C10(pp);
}
method TwinComputeFull(pp: Opt<J>) returns (o: Res)
{
  o := TwinCompute(pp);
}

// Uses every clause, so that a clause cannot be dropped without notice.
method AssertSpec(pp: Opt<J>)
{ hide *; reveal G, SpDate, SpFrac, SpMode, SpParts, SpPp, U;
  var o := TwinCompute(pp);
  assert o.Throws? <==> SpFrac(SpPp(pp)).FThrow?;
  assert !o.Throws? ==> o.refusal == (if SpFrac(SpPp(pp)).FRef? then Some(SpFrac(SpPp(pp)).code) else None);
  assert !o.Throws? && !SpFrac(SpPp(pp)).FOk? ==> o.frac.None? && o.fv.None? && o.parts.None? && o.bdays.None? && o.rolls.None?;
  assert !o.Throws? ==> o.mode == (var m := G(SpPp(pp), "mode"); if m.Some? && m.v.JStr? then Some(m.v.s) else None);
  assert !o.Throws? ==> o.start == Echo(G(SpPp(pp), "start"));
  assert !o.Throws? ==> o.end == Echo(G(SpPp(pp), "end"));
  assert SpFrac(SpPp(pp)).FOk? ==> o.frac == Some(Reduce(SpFrac(SpPp(pp)).n, SpFrac(SpPp(pp)).d));
  assert SpFrac(SpPp(pp)).FOk? ==> o.fv == Some(Quot(SpFrac(SpPp(pp)).n, SpFrac(SpPp(pp)).d));
  assert o.Out? && o.fv.Some? ==> o.frac.Some? && o.frac.v.1 >= 1 && o.fv.v * (o.frac.v.1 as real) == o.frac.v.0 as real;
  assert SpFrac(SpPp(pp)).FOk? ==> o.parts == (if SpMode(SpPp(pp)) == Some(U("ACT_ACT_ISDA")) then Some(SpParts(SpDate(G(SpPp(pp), "start")).v, SpDate(G(SpPp(pp), "end")).v)) else None);
  assert SpFrac(SpPp(pp)).FOk? ==> o.bdays == (if SpMode(SpPp(pp)) == Some(U("BUS_252")) then Some(SpFrac(SpPp(pp)).n) else None);
  assert o.Out? && o.bdays.Some? ==> o.frac.Some? && o.frac.v.0 * 252 == o.bdays.v * o.frac.v.1;
  assert SpFrac(SpPp(pp)).FOk? ==> o.rolls == (if Nullish(G(SpPp(pp), "calendar")) then None else Some(SpRolls(SpPp(pp))));
  assert !o.Throws? ==> o.caveats == (if SpFrac(SpPp(pp)).FRef? then [SpFrac(SpPp(pp)).code] else if o.rolls.Some? && SpLast(o.rolls.v).Some? then [SpLast(o.rolls.v).v] else []);
  assert !o.Throws? ==> o.note == (if SpFrac(SpPp(pp)).FRef? && SpFrac(SpPp(pp)).code == U("REFUSED_UNKNOWN_CONVENTION") then NOTE_MODE else if SpFrac(SpPp(pp)).FRef? then NOTE_REF else if o.caveats == [] then NOTE_OK else NOTE_OK + U(" Roll output carries a structured refusal (") + o.caveats[0] + U("); fraction output above is unaffected."));
}
