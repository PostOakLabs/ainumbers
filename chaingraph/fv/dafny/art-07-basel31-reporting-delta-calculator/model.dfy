// Dafny model of compute() for art-07-basel31-reporting-delta-calculator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel works in
// doubles; the model does the same steps in exact arithmetic, keeping only the points where a double becomes
// Infinity (overflow) or a parsed text becomes 0 (underflow). The tables' decimal constants are exact decimals.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Num = Fin(r: real) | PInf | NInf | NaN
datatype Maybe<T> = Nothing | Just(x: T)
datatype Row = Row(id: seq<int>, lbl: seq<int>, ead: Num, cur: Num, b31: Num, delta: Num, pct: Num)
datatype Out =
  | Rejected
  | Ok(verdict: seq<int>, current: Num, basel31: Num, deltaBn: Num, deltaPct: Num, binding: bool, floor: Maybe<Num>,
       factor: Maybe<real>, source: Maybe<seq<int>>, standardised: Num, unfloored: Num, shortfall: Num,
       cet1Cur: Num, cet1B31: Num, rows: seq<Row>, flags: seq<seq<int>>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// The least size a double rounds to Infinity (2^1024 - 2^970), and the largest a parsed text rounds to 0 (2^-1075).
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const UNF: real := 1.0 / 404804506614621236704990693437834614099113299528284236713802716054860679135990693783920767402874248990374155728633623822779617474771586953734026799881477019843034848553132722728933815484186432682479535356945490137124014966849385397236206711298319112681620113024717539104666829230461005064372655017292012526615415482186989568.0

// ---- JSON members ----
function Find(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Find(ps[1..], key)
}
// pp.key for any non-null pp: only an object has members of these names.
function Get(p: J, key: seq<int>): Opt { if p.JObj? then Find(p.o, key) else None }
predicate Nullish(x: Opt) { x.None? || x.v.JNull? }
// String(v) where it can name a table key: a text, or an array of one element whose text it is.
function NameOf(x: Opt): Maybe<seq<int>> { if x.None? then Nothing else NameJ(x.v) }
function NameJ(v: J): Maybe<seq<int>> {
  match v
  case JStr(s) => Just(s)
  case JArr(a) => if |a| == 1 then NameJ(a[0]) else Nothing
  case _ => Nothing
}
// ---- JavaScript Number(value) ----
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) as nat }
function HexVal(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1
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
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, 46);
  var dot := IndexOf(m, 46);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
// An exponent far beyond the text's length overflows or underflows whatever the digits are, so it is not expanded.
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    IndexOfBound(s, 101); IndexOfBound(s, 69);
    var e1 := IndexOf(s, 101); var e2 := IndexOf(s, 69);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == 45;
      var digs := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
      if IndexOf(m, 101) >= 0 || IndexOf(m, 69) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs);
          if p > |s| + 400 then (if x == 0.0 || neg then Fin(0.0) else PInf)
          else Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function NegN(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function ParseNum(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == 45 then NegN(Unsigned(s[1..]))
  else if s[0] == 43 then Unsigned(s[1..])
  else Unsigned(s)
}
// Number(text), with the value's size as a double: Infinity at or past OVF, 0 at or below UNF.
opaque function StrNum(s: seq<int>): Num {
  match ParseNum(s)
  case Fin(x) => if x >= OVF then PInf else if x <= -OVF then NInf else if -UNF <= x <= UNF then Fin(0.0) else Fin(x)
  case other => other
}
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ElemNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array (an array's text joins its elements, null as "").
function ElemNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ElemNumber(a[0]) else NaN
}

// ---- double steps on exact values ----
opaque function Ov(y: real): Num { if y >= OVF then PInf else if y <= -OVF then NInf else Fin(y) }
function XAdd(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Ov(x + y)
}
function XSub(a: Num, b: Num): Num { XAdd(a, NegN(b)) }
function Sgn(a: Num): int { match a case Fin(x) => (if x > 0.0 then 1 else if x < 0.0 then -1 else 0) case PInf => 1 case NInf => -1 case NaN => 0 }
function XMul(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (Fin(x), Fin(y)) => Ov(x * y)
  case (_, _) => if Sgn(a) == 0 || Sgn(b) == 0 then NaN else if Sgn(a) == Sgn(b) then PInf else NInf
}
// a / b for b > 0 (every division in the kernel is under a test that its divisor is above 0).
function XDiv(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (Fin(x), Fin(y)) => if y > 0.0 then Ov(x / y) else NaN
  case (Fin(_), _) => Fin(0.0)
  case (_, Fin(y)) => if y > 0.0 then a else NaN
  case (_, _) => NaN
}
predicate XLt(a: Num, b: Num) {
  match (a, b)
  case (NaN, _) => false
  case (_, NaN) => false
  case (Fin(x), Fin(y)) => x < y
  case (NInf, NInf) => false
  case (NInf, _) => true
  case (_, PInf) => !a.PInf?
  case (_, _) => false
}
function XMax0(a: Num): Num { match a case Fin(x) => Fin(if x > 0.0 then x else 0.0) case NInf => Fin(0.0) case other => other }
// +x.toFixed(d): half away from zero on the exact value; at 1e21 or more toFixed writes the number itself.
function Pow10R(d: nat): real ensures Pow10R(d) >= 1.0 { if d == 0 then 1.0 else 10.0 * Pow10R(d - 1) }
function Half(m: real, P: real): int { (m * P + 0.5).Floor }
function Fix(a: Num, d: nat): Num {
  match a
  case Fin(x) =>
    if (if x < 0.0 then -x else x) >= 1000000000000000000000.0 then a
    else Fin((if x < 0.0 then -Half(-x, Pow10R(d)) else Half(x, Pow10R(d))) as real / Pow10R(d))
  case other => other
}

// ---- tables ----
const NCLS: nat := 6
function Id(i: nat): seq<int> {
  if i == 0 then U("residential_mortgage") else if i == 1 then U("sme_retail") else if i == 2 then U("large_corporate")
  else if i == 3 then U("bank") else if i == 4 then U("sovereign") else U("equity")
}
function Label(i: nat): seq<int> {
  if i == 0 then U("Residential Mortgage") else if i == 1 then U("SME Retail") else if i == 2 then U("Large Corporate")
  else if i == 3 then U("Bank / FI") else if i == 4 then U("Sovereign") else U("Equity")
}
function CurSa(i: nat): real { [0.35, 0.75, 1.00, 0.20, 0.00, 1.00][if i < 6 then i else 5] }
function B31Sa(i: nat): real { [0.20, 0.75, 0.85, 0.40, 0.00, 1.50][if i < 6 then i else 5] }
function IrbRw(i: nat): real { [0.15, 0.60, 0.72, 0.30, 0.00, 1.25][if i < 6 then i else 5] }
// Presets: 1 retail_bank, 2 wholesale_bank, 3 universal_bank.
function PresetW(p: nat, i: nat): real {
  var k := if i < 6 then i else 5;
  if p == 1 then [0.55, 0.20, 0.10, 0.08, 0.05, 0.02][k]
  else if p == 2 then [0.10, 0.10, 0.40, 0.20, 0.15, 0.05][k]
  else [0.30, 0.15, 0.25, 0.15, 0.10, 0.05][k]
}
function PresetIx(p: J): nat {
  var n := NameOf(Get(p, U("preset")));
  if n == Just(U("retail_bank")) then 1 else if n == Just(U("wholesale_bank")) then 2 else if n == Just(U("universal_bank")) then 3 else 0
}

// ---- inputs, as `pp.x ?? preset?.x ?? default` ----
function Ead(p: J): Num {
  var v := Get(p, U("ead_bn")); var k := PresetIx(p);
  if !Nullish(v) then ToNumber(v.v) else Fin(if k == 1 then 100.0 else if k == 2 then 200.0 else if k == 3 then 500.0 else 100.0)
}
predicate Irb(p: J) {
  var v := Get(p, U("approach")); var k := PresetIx(p);
  if !Nullish(v) then v.v == JStr(U("irb")) else k == 2 || k == 3
}
function Cet1(p: J): Num {
  var v := Get(p, U("cet1_ratio")); var k := PresetIx(p);
  if !Nullish(v) then ToNumber(v.v) else Fin(if k == 1 then 0.155 else if k == 2 then 0.170 else if k == 3 then 0.160 else 0.155)
}
// `mix[id] ?? 0`, skipped when it is the number 0: Nothing for a skipped class, else the class weight as a number.
function Weight(p: J, i: nat): Maybe<Num> {
  var m := Get(p, U("mix")); var k := PresetIx(p);
  if !Nullish(m) then
    (var w := if m.v.JObj? then Find(m.v.o, Id(i)) else None;
     if Nullish(w) || w.v == JNum(0.0) then Nothing else Just(ToNumber(w.v)))
  else if k > 0 then Just(Fin(PresetW(k, i)))
  else if i == 0 then Just(Fin(1.0)) else Nothing
}

// ---- per class ----
function EadC(p: J, i: nat, w: Num): Num { XMul(Ead(p), w) }
function CurC(p: J, i: nat, w: Num): Num { XMul(EadC(p, i, w), Fin(if Irb(p) then IrbRw(i) else CurSa(i))) }
function SaC(p: J, i: nat, w: Num): Num { XMul(EadC(p, i, w), Fin(B31Sa(i))) }
function FinalC(p: J, i: nat, w: Num): Num { if Irb(p) then XMul(EadC(p, i, w), Fin(IrbRw(i))) else SaC(p, i, w) }
predicate Pos(a: Num) { XLt(Fin(0.0), a) }
opaque function MkRow(p: J, i: nat, w: Num): Row ensures MkRow(p, i, w).id == Id(i) {
  var c := CurC(p, i, w); var f := FinalC(p, i, w);
  Row(Id(i), Label(i), Fix(EadC(p, i, w), 3), Fix(c, 3), Fix(f, 3), Fix(XSub(f, c), 3),
      if Pos(c) then Fix(XMul(XSub(XDiv(f, c), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0))
}
function Rows(p: J, i: nat): seq<Row> decreases NCLS - i {
  if i >= NCLS then [] else (match Weight(p, i) case Nothing => [] case Just(w) => [MkRow(p, i, w)]) + Rows(p, i + 1)
}
// The loop's three running totals (current, un-floored, standardised), added in class order from 0.
datatype Tot = Tot(cur: Num, u: Num, s: Num)
function Loop(p: J, i: nat, t: Tot): Tot decreases NCLS - i {
  if i >= NCLS then t
  else match Weight(p, i)
    case Nothing => Loop(p, i + 1, t)
    case Just(w) => Loop(p, i + 1, Tot(XAdd(t.cur, CurC(p, i, w)), XAdd(t.u, FinalC(p, i, w)), XAdd(t.s, SaC(p, i, w))))
}

// ---- output floor factor ----
datatype FRes = FNone | FVal(x: real, src: seq<int>) | FThrow
const PROTO: seq<seq<int>> := [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"),
  U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"),
  U("valueOf"), U("__proto__"), U("toLocaleString")]
// 1 eu_crr3, 2 bcbs, 3 uk_pra, 4 a member every object inherits (its [0] is undefined), 0 none.
function SchedIx(p: J): nat {
  var n := NameOf(Get(p, U("output_floor_jurisdiction")));
  if n == Just(U("eu_crr3")) then 1 else if n == Just(U("bcbs")) then 2 else if n == Just(U("uk_pra")) then 3
  else if n.Just? && n.x in PROTO then 4 else 0
}
function First(k: nat): int { if k == 1 then 2025 else if k == 2 then 2023 else 2027 }
function Last(k: nat): int { if k == 3 then 2030 else First(k) + 5 }
function SchedX(k: nat, y: int): real {
  var j := (if y > Last(k) then Last(k) else y) - First(k);
  if k == 3 then [0.60, 0.65, 0.70, 0.725][if 0 <= j < 4 then j else 3]
  else [0.50, 0.55, 0.60, 0.65, 0.70, 0.725][if 0 <= j < 6 then j else 5]
}
function SchedSrc(k: nat, y: int): seq<int> {
  var j := (if y > Last(k) then Last(k) else y) - First(k);
  if k == 1 then [U("CRR3 Art 465(1)(a)"), U("CRR3 Art 465(1)(b)"), U("CRR3 Art 465(1)(c)"), U("CRR3 Art 465(1)(d)"), U("CRR3 Art 465(1)(e)"), U("CRR3 Art 92(3)")][if 0 <= j < 6 then j else 5]
  else if k == 2 then (if j >= 5 then U("BCBS RBC90.1; RBC20.4(2)") else U("BCBS RBC90.1"))
  else [U("PRA PS1/26 Art 92(5)(a)"), U("PRA PS1/26 Art 92(5)(b)"), U("PRA PS1/26 Art 92(5)(c)"), U("PRA PS1/26 Art 92(2A)")][if 0 <= j < 4 then j else 3]
}
predicate IntYear(p: J) { var y := Get(p, U("reporting_year")); y.Some? && y.v.JNum? && y.v.r == y.v.r.Floor as real }
function Year(p: J): int { var y := Get(p, U("reporting_year")); if y.Some? && y.v.JNum? then y.v.r.Floor else 0 }
predicate Declared(p: J) { var d := Get(p, U("output_floor_factor")); d.Some? && d.v.JNum? && 0.0 < d.v.r <= 1.0 }
function Factor(p: J): FRes {
  if Declared(p) then FVal(Get(p, U("output_floor_factor")).v.r, U("caller_declared"))
  else var k := SchedIx(p);
    if k == 0 || !IntYear(p) then FNone
    else if k == 4 then FThrow
    else if Year(p) >= First(k) then FVal(SchedX(k, Year(p)), SchedSrc(k, Year(p)))
    else FNone
}

// ---- compute() ----
const V_MAT: seq<int> := U("MATERIAL_IMPACT")
const V_MOD: seq<int> := U("MODERATE_IMPACT")
const V_MIN: seq<int> := U("MINIMAL_IMPACT")
const F_BIND: seq<int> := U("OUTPUT_FLOOR_BINDING")
const F_NODECL: seq<int> := U("OUTPUT_FLOOR_FACTOR_NOT_DECLARED")
const F_NOBIND: seq<int> := U("OUTPUT_FLOOR_NOT_BINDING")
const F_SIG: seq<int> := U("SIGNIFICANT_RWA_INCREASE")
const F_LOW: seq<int> := U("CET1_BELOW_MINIMUM_THRESHOLD")
const F_OK: seq<int> := U("CET1_ADEQUATE")

opaque function Compute(pp: Opt): Out {
  if pp.None? || pp.v.JNull? then Rejected
  else
    var p := pp.v; var f := Factor(p);
    if f.FThrow? then Rejected
    else
      var t := Loop(p, 0, Tot(Fin(0.0), Fin(0.0), Fin(0.0)));
      var floorV := if f.FVal? then Just(XMul(t.s, Fin(f.x))) else Nothing;
      var binding := Irb(p) && floorV.Just? && XLt(t.u, floorV.x);
      var eff := if binding then floorV.x else t.u;
      var dPct := if Pos(t.cur) then Fix(XMul(XSub(XDiv(eff, t.cur), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0);
      var cet1bn := XMul(t.cur, Cet1(p));
      var cCur := Fix(XMul(Cet1(p), Fin(100.0)), 2);
      var raw := if Pos(eff) then XMul(XDiv(cet1bn, eff), Fin(100.0)) else XMul(Cet1(p), Fin(100.0));
      var f1 := if binding then F_BIND else if Irb(p) && floorV.Nothing? then F_NODECL else F_NOBIND;
      var f2 := if XLt(Fin(20.0), dPct) then [F_SIG] else [];
      var f3 := if XLt(raw, Fin(10.5)) then F_LOW else F_OK;
      Ok(if XLt(Fin(10.0), dPct) then V_MAT else if XLt(Fin(0.0), dPct) then V_MOD else V_MIN,
         Fix(t.cur, 3), Fix(eff, 3), Fix(XSub(eff, t.cur), 3), dPct, binding,
         if floorV.Just? then Just(Fix(floorV.x, 3)) else Nothing,
         if f.FVal? then Just(f.x) else Nothing, if f.FVal? then Just(f.src) else Nothing,
         Fix(t.s, 3), Fix(t.u, 3), Fix(XMax0(XMul(XSub(eff, t.cur), Fin(0.08))), 3),
         cCur, if Pos(eff) then Fix(raw, 2) else cCur, Rows(p, 0), [f1] + f2 + [f3])
}

// ---- specification helpers (separate from the model's functions) ----
function PP(pp: Opt): J { if pp.Some? then pp.v else JNull }
const SIDS: seq<seq<int>> := [U("residential_mortgage"), U("sme_retail"), U("large_corporate"), U("bank"), U("sovereign"), U("equity")]
const SLABELS: seq<seq<int>> := [U("Residential Mortgage"), U("SME Retail"), U("Large Corporate"), U("Bank / FI"), U("Sovereign"), U("Equity")]
const SCUR: seq<real> := [0.35, 0.75, 1.0, 0.2, 0.0, 1.0]
const SB31: seq<real> := [0.2, 0.75, 0.85, 0.4, 0.0, 1.5]
const SIRB: seq<real> := [0.15, 0.6, 0.72, 0.3, 0.0, 1.25]
// Table position of a class id (6 when it is none).
function SIxFrom(id: seq<int>, j: nat): nat requires j <= 6 ensures SIxFrom(id, j) >= j && (SIxFrom(id, j) < 6 ==> SIDS[SIxFrom(id, j)] == id) decreases 6 - j { if j >= 6 then 6 else if SIDS[j] == id then j else SIxFrom(id, j + 1) }
opaque function SIx(id: seq<int>): nat ensures SIx(id) <= 6 && (SIx(id) < 6 ==> SIDS[SIx(id)] == id) { SIxFrom(id, 0) }
// Inputs, read as the kernel reads them (`pp.x ?? preset?.x ?? default`; Number() of a JSON value is the model's).
function SFind(o: seq<(seq<int>, J)>, key: seq<int>, i: nat): Opt decreases |o| - i { if i >= |o| then None else if o[i].0 == key then Some(o[i].1) else SFind(o, key, i + 1) }
function SGet(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key, 0) else None }
predicate SGiven(x: Opt) { x.Some? && !x.v.JNull? }
const SPRESETS: seq<seq<int>> := [U("retail_bank"), U("wholesale_bank"), U("universal_bank")]
const SPRE_EAD: seq<real> := [100.0, 200.0, 500.0]
const SPRE_CET: seq<real> := [0.155, 0.17, 0.16]
const SPRE_MIX: seq<seq<real>> := [[0.55, 0.2, 0.1, 0.08, 0.05, 0.02], [0.1, 0.1, 0.4, 0.2, 0.15, 0.05], [0.3, 0.15, 0.25, 0.15, 0.1, 0.05]]
// The preset's position in the table, -1 for none.
function SPre(pp: Opt): int { var n := NameOf(SGet(pp, U("preset"))); if n.Just? && n.x == SPRESETS[0] then 0 else if n.Just? && n.x == SPRESETS[1] then 1 else if n.Just? && n.x == SPRESETS[2] then 2 else -1 }
function SE(pp: Opt): Num { var v := SGet(pp, U("ead_bn")); if SGiven(v) then ToNumber(v.v) else if SPre(pp) >= 0 then Fin(SPRE_EAD[SPre(pp)]) else Fin(100.0) }
function SC(pp: Opt): Num { var v := SGet(pp, U("cet1_ratio")); if SGiven(v) then ToNumber(v.v) else if SPre(pp) >= 0 then Fin(SPRE_CET[SPre(pp)]) else Fin(0.155) }
predicate SIrb(pp: Opt) { var v := SGet(pp, U("approach")); if SGiven(v) then v.v == JStr(U("irb")) else SPre(pp) >= 1 }
function SW(pp: Opt, i: nat): Maybe<Num> requires i < 6 {
  var m := SGet(pp, U("mix"));
  if SGiven(m) then (if !m.v.JObj? then Nothing else var w := SFind(m.v.o, SIDS[i], 0); if !SGiven(w) || w.v == JNum(0.0) then Nothing else Just(ToNumber(w.v)))
  else if SPre(pp) >= 0 then Just(Fin(SPRE_MIX[SPre(pp)][i])) else if i == 0 then Just(Fin(1.0)) else Nothing
}
function SWv(pp: Opt, i: nat): Num requires i < 6 { match SW(pp, i) case Just(w) => w case Nothing => Fin(0.0) }
predicate SDeclared(pp: Opt) { var d := SGet(pp, U("output_floor_factor")); d.Some? && d.v.JNum? && d.v.r > 0.0 && d.v.r <= 1.0 }
predicate SIntYear(pp: Opt) { var y := SGet(pp, U("reporting_year")); y.Some? && y.v.JNum? && y.v.r.Floor as real == y.v.r }
predicate SProtoJur(pp: Opt) { var n := NameOf(SGet(pp, U("output_floor_jurisdiction"))); n.Just? && n.x in PROTO }
// a < b for numbers, by rank (-Infinity, finite, Infinity), NaN never less.
function SRank(a: Num): int { match a case NInf => 0 case Fin(_) => 1 case PInf => 2 case NaN => 3 }
predicate SLt(a: Num, b: Num) { !a.NaN? && !b.NaN? && (SRank(a) < SRank(b) || (a.Fin? && b.Fin? && a.r < b.r)) }
function SMax0(a: Num): Num { if a.NaN? then NaN else if SLt(Fin(0.0), a) then a else Fin(0.0) }
// Exposure and risk-weighted amounts of class i, unrounded.
function SEc(pp: Opt, i: nat): Num requires i < 6 { XMul(SE(pp), SWv(pp, i)) }
function SCur(pp: Opt, i: nat): Num requires i < 6 { XMul(SEc(pp, i), Fin(if SIrb(pp) then SIRB[i] else SCUR[i])) }
function SSa(pp: Opt, i: nat): Num requires i < 6 { XMul(SEc(pp, i), Fin(SB31[i])) }
function SFin(pp: Opt, i: nat): Num requires i < 6 { if SIrb(pp) then XMul(SEc(pp, i), Fin(SIRB[i])) else SSa(pp, i) }
function STerm(pp: Opt, i: nat, kind: nat): Num requires i < 6 { if kind == 0 then SCur(pp, i) else if kind == 1 then SFin(pp, i) else SSa(pp, i) }
// Running total over the first n classes that are not skipped (kind 0 current, 1 un-floored, 2 standardised).
function SSum(pp: Opt, n: nat, kind: nat): Num requires n <= 6 {
  if n == 0 then Fin(0.0) else if SW(pp, n - 1).Just? then XAdd(SSum(pp, n - 1, kind), STerm(pp, n - 1, kind)) else SSum(pp, n - 1, kind)
}
function STot(pp: Opt, kind: nat): Num { SSum(pp, 6, kind) }
// +x.toFixed(d), written another way: the floor plus one when the fraction is at least a half (above a half when x < 0).
function SPow(d: nat): real ensures SPow(d) >= 1.0 { if d == 0 then 1.0 else SPow(d - 1) * 10.0 }
function SStep(x: real, P: real): real requires P >= 1.0 {
  var y := x * P; var k := y.Floor; var f := y - k as real;
  (if (x >= 0.0 && f >= 0.5) || (x < 0.0 && f > 0.5) then k + 1 else k) as real / P
}
function SR(a: Num, d: nat): Num {
  match a
  case Fin(x) => if x >= 1000000000000000000000.0 || x <= -1000000000000000000000.0 then a else Fin(SStep(x, SPow(d)))
  case other => other
}
// The quoted schedules: (first year, factor, source), in year order; the factor is the last row at or before the year.
function SRowsOf(pp: Opt): seq<(int, real, seq<int>)> {
  var n := NameOf(SGet(pp, U("output_floor_jurisdiction")));
  if n == Just(U("eu_crr3")) then [(2025, 0.5, U("CRR3 Art 465(1)(a)")), (2026, 0.55, U("CRR3 Art 465(1)(b)")), (2027, 0.6, U("CRR3 Art 465(1)(c)")), (2028, 0.65, U("CRR3 Art 465(1)(d)")), (2029, 0.7, U("CRR3 Art 465(1)(e)")), (2030, 0.725, U("CRR3 Art 92(3)"))]
  else if n == Just(U("bcbs")) then [(2023, 0.5, U("BCBS RBC90.1")), (2024, 0.55, U("BCBS RBC90.1")), (2025, 0.6, U("BCBS RBC90.1")), (2026, 0.65, U("BCBS RBC90.1")), (2027, 0.7, U("BCBS RBC90.1")), (2028, 0.725, U("BCBS RBC90.1; RBC20.4(2)"))]
  else if n == Just(U("uk_pra")) then [(2027, 0.6, U("PRA PS1/26 Art 92(5)(a)")), (2028, 0.65, U("PRA PS1/26 Art 92(5)(b)")), (2029, 0.7, U("PRA PS1/26 Art 92(5)(c)")), (2030, 0.725, U("PRA PS1/26 Art 92(2A)"))]
  else []
}
function SPick(rows: seq<(int, real, seq<int>)>, y: real): Maybe<(real, seq<int>)> decreases |rows| {
  if |rows| == 0 then Nothing
  else var later := SPick(rows[1..], y);
    if later.Just? then later else if rows[0].0 as real <= y then Just((rows[0].1, rows[0].2)) else Nothing
}
function SSched(pp: Opt): (Maybe<real>, Maybe<seq<int>>) {
  if !SIntYear(pp) then (Nothing, Nothing)
  else match SPick(SRowsOf(pp), SGet(pp, U("reporting_year")).v.r)
    case Just(r) => (Just(r.0), Just(r.1))
    case Nothing => (Nothing, Nothing)
}
function SFactor(pp: Opt): Maybe<real> { if SDeclared(pp) then Just(SGet(pp, U("output_floor_factor")).v.r) else SSched(pp).0 }
predicate SBind(pp: Opt) { SIrb(pp) && SFactor(pp).Just? && SLt(STot(pp, 1), XMul(STot(pp, 2), Fin(SFactor(pp).x))) }
function SEff(pp: Opt): Num { if SBind(pp) then XMul(STot(pp, 2), Fin(SFactor(pp).x)) else STot(pp, 1) }
function SRaw(pp: Opt): Num {
  if SLt(Fin(0.0), SEff(pp)) then XMul(XDiv(XMul(STot(pp, 0), SC(pp)), SEff(pp)), Fin(100.0)) else XMul(SC(pp), Fin(100.0))
}

// ---- lemmas ----
lemma FindL(o: seq<(seq<int>, J)>, key: seq<int>, i: nat) requires i <= |o| ensures SFind(o, key, i) == Find(o[i..], key) decreases |o| - i {
  if i < |o| { FindL(o, key, i + 1); assert o[i..][1..] == o[i + 1..]; }
}
lemma LtL() ensures forall a: Num, b: Num :: SLt(a, b) == XLt(a, b) { }
lemma ReadL(pp: Opt)
  ensures forall key :: SGet(pp, key) == Get(PP(pp), key)
  ensures SE(pp) == Ead(PP(pp)) && SC(pp) == Cet1(PP(pp)) && (SIrb(pp) <==> Irb(PP(pp)))
  ensures forall i :: 0 <= i < 6 ==> SW(pp, i) == Weight(PP(pp), i)
  ensures forall a: Num, b: Num :: SLt(a, b) == XLt(a, b)
  ensures forall a: Num :: SMax0(a) == XMax0(a)
{
  LtL();
  forall key ensures SGet(pp, key) == Get(PP(pp), key) { if pp.Some? && pp.v.JObj? { FindL(pp.v.o, key, 0); assert pp.v.o[0..] == pp.v.o; } }
  var p := PP(pp); var k := PresetIx(p);
  assert SGet(pp, U("preset")) == Get(p, U("preset"));
  assert SPre(pp) == (k as int) - 1;
  assert SGet(pp, U("ead_bn")) == Get(p, U("ead_bn")) && SGet(pp, U("cet1_ratio")) == Get(p, U("cet1_ratio")) && SGet(pp, U("approach")) == Get(p, U("approach")) && SGet(pp, U("mix")) == Get(p, U("mix"));
  forall i | 0 <= i < 6 ensures SW(pp, i) == Weight(p, i) {
    IdIx(i);
    var m := Get(p, U("mix"));
    if !Nullish(m) && m.v.JObj? { FindL(m.v.o, Id(i), 0); assert m.v.o[0..] == m.v.o; }
  }
}

lemma PowEq(d: nat) ensures Pow10R(d) == SPow(d) && SPow(d) >= 1.0 { if d > 0 { PowEq(d - 1); } }
lemma FloorHalf(y: real) ensures (y + 0.5).Floor == (if y - y.Floor as real >= 0.5 then y.Floor + 1 else y.Floor) {
  var k := y.Floor;
  if y - k as real >= 0.5 { assert (k + 1) as real <= y + 0.5 < (k + 2) as real; } else { assert k as real <= y + 0.5 < (k + 1) as real; }
}
lemma NegFloorHalf(y: real) ensures -((-y + 0.5).Floor) == (if y - y.Floor as real > 0.5 then y.Floor + 1 else y.Floor) {
  var k := y.Floor; var f := y - k as real;
  if f > 0.5 { assert (-k - 1) as real <= -y + 0.5 < (-k) as real; }
  else if f == 0.0 { assert (-k) as real <= -y + 0.5 < (-k + 1) as real; }
  else { assert (-k) as real <= -y + 0.5 < (-k + 1) as real; }
}
lemma HalfStep(x: real, P: real) requires P >= 1.0 ensures (if x < 0.0 then -Half(-x, P) else Half(x, P)) as real / P == SStep(x, P) {
  var y := x * P;
  if x >= 0.0 { FloorHalf(y); } else { assert (-x) * P == -y; NegFloorHalf(y); }
}
lemma FixIsSR(a: Num, d: nat) ensures Fix(a, d) == SR(a, d) {
  PowEq(d);
  match a { case Fin(x) => HalfStep(x, SPow(d)); case _ => }
}
lemma PickNone(rows: seq<(int, real, seq<int>)>, y: real) requires forall i :: 0 <= i < |rows| ==> y < rows[i].0 as real ensures SPick(rows, y) == Nothing decreases |rows| { if |rows| > 0 { PickNone(rows[1..], y); } }
lemma PickL(rows: seq<(int, real, seq<int>)>, y: real, j: nat)
  requires j < |rows| && rows[j].0 as real <= y && (forall i :: j < i < |rows| ==> y < rows[i].0 as real)
  ensures SPick(rows, y) == Just((rows[j].1, rows[j].2)) decreases |rows|
{ if j > 0 { PickL(rows[1..], y, j - 1); } else { PickNone(rows[1..], y); } }
lemma IdIx(i: nat) requires i < 6 ensures SIx(Id(i)) == i && SIDS[i] == Id(i) && SLABELS[i] == Label(i) && SCUR[i] == CurSa(i) && SB31[i] == B31Sa(i) && SIRB[i] == IrbRw(i) {
  reveal SIx();
  if i == 0 { } else if i == 1 { assert SIDS[0] != Id(1) by { assert SIDS[0][0] != Id(1)[0]; } }
  else if i == 2 { assert SIDS[0][0] != Id(2)[0]; assert SIDS[1][0] != Id(2)[0]; }
  else if i == 3 { assert SIDS[0][0] != Id(3)[0]; assert SIDS[1][0] != Id(3)[0]; assert SIDS[2][0] != Id(3)[0]; }
  else if i == 4 { assert SIDS[0][0] != Id(4)[0]; assert SIDS[1][1] != Id(4)[1]; assert SIDS[2][0] != Id(4)[0]; assert SIDS[3][0] != Id(4)[0]; }
  else { assert SIDS[0][0] != Id(5)[0]; assert SIDS[1][0] != Id(5)[0]; assert SIDS[2][0] != Id(5)[0]; assert SIDS[3][0] != Id(5)[0]; assert SIDS[4][0] != Id(5)[0]; }
}
lemma RowsL(pp: Opt, i: nat)
  requires i <= 6
  ensures forall k :: 0 <= k < |Rows(PP(pp), i)| ==> var j := SIx(Rows(PP(pp), i)[k].id); i <= j < 6 && Weight(PP(pp), j).Just? && Rows(PP(pp), i)[k] == MkRow(PP(pp), j, Weight(PP(pp), j).x)
  ensures forall k :: 0 < k < |Rows(PP(pp), i)| ==> SIx(Rows(PP(pp), i)[k - 1].id) < SIx(Rows(PP(pp), i)[k].id)
  ensures forall j :: i <= j < 6 && Weight(PP(pp), j).Just? ==> exists k :: 0 <= k < |Rows(PP(pp), i)| && SIx(Rows(PP(pp), i)[k].id) == j
  decreases 6 - i
{
  if i < 6 {
    RowsL(pp, i + 1); IdIx(i);
    var p := PP(pp); var rest := Rows(p, i + 1);
    if Weight(p, i).Nothing? { assert Rows(p, i) == rest; }
    else {
      var w := Weight(p, i).x; var r := MkRow(p, i, w); var all := Rows(p, i);
      assert all == [r] + rest;
      assert SIx(r.id) == i;
      forall k | 0 <= k < |all| ensures var j := SIx(all[k].id); i <= j < 6 && Weight(PP(pp), j).Just? && all[k] == MkRow(p, j, Weight(PP(pp), j).x) {
        if k > 0 { assert all[k] == rest[k - 1]; }
      }
      forall k | 0 < k < |all| ensures SIx(all[k - 1].id) < SIx(all[k].id) {
        assert all[k] == rest[k - 1];
        if k > 1 { assert all[k - 1] == rest[k - 2]; }
      }
      forall j | i <= j < 6 && Weight(PP(pp), j).Just? ensures exists k :: 0 <= k < |all| && SIx(all[k].id) == j {
        if j == i { assert SIx(all[0].id) == j; }
        else { var k :| 0 <= k < |rest| && SIx(rest[k].id) == j; assert all[k + 1] == rest[k]; }
      }
    }
  }
}
lemma RowVals(pp: Opt, j: nat, w: Num)
  requires j < 6 && SW(pp, j) == Just(w)
  ensures MkRow(PP(pp), j, w).lbl == SLABELS[j]
  ensures MkRow(PP(pp), j, w).ead == SR(SEc(pp, j), 3)
  ensures MkRow(PP(pp), j, w).cur == SR(SCur(pp, j), 3)
  ensures MkRow(PP(pp), j, w).b31 == SR(SFin(pp, j), 3)
  ensures MkRow(PP(pp), j, w).delta == SR(XSub(SFin(pp, j), SCur(pp, j)), 3)
  ensures MkRow(PP(pp), j, w).pct == (if XLt(Fin(0.0), SCur(pp, j)) then SR(XMul(XSub(XDiv(SFin(pp, j), SCur(pp, j)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0))
{
  ReadL(pp);
  IdIx(j); var p := PP(pp); reveal MkRow();
  assert CurC(p, j, w) == SCur(pp, j) && FinalC(p, j, w) == SFin(pp, j);
  FixIsSR(EadC(p, j, w), 3); FixIsSR(CurC(p, j, w), 3); FixIsSR(FinalC(p, j, w), 3); FixIsSR(XSub(FinalC(p, j, w), CurC(p, j, w)), 3);
  FixIsSR(XMul(XSub(XDiv(FinalC(p, j, w), CurC(p, j, w)), Fin(1.0)), Fin(100.0)), 2);
}
lemma LoopL(pp: Opt, i: nat, t: Tot)
  requires i <= 6 && t == Tot(SSum(pp, i, 0), SSum(pp, i, 1), SSum(pp, i, 2))
  ensures Loop(PP(pp), i, t) == Tot(STot(pp, 0), STot(pp, 1), STot(pp, 2))
  decreases 6 - i
{
  ReadL(pp);
  if i < 6 {
    IdIx(i); var p := PP(pp);
    match Weight(p, i) {
      case Nothing => LoopL(pp, i + 1, t);
      case Just(w) =>
        assert CurC(p, i, w) == STerm(pp, i, 0) && FinalC(p, i, w) == STerm(pp, i, 1) && SaC(p, i, w) == STerm(pp, i, 2);
        LoopL(pp, i + 1, Tot(XAdd(t.cur, CurC(p, i, w)), XAdd(t.u, FinalC(p, i, w)), XAdd(t.s, SaC(p, i, w))));
    }
  }
}
lemma NameKinds(pp: Opt)
  ensures SchedIx(PP(pp)) == 0 ==> SRowsOf(pp) == [] && !SProtoJur(pp)
  ensures SchedIx(PP(pp)) == 4 <==> SProtoJur(pp)
  ensures 1 <= SchedIx(PP(pp)) <= 3 ==> !SProtoJur(pp)
{
  ReadL(pp);
  var n := NameOf(Get(PP(pp), U("output_floor_jurisdiction")));
  if n.Just? && n.x in PROTO {
    assert n != Just(U("eu_crr3")) && n != Just(U("bcbs")) && n != Just(U("uk_pra")) by {
      forall q | q in PROTO ensures q != U("eu_crr3") && q != U("bcbs") && q != U("uk_pra") { assert q[0] != U("eu_crr3")[0] || q[1] != U("eu_crr3")[1]; assert q[0] != U("bcbs")[0] || q[1] != U("bcbs")[1]; assert q[0] != U("uk_pra")[0] || q[1] != U("uk_pra")[1]; }
    }
  }
}
lemma SchedL(pp: Opt)
  requires !SDeclared(pp) && SIntYear(pp) && 1 <= SchedIx(PP(pp)) <= 3
  ensures var p := PP(pp); var k := SchedIx(p);
    (if Year(p) >= First(k) then Just((SchedX(k, Year(p)), SchedSrc(k, Year(p)))) else Nothing) == SPick(SRowsOf(pp), SGet(pp, U("reporting_year")).v.r)
{
  ReadL(pp);
  var p := PP(pp); var k := SchedIx(p); var y := Year(p); var r := SGet(pp, U("reporting_year")).v.r;
  assert y as real == r;
  var rows := SRowsOf(pp);
  var f := First(k); var n := |rows|;
  assert n == (if k == 3 then 4 else 6);
  assert forall i :: 0 <= i < n ==> rows[i].0 == f + i;
  if y < f { PickNone(rows, r); }
  else {
    var j := if y - f >= n - 1 then n - 1 else y - f;
    PickL(rows, r, j);
  }
}
lemma FactorL(pp: Opt)
  ensures Factor(PP(pp)).FThrow? <==> !SDeclared(pp) && SProtoJur(pp) && SIntYear(pp)
  ensures Factor(PP(pp)).FVal? <==> SFactor(pp).Just?
  ensures Factor(PP(pp)).FVal? ==> Factor(PP(pp)).x == SFactor(pp).x
  ensures SDeclared(pp) ==> Factor(PP(pp)) == FVal(SGet(pp, U("output_floor_factor")).v.r, U("caller_declared"))
  ensures !SDeclared(pp) && !Factor(PP(pp)).FThrow? ==> (if Factor(PP(pp)).FVal? then Just(Factor(PP(pp)).x) else Nothing, if Factor(PP(pp)).FVal? then Just(Factor(PP(pp)).src) else Nothing) == SSched(pp)
{
  ReadL(pp);
  NameKinds(pp);
  var p := PP(pp);
  if !SDeclared(pp) && SIntYear(pp) && 1 <= SchedIx(p) <= 3 { SchedL(pp); }
}

lemma PropsA(pp: Opt)
  ensures var o := Compute(pp); o.Rejected? <==> pp.None? || pp.v.JNull? || (!SDeclared(pp) && SProtoJur(pp) && SIntYear(pp))
{
  reveal Compute(); ReadL(pp); FactorL(pp);
}

lemma PropsB(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 < k < |o.rows| ==> SIx(o.rows[k - 1].id) < SIx(o.rows[k].id)
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 <= k < |o.rows| ==> SIx(o.rows[k].id) < 6 && SW(pp, SIx(o.rows[k].id)).Just? && o.rows[k].lbl == SLABELS[SIx(o.rows[k].id)]
  ensures var o := Compute(pp); o.Ok? ==> forall i :: 0 <= i < 6 && SW(pp, i).Just? ==> exists k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) == i
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].ead == SR(SEc(pp, SIx(o.rows[k].id)), 3)
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].cur == SR(SCur(pp, SIx(o.rows[k].id)), 3)
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].b31 == SR(SFin(pp, SIx(o.rows[k].id)), 3)
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].delta == SR(XSub(SFin(pp, SIx(o.rows[k].id)), SCur(pp, SIx(o.rows[k].id))), 3)
  ensures var o := Compute(pp); o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> var j := SIx(o.rows[k].id); o.rows[k].pct == (if SLt(Fin(0.0), SCur(pp, j)) then SR(XMul(XSub(XDiv(SFin(pp, j), SCur(pp, j)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0))
{
  reveal Compute(); ReadL(pp);
  var p := PP(pp);
  FactorL(pp); RowsL(pp, 0);
  var o := Compute(pp);
  if o.Ok? {
    assert o.rows == Rows(p, 0);
    forall k | 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ensures var j := SIx(o.rows[k].id); o.rows[k].lbl == SLABELS[j] && o.rows[k].ead == SR(SEc(pp, j), 3) && o.rows[k].cur == SR(SCur(pp, j), 3) && o.rows[k].b31 == SR(SFin(pp, j), 3) && o.rows[k].delta == SR(XSub(SFin(pp, j), SCur(pp, j)), 3) && o.rows[k].pct == (if SLt(Fin(0.0), SCur(pp, j)) then SR(XMul(XSub(XDiv(SFin(pp, j), SCur(pp, j)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0)) {
      var j := SIx(o.rows[k].id); RowVals(pp, j, SW(pp, j).x);
    }
  }
}

lemma PropsC(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.current == SR(STot(pp, 0), 3)
  ensures var o := Compute(pp); o.Ok? ==> o.unfloored == SR(STot(pp, 1), 3)
  ensures var o := Compute(pp); o.Ok? ==> o.standardised == SR(STot(pp, 2), 3)
{
  reveal Compute(); ReadL(pp);
  var p := PP(pp);
  FactorL(pp); LoopL(pp, 0, Tot(Fin(0.0), Fin(0.0), Fin(0.0)));
  var t := Loop(p, 0, Tot(Fin(0.0), Fin(0.0), Fin(0.0)));
  FixIsSR(t.cur, 3); FixIsSR(t.s, 3); FixIsSR(t.u, 3);
}

lemma PropsD(pp: Opt)
  ensures var o := Compute(pp); o.Ok? && SDeclared(pp) ==> o.factor == Just(SGet(pp, U("output_floor_factor")).v.r) && o.source == Just(U("caller_declared"))
  ensures var o := Compute(pp); o.Ok? && !SDeclared(pp) ==> (o.factor, o.source) == SSched(pp)
  ensures var o := Compute(pp); o.Ok? ==> o.floor == (if o.factor.Nothing? then Nothing else Just(SR(XMul(STot(pp, 2), Fin(o.factor.x)), 3)))
  ensures var o := Compute(pp); o.Ok? ==> (o.binding <==> SIrb(pp) && o.factor.Just? && SLt(STot(pp, 1), XMul(STot(pp, 2), Fin(o.factor.x))))
  ensures var o := Compute(pp); o.Ok? ==> (o.binding && o.floor.Just? && o.basel31 == o.floor.x) || (!o.binding && o.basel31 == o.unfloored)
  ensures var o := Compute(pp); o.Ok? ==> o.deltaBn == SR(XSub(SEff(pp), STot(pp, 0)), 3)
  ensures var o := Compute(pp); o.Ok? ==> o.deltaPct == (if SLt(Fin(0.0), STot(pp, 0)) then SR(XMul(XSub(XDiv(SEff(pp), STot(pp, 0)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0))
  ensures var o := Compute(pp); o.Ok? ==> o.verdict == (if SLt(Fin(10.0), o.deltaPct) then U("MATERIAL_IMPACT") else if SLt(Fin(0.0), o.deltaPct) then U("MODERATE_IMPACT") else U("MINIMAL_IMPACT"))
  ensures var o := Compute(pp); o.Ok? ==> o.shortfall == SR(SMax0(XMul(XSub(SEff(pp), STot(pp, 0)), Fin(0.08))), 3)
  ensures var o := Compute(pp); o.Ok? ==> o.cet1Cur == SR(XMul(SC(pp), Fin(100.0)), 2)
  ensures var o := Compute(pp); o.Ok? ==> o.cet1B31 == (if SLt(Fin(0.0), SEff(pp)) then SR(SRaw(pp), 2) else o.cet1Cur)
  ensures var o := Compute(pp); o.Ok? ==> |o.flags| >= 2 && o.flags[0] == (if o.binding then U("OUTPUT_FLOOR_BINDING") else if SIrb(pp) && o.factor.Nothing? then U("OUTPUT_FLOOR_FACTOR_NOT_DECLARED") else U("OUTPUT_FLOOR_NOT_BINDING"))
  ensures var o := Compute(pp); o.Ok? ==> |o.flags| == (if SLt(Fin(20.0), o.deltaPct) then 3 else 2) && (|o.flags| == 3 ==> o.flags[1] == U("SIGNIFICANT_RWA_INCREASE"))
  ensures var o := Compute(pp); o.Ok? ==> |o.flags| >= 2 && o.flags[|o.flags| - 1] == (if SLt(SRaw(pp), Fin(10.5)) then U("CET1_BELOW_MINIMUM_THRESHOLD") else U("CET1_ADEQUATE"))
{
  reveal Compute(); ReadL(pp);
  var p := PP(pp);
  FactorL(pp); LoopL(pp, 0, Tot(Fin(0.0), Fin(0.0), Fin(0.0)));
  var o := Compute(pp);
  if o.Ok? {
    var t := Loop(p, 0, Tot(Fin(0.0), Fin(0.0), Fin(0.0)));
    var f := Factor(p);
    var floorV := if f.FVal? then Just(XMul(t.s, Fin(f.x))) else Nothing;
    var binding := Irb(p) && floorV.Just? && XLt(t.u, floorV.x);
    assert binding == SBind(pp);
    var eff := if binding then floorV.x else t.u;
    assert eff == SEff(pp);
    var raw := if Pos(eff) then XMul(XDiv(XMul(t.cur, Cet1(p)), eff), Fin(100.0)) else XMul(Cet1(p), Fin(100.0));
    assert raw == SRaw(pp);
    FixIsSR(XMul(XSub(XDiv(eff, t.cur), Fin(1.0)), Fin(100.0)), 2);
    FixIsSR(t.cur, 3); FixIsSR(eff, 3); FixIsSR(XSub(eff, t.cur), 3); FixIsSR(t.s, 3); FixIsSR(t.u, 3); FixIsSR(raw, 2);
    FixIsSR(XMax0(XMul(XSub(eff, t.cur), Fin(0.08))), 3); FixIsSR(XMul(Cet1(p), Fin(100.0)), 2);
    if floorV.Just? { FixIsSR(floorV.x, 3); }
  }
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Rejected? <==> pp.None? || pp.v.JNull? || (!SDeclared(pp) && SProtoJur(pp) && SIntYear(pp))
  ensures o.Ok? ==> forall k :: 0 < k < |o.rows| ==> SIx(o.rows[k - 1].id) < SIx(o.rows[k].id)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.rows| ==> SIx(o.rows[k].id) < 6 && SW(pp, SIx(o.rows[k].id)).Just? && o.rows[k].lbl == SLABELS[SIx(o.rows[k].id)]
  ensures o.Ok? ==> forall i :: 0 <= i < 6 && SW(pp, i).Just? ==> exists k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) == i
  ensures o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].ead == SR(SEc(pp, SIx(o.rows[k].id)), 3)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].cur == SR(SCur(pp, SIx(o.rows[k].id)), 3)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].b31 == SR(SFin(pp, SIx(o.rows[k].id)), 3)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].delta == SR(XSub(SFin(pp, SIx(o.rows[k].id)), SCur(pp, SIx(o.rows[k].id))), 3)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> var j := SIx(o.rows[k].id); o.rows[k].pct == (if SLt(Fin(0.0), SCur(pp, j)) then SR(XMul(XSub(XDiv(SFin(pp, j), SCur(pp, j)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0))
  ensures o.Ok? ==> o.current == SR(STot(pp, 0), 3)
  ensures o.Ok? ==> o.unfloored == SR(STot(pp, 1), 3)
  ensures o.Ok? ==> o.standardised == SR(STot(pp, 2), 3)
  ensures o.Ok? && SDeclared(pp) ==> o.factor == Just(SGet(pp, U("output_floor_factor")).v.r) && o.source == Just(U("caller_declared"))
  ensures o.Ok? && !SDeclared(pp) ==> (o.factor, o.source) == SSched(pp)
  ensures o.Ok? ==> o.floor == (if o.factor.Nothing? then Nothing else Just(SR(XMul(STot(pp, 2), Fin(o.factor.x)), 3)))
  ensures o.Ok? ==> (o.binding <==> SIrb(pp) && o.factor.Just? && SLt(STot(pp, 1), XMul(STot(pp, 2), Fin(o.factor.x))))
  ensures o.Ok? ==> (o.binding && o.floor.Just? && o.basel31 == o.floor.x) || (!o.binding && o.basel31 == o.unfloored)
  ensures o.Ok? ==> o.deltaBn == SR(XSub(SEff(pp), STot(pp, 0)), 3)
  ensures o.Ok? ==> o.deltaPct == (if SLt(Fin(0.0), STot(pp, 0)) then SR(XMul(XSub(XDiv(SEff(pp), STot(pp, 0)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0))
  ensures o.Ok? ==> o.verdict == (if SLt(Fin(10.0), o.deltaPct) then U("MATERIAL_IMPACT") else if SLt(Fin(0.0), o.deltaPct) then U("MODERATE_IMPACT") else U("MINIMAL_IMPACT"))
  ensures o.Ok? ==> o.shortfall == SR(SMax0(XMul(XSub(SEff(pp), STot(pp, 0)), Fin(0.08))), 3)
  ensures o.Ok? ==> o.cet1Cur == SR(XMul(SC(pp), Fin(100.0)), 2)
  ensures o.Ok? ==> o.cet1B31 == (if SLt(Fin(0.0), SEff(pp)) then SR(SRaw(pp), 2) else o.cet1Cur)
  ensures o.Ok? ==> |o.flags| >= 2 && o.flags[0] == (if o.binding then U("OUTPUT_FLOOR_BINDING") else if SIrb(pp) && o.factor.Nothing? then U("OUTPUT_FLOOR_FACTOR_NOT_DECLARED") else U("OUTPUT_FLOOR_NOT_BINDING"))
  ensures o.Ok? ==> |o.flags| == (if SLt(Fin(20.0), o.deltaPct) then 3 else 2) && (|o.flags| == 3 ==> o.flags[1] == U("SIGNIFICANT_RWA_INCREASE"))
  ensures o.Ok? ==> |o.flags| >= 2 && o.flags[|o.flags| - 1] == (if SLt(SRaw(pp), Fin(10.5)) then U("CET1_BELOW_MINIMUM_THRESHOLD") else U("CET1_ADEQUATE"))
{
  o := Compute(pp);
  PropsA(pp); PropsB(pp); PropsC(pp); PropsD(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Rejected? <==> pp.None? || pp.v.JNull? || (!SDeclared(pp) && SProtoJur(pp) && SIntYear(pp));
  assert o.Ok? ==> forall k :: 0 < k < |o.rows| ==> SIx(o.rows[k - 1].id) < SIx(o.rows[k].id);
  assert o.Ok? ==> forall k :: 0 <= k < |o.rows| ==> SIx(o.rows[k].id) < 6 && SW(pp, SIx(o.rows[k].id)).Just? && o.rows[k].lbl == SLABELS[SIx(o.rows[k].id)];
  assert o.Ok? ==> forall i :: 0 <= i < 6 && SW(pp, i).Just? ==> exists k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) == i;
  assert o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].ead == SR(SEc(pp, SIx(o.rows[k].id)), 3);
  assert o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].cur == SR(SCur(pp, SIx(o.rows[k].id)), 3);
  assert o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].b31 == SR(SFin(pp, SIx(o.rows[k].id)), 3);
  assert o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> o.rows[k].delta == SR(XSub(SFin(pp, SIx(o.rows[k].id)), SCur(pp, SIx(o.rows[k].id))), 3);
  assert o.Ok? ==> forall k :: 0 <= k < |o.rows| && SIx(o.rows[k].id) < 6 ==> var j := SIx(o.rows[k].id); o.rows[k].pct == (if SLt(Fin(0.0), SCur(pp, j)) then SR(XMul(XSub(XDiv(SFin(pp, j), SCur(pp, j)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0));
  assert o.Ok? ==> o.current == SR(STot(pp, 0), 3);
  assert o.Ok? ==> o.unfloored == SR(STot(pp, 1), 3);
  assert o.Ok? ==> o.standardised == SR(STot(pp, 2), 3);
  assert o.Ok? && SDeclared(pp) ==> o.factor == Just(SGet(pp, U("output_floor_factor")).v.r) && o.source == Just(U("caller_declared"));
  assert o.Ok? && !SDeclared(pp) ==> (o.factor, o.source) == SSched(pp);
  assert o.Ok? ==> o.floor == (if o.factor.Nothing? then Nothing else Just(SR(XMul(STot(pp, 2), Fin(o.factor.x)), 3)));
  assert o.Ok? ==> (o.binding <==> SIrb(pp) && o.factor.Just? && SLt(STot(pp, 1), XMul(STot(pp, 2), Fin(o.factor.x))));
  assert o.Ok? ==> (o.binding && o.floor.Just? && o.basel31 == o.floor.x) || (!o.binding && o.basel31 == o.unfloored);
  assert o.Ok? ==> o.deltaBn == SR(XSub(SEff(pp), STot(pp, 0)), 3);
  assert o.Ok? ==> o.deltaPct == (if SLt(Fin(0.0), STot(pp, 0)) then SR(XMul(XSub(XDiv(SEff(pp), STot(pp, 0)), Fin(1.0)), Fin(100.0)), 2) else Fin(0.0));
  assert o.Ok? ==> o.verdict == (if SLt(Fin(10.0), o.deltaPct) then U("MATERIAL_IMPACT") else if SLt(Fin(0.0), o.deltaPct) then U("MODERATE_IMPACT") else U("MINIMAL_IMPACT"));
  assert o.Ok? ==> o.shortfall == SR(SMax0(XMul(XSub(SEff(pp), STot(pp, 0)), Fin(0.08))), 3);
  assert o.Ok? ==> o.cet1Cur == SR(XMul(SC(pp), Fin(100.0)), 2);
  assert o.Ok? ==> o.cet1B31 == (if SLt(Fin(0.0), SEff(pp)) then SR(SRaw(pp), 2) else o.cet1Cur);
  assert o.Ok? ==> |o.flags| >= 2 && o.flags[0] == (if o.binding then U("OUTPUT_FLOOR_BINDING") else if SIrb(pp) && o.factor.Nothing? then U("OUTPUT_FLOOR_FACTOR_NOT_DECLARED") else U("OUTPUT_FLOOR_NOT_BINDING"));
  assert o.Ok? ==> |o.flags| == (if SLt(Fin(20.0), o.deltaPct) then 3 else 2) && (|o.flags| == 3 ==> o.flags[1] == U("SIGNIFICANT_RWA_INCREASE"));
  assert o.Ok? ==> |o.flags| >= 2 && o.flags[|o.flags| - 1] == (if SLt(SRaw(pp), Fin(10.5)) then U("CET1_BELOW_MINIMUM_THRESHOLD") else U("CET1_ADEQUATE"));
}

// ---- witnesses ----
// Half away from zero at the third place, the 1e21 switch, and half away from zero at a whole number.
lemma WitnessRound()
  ensures SR(Fin(1.0005), 3) == Fin(1.001) && SR(Fin(-1.0005), 3) == Fin(-1.001) && SR(Fin(12.3449), 3) == Fin(12.345)
  ensures SR(Fin(-2.5), 0) == Fin(-3.0) && SR(Fin(2.4), 0) == Fin(2.0) && SR(Fin(1000000000000000000000.25), 3) == Fin(1000000000000000000000.25)
{
  assert SPow(3) == 1000.0; assert SPow(0) == 1.0;
  assert (1.0005 * 1000.0).Floor == 1000; assert (-1.0005 * 1000.0).Floor == -1001; assert (12.3449 * 1000.0).Floor == 12344;
  assert (-2.5 * 1.0).Floor == -3; assert (2.4 * 1.0).Floor == 2;
}
// The defaults: one class, residential mortgage at 100 under the current SA (35) and Basel 3.1 SA (20); no floor.
lemma WitnessDefault()
{
  var pp := Some(JObj([]));
  ReadL(pp);
  assert Get(PP(pp), U("mix")) == None && Get(PP(pp), U("preset")) == None && PresetIx(PP(pp)) == 0;
  assert SW(pp, 0) == Just(Fin(1.0)) && SW(pp, 1) == Nothing && SW(pp, 2) == Nothing && SW(pp, 3) == Nothing && SW(pp, 4) == Nothing && SW(pp, 5) == Nothing;
  assert SE(pp) == Fin(100.0) && !SIrb(pp);
  Ov100();
  assert SEc(pp, 0) == Fin(100.0) && SCur(pp, 0) == Fin(35.0) && SSa(pp, 0) == Fin(20.0);
  assert SSum(pp, 1, 0) == Fin(35.0) && SSum(pp, 1, 2) == Fin(20.0);
  assert STot(pp, 0) == Fin(35.0) && STot(pp, 2) == Fin(20.0);
  assert !SDeclared(pp) && !SIntYear(pp) && SSched(pp) == (Nothing, Nothing);
  PropsA(pp); PropsB(pp); PropsC(pp); PropsD(pp);
  var o := Compute(pp);
  assert o.Ok?;
  assert forall k :: 0 <= k < |o.rows| ==> SIx(o.rows[k].id) == 0;
  assert |o.rows| >= 1;
  if |o.rows| > 1 { assert SIx(o.rows[0].id) < SIx(o.rows[1].id); }
  assert |o.rows| == 1 && o.rows[0].id == U("residential_mortgage");
  assert SPow(3) == 1000.0 && (35.0 * 1000.0).Floor == 35000;
  assert o.current == Fin(35.0) && o.standardised == Fin(20.0) && o.factor == Nothing && o.floor == Nothing && !o.binding;
}
lemma Ov100() ensures Ov(100.0) == Fin(100.0) && Ov(35.0) == Fin(35.0) && Ov(20.0) == Fin(20.0) && Ov(15.0) == Fin(15.0) { reveal Ov(); }
// An inherited member as the jurisdiction with a whole year throws in the kernel; the model refuses it.
lemma WitnessThrow()
{
  var pp := Some(JObj([(U("output_floor_jurisdiction"), JStr(U("toString"))), (U("reporting_year"), JNum(2027.0))]));
  ReadL(pp);
  assert Get(PP(pp), U("output_floor_factor")) == None;
  assert NameOf(Get(PP(pp), U("output_floor_jurisdiction"))) == Just(U("toString")) && U("toString") in PROTO;
  PropsA(pp);
  assert Compute(pp).Rejected?;
}
