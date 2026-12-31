// Dafny model of compute().output_payload for the settlement-risk capital optimizer.
// Text is a sequence of UTF-16 code units. Numbers are exact rationals carried by `real`;
// the driver converts each input number from its JavaScript decimal text to that exact value.
// Math.sqrt is a parameter S supplied by the driver; the model treats it as given.

type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>) | JUndef | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype Out = Outside | Throws | Result(c: Core)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt decreases |m| {
  if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k)
}
function Prop(pp: Opt, k: str): Opt {
  if pp.Some? && pp.v.JObj? then Find(pp.v.o, k) else None
}
function Field(row: J, k: str): Opt {
  if row.JObj? then Find(row.o, k) else None
}
predicate TruthyJ(v: J) {
  match v
  case JNull => false
  case JUndef => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JNaN => false
  case JPosInf => true
  case JNegInf => true
  case JStr(s) => |s| != 0
  case JArr(_) => true
  case JObj(_) => true
}
function TruthyOpt(v: Opt): bool { v.Some? && TruthyJ(v.v) }
predicate NonStrTruthy(v: Opt) { v.Some? && TruthyJ(v.v) && !v.v.JStr? }

function Params(pp: Opt): Opt { if pp.Some? && pp.v.JObj? then pp else Some(JObj([])) }
function Positions(pp: Opt): seq<J> {
  var v := Prop(Params(pp), U("positions"));
  if v.Some? && v.v.JArr? then v.v.a else []
}

// ---- JavaScript value conversions ----

predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str decreases |s| { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str decreases |s| { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }

function Lower(s: str): str {
  seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i])
}

datatype Num = NFin(r: real) | NNaN | NPosInf | NNegInf

function NumTruthy(n: Num): bool {
  match n
  case NFin(r) => r != 0.0
  case NNaN => false
  case NPosInf => true
  case NNegInf => true
}
function ResolveNum(n: Num, d: real): Num { if NumTruthy(n) then n else NFin(d) }
function ResolveReal(n: Num, d: real): real {
  match n
  case NFin(r) => if r != 0.0 then r else d
  case _ => d
}
predicate UnsafeNum(n: Num) {
  match n
  case NFin(r) => r > (9007199254740991 as real) || r < -(9007199254740991 as real)
  case NNaN => false
  case NPosInf => true
  case NNegInf => true
}

function Pow10Int(n: nat): int decreases n { if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function Pow10Pos(e: int): real requires e >= 0 decreases e { if e == 0 then 1.0 else 10.0 * Pow10Pos(e - 1) }
function Pow10Neg(e: int): real requires e >= 0 decreases e { if e == 0 then 1.0 else (1.0 / 10.0) * Pow10Neg(e - 1) }
function Pow10Scale(e: int): real { if e >= 0 then Pow10Pos(e) else Pow10Neg(-e) }

function IsDigit(c: int): bool { 48 <= c <= 57 }
function DigitVal(c: int): int { c - 48 }
function DigitsEnd(s: str, i: nat): nat
  ensures i <= DigitsEnd(s, i)
  ensures i <= |s| ==> DigitsEnd(s, i) <= |s|
  decreases |s| - i
{
  if i >= |s| || !IsDigit(s[i]) then i else DigitsEnd(s, i + 1)
}
function AccumDigits(s: str, i: nat, e: nat, acc: int): int decreases |s| - i {
  if i >= e || i >= |s| then acc else AccumDigits(s, i + 1, e, acc * 10 + DigitVal(s[i]))
}
function RadixVal(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1
}
function AccumRadix(s: str, i: nat, base: int, acc: int): int decreases |s| - i {
  if i >= |s| then acc else
  var d := RadixVal(s[i]);
  if d < 0 || d >= base then -1 else AccumRadix(s, i + 1, base, acc * base + d)
}
function RadixNum(s: str, start: nat, base: int): Num {
  if start >= |s| then NNaN else
  var v := AccumRadix(s, start, base, 0);
  if v < 0 then NNaN else NFin(v as real)
}
function ParseDecimal(s: str): Num {
  var neg := |s| > 0 && s[0] == 45;
  var start := if |s| > 0 && (s[0] == 43 || s[0] == 45) then 1 else 0;
  var intEnd := DigitsEnd(s, start);
  var hasInt := intEnd > start;
  var dot := intEnd < |s| && s[intEnd] == 46;
  var fracStart := if dot then intEnd + 1 else intEnd;
  var fracEnd := DigitsEnd(s, fracStart);
  var hasFrac := fracEnd > fracStart;
  if !hasInt && !hasFrac then NNaN else
  var fl := fracEnd - fracStart;
  var iv := AccumDigits(s, start, intEnd, 0);
  var fv := AccumDigits(s, fracStart, fracEnd, 0);
  var mant := iv * Pow10Int(fl) + fv;
  var after := fracEnd;
  if after == |s| then
    if mant == 0 then NFin(0.0) else NFin((if neg then -1.0 else 1.0) * (mant as real) * Pow10Scale(-(fl as int)))
  else if s[after] == 101 || s[after] == 69 then
    var esign := if after + 1 < |s| && s[after + 1] == 45 then -1 else 1;
    var ei := if after + 1 < |s| && (s[after + 1] == 43 || s[after + 1] == 45) then after + 2 else after + 1;
    var eend := DigitsEnd(s, ei);
    if eend == ei || eend != |s| then NNaN else
    var eraw := AccumDigits(s, ei, eend, 0);
    var expv := esign * eraw - (fl as int);
    if mant == 0 then NFin(0.0)
    else if expv > 308 then (if neg then NNegInf else NPosInf)
    else if expv < -400 then NFin(0.0)
    else NFin((if neg then -1.0 else 1.0) * (mant as real) * Pow10Scale(expv))
  else NNaN
}
function ParseNumberString(s0: str): Num {
  var s := Trim(s0);
  if |s| == 0 then NFin(0.0)
  else if s == U("Infinity") || s == U("+Infinity") then NPosInf
  else if s == U("-Infinity") then NNegInf
  else if s == U("NaN") then NNaN
  else if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then RadixNum(s, 2, 16)
  else if |s| >= 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then RadixNum(s, 2, 2)
  else if |s| >= 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then RadixNum(s, 2, 8)
  else ParseDecimal(s)
}
function ElemString(v: J): str decreases v, 0 {
  match v
  case JNull => []
  case JUndef => []
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
  case JStr(s) => s
  case JArr(a) => JoinJ(a, 0)
  case JObj(_) => U("[object Object]")
}
function JoinJ(a: seq<J>, i: nat): str decreases a, |a| - i {
  if i >= |a| then []
  else if i + 1 == |a| then ElemString(a[i]) else ElemString(a[i]) + U(",") + JoinJ(a, i + 1)
}
function ArrString(a: seq<J>): str { JoinJ(a, 0) }
function ToNumJ(v: J): Num {
  match v
  case JNull => NFin(0.0)
  case JUndef => NNaN
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(r, _) => NFin(r)
  case JNaN => NNaN
  case JPosInf => NPosInf
  case JNegInf => NNegInf
  case JStr(s) => ParseNumberString(s)
  case JArr(a) => ParseNumberString(ArrString(a))
  case JObj(_) => NNaN
}
function ToNum(v: Opt): Num { if v.Some? then ToNumJ(v.v) else NNaN }

// ---- one position ----

function RowNotional(row: J): real { ResolveReal(ResolveNum(ToNum(Field(row, U("notional_usd"))), 0.0), 0.0) }
function RowRating(row: J): str {
  var v := Field(row, U("rating"));
  if TruthyOpt(v) then (if v.v.JStr? then Lower(v.v.s) else U("")) else U("unrated")
}
function RowSettlement(row: J): str {
  var v := Field(row, U("settlement_type"));
  if TruthyOpt(v) then (if v.v.JStr? then Lower(v.v.s) else U("")) else U("t2")
}
function RowInstrument(row: J): str {
  var v := Field(row, U("instrument"));
  if TruthyOpt(v) && v.v.JStr? then v.v.s else U("")
}
function RowCollateralised(row: J): bool { TruthyOpt(Field(row, U("collateralised"))) }
function RowThrows(row: J): bool {
  row.JNull? || row.JUndef? ||
  NonStrTruthy(Field(row, U("rating"))) || NonStrTruthy(Field(row, U("settlement_type"))) || NonStrTruthy(Field(row, U("instrument")))
}
function ThrowsInput(pp: Opt): bool {
  exists i | 0 <= i < |Positions(pp)| :: RowThrows(Positions(pp)[i])
}

function PrefixAt(s: str, p: str, st: nat): bool {
  st + |p| <= |s| && forall j | 0 <= j < |p| :: s[st + j] == p[j]
}
function HasSub(s: str, p: str): bool {
  |p| <= |s| && exists st | 0 <= st <= |s| - |p| :: PrefixAt(s, p, st)
}
function LineTerm(c: int): bool { c == 10 || c == 13 || c == 8232 || c == 8233 }
function CrossAt(s: str, st: nat): bool {
  PrefixAt(s, U("cross"), st) &&
  (PrefixAt(s, U("curr"), st + 5) || (st + 6 < |s| && !LineTerm(s[st + 5]) && PrefixAt(s, U("curr"), st + 6)))
}
function HasCross(s: str): bool {
  exists st | 0 <= st < |s| :: CrossAt(s, st)
}
function OnChainAt(s: str, st: nat): bool {
  PrefixAt(s, U("on"), st) &&
  (PrefixAt(s, U("chain"), st + 2) || (st + 3 < |s| && !LineTerm(s[st + 2]) && PrefixAt(s, U("chain"), st + 3)))
}
function HasOnChain(s: str): bool {
  exists st | 0 <= st < |s| :: OnChainAt(s, st)
}
function HasSco60(instrument: str): bool {
  var n := Lower(instrument);
  HasSub(n, U("token")) || HasSub(n, U("dlr")) || HasOnChain(n)
}
function IrMatch(n: str): bool {
  HasSub(n, U("ir")) || HasSub(n, U("interest rate")) || HasSub(n, U("swap")) || HasSub(n, U("irs")) ||
  HasSub(n, U("swaption")) || HasSub(n, U("cap ")) || HasSub(n, U("floor ")) || HasSub(n, U("fra "))
}
function FxMatch(n: str): bool {
  HasSub(n, U("fx")) || HasSub(n, U("forex")) || HasSub(n, U("foreign exchange")) || HasSub(n, U("ccy")) || HasCross(n)
}
function EqMatch(n: str): bool { HasSub(n, U("equit")) || HasSub(n, U("stock")) || HasSub(n, U("share")) || HasSub(n, U("equity")) }
function CrMatch(n: str): bool { HasSub(n, U("credit")) || HasSub(n, U("cds")) || HasSub(n, U("cls")) || HasSub(n, U("bond")) }
function ComMatch(n: str): bool { HasSub(n, U("comm")) || HasSub(n, U("oil")) || HasSub(n, U("gold")) || HasSub(n, U("metal")) || HasSub(n, U("agri")) }
function AssetClassOf(row: J): str {
  var n := Lower(RowInstrument(row));
  if IrMatch(n) then U("ir") else if FxMatch(n) then U("fx") else if EqMatch(n) then U("eq") else if CrMatch(n) then U("cr") else if ComMatch(n) then U("com") else U("simplified")
}
function AddonOf(ac: str): real {
  if ac == U("ir") then 0.01 else if ac == U("fx") then 0.04 else if ac == U("eq") then 0.2 else if ac == U("cr") then 0.0038 else if ac == U("com") then 0.18 else 0.1
}
function SettleDaysOf(st: str): int {
  if st == U("t0") then 0 else if st == U("t1") then 1 else if st == U("t2") then 2 else if st == U("bilateral_repo") then 2 else 2
}
function RiskWeightOf(row: J): real {
  var rating := RowRating(row);
  var base := if rating == U("aaa") || rating == U("aa") then 0.2 else if rating == U("a") then 0.5 else if rating == U("bbb") || rating == U("unrated") then 1.0 else if rating == U("bb") || rating == U("b") then 1.5 else 1.0;
  if RowCollateralised(row) then base * 0.5 else base
}
function PfeRaw(row: J, S: real -> real): real {
  var d := SettleDaysOf(RowSettlement(row));
  if d > 0 then RowNotional(row) * AddonOf(AssetClassOf(row)) * S((d as real) / 252.0) else 0.0
}
function EadRaw(row: J, S: real -> real): real {
  var pfe := PfeRaw(row, S);
  var cre := if RowSettlement(row) == U("bilateral_repo") then RowNotional(row) * 0.08 else 0.0;
  1.4 * pfe + cre
}
function RwaRaw(row: J, S: real -> real): real { EadRaw(row, S) * RiskWeightOf(row) }
function CapitalRaw(row: J, cet: real, S: real -> real): real { RwaRaw(row, S) * cet }
function AnnualRaw(row: J, cet: real, coc: real, S: real -> real): real { CapitalRaw(row, cet, S) * coc }
function IsAtomic(row: J): bool { RowSettlement(row) == U("t0") }
function RwaDeltaRaw(row: J, S: real -> real): real { if IsAtomic(row) then 0.0 else RwaRaw(row, S) }
function CapitalFreedRaw(row: J, cet: real, S: real -> real): real { if IsAtomic(row) then 0.0 else CapitalRaw(row, cet, S) }
function AnnualSavingRaw(row: J, cet: real, coc: real, S: real -> real): real { if IsAtomic(row) then 0.0 else AnnualRaw(row, cet, coc, S) }
function BpsRaw(row: J, cet: real, coc: real, S: real -> real): real {
  var n := RowNotional(row);
  var a := AnnualSavingRaw(row, cet, coc, S);
  if n > 0.0 then (a / n) * 10000.0 else 0.0
}
function RowFlags(row: J, cet: real, coc: real, S: real -> real): seq<str> {
  var b := BpsRaw(row, cet, coc, S);
  (if b > 5.0 then [U("MATERIAL_CAPITAL_SAVING")] else []) +
  (if b < 1.0 then [U("IMMATERIAL_SAVING")] else []) +
  (if HasSco60(RowInstrument(row)) then [U("BCBS_SCO60_TREATMENT_FLAGGED")] else [])
}

function Round2Pos(x: real): real {
  var y := x * 100.0;
  var f := y.Floor;
  var n := if y - (f as real) >= 0.5 then f + 1 else f;
  (n as real) / 100.0
}
function Round2(x: real): real {
  if x < 0.0 then -Round2Pos(-x) else Round2Pos(x)
}

datatype RowOut = RowOut(
  instrument: str, notional_usd: real, settlement_type: str, asset_class: str, rating: str, risk_weight: real, settle_days: int,
  pfe_legacy_usd: real, ead_legacy_usd: real, rwa_legacy_usd: real, capital_legacy_usd: real, ead_atomic_usd: real,
  rwa_delta_usd: real, capital_freed_usd: real, annual_saving_usd: real, saving_bps: real, flags: seq<str>)
datatype Core = Core(
  verdict: str, total_notional_usd: real, total_rwa_delta_usd: real, total_capital_freed: real, total_annual_saving: real,
  portfolio_bps: real, cet1_ratio: real, cost_of_capital: real, rows: seq<RowOut>)

function RowOf(row: J, cet: real, coc: real, S: real -> real): RowOut {
  RowOut(RowInstrument(row), RowNotional(row), RowSettlement(row), AssetClassOf(row), RowRating(row), RiskWeightOf(row), SettleDaysOf(RowSettlement(row)),
    Round2(PfeRaw(row, S)), Round2(EadRaw(row, S)), Round2(RwaRaw(row, S)), Round2(CapitalRaw(row, cet, S)), 0.0,
    Round2(RwaDeltaRaw(row, S)), Round2(CapitalFreedRaw(row, cet, S)), Round2(AnnualSavingRaw(row, cet, coc, S)), Round2(BpsRaw(row, cet, coc, S)),
    RowFlags(row, cet, coc, S))
}
function RowsOut(rows: seq<J>, cet: real, coc: real, S: real -> real): seq<RowOut> decreases |rows| {
  if |rows| == 0 then [] else [RowOf(rows[0], cet, coc, S)] + RowsOut(rows[1..], cet, coc, S)
}
lemma RowsOutOK(rows: seq<J>, cet: real, coc: real, S: real -> real)
  ensures |RowsOut(rows, cet, coc, S)| == |rows|
  ensures forall i | 0 <= i < |rows| :: RowsOut(rows, cet, coc, S)[i] == RowOf(rows[i], cet, coc, S)
  decreases |rows|
{
  if |rows| > 0 {
    RowsOutOK(rows[1..], cet, coc, S);
    assert RowsOut(rows, cet, coc, S) == [RowOf(rows[0], cet, coc, S)] + RowsOut(rows[1..], cet, coc, S);
    forall i | 1 <= i < |rows|
      ensures RowsOut(rows, cet, coc, S)[i] == RowOf(rows[i], cet, coc, S)
    {
      assert rows[1..][i - 1] == rows[i];
      assert RowsOut(rows, cet, coc, S)[i] == RowsOut(rows[1..], cet, coc, S)[i - 1];
    }
  }
}

function Sum(s: seq<real>): real decreases |s| { if |s| == 0 then 0.0 else s[0] + Sum(s[1..]) }
function TotalNotional(rows: seq<J>): real {
  Sum(seq(|rows|, i requires 0 <= i < |rows| => RowNotional(rows[i])))
}
function TotalRwaDelta(rows: seq<J>, S: real -> real): real {
  Sum(seq(|rows|, i requires 0 <= i < |rows| => Round2(RwaDeltaRaw(rows[i], S))))
}
function TotalCapitalFreed(rows: seq<J>, cet: real, S: real -> real): real {
  Sum(seq(|rows|, i requires 0 <= i < |rows| => Round2(CapitalFreedRaw(rows[i], cet, S))))
}
function TotalAnnualSaving(rows: seq<J>, cet: real, coc: real, S: real -> real): real {
  Sum(seq(|rows|, i requires 0 <= i < |rows| => Round2(AnnualSavingRaw(rows[i], cet, coc, S))))
}
function PortfolioBps(rows: seq<J>, cet: real, coc: real, S: real -> real): real {
  var tn := TotalNotional(rows);
  var ta := TotalAnnualSaving(rows, cet, coc, S);
  if tn > 0.0 then (ta / tn) * 10000.0 else 0.0
}
function VerdictOf(b: real): str { if b > 5.0 then U("MATERIAL") else if b > 1.0 then U("MODERATE") else U("IMMATERIAL") }

function Cet1(pp: Opt): real { ResolveReal(ResolveNum(ToNum(Prop(Params(pp), U("cet1_ratio"))), 0.125), 0.125) }
function Cost(pp: Opt): real { ResolveReal(ResolveNum(ToNum(Prop(Params(pp), U("cost_of_capital"))), 0.1), 0.1) }
predicate IsOutside(pp: Opt) {
  UnsafeNum(ResolveNum(ToNum(Prop(Params(pp), U("cet1_ratio"))), 0.125)) ||
  UnsafeNum(ResolveNum(ToNum(Prop(Params(pp), U("cost_of_capital"))), 0.1)) ||
  exists i | 0 <= i < |Positions(pp)| :: UnsafeNum(ResolveNum(ToNum(Field(Positions(pp)[i], U("notional_usd"))), 0.0))
}

opaque function Compute(pp: Opt, S: real -> real): Out {
  if ThrowsInput(pp) then Throws
  else if IsOutside(pp) then Outside
  else
    var rows0 := Positions(pp);
    var cet := Cet1(pp);
    var coc := Cost(pp);
    var ro := RowsOut(rows0, cet, coc, S);
    var tn := TotalNotional(rows0);
    var tr := TotalRwaDelta(rows0, S);
    var tc := TotalCapitalFreed(rows0, cet, S);
    var ta := TotalAnnualSaving(rows0, cet, coc, S);
    var pb := if tn > 0.0 then (ta / tn) * 10000.0 else 0.0;
    Result(Core(VerdictOf(pb), Round2(tn), Round2(tr), Round2(tc), Round2(ta), Round2(pb), cet, coc, ro))
}

method TwinCompute(pp: Opt, S: real -> real) returns (o: Out)
  ensures o.Throws? <==> ThrowsInput(pp)
  ensures o.Outside? <==> !ThrowsInput(pp) && IsOutside(pp)
  ensures o.Result? ==> o.c.verdict == (if PortfolioBps(Positions(pp), Cet1(pp), Cost(pp), S) > 5.0 then U("MATERIAL") else if PortfolioBps(Positions(pp), Cet1(pp), Cost(pp), S) > 1.0 then U("MODERATE") else U("IMMATERIAL"))
  ensures o.Result? ==> o.c.total_notional_usd == Round2(TotalNotional(Positions(pp)))
  ensures o.Result? ==> o.c.total_rwa_delta_usd == Round2(TotalRwaDelta(Positions(pp), S))
  ensures o.Result? ==> o.c.total_capital_freed == Round2(TotalCapitalFreed(Positions(pp), Cet1(pp), S))
  ensures o.Result? ==> o.c.total_annual_saving == Round2(TotalAnnualSaving(Positions(pp), Cet1(pp), Cost(pp), S))
  ensures o.Result? ==> o.c.portfolio_bps == Round2(PortfolioBps(Positions(pp), Cet1(pp), Cost(pp), S))
  ensures o.Result? ==> o.c.cet1_ratio == ResolveReal(ResolveNum(ToNum(Prop(Params(pp), U("cet1_ratio"))), 0.125), 0.125)
  ensures o.Result? ==> o.c.cost_of_capital == ResolveReal(ResolveNum(ToNum(Prop(Params(pp), U("cost_of_capital"))), 0.1), 0.1)
  ensures o.Result? ==> |o.c.rows| == |Positions(pp)|
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].instrument == RowInstrument(Positions(pp)[i])
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].notional_usd == RowNotional(Positions(pp)[i])
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].settlement_type == RowSettlement(Positions(pp)[i])
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].asset_class == AssetClassOf(Positions(pp)[i])
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].rating == RowRating(Positions(pp)[i])
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].risk_weight == RiskWeightOf(Positions(pp)[i])
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].settle_days == SettleDaysOf(RowSettlement(Positions(pp)[i]))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].pfe_legacy_usd == Round2(PfeRaw(Positions(pp)[i], S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].ead_legacy_usd == Round2(EadRaw(Positions(pp)[i], S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].rwa_legacy_usd == Round2(RwaRaw(Positions(pp)[i], S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].capital_legacy_usd == Round2(CapitalRaw(Positions(pp)[i], Cet1(pp), S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].ead_atomic_usd == 0.0
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].rwa_delta_usd == Round2(RwaDeltaRaw(Positions(pp)[i], S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].capital_freed_usd == Round2(CapitalFreedRaw(Positions(pp)[i], Cet1(pp), S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].annual_saving_usd == Round2(AnnualSavingRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].saving_bps == Round2(BpsRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S))
  ensures o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].flags == ((if BpsRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S) > 5.0 then [U("MATERIAL_CAPITAL_SAVING")] else []) + (if BpsRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S) < 1.0 then [U("IMMATERIAL_SAVING")] else []) + (if HasSco60(RowInstrument(Positions(pp)[i])) then [U("BCBS_SCO60_TREATMENT_FLAGGED")] else []))
{
  reveal Compute();
  o := Compute(pp, S);
  if o.Result? {
    RowsOutOK(Positions(pp), Cet1(pp), Cost(pp), S);
  }
}

method TwinComputeFull(pp: Opt, S: real -> real) returns (o: Out) {
  o := TwinCompute(pp, S);
}

method AssertSpec(pp: Opt, S: real -> real) {
  hide *;
  var o := TwinCompute(pp, S);
  assert o.Throws? <==> ThrowsInput(pp);
  assert o.Outside? <==> !ThrowsInput(pp) && IsOutside(pp);
  assert o.Result? ==> o.c.verdict == (if PortfolioBps(Positions(pp), Cet1(pp), Cost(pp), S) > 5.0 then U("MATERIAL") else if PortfolioBps(Positions(pp), Cet1(pp), Cost(pp), S) > 1.0 then U("MODERATE") else U("IMMATERIAL"));
  assert o.Result? ==> o.c.total_notional_usd == Round2(TotalNotional(Positions(pp)));
  assert o.Result? ==> o.c.total_rwa_delta_usd == Round2(TotalRwaDelta(Positions(pp), S));
  assert o.Result? ==> o.c.total_capital_freed == Round2(TotalCapitalFreed(Positions(pp), Cet1(pp), S));
  assert o.Result? ==> o.c.total_annual_saving == Round2(TotalAnnualSaving(Positions(pp), Cet1(pp), Cost(pp), S));
  assert o.Result? ==> o.c.portfolio_bps == Round2(PortfolioBps(Positions(pp), Cet1(pp), Cost(pp), S));
  assert o.Result? ==> o.c.cet1_ratio == ResolveReal(ResolveNum(ToNum(Prop(Params(pp), U("cet1_ratio"))), 0.125), 0.125);
  assert o.Result? ==> o.c.cost_of_capital == ResolveReal(ResolveNum(ToNum(Prop(Params(pp), U("cost_of_capital"))), 0.1), 0.1);
  assert o.Result? ==> |o.c.rows| == |Positions(pp)|;
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].instrument == RowInstrument(Positions(pp)[i]);
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].notional_usd == RowNotional(Positions(pp)[i]);
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].settlement_type == RowSettlement(Positions(pp)[i]);
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].asset_class == AssetClassOf(Positions(pp)[i]);
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].rating == RowRating(Positions(pp)[i]);
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].risk_weight == RiskWeightOf(Positions(pp)[i]);
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].settle_days == SettleDaysOf(RowSettlement(Positions(pp)[i]));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].pfe_legacy_usd == Round2(PfeRaw(Positions(pp)[i], S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].ead_legacy_usd == Round2(EadRaw(Positions(pp)[i], S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].rwa_legacy_usd == Round2(RwaRaw(Positions(pp)[i], S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].capital_legacy_usd == Round2(CapitalRaw(Positions(pp)[i], Cet1(pp), S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].ead_atomic_usd == 0.0;
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].rwa_delta_usd == Round2(RwaDeltaRaw(Positions(pp)[i], S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].capital_freed_usd == Round2(CapitalFreedRaw(Positions(pp)[i], Cet1(pp), S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].annual_saving_usd == Round2(AnnualSavingRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].saving_bps == Round2(BpsRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S));
  assert o.Result? ==> forall i | 0 <= i < |Positions(pp)| && i < |o.c.rows| :: o.c.rows[i].flags == ((if BpsRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S) > 5.0 then [U("MATERIAL_CAPITAL_SAVING")] else []) + (if BpsRaw(Positions(pp)[i], Cet1(pp), Cost(pp), S) < 1.0 then [U("IMMATERIAL_SAVING")] else []) + (if HasSco60(RowInstrument(Positions(pp)[i])) then [U("BCBS_SCO60_TREATMENT_FLAGGED")] else []));
}

// ---- witnesses ----

lemma NoSub2(s: str, p: str)
  requires |p| >= 2
  requires forall st | 0 <= st <= |s| - |p| :: s[st] != p[0] || s[st + 1] != p[1]
  ensures !HasSub(s, p)
{
  if HasSub(s, p) {
    var st :| 0 <= st <= |s| - |p| && PrefixAt(s, p, st);
    assert s[st + 0] == p[0] && s[st + 1] == p[1];
  }
}

lemma WitnessRules()
  ensures RowRating(JObj([])) == U("unrated") && RowSettlement(JObj([])) == U("t2") && RowInstrument(JObj([])) == [] && RowNotional(JObj([])) == 0.0
  ensures SettleDaysOf(U("t0")) == 0 && SettleDaysOf(U("bilateral_repo")) == 2 && SettleDaysOf(U("unknown")) == 2
  ensures Round2(1.005) == 1.01 && Round2(-1.005) == -1.01 && Round2(0.0) == 0.0
{ }
lemma WitnessAssetClass()
  ensures AssetClassOf(JObj([(U("instrument"), JStr(U("equity index swap")))])) == U("ir")
  ensures AssetClassOf(JObj([(U("instrument"), JStr(U("credit default swap")))])) == U("ir")
  ensures AssetClassOf(JObj([(U("instrument"), JStr(U("tokenized money market fund")))])) == U("simplified")
  ensures HasSco60(U("tokenized money market fund")) && !HasSco60(U("equity index swap"))
{
  var s1 := U("equity index swap");
  assert Lower(s1) == s1;
  assert PrefixAt(s1, U("swap"), 13);
  assert HasSub(s1, U("swap"));
  NoSub2(s1, U("token"));
  NoSub2(s1, U("dlr"));
  assert forall st | 0 <= st < |s1| :: s1[st] != U("on")[0];
  if HasOnChain(s1) {
    var st :| 0 <= st < |s1| && OnChainAt(s1, st);
    assert s1[st + 0] == U("on")[0];
  }

  var s2 := U("credit default swap");
  assert Lower(s2) == s2;
  assert PrefixAt(s2, U("swap"), 15);
  assert HasSub(s2, U("swap"));

  var s3 := U("tokenized money market fund");
  assert Lower(s3) == s3;
  assert PrefixAt(s3, U("token"), 0);
  assert HasSub(s3, U("token"));
  NoSub2(s3, U("ir"));
  NoSub2(s3, U("interest rate"));
  NoSub2(s3, U("swap"));
  NoSub2(s3, U("irs"));
  NoSub2(s3, U("swaption"));
  NoSub2(s3, U("cap "));
  NoSub2(s3, U("floor "));
  NoSub2(s3, U("fra "));
  NoSub2(s3, U("fx"));
  NoSub2(s3, U("forex"));
  NoSub2(s3, U("foreign exchange"));
  NoSub2(s3, U("ccy"));
  assert forall st | 0 <= st < |s3| :: s3[st] != U("cross")[0];
  if HasCross(s3) {
    var st :| 0 <= st < |s3| && CrossAt(s3, st);
    assert s3[st + 0] == U("cross")[0];
  }
  NoSub2(s3, U("equit"));
  NoSub2(s3, U("stock"));
  NoSub2(s3, U("share"));
  NoSub2(s3, U("equity"));
  NoSub2(s3, U("credit"));
  NoSub2(s3, U("cds"));
  NoSub2(s3, U("cls"));
  NoSub2(s3, U("bond"));
  NoSub2(s3, U("comm"));
  NoSub2(s3, U("oil"));
  NoSub2(s3, U("gold"));
  NoSub2(s3, U("metal"));
  NoSub2(s3, U("agri"));
}
lemma WitnessNumbers()
  ensures ToNum(Some(JStr(U("1e3")))) == NFin(1000.0)
  ensures ToNum(Some(JStr(U("0x10")))) == NFin(16.0)
  ensures ToNum(Some(JArr([JNum(5.0, U("5"))]))) == NFin(5.0)
  ensures ToNum(Some(JStr(U("Infinity")))) == NPosInf && ToNum(Some(JStr(U("-Infinity")))) == NNegInf
  ensures ResolveNum(ToNum(Some(JNum(0.0, U("0")))), 0.125) == NFin(0.125)
{
  var s := U("1e3");
  assert Trim(s) == s;
  assert DigitsEnd(s, 0) == 1;
  assert DigitsEnd(s, 2) == 3;
  assert AccumDigits(s, 0, 1, 0) == 1;
  assert AccumDigits(s, 2, 3, 0) == 3;
  assert Pow10Pos(0) == 1.0 && Pow10Pos(1) == 10.0 && Pow10Pos(2) == 100.0 && Pow10Pos(3) == 1000.0;
  assert ParseDecimal(s) == NFin(1000.0);
}

function ConstZero(x: real): real { 0.0 }
function ConstSqrt2Over252(x: real): real { 0.0890870806374748 }

lemma SumOne()
  ensures forall s: seq<real> | |s| == 1 :: Sum(s) == s[0]
{
  forall s: seq<real> | |s| == 1
    ensures Sum(s) == s[0]
  {
    assert s[1..] == [];
  }
}

lemma WitnessMinimal()
  ensures var row := JObj([
    (U("instrument"), JStr(U("IR Swap 5Y"))),
    (U("notional_usd"), JNum(10000000.0, U("10000000"))),
    (U("rating"), JStr(U("aaa"))),
    (U("settlement_type"), JStr(U("t0")))
  ]);
  var pp := Some(JObj([
    (U("positions"), JArr([row])),
    (U("cet1_ratio"), JNum(0.125, U("0.125"))),
    (U("cost_of_capital"), JNum(0.1, U("0.1")))
  ]));
  var o := Compute(pp, ConstZero);
  o.Result? &&
  o.c.verdict == U("IMMATERIAL") &&
  o.c.total_notional_usd == 10000000.0 &&
  o.c.total_rwa_delta_usd == 0.0 &&
  o.c.total_capital_freed == 0.0 &&
  o.c.total_annual_saving == 0.0 &&
  o.c.portfolio_bps == 0.0 &&
  o.c.cet1_ratio == 0.125 &&
  o.c.cost_of_capital == 0.1 &&
  |o.c.rows| == 1 &&
  o.c.rows[0].asset_class == U("ir") &&
  o.c.rows[0].risk_weight == 0.2 &&
  o.c.rows[0].settle_days == 0 &&
  o.c.rows[0].flags == [U("IMMATERIAL_SAVING")]
{
  reveal Compute();
  var row := JObj([
    (U("instrument"), JStr(U("IR Swap 5Y"))),
    (U("notional_usd"), JNum(10000000.0, U("10000000"))),
    (U("rating"), JStr(U("aaa"))),
    (U("settlement_type"), JStr(U("t0")))
  ]);
  var pp := Some(JObj([
    (U("positions"), JArr([row])),
    (U("cet1_ratio"), JNum(0.125, U("0.125"))),
    (U("cost_of_capital"), JNum(0.1, U("0.1")))
  ]));
  assert Positions(pp) == [row];
  assert Find(pp.v.o[1..], U("cet1_ratio")) == Some(JNum(0.125, U("0.125")));
  assert Find(pp.v.o, U("cet1_ratio")) == Some(JNum(0.125, U("0.125")));
  assert Find(pp.v.o[2..], U("cost_of_capital")) == Some(JNum(0.1, U("0.1")));
  assert Find(pp.v.o[1..], U("cost_of_capital")) == Some(JNum(0.1, U("0.1")));
  assert Find(pp.v.o, U("cost_of_capital")) == Some(JNum(0.1, U("0.1")));
  assert Find(row.o[1..], U("notional_usd")) == Some(JNum(10000000.0, U("10000000")));
  assert Find(row.o, U("notional_usd")) == Some(JNum(10000000.0, U("10000000")));
  assert RowNotional(row) == 10000000.0;
  assert Find(row.o[1..], U("rating")) == Some(JStr(U("aaa")));
  assert Find(row.o[2..], U("settlement_type")) == Some(JStr(U("t0")));
  assert Find(row.o[3..], U("collateralised")) == None;
  assert Find(row.o[2..], U("collateralised")) == None;
  assert Find(row.o[1..], U("collateralised")) == None;
  assert Find(row.o, U("collateralised")) == None;
  assert !RowThrows(row);
  assert !ThrowsInput(pp);
  assert !IsOutside(pp);
  assert Cet1(pp) == 0.125 && Cost(pp) == 0.1;
  var n := Lower(U("IR Swap 5Y"));
  assert n == U("ir swap 5y");
  assert PrefixAt(n, U("ir"), 0);
  assert HasSub(n, U("ir"));
  assert AssetClassOf(row) == U("ir");
  assert RowRating(row) == U("aaa") && RiskWeightOf(row) == 0.2;
  assert RowSettlement(row) == U("t0") && SettleDaysOf(U("t0")) == 0;
  NoSub2(n, U("token"));
  NoSub2(n, U("dlr"));
  assert forall st | 0 <= st < |n| :: n[st] != U("on")[0];
  if HasOnChain(n) {
    var st :| 0 <= st < |n| && OnChainAt(n, st);
    assert n[st + 0] == U("on")[0];
  }
  assert !HasSco60(U("IR Swap 5Y"));
  assert RowOf(row, 0.125, 0.1, ConstZero).flags == [U("IMMATERIAL_SAVING")];
  SumOne();
  assert TotalNotional([row]) == 10000000.0;
  assert (10000000.0 * 100.0).Floor == 1000000000;
  assert Round2(10000000.0) == 10000000.0;
  assert TotalRwaDelta([row], ConstZero) == 0.0;
  assert TotalCapitalFreed([row], 0.125, ConstZero) == 0.0;
  assert TotalAnnualSaving([row], 0.125, 0.1, ConstZero) == 0.0;
}

lemma WitnessBilateralRepo()
  ensures var row := JObj([
    (U("instrument"), JStr(U("equity index swap"))),
    (U("notional_usd"), JNum(10000000.0, U("10000000"))),
    (U("rating"), JStr(U("unrated"))),
    (U("settlement_type"), JStr(U("bilateral_repo")))
  ]);
  var pp := Some(JObj([
    (U("positions"), JArr([row])),
    (U("cet1_ratio"), JNum(0.125, U("0.125"))),
    (U("cost_of_capital"), JNum(0.1, U("0.1")))
  ]));
  var o := Compute(pp, ConstSqrt2Over252);
  o.Result? &&
  o.c.verdict == U("MATERIAL") &&
  o.c.total_notional_usd == 10000000.0 &&
  o.c.total_rwa_delta_usd == 812472.19 &&
  o.c.total_capital_freed == 101559.02 &&
  o.c.total_annual_saving == 10155.9 &&
  o.c.portfolio_bps == 10.16 &&
  |o.c.rows| == 1 &&
  o.c.rows[0].asset_class == U("ir") &&
  o.c.rows[0].risk_weight == 1.0 &&
  o.c.rows[0].settle_days == 2 &&
  o.c.rows[0].flags == [U("MATERIAL_CAPITAL_SAVING")]
{
  reveal Compute();
  var row := JObj([
    (U("instrument"), JStr(U("equity index swap"))),
    (U("notional_usd"), JNum(10000000.0, U("10000000"))),
    (U("rating"), JStr(U("unrated"))),
    (U("settlement_type"), JStr(U("bilateral_repo")))
  ]);
  var pp := Some(JObj([
    (U("positions"), JArr([row])),
    (U("cet1_ratio"), JNum(0.125, U("0.125"))),
    (U("cost_of_capital"), JNum(0.1, U("0.1")))
  ]));
  assert Positions(pp) == [row];
  assert Find(pp.v.o[1..], U("cet1_ratio")) == Some(JNum(0.125, U("0.125")));
  assert Find(pp.v.o, U("cet1_ratio")) == Some(JNum(0.125, U("0.125")));
  assert Find(pp.v.o[2..], U("cost_of_capital")) == Some(JNum(0.1, U("0.1")));
  assert Find(pp.v.o[1..], U("cost_of_capital")) == Some(JNum(0.1, U("0.1")));
  assert Find(pp.v.o, U("cost_of_capital")) == Some(JNum(0.1, U("0.1")));
  assert Find(row.o[1..], U("notional_usd")) == Some(JNum(10000000.0, U("10000000")));
  assert Find(row.o, U("notional_usd")) == Some(JNum(10000000.0, U("10000000")));
  assert RowNotional(row) == 10000000.0;
  assert Find(row.o[1..], U("rating")) == Some(JStr(U("unrated")));
  assert Find(row.o[2..], U("settlement_type")) == Some(JStr(U("bilateral_repo")));
  assert Find(row.o[3..], U("collateralised")) == None;
  assert Find(row.o[2..], U("collateralised")) == None;
  assert Find(row.o[1..], U("collateralised")) == None;
  assert Find(row.o, U("collateralised")) == None;
  assert !RowThrows(row);
  assert !ThrowsInput(pp);
  assert !IsOutside(pp);
  assert Cet1(pp) == 0.125 && Cost(pp) == 0.1;
  var n := U("equity index swap");
  assert Lower(n) == n;
  assert PrefixAt(n, U("swap"), 13);
  assert HasSub(n, U("swap"));
  assert AssetClassOf(row) == U("ir");
  assert RowRating(row) == U("unrated") && RiskWeightOf(row) == 1.0;
  assert RowSettlement(row) == U("bilateral_repo") && SettleDaysOf(U("bilateral_repo")) == 2;
  NoSub2(n, U("token"));
  NoSub2(n, U("dlr"));
  assert forall st | 0 <= st < |n| :: n[st] != U("on")[0];
  if HasOnChain(n) {
    var st :| 0 <= st < |n| && OnChainAt(n, st);
    assert n[st + 0] == U("on")[0];
  }
  assert !HasSco60(n);
  assert PfeRaw(row, ConstSqrt2Over252) == 8908.70806374748;
  assert EadRaw(row, ConstSqrt2Over252) == 812472.191289246472;
  assert RwaRaw(row, ConstSqrt2Over252) == 812472.191289246472;
  assert (812472.191289246472 * 100.0).Floor == 81247219;
  assert Round2(RwaDeltaRaw(row, ConstSqrt2Over252)) == 812472.19;
  assert CapitalRaw(row, 0.125, ConstSqrt2Over252) == 101559.023911155809;
  assert (101559.023911155809 * 100.0).Floor == 10155902;
  assert Round2(CapitalFreedRaw(row, 0.125, ConstSqrt2Over252)) == 101559.02;
  assert AnnualRaw(row, 0.125, 0.1, ConstSqrt2Over252) == 10155.9023911155809;
  assert (10155.9023911155809 * 100.0).Floor == 1015590;
  assert Round2(AnnualSavingRaw(row, 0.125, 0.1, ConstSqrt2Over252)) == 10155.9;
  assert BpsRaw(row, 0.125, 0.1, ConstSqrt2Over252) == 10.1559023911155809;
  assert (10.1559023911155809 * 100.0).Floor == 1015;
  assert Round2(BpsRaw(row, 0.125, 0.1, ConstSqrt2Over252)) == 10.16;
  assert RowOf(row, 0.125, 0.1, ConstSqrt2Over252).flags == [U("MATERIAL_CAPITAL_SAVING")];
  SumOne();
  assert TotalNotional([row]) == 10000000.0;
  assert (10000000.0 * 100.0).Floor == 1000000000;
  assert Round2(10000000.0) == 10000000.0;
  assert TotalRwaDelta([row], ConstSqrt2Over252) == 812472.19;
  assert (812472.19 * 100.0).Floor == 81247219;
  assert Round2(812472.19) == 812472.19;
  assert TotalCapitalFreed([row], 0.125, ConstSqrt2Over252) == 101559.02;
  assert (101559.02 * 100.0).Floor == 10155902;
  assert Round2(101559.02) == 101559.02;
  assert TotalAnnualSaving([row], 0.125, 0.1, ConstSqrt2Over252) == 10155.9;
  assert (10155.9 * 100.0).Floor == 1015590;
  assert Round2(10155.9) == 10155.9;
  assert PortfolioBps([row], 0.125, 0.1, ConstSqrt2Over252) == 10.1559;
  assert (10.1559 * 100.0).Floor == 1015;
  assert Round2(PortfolioBps([row], 0.125, 0.1, ConstSqrt2Over252)) == 10.16;
}
