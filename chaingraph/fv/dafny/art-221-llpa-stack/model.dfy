// Dafny model of compute() for art-221-llpa-stack (output_payload and compliance_flags).
// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
// num is Number() on a string and is a parameter. Money values are exact reals.

type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
datatype NumR = NotFinite | Finite(r: real)
datatype Comp = Comp(name: str, value: real)
datatype Out = Threw | Result(base: real, feature: real, waiver: real, eligible: bool, total: real, components: seq<Comp>,
  ficoBand: str, ltvBand: str, tableVersion: str, tableSource: str, basis: str, piiNote: str, flags: seq<str>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const BASE: seq<seq<real>> := [
  [3.500, 3.500, 3.500, 3.500, 3.500, 3.500, 3.500, 3.500, 3.500],
  [2.500, 2.500, 2.500, 2.500, 3.000, 3.250, 3.250, 3.500, 3.750],
  [1.500, 1.500, 1.500, 1.750, 2.500, 2.750, 2.750, 3.000, 3.250],
  [1.000, 1.000, 1.000, 1.250, 1.750, 2.000, 2.000, 2.250, 2.750],
  [0.500, 0.500, 0.500, 0.750, 1.000, 1.250, 1.500, 1.750, 2.500],
  [0.250, 0.250, 0.500, 0.500, 0.750, 1.000, 1.250, 1.500, 2.000],
  [0.000, 0.000, 0.250, 0.250, 0.250, 0.500, 0.750, 1.000, 1.500],
  [0.000, 0.000, 0.000, 0.000, 0.000, 0.250, 0.250, 0.500, 0.750]]
const CASHOUT: seq<seq<real>> := [
  [2.000, 2.000, 2.000, 2.000, 2.000, 2.000, 2.000, 2.000, 2.000],
  [1.750, 1.750, 1.750, 1.750, 2.000, 2.250, 2.250, 2.500, 2.500],
  [1.000, 1.000, 1.000, 1.250, 1.500, 1.750, 1.750, 2.000, 2.000],
  [0.625, 0.625, 0.625, 0.875, 1.000, 1.250, 1.250, 1.500, 1.500],
  [0.375, 0.375, 0.375, 0.625, 0.750, 1.000, 1.000, 1.250, 1.250],
  [0.250, 0.250, 0.375, 0.375, 0.500, 0.750, 0.750, 1.000, 1.000],
  [0.125, 0.125, 0.125, 0.250, 0.250, 0.500, 0.500, 0.750, 0.750],
  [0.000, 0.000, 0.000, 0.000, 0.250, 0.500, 0.500, 0.750, 0.750]]
const SECOND: seq<seq<real>> := [
  [3.125, 3.125, 3.125, 3.125, 3.375, 3.375, 3.625, 3.875, 4.125],
  [2.875, 2.875, 2.875, 2.875, 3.125, 3.125, 3.375, 3.625, 3.875],
  [1.875, 1.875, 1.875, 2.125, 2.375, 2.625, 2.875, 3.125, 3.375],
  [1.375, 1.375, 1.375, 1.625, 1.875, 2.125, 2.125, 2.375, 2.625],
  [0.875, 0.875, 0.875, 1.125, 1.375, 1.625, 1.875, 2.125, 2.375],
  [0.625, 0.625, 0.875, 0.875, 1.125, 1.375, 1.625, 1.875, 2.375],
  [0.375, 0.375, 0.625, 0.625, 0.625, 0.875, 1.125, 1.375, 1.875],
  [0.125, 0.125, 0.125, 0.125, 0.375, 0.625, 0.875, 1.125, 1.375]]
const INVEST: seq<seq<real>> := [
  [3.375, 3.375, 3.375, 3.375, 3.625, 3.625, 3.875, 4.125, 4.125],
  [2.625, 2.625, 2.625, 2.875, 3.125, 3.375, 3.875, 4.125, 4.125],
  [2.125, 2.125, 2.125, 2.375, 2.625, 2.875, 3.375, 3.625, 3.875],
  [1.625, 1.625, 1.625, 1.875, 2.125, 2.375, 2.625, 2.875, 3.375],
  [1.125, 1.125, 1.125, 1.375, 1.625, 1.875, 2.125, 2.375, 2.875],
  [0.875, 0.875, 1.125, 1.125, 1.375, 1.625, 1.875, 2.125, 2.625],
  [0.625, 0.625, 0.875, 0.875, 0.875, 1.125, 1.375, 1.625, 2.125],
  [0.375, 0.375, 0.375, 0.375, 0.625, 0.875, 1.125, 1.375, 1.875]]
const CONDO: seq<real> := [0.000, 0.000, 0.000, 0.000, 0.000, 0.750, 0.750, 0.750, 0.750]
const SUBORD: seq<real> := [0.000, 0.000, 0.125, 0.250, 0.500, 0.500, 0.500, 0.500, 0.500]

const FICO_LABELS: seq<str> := [U("<620"), U("620-639"), U("640-659"), U("660-679"), U("680-699"), U("700-719"), U("720-739"), U("740+")]
const LTV_LABELS: seq<str> := [U("<=60"), U("60-65"), U("65-70"), U("70-75"), U("75-80"), U("80-85"), U("85-90"), U("90-95"), U(">95")]

// ---- Input coercion ----

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) and Number(x) throw a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// safeNum(v, def)
function SafeNum(v: Opt, def: real, num: str -> NumR): real {
  if v.None? then def
  else match v.v
    case JNull => 0.0
    case JBool(b) => if b then 1.0 else 0.0
    case JNum(r, _) => r
    case JStr(s) => if num(s).Finite? then num(s).r else def
    case JArr(_) => if num(ToStr(v.v)).Finite? then num(ToStr(v.v)).r else def
    case JObj(_) => def
}
// ASCII lower case. No other character lower-cases into the words the tool compares with.
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Word(v: Opt, def: string): str { Lower(if Truthy(v) then ToStr(v.v) else U(def)) }

// ---- compute ----

function Round(x: real): real { (x + 0.5).Floor as real }
opaque function R4(v: real): real { Round(v * 10000.0) / 10000.0 }
function Min(a: real, b: real): real { if a < b then a else b }
function Max(a: real, b: real): real { if a > b then a else b }

function FicoBand(f: real): int { if f < 620.0 then 0 else if f <= 639.0 then 1 else if f <= 659.0 then 2 else if f <= 679.0 then 3 else if f <= 699.0 then 4 else if f <= 719.0 then 5 else if f <= 739.0 then 6 else 7 }
function LtvBand(l: real): int { if l <= 60.0 then 0 else if l <= 65.0 then 1 else if l <= 70.0 then 2 else if l <= 75.0 then 3 else if l <= 80.0 then 4 else if l <= 85.0 then 5 else if l <= 90.0 then 6 else if l <= 95.0 then 7 else 8 }

datatype In = In(fico: real, ltv: real, purpose: str, occupancy: str, prop: str, subord: bool, fthb: bool, ami: real)
opaque function Read(pp: Opt, num: str -> NumR): In {
  var p := if Truthy(pp) then pp else Some(JObj([]));
  In(Max(300.0, Min(850.0, Round(SafeNum(Prop(p, U("fico_score")), 0.0, num)))),
     Max(0.0, Min(100.0, SafeNum(Prop(p, U("ltv_pct")), 0.0, num))),
     Word(Prop(p, U("loan_purpose")), "purchase"), Word(Prop(p, U("occupancy_type")), "primary"), Word(Prop(p, U("property_type")), "sfr"),
     Truthy(Prop(p, U("subordinate_financing"))), Truthy(Prop(p, U("first_time_buyer"))), SafeNum(Prop(p, U("ami_pct")), 100.0, num))
}
opaque predicate ReadThrows(pp: Opt) {
  var p := if Truthy(pp) then pp else Some(JObj([]));
  NumThrows(Prop(p, U("fico_score"))) || NumThrows(Prop(p, U("ltv_pct"))) || NumThrows(Prop(p, U("ami_pct")))
  || WordThrows(Prop(p, U("loan_purpose"))) || WordThrows(Prop(p, U("occupancy_type"))) || WordThrows(Prop(p, U("property_type")))
}
predicate NumThrows(v: Opt) { v.Some? && Throws(v.v) }
predicate WordThrows(v: Opt) { Truthy(v) && Throws(v.v) }

opaque function Calc(i: In): Out {
  var fb := FicoBand(i.fico);
  var lb := LtvBand(i.ltv);
  var cash := i.purpose == U("cash_out_refi");
  var cashComp := [Comp(U("Cash-out refi surcharge"), CASHOUT[fb][lb])];
  var base := if i.occupancy == U("second_home") then SECOND[fb][lb] else if i.occupancy == U("investment") then INVEST[fb][lb] else BASE[fb][lb];
  // The tool adds the cash-out surcharge before looking at occupancy. Second home then discards it,
  // investment discards it and adds it once again, and every other occupancy adds it a second time.
  var f1 := if !cash || i.occupancy == U("second_home") then 0.0 else if i.occupancy == U("investment") then CASHOUT[fb][lb] else CASHOUT[fb][lb] + CASHOUT[fb][lb];
  var c1 := if i.occupancy == U("second_home") then [Comp(U("2nd home LLPA (combined)"), base)]
            else if i.occupancy == U("investment") then [Comp(U("Investment property LLPA (combined)"), base)] + (if cash then cashComp else [])
            else (if cash then cashComp else []) + [Comp(U("Base LLPA (primary)"), base)] + (if cash then cashComp else []);
  var condo := if i.prop == U("condo") then CONDO[lb] else 0.0;
  var c2 := c1 + (if condo > 0.0 then [Comp(U("Condo surcharge"), condo)] else []);
  var sub := if i.subord then SUBORD[lb] else 0.0;
  var c3 := c2 + (if sub > 0.0 then [Comp(U("Subordinate financing surcharge"), sub)] else []);
  var feature := f1 + condo + sub;
  var gross := R4(base + feature);
  var eligible := i.fthb && i.ami <= 100.0 && i.occupancy == U("primary") && !cash;
  var waiver := if eligible then Min(gross, 1.750) else 0.0;
  var net := if eligible then R4(gross - waiver) else gross;
  var total := if net < 0.0 then 0.0 else net;
  var c4 := c3 + (if eligible then [Comp(U("FTHB AMI waiver (SEL-2023-07)"), -R4(waiver))] else []);
  var flags := (if i.fico == 0.0 then [U("FICO_MISSING")] else []) + (if i.ltv == 0.0 then [U("LTV_MISSING")] else [])
    + (if i.fico < 620.0 then [U("FICO_BELOW_DU_MINIMUM")] else []) + (if i.ltv > 97.0 then [U("LTV_EXCEEDS_97PCT")] else [])
    + (if i.ltv > 95.0 && cash then [U("CASHOUT_MAX_LTV_80_VERIFY")] else [])
    + (if i.ltv > 80.0 && i.occupancy == U("investment") then [U("INVESTMENT_MAX_LTV_80_VERIFY")] else []);
  Result(R4(base), R4(feature), R4(waiver), eligible, total, c4, FICO_LABELS[fb], LTV_LABELS[lb],
    U("FNM-LLPA-2025-11-01"), U("Fannie Mae LLPA Matrix effective 2025-11-01 (fanniemae.com; public)"), U("12 USC 4501 (FHFA charter); Fannie Mae Selling Guide B3-4.1-02; SEL-2023-07 FTHB waiver"), U("All inputs processed locally in your browser. No data is transmitted."), flags)
}
opaque function Compute(pp: Opt, num: str -> NumR): Out { if ReadThrows(pp) then Threw else Calc(Read(pp, num)) }

// ---- Specification ----

// The bands stated as intervals.
predicate InFicoBand(f: real, b: int) {
  0 <= b < 8 && (b == 0 ==> f < 620.0) && (b == 7 ==> f > 739.0)
  && (0 < b < 7 ==> (600 + 20 * b) as real <= f <= (619 + 20 * b) as real)
}
predicate InLtvBand(l: real, b: int) {
  0 <= b < 9 && (b == 0 ==> l <= 60.0) && (b == 8 ==> l > 95.0) && (0 < b < 8 ==> (55 + 5 * b) as real < l <= (60 + 5 * b) as real)
}
predicate Whole(f: real) { f == f.Floor as real }
opaque predicate SEligible(i: In) { i.fthb && i.ami <= 100.0 && i.occupancy == U("primary") && i.purpose != U("cash_out_refi") }
opaque function SGrid(i: In, fb: int, lb: int): real requires 0 <= fb < 8 && 0 <= lb < 9 {
  if i.occupancy == U("second_home") then SECOND[fb][lb] else if i.occupancy == U("investment") then INVEST[fb][lb] else BASE[fb][lb]
}
opaque function SFeature(i: In, fb: int, lb: int): real requires 0 <= fb < 8 && 0 <= lb < 9 {
  (if i.purpose != U("cash_out_refi") || i.occupancy == U("second_home") then 0.0 else (if i.occupancy == U("investment") then 1.0 else 2.0) * CASHOUT[fb][lb])
  + (if i.prop == U("condo") then CONDO[lb] else 0.0) + (if i.subord then SUBORD[lb] else 0.0)
}
function Sum(c: seq<Comp>): real { if |c| == 0 then 0.0 else c[0].value + Sum(c[1..]) }

// Integer FICO scores fall in exactly the band of the interval statement.
lemma Bands(f: real, l: real)
  requires Whole(f)
  ensures InFicoBand(f, FicoBand(f)) && InLtvBand(l, LtvBand(l))
{
}
lemma Words()
  ensures U("second_home") != U("investment") && U("primary") != U("second_home") && U("primary") != U("investment")
{
  assert |U("second_home")| == 11 && |U("investment")| == 10 && |U("primary")| == 7;
}

// The contract of TwinCompute is proved in the lemmas below, one group each, with the definitions revealed only where needed.
lemma Entry(pp: Opt, num: str -> NumR)
  ensures Compute(pp, num).Threw? <==> ReadThrows(pp)
  ensures !ReadThrows(pp) ==> Compute(pp, num) == Calc(Read(pp, num))
{
  reveal Compute(), Calc();
}
lemma ReadBounds(pp: Opt, num: str -> NumR)
  ensures 300.0 <= Read(pp, num).fico <= 850.0 && Whole(Read(pp, num).fico) && 0.0 <= Read(pp, num).ltv <= 100.0
{
  reveal Read();
  var r := SafeNum(Prop(if Truthy(pp) then pp else Some(JObj([])), U("fico_score")), 0.0, num);
  var x := Round(r);
  assert x == x.Floor as real;
}
lemma RoundZero()
  ensures R4(0.0) == 0.0
{
  reveal R4();
}
lemma CellProps(i: In, fb: int, lb: int)
  requires fb == FicoBand(i.fico) && lb == LtvBand(i.ltv)
  requires 0 <= fb < 8 && 0 <= lb < 9
  ensures Calc(i).Result?
  ensures Calc(i).ficoBand == FICO_LABELS[fb] && Calc(i).ltvBand == LTV_LABELS[lb]
  ensures Calc(i).base == R4(SGrid(i, fb, lb)) && Calc(i).feature == R4(SFeature(i, fb, lb))
{
  reveal Calc(), SGrid(), SFeature();
  Words();
}
lemma TotalProps(i: In, fb: int, lb: int)
  requires fb == FicoBand(i.fico) && lb == LtvBand(i.ltv)
  requires 0 <= fb < 8 && 0 <= lb < 9
  ensures Calc(i).Result? && Calc(i).eligible == SEligible(i) && Calc(i).total >= 0.0
  ensures var gross := R4(SGrid(i, fb, lb) + SFeature(i, fb, lb)); Calc(i).waiver == R4(if SEligible(i) then Min(gross, 1.75) else 0.0) && Calc(i).total == Max(0.0, if SEligible(i) then R4(gross - Min(gross, 1.75)) else gross)
{
  reveal Calc(), SGrid(), SFeature(), SEligible();
  RoundZero();
  Words();
}
lemma MoneyProps(i: In)
  requires Whole(i.fico)
  ensures Calc(i).Result?
  ensures var o := Calc(i); exists fb, lb :: (InFicoBand(i.fico, fb) && InLtvBand(i.ltv, lb) && o.ficoBand == FICO_LABELS[fb] && o.ltvBand == LTV_LABELS[lb] && o.base == R4(SGrid(i, fb, lb)) && o.feature == R4(SFeature(i, fb, lb)) && (var gross := R4(SGrid(i, fb, lb) + SFeature(i, fb, lb)); o.waiver == R4(if SEligible(i) then Min(gross, 1.75) else 0.0) && o.total == Max(0.0, if SEligible(i) then R4(gross - Min(gross, 1.75)) else gross)))
  ensures Calc(i).eligible == SEligible(i) && Calc(i).total >= 0.0
{
  Bands(i.fico, i.ltv);
  var fb := FicoBand(i.fico);
  var lb := LtvBand(i.ltv);
  assert InFicoBand(i.fico, fb) && InLtvBand(i.ltv, lb);
  CellProps(i, fb, lb);
  TotalProps(i, fb, lb);
}
lemma ComponentProps(i: In)
  ensures Calc(i).Result? && |Calc(i).components| >= 1
  ensures Calc(i).components[0].name == U("2nd home LLPA (combined)") <==> i.occupancy == U("second_home")
  ensures i.occupancy != U("second_home") && i.occupancy != U("investment") ==> Calc(i).components[0].name == (if i.purpose == U("cash_out_refi") then U("Cash-out refi surcharge") else U("Base LLPA (primary)"))
  ensures i.occupancy == U("investment") ==> Calc(i).components[0].name == U("Investment property LLPA (combined)")
  ensures Calc(i).eligible ==> Calc(i).components[|Calc(i).components| - 1] == Comp(U("FTHB AMI waiver (SEL-2023-07)"), -Calc(i).waiver)
{
  reveal Calc();
  Words();
  assert U("2nd home LLPA (combined)")[0] == 50;
  assert U("Cash-out refi surcharge")[0] == 67;
  assert U("Base LLPA (primary)")[0] == 66;
  assert U("Investment property LLPA (combined)")[0] == 73;
}
lemma FlagProps(i: In)
  requires 300.0 <= i.fico
  ensures Calc(i).Result?
  ensures U("FICO_MISSING") !in Calc(i).flags
  ensures Calc(i).flags == ((if i.ltv == 0.0 then [U("LTV_MISSING")] else []) + (if i.fico < 620.0 then [U("FICO_BELOW_DU_MINIMUM")] else []) + (if i.ltv > 97.0 then [U("LTV_EXCEEDS_97PCT")] else []) + (if i.ltv > 95.0 && i.purpose == U("cash_out_refi") then [U("CASHOUT_MAX_LTV_80_VERIFY")] else []) + (if i.ltv > 80.0 && i.occupancy == U("investment") then [U("INVESTMENT_MAX_LTV_80_VERIFY")] else []))
{
  reveal Calc();
  assert U("FICO_MISSING")[0] == 70 && U("FICO_MISSING")[5] == 77 && U("FICO_BELOW_DU_MINIMUM")[5] == 66;
}

method TwinCompute(pp: Opt, num: str -> NumR) returns (o: Out)
  ensures o.Threw? <==> ReadThrows(pp)
  ensures o.Result? ==> 300.0 <= Read(pp, num).fico <= 850.0 && Whole(Read(pp, num).fico) && 0.0 <= Read(pp, num).ltv <= 100.0
  ensures o.Result? ==> exists fb, lb :: (InFicoBand(Read(pp, num).fico, fb) && InLtvBand(Read(pp, num).ltv, lb) && o.ficoBand == FICO_LABELS[fb] && o.ltvBand == LTV_LABELS[lb] && o.base == R4(SGrid(Read(pp, num), fb, lb)) && o.feature == R4(SFeature(Read(pp, num), fb, lb)) && (var gross := R4(SGrid(Read(pp, num), fb, lb) + SFeature(Read(pp, num), fb, lb)); o.waiver == R4(if SEligible(Read(pp, num)) then Min(gross, 1.75) else 0.0) && o.total == Max(0.0, if SEligible(Read(pp, num)) then R4(gross - Min(gross, 1.75)) else gross)))
  ensures o.Result? ==> o.eligible == SEligible(Read(pp, num)) && o.total >= 0.0
  ensures o.Result? ==> |o.components| >= 1
  ensures o.Result? ==> (o.components[0].name == U("2nd home LLPA (combined)") <==> Read(pp, num).occupancy == U("second_home"))
  ensures o.Result? && Read(pp, num).occupancy != U("second_home") && Read(pp, num).occupancy != U("investment") ==> o.components[0].name == (if Read(pp, num).purpose == U("cash_out_refi") then U("Cash-out refi surcharge") else U("Base LLPA (primary)"))
  ensures o.Result? && Read(pp, num).occupancy == U("investment") ==> o.components[0].name == U("Investment property LLPA (combined)")
  ensures o.Result? && o.eligible ==> o.components[|o.components| - 1] == Comp(U("FTHB AMI waiver (SEL-2023-07)"), -o.waiver)
  ensures o.Result? ==> U("FICO_MISSING") !in o.flags
  ensures o.Result? ==> o.flags == ((if Read(pp, num).ltv == 0.0 then [U("LTV_MISSING")] else []) + (if Read(pp, num).fico < 620.0 then [U("FICO_BELOW_DU_MINIMUM")] else []) + (if Read(pp, num).ltv > 97.0 then [U("LTV_EXCEEDS_97PCT")] else []) + (if Read(pp, num).ltv > 95.0 && Read(pp, num).purpose == U("cash_out_refi") then [U("CASHOUT_MAX_LTV_80_VERIFY")] else []) + (if Read(pp, num).ltv > 80.0 && Read(pp, num).occupancy == U("investment") then [U("INVESTMENT_MAX_LTV_80_VERIFY")] else []))
{
  o := Compute(pp, num);
  Entry(pp, num);
  if o.Result? {
    ReadBounds(pp, num);
    var i := Read(pp, num);
    MoneyProps(i);
    ComponentProps(i);
    FlagProps(i);
  }
}
method TwinComputeFull(pp: Opt, num: str -> NumR) returns (o: Out) { o := TwinCompute(pp, num); }

method AssertSpec(pp: Opt, num: str -> NumR) {
  var o := TwinCompute(pp, num);
  assert o.Threw? <==> ReadThrows(pp);
  assert o.Result? ==> 300.0 <= Read(pp, num).fico <= 850.0 && Whole(Read(pp, num).fico) && 0.0 <= Read(pp, num).ltv <= 100.0;
  assert o.Result? ==> exists fb, lb :: (InFicoBand(Read(pp, num).fico, fb) && InLtvBand(Read(pp, num).ltv, lb) && o.ficoBand == FICO_LABELS[fb] && o.ltvBand == LTV_LABELS[lb] && o.base == R4(SGrid(Read(pp, num), fb, lb)) && o.feature == R4(SFeature(Read(pp, num), fb, lb)) && (var gross := R4(SGrid(Read(pp, num), fb, lb) + SFeature(Read(pp, num), fb, lb)); o.waiver == R4(if SEligible(Read(pp, num)) then Min(gross, 1.75) else 0.0) && o.total == Max(0.0, if SEligible(Read(pp, num)) then R4(gross - Min(gross, 1.75)) else gross)));
  assert o.Result? ==> o.eligible == SEligible(Read(pp, num)) && o.total >= 0.0;
  assert o.Result? ==> |o.components| >= 1;
  assert o.Result? ==> (o.components[0].name == U("2nd home LLPA (combined)") <==> Read(pp, num).occupancy == U("second_home"));
  assert o.Result? && Read(pp, num).occupancy != U("second_home") && Read(pp, num).occupancy != U("investment") ==> o.components[0].name == (if Read(pp, num).purpose == U("cash_out_refi") then U("Cash-out refi surcharge") else U("Base LLPA (primary)"));
  assert o.Result? && Read(pp, num).occupancy == U("investment") ==> o.components[0].name == U("Investment property LLPA (combined)");
  assert o.Result? && o.eligible ==> o.components[|o.components| - 1] == Comp(U("FTHB AMI waiver (SEL-2023-07)"), -o.waiver);
  assert o.Result? ==> U("FICO_MISSING") !in o.flags;
  assert o.Result? ==> o.flags == ((if Read(pp, num).ltv == 0.0 then [U("LTV_MISSING")] else []) + (if Read(pp, num).fico < 620.0 then [U("FICO_BELOW_DU_MINIMUM")] else []) + (if Read(pp, num).ltv > 97.0 then [U("LTV_EXCEEDS_97PCT")] else []) + (if Read(pp, num).ltv > 95.0 && Read(pp, num).purpose == U("cash_out_refi") then [U("CASHOUT_MAX_LTV_80_VERIFY")] else []) + (if Read(pp, num).ltv > 80.0 && Read(pp, num).occupancy == U("investment") then [U("INVESTMENT_MAX_LTV_80_VERIFY")] else []));
}

// ---- Witnesses ----

lemma WitnessBands()
  ensures FicoBand(619.0) == 0 && FicoBand(620.0) == 1 && FicoBand(739.0) == 6 && FicoBand(740.0) == 7
  ensures LtvBand(60.0) == 0 && LtvBand(60.5) == 1 && LtvBand(95.0) == 7 && LtvBand(95.5) == 8
  ensures Round(699.5) == 700.0 && Round(699.25) == 699.0 && R4(0.00005) == 0.0001 && R4(1.25) == 1.25
{
  reveal R4();
}
lemma WitnessCells()
  ensures BASE[5][6] == 1.25 && CASHOUT[7][4] == 0.25 && SECOND[0][8] == 4.125 && INVEST[3][5] == 2.375 && CONDO[5] == 0.75 && SUBORD[2] == 0.125
{ }
lemma WitnessWords()
  ensures Lower([67, 111, 78, 68, 79, 90, 91, 64]) == [99, 111, 110, 100, 111, 122, 91, 64]
  ensures !Truthy(Some(JStr([]))) && !Truthy(Some(JNum(0.0, [48]))) && !Truthy(Some(JBool(false))) && !Truthy(Some(JNull)) && Truthy(Some(JArr([])))
  ensures forall num: str -> NumR :: SafeNum(None, 100.0, num) == 100.0 && SafeNum(Some(JNull), 100.0, num) == 0.0 && SafeNum(Some(JBool(true)), 100.0, num) == 1.0 && SafeNum(Some(JObj([])), 100.0, num) == 100.0
{ }
