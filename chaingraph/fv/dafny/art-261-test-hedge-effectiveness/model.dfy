// Exact rational model of the ASC 815 / IFRS 9 hedge effectiveness tool.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JNaN | JInf(pos: bool) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MBool = NoBool | ABool(b: bool)
datatype MReal = NoReal | AReal(r: real)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
function Mem(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
const LIMIT: int := 9007199254740992

// ---- String(v).trim() ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function IntStr(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
function NumStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

datatype SR = SOk(t: seq<int>) | SNo
// String(v); SNo where the text would need JavaScript's formatting of a number that is not an integer up to 2^53.
function Str(v: J): SR decreases v, 1 {
  match v
  case JNull => SOk(U("null"))
  case JBool(b) => SOk(if b then U("true") else U("false"))
  case JNum(r) => if r == r.Floor as real && -LIMIT <= r.Floor <= LIMIT then SOk(NumStr(r.Floor)) else SNo
  case JNaN => SOk(U("NaN"))
  case JInf(pos) => SOk(if pos then U("Infinity") else U("-Infinity"))
  case JStr(s) => SOk(s)
  case JArr(a) => Join(a)
  case JObj(_) => SOk(U("[object Object]"))
}
function Join(a: seq<J>): SR decreases a, 0 {
  if |a| == 0 then SOk([])
  else
    var h := if a[0] == JNull then SOk([]) else Str(a[0]);
    var t := Join(a[1..]);
    if h.SNo? || t.SNo? then SNo else SOk(h.t + (if |a| > 1 then U(",") else []) + t.t)
}

// ---- Number(v) ----
datatype NV = NFin(d: real) | NInf | NNaN | NNo
predicate IsDigit(c: int) { 48 <= c <= 57 }
function Digits(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDigit(s[i]) decreases |s| ensures Digits(s) >= 0 { if |s| == 0 then 0 else assert IsDigit(s[|s| - 1]); assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; 10 * Digits(s[..|s| - 1]) + (s[|s| - 1] - 48) }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function HexVal(c: int): int { if IsDigit(c) then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function Radix(s: seq<int>, b: nat): int requires b >= 2 && forall i :: 0 <= i < |s| ==> 0 <= HexVal(s[i]) < b decreases |s| { if |s| == 0 then 0 else b * Radix(s[..|s| - 1], b) + HexVal(s[|s| - 1]) }
function Pow10(n: nat): nat decreases n ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Find(s: seq<int>, c: int): int decreases |s| ensures -1 <= Find(s, c) < |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var k := Find(s[1..], c); if k < 0 then -1 else k + 1 }
function b0(s: seq<int>): seq<int> { s }
function FindE(b: seq<int>): int { var a := Find(b, 101); var c := Find(b, 69); if a < 0 then c else if c < 0 then a else if a < c then a else c }
function AbsR(x: real): real { if x < 0.0 then -x else x }
// The smallest size that Number() rounds to Infinity: 2^1024 - 2^970.
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
// A StringNumericLiteral that is decimal: [+-]? (digits [. digits?] | . digits) ([eE] [+-]? digits)?
function Decimal(s: seq<int>): NV {
  var sign := if |s| > 0 && s[0] == 45 then -1 else 1;
  var b := if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else b0(s);
  var ei := FindE(b);
  var mant := if ei >= 0 then b[..ei] else b;
  var ex := if ei >= 0 then b[ei + 1..] else [];
  var dot := Find(mant, 46);
  var ip := if dot >= 0 then mant[..dot] else mant;
  var fp := if dot >= 0 then mant[dot + 1..] else [];
  var esign := if |ex| > 0 && ex[0] == 45 then -1 else 1;
  var ed := if |ex| > 0 && (ex[0] == 43 || ex[0] == 45) then ex[1..] else ex;
  if b == U("Infinity") then NInf
  else if !(AllDigits(ip) && AllDigits(fp) && |ip| + |fp| > 0 && (ei < 0 || (|ed| > 0 && AllDigits(ed)))) then NNaN
  else
    var m := Digits(ip + fp);
    var e := if ei >= 0 then esign * Digits(ed) else 0;
    var p := e - |fp|;
    if m == 0 then NFin(0.0)
    else if p > 400 then NInf
    else if p < -800 then NNo
    else var r := (sign * m) as real * (if p >= 0 then Pow10(p) as real else 1.0 / Pow10(-p) as real);
      if AbsR(r) >= OVF then NInf else NFin(r)
}
function StrNum(s0: seq<int>): NV {
  var s := Trim(s0);
  if |s| == 0 then NFin(0.0)
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 16 then NFin(Radix(s[2..], 16) as real) else NNaN)
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 8 then NFin(Radix(s[2..], 8) as real) else NNaN)
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 2 then NFin(Radix(s[2..], 2) as real) else NNaN)
  else Decimal(s)
}
function Number(v: J): NV {
  match v
  case JNull => NFin(0.0)
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(r) => NFin(r)
  case JNaN => NNaN
  case JInf(_) => NInf
  case JStr(s) => StrNum(s)
  case JArr(a) => var t := Join(a); if t.SNo? then NNo else StrNum(t.t)
  case JObj(_) => NNaN
}

// ---- isMissing(v) and num(v, fallback) ----
// isMissing: absent, null, a blank text, or Number(v) not finite.
predicate Missing(x: Opt) {
  x.None? || x.v == JNull || (x.v.JStr? && |Trim(x.v.s)| == 0) || Number(x.v).NNaN? || Number(x.v).NInf?
}
// A nonzero text number below the double range, which Number() rounds to 0.
predicate Tiny(x: Opt) { x.Some? && Number(x.v).NNo? }

// _finite(pp[k], fb): fallback when absent or Number() is not finite; else the exact value.
// null reads as 0, a blank text reads as 0 (Number('') is 0), a tiny text number reads as 0.
function F(pp: Opt, k: string, fb: real): real {
  var x := Mem(pp, U(k));
  if x.None? then fb
  else match Number(x.v)
    case NFin(d) => d
    case NNaN => fb
    case NInf => fb
    case NNo => 0.0
}

datatype MOptR = NoR | YesR(r: real)
datatype MOptB = NoB | YesB(b: bool)
datatype Out = Out(
  is_effective: bool, effectiveness_standard: seq<int>, method_applied: seq<int>, observation_count: int,
  cumulative_hedged_change: MOptR, cumulative_hedging_change: MOptR, dollar_offset_ratio: MOptR, dollar_offset_effective: MOptB,
  asc815_80_125_band: seq<int>, ols_beta: MOptR, ols_alpha: MOptR, r_squared: MOptR, regression_effective: MOptB,
  hedge_ratio: real, ifrs9_hedge_ratio_passes: bool, effectiveness_reason: seq<int>, anchor_surface: seq<int>,
  table_version: seq<int>, table_source: seq<int>, regulatory_basis: seq<int>, pii_note: seq<int>, not_legal_advice: seq<int>)

// ---- rounding ----
function RD(x: real): int { (x + 0.5).Floor }
function R4(x: real): real { (RD(x * 10000.0) as real) / 10000.0 }
function R6(x: real): real { (RD(x * 1000000.0) as real) / 1000000.0 }

// ---- inputs ----
function Txt(pp: Opt, k: string, fb: seq<int>): seq<int> { var x := Mem(pp, U(k)); if x.Some? && x.v.JStr? then x.v.s else fb }
function MS(pp: Opt): seq<int> { var t := Txt(pp, "method", U("both")); if t == U("dollar_offset") || t == U("regression") || t == U("both") then t else U("both") }
function ES(pp: Opt): seq<int> { var t := Txt(pp, "effectiveness_standard", U("asc815")); if t == U("asc815") || t == U("ifrs9") then t else U("asc815") }
function HR(pp: Opt): real { F(pp, "hedge_ratio", 1.0) }
function ArrOf(pp: Opt, k: string): seq<J> { var x := Mem(pp, U(k)); if x.Some? && x.v.JArr? then x.v.a else [] }
// _finiteOrNull for one element: Number(v) finite gives the value, else null.
function FOne(j: J): MOptR { match Number(j) case NFin(d) => YesR(d) case _ => NoR }
function FX(js: seq<J>): seq<MOptR> decreases |js| { if |js| == 0 then [] else [FOne(js[0])] + FX(js[1..]) }
// pairs where both sides are numbers, in order, up to the shorter array.
function PP(xs: seq<MOptR>, ys: seq<MOptR>): seq<(real, real)> decreases |xs| + |ys| {
  if |xs| == 0 || |ys| == 0 then []
  else if xs[0].YesR? && ys[0].YesR? then [(xs[0].r, ys[0].r)] + PP(xs[1..], ys[1..])
  else PP(xs[1..], ys[1..])
}
function Pairs(pp: Opt): seq<(real, real)> { PP(FX(ArrOf(pp, "hedged_item_changes")), FX(ArrOf(pp, "hedging_instrument_changes"))) }
function N(pp: Opt): int { |Pairs(pp)| }

// ---- sums over the paired observations ----
function SumX(ps: seq<(real, real)>): real decreases |ps| { if |ps| == 0 then 0.0 else ps[0].0 + SumX(ps[1..]) }
function SumY(ps: seq<(real, real)>): real decreases |ps| { if |ps| == 0 then 0.0 else ps[0].1 + SumY(ps[1..]) }
function SumXY(ps: seq<(real, real)>): real decreases |ps| { if |ps| == 0 then 0.0 else ps[0].0 * ps[0].1 + SumXY(ps[1..]) }
function SumX2(ps: seq<(real, real)>): real decreases |ps| { if |ps| == 0 then 0.0 else ps[0].0 * ps[0].0 + SumX2(ps[1..]) }
function SumY2(ps: seq<(real, real)>): real decreases |ps| { if |ps| == 0 then 0.0 else ps[0].1 * ps[0].1 + SumY2(ps[1..]) }
function SSRes(ps: seq<(real, real)>, a: real, b: real): real decreases |ps| {
  if |ps| == 0 then 0.0 else (var r := ps[0].1 - (a + b * ps[0].0); r * r + SSRes(ps[1..], a, b))
}
function SSTot(ps: seq<(real, real)>, my: real): real decreases |ps| { if |ps| == 0 then 0.0 else (var d := ps[0].1 - my; d * d + SSTot(ps[1..], my)) }

// ---- dollar-offset method ----
function DO(pp: Opt): bool { MS(pp) == U("dollar_offset") || MS(pp) == U("both") }
function HasCum(pp: Opt): bool { DO(pp) && N(pp) >= 1 }
function CH(pp: Opt): MOptR { if HasCum(pp) then YesR(R4(SumX(Pairs(pp)))) else NoR }
function CI(pp: Opt): MOptR { if HasCum(pp) then YesR(R4(SumY(Pairs(pp)))) else NoR }
function CumH(pp: Opt): real { R4(SumX(Pairs(pp))) }
function CumI(pp: Opt): real { R4(SumY(Pairs(pp))) }
function RatioDef(pp: Opt): bool { HasCum(pp) && CumH(pp) != 0.0 }
function RO(pp: Opt): MOptR { if RatioDef(pp) then YesR(R4(CumI(pp) / CumH(pp))) else NoR }
function RatioV(pp: Opt): real { if RatioDef(pp) then R4(CumI(pp) / CumH(pp)) else 0.0 }
function DTrue(pp: Opt): bool { RatioDef(pp) && AbsR(RatioV(pp)) >= 0.80 && AbsR(RatioV(pp)) <= 1.25 }
function DE(pp: Opt): MOptB { if !HasCum(pp) then NoB else if CumH(pp) == 0.0 then YesB(false) else YesB(DTrue(pp)) }

// ---- OLS regression method ----
function CanReg(pp: Opt): bool { (MS(pp) == U("regression") || MS(pp) == U("both")) && N(pp) >= 3 }
function Sx(pp: Opt): real { SumX(Pairs(pp)) }
function Sy(pp: Opt): real { SumY(Pairs(pp)) }
function Sxy(pp: Opt): real { SumXY(Pairs(pp)) }
function Sxx(pp: Opt): real { SumX2(Pairs(pp)) }
function Syy(pp: Opt): real { SumY2(Pairs(pp)) }
function Denom(pp: Opt): real { (N(pp) as real) * Sxx(pp) - Sx(pp) * Sx(pp) }
function RegOk(pp: Opt): bool { CanReg(pp) && Denom(pp) != 0.0 }
function Beta(pp: Opt): real { if RegOk(pp) then R6(((N(pp) as real) * Sxy(pp) - Sx(pp) * Sy(pp)) / Denom(pp)) else 0.0 }
function Alpha(pp: Opt): real { if RegOk(pp) then R6((Sy(pp) - Beta(pp) * Sx(pp)) / (N(pp) as real)) else 0.0 }
function R2V(pp: Opt): real { if RegOk(pp) then (var sr := SSRes(Pairs(pp), Alpha(pp), Beta(pp)); var st := SSTot(Pairs(pp), Sy(pp) / (N(pp) as real)); if st > 0.0 then R4(1.0 - sr / st) else 1.0) else 0.0 }
function BE(pp: Opt): MOptR { if RegOk(pp) then YesR(Beta(pp)) else NoR }
function AL(pp: Opt): MOptR { if RegOk(pp) then YesR(Alpha(pp)) else NoR }
function R2O(pp: Opt): MOptR { if RegOk(pp) then YesR(R2V(pp)) else NoR }
function RTrue(pp: Opt): bool { RegOk(pp) && AbsR(Beta(pp)) >= 0.75 && AbsR(Beta(pp)) <= 1.25 && Beta(pp) < 0.0 && R2V(pp) >= 0.80 }
function RE(pp: Opt): MOptB { if !CanReg(pp) then NoB else if Denom(pp) == 0.0 then NoB else YesB(RTrue(pp)) }

// ---- verdict ----
function IsEff(pp: Opt): bool {
  if MS(pp) == U("dollar_offset") then DTrue(pp)
  else if MS(pp) == U("regression") then RTrue(pp)
  else if N(pp) >= 3 then DTrue(pp) && RTrue(pp)
  else if N(pp) >= 1 then DTrue(pp)
  else false
}
function Reason(pp: Opt): seq<int> {
  if MS(pp) == U("dollar_offset") then
    (if DTrue(pp) then U("Dollar-offset ratio within 80-125% range.") else U("Dollar-offset ratio outside 80-125% range (ASC 815-20-35)."))
  else if MS(pp) == U("regression") then
    (if RTrue(pp) then U("OLS beta approximately -1 and R-squared >= 0.80.") else U("OLS regression test failed: beta deviates from -1 or R-squared < 0.80."))
  else if N(pp) >= 3 then
    (if DTrue(pp) && RTrue(pp) then U("Both dollar-offset (80-125%) and OLS regression (beta approx -1, R-squared >= 0.80) pass.")
     else U("One or both tests failed: ") + (if !DTrue(pp) then U("dollar-offset outside 80-125%. ") else []) + (if !RTrue(pp) then U("OLS regression failed.") else []))
  else if N(pp) >= 1 then
    (if DTrue(pp) then U("Dollar-offset 80-125% passes (insufficient observations for regression).") else U("Dollar-offset outside 80-125% (insufficient observations for regression)."))
  else U("No valid observations provided.")
}
function IfrsOk(pp: Opt): bool { HR(pp) >= 0.95 && HR(pp) <= 1.05 }
const BAND: seq<int> := U("80%-125% (ASC 815-20-35)")
const ANCHOR: seq<int> := U("anchor.ainumbers.co/mcp -- anchor the execution_hash at designation date to create RFC 3161 contemporaneous evidence that the hedge effectiveness test ran at designation, not backfilled (FASB ASC 815 anti-backdating rationale).")
const TVER: seq<int> := U("ASC815-HEDGE-EFFECTIVENESS-V2023")
const TSRC: seq<int> := U("ASC 815-20-35 (hedge accounting, dollar-offset + regression); FASB ASU 2017-12; IFRS 9.6.4.1 (effectiveness requirements); IAS 39 AG105-AG113")
const REG: seq<int> := U("ASC 815-20-35: dollar-offset 80-125% OR regression (beta approx -1, R-squared >= 0.80) for highly effective designation; FASB ASU 2017-12 simplification; IFRS 9.6.4.1: economic relationship + credit risk non-dominant + hedge ratio. ZERO PII: changes arrays and aggregate statistics only.")
const PII: seq<int> := U("ZERO PII: fair-value or cash-flow changes, aggregate statistics only. No counterparty, notional terms, or personal data enters this kernel.")
const NLA: seq<int> := U("Not accounting or legal advice. Hedge effectiveness assessments must be reviewed by qualified accounting professionals and auditors before use in hedge accounting documentation.")

method TwinCompute(pp: Opt) returns (o: Out)
  // is_effective
  ensures o.is_effective == IsEff(pp)
  // effectiveness_standard
  ensures o.effectiveness_standard == ES(pp)
  // method_applied
  ensures o.method_applied == MS(pp)
  // observation_count
  ensures o.observation_count == N(pp)
  // cumulative_hedged_change
  ensures o.cumulative_hedged_change == CH(pp)
  // cumulative_hedging_change
  ensures o.cumulative_hedging_change == CI(pp)
  // dollar_offset_ratio
  ensures o.dollar_offset_ratio == RO(pp)
  // dollar_offset_effective
  ensures o.dollar_offset_effective == DE(pp)
  // asc815_80_125_band
  ensures o.asc815_80_125_band == BAND
  // ols_beta
  ensures o.ols_beta == BE(pp)
  // ols_alpha
  ensures o.ols_alpha == AL(pp)
  // r_squared
  ensures o.r_squared == R2O(pp)
  // regression_effective
  ensures o.regression_effective == RE(pp)
  // hedge_ratio
  ensures o.hedge_ratio == HR(pp)
  // ifrs9_hedge_ratio_passes
  ensures o.ifrs9_hedge_ratio_passes == IfrsOk(pp)
  // effectiveness_reason
  ensures o.effectiveness_reason == Reason(pp)
  // anchor_surface
  ensures o.anchor_surface == ANCHOR
  // table_version
  ensures o.table_version == TVER
  // table_source
  ensures o.table_source == TSRC
  // regulatory_basis
  ensures o.regulatory_basis == REG
  // pii_note
  ensures o.pii_note == PII
  // not_legal_advice
  ensures o.not_legal_advice == NLA
{
  o := Out(IsEff(pp), ES(pp), MS(pp), N(pp), CH(pp), CI(pp), RO(pp), DE(pp), BAND, BE(pp), AL(pp), R2O(pp), RE(pp), HR(pp), IfrsOk(pp), Reason(pp), ANCHOR, TVER, TSRC, REG, PII, NLA);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt) returns (o: Out)
{
  hide *;
  o := TwinCompute(pp);
  assert o.is_effective == IsEff(pp);
  assert o.effectiveness_standard == ES(pp);
  assert o.method_applied == MS(pp);
  assert o.observation_count == N(pp);
  assert o.cumulative_hedged_change == CH(pp);
  assert o.cumulative_hedging_change == CI(pp);
  assert o.dollar_offset_ratio == RO(pp);
  assert o.dollar_offset_effective == DE(pp);
  assert o.asc815_80_125_band == BAND;
  assert o.ols_beta == BE(pp);
  assert o.ols_alpha == AL(pp);
  assert o.r_squared == R2O(pp);
  assert o.regression_effective == RE(pp);
  assert o.hedge_ratio == HR(pp);
  assert o.ifrs9_hedge_ratio_passes == IfrsOk(pp);
  assert o.effectiveness_reason == Reason(pp);
  assert o.anchor_surface == ANCHOR;
  assert o.table_version == TVER;
  assert o.table_source == TSRC;
  assert o.regulatory_basis == REG;
  assert o.pii_note == PII;
  assert o.not_legal_advice == NLA;
}

// ---- Witnesses ----
function MapU(xs: seq<(string, J)>): seq<(seq<int>, J)> decreases |xs| { if |xs| == 0 then [] else [(U(xs[0].0), xs[0].1)] + MapU(xs[1..]) }
function ObjJ(xs: seq<(string, J)>): Opt { Some(JObj(MapU(xs))) }
// 100 and 50 hedged against -100 and -50: two pairs, dollar-offset ratio -1, regression not run (fewer than 3 pairs).
function WTwo(): Opt { ObjJ([("hedged_item_changes", JArr([JNum(100.0), JNum(50.0)])), ("hedging_instrument_changes", JArr([JNum(-100.0), JNum(-50.0)]))]) }

lemma WitnessEffective()
  ensures R4(150.0) == 150.0 && R4(-150.0 / 150.0) == -1.0 && R6(1.0 / 3.0) == 0.333333
  ensures N(WTwo()) == 2 && CH(WTwo()) == YesR(150.0) && CI(WTwo()) == YesR(-150.0)
  ensures RO(WTwo()) == YesR(-1.0) && DE(WTwo()) == YesB(true) && RE(WTwo()) == NoB
  ensures IsEff(WTwo()) && Reason(WTwo()) == U("Dollar-offset 80-125% passes (insufficient observations for regression).")
  ensures MS(WTwo()) == U("both") && ES(WTwo()) == U("asc815") && HR(WTwo()) == 1.0 && IfrsOk(WTwo())
{
}

lemma WitnessBoundaryAndEmpty()
  ensures R4(-0.8) == -0.8 && AbsR(-0.8) >= 0.80 && AbsR(-0.8) <= 1.25 && !(AbsR(-1.26) <= 1.25)
  ensures F(ObjJ([("hedge_ratio", JNull)]), "hedge_ratio", 1.0) == 0.0 && F(ObjJ([]), "hedge_ratio", 1.0) == 1.0
  ensures N(None) == 0 && CH(None) == NoR && CI(None) == NoR && RO(None) == NoR && DE(None) == NoB && RE(None) == NoB
  ensures !IsEff(None) && Reason(None) == U("No valid observations provided.")
  ensures MS(ObjJ([("method", JStr(U("x")))])) == U("both") && MS(ObjJ([("method", JStr(U("regression")))])) == U("regression")
  ensures IfrsOk(ObjJ([("hedge_ratio", JNum(0.94))])) == false && IfrsOk(ObjJ([("hedge_ratio", JNum(0.95))])) == true
{
}
