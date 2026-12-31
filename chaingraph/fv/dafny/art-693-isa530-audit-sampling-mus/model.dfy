// art-693-isa530-audit-sampling-mus -- Dafny model of compute() output_payload.
// The driver supplies the computer's rounding as rnd: exact value -> rounded value + text.
// The model applies rnd at every arithmetic step, in the tool's operation order.

datatype JVal =
  JNum(r: real, txt: string) | JNaN | JPosInf | JNegInf |
  JMissing | JNull | JStr(s: string) | JBool(b: bool) |
  JArr(xs: seq<JVal>) | JObj(keys: seq<string>, vals: seq<JVal>)

datatype RVal = RVal(kind: int, r: real, txt: string)
datatype Num = NFin(r: real, txt: string) | NPosInf | NNegInf | NNaN
datatype OptNum = NoNum | SomeNum(v: Num)
datatype OptStr = OSNone | OSSome(s: string)
datatype OptBool = NoBool | SomeBool(b: bool)
datatype Rej = Rej(field: string, reason: string)
datatype PerItem = PerItem(seqNo: int, book: Num, audited: Num, taint: Num, projected: Num)
datatype Counts = Counts(c1: int, c2: int, c3: int, c4: int, c5: int,
  c6: int, c7: int, c8: int, c9: int)
datatype OptCounts = NoCounts | SomeCounts(c: Counts)
datatype App = AppAbsent | AppTrue | AppFalse | AppBad
datatype Shape =
  SMethod | SSizingRej | SSizingOk | SProjRej | SProjAllRej | SProjOk |
  SBenfordRej | SBenfordZero | SBenfordOk
datatype Scan = Scan(counts: Counts, usable: int, rejected: int)
datatype ProjAcc = ProjAcc(per: seq<PerItem>, projRaw: Num, rejIdx: seq<int>)

datatype Result = Result(
  shape: Shape,
  sampleSize: OptNum,
  samplingInterval: OptNum,
  tolerableMisstatement: OptNum,
  confidenceFactor: OptNum,
  itemCount: int,
  usableItemCount: int,
  perItem: seq<PerItem>,
  projectedMisstatement: OptNum,
  basicPrecision: OptNum,
  basicPrecisionNote: OptStr,
  usableCount: int,
  firstDigitCounts: OptCounts,
  chiSquareStatistic: OptNum,
  criticalValue: real,
  deviationFlag: OptBool,
  mad: OptStr,
  madBand: OptStr,
  madReason: OptStr,
  madMinCount: int,
  madApplicability: string,
  trace: string,
  overall: string,
  warnings: seq<string>
)

// ---------- exact input values and rounding helpers ----------

function IsIntegerReal(r: real): bool {
  r == (r.Floor as real)
}

function SafeIntR(r: real): bool {
  IsIntegerReal(r) && -9007199254740991.0 <= r && r <= 9007199254740991.0
}

function IR(k: int): real { k as real }

function RD(rnd: real -> RVal, x: real): Num {
  var v := rnd(x);
  if v.kind == 0 then NFin(v.r, v.txt)
  else if v.kind == 1 then NPosInf
  else if v.kind == 2 then NNegInf
  else NNaN
}

function Show(rnd: real -> RVal, x: Num): string {
  if x.NFin? then x.txt
  else if x.NPosInf? then "Infinity"
  else if x.NNegInf? then "-Infinity"
  else "NaN"
}

function K0(): Num { NFin(0.0, "0") }
function K2(): Num { NFin(2.0, "2") }
function K9(): Num { NFin(9.0, "9") }
function K100(): Num { NFin(100.0, "100") }
function K1e6(): Num { NFin(1000000.0, "1000000") }

function SignOf(a: Num): int {
  if a.NPosInf? then 1
  else if a.NNegInf? then -1
  else if a.NFin? then (if a.r < 0.0 then -1 else if a.r > 0.0 then 1 else 0)
  else 0
}

function Add(rnd: real -> RVal, a: Num, b: Num): Num {
  if a.NFin? && b.NFin? then RD(rnd, a.r + b.r)
  else if a.NNaN? || b.NNaN? then NNaN
  else if a.NPosInf? then (if b.NNegInf? then NNaN else NPosInf)
  else if a.NNegInf? then (if b.NPosInf? then NNaN else NNegInf)
  else if b.NPosInf? then NPosInf
  else NNegInf
}

function Sub(rnd: real -> RVal, a: Num, b: Num): Num {
  if a.NFin? && b.NFin? then RD(rnd, a.r - b.r)
  else if a.NNaN? || b.NNaN? then NNaN
  else if a.NPosInf? then (if b.NPosInf? then NNaN else NPosInf)
  else if a.NNegInf? then (if b.NNegInf? then NNaN else NNegInf)
  else if b.NPosInf? then NNegInf
  else NPosInf
}

function Mul(rnd: real -> RVal, a: Num, b: Num): Num {
  if a.NFin? && b.NFin? then RD(rnd, a.r * b.r)
  else if a.NNaN? || b.NNaN? then NNaN
  else if SignOf(a) == 0 || SignOf(b) == 0 then NNaN
  else if SignOf(a) * SignOf(b) > 0 then NPosInf
  else NNegInf
}

function Div(rnd: real -> RVal, a: Num, b: Num): Num {
  if a.NFin? && b.NFin? then
    if b.r == 0.0 then
      if a.r == 0.0 then NNaN else (if a.r < 0.0 then NNegInf else NPosInf)
    else RD(rnd, a.r / b.r)
  else if a.NNaN? || b.NNaN? then NNaN
  else if a.NPosInf? || a.NNegInf? then
    if b.NPosInf? || b.NNegInf? then NNaN
    else if SignOf(b) == 0 then (if SignOf(a) > 0 then NPosInf else NNegInf)
    else if SignOf(a) * SignOf(b) > 0 then NPosInf else NNegInf
  else NFin(0.0, "0")
}

function AbsNum(rnd: real -> RVal, a: Num): Num {
  if a.NNaN? || a.NPosInf? then a
  else if a.NNegInf? then NPosInf
  else if a.NFin? then (if a.r < 0.0 then RD(rnd, -a.r) else a)
  else a
}

function CmpNum(a: Num, b: Num): int {
  if a.NNegInf? then (if b.NNegInf? then 0 else -1)
  else if b.NNegInf? then 1
  else if a.NPosInf? then (if b.NPosInf? then 0 else 1)
  else if b.NPosInf? then -1
  else if a.NFin? && b.NFin? then
    (if a.r < b.r then -1 else if a.r > b.r then 1 else 0)
  else 0
}

function NumLt(a: Num, b: Num): bool { !a.NNaN? && !b.NNaN? && CmpNum(a, b) < 0 }
function NumGt(a: Num, b: Num): bool { !a.NNaN? && !b.NNaN? && CmpNum(a, b) > 0 }
function NumGe(a: Num, b: Num): bool { !a.NNaN? && !b.NNaN? && CmpNum(a, b) >= 0 }
function NumLe(a: Num, b: Num): bool { !a.NNaN? && !b.NNaN? && CmpNum(a, b) <= 0 }

function RealOf(a: Num): real { if a.NFin? then a.r else 0.0 }

function JsRound(rnd: real -> RVal, y: Num): Num {
  if y.NNaN? || y.NPosInf? || y.NNegInf? then y
  else if y.NFin? then RD(rnd, IR((y.r + 0.5).Floor))
  else y
}

function JsRoundInt(y: Num): int {
  if y.NFin? then (y.r + 0.5).Floor else 0
}

function JsCeil(rnd: real -> RVal, x: Num): Num {
  if x.NNaN? || x.NPosInf? || x.NNegInf? then x
  else if x.NFin? then
    var f := x.r.Floor;
    if IR(f) == x.r then x else RD(rnd, IR(f + 1))
  else x
}

function Eps(rnd: real -> RVal): Num { RD(rnd, 1.0 / 1000000000000.0) }

function R2(rnd: real -> RVal, x: Num): Num {
  var y := Mul(rnd, x, K100());
  var m := JsRound(rnd, y);
  Div(rnd, m, K100())
}

function R6Int(rnd: real -> RVal, x: Num): int {
  JsRoundInt(Mul(rnd, x, K1e6()))
}

function R6(rnd: real -> RVal, x: Num): Num {
  var y := Mul(rnd, x, K1e6());
  var m := JsRound(rnd, y);
  Div(rnd, m, K1e6())
}

function PExact(d: int): real {
  if d == 1 then 0.30102999566398120
  else if d == 2 then 0.17609125905568124
  else if d == 3 then 0.12493873660829992
  else if d == 4 then 0.096910013008056420
  else if d == 5 then 0.079181246047624818
  else if d == 6 then 0.066946789630613221
  else if d == 7 then 0.057991946977686733
  else if d == 8 then 0.051152522447381291
  else if d == 9 then 0.045757490560675143
  else 0.0
}

function P(rnd: real -> RVal, d: int): Num { RD(rnd, PExact(d)) }
function CritDbl(rnd: real -> RVal): Num { RD(rnd, 15.507) }
function CutClose(rnd: real -> RVal): Num { RD(rnd, 0.006) }
function CutAcceptable(rnd: real -> RVal): Num { RD(rnd, 0.012) }
function CutMarginal(rnd: real -> RVal): Num { RD(rnd, 0.015) }

function IntStr(n: int): string {
  if n < 0 then "-" + NatStr(-n) else NatStr(n)
}

function NatStr(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then ["0123456789"[n]]
  else
    var pre := NatStr(n / 10);
    pre + ["0123456789"[n % 10]]
}

function RepeatZero(k: int): string
  requires k >= 0
  decreases k
{
  if k <= 0 then "" else "0" + RepeatZero(k - 1)
}

function Pad6(s: string): string {
  if |s| >= 6 then s else RepeatZero(6 - |s|) + s
}

function Fmt6Int(m: int): string {
  var neg := m < 0;
  var a := if neg then -m else m;
  var whole := a / 1000000;
  var frac := a - whole * 1000000;
  (if neg then "-" else "") + IntStr(whole) + "." + Pad6(IntStr(frac))
}

// ---------- JSON access and strings ----------

function FindKey(keys: seq<string>, vals: seq<JVal>, key: string): JVal
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JMissing
  else if keys[0] == key then vals[0]
  else FindKey(keys[1..], vals[1..], key)
}

function JGet(v: JVal, key: string): JVal {
  if v.JObj? then FindKey(v.keys, v.vals, key) else JMissing
}

function IsNum(v: JVal): bool { v.JNum? }
function IsPos(v: JVal): bool { v.JNum? && v.r > 0.0 }
function IsNonNeg(v: JVal): bool { v.JNum? && v.r >= 0.0 }
function SafeIntV(v: JVal): bool { v.JNum? && SafeIntR(v.r) }
function Dbl(rnd: real -> RVal, v: JVal): Num {
  if v.JNum? then RD(rnd, v.r) else K0()
}
function NumTxt(v: JVal): string { if v.JNum? then v.txt else "" }

function IsJsWs(c: char): bool {
  var x := c as int;
  x == 32 || x == 9 || x == 10 || x == 13 || x == 11 || x == 12 || x == 160 || x == 5760 ||
    (x >= 8192 && x <= 8202) || x == 8232 || x == 8233 || x == 8239 || x == 8287 ||
    x == 12288 || x == 65279
}

function TrimL(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[0]) then TrimL(s[1..]) else s
}

function TrimR(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function TrimJ(s: string): string { TrimR(TrimL(s)) }

function MethodVal(inp: JVal): string {
  var m := JGet(inp, "method");
  if m.JStr? then TrimJ(m.s) else ""
}

function MethodKind(inp: JVal): int {
  var m := MethodVal(inp);
  if m == "monetary_unit_sampling" then 1
  else if m == "misstatement_projection" then 2
  else if m == "benford_screen" then 3
  else 0
}

function AddRej(b: bool, f: string, r: string, xs: seq<Rej>): seq<Rej> {
  if b then xs + [Rej(f, r)] else xs
}

function JoinErr(xs: seq<Rej>): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0].field + " " + xs[0].reason
  else xs[0].field + " " + xs[0].reason + "; " + JoinErr(xs[1..])
}

function WarningList(xs: seq<Rej>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else [xs[0].field + ": " + xs[0].reason] + WarningList(xs[1..])
}

// ---------- 1. MUS sizing ----------

function SizingBase(inp: JVal): seq<Rej> {
  var bv := JGet(inp, "book_value");
  var pm := JGet(inp, "performance_materiality");
  var em := JGet(inp, "expected_misstatement");
  var cf := JGet(inp, "confidence_factor");
  var xs0 := AddRej(!IsPos(bv), "book_value", "absent or not a positive finite number", []);
  var xs1 := AddRej(!IsPos(pm), "performance_materiality", "absent or not a positive finite number", xs0);
  var xs2 := AddRej(!IsNonNeg(em), "expected_misstatement", "absent or not a non-negative finite number", xs1);
  AddRej(!IsPos(cf), "confidence_factor", "absent or not a positive finite number", xs2)
}

function SizingFailClosed(inp: JVal): bool {
  var pm := JGet(inp, "performance_materiality");
  var em := JGet(inp, "expected_misstatement");
  IsNum(em) && IsNum(pm) && em.r >= pm.r
}

function SizingRejects(inp: JVal): seq<Rej> {
  var base := SizingBase(inp);
  if SizingFailClosed(inp) then
    base + [Rej("expected_misstatement",
      "expected_misstatement >= performance_materiality leaves no positive sizing denominator (fail closed)")]
  else base
}

function SizingRefused(inp: JVal): bool {
  |SizingRejects(inp)| > 0
}

function SizingN(inp: JVal, rnd: real -> RVal): Num {
  var bv := Dbl(rnd, JGet(inp, "book_value"));
  var pm := Dbl(rnd, JGet(inp, "performance_materiality"));
  var em := Dbl(rnd, JGet(inp, "expected_misstatement"));
  var cf := Dbl(rnd, JGet(inp, "confidence_factor"));
  var den := Sub(rnd, pm, em);
  var num := Mul(rnd, bv, cf);
  CeilDiv(rnd, num, den)
}

function SizingInterval(inp: JVal, rnd: real -> RVal): Num {
  var bv := Dbl(rnd, JGet(inp, "book_value"));
  RoundDiv(rnd, bv, SizingN(inp, rnd))
}

function CeilDiv(rnd: real -> RVal, num: Num, den: Num): Num {
  if num.NFin? && den.NFin? && SafeIntR(num.r) && SafeIntR(den.r) then
    var q0 := (RealOf(Div(rnd, num, den))).Floor;
    var q := if q0 > 0 && NumGt(Mul(rnd, RD(rnd, IR(q0)), den), num) then q0 - 1 else q0;
    var r := Sub(rnd, num, Mul(rnd, RD(rnd, IR(q)), den));
    var k := if NumGt(r, K0()) then q + 1 else q;
    RD(rnd, IR(k))
  else
    var qf := Div(rnd, num, den);
    var absqf := AbsNum(rnd, qf);
    var term := Mul(rnd, absqf, Eps(rnd));
    var adj := Sub(rnd, qf, term);
    JsCeil(rnd, adj)
}

function RoundDiv(rnd: real -> RVal, num: Num, den: Num): Num {
  if num.NFin? && den.NFin? && SafeIntR(num.r) && SafeIntR(den.r) then
    var q0 := (RealOf(Div(rnd, num, den))).Floor;
    var q := if q0 > 0 && NumGt(Mul(rnd, RD(rnd, IR(q0)), den), num) then q0 - 1 else q0;
    var r := Sub(rnd, num, Mul(rnd, RD(rnd, IR(q)), den));
    var k := if NumGe(Mul(rnd, K2(), r), den) then q + 1 else q;
    RD(rnd, IR(k))
  else
    var qf := Div(rnd, num, den);
    var absqf := AbsNum(rnd, qf);
    var term := Mul(rnd, absqf, Eps(rnd));
    var adj := Sub(rnd, qf, term);
    JsRound(rnd, adj)
}

// ---------- 2. tainting-method projection ----------

function ProjInitRejects(inp: JVal): seq<Rej> {
  var iv := JGet(inp, "sampling_interval");
  var cf := JGet(inp, "confidence_factor");
  var items := JGet(inp, "sampled_items");
  var xs0 := AddRej(!(IsPos(iv) && SafeIntV(iv)), "sampling_interval",
    "absent or not a positive integer", []);
  var xs1 := AddRej(!IsPos(cf), "confidence_factor",
    "absent or not a positive finite number", xs0);
  AddRej(!(items.JArr? && |items.xs| > 0), "sampled_items",
    "absent, not an array, or empty", xs1)
}

function ProjValidCount(xs: seq<JVal>): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else
    var raw := xs[0];
    var b := JGet(raw, "book_amount");
    var a := JGet(raw, "audited_amount");
    if IsPos(b) && IsNonNeg(a) then 1 + ProjValidCount(xs[1..])
    else ProjValidCount(xs[1..])
}

function ProjLoop(rnd: real -> RVal, items: seq<JVal>, intervalD: Num,
  i: int, acc: ProjAcc): ProjAcc
  decreases |items|
{
  if |items| == 0 then acc
  else
    var raw := items[0];
    var book := JGet(raw, "book_amount");
    var audited := JGet(raw, "audited_amount");
    if IsPos(book) && IsNonNeg(audited) then
      var bookD := Dbl(rnd, book);
      var audD := Dbl(rnd, audited);
      var num := Sub(rnd, bookD, audD);
      var term := Div(rnd, Mul(rnd, num, intervalD), bookD);
      var taintX := Div(rnd, Mul(rnd, K100(), num), bookD);
      var taintPct := R2(rnd, taintX);
      var projAmt := R2(rnd, term);
      var nextRaw := Add(rnd, acc.projRaw, term);
      ProjLoop(rnd, items[1..], intervalD, i + 1,
        ProjAcc(acc.per + [PerItem(i + 1, bookD, audD, taintPct, projAmt)],
          nextRaw, acc.rejIdx))
    else
      ProjLoop(rnd, items[1..], intervalD, i + 1,
        ProjAcc(acc.per, acc.projRaw, acc.rejIdx + [i]))
}

function ProjAccOf(inp: JVal, rnd: real -> RVal): ProjAcc {
  var items := JGet(inp, "sampled_items");
  var intervalD := Dbl(rnd, JGet(inp, "sampling_interval"));
  if items.JArr? then
    ProjLoop(rnd, items.xs, intervalD, 0, ProjAcc([], K0(), []))
  else ProjAcc([], K0(), [])
}

function ItemRejWarnings(xs: seq<int>): seq<string>
  decreases |xs|
{
  var reason := "book_amount must be a positive number and audited_amount a non-negative number";
  if |xs| == 0 then []
  else ["sampled_items[" + IntStr(xs[0]) + "]: " + reason] + ItemRejWarnings(xs[1..])
}

// ---------- 3. Benford first-digit screen ----------

function AppOf(inp: JVal): App {
  var v := JGet(inp, "applicability_declared");
  if v.JMissing? then AppAbsent
  else if v.JBool? then (if v.b then AppTrue else AppFalse)
  else AppBad
}

function BenfordInitRejects(inp: JVal): seq<Rej> {
  var amt := JGet(inp, "amounts");
  var mm := JGet(inp, "mad_min_count");
  var app := JGet(inp, "applicability_declared");
  var xs0 := AddRej(!(amt.JArr? && |amt.xs| > 0), "amounts",
    "absent, not an array, or empty", []);
  var xs1 := AddRej(!mm.JMissing? && !(SafeIntV(mm) && mm.r > 0.0), "mad_min_count",
    "present but not a positive safe integer", xs0);
  AddRej(!app.JMissing? && !app.JBool?, "applicability_declared",
    "present but not a boolean", xs1)
}

function MadMinCountV(inp: JVal): int {
  var mm := JGet(inp, "mad_min_count");
  if mm.JMissing? then 1000
  else if SafeIntV(mm) && mm.r > 0.0 then mm.r.Floor
  else 1000
}

function FirstSig(s: string): int
  decreases |s|
{
  if |s| == 0 then 0
  else if (s[0] as int) >= 49 && (s[0] as int) <= 57 then (s[0] as int) - 48
  else FirstSig(s[1..])
}

function IncCount(c: Counts, d: int): Counts {
  if d == 1 then Counts(c.c1 + 1, c.c2, c.c3, c.c4, c.c5, c.c6, c.c7, c.c8, c.c9)
  else if d == 2 then Counts(c.c1, c.c2 + 1, c.c3, c.c4, c.c5, c.c6, c.c7, c.c8, c.c9)
  else if d == 3 then Counts(c.c1, c.c2, c.c3 + 1, c.c4, c.c5, c.c6, c.c7, c.c8, c.c9)
  else if d == 4 then Counts(c.c1, c.c2, c.c3, c.c4 + 1, c.c5, c.c6, c.c7, c.c8, c.c9)
  else if d == 5 then Counts(c.c1, c.c2, c.c3, c.c4, c.c5 + 1, c.c6, c.c7, c.c8, c.c9)
  else if d == 6 then Counts(c.c1, c.c2, c.c3, c.c4, c.c5, c.c6 + 1, c.c7, c.c8, c.c9)
  else if d == 7 then Counts(c.c1, c.c2, c.c3, c.c4, c.c5, c.c6, c.c7 + 1, c.c8, c.c9)
  else if d == 8 then Counts(c.c1, c.c2, c.c3, c.c4, c.c5, c.c6, c.c7, c.c8 + 1, c.c9)
  else Counts(c.c1, c.c2, c.c3, c.c4, c.c5, c.c6, c.c7, c.c8, c.c9 + 1)
}

function CountAt(c: Counts, d: int): int {
  if d == 1 then c.c1
  else if d == 2 then c.c2
  else if d == 3 then c.c3
  else if d == 4 then c.c4
  else if d == 5 then c.c5
  else if d == 6 then c.c6
  else if d == 7 then c.c7
  else if d == 8 then c.c8
  else c.c9
}

function ScanLoop(xs: seq<JVal>, acc: Scan): Scan
  decreases |xs|
{
  if |xs| == 0 then acc
  else
    var v := xs[0];
    if !IsPos(v) then
      ScanLoop(xs[1..], Scan(acc.counts, acc.usable, acc.rejected + 1))
    else
      var d := FirstSig(v.txt);
      if d == 0 then
        ScanLoop(xs[1..], Scan(acc.counts, acc.usable, acc.rejected + 1))
      else
        ScanLoop(xs[1..], Scan(IncCount(acc.counts, d), acc.usable + 1, acc.rejected))
}

function ScanOf(inp: JVal): Scan {
  var amt := JGet(inp, "amounts");
  var zero := Counts(0, 0, 0, 0, 0, 0, 0, 0, 0);
  if amt.JArr? then ScanLoop(amt.xs, Scan(zero, 0, 0))
  else Scan(zero, 0, 0)
}

function ChiLoop(rnd: real -> RVal, c: Counts, usable: int, d: int,
  left: nat, acc: Num): Num
  decreases left
{
  if left == 0 then acc
  else
    var cnt := CountAt(c, d);
    var expected := Mul(rnd, RD(rnd, IR(usable)), P(rnd, d));
    var diff := Sub(rnd, RD(rnd, IR(cnt)), expected);
    var term := Div(rnd, Mul(rnd, diff, diff), expected);
    var next := Add(rnd, acc, term);
    ChiLoop(rnd, c, usable, d + 1, left - 1, next)
}

function ChiStatistic(inp: JVal, rnd: real -> RVal): Num {
  var s := ScanOf(inp);
  R6(rnd, ChiLoop(rnd, s.counts, s.usable, 1, 9, K0()))
}

function AbsGap(rnd: real -> RVal, c: Counts, usable: int, d: int): Num {
  var ratio := Div(rnd, RD(rnd, IR(CountAt(c, d))), RD(rnd, IR(usable)));
  AbsNum(rnd, Sub(rnd, ratio, P(rnd, d)))
}

function MadLoop(rnd: real -> RVal, c: Counts, usable: int, d: int,
  left: nat, acc: Num): Num
  decreases left
{
  if left == 0 then acc
  else
    var next := Add(rnd, acc, AbsGap(rnd, c, usable, d));
    MadLoop(rnd, c, usable, d + 1, left - 1, next)
}

function MadR6(inp: JVal, rnd: real -> RVal): Num {
  var s := ScanOf(inp);
  var sum := MadLoop(rnd, s.counts, s.usable, 1, 9, K0());
  R6(rnd, Div(rnd, sum, K9()))
}

function MadM(inp: JVal, rnd: real -> RVal): int {
  var s := ScanOf(inp);
  var sum := MadLoop(rnd, s.counts, s.usable, 1, 9, K0());
  JsRoundInt(Mul(rnd, Div(rnd, sum, K9()), K1e6()))
}

function MadText(inp: JVal, rnd: real -> RVal): string {
  Fmt6Int(MadM(inp, rnd))
}

function DeviationBool(inp: JVal, rnd: real -> RVal): bool {
  NumGt(ChiStatistic(inp, rnd), CritDbl(rnd))
}

function MadBandOf(inp: JVal, rnd: real -> RVal): string {
  var s := ScanOf(inp);
  if s.usable < MadMinCountV(inp) then "NOT_EVALUATED"
  else if AppOf(inp) == AppAbsent then "NOT_EVALUATED"
  else if AppOf(inp) == AppFalse then "NOT_EVALUATED"
  else if NumLt(MadR6(inp, rnd), CutClose(rnd)) then "CLOSE_CONFORMITY"
  else if NumLt(MadR6(inp, rnd), CutAcceptable(rnd)) then "ACCEPTABLE_CONFORMITY"
  else if NumLt(MadR6(inp, rnd), CutMarginal(rnd)) then "MARGINALLY_ACCEPTABLE"
  else "NONCONFORMITY"
}

// ---------- shape and predicates ----------

function ShapeOf(inp: JVal): Shape {
  var mk := MethodKind(inp);
  if mk == 0 then SMethod
  else if mk == 1 then
    if SizingRefused(inp) then SSizingRej else SSizingOk
  else if mk == 2 then
    if |ProjInitRejects(inp)| > 0 then SProjRej
    else
      var items := JGet(inp, "sampled_items");
      if ProjValidCount(items.xs) == 0 then SProjAllRej else SProjOk
  else
    if |BenfordInitRejects(inp)| > 0 then SBenfordRej
    else if ScanOf(inp).usable == 0 then SBenfordZero
    else SBenfordOk
}

function IsMethodReject(inp: JVal): bool { ShapeOf(inp) == SMethod }
function IsSizingRej(inp: JVal): bool { ShapeOf(inp) == SSizingRej }
function IsSizingOk(inp: JVal): bool { ShapeOf(inp) == SSizingOk }
function IsProjRej(inp: JVal): bool { ShapeOf(inp) == SProjRej }
function IsProjAllRej(inp: JVal): bool { ShapeOf(inp) == SProjAllRej }
function IsProjOk(inp: JVal): bool { ShapeOf(inp) == SProjOk }
function IsBenfordRej(inp: JVal): bool { ShapeOf(inp) == SBenfordRej }
function IsBenfordZero(inp: JVal): bool { ShapeOf(inp) == SBenfordZero }
function IsBenfordOk(inp: JVal): bool { ShapeOf(inp) == SBenfordOk }
function IsBenfordShape(inp: JVal): bool {
  IsBenfordRej(inp) || IsBenfordZero(inp) || IsBenfordOk(inp)
}
function IsProjectionShape(inp: JVal): bool {
  IsProjRej(inp) || IsProjAllRej(inp) || IsProjOk(inp)
}
function IsRejected(inp: JVal): bool {
  IsMethodReject(inp) || IsSizingRej(inp) || IsProjRej(inp) ||
    IsProjAllRej(inp) || IsBenfordRej(inp) || IsBenfordZero(inp)
}
function FixedTrace(inp: JVal): bool {
  IsMethodReject(inp) || IsProjAllRej(inp) || IsBenfordZero(inp)
}
function FixedWarnings(inp: JVal): bool {
  IsMethodReject(inp) || IsBenfordZero(inp)
}

function MadReasonBelow(inp: JVal): bool {
  IsBenfordOk(inp) && ScanOf(inp).usable < MadMinCountV(inp)
}
function MadReasonNotDeclared(inp: JVal): bool {
  IsBenfordOk(inp) && ScanOf(inp).usable >= MadMinCountV(inp) &&
    AppOf(inp) == AppAbsent
}
function MadReasonFalse(inp: JVal): bool {
  IsBenfordOk(inp) && ScanOf(inp).usable >= MadMinCountV(inp) &&
    AppOf(inp) == AppFalse
}
function MadReasonNone(inp: JVal): bool {
  IsBenfordOk(inp) && ScanOf(inp).usable >= MadMinCountV(inp) &&
    AppOf(inp) == AppTrue
}
function MadAppAbsent(inp: JVal): bool {
  IsBenfordOk(inp) && AppOf(inp) == AppAbsent
}
function MadAppDeclared(inp: JVal): bool {
  IsBenfordOk(inp) && AppOf(inp) == AppTrue
}
function MadAppFalse(inp: JVal): bool {
  IsBenfordOk(inp) && AppOf(inp) == AppFalse
}
function BandIs(inp: JVal, rnd: real -> RVal, b: string): bool {
  IsBenfordOk(inp) && MadBandOf(inp, rnd) == b
}

// ---------- rules for every output field ----------

function SampleSizeRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsSizingOk(inp) then SomeNum(SizingN(inp, rnd)) else NoNum
}

function SamplingIntervalRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsSizingOk(inp) then SomeNum(SizingInterval(inp, rnd))
  else if IsProjAllRej(inp) || IsProjOk(inp) then
    SomeNum(Dbl(rnd, JGet(inp, "sampling_interval")))
  else NoNum
}

function TolerableRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsSizingOk(inp) || IsSizingRej(inp) then
    var pm := JGet(inp, "performance_materiality");
    if IsNum(pm) && pm.r > 0.0 then SomeNum(Dbl(rnd, pm)) else NoNum
  else NoNum
}

function ConfidenceRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsProjAllRej(inp) || IsProjOk(inp) then
    SomeNum(Dbl(rnd, JGet(inp, "confidence_factor")))
  else NoNum
}

function ItemCountRule(inp: JVal): int {
  if IsBenfordShape(inp) then
    var amt := JGet(inp, "amounts");
    if amt.JArr? then |amt.xs| else 0
  else if IsProjectionShape(inp) then
    var items := JGet(inp, "sampled_items");
    if items.JArr? then |items.xs| else 0
  else 0
}

function UsableItemCountRule(inp: JVal): int {
  if IsProjOk(inp) || IsProjAllRej(inp) then
    var items := JGet(inp, "sampled_items");
    if items.JArr? then ProjValidCount(items.xs) else 0
  else 0
}

function PerItemRule(inp: JVal, rnd: real -> RVal): seq<PerItem> {
  if IsProjOk(inp) then ProjAccOf(inp, rnd).per else []
}

function ProjectedRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsProjOk(inp) then SomeNum(R2(rnd, ProjAccOf(inp, rnd).projRaw)) else NoNum
}

function BasicPrecisionValue(inp: JVal, rnd: real -> RVal): Num {
  var cf := Dbl(rnd, JGet(inp, "confidence_factor"));
  var iv := Dbl(rnd, JGet(inp, "sampling_interval"));
  R2(rnd, Mul(rnd, cf, iv))
}

function BasicPrecisionRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsProjAllRej(inp) || IsProjOk(inp) then
    SomeNum(BasicPrecisionValue(inp, rnd))
  else NoNum
}

function BasicNoteRule(inp: JVal): OptStr {
  if IsProjRej(inp) then
    OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance; not computable on rejected input")
  else if IsProjAllRej(inp) then
    OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance")
  else if IsProjOk(inp) then
    OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance added to the projected misstatement before comparison to tolerable misstatement")
  else OSNone
}

function UsableCountRule(inp: JVal): int {
  if IsBenfordOk(inp) then ScanOf(inp).usable else 0
}

function FirstCountsRule(inp: JVal): OptCounts {
  if IsBenfordRej(inp) then NoCounts
  else if IsBenfordZero(inp) then
    SomeCounts(Counts(0, 0, 0, 0, 0, 0, 0, 0, 0))
  else if IsBenfordOk(inp) then SomeCounts(ScanOf(inp).counts)
  else NoCounts
}

function ChiRule(inp: JVal, rnd: real -> RVal): OptNum {
  if IsBenfordOk(inp) then SomeNum(ChiStatistic(inp, rnd)) else NoNum
}

function DeviationFlagRule(inp: JVal, rnd: real -> RVal): OptBool {
  if IsBenfordOk(inp) then SomeBool(DeviationBool(inp, rnd)) else NoBool
}

function MadRule(inp: JVal, rnd: real -> RVal): OptStr {
  if IsBenfordOk(inp) then OSSome(MadText(inp, rnd)) else OSNone
}

function MadBandRule(inp: JVal, rnd: real -> RVal): OptStr {
  if IsBenfordOk(inp) then OSSome(MadBandOf(inp, rnd)) else OSNone
}

function MadReasonRule(inp: JVal): OptStr {
  if IsBenfordOk(inp) then
    var s := ScanOf(inp);
    if s.usable < MadMinCountV(inp) then OSSome("BELOW_MIN_COUNT")
    else if AppOf(inp) == AppAbsent then OSSome("APPLICABILITY_NOT_DECLARED")
    else if AppOf(inp) == AppFalse then OSSome("APPLICABILITY_DECLARED_FALSE")
    else OSNone
  else OSNone
}

function MadAppRule(inp: JVal): string {
  if IsBenfordOk(inp) then
    if AppOf(inp) == AppAbsent then "NOT_DECLARED"
    else if AppOf(inp) == AppTrue then "DECLARED_APPLICABLE"
    else if AppOf(inp) == AppFalse then "DECLARED_NOT_APPLICABLE"
    else ""
  else ""
}

function SizingTraceOk(inp: JVal, rnd: real -> RVal): string {
  var bv := JGet(inp, "book_value");
  var cf := JGet(inp, "confidence_factor");
  var pm := JGet(inp, "performance_materiality");
  var em := JGet(inp, "expected_misstatement");
  var den := Sub(rnd, Dbl(rnd, pm), Dbl(rnd, em));
  var n := SizingN(inp, rnd);
  var iv := SizingInterval(inp, rnd);
  NumTxt(bv) + " * " + NumTxt(cf) + " / " + Show(rnd, den) +
    " = " + Show(rnd, n) + "; interval = round(" + NumTxt(bv) + " / " +
    Show(rnd, n) + ") = " + Show(rnd, iv)
}

function SizingTraceRej(inp: JVal): string {
  var base := SizingBase(inp);
  if SizingFailClosed(inp) && |base| == 0 then
    "sizing refused: expected_misstatement " +
      NumTxt(JGet(inp, "expected_misstatement")) +
      " is not below performance_materiality " +
      NumTxt(JGet(inp, "performance_materiality")) +
      ", so the denominator performance_materiality - expected_misstatement is not positive"
  else "sizing refused: " + JoinErr(SizingRejects(inp))
}

function ProjAllTrace(): string {
  "projection refused: every sampled item was rejected (book_amount must be positive, audited_amount non-negative); nothing to project"
}

function ProjOkTrace(inp: JVal, rnd: real -> RVal): string {
  var items := JGet(inp, "sampled_items");
  var acc := ProjAccOf(inp, rnd);
  var proj := R2(rnd, acc.projRaw);
  var basic := BasicPrecisionValue(inp, rnd);
  IntStr(|acc.per|) + " of " + IntStr(if items.JArr? then |items.xs| else 0) +
    " sampled item(s) usable; projected misstatement = sum(taint * interval) = " +
    Show(rnd, proj) + "; basic precision = " +
    NumTxt(JGet(inp, "confidence_factor")) + " * " +
    NumTxt(JGet(inp, "sampling_interval")) + " = " + Show(rnd, basic)
}

function BenfordOkTrace(inp: JVal, rnd: real -> RVal): string {
  var s := ScanOf(inp);
  var amt := JGet(inp, "amounts");
  var statistic := ChiStatistic(inp, rnd);
  var dev := DeviationBool(inp, rnd);
  var madText := MadText(inp, rnd);
  var band := MadBandOf(inp, rnd);
  var reason := MadReasonRule(inp);
  var n := if amt.JArr? then |amt.xs| else 0;
  IntStr(s.usable) + " of " + IntStr(n) + " amount(s) usable; chi-square = " +
    Show(rnd, statistic) + " vs 15.507 (8 degrees of freedom, 5% level); observed first digits " +
    (if dev then "DEVIATE from" else "are CONSISTENT with") +
    " the Benford distribution; mean absolute deviation = " + madText +
    ", screening band " + band +
    (if reason.OSSome? then " (" + reason.s + ")" else "") +
    (if s.usable < 110 then
      "; small sample: fewer than 110 usable amounts leave every expected cell below 5, weakening the screen"
     else "")
}

function TraceRule(inp: JVal, rnd: real -> RVal): string {
  if IsMethodReject(inp) then
    "method absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen; nothing to compute"
  else if IsSizingRej(inp) then SizingTraceRej(inp)
  else if IsSizingOk(inp) then SizingTraceOk(inp, rnd)
  else if IsProjRej(inp) then "projection refused: " + JoinErr(ProjInitRejects(inp))
  else if IsProjAllRej(inp) then ProjAllTrace()
  else if IsProjOk(inp) then ProjOkTrace(inp, rnd)
  else if IsBenfordRej(inp) then "screen refused: " + JoinErr(BenfordInitRejects(inp))
  else if IsBenfordZero(inp) then
    "screen refused: no supplied amount yielded a usable first significant digit (all zero, negative, or non-numeric)"
  else BenfordOkTrace(inp, rnd)
}

function WarningsRule(inp: JVal): seq<string> {
  if IsMethodReject(inp) then
    ["method: absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen"]
  else if IsSizingRej(inp) then WarningList(SizingRejects(inp))
  else if IsSizingOk(inp) then []
  else if IsProjRej(inp) then WarningList(ProjInitRejects(inp))
  else if IsProjAllRej(inp) then ItemRejWarnings(ProjAccOfNoRnd(inp).rejIdx)
  else if IsProjOk(inp) then ItemRejWarnings(ProjAccOfNoRnd(inp).rejIdx)
  else if IsBenfordRej(inp) then WarningList(BenfordInitRejects(inp))
  else if IsBenfordZero(inp) then
    ["amounts: no usable positive amount with a first significant digit"]
  else
    var s := ScanOf(inp);
    if s.rejected > 0 then
      ["amounts: " + IntStr(s.rejected) +
        " supplied value(s) were zero, negative, or non-numeric and were excluded from the digit counts"]
    else []
}

// Warnings only need the indices of rejected items; item validity does not depend on rounding.
function ProjAccOfNoRnd(inp: JVal): ProjAcc {
  var items := JGet(inp, "sampled_items");
  if items.JArr? then
    ProjRejIdxLoop(items.xs, 0, [])
  else ProjAcc([], K0(), [])
}

function ProjRejIdxLoop(items: seq<JVal>, i: int, acc: seq<int>): ProjAcc
  decreases |items|
{
  if |items| == 0 then ProjAcc([], K0(), acc)
  else
    var raw := items[0];
    var b := JGet(raw, "book_amount");
    var a := JGet(raw, "audited_amount");
    if IsPos(b) && IsNonNeg(a) then
      ProjRejIdxLoop(items[1..], i + 1, acc)
    else
      ProjRejIdxLoop(items[1..], i + 1, acc + [i])
}

function OverallRule(inp: JVal, rnd: real -> RVal): string {
  if IsRejected(inp) then "INPUT_REJECTED"
  else if IsSizingOk(inp) then "SAMPLE_COMPUTED"
  else if IsProjOk(inp) then "PROJECTED"
  else if IsBenfordOk(inp) then
    if DeviationBool(inp, rnd) then "SCREENED_DEVIATES" else "SCREENED_CONSISTENT"
  else "INPUT_REJECTED"
}

// ---------- TwinCompute ----------

method TwinCompute(inp: JVal, rnd: real -> RVal) returns (o: Result)
  ensures o.shape == ShapeOf(inp)
  ensures o.sampleSize == SampleSizeRule(inp, rnd)
  ensures o.samplingInterval == SamplingIntervalRule(inp, rnd)
  ensures o.tolerableMisstatement == TolerableRule(inp, rnd)
  ensures o.confidenceFactor == ConfidenceRule(inp, rnd)
  ensures o.itemCount == ItemCountRule(inp)
  ensures o.usableItemCount == UsableItemCountRule(inp)
  ensures o.perItem == PerItemRule(inp, rnd)
  ensures o.projectedMisstatement == ProjectedRule(inp, rnd)
  ensures o.basicPrecision == BasicPrecisionRule(inp, rnd)
  ensures o.usableCount == UsableCountRule(inp)
  ensures o.firstDigitCounts == FirstCountsRule(inp)
  ensures o.chiSquareStatistic == ChiRule(inp, rnd)
  ensures o.criticalValue == 15.507
  ensures o.deviationFlag == DeviationFlagRule(inp, rnd)
  ensures MadReasonBelow(inp) ==> o.madReason == OSSome("BELOW_MIN_COUNT")
  ensures MadReasonNotDeclared(inp) ==> o.madReason == OSSome("APPLICABILITY_NOT_DECLARED")
  ensures MadReasonFalse(inp) ==> o.madReason == OSSome("APPLICABILITY_DECLARED_FALSE")
  ensures MadReasonNone(inp) ==> o.madReason == OSNone
  ensures IsBenfordOk(inp) ==> o.madMinCount == MadMinCountV(inp)
  ensures MadAppAbsent(inp) ==> o.madApplicability == "NOT_DECLARED"
  ensures MadAppDeclared(inp) ==> o.madApplicability == "DECLARED_APPLICABLE"
  ensures MadAppFalse(inp) ==> o.madApplicability == "DECLARED_NOT_APPLICABLE"
  ensures BandIs(inp, rnd, "NOT_EVALUATED") ==> o.madBand == OSSome("NOT_EVALUATED")
  ensures BandIs(inp, rnd, "CLOSE_CONFORMITY") ==> o.madBand == OSSome("CLOSE_CONFORMITY")
  ensures BandIs(inp, rnd, "ACCEPTABLE_CONFORMITY") ==> o.madBand == OSSome("ACCEPTABLE_CONFORMITY")
  ensures BandIs(inp, rnd, "MARGINALLY_ACCEPTABLE") ==> o.madBand == OSSome("MARGINALLY_ACCEPTABLE")
  ensures BandIs(inp, rnd, "NONCONFORMITY") ==> o.madBand == OSSome("NONCONFORMITY")
  ensures (IsBenfordRej(inp) || IsBenfordZero(inp)) ==> o.madBand == OSNone
  ensures (IsBenfordRej(inp) || IsBenfordZero(inp)) ==> o.mad == OSNone
  ensures IsBenfordOk(inp) ==> o.mad == OSSome(MadText(inp, rnd))
  ensures IsRejected(inp) ==> o.overall == "INPUT_REJECTED"
  ensures IsSizingOk(inp) ==> o.overall == "SAMPLE_COMPUTED"
  ensures IsProjOk(inp) ==> o.overall == "PROJECTED"
  ensures IsBenfordOk(inp) && DeviationBool(inp, rnd) ==> o.overall == "SCREENED_DEVIATES"
  ensures IsBenfordOk(inp) && !DeviationBool(inp, rnd) ==> o.overall == "SCREENED_CONSISTENT"
  ensures IsMethodReject(inp) ==> o.trace == "method absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen; nothing to compute"
  ensures IsProjAllRej(inp) ==> o.trace == "projection refused: every sampled item was rejected (book_amount must be positive, audited_amount non-negative); nothing to project"
  ensures IsBenfordZero(inp) ==> o.trace == "screen refused: no supplied amount yielded a usable first significant digit (all zero, negative, or non-numeric)"
  ensures !FixedTrace(inp) ==> o.trace == TraceRule(inp, rnd)
  ensures IsMethodReject(inp) ==> o.warnings == ["method: absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen"]
  ensures IsBenfordZero(inp) ==> o.warnings == ["amounts: no usable positive amount with a first significant digit"]
  ensures !FixedWarnings(inp) ==> o.warnings == WarningsRule(inp)
  ensures IsProjRej(inp) ==> o.basicPrecisionNote == OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance; not computable on rejected input")
  ensures IsProjAllRej(inp) ==> o.basicPrecisionNote == OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance")
  ensures IsProjOk(inp) ==> o.basicPrecisionNote == OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance added to the projected misstatement before comparison to tolerable misstatement")
{
  o := Result(
    ShapeOf(inp),
    SampleSizeRule(inp, rnd),
    SamplingIntervalRule(inp, rnd),
    TolerableRule(inp, rnd),
    ConfidenceRule(inp, rnd),
    ItemCountRule(inp),
    UsableItemCountRule(inp),
    PerItemRule(inp, rnd),
    ProjectedRule(inp, rnd),
    BasicPrecisionRule(inp, rnd),
    BasicNoteRule(inp),
    UsableCountRule(inp),
    FirstCountsRule(inp),
    ChiRule(inp, rnd),
    15.507,
    DeviationFlagRule(inp, rnd),
    MadRule(inp, rnd),
    MadBandRule(inp, rnd),
    MadReasonRule(inp),
    MadMinCountV(inp),
    MadAppRule(inp),
    TraceRule(inp, rnd),
    OverallRule(inp, rnd),
    WarningsRule(inp)
  );
}

method TwinComputeFull(inp: JVal, rnd: real -> RVal) returns (o: Result) {
  o := TwinCompute(inp, rnd);
}

method AssertSpec(inp: JVal, rnd: real -> RVal) {
  hide *;
  var o := TwinCompute(inp, rnd);
  assert o.shape == ShapeOf(inp);
  assert o.sampleSize == SampleSizeRule(inp, rnd);
  assert o.samplingInterval == SamplingIntervalRule(inp, rnd);
  assert o.tolerableMisstatement == TolerableRule(inp, rnd);
  assert o.confidenceFactor == ConfidenceRule(inp, rnd);
  assert o.itemCount == ItemCountRule(inp);
  assert o.usableItemCount == UsableItemCountRule(inp);
  assert o.perItem == PerItemRule(inp, rnd);
  assert o.projectedMisstatement == ProjectedRule(inp, rnd);
  assert o.basicPrecision == BasicPrecisionRule(inp, rnd);
  assert o.usableCount == UsableCountRule(inp);
  assert o.firstDigitCounts == FirstCountsRule(inp);
  assert o.chiSquareStatistic == ChiRule(inp, rnd);
  assert o.criticalValue == 15.507;
  assert o.deviationFlag == DeviationFlagRule(inp, rnd);
  assert MadReasonBelow(inp) ==> o.madReason == OSSome("BELOW_MIN_COUNT");
  assert MadReasonNotDeclared(inp) ==> o.madReason == OSSome("APPLICABILITY_NOT_DECLARED");
  assert MadReasonFalse(inp) ==> o.madReason == OSSome("APPLICABILITY_DECLARED_FALSE");
  assert MadReasonNone(inp) ==> o.madReason == OSNone;
  assert IsBenfordOk(inp) ==> o.madMinCount == MadMinCountV(inp);
  assert MadAppAbsent(inp) ==> o.madApplicability == "NOT_DECLARED";
  assert MadAppDeclared(inp) ==> o.madApplicability == "DECLARED_APPLICABLE";
  assert MadAppFalse(inp) ==> o.madApplicability == "DECLARED_NOT_APPLICABLE";
  assert BandIs(inp, rnd, "NOT_EVALUATED") ==> o.madBand == OSSome("NOT_EVALUATED");
  assert BandIs(inp, rnd, "CLOSE_CONFORMITY") ==> o.madBand == OSSome("CLOSE_CONFORMITY");
  assert BandIs(inp, rnd, "ACCEPTABLE_CONFORMITY") ==> o.madBand == OSSome("ACCEPTABLE_CONFORMITY");
  assert BandIs(inp, rnd, "MARGINALLY_ACCEPTABLE") ==> o.madBand == OSSome("MARGINALLY_ACCEPTABLE");
  assert BandIs(inp, rnd, "NONCONFORMITY") ==> o.madBand == OSSome("NONCONFORMITY");
  assert (IsBenfordRej(inp) || IsBenfordZero(inp)) ==> o.madBand == OSNone;
  assert (IsBenfordRej(inp) || IsBenfordZero(inp)) ==> o.mad == OSNone;
  assert IsBenfordOk(inp) ==> o.mad == OSSome(MadText(inp, rnd));
  assert IsRejected(inp) ==> o.overall == "INPUT_REJECTED";
  assert IsSizingOk(inp) ==> o.overall == "SAMPLE_COMPUTED";
  assert IsProjOk(inp) ==> o.overall == "PROJECTED";
  assert IsBenfordOk(inp) && DeviationBool(inp, rnd) ==> o.overall == "SCREENED_DEVIATES";
  assert IsBenfordOk(inp) && !DeviationBool(inp, rnd) ==> o.overall == "SCREENED_CONSISTENT";
  assert IsMethodReject(inp) ==> o.trace == "method absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen; nothing to compute";
  assert IsProjAllRej(inp) ==> o.trace == "projection refused: every sampled item was rejected (book_amount must be positive, audited_amount non-negative); nothing to project";
  assert IsBenfordZero(inp) ==> o.trace == "screen refused: no supplied amount yielded a usable first significant digit (all zero, negative, or non-numeric)";
  assert !FixedTrace(inp) ==> o.trace == TraceRule(inp, rnd);
  assert IsMethodReject(inp) ==> o.warnings == ["method: absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen"];
  assert IsBenfordZero(inp) ==> o.warnings == ["amounts: no usable positive amount with a first significant digit"];
  assert !FixedWarnings(inp) ==> o.warnings == WarningsRule(inp);
  assert IsProjRej(inp) ==> o.basicPrecisionNote == OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance; not computable on rejected input");
  assert IsProjAllRej(inp) ==> o.basicPrecisionNote == OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance");
  assert IsProjOk(inp) ==> o.basicPrecisionNote == OSSome("basic precision = confidence_factor * sampling_interval, the zero-misstatement reliability allowance added to the projected misstatement before comparison to tolerable misstatement");
}

// ---------- real examples ----------

function MethodInput(): JVal {
  JObj(["method", "book_value", "performance_materiality", "expected_misstatement", "confidence_factor"],
    [JStr("attribute_sampling"), JNum(5000000.0, "5000000"), JNum(250000.0, "250000"),
     JNum(50000.0, "50000"), JNum(3.0, "3")])
}

lemma ExampleMethodNotRecognized(rnd: real -> RVal)
  ensures ShapeOf(MethodInput()) == SMethod
  ensures TraceRule(MethodInput(), rnd) ==
    "method absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen; nothing to compute"
  ensures WarningsRule(MethodInput()) ==
    ["method: absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen"]
  ensures OverallRule(MethodInput(), rnd) == "INPUT_REJECTED"
{
  var b := MethodInput();
  assert JGet(b, "method") == JStr("attribute_sampling");
  assert TrimJ("attribute_sampling") == "attribute_sampling";
  assert MethodKind(b) == 0;
  assert IsMethodReject(b);
  assert TraceRule(b, rnd) ==
    "method absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen; nothing to compute";
  assert WarningsRule(b) ==
    ["method: absent or not one of monetary_unit_sampling, misstatement_projection, benford_screen"];
}

function ZeroAmountsInput(): JVal {
  JObj(["method", "amounts"],
    [JStr("benford_screen"), JArr([JNum(0.0, "0"), JNum(-1.0, "-1"), JStr("x")])])
}

lemma ExampleBenfordNoUsableAmounts(rnd: real -> RVal)
  ensures ShapeOf(ZeroAmountsInput()) == SBenfordZero
  ensures TraceRule(ZeroAmountsInput(), rnd) ==
    "screen refused: no supplied amount yielded a usable first significant digit (all zero, negative, or non-numeric)"
  ensures WarningsRule(ZeroAmountsInput()) ==
    ["amounts: no usable positive amount with a first significant digit"]
  ensures OverallRule(ZeroAmountsInput(), rnd) == "INPUT_REJECTED"
{
  var b := ZeroAmountsInput();
  assert JGet(b, "amounts") == JArr([JNum(0.0, "0"), JNum(-1.0, "-1"), JStr("x")]);
  assert JGet(b, "mad_min_count") == JMissing;
  assert JGet(b, "applicability_declared") == JMissing;
  assert TrimJ("benford_screen") == "benford_screen";
  assert MethodKind(b) == 3;
  assert BenfordInitRejects(b) == [];
  assert ScanOf(b) == Scan(Counts(0, 0, 0, 0, 0, 0, 0, 0, 0), 0, 3);
  assert IsBenfordZero(b);
  assert TraceRule(b, rnd) ==
    "screen refused: no supplied amount yielded a usable first significant digit (all zero, negative, or non-numeric)";
  assert WarningsRule(b) ==
    ["amounts: no usable positive amount with a first significant digit"];
}
