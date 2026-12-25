// Model of compute(pp).output_payload for the NIS2 penalty exposure calculator.
// The raw parameter object is tagged by value kind; JUndef marks an absent
// property. Numbers arrive as decimal text and are read as exact reals.
// All arithmetic is exact; the deliberate rounding steps (round to whole euros,
// round the exposure percentage to two decimals) are modelled explicitly.
// compliance_flags is outside output_payload and is not modelled.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)
datatype NRes = NFin(value: real) | NNotFin
datatype Cls = Essential | Important | Other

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

function ClsField(pp: J): J { Get(pp, "entity_classification") }
function TurnoverField(pp: J): J { Get(pp, "global_annual_turnover_eur") }
function TypesField(pp: J): J { Get(pp, "infringement_types") }
function FactorsField(pp: J): J { Get(pp, "mitigating_factors") }

// ---- exact numeric interpretation of raw JSON values ----

function IsDigC(c: char): bool { '0' <= c <= '9' }
function DigVal(c: char): int { c as int - 48 }
function IsSpaceC(c: char): bool
{
  (9 <= (c as int) <= 13) || (c as int) == 32 || (c as int) == 160 || (c as int) == 5760 || (8192 <= (c as int) <= 8202) || (c as int) == 8232 || (c as int) == 8233 || (c as int) == 8239 || (c as int) == 8287 || (c as int) == 12288 || (c as int) == 65279
}

function TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[0]) then TrimL(s[1..]) else s
}

function TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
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
  case JUndef => NFin(0.0)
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

// ---- decided input values ----

function SafeTurnover(pp: J): real
{
  var n := NumberOf(TurnoverField(pp));
  if n.NFin? && n.value >= 0.0 then n.value else 0.0
}

function ClsOfText(s: seq<char>): Cls
{
  if s == "essential" then Essential
  else if s == "important" then Important
  else Other
}

function ClsOf(pp: J): Cls
{
  var c := ClsField(pp);
  if c.JStr? then ClsOfText(c.s) else Other
}

function EchoCls(pp: J): J
{
  var c := ClsField(pp);
  if c.JUndef? then JStr("") else c
}

function TypesOf(pp: J): seq<J>
{
  var v := TypesField(pp);
  if v.JArr? then v.items else []
}

function FactorsOf(pp: J): int
{
  var v := FactorsField(pp);
  if v.JArr? then |v.items| else 0
}

// ---- exact core arithmetic ----

function MaxR(a: real, b: real): real { if a > b then a else b }
function MinR(a: real, b: real): real { if a < b then a else b }

function RoundInt(v: real): int { (v + 0.5).Floor }

function FixedMax(c: Cls): int
{
  match c
  case Essential => 10000000
  case Important => 7000000
  case Other => 0
}

function Pct(c: Cls): real
{
  match c
  case Essential => 0.02
  case Important => 0.014
  case Other => 0.0
}

function PenaltyRaw(c: Cls, t: real): real
{
  MaxR(FixedMax(c) as real, t * Pct(c))
}

function MaxPenaltyRaw(c: Cls, t: real, n: int): real
{
  if n == 0 then 0.0 else PenaltyRaw(c, t)
}

function MitigatedCalc(c: Cls, t: real, n: int, k: int): int
{
  RoundInt(MaxPenaltyRaw(c, t, n) * (1.0 - MinR((k as real) * 0.10, 0.70)))
}

function ExposureCalc(m: real, t: real): real
{
  if t > 0.0 then (RoundInt((m / t) * 10000.0) as real) / 100.0 else 0.0
}

datatype Entry = Entry(typ: J, fixed_max_eur: int, pct_based_eur: int, penalty_eur: int)

function EntryAt(typ: J, c: Cls, t: real): Entry
{
  Entry(typ, FixedMax(c), RoundInt(t * Pct(c)), RoundInt(PenaltyRaw(c, t)))
}

function BreakdownCalc(c: Cls, t: real, types: seq<J>, i: int): seq<Entry>
  requires 0 <= i <= |types|
  decreases |types| - i
{
  if i >= |types| then []
  else [EntryAt(types[i], c, t)] + BreakdownCalc(c, t, types, i + 1)
}

datatype Out = Out(
  max_penalty_eur: int,
  mitigated_estimate_eur: int,
  turnover_pct_exposure: real,
  infringement_breakdown: seq<Entry>,
  entity_classification: J,
  mitigating_factors_applied: int
)

// ---- helper lemmas ----

lemma BreakdownProps(c: Cls, t: real, types: seq<J>, i: int)
  requires 0 <= i <= |types|
  decreases |types| - i
  ensures |BreakdownCalc(c, t, types, i)| == |types| - i
  ensures forall j :: 0 <= j < |types| - i ==> BreakdownCalc(c, t, types, i)[j] == EntryAt(types[i + j], c, t)
{
  if i < |types| {
    BreakdownProps(c, t, types, i + 1);
    var rest := BreakdownCalc(c, t, types, i + 1);
    assert BreakdownCalc(c, t, types, i) == [EntryAt(types[i], c, t)] + rest;
    forall j | 0 <= j < |types| - i
      ensures BreakdownCalc(c, t, types, i)[j] == EntryAt(types[i + j], c, t)
    {
      if j > 0 {
        assert BreakdownCalc(c, t, types, i)[j] == rest[j - 1];
        assert types[i + j] == types[(i + 1) + (j - 1)];
      }
    }
  }
}

lemma KeyAndDefaultPins()
  ensures ClsField(JObj([("entity_classification", JStr("essential"))])) == JStr("essential")
  ensures TurnoverField(JObj([("global_annual_turnover_eur", JNum("5"))])) == JNum("5")
  ensures TypesField(JObj([("infringement_types", JArr([JStr("x")]))])) == JArr([JStr("x")])
  ensures FactorsField(JObj([("mitigating_factors", JArr([JNull]))])) == JArr([JNull])
  ensures NumberOf(JUndef) == NFin(0.0)
  ensures ArrElemNum(JUndef) == NFin(0.0)
  ensures ArrElemNum(JNull) == NFin(0.0)
{
}

lemma ExampleBreakdownEntry()
  ensures EntryAt(JStr("a"), Essential, 1000000000.0) == Entry(JStr("a"), 10000000, 20000000, 20000000)
  ensures EntryAt(JStr("a"), Important, 200000000.0) == Entry(JStr("a"), 7000000, 2800000, 7000000)
  ensures EntryAt(JStr("a"), Other, 50000000.0) == Entry(JStr("a"), 0, 0, 0)
{
  assert RoundInt(20000000.0) == 20000000;
  assert RoundInt(2800000.0) == 2800000;
}

lemma ClassTextPins()
  ensures ClsOfText("essential") == Essential
  ensures ClsOfText("important") == Important
  ensures ClsOfText("other") == Other
  ensures ClsOfText("") == Other
{
}

lemma RoundPins()
  ensures RoundInt(0.0) == 0
  ensures RoundInt(2.5) == 3
  ensures RoundInt(2.49) == 2
{
}

lemma ExampleEssential()
  ensures FixedMax(Essential) == 10000000
  ensures Pct(Essential) == 0.02
  ensures MaxPenaltyRaw(Essential, 1000000000.0, 1) == 20000000.0
  ensures RoundInt(MaxPenaltyRaw(Essential, 1000000000.0, 1)) == 20000000
  ensures MitigatedCalc(Essential, 1000000000.0, 1, 0) == 20000000
  ensures ExposureCalc(20000000.0, 1000000000.0) == 2.0
{
  assert RoundInt(20000000.0) == 20000000;
  assert MitigatedCalc(Essential, 1000000000.0, 1, 0) == RoundInt(20000000.0);
}

lemma ExampleImportant()
  ensures FixedMax(Important) == 7000000
  ensures Pct(Important) == 0.014
  ensures MaxPenaltyRaw(Important, 200000000.0, 2) == 7000000.0
  ensures RoundInt(MaxPenaltyRaw(Important, 200000000.0, 2)) == 7000000
  ensures MitigatedCalc(Important, 200000000.0, 2, 12) == 2100000
  ensures ExposureCalc(7000000.0, 200000000.0) == 3.5
{
  assert RoundInt(7000000.0) == 7000000;
  assert MitigatedCalc(Important, 200000000.0, 2, 12) == RoundInt(2100000.0);
}

lemma ExampleImportantPercentage()
  ensures MaxPenaltyRaw(Important, 600000000.0, 1) == 8400000.0
  ensures RoundInt(MaxPenaltyRaw(Important, 600000000.0, 1)) == 8400000
  ensures MitigatedCalc(Important, 600000000.0, 1, 3) == 5880000
{
  assert RoundInt(8400000.0) == 8400000;
  assert MitigatedCalc(Important, 600000000.0, 1, 3) == RoundInt(5880000.0);
}

lemma ExampleOther()
  ensures FixedMax(Other) == 0
  ensures Pct(Other) == 0.0
  ensures MaxPenaltyRaw(Other, 50000000.0, 3) == 0.0
  ensures MitigatedCalc(Other, 50000000.0, 3, 3) == 0
  ensures ExposureCalc(0.0, 50000000.0) == 0.0
{
  assert RoundInt(0.0) == 0;
}

lemma ExampleNoTypes()
  ensures MaxPenaltyRaw(Essential, 1000000000.0, 0) == 0.0
  ensures MitigatedCalc(Essential, 1000000000.0, 0, 0) == 0
  ensures ExposureCalc(0.0, 1000000000.0) == 0.0
{
  assert RoundInt(0.0) == 0;
}

// ---- the published contract ----

method TwinCompute(pp: J) returns (o: Out)
  // The largest single infringement penalty: 10M or 2% turnover for an
  // essential entity, 7M or 1.4% for an important entity, 0 otherwise; 0 when
  // no infringement type is declared.
  ensures o.max_penalty_eur == RoundInt(MaxPenaltyRaw(ClsOf(pp), SafeTurnover(pp), |TypesOf(pp)|))
  // The mitigated estimate: the largest unrounded penalty reduced by 10 percent
  // per mitigating factor, capped at a 70 percent reduction, then rounded.
  ensures o.mitigated_estimate_eur == MitigatedCalc(ClsOf(pp), SafeTurnover(pp), |TypesOf(pp)|, FactorsOf(pp))
  // The exposure as a percentage of turnover, rounded to two decimals; 0 when
  // turnover is not positive.
  ensures o.turnover_pct_exposure == ExposureCalc(MaxPenaltyRaw(ClsOf(pp), SafeTurnover(pp), |TypesOf(pp)|), SafeTurnover(pp))
  // One breakdown entry per declared infringement type, in input order.
  ensures |o.infringement_breakdown| == |TypesOf(pp)| && (forall i :: 0 <= i < |TypesOf(pp)| ==> o.infringement_breakdown[i] == EntryAt(TypesOf(pp)[i], ClsOf(pp), SafeTurnover(pp)))
  // The classification is echoed (an absent value becomes the empty string).
  ensures o.entity_classification == EchoCls(pp)
  // The applied factor count is the length of the mitigating factor array, or 0
  // when that input is not an array.
  ensures o.mitigating_factors_applied == FactorsOf(pp)
{
  var cls := ClsOf(pp);
  var t := SafeTurnover(pp);
  var types := TypesOf(pp);
  var n := |types|;
  var k := FactorsOf(pp);
  var maxRaw := MaxPenaltyRaw(cls, t, n);
  BreakdownProps(cls, t, types, 0);
  o := Out(
    RoundInt(maxRaw),
    MitigatedCalc(cls, t, n, k),
    ExposureCalc(maxRaw, t),
    BreakdownCalc(cls, t, types, 0),
    EchoCls(pp),
    k
  );
}

method TwinComputeFull(pp: J) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.max_penalty_eur == RoundInt(MaxPenaltyRaw(ClsOf(pp), SafeTurnover(pp), |TypesOf(pp)|));
  assert o.mitigated_estimate_eur == MitigatedCalc(ClsOf(pp), SafeTurnover(pp), |TypesOf(pp)|, FactorsOf(pp));
  assert o.turnover_pct_exposure == ExposureCalc(MaxPenaltyRaw(ClsOf(pp), SafeTurnover(pp), |TypesOf(pp)|), SafeTurnover(pp));
  assert |o.infringement_breakdown| == |TypesOf(pp)| && (forall i :: 0 <= i < |TypesOf(pp)| ==> o.infringement_breakdown[i] == EntryAt(TypesOf(pp)[i], ClsOf(pp), SafeTurnover(pp)));
  assert o.entity_classification == EchoCls(pp);
  assert o.mitigating_factors_applied == FactorsOf(pp);
}
