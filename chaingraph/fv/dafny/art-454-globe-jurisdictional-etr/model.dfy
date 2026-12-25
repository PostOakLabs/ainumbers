// GloBE jurisdictional ETR model (exact rational arithmetic with 2-decimal and 6-decimal rounding).

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)
datatype RawStr = RawMissing | RawNull | RawText(s: string)

datatype EntityIn = EntityIn(
  entity_name: RawStr,
  net_income_or_loss: OptRat,
  covered_taxes: OptRat
)

datatype Elections = Elections(
  de_minimis_election: bool,
  stock_based_comp_election: bool,
  aggregate_deferred_tax_adjustment: bool
)

datatype Input = Input(
  jurisdiction_name: RawStr,
  minimum_rate: OptRat,
  entities: seq<EntityIn>,
  declared_elections: Elections
)

datatype EntityOut = EntityOut(
  entity_name: string,
  net_income_or_loss: Rat,
  covered_taxes: Rat
)

datatype Output = Output(
  jurisdiction_name: string,
  entity_count: nat,
  minimum_rate: Rat,
  net_globe_income_or_loss: Rat,
  jurisdictional_globe_income: Rat,
  adjusted_covered_taxes: Rat,
  etr: OptRat,
  no_etr_computed: bool,
  top_up_tax_percentage: Rat,
  top_up_tax_amount: Rat,
  declared_elections: Elections,
  entities: seq<EntityOut>
)

const DEFAULT_JURISDICTION: string := "Unnamed Jurisdiction"
const DEFAULT_MIN_RATE: Rat := Rat(15, 100)
const ROUND2_SCALE: PosInt := 100
const ROUND6_SCALE: PosInt := 1000000

// ---- raw parameter values ----

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)
datatype NRes = NFin(value: real) | NNotFin

function Look(o: seq<(seq<char>, J)>, k: seq<char>): J
  decreases |o|
{
  if |o| == 0 then JUndef
  else if o[0].0 == k then o[0].1
  else Look(o[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Look(v.entries, k) else JUndef
}

function Truthy(v: J): bool
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(text) => text != "0" && text != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

function JsString(v: J): seq<char>
  decreases v, 1
{
  match v
  case JUndef => "undefined"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(text) => text
  case JStr(s) => s
  case JArr(items) => JoinItems(items)
  case JObj(_) => "[object Object]"
}

function JoinItems(xs: seq<J>): seq<char>
  decreases xs, 0
{
  if |xs| == 0 then ""
  else
    var head := if xs[0].JUndef? || xs[0].JNull? then "" else JsString(xs[0]);
    if |xs| == 1 then head else head + "," + JoinItems(xs[1..])
}

function Items(v: J): seq<J>
{
  if v.JArr? then v.items else []
}

function ToRatFrom(x: real, den: PosInt, fuel: nat): Rat
  decreases fuel
{
  if fuel == 0 || x.Floor as real == x then Rat(x.Floor, den)
  else ToRatFrom(x * 10.0, den * 10, fuel - 1)
}

function NumRat(v: J): OptRat
{
  var n := NumberOf(v);
  if n.NFin? then SomeRat(ToRatFrom(n.value, 1, 800)) else NoRat
}

function IsDigC(c: char): bool { '0' <= c <= '9' }
function DigVal(c: char): int { c as int - 48 }
function TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimL(s[1..]) else s
}

function TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char> { TrimR(TrimL(s)) }

function AllDig(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> IsDigC(s[i])
}

function {:fuel 40} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + DigVal(s[|s| - 1])
}

function DotPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= DotPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := DotPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function EPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= EPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := EPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function Pow10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}

function Recip10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 0.1 * Recip10(n - 1)
}

function MantValidU(s: seq<char>): bool
{
  var p := DotPos(s);
  if p < 0 then |s| > 0 && AllDig(s)
  else AllDig(s[..p]) && AllDig(s[p + 1..]) && |s| > 1
}

function MantValU(s: seq<char>): real
{
  var p := DotPos(s);
  if p < 0 then DVal(s) as real
  else
    var ip := s[..p];
    var fp := s[p + 1..];
    (DVal(ip) as real) + (DVal(fp) as real) * Recip10(|fp|)
}

function MantBody(s: seq<char>): seq<char>
{
  if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s
}

function MantValid(s: seq<char>): bool
{
  MantValidU(MantBody(s))
}

function MantVal(s: seq<char>): real
{
  var sign := if |s| > 0 && s[0] == '-' then -1.0 else 1.0;
  sign * MantValU(MantBody(s))
}

function ExpVal(s: seq<char>): int
{
  if |s| > 0 && s[0] == '+' then DVal(s[1..])
  else if |s| > 0 && s[0] == '-' then -DVal(s[1..])
  else DVal(s)
}

// Magnitudes past the largest double read as not finite.
function ToDouble(x: real): NRes
{
  if x >= 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 || x <= -179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 then NNotFin else NFin(x)
}

function ParseDec(s: seq<char>): NRes
{
  var e := EPos(s);
  if e < 0 then
    if MantValid(s) then NFin(MantVal(s)) else NNotFin
  else
    var mt := s[..e];
    var et := s[e + 1..];
    if !MantValid(mt) then NNotFin
    else if |et| == 0 then NNotFin
    else
      var es := if et[0] == '+' || et[0] == '-' then et[1..] else et;
      if |es| == 0 || !AllDig(es) then NNotFin
      else
        var ex := ExpVal(et);
        if ex > 400 then NNotFin
        else if ex < -400 then NFin(0.0)
        else ToDouble(MantVal(mt) * (if ex >= 0 then Pow10(ex as nat) else Recip10((-ex) as nat)))
}

function IsHexC(c: char): bool
{
  IsDigC(c) || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}

function AllHex(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> IsHexC(s[i])
}

function HexValC(c: char): int
{
  if IsDigC(c) then DigVal(c) else if 'a' <= c && c <= 'f' then c as int - 87 else c as int - 55
}

function {:fuel 40} HexVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else HexVal(s[..|s| - 1]) * 16 + HexValC(s[|s| - 1])
}

function AllIn(s: seq<char>, lo: char, hi: char): bool
{
  forall i :: 0 <= i < |s| ==> lo <= s[i] <= hi
}

function {:fuel 40} BaseVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else BaseVal(s[..|s| - 1], base) * base + (s[|s| - 1] as int - 48)
}

function ParseStr(s: seq<char>): NRes
{
  var t := Trim(s);
  if |t| == 0 then NFin(0.0)
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" || t == "NaN" then NNotFin
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    if AllHex(t[2..]) then NFin(HexVal(t[2..]) as real) else NNotFin
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    if AllIn(t[2..], '0', '7') then NFin(BaseVal(t[2..], 8) as real) else NNotFin
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    if AllIn(t[2..], '0', '1') then NFin(BaseVal(t[2..], 2) as real) else NNotFin
  else ParseDec(t)
}

function ArrElemNum(v: J): NRes
{
  match v
  case JUndef => NFin(0.0)
  case JNull => NFin(0.0)
  case JNum(text) => ParseStr(text)
  case JStr(s) => ParseStr(s)
  case JArr(items) => if |items| == 0 then NFin(0.0) else if |items| == 1 then ArrElemNum(items[0]) else NNotFin
  case JBool(_) => NNotFin
  case JObj(_) => NNotFin
}

function NumberOf(v: J): NRes
{
  match v
  case JUndef => NNotFin
  case JNull => NFin(0.0)
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(text) => ParseStr(text)
  case JStr(s) => ParseStr(s)
  case JArr(items) =>
    if |items| == 0 then NFin(0.0)
    else if |items| == 1 then ArrElemNum(items[0])
    else NNotFin
  case JObj(_) => NNotFin
}

function RawOf(v: J): RawStr
{
  match v
  case JUndef => RawMissing
  case JNull => RawNull
  case _ => RawText(JsString(v))
}

function EntityOf(e: J): EntityIn
{
  EntityIn(RawOf(Get(e, "entity_name")), NumRat(Get(e, "net_income_or_loss")), NumRat(Get(e, "covered_taxes")))
}

function ToInput(pp: J): Input
{
  var xs := Items(Get(pp, "entities"));
  Input(RawOf(Get(pp, "jurisdiction_name")), NumRat(Get(pp, "minimum_rate")),
    seq(|xs|, i requires 0 <= i < |xs| => EntityOf(xs[i])),
    Elections(Truthy(Get(pp, "de_minimis_election")), Truthy(Get(pp, "stock_based_comp_election")), Truthy(Get(pp, "aggregate_deferred_tax_adjustment"))))
}

predicate IsSpace(c: char)
{
  (9 <= (c as int) <= 13) || (c as int) == 32 || (c as int) == 160 || (c as int) == 5760 || (8192 <= (c as int) <= 8202) || (c as int) == 8232 || (c as int) == 8233 || (c as int) == 8239 || (c as int) == 8287 || (c as int) == 12288 || (c as int) == 65279
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function RawStrTrim(r: RawStr): string
{
  match r
  case RawMissing => ""
  case RawNull => ""
  case RawText(s) => TrimRight(TrimLeft(s))
}

function NormJurisdiction(r: RawStr): string
{
  var t := RawStrTrim(r);
  if |t| == 0 then DEFAULT_JURISDICTION else t
}

function NormMinRate(x: OptRat): Rat
{
  if x.SomeRat? && x.r.num >= 0 then x.r else DEFAULT_MIN_RATE
}

function OptRatOrZero(x: OptRat): Rat
{
  if x.SomeRat? then x.r else Rat(0, 1)
}

function RatAdd(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function RatSub(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den - b.num * a.den, a.den * b.den)
}

function RatMul(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.num, a.den * b.den)
}

function RatDiv(a: Rat, b: Rat): Rat
  requires b.num > 0
{
  Rat(a.num * b.den, a.den * b.num)
}

function Round2(r: Rat): Rat
{
  Rat((2 * r.num * ROUND2_SCALE + r.den) / (2 * r.den), ROUND2_SCALE)
}

function Round6(r: Rat): Rat
{
  Rat((2 * r.num * ROUND6_SCALE + r.den) / (2 * r.den), ROUND6_SCALE)
}

function {:opaque} FilterEntitiesSpec(xs: seq<EntityIn>): seq<EntityOut>
{
  if |xs| == 0 then []
  else
    var prev := FilterEntitiesSpec(xs[..|xs| - 1]);
    var e := xs[|xs| - 1];
    var nm := RawStrTrim(e.entity_name);
    if |nm| > 0 then
      prev + [EntityOut(nm, Round2(OptRatOrZero(e.net_income_or_loss)), Round2(OptRatOrZero(e.covered_taxes)))]
    else
      prev
}

function {:opaque} SumNetSpec(xs: seq<EntityOut>): Rat
{
  if |xs| == 0 then Rat(0, 1)
  else RatAdd(SumNetSpec(xs[..|xs| - 1]), xs[|xs| - 1].net_income_or_loss)
}

function {:opaque} SumTaxSpec(xs: seq<EntityOut>): Rat
{
  if |xs| == 0 then Rat(0, 1)
  else RatAdd(SumTaxSpec(xs[..|xs| - 1]), xs[|xs| - 1].covered_taxes)
}

method BuildEntities(xs: seq<EntityIn>) returns (ents: seq<EntityOut>, netSum: Rat, taxSum: Rat)
  ensures ents == FilterEntitiesSpec(xs)
  ensures netSum == SumNetSpec(ents)
  ensures taxSum == SumTaxSpec(ents)
{
  reveal FilterEntitiesSpec();
  reveal SumNetSpec();
  reveal SumTaxSpec();
  ents := [];
  netSum := Rat(0, 1);
  taxSum := Rat(0, 1);
  var i := 0;
  while i < |xs|
    invariant 0 <= i <= |xs|
    invariant ents == FilterEntitiesSpec(xs[..i])
    invariant netSum == SumNetSpec(ents)
    invariant taxSum == SumTaxSpec(ents)
  {
    assert xs[..i + 1][..i] == xs[..i];
    var e := xs[i];
    var nm := RawStrTrim(e.entity_name);
    if |nm| > 0 {
      var ni := Round2(OptRatOrZero(e.net_income_or_loss));
      var ct := Round2(OptRatOrZero(e.covered_taxes));
      var nextEnts := ents + [EntityOut(nm, ni, ct)];
      assert nextEnts[..|ents|] == ents;
      ents := nextEnts;
      netSum := RatAdd(netSum, ni);
      taxSum := RatAdd(taxSum, ct);
    }
    i := i + 1;
  }
  assert xs[..|xs|] == xs;
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.jurisdiction_name == NormJurisdiction(inp.jurisdiction_name)
  ensures o.minimum_rate == NormMinRate(inp.minimum_rate)
  ensures o.entities == FilterEntitiesSpec(inp.entities)
  ensures o.entity_count == |o.entities|
  ensures o.net_globe_income_or_loss == Round2(SumNetSpec(o.entities))
  ensures o.adjusted_covered_taxes == Round2(SumTaxSpec(o.entities))
  ensures o.jurisdictional_globe_income == (if o.net_globe_income_or_loss.num > 0 then o.net_globe_income_or_loss else Rat(0, 1))
  ensures o.etr == (if o.net_globe_income_or_loss.num > 0 then SomeRat(Round6(RatDiv(o.adjusted_covered_taxes, o.jurisdictional_globe_income))) else NoRat)
  ensures o.no_etr_computed == (o.net_globe_income_or_loss.num <= 0)
  ensures o.top_up_tax_percentage == (if o.etr.SomeRat? then Round6(if RatSub(o.minimum_rate, o.etr.r).num > 0 then RatSub(o.minimum_rate, o.etr.r) else Rat(0, 1)) else Rat(0, 1))
  ensures o.top_up_tax_amount == Round2(RatMul(o.jurisdictional_globe_income, o.top_up_tax_percentage))
  ensures o.declared_elections == inp.declared_elections
{
  var jName := NormJurisdiction(inp.jurisdiction_name);
  var minRate := NormMinRate(inp.minimum_rate);
  var ents, netSum, taxSum := BuildEntities(inp.entities);
  var netGlobe := Round2(netSum);
  var adjTax := Round2(taxSum);

  var hasIncome := netGlobe.num > 0;
  var jurIncome := if hasIncome then netGlobe else Rat(0, 1);

  var etr: OptRat := NoRat;
  var noEtr := true;
  var topUpPct := Rat(0, 1);

  if hasIncome {
    var eVal := Round6(RatDiv(adjTax, jurIncome));
    etr := SomeRat(eVal);
    noEtr := false;
    var diff := RatSub(minRate, eVal);
    topUpPct := Round6(if diff.num > 0 then diff else Rat(0, 1));
  }

  var topUpAmt := Round2(RatMul(jurIncome, topUpPct));

  o := Output(
    jName, |ents|, minRate, netGlobe, jurIncome, adjTax,
    etr, noEtr, topUpPct, topUpAmt, inp.declared_elections, ents
  );
}

method TwinComputeFull(pp: J) returns (o: Output)
{
  o := TwinCompute(ToInput(pp));
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.jurisdiction_name == NormJurisdiction(inp.jurisdiction_name);
  assert o.minimum_rate == NormMinRate(inp.minimum_rate);
  assert o.entities == FilterEntitiesSpec(inp.entities);
  assert o.entity_count == |o.entities|;
  assert o.net_globe_income_or_loss == Round2(SumNetSpec(o.entities));
  assert o.adjusted_covered_taxes == Round2(SumTaxSpec(o.entities));
  assert o.jurisdictional_globe_income == (if o.net_globe_income_or_loss.num > 0 then o.net_globe_income_or_loss else Rat(0, 1));
  assert o.etr == (if o.net_globe_income_or_loss.num > 0 then SomeRat(Round6(RatDiv(o.adjusted_covered_taxes, o.jurisdictional_globe_income))) else NoRat);
  assert o.no_etr_computed == (o.net_globe_income_or_loss.num <= 0);
  assert o.top_up_tax_percentage == (if o.etr.SomeRat? then Round6(if RatSub(o.minimum_rate, o.etr.r).num > 0 then RatSub(o.minimum_rate, o.etr.r) else Rat(0, 1)) else Rat(0, 1));
  assert o.top_up_tax_amount == Round2(RatMul(o.jurisdictional_globe_income, o.top_up_tax_percentage));
  assert o.declared_elections == inp.declared_elections;
}

lemma WitnessConstantsAndHelpers()
  ensures DEFAULT_JURISDICTION == "Unnamed Jurisdiction"
  ensures DEFAULT_MIN_RATE == Rat(15, 100)
  ensures ROUND2_SCALE == 100 && ROUND6_SCALE == 1000000
  ensures NormJurisdiction(RawMissing) == "Unnamed Jurisdiction"
  ensures NormJurisdiction(RawNull) == "Unnamed Jurisdiction"
  ensures NormJurisdiction(RawText("  ")) == "Unnamed Jurisdiction"
  ensures NormJurisdiction(RawText(" Ruritania ")) == "Ruritania"
  ensures NormMinRate(NoRat) == Rat(15, 100)
  ensures NormMinRate(SomeRat(Rat(-1, 100))) == Rat(15, 100)
  ensures NormMinRate(SomeRat(Rat(0, 1))) == Rat(0, 1)
  ensures NormMinRate(SomeRat(Rat(20, 100))) == Rat(20, 100)
  ensures OptRatOrZero(NoRat) == Rat(0, 1)
  ensures OptRatOrZero(SomeRat(Rat(-5, 2))) == Rat(-5, 2)
{
  assert TrimLeft("  ") == "";
  assert TrimLeft(" Ruritania ") == "Ruritania ";
  assert TrimRight("Ruritania ") == "Ruritania";
}

lemma WitnessRoundingAndArithmetic()
  ensures Round2(Rat(1005, 1000)) == Rat(101, 100)
  ensures Round2(Rat(-5, 1000)) == Rat(0, 100)
  ensures Round2(Rat(-6, 1000)) == Rat(-1, 100)
  ensures Round6(Rat(1, 3)) == Rat(333333, 1000000)
  ensures Round6(Rat(2, 3)) == Rat(666667, 1000000)
  ensures RatAdd(Rat(1, 2), Rat(1, 3)) == Rat(5, 6)
  ensures RatSub(Rat(15, 100), Rat(10, 100)) == Rat(500, 10000)
  ensures RatMul(Rat(1000000, 1), Rat(5, 100)) == Rat(5000000, 100)
  ensures RatDiv(Rat(100000, 1), Rat(1000000, 1)) == Rat(100000, 1000000)
{}
