// Exact real model of the equity exit waterfall: input coercion, the two
// refusals, the waterfall layers, the compliance flags and the notes.

datatype J = JMissing | JNull | JBool(b: bool) | JNum(r: real) | JNaN | JInf(pos: bool) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Val = VF(r: real) | VNaN | VInf(pos: bool)
datatype Layer = Layer(lbl: seq<int>, recipient: seq<int>, amount: Val)
datatype Res =
  RefNf(ptype: J, role: J)
| RefExit(exitV: Val, total: Val, prefFrac: Val, mult: Val, ptype: J, cap: Val, role: J, yourFrac: Val, strike: Val, basis: Val)
| Ok(exitV: Val, total: Val, prefFrac: Val, mult: Val, ptype: J, cap: Val, role: J, yourFrac: Val, strike: Val, basis: Val,
     liqPref: Val, layers: seq<Layer>, prefTotal: Val, commonPool: Val, gross: Val, net: Val, gain: Val, breakEven: Val,
     flags: seq<seq<int>>, notes: seq<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function OrNull(v: J): J { if v.JMissing? then JNull else v }
function SOf(v: J): J { if v.JNull? then JMissing else v }

// ---- exact value arithmetic with the non-finite values of a computer number ----
predicate IsFin(v: Val) { v.VF? }
function VAdd(a: Val, b: Val): Val {
  if a.VNaN? || b.VNaN? then VNaN
  else if a.VF? && b.VF? then VF(a.r + b.r)
  else if a.VInf? && b.VInf? then if a.pos != b.pos then VNaN else a
  else if a.VInf? then a else b
}
function VNegv(a: Val): Val { if a.VNaN? then VNaN else if a.VF? then VF(-a.r) else VInf(!a.pos) }
function VSub(a: Val, b: Val): Val { VAdd(a, VNegv(b)) }
function VMul(a: Val, b: Val): Val {
  if a.VNaN? || b.VNaN? then VNaN
  else if a.VF? && b.VF? then VF(a.r * b.r)
  else if a.VInf? && b.VInf? then VInf(a.pos == b.pos)
  else if a.VInf? && b.VF? then if b.r == 0.0 then VNaN else VInf(if b.r > 0.0 then a.pos else !a.pos)
  else if a.VF? && b.VInf? then if a.r == 0.0 then VNaN else VInf(if a.r > 0.0 then b.pos else !b.pos)
  else VNaN
}
function VDiv(a: Val, b: Val): Val {
  if a.VNaN? || b.VNaN? then VNaN
  else if a.VF? && b.VF? then if b.r == 0.0 then (if a.r == 0.0 then VNaN else VInf(a.r > 0.0)) else VF(a.r / b.r)
  else if a.VInf? && b.VInf? then VNaN
  else if a.VInf? && b.VF? then VInf(if b.r >= 0.0 then a.pos else !a.pos)
  else if a.VF? && b.VInf? then VF(0.0)
  else VNaN
}
function VMin(a: Val, b: Val): Val {
  if a.VNaN? || b.VNaN? then VNaN
  else if a.VF? && b.VF? then if a.r <= b.r then a else b
  else if a.VInf? && b.VInf? then if a.pos && !b.pos then b else a
  else if a.VInf? then if a.pos then b else a
  else (if b.pos then a else b)
}
function VMax(a: Val, b: Val): Val {
  if a.VNaN? || b.VNaN? then VNaN
  else if a.VF? && b.VF? then if a.r >= b.r then a else b
  else if a.VInf? then if a.pos then a else b
  else (if b.pos then b else a)
}
function VGt(a: Val, b: Val): bool {
  if a.VNaN? || b.VNaN? then false
  else if a.VF? && b.VF? then a.r > b.r
  else if a.VInf? && b.VInf? then a.pos && !b.pos
  else if a.VInf? then a.pos
  else !b.pos
}
function VLe(a: Val, b: Val): bool {
  if a.VNaN? || b.VNaN? then false
  else if a.VF? && b.VF? then a.r <= b.r
  else if a.VInf? && b.VInf? then !a.pos || b.pos
  else if a.VInf? then !a.pos
  else b.pos
}
function VJ(v: Val): J { if v.VF? then JNum(v.r) else if v.VNaN? then JNaN else JInf(v.pos) }

// ---- reading and coercing JSON-like inputs ----
function Members(v: J): seq<(seq<int>, J)> { if v.JObj? then v.o else [] }
function Find(o: seq<(seq<int>, J)>, k: seq<int>): J decreases |o| { if |o| == 0 then JMissing else if o[0].0 == k then o[0].1 else Find(o[1..], k) }
function P(pp: J, k: string): J { Find(Members(pp), U(k)) }
predicate WS(c: int) { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 0xA0 || c == 0x1680 || 0x2000 <= c <= 0x200A || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF }
function LTrim(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && WS(s[0]) then LTrim(s[1..]) else s }
function RTrim(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && WS(s[|s| - 1]) then RTrim(s[..|s| - 1]) else s }
function TrimJS(s: seq<int>): seq<int> { RTrim(LTrim(s)) }
predicate IsDg(c: int) { 48 <= c <= 57 }
function DigLen(n: nat): nat decreases n { if n < 10 then 1 else DigLen(n / 10) + 1 }
function Pw10(n: nat): real decreases n { if n == 0 then 1.0 else 10.0 * Pw10(n - 1) }
function Sub(s: seq<int>, a: nat, b: nat): seq<int> { if a >= b || b > |s| then [] else s[a..b] }
function SkipDg(s: seq<int>, i: nat): nat decreases |s| - i
{ if i < |s| && IsDg(s[i]) then SkipDg(s, i + 1) else i }
function DigitVal(c: int, base: int): int { if IsDg(c) then c - 48 else if 65 <= c <= 90 && c - 65 + 10 < base then c - 65 + 10 else if 97 <= c <= 122 && c - 97 + 10 < base then c - 97 + 10 else -1 }
function ParseBase(s: seq<int>, i: nat, base: int, acc: int): int decreases |s| - i
{ if i >= |s| then acc else if DigitVal(s[i], base) < 0 then -1 else ParseBase(s, i + 1, base, acc * base + DigitVal(s[i], base)) }
function DecFrom(neg: bool, M: int, frac: int, exp: int): Val {
  if M <= 0 then VF(0.0)
  else
    var e := exp - frac + DigLen(M as nat) - 1;
    if e >= 310 then VInf(!neg)
    else if e <= -400 then VF(0.0)
    else if exp >= frac then VF((if neg then -1.0 else 1.0) * (M as real) * Pw10((exp - frac) as nat))
    else VF((if neg then -1.0 else 1.0) * (M as real) * Inv(Pw10((frac - exp) as nat)))
}
function ParseExp(s: seq<int>, i: nat): (bool, int, nat) {
  if i >= |s| || !(s[i] == 101 || s[i] == 69) then (true, 0, i)
  else if i + 1 >= |s| then (false, 0, i)
  else
    var neg := s[i + 1] == 45;
    var j: nat := if s[i + 1] == 45 || s[i + 1] == 43 then i + 2 else i + 1;
    if j >= |s| || !IsDg(s[j]) then (false, 0, i)
    else
      var k := SkipDg(s, j);
      var d := ParseBase(Sub(s, j, k), 0, 10, 0);
      (true, if neg then -d else d, k)
}
function ParseDec(t: seq<int>): Val {
  var neg := |t| > 0 && t[0] == 45;
  var i0: nat := if |t| > 0 && (t[0] == 45 || t[0] == 43) then 1 else 0;
  var i1: nat := if i0 < |t| then SkipDg(t, i0) else i0;
  var nInt := i1 - i0;
  var hasDot := i1 < |t| && t[i1] == 46;
  var i2: nat := if hasDot then i1 + 1 else i1;
  var i3: nat := if hasDot then SkipDg(t, i2) else i2;
  var nFrac := i3 - i2;
  if (nInt + nFrac == 0) then VNaN
  else
    var ex := ParseExp(t, i3);
    if !ex.0 || ex.2 != |t| then VNaN
    else
      var M := ParseBase(Sub(t, i0, i1), 0, 10, 0) * (if hasDot then Pw10i(nFrac) else 1) + (if hasDot then ParseBase(Sub(t, i2, i3), 0, 10, 0) else 0);
      DecFrom(neg, M, nFrac, ex.1)
}
function Pw10i(n: int): int decreases n { if n <= 0 then 1 else 10 * Pw10i(n - 1) }
function StrToNum(s: seq<int>): Val {
  var t := TrimJS(s);
  if |t| == 0 then VF(0.0)
  else if t == U("Infinity") || t == U("+Infinity") then VInf(true)
  else if t == U("-Infinity") then VInf(false)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) then
    (var h := ParseBase(Sub(t, 2, |t|), 0, 16, 0); if h < 0 then VNaN else DecFrom(false, h, 0, 0))
  else if |t| >= 2 && t[0] == 48 && (t[1] == 98 || t[1] == 66) then
    (var h := ParseBase(Sub(t, 2, |t|), 0, 2, 0); if h < 0 then VNaN else DecFrom(false, h, 0, 0))
  else if |t| >= 2 && t[0] == 48 && (t[1] == 111 || t[1] == 79) then
    (var h := ParseBase(Sub(t, 2, |t|), 0, 8, 0); if h < 0 then VNaN else DecFrom(false, h, 0, 0))
  else ParseDec(t)
}
function ArrToString(a: seq<J>): seq<int> decreases a {
  JoinW(seq(|a|, i requires 0 <= i < |a| =>
    if a[i].JNull? || a[i].JMissing? then []
    else if a[i].JStr? then a[i].s
    else if a[i].JNum? then NumText(a[i].r)
    else if a[i].JBool? then (if a[i].b then U("true") else U("false"))
    else if a[i].JNaN? then U("NaN")
    else if a[i].JInf? then (if a[i].pos then U("Infinity") else U("-Infinity"))
    else if a[i].JArr? then ArrToString(a[i].a)
    else U("[object Object]")), U(","))
}
function NumOf(v: J): Val {
  if v.JNum? then VF(v.r)
  else if v.JNaN? then VNaN
  else if v.JInf? then VInf(v.pos)
  else if v.JBool? then VF(if v.b then 1.0 else 0.0)
  else if v.JStr? then StrToNum(v.s)
  else if v.JArr? then StrToNum(ArrToString(v.a))
  else VNaN
}

// ---- the rule functions over the inputs ----
function ExitOf(pp: J): Val { NumOf(P(pp, "exit_valuation_usd")) }
function TotalOf(pp: J): Val { NumOf(P(pp, "total_preferred_invested_usd")) }
function PrefPctOf(pp: J): Val { VDiv(NumOf(P(pp, "preferred_ownership_pct")), VF(100.0)) }
function MultOf(pp: J): Val { NumOf(P(pp, "liquidation_preference_multiple")) }
function PTypeOf(pp: J): J { SOf(P(pp, "participation_type")) }
function CapOf(pp: J): Val { NumOf(P(pp, "participation_cap_multiple")) }
function RoleOf(pp: J): J { SOf(P(pp, "your_role")) }
function YourPctOf(pp: J): Val { VDiv(NumOf(P(pp, "your_ownership_pct")), VF(100.0)) }
function StrikeOf(pp: J): Val { NumOf(P(pp, "your_option_strike_total_usd")) }
function BasisOf(pp: J): Val { NumOf(P(pp, "your_cost_basis_usd")) }
predicate FinAll(pp: J) {
  IsFin(ExitOf(pp)) && IsFin(TotalOf(pp)) && IsFin(PrefPctOf(pp)) && IsFin(MultOf(pp)) &&
  IsFin(CapOf(pp)) && IsFin(YourPctOf(pp)) && IsFin(StrikeOf(pp)) && IsFin(BasisOf(pp))
}
function IsStr(v: J, t: seq<int>): bool { v.JStr? && v.s == t }
predicate TypeIs(pp: J, t: seq<int>) { IsStr(PTypeOf(pp), t) }
predicate RoleIs(pp: J, t: seq<int>) { IsStr(RoleOf(pp), t) }
function CommonPct(pp: J): Val { VSub(VF(1.0), PrefPctOf(pp)) }
function LiqPref(pp: J): Val { VMul(TotalOf(pp), MultOf(pp)) }
function Remaining(pp: J): Val { VSub(ExitOf(pp), VMin(ExitOf(pp), LiqPref(pp))) }
function Conv(pp: J): bool { TypeIs(pp, U("non")) && VGt(VMul(ExitOf(pp), PrefPctOf(pp)), LiqPref(pp)) }
function MaxPart(pp: J): Val { VMax(VF(0.0), VSub(VMul(TotalOf(pp), CapOf(pp)), LiqPref(pp))) }
function RawPart(pp: J): Val { VMul(Remaining(pp), PrefPctOf(pp)) }
function PrefPart(pp: J): Val {
  if TypeIs(pp, U("non")) then (if VGt(VMul(ExitOf(pp), PrefPctOf(pp)), LiqPref(pp)) then VSub(VMul(ExitOf(pp), PrefPctOf(pp)), LiqPref(pp)) else VF(0.0))
  else if TypeIs(pp, U("full")) then VMul(Remaining(pp), PrefPctOf(pp))
  else VMin(RawPart(pp), MaxPart(pp))
}
function CommonPool(pp: J): Val {
  if TypeIs(pp, U("non")) then (if VGt(VMul(ExitOf(pp), PrefPctOf(pp)), LiqPref(pp)) then VMul(ExitOf(pp), CommonPct(pp)) else Remaining(pp))
  else if TypeIs(pp, U("full")) then VMul(Remaining(pp), CommonPct(pp))
  else (if VGt(RawPart(pp), MaxPart(pp)) then VAdd(VMul(Remaining(pp), CommonPct(pp)), VSub(RawPart(pp), PrefPart(pp))) else VMul(Remaining(pp), CommonPct(pp)))
}
function PrefTotal(pp: J): Val { VAdd(VMin(ExitOf(pp), LiqPref(pp)), PrefPart(pp)) }
function Gross(pp: J): Val {
  if RoleIs(pp, U("preferred")) then VMul(PrefTotal(pp), VDiv(YourPctOf(pp), PrefPctOf(pp)))
  else VMul(CommonPool(pp), (if VGt(CommonPct(pp), VF(0.0)) then VDiv(YourPctOf(pp), CommonPct(pp)) else VF(0.0)))
}
function Net(pp: J): Val { VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp))) }
function Gain(pp: J): Val { VMax(VF(0.0), VSub(Net(pp), BasisOf(pp))) }
function BreakEven(pp: J): Val {
  if !RoleIs(pp, U("preferred")) && VGt(CommonPct(pp), VF(0.0)) then
    (var sf := VDiv(YourPctOf(pp), CommonPct(pp)); if VGt(sf, VF(0.0)) then VAdd(LiqPref(pp), VDiv(StrikeOf(pp), VMul(CommonPct(pp), sf))) else LiqPref(pp))
  else VF(0.0)
}
function L0(pp: J): Layer { Layer(U("Preferred Liquidation Preference"), U("Preferred investors"), VMin(ExitOf(pp), LiqPref(pp))) }
function CapLabel(pp: J): seq<int> { U("Preferred Participation (capped ") + NumValText(CapOf(pp)) + U("\U{00d7})") }
function LayersOf(pp: J): seq<Layer> {
  var base := [L0(pp)];
  if TypeIs(pp, U("non")) then
    (if VGt(VMul(ExitOf(pp), PrefPctOf(pp)), LiqPref(pp)) then
      [Layer(U("Pro-Rata (Preferred converts to common)"), U("All stockholders"), VMul(ExitOf(pp), PrefPctOf(pp))),
       Layer(U("Pro-Rata Common"), U("Common stockholders"), CommonPool(pp))]
     else base + (if VGt(CommonPool(pp), VF(0.0)) then [Layer(U("Common Pro-Rata"), U("Common stockholders"), CommonPool(pp))] else []))
  else if TypeIs(pp, U("full")) then
    base + (if VGt(PrefPart(pp), VF(0.0)) then [Layer(U("Preferred Participation (pro-rata)"), U("Preferred investors"), PrefPart(pp))] else [])
         + (if VGt(CommonPool(pp), VF(0.0)) then [Layer(U("Common Pro-Rata"), U("Common stockholders"), CommonPool(pp))] else [])
  else
    base + (if VGt(PrefPart(pp), VF(0.0)) then [Layer(CapLabel(pp), U("Preferred investors"), PrefPart(pp))] else [])
         + (if VGt(CommonPool(pp), VF(0.0)) then [Layer(U("Common Pro-Rata"), U("Common stockholders"), CommonPool(pp))] else [])
}
function PrefWins(pp: J): bool { VGt(PrefTotal(pp), CommonPool(pp)) && !RoleIs(pp, U("preferred")) }
function CapHit(pp: J): bool { TypeIs(pp, U("capped")) && VGt(PrefPart(pp), VF(0.0)) && VGt(RawPart(pp), PrefPart(pp)) }
function ConvHit(pp: J): bool { TypeIs(pp, U("non")) && VGt(VMul(ExitOf(pp), PrefPctOf(pp)), LiqPref(pp)) }
function FlagsOf(pp: J): seq<seq<int>> {
  (if PrefWins(pp) then [U("ART754_PREF_WINS_WARNING_HEURISTIC")] else [])
  + (if CapHit(pp) then [U("ART754_CAP_PARTICIPATION_HIT")] else [])
  + (if ConvHit(pp) then [U("ART754_NON_PARTICIPATING_CONVERSION")] else [])
}
function NotesOf(pp: J): seq<seq<int>> {
  [U("Liquidation preference mechanics follow NVCA model term sheet conventions (fetched 2026-10-06)."),
   U("Taxable gain is computed as max(0, net proceeds - cost basis) per IRC \U{00a7}1001 (fetched 2026-10-06).")]
  + (if PrefWins(pp) then [U("Preferred investors captured more than common pool \U{2014} Apex #141 warns the common position is significantly diluted. No official threshold exists for this warning (DIFFERS-02).")] else [])
  + (if CapHit(pp) then [U("Participation cap hit \U{2014} preferred participation was capped at ") + NumValText(CapOf(pp)) + U("\U{00d7} invested; remaining proceeds split pro-rata.")] else [])
  + (if ConvHit(pp) then [U("Non-participating preferred converted to common \U{2014} pro-rata share exceeded liquidation preference.")] else [])
}
function SwitchesJ(): J {
  Obj([("apex_faithful_mode", JBool(false)), ("refuse_non_finite_input", JBool(true)), ("pref_wins_warning_threshold", JNum(0.5))])
}

// ---- the plain result of compute(pp).output_payload ----
opaque function Compute(pp: J): Res {
  if !FinAll(pp) then RefNf(OrNull(PTypeOf(pp)), OrNull(RoleOf(pp)))
  else if VLe(ExitOf(pp), VF(0.0)) then
    RefExit(ExitOf(pp), TotalOf(pp), PrefPctOf(pp), MultOf(pp), PTypeOf(pp), CapOf(pp), RoleOf(pp), YourPctOf(pp), StrikeOf(pp), BasisOf(pp))
  else
    Ok(ExitOf(pp), TotalOf(pp), PrefPctOf(pp), MultOf(pp), PTypeOf(pp), CapOf(pp), RoleOf(pp), YourPctOf(pp), StrikeOf(pp), BasisOf(pp),
       LiqPref(pp), LayersOf(pp), PrefTotal(pp), CommonPool(pp), Gross(pp), Net(pp), Gain(pp), BreakEven(pp), FlagsOf(pp), NotesOf(pp))
}

method TwinCompute(pp: J) returns (o: Res)
  ensures !FinAll(pp) ==> o.RefNf?
  ensures !FinAll(pp) ==> o.ptype == OrNull(PTypeOf(pp))
  ensures !FinAll(pp) ==> o.role == OrNull(RoleOf(pp))
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) ==> o.RefExit?
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.exitV == ExitOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.total == TotalOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.prefFrac == PrefPctOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.mult == MultOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.cap == CapOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.yourFrac == YourPctOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.strike == StrikeOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.basis == BasisOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.ptype == PTypeOf(pp)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.role == RoleOf(pp)
  ensures FinAll(pp) && !VLe(ExitOf(pp), VF(0.0)) ==> o.Ok?
  ensures o.Ok? ==> o.exitV == ExitOf(pp)
  ensures o.Ok? ==> o.total == TotalOf(pp)
  ensures o.Ok? ==> o.prefFrac == PrefPctOf(pp)
  ensures o.Ok? ==> o.mult == MultOf(pp)
  ensures o.Ok? ==> o.cap == CapOf(pp)
  ensures o.Ok? ==> o.yourFrac == YourPctOf(pp)
  ensures o.Ok? ==> o.strike == StrikeOf(pp)
  ensures o.Ok? ==> o.basis == BasisOf(pp)
  ensures o.Ok? ==> o.ptype == PTypeOf(pp)
  ensures o.Ok? ==> o.role == RoleOf(pp)
  ensures o.Ok? ==> o.liqPref == VMul(TotalOf(pp), MultOf(pp))
  ensures o.Ok? ==> o.layers == LayersOf(pp)
  ensures o.Ok? ==> o.prefTotal == VAdd(VMin(ExitOf(pp), VMul(TotalOf(pp), MultOf(pp))), PrefPart(pp))
  ensures o.Ok? ==> o.commonPool == CommonPool(pp)
  ensures o.Ok? ==> o.gross == Gross(pp)
  ensures o.Ok? ==> o.net == VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp)))
  ensures o.Ok? ==> o.gain == VMax(VF(0.0), VSub(VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp))), BasisOf(pp)))
  ensures o.Ok? ==> o.breakEven == BreakEven(pp)
  ensures o.Ok? ==> o.flags == FlagsOf(pp)
  ensures o.Ok? ==> o.notes == NotesOf(pp)
{
  o := Compute(pp);
  L1(pp);
  L2(pp);
  L3(pp);
  L4(pp);
  L5(pp);
  L6(pp);
  L7(pp);
  L8(pp);
  L9(pp);
  L10(pp);
  L11(pp);
  L12(pp);
  L13(pp);
  L14(pp);
  L15(pp);
  L16(pp);
  L17(pp);
  L18(pp);
  L19(pp);
  L20(pp);
  L21(pp);
  L22(pp);
  L23(pp);
  L24(pp);
  L25(pp);
  L26(pp);
  L27(pp);
  L28(pp);
  L29(pp);
  L30(pp);
  L31(pp);
  L32(pp);
  L33(pp);
  L34(pp);
  L35(pp);
}
method TwinComputeFull(pp: J) returns (o: Res)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert !FinAll(pp) ==> o.RefNf?;
  assert !FinAll(pp) ==> o.ptype == OrNull(PTypeOf(pp));
  assert !FinAll(pp) ==> o.role == OrNull(RoleOf(pp));
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) ==> o.RefExit?;
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.exitV == ExitOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.total == TotalOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.prefFrac == PrefPctOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.mult == MultOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.cap == CapOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.yourFrac == YourPctOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.strike == StrikeOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.basis == BasisOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.ptype == PTypeOf(pp);
  assert FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && o.RefExit? ==> o.role == RoleOf(pp);
  assert FinAll(pp) && !VLe(ExitOf(pp), VF(0.0)) ==> o.Ok?;
  assert o.Ok? ==> o.exitV == ExitOf(pp);
  assert o.Ok? ==> o.total == TotalOf(pp);
  assert o.Ok? ==> o.prefFrac == PrefPctOf(pp);
  assert o.Ok? ==> o.mult == MultOf(pp);
  assert o.Ok? ==> o.cap == CapOf(pp);
  assert o.Ok? ==> o.yourFrac == YourPctOf(pp);
  assert o.Ok? ==> o.strike == StrikeOf(pp);
  assert o.Ok? ==> o.basis == BasisOf(pp);
  assert o.Ok? ==> o.ptype == PTypeOf(pp);
  assert o.Ok? ==> o.role == RoleOf(pp);
  assert o.Ok? ==> o.liqPref == VMul(TotalOf(pp), MultOf(pp));
  assert o.Ok? ==> o.layers == LayersOf(pp);
  assert o.Ok? ==> o.prefTotal == VAdd(VMin(ExitOf(pp), VMul(TotalOf(pp), MultOf(pp))), PrefPart(pp));
  assert o.Ok? ==> o.commonPool == CommonPool(pp);
  assert o.Ok? ==> o.gross == Gross(pp);
  assert o.Ok? ==> o.net == VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp)));
  assert o.Ok? ==> o.gain == VMax(VF(0.0), VSub(VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp))), BasisOf(pp)));
  assert o.Ok? ==> o.breakEven == BreakEven(pp);
  assert o.Ok? ==> o.flags == FlagsOf(pp);
  assert o.Ok? ==> o.notes == NotesOf(pp);
}

// ---- one lemma per property ----
lemma L1(pp: J)
  ensures !FinAll(pp) ==> Compute(pp).RefNf?
{ reveal Compute(); }
lemma L2(pp: J)
  ensures !FinAll(pp) ==> Compute(pp).ptype == OrNull(PTypeOf(pp))
{ reveal Compute(); }
lemma L3(pp: J)
  ensures !FinAll(pp) ==> Compute(pp).role == OrNull(RoleOf(pp))
{ reveal Compute(); }
lemma L4(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) ==> Compute(pp).RefExit?
{ reveal Compute(); }
lemma L5(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).exitV == ExitOf(pp)
{ reveal Compute(); }
lemma L6(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).total == TotalOf(pp)
{ reveal Compute(); }
lemma L7(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).prefFrac == PrefPctOf(pp)
{ reveal Compute(); }
lemma L8(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).mult == MultOf(pp)
{ reveal Compute(); }
lemma L9(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).cap == CapOf(pp)
{ reveal Compute(); }
lemma L10(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).yourFrac == YourPctOf(pp)
{ reveal Compute(); }
lemma L11(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).strike == StrikeOf(pp)
{ reveal Compute(); }
lemma L12(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).basis == BasisOf(pp)
{ reveal Compute(); }
lemma L13(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).ptype == PTypeOf(pp)
{ reveal Compute(); }
lemma L14(pp: J)
  ensures FinAll(pp) && VLe(ExitOf(pp), VF(0.0)) && Compute(pp).RefExit? ==> Compute(pp).role == RoleOf(pp)
{ reveal Compute(); }
lemma L15(pp: J)
  ensures FinAll(pp) && !VLe(ExitOf(pp), VF(0.0)) ==> Compute(pp).Ok?
{ reveal Compute(); }
lemma L16(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).exitV == ExitOf(pp)
{ reveal Compute(); }
lemma L17(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).total == TotalOf(pp)
{ reveal Compute(); }
lemma L18(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).prefFrac == PrefPctOf(pp)
{ reveal Compute(); }
lemma L19(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).mult == MultOf(pp)
{ reveal Compute(); }
lemma L20(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).cap == CapOf(pp)
{ reveal Compute(); }
lemma L21(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).yourFrac == YourPctOf(pp)
{ reveal Compute(); }
lemma L22(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).strike == StrikeOf(pp)
{ reveal Compute(); }
lemma L23(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).basis == BasisOf(pp)
{ reveal Compute(); }
lemma L24(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).ptype == PTypeOf(pp)
{ reveal Compute(); }
lemma L25(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).role == RoleOf(pp)
{ reveal Compute(); }
lemma L26(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).liqPref == VMul(TotalOf(pp), MultOf(pp))
{ reveal Compute(); }
lemma L27(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).layers == LayersOf(pp)
{ reveal Compute(); }
lemma L28(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).prefTotal == VAdd(VMin(ExitOf(pp), VMul(TotalOf(pp), MultOf(pp))), PrefPart(pp))
{ reveal Compute(); }
lemma L29(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).commonPool == CommonPool(pp)
{ reveal Compute(); }
lemma L30(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).gross == Gross(pp)
{ reveal Compute(); }
lemma L31(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).net == VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp)))
{ reveal Compute(); }
lemma L32(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).gain == VMax(VF(0.0), VSub(VMax(VF(0.0), VSub(Gross(pp), StrikeOf(pp))), BasisOf(pp)))
{ reveal Compute(); }
lemma L33(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).breakEven == BreakEven(pp)
{ reveal Compute(); }
lemma L34(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).flags == FlagsOf(pp)
{ reveal Compute(); }
lemma L35(pp: J)
  ensures Compute(pp).Ok? ==> Compute(pp).notes == NotesOf(pp)
{ reveal Compute(); }


// ---- rendering to the tool's output shape ----
function OJ(v: Val): J { VJ(v) }
function LayerJ(l: Layer): J { Obj([("label", S(l.lbl)), ("recipient", S(l.recipient)), ("amount", VJ(l.amount))]) }
function FlagsJ(fs: seq<seq<int>>): J { JArr(seq(|fs|, i requires 0 <= i < |fs| => S(fs[i]))) }
function NullMoney(): J { JNull }
function Render(pp: J): J {
  var c := Compute(pp);
  match c
  case RefNf(pt, rl) =>
    Obj([("refusal_reason", S(U("REFUSED_NON_FINITE_INPUT"))), ("exit_valuation_usd", JNull), ("total_preferred_invested_usd", JNull),
      ("preferred_ownership_fraction", JNull), ("liquidation_preference_multiple", JNull), ("participation_type", pt), ("participation_cap_multiple", JNull),
      ("your_role", rl), ("your_ownership_fraction", JNull), ("your_option_strike_total_usd", JNull), ("your_cost_basis_usd", JNull),
      ("liquidation_preference_usd", JNull), ("layers", JNull), ("preferred_total_usd", JNull), ("common_pool_usd", JNull),
      ("your_gross_proceeds_usd", JNull), ("your_net_proceeds_usd", JNull), ("your_taxable_gain_usd", JNull), ("break_even_exit_usd", JNull),
      ("switches", SwitchesJ()), ("compliance_flags", FlagsJ([U("ART754_INPUT_REFUSED")])), ("warnings", FlagsJ([U("ART754_INPUT_REFUSED")])),
      ("notes", FlagsJ([U("One or more inputs are non-finite after Apex coercion; refused per the I-JSON guard (RFC 8785 \U{00a7}3.2.2.3). Apex #141 would propagate NaN/Infinity into every derived figure (DIFFERS-01).")]))])
  case RefExit(ev, tv, pf, ml, pt, cp, rl, yf, sk, bs) =>
    Obj([("refusal_reason", S(U("REFUSED_NON_POSITIVE_EXIT"))), ("exit_valuation_usd", VJ(ev)), ("total_preferred_invested_usd", VJ(tv)),
      ("preferred_ownership_fraction", VJ(pf)), ("liquidation_preference_multiple", VJ(ml)), ("participation_type", pt), ("participation_cap_multiple", VJ(cp)),
      ("your_role", rl), ("your_ownership_fraction", VJ(yf)), ("your_option_strike_total_usd", VJ(sk)), ("your_cost_basis_usd", VJ(bs)),
      ("liquidation_preference_usd", JNull), ("layers", JNull), ("preferred_total_usd", JNull), ("common_pool_usd", JNull),
      ("your_gross_proceeds_usd", JNull), ("your_net_proceeds_usd", JNull), ("your_taxable_gain_usd", JNull), ("break_even_exit_usd", JNull),
      ("switches", SwitchesJ()), ("compliance_flags", FlagsJ([U("ART754_INPUT_REFUSED")])), ("warnings", FlagsJ([U("ART754_INPUT_REFUSED")])),
      ("notes", FlagsJ([U("Apex #141 alerts \"Enter a positive exit valuation.\" when exitVal <= 0 (page line 351); the port returns a structured refusal (DIFFERS-03).")]))])
  case Ok(ev, tv, pf, ml, pt, cp, rl, yf, sk, bs, lp, ly, pret, cpl, gr, nt, gn, be, fl, no) =>
    Obj([("refusal_reason", JNull), ("exit_valuation_usd", VJ(ev)), ("total_preferred_invested_usd", VJ(tv)),
      ("preferred_ownership_fraction", VJ(pf)), ("liquidation_preference_multiple", VJ(ml)), ("participation_type", pt), ("participation_cap_multiple", VJ(cp)),
      ("your_role", rl), ("your_ownership_fraction", VJ(yf)), ("your_option_strike_total_usd", VJ(sk)), ("your_cost_basis_usd", VJ(bs)),
      ("liquidation_preference_usd", VJ(lp)), ("layers", JArr(seq(|ly|, i requires 0 <= i < |ly| => LayerJ(ly[i])))), ("preferred_total_usd", VJ(pret)),
      ("common_pool_usd", VJ(cpl)), ("your_gross_proceeds_usd", VJ(gr)), ("your_net_proceeds_usd", VJ(nt)), ("your_taxable_gain_usd", VJ(gn)),
      ("break_even_exit_usd", VJ(be)), ("switches", SwitchesJ()), ("compliance_flags", FlagsJ(fl)), ("warnings", FlagsJ(fl)), ("notes", FlagsJ(no))])
}

// ---- JSON text helpers ----
function Obj(kv: seq<(string, J)>): J { JObj(seq(|kv|, i requires 0 <= i < |kv| => (U(kv[i].0), kv[i].1))) }
function S(t: seq<int>): J { JStr(t) }
function Quote(s: seq<int>): seq<int> { U("\"") + s + U("\"") }
function JoinW(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + JoinW(xs[1..], sep) }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function DecStr(n: nat): seq<int> ensures |DecStr(n)| >= 1 decreases n { if n < 10 then [48 + n] else DecStr(n / 10) + [48 + n % 10] }
function NumValText(v: Val): seq<int> {
  if v.VF? then NumText(v.r) else if v.VNaN? then U("NaN") else if v.pos then U("Infinity") else U("-Infinity")
}
function Pw(b: real, n: nat): real decreases n { if n == 0 then 1.0 else if n % 2 == 0 then (var h := Pw(b, n / 2); h * h) else b * Pw(b, n - 1) }
function Inv(x: real): real { if x == 0.0 then 0.0 else 1.0 / x }
function PB(b: real, e: int): real { if e >= 0 then Pw(b, e) else Inv(Pw(b, -e)) }
function BS(x: real, b: real, lo: int, hi: int): int decreases hi - lo { if hi - lo <= 1 then lo else (var m := (lo + hi) / 2; if PB(b, m) <= x then BS(x, b, m, hi) else BS(x, b, lo, m)) }
function Zeros(n: int): seq<int> { seq(if n > 0 then n else 0, _ => 48) }
predicate InI(v: real, lo: real, hi: real, even: bool) { (lo < v && v < hi) || (even && (v == lo || v == hi)) }
function Shortest(x: real, lo: real, hi: real, even: bool, t: int, k: nat): (int, int) decreases 18 - k {
  if k >= 18 then (0, 0)
  else
    var step := PB(10.0, t + 1 - k);
    var sl := (x * Inv(step)).Floor;
    var vlo := sl as real * step;
    var vhi := (sl + 1) as real * step;
    var inLo := InI(vlo, lo, hi, even);
    var inHi := InI(vhi, lo, hi, even);
    if !inLo && !inHi then Shortest(x, lo, hi, even, t, k + 1)
    else if inHi && (!inLo || vhi - x < x - vlo || (vhi - x == x - vlo && (sl + 1) % 2 == 0)) then
      (if (sl + 1) as real == Pw(10.0, k) then (1, t + 2) else (sl + 1, t + 1))
    else (sl, t + 1)
}
function Format(ds: seq<int>, n: int): seq<int> requires |ds| >= 1 ensures |Format(ds, n)| >= 1 {
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + [46] + ds[n..]
  else if -6 < n <= 0 then [48, 46] + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + DecStr(if e >= 0 then e else -e);
    if k <= 1 then ds + [101] + es else ds[..1] + [46] + ds[1..] + [101] + es
}
function NumPos(x: real): seq<int> requires x > 0.0 {
  var e2 := BS(x, 2.0, -1100, 1100);
  var q := if e2 - 52 > -1074 then e2 - 52 else -1074;
  var ulp := PB(2.0, q);
  var lowgap := if x == PB(2.0, e2) && e2 > -1022 then ulp / 2.0 else ulp;
  var even := (x * Inv(ulp)).Floor % 2 == 0;
  var t := BS(x, 10.0, -400, 400);
  var sn := Shortest(x, x - lowgap / 2.0, x + ulp / 2.0, even, t, 1);
  Format(DecStr(if sn.0 >= 0 then sn.0 else 0), sn.1)
}
function NumText(r: real): seq<int> ensures |NumText(r)| >= 1 { if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r) }

// ---- example lemmas ----
lemma ExampleCoercion()
  ensures StrToNum([]) == VF(0.0)
  ensures NumOf(JNull) == VNaN
  ensures NumOf(JMissing) == VNaN
  ensures NumOf(JBool(true)) == VF(1.0)
  ensures NumOf(JBool(false)) == VF(0.0)
  ensures VDiv(VF(1.0), VF(0.0)) == VInf(true)
  ensures VDiv(VF(0.0), VF(0.0)) == VNaN
{
}
lemma ExampleWaterfall()
  ensures VMul(VF(100.0), VF(2.0)) == VF(200.0)
  ensures VMin(VF(1000.0), VF(200.0)) == VF(200.0)
  ensures VSub(VMul(VF(1000.0), VF(0.25)), VMul(VF(100.0), VF(2.0))) == VF(50.0)
  ensures VMax(VF(0.0), VSub(VF(-5.0), VF(3.0))) == VF(0.0)
  ensures VDiv(VF(1.0), VF(0.0)) == VInf(true)
  ensures VDiv(VF(0.0), VF(0.0)) == VNaN
{
}
