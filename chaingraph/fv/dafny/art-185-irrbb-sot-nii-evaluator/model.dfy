// Dafny model of compute() for the net interest income supervisory outlier test.
// Inputs are JSON values; an absent value is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: a number is read as the decimal that String() prints for it, and a
// number written as text is read as that decimal. Values too large for the tool give Infinity and
// values too small give 0, as Number() does. Figures beyond 9007199254740991 are Outside.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JNonFinite(n: Num) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Num = Fin(r: real) | PInf | NInf | NaN

// The tool throws (Rejected), the input is not covered (Outside), or the six output fields.
datatype Out = Rejected | Outside | Result(worst: real, projected: real, pct: real, threshold: real, thresholdSet: bool, outlier: bool)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- The model ----

// g(v): Number(v) when that is finite, otherwise 0 (an absent value is undefined, which is NaN).
function Coerce(v: Opt): real {
  if v.None? then 0.0
  else var n := JsNumber(v.v); if n.Fin? then n.r else 0.0
}

predicate Big(x: real) { x > 9007199254740991.0 || x < -9007199254740991.0 }

function Compute(pp: Opt): Out {
  if pp.None? || pp.v.JNull? then Rejected
  else
    var shock := Get(pp.v, U("nii_shock"));
    var base := Get(pp.v, U("baseline"));
    if shock == Some(JNull) || base == Some(JNull) then Rejected
    else
      var sh := if shock.None? then JObj([]) else shock.v;
      var bs := if base.None? then JObj([]) else base.v;
      var up := Coerce(Get(sh, U("delta_nii_parallel_up")));
      var down := Coerce(Get(sh, U("delta_nii_parallel_down")));
      var nii := Coerce(Get(bs, U("projected_nii")));
      var thr := Coerce(Get(bs, U("sot_nii_threshold_pct")));
      var worst := if up < down then up else down;
      var decline := if worst < 0.0 then -worst else 0.0;
      var pct := if nii > 0.0 then ((decline / nii * 10000.0 + 0.5).Floor as real) / 100.0 else 0.0;
      var tset := thr > 0.0;
      var outlier := tset && nii > 0.0 && decline * 100.0 > thr * nii;
      if Big(up) || Big(down) || Big(nii) || Big(thr) || (nii > 0.0 && decline * 10000.0 / nii > 9007199254740991.0) then Outside
      else Result(worst, nii, pct, thr, tset, outlier)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Rejected? <==> (pp.None? || pp.v.JNull? || Get(pp.v, U("nii_shock")) == Some(JNull) || Get(pp.v, U("baseline")) == Some(JNull))
  ensures o.Outside? <==> !(pp.None? || pp.v.JNull? || Get(pp.v, U("nii_shock")) == Some(JNull) || Get(pp.v, U("baseline")) == Some(JNull)) && (Big(ShockRead(pp, U("delta_nii_parallel_up"))) || Big(ShockRead(pp, U("delta_nii_parallel_down"))) || Big(BaseRead(pp, U("projected_nii"))) || Big(BaseRead(pp, U("sot_nii_threshold_pct"))) || (BaseRead(pp, U("projected_nii")) > 0.0 && Decline(if ShockRead(pp, U("delta_nii_parallel_up")) <= ShockRead(pp, U("delta_nii_parallel_down")) then ShockRead(pp, U("delta_nii_parallel_up")) else ShockRead(pp, U("delta_nii_parallel_down"))) * 10000.0 / BaseRead(pp, U("projected_nii")) > 9007199254740991.0))
  ensures o.Result? ==> o.worst == (if ShockRead(pp, U("delta_nii_parallel_up")) <= ShockRead(pp, U("delta_nii_parallel_down")) then ShockRead(pp, U("delta_nii_parallel_up")) else ShockRead(pp, U("delta_nii_parallel_down")))
  ensures o.Result? ==> o.projected == BaseRead(pp, U("projected_nii"))
  ensures o.Result? ==> o.threshold == BaseRead(pp, U("sot_nii_threshold_pct"))
  ensures o.Result? ==> (o.thresholdSet <==> o.threshold > 0.0)
  ensures o.Result? ==> (o.outlier <==> o.thresholdSet && o.projected > 0.0 && Decline(o.worst) * 100.0 > o.threshold * o.projected)
  ensures o.Result? && o.projected <= 0.0 ==> o.pct == 0.0
  ensures o.Result? && o.projected > 0.0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0
  ensures o.Result? && o.projected > 0.0 ==> o.pct * 100.0 - 0.5 <= Decline(o.worst) * 10000.0 / o.projected < o.pct * 100.0 + 0.5
{
  o := Compute(pp);
  if o.Result? && o.projected > 0.0 { Regroup(Decline(o.worst), o.projected); HalfUpBounds(Decline(o.worst) / o.projected * 10000.0, Decline(o.worst) * 10000.0 / o.projected); }
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Outside? <==> !(pp.None? || pp.v.JNull? || Get(pp.v, U("nii_shock")) == Some(JNull) || Get(pp.v, U("baseline")) == Some(JNull)) && (Big(ShockRead(pp, U("delta_nii_parallel_up"))) || Big(ShockRead(pp, U("delta_nii_parallel_down"))) || Big(BaseRead(pp, U("projected_nii"))) || Big(BaseRead(pp, U("sot_nii_threshold_pct"))) || (BaseRead(pp, U("projected_nii")) > 0.0 && Decline(if ShockRead(pp, U("delta_nii_parallel_up")) <= ShockRead(pp, U("delta_nii_parallel_down")) then ShockRead(pp, U("delta_nii_parallel_up")) else ShockRead(pp, U("delta_nii_parallel_down"))) * 10000.0 / BaseRead(pp, U("projected_nii")) > 9007199254740991.0));
  assert o.Rejected? <==> (pp.None? || pp.v.JNull? || Get(pp.v, U("nii_shock")) == Some(JNull) || Get(pp.v, U("baseline")) == Some(JNull));
  assert o.Result? ==> o.worst == (if ShockRead(pp, U("delta_nii_parallel_up")) <= ShockRead(pp, U("delta_nii_parallel_down")) then ShockRead(pp, U("delta_nii_parallel_up")) else ShockRead(pp, U("delta_nii_parallel_down")));
  assert o.Result? ==> o.projected == BaseRead(pp, U("projected_nii"));
  assert o.Result? ==> o.threshold == BaseRead(pp, U("sot_nii_threshold_pct"));
  assert o.Result? ==> (o.thresholdSet <==> o.threshold > 0.0);
  assert o.Result? ==> (o.outlier <==> o.thresholdSet && o.projected > 0.0 && Decline(o.worst) * 100.0 > o.threshold * o.projected);
  assert o.Result? && o.projected <= 0.0 ==> o.pct == 0.0;
  assert o.Result? && o.projected > 0.0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0;
  assert o.Result? && o.projected > 0.0 ==> o.pct * 100.0 - 0.5 <= Decline(o.worst) * 10000.0 / o.projected < o.pct * 100.0 + 0.5;
}

// ---- Specification helpers (separate from the model's functions) ----

// The value the kernel reads for one field: a finite Number() of it, and 0 for anything else.
function SpecNumber(x: Opt): real {
  match x
  case None => 0.0
  case Some(j) => match JsNumber(j) case Fin(r) => r case PInf => 0.0 case NInf => 0.0 case NaN => 0.0
}
// A field of nii_shock (an absent nii_shock reads as {}; a text, number, list or flag has no such field).
function ShockRead(pp: Opt, k: seq<int>): real {
  if pp.Some? && pp.v.JObj? && Get(pp.v, U("nii_shock")).Some? then SpecNumber(Get(Get(pp.v, U("nii_shock")).v, k)) else 0.0
}
function BaseRead(pp: Opt, k: seq<int>): real {
  if pp.Some? && pp.v.JObj? && Get(pp.v, U("baseline")).Some? then SpecNumber(Get(Get(pp.v, U("baseline")).v, k)) else 0.0
}
// The size of a fall: 0 for a rise.
function Decline(w: real): real { if w >= 0.0 then 0.0 else 0.0 - w }

// ---- Shared definitions: JavaScript property reads and Number() ----

// obj.key for a JSON value: only an object has these keys (JSON.parse keeps the last copy of a key).
function Get(x: J, key: seq<int>): Opt {
  if x.JObj? then Lookup(x.o, key) else None
}
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[|ps| - 1].0 == key then Some(ps[|ps| - 1].1) else Lookup(ps[..|ps| - 1], key)
}

// Number(v) for a JSON value.
function JsNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JNonFinite(n) => n
  case JStr(s) => Bound(StringToNumber(s))
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then Bound(ArrElemToNumber(a[0])) else NaN
}
// Number(String(x)) for the single element of a list (a nested list joins with ",", null becomes "").
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JNonFinite(n) => n
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
function Pow2(n: nat): nat { if n == 0 then 1 else 2 * Pow2(n - 1) }
lemma Pow2Pos(n: nat) ensures Pow2(n) >= 1 { }

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}

function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }

datatype Opt2 = None2 | Some2(x: real)
// Unsigned decimal such as "12.5" or ".5" or "5."; None2 when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
// Unsigned decimal with an optional exponent, or Infinity.
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }

// Number(text): the exact decimal value, before rounding to a double.
function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}

// Number() overflows to Infinity at 2^1024 - 2^970 and underflows to 0 at or below 2^-1075.
function Bound(n: Num): Num {
  match n
  case Fin(r) =>
    var a := if r < 0.0 then -r else r;
    Pow2Pos(1024); Pow2Pos(970); Pow2Pos(1075);
    if a >= (Pow2(1024) - Pow2(970)) as real then (if r < 0.0 then NInf else PInf)
    else if a <= 1.0 / Pow2(1075) as real then Fin(0.0) else n
  case other => other
}

lemma Regroup(a: real, n: real)
  requires n > 0.0
  ensures a / n * 10000.0 == a * 10000.0 / n
{
  assert (a / n) * n == a;
}

// Math.round(x) / 100 as floor(x + 1/2) / 100 lies within half a hundredth of x / 100.
lemma HalfUpBounds(x: real, y: real)
  requires x == y
  ensures ((x + 0.5).Floor as real / 100.0) * 100.0 == (x + 0.5).Floor as real
  ensures (x + 0.5).Floor as real - 0.5 <= y < (x + 0.5).Floor as real + 0.5
{
}

// ---- Witness lemmas ----

// The published case: a decline of 50,040 on NII of 1,000,000 is 5.004%, above a 5% threshold,
// so it is an outlier although the shown percentage rounds to 5.
lemma WitnessRoundedPercentStillBreaches()
  ensures Compute(Some(JObj([(U("nii_shock"), JObj([(U("delta_nii_parallel_up"), JNum(10000.0)), (U("delta_nii_parallel_down"), JNum(-50040.0))])),
    (U("baseline"), JObj([(U("projected_nii"), JNum(1000000.0)), (U("sot_nii_threshold_pct"), JNum(5.0))]))])))
    == Result(-50040.0, 1000000.0, 5.0, 5.0, true, true)
{
  var w := 50040.0 / 1000000.0 * 10000.0 + 0.5;
  assert w == 500.9;
  assert w.Floor == 500;
}

// A missing baseline reads as {}: no threshold and no NII, so no percentage and no outlier,
// while a flag in nii_shock reads as 1 and the worst change is the smaller one.
lemma WitnessMissingBaseline()
  ensures Compute(Some(JObj([(U("nii_shock"), JObj([(U("delta_nii_parallel_up"), JBool(true)), (U("delta_nii_parallel_down"), JNum(-3.0))]))])))
    == Result(-3.0, 0.0, 0.0, 0.0, false, false)
{
}

// A null baseline makes the kernel throw.
lemma WitnessNullBaseline()
  ensures Compute(Some(JObj([(U("baseline"), JNull)]))) == Rejected
{
}
