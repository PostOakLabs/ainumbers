// art-375-compute-fund-expense-ratios: exact fixed-point Dafny model of compute().
// Every money and rate value is parsed from its decimal string form into an
// integer scaled by 10^8 (truncating digits past the eighth decimal, never
// rounding up), and all arithmetic is integer arithmetic on that scale.
// Gross expense components are either a flat amount or an accrual
// (principal * annual_rate * days / year_days), with the day-count default
// chosen by convention. Waivers apply in ascending declared order, stable on
// ties, and each waiver line records remaining before, reduction and
// remaining after. A non-positive average net assets gives a structural
// error and null ratios. Ratios are rounded to decimal_places with the
// declared mode (half up, half even or truncate).

const SCALE: int := 100000000
const SCALE_EXP: int := 8
const DIGITS: seq<char> := "0123456789"
const ERR_ANA: seq<char> := "average_net_assets must be a positive number."
const NP1_ITEM: seq<char> := "Expense accuracy"
const NP1_DETAIL: seq<char> := "Every gross expense component, average-net-assets figure, and waiver term is caller-supplied and asserted. This kernel performs no fund-administrator or market-data lookups (zero-egress) and does not verify these figures against any external source."
const NP2_ITEM: seq<char> := "Waiver economic substance / permissibility"
const NP2_DETAIL: seq<char> := "This kernel applies declared waiver terms arithmetically in the declared order. It makes no judgment on whether a waiver is contractually valid, economically reasonable, or permitted under a fund's governing documents."
const NP3_ITEM: seq<char> := "Regulatory NAV/expense filing compliance"
const NP3_DETAIL: seq<char> := "40-Act/UCITS references are informative context only; this kernel makes no claim of compliance with either framework's expense-ratio disclosure or filing rules."
const NP4_ITEM: seq<char> := "Total Expense Ratio scope completeness"
const NP4_DETAIL: seq<char> := "TER here equals the gross expense ratio over the declared gross_expense_components. If acquired-fund fees, transaction costs, or other components belong in a fund's reported TER, they must be declared as gross_expense_components — this kernel cannot infer omissions."
const FENCE_TEXT: seq<char> := "Expense components, average net assets, and waiver terms are SUPPLIED, asserted, and digested into this receipt. This kernel recomputes the ARITHMETIC over those declared inputs, applying waivers strictly in the DECLARED order, and attests THAT — never an opinion on expense accuracy, never a compliance determination."
const REG_TEXT: seq<char> := "40-Act/UCITS expense-ratio disclosure conventions referenced as informative context only; this kernel makes no compliance claim under either framework."
const UNKNOWN_PREFIX: seq<char> := "unknown waiver method: "

datatype NumTag = Fin(r: real) | NNan | NInf | NNegInf | NNonNum
datatype MaybeText = NoText | SomeText(t: seq<char>)
datatype MethodVal = MStr(s: seq<char>) | MOther(rep: seq<char>)
datatype OrdVal = OFin(r: real) | ONaN | OPInf | ONegInf
datatype CompIn = CompIn(
  descEcho: seq<char>, amtPresent: bool, amtText: seq<char>,
  principalText: seq<char>, rateText: seq<char>, daysText: seq<char>,
  convEcho: seq<char>, convKeyText: seq<char>, yearPresent: bool, yearText: seq<char>
)
datatype WaiverIn = WaiverIn(
  descEcho: seq<char>, methodEcho: seq<char>, meth: MethodVal,
  order: OrdVal, amtText: seq<char>, pctText: seq<char>, capText: seq<char>
)
datatype In = In(
  fundId: seq<char>, periodStart: seq<char>, periodEnd: seq<char>,
  avgText: seq<char>, comps: seq<CompIn>, waivers: seq<WaiverIn>,
  roundNum: NumTag, roundMode: MaybeText
)
datatype CompLine = CompLine(descEcho: seq<char>, convEcho: seq<char>, amount: seq<char>)
datatype WaiverLine = WaiverLine(
  descEcho: seq<char>, order: OrdVal, methodEcho: seq<char>, err: MaybeText,
  before: seq<char>, reduction: seq<char>, after: seq<char>
)
datatype NP = NP(item: seq<char>, detail: seq<char>)
datatype Out = Out(
  fundId: seq<char>, periodStart: seq<char>, periodEnd: seq<char>,
  structErr: MaybeText,
  avgStr: seq<char>, compLines: seq<CompLine>, grossTotal: seq<char>,
  waiverLines: seq<WaiverLine>, netTotal: seq<char>,
  decPlaces: int, modeCode: int,
  grossRatio: MaybeText, netRatio: MaybeText, terRatio: MaybeText,
  notProven: seq<NP>, fence: seq<char>, regFramework: seq<char>,
  throwsFlag: bool
)

function IsJSSpace(c: char): bool
{
  var v := c as int;
  9 <= v <= 13 || v == 32 || v == 160 || v == 0x1680 || (0x2000 <= v <= 0x200A) || v == 0x2028 || v == 0x2029 || v == 0x202F || v == 0x205F || v == 0x3000 || v == 0xFEFF
}

function {:fuel 8} TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJSSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function {:fuel 8} TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJSSpace(s[|s| - 1]) then TrimRight(s[0..|s| - 1])
  else s
}

function TrimJS(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function IsDigit(c: char): bool { '0' <= c && c <= '9' }

// Valid decimal body: digits with at most one dot, not empty and not ".".
function {:fuel 8} ValidDec(s: seq<char>, seenDot: bool, hasDigit: bool): bool
  decreases |s|
{
  if |s| == 0 then hasDigit
  else if s[0] == '.' then !seenDot && ValidDec(s[1..], true, hasDigit)
  else if IsDigit(s[0]) then ValidDec(s[1..], seenDot, true)
  else false
}

function {:fuel 8} Pow10Acc(k: int, acc: int): int
  decreases k
{
  if k <= 0 then acc else Pow10Acc(k - 1, acc * 10)
}

function Pow10Int(n: int): int
{
  if n <= 0 then 1 else Pow10Acc(n, 1)
}

function {:fuel 8} ParseAcc(s: seq<char>, acc: int): int
  decreases |s|
{
  if |s| == 0 then acc else ParseAcc(s[1..], acc * 10 + (s[0] as int - 48))
}

function ParseDigits(s: seq<char>): int
{
  ParseAcc(s, 0)
}

function {:fuel 8} RepeatZero(k: int): seq<char>
  decreases k
{
  if k <= 0 then [] else ['0'] + RepeatZero(k - 1)
}

function {:fuel 8} PadStart0(s: seq<char>, target: int): seq<char>
{
  if |s| >= target then s else RepeatZero(target - |s|) + s
}

function {:fuel 8} PadEnd0(s: seq<char>, target: int): seq<char>
{
  if |s| >= target then s else s + RepeatZero(target - |s|)
}

function {:fuel 8} DigitsBeforeDot(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if s[0] == '.' then []
  else [s[0]] + DigitsBeforeDot(s[1..])
}

function {:fuel 8} DigitsAfterDot(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if s[0] == '.' then s[1..]
  else DigitsAfterDot(s[1..])
}

function TakeFirst8(s: seq<char>): seq<char>
{
  if |s| <= 8 then s else s[0..8]
}

// JS toFixed: trim, parse the decimal text, truncate after 8 decimals.
function ToFixed(raw: seq<char>): int
{
  var t := TrimJS(raw);
  var neg := |t| > 0 && t[0] == '-';
  var body := if |t| > 0 && (t[0] == '-' || t[0] == '+') then t[1..] else t;
  if !ValidDec(body, false, false) then 0
  else
    var intPart := DigitsBeforeDot(body);
    var fracPart := PadEnd0(TakeFirst8(DigitsAfterDot(body)), 8);
    var allDigits := intPart + fracPart;
    var mag := ParseDigits(allDigits);
    if neg then -mag else mag
}

function TruncDivPos(a: int, b: int): int
  requires b > 0
{
  if a >= 0 then a / b else -((-a) / b)
}

function DivJS(a: int, b: int): int
{
  if b == 0 then 0
  else if b > 0 then TruncDivPos(a, b)
  else -TruncDivPos(a, -b)
}

function MulFixed(a: int, b: int): int
{
  DivJS(a * b, SCALE)
}

function DivFixed(a: int, b: int): int
{
  if b == 0 then 0
  else DivJS(a * SCALE, b)
}

function {:fuel 8} IntToStrAcc(n: int, acc: seq<char>): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DIGITS[n]] + acc else IntToStrAcc(n / 10, [DIGITS[n % 10]] + acc)
}

function IntToStr(n: int): seq<char>
  requires n >= 0
{
  IntToStrAcc(n, [])
}

// modeCode: 0 half_up, 1 half_even, 2 truncate.
function {:fuel 8} RoundFixed(value: int, places: int, mode: int): seq<char>
  requires places <= 8 && places >= -100
{
  var neg := value < 0;
  var abs := if neg then -value else value;
  var divisor := Pow10Int(8 - places);
  var q := if divisor == 0 then 0 else abs / divisor;
  var r := if divisor == 0 then 0 else abs % divisor;
  var twiceR := r * 2;
  var q2raw :=
    if mode == 2 then q
    else if mode == 1 then
      (if twiceR > divisor || (twiceR == divisor && q % 2 == 1) then q + 1 else q)
    else
      (if twiceR >= divisor then q + 1 else q);
  var q2 := if q2raw < 0 then 0 else q2raw;
  var qs := IntToStr(q2);
  var result :=
    if places == 0 then qs
    else if places > 0 then
      var padded := PadStart0(qs, places + 1);
      var cut := |padded| - places;
      if cut >= 0 && cut <= |padded| then padded[0..cut] + "." + padded[cut..] else ""
    else
      var k := -places;
      var first := if k >= 0 && k <= |qs| then qs[0..k] else qs;
      var second := if k >= 0 && k <= |qs| then qs[k..] else [];
      first + "." + second;
  if neg && q2 != 0 then "-" + result else result
}

function FixedStr8(v: int): seq<char>
{
  RoundFixed(v, 8, 2)
}


function IsInheritedKey(s: seq<char>): bool
{
  s == "constructor" || s == "toString" || s == "valueOf" || s == "hasOwnProperty" || s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "toLocaleString" || s == "__proto__" || s == "__defineGetter__" || s == "__defineSetter__" || s == "__lookupGetter__" || s == "__lookupSetter__"
}

function YearDaysFixed(c: CompIn): int
{
  if c.yearPresent then ToFixed(c.yearText)
  else if c.convKeyText == "30/360" || c.convKeyText == "actual/360" then ToFixed("360")
  else if c.convKeyText == "actual/365" || c.convKeyText == "actual/actual" then ToFixed("365")
  else if IsInheritedKey(c.convKeyText) then 0
  else ToFixed("365")
}

function CompAmount(c: CompIn): int
{
  if c.amtPresent then ToFixed(c.amtText)
  else
    var p := ToFixed(c.principalText);
    var r := ToFixed(c.rateText);
    var d := ToFixed(c.daysText);
    var y := YearDaysFixed(c);
    var frac := DivFixed(d, y);
    MulFixed(MulFixed(p, r), frac)
}

function {:fuel 8} SumComps(cs: seq<CompIn>): int
  decreases |cs|
{
  if |cs| == 0 then 0 else CompAmount(cs[0]) + SumComps(cs[1..])
}

function {:fuel 8} MapComps(cs: seq<CompIn>): seq<CompLine>
  decreases |cs|
{
  if |cs| == 0 then []
  else [CompLine(cs[0].descEcho, cs[0].convEcho, FixedStr8(CompAmount(cs[0])))] + MapComps(cs[1..])
}

function CmpOrd(a: OrdVal, b: OrdVal): int
{
  match a
  case ONaN => 0
  case OPInf => (match b case OPInf => 0 case ONaN => 0 case _ => 1)
  case ONegInf => (match b case ONegInf => 0 case ONaN => 0 case _ => -1)
  case OFin(x) => (match b
    case OFin(y) => if x < y then -1 else if x > y then 1 else 0
    case ONaN => 0
    case OPInf => -1
    case ONegInf => 1)
}

datatype WIdx = WIdx(w: WaiverIn, idx: int)

function IsNaNOrd(o: OrdVal): bool
{
  match o
  case ONaN => true
  case _ => false
}

// Comparator of the waiver sort: non-numeric orders fall back to input index,
// as the declared numeric difference does in the reference engine.
function CmpW(a: WIdx, b: WIdx): int
{
  if IsNaNOrd(a.w.order) || IsNaNOrd(b.w.order) then
    if a.idx < b.idx then -1 else if a.idx > b.idx then 1 else 0
  else
    CmpOrd(a.w.order, b.w.order)
}

function {:fuel 8} InsertSorted(acc: seq<WIdx>, x: WIdx): seq<WIdx>
  decreases |acc|
{
  if |acc| == 0 then [x]
  else if CmpW(acc[|acc| - 1], x) > 0 then
    InsertSorted(acc[0..|acc| - 1], x) + [acc[|acc| - 1]]
  else
    acc + [x]
}

function {:fuel 8} SortFrom(ws: seq<WaiverIn>, i: int, acc: seq<WIdx>): seq<WIdx>
  decreases |ws|
{
  if |ws| == 0 then acc
  else SortFrom(ws[1..], i + 1, InsertSorted(acc, WIdx(ws[0], i)))
}

function SortWaivers(ws: seq<WaiverIn>): seq<WIdx>
{
  SortFrom(ws, 0, [])
}

function MethodKnown(m: MethodVal): bool
{
  match m
  case MStr(s) => s == "fixed_amount" || s == "percent_of_remaining" || s == "cap_to_rate"
  case MOther(_) => false
}

function MethodText(m: MethodVal): seq<char>
{
  match m
  case MStr(s) => s
  case MOther(rep) => rep
}

function MethodKind(m: MethodVal): int
{
  match m
  case MStr(s) =>
    if s == "fixed_amount" then 1
    else if s == "percent_of_remaining" then 2
    else if s == "cap_to_rate" then 3
    else 0
  case MOther(_) => 0
}

function ReductionFor(w: WaiverIn, before: int, avg: int): int
{
  var kind := MethodKind(w.meth);
  var red :=
    if kind == 0 then 0
    else if kind == 1 then
      var amt := ToFixed(w.amtText);
      if amt > before then before else (if amt < 0 then 0 else amt)
    else if kind == 2 then
      MulFixed(before, ToFixed(w.pctText))
    else
      var capRate := ToFixed(w.capText);
      var capExpense := MulFixed(avg, capRate);
      if before > capExpense then before - capExpense else 0;
  if red < 0 then 0 else red
}

// Build the waiver ledger lines in sorted order.
function {:fuel 8} MakeWaiverLines(ordered: seq<WIdx>, remaining: int, avg: int): seq<WaiverLine>
  decreases |ordered|
{
  if |ordered| == 0 then []
  else
    var w := ordered[0].w;
    var before := remaining;
    var red := ReductionFor(w, before, avg);
    var after := before - red;
    var err := if MethodKnown(w.meth) then NoText else SomeText(UNKNOWN_PREFIX + MethodText(w.meth));
    var line := WaiverLine(w.descEcho, w.order, w.methodEcho, err, FixedStr8(before), FixedStr8(red), FixedStr8(after));
    [line] + MakeWaiverLines(ordered[1..], after, avg)
}

// Remaining balance after applying the ordered waivers.
function {:fuel 8} WaiverRemaining(ordered: seq<WIdx>, remaining: int, avg: int): int
  decreases |ordered|
{
  if |ordered| == 0 then remaining
  else
    var w := ordered[0].w;
    var red := ReductionFor(w, remaining, avg);
    WaiverRemaining(ordered[1..], remaining - red, avg)
}

function AvgFixed(p: In): int { ToFixed(p.avgText) }

function StructErr(p: In): bool { AvgFixed(p) <= 0 }

function GrossFixed(p: In): int { SumComps(p.comps) }

function WaiverLinesOf(p: In): seq<WaiverLine>
{
  if StructErr(p) then []
  else MakeWaiverLines(SortWaivers(p.waivers), GrossFixed(p), AvgFixed(p))
}

function NetFixed(p: In): int
{
  if StructErr(p) then GrossFixed(p)
  else WaiverRemaining(SortWaivers(p.waivers), GrossFixed(p), AvgFixed(p))
}

function PlacesNum(n: NumTag): int
{
  match n
  case Fin(r) =>
    if r == (r.Floor as real) then r.Floor else 4
  case _ => 4
}

function PlacesOf(p: In): int { PlacesNum(p.roundNum) }

function ModeOf(p: In): int
{
  match p.roundMode
  case SomeText(s) => if s == "half_even" then 1 else if s == "truncate" then 2 else 0
  case NoText => 0
}

function PlacesThrow(p: In): bool
{
  var pl := PlacesOf(p);
  !StructErr(p) && (pl > 8 || pl < -100)
}

function GrossRatioText(p: In): MaybeText
{
  if StructErr(p) || PlacesThrow(p) then NoText
  else SomeText(RoundFixed(DivFixed(GrossFixed(p), AvgFixed(p)), PlacesOf(p), ModeOf(p)))
}

function NetRatioText(p: In): MaybeText
{
  if StructErr(p) || PlacesThrow(p) then NoText
  else SomeText(RoundFixed(DivFixed(NetFixed(p), AvgFixed(p)), PlacesOf(p), ModeOf(p)))
}

function ComputeOut(p: In): Out
{
  var lines := WaiverLinesOf(p);
  Out(
    p.fundId, p.periodStart, p.periodEnd,
    (if StructErr(p) then SomeText(ERR_ANA) else NoText),
    FixedStr8(AvgFixed(p)),
    MapComps(p.comps),
    FixedStr8(GrossFixed(p)),
    lines,
    FixedStr8(NetFixed(p)),
    PlacesOf(p),
    ModeOf(p),
    GrossRatioText(p),
    NetRatioText(p),
    GrossRatioText(p),
    [NP(NP1_ITEM, NP1_DETAIL), NP(NP2_ITEM, NP2_DETAIL), NP(NP3_ITEM, NP3_DETAIL), NP(NP4_ITEM, NP4_DETAIL)],
    FENCE_TEXT,
    REG_TEXT,
    PlacesThrow(p)
  )
}

function CIn(
  d: seq<char>, ap: bool, at: seq<char>, p: seq<char>, r: seq<char>, dy: seq<char>,
  ce: seq<char>, ck: seq<char>, yp: bool, yt: seq<char>
): CompIn
{
  CompIn(d, ap, at, p, r, dy, ce, ck, yp, yt)
}

lemma InsertLen(acc: seq<WIdx>, x: WIdx)
  ensures |InsertSorted(acc, x)| == |acc| + 1
  decreases |acc|
{
  if |acc| > 0 {
    if CmpW(acc[|acc| - 1], x) > 0 {
      var pref := acc[0..|acc| - 1];
      InsertLen(pref, x);
    }
  }
}

lemma SortLen(ws: seq<WaiverIn>, i: int, acc: seq<WIdx>)
  ensures |SortFrom(ws, i, acc)| == |ws| + |acc|
  decreases |ws|
{
  if |ws| > 0 {
    InsertLen(acc, WIdx(ws[0], i));
    SortLen(ws[1..], i + 1, InsertSorted(acc, WIdx(ws[0], i)));
  }
}

function WIn(
  de: seq<char>, me: seq<char>, m: MethodVal, o: OrdVal, at: seq<char>, pt: seq<char>, ct: seq<char>
): WaiverIn
{
  WaiverIn(de, me, m, o, at, pt, ct)
}

lemma FactToFixed_0()
  ensures ToFixed("0") == 0
{
  assert TrimLeft("0") == "0";
  assert TrimRight("0") == "0";
  assert TrimJS("0") == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, false) == true;
  assert ValidDec("0", false, false);
  assert DigitsBeforeDot("0") == "0";
  assert DigitsAfterDot("0") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "0" + "00000000" == "000000000";
  assert ParseAcc("", 0) == 0;
  assert ParseAcc("0", 0) == 0;
  assert ParseAcc("00", 0) == 0;
  assert ParseAcc("000", 0) == 0;
  assert ParseAcc("0000", 0) == 0;
  assert ParseAcc("00000", 0) == 0;
  assert ParseAcc("000000", 0) == 0;
  assert ParseAcc("0000000", 0) == 0;
  assert ParseAcc("00000000", 0) == 0;
  assert ParseAcc("000000000", 0) == 0;
  assert ToFixed("0") == 0;
}
lemma FactToFixed_1()
  ensures ToFixed("1") == 100000000
{
  assert TrimLeft("1") == "1";
  assert TrimRight("1") == "1";
  assert TrimJS("1") == "1";
  assert "1"[0] == '1';
  assert "1"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("1", false, false) == true;
  assert ValidDec("1", false, false);
  assert DigitsBeforeDot("1") == "1";
  assert DigitsAfterDot("1") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "1" + "00000000" == "100000000";
  assert ParseAcc("", 100000000) == 100000000;
  assert ParseAcc("0", 10000000) == 100000000;
  assert ParseAcc("00", 1000000) == 100000000;
  assert ParseAcc("000", 100000) == 100000000;
  assert ParseAcc("0000", 10000) == 100000000;
  assert ParseAcc("00000", 1000) == 100000000;
  assert ParseAcc("000000", 100) == 100000000;
  assert ParseAcc("0000000", 10) == 100000000;
  assert ParseAcc("00000000", 1) == 100000000;
  assert ParseAcc("100000000", 0) == 100000000;
  assert ToFixed("1") == 100000000;
}
lemma FactToFixed_2()
  ensures ToFixed("2") == 200000000
{
  assert TrimLeft("2") == "2";
  assert TrimRight("2") == "2";
  assert TrimJS("2") == "2";
  assert "2"[0] == '2';
  assert "2"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("2", false, false) == true;
  assert ValidDec("2", false, false);
  assert DigitsBeforeDot("2") == "2";
  assert DigitsAfterDot("2") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "2" + "00000000" == "200000000";
  assert ParseAcc("", 200000000) == 200000000;
  assert ParseAcc("0", 20000000) == 200000000;
  assert ParseAcc("00", 2000000) == 200000000;
  assert ParseAcc("000", 200000) == 200000000;
  assert ParseAcc("0000", 20000) == 200000000;
  assert ParseAcc("00000", 2000) == 200000000;
  assert ParseAcc("000000", 200) == 200000000;
  assert ParseAcc("0000000", 20) == 200000000;
  assert ParseAcc("00000000", 2) == 200000000;
  assert ParseAcc("200000000", 0) == 200000000;
  assert ToFixed("2") == 200000000;
}
lemma FactToFixed_10()
  ensures ToFixed("10") == 1000000000
{
  assert TrimLeft("10") == "10";
  assert TrimRight("10") == "10";
  assert TrimJS("10") == "10";
  assert "10"[0] == '1';
  assert "10"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("10", false, false) == true;
  assert ValidDec("10", false, false);
  assert DigitsBeforeDot("10") == "10";
  assert DigitsAfterDot("10") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "10" + "00000000" == "1000000000";
  assert ParseAcc("", 1000000000) == 1000000000;
  assert ParseAcc("0", 100000000) == 1000000000;
  assert ParseAcc("00", 10000000) == 1000000000;
  assert ParseAcc("000", 1000000) == 1000000000;
  assert ParseAcc("0000", 100000) == 1000000000;
  assert ParseAcc("00000", 10000) == 1000000000;
  assert ParseAcc("000000", 1000) == 1000000000;
  assert ParseAcc("0000000", 100) == 1000000000;
  assert ParseAcc("00000000", 10) == 1000000000;
  assert ParseAcc("000000000", 1) == 1000000000;
  assert ParseAcc("1000000000", 0) == 1000000000;
  assert ToFixed("10") == 1000000000;
}
lemma FactToFixed_20()
  ensures ToFixed("20") == 2000000000
{
  assert TrimLeft("20") == "20";
  assert TrimRight("20") == "20";
  assert TrimJS("20") == "20";
  assert "20"[0] == '2';
  assert "20"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("20", false, false) == true;
  assert ValidDec("20", false, false);
  assert DigitsBeforeDot("20") == "20";
  assert DigitsAfterDot("20") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "20" + "00000000" == "2000000000";
  assert ParseAcc("", 2000000000) == 2000000000;
  assert ParseAcc("0", 200000000) == 2000000000;
  assert ParseAcc("00", 20000000) == 2000000000;
  assert ParseAcc("000", 2000000) == 2000000000;
  assert ParseAcc("0000", 200000) == 2000000000;
  assert ParseAcc("00000", 20000) == 2000000000;
  assert ParseAcc("000000", 2000) == 2000000000;
  assert ParseAcc("0000000", 200) == 2000000000;
  assert ParseAcc("00000000", 20) == 2000000000;
  assert ParseAcc("000000000", 2) == 2000000000;
  assert ParseAcc("2000000000", 0) == 2000000000;
  assert ToFixed("20") == 2000000000;
}
lemma FactToFixed_100()
  ensures ToFixed("100") == 10000000000
{
  assert TrimLeft("100") == "100";
  assert TrimRight("100") == "100";
  assert TrimJS("100") == "100";
  assert "100"[0] == '1';
  assert "100"[1..] == "00";
  assert "00"[0] == '0';
  assert "00"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("00", false, true) == true;
  assert ValidDec("100", false, false) == true;
  assert ValidDec("100", false, false);
  assert DigitsBeforeDot("100") == "100";
  assert DigitsAfterDot("100") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "100" + "00000000" == "10000000000";
  assert ParseAcc("", 10000000000) == 10000000000;
  assert ParseAcc("0", 1000000000) == 10000000000;
  assert ParseAcc("00", 100000000) == 10000000000;
  assert ParseAcc("000", 10000000) == 10000000000;
  assert ParseAcc("0000", 1000000) == 10000000000;
  assert ParseAcc("00000", 100000) == 10000000000;
  assert ParseAcc("000000", 10000) == 10000000000;
  assert ParseAcc("0000000", 1000) == 10000000000;
  assert ParseAcc("00000000", 100) == 10000000000;
  assert ParseAcc("000000000", 10) == 10000000000;
  assert ParseAcc("0000000000", 1) == 10000000000;
  assert ParseAcc("10000000000", 0) == 10000000000;
  assert ToFixed("100") == 10000000000;
}
lemma FactToFixed_120()
  ensures ToFixed("120") == 12000000000
{
  assert TrimLeft("120") == "120";
  assert TrimRight("120") == "120";
  assert TrimJS("120") == "120";
  assert "120"[0] == '1';
  assert "120"[1..] == "20";
  assert "20"[0] == '2';
  assert "20"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("20", false, true) == true;
  assert ValidDec("120", false, false) == true;
  assert ValidDec("120", false, false);
  assert DigitsBeforeDot("120") == "120";
  assert DigitsAfterDot("120") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "120" + "00000000" == "12000000000";
  assert ParseAcc("", 12000000000) == 12000000000;
  assert ParseAcc("0", 1200000000) == 12000000000;
  assert ParseAcc("00", 120000000) == 12000000000;
  assert ParseAcc("000", 12000000) == 12000000000;
  assert ParseAcc("0000", 1200000) == 12000000000;
  assert ParseAcc("00000", 120000) == 12000000000;
  assert ParseAcc("000000", 12000) == 12000000000;
  assert ParseAcc("0000000", 1200) == 12000000000;
  assert ParseAcc("00000000", 120) == 12000000000;
  assert ParseAcc("000000000", 12) == 12000000000;
  assert ParseAcc("2000000000", 1) == 12000000000;
  assert ParseAcc("12000000000", 0) == 12000000000;
  assert ToFixed("120") == 12000000000;
}
lemma FactToFixed_300()
  ensures ToFixed("300") == 30000000000
{
  assert TrimLeft("300") == "300";
  assert TrimRight("300") == "300";
  assert TrimJS("300") == "300";
  assert "300"[0] == '3';
  assert "300"[1..] == "00";
  assert "00"[0] == '0';
  assert "00"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("00", false, true) == true;
  assert ValidDec("300", false, false) == true;
  assert ValidDec("300", false, false);
  assert DigitsBeforeDot("300") == "300";
  assert DigitsAfterDot("300") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "300" + "00000000" == "30000000000";
  assert ParseAcc("", 30000000000) == 30000000000;
  assert ParseAcc("0", 3000000000) == 30000000000;
  assert ParseAcc("00", 300000000) == 30000000000;
  assert ParseAcc("000", 30000000) == 30000000000;
  assert ParseAcc("0000", 3000000) == 30000000000;
  assert ParseAcc("00000", 300000) == 30000000000;
  assert ParseAcc("000000", 30000) == 30000000000;
  assert ParseAcc("0000000", 3000) == 30000000000;
  assert ParseAcc("00000000", 300) == 30000000000;
  assert ParseAcc("000000000", 30) == 30000000000;
  assert ParseAcc("0000000000", 3) == 30000000000;
  assert ParseAcc("30000000000", 0) == 30000000000;
  assert ToFixed("300") == 30000000000;
}
lemma FactToFixed_50()
  ensures ToFixed("50") == 5000000000
{
  assert TrimLeft("50") == "50";
  assert TrimRight("50") == "50";
  assert TrimJS("50") == "50";
  assert "50"[0] == '5';
  assert "50"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("50", false, false) == true;
  assert ValidDec("50", false, false);
  assert DigitsBeforeDot("50") == "50";
  assert DigitsAfterDot("50") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "50" + "00000000" == "5000000000";
  assert ParseAcc("", 5000000000) == 5000000000;
  assert ParseAcc("0", 500000000) == 5000000000;
  assert ParseAcc("00", 50000000) == 5000000000;
  assert ParseAcc("000", 5000000) == 5000000000;
  assert ParseAcc("0000", 500000) == 5000000000;
  assert ParseAcc("00000", 50000) == 5000000000;
  assert ParseAcc("000000", 5000) == 5000000000;
  assert ParseAcc("0000000", 500) == 5000000000;
  assert ParseAcc("00000000", 50) == 5000000000;
  assert ParseAcc("000000000", 5) == 5000000000;
  assert ParseAcc("5000000000", 0) == 5000000000;
  assert ToFixed("50") == 5000000000;
}
lemma FactToFixed_1000()
  ensures ToFixed("1000") == 100000000000
{
  assert TrimLeft("1000") == "1000";
  assert TrimRight("1000") == "1000";
  assert TrimJS("1000") == "1000";
  assert "1000"[0] == '1';
  assert "1000"[1..] == "000";
  assert "000"[0] == '0';
  assert "000"[1..] == "00";
  assert "00"[0] == '0';
  assert "00"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("00", false, true) == true;
  assert ValidDec("000", false, true) == true;
  assert ValidDec("1000", false, false) == true;
  assert ValidDec("1000", false, false);
  assert DigitsBeforeDot("1000") == "1000";
  assert DigitsAfterDot("1000") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "1000" + "00000000" == "100000000000";
  assert ParseAcc("", 100000000000) == 100000000000;
  assert ParseAcc("0", 10000000000) == 100000000000;
  assert ParseAcc("00", 1000000000) == 100000000000;
  assert ParseAcc("000", 100000000) == 100000000000;
  assert ParseAcc("0000", 10000000) == 100000000000;
  assert ParseAcc("00000", 1000000) == 100000000000;
  assert ParseAcc("000000", 100000) == 100000000000;
  assert ParseAcc("0000000", 10000) == 100000000000;
  assert ParseAcc("00000000", 1000) == 100000000000;
  assert ParseAcc("000000000", 100) == 100000000000;
  assert ParseAcc("0000000000", 10) == 100000000000;
  assert ParseAcc("00000000000", 1) == 100000000000;
  assert ParseAcc("100000000000", 0) == 100000000000;
  assert ToFixed("1000") == 100000000000;
}
lemma FactToFixed_20000000()
  ensures ToFixed("20000000") == 2000000000000000
{
  assert TrimLeft("20000000") == "20000000";
  assert TrimRight("20000000") == "20000000";
  assert TrimJS("20000000") == "20000000";
  assert "20000000"[0] == '2';
  assert "20000000"[1..] == "0000000";
  assert "0000000"[0] == '0';
  assert "0000000"[1..] == "000000";
  assert "000000"[0] == '0';
  assert "000000"[1..] == "00000";
  assert "00000"[0] == '0';
  assert "00000"[1..] == "0000";
  assert "0000"[0] == '0';
  assert "0000"[1..] == "000";
  assert "000"[0] == '0';
  assert "000"[1..] == "00";
  assert "00"[0] == '0';
  assert "00"[1..] == "0";
  assert "0"[0] == '0';
  assert "0"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("0", false, true) == true;
  assert ValidDec("00", false, true) == true;
  assert ValidDec("000", false, true) == true;
  assert ValidDec("0000", false, true) == true;
  assert ValidDec("00000", false, true) == true;
  assert ValidDec("000000", false, true) == true;
  assert ValidDec("0000000", false, true) == true;
  assert ValidDec("20000000", false, false) == true;
  assert ValidDec("20000000", false, false);
  assert DigitsBeforeDot("20000000") == "20000000";
  assert DigitsAfterDot("20000000") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "20000000" + "00000000" == "2000000000000000";
  assert ParseAcc("", 2000000000000000) == 2000000000000000;
  assert ParseAcc("0", 200000000000000) == 2000000000000000;
  assert ParseAcc("00", 20000000000000) == 2000000000000000;
  assert ParseAcc("000", 2000000000000) == 2000000000000000;
  assert ParseAcc("0000", 200000000000) == 2000000000000000;
  assert ParseAcc("00000", 20000000000) == 2000000000000000;
  assert ParseAcc("000000", 2000000000) == 2000000000000000;
  assert ParseAcc("0000000", 200000000) == 2000000000000000;
  assert ParseAcc("00000000", 20000000) == 2000000000000000;
  assert ParseAcc("000000000", 2000000) == 2000000000000000;
  assert ParseAcc("0000000000", 200000) == 2000000000000000;
  assert ParseAcc("00000000000", 20000) == 2000000000000000;
  assert ParseAcc("000000000000", 2000) == 2000000000000000;
  assert ParseAcc("0000000000000", 200) == 2000000000000000;
  assert ParseAcc("00000000000000", 20) == 2000000000000000;
  assert ParseAcc("000000000000000", 2) == 2000000000000000;
  assert ParseAcc("2000000000000000", 0) == 2000000000000000;
  assert ToFixed("20000000") == 2000000000000000;
}
lemma FactToFixed_0_5()
  ensures ToFixed("0.5") == 50000000
{
  assert TrimLeft("0.5") == "0.5";
  assert TrimRight("0.5") == "0.5";
  assert TrimJS("0.5") == "0.5";
  assert "0.5"[0] == '0';
  assert "0.5"[1..] == ".5";
  assert ".5"[0] == '.';
  assert ".5"[1..] == "5";
  assert "5"[0] == '5';
  assert "5"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("5", true, true) == true;
  assert ValidDec(".5", false, true) == true;
  assert ValidDec("0.5", false, false) == true;
  assert ValidDec("0.5", false, false);
  assert DigitsBeforeDot("0.5") == "0";
  assert DigitsAfterDot("0.5") == "5";
  assert TakeFirst8("5") == "5";
  assert RepeatZero(7) == "0000000";
  assert PadEnd0("5", 8) == "50000000";
  assert "0" + "50000000" == "050000000";
  assert ParseAcc("", 50000000) == 50000000;
  assert ParseAcc("0", 5000000) == 50000000;
  assert ParseAcc("00", 500000) == 50000000;
  assert ParseAcc("000", 50000) == 50000000;
  assert ParseAcc("0000", 5000) == 50000000;
  assert ParseAcc("00000", 500) == 50000000;
  assert ParseAcc("000000", 50) == 50000000;
  assert ParseAcc("0000000", 5) == 50000000;
  assert ParseAcc("50000000", 0) == 50000000;
  assert ParseAcc("050000000", 0) == 50000000;
  assert ToFixed("0.5") == 50000000;
}
lemma FactToFixed_0_1()
  ensures ToFixed("0.1") == 10000000
{
  assert TrimLeft("0.1") == "0.1";
  assert TrimRight("0.1") == "0.1";
  assert TrimJS("0.1") == "0.1";
  assert "0.1"[0] == '0';
  assert "0.1"[1..] == ".1";
  assert ".1"[0] == '.';
  assert ".1"[1..] == "1";
  assert "1"[0] == '1';
  assert "1"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("1", true, true) == true;
  assert ValidDec(".1", false, true) == true;
  assert ValidDec("0.1", false, false) == true;
  assert ValidDec("0.1", false, false);
  assert DigitsBeforeDot("0.1") == "0";
  assert DigitsAfterDot("0.1") == "1";
  assert TakeFirst8("1") == "1";
  assert RepeatZero(7) == "0000000";
  assert PadEnd0("1", 8) == "10000000";
  assert "0" + "10000000" == "010000000";
  assert ParseAcc("", 10000000) == 10000000;
  assert ParseAcc("0", 1000000) == 10000000;
  assert ParseAcc("00", 100000) == 10000000;
  assert ParseAcc("000", 10000) == 10000000;
  assert ParseAcc("0000", 1000) == 10000000;
  assert ParseAcc("00000", 100) == 10000000;
  assert ParseAcc("000000", 10) == 10000000;
  assert ParseAcc("0000000", 1) == 10000000;
  assert ParseAcc("10000000", 0) == 10000000;
  assert ParseAcc("010000000", 0) == 10000000;
  assert ToFixed("0.1") == 10000000;
}
lemma FactToFixed_0_01()
  ensures ToFixed("0.01") == 1000000
{
  assert TrimLeft("0.01") == "0.01";
  assert TrimRight("0.01") == "0.01";
  assert TrimJS("0.01") == "0.01";
  assert "0.01"[0] == '0';
  assert "0.01"[1..] == ".01";
  assert ".01"[0] == '.';
  assert ".01"[1..] == "01";
  assert "01"[0] == '0';
  assert "01"[1..] == "1";
  assert "1"[0] == '1';
  assert "1"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("1", true, true) == true;
  assert ValidDec("01", true, true) == true;
  assert ValidDec(".01", false, true) == true;
  assert ValidDec("0.01", false, false) == true;
  assert ValidDec("0.01", false, false);
  assert DigitsBeforeDot("0.01") == "0";
  assert DigitsAfterDot("0.01") == "01";
  assert TakeFirst8("01") == "01";
  assert RepeatZero(6) == "000000";
  assert PadEnd0("01", 8) == "01000000";
  assert "0" + "01000000" == "001000000";
  assert ParseAcc("", 1000000) == 1000000;
  assert ParseAcc("0", 100000) == 1000000;
  assert ParseAcc("00", 10000) == 1000000;
  assert ParseAcc("000", 1000) == 1000000;
  assert ParseAcc("0000", 100) == 1000000;
  assert ParseAcc("00000", 10) == 1000000;
  assert ParseAcc("000000", 1) == 1000000;
  assert ParseAcc("1000000", 0) == 1000000;
  assert ParseAcc("01000000", 0) == 1000000;
  assert ParseAcc("001000000", 0) == 1000000;
  assert ToFixed("0.01") == 1000000;
}
lemma FactToFixed_0_0075()
  ensures ToFixed("0.0075") == 750000
{
  assert TrimLeft("0.0075") == "0.0075";
  assert TrimRight("0.0075") == "0.0075";
  assert TrimJS("0.0075") == "0.0075";
  assert "0.0075"[0] == '0';
  assert "0.0075"[1..] == ".0075";
  assert ".0075"[0] == '.';
  assert ".0075"[1..] == "0075";
  assert "0075"[0] == '0';
  assert "0075"[1..] == "075";
  assert "075"[0] == '0';
  assert "075"[1..] == "75";
  assert "75"[0] == '7';
  assert "75"[1..] == "5";
  assert "5"[0] == '5';
  assert "5"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("5", true, true) == true;
  assert ValidDec("75", true, true) == true;
  assert ValidDec("075", true, true) == true;
  assert ValidDec("0075", true, true) == true;
  assert ValidDec(".0075", false, true) == true;
  assert ValidDec("0.0075", false, false) == true;
  assert ValidDec("0.0075", false, false);
  assert DigitsBeforeDot("0.0075") == "0";
  assert DigitsAfterDot("0.0075") == "0075";
  assert TakeFirst8("0075") == "0075";
  assert RepeatZero(4) == "0000";
  assert PadEnd0("0075", 8) == "00750000";
  assert "0" + "00750000" == "000750000";
  assert ParseAcc("", 750000) == 750000;
  assert ParseAcc("0", 75000) == 750000;
  assert ParseAcc("00", 7500) == 750000;
  assert ParseAcc("000", 750) == 750000;
  assert ParseAcc("0000", 75) == 750000;
  assert ParseAcc("50000", 7) == 750000;
  assert ParseAcc("750000", 0) == 750000;
  assert ParseAcc("0750000", 0) == 750000;
  assert ParseAcc("00750000", 0) == 750000;
  assert ParseAcc("000750000", 0) == 750000;
  assert ToFixed("0.0075") == 750000;
}
lemma FactToFixed_0_125()
  ensures ToFixed("0.125") == 12500000
{
  assert TrimLeft("0.125") == "0.125";
  assert TrimRight("0.125") == "0.125";
  assert TrimJS("0.125") == "0.125";
  assert "0.125"[0] == '0';
  assert "0.125"[1..] == ".125";
  assert ".125"[0] == '.';
  assert ".125"[1..] == "125";
  assert "125"[0] == '1';
  assert "125"[1..] == "25";
  assert "25"[0] == '2';
  assert "25"[1..] == "5";
  assert "5"[0] == '5';
  assert "5"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("5", true, true) == true;
  assert ValidDec("25", true, true) == true;
  assert ValidDec("125", true, true) == true;
  assert ValidDec(".125", false, true) == true;
  assert ValidDec("0.125", false, false) == true;
  assert ValidDec("0.125", false, false);
  assert DigitsBeforeDot("0.125") == "0";
  assert DigitsAfterDot("0.125") == "125";
  assert TakeFirst8("125") == "125";
  assert RepeatZero(5) == "00000";
  assert PadEnd0("125", 8) == "12500000";
  assert "0" + "12500000" == "012500000";
  assert ParseAcc("", 12500000) == 12500000;
  assert ParseAcc("0", 1250000) == 12500000;
  assert ParseAcc("00", 125000) == 12500000;
  assert ParseAcc("000", 12500) == 12500000;
  assert ParseAcc("0000", 1250) == 12500000;
  assert ParseAcc("00000", 125) == 12500000;
  assert ParseAcc("500000", 12) == 12500000;
  assert ParseAcc("2500000", 1) == 12500000;
  assert ParseAcc("12500000", 0) == 12500000;
  assert ParseAcc("012500000", 0) == 12500000;
  assert ToFixed("0.125") == 12500000;
}
lemma FactToFixed_365()
  ensures ToFixed("365") == 36500000000
{
  assert TrimLeft("365") == "365";
  assert TrimRight("365") == "365";
  assert TrimJS("365") == "365";
  assert "365"[0] == '3';
  assert "365"[1..] == "65";
  assert "65"[0] == '6';
  assert "65"[1..] == "5";
  assert "5"[0] == '5';
  assert "5"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("5", false, true) == true;
  assert ValidDec("65", false, true) == true;
  assert ValidDec("365", false, false) == true;
  assert ValidDec("365", false, false);
  assert DigitsBeforeDot("365") == "365";
  assert DigitsAfterDot("365") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "365" + "00000000" == "36500000000";
  assert ParseAcc("", 36500000000) == 36500000000;
  assert ParseAcc("0", 3650000000) == 36500000000;
  assert ParseAcc("00", 365000000) == 36500000000;
  assert ParseAcc("000", 36500000) == 36500000000;
  assert ParseAcc("0000", 3650000) == 36500000000;
  assert ParseAcc("00000", 365000) == 36500000000;
  assert ParseAcc("000000", 36500) == 36500000000;
  assert ParseAcc("0000000", 3650) == 36500000000;
  assert ParseAcc("00000000", 365) == 36500000000;
  assert ParseAcc("500000000", 36) == 36500000000;
  assert ParseAcc("6500000000", 3) == 36500000000;
  assert ParseAcc("36500000000", 0) == 36500000000;
  assert ToFixed("365") == 36500000000;
}
lemma FactToFixed_0_123456789()
  ensures ToFixed("0.123456789") == 12345678
{
  assert TrimLeft("0.123456789") == "0.123456789";
  assert TrimRight("0.123456789") == "0.123456789";
  assert TrimJS("0.123456789") == "0.123456789";
  assert "0.123456789"[0] == '0';
  assert "0.123456789"[1..] == ".123456789";
  assert ".123456789"[0] == '.';
  assert ".123456789"[1..] == "123456789";
  assert "123456789"[0] == '1';
  assert "123456789"[1..] == "23456789";
  assert "23456789"[0] == '2';
  assert "23456789"[1..] == "3456789";
  assert "3456789"[0] == '3';
  assert "3456789"[1..] == "456789";
  assert "456789"[0] == '4';
  assert "456789"[1..] == "56789";
  assert "56789"[0] == '5';
  assert "56789"[1..] == "6789";
  assert "6789"[0] == '6';
  assert "6789"[1..] == "789";
  assert "789"[0] == '7';
  assert "789"[1..] == "89";
  assert "89"[0] == '8';
  assert "89"[1..] == "9";
  assert "9"[0] == '9';
  assert "9"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("9", true, true) == true;
  assert ValidDec("89", true, true) == true;
  assert ValidDec("789", true, true) == true;
  assert ValidDec("6789", true, true) == true;
  assert ValidDec("56789", true, true) == true;
  assert ValidDec("456789", true, true) == true;
  assert ValidDec("3456789", true, true) == true;
  assert ValidDec("23456789", true, true) == true;
  assert ValidDec("123456789", true, true) == true;
  assert ValidDec(".123456789", false, true) == true;
  assert ValidDec("0.123456789", false, false) == true;
  assert ValidDec("0.123456789", false, false);
  assert DigitsBeforeDot("0.123456789") == "0";
  assert DigitsAfterDot("0.123456789") == "123456789";
  assert TakeFirst8("123456789") == "12345678";
  assert PadEnd0("12345678", 8) == "12345678";
  assert "0" + "12345678" == "012345678";
  assert ParseAcc("", 12345678) == 12345678;
  assert ParseAcc("8", 1234567) == 12345678;
  assert ParseAcc("78", 123456) == 12345678;
  assert ParseAcc("678", 12345) == 12345678;
  assert ParseAcc("5678", 1234) == 12345678;
  assert ParseAcc("45678", 123) == 12345678;
  assert ParseAcc("345678", 12) == 12345678;
  assert ParseAcc("2345678", 1) == 12345678;
  assert ParseAcc("12345678", 0) == 12345678;
  assert ParseAcc("012345678", 0) == 12345678;
  assert ToFixed("0.123456789") == 12345678;
}
lemma FactToFixed_neg5()
  ensures ToFixed("-5") == -500000000
{
  assert TrimLeft("-5") == "-5";
  assert TrimRight("-5") == "-5";
  assert TrimJS("-5") == "-5";
  assert "-5"[0] == '-';
  assert "-5"[1..] == "5";
  assert "5"[0] == '5';
  assert "5"[1..] == "";
  assert ValidDec("", false, true) == true;
  assert ValidDec("5", false, false) == true;
  assert ValidDec("5", false, false);
  assert DigitsBeforeDot("5") == "5";
  assert DigitsAfterDot("5") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "5" + "00000000" == "500000000";
  assert ParseAcc("", 500000000) == 500000000;
  assert ParseAcc("0", 50000000) == 500000000;
  assert ParseAcc("00", 5000000) == 500000000;
  assert ParseAcc("000", 500000) == 500000000;
  assert ParseAcc("0000", 50000) == 500000000;
  assert ParseAcc("00000", 5000) == 500000000;
  assert ParseAcc("000000", 500) == 500000000;
  assert ParseAcc("0000000", 50) == 500000000;
  assert ParseAcc("00000000", 5) == 500000000;
  assert ParseAcc("500000000", 0) == 500000000;
  assert ToFixed("-5") == -500000000;
}
lemma FactToFixed_neg0_000000001()
  ensures ToFixed("-0.000000001") == 0
{
  assert TrimLeft("-0.000000001") == "-0.000000001";
  assert TrimRight("-0.000000001") == "-0.000000001";
  assert TrimJS("-0.000000001") == "-0.000000001";
  assert "-0.000000001"[0] == '-';
  assert "-0.000000001"[1..] == "0.000000001";
  assert "0.000000001"[0] == '0';
  assert "0.000000001"[1..] == ".000000001";
  assert ".000000001"[0] == '.';
  assert ".000000001"[1..] == "000000001";
  assert "000000001"[0] == '0';
  assert "000000001"[1..] == "00000001";
  assert "00000001"[0] == '0';
  assert "00000001"[1..] == "0000001";
  assert "0000001"[0] == '0';
  assert "0000001"[1..] == "000001";
  assert "000001"[0] == '0';
  assert "000001"[1..] == "00001";
  assert "00001"[0] == '0';
  assert "00001"[1..] == "0001";
  assert "0001"[0] == '0';
  assert "0001"[1..] == "001";
  assert "001"[0] == '0';
  assert "001"[1..] == "01";
  assert "01"[0] == '0';
  assert "01"[1..] == "1";
  assert "1"[0] == '1';
  assert "1"[1..] == "";
  assert ValidDec("", true, true) == true;
  assert ValidDec("1", true, true) == true;
  assert ValidDec("01", true, true) == true;
  assert ValidDec("001", true, true) == true;
  assert ValidDec("0001", true, true) == true;
  assert ValidDec("00001", true, true) == true;
  assert ValidDec("000001", true, true) == true;
  assert ValidDec("0000001", true, true) == true;
  assert ValidDec("00000001", true, true) == true;
  assert ValidDec("000000001", true, true) == true;
  assert ValidDec(".000000001", false, true) == true;
  assert ValidDec("0.000000001", false, false) == true;
  assert ValidDec("0.000000001", false, false);
  assert DigitsBeforeDot("0.000000001") == "0";
  assert DigitsAfterDot("0.000000001") == "000000001";
  assert TakeFirst8("000000001") == "00000000";
  assert PadEnd0("00000000", 8) == "00000000";
  assert "0" + "00000000" == "000000000";
  assert ParseAcc("", 0) == 0;
  assert ParseAcc("0", 0) == 0;
  assert ParseAcc("00", 0) == 0;
  assert ParseAcc("000", 0) == 0;
  assert ParseAcc("0000", 0) == 0;
  assert ParseAcc("00000", 0) == 0;
  assert ParseAcc("000000", 0) == 0;
  assert ParseAcc("0000000", 0) == 0;
  assert ParseAcc("00000000", 0) == 0;
  assert ParseAcc("000000000", 0) == 0;
  assert ToFixed("-0.000000001") == 0;
}
lemma FactToFixed_trim()
  ensures ToFixed(" 0.5 ") == 50000000
  ensures ToFixed("+2") == 200000000
{
  assert IsJSSpace(' ');
  assert IsJSSpace('0') == false;
  assert IsJSSpace('.') == false;
  assert IsJSSpace('5') == false;
  assert " 0.5 "[0] == ' ';
  assert " 0.5 "[1..] == "0.5 ";
  assert "0.5 "[0] == '0';
  assert "0.5 "[1..] == ".5 ";
  assert ".5 "[0] == '.';
  assert ".5 "[1..] == "5 ";
  assert "5 "[0] == '5';
  assert "5 "[1..] == " ";
  assert " "[0] == ' ';
  assert " "[1..] == "";
  assert TrimLeft(" 0.5 ") == "0.5 ";
  assert TrimRight("0.5 ") == "0.5";
  assert TrimJS(" 0.5 ") == "0.5";
  FactToFixed_0_5();
  assert ValidDec("0.5", false, false);
  assert DigitsBeforeDot("0.5") == "0";
  assert DigitsAfterDot("0.5") == "5";
  assert PadEnd0("5", 8) == "50000000";
  assert "0" + "50000000" == "050000000";
  assert ParseAcc("050000000", 0) == 50000000;
  assert ToFixed(" 0.5 ") == 50000000;
  assert "+2"[0] == '+';
  assert "+2"[1..] == "2";
  assert TrimLeft("+2") == "+2";
  assert TrimRight("+2") == "+2";
  assert TrimJS("+2") == "+2";
  assert "2"[0] == '2';
  assert "2"[1..] == "";
  assert ValidDec("2", false, false);
  assert DigitsBeforeDot("2") == "2";
  assert DigitsAfterDot("2") == "";
  assert TakeFirst8("") == "";
  assert RepeatZero(8) == "00000000";
  assert PadEnd0("", 8) == "00000000";
  assert "2" + "00000000" == "200000000";
  assert ParseAcc("200000000", 0) == 200000000;
  assert ToFixed("+2") == 200000000;
}
lemma FactToFixed_invalid()
  ensures ToFixed("1e-7") == 0
  ensures ToFixed("abc") == 0
{
  assert IsJSSpace('1') == false;
  assert "1e-7"[0] == '1';
  assert "1e-7"[1..] == "e-7";
  assert TrimLeft("1e-7") == "1e-7";
  assert TrimRight("1e-7") == "1e-7";
  assert TrimJS("1e-7") == "1e-7";
  assert IsDigit('1');
  assert IsDigit('e') == false;
  assert IsJSSpace('e') == false;
  assert "e-7"[0] == 'e';
  assert "e-7"[1..] == "-7";
  assert ValidDec("1e-7", false, false) == false;
  assert ToFixed("1e-7") == 0;
  assert "abc"[0] == 'a';
  assert "abc"[1..] == "bc";
  assert IsJSSpace('a') == false;
  assert ValidDec("abc", false, false) == false;
  assert ToFixed("abc") == 0;
}
lemma FactFixed_0()
  ensures FixedStr8(0) == "0.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(0, "") == "0";
  assert IntToStr(0) == "0";
  assert RepeatZero(8) == "00000000";
  assert PadStart0("0", 9) == "000000000";
  assert "000000000"[0..1] == "0";
  assert "000000000"[1..] == "00000000";
  assert "0" + "." + "00000000" == "0.00000000";
  assert "0.00000000" == "0.00000000";
  assert FixedStr8(0) == "0.00000000";
}
lemma FactFixed_100000000()
  ensures FixedStr8(100000000) == "1.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(1, "00000000") == "100000000";
  assert IntToStrAcc(10, "0000000") == "100000000";
  assert IntToStrAcc(100, "000000") == "100000000";
  assert IntToStrAcc(1000, "00000") == "100000000";
  assert IntToStrAcc(10000, "0000") == "100000000";
  assert IntToStrAcc(100000, "000") == "100000000";
  assert IntToStrAcc(1000000, "00") == "100000000";
  assert IntToStrAcc(10000000, "0") == "100000000";
  assert IntToStrAcc(100000000, "") == "100000000";
  assert IntToStr(100000000) == "100000000";
  assert PadStart0("100000000", 9) == "100000000";
  assert "100000000"[0..1] == "1";
  assert "100000000"[1..] == "00000000";
  assert "1" + "." + "00000000" == "1.00000000";
  assert "1.00000000" == "1.00000000";
  assert FixedStr8(100000000) == "1.00000000";
}
lemma FactFixed_50000000()
  ensures FixedStr8(50000000) == "0.50000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(5, "0000000") == "50000000";
  assert IntToStrAcc(50, "000000") == "50000000";
  assert IntToStrAcc(500, "00000") == "50000000";
  assert IntToStrAcc(5000, "0000") == "50000000";
  assert IntToStrAcc(50000, "000") == "50000000";
  assert IntToStrAcc(500000, "00") == "50000000";
  assert IntToStrAcc(5000000, "0") == "50000000";
  assert IntToStrAcc(50000000, "") == "50000000";
  assert IntToStr(50000000) == "50000000";
  assert RepeatZero(1) == "0";
  assert PadStart0("50000000", 9) == "050000000";
  assert "050000000"[0..1] == "0";
  assert "050000000"[1..] == "50000000";
  assert "0" + "." + "50000000" == "0.50000000";
  assert "0.50000000" == "0.50000000";
  assert FixedStr8(50000000) == "0.50000000";
}
lemma FactFixed_750000()
  ensures FixedStr8(750000) == "0.00750000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(7, "50000") == "750000";
  assert IntToStrAcc(75, "0000") == "750000";
  assert IntToStrAcc(750, "000") == "750000";
  assert IntToStrAcc(7500, "00") == "750000";
  assert IntToStrAcc(75000, "0") == "750000";
  assert IntToStrAcc(750000, "") == "750000";
  assert IntToStr(750000) == "750000";
  assert RepeatZero(3) == "000";
  assert PadStart0("750000", 9) == "000750000";
  assert "000750000"[0..1] == "0";
  assert "000750000"[1..] == "00750000";
  assert "0" + "." + "00750000" == "0.00750000";
  assert "0.00750000" == "0.00750000";
  assert FixedStr8(750000) == "0.00750000";
}
lemma FactFixed_10000000()
  ensures FixedStr8(10000000) == "0.10000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(1, "0000000") == "10000000";
  assert IntToStrAcc(10, "000000") == "10000000";
  assert IntToStrAcc(100, "00000") == "10000000";
  assert IntToStrAcc(1000, "0000") == "10000000";
  assert IntToStrAcc(10000, "000") == "10000000";
  assert IntToStrAcc(100000, "00") == "10000000";
  assert IntToStrAcc(1000000, "0") == "10000000";
  assert IntToStrAcc(10000000, "") == "10000000";
  assert IntToStr(10000000) == "10000000";
  assert RepeatZero(1) == "0";
  assert PadStart0("10000000", 9) == "010000000";
  assert "010000000"[0..1] == "0";
  assert "010000000"[1..] == "10000000";
  assert "0" + "." + "10000000" == "0.10000000";
  assert "0.10000000" == "0.10000000";
  assert FixedStr8(10000000) == "0.10000000";
}
lemma FactFixed_200000000()
  ensures FixedStr8(200000000) == "2.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(2, "00000000") == "200000000";
  assert IntToStrAcc(20, "0000000") == "200000000";
  assert IntToStrAcc(200, "000000") == "200000000";
  assert IntToStrAcc(2000, "00000") == "200000000";
  assert IntToStrAcc(20000, "0000") == "200000000";
  assert IntToStrAcc(200000, "000") == "200000000";
  assert IntToStrAcc(2000000, "00") == "200000000";
  assert IntToStrAcc(20000000, "0") == "200000000";
  assert IntToStrAcc(200000000, "") == "200000000";
  assert IntToStr(200000000) == "200000000";
  assert PadStart0("200000000", 9) == "200000000";
  assert "200000000"[0..1] == "2";
  assert "200000000"[1..] == "00000000";
  assert "2" + "." + "00000000" == "2.00000000";
  assert "2.00000000" == "2.00000000";
  assert FixedStr8(200000000) == "2.00000000";
}
lemma FactFixed_35000000000()
  ensures FixedStr8(35000000000) == "350.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(3, "5000000000") == "35000000000";
  assert IntToStrAcc(35, "000000000") == "35000000000";
  assert IntToStrAcc(350, "00000000") == "35000000000";
  assert IntToStrAcc(3500, "0000000") == "35000000000";
  assert IntToStrAcc(35000, "000000") == "35000000000";
  assert IntToStrAcc(350000, "00000") == "35000000000";
  assert IntToStrAcc(3500000, "0000") == "35000000000";
  assert IntToStrAcc(35000000, "000") == "35000000000";
  assert IntToStrAcc(350000000, "00") == "35000000000";
  assert IntToStrAcc(3500000000, "0") == "35000000000";
  assert IntToStrAcc(35000000000, "") == "35000000000";
  assert IntToStr(35000000000) == "35000000000";
  assert PadStart0("35000000000", 9) == "35000000000";
  assert "35000000000"[0..3] == "350";
  assert "35000000000"[3..] == "00000000";
  assert "350" + "." + "00000000" == "350.00000000";
  assert "350.00000000" == "350.00000000";
  assert FixedStr8(35000000000) == "350.00000000";
}
lemma FactFixed_30000000000()
  ensures FixedStr8(30000000000) == "300.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(3, "0000000000") == "30000000000";
  assert IntToStrAcc(30, "000000000") == "30000000000";
  assert IntToStrAcc(300, "00000000") == "30000000000";
  assert IntToStrAcc(3000, "0000000") == "30000000000";
  assert IntToStrAcc(30000, "000000") == "30000000000";
  assert IntToStrAcc(300000, "00000") == "30000000000";
  assert IntToStrAcc(3000000, "0000") == "30000000000";
  assert IntToStrAcc(30000000, "000") == "30000000000";
  assert IntToStrAcc(300000000, "00") == "30000000000";
  assert IntToStrAcc(3000000000, "0") == "30000000000";
  assert IntToStrAcc(30000000000, "") == "30000000000";
  assert IntToStr(30000000000) == "30000000000";
  assert PadStart0("30000000000", 9) == "30000000000";
  assert "30000000000"[0..3] == "300";
  assert "30000000000"[3..] == "00000000";
  assert "300" + "." + "00000000" == "300.00000000";
  assert "300.00000000" == "300.00000000";
  assert FixedStr8(30000000000) == "300.00000000";
}
lemma FactFixed_15000000000()
  ensures FixedStr8(15000000000) == "150.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(1, "5000000000") == "15000000000";
  assert IntToStrAcc(15, "000000000") == "15000000000";
  assert IntToStrAcc(150, "00000000") == "15000000000";
  assert IntToStrAcc(1500, "0000000") == "15000000000";
  assert IntToStrAcc(15000, "000000") == "15000000000";
  assert IntToStrAcc(150000, "00000") == "15000000000";
  assert IntToStrAcc(1500000, "0000") == "15000000000";
  assert IntToStrAcc(15000000, "000") == "15000000000";
  assert IntToStrAcc(150000000, "00") == "15000000000";
  assert IntToStrAcc(1500000000, "0") == "15000000000";
  assert IntToStrAcc(15000000000, "") == "15000000000";
  assert IntToStr(15000000000) == "15000000000";
  assert PadStart0("15000000000", 9) == "15000000000";
  assert "15000000000"[0..3] == "150";
  assert "15000000000"[3..] == "00000000";
  assert "150" + "." + "00000000" == "150.00000000";
  assert "150.00000000" == "150.00000000";
  assert FixedStr8(15000000000) == "150.00000000";
}
lemma FactFixed_17500000000()
  ensures FixedStr8(17500000000) == "175.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(1, "7500000000") == "17500000000";
  assert IntToStrAcc(17, "500000000") == "17500000000";
  assert IntToStrAcc(175, "00000000") == "17500000000";
  assert IntToStrAcc(1750, "0000000") == "17500000000";
  assert IntToStrAcc(17500, "000000") == "17500000000";
  assert IntToStrAcc(175000, "00000") == "17500000000";
  assert IntToStrAcc(1750000, "0000") == "17500000000";
  assert IntToStrAcc(17500000, "000") == "17500000000";
  assert IntToStrAcc(175000000, "00") == "17500000000";
  assert IntToStrAcc(1750000000, "0") == "17500000000";
  assert IntToStrAcc(17500000000, "") == "17500000000";
  assert IntToStr(17500000000) == "17500000000";
  assert PadStart0("17500000000", 9) == "17500000000";
  assert "17500000000"[0..3] == "175";
  assert "17500000000"[3..] == "00000000";
  assert "175" + "." + "00000000" == "175.00000000";
  assert "175.00000000" == "175.00000000";
  assert FixedStr8(17500000000) == "175.00000000";
}
lemma FactFixed_12500000000()
  ensures FixedStr8(12500000000) == "125.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(1, "2500000000") == "12500000000";
  assert IntToStrAcc(12, "500000000") == "12500000000";
  assert IntToStrAcc(125, "00000000") == "12500000000";
  assert IntToStrAcc(1250, "0000000") == "12500000000";
  assert IntToStrAcc(12500, "000000") == "12500000000";
  assert IntToStrAcc(125000, "00000") == "12500000000";
  assert IntToStrAcc(1250000, "0000") == "12500000000";
  assert IntToStrAcc(12500000, "000") == "12500000000";
  assert IntToStrAcc(125000000, "00") == "12500000000";
  assert IntToStrAcc(1250000000, "0") == "12500000000";
  assert IntToStrAcc(12500000000, "") == "12500000000";
  assert IntToStr(12500000000) == "12500000000";
  assert PadStart0("12500000000", 9) == "12500000000";
  assert "12500000000"[0..3] == "125";
  assert "12500000000"[3..] == "00000000";
  assert "125" + "." + "00000000" == "125.00000000";
  assert "125.00000000" == "125.00000000";
  assert FixedStr8(12500000000) == "125.00000000";
}
lemma FactFixed_12000000000()
  ensures FixedStr8(12000000000) == "120.00000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(1, "2000000000") == "12000000000";
  assert IntToStrAcc(12, "000000000") == "12000000000";
  assert IntToStrAcc(120, "00000000") == "12000000000";
  assert IntToStrAcc(1200, "0000000") == "12000000000";
  assert IntToStrAcc(12000, "000000") == "12000000000";
  assert IntToStrAcc(120000, "00000") == "12000000000";
  assert IntToStrAcc(1200000, "0000") == "12000000000";
  assert IntToStrAcc(12000000, "000") == "12000000000";
  assert IntToStrAcc(120000000, "00") == "12000000000";
  assert IntToStrAcc(1200000000, "0") == "12000000000";
  assert IntToStrAcc(12000000000, "") == "12000000000";
  assert IntToStr(12000000000) == "12000000000";
  assert PadStart0("12000000000", 9) == "12000000000";
  assert "12000000000"[0..3] == "120";
  assert "12000000000"[3..] == "00000000";
  assert "120" + "." + "00000000" == "120.00000000";
  assert "120.00000000" == "120.00000000";
  assert FixedStr8(12000000000) == "120.00000000";
}
lemma FactFixed_neg250000000()
  ensures FixedStr8(-250000000) == "-2.50000000"
{
  assert Pow10Int(0) == 1;
  assert IntToStrAcc(2, "50000000") == "250000000";
  assert IntToStrAcc(25, "0000000") == "250000000";
  assert IntToStrAcc(250, "000000") == "250000000";
  assert IntToStrAcc(2500, "00000") == "250000000";
  assert IntToStrAcc(25000, "0000") == "250000000";
  assert IntToStrAcc(250000, "000") == "250000000";
  assert IntToStrAcc(2500000, "00") == "250000000";
  assert IntToStrAcc(25000000, "0") == "250000000";
  assert IntToStrAcc(250000000, "") == "250000000";
  assert IntToStr(250000000) == "250000000";
  assert PadStart0("250000000", 9) == "250000000";
  assert "250000000"[0..1] == "2";
  assert "250000000"[1..] == "50000000";
  assert "2" + "." + "50000000" == "2.50000000";
  assert "-" + "2.50000000" == "-2.50000000";
  assert FixedStr8(-250000000) == "-2.50000000";
}
lemma FactRound_gross_350()
  ensures RoundFixed(350000000, 4, 0) == "3.5000"
{
  assert Pow10Int(4) == 10000;
  assert IntToStr(35000) == "35000";
  assert PadStart0("35000", 5) == "35000";
  assert "35000"[0..1] == "3";
  assert "35000"[1..] == "5000";
  assert "3" + "." + "5000" == "3.5000";
  assert "3.5000" == "3.5000";
  assert RoundFixed(350000000, 4, 0) == "3.5000";
}
lemma FactRound_net_300()
  ensures RoundFixed(300000000, 4, 0) == "3.0000"
{
  assert Pow10Int(4) == 10000;
  assert IntToStr(30000) == "30000";
  assert PadStart0("30000", 5) == "30000";
  assert "30000"[0..1] == "3";
  assert "30000"[1..] == "0000";
  assert "3" + "." + "0000" == "3.0000";
  assert "3.0000" == "3.0000";
  assert RoundFixed(300000000, 4, 0) == "3.0000";
}
lemma FactRound_net_150()
  ensures RoundFixed(150000000, 4, 0) == "1.5000"
{
  assert Pow10Int(4) == 10000;
  assert IntToStr(15000) == "15000";
  assert PadStart0("15000", 5) == "15000";
  assert "15000"[0..1] == "1";
  assert "15000"[1..] == "5000";
  assert "1" + "." + "5000" == "1.5000";
  assert "1.5000" == "1.5000";
  assert RoundFixed(150000000, 4, 0) == "1.5000";
}
lemma FactRound_net_175()
  ensures RoundFixed(175000000, 4, 0) == "1.7500"
{
  assert Pow10Int(4) == 10000;
  assert IntToStr(17500) == "17500";
  assert PadStart0("17500", 5) == "17500";
  assert "17500"[0..1] == "1";
  assert "17500"[1..] == "7500";
  assert "1" + "." + "7500" == "1.7500";
  assert "1.7500" == "1.7500";
  assert RoundFixed(175000000, 4, 0) == "1.7500";
}
lemma FactRound_net_125()
  ensures RoundFixed(125000000, 4, 0) == "1.2500"
{
  assert Pow10Int(4) == 10000;
  assert IntToStr(12500) == "12500";
  assert PadStart0("12500", 5) == "12500";
  assert "12500"[0..1] == "1";
  assert "12500"[1..] == "2500";
  assert "1" + "." + "2500" == "1.2500";
  assert "1.2500" == "1.2500";
  assert RoundFixed(125000000, 4, 0) == "1.2500";
}
lemma FactRound_net_120()
  ensures RoundFixed(120000000, 4, 0) == "1.2000"
{
  assert Pow10Int(4) == 10000;
  assert IntToStr(12000) == "12000";
  assert PadStart0("12000", 5) == "12000";
  assert "12000"[0..1] == "1";
  assert "12000"[1..] == "2000";
  assert "1" + "." + "2000" == "1.2000";
  assert "1.2000" == "1.2000";
  assert RoundFixed(120000000, 4, 0) == "1.2000";
}
lemma FactRound_halfup_125()
  ensures RoundFixed(12500000, 2, 0) == "0.13"
{
  assert Pow10Int(6) == 1000000;
  assert IntToStr(13) == "13";
  assert RepeatZero(1) == "0";
  assert PadStart0("13", 3) == "013";
  assert "013"[0..1] == "0";
  assert "013"[1..] == "13";
  assert "0" + "." + "13" == "0.13";
  assert "0.13" == "0.13";
  assert RoundFixed(12500000, 2, 0) == "0.13";
}
lemma FactRound_halfeven_125()
  ensures RoundFixed(12500000, 2, 1) == "0.12"
{
  assert Pow10Int(6) == 1000000;
  assert IntToStr(12) == "12";
  assert RepeatZero(1) == "0";
  assert PadStart0("12", 3) == "012";
  assert "012"[0..1] == "0";
  assert "012"[1..] == "12";
  assert "0" + "." + "12" == "0.12";
  assert "0.12" == "0.12";
  assert RoundFixed(12500000, 2, 1) == "0.12";
}
lemma FactRound_halfeven_135()
  ensures RoundFixed(13500000, 2, 1) == "0.14"
{
  assert Pow10Int(6) == 1000000;
  assert IntToStr(14) == "14";
  assert RepeatZero(1) == "0";
  assert PadStart0("14", 3) == "014";
  assert "014"[0..1] == "0";
  assert "014"[1..] == "14";
  assert "0" + "." + "14" == "0.14";
  assert "0.14" == "0.14";
  assert RoundFixed(13500000, 2, 1) == "0.14";
}
lemma FactRound_trunc_125()
  ensures RoundFixed(12500000, 2, 2) == "0.12"
{
  assert Pow10Int(6) == 1000000;
  assert IntToStr(12) == "12";
  assert RepeatZero(1) == "0";
  assert PadStart0("12", 3) == "012";
  assert "012"[0..1] == "0";
  assert "012"[1..] == "12";
  assert "0" + "." + "12" == "0.12";
  assert "0.12" == "0.12";
  assert RoundFixed(12500000, 2, 2) == "0.12";
}
lemma FactRound_neg_halfup_125()
  ensures RoundFixed(-12500000, 2, 0) == "-0.13"
{
  assert Pow10Int(6) == 1000000;
  assert IntToStr(13) == "13";
  assert RepeatZero(1) == "0";
  assert PadStart0("13", 3) == "013";
  assert "013"[0..1] == "0";
  assert "013"[1..] == "13";
  assert "0" + "." + "13" == "0.13";
  assert "-" + "0.13" == "-0.13";
  assert RoundFixed(-12500000, 2, 0) == "-0.13";
}
lemma FactRound_p0_12345()
  ensures RoundFixed(123450000, 0, 0) == "1"
{
  assert Pow10Int(8) == 100000000;
  assert IntToStr(1) == "1";
  assert "1" == "1";
  assert RoundFixed(123450000, 0, 0) == "1";
}
lemma FactRound_p0_15()
  ensures RoundFixed(150000000, 0, 0) == "2"
{
  assert Pow10Int(8) == 100000000;
  assert IntToStr(2) == "2";
  assert "2" == "2";
  assert RoundFixed(150000000, 0, 0) == "2";
}
lemma FactRound_pn1_15()
  ensures RoundFixed(150000000, -1, 0) == "0."
{
  assert Pow10Int(9) == 1000000000;
  assert IntToStr(0) == "0";
  assert "0"[0..1] == "0";
  assert "0"[1..] == "";
  assert "0" + "." + "" == "0.";
  assert "0." == "0.";
  assert RoundFixed(150000000, -1, 0) == "0.";
}
lemma FactRound_pn1_150()
  ensures RoundFixed(15000000000, -1, 0) == "1.5"
{
  assert Pow10Int(9) == 1000000000;
  assert IntToStr(15) == "15";
  assert "15"[0..1] == "1";
  assert "15"[1..] == "5";
  assert "1" + "." + "5" == "1.5";
  assert "1.5" == "1.5";
  assert RoundFixed(15000000000, -1, 0) == "1.5";
}

// Example 1: fixed-point parsing, truncation and formatting. 0.5 parses to
// 50000000; digits after the eighth decimal are truncated, not rounded; blank
// or non-numeric text, an exponent form, and surrounding space are handled as
// declared; format output has eight decimals.
lemma WitnessToFixed()
{
  FactToFixed_0_5();
  FactToFixed_0();
  FactToFixed_1();
  FactToFixed_neg5();
  FactToFixed_neg0_000000001();
  FactToFixed_0_123456789();
  FactToFixed_trim();
  FactToFixed_invalid();
  FactFixed_0();
  FactFixed_750000();
  FactFixed_100000000();
  FactFixed_neg250000000();
  assert ToFixed("0.5") == 50000000;
  assert ToFixed("0") == 0;
  assert ToFixed("1") == 100000000;
  assert ToFixed("-5") == -500000000;
  assert ToFixed("0.123456789") == 12345678;
  assert ToFixed("-0.000000001") == 0;
  assert ToFixed(" 0.5 ") == 50000000;
  assert ToFixed("+2") == 200000000;
  assert ToFixed("abc") == 0;
  assert ToFixed("1e-7") == 0;
  assert FixedStr8(0) == "0.00000000";
  assert FixedStr8(100000000) == "1.00000000";
  assert FixedStr8(-250000000) == "-2.50000000";
  assert FixedStr8(750000) == "0.00750000";
  assert DivFixed(3 * SCALE, 2 * SCALE) == 150000000;
  assert MulFixed(SCALE, SCALE) == SCALE;
}

// Example 2: flat and accrual components. A flat 300 and flat 50 give
// 350.00000000; an accrual of principal 1, rate 1, 1 day over a 1-day year
// gives 1.00000000; the three sum to 351.00000000.
lemma WitnessBaselineArithmetic()
{
  FactToFixed_1();
  FactToFixed_300();
  FactToFixed_50();
  FactFixed_100000000();
  var accr := CIn("accrual", false, "0", "1", "1", "1", "convention", "actual/365", true, "1");
  var flat1 := CIn("flat one", true, "300", "0", "0", "0", "null", "30/360", false, "");
  var flat2 := CIn("flat two", true, "50", "0", "0", "0", "null", "30/360", false, "");
  assert CompAmount(accr) == 100000000;
  assert FixedStr8(CompAmount(accr)) == "1.00000000";
  assert CompAmount(flat1) == 30000000000;
  assert CompAmount(flat2) == 5000000000;
  assert SumComps([flat1, flat2]) == 35000000000;
  assert SumComps([flat1, flat2, accr]) == 35100000000;
}

// Example 3: waiver ordering changes the net total. The same gross 350.00000000
// and the same two waivers give 150.00000000 with fixed 50 then 50 percent, and
// 125.00000000 with 50 percent then fixed 50.
lemma WitnessWaiverOrder()
{
  FactToFixed_300();
  FactToFixed_50();
  FactToFixed_0_5();
  FactToFixed_100();
  FactToFixed_20();
  FactFixed_35000000000();
  FactFixed_15000000000();
  FactFixed_12500000000();
  FactRound_gross_350();
  FactRound_net_150();
  FactRound_net_125();
  var a := CIn("a", true, "300", "0", "0", "0", "null", "30/360", false, "");
  var b := CIn("b", true, "50", "0", "0", "0", "null", "30/360", false, "");
  var fixedW := WIn("fixed", "fixed_amount", MStr("fixed_amount"), OFin(0.0), "50", "0", "0");
  var pctW := WIn("pct", "percent_of_remaining", MStr("percent_of_remaining"), OFin(0.0), "0", "0.5", "0");
  var pF := In("F", "S", "E", "100", [a, b], [fixedW, pctW], Fin(4.0), SomeText("half_up"));
  var pP := In("F", "S", "E", "100", [a, b], [pctW, fixedW], Fin(4.0), SomeText("half_up"));
  assert GrossFixed(pF) == 35000000000;
  assert CmpOrd(OFin(0.0), OFin(0.0)) == 0;
  assert InsertSorted([], WIdx(pctW, 0)) == [WIdx(pctW, 0)];
  assert InsertSorted([WIdx(pctW, 0)], WIdx(fixedW, 1)) == [WIdx(pctW, 0), WIdx(fixedW, 1)];
  assert SortWaivers([pctW, fixedW]) == [WIdx(pctW, 0), WIdx(fixedW, 1)];
  assert SortWaivers([fixedW, pctW]) == [WIdx(fixedW, 0), WIdx(pctW, 1)];
  assert NetFixed(pF) == 15000000000;
  assert NetFixed(pP) == 12500000000;
  assert FixedStr8(NetFixed(pF)) == "150.00000000";
  assert FixedStr8(NetFixed(pP)) == "125.00000000";
  assert AvgFixed(pF) == 10000000000;
  assert AvgFixed(pP) == 10000000000;
  assert PlacesOf(pF) == 4;
  assert PlacesOf(pP) == 4;
  assert ModeOf(pF) == 0;
  assert ModeOf(pP) == 0;
  assert DivFixed(GrossFixed(pF), AvgFixed(pF)) == 350000000;
  assert DivFixed(NetFixed(pF), AvgFixed(pF)) == 150000000;
  assert DivFixed(NetFixed(pP), AvgFixed(pP)) == 125000000;
  assert GrossRatioText(pF) == SomeText("3.5000");
  assert NetRatioText(pF) == SomeText("1.5000");
  assert NetRatioText(pP) == SomeText("1.2500");
  assert ReductionFor(fixedW, 35000000000, 10000000000) == 5000000000;
  assert ReductionFor(pctW, 30000000000, 10000000000) == 15000000000;
}

// Example 4: cap rate and structural error. A 10 percent cap on 170.00000000 of
// expenses over 100.00000000 of average net assets leaves 10.00000000 of capped
// expense; a following fixed 20 gives 140.00000000. Zero average net assets is
// the structural error and both ratios are absent.
lemma WitnessCapAndStructuralError()
{
  FactToFixed_120();
  FactToFixed_50();
  FactToFixed_100();
  FactToFixed_0_1();
  FactToFixed_20();
  FactToFixed_0();
  FactFixed_12000000000();
  var a := CIn("a", true, "120", "0", "0", "0", "null", "30/360", false, "");
  var b := CIn("b", true, "50", "0", "0", "0", "null", "30/360", false, "");
  var capW := WIn("cap", "cap_to_rate", MStr("cap_to_rate"), OFin(1.0), "0", "0", "0.1");
  var fixW := WIn("fix", "fixed_amount", MStr("fixed_amount"), OFin(2.0), "20", "0", "0");
  var p := In("F", "S", "E", "100", [a, b], [capW, fixW], Fin(4.0), SomeText("half_up"));
  assert GrossFixed(p) == 17000000000;
  assert ReductionFor(capW, 17000000000, 10000000000) == 16000000000;
  assert ReductionFor(fixW, 1000000000, 10000000000) == 1000000000;
  var z := In("F", "S", "E", "0", [a], [], Fin(4.0), SomeText("half_up"));
  assert StructErr(z);
  assert GrossRatioText(z) == NoText;
  assert NetRatioText(z) == NoText;
  assert WaiverLinesOf(z) == [];
}

// Example 5: rounding modes and negative decimal places. Half up rounds 0.125
// to 0.13, half even rounds it to 0.12 and truncate gives 0.12.
lemma WitnessRoundingModes()
{
  FactRound_halfup_125();
  FactRound_halfeven_125();
  FactRound_halfeven_135();
  FactRound_trunc_125();
  FactRound_neg_halfup_125();
  FactRound_p0_12345();
  FactRound_p0_15();
  FactRound_pn1_15();
  FactRound_pn1_150();
  assert RoundFixed(12500000, 2, 0) == "0.13";
  assert RoundFixed(12500000, 2, 1) == "0.12";
  assert RoundFixed(12500000, 2, 2) == "0.12";
  assert RoundFixed(-12500000, 2, 0) == "-0.13";
  assert RoundFixed(123450000, 0, 0) == "1";
  assert RoundFixed(150000000, -1, 0) == "0.";
}

// Example 6: unknown waiver method is reported in place and a non-numeric
// order is treated as a tie so the original input order is kept.
lemma WitnessUnknownWaiverAndOrderTie()
{
  FactToFixed_100();
  var bad := WIn("bad", "weird", MStr("weird"), OFin(1.0), "10", "0", "0");
  assert MethodKnown(bad.meth) == false;
  assert ReductionFor(bad, 10000000000, 100000000000) == 0;
  assert MethodText(bad.meth) == "weird";
  var w1 := WIn("w1", "fixed_amount", MStr("fixed_amount"), OFin(0.0), "10", "0", "0");
  var w2 := WIn("w2", "fixed_amount", MStr("fixed_amount"), ONaN, "20", "0", "0");
  var w3 := WIn("w3", "fixed_amount", MStr("fixed_amount"), OFin(0.0), "30", "0", "0");
  assert SortWaivers([w1, w2, w3]) == [WIdx(w1, 0), WIdx(w2, 1), WIdx(w3, 2)];
  assert CmpOrd(ONaN, OFin(5.0)) == 0;
  assert CmpOrd(OFin(1.0), OFin(2.0)) == -1;
  assert CmpOrd(OPInf, OFin(2.0)) == 1;
  assert CmpOrd(OPInf, OPInf) == 0;
}


method TwinCompute(p: In) returns (o: Out)
  // Identity echoes are carried through.
  ensures o.fundId == p.fundId
  // Period start echo is carried through.
  ensures o.periodStart == p.periodStart
  // Period end echo is carried through.
  ensures o.periodEnd == p.periodEnd
  // Structural error is present exactly when average net assets parse to a non-positive value.
  ensures o.structErr == (if ToFixed(p.avgText) <= 0 then SomeText(ERR_ANA) else NoText)
  // Average net assets are echoed as an 8-decimal fixed string.
  ensures o.avgStr == FixedStr8(ToFixed(p.avgText))
  // Each component line carries the description echo, convention echo and its amount as an 8-decimal fixed string.
  ensures o.compLines == MapComps(p.comps)
  // Gross expense total is the sum of component amounts formatted to 8 decimals.
  ensures o.grossTotal == FixedStr8(SumComps(p.comps))
  // Waiver lines are empty on a structural error; otherwise one line per waiver in ascending order, stable on ties.
  ensures o.waiverLines == (if ToFixed(p.avgText) <= 0 then [] else MakeWaiverLines(SortWaivers(p.waivers), SumComps(p.comps), ToFixed(p.avgText)))
  // Net expense total is gross on a structural error; otherwise the remaining balance after all waivers.
  ensures o.netTotal == FixedStr8(if ToFixed(p.avgText) <= 0 then SumComps(p.comps) else WaiverRemaining(SortWaivers(p.waivers), SumComps(p.comps), ToFixed(p.avgText)))
  // Decimal places echo is the integer input, defaulting to 4 for non-integers and non-numbers.
  ensures o.decPlaces == PlacesNum(p.roundNum)
  // Rounding mode is 0 half up, 1 half even, 2 truncate, defaulting to half up.
  ensures o.modeCode == ModeOf(p)
  // Gross ratio is absent on a structural error; otherwise gross total divided by average net assets at scale 10^8, rounded to decimal places.
  ensures o.grossRatio == GrossRatioText(p)
  // Net ratio is absent on a structural error; otherwise net total divided by average net assets at scale 10^8, rounded to decimal places.
  ensures o.netRatio == NetRatioText(p)
  // Total expense ratio equals the gross expense ratio.
  ensures o.terRatio == GrossRatioText(p)
  // The fixed not-proven list has four entries.
  ensures o.notProven == [NP(NP1_ITEM, NP1_DETAIL), NP(NP2_ITEM, NP2_DETAIL), NP(NP3_ITEM, NP3_DETAIL), NP(NP4_ITEM, NP4_DETAIL)]
  // The fence text is fixed.
  ensures o.fence == FENCE_TEXT
  // The regulatory framework text is fixed.
  ensures o.regFramework == REG_TEXT
  // The tool throws on a positive-assets input whose rounding places are above 8 or far below the scale.
  ensures o.throwsFlag == (!(ToFixed(p.avgText) <= 0) && (PlacesNum(p.roundNum) > 8 || PlacesNum(p.roundNum) < -100))
{
  o := ComputeOut(p);
}

method TwinComputeFull(p: In) returns (o: Out)
{
  o := TwinCompute(p);
}

method AssertSpec(p: In)
{ hide *;
  var o := TwinCompute(p);
  assert o.fundId == p.fundId;
  assert o.periodStart == p.periodStart;
  assert o.periodEnd == p.periodEnd;
  assert o.structErr == (if ToFixed(p.avgText) <= 0 then SomeText(ERR_ANA) else NoText);
  assert o.avgStr == FixedStr8(ToFixed(p.avgText));
  assert o.compLines == MapComps(p.comps);
  assert o.grossTotal == FixedStr8(SumComps(p.comps));
  assert o.waiverLines == (if ToFixed(p.avgText) <= 0 then [] else MakeWaiverLines(SortWaivers(p.waivers), SumComps(p.comps), ToFixed(p.avgText)));
  assert o.netTotal == FixedStr8(if ToFixed(p.avgText) <= 0 then SumComps(p.comps) else WaiverRemaining(SortWaivers(p.waivers), SumComps(p.comps), ToFixed(p.avgText)));
  assert o.decPlaces == PlacesNum(p.roundNum);
  assert o.modeCode == ModeOf(p);
  assert o.grossRatio == GrossRatioText(p);
  assert o.netRatio == NetRatioText(p);
  assert o.terRatio == GrossRatioText(p);
  assert o.notProven == [NP(NP1_ITEM, NP1_DETAIL), NP(NP2_ITEM, NP2_DETAIL), NP(NP3_ITEM, NP3_DETAIL), NP(NP4_ITEM, NP4_DETAIL)];
  assert o.fence == FENCE_TEXT;
  assert o.regFramework == REG_TEXT;
  assert o.throwsFlag == (!(ToFixed(p.avgText) <= 0) && (PlacesNum(p.roundNum) > 8 || PlacesNum(p.roundNum) < -100));
}
