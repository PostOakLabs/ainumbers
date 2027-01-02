// Asset/liability coverage model (exact rational arithmetic with 2-decimal and 4-decimal rounding).

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)

datatype OptStr = MissingStr | NullStr | PresentStr(s: string)

datatype ItemIn = ItemIn(class_name: OptStr, amount_musd: OptRat)

datatype Input = Input(
  assets: seq<ItemIn>,
  liabilities: seq<ItemIn>
)

datatype ClassTotal = ClassTotal(class_name: string, amount_musd: Rat)

datatype Output = Output(
  asset_breakdown: seq<ClassTotal>,
  liability_breakdown: seq<ClassTotal>,
  total_assets_musd: Rat,
  total_liabilities_musd: Rat,
  coverage_ratio: OptRat,
  surplus_shortfall_musd: Rat,
  status: string,
  formula: string,
  note: string
)

const DEFAULT_CLASS: string := "unclassified"
const ROUND2_SCALE: PosInt := 100
const ROUND4_SCALE: PosInt := 10000
const FORMULA_TEXT: string := "coverage_ratio = total_assets_musd / total_liabilities_musd; surplus_shortfall_musd = total_assets_musd - total_liabilities_musd"
const NOTE_TEXT: string := "General solvency-shape computation over caller-supplied aggregate totals only (no per-customer or per-wallet line item, no single normative regime anchor). Attests the computation over the inputs supplied, not an audit of their source or a determination of regulatory compliance."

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

function RawOf(v: J): OptStr
{
  match v
  case JUndef => MissingStr
  case JNull => NullStr
  case _ => PresentStr(JsString(v))
}

function ItemOf(a: J, key: seq<char>): ItemIn
{
  ItemIn(RawOf(if Truthy(a) then Get(a, key) else a), NumRat(if Truthy(a) then Get(a, "amount_musd") else a))
}

function ItemsOf(xs: seq<J>, key: seq<char>): seq<ItemIn>
{
  seq(|xs|, i requires 0 <= i < |xs| => ItemOf(xs[i], key))
}

function ToInput(pp: J): Input
{
  Input(ItemsOf(Items(Get(pp, "assets")), "asset_class"), ItemsOf(Items(Get(pp, "liabilities")), "liability_class"))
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

function NormClass(c: OptStr): string
{
  match c
  case MissingStr => DEFAULT_CLASS
  case NullStr => DEFAULT_CLASS
  case PresentStr(s) =>
    var t := TrimRight(TrimLeft(s));
    if |t| == 0 then DEFAULT_CLASS else t
}

predicate StrLt(a: string, b: string)
  decreases |a|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else StrLt(a[1..], b[1..])
}

function ClampNonNeg(x: OptRat): Rat
{
  if x.NoRat? || x.r.num < 0 then Rat(0, 1) else x.r
}

function RatAdd(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function RatSub(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den - b.num * a.den, a.den * b.den)
}

function RatDiv(a: Rat, b: Rat): Rat
  requires b.num > 0
{
  Rat(a.num * b.den, a.den * b.num)
}

predicate RatGe(a: Rat, b: Rat)
{
  a.num * b.den >= b.num * a.den
}

function Round2(r: Rat): Rat
{
  Rat((2 * r.num * ROUND2_SCALE + r.den) / (2 * r.den), ROUND2_SCALE)
}

function Round4(r: Rat): Rat
{
  Rat((2 * r.num * ROUND4_SCALE + r.den) / (2 * r.den), ROUND4_SCALE)
}

function {:opaque} SumItemsSpec(xs: seq<ItemIn>): Rat
{
  if |xs| == 0 then Rat(0, 1)
  else RatAdd(SumItemsSpec(xs[..|xs| - 1]), ClampNonNeg(xs[|xs| - 1].amount_musd))
}

function InsertSortedUnique(ks: seq<string>, k: string): seq<string>
  decreases |ks|
{
  if |ks| == 0 then [k]
  else if k == ks[0] then ks
  else if StrLt(k, ks[0]) then [k] + ks
  else [ks[0]] + InsertSortedUnique(ks[1..], k)
}

function SortedClassesSpec(xs: seq<ItemIn>): seq<string>
{
  if |xs| == 0 then []
  else InsertSortedUnique(SortedClassesSpec(xs[..|xs| - 1]), NormClass(xs[|xs| - 1].class_name))
}

function SumForClassSpec(xs: seq<ItemIn>, cls: string): Rat
{
  if |xs| == 0 then Rat(0, 1)
  else
    var prev := SumForClassSpec(xs[..|xs| - 1], cls);
    var item := xs[|xs| - 1];
    if NormClass(item.class_name) == cls then RatAdd(prev, ClampNonNeg(item.amount_musd)) else prev
}

function BreakdownForClassesSpec(xs: seq<ItemIn>, ks: seq<string>): seq<ClassTotal>
{
  if |ks| == 0 then []
  else BreakdownForClassesSpec(xs, ks[..|ks| - 1]) + [ClassTotal(ks[|ks| - 1], Round2(SumForClassSpec(xs, ks[|ks| - 1])))]
}

function {:opaque} BreakdownSpec(xs: seq<ItemIn>): seq<ClassTotal>
{
  BreakdownForClassesSpec(xs, SortedClassesSpec(xs))
}

lemma NonNegMul(x: int, y: int)
  requires x >= 0 && y > 0
  ensures x * y >= 0
{}

lemma SumItemsNonNeg(xs: seq<ItemIn>)
  ensures SumItemsSpec(xs).num >= 0
{
  reveal SumItemsSpec();
  if |xs| > 0 {
    SumItemsNonNeg(xs[..|xs| - 1]);
    var a := SumItemsSpec(xs[..|xs| - 1]);
    var b := ClampNonNeg(xs[|xs| - 1].amount_musd);
    NonNegMul(a.num, b.den);
    NonNegMul(b.num, a.den);
  }
}

lemma Round2NonNeg(r: Rat)
  requires r.num >= 0
  ensures Round2(r).num >= 0
{}

method AggregateItems(xs: seq<ItemIn>) returns (breakdown: seq<ClassTotal>, total: Rat)
  ensures breakdown == BreakdownSpec(xs)
  ensures total == Round2(SumItemsSpec(xs))
  ensures total.num >= 0
{
  reveal BreakdownSpec();
  reveal SumItemsSpec();
  SumItemsNonNeg(xs);
  var classes: seq<string> := [];
  var rawTotal := Rat(0, 1);
  var i := 0;
  while i < |xs|
    invariant 0 <= i <= |xs|
    invariant classes == SortedClassesSpec(xs[..i])
    invariant rawTotal == SumItemsSpec(xs[..i])
  {
    assert xs[..i + 1][..i] == xs[..i];
    var c := NormClass(xs[i].class_name);
    var amt := ClampNonNeg(xs[i].amount_musd);
    classes := InsertSortedUnique(classes, c);
    rawTotal := RatAdd(rawTotal, amt);
    i := i + 1;
  }
  assert xs[..|xs|] == xs;
  Round2NonNeg(rawTotal);
  total := Round2(rawTotal);

  breakdown := [];
  var k := 0;
  while k < |classes|
    invariant 0 <= k <= |classes|
    invariant breakdown == BreakdownForClassesSpec(xs, classes[..k])
  {
    assert classes[..k + 1][..k] == classes[..k];
    var cls := classes[k];
    var clsSum := Rat(0, 1);
    var j := 0;
    while j < |xs|
      invariant 0 <= j <= |xs|
      invariant clsSum == SumForClassSpec(xs[..j], cls)
    {
      assert xs[..j + 1][..j] == xs[..j];
      if NormClass(xs[j].class_name) == cls {
        clsSum := RatAdd(clsSum, ClampNonNeg(xs[j].amount_musd));
      }
      j := j + 1;
    }
    assert xs[..|xs|] == xs;
    breakdown := breakdown + [ClassTotal(cls, Round2(clsSum))];
    k := k + 1;
  }
  assert classes[..|classes|] == classes;
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.asset_breakdown == BreakdownSpec(inp.assets)
  ensures o.liability_breakdown == BreakdownSpec(inp.liabilities)
  ensures o.total_assets_musd == Round2(SumItemsSpec(inp.assets))
  ensures o.total_liabilities_musd == Round2(SumItemsSpec(inp.liabilities))
  ensures o.coverage_ratio == (if o.total_liabilities_musd.num <= 0 then NoRat else SomeRat(Round4(RatDiv(o.total_assets_musd, o.total_liabilities_musd))))
  ensures o.surplus_shortfall_musd == Round2(RatSub(o.total_assets_musd, o.total_liabilities_musd))
  ensures o.status == (if o.total_liabilities_musd.num <= 0 then "NO_LIABILITIES_OUTSTANDING" else if RatGe(o.total_assets_musd, o.total_liabilities_musd) then "COVERED" else "SHORTFALL")
  ensures o.formula == FORMULA_TEXT
  ensures o.note == NOTE_TEXT
{
  var aBreak, aTot := AggregateItems(inp.assets);
  var lBreak, lTot := AggregateItems(inp.liabilities);

  var cov: OptRat := if lTot.num <= 0 then NoRat else SomeRat(Round4(Rat(aTot.num * lTot.den, aTot.den * lTot.num)));
  var surplus := Round2(Rat(aTot.num * lTot.den - lTot.num * aTot.den, aTot.den * lTot.den));
  var st := if lTot.num <= 0 then "NO_LIABILITIES_OUTSTANDING"
            else if aTot.num * lTot.den >= lTot.num * aTot.den then "COVERED"
            else "SHORTFALL";

  o := Output(aBreak, lBreak, aTot, lTot, cov, surplus, st, FORMULA_TEXT, NOTE_TEXT);
}

method TwinComputeFull(pp: J) returns (o: Output)
{
  o := TwinCompute(ToInput(pp));
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.asset_breakdown == BreakdownSpec(inp.assets);
  assert o.liability_breakdown == BreakdownSpec(inp.liabilities);
  assert o.total_assets_musd == Round2(SumItemsSpec(inp.assets));
  assert o.total_liabilities_musd == Round2(SumItemsSpec(inp.liabilities));
  assert o.coverage_ratio == (if o.total_liabilities_musd.num <= 0 then NoRat else SomeRat(Round4(RatDiv(o.total_assets_musd, o.total_liabilities_musd))));
  assert o.surplus_shortfall_musd == Round2(RatSub(o.total_assets_musd, o.total_liabilities_musd));
  assert o.status == (if o.total_liabilities_musd.num <= 0 then "NO_LIABILITIES_OUTSTANDING" else if RatGe(o.total_assets_musd, o.total_liabilities_musd) then "COVERED" else "SHORTFALL");
  assert o.formula == FORMULA_TEXT;
  assert o.note == NOTE_TEXT;
}

lemma WitnessConstantsAndHelpers()
  ensures DEFAULT_CLASS == "unclassified"
  ensures ROUND2_SCALE == 100 && ROUND4_SCALE == 10000
  ensures FORMULA_TEXT == "coverage_ratio = total_assets_musd / total_liabilities_musd; surplus_shortfall_musd = total_assets_musd - total_liabilities_musd"
  ensures NOTE_TEXT == "General solvency-shape computation over caller-supplied aggregate totals only (no per-customer or per-wallet line item, no single normative regime anchor). Attests the computation over the inputs supplied, not an audit of their source or a determination of regulatory compliance."
  ensures NormClass(MissingStr) == "unclassified"
  ensures NormClass(NullStr) == "unclassified"
  ensures NormClass(PresentStr("  ")) == "unclassified"
  ensures NormClass(PresentStr(" a ")) == "a"
  ensures NormClass(PresentStr("false")) == "false"
  ensures StrLt("a", "b") && !StrLt("b", "a") && !StrLt("a", "a") && StrLt("", "a")
  ensures ClampNonNeg(NoRat) == Rat(0, 1)
  ensures ClampNonNeg(SomeRat(Rat(0, 2))) == Rat(0, 2) && ClampNonNeg(SomeRat(Rat(-1, 2))) == Rat(0, 1)
  ensures InsertSortedUnique(["b", "c"], "a") == ["a", "b", "c"]
  ensures InsertSortedUnique(["a", "c"], "a") == ["a", "c"]
{
  assert TrimLeft("  ") == "";
  assert TrimLeft(" a ") == "a ";
  assert TrimRight("a ") == "a";
  assert TrimLeft("false") == "false";
  assert TrimRight("false") == "false";
}

lemma WitnessRoundingAndArithmetic()
  ensures RatAdd(Rat(1, 2), Rat(1, 3)) == Rat(5, 6)
  ensures RatSub(Rat(115, 1), Rat(60, 1)) == Rat(55, 1)
  ensures RatDiv(Rat(115, 1), Rat(60, 1)) == Rat(115, 60)
  ensures Round4(Rat(115, 60)) == Rat(19167, 10000)
  ensures Round2(Rat(5, 1000)) == Rat(1, 100)
  ensures Round2(Rat(-5, 1000)) == Rat(0, 100)
  ensures Round2(Rat(-6, 1000)) == Rat(-1, 100)
  ensures !RatGe(Rat(10004, 1000), Rat(100045, 10000))
  ensures RatGe(Rat(10005, 1000), Rat(100045, 10000))
{}
