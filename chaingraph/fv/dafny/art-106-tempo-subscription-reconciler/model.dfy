// Model of compute(pp).output_payload for the Tempo subscription and streaming
// settlement reconciler. The raw parameter object is tagged by value kind;
// JUndef marks an absent property. Numbers arrive as decimal text and are read
// as exact reals. All arithmetic is exact; the deliberate rounding to six
// decimals is modelled as floor(v * 1000000 + 0.5) / 1000000.
// compliance_flags is outside output_payload and is not modelled.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)
datatype NRes = NFin(value: real) | NPosInf | NNegInf | NNaN

datatype Breach = Breach(
  kind: seq<char>,
  detail: seq<char>,
  hasSeq: bool,
  seqOut: J,
  hasCycle: bool,
  cycleOut: NRes
)

datatype Out = Out(
  cycles_ok: bool,
  cumulative_ok: bool,
  breaches: seq<Breach>,
  total_drawn: NRes,
  residual_envelope: NRes,
  draw_count: int,
  draw_merkle_root: seq<char>,
  verdict: seq<char>
)

const DIG: seq<char> := "0123456789"

function {:fuel 30} Look(o: seq<(seq<char>, J)>, k: seq<char>): J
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

function EnvOf(pp: J): J
{
  var e := Get(pp, "envelope");
  if e.JObj? then e else JObj([])
}

function DrawsOf(pp: J): seq<J>
{
  var d := Get(pp, "draws");
  if d.JArr? then d.items else []
}

// ---- exact number text interpretation ----

function IsDigC(c: char): bool { '0' <= c <= '9' }
function DigVal(c: char): int { c as int - 48 }
function IsSpaceC(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || (c as int) == 11 || (c as int) == 12
}

function {:fuel 20} TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[0]) then TrimL(s[1..]) else s
}

function {:fuel 20} TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function {:fuel 20} Trim(s: seq<char>): seq<char> { TrimR(TrimL(s)) }

function {:fuel 40} AllDig(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsDigC(s[0]) && AllDig(s[1..])
}

function {:fuel 40} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + DigVal(s[|s| - 1])
}

function {:fuel 20} DotPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= DotPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := DotPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel 20} EPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= EPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := EPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel 20} Pow10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}

function {:fuel 20} Recip10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 0.1 * Recip10(n - 1)
}

function {:fuel 20} MantValidU(s: seq<char>): bool
{
  var p := DotPos(s);
  if p < 0 then |s| > 0 && AllDig(s)
  else AllDig(s[..p]) && AllDig(s[p + 1..]) && |s| > 1
}

function {:fuel 20} MantValU(s: seq<char>): real
{
  var p := DotPos(s);
  if p < 0 then DVal(s) as real
  else
    var ip := s[..p];
    var fp := s[p + 1..];
    (DVal(ip) as real) + (DVal(fp) as real) * Recip10(|fp|)
}

function {:fuel 20} MantBody(s: seq<char>): seq<char>
{
  if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s
}

function {:fuel 20} MantValid(s: seq<char>): bool
{
  MantValidU(MantBody(s))
}

function {:fuel 20} MantVal(s: seq<char>): real
{
  var sign := if |s| > 0 && s[0] == '-' then -1.0 else 1.0;
  sign * MantValU(MantBody(s))
}

function {:fuel 20} ExpVal(s: seq<char>): int
{
  if |s| > 0 && s[0] == '+' then DVal(s[1..])
  else if |s| > 0 && s[0] == '-' then -DVal(s[1..])
  else DVal(s)
}

function {:fuel 20} ParseDec(s: seq<char>): NRes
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

function {:fuel 40} AllHex(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsHexC(s[0]) && AllHex(s[1..])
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

function {:fuel 40} AllIn(s: seq<char>, lo: char, hi: char): bool
  decreases |s|
{
  if |s| == 0 then true else lo <= s[0] <= hi && AllIn(s[1..], lo, hi)
}

function {:fuel 40} BaseVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else BaseVal(s[..|s| - 1], base) * base + (s[|s| - 1] as int - 48)
}

function {:fuel 20} ParseStr(s: seq<char>): NRes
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

function NumOr0(r: NRes): NRes
{
  if r.NNaN? then NFin(0.0)
  else if r.NFin? && r.value == 0.0 then NFin(0.0)
  else r
}

function NumOrInf(r: NRes): NRes
{
  if r.NNaN? || (r.NFin? && r.value == 0.0) then NPosInf else r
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

function Max0N(r: NRes): NRes
{
  if r.NNaN? then NNaN
  else if r.NPosInf? then NPosInf
  else if r.NNegInf? then NFin(0.0)
  else if r.value > 0.0 then r else NFin(0.0)
}

// ---- exact numeric text rendering ----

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

function Pad6(n: int): seq<char>
  requires 0 <= n < 1000000
{
  [DIG[(n / 100000) % 10], DIG[(n / 10000) % 10], DIG[(n / 1000) % 10],
   DIG[(n / 100) % 10], DIG[(n / 10) % 10], DIG[n % 10]]
}

function Pad12(n: int): seq<char>
  requires 0 <= n < 1000000000000
{
  [DIG[(n / 100000000000) % 10], DIG[(n / 10000000000) % 10], DIG[(n / 1000000000) % 10],
   DIG[(n / 100000000) % 10], DIG[(n / 10000000) % 10], DIG[(n / 1000000) % 10],
   DIG[(n / 100000) % 10], DIG[(n / 10000) % 10], DIG[(n / 1000) % 10],
   DIG[(n / 100) % 10], DIG[(n / 10) % 10], DIG[n % 10]]
}

function {:fuel 20} StripTrailZeros(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && s[|s| - 1] == '0' then StripTrailZeros(s[..|s| - 1]) else s
}

function StripDot(s: seq<char>): seq<char>
{
  if |s| > 0 && s[|s| - 1] == '.' then s[..|s| - 1] else s
}

// Rendered with six decimal places, half-up, matching toFixed(6) for finite
// values in the ordinary decimal range.
function Fixed6Real(v: real): seq<char>
{
  var neg := v < 0.0;
  var av := if neg then -v else v;
  var scaled := (((av * 1000000.0) + 0.5).Floor as int);
  var ip := scaled / 1000000;
  var fp := scaled % 1000000;
  var body := IntText(ip) + "." + Pad6(fp);
  if neg && scaled != 0 then "-" + body else body
}

function Fixed6Text(r: NRes): seq<char>
{
  if r.NNaN? then "NaN"
  else if r.NPosInf? then "Infinity"
  else if r.NNegInf? then "-Infinity"
  else Fixed6Real(r.value)
}

// Canonical plain decimal rendering used for the numeric parts of breach text.
function JsNumTextReal(v: real): seq<char>
{
  var neg := v < 0.0;
  var av := if neg then -v else v;
  var scaled := (((av * 1000000000000.0) + 0.5).Floor as int);
  if scaled == 0 then "0"
  else
    var ip := scaled / 1000000000000;
    var fp := scaled % 1000000000000;
    var body := if fp == 0 then IntText(ip)
      else StripDot(StripTrailZeros(IntText(ip) + "." + Pad12(fp)));
    if neg then "-" + body else body
}

function JsNumText(r: NRes): seq<char>
{
  if r.NNaN? then "NaN"
  else if r.NPosInf? then "Infinity"
  else if r.NNegInf? then "-Infinity"
  else JsNumTextReal(r.value)
}

function Round6Real(v: real): real
{
  (((v * 1000000.0) + 0.5).Floor as real) / 1000000.0
}

function Round6N(r: NRes): NRes
{
  if r.NFin? then NFin(Round6Real(r.value)) else r
}

// ---- raw value text (template literal String(v)) ----

function ArrElemTextF(v: J, fuel: nat): seq<char>
  decreases fuel
{
  if v.JNull? || v.JUndef? then ""
  else if fuel == 0 then ""
  else LeafTextF(v, fuel - 1)
}

function JoinCommaF(items: seq<J>, fuel: nat): seq<char>
  decreases fuel
{
  if |items| == 0 then ""
  else if fuel == 0 then ""
  else
    var head := ArrElemTextF(items[0], fuel - 1);
    if |items| == 1 then head else head + "," + JoinCommaF(items[1..], fuel - 1)
}

function LeafTextF(v: J, fuel: nat): seq<char>
  decreases fuel
{
  if v.JUndef? then "undefined"
  else if v.JNull? then "null"
  else if v.JBool? then (if v.b then "true" else "false")
  else if v.JNum? then v.text
  else if v.JStr? then v.s
  else if v.JArr? then (if fuel == 0 then "" else JoinCommaF(v.items, fuel - 1))
  else "[object Object]"
}

function LeafText(v: J): seq<char> { LeafTextF(v, 20) }

// ---- per-draw decided values ----

function DrawSeqVal(d: J): J
{
  var v := Get(d, "seq");
  if v.JUndef? || v.JNull? then JNum("0") else v
}

function DrawAmount(d: J): NRes { NumOr0(JsNumOf(Get(d, "amount"))) }
function DrawRawAmount(d: J): NRes { JsNumOf(Get(d, "amount")) }
function DrawTs(d: J): NRes { NumOr0(JsNumOf(Get(d, "ts"))) }

function DrawCycleKey(d: J): seq<char>
{
  var v := Get(d, "cycle");
  if v.JUndef? || v.JNull? then "1" else LeafText(v)
}

// ---- totals ----

function TotalDrawn(draws: seq<J>): NRes
  decreases |draws|
{
  if |draws| == 0 then NFin(0.0)
  else AddN(DrawAmount(draws[0]), TotalDrawn(draws[1..]))
}

function LeafLineLen(d: J): int
{
  |LeafText(Get(d, "seq"))| + 1
  + |Fixed6Text(DrawRawAmount(d))| + 1
  + |LeafText(Get(d, "ts"))| + 1
  + |LeafText(Get(d, "cycle"))|
}

function SumLineLens(draws: seq<J>): int
  decreases |draws|
{
  if |draws| == 0 then 0 else LeafLineLen(draws[0]) + SumLineLens(draws[1..])
}

function LeafLen(draws: seq<J>): int
{
  if |draws| == 0 then 0 else SumLineLens(draws) + |draws| - 1
}

// ---- cycle key ordering ----

function {:fuel 20} KeyIn(k: seq<char>, ks: seq<seq<char>>): bool
  decreases |ks|
{
  if |ks| == 0 then false
  else if ks[0] == k then true
  else KeyIn(k, ks[1..])
}

function RemoveKey(k: seq<char>, ks: seq<seq<char>>): seq<seq<char>>
  decreases |ks|
{
  if |ks| == 0 then []
  else if ks[0] == k then RemoveKey(k, ks[1..])
  else [ks[0]] + RemoveKey(k, ks[1..])
}

function KeysIn(draws: seq<J>): seq<seq<char>>
  decreases |draws|
{
  if |draws| == 0 then []
  else
    var rest := KeysIn(draws[1..]);
    var k := DrawCycleKey(draws[0]);
    [k] + RemoveKey(k, rest)
}

function {:fuel 20} FilterIdx(ks: seq<seq<char>>): seq<int>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var rest := FilterIdx(ks[1..]);
    if IsIndexKey(ks[0]) then [DVal(ks[0])] + rest else rest
}

function {:fuel 20} NonIdxKeys(ks: seq<seq<char>>): seq<seq<char>>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var rest := NonIdxKeys(ks[1..]);
    if IsIndexKey(ks[0]) then rest else [ks[0]] + rest
}

function IsIndexKey(k: seq<char>): bool
{
  |k| > 0 && AllDig(k) && (|k| == 1 || k[0] != '0') && DVal(k) <= 4294967294
}

function {:fuel 40} InsertSorted(x: int, s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 then [x]
  else if x <= s[0] then [x] + s
  else [s[0]] + InsertSorted(x, s[1..])
}

function {:fuel 40} SortInts(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 then [] else InsertSorted(s[0], SortInts(s[1..]))
}

function {:fuel 40} IntsToKeys(s: seq<int>): seq<seq<char>>
  decreases |s|
{
  if |s| == 0 then [] else [IntText(s[0])] + IntsToKeys(s[1..])
}

function CycleOrder(draws: seq<J>): seq<seq<char>>
{
  var ks := KeysIn(draws);
  IntsToKeys(SortInts(FilterIdx(ks))) + NonIdxKeys(ks)
}

function CycleTotal(draws: seq<J>, k: seq<char>): NRes
  decreases |draws|
{
  if |draws| == 0 then NFin(0.0)
  else
    var rest := CycleTotal(draws[1..], k);
    if DrawCycleKey(draws[0]) == k then AddN(DrawAmount(draws[0]), rest) else rest
}

// ---- breaches ----

function CycleBreach(k: seq<char>, t: NRes, cap: NRes): Breach
{
  Breach("CYCLE_CAP_BREACH",
         "Cycle total " + Fixed6Text(t) + " > cap_per_cycle " + JsNumText(cap),
         false, JUndef, true, JsNumOf(JStr(k)))
}

function CycleBreaches(keys: seq<seq<char>>, draws: seq<J>, cap: NRes): seq<Breach>
  decreases |keys|
{
  if |keys| == 0 then []
  else
    var k := keys[0];
    var t := CycleTotal(draws, k);
    var here := if GtN(cap, NFin(0.0)) && GtN(t, cap) then [CycleBreach(k, t, cap)] else [];
    here + CycleBreaches(keys[1..], draws, cap)
}

function ExpiryBreaches(draws: seq<J>, vu: NRes, idx: int, acc: seq<Breach>): seq<Breach>
  requires 0 <= idx <= |draws|
  decreases |draws| - idx
{
  if idx >= |draws| then acc
  else
    var d := draws[idx];
    var ts := DrawTs(d);
    var here := if GtN(ts, vu) then
      acc + [Breach("EXPIRY_BREACH",
                    "Draw ts " + JsNumText(ts) + " > valid_until " + JsNumText(vu),
                    true, DrawSeqVal(d), false, NFin(0.0))]
      else acc;
    ExpiryBreaches(draws, vu, idx + 1, here)
}

function CumulativeBreach(cap: NRes, total: NRes): Breach
{
  Breach("CUMULATIVE_CAP_BREACH",
         "Total drawn " + Fixed6Text(total) + " > cap_total " + JsNumText(cap),
         false, JUndef, false, NFin(0.0))
}

function CapTotalOf(pp: J): NRes { NumOr0(JsNumOf(Get(EnvOf(pp), "cap_total"))) }
function CapPerCycleOf(pp: J): NRes { NumOr0(JsNumOf(Get(EnvOf(pp), "cap_per_cycle"))) }
function ValidUntilOf(pp: J): NRes { NumOrInf(JsNumOf(Get(EnvOf(pp), "valid_until"))) }

function CumActive(pp: J): bool
{
  GtN(CapTotalOf(pp), NFin(0.0)) && GtN(TotalDrawn(DrawsOf(pp)), CapTotalOf(pp))
}

function BreachesOf(pp: J): seq<Breach>
{
  var draws := DrawsOf(pp);
  var capT := CapTotalOf(pp);
  var capC := CapPerCycleOf(pp);
  var vu := ValidUntilOf(pp);
  var total := TotalDrawn(draws);
  ExpiryBreaches(draws, vu, 0, [])
  + CycleBreaches(CycleOrder(draws), draws, capC)
  + (if CumActive(pp) then [CumulativeBreach(capT, total)] else [])
}

// ---- output formulas ----

function CyclesOkOf(pp: J): bool
{
  !HasKind(BreachesOf(pp), "CYCLE_CAP_BREACH")
}

function HasKind(bs: seq<Breach>, k: seq<char>): bool
  decreases |bs|
{
  if |bs| == 0 then false
  else bs[0].kind == k || HasKind(bs[1..], k)
}

function CumulativeOkOf(pp: J): bool
{
  !CumActive(pp)
}

function TotalDrawnOf(pp: J): NRes
{
  Round6N(TotalDrawn(DrawsOf(pp)))
}

function ResidualOf(pp: J): NRes
{
  Round6N(Max0N(SubN(CapTotalOf(pp), TotalDrawn(DrawsOf(pp)))))
}

function DrawCountOf(pp: J): int { |DrawsOf(pp)| }

function MerkleOf(pp: J): seq<char>
{
  var d := DrawsOf(pp);
  "leaf-commit:" + IntText(|d|) + ":" + IntText(LeafLen(d))
}

function VerdictOf(pp: J): seq<char>
{
  if |BreachesOf(pp)| == 0 then "CONFORMANT" else "BREACH_DETECTED"
}

// ---- helper lemmas ----

lemma ExampleTextPins()
  ensures Fixed6Text(NFin(0.5)) == "0.500000"
  ensures Fixed6Text(NNaN) == "NaN"
  ensures Fixed6Text(NPosInf) == "Infinity"
  ensures JsNumText(NPosInf) == "Infinity"
  ensures JsNumTextReal(0.0) == "0"
{
}

lemma ExampleArithmeticPins()
  ensures GtN(NFin(120.0), NFin(100.0))
  ensures !GtN(NFin(100.0), NFin(100.0))
  ensures !GtN(NNaN, NFin(0.0))
  ensures GtN(NPosInf, NFin(1000000.0))
{
}

lemma ExampleDefaultInput()
  ensures |DrawsOf(JObj([]))| == 0
  ensures BreachesOf(JObj([])) == []
  ensures MerkleOf(JObj([])) == "leaf-commit:0:0"
  ensures VerdictOf(JObj([])) == "CONFORMANT"
  ensures TotalDrawnOf(JObj([])) == NFin(0.0)
  ensures ResidualOf(JObj([])) == NFin(0.0)
  ensures CyclesOkOf(JObj([])) && CumulativeOkOf(JObj([]))
{
}

function ExampleDraw1(): J
{
  JObj([("seq", JNum("1")), ("amount", JNum("120")), ("ts", JNum("10")), ("cycle", JNum("1"))])
}

function ExamplePP1(): J
{
  JObj([("envelope", JObj([("cap_total", JNum("1000")), ("cap_per_cycle", JNum("100")), ("valid_until", JNum("100"))])),
        ("draws", JArr([ExampleDraw1()]))])
}

lemma OrderPins()
  ensures KeysIn([JObj([("cycle", JStr("b"))]), JObj([("cycle", JStr("a"))]), JObj([("cycle", JStr("10"))]), JObj([("cycle", JStr("2"))])]) == ["b", "a", "10", "2"]
{
}

lemma LeafPins()
  ensures LeafText(JUndef) == "undefined"
  ensures LeafText(JNull) == "null"
  ensures LeafText(JBool(true)) == "true"
  ensures LeafText(JNum("12")) == "12"
  ensures LeafText(JStr("a")) == "a"
  ensures LeafText(JObj([])) == "[object Object]"
  ensures LeafText(JArr([JNull, JNum("1"), JArr([JStr("x"), JUndef])])) == ",1,x,"
  ensures Fixed6Text(NFin(0.0)) == "0.000000"
{
}

lemma DecisionPins()
  ensures !GtN(NFin(120.0), NFin(120.0))
  ensures GtN(NFin(120.5), NFin(120.0))
  ensures SubN(NFin(120.0), NFin(100.0)) == NFin(20.0)
  ensures Max0N(NFin(-1.0)) == NFin(0.0)
  ensures Max0N(NFin(5.0)) == NFin(5.0)
  ensures Fixed6Text(NFin(0.25)) == "0.250000"
{
}

lemma BreachPins()
  ensures CycleBreach("1", NFin(265.0), NPosInf).kind == "CYCLE_CAP_BREACH"
  ensures CycleBreach("1", NFin(265.0), NPosInf).hasCycle
  ensures CumulativeBreach(NPosInf, NFin(265.0)).kind == "CUMULATIVE_CAP_BREACH"
{
}

lemma OneDrawZeroCaps()
  ensures MerkleOf(JObj([("draws", JArr([JObj([("seq", JNum("1")), ("amount", JNum("0")), ("ts", JNum("0")), ("cycle", JNum("1"))])]))])) == "leaf-commit:1:14"
  ensures BreachesOf(JObj([("envelope", JObj([("cap_total", JNum("0")), ("cap_per_cycle", JNum("0")), ("valid_until", JNum("0"))])), ("draws", JArr([JObj([("amount", JNum("0")), ("ts", JNum("0")), ("cycle", JStr("a"))])]))])) == []
{
}

function BreachListSpec(pp: J): seq<Breach>
{
  var draws := DrawsOf(pp);
  var total := TotalDrawn(draws);
  var capT := CapTotalOf(pp);
  var capC := CapPerCycleOf(pp);
  var expiry := ExpiryBreaches(draws, ValidUntilOf(pp), 0, []);
  var cyc := CycleBreaches(CycleOrder(draws), draws, capC);
  var cum := if GtN(capT, NFin(0.0)) && GtN(total, capT) then [CumulativeBreach(capT, total)] else [];
  expiry + cyc + cum
}

// ---- the published contract ----

method TwinCompute(pp: J) returns (o: Out)
  // The cycle-cap flag is false exactly when the breach list holds a cycle
  // cap breach.
  // cycles_ok is true exactly when no cycle total exceeds a positive cap_per_cycle.
  ensures o.cycles_ok <==> !HasKind(BreachListSpec(pp), "CYCLE_CAP_BREACH")
  // cumulative_ok is false exactly when total drawn exceeds a positive cap_total.
  ensures o.cumulative_ok <==> !(GtN(CapTotalOf(pp), NFin(0.0)) && GtN(TotalDrawn(DrawsOf(pp)), CapTotalOf(pp)))
  // breaches: expiry entries in draw order, then cycle-cap entries in cycle-key
  // order, then the cumulative entry when total drawn exceeds a positive cap_total.
  ensures o.breaches == BreachListSpec(pp)
  // total_drawn is the sum of draw amounts rounded half-up to six decimals.
  ensures o.total_drawn == Round6N(TotalDrawn(DrawsOf(pp)))
  // residual_envelope is max(0, cap_total - total drawn) rounded to six decimals.
  ensures o.residual_envelope == Round6N(Max0N(SubN(CapTotalOf(pp), TotalDrawn(DrawsOf(pp)))))
  // draw_count is the number of draw entries.
  ensures o.draw_count == |DrawsOf(pp)|
  // draw root is leaf-commit:<count>:<total leaf text length>.
  ensures o.draw_merkle_root == "leaf-commit:" + IntText(|DrawsOf(pp)|) + ":" + IntText(LeafLen(DrawsOf(pp)))
  // verdict cases cover every input.
  ensures BreachListSpec(pp) == [] ==> o.verdict == "CONFORMANT"
  ensures BreachListSpec(pp) != [] ==> o.verdict == "BREACH_DETECTED"
{
  o := Out(CyclesOkOf(pp), CumulativeOkOf(pp), BreachesOf(pp), TotalDrawnOf(pp),
           ResidualOf(pp), DrawCountOf(pp), MerkleOf(pp), VerdictOf(pp));
}

method TwinComputeFull(pp: J) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.cycles_ok <==> !HasKind(BreachListSpec(pp), "CYCLE_CAP_BREACH");
  assert o.cumulative_ok <==> !(GtN(CapTotalOf(pp), NFin(0.0)) && GtN(TotalDrawn(DrawsOf(pp)), CapTotalOf(pp)));
  assert o.breaches == BreachListSpec(pp);
  assert o.total_drawn == Round6N(TotalDrawn(DrawsOf(pp)));
  assert o.residual_envelope == Round6N(Max0N(SubN(CapTotalOf(pp), TotalDrawn(DrawsOf(pp)))));
  assert o.draw_count == |DrawsOf(pp)|;
  assert o.draw_merkle_root == "leaf-commit:" + IntText(|DrawsOf(pp)|) + ":" + IntText(LeafLen(DrawsOf(pp)));
  assert BreachListSpec(pp) == [] ==> o.verdict == "CONFORMANT";
  assert BreachListSpec(pp) != [] ==> o.verdict == "BREACH_DETECTED";
}
