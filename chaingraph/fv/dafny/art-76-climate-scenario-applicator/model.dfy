// Model of compute() in chaingraph/kernels/art-76-climate-scenario-applicator.kernel.mjs.
// Text is a sequence of UTF-16 code units; numbers are exact reals with JavaScript's
// Infinity and NaN kept as their own values.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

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
opaque function ToNumber(v: J): Num {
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

function Add(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fin(x + y)
}

// ---- reading the input ----
function GetIn(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else GetIn(o[1..], k) }
function Get(j: J, k: seq<int>): Opt { if j.JObj? then GetIn(j.o, k) else None }
// A destructuring default (only for a missing value) and the ?? operator (missing or null).
function Def(f: Opt, d: J): J { if f.None? then d else f.v }
function Nul(f: Opt, d: J): J { if f.None? || f.v.JNull? then d else f.v }
// Turning a value into a number or text throws when an object in it has its own toString key.
opaque predicate Bad(j: J) decreases j { match j case JObj(o) => GetIn(o, U("toString")).Some? case JArr(a) => exists i :: 0 <= i < |a| && Bad(a[i]) case _ => false }
predicate BadF(f: Opt) { f.Some? && Bad(f.v) }

// ---- JavaScript number operations ----
function Sg(a: Num): int { match a case PInf => 1 case NInf => -1 case NaN => 0 case Fin(r) => if r > 0.0 then 1 else if r < 0.0 then -1 else 0 }
function Mul(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? then NaN
  else if a.Fin? && b.Fin? then Fin(a.r * b.r)
  else if Sg(a) == 0 || Sg(b) == 0 then NaN
  else if Sg(a) == Sg(b) then PInf else NInf
}
function Sub(a: Num, b: Num): Num { Add(a, Neg(b)) }
predicate Pos(b: Num) { b.PInf? || (b.Fin? && b.r > 0.0) }
function DivP(a: Num, b: Num): Num requires Pos(b) {
  match a
  case NaN => NaN
  case Fin(x) => if b.Fin? then Fin(x / b.r) else Fin(0.0)
  case PInf => if b.Fin? then PInf else NaN
  case NInf => if b.Fin? then NInf else NaN
}
function Min1(x: Num): Num { match x case NaN => NaN case PInf => Fin(1.0) case NInf => NInf case Fin(r) => if r < 1.0 then Fin(r) else Fin(1.0) }
predicate LeC(h: Num, c: real) { h.NInf? || (h.Fin? && h.r <= c) }
// +x.toFixed(d): the nearest multiple of 10^-d, halves away from zero (d is 0, 2 or 4 here).
opaque function R0(x: real): real { if x >= 0.0 then (x + 0.5).Floor as real else -(((-x) + 0.5).Floor as real) }
opaque function R2(x: real): real { if x >= 0.0 then ((x * 100.0 + 0.5).Floor as real) / 100.0 else -((((-x) * 100.0 + 0.5).Floor as real) / 100.0) }
opaque function R4(x: real): real { if x >= 0.0 then ((x * 10000.0 + 0.5).Floor as real) / 10000.0 else -((((-x) * 10000.0 + 0.5).Floor as real) / 10000.0) }
function TF(n: Num, d: nat): Num { if n.Fin? then Fin(if d == 0 then R0(n.r) else if d == 2 then R2(n.r) else R4(n.r)) else n }

// ---- scenario paths ----
datatype Scen = Scen(lbl: seq<int>, c30: real, c40: real, c50: real, g30: real, g50: real, inten: seq<int>)
function Tab(i: nat): Scen {
  if i == 0 then Scen(U("NGFS Net Zero 2050 (Orderly)"), 130.0, 310.0, 680.0, -0.012, 0.005, U("HIGH"))
  else if i == 1 then Scen(U("NGFS Divergent Net Zero (Disorderly)"), 200.0, 420.0, 850.0, -0.018, -0.008, U("VERY_HIGH"))
  else if i == 2 then Scen(U("NGFS Current Policies (Hot House World)"), 25.0, 30.0, 35.0, -0.002, -0.042, U("LOW"))
  else Scen(U("ECB Fit-for-55 Supervisory Scenario"), 100.0, 220.0, 500.0, -0.010, -0.003, U("MEDIUM_HIGH"))
}
// The property key of the family: a text, or the text inside one-element arrays; any other value
// gives a key that is no scenario name.
datatype KO = NoKey | Key(s: seq<int>)
function KeyOf(j: J): KO decreases j { match j case JStr(s) => Key(s) case JArr(a) => if |a| == 1 then KeyOf(a[0]) else NoKey case _ => NoKey }
// Names inherited from Object.prototype: the lookup finds a value with none of the scenario fields.
const PROTO: set<seq<int>> := {U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")}
datatype SK = Known(i: nat) | ProtoK
function Lookup(f: J): SK {
  var k := KeyOf(f);
  if k == Key(U("NGFS-orderly")) then Known(0)
  else if k == Key(U("NGFS-disorderly")) then Known(1)
  else if k == Key(U("NGFS-hot-house")) then Known(2)
  else if k == Key(U("Fit-for-55")) then Known(3)
  else if k.Key? && k.s in PROTO then ProtoK
  else Known(0)
}
function CpRaw(d: Scen, h: Num): Num {
  if LeC(h, 2030.0) then Fin(d.c30)
  else if LeC(h, 2040.0) then Fin(d.c30 + (d.c40 - d.c30) * ((h.r - 2030.0) / 10.0))
  else Add(Fin(d.c40), Mul(Fin(d.c50 - d.c40), DivP(Sub(h, Fin(2040.0)), Fin(10.0))))
}

// ---- sectors ----
// First code unit of String(v), or -1 when the text is empty; a number only needs to show
// whether it starts with a minus sign or a digit.
function Lead(v: J): int decreases v {
  match v
  case JNull => -1
  case JBool(b) => if b then 't' as int else 'f' as int
  case JNum(r) => if r < 0.0 then '-' as int else '0' as int
  case JStr(s) => if |s| > 0 then s[0] else -1
  case JObj(_) => '[' as int
  case JArr(a) => if |a| == 0 then -1 else if Lead(a[0]) >= 0 then Lead(a[0]) else if |a| >= 2 then ',' as int else -1
}
// toUpperCase of one code unit, as far as the letters B to I go (dotless i becomes I).
function Sec(c: int): nat { if 'B' as int <= c <= 'I' as int then (c - 'B' as int) as nat else if 'b' as int <= c <= 'i' as int then (c - 'b' as int) as nat else if c == 0x131 then 7 else 8 }
function SecName(k: nat): seq<int> {
  if k == 0 then U("Mining & quarrying") else if k == 1 then U("Manufacturing") else if k == 2 then U("Electricity & gas supply")
  else if k == 3 then U("Water & waste") else if k == 4 then U("Construction") else if k == 5 then U("Wholesale & retail trade")
  else if k == 6 then U("Transport & storage") else if k == 7 then U("Accommodation & food") else U("Other")
}
function SecSens(k: nat): real {
  if k == 0 then 0.035 else if k == 1 then 0.028 else if k == 2 then 0.055 else if k == 3 then 0.020 else if k == 4 then 0.018
  else if k == 5 then 0.012 else if k == 6 then 0.040 else if k == 7 then 0.008 else 0.010
}

// ---- rows ----
datatype Row = Row(nace: Opt, name: seq<int>, ead: Num, base: Num, stressed: Num, uplift: Num, bel: Num, sel: Num, eld: Num)
predicate RowThrows(e: J) { e.JNull? || BadF(Get(e, U("sector_nace"))) || BadF(Get(e, U("transition_sensitivity"))) || BadF(Get(e, U("base_pd"))) || BadF(Get(e, U("ead"))) }
function RK(e: J): nat { var sn := Get(e, U("sector_nace")); Sec(if sn.None? || sn.v.JNull? then -1 else Lead(sn.v)) }
function RU(e: J): Num { var ts := Get(e, U("transition_sensitivity")); if ts.None? || ts.v.JNull? then Fin(SecSens(RK(e))) else ToNumber(ts.v) }
function RB(e: J): Num { ToNumber(Nul(Get(e, U("base_pd")), JNum(0.01))) }
function RE(e: J): Num { ToNumber(Nul(Get(e, U("ead")), JNum(0.0))) }
function RSP(e: J, cp: Num): Num { Min1(Add(RB(e), Mul(DivP(cp, Fin(100.0)), RU(e)))) }
function MkRow(e: J, cp: Num): Row {
  var b := RB(e); var ead := RE(e); var sp := RSP(e, cp);
  var bel := TF(Mul(Mul(b, ead), Fin(0.45)), 2);
  var sel := TF(Mul(Mul(sp, ead), Fin(0.45)), 2);
  Row(Get(e, U("sector_nace")), SecName(RK(e)), TF(ead, 2), TF(b, 4), TF(sp, 4), TF(Sub(sp, b), 4), bel, sel, TF(Sub(sel, bel), 2))
}
// A text is iterated by code points; each element is a one-character text, which has none of the fields.
function CPCount(s: seq<int>): nat decreases |s| {
  if |s| == 0 then 0
  else if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF then 1 + CPCount(s[2..])
  else 1 + CPCount(s[1..])
}
datatype RR = RThrow | RRows(rows: seq<Row>)
function Rows(ex: J, cp: Num): RR {
  match ex
  case JArr(a) => if exists i :: 0 <= i < |a| && RowThrows(a[i]) then RThrow else RRows(seq(|a|, i requires 0 <= i < |a| => MkRow(a[i], cp)))
  case JStr(s) => RRows(seq(CPCount(s), i => MkRow(JStr([]), cp)))
  case _ => RThrow
}
function SumBel(r: seq<Row>): Num decreases |r| { if |r| == 0 then Fin(0.0) else Add(SumBel(r[..|r| - 1]), r[|r| - 1].bel) }
function SumSel(r: seq<Row>): Num decreases |r| { if |r| == 0 then Fin(0.0) else Add(SumSel(r[..|r| - 1]), r[|r| - 1].sel) }

// ---- the result ----
datatype MT = Undef | T(s: seq<int>)
datatype MG = UndefG | G(g: real)
datatype Out = Throw | Ok(baseline: Num, stressed: Num, delta: Num, dpct: Num, metric: J, rows: seq<Row>, family: J, lab: MT, horizon: Num, cp: Num, gdp: MG, inten: MT, refs: seq<seq<int>>, note: seq<int>)
const REFS: seq<seq<int>> := [U("NGFS Climate Scenarios Phase V (long-term Nov 2024 / short-term 7 May 2025)"), U("ECB climate stress-testing good practices (May 2026)"), U("NGFS-Phase-V-2025"), U("Scenario paths are versioned reference data. PD sensitivities are proxy estimates \U{2014} verify against current ECB NGFS documentation. Carbon prices in USD/tCO\U{2082}e (NGFS Phase V); convert to EUR for EU-denominated portfolios.")]
const NOTE: seq<int> := U("DECISION-SUPPORT DRAFT \U{2014} not a supervisory filing. Transition PD sensitivities are sector-level proxies; counterparty-specific analysis required for production use. Verify NGFS Phase V scenario data at ngfs.net. ECB good practices (May 2026) may prescribe different sector mappings.")

opaque function Compute(pp: Opt): Out {
  if pp.None? || pp.v.JNull? then Throw
  else
    var sc := Get(pp.v, U("scenario"));
    if sc == Some(JNull) then Throw
    else
      var fam := if sc.None? then JStr(U("NGFS-orderly")) else Def(Get(sc.v, U("family")), JStr(U("NGFS-orderly")));
      var hor := if sc.None? then JNum(2030.0) else Def(Get(sc.v, U("horizon")), JNum(2030.0));
      var ex := Def(Get(pp.v, U("exposures")), JArr([]));
      var met := Def(Get(pp.v, U("metric")), JStr(U("stressed-PD")));
      if Bad(fam) || Bad(hor) then Throw
      else
        var h := ToNumber(hor);
        var sk := Lookup(fam);
        if sk.ProtoK? && LeC(h, 2030.0) then Throw
        else
          var cp := if sk.ProtoK? then NaN else TF(CpRaw(Tab(sk.i), h), 0);
          var rr := Rows(ex, cp);
          if rr.RThrow? then Throw
          else
            var bm := TF(SumBel(rr.rows), 2);
            var sm := TF(SumSel(rr.rows), 2);
            var dp := if Pos(bm) then TF(Mul(Sub(DivP(sm, bm), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0);
            var lab := if sk.ProtoK? then Undef else T(Tab(sk.i).lbl);
            var gdp := if sk.ProtoK? then UndefG else G(if LeC(h, 2030.0) then Tab(sk.i).g30 else Tab(sk.i).g50);
            var inten := if sk.ProtoK? then Undef else T(Tab(sk.i).inten);
            Ok(bm, sm, TF(Sub(sm, bm), 2), dp, met, rr.rows, fam, lab, h, cp, gdp, inten, REFS, NOTE)
}

// ---- specification helpers, written apart from the model's functions ----
function SFam(p: J): J { var sc := Get(p, U("scenario")); if sc.Some? && Get(sc.v, U("family")).Some? then Get(sc.v, U("family")).v else JStr(U("NGFS-orderly")) }
function SHor(p: J): J { var sc := Get(p, U("scenario")); if sc.Some? && Get(sc.v, U("horizon")).Some? then Get(sc.v, U("horizon")).v else JNum(2030.0) }
function SExps(p: J): seq<J> { var e := Get(p, U("exposures")); if e.Some? && e.v.JArr? then e.v.a else [] }
predicate SExBad(p: J) { var e := Get(p, U("exposures")); e.Some? && (e.v.JNull? || e.v.JNum? || e.v.JBool? || e.v.JObj?) }
const SFIELDS: seq<seq<int>> := [U("ead"), U("base_pd"), U("transition_sensitivity"), U("sector_nace")]
predicate SBadRow(e: J) { e == JNull || exists k :: k in SFIELDS && Get(e, k).Some? && Bad(Get(e, k).v) }
const SNAMES: seq<seq<int>> := [U("NGFS-orderly"), U("NGFS-disorderly"), U("NGFS-hot-house"), U("Fit-for-55")]
const SOBJ: seq<seq<int>> := [U("toString"), U("valueOf"), U("hasOwnProperty"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toLocaleString"), U("constructor"), U("__proto__"), U("__defineGetter__"), U("__defineSetter__"), U("__lookupGetter__"), U("__lookupSetter__")]
predicate SProto(f: J) { KeyOf(f).Key? && KeyOf(f).s in SOBJ }
function SIx(f: J): nat { if KeyOf(f) == Key(SNAMES[1]) then 1 else if KeyOf(f) == Key(SNAMES[2]) then 2 else if KeyOf(f) == Key(SNAMES[3]) then 3 else 0 }
const SLAB: seq<seq<int>> := [U("NGFS Net Zero 2050 (Orderly)"), U("NGFS Divergent Net Zero (Disorderly)"), U("NGFS Current Policies (Hot House World)"), U("ECB Fit-for-55 Supervisory Scenario")]
const SINT: seq<seq<int>> := [U("HIGH"), U("VERY_HIGH"), U("LOW"), U("MEDIUM_HIGH")]
const SC30: seq<real> := [130.0, 200.0, 25.0, 100.0]
const SC40: seq<real> := [310.0, 420.0, 30.0, 220.0]
const SC50: seq<real> := [680.0, 850.0, 35.0, 500.0]
const SG30: seq<real> := [-0.012, -0.018, -0.002, -0.010]
const SG50: seq<real> := [0.005, -0.008, -0.042, -0.003]
predicate SAtMost(h: Num, c: real) { match h case Fin(x) => x <= c case NInf => true case _ => false }
function SLine(i: nat, x: real): real requires i < 4 { if x <= 2040.0 then SC30[i] + (SC40[i] - SC30[i]) * (x - 2030.0) / 10.0 else SC40[i] + (SC50[i] - SC40[i]) * (x - 2040.0) / 10.0 }
function SAbs(x: real): real { if x < 0.0 then -x else x }
// The carbon-price uplift: price / 100 times the sensitivity.
opaque function SUpl(c: real, t: real): real { c / 100.0 * t }
opaque function SMin1(x: real): real { if x <= 1.0 then x else 1.0 }
predicate SWhole(x: real, P: real) { (x * P).Floor as real == x * P }
function SUp(c: int): int { if 'a' as int <= c <= 'z' as int then c - 32 else if c == 0x131 then 'I' as int else c }
const SNAME: map<int, seq<int>> := map['B' as int := U("Mining & quarrying"), 'C' as int := U("Manufacturing"), 'D' as int := U("Electricity & gas supply"), 'E' as int := U("Water & waste"), 'F' as int := U("Construction"), 'G' as int := U("Wholesale & retail trade"), 'H' as int := U("Transport & storage"), 'I' as int := U("Accommodation & food")]
const SSENS: map<int, real> := map['B' as int := 0.035, 'C' as int := 0.028, 'D' as int := 0.055, 'E' as int := 0.020, 'F' as int := 0.018, 'G' as int := 0.012, 'H' as int := 0.040, 'I' as int := 0.008]
// The sector letter of a sector_nace that is missing, null, a text, a number, an object or a flag.
function SLetter(f: Opt): int { if f.Some? && f.v.JStr? && |f.v.s| > 0 then SUp(f.v.s[0]) else if f == Some(JBool(true)) then 'T' as int else if f == Some(JBool(false)) then 'F' as int else 0 }
function SNameOf(f: Opt): seq<int> { if SLetter(f) in SNAME then SNAME[SLetter(f)] else U("Other") }
function SSensOf(f: Opt): real { if SLetter(f) in SSENS then SSENS[SLetter(f)] else 0.010 }
datatype RO = RNone | RSome(x: real)
function SR(e: J, k: seq<int>): RO { var f := Get(e, k); if f.Some? && f.v.JNum? then RSome(f.v.r) else RNone }
predicate SNone(e: J, k: seq<int>) { Get(e, k).None? || Get(e, k) == Some(JNull) }
function FR(n: Num): real { if n.Fin? then n.r else 0.0 }
function SSumB(r: seq<Row>): real decreases |r| { if |r| == 0 then 0.0 else SSumB(r[..|r| - 1]) + FR(r[|r| - 1].bel) }
function SSumS(r: seq<Row>): real decreases |r| { if |r| == 0 then 0.0 else SSumS(r[..|r| - 1]) + FR(r[|r| - 1].sel) }

// ---- proofs ----
lemma ToNumJNum(x: real) ensures ToNumber(JNum(x)) == Fin(x) { reveal ToNumber(); }
lemma FlInt(k: int) ensures (k as real).Floor == k { }
lemma Rd1(x: real) ensures SAbs(R0(x) - x) <= 0.5 && SWhole(R0(x), 1.0)
{
  reveal R0();
  if x >= 0.0 { var k := (x + 0.5).Floor; assert R0(x) * 1.0 == k as real; FlInt(k); } else { var k := ((-x) + 0.5).Floor; assert R0(x) * 1.0 == (-k) as real; FlInt(-k); }
}
lemma Rd2(x: real) ensures SAbs(R2(x) - x) <= 0.005 && SWhole(R2(x), 100.0)
{
  reveal R2();
  if x >= 0.0 { var k := (x * 100.0 + 0.5).Floor; assert k as real <= x * 100.0 + 0.5 < k as real + 1.0; assert R2(x) == k as real / 100.0; assert R2(x) * 100.0 == k as real; FlInt(k); }
  else { var k := ((-x) * 100.0 + 0.5).Floor; assert k as real <= (-x) * 100.0 + 0.5 < k as real + 1.0; assert R2(x) == -(k as real / 100.0); assert R2(x) * 100.0 == (-k) as real; FlInt(-k); }
}
lemma Rd4(x: real) ensures SAbs(R4(x) - x) <= 0.00005 && SWhole(R4(x), 10000.0) && (x <= 1.0 ==> R4(x) <= 1.0)
{
  reveal R4();
  if x >= 0.0 { var k := (x * 10000.0 + 0.5).Floor; assert k as real <= x * 10000.0 + 0.5 < k as real + 1.0; assert R4(x) == k as real / 10000.0; assert R4(x) * 10000.0 == k as real; FlInt(k); }
  else { var k := ((-x) * 10000.0 + 0.5).Floor; assert k as real <= (-x) * 10000.0 + 0.5 < k as real + 1.0; assert R4(x) == -(k as real / 10000.0); assert R4(x) * 10000.0 == (-k) as real; FlInt(-k); }
}
lemma RdId1(x: real) requires SWhole(x, 1.0) ensures R0(x) == x
{ reveal R0(); var n := (x * 1.0).Floor; if x >= 0.0 { assert (x + 0.5).Floor == n; } else { assert (-x + 0.5).Floor == -n; } }
lemma RdId2(x: real) requires SWhole(x, 100.0) ensures R2(x) == x
{
  reveal R2(); var n := (x * 100.0).Floor; assert x == n as real / 100.0;
  if x >= 0.0 { assert (x * 100.0 + 0.5).Floor == n; } else { assert ((-x) * 100.0 + 0.5).Floor == -n; }
}
lemma WholeAdd(a: real, b: real) requires SWhole(a, 100.0) && SWhole(b, 100.0) ensures SWhole(a + b, 100.0) && SWhole(a - b, 100.0)
{
  var ka := (a * 100.0).Floor; var kb := (b * 100.0).Floor;
  assert (a + b) * 100.0 == (ka + kb) as real; assert (a - b) * 100.0 == (ka - kb) as real; FlInt(ka + kb); FlInt(ka - kb);
}
lemma SumBOK(r: seq<Row>) requires forall i :: 0 <= i < |r| ==> r[i].bel.Fin? && SWhole(r[i].bel.r, 100.0)
  ensures SumBel(r) == Fin(SSumB(r)) && SWhole(SSumB(r), 100.0) decreases |r|
{ if |r| > 0 { SumBOK(r[..|r| - 1]); WholeAdd(SSumB(r[..|r| - 1]), r[|r| - 1].bel.r); } else { assert (0.0 * 100.0).Floor == 0; } }
lemma SumSOK(r: seq<Row>) requires forall i :: 0 <= i < |r| ==> r[i].sel.Fin? && SWhole(r[i].sel.r, 100.0)
  ensures SumSel(r) == Fin(SSumS(r)) && SWhole(SSumS(r), 100.0) decreases |r|
{ if |r| > 0 { SumSOK(r[..|r| - 1]); WholeAdd(SSumS(r[..|r| - 1]), r[|r| - 1].sel.r); } else { assert (0.0 * 100.0).Floor == 0; } }
lemma CPBound(s: seq<int>) ensures CPCount(s) <= |s| <= 2 * CPCount(s) decreases |s|
{ if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF { CPBound(s[2..]); } else if |s| > 0 { CPBound(s[1..]); } }

predicate Arr(e: J) { Get(e, U("sector_nace")).Some? && Get(e, U("sector_nace")).v.JArr? }
lemma SecOK(e: J) requires !Arr(e) ensures SecName(RK(e)) == SNameOf(Get(e, U("sector_nace"))) && SecSens(RK(e)) == SSensOf(Get(e, U("sector_nace")))
{
  var sn := Get(e, U("sector_nace"));
  var c := if sn.None? || sn.v.JNull? then -1 else Lead(sn.v);
  var l := SLetter(sn);
  assert RK(e) == Sec(c);
  if sn.Some? && sn.v.JStr? && |sn.v.s| > 0 { assert c == sn.v.s[0] && l == SUp(c); } else if sn == Some(JBool(false)) { assert c == 'f' as int && l == 'F' as int; } else { assert l !in SNAME && l !in SSENS && Sec(c) == 8; }
}

predicate RowOKA(r: Row, e: J) {
  r.nace == Get(e, U("sector_nace"))
  && (!Arr(e) ==> r.name == SNameOf(Get(e, U("sector_nace"))))
  && (r.stressed.Fin? ==> r.stressed.r <= 1.0)
  && (r.stressed.Fin? && r.base.Fin? ==> r.uplift.Fin? && SAbs(r.uplift.r - (r.stressed.r - r.base.r)) <= 0.00015)
  && (r.bel.Fin? && r.sel.Fin? ==> r.eld == Fin(r.sel.r - r.bel.r))
  && (r.bel.Fin? ==> SWhole(r.bel.r, 100.0)) && (r.sel.Fin? ==> SWhole(r.sel.r, 100.0))
}
lemma RowA(e: J, cp: Num) ensures RowOKA(MkRow(e, cp), e)
{
  var b := RB(e); var ead := RE(e); var sp := RSP(e, cp);
  var belx := Mul(Mul(b, ead), Fin(0.45)); var selx := Mul(Mul(sp, ead), Fin(0.45));
  var r := MkRow(e, cp);
  assert r.bel == TF(belx, 2) && r.sel == TF(selx, 2) && r.stressed == TF(sp, 4) && r.base == TF(b, 4) && r.uplift == TF(Sub(sp, b), 4) && r.eld == TF(Sub(r.sel, r.bel), 2);
  if !Arr(e) { SecOK(e); }
  if sp.Fin? { Rd4(sp.r); }
  if b.Fin? { Rd4(b.r); }
  if sp.Fin? && b.Fin? { Rd4(sp.r - b.r); }
  if belx.Fin? { Rd2(belx.r); }
  if selx.Fin? { Rd2(selx.r); }
  if r.bel.Fin? && r.sel.Fin? { WholeAdd(r.sel.r, r.bel.r); RdId2(r.sel.r - r.bel.r); }
}
predicate RowOKB(r: Row, e: J) {
  var bp := U("base_pd"); var ea := U("ead");
  (SR(e, bp).RSome? && SR(e, ea).RSome? ==> r.bel.Fin? && SAbs(r.bel.r - SR(e, bp).x * SR(e, ea).x * 0.45) <= 0.005)
  && (SR(e, ea).RSome? ==> r.ead.Fin? && SAbs(r.ead.r - SR(e, ea).x) <= 0.005)
  && (SR(e, bp).RSome? ==> r.base.Fin? && SAbs(r.base.r - SR(e, bp).x) <= 0.00005)
  && (SNone(e, bp) && SNone(e, ea) ==> r.base == Fin(0.01) && r.ead == Fin(0.0) && r.bel == Fin(0.0))
}
lemma RowB(e: J, cp: Num) ensures RowOKB(MkRow(e, cp), e)
{
  var r := MkRow(e, cp);
  assert r.bel == TF(Mul(Mul(RB(e), RE(e)), Fin(0.45)), 2) && r.ead == TF(RE(e), 2) && r.base == TF(RB(e), 4);
  if SR(e, U("base_pd")).RSome? { ToNumJNum(SR(e, U("base_pd")).x); assert RB(e) == Fin(SR(e, U("base_pd")).x); Rd4(SR(e, U("base_pd")).x); }
  if SR(e, U("ead")).RSome? { ToNumJNum(SR(e, U("ead")).x); assert RE(e) == Fin(SR(e, U("ead")).x); Rd2(SR(e, U("ead")).x); }
  if SR(e, U("base_pd")).RSome? && SR(e, U("ead")).RSome? { ToNumJNum(SR(e, U("base_pd")).x); ToNumJNum(SR(e, U("ead")).x); assert Mul(Mul(RB(e), RE(e)), Fin(0.45)) == Fin(SR(e, U("base_pd")).x * SR(e, U("ead")).x * 0.45); Rd2(SR(e, U("base_pd")).x * SR(e, U("ead")).x * 0.45); }
  if SNone(e, U("base_pd")) && SNone(e, U("ead")) {
    ToNumJNum(0.01); ToNumJNum(0.0); assert RB(e) == Fin(0.01) && RE(e) == Fin(0.0);
    reveal R2(); reveal R4(); assert (0.01 * 10000.0 + 0.5).Floor == 100; assert (0.0 * 100.0 + 0.5).Floor == 0;
  }
}
predicate RowOKC(r: Row, e: J, cp: Num) {
  var bp := U("base_pd"); var ts := U("transition_sensitivity");
  (cp.Fin? && SR(e, bp).RSome? && SR(e, ts).RSome? ==> r.stressed.Fin? && SAbs(r.stressed.r - SMin1(SR(e, bp).x + SUpl(cp.r, SR(e, ts).x))) <= 0.00005)
  && (cp.Fin? && SR(e, bp).RSome? && SNone(e, ts) && !Arr(e) ==> r.stressed.Fin? && SAbs(r.stressed.r - SMin1(SR(e, bp).x + SUpl(cp.r, SSensOf(Get(e, U("sector_nace")))))) <= 0.00005)
}
lemma SPOK(e: J, cp: Num, x: real, t: real) requires cp.Fin? && RB(e) == Fin(x) && RU(e) == Fin(t) ensures RSP(e, cp) == Fin(SMin1(x + SUpl(cp.r, t)))
{
  reveal SMin1(); reveal SUpl();
  assert DivP(cp, Fin(100.0)) == Fin(cp.r / 100.0);
  assert Mul(Fin(cp.r / 100.0), Fin(t)) == Fin(cp.r / 100.0 * t);
  assert Add(Fin(x), Fin(cp.r / 100.0 * t)) == Fin(x + cp.r / 100.0 * t);
}
lemma Close4(n: Num, v: real) requires n == TF(Fin(v), 4) ensures n.Fin? && SAbs(n.r - v) <= 0.00005 { Rd4(v); }
lemma RowC1(e: J, cp: Num) requires cp.Fin? && SR(e, U("base_pd")).RSome? && SR(e, U("transition_sensitivity")).RSome?
  ensures MkRow(e, cp).stressed.Fin? && SAbs(MkRow(e, cp).stressed.r - SMin1(SR(e, U("base_pd")).x + SUpl(cp.r, SR(e, U("transition_sensitivity")).x))) <= 0.00005
{
  ToNumJNum(SR(e, U("base_pd")).x); ToNumJNum(SR(e, U("transition_sensitivity")).x);
  assert RB(e) == Fin(SR(e, U("base_pd")).x); assert RU(e) == Fin(SR(e, U("transition_sensitivity")).x);
  SPOK(e, cp, SR(e, U("base_pd")).x, SR(e, U("transition_sensitivity")).x);
  assert MkRow(e, cp).stressed == TF(Fin(SMin1(SR(e, U("base_pd")).x + SUpl(cp.r, SR(e, U("transition_sensitivity")).x))), 4);
  Close4(MkRow(e, cp).stressed, SMin1(SR(e, U("base_pd")).x + SUpl(cp.r, SR(e, U("transition_sensitivity")).x)));
}
lemma RowC2(e: J, cp: Num) requires cp.Fin? && SR(e, U("base_pd")).RSome? && SNone(e, U("transition_sensitivity")) && !Arr(e)
  ensures MkRow(e, cp).stressed.Fin? && SAbs(MkRow(e, cp).stressed.r - SMin1(SR(e, U("base_pd")).x + SUpl(cp.r, SSensOf(Get(e, U("sector_nace")))))) <= 0.00005
{
  ToNumJNum(SR(e, U("base_pd")).x); assert RB(e) == Fin(SR(e, U("base_pd")).x);
  SecOK(e); assert RU(e) == Fin(SSensOf(Get(e, U("sector_nace"))));
  SPOK(e, cp, SR(e, U("base_pd")).x, SSensOf(Get(e, U("sector_nace"))));
  assert MkRow(e, cp).stressed == TF(Fin(SMin1(SR(e, U("base_pd")).x + SUpl(cp.r, SSensOf(Get(e, U("sector_nace")))))), 4);
  Close4(MkRow(e, cp).stressed, SMin1(SR(e, U("base_pd")).x + SUpl(cp.r, SSensOf(Get(e, U("sector_nace"))))));
}
lemma RowC(e: J, cp: Num) ensures RowOKC(MkRow(e, cp), e, cp)
{
  if cp.Fin? && SR(e, U("base_pd")).RSome? && SR(e, U("transition_sensitivity")).RSome? { RowC1(e, cp); }
  if cp.Fin? && SR(e, U("base_pd")).RSome? && SNone(e, U("transition_sensitivity")) && !Arr(e) { RowC2(e, cp); }
}

lemma NamesOK() ensures forall n :: n in SNAMES ==> n !in PROTO && n !in SOBJ
{
  assert |U("NGFS-orderly")| == 12 && |U("NGFS-disorderly")| == 15 && |U("NGFS-hot-house")| == 14 && |U("Fit-for-55")| == 10;
  assert U("NGFS-hot-house")[0] == 'N' as int && U("hasOwnProperty")[0] == 'h' as int && U("toLocaleString")[0] == 't' as int;
}
lemma LookupOK(f: J) ensures (Lookup(f).ProtoK? <==> SProto(f)) && (!SProto(f) ==> Lookup(f) == Known(SIx(f)) && SIx(f) < 4)
{
  NamesOK();
  assert |U("NGFS-orderly")| == 12 && |U("NGFS-disorderly")| == 15 && |U("NGFS-hot-house")| == 14 && |U("Fit-for-55")| == 10;
}
lemma TabOK(i: nat) requires i < 4 ensures Tab(i).lbl == SLAB[i] && Tab(i).inten == SINT[i] && Tab(i).c30 == SC30[i] && Tab(i).c40 == SC40[i] && Tab(i).c50 == SC50[i] && Tab(i).g30 == SG30[i] && Tab(i).g50 == SG50[i] && Tab(i).c50 > Tab(i).c40 && SWhole(Tab(i).c30, 1.0)
{ }
lemma CpOK(i: nat, h: Num) requires i < 4
  ensures var cp := TF(CpRaw(Tab(i), h), 0); (SAtMost(h, 2030.0) ==> cp == Fin(SC30[i])) && (h.Fin? && h.r > 2030.0 ==> cp.Fin? && SWhole(cp.r, 1.0) && SAbs(cp.r - SLine(i, h.r)) <= 0.5) && (h.PInf? || h.NaN? ==> cp == h)
{
  TabOK(i);
  var raw := CpRaw(Tab(i), h);
  if SAtMost(h, 2030.0) { RdId1(Tab(i).c30); }
  else if h.Fin? {
    if h.r <= 2040.0 { assert raw == Fin(SC30[i] + (SC40[i] - SC30[i]) * ((h.r - 2030.0) / 10.0)); }
    else { assert raw == Fin(SC40[i] + (SC50[i] - SC40[i]) * ((h.r - 2040.0) / 10.0)); }
    if i == 0 { } else if i == 1 { } else if i == 2 { } else { }
    Rd1(raw.r);
  }
}
lemma BadRowOK(e: J) ensures RowThrows(e) <==> SBadRow(e)
{
  if BadF(Get(e, U("sector_nace"))) { assert U("sector_nace") in SFIELDS; }
  if BadF(Get(e, U("transition_sensitivity"))) { assert U("transition_sensitivity") in SFIELDS; }
  if BadF(Get(e, U("base_pd"))) { assert U("base_pd") in SFIELDS; }
  if BadF(Get(e, U("ead"))) { assert U("ead") in SFIELDS; }
}
function ExOf(p: J): J { Def(Get(p, U("exposures")), JArr([])) }
function ElemAt(ex: J, i: int): J { if ex.JArr? && 0 <= i < |ex.a| then ex.a[i] else JStr([]) }
lemma ThrowIff(pp: Opt)
  ensures Compute(pp).Throw? <==> (pp.None? || pp == Some(JNull) || (pp.Some? && (Get(pp.v, U("scenario")) == Some(JNull) || SExBad(pp.v) || (exists i :: 0 <= i < |SExps(pp.v)| && SBadRow(SExps(pp.v)[i])) || Bad(SFam(pp.v)) || Bad(SHor(pp.v)) || (SProto(SFam(pp.v)) && SAtMost(ToNumber(SHor(pp.v)), 2030.0)))))
{
  reveal Compute();
  if pp.Some? && !pp.v.JNull? {
    var p := pp.v;
    LookupOK(SFam(p));
    var ex := ExOf(p);
    if ex.JArr? { forall i | 0 <= i < |ex.a| ensures RowThrows(ex.a[i]) <==> SBadRow(ex.a[i]) { BadRowOK(ex.a[i]); } }
    assert ex.JArr? ==> SExps(p) == ex.a;
  }
}
// What an accepted result is made of.
lemma Shape(pp: Opt) requires Compute(pp).Ok?
  ensures pp.Some? && var o := Compute(pp); var p := pp.v; var f := SFam(p); var h := ToNumber(SHor(p)); var sk := Lookup(f);
    o.family == f && o.horizon == h && o.metric == Def(Get(p, U("metric")), JStr(U("stressed-PD"))) && !(sk.ProtoK? && LeC(h, 2030.0))
    && o.cp == (if sk.ProtoK? then NaN else TF(CpRaw(Tab(sk.i), h), 0)) && Rows(ExOf(p), o.cp).RRows? && o.rows == Rows(ExOf(p), o.cp).rows
    && o.lab == (if sk.ProtoK? then Undef else T(Tab(sk.i).lbl)) && o.inten == (if sk.ProtoK? then Undef else T(Tab(sk.i).inten))
    && o.gdp == (if sk.ProtoK? then UndefG else G(if LeC(h, 2030.0) then Tab(sk.i).g30 else Tab(sk.i).g50))
    && o.baseline == TF(SumBel(o.rows), 2) && o.stressed == TF(SumSel(o.rows), 2) && o.delta == TF(Sub(o.stressed, o.baseline), 2)
    && o.dpct == (if Pos(o.baseline) then TF(Mul(Sub(DivP(o.stressed, o.baseline), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0)) && o.refs == REFS && o.note == NOTE
{ reveal Compute(); }
lemma RowsAt(pp: Opt) requires Compute(pp).Ok?
  ensures pp.Some? && var o := Compute(pp); var ex := ExOf(pp.v); (forall i :: 0 <= i < |o.rows| ==> o.rows[i] == MkRow(ElemAt(ex, i), o.cp)) && (ex.JArr? ==> |o.rows| == |ex.a| && SExps(pp.v) == ex.a) && (!ex.JArr? ==> SExps(pp.v) == [] && ex.JStr? && |o.rows| == CPCount(ex.s))
{ Shape(pp); }

lemma GScen(pp: Opt) requires pp.Some? && Compute(pp).Ok?
  ensures Compute(pp).Ok? ==> Compute(pp).family == SFam(pp.v)
  ensures Compute(pp).Ok? ==> Compute(pp).metric == (if Get(pp.v, U("metric")).Some? then Get(pp.v, U("metric")).v else JStr(U("stressed-PD")))
  ensures Compute(pp).Ok? ==> Compute(pp).horizon == ToNumber(SHor(pp.v))
  ensures Compute(pp).Ok? ==> (Compute(pp).lab.Undef? <==> SProto(SFam(pp.v))) && (Compute(pp).inten.Undef? <==> SProto(SFam(pp.v))) && (Compute(pp).gdp.UndefG? <==> SProto(SFam(pp.v)))
  ensures Compute(pp).Ok? && SProto(SFam(pp.v)) ==> Compute(pp).cp.NaN?
  ensures Compute(pp).Ok? && !SProto(SFam(pp.v)) ==> Compute(pp).lab == T(SLAB[SIx(SFam(pp.v))]) && Compute(pp).inten == T(SINT[SIx(SFam(pp.v))])
  ensures Compute(pp).Ok? && !SProto(SFam(pp.v)) ==> Compute(pp).gdp == G(if SAtMost(Compute(pp).horizon, 2030.0) then SG30[SIx(SFam(pp.v))] else SG50[SIx(SFam(pp.v))])
  ensures Compute(pp).Ok? && !SProto(SFam(pp.v)) && SAtMost(Compute(pp).horizon, 2030.0) ==> Compute(pp).cp == Fin(SC30[SIx(SFam(pp.v))])
  ensures Compute(pp).Ok? && !SProto(SFam(pp.v)) && Compute(pp).horizon.Fin? && Compute(pp).horizon.r > 2030.0 ==> Compute(pp).cp.Fin? && SWhole(Compute(pp).cp.r, 1.0) && SAbs(Compute(pp).cp.r - SLine(SIx(SFam(pp.v)), Compute(pp).horizon.r)) <= 0.5
  ensures Compute(pp).Ok? && !SProto(SFam(pp.v)) && (Compute(pp).horizon.PInf? || Compute(pp).horizon.NaN?) ==> Compute(pp).cp == Compute(pp).horizon
{
  var o := Compute(pp); var p := pp.v; Shape(pp); var f := SFam(p); LookupOK(f);
  if !SProto(f) { TabOK(SIx(f)); CpOK(SIx(f), ToNumber(SHor(p))); }
}
lemma GRowsA(pp: Opt) requires pp.Some? && Compute(pp).Ok?
  ensures Compute(pp).Ok? && (Get(pp.v, U("exposures")).None? || Get(pp.v, U("exposures")).v.JArr?) ==> |Compute(pp).rows| == |SExps(pp.v)|
  ensures Compute(pp).Ok? && Get(pp.v, U("exposures")).Some? && Get(pp.v, U("exposures")).v.JStr? ==> |Compute(pp).rows| <= |Get(pp.v, U("exposures")).v.s| <= 2 * |Compute(pp).rows| && forall i :: 0 <= i < |Compute(pp).rows| ==> Compute(pp).rows[i].nace.None? && Compute(pp).rows[i].name == U("Other") && Compute(pp).rows[i].ead == Fin(0.0) && Compute(pp).rows[i].base == Fin(0.01) && Compute(pp).rows[i].bel == Fin(0.0)
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| ==> Compute(pp).rows[i].nace == Get(SExps(pp.v)[i], U("sector_nace"))
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && !(Get(SExps(pp.v)[i], U("sector_nace")).Some? && Get(SExps(pp.v)[i], U("sector_nace")).v.JArr?) ==> Compute(pp).rows[i].name == SNameOf(Get(SExps(pp.v)[i], U("sector_nace")))
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |Compute(pp).rows| && Compute(pp).rows[i].stressed.Fin? ==> Compute(pp).rows[i].stressed.r <= 1.0
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |Compute(pp).rows| && Compute(pp).rows[i].stressed.Fin? && Compute(pp).rows[i].base.Fin? ==> Compute(pp).rows[i].uplift.Fin? && SAbs(Compute(pp).rows[i].uplift.r - (Compute(pp).rows[i].stressed.r - Compute(pp).rows[i].base.r)) <= 0.00015
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |Compute(pp).rows| && Compute(pp).rows[i].bel.Fin? && Compute(pp).rows[i].sel.Fin? ==> Compute(pp).rows[i].eld == Fin(Compute(pp).rows[i].sel.r - Compute(pp).rows[i].bel.r)
{
  var o := Compute(pp); var ex := ExOf(pp.v); RowsAt(pp);
  forall i | 0 <= i < |o.rows| ensures RowOKA(o.rows[i], ElemAt(ex, i)) && RowOKB(o.rows[i], ElemAt(ex, i)) { RowA(ElemAt(ex, i), o.cp); RowB(ElemAt(ex, i), o.cp); }
  if ex.JStr? { CPBound(ex.s); }
}
lemma GRowsB(pp: Opt) requires pp.Some? && Compute(pp).Ok?
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SR(SExps(pp.v)[i], U("ead")).RSome? ==> Compute(pp).rows[i].bel.Fin? && SAbs(Compute(pp).rows[i].bel.r - SR(SExps(pp.v)[i], U("base_pd")).x * SR(SExps(pp.v)[i], U("ead")).x * 0.45) <= 0.005
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && SR(SExps(pp.v)[i], U("ead")).RSome? ==> Compute(pp).rows[i].ead.Fin? && SAbs(Compute(pp).rows[i].ead.r - SR(SExps(pp.v)[i], U("ead")).x) <= 0.005
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? ==> Compute(pp).rows[i].base.Fin? && SAbs(Compute(pp).rows[i].base.r - SR(SExps(pp.v)[i], U("base_pd")).x) <= 0.00005
  ensures Compute(pp).Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && SNone(SExps(pp.v)[i], U("base_pd")) && SNone(SExps(pp.v)[i], U("ead")) ==> Compute(pp).rows[i].base == Fin(0.01) && Compute(pp).rows[i].ead == Fin(0.0) && Compute(pp).rows[i].bel == Fin(0.0)
{
  var o := Compute(pp); var ex := ExOf(pp.v); RowsAt(pp);
  forall i | 0 <= i < |SExps(pp.v)| && i < |o.rows| ensures RowOKB(o.rows[i], SExps(pp.v)[i]) { assert ElemAt(ex, i) == SExps(pp.v)[i]; RowB(SExps(pp.v)[i], o.cp); assert o.rows[i] == MkRow(SExps(pp.v)[i], o.cp); }
}
lemma GRowsC(pp: Opt) requires pp.Some? && Compute(pp).Ok?
  ensures Compute(pp).Ok? && Compute(pp).cp.Fin? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SR(SExps(pp.v)[i], U("transition_sensitivity")).RSome? ==> Compute(pp).rows[i].stressed.Fin? && SAbs(Compute(pp).rows[i].stressed.r - SMin1(SR(SExps(pp.v)[i], U("base_pd")).x + SUpl(Compute(pp).cp.r, SR(SExps(pp.v)[i], U("transition_sensitivity")).x))) <= 0.00005
  ensures Compute(pp).Ok? && Compute(pp).cp.Fin? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |Compute(pp).rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SNone(SExps(pp.v)[i], U("transition_sensitivity")) && !(Get(SExps(pp.v)[i], U("sector_nace")).Some? && Get(SExps(pp.v)[i], U("sector_nace")).v.JArr?) ==> Compute(pp).rows[i].stressed.Fin? && SAbs(Compute(pp).rows[i].stressed.r - SMin1(SR(SExps(pp.v)[i], U("base_pd")).x + SUpl(Compute(pp).cp.r, SSensOf(Get(SExps(pp.v)[i], U("sector_nace")))))) <= 0.00005
{
  var o := Compute(pp); var ex := ExOf(pp.v); RowsAt(pp);
  forall i | 0 <= i < |SExps(pp.v)| && i < |o.rows| ensures RowOKC(o.rows[i], SExps(pp.v)[i], o.cp) { assert ElemAt(ex, i) == SExps(pp.v)[i]; RowC(SExps(pp.v)[i], o.cp); assert o.rows[i] == MkRow(SExps(pp.v)[i], o.cp); }
}
lemma GSums(pp: Opt) requires pp.Some? && Compute(pp).Ok?
  ensures Compute(pp).Ok? && (forall i :: 0 <= i < |Compute(pp).rows| ==> Compute(pp).rows[i].bel.Fin?) ==> Compute(pp).baseline == Fin(SSumB(Compute(pp).rows))
  ensures Compute(pp).Ok? && (forall i :: 0 <= i < |Compute(pp).rows| ==> Compute(pp).rows[i].sel.Fin?) ==> Compute(pp).stressed == Fin(SSumS(Compute(pp).rows))
  ensures Compute(pp).Ok? && Compute(pp).baseline.Fin? && Compute(pp).stressed.Fin? ==> Compute(pp).delta == Fin(Compute(pp).stressed.r - Compute(pp).baseline.r)
  ensures Compute(pp).Ok? && Compute(pp).baseline.Fin? && Compute(pp).baseline.r > 0.0 && Compute(pp).stressed.Fin? ==> Compute(pp).dpct.Fin? && SAbs(Compute(pp).dpct.r - (Compute(pp).stressed.r / Compute(pp).baseline.r - 1.0) * 100.0) <= 0.005
  ensures Compute(pp).Ok? && !Compute(pp).baseline.PInf? && !(Compute(pp).baseline.Fin? && Compute(pp).baseline.r > 0.0) ==> Compute(pp).dpct == Fin(0.0)
  ensures Compute(pp).Ok? ==> Compute(pp).refs == [U("NGFS Climate Scenarios Phase V (long-term Nov 2024 / short-term 7 May 2025)"), U("ECB climate stress-testing good practices (May 2026)"), U("NGFS-Phase-V-2025"), U("Scenario paths are versioned reference data. PD sensitivities are proxy estimates \U{2014} verify against current ECB NGFS documentation. Carbon prices in USD/tCO\U{2082}e (NGFS Phase V); convert to EUR for EU-denominated portfolios.")] && Compute(pp).note == U("DECISION-SUPPORT DRAFT \U{2014} not a supervisory filing. Transition PD sensitivities are sector-level proxies; counterparty-specific analysis required for production use. Verify NGFS Phase V scenario data at ngfs.net. ECB good practices (May 2026) may prescribe different sector mappings.")
{
  var o := Compute(pp); Shape(pp); RowsAt(pp); var ex := ExOf(pp.v);
  forall i | 0 <= i < |o.rows| ensures RowOKA(o.rows[i], ElemAt(ex, i)) { RowA(ElemAt(ex, i), o.cp); }
  if forall i :: 0 <= i < |o.rows| ==> o.rows[i].bel.Fin? { SumBOK(o.rows); RdId2(SSumB(o.rows)); }
  if forall i :: 0 <= i < |o.rows| ==> o.rows[i].sel.Fin? { SumSOK(o.rows); RdId2(SSumS(o.rows)); }
  if SumBel(o.rows).Fin? { Rd2(SumBel(o.rows).r); }
  if SumSel(o.rows).Fin? { Rd2(SumSel(o.rows).r); }
  if o.baseline.Fin? && o.stressed.Fin? { WholeAdd(o.stressed.r, o.baseline.r); RdId2(o.stressed.r - o.baseline.r); }
  if o.baseline.Fin? && o.baseline.r > 0.0 && o.stressed.Fin? { Rd2((o.stressed.r / o.baseline.r - 1.0) * 100.0); }
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Throw? <==> (pp.None? || pp == Some(JNull) || (pp.Some? && (Get(pp.v, U("scenario")) == Some(JNull) || SExBad(pp.v) || (exists i :: 0 <= i < |SExps(pp.v)| && SBadRow(SExps(pp.v)[i])) || Bad(SFam(pp.v)) || Bad(SHor(pp.v)) || (SProto(SFam(pp.v)) && SAtMost(ToNumber(SHor(pp.v)), 2030.0)))))
  ensures o.Ok? ==> o.family == SFam(pp.v)
  ensures o.Ok? ==> o.metric == (if Get(pp.v, U("metric")).Some? then Get(pp.v, U("metric")).v else JStr(U("stressed-PD")))
  ensures o.Ok? ==> o.horizon == ToNumber(SHor(pp.v))
  ensures o.Ok? ==> (o.lab.Undef? <==> SProto(SFam(pp.v))) && (o.inten.Undef? <==> SProto(SFam(pp.v))) && (o.gdp.UndefG? <==> SProto(SFam(pp.v)))
  ensures o.Ok? && SProto(SFam(pp.v)) ==> o.cp.NaN?
  ensures o.Ok? && !SProto(SFam(pp.v)) ==> o.lab == T(SLAB[SIx(SFam(pp.v))]) && o.inten == T(SINT[SIx(SFam(pp.v))])
  ensures o.Ok? && !SProto(SFam(pp.v)) ==> o.gdp == G(if SAtMost(o.horizon, 2030.0) then SG30[SIx(SFam(pp.v))] else SG50[SIx(SFam(pp.v))])
  ensures o.Ok? && !SProto(SFam(pp.v)) && SAtMost(o.horizon, 2030.0) ==> o.cp == Fin(SC30[SIx(SFam(pp.v))])
  ensures o.Ok? && !SProto(SFam(pp.v)) && o.horizon.Fin? && o.horizon.r > 2030.0 ==> o.cp.Fin? && SWhole(o.cp.r, 1.0) && SAbs(o.cp.r - SLine(SIx(SFam(pp.v)), o.horizon.r)) <= 0.5
  ensures o.Ok? && !SProto(SFam(pp.v)) && (o.horizon.PInf? || o.horizon.NaN?) ==> o.cp == o.horizon
  ensures o.Ok? && (Get(pp.v, U("exposures")).None? || Get(pp.v, U("exposures")).v.JArr?) ==> |o.rows| == |SExps(pp.v)|
  ensures o.Ok? && Get(pp.v, U("exposures")).Some? && Get(pp.v, U("exposures")).v.JStr? ==> |o.rows| <= |Get(pp.v, U("exposures")).v.s| <= 2 * |o.rows| && forall i :: 0 <= i < |o.rows| ==> o.rows[i].nace.None? && o.rows[i].name == U("Other") && o.rows[i].ead == Fin(0.0) && o.rows[i].base == Fin(0.01) && o.rows[i].bel == Fin(0.0)
  ensures o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| ==> o.rows[i].nace == Get(SExps(pp.v)[i], U("sector_nace"))
  ensures o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && !(Get(SExps(pp.v)[i], U("sector_nace")).Some? && Get(SExps(pp.v)[i], U("sector_nace")).v.JArr?) ==> o.rows[i].name == SNameOf(Get(SExps(pp.v)[i], U("sector_nace")))
  ensures o.Ok? && o.cp.Fin? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SR(SExps(pp.v)[i], U("transition_sensitivity")).RSome? ==> o.rows[i].stressed.Fin? && SAbs(o.rows[i].stressed.r - SMin1(SR(SExps(pp.v)[i], U("base_pd")).x + SUpl(o.cp.r, SR(SExps(pp.v)[i], U("transition_sensitivity")).x))) <= 0.00005
  ensures o.Ok? && o.cp.Fin? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SNone(SExps(pp.v)[i], U("transition_sensitivity")) && !(Get(SExps(pp.v)[i], U("sector_nace")).Some? && Get(SExps(pp.v)[i], U("sector_nace")).v.JArr?) ==> o.rows[i].stressed.Fin? && SAbs(o.rows[i].stressed.r - SMin1(SR(SExps(pp.v)[i], U("base_pd")).x + SUpl(o.cp.r, SSensOf(Get(SExps(pp.v)[i], U("sector_nace")))))) <= 0.00005
  ensures o.Ok? ==> forall i :: 0 <= i < |o.rows| && o.rows[i].stressed.Fin? ==> o.rows[i].stressed.r <= 1.0
  ensures o.Ok? ==> forall i :: 0 <= i < |o.rows| && o.rows[i].stressed.Fin? && o.rows[i].base.Fin? ==> o.rows[i].uplift.Fin? && SAbs(o.rows[i].uplift.r - (o.rows[i].stressed.r - o.rows[i].base.r)) <= 0.00015
  ensures o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SR(SExps(pp.v)[i], U("ead")).RSome? ==> o.rows[i].bel.Fin? && SAbs(o.rows[i].bel.r - SR(SExps(pp.v)[i], U("base_pd")).x * SR(SExps(pp.v)[i], U("ead")).x * 0.45) <= 0.005
  ensures o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("ead")).RSome? ==> o.rows[i].ead.Fin? && SAbs(o.rows[i].ead.r - SR(SExps(pp.v)[i], U("ead")).x) <= 0.005
  ensures o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? ==> o.rows[i].base.Fin? && SAbs(o.rows[i].base.r - SR(SExps(pp.v)[i], U("base_pd")).x) <= 0.00005
  ensures o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SNone(SExps(pp.v)[i], U("base_pd")) && SNone(SExps(pp.v)[i], U("ead")) ==> o.rows[i].base == Fin(0.01) && o.rows[i].ead == Fin(0.0) && o.rows[i].bel == Fin(0.0)
  ensures o.Ok? ==> forall i :: 0 <= i < |o.rows| && o.rows[i].bel.Fin? && o.rows[i].sel.Fin? ==> o.rows[i].eld == Fin(o.rows[i].sel.r - o.rows[i].bel.r)
  ensures o.Ok? && (forall i :: 0 <= i < |o.rows| ==> o.rows[i].bel.Fin?) ==> o.baseline == Fin(SSumB(o.rows))
  ensures o.Ok? && (forall i :: 0 <= i < |o.rows| ==> o.rows[i].sel.Fin?) ==> o.stressed == Fin(SSumS(o.rows))
  ensures o.Ok? && o.baseline.Fin? && o.stressed.Fin? ==> o.delta == Fin(o.stressed.r - o.baseline.r)
  ensures o.Ok? && o.baseline.Fin? && o.baseline.r > 0.0 && o.stressed.Fin? ==> o.dpct.Fin? && SAbs(o.dpct.r - (o.stressed.r / o.baseline.r - 1.0) * 100.0) <= 0.005
  ensures o.Ok? && !o.baseline.PInf? && !(o.baseline.Fin? && o.baseline.r > 0.0) ==> o.dpct == Fin(0.0)
  ensures o.Ok? ==> o.refs == [U("NGFS Climate Scenarios Phase V (long-term Nov 2024 / short-term 7 May 2025)"), U("ECB climate stress-testing good practices (May 2026)"), U("NGFS-Phase-V-2025"), U("Scenario paths are versioned reference data. PD sensitivities are proxy estimates \U{2014} verify against current ECB NGFS documentation. Carbon prices in USD/tCO\U{2082}e (NGFS Phase V); convert to EUR for EU-denominated portfolios.")] && o.note == U("DECISION-SUPPORT DRAFT \U{2014} not a supervisory filing. Transition PD sensitivities are sector-level proxies; counterparty-specific analysis required for production use. Verify NGFS Phase V scenario data at ngfs.net. ECB good practices (May 2026) may prescribe different sector mappings.")
{
  o := Compute(pp);
  ThrowIff(pp);
  if o.Ok? { GScen(pp); GRowsA(pp); GRowsB(pp); GRowsC(pp); GSums(pp); }
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{ hide *; reveal SAtMost, SC30, SFam, SG30, SG50, SINT, SIx, SLAB, SProto;
  var o := TwinCompute(pp);
  assert o.Throw? <==> (pp.None? || pp == Some(JNull) || (pp.Some? && (Get(pp.v, U("scenario")) == Some(JNull) || SExBad(pp.v) || (exists i :: 0 <= i < |SExps(pp.v)| && SBadRow(SExps(pp.v)[i])) || Bad(SFam(pp.v)) || Bad(SHor(pp.v)) || (SProto(SFam(pp.v)) && SAtMost(ToNumber(SHor(pp.v)), 2030.0)))));
  assert o.Ok? ==> o.family == SFam(pp.v);
  assert o.Ok? ==> o.metric == (if Get(pp.v, U("metric")).Some? then Get(pp.v, U("metric")).v else JStr(U("stressed-PD")));
  assert o.Ok? ==> o.horizon == ToNumber(SHor(pp.v));
  assert o.Ok? ==> (o.lab.Undef? <==> SProto(SFam(pp.v))) && (o.inten.Undef? <==> SProto(SFam(pp.v))) && (o.gdp.UndefG? <==> SProto(SFam(pp.v)));
  assert o.Ok? && SProto(SFam(pp.v)) ==> o.cp.NaN?;
  assert o.Ok? && !SProto(SFam(pp.v)) ==> o.lab == T(SLAB[SIx(SFam(pp.v))]) && o.inten == T(SINT[SIx(SFam(pp.v))]);
  assert o.Ok? && !SProto(SFam(pp.v)) ==> o.gdp == G(if SAtMost(o.horizon, 2030.0) then SG30[SIx(SFam(pp.v))] else SG50[SIx(SFam(pp.v))]);
  assert o.Ok? && !SProto(SFam(pp.v)) && SAtMost(o.horizon, 2030.0) ==> o.cp == Fin(SC30[SIx(SFam(pp.v))]);
  assert o.Ok? && !SProto(SFam(pp.v)) && o.horizon.Fin? && o.horizon.r > 2030.0 ==> o.cp.Fin? && SWhole(o.cp.r, 1.0) && SAbs(o.cp.r - SLine(SIx(SFam(pp.v)), o.horizon.r)) <= 0.5;
  assert o.Ok? && !SProto(SFam(pp.v)) && (o.horizon.PInf? || o.horizon.NaN?) ==> o.cp == o.horizon;
  assert o.Ok? && (Get(pp.v, U("exposures")).None? || Get(pp.v, U("exposures")).v.JArr?) ==> |o.rows| == |SExps(pp.v)|;
  assert o.Ok? && Get(pp.v, U("exposures")).Some? && Get(pp.v, U("exposures")).v.JStr? ==> |o.rows| <= |Get(pp.v, U("exposures")).v.s| <= 2 * |o.rows| && forall i :: 0 <= i < |o.rows| ==> o.rows[i].nace.None? && o.rows[i].name == U("Other") && o.rows[i].ead == Fin(0.0) && o.rows[i].base == Fin(0.01) && o.rows[i].bel == Fin(0.0);
  assert o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| ==> o.rows[i].nace == Get(SExps(pp.v)[i], U("sector_nace"));
  assert o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && !(Get(SExps(pp.v)[i], U("sector_nace")).Some? && Get(SExps(pp.v)[i], U("sector_nace")).v.JArr?) ==> o.rows[i].name == SNameOf(Get(SExps(pp.v)[i], U("sector_nace")));
  assert o.Ok? && o.cp.Fin? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SR(SExps(pp.v)[i], U("transition_sensitivity")).RSome? ==> o.rows[i].stressed.Fin? && SAbs(o.rows[i].stressed.r - SMin1(SR(SExps(pp.v)[i], U("base_pd")).x + SUpl(o.cp.r, SR(SExps(pp.v)[i], U("transition_sensitivity")).x))) <= 0.00005;
  assert o.Ok? && o.cp.Fin? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SNone(SExps(pp.v)[i], U("transition_sensitivity")) && !(Get(SExps(pp.v)[i], U("sector_nace")).Some? && Get(SExps(pp.v)[i], U("sector_nace")).v.JArr?) ==> o.rows[i].stressed.Fin? && SAbs(o.rows[i].stressed.r - SMin1(SR(SExps(pp.v)[i], U("base_pd")).x + SUpl(o.cp.r, SSensOf(Get(SExps(pp.v)[i], U("sector_nace")))))) <= 0.00005;
  assert o.Ok? ==> forall i :: 0 <= i < |o.rows| && o.rows[i].stressed.Fin? ==> o.rows[i].stressed.r <= 1.0;
  assert o.Ok? ==> forall i :: 0 <= i < |o.rows| && o.rows[i].stressed.Fin? && o.rows[i].base.Fin? ==> o.rows[i].uplift.Fin? && SAbs(o.rows[i].uplift.r - (o.rows[i].stressed.r - o.rows[i].base.r)) <= 0.00015;
  assert o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? && SR(SExps(pp.v)[i], U("ead")).RSome? ==> o.rows[i].bel.Fin? && SAbs(o.rows[i].bel.r - SR(SExps(pp.v)[i], U("base_pd")).x * SR(SExps(pp.v)[i], U("ead")).x * 0.45) <= 0.005;
  assert o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("ead")).RSome? ==> o.rows[i].ead.Fin? && SAbs(o.rows[i].ead.r - SR(SExps(pp.v)[i], U("ead")).x) <= 0.005;
  assert o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SR(SExps(pp.v)[i], U("base_pd")).RSome? ==> o.rows[i].base.Fin? && SAbs(o.rows[i].base.r - SR(SExps(pp.v)[i], U("base_pd")).x) <= 0.00005;
  assert o.Ok? ==> forall i :: 0 <= i < |SExps(pp.v)| && i < |o.rows| && SNone(SExps(pp.v)[i], U("base_pd")) && SNone(SExps(pp.v)[i], U("ead")) ==> o.rows[i].base == Fin(0.01) && o.rows[i].ead == Fin(0.0) && o.rows[i].bel == Fin(0.0);
  assert o.Ok? ==> forall i :: 0 <= i < |o.rows| && o.rows[i].bel.Fin? && o.rows[i].sel.Fin? ==> o.rows[i].eld == Fin(o.rows[i].sel.r - o.rows[i].bel.r);
  assert o.Ok? && (forall i :: 0 <= i < |o.rows| ==> o.rows[i].bel.Fin?) ==> o.baseline == Fin(SSumB(o.rows));
  assert o.Ok? && (forall i :: 0 <= i < |o.rows| ==> o.rows[i].sel.Fin?) ==> o.stressed == Fin(SSumS(o.rows));
  assert o.Ok? && o.baseline.Fin? && o.stressed.Fin? ==> o.delta == Fin(o.stressed.r - o.baseline.r);
  assert o.Ok? && o.baseline.Fin? && o.baseline.r > 0.0 && o.stressed.Fin? ==> o.dpct.Fin? && SAbs(o.dpct.r - (o.stressed.r / o.baseline.r - 1.0) * 100.0) <= 0.005;
  assert o.Ok? && !o.baseline.PInf? && !(o.baseline.Fin? && o.baseline.r > 0.0) ==> o.dpct == Fin(0.0);
  assert o.Ok? ==> o.refs == [U("NGFS Climate Scenarios Phase V (long-term Nov 2024 / short-term 7 May 2025)"), U("ECB climate stress-testing good practices (May 2026)"), U("NGFS-Phase-V-2025"), U("Scenario paths are versioned reference data. PD sensitivities are proxy estimates \U{2014} verify against current ECB NGFS documentation. Carbon prices in USD/tCO\U{2082}e (NGFS Phase V); convert to EUR for EU-denominated portfolios.")] && o.note == U("DECISION-SUPPORT DRAFT \U{2014} not a supervisory filing. Transition PD sensitivities are sector-level proxies; counterparty-specific analysis required for production use. Verify NGFS Phase V scenario data at ngfs.net. ECB good practices (May 2026) may prescribe different sector mappings.");
}

// ---- witnesses ----
lemma Get3(a: seq<int>, x: J, b: seq<int>, y: J, c: seq<int>, z: J, k: seq<int>)
  ensures GetIn([(a, x), (b, y), (c, z)], k) == (if a == k then Some(x) else if b == k then Some(y) else if c == k then Some(z) else None)
{
  var o3 := [(a, x), (b, y), (c, z)]; var o2 := [(b, y), (c, z)]; var o1 := [(c, z)];
  assert o3[1..] == o2 && o2[1..] == o1 && o1[1..] == [];
  assert GetIn(o1, k) == (if c == k then Some(z) else None);
  assert GetIn(o2, k) == (if b == k then Some(y) else GetIn(o1, k));
  assert GetIn(o3, k) == (if a == k then Some(x) else GetIn(o2, k));
}
// Family ["NGFS-disorderly"] (an array) is the disorderly path, a name from Object.prototype is no
// scenario, and the carbon price rounds 134.5 up to 135.
lemma WScenario()
  ensures Lookup(JArr([JStr(U("NGFS-disorderly"))])) == Known(1) && Lookup(JStr(U("toString"))) == ProtoK && Lookup(JStr(U("ngfs-orderly"))) == Known(0)
  ensures TF(CpRaw(Tab(1), Fin(2035.0)), 0) == Fin(310.0) && TF(CpRaw(Tab(0), Fin(2030.25)), 0) == Fin(135.0) && TF(CpRaw(Tab(2), Fin(2060.0)), 0) == Fin(40.0)
{
  assert |U("NGFS-orderly")| == 12 && |U("NGFS-disorderly")| == 15 && |U("NGFS-hot-house")| == 14 && |U("Fit-for-55")| == 10 && |U("toString")| == 8;
  assert U("toString") in PROTO;
  assert U("ngfs-orderly")[0] != U("NGFS-orderly")[0] && |U("ngfs-orderly")| == 12;
  assert U("ngfs-orderly") !in PROTO;
  reveal R0();
  assert CpRaw(Tab(0), Fin(2030.25)) == Fin(134.5);
  assert CpRaw(Tab(2), Fin(2060.0)) == Fin(40.0);
}
// Dotless i is sector I; halves go away from zero, so -0.045 becomes -0.05.
lemma WRow()
  ensures var r := MkRow(JObj([(U("sector_nace"), JStr([0x131, '9' as int])), (U("ead"), JNum(100.0)), (U("base_pd"), JNum(0.02))]), Fin(310.0)); r.name == U("Accommodation & food") && r.stressed == Fin(0.0448) && r.bel == Fin(0.9) && r.sel == Fin(2.02) && r.eld == Fin(1.12)
  ensures MkRow(JObj([(U("sector_nace"), JBool(false)), (U("ead"), JNum(-0.2)), (U("base_pd"), JNum(0.5))]), Fin(0.0)).bel == Fin(-0.05) && MkRow(JObj([(U("sector_nace"), JBool(false)), (U("ead"), JNum(-0.2)), (U("base_pd"), JNum(0.5))]), Fin(0.0)).name == U("Construction")
{
  var sn := U("sector_nace"); var ea := U("ead"); var bp := U("base_pd"); var ts := U("transition_sensitivity");
  assert |sn| == 11 && |ea| == 3 && |bp| == 7 && |ts| == 22;
  var e := JObj([(sn, JStr([0x131, '9' as int])), (ea, JNum(100.0)), (bp, JNum(0.02))]);
  Get3(sn, JStr([0x131, '9' as int]), ea, JNum(100.0), bp, JNum(0.02), sn); Get3(sn, JStr([0x131, '9' as int]), ea, JNum(100.0), bp, JNum(0.02), ea);
  Get3(sn, JStr([0x131, '9' as int]), ea, JNum(100.0), bp, JNum(0.02), bp); Get3(sn, JStr([0x131, '9' as int]), ea, JNum(100.0), bp, JNum(0.02), ts);
  ToNumJNum(100.0); ToNumJNum(0.02); ToNumJNum(-0.2); ToNumJNum(0.5);
  assert RK(e) == 7 && RB(e) == Fin(0.02) && RE(e) == Fin(100.0) && RU(e) == Fin(0.008);
  assert RSP(e, Fin(310.0)) == Fin(0.0448);
  reveal R2(); reveal R4();
  assert TF(Fin(0.0448), 4) == Fin(0.0448);
  assert TF(Fin(0.0448 * 100.0 * 0.45), 2) == Fin(2.02);
  assert TF(Fin(0.02 * 100.0 * 0.45), 2) == Fin(0.9);
  assert TF(Fin(2.02 - 0.9), 2) == Fin(1.12);
  var f := JObj([(sn, JBool(false)), (ea, JNum(-0.2)), (bp, JNum(0.5))]);
  Get3(sn, JBool(false), ea, JNum(-0.2), bp, JNum(0.5), sn); Get3(sn, JBool(false), ea, JNum(-0.2), bp, JNum(0.5), ea); Get3(sn, JBool(false), ea, JNum(-0.2), bp, JNum(0.5), bp);
  assert RK(f) == 4 && RB(f) == Fin(0.5) && RE(f) == Fin(-0.2);
  assert TF(Fin(0.5 * -0.2 * 0.45), 2) == Fin(-0.05);
}
// A text of three code units with one surrogate pair is two elements, each a row with the defaults.
lemma WText()
  ensures Rows(JStr([97, 0xD83D, 0xDE00]), Fin(130.0)).RRows? && |Rows(JStr([97, 0xD83D, 0xDE00]), Fin(130.0)).rows| == 2
{
  assert [97, 0xD83D, 0xDE00][1..] == [0xD83D, 0xDE00]; assert [0xD83D, 0xDE00][2..] == [];
  assert CPCount([0xD83D, 0xDE00]) == 1; assert CPCount([97, 0xD83D, 0xDE00]) == 2;
}
