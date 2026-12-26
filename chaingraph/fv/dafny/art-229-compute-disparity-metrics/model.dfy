// Integer-only Dafny model of compute() for the fair-lending disparity metrics recompute.
// policy_parameters is one JSON value carried by the driver: a finite number arrives as the
// exact decimal it is written as (integer numerator and positive denominator), other numbers
// as tags, and non-numbers as their JSON tags. All arithmetic is exact integer arithmetic.
//
// Scaling: *_4 values are the published four-decimal outputs times 10000; *_6 values are
// six-decimal values times 1000000. Rounding follows JavaScript Math.round (half up, ties
// toward positive infinity). Square roots are exact integer square roots with an exact
// half-step comparison.

datatype NumIn = NNaN | NPosInf | NNegInf | NFin(n: int, d: int)
datatype J = JMiss | JNull | JBool(b: bool) | JNum(n: NumIn) | JStr(s: string)
           | JArr(a: seq<J>) | JObj | JBig(s: string) | JOther

datatype TwinInput = TwinInput(
  aLabel: J,
  bLabel: J,
  aApp: J,
  aTotal: J,
  bApp: J,
  bTotal: J
)

datatype MaybeInt = NoInt | SomeInt(value: int)
datatype MaybeStr = NoStr | SomeStr(s: string)

datatype GroupPayload = GroupPayload(
  labelText: string,
  approvals: int,
  total: int,
  approvalRate4: int
)

datatype TwinPayload = TwinPayload(
  groupA: GroupPayload,
  groupB: GroupPayload,
  adverseImpactRatio4: int,
  fourFifthsThreshold4: int,
  fourFifthsFlag: bool,
  fourFifthsResult: string,
  twoProportionZ4: int,
  zCriticalFlagOneTail05: bool,
  zCriticalFlagTwoTail05: bool,
  pooledProportion6: MaybeInt,
  oddsRatio4: int,
  standardizedMeanDifference4: int,
  nTotal: int,
  zeroPiiConfirmation: MaybeStr,
  regulatoryBasis: string,
  tableVersion: string,
  tableSource: string,
  piiNote: string
)

// ---- constants ----

const Scale4: int := 10000
const Scale6: int := 1000000
const FourFifthsThreshold6: int := 800000
const FourFifthsThreshold4: int := 8000
const InfiniteProxy6: int := 999000000
const ZOneTailThreshold6: int := 1645000
const ZTwoTailThreshold6: int := 1960000

const TableVersion: string := "EEOC-UGSP-29CFR1607-2024"
const PiiNote: string := "All inputs are aggregate count data only. No individual applicant records are processed. Zero PII by construction."
const ZeroPiiConfirmation: string := "Inputs are aggregate count data only. No individual applicant records processed."
const RegBasisEmpty: string := "29 CFR §1607.4(D) (EEOC UGSP); ECOA 15 USC §1691; 12 CFR Part 1002 (Reg B); HMDA 12 USC §2801"
const RegBasisNonEmpty: string := "29 CFR §1607.4(D) (EEOC UGSP); ECOA 15 USC §1691; 12 CFR Part 1002 (Reg B); HMDA 12 USC §2801; OCC Fair Lending Handbook 2020"
const TableSourceEmpty: string := "29 CFR Part 1607 Uniform Guidelines on Employee Selection Procedures; CFPB HMDA Examination Procedures; OCC Fair Lending Handbook 2020"
const TableSourceNonEmpty: string := "29 CFR Part 1607 Uniform Guidelines on Employee Selection Procedures (Federal Register 43 FR 38290 1978-08-25); CFPB HMDA Examination Procedures; OCC Fair Lending Handbook Oct 2020"

// ---- integer arithmetic and JavaScript rounding ----

function MaxI(a: int, b: int): int {
  if a > b then a else b
}

function MinI(a: int, b: int): int {
  if a < b then a else b
}

function AbsI(x: int): int {
  if x < 0 then -x else x
}

// Mathematical floor(a / b) for b > 0 (Dafny / truncates toward zero).
function FloorDiv(a: int, b: int): int {
  if b <= 0 then 0
  else if a >= 0 then a / b
  else -((-a + b - 1) / b)
}

// JavaScript Math.round(n / d) for d > 0: floor(n/d + 1/2).
function RoundHalfUpDiv(n: int, d: int): int {
  if d <= 0 then 0 else FloorDiv(2 * n + d, 2 * d)
}

// floor(sqrt(n)) via Newton iteration.
function {:fuel 1} IsqrtRec(n: int, x: int): int
  requires n >= 0
  requires x >= 0
  decreases if x > 0 then x else 0
{
  if x <= 0 then 0
  else
    var y := (x + n / x) / 2;
    if y >= x then x else IsqrtRec(n, y)
}

function Isqrt(n: int): int {
  if n <= 0 then 0 else IsqrtRec(n, n)
}

// Math.round(sign * sqrt(S/D) * 1e6) with the JavaScript tie rule (positive ties up,
// negative ties toward positive infinity). sign is +1 or -1; S >= 0; D > 0.
function SignedSqrtRatio6(sign: int, S: int, D: int): int {
  if S <= 0 || D <= 0 || (sign != 1 && sign != -1) then 0
  else
    var q := (S * 1000000000000) / D;
    var m := Isqrt(q);
    var lhs := 4 * S * 1000000000000;
    var threshold := D * (2 * m + 1) * (2 * m + 1);
    if sign > 0 then
      if lhs >= threshold then m + 1 else m
    else
      if lhs > threshold then -(m + 1) else -m
}

// ---- JavaScript String.prototype.trim ----

function IsJsWhitespace(c: char): bool {
  c == '\U{0009}' || c == '\U{000A}' || c == '\U{000B}' || c == '\U{000C}' || c == '\U{000D}' ||
  c == ' ' || c == '\U{00A0}' || c == '\U{1680}' ||
  c == '\U{2000}' || c == '\U{2001}' || c == '\U{2002}' || c == '\U{2003}' ||
  c == '\U{2004}' || c == '\U{2005}' || c == '\U{2006}' || c == '\U{2007}' ||
  c == '\U{2008}' || c == '\U{2009}' || c == '\U{200A}' ||
  c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' ||
  c == '\U{3000}' || c == '\U{FEFF}'
}

function {:fuel 12} TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsJsWhitespace(s[0]) then TrimLeft(s[1..]) else s
}

function {:fuel 12} TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsJsWhitespace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function TrimJs(s: string): string {
  TrimLeft(TrimRight(s))
}

// ---- JavaScript Number(value) for the JSON value tags ----

function IsDigit(c: char): bool {
  '0' <= c && c <= '9'
}

function DigitVal(c: char): int {
  if c == '0' then 0 else if c == '1' then 1 else if c == '2' then 2 else if c == '3' then 3
  else if c == '4' then 4 else if c == '5' then 5 else if c == '6' then 6 else if c == '7' then 7
  else if c == '8' then 8 else 9
}

function IsHexDigit(c: char): bool {
  IsDigit(c) || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}

function HexVal(c: char): int {
  if IsDigit(c) then DigitVal(c)
  else if c == 'a' || c == 'A' then 10
  else if c == 'b' || c == 'B' then 11
  else if c == 'c' || c == 'C' then 12
  else if c == 'd' || c == 'D' then 13
  else if c == 'e' || c == 'E' then 14
  else 15
}

function {:fuel 8} Pow10(k: nat): int
  decreases k
{
  if k == 0 then 1 else 10 * Pow10(k - 1)
}

// The smallest magnitude that rounds to Infinity in IEEE-754 binary64: 2^1024 - 2^970.
const MaxDoubleMid: int := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792

function {:fuel 8} AllDigits(t: string, i: int, j: int): bool
  requires 0 <= i <= j <= |t|
  decreases j - i
{
  if i >= j then true else IsDigit(t[i]) && AllDigits(t, i + 1, j)
}

function {:fuel 8} AllHex(t: string, i: int, j: int): bool
  requires 0 <= i <= j <= |t|
  decreases j - i
{
  if i >= j then true else IsHexDigit(t[i]) && AllHex(t, i + 1, j)
}

function {:fuel 8} AllBin(t: string, i: int, j: int): bool
  requires 0 <= i <= j <= |t|
  decreases j - i
{
  if i >= j then true else (t[i] == '0' || t[i] == '1') && AllBin(t, i + 1, j)
}

function {:fuel 8} AllOct(t: string, i: int, j: int): bool
  requires 0 <= i <= j <= |t|
  decreases j - i
{
  if i >= j then true else ('0' <= t[i] && t[i] <= '7') && AllOct(t, i + 1, j)
}

function {:fuel 8} DigitsAcc(t: string, i: int, j: int, acc: int): int
  requires 0 <= i <= j <= |t|
  decreases j - i
{
  if i >= j then acc else DigitsAcc(t, i + 1, j, acc * 10 + DigitVal(t[i]))
}

function {:fuel 8} BaseAcc(t: string, i: int, j: int, acc: int, b: int): int
  requires 0 <= i <= j <= |t|
  decreases j - i
{
  if i >= j then acc
  else
    var d := if b == 16 then HexVal(t[i]) else if b == 2 then (if t[i] == '1' then 1 else 0) else DigitVal(t[i]);
    BaseAcc(t, i + 1, j, acc * b + d, b)
}

function {:fuel 8} FindChar(t: string, i: nat, c: char): (r: int)
  ensures r == -1 || (i <= r < |t|)
  decreases |t| - i
{
  if i >= |t| then -1 else if t[i] == c then i else FindChar(t, i + 1, c)
}

function {:fuel 8} FindExp(t: string, i: nat): (r: int)
  ensures r == -1 || (i <= r < |t|)
  decreases |t| - i
{
  if i >= |t| then -1 else if t[i] == 'e' || t[i] == 'E' then i else FindExp(t, i + 1)
}

function {:fuel 8} ExpAcc(t: string, i: nat, acc: int): int
  decreases |t| - i
{
  if i >= |t| then acc else ExpAcc(t, i + 1, if acc > 100000 then acc else acc * 10 + DigitVal(t[i]))
}

function {:fuel 8} NumDigits(m: int): int
  requires m > 0
  decreases m
{
  if m < 10 then 1 else 1 + NumDigits(m / 10)
}

function ExpStart(t: string, ep: int): int
  requires ep >= 0
{
  if ep + 1 < |t| && (t[ep + 1] == '+' || t[ep + 1] == '-') then ep + 2 else ep + 1
}

function ExpOk(t: string, ep: int): bool {
  if ep < 0 then true
  else
    var j := ExpStart(t, ep);
    j < |t| && AllDigits(t, j, |t|)
}

function ExpSigned(t: string, ep: int): int {
  if ep < 0 then 0
  else
    var j := ExpStart(t, ep);
    var v := ExpAcc(t, j, 0);
    if ep + 1 < |t| && t[ep + 1] == '-' then -v else v
}

function SignedInf(sign: int): NumIn {
  if sign < 0 then NNegInf else NPosInf
}

// The exact value of a finite decimal mantissa times ten to the power minus fracLen.
function DecValue(sign: int, m: int, fracLen: int, e: int): NumIn {
  if m <= 0 then NFin(0, 1)
  else if e - fracLen > 400 then SignedInf(sign)
  else if fracLen - e > 400 && m < Pow10(400) then NFin(0, 1)
  else
    var net := e - fracLen;
    var dz := NumDigits(m);
    if net >= 0 then
      if dz + net > 309 then SignedInf(sign)
      else
        var num := m * Pow10(net);
        if num >= MaxDoubleMid then SignedInf(sign) else NFin(sign * num, 1)
    else
      var k := -net;
      if dz + 2 <= k then NFin(0, 1)
      else NFin(sign * m, Pow10(k))
}

function ParseDecimal(t: string): NumIn {
  var s0 := if |t| > 0 && (t[0] == '+' || t[0] == '-') then 1 else 0;
  var sign := if |t| > 0 && t[0] == '-' then -1 else 1;
  var dot := FindChar(t, s0, '.');
  var ep := FindExp(t, s0);
  var intEnd := if dot >= 0 then dot else if ep >= 0 then ep else |t|;
  var fracStart := if dot >= 0 then dot + 1 else (if ep >= 0 then ep else |t|);
  var fracEnd := if ep >= 0 then ep else |t|;
  assert 0 <= s0 <= |t|;
  assert 0 <= intEnd <= |t| && 0 <= fracStart <= |t| && 0 <= fracEnd <= |t|;
  assert s0 <= intEnd && s0 <= fracStart;
  if !(s0 <= intEnd && fracStart <= fracEnd) then NNaN
  else if !AllDigits(t, s0, intEnd) || !AllDigits(t, fracStart, fracEnd) then NNaN
  else if intEnd == s0 && fracEnd == fracStart then NNaN
  else if !ExpOk(t, ep) then NNaN
  else
    var fracLen := fracEnd - fracStart;
    var intVal := DigitsAcc(t, s0, intEnd, 0);
    var fracVal := DigitsAcc(t, fracStart, fracEnd, 0);
    var m := intVal * Pow10(fracLen) + fracVal;
    DecValue(sign, m, fracLen, ExpSigned(t, ep))
}

function BaseOut(sign: int, v: int): NumIn {
  if v >= MaxDoubleMid then SignedInf(sign) else NFin(sign * v, 1)
}

// JavaScript Number(s) for a string s.
function ParseNum(t: string): NumIn {
  if |t| == 0 then NFin(0, 1)
  else if t == "Infinity" || t == "+Infinity" then NPosInf
  else if t == "-Infinity" then NNegInf
  else if |t| >= 3 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    if AllHex(t, 2, |t|) then (if |t| - 2 > 260 then NPosInf else BaseOut(1, BaseAcc(t, 2, |t|, 0, 16))) else NNaN
  else if |t| >= 3 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    if AllBin(t, 2, |t|) then (if |t| - 2 > 1030 then NPosInf else BaseOut(1, BaseAcc(t, 2, |t|, 0, 2))) else NNaN
  else if |t| >= 3 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    if AllOct(t, 2, |t|) then (if |t| - 2 > 345 then NPosInf else BaseOut(1, BaseAcc(t, 2, |t|, 0, 8))) else NNaN
  else ParseDecimal(t)
}

function DigitCharOf(d: int): char {
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2' else if d == 3 then '3'
  else if d == 4 then '4' else if d == 5 then '5' else if d == 6 then '6' else if d == 7 then '7'
  else if d == 8 then '8' else '9'
}

function NatStr(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitCharOf(n)] else NatStr(n / 10) + [DigitCharOf(n % 10)]
}

function Zeros(k: nat): string
  ensures |Zeros(k)| == k
  decreases k
{
  if k == 0 then "" else "0" + Zeros(k - 1)
}

function PadZeros(s: string, w: int): string
  ensures |PadZeros(s, w)| >= w
{
  if |s| >= w then s else Zeros(w - |s|) + s
}

function Log10Pow(d: int): (r: int)
  requires d >= 1
  ensures r >= 0
  decreases d
{
  if d <= 1 then 0 else if d % 10 == 0 then 1 + Log10Pow(d / 10) else 0
}

function DecStr(n: int, d: int): string
  requires d >= 1
{
  var k := Log10Pow(d);
  var neg := n < 0;
  var a := if n < 0 then -n else n;
  var s := PadZeros(NatStr(a), k + 1);
  assert |s| >= k + 1;
  var body := s[..|s| - k] + "." + s[|s| - k..];
  if neg then "-" + body else body
}

// String(number) for a number tag.
function NumStr(nm: NumIn): string {
  match nm
  case NNaN => "NaN"
  case NPosInf => "Infinity"
  case NNegInf => "-Infinity"
  case NFin(n, d) =>
    if d <= 0 then "NaN"
    else if d == 1 then (if n < 0 then "-" + NatStr(-n) else NatStr(n))
    else DecStr(n, d)
}

function ArrStrFrom(a: seq<J>, i: nat, fuel: nat): string
  decreases fuel, |a| - i
{
  if i >= |a| then ""
  else ElemStr(a[i], fuel) + (if i + 1 < |a| then "," else "") + ArrStrFrom(a, i + 1, fuel)
}

function ElemStr(v: J, fuel: nat): string
  decreases fuel, 0
{
  match v
  case JMiss => ""
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JStr(s) => s
  case JNum(nm) => NumStr(nm)
  case JArr(a) => if fuel == 0 then "" else ArrStrFrom(a, 0, fuel - 1)
  case JObj => "[object Object]"
  case JBig(s) => s
  case JOther => ""
}

function ToNum(v: J): NumIn {
  match v
  case JMiss => NNaN
  case JNull => NFin(0, 1)
  case JBool(b) => if b then NFin(1, 1) else NFin(0, 1)
  case JNum(nm) => nm
  case JStr(s) => ParseNum(TrimJs(s))
  case JArr(a) => ParseNum(ArrStrFrom(a, 0, 8))
  case JObj => NNaN
  case JBig(s) => ParseNum(s)
  case JOther => NNaN
}

// JavaScript truthiness of a JSON value.
function Truthy(v: J): bool {
  match v
  case JMiss => false
  case JNull => false
  case JBool(b) => b
  case JNum(nm) => (match nm case NNaN => false case NFin(n, d) => n != 0 case NPosInf => true case NNegInf => true)
  case JStr(s) => s != ""
  case JArr(_) => true
  case JObj => true
  case JBig(s) => s != "0"
  case JOther => true
}

// Kernel: safeStr(pp.group_a_label || 'protected_class').
function LabelOf(v: J, def: string): string {
  if !Truthy(v) then def
  else if v.JStr? then TrimJs(v.s)
  else ""
}

// ---- effective inputs ----

// Kernel: Math.max(0, Math.round(safeNum(v, 0))).
function CountOf(v: J): int {
  match ToNum(v)
  case NFin(n, d) => if d > 0 then MaxI(0, RoundHalfUpDiv(n, d)) else 0
  case _ => 0
}

function ATotalOf(i: TwinInput): int {
  CountOf(i.aTotal)
}

function BTotalOf(i: TwinInput): int {
  CountOf(i.bTotal)
}

function AApprovalsIn(i: TwinInput): int {
  CountOf(i.aApp)
}

function BApprovalsIn(i: TwinInput): int {
  CountOf(i.bApp)
}

// Kernel clamps approvals to totals after the empty-input guard.
function AAppOf(i: TwinInput): int {
  MinI(AApprovalsIn(i), ATotalOf(i))
}

function BAppOf(i: TwinInput): int {
  MinI(BApprovalsIn(i), BTotalOf(i))
}

function IsEmpty(i: TwinInput): bool {
  ATotalOf(i) == 0 && BTotalOf(i) == 0
}

function NTotalOf(i: TwinInput): int {
  ATotalOf(i) + BTotalOf(i)
}

function HasRateB(i: TwinInput): bool {
  BTotalOf(i) > 0 && BAppOf(i) > 0
}

function RateAPos(i: TwinInput): bool {
  ATotalOf(i) > 0 && AAppOf(i) > 0
}

// ---- published metrics ----

function RateA4Of(i: TwinInput): int {
  if ATotalOf(i) <= 0 then 0
  else RoundHalfUpDiv(AAppOf(i) * Scale4, ATotalOf(i))
}

function RateB4Of(i: TwinInput): int {
  if BTotalOf(i) <= 0 then 0
  else RoundHalfUpDiv(BAppOf(i) * Scale4, BTotalOf(i))
}

// adverse_impact_ratio after kernel r6, scaled by 1e6.
function Air6Of(i: TwinInput): int {
  if IsEmpty(i) then 0
  else if HasRateB(i) then
    if ATotalOf(i) <= 0 then 0
    else RoundHalfUpDiv(AAppOf(i) * BTotalOf(i) * Scale6, ATotalOf(i) * BAppOf(i))
  else if RateAPos(i) then InfiniteProxy6
  else 0
}

function Air4Of(i: TwinInput): int {
  RoundHalfUpDiv(Air6Of(i), 100)
}

function FourFifthsResultOf(i: TwinInput): string {
  if IsEmpty(i) then "INSUFFICIENT_DATA"
  else if HasRateB(i) then
    if Air6Of(i) < FourFifthsThreshold6 then "ADVERSE_IMPACT_FLAGGED" else "PASS"
  else if RateAPos(i) then "PASS"
  else "BOTH_RATES_ZERO"
}

function FourFifthsFlagOf(i: TwinInput): bool {
  FourFifthsResultOf(i) == "ADVERSE_IMPACT_FLAGGED"
}

// two_proportion_z after kernel r6, scaled by 1e6:
// z = sign(diff) * sqrt(N * diff^2 / (aT*bT*sum*(N-sum))).
function Z6Of(i: TwinInput): int {
  var aT := ATotalOf(i);
  var bT := BTotalOf(i);
  var a := AAppOf(i);
  var b := BAppOf(i);
  if aT <= 0 || bT <= 0 then 0
  else
    var n := aT + bT;
    var sum := a + b;
    if sum <= 0 || sum >= n then 0
    else
      var diff := a * bT - b * aT;
      if diff == 0 then 0
      else
        var S := n * diff * diff;
        var D := aT * bT * sum * (n - sum);
        SignedSqrtRatio6(if diff > 0 then 1 else -1, S, D)
}

function TwoPropZ4Of(i: TwinInput): int {
  RoundHalfUpDiv(Z6Of(i), 100)
}

function ZCriticalOneTailOf(i: TwinInput): bool {
  AbsI(Z6Of(i)) > ZOneTailThreshold6
}

function ZCriticalTwoTailOf(i: TwinInput): bool {
  AbsI(Z6Of(i)) > ZTwoTailThreshold6
}

function PooledP6Of(i: TwinInput): int {
  if IsEmpty(i) then 0
  else RoundHalfUpDiv((AAppOf(i) + BAppOf(i)) * Scale6, NTotalOf(i))
}

function PooledFieldOf(i: TwinInput): MaybeInt {
  if IsEmpty(i) then NoInt else SomeInt(PooledP6Of(i))
}

// standardized_mean_difference after kernel r6, scaled by 1e6.
function Smd6Of(i: TwinInput): int {
  var aT := ATotalOf(i);
  var bT := BTotalOf(i);
  var a := AAppOf(i);
  var b := BAppOf(i);
  if aT > 0 && bT > 0 then
    var diff := a * bT - b * aT;
    var vnum := a * (aT - a) * bT * bT * bT + b * (bT - b) * aT * aT * aT;
    if diff == 0 || vnum <= 0 then 0
    else SignedSqrtRatio6(if diff > 0 then 1 else -1, diff * diff * aT * bT, vnum)
  else if aT <= 0 then
    if bT > 0 && b > 0 && bT - b > 0 then
      SignedSqrtRatio6(-1, b * bT, bT - b)
    else 0
  else
    if a > 0 && aT - a > 0 then
      SignedSqrtRatio6(1, a * aT, aT - a)
    else 0
}

function Smd4Of(i: TwinInput): int {
  RoundHalfUpDiv(Smd6Of(i), 100)
}

// odds_ratio after kernel r6, scaled by 1e6.
function OddsRatio6Of(i: TwinInput): int {
  var aT := ATotalOf(i);
  var bT := BTotalOf(i);
  var a := AAppOf(i);
  var b := BAppOf(i);
  var aDenial := aT - a;
  var bDenial := bT - b;
  if IsEmpty(i) then 0
  else if a > 0 && aDenial > 0 && b > 0 && bDenial > 0 then
    RoundHalfUpDiv(a * bDenial * Scale6, aDenial * b)
  else 0
}

function OddsRatio4Of(i: TwinInput): int {
  RoundHalfUpDiv(OddsRatio6Of(i), 100)
}

// ---- output field value functions ----

function GroupAOf(i: TwinInput): GroupPayload {
  GroupPayload(LabelOf(i.aLabel, "protected_class"), AAppOf(i), ATotalOf(i), RateA4Of(i))
}

function GroupBOf(i: TwinInput): GroupPayload {
  GroupPayload(LabelOf(i.bLabel, "control_group"), BAppOf(i), BTotalOf(i), RateB4Of(i))
}

function RegulatoryBasisOf(i: TwinInput): string {
  if IsEmpty(i) then RegBasisEmpty else RegBasisNonEmpty
}

function TableSourceOf(i: TwinInput): string {
  if IsEmpty(i) then TableSourceEmpty else TableSourceNonEmpty
}

function ZeroPiiFieldOf(i: TwinInput): MaybeStr {
  if IsEmpty(i) then NoStr else SomeStr(ZeroPiiConfirmation)
}

function Compute(i: TwinInput): TwinPayload {
  TwinPayload(
    groupA := GroupAOf(i),
    groupB := GroupBOf(i),
    adverseImpactRatio4 := Air4Of(i),
    fourFifthsThreshold4 := FourFifthsThreshold4,
    fourFifthsFlag := FourFifthsFlagOf(i),
    fourFifthsResult := FourFifthsResultOf(i),
    twoProportionZ4 := TwoPropZ4Of(i),
    zCriticalFlagOneTail05 := ZCriticalOneTailOf(i),
    zCriticalFlagTwoTail05 := ZCriticalTwoTailOf(i),
    pooledProportion6 := PooledFieldOf(i),
    oddsRatio4 := OddsRatio4Of(i),
    standardizedMeanDifference4 := Smd4Of(i),
    nTotal := NTotalOf(i),
    zeroPiiConfirmation := ZeroPiiFieldOf(i),
    regulatoryBasis := RegulatoryBasisOf(i),
    tableVersion := TableVersion,
    tableSource := TableSourceOf(i),
    piiNote := PiiNote
  )
}

// ---- Specification side: the rules restated independently of the model ----

// JavaScript Math.round(n / d) for d > 0.
function SRound(n: int, d: int): int {
  if d <= 0 then 0 else FloorDiv(2 * n + d, 2 * d)
}

// The declared count of a field: Math.max(0, Math.round(Number(v))) when Number(v) is finite.
opaque function SCount(v: J): int {
  match ToNum(v)
  case NFin(n, d) => if d > 0 then MaxI(0, SRound(n, d)) else 0
  case _ => 0
}

// Approvals clamped to the group total.
opaque function SApp(app: J, tot: J): int {
  MinI(SCount(app), SCount(tot))
}

opaque predicate SEmpty(i: TwinInput) {
  SCount(i.aTotal) == 0 && SCount(i.bTotal) == 0
}

// ---- TwinCompute: one restated property per output field ----

method TwinCompute(i: TwinInput) returns (o: TwinPayload)
  ensures o.groupA.labelText == (if !Truthy(i.aLabel) then "protected_class" else if i.aLabel.JStr? then TrimJs(i.aLabel.s) else "")
  ensures o.groupA.approvals == SApp(i.aApp, i.aTotal)
  ensures o.groupA.total == SCount(i.aTotal)
  ensures o.groupA.approvalRate4 == (if SCount(i.aTotal) <= 0 then 0 else SRound(SApp(i.aApp, i.aTotal) * 10000, SCount(i.aTotal)))
  ensures o.groupB.labelText == (if !Truthy(i.bLabel) then "control_group" else if i.bLabel.JStr? then TrimJs(i.bLabel.s) else "")
  ensures o.groupB.approvals == SApp(i.bApp, i.bTotal)
  ensures o.groupB.total == SCount(i.bTotal)
  ensures o.groupB.approvalRate4 == (if SCount(i.bTotal) <= 0 then 0 else SRound(SApp(i.bApp, i.bTotal) * 10000, SCount(i.bTotal)))
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.adverseImpactRatio4 == (if SEmpty(i) then 0 else if bT > 0 && b > 0 then (if aT <= 0 then 0 else SRound(SRound(a * bT * 1000000, aT * b), 100)) else if aT > 0 && a > 0 then SRound(999000000, 100) else 0)
  ensures o.fourFifthsThreshold4 == 8000
  ensures o.fourFifthsFlag == (o.fourFifthsResult == "ADVERSE_IMPACT_FLAGGED")
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.fourFifthsResult == (if SEmpty(i) then "INSUFFICIENT_DATA" else if bT > 0 && b > 0 then (if (if aT <= 0 then 0 else SRound(a * bT * 1000000, aT * b)) < 800000 then "ADVERSE_IMPACT_FLAGGED" else "PASS") else if aT > 0 && a > 0 then "PASS" else "BOTH_RATES_ZERO")
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var n := aT + bT; var sum := a + b; var diff := a * bT - b * aT; o.twoProportionZ4 == SRound((if aT <= 0 || bT <= 0 then 0 else if sum <= 0 || sum >= n then 0 else if diff == 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, n * diff * diff, aT * bT * sum * (n - sum))), 100)
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var n := aT + bT; var sum := a + b; var diff := a * bT - b * aT; o.zCriticalFlagOneTail05 == (AbsI((if aT <= 0 || bT <= 0 then 0 else if sum <= 0 || sum >= n then 0 else if diff == 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, n * diff * diff, aT * bT * sum * (n - sum)))) > 1645000)
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var n := aT + bT; var sum := a + b; var diff := a * bT - b * aT; o.zCriticalFlagTwoTail05 == (AbsI((if aT <= 0 || bT <= 0 then 0 else if sum <= 0 || sum >= n then 0 else if diff == 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, n * diff * diff, aT * bT * sum * (n - sum)))) > 1960000)
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.pooledProportion6 == (if SEmpty(i) then NoInt else SomeInt(SRound((a + b) * 1000000, aT + bT)))
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.oddsRatio4 == (if SEmpty(i) then 0 else if a > 0 && aT - a > 0 && b > 0 && bT - b > 0 then SRound(SRound(a * (bT - b) * 1000000, (aT - a) * b), 100) else 0)
  ensures var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var diff := a * bT - b * aT; var vnum := a * (aT - a) * bT * bT * bT + b * (bT - b) * aT * aT * aT; o.standardizedMeanDifference4 == SRound((if aT > 0 && bT > 0 then (if diff == 0 || vnum <= 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, diff * diff * aT * bT, vnum)) else if aT <= 0 then (if bT > 0 && b > 0 && bT - b > 0 then SignedSqrtRatio6(-1, b * bT, bT - b) else 0) else (if a > 0 && aT - a > 0 then SignedSqrtRatio6(1, a * aT, aT - a) else 0)), 100)
  ensures o.nTotal == SCount(i.aTotal) + SCount(i.bTotal)
  ensures o.zeroPiiConfirmation == (if SEmpty(i) then NoStr else SomeStr("Inputs are aggregate count data only. No individual applicant records processed."))
  ensures o.regulatoryBasis == (if SEmpty(i) then RegBasisEmpty else RegBasisNonEmpty)
  ensures o.tableVersion == TableVersion
  ensures o.tableSource == (if SEmpty(i) then TableSourceEmpty else TableSourceNonEmpty)
  ensures o.piiNote == PiiNote
{
  o := Compute(i);
  CountEq(i.aTotal); CountEq(i.bTotal); CountEq(i.aApp); CountEq(i.bApp);
  AppEq(i.aApp, i.aTotal); AppEq(i.bApp, i.bTotal);
  EmptyEq(i);
}

method TwinComputeFull(i: TwinInput) returns (o: TwinPayload)
{
  o := TwinCompute(i);
}

method AssertSpec(i: TwinInput)
{
  hide *;
  var o := TwinCompute(i);
  assert o.groupA.labelText == (if !Truthy(i.aLabel) then "protected_class" else if i.aLabel.JStr? then TrimJs(i.aLabel.s) else "");
  assert o.groupA.approvals == SApp(i.aApp, i.aTotal);
  assert o.groupA.total == SCount(i.aTotal);
  assert o.groupA.approvalRate4 == (if SCount(i.aTotal) <= 0 then 0 else SRound(SApp(i.aApp, i.aTotal) * 10000, SCount(i.aTotal)));
  assert o.groupB.labelText == (if !Truthy(i.bLabel) then "control_group" else if i.bLabel.JStr? then TrimJs(i.bLabel.s) else "");
  assert o.groupB.approvals == SApp(i.bApp, i.bTotal);
  assert o.groupB.total == SCount(i.bTotal);
  assert o.groupB.approvalRate4 == (if SCount(i.bTotal) <= 0 then 0 else SRound(SApp(i.bApp, i.bTotal) * 10000, SCount(i.bTotal)));
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.adverseImpactRatio4 == (if SEmpty(i) then 0 else if bT > 0 && b > 0 then (if aT <= 0 then 0 else SRound(SRound(a * bT * 1000000, aT * b), 100)) else if aT > 0 && a > 0 then SRound(999000000, 100) else 0);
  assert o.fourFifthsThreshold4 == 8000;
  assert o.fourFifthsFlag == (o.fourFifthsResult == "ADVERSE_IMPACT_FLAGGED");
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.fourFifthsResult == (if SEmpty(i) then "INSUFFICIENT_DATA" else if bT > 0 && b > 0 then (if (if aT <= 0 then 0 else SRound(a * bT * 1000000, aT * b)) < 800000 then "ADVERSE_IMPACT_FLAGGED" else "PASS") else if aT > 0 && a > 0 then "PASS" else "BOTH_RATES_ZERO");
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var n := aT + bT; var sum := a + b; var diff := a * bT - b * aT; o.twoProportionZ4 == SRound((if aT <= 0 || bT <= 0 then 0 else if sum <= 0 || sum >= n then 0 else if diff == 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, n * diff * diff, aT * bT * sum * (n - sum))), 100);
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var n := aT + bT; var sum := a + b; var diff := a * bT - b * aT; o.zCriticalFlagOneTail05 == (AbsI((if aT <= 0 || bT <= 0 then 0 else if sum <= 0 || sum >= n then 0 else if diff == 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, n * diff * diff, aT * bT * sum * (n - sum)))) > 1645000);
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var n := aT + bT; var sum := a + b; var diff := a * bT - b * aT; o.zCriticalFlagTwoTail05 == (AbsI((if aT <= 0 || bT <= 0 then 0 else if sum <= 0 || sum >= n then 0 else if diff == 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, n * diff * diff, aT * bT * sum * (n - sum)))) > 1960000);
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.pooledProportion6 == (if SEmpty(i) then NoInt else SomeInt(SRound((a + b) * 1000000, aT + bT)));
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); o.oddsRatio4 == (if SEmpty(i) then 0 else if a > 0 && aT - a > 0 && b > 0 && bT - b > 0 then SRound(SRound(a * (bT - b) * 1000000, (aT - a) * b), 100) else 0);
  assert var aT := SCount(i.aTotal); var bT := SCount(i.bTotal); var a := SApp(i.aApp, i.aTotal); var b := SApp(i.bApp, i.bTotal); var diff := a * bT - b * aT; var vnum := a * (aT - a) * bT * bT * bT + b * (bT - b) * aT * aT * aT; o.standardizedMeanDifference4 == SRound((if aT > 0 && bT > 0 then (if diff == 0 || vnum <= 0 then 0 else SignedSqrtRatio6(if diff > 0 then 1 else -1, diff * diff * aT * bT, vnum)) else if aT <= 0 then (if bT > 0 && b > 0 && bT - b > 0 then SignedSqrtRatio6(-1, b * bT, bT - b) else 0) else (if a > 0 && aT - a > 0 then SignedSqrtRatio6(1, a * aT, aT - a) else 0)), 100);
  assert o.nTotal == SCount(i.aTotal) + SCount(i.bTotal);
  assert o.zeroPiiConfirmation == (if SEmpty(i) then NoStr else SomeStr("Inputs are aggregate count data only. No individual applicant records processed."));
  assert o.regulatoryBasis == (if SEmpty(i) then RegBasisEmpty else RegBasisNonEmpty);
  assert o.tableVersion == TableVersion;
  assert o.tableSource == (if SEmpty(i) then TableSourceEmpty else TableSourceNonEmpty);
  assert o.piiNote == PiiNote;
}

// ---- lemmas: the specification's words agree with the model's helpers ----

lemma RoundEq(n: int, d: int)
  ensures SRound(n, d) == RoundHalfUpDiv(n, d)
{
  reveal SRound();
}

lemma CountEq(v: J)
  ensures SCount(v) == CountOf(v)
{
  reveal SCount();
  match ToNum(v) {
    case NFin(n, d) => RoundEq(n, d);
    case _ =>
  }
}

lemma AppEq(app: J, tot: J)
  ensures SApp(app, tot) == MinI(CountOf(app), CountOf(tot))
{
  reveal SApp();
  CountEq(app); CountEq(tot);
}

lemma EmptyEq(i: TwinInput)
  ensures SEmpty(i) == IsEmpty(i)
{
  reveal SEmpty();
  CountEq(i.aTotal); CountEq(i.bTotal);
}

// ---- concrete fixtures and square-root witness proofs ----

function JInt(x: int): J { JNum(NFin(x, 1)) }

function FixtureAirBelow(): TwinInput {
  TwinInput(JMiss, JMiss, JInt(70), JInt(100), JInt(90), JInt(100))
}

function FixtureAirPass(): TwinInput {
  TwinInput(JMiss, JMiss, JInt(80), JInt(100), JInt(90), JInt(100))
}

function FixtureEmpty(): TwinInput {
  TwinInput(JMiss, JMiss, JMiss, JMiss, JMiss, JMiss)
}

function FixtureBoundary(): TwinInput {
  TwinInput(JMiss, JMiss, JInt(40), JInt(100), JInt(50), JInt(100))
}

function FixtureZeroControlRate(): TwinInput {
  TwinInput(JMiss, JMiss, JInt(50), JInt(100), JInt(0), JInt(100))
}

function FixtureBothRatesZero(): TwinInput {
  TwinInput(JMiss, JMiss, JInt(0), JInt(100), JInt(0), JInt(100))
}

function FixtureTrimClamp(): TwinInput {
  TwinInput(JStr("  Protected  "), JInt(5), JInt(150), JInt(100), JInt(100), JMiss)
}

lemma IsqrtProof12500000000000_A()
  ensures IsqrtRec(12500000000000, 12500000000000) == IsqrtRec(12500000000000, 24414062669)
{
  var n := 12500000000000;
  assert IsqrtRec(n, 12500000000000) == IsqrtRec(n, 6250000000000);
  assert IsqrtRec(n, 6250000000000) == IsqrtRec(n, 3125000000001);
  assert IsqrtRec(n, 3125000000001) == IsqrtRec(n, 1562500000002);
  assert IsqrtRec(n, 1562500000002) == IsqrtRec(n, 781250000004);
  assert IsqrtRec(n, 781250000004) == IsqrtRec(n, 390625000009);
  assert IsqrtRec(n, 390625000009) == IsqrtRec(n, 195312500020);
  assert IsqrtRec(n, 195312500020) == IsqrtRec(n, 97656250041);
  assert IsqrtRec(n, 97656250041) == IsqrtRec(n, 48828125084);
  assert IsqrtRec(n, 48828125084) == IsqrtRec(n, 24414062669);
}

lemma IsqrtProof12500000000000_B()
  ensures IsqrtRec(12500000000000, 24414062669) == IsqrtRec(12500000000000, 47771064)
{
  var n := 12500000000000;
  assert IsqrtRec(n, 24414062669) == IsqrtRec(n, 12207031590);
  assert IsqrtRec(n, 12207031590) == IsqrtRec(n, 6103516306);
  assert IsqrtRec(n, 6103516306) == IsqrtRec(n, 3051759176);
  assert IsqrtRec(n, 3051759176) == IsqrtRec(n, 1525881635);
  assert IsqrtRec(n, 1525881635) == IsqrtRec(n, 762944913);
  assert IsqrtRec(n, 762944913) == IsqrtRec(n, 381480648);
  assert IsqrtRec(n, 381480648) == IsqrtRec(n, 190756707);
  assert IsqrtRec(n, 190756707) == IsqrtRec(n, 95411117);
  assert IsqrtRec(n, 95411117) == IsqrtRec(n, 47771064);
}

lemma IsqrtProof12500000000000_C()
  ensures IsqrtRec(12500000000000, 47771064) == IsqrtRec(12500000000000, 3535533)
{
  var n := 12500000000000;
  assert IsqrtRec(n, 47771064) == IsqrtRec(n, 24016364);
  assert IsqrtRec(n, 24016364) == IsqrtRec(n, 12268421);
  assert IsqrtRec(n, 12268421) == IsqrtRec(n, 6643648);
  assert IsqrtRec(n, 6643648) == IsqrtRec(n, 4262572);
  assert IsqrtRec(n, 4262572) == IsqrtRec(n, 3597536);
  assert IsqrtRec(n, 3597536) == IsqrtRec(n, 3536068);
  assert IsqrtRec(n, 3536068) == IsqrtRec(n, 3535533);
  assert IsqrtRec(n, 3535533) == 3535533;
}

lemma IsqrtProof12500000000000()
  ensures Isqrt(12500000000000) == 3535533
{
  IsqrtProof12500000000000_A(); IsqrtProof12500000000000_B(); IsqrtProof12500000000000_C();
}

lemma IsqrtProof13333333333333_A()
  ensures IsqrtRec(13333333333333, 13333333333333) == IsqrtRec(13333333333333, 26041666836)
{
  var n := 13333333333333;
  assert IsqrtRec(n, 13333333333333) == IsqrtRec(n, 6666666666667);
  assert IsqrtRec(n, 6666666666667) == IsqrtRec(n, 3333333333334);
  assert IsqrtRec(n, 3333333333334) == IsqrtRec(n, 1666666666668);
  assert IsqrtRec(n, 1666666666668) == IsqrtRec(n, 833333333337);
  assert IsqrtRec(n, 833333333337) == IsqrtRec(n, 416666666676);
  assert IsqrtRec(n, 416666666676) == IsqrtRec(n, 208333333353);
  assert IsqrtRec(n, 208333333353) == IsqrtRec(n, 104166666708);
  assert IsqrtRec(n, 104166666708) == IsqrtRec(n, 52083333417);
  assert IsqrtRec(n, 52083333417) == IsqrtRec(n, 26041666836);
}

lemma IsqrtProof13333333333333_B()
  ensures IsqrtRec(13333333333333, 26041666836) == IsqrtRec(13333333333333, 50949980)
{
  var n := 13333333333333;
  assert IsqrtRec(n, 26041666836) == IsqrtRec(n, 13020833673);
  assert IsqrtRec(n, 13020833673) == IsqrtRec(n, 6510417348);
  assert IsqrtRec(n, 6510417348) == IsqrtRec(n, 3255209697);
  assert IsqrtRec(n, 3255209697) == IsqrtRec(n, 1627606896);
  assert IsqrtRec(n, 1627606896) == IsqrtRec(n, 813807543);
  assert IsqrtRec(n, 813807543) == IsqrtRec(n, 406911963);
  assert IsqrtRec(n, 406911963) == IsqrtRec(n, 203472365);
  assert IsqrtRec(n, 203472365) == IsqrtRec(n, 101768946);
  assert IsqrtRec(n, 101768946) == IsqrtRec(n, 50949980);
}

lemma IsqrtProof13333333333333_C()
  ensures IsqrtRec(13333333333333, 50949980) == IsqrtRec(13333333333333, 3651483)
{
  var n := 13333333333333;
  assert IsqrtRec(n, 50949980) == IsqrtRec(n, 25605837);
  assert IsqrtRec(n, 25605837) == IsqrtRec(n, 13063275);
  assert IsqrtRec(n, 13063275) == IsqrtRec(n, 7041974);
  assert IsqrtRec(n, 7041974) == IsqrtRec(n, 4467691);
  assert IsqrtRec(n, 4467691) == IsqrtRec(n, 3726040);
  assert IsqrtRec(n, 3726040) == IsqrtRec(n, 3652229);
  assert IsqrtRec(n, 3652229) == IsqrtRec(n, 3651483);
  assert IsqrtRec(n, 3651483) == 3651483;
}

lemma IsqrtProof13333333333333()
  ensures Isqrt(13333333333333) == 3651483
{
  IsqrtProof13333333333333_A(); IsqrtProof13333333333333_B(); IsqrtProof13333333333333_C();
}

lemma IsqrtProof3921568627450_A()
  ensures IsqrtRec(3921568627450, 3921568627450) == IsqrtRec(3921568627450, 15318627535)
{
  var n := 3921568627450;
  assert IsqrtRec(n, 3921568627450) == IsqrtRec(n, 1960784313725);
  assert IsqrtRec(n, 1960784313725) == IsqrtRec(n, 980392156863);
  assert IsqrtRec(n, 980392156863) == IsqrtRec(n, 490196078433);
  assert IsqrtRec(n, 490196078433) == IsqrtRec(n, 245098039220);
  assert IsqrtRec(n, 245098039220) == IsqrtRec(n, 122549019617);
  assert IsqrtRec(n, 122549019617) == IsqrtRec(n, 61274509824);
  assert IsqrtRec(n, 61274509824) == IsqrtRec(n, 30637254943);
  assert IsqrtRec(n, 30637254943) == IsqrtRec(n, 15318627535);
}

lemma IsqrtProof3921568627450_B()
  ensures IsqrtRec(3921568627450, 15318627535) == IsqrtRec(3921568627450, 29962871)
{
  var n := 3921568627450;
  assert IsqrtRec(n, 15318627535) == IsqrtRec(n, 7659313895);
  assert IsqrtRec(n, 7659313895) == IsqrtRec(n, 3829657203);
  assert IsqrtRec(n, 3829657203) == IsqrtRec(n, 1914829113);
  assert IsqrtRec(n, 1914829113) == IsqrtRec(n, 957415580);
  assert IsqrtRec(n, 957415580) == IsqrtRec(n, 478709837);
  assert IsqrtRec(n, 478709837) == IsqrtRec(n, 239359014);
  assert IsqrtRec(n, 239359014) == IsqrtRec(n, 119687698);
  assert IsqrtRec(n, 119687698) == IsqrtRec(n, 59860231);
  assert IsqrtRec(n, 59860231) == IsqrtRec(n, 29962871);
}

lemma IsqrtProof3921568627450_C()
  ensures IsqrtRec(3921568627450, 29962871) == IsqrtRec(3921568627450, 1980295)
{
  var n := 3921568627450;
  assert IsqrtRec(n, 29962871) == IsqrtRec(n, 15046875);
  assert IsqrtRec(n, 15046875) == IsqrtRec(n, 7653749);
  assert IsqrtRec(n, 7653749) == IsqrtRec(n, 4083060);
  assert IsqrtRec(n, 4083060) == IsqrtRec(n, 2521754);
  assert IsqrtRec(n, 2521754) == IsqrtRec(n, 2038424);
  assert IsqrtRec(n, 2038424) == IsqrtRec(n, 1981123);
  assert IsqrtRec(n, 1981123) == IsqrtRec(n, 1980295);
  assert IsqrtRec(n, 1980295) == 1980295;
}

lemma IsqrtProof3921568627450()
  ensures Isqrt(3921568627450) == 1980295
{
  IsqrtProof3921568627450_A(); IsqrtProof3921568627450_B(); IsqrtProof3921568627450_C();
}

lemma IsqrtProof4000000000000_A()
  ensures IsqrtRec(4000000000000, 4000000000000) == IsqrtRec(4000000000000, 15625000084)
{
  var n := 4000000000000;
  assert IsqrtRec(n, 4000000000000) == IsqrtRec(n, 2000000000000);
  assert IsqrtRec(n, 2000000000000) == IsqrtRec(n, 1000000000001);
  assert IsqrtRec(n, 1000000000001) == IsqrtRec(n, 500000000002);
  assert IsqrtRec(n, 500000000002) == IsqrtRec(n, 250000000004);
  assert IsqrtRec(n, 250000000004) == IsqrtRec(n, 125000000009);
  assert IsqrtRec(n, 125000000009) == IsqrtRec(n, 62500000020);
  assert IsqrtRec(n, 62500000020) == IsqrtRec(n, 31250000041);
  assert IsqrtRec(n, 31250000041) == IsqrtRec(n, 15625000084);
}

lemma IsqrtProof4000000000000_B()
  ensures IsqrtRec(4000000000000, 15625000084) == IsqrtRec(4000000000000, 30561255)
{
  var n := 4000000000000;
  assert IsqrtRec(n, 15625000084) == IsqrtRec(n, 7812500169);
  assert IsqrtRec(n, 7812500169) == IsqrtRec(n, 3906250340);
  assert IsqrtRec(n, 3906250340) == IsqrtRec(n, 1953125681);
  assert IsqrtRec(n, 1953125681) == IsqrtRec(n, 976563864);
  assert IsqrtRec(n, 976563864) == IsqrtRec(n, 488283979);
  assert IsqrtRec(n, 488283979) == IsqrtRec(n, 244146085);
  assert IsqrtRec(n, 244146085) == IsqrtRec(n, 122081234);
  assert IsqrtRec(n, 122081234) == IsqrtRec(n, 61056999);
  assert IsqrtRec(n, 61056999) == IsqrtRec(n, 30561255);
}

lemma IsqrtProof4000000000000_C()
  ensures IsqrtRec(4000000000000, 30561255) == IsqrtRec(4000000000000, 2000000)
{
  var n := 4000000000000;
  assert IsqrtRec(n, 30561255) == IsqrtRec(n, 15346069);
  assert IsqrtRec(n, 15346069) == IsqrtRec(n, 7803361);
  assert IsqrtRec(n, 7803361) == IsqrtRec(n, 4157980);
  assert IsqrtRec(n, 4157980) == IsqrtRec(n, 2559992);
  assert IsqrtRec(n, 2559992) == IsqrtRec(n, 2061248);
  assert IsqrtRec(n, 2061248) == IsqrtRec(n, 2000909);
  assert IsqrtRec(n, 2000909) == IsqrtRec(n, 2000000);
  assert IsqrtRec(n, 2000000) == 2000000;
}

lemma IsqrtProof4000000000000()
  ensures Isqrt(4000000000000) == 2000000
{
  IsqrtProof4000000000000_A(); IsqrtProof4000000000000_B(); IsqrtProof4000000000000_C();
}

lemma SignedSqrtAirBelowZ()
  ensures SignedSqrtRatio6(-1, 800000000, 64000000) == -3535534
{
  IsqrtProof12500000000000();
  assert (800000000 * 1000000000000) / 64000000 == 12500000000000;
  assert Isqrt(12500000000000) == 3535533;
  assert 4 * 800000000 * 1000000000000 == 3200000000000000000000;
  assert 64000000 * (2 * 3535533 + 1) * (2 * 3535533 + 1) == 3199999265183296000000;
  assert 3200000000000000000000 > 3199999265183296000000;
  assert SignedSqrtRatio6(-1, 800000000, 64000000) == -3535534;
}

lemma SignedSqrtAirPassZ()
  ensures SignedSqrtRatio6(-1, 200000000, 51000000) == -1980295
{
  IsqrtProof3921568627450();
  assert (200000000 * 1000000000000) / 51000000 == 3921568627450;
  assert Isqrt(3921568627450) == 1980295;
  assert 4 * 200000000 * 1000000000000 == 800000000000000000000;
  assert 51000000 * (2 * 1980295 + 1) * (2 * 1980295 + 1) == 800000334533331000000;
  assert 800000000000000000000 < 800000334533331000000;
  assert SignedSqrtRatio6(-1, 200000000, 51000000) == -1980295;
}

lemma SignedSqrtAirBelowSmd()
  ensures SignedSqrtRatio6(-1, 40000000000, 3000000000) == -3651484
{
  IsqrtProof13333333333333();
  assert (40000000000 * 1000000000000) / 3000000000 == 13333333333333;
  assert Isqrt(13333333333333) == 3651483;
  assert 4 * 40000000000 * 1000000000000 == 160000000000000000000000;
  assert 3000000000 * (2 * 3651483 + 1) * (2 * 3651483 + 1) == 159999981009267000000000;
  assert 160000000000000000000000 > 159999981009267000000000;
  assert SignedSqrtRatio6(-1, 40000000000, 3000000000) == -3651484;
}

lemma SignedSqrtAirPassSmd()
  ensures SignedSqrtRatio6(-1, 10000000000, 2500000000) == -2000000
{
  IsqrtProof4000000000000();
  assert (10000000000 * 1000000000000) / 2500000000 == 4000000000000;
  assert Isqrt(4000000000000) == 2000000;
  assert 4 * 10000000000 * 1000000000000 == 40000000000000000000000;
  assert 2500000000 * (2 * 2000000 + 1) * (2 * 2000000 + 1) == 40000020000002500000000;
  assert 40000000000000000000000 < 40000020000002500000000;
  assert SignedSqrtRatio6(-1, 10000000000, 2500000000) == -2000000;
}

// ---- non-vacuous witness lemmas on real example inputs ----

// 70 of 100 against 90 of 100: ratio 0.777778 flags adverse impact.
lemma WitnessAirBelowCore()
  ensures IsEmpty(FixtureAirBelow()) == false
  ensures GroupAOf(FixtureAirBelow()).labelText == "protected_class"
  ensures GroupAOf(FixtureAirBelow()).approvals == 70
  ensures GroupAOf(FixtureAirBelow()).total == 100
  ensures GroupAOf(FixtureAirBelow()).approvalRate4 == 7000
  ensures GroupBOf(FixtureAirBelow()).labelText == "control_group"
  ensures GroupBOf(FixtureAirBelow()).approvals == 90
  ensures GroupBOf(FixtureAirBelow()).total == 100
  ensures GroupBOf(FixtureAirBelow()).approvalRate4 == 9000
  ensures Air6Of(FixtureAirBelow()) == 777778
  ensures Air4Of(FixtureAirBelow()) == 7778
  ensures FourFifthsResultOf(FixtureAirBelow()) == "ADVERSE_IMPACT_FLAGGED"
  ensures FourFifthsFlagOf(FixtureAirBelow())
  ensures PooledP6Of(FixtureAirBelow()) == 800000
  ensures PooledFieldOf(FixtureAirBelow()) == SomeInt(800000)
  ensures OddsRatio4Of(FixtureAirBelow()) == 2593
  ensures NTotalOf(FixtureAirBelow()) == 200
  ensures ZeroPiiFieldOf(FixtureAirBelow()) == SomeStr(ZeroPiiConfirmation)
  ensures RegulatoryBasisOf(FixtureAirBelow()) == RegBasisNonEmpty
  ensures TableSourceOf(FixtureAirBelow()) == TableSourceNonEmpty
{
  var i := FixtureAirBelow();
  assert ATotalOf(i) == 100;
  assert BTotalOf(i) == 100;
  assert AAppOf(i) == 70;
  assert BAppOf(i) == 90;
  assert IsEmpty(i) == false;
  assert Air6Of(i) == 777778;
  assert OddsRatio4Of(i) == 2593;
}

lemma WitnessAirBelowZ()
  ensures Z6Of(FixtureAirBelow()) == -3535534
  ensures TwoPropZ4Of(FixtureAirBelow()) == -35355
  ensures ZCriticalOneTailOf(FixtureAirBelow())
  ensures ZCriticalTwoTailOf(FixtureAirBelow())
{
  var i := FixtureAirBelow();
  assert ATotalOf(i) == 100;
  assert BTotalOf(i) == 100;
  assert AAppOf(i) == 70;
  assert BAppOf(i) == 90;
  assert IsEmpty(i) == false;
  SignedSqrtAirBelowZ();
  assert Z6Of(i) == SignedSqrtRatio6(-1, 800000000, 64000000);
  assert Air6Of(i) == 777778;
  assert Z6Of(i) == -3535534;
}

lemma WitnessAirBelowSmd()
  ensures Smd6Of(FixtureAirBelow()) == -3651484
  ensures Smd4Of(FixtureAirBelow()) == -36515
{
  var i := FixtureAirBelow();
  assert ATotalOf(i) == 100;
  assert BTotalOf(i) == 100;
  assert AAppOf(i) == 70;
  assert BAppOf(i) == 90;
  SignedSqrtAirBelowSmd();
  assert Smd6Of(i) == SignedSqrtRatio6(-1, 40000000000, 3000000000);
  assert Smd4Of(i) == -36515;
}

// 80 of 100 against 90 of 100: ratio 0.888889 passes the four-fifths rule.
lemma WitnessAirPassCore()
  ensures IsEmpty(FixtureAirPass()) == false
  ensures GroupAOf(FixtureAirPass()).approvalRate4 == 8000
  ensures GroupBOf(FixtureAirPass()).approvalRate4 == 9000
  ensures Air6Of(FixtureAirPass()) == 888889
  ensures Air4Of(FixtureAirPass()) == 8889
  ensures FourFifthsResultOf(FixtureAirPass()) == "PASS"
  ensures !FourFifthsFlagOf(FixtureAirPass())
  ensures PooledP6Of(FixtureAirPass()) == 850000
  ensures OddsRatio4Of(FixtureAirPass()) == 4444
  ensures NTotalOf(FixtureAirPass()) == 200
{
  var i := FixtureAirPass();
  assert ATotalOf(i) == 100;
  assert BTotalOf(i) == 100;
  assert AAppOf(i) == 80;
  assert BAppOf(i) == 90;
  assert Air6Of(i) == 888889;
  assert OddsRatio4Of(i) == 4444;
}

lemma WitnessAirPassZ()
  ensures Z6Of(FixtureAirPass()) == -1980295
  ensures TwoPropZ4Of(FixtureAirPass()) == -19803
  ensures ZCriticalOneTailOf(FixtureAirPass())
  ensures ZCriticalTwoTailOf(FixtureAirPass())
{
  var i := FixtureAirPass();
  assert ATotalOf(i) == 100;
  assert BTotalOf(i) == 100;
  assert AAppOf(i) == 80;
  assert BAppOf(i) == 90;
  SignedSqrtAirPassZ();
  assert Z6Of(i) == SignedSqrtRatio6(-1, 200000000, 51000000);
  assert Air6Of(i) == 888889;
  assert !FourFifthsFlagOf(i);
  assert Z6Of(i) == -1980295;
}

lemma WitnessAirPassSmd()
  ensures Smd6Of(FixtureAirPass()) == -2000000
  ensures Smd4Of(FixtureAirPass()) == -20000
{
  var i := FixtureAirPass();
  assert ATotalOf(i) == 100;
  assert BTotalOf(i) == 100;
  assert AAppOf(i) == 80;
  assert BAppOf(i) == 90;
  SignedSqrtAirPassSmd();
  assert Smd6Of(i) == SignedSqrtRatio6(-1, 10000000000, 2500000000);
  assert Smd4Of(i) == -20000;
}

lemma WitnessEmptyInput()
  ensures IsEmpty(FixtureEmpty())
  ensures GroupAOf(FixtureEmpty()).labelText == "protected_class"
  ensures GroupBOf(FixtureEmpty()).labelText == "control_group"
  ensures GroupAOf(FixtureEmpty()).approvals == 0
  ensures GroupAOf(FixtureEmpty()).approvalRate4 == 0
  ensures Air4Of(FixtureEmpty()) == 0
  ensures FourFifthsResultOf(FixtureEmpty()) == "INSUFFICIENT_DATA"
  ensures !FourFifthsFlagOf(FixtureEmpty())
  ensures TwoPropZ4Of(FixtureEmpty()) == 0
  ensures PooledFieldOf(FixtureEmpty()) == NoInt
  ensures OddsRatio4Of(FixtureEmpty()) == 0
  ensures Smd4Of(FixtureEmpty()) == 0
  ensures NTotalOf(FixtureEmpty()) == 0
  ensures ZeroPiiFieldOf(FixtureEmpty()) == NoStr
  ensures RegulatoryBasisOf(FixtureEmpty()) == RegBasisEmpty
  ensures TableSourceOf(FixtureEmpty()) == TableSourceEmpty
  ensures SEmpty(FixtureEmpty())
{
  assert IsEmpty(FixtureEmpty());
  EmptyEq(FixtureEmpty());
  assert SEmpty(FixtureEmpty());
}

lemma WitnessBoundaryBranches()
  ensures Air6Of(FixtureBoundary()) == 800000
  ensures Air4Of(FixtureBoundary()) == 8000
  ensures FourFifthsResultOf(FixtureBoundary()) == "PASS"
  ensures !FourFifthsFlagOf(FixtureBoundary())
  ensures OddsRatio4Of(FixtureBoundary()) == 6667
  ensures Air6Of(FixtureZeroControlRate()) == 999000000
  ensures Air4Of(FixtureZeroControlRate()) == 9990000
  ensures FourFifthsResultOf(FixtureZeroControlRate()) == "PASS"
  ensures !FourFifthsFlagOf(FixtureZeroControlRate())
  ensures OddsRatio4Of(FixtureZeroControlRate()) == 0
  ensures FourFifthsResultOf(FixtureBothRatesZero()) == "BOTH_RATES_ZERO"
  ensures Air4Of(FixtureBothRatesZero()) == 0
  ensures TwoPropZ4Of(FixtureBothRatesZero()) == 0
  ensures Smd4Of(FixtureBothRatesZero()) == 0
{
  var b := FixtureBoundary();
  assert ATotalOf(b) == 100;
  assert BTotalOf(b) == 100;
  assert AAppOf(b) == 40;
  assert BAppOf(b) == 50;
  assert Air6Of(b) == 800000;
  assert FourFifthsResultOf(b) == "PASS";
  var z := FixtureZeroControlRate();
  assert Air6Of(z) == 999000000;
  assert FourFifthsResultOf(z) == "PASS";
  var both := FixtureBothRatesZero();
  assert FourFifthsResultOf(both) == "BOTH_RATES_ZERO";
}

lemma WitnessTrim()
  ensures LabelOf(FixtureTrimClamp().aLabel, "protected_class") == "Protected"
  ensures LabelOf(FixtureTrimClamp().bLabel, "control_group") == ""
  ensures AAppOf(FixtureTrimClamp()) == 100
  ensures ATotalOf(FixtureTrimClamp()) == 100
  ensures BAppOf(FixtureTrimClamp()) == 0
  ensures BTotalOf(FixtureTrimClamp()) == 0
  ensures !IsEmpty(FixtureTrimClamp())
  ensures TrimJs("\U{00A0} protected \U{FEFF}") == "protected"
{
  assert TrimRight("  Protected  ") == TrimRight("  Protected ");
  assert TrimRight("  Protected ") == TrimRight("  Protected");
  assert TrimRight("  Protected") == "  Protected";
  assert TrimLeft("  Protected") == TrimLeft(" Protected");
  assert TrimLeft(" Protected") == TrimLeft("Protected");
  assert TrimLeft("Protected") == "Protected";
  assert TrimJs("  Protected  ") == "Protected";
  assert LabelOf(FixtureTrimClamp().aLabel, "protected_class") == "Protected";
  assert LabelOf(FixtureTrimClamp().bLabel, "control_group") == "";
  assert AAppOf(FixtureTrimClamp()) == 100;
  assert TrimRight("\U{00A0} protected \U{FEFF}") == TrimRight("\U{00A0} protected ");
  assert TrimRight("\U{00A0} protected ") == TrimRight("\U{00A0} protected");
  assert TrimRight("\U{00A0} protected") == "\U{00A0} protected";
  assert TrimLeft("\U{00A0} protected") == TrimLeft(" protected");
  assert TrimLeft(" protected") == TrimLeft("protected");
  assert TrimLeft("protected") == "protected";
  assert TrimJs("\U{00A0} protected \U{FEFF}") == "protected";
}

lemma CountMissNull()
  ensures CountOf(JMiss) == 0
  ensures CountOf(JNull) == 0
  ensures CountOf(JNum(NNaN)) == 0
  ensures CountOf(JNum(NPosInf)) == 0
{
}

lemma CountTrimmedEmpty()
  ensures CountOf(JStr("\U{00A0}")) == 0
{
  assert TrimJs("\U{00A0}") == "";
  assert CountOf(JStr("\U{00A0}")) == 0;
}

lemma CountExponent()
  ensures CountOf(JStr("1e3")) == 1000
{
  assert ParseNum("1e3") == NFin(1000, 1);
  assert CountOf(JStr("1e3")) == 1000;
}

lemma CountHex()
  ensures CountOf(JStr("0x10")) == 16
{
  assert ParseNum("0x10") == NFin(16, 1);
  assert CountOf(JStr("0x10")) == 16;
}

lemma CountSpaces()
  ensures CountOf(JStr(" 12 ")) == 12
{
  assert TrimJs(" 12 ") == "12";
  assert ParseNum("12") == NFin(12, 1);
  assert CountOf(JStr(" 12 ")) == 12;
}

lemma CountInfinity()
  ensures CountOf(JStr("Infinity")) == 0
{
}

lemma CountHuge()
  ensures CountOf(JStr("1e400")) == 0
{
  assert ParseNum("1e400") == NPosInf;
  assert CountOf(JStr("1e400")) == 0;
}

lemma CountBad()
  ensures CountOf(JStr("abc")) == 0
{
}

lemma CountBool()
  ensures CountOf(JBool(true)) == 1
{
}

lemma CountArr()
  ensures CountOf(JArr([])) == 0
  ensures CountOf(JArr([JInt(5)])) == 5
{
  assert ArrStrFrom([JInt(5)], 0, 8) == "5";
  assert ParseNum("5") == NFin(5, 1);
  assert CountOf(JArr([JInt(5)])) == 5;
}

lemma CountFractions()
  ensures CountOf(JNum(NFin(1, 2))) == 1
  ensures CountOf(JNum(NFin(5, 2))) == 3
  ensures CountOf(JNum(NFin(149, 100))) == 1
  ensures CountOf(JNum(NFin(-1, 2))) == 0
{
  assert CountOf(JNum(NFin(5, 2))) == 3;
}
