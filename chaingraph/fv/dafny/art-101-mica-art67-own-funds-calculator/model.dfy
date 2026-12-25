// Model of compute(pp).output_payload for the MiCA Art 67 own funds calculator.
// The raw parameter object is tagged by value kind; JUndef marks an absent
// property. Numbers arrive as decimal text and are read as exact reals.
// All arithmetic is exact; division by four is the only arithmetic step and is
// modelled exactly. compliance_flags is outside output_payload and is not
// modelled.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)
datatype NRes = NFin(value: real) | NPosInf | NNegInf | NNaN
datatype OptS = NoS | SomeS(s: seq<char>)
datatype OptN = NoN | SomeN(n: NRes)

datatype Out = Out(
  status: OptS,
  warnings: seq<seq<char>>,
  reason: OptS,
  required_own_funds: OptN,
  permanent_minimum: OptN,
  fixed_overheads_quarter: OptN,
  binding_basis: OptS,
  own_funds_held: J,
  surplus_shortfall: OptN,
  form_eligible: bool,
  form_note: OptS,
  reference_version: seq<char>,
  note: seq<char>
)

const FORM_NOTE: seq<char> := "CET1 is the primary eligible form; insurance/guarantee are conditional (verify Annex IV)"
const REF_VER: seq<char> := "2026-06"
const NOTE_LONG: seq<char> := "Art 67 + Annex IV MiCA Reg. (EU) 2023/1114. Verify current thresholds."
const NOTE_SHORT: seq<char> := "Art 67 + Annex IV MiCA Reg. (EU) 2023/1114."
const REASON_TEXT: seq<char> := "service_class is not one of advisory, custody-exchange, trading-platform (Annex IV classes 1, 2, 3); no minimum capital amount is applied"

function {:fuel Look,30} Look(o: seq<(seq<char>, J)>, k: seq<char>): J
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

function SrcOf(pp: J): J
{
  var inp := Get(pp, "inputs");
  if inp.JUndef? || inp.JNull? then pp else inp
}

// ---- exact number text interpretation ----

function IsDigC(c: char): bool { '0' <= c <= '9' }
function DigVal(c: char): int { c as int - 48 }
function IsSpaceC(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || (c as int) == 11 || (c as int) == 12
}

function {:fuel TrimL,20} TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[0]) then TrimL(s[1..]) else s
}

function {:fuel TrimR,20} TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function {:fuel Trim,20} Trim(s: seq<char>): seq<char> { TrimR(TrimL(s)) }

function {:fuel AllDig,40} AllDig(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsDigC(s[0]) && AllDig(s[1..])
}

function {:fuel DVal,40} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + DigVal(s[|s| - 1])
}

function {:fuel DotPos,20} DotPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= DotPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := DotPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel EPos,20} EPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= EPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := EPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel Pow10,20} Pow10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}

function {:fuel Recip10,20} Recip10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 0.1 * Recip10(n - 1)
}

function {:fuel MantValidU,20} MantValidU(s: seq<char>): bool
{
  var p := DotPos(s);
  if p < 0 then |s| > 0 && AllDig(s)
  else AllDig(s[..p]) && AllDig(s[p + 1..]) && |s| > 1
}

function {:fuel MantValU,20} MantValU(s: seq<char>): real
{
  var p := DotPos(s);
  if p < 0 then DVal(s) as real
  else
    var ip := s[..p];
    var fp := s[p + 1..];
    (DVal(ip) as real) + (DVal(fp) as real) * Recip10(|fp|)
}

function {:fuel MantBody,20} MantBody(s: seq<char>): seq<char>
{
  if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s
}

function {:fuel MantValid,20} MantValid(s: seq<char>): bool { MantValidU(MantBody(s)) }

function {:fuel MantVal,20} MantVal(s: seq<char>): real
{
  var sign := if |s| > 0 && s[0] == '-' then -1.0 else 1.0;
  sign * MantValU(MantBody(s))
}

function {:fuel ExpVal,20} ExpVal(s: seq<char>): int
{
  if |s| > 0 && s[0] == '+' then DVal(s[1..])
  else if |s| > 0 && s[0] == '-' then -DVal(s[1..])
  else DVal(s)
}

function {:fuel ParseDec,20} ParseDec(s: seq<char>): NRes
{
  var e := EPos(s);
  if e < 0 then
    if MantValid(s) then NFin(MantVal(s)) else NNaN
  else
    var mt := s[..e];
    var et := s[e + 1..];
    if !MantValid(mt) then NNaN
    else if |et| == 0 then NNaN
    else
      var es := if et[0] == '+' || et[0] == '-' then et[1..] else et;
      if |es| == 0 || !AllDig(es) then NNaN
      else
        var ex := ExpVal(et);
        if ex > 400 then (if |mt| > 0 && mt[0] == '-' then NNegInf else NPosInf)
        else if ex < -400 then NFin(0.0)
        else NFin(MantVal(mt) * (if ex >= 0 then Pow10(ex as nat) else Recip10((-ex) as nat)))
}

function IsHexC(c: char): bool
{
  IsDigC(c) || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}

function {:fuel AllHex,40} AllHex(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsHexC(s[0]) && AllHex(s[1..])
}

function HexValC(c: char): int
{
  if IsDigC(c) then DigVal(c) else if 'a' <= c && c <= 'f' then c as int - 87 else c as int - 55
}

function {:fuel HexVal,40} HexVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else HexVal(s[..|s| - 1]) * 16 + HexValC(s[|s| - 1])
}

function {:fuel AllIn,40} AllIn(s: seq<char>, lo: char, hi: char): bool
  decreases |s|
{
  if |s| == 0 then true else lo <= s[0] <= hi && AllIn(s[1..], lo, hi)
}

function {:fuel BaseVal,40} BaseVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else BaseVal(s[..|s| - 1], base) * base + (s[|s| - 1] as int - 48)
}

function {:fuel ParseStr,20} ParseStr(s: seq<char>): NRes
{
  var t := Trim(s);
  if |t| == 0 then NFin(0.0)
  else if t == "Infinity" || t == "+Infinity" then NPosInf
  else if t == "-Infinity" then NNegInf
  else if t == "NaN" then NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    if AllHex(t[2..]) then NFin(HexVal(t[2..]) as real) else NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    if AllIn(t[2..], '0', '7') then NFin(BaseVal(t[2..], 8) as real) else NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    if AllIn(t[2..], '0', '1') then NFin(BaseVal(t[2..], 2) as real) else NNaN
  else ParseDec(t)
}

function ArrElemNum(v: J): NRes
{
  match v
  case JUndef => NFin(0.0)
  case JNull => NFin(0.0)
  case JNum(text) => ParseStr(text)
  case JStr(s) => ParseStr(s)
  case JArr(_) => NNaN
  case JBool(_) => NNaN
  case JObj(_) => NNaN
}

// Number(v): an absent property gives NaN, an explicit null gives 0.
function JsNumOf(v: J): NRes
{
  match v
  case JUndef => NNaN
  case JNull => NFin(0.0)
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(text) => ParseStr(text)
  case JStr(s) => ParseStr(s)
  case JArr(items) =>
    if |items| == 0 then NFin(0.0)
    else if |items| == 1 then ArrElemNum(items[0])
    else NNaN
  case JObj(_) => NNaN
}

// ---- property key text (ToPropertyKey / String(v)) ----

const DIG: seq<char> := "0123456789"

function AbsDigits(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DIG[n]] else AbsDigits(n / 10) + [DIG[n % 10]]
}

function IntText(n: int): seq<char>
{
  if n == 0 then "0"
  else if n < 0 then "-" + AbsDigits((-n) as nat)
  else AbsDigits(n as nat)
}

function ArrElemKeyF(v: J, fuel: nat): seq<char>
  decreases fuel
{
  if v.JNull? || v.JUndef? then ""
  else if fuel == 0 then ""
  else KeyTextF(v, fuel - 1)
}

function JoinKeyF(items: seq<J>, fuel: nat): seq<char>
  decreases fuel
{
  if |items| == 0 then ""
  else if fuel == 0 then ""
  else
    var head := ArrElemKeyF(items[0], fuel - 1);
    if |items| == 1 then head else head + "," + JoinKeyF(items[1..], fuel - 1)
}

function KeyTextF(v: J, fuel: nat): seq<char>
  decreases fuel
{
  if v.JUndef? then "undefined"
  else if v.JNull? then "null"
  else if v.JBool? then (if v.b then "true" else "false")
  else if v.JNum? then v.text
  else if v.JStr? then v.s
  else if v.JArr? then (if fuel == 0 then "" else JoinKeyF(v.items, fuel - 1))
  else "[object Object]"
}

function KeyText(v: J): seq<char> { KeyTextF(v, 20) }

// ---- input defaults (?? only replaces null and undefined) ----

function ServiceRaw(pp: J): J
{
  var v := Get(SrcOf(pp), "service_class");
  if v.JUndef? || v.JNull? then JStr("advisory") else v
}

function AnnualRaw(pp: J): J { Get(SrcOf(pp), "fixed_overheads_annual") }
function HeldRaw(pp: J): J { Get(SrcOf(pp), "own_funds_held") }
function FormRaw(pp: J): J { Get(SrcOf(pp), "own_funds_form") }

function DefaultedNum(v: J): NRes
{
  if v.JUndef? || v.JNull? then NFin(0.0) else JsNumOf(v)
}

function AnnualNum(pp: J): NRes { DefaultedNum(AnnualRaw(pp)) }
function HeldNum(pp: J): NRes { DefaultedNum(HeldRaw(pp)) }

function HeldOutOf(pp: J): J
{
  var v := HeldRaw(pp);
  if v.JUndef? || v.JNull? then JNum("0") else v
}

function FormOkOf(pp: J): bool
{
  var v := FormRaw(pp);
  if v.JUndef? || v.JNull? then true
  else v.JStr? && v.s == "cet1"
}

function ServiceKey(pp: J): seq<char> { KeyText(ServiceRaw(pp)) }

function KnownClass(pp: J): bool
{
  ServiceKey(pp) == "advisory" || ServiceKey(pp) == "custody-exchange" || ServiceKey(pp) == "trading-platform"
}

function PermMinOf(pp: J): real
{
  var k := ServiceKey(pp);
  if k == "advisory" then 50000.0
  else if k == "custody-exchange" then 125000.0
  else if k == "trading-platform" then 150000.0
  else 0.0
}

// ---- exact NRes arithmetic ----

function AddN(a: NRes, b: NRes): NRes
{
  if a.NNaN? || b.NNaN? then NNaN
  else if a.NPosInf? && b.NNegInf? then NNaN
  else if a.NNegInf? && b.NPosInf? then NNaN
  else if a.NPosInf? || b.NPosInf? then NPosInf
  else if a.NNegInf? || b.NNegInf? then NNegInf
  else NFin(a.value + b.value)
}

function SubN(a: NRes, b: NRes): NRes
{
  if a.NNaN? || b.NNaN? then NNaN
  else if a.NPosInf? && b.NPosInf? then NNaN
  else if a.NNegInf? && b.NNegInf? then NNaN
  else if a.NPosInf? then NPosInf
  else if a.NNegInf? then NNegInf
  else if b.NPosInf? then NNegInf
  else if b.NNegInf? then NPosInf
  else NFin(a.value - b.value)
}

function GtN(a: NRes, b: NRes): bool
{
  if a.NNaN? || b.NNaN? then false
  else if a.NPosInf? then !b.NPosInf?
  else if a.NNegInf? then false
  else if b.NPosInf? then false
  else if b.NNegInf? then true
  else a.value > b.value
}

function Div4(a: NRes): NRes
{
  if a.NNaN? then NNaN
  else if a.NPosInf? then NPosInf
  else if a.NNegInf? then NNegInf
  else NFin(a.value / 4.0)
}

function MaxN(a: NRes, b: NRes): NRes
{
  if a.NNaN? || b.NNaN? then NNaN
  else if GtN(a, b) then a
  else if GtN(b, a) then b
  else a
}

// ---- decided values ----

function QuarterOf(pp: J): NRes { Div4(AnnualNum(pp)) }

function RequiredOf(pp: J): NRes
{
  MaxN(NFin(PermMinOf(pp)), QuarterOf(pp))
}

function SurplusOf(pp: J): NRes
{
  SubN(HeldNum(pp), RequiredOf(pp))
}

function BasisOf(pp: J): seq<char>
{
  if GtN(QuarterOf(pp), NFin(PermMinOf(pp))) then "fixed-overheads-quarter" else "permanent-minimum"
}

function WarningsOf(pp: J): seq<seq<char>>
{
  if !KnownClass(pp) then ["SERVICE_CLASS_UNKNOWN"]
  else
    var short := if GtN(NFin(0.0), SurplusOf(pp)) then ["OWN_FUNDS_SHORTFALL"] else [];
    var bind := if BasisOf(pp) == "fixed-overheads-quarter" then ["FIXED_OVERHEADS_BINDING"] else [];
    short + bind
}

function RequiredOptOf(pp: J): OptN
{
  if KnownClass(pp) then SomeN(RequiredOf(pp)) else NoN
}

function PermanentOptOf(pp: J): OptN
{
  if KnownClass(pp) then SomeN(NFin(PermMinOf(pp))) else NoN
}

function QuarterOptOf(pp: J): OptN
{
  if KnownClass(pp) then SomeN(QuarterOf(pp)) else NoN
}

function BasisOptOf(pp: J): OptS
{
  if KnownClass(pp) then SomeS(BasisOf(pp)) else NoS
}

function SurplusOptOf(pp: J): OptN
{
  if KnownClass(pp) then SomeN(SurplusOf(pp)) else NoN
}

function StatusOptOf(pp: J): OptS
{
  if KnownClass(pp) then NoS else SomeS("INDETERMINATE")
}

function ReasonOptOf(pp: J): OptS
{
  if KnownClass(pp) then NoS else SomeS(REASON_TEXT)
}

function FormNoteOptOf(pp: J): OptS
{
  if KnownClass(pp) then SomeS(FORM_NOTE) else NoS
}

function NoteOf(pp: J): seq<char>
{
  if KnownClass(pp) then NOTE_LONG else NOTE_SHORT
}

// ---- helper lemmas ----

function ExDefault(): J { JObj([]) }
function ExOverheads(): J { JObj([("service_class", JStr("custody-exchange")), ("fixed_overheads_annual", JNum("800000")), ("own_funds_held", JNum("210000")), ("own_funds_form", JStr("insurance"))]) }
function ExUnknown(): J { JObj([("service_class", JStr("custody"))]) }
function ExStill(): J { JObj([("service_class", JStr("custody-exchange")), ("fixed_overheads_annual", JNum("0")), ("own_funds_held", JNum("130000")), ("own_funds_form", JStr("cet1"))]) }

lemma Num800000()
  ensures ParseStr("800000") == NFin(800000.0)
{
  assert DVal("8") == 8;
  assert "80"[..|"80"| - 1] == "8";
  assert "80"[|"80"| - 1] == '0';
  assert DVal("80") == DVal("8") * 10 + DigVal('0');
  assert "800"[..|"800"| - 1] == "80";
  assert "800"[|"800"| - 1] == '0';
  assert DVal("800") == DVal("80") * 10 + DigVal('0');
  assert "8000"[..|"8000"| - 1] == "800";
  assert "8000"[|"8000"| - 1] == '0';
  assert DVal("8000") == DVal("800") * 10 + DigVal('0');
  assert "80000"[..|"80000"| - 1] == "8000";
  assert "80000"[|"80000"| - 1] == '0';
  assert DVal("80000") == DVal("8000") * 10 + DigVal('0');
  assert "800000"[..|"800000"| - 1] == "80000";
  assert "800000"[|"800000"| - 1] == '0';
  assert DVal("800000") == DVal("80000") * 10 + DigVal('0');
  assert MantVal("800000") == 800000.0;
  assert ParseDec("800000") == NFin(800000.0);
  assert ParseStr("800000") == NFin(800000.0);
}

lemma Num210000()
  ensures ParseStr("210000") == NFin(210000.0)
{
  assert DVal("2") == 2;
  assert "21"[..|"21"| - 1] == "2";
  assert "21"[|"21"| - 1] == '1';
  assert DVal("21") == DVal("2") * 10 + DigVal('1');
  assert "210"[..|"210"| - 1] == "21";
  assert "210"[|"210"| - 1] == '0';
  assert DVal("210") == DVal("21") * 10 + DigVal('0');
  assert "2100"[..|"2100"| - 1] == "210";
  assert "2100"[|"2100"| - 1] == '0';
  assert DVal("2100") == DVal("210") * 10 + DigVal('0');
  assert "21000"[..|"21000"| - 1] == "2100";
  assert "21000"[|"21000"| - 1] == '0';
  assert DVal("21000") == DVal("2100") * 10 + DigVal('0');
  assert "210000"[..|"210000"| - 1] == "21000";
  assert "210000"[|"210000"| - 1] == '0';
  assert DVal("210000") == DVal("21000") * 10 + DigVal('0');
  assert MantVal("210000") == 210000.0;
  assert ParseDec("210000") == NFin(210000.0);
  assert ParseStr("210000") == NFin(210000.0);
}

lemma Num130000()
  ensures ParseStr("130000") == NFin(130000.0)
{
  assert DVal("1") == 1;
  assert "13"[..|"13"| - 1] == "1";
  assert "13"[|"13"| - 1] == '3';
  assert DVal("13") == DVal("1") * 10 + DigVal('3');
  assert "130"[..|"130"| - 1] == "13";
  assert "130"[|"130"| - 1] == '0';
  assert DVal("130") == DVal("13") * 10 + DigVal('0');
  assert "1300"[..|"1300"| - 1] == "130";
  assert "1300"[|"1300"| - 1] == '0';
  assert DVal("1300") == DVal("130") * 10 + DigVal('0');
  assert "13000"[..|"13000"| - 1] == "1300";
  assert "13000"[|"13000"| - 1] == '0';
  assert DVal("13000") == DVal("1300") * 10 + DigVal('0');
  assert "130000"[..|"130000"| - 1] == "13000";
  assert "130000"[|"130000"| - 1] == '0';
  assert DVal("130000") == DVal("13000") * 10 + DigVal('0');
  assert MantVal("130000") == 130000.0;
  assert ParseDec("130000") == NFin(130000.0);
  assert ParseStr("130000") == NFin(130000.0);
}

lemma KeyPins()
  ensures PermMinOf(JObj([("service_class", JStr("advisory"))])) == 50000.0
  ensures PermMinOf(JObj([("service_class", JStr("custody-exchange"))])) == 125000.0
  ensures PermMinOf(JObj([("service_class", JStr("trading-platform"))])) == 150000.0
  ensures !KnownClass(JObj([("service_class", JStr("custody"))]))
  ensures KnownClass(JObj([]))
  ensures KeyText(JStr("a")) == "a"
  ensures KeyText(JNum("5")) == "5"
  ensures KeyText(JBool(true)) == "true"
  ensures KeyText(JArr([JStr("x")])) == "x"
  ensures KeyText(JObj([])) == "[object Object]"
  ensures Get(ExOverheads(), "own_funds_form") == JStr("insurance")
{
}

lemma ExampleDefault()
  ensures KnownClass(ExDefault())
  ensures PermMinOf(ExDefault()) == 50000.0
  ensures QuarterOf(ExDefault()) == NFin(0.0)
  ensures RequiredOf(ExDefault()) == NFin(50000.0)
  ensures SurplusOf(ExDefault()) == NFin(-50000.0)
  ensures BasisOf(ExDefault()) == "permanent-minimum"
  ensures WarningsOf(ExDefault()) == ["OWN_FUNDS_SHORTFALL"]
  ensures FormOkOf(ExDefault())
  ensures RequiredOptOf(ExDefault()) == SomeN(NFin(50000.0))
{
  assert Get(ExDefault(), "inputs") == JUndef;
  assert Get(ExDefault(), "service_class") == JUndef;
  assert ServiceRaw(ExDefault()) == JStr("advisory");
  assert ServiceKey(ExDefault()) == "advisory";
  assert KnownClass(ExDefault());
  assert PermMinOf(ExDefault()) == 50000.0;
  assert AnnualNum(ExDefault()) == NFin(0.0);
  assert HeldNum(ExDefault()) == NFin(0.0);
  assert QuarterOf(ExDefault()) == NFin(0.0);
  assert RequiredOf(ExDefault()) == NFin(50000.0);
  assert SurplusOf(ExDefault()) == NFin(-50000.0);
  assert BasisOf(ExDefault()) == "permanent-minimum";
  assert WarningsOf(ExDefault()) == ["OWN_FUNDS_SHORTFALL"];
  assert FormRaw(ExDefault()) == JUndef;
  assert FormOkOf(ExDefault());
  assert RequiredOptOf(ExDefault()) == SomeN(NFin(50000.0));
}

lemma ExampleOverheadsReq()
  ensures RequiredOf(ExOverheads()) == NFin(200000.0)
{
  assert Get(ExOverheads(), "service_class") == JStr("custody-exchange");
  assert KnownClass(ExOverheads());
  assert PermMinOf(ExOverheads()) == 125000.0;
  Num800000();
  assert ParseStr("800000") == NFin(800000.0);
  assert JsNumOf(JNum("800000")) == NFin(800000.0);
  assert DefaultedNum(JNum("800000")) == NFin(800000.0);
  assert AnnualNum(ExOverheads()) == NFin(800000.0);
  assert 800000.0 / 4.0 == 200000.0;
  assert Div4(NFin(800000.0)) == NFin(200000.0);
  assert QuarterOf(ExOverheads()) == Div4(AnnualNum(ExOverheads()));
  assert QuarterOf(ExOverheads()) == Div4(NFin(800000.0));
  assert QuarterOf(ExOverheads()) == NFin(200000.0);
  assert GtN(QuarterOf(ExOverheads()), NFin(125000.0));
  assert RequiredOf(ExOverheads()) == NFin(200000.0);
}

lemma ExampleOverheadsSurplus()
  ensures SurplusOf(ExOverheads()) == NFin(10000.0)
  ensures BasisOf(ExOverheads()) == "fixed-overheads-quarter"
  ensures WarningsOf(ExOverheads()) == ["FIXED_OVERHEADS_BINDING"]
{
  assert Get(ExOverheads(), "own_funds_held") == JNum("210000");
  Num210000();
  assert ParseStr("210000") == NFin(210000.0);
  assert JsNumOf(JNum("210000")) == NFin(210000.0);
  assert DefaultedNum(JNum("210000")) == NFin(210000.0);
  assert HeldNum(ExOverheads()) == NFin(210000.0);
  Num800000();
  assert ParseStr("800000") == NFin(800000.0);
  assert JsNumOf(JNum("800000")) == NFin(800000.0);
  assert DefaultedNum(JNum("800000")) == NFin(800000.0);
  assert AnnualNum(ExOverheads()) == NFin(800000.0);
  assert QuarterOf(ExOverheads()) == Div4(AnnualNum(ExOverheads()));
  assert QuarterOf(ExOverheads()) == Div4(NFin(800000.0));
  assert QuarterOf(ExOverheads()) == NFin(200000.0);
  assert RequiredOf(ExOverheads()) == NFin(200000.0);
  assert SurplusOf(ExOverheads()) == NFin(10000.0);
  assert BasisOf(ExOverheads()) == "fixed-overheads-quarter";
  assert WarningsOf(ExOverheads()) == ["FIXED_OVERHEADS_BINDING"];
}

lemma ExampleOverheadsForm()
  ensures !FormOkOf(ExOverheads())
{
  assert FormRaw(ExOverheads()) == JStr("insurance");
  assert FormOkOf(ExOverheads()) == (JStr("insurance").JStr? && "insurance" == "cet1");
  assert !FormOkOf(ExOverheads());
}

lemma ExampleUnknownStatus()
  ensures StatusOptOf(ExUnknown()) == SomeS("INDETERMINATE")
{
  assert Get(ExUnknown(), "service_class") == JStr("custody");
  assert ServiceKey(ExUnknown()) == "custody";
  assert !KnownClass(ExUnknown());
  assert StatusOptOf(ExUnknown()) == SomeS("INDETERMINATE");
}

lemma ExampleUnknownRest()
  ensures ReasonOptOf(ExUnknown()) == SomeS(REASON_TEXT)
  ensures RequiredOptOf(ExUnknown()) == NoN
  ensures WarningsOf(ExUnknown()) == ["SERVICE_CLASS_UNKNOWN"]
  ensures NoteOf(ExUnknown()) == NOTE_SHORT
  ensures FormNoteOptOf(ExUnknown()) == NoS
{
  assert ServiceKey(ExUnknown()) == "custody";
  assert !KnownClass(ExUnknown());
  assert ReasonOptOf(ExUnknown()) == SomeS(REASON_TEXT);
  assert RequiredOptOf(ExUnknown()) == NoN;
  assert WarningsOf(ExUnknown()) == ["SERVICE_CLASS_UNKNOWN"];
  assert NoteOf(ExUnknown()) == NOTE_SHORT;
  assert FormNoteOptOf(ExUnknown()) == NoS;
}

lemma ExampleStillShortfall()
  ensures RequiredOf(ExStill()) == NFin(125000.0)
{
  assert Get(ExStill(), "service_class") == JStr("custody-exchange");
  assert KnownClass(ExStill());
  assert PermMinOf(ExStill()) == 125000.0;
  assert AnnualNum(ExStill()) == NFin(0.0);
  assert QuarterOf(ExStill()) == NFin(0.0);
  assert RequiredOf(ExStill()) == NFin(125000.0);
}

lemma ExampleStillRest()
  ensures SurplusOf(ExStill()) == NFin(5000.0)
  ensures WarningsOf(ExStill()) == []
  ensures FormOkOf(ExStill())
{
  assert Get(ExStill(), "own_funds_held") == JNum("130000");
  Num130000();
  assert ParseStr("130000") == NFin(130000.0);
  assert JsNumOf(JNum("130000")) == NFin(130000.0);
  assert DefaultedNum(JNum("130000")) == NFin(130000.0);
  assert HeldNum(ExStill()) == NFin(130000.0);
  assert QuarterOf(ExStill()) == NFin(0.0);
  assert RequiredOf(ExStill()) == NFin(125000.0);
  assert SurplusOf(ExStill()) == NFin(5000.0);
  assert WarningsOf(ExStill()) == [];
  assert FormRaw(ExStill()) == JStr("cet1");
  assert FormOkOf(ExStill());
}

// ---- the published contract ----

method TwinCompute(pp: J) returns (o: Out)

  ensures o.status == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then NoS else SomeS("INDETERMINATE"))
  ensures o.warnings == (if !((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then ["SERVICE_CLASS_UNKNOWN"] else (if GtN(NFin(0.0), SubN(HeldNum(pp), MaxN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0)), Div4(AnnualNum(pp))))) then ["OWN_FUNDS_SHORTFALL"] else []) + (if GtN(Div4(AnnualNum(pp)), NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0))) then ["FIXED_OVERHEADS_BINDING"] else []))
  ensures o.reason == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then NoS else SomeS("service_class is not one of advisory, custody-exchange, trading-platform (Annex IV classes 1, 2, 3); no minimum capital amount is applied"))
  ensures o.required_own_funds == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(MaxN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0)), Div4(AnnualNum(pp)))) else NoN)
  ensures o.permanent_minimum == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0))) else NoN)
  ensures o.fixed_overheads_quarter == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(Div4(AnnualNum(pp))) else NoN)
  ensures o.binding_basis == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeS(if GtN(Div4(AnnualNum(pp)), NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0))) then "fixed-overheads-quarter" else "permanent-minimum") else NoS)
  ensures o.own_funds_held == (if HeldRaw(pp).JUndef? || HeldRaw(pp).JNull? then JNum("0") else HeldRaw(pp))
  ensures o.surplus_shortfall == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(SubN(HeldNum(pp), MaxN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0)), Div4(AnnualNum(pp))))) else NoN)
  ensures o.form_eligible == (if FormRaw(pp).JUndef? || FormRaw(pp).JNull? then true else (FormRaw(pp).JStr? && FormRaw(pp).s == "cet1"))
  ensures o.form_note == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeS("CET1 is the primary eligible form; insurance/guarantee are conditional (verify Annex IV)") else NoS)
  ensures o.reference_version == "2026-06"
  ensures o.note == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then "Art 67 + Annex IV MiCA Reg. (EU) 2023/1114. Verify current thresholds." else "Art 67 + Annex IV MiCA Reg. (EU) 2023/1114.")
{
  o := Out(StatusOptOf(pp), WarningsOf(pp), ReasonOptOf(pp), RequiredOptOf(pp),
           PermanentOptOf(pp), QuarterOptOf(pp), BasisOptOf(pp), HeldOutOf(pp),
           SurplusOptOf(pp), FormOkOf(pp), FormNoteOptOf(pp), REF_VER, NoteOf(pp));
}

method TwinComputeFull(pp: J) returns (o: Out) {
  o := TwinCompute(pp);
}


method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.status == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then NoS else SomeS("INDETERMINATE"));
  assert o.warnings == (if !((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then ["SERVICE_CLASS_UNKNOWN"] else (if GtN(NFin(0.0), SubN(HeldNum(pp), MaxN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0)), Div4(AnnualNum(pp))))) then ["OWN_FUNDS_SHORTFALL"] else []) + (if GtN(Div4(AnnualNum(pp)), NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0))) then ["FIXED_OVERHEADS_BINDING"] else []));
  assert o.reason == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then NoS else SomeS("service_class is not one of advisory, custody-exchange, trading-platform (Annex IV classes 1, 2, 3); no minimum capital amount is applied"));
  assert o.required_own_funds == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(MaxN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0)), Div4(AnnualNum(pp)))) else NoN);
  assert o.permanent_minimum == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0))) else NoN);
  assert o.fixed_overheads_quarter == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(Div4(AnnualNum(pp))) else NoN);
  assert o.binding_basis == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeS(if GtN(Div4(AnnualNum(pp)), NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0))) then "fixed-overheads-quarter" else "permanent-minimum") else NoS);
  assert o.own_funds_held == (if HeldRaw(pp).JUndef? || HeldRaw(pp).JNull? then JNum("0") else HeldRaw(pp));
  assert o.surplus_shortfall == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeN(SubN(HeldNum(pp), MaxN(NFin((if ServiceKey(pp) == "advisory" then 50000.0 else if ServiceKey(pp) == "custody-exchange" then 125000.0 else if ServiceKey(pp) == "trading-platform" then 150000.0 else 0.0)), Div4(AnnualNum(pp))))) else NoN);
  assert o.form_eligible == (if FormRaw(pp).JUndef? || FormRaw(pp).JNull? then true else (FormRaw(pp).JStr? && FormRaw(pp).s == "cet1"));
  assert o.form_note == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then SomeS("CET1 is the primary eligible form; insurance/guarantee are conditional (verify Annex IV)") else NoS);
  assert o.reference_version == "2026-06";
  assert o.note == (if ((ServiceKey(pp) == "advisory") || (ServiceKey(pp) == "custody-exchange") || (ServiceKey(pp) == "trading-platform")) then "Art 67 + Annex IV MiCA Reg. (EU) 2023/1114. Verify current thresholds." else "Art 67 + Annex IV MiCA Reg. (EU) 2023/1114.");
}
