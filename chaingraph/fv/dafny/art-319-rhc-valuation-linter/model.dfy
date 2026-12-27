// Model of a valuation linter.
// Text is a sequence of UTF-16 code units.
// Number inputs carry the decimal JavaScript prints for them, as an exact fraction.
// fl is the computer's rounding: it maps a real number to the nearest double value (ties to even).
// fl is supplied by the driver and taken as given. Every arithmetic step applies fl.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>) | ONaN | OInf | ONegInf

function U(t: string): str decreases |t| ensures |U(t)| == |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): Opt decreases |ks| { if |ks| == 0 then None else if ks[0] == k then Some(if |vs| > 0 then vs[0] else JUndef) else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k) }
function PropOpt(v: J, k: str): Opt { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => None }
function Prop(v: J, k: str): J { match PropOpt(v, k) case Some(x) => x case None => JUndef }

function DecPos(n: int): str requires n >= 0 decreases n { if n < 10 then [48 + n] else DecPos(n / 10) + [48 + (n % 10)] }
function DecInt(n: int): str { if n < 0 then U("-") + DecPos(-n) else DecPos(n) }
function DigVal(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function AllDig(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else DigVal(s[i]) >= 0 && AllDig(s, i + 1) }
function StripZeros(s: str, i: int): str requires 0 <= i decreases |s| - i {
  if i >= |s| then [48] else if s[i] == 48 then StripZeros(s, i + 1) else s[i..]
}
function LeU64(s: str): bool {
  if !AllDig(s, 0) || |s| == 0 then false else
  var t := StripZeros(s, 0);
  |t| < 20 || (|t| == 20 && !ExistsLess(U("18446744073709551615"), t, 0))
}
function ExistsLess(a: str, b: str, i: int): bool requires 0 <= i && |a| == |b| decreases |a| - i {
  if i >= |a| then false else if a[i] < b[i] then true else if a[i] > b[i] then false else ExistsLess(a, b, i + 1)
}

// ---- doubles with special values ----
// Values are exact real numbers that are double values, or an infinity tag, or a not-a-number tag.
const OV_INT: int := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792
function AbsR(r: real): real { if r < 0.0 then -r else r }
// A finite real rounded to a double; values at or past the overflow limit become an infinity.
function RndP(r: real, fl: real -> real): Val {
  if AbsR(r) >= (OV_INT as real) then (if r < 0.0 then VNInf else VPInf) else VFin(fl(r))
}
datatype Val = VFin(r: real) | VPInf | VNInf | VNaN
function Mul(a: Val, b: Val, fl: real -> real): Val {
  match a
  case VNaN => VNaN
  case VPInf => (match b case VNaN => VNaN case VFin(r) => if r == 0.0 then VNaN else if r < 0.0 then VNInf else VPInf case VPInf => VPInf case VNInf => VNInf)
  case VNInf => (match b case VNaN => VNaN case VFin(r) => if r == 0.0 then VNaN else if r < 0.0 then VPInf else VNInf case VPInf => VNInf case VNInf => VPInf)
  case VFin(r) => (match b case VNaN => VNaN case VFin(q) => RndP(r * q, fl) case VPInf => if r == 0.0 then VNaN else if r < 0.0 then VNInf else VPInf case VNInf => if r == 0.0 then VNaN else if r < 0.0 then VPInf else VNInf)
}
function Div(a: Val, b: Val, fl: real -> real): Val {
  match a
  case VNaN => VNaN
  case VPInf => (match b case VNaN => VNaN case VFin(r) => if r < 0.0 then VNInf else VPInf case VPInf => VNaN case VNInf => VNaN)
  case VNInf => (match b case VNaN => VNaN case VFin(r) => if r < 0.0 then VPInf else VNInf case VPInf => VNaN case VNInf => VNaN)
  case VFin(r) => (match b case VNaN => VNaN case VFin(q) => if q == 0.0 then (if r == 0.0 then VNaN else if r < 0.0 then VNInf else VPInf) else RndP(r / q, fl) case VPInf => VFin(0.0) case VNInf => VFin(0.0))
}
function SubV(a: Val, b: Val, fl: real -> real): Val {
  match a
  case VNaN => VNaN
  case VPInf => (match b case VNaN => VNaN case VPInf => VNaN case VNInf => VPInf case _ => VPInf)
  case VNInf => (match b case VNaN => VNaN case VNInf => VNaN case VPInf => VNInf case _ => VNInf)
  case VFin(r) => (match b case VNaN => VNaN case VPInf => VNInf case VNInf => VPInf case VFin(q) => RndP(r - q, fl))
}
function AbsV(a: Val): Val { match a case VNaN => VNaN case VPInf => VPInf case VNInf => VPInf case VFin(r) => VFin(AbsR(r)) }
function MaxOne(a: Val): Val {
  match a
  case VNaN => VNaN
  case VPInf => VPInf
  case VNInf => VPInf
  case VFin(r) => if AbsR(r) > 1.0 then VFin(AbsR(r)) else VFin(1.0)
}
function VLT(a: Val, b: Val): bool {
  match a
  case VNaN => false
  case VNInf => (match b case VNaN => false case VNInf => false case _ => true)
  case VPInf => false
  case VFin(r) => (match b case VNaN => false case VNInf => false case VPInf => true case VFin(q) => r < q)
}

datatype PF = PFBad | PFNan | PFInf(neg: bool) | PFNum(r: real)
function LowerCh(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function EqCIS(s: str, t: string, i: int): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then true else i < |t| && LowerCh(s[i]) == LowerCh(t[i] as int) && EqCIS(s, t, i + 1)
}
function LitCI(s: str, t: string): bool { |s| == |t| && EqCIS(s, t, 0) }
function Nat10(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else DigVal(s[i]) * Pow10(|s| - 1 - i) + Nat10(s, i + 1) }
function Pow10(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10(n - 1) }
function Pow10E(n: int): real decreases n ensures Pow10E(n) > 0.0 { if n <= 0 then 1.0 else 10.0 * Pow10E(n - 1) }
function Pow10Real(e: int): real { if e >= 0 then Pow10E(e) else 1.0 / Pow10E(-e) }
function FirstNZ(s: str, i: int): int requires 0 <= i <= |s| ensures i <= FirstNZ(s, i) <= |s| decreases |s| - i {
  if i >= |s| then i
  else if s[i] == 48 then
    var r := FirstNZ(s, i + 1);
    assert i < r;
    r
  else i
}
function IntOf(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else DigVal(s[i]) * Pow10(|s| - 1 - i) + IntOf(s, i + 1) }

// Number(string): the decimal value rounded once to a double.
function F64(s: str, fl: real -> real): PF {
  if |s| == 0 then PFBad
  else
    var neg := s[0] == 45;
    var body := if s[0] == 45 || s[0] == 43 then s[1..] else s;
    if |body| == 0 then PFBad
    else if LitCI(body, "inf") || LitCI(body, "infinity") then PFInf(neg)
    else if LitCI(body, "nan") then PFNan
    else MatchDec(body, neg, fl)
}
function MatchDec(body: str, neg: bool, fl: real -> real): PF {
  var ePos := FindE(body, 0);
  var mant := if ePos >= 0 then body[..ePos] else body;
  var ex := if ePos >= 0 then body[ePos + 1..] else [];
  var dot := FindDot(mant, 0);
  var whole := if dot >= 0 then mant[..dot] else mant;
  var frac := if dot >= 0 then mant[dot + 1..] else [];
  if (|whole| == 0 && |frac| == 0) || (|whole| > 0 && !AllDig(whole, 0)) || (|frac| > 0 && !AllDig(frac, 0)) then PFBad
  else if ePos >= 0 && (|ex| == 0) then PFBad
  else
    var exNeg := |ex| > 0 && ex[0] == 45;
    var exBody := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
    if ePos >= 0 && (|exBody| == 0 || !AllDig(exBody, 0)) then PFBad
    else
      var ds := whole + frac;
      var k := FirstNZ(ds, 0);
      if k >= |ds| then PFNum(0.0)
      else
        var nd := |ds| - k;
        var e2 := (if exNeg then -Nat10(exBody, 0) else Nat10(exBody, 0)) - |frac| as int;
        var ord := e2 + nd;
        if ord >= 310 then PFInf(neg)
        else if ord <= -324 then PFNum(0.0)
        else
          var ip := IntOf(ds, k);
          var v := (ip as real) * Pow10Real(e2);
          if v >= (OV_INT as real) then PFInf(neg)
          else
            var w := fl(v);
            PFNum(if neg then -w else w)
}
function FindE(s: str, i: int): int requires 0 <= i ensures FindE(s, i) == -1 || (i <= FindE(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 101 || s[i] == 69 then i else FindE(s, i + 1) }
function FindDot(s: str, i: int): int requires 0 <= i ensures FindDot(s, i) == -1 || (i <= FindDot(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 46 then i else FindDot(s, i + 1) }

// pow(10, n) in double arithmetic: square-and-multiply over the binary digits of n.
function P10Strip(base: real, exp: int, fl: real -> real): (real, int) requires exp >= 1 ensures (P10Strip(base, exp, fl)).1 >= 1 decreases exp {
  if exp % 2 == 1 then (base, exp) else P10Strip(fl(base * base), exp / 2, fl)
}
function P10Loop(base: real, exp: int, acc: real, fl: real -> real): real requires exp >= 1 decreases exp {
  if exp <= 1 then acc
  else
    var e2 := exp / 2;
    var b2 := fl(base * base);
    var a2 := if e2 % 2 == 1 then fl(acc * b2) else acc;
    P10Loop(b2, e2, a2, fl)
}
function Pow10D(n: int, fl: real -> real): real decreases n {
  if n <= 0 then 1.0 else
  var p := P10Strip(10.0, n, fl);
  var b := p.0;
  var e := p.1;
  if e == 1 then b else P10Loop(b, e, b, fl)
}

function Fin(r: real, fl: real -> real): real { fl(r) }
function IsIntD(v: J, fl: real -> real): bool { match v case JNum(r, _) => var x := fl(r); x == x.Floor as real case _ => false }
function RIntD(v: J, fl: real -> real): real { match v case JNum(r, _) => fl(r) case _ => 0.0 }

datatype MV = MVNum(v: Val) | MVBad
// A multiplier is a JSON number or a decimal string.
function ToMult(v: J, fl: real -> real): MV {
  match v
  case JNum(r, _) => MVNum(VFin(fl(r)))
  case JPosInf => MVNum(VPInf)
  case JNegInf => MVNum(VNInf)
  case JNaN => MVBad
  case JStr(s) => (match F64(s, fl) case PFBad => MVBad case PFNan => MVBad case PFInf(neg) => MVNum(if neg then VNInf else VPInf) case PFNum(r) => MVNum(VFin(r)))
  case _ => MVBad
}
function LowerStr(s: str): str { seq(|s|, i requires 0 <= i < |s| => LowerCh(s[i])) }
function ContainsAt(s: str, t: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i + |t| > |s| then false else if s[i..i + |t|] == t then true else ContainsAt(s, t, i + 1)
}
function Contains(s: str, t: str): bool { ContainsAt(s, t, 0) }
function StrOf(v: J): str decreases v {
  match v
  case JUndef => []
  case JNull => []
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => JoinElems(a, 0)
  case JObj(_, _) => U("[object Object]")
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
}
function JoinElems(a: seq<J>, i: int): str requires 0 <= i decreases a, |a| - i {
  if i >= |a| then [] else (if i > 0 then U(",") else []) + StrOf(a[i]) + JoinElems(a, i + 1)
}

function Obj(kv: seq<(string, O)>): O { OObj(seq(|kv|, i requires 0 <= i < |kv| => (U(kv[i].0), kv[i].1))) }
function B(b: bool): O { OBool(b) }
function S(s: string): O { OStr(U(s)) }

// ---- non-scaled valuation ----
function FourFinite(pp: J): bool {
  (match Prop(pp, U("raw_balance")) case JNum(_, _) =>
    (match Prop(pp, U("chainlink_price_usd")) case JNum(_, _) =>
      (match Prop(pp, U("ui_multiplier")) case JNum(_, _) => Prop(pp, U("computed_usd_value_under_test")).JNum? case _ => false) case _ => false) case _ => false)
}
function AppliedTrue(pp: J): bool {
  match Prop(pp, U("applied_multiplier_in_expression")) case JBool(b) => b case _ => false
}
function ValOf(v: J, fl: real -> real): Val { match v case JNum(r, _) => VFin(fl(r)) case _ => VNaN }
function RbV(pp: J, fl: real -> real): Val { ValOf(Prop(pp, U("raw_balance")), fl) }
function PrV(pp: J, fl: real -> real): Val { ValOf(Prop(pp, U("chainlink_price_usd")), fl) }
function MuV(pp: J, fl: real -> real): Val { ValOf(Prop(pp, U("ui_multiplier")), fl) }
function CvV(pp: J, fl: real -> real): Val { ValOf(Prop(pp, U("computed_usd_value_under_test")), fl) }
function PCorrect(pp: J, fl: real -> real): Val { Mul(RbV(pp, fl), PrV(pp, fl), fl) }
function PDouble(pp: J, fl: real -> real): Val { Mul(PCorrect(pp, fl), MuV(pp, fl), fl) }
function PDelta(pp: J, fl: real -> real): Val { SubV(CvV(pp, fl), PCorrect(pp, fl), fl) }
function EpsV(fl: real -> real): Val { VFin(fl(0.000001)) }
function PClose(got: Val, ref: Val, fl: real -> real): bool {
  VLT(AbsV(SubV(got, ref, fl)), Mul(EpsV(fl), MaxOne(ref), fl))
}
function PlainMC(pp: J, fl: real -> real): bool { PClose(CvV(pp, fl), PCorrect(pp, fl), fl) }
function PlainMD(pp: J, fl: real -> real): bool { PClose(CvV(pp, fl), PDouble(pp, fl), fl) }

// ---- scaled-ui lint ----
function CfgOf(pp: J): J {
  match PropOpt(pp, U("scaled_ui"))
  case Some(x) => if x.JObj? || x.JArr? then x else JObj([], [])
  case None => JObj([], [])
}
function ScaledTrigger(pp: J): bool {
  (pp.JObj? || pp.JArr?) && (match PropOpt(pp, U("scaled_ui")) case Some(x) => !x.JUndef? case None => false)
}
function BadList(cfg: J, fl: real -> real): seq<str> {
  (if !Prop(cfg, U("ui_amount")).JStr? then [U("invalid_ui_amount")] else [])
  + (if !(IsIntD(Prop(cfg, U("decimals")), fl) && RIntD(Prop(cfg, U("decimals")), fl) >= 0.0 && RIntD(Prop(cfg, U("decimals")), fl) <= 255.0) then [U("invalid_decimals")] else [])
  + (if ToMult(Prop(cfg, U("multiplier")), fl).MVBad? then [U("invalid_multiplier")] else [])
  + (if ToMult(Prop(cfg, U("new_multiplier")), fl).MVBad? then [U("invalid_new_multiplier")] else [])
  + (if !IsIntD(Prop(cfg, U("new_multiplier_effective_timestamp")), fl) then [U("invalid_effective_timestamp")] else [])
  + (if !IsIntD(Prop(cfg, U("unix_timestamp")), fl) then [U("invalid_unix_timestamp")] else [])
  + (if (match PropOpt(cfg, U("declared_raw_amount")) case Some(x) => !x.JUndef? && !(x.JStr? && LeU64(x.s)) case None => false) then [U("invalid_declared_raw_amount")] else [])
}
function U64Max(): int { 18446744073709551615 }
function NamedStr(pp: J): str {
  var cfg := CfgOf(pp);
  LowerStr(StrOf(Prop(cfg, U("extension"))) + U(" ") + (match PropOpt(cfg, U("interest_bearing_config")) case Some(x) => if x.JUndef? then [] else U("interest") case None => []))
}
function IsRefused(pp: J): bool { Contains(NamedStr(pp), U("interest")) }
function UseNew(pp: J, fl: real -> real): bool {
  var cfg := CfgOf(pp);
  RIntD(Prop(cfg, U("unix_timestamp")), fl) >= RIntD(Prop(cfg, U("new_multiplier_effective_timestamp")), fl)
}
function MIF(b: bool): str { if b then U("new_multiplier") else U("multiplier") }
function CurVal(cfg: J, useNew: bool, fl: real -> real): Val {
  if useNew then (match ToMult(Prop(cfg, U("new_multiplier")), fl) case MVNum(v) => v case MVBad => VNaN)
  else (match ToMult(Prop(cfg, U("multiplier")), fl) case MVNum(v) => v case MVBad => VNaN)
}
function UiF64(cfg: J, fl: real -> real): PF { match Prop(cfg, U("ui_amount")) case JStr(s) => F64(s, fl) case _ => PFBad }
function ParsedVal(cfg: J, fl: real -> real): Val {
  match UiF64(cfg, fl)
  case PFBad => VNaN
  case PFNan => VNaN
  case PFInf(neg) => if neg then VNInf else VPInf
  case PFNum(r) => VFin(r)
}
function AmountOf(pp: J, fl: real -> real): Val {
  var cfg := CfgOf(pp);
  var dec := RIntD(Prop(cfg, U("decimals")), fl);
  var cur := CurVal(cfg, UseNew(pp, fl), fl);
  var p10 := Pow10D(dec.Floor, fl);
  var inner := Div(cur, VFin(p10), fl);
  Div(ParsedVal(cfg, fl), inner, fl)
}
function AmountOut(a: Val): bool {
  match a
  case VFin(r) => r > 18446744073709551616.0 || r < 0.0
  case VPInf => true
  case VNInf => true
  case VNaN => true
}
function OutOfRange(pp: J, fl: real -> real): bool { AmountOut(AmountOf(pp, fl)) }
function SatOf(pp: J, fl: real -> real): bool { match AmountOf(pp, fl) case VFin(r) => r.Floor >= 18446744073709551616 case _ => false }
function TruncOf(pp: J, fl: real -> real): int {
  match AmountOf(pp, fl)
  case VFin(r) => if r.Floor >= 18446744073709551616 then U64Max() else r.Floor
  case _ => 0
}
function FracOf(pp: J, fl: real -> real): real { match AmountOf(pp, fl) case VFin(r) => r - (r.Floor as real) case _ => 0.0 }
function RoundOf(pp: J, fl: real -> real): int {
  var tr := TruncOf(pp, fl);
  if FracOf(pp, fl) >= 0.5 then (if tr == U64Max() then U64Max() else tr + 1) else tr
}
function FindingsOf(pp: J, fl: real -> real): seq<str> {
  var cfg := CfgOf(pp);
  var invS := DecInt(TruncOf(pp, fl));
  (if RoundOf(pp, fl) != TruncOf(pp, fl) then [U("trunc_direction_differs_from_round")] else [])
  + (if SatOf(pp, fl) then [U("saturated_at_u64_max")] else [])
  + (match PropOpt(cfg, U("declared_raw_amount")) case Some(x) => if !x.JUndef? && x.JStr? && x.s != invS then [U("declared_raw_amount_mismatch")] else [] case None => [])
}

datatype SOpt = SNone | SSome(s: str)
datatype Core =
  COutside
| CNonFinite
| CPlain(verdict: str, correct: Val, dbl: Val, cv: Val, delta: Val, disc: SOpt)
| CRefused
| CInvalid(bad: seq<str>)
| CInvBad(mif: str)
| COutOfRange(mif: str)
| COk(mif: str, inv: int, rnd: int, fs: seq<str>)

function PlainCore(pp: J, fl: real -> real): Core {
  if !FourFinite(pp) then CNonFinite else
  var cor := PCorrect(pp, fl);
  var dbl := PDouble(pp, fl);
  var cv := CvV(pp, fl);
  var mc := PlainMC(pp, fl);
  var md := PlainMD(pp, fl);
  var v := if mc then U("CLEAN") else if md || AppliedTrue(pp) then U("DOUBLE_COUNT_DETECTED") else U("MISMATCH_UNEXPLAINED");
  var disc := if mc then SNone else if md || AppliedTrue(pp) then SSome(U("valuation_expression_reapplies_ui_multiplier_already_priced_in_by_chainlink_feed")) else SSome(U("computed_value_matches_neither_correct_nor_double_counted_expression"));
  CPlain(v, cor, dbl, cv, SubV(cv, cor, fl), disc)
}
function ScaledCore(pp: J, fl: real -> real): Core {
  var cfg := CfgOf(pp);
  if IsRefused(pp) then CRefused
  else if |BadList(cfg, fl)| > 0 then CInvalid(BadList(cfg, fl))
  else if UiF64(cfg, fl).PFBad? then CInvBad(MIF(UseNew(pp, fl)))
  else if OutOfRange(pp, fl) then COutOfRange(MIF(UseNew(pp, fl)))
  else COk(MIF(UseNew(pp, fl)), TruncOf(pp, fl), RoundOf(pp, fl), FindingsOf(pp, fl))
}
function Compute(pp: J, fl: real -> real): Core {
  if pp.JNull? || pp.JUndef? then COutside
  else if ScaledTrigger(pp) then ScaledCore(pp, fl)
  else PlainCore(pp, fl)
}

function StrListO(xs: seq<str>): O { OArr(seq(|xs|, i requires 0 <= i < |xs| => OStr(xs[i]))) }
function DiscO(d: SOpt): O { match d case SNone => ONull case SSome(s) => OStr(s) }
function ValO(v: Val): O {
  match v
  case VFin(r) => OReal(r)
  case VPInf => OInf
  case VNInf => ONegInf
  case VNaN => ONaN
}
function ScaledHead(mif: str, reason: string): O {
  Obj([("mode", S("scaled_ui")), ("verdict", S("FINDINGS")), ("multiplier_in_force", OStr(mif)), ("inverse_error", S("InvalidArgument")), ("inverse_reason", OStr(U(reason))), ("inverse_raw_amount", ONull), ("findings", StrListO([U("inverse_rejected")]))])
}
function Render(c: Core): O {
  match c
  case COutside => OStr(U("Outside"))
  case CNonFinite => Obj([("verdict", S("MISMATCH_UNEXPLAINED")), ("reason", S("non_finite_or_missing_input")), ("correct_value", ONull), ("double_counted_value", ONull), ("delta", ONull), ("corrected_expression", S("raw_balance * chainlink_price_usd"))])
  case CPlain(v, cor, dbl, cv, delta, disc) => Obj([("verdict", OStr(v)), ("correct_value", ValO(cor)), ("double_counted_value", ValO(dbl)), ("computed_usd_value_under_test", ValO(cv)), ("delta", ValO(delta)), ("discrepancy", DiscO(disc)), ("corrected_expression", S("raw_balance * chainlink_price_usd  (do not multiply by uiMultiplier — the feed already reflects it)"))])
  case CRefused => Obj([("mode", S("scaled_ui")), ("verdict", S("REFUSED")), ("refusal_reason", S("interest_bearing_not_supported")), ("findings", StrListO([U("interest_bearing_not_supported")]))])
  case CInvalid(bad) => Obj([("mode", S("scaled_ui")), ("verdict", S("INVALID_INPUT")), ("findings", StrListO(bad))])
  case CInvBad(mif) => ScaledHead(mif, "ui_amount_not_a_float")
  case COutOfRange(mif) => ScaledHead(mif, "amount_out_of_u64_range_or_nan")
  case COk(mif, inv, rnd, fs) => Obj([("mode", S("scaled_ui")), ("verdict", if |fs| == 0 then S("CONSISTENT") else S("FINDINGS")), ("multiplier_in_force", OStr(mif)), ("inverse_raw_amount", OStr(DecInt(inv))), ("round_raw_amount", OStr(DecInt(rnd))), ("findings", StrListO(fs))])
}

// ---- specification ----
method TwinCompute(pp: J, fl: real -> real) returns (c: Core)
  ensures c.COutside? <==> (pp.JNull? || pp.JUndef?)
  ensures c.CPlain? ==> !ScaledTrigger(pp) && FourFinite(pp)
  ensures c.CNonFinite? ==> !ScaledTrigger(pp) && !FourFinite(pp)
  ensures c.CPlain? ==> c.correct == Mul(RbV(pp, fl), PrV(pp, fl), fl) && c.dbl == Mul(c.correct, MuV(pp, fl), fl) && c.cv == CvV(pp, fl) && c.delta == SubV(c.cv, c.correct, fl)
  ensures c.CPlain? ==> c.verdict == (if PlainMC(pp, fl) then U("CLEAN") else if PlainMD(pp, fl) || AppliedTrue(pp) then U("DOUBLE_COUNT_DETECTED") else U("MISMATCH_UNEXPLAINED"))
  ensures c.CPlain? && PlainMC(pp, fl) ==> c.disc.SNone?
  ensures c.CPlain? && !PlainMC(pp, fl) && (PlainMD(pp, fl) || AppliedTrue(pp)) ==> c.disc == SSome(U("valuation_expression_reapplies_ui_multiplier_already_priced_in_by_chainlink_feed"))
  ensures c.CPlain? && !PlainMC(pp, fl) && !(PlainMD(pp, fl) || AppliedTrue(pp)) ==> c.disc == SSome(U("computed_value_matches_neither_correct_nor_double_counted_expression"))
  ensures c.CRefused? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && IsRefused(pp)
  ensures c.CInvalid? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| > 0
  ensures c.CInvalid? ==> c.bad == BadList(CfgOf(pp), fl)
  ensures c.CInvBad? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| == 0 && UiF64(CfgOf(pp), fl).PFBad?
  ensures c.CInvBad? ==> c.mif == MIF(UseNew(pp, fl))
  ensures c.COutOfRange? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| == 0 && !UiF64(CfgOf(pp), fl).PFBad? && OutOfRange(pp, fl)
  ensures c.COutOfRange? ==> c.mif == MIF(UseNew(pp, fl))
  ensures c.COk? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| == 0 && !UiF64(CfgOf(pp), fl).PFBad? && !OutOfRange(pp, fl)
  ensures c.COk? ==> c.mif == MIF(UseNew(pp, fl))
  ensures c.COk? ==> c.inv == TruncOf(pp, fl)
  ensures c.COk? ==> c.rnd == RoundOf(pp, fl)
  ensures c.COk? ==> c.fs == FindingsOf(pp, fl)
{
  c := Compute(pp, fl);
}

method TwinComputeFull(pp: J, fl: real -> real) returns (o: O) {
  var c := TwinCompute(pp, fl);
  o := Render(c);
}

method AssertSpec(pp: J, fl: real -> real) {
  hide *;
  var c := TwinCompute(pp, fl);
  assert c.COutside? <==> (pp.JNull? || pp.JUndef?);
  assert c.CPlain? ==> !ScaledTrigger(pp) && FourFinite(pp);
  assert c.CNonFinite? ==> !ScaledTrigger(pp) && !FourFinite(pp);
  assert c.CPlain? ==> c.correct == Mul(RbV(pp, fl), PrV(pp, fl), fl) && c.dbl == Mul(c.correct, MuV(pp, fl), fl) && c.cv == CvV(pp, fl) && c.delta == SubV(c.cv, c.correct, fl);
  assert c.CPlain? ==> c.verdict == (if PlainMC(pp, fl) then U("CLEAN") else if PlainMD(pp, fl) || AppliedTrue(pp) then U("DOUBLE_COUNT_DETECTED") else U("MISMATCH_UNEXPLAINED"));
  assert c.CPlain? && PlainMC(pp, fl) ==> c.disc.SNone?;
  assert c.CPlain? && !PlainMC(pp, fl) && (PlainMD(pp, fl) || AppliedTrue(pp)) ==> c.disc == SSome(U("valuation_expression_reapplies_ui_multiplier_already_priced_in_by_chainlink_feed"));
  assert c.CPlain? && !PlainMC(pp, fl) && !(PlainMD(pp, fl) || AppliedTrue(pp)) ==> c.disc == SSome(U("computed_value_matches_neither_correct_nor_double_counted_expression"));
  assert c.CRefused? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && IsRefused(pp);
  assert c.CInvalid? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| > 0;
  assert c.CInvalid? ==> c.bad == BadList(CfgOf(pp), fl);
  assert c.CInvBad? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| == 0 && UiF64(CfgOf(pp), fl).PFBad?;
  assert c.CInvBad? ==> c.mif == MIF(UseNew(pp, fl));
  assert c.COutOfRange? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| == 0 && !UiF64(CfgOf(pp), fl).PFBad? && OutOfRange(pp, fl);
  assert c.COutOfRange? ==> c.mif == MIF(UseNew(pp, fl));
  assert c.COk? <==> !(pp.JNull? || pp.JUndef?) && ScaledTrigger(pp) && !IsRefused(pp) && |BadList(CfgOf(pp), fl)| == 0 && !UiF64(CfgOf(pp), fl).PFBad? && !OutOfRange(pp, fl);
  assert c.COk? ==> c.mif == MIF(UseNew(pp, fl));
  assert c.COk? ==> c.inv == TruncOf(pp, fl);
  assert c.COk? ==> c.rnd == RoundOf(pp, fl);
  assert c.COk? ==> c.fs == FindingsOf(pp, fl);
}

// ---- witness lemmas ----
// NoRound is the identity; on the exact small values in these examples it equals the double rounding.
function NoRound(r: real): real { r }
lemma FindAt(ks: seq<str>, vs: seq<J>, k: str, i: nat)
  requires i < |ks| && |ks| == |vs| && ks[i] == k
  requires forall j | 0 <= j < i :: ks[j] != k
  ensures FindK(ks, vs, k) == Some(vs[i])
  decreases i
{
  if i > 0 {
    FindAt(ks[1..], vs[1..], k, i - 1);
  }
}
lemma WitnessPlainClean()
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(2500.0, U("2500")), JBool(false)]), NoRound).CPlain?
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(2500.0, U("2500")), JBool(false)]), NoRound).verdict == U("CLEAN")
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(2500.0, U("2500")), JBool(false)]), NoRound).correct == VFin(2500.0)
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(2500.0, U("2500")), JBool(false)]), NoRound).delta == VFin(0.0)
{
  var p := JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(2500.0, U("2500")), JBool(false)]);
  hide U;
  FindAt(p.ks, p.vs, U("raw_balance"), 0);
  FindAt(p.ks, p.vs, U("chainlink_price_usd"), 1);
  FindAt(p.ks, p.vs, U("ui_multiplier"), 2);
  FindAt(p.ks, p.vs, U("computed_usd_value_under_test"), 3);
  FindAt(p.ks, p.vs, U("applied_multiplier_in_expression"), 4);
  assert FourFinite(p) && !ScaledTrigger(p);
  assert RbV(p, NoRound) == VFin(10.0) && PrV(p, NoRound) == VFin(250.0) && MuV(p, NoRound) == VFin(2.0) && CvV(p, NoRound) == VFin(2500.0);
  assert PCorrect(p, NoRound) == VFin(2500.0);
  assert PDouble(p, NoRound) == VFin(5000.0);
  assert PClose(VFin(2500.0), VFin(2500.0), NoRound);
  assert PlainMC(p, NoRound) && !PlainMD(p, NoRound);
  assert Compute(p, NoRound).CPlain? && Compute(p, NoRound).verdict == U("CLEAN");
  assert Compute(p, NoRound).correct == VFin(2500.0) && Compute(p, NoRound).delta == VFin(0.0);
}
lemma WitnessPlainDouble()
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(5000.0, U("5000")), JBool(true)]), NoRound).CPlain?
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(5000.0, U("5000")), JBool(true)]), NoRound).verdict == U("DOUBLE_COUNT_DETECTED")
  ensures Compute(JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(5000.0, U("5000")), JBool(true)]), NoRound).delta == VFin(2500.0)
{
  var p := JObj([U("raw_balance"), U("chainlink_price_usd"), U("ui_multiplier"), U("computed_usd_value_under_test"), U("applied_multiplier_in_expression")],
      [JNum(10.0, U("10")), JNum(250.0, U("250")), JNum(2.0, U("2")), JNum(5000.0, U("5000")), JBool(true)]);
  hide U;
  FindAt(p.ks, p.vs, U("raw_balance"), 0);
  FindAt(p.ks, p.vs, U("chainlink_price_usd"), 1);
  FindAt(p.ks, p.vs, U("ui_multiplier"), 2);
  FindAt(p.ks, p.vs, U("computed_usd_value_under_test"), 3);
  FindAt(p.ks, p.vs, U("applied_multiplier_in_expression"), 4);
  assert FourFinite(p) && !ScaledTrigger(p);
  assert PCorrect(p, NoRound) == VFin(2500.0);
  assert PDouble(p, NoRound) == VFin(5000.0);
  assert !PClose(VFin(5000.0), VFin(2500.0), NoRound);
  assert PClose(VFin(5000.0), VFin(5000.0), NoRound);
  assert !PlainMC(p, NoRound) && PlainMD(p, NoRound) && AppliedTrue(p);
  assert Compute(p, NoRound).CPlain? && Compute(p, NoRound).verdict == U("DOUBLE_COUNT_DETECTED");
  assert Compute(p, NoRound).delta == VFin(2500.0);
}
