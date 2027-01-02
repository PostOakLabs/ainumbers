// Dafny model of compute() for art-516-daily-reconciliation-attestation.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact: each input number is a double and the driver passes its exact value. The kernel adds
// whole numbers in doubles, which is exact up to 2^53; the model adds them exactly (see the notes on rounding).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AInt(i: int)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: J)
datatype Bucket = Bucket(count: int, total: int)
datatype Exc = Exc(id: seq<int>, reason: seq<int>, odate: MText, amount: int, display: seq<int>, age: MInt, aged: bool)
datatype Van = Van(id: seq<int>, reason: seq<int>, odate: MText)
datatype Doc = Doc(id: seq<int>, reason: seq<int>)
datatype Res = NotFound | Found(reason: MText)
datatype Out = Out(recDate: MText, asOf: MText, currency: seq<int>, tol: MInt, declCount: int, declTotal: int, declTotalDisp: seq<int>,
  matched: Bucket, unmatched: Bucket, partial: Bucket, recCount: int, recValue: int, recValueDisp: seq<int>, countBreak: int,
  valueBreak: int, valueBreakDisp: seq<int>, countComplete: bool, valueComplete: bool, complete: bool, excCount: int,
  exceptions: seq<Exc>, agedCount: int, contVerifiable: bool, priorCount: int, vanishedCount: int, vanished: seq<Van>,
  docs: seq<Doc>, unexTotal: int, unexDiff: int, unexDiffDisp: seq<int>, hasUnex: bool, attested: bool, rejected: seq<Rej>,
  rationale: seq<seq<int>>, note: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// A property read: only an object has the named fields; every other value (and a missing one) gives undefined.
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, key) else None }
function GetJ(x: J, key: seq<int>): Opt { Get(Some(x), key) }
function Arr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }

// String.prototype.trim: WhiteSpace and LineTerminator code units.
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
predicate NonEmpty(x: Opt) { x.Some? && x.v.JStr? && |Trim(x.v.s)| > 0 }
// toUpperCase on ASCII text (the driver refuses a currency text holding any other code unit).
function Up(c: int): int { if 97 <= c <= 122 then c - 32 else c }
function UpAll(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => Up(s[i])) }

const MAXSAFE: int := 9007199254740991
predicate IsInt(r: real) { r == r.Floor as real }
predicate SafeInt(x: Opt) { x.Some? && x.v.JNum? && IsInt(x.v.r) && -(MAXSAFE as real) <= x.v.r <= MAXSAFE as real }
predicate CountOk(x: Opt) { x.Some? && x.v.JNum? && IsInt(x.v.r) && x.v.r >= 0.0 }

// ---- Number to text, as String() writes it, from the exact decimal digits of the value. ----
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function Zeros(n: nat): seq<int> { seq(n, _ => 48) }
function Strip(m: nat, z: nat): (nat, nat) decreases m { if m > 0 && m % 10 == 0 then Strip(m / 10, z + 1) else (m, z) }
function FracK(r: real, k: nat, p: nat): (nat, nat) decreases 1100 - k { if k >= 1100 || IsInt(r * p as real) then (k, p) else FracK(r, k + 1, p * 10) }
function PosText(r: real): seq<int> {
  var t := FracK(r, 0, 1);
  var m := (r * t.1 as real).Floor;
  if m <= 0 then U("0") else
  var sz := Strip(m, 0);
  var d := Digits(sz.0);
  var n := |d| + sz.1 - t.0;
  if |d| <= n <= 21 then d + Zeros(n - |d|)
  else if 0 < n <= 21 then d[..n] + [46] + d[n..]
  else if -6 < n <= 0 then U("0.") + Zeros(-n) + d
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + Digits(if e >= 0 then e else -e);
    if |d| == 1 then d + [101] + es else d[..1] + [46] + d[1..] + [101] + es
}
function NumText(r: real): seq<int> { if r == 0.0 then U("0") else if r < 0.0 then [45] + PosText(-r) else PosText(r) }
function IntText(n: int): seq<int> {
  if 0 <= n < 1000000000000000000000 then Digits(n) else if -1000000000000000000000 < n < 0 then [45] + Digits(-n) else NumText(n as real)
}

// String(v) for a JSON value: arrays join their elements with commas, null elements as empty text.
function JSString(j: J): seq<int> decreases j, (if j.JArr? then |j.a| + 1 else 0) {
  match j
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JArr(a) => JoinFrom(j, 0)
  case JObj(_) => U("[object Object]")
}
function JoinFrom(j: J, i: nat): seq<int> requires j.JArr? && i <= |j.a| decreases j, |j.a| - i {
  if i == |j.a| then [] else
  (if i > 0 then [44] else []) + (if j.a[i] == JNull then [] else (assert j.a[i] in j.a; JSString(j.a[i]))) + JoinFrom(j, i + 1)
}
function TypeOf(j: J): seq<int> {
  match j case JNull => U("object") case JBool(_) => U("boolean") case JNum(_) => U("number") case JStr(_) => U("string") case _ => U("object")
}

// ---- Money and counts: integers, with an explicit rejection for anything else. ----
function Minor(x: Opt): int { if SafeInt(x) then x.v.r.Floor else 0 }
function MinorRej(x: Opt, w: seq<int>): seq<Rej> {
  if SafeInt(x) then []
  else if x.None? || x.v == JNull || x.v == JStr([]) then [Rej(w, U("absent"), JNull)]
  else if x.v.JNum? then [Rej(w, U("not a safe integer number of minor units"), x.v)]
  else [Rej(w, U("expected an integer number of minor units, got ") + TypeOf(x.v), JStr(JSString(x.v)))]
}
function Count(x: Opt): int { if CountOk(x) then x.v.r.Floor else 0 }
function CountRej(x: Opt, w: seq<int>): seq<Rej> {
  if CountOk(x) then []
  else [Rej(w, U("expected a non-negative integer count"), if x.Some? && x.v.JNum? then x.v else JStr(if x.None? then U("undefined") else JSString(x.v)))]
}
function Pad2(n: nat): seq<int> { if n < 10 then [48] + Digits(n) else Digits(n) }
function Display(m: int): seq<int> { var a := if m < 0 then -m else m; (if m < 0 then [45] else []) + IntText(a / 100) + [46] + Pad2(a % 100) }

// ---- Dates: yyyy-mm-dd text, and whole days between two of them (months 1-12, days 1-31, days past a month's end roll over). ----
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate IsoShape(s: seq<int>) { |s| == 10 && s[4] == 45 && s[7] == 45 && forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDigit(s[i]) }
function IsoDate(x: Opt): MText { if x.Some? && x.v.JStr? && IsoShape(x.v.s) then AText(x.v.s) else NoText }
function Dg(c: int): int { c - 48 }
function Year(s: seq<int>): int requires |s| == 10 { Dg(s[0]) * 1000 + Dg(s[1]) * 100 + Dg(s[2]) * 10 + Dg(s[3]) }
function Month(s: seq<int>): int requires |s| == 10 { Dg(s[5]) * 10 + Dg(s[6]) }
function Day(s: seq<int>): int requires |s| == 10 { Dg(s[8]) * 10 + Dg(s[9]) }
predicate DateOk(s: seq<int>) { |s| == 10 && 1 <= Month(s) <= 12 && 1 <= Day(s) <= 31 }
function DayNum(s: seq<int>): int requires |s| == 10 {
  var m := Month(s);
  var y := if m <= 2 then Year(s) - 1 else Year(s);
  var era := y / 400;
  var yoe := y - era * 400;
  var mp := (m + 9) % 12;
  var doy := (153 * mp + 2) / 5 + Day(s) - 1;
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
}
function Age(asOf: MText, odate: MText): MInt {
  if asOf.AText? && odate.AText? && DateOk(asOf.t) && DateOk(odate.t) then
    (var d := DayNum(asOf.t) - DayNum(odate.t); AInt(if d > 0 then d else 0))
  else NoInt
}

// ---- Exceptions ----
function ExcOf(e: J, i: nat, asOf: MText, tol: MInt): Exc {
  var idx := GetJ(e, U("exception_id"));
  var rc := GetJ(e, U("reason_code"));
  var odate := IsoDate(GetJ(e, U("opened_date")));
  var amt := Minor(GetJ(e, U("amount_minor_units")));
  var age := Age(asOf, odate);
  Exc(if NonEmpty(idx) then Trim(idx.v.s) else U("UNLABELLED-") + Digits(i + 1), if NonEmpty(rc) then Trim(rc.v.s) else U("unclassified"),
    odate, amt, Display(amt), age, age.AInt? && tol.AInt? && age.i > tol.i)
}
function Excs(a: seq<J>, asOf: MText, tol: MInt): seq<Exc> { seq(|a|, i requires 0 <= i < |a| => ExcOf(a[i], i, asOf, tol)) }
function ExcRejs(e: J, i: nat): seq<Rej> {
  (if NonEmpty(GetJ(e, U("reason_code"))) then [] else [Rej(U("exceptions[") + Digits(i) + U("].reason_code"), U("absent"), JNull)])
  + MinorRej(GetJ(e, U("amount_minor_units")), U("exceptions[") + Digits(i) + U("].amount_minor_units"))
}
function AllExcRejs(a: seq<J>, n: nat): seq<Rej> requires n <= |a| decreases n { if n == 0 then [] else AllExcRejs(a, n - 1) + ExcRejs(a[n - 1], n - 1) }
function SumAmt(es: seq<Exc>): int decreases |es| { if |es| == 0 then 0 else SumAmt(es[..|es| - 1]) + es[|es| - 1].amount }
function NAged(es: seq<Exc>): int decreases |es| { if |es| == 0 then 0 else NAged(es[..|es| - 1]) + (if es[|es| - 1].aged then 1 else 0) }
function Ids(es: seq<Exc>): seq<seq<int>> { seq(|es|, i requires 0 <= i < |es| => es[i].id) }

// The last resolution record naming the id decides (a later record replaces an earlier one).
function LastRes(rs: seq<J>, id: seq<int>): Res decreases |rs| {
  if |rs| == 0 then NotFound else
  var rid := GetJ(rs[|rs| - 1], U("exception_id"));
  if NonEmpty(rid) && Trim(rid.v.s) == id then
    (var rr := GetJ(rs[|rs| - 1], U("resolution_reason")); Found(if NonEmpty(rr) then AText(Trim(rr.v.s)) else NoText))
  else LastRes(rs[..|rs| - 1], id)
}
predicate Documented(rs: seq<J>, id: seq<int>) { LastRes(rs, id).Found? && LastRes(rs, id).reason.AText? }
function Vans(ps: seq<J>, ids: seq<seq<int>>, rs: seq<J>): seq<Van> decreases |ps| {
  if |ps| == 0 then [] else
  var p := ps[|ps| - 1];
  var pid := GetJ(p, U("exception_id"));
  var rc := GetJ(p, U("reason_code"));
  Vans(ps[..|ps| - 1], ids, rs) + (if NonEmpty(pid) && Trim(pid.v.s) !in ids && !Documented(rs, Trim(pid.v.s))
    then [Van(Trim(pid.v.s), if NonEmpty(rc) then Trim(rc.v.s) else U("unclassified"), IsoDate(GetJ(p, U("opened_date"))))] else [])
}
function Docs(ps: seq<J>, ids: seq<seq<int>>, rs: seq<J>): seq<Doc> decreases |ps| {
  if |ps| == 0 then [] else
  var pid := GetJ(ps[|ps| - 1], U("exception_id"));
  Docs(ps[..|ps| - 1], ids, rs) + (if NonEmpty(pid) && Trim(pid.v.s) !in ids && Documented(rs, Trim(pid.v.s))
    then [Doc(Trim(pid.v.s), LastRes(rs, Trim(pid.v.s)).reason.t)] else [])
}

const TOLR: seq<int> := U("absent or not a non-negative number")
const R_OK: seq<int> := U("Population reconciles to the declared count and value.")
const R_UNVER: seq<int> := U("Prior-period exception set was not supplied, so carried-forward continuity cannot be evaluated this cycle. This is reported as unverifiable, never as a clean result.")
const R_LAST: seq<int> := U("This is an arithmetic attestation over the figures supplied for this cycle. It does not itself perform the reconciliation match and is not a determination that any underlying control has or has not been met.")
const NOTE: seq<int> := U("Deterministic daily reconciliation attestation over a caller-supplied population, matched/unmatched/partial breakdown, exception list, and prior-period exception set. It attests that the daily reconciliation duty was discharged -- population completeness in count and value, exception ageing against a declared tolerance, and carried-forward exception continuity -- rather than performing the underlying transaction match itself.")

function BucketOf(pp: Opt, name: seq<int>): Bucket { var b := Get(pp, name); Bucket(Count(Get(b, U("record_count"))), Minor(Get(b, U("total_minor_units")))) }
function BucketRej(pp: Opt, name: seq<int>): seq<Rej> {
  var b := Get(pp, name);
  CountRej(Get(b, U("record_count")), name + U(".record_count")) + MinorRej(Get(b, U("total_minor_units")), name + [46] + U("total_minor_units"))
}
function TolOf(x: Opt): MInt { if x.Some? && x.v.JNum? && x.v.r >= 0.0 then AInt(x.v.r.Floor) else NoInt }

function Rationale(o: Out): seq<seq<int>> {
  var cur := [32] + o.currency;
  [U("Declared population: ") + IntText(o.declCount) + U(" records, control total ") + o.declTotalDisp + cur + U(". Reconciled (matched+unmatched+partial): ")
    + IntText(o.recCount) + U(" records, ") + o.recValueDisp + cur + U(".")]
  + [if o.complete then R_OK else U("Population does NOT reconcile: count break ") + IntText(o.countBreak) + U(", value break ") + o.valueBreakDisp + cur + U(".")]
  + [if o.contVerifiable then U("Continuity evaluated against ") + (IntText(o.priorCount) + U(" prior-period exception") + (if o.priorCount == 1 then [] else U("s"))
      + U(": ") + IntText(|o.vanished|) + U(" vanished without a documented resolution, ") + IntText(|o.docs|) + U(" closed with one.")) else R_UNVER]
  + (if o.agedCount > 0 then [IntText(o.agedCount) + U(" of ") + IntText(|o.exceptions|) + U(" open exceptions exceed the declared ")
      + (if o.tol.AInt? then IntText(o.tol.i) else U("null")) + U("-day ageing tolerance.")] else [])
  + (if o.hasUnex then [o.unexDiffDisp + cur + U(" of the value break is not accounted for by the declared exception list.")] else [])
  + [R_LAST]
}

opaque function Compute(pp: Opt): Out {
  var recDate := IsoDate(Get(pp, U("reconciliation_date")));
  var a0 := IsoDate(Get(pp, U("as_of")));
  var asOf := if a0.AText? then a0 else recDate;
  var c := Get(pp, U("currency"));
  var currency := if NonEmpty(c) then UpAll(Trim(c.v.s)) else U("USD");
  var tx := Get(pp, U("ageing_tolerance_days"));
  var tol := TolOf(tx);
  var tolRej := if tol.AInt? then [] else [Rej(U("ageing_tolerance_days"), TOLR, if tx.None? then JNull else tx.v)];
  var dp := Get(pp, U("declared_population"));
  var declCount := Count(Get(dp, U("record_count")));
  var declTotal := Minor(Get(dp, U("control_total_minor_units")));
  var popRej := CountRej(Get(dp, U("record_count")), U("declared_population.record_count"))
    + MinorRej(Get(dp, U("control_total_minor_units")), U("declared_population") + [46] + U("control_total_minor_units"));
  var m := BucketOf(pp, U("matched"));
  var um := BucketOf(pp, U("unmatched"));
  var pm := BucketOf(pp, U("partially_matched"));
  var recCount := m.count + um.count + pm.count;
  var recValue := m.total + um.total + pm.total;
  var cb := recCount - declCount;
  var vb := recValue - declTotal;
  var ea := Arr(Get(pp, U("exceptions")));
  var es := Excs(ea, asOf, tol);
  var px := Get(pp, U("prior_period_exceptions"));
  var present := px.Some? && px.v != JNull;
  var prior := if present && px.v.JArr? then px.v.a else [];
  var priorRej := if present && !px.v.JArr? then [Rej(U("prior_period_exceptions"), U("present but not an array"), JStr(TypeOf(px.v)))] else [];
  var rs := Arr(Get(pp, U("resolved_exceptions")));
  var vans := if present then Vans(prior, Ids(es), rs) else [];
  var docs := if present then Docs(prior, Ids(es), rs) else [];
  var ut := SumAmt(es);
  var ud := vb - ut;
  var nAged := NAged(es);
  var rej := tolRej + popRej + BucketRej(pp, U("matched")) + BucketRej(pp, U("unmatched")) + BucketRej(pp, U("partially_matched"))
    + AllExcRejs(ea, |ea|) + priorRej;
  var o := Out(recDate, asOf, currency, tol, declCount, declTotal, Display(declTotal), m, um, pm, recCount, recValue, Display(recValue), cb,
    vb, Display(vb), cb == 0, vb == 0, cb == 0 && vb == 0, |es|, es, nAged, present, |prior|, |vans|, vans, docs, ut, ud, Display(ud), ud != 0,
    cb == 0 && vb == 0 && nAged == 0 && |vans| == 0 && ud == 0, rej, [], NOTE);
  o.(rationale := Rationale(o))
}

// ---------------- Specification helpers (separate from the model's functions) ----------------
opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key) }
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
function SG(pp: Opt, outer: seq<int>, inner: seq<int>): Opt { SF(SF(pp, outer), inner) }
function SE(e: J, key: seq<int>): Opt { SF(Some(e), key) }
opaque function SArr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
opaque predicate SWs(k: int) { k in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || 8192 <= k <= 8202 }
opaque function SLeft(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && SWs(s[0]) then SLeft(s[1..]) else s }
opaque function SRight(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && SWs(s[|s| - 1]) then SRight(s[..|s| - 1]) else s }
function STrim(s: seq<int>): seq<int> { SRight(SLeft(s)) }
predicate SNE(x: Opt) { x.Some? && x.v.JStr? && STrim(x.v.s) != [] }
opaque function SUp(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
opaque predicate SWhole(r: real) { r.Floor as real == r }
function SCnt(x: Opt): int { if x.Some? && x.v.JNum? && SWhole(x.v.r) && x.v.r >= 0.0 then x.v.r.Floor else 0 }
function SAmt(x: Opt): int { if x.Some? && x.v.JNum? && SWhole(x.v.r) && -9007199254740991.0 <= x.v.r <= 9007199254740991.0 then x.v.r.Floor else 0 }
opaque predicate SIso(s: seq<int>) { |s| == 10 && (forall i :: 0 <= i < 10 ==> (i == 4 || i == 7 <==> s[i] == 45) && (i != 4 && i != 7 ==> 48 <= s[i] <= 57)) }
function SDate(x: Opt): MText { if x.Some? && x.v.JStr? && SIso(x.v.s) then AText(x.v.s) else NoText }
opaque function SDigits(n: nat): seq<int> decreases n { (if n >= 10 then SDigits(n / 10) else []) + [48 + n % 10] }
opaque function SNum(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else SNum(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
opaque predicate SAllDig(s: seq<int>) { forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 }
// The value a money display text stands for: optional minus, digits, a point and two digits.
function SDispVal(s: seq<int>): MInt {
  if |s| >= 4 && s[|s| - 3] == 46 && SAllDig(s[|s| - 2..]) then
    var body := s[..|s| - 3];
    var neg := |body| > 0 && body[0] == 45;
    var ds := if neg then body[1..] else body;
    if |ds| > 0 && SAllDig(ds) then AInt((if neg then -1 else 1) * (SNum(ds) * 100 + SNum(s[|s| - 2..]))) else NoInt
  else NoInt
}
function SAbs(x: int): int { if x < 0 then -x else x }
opaque function SDays(y0: int, m: int, d: int): int {
  var y := y0 - (if m <= 2 then 1 else 0);
  var era := y / 400;
  var yoe := y % 400;
  365 * yoe + yoe / 4 - yoe / 100 + (153 * (if m > 2 then m - 3 else m + 9) + 2) / 5 + d - 1 + era * 146097 - 719468
}
function SD2(s: seq<int>, i: nat): int requires i + 1 < |s| { (s[i] - 48) * 10 + s[i + 1] - 48 }
opaque function SSum(es: seq<Exc>): int decreases |es| { if |es| == 0 then 0 else es[0].amount + SSum(es[1..]) }
opaque function SNAged(es: seq<Exc>): int decreases |es| { if |es| == 0 then 0 else (if es[0].aged then 1 else 0) + SNAged(es[1..]) }
opaque function SIds(es: seq<Exc>): set<seq<int>> { set i | 0 <= i < |es| :: es[i].id }
// The resolution reason of the last resolution record naming the id ([] when that record has none or no record names it).
opaque function SRes(rs: seq<J>, id: seq<int>): seq<int> decreases |rs| {
  if |rs| == 0 then [] else
  if SNE(SE(rs[|rs| - 1], U("exception_id"))) && STrim(SE(rs[|rs| - 1], U("exception_id")).v.s) == id then
    (if SNE(SE(rs[|rs| - 1], U("resolution_reason"))) then STrim(SE(rs[|rs| - 1], U("resolution_reason")).v.s) else [])
  else SRes(rs[..|rs| - 1], id)
}
function SPrior(pp: Opt): seq<J> { SArr(SF(pp, U("prior_period_exceptions"))) }
function SResv(pp: Opt): seq<J> { SArr(SF(pp, U("resolved_exceptions"))) }
function SPid(p: J): seq<int> { if SNE(SE(p, U("exception_id"))) then STrim(SE(p, U("exception_id")).v.s) else [] }
// Number of rejected inputs: the tolerance, the eight population fields, two per exception, and a prior set that is not an array.
function SB(b: bool): int { if b then 1 else 0 }
opaque function SBadExc(a: seq<J>): int decreases |a| {
  if |a| == 0 then 0 else SBadExc(a[..|a| - 1]) + SB(!SNE(SE(a[|a| - 1], U("reason_code")))) + SB(SAmt(SE(a[|a| - 1], U("amount_minor_units"))) == 0 && SE(a[|a| - 1], U("amount_minor_units")) != Some(JNum(0.0)))
}
const SPOP: seq<seq<int>> := [U("declared_population"), U("matched"), U("unmatched"), U("partially_matched")]
const SAMTK: seq<seq<int>> := [U("control_total_minor_units"), U("total_minor_units"), U("total_minor_units"), U("total_minor_units")]
function SAmtKey(k: nat): seq<int> requires k < 4 { SAMTK[k] }
function SAmtW(k: nat): seq<int> requires k < 4 { SPOP[k] + [46] + SAMTK[k] }
function SBadPop(pp: Opt): int {
  SB(SCnt(SG(pp, SPOP[0], U("record_count"))) == 0 && SG(pp, SPOP[0], U("record_count")) != Some(JNum(0.0)))
  + SB(SCnt(SG(pp, SPOP[1], U("record_count"))) == 0 && SG(pp, SPOP[1], U("record_count")) != Some(JNum(0.0)))
  + SB(SCnt(SG(pp, SPOP[2], U("record_count"))) == 0 && SG(pp, SPOP[2], U("record_count")) != Some(JNum(0.0)))
  + SB(SCnt(SG(pp, SPOP[3], U("record_count"))) == 0 && SG(pp, SPOP[3], U("record_count")) != Some(JNum(0.0)))
  + SB(SAmt(SG(pp, SPOP[0], SAmtKey(0))) == 0 && SG(pp, SPOP[0], SAmtKey(0)) != Some(JNum(0.0)))
  + SB(SAmt(SG(pp, SPOP[1], SAmtKey(1))) == 0 && SG(pp, SPOP[1], SAmtKey(1)) != Some(JNum(0.0)))
  + SB(SAmt(SG(pp, SPOP[2], SAmtKey(2))) == 0 && SG(pp, SPOP[2], SAmtKey(2)) != Some(JNum(0.0)))
  + SB(SAmt(SG(pp, SPOP[3], SAmtKey(3))) == 0 && SG(pp, SPOP[3], SAmtKey(3)) != Some(JNum(0.0)))
}
function SX(pp: Opt): seq<J> { SArr(SF(pp, U("exceptions"))) }
function SDayOf(s: seq<int>): MInt {
  if |s| == 10 && 1 <= SD2(s, 5) <= 12 && 1 <= SD2(s, 8) <= 31 then AInt(SDays(SD2(s, 0) * 100 + SD2(s, 2), SD2(s, 5), SD2(s, 8))) else NoInt
}

// ---------------- Bridges between the specification helpers and the model ----------------
lemma FindEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures SFind(ps, k) == Lookup(ps, k) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], k); } }
lemma LeftEq(s: seq<int>) ensures SLeft(s) == TrimL(s) decreases |s| { reveal SLeft(), SWs(); if |s| > 0 { LeftEq(s[1..]); } }
lemma RightEq(s: seq<int>) ensures SRight(s) == TrimR(s) decreases |s| { reveal SRight(), SWs(); if |s| > 0 { RightEq(s[..|s| - 1]); } }
lemma DigEq(n: nat) ensures SDigits(n) == Digits(n) decreases n { reveal SDigits(); if n >= 10 { DigEq(n / 10); } }
lemma Bridge()
  ensures forall x: Opt, k: seq<int> {:trigger SF(x, k)} :: SF(x, k) == Get(x, k)
  ensures forall s: seq<int> {:trigger STrim(s)} :: STrim(s) == Trim(s)
  ensures forall x: Opt {:trigger SNE(x)} :: SNE(x) <==> NonEmpty(x)
  ensures forall x: Opt {:trigger SArr(x)} :: SArr(x) == Arr(x)
  ensures forall n: nat {:trigger SDigits(n)} :: SDigits(n) == Digits(n)
  ensures forall x: Opt {:trigger SAmt(x)} :: SAmt(x) == Minor(x)
  ensures forall x: Opt {:trigger SCnt(x)} :: SCnt(x) == Count(x)
  ensures forall x: Opt {:trigger SDate(x)} :: SDate(x) == IsoDate(x)
  ensures forall s: seq<int> {:trigger SUp(s)} :: SUp(s) == UpAll(s)
{
  reveal SF(), SArr(), SWhole(), SIso(), SUp();
  forall x: Opt, k: seq<int> ensures SF(x, k) == Get(x, k) { if x.Some? && x.v.JObj? { FindEq(x.v.o, k); } }
  forall s: seq<int> ensures STrim(s) == Trim(s) { LeftEq(s); RightEq(TrimL(s)); }
  forall n: nat ensures SDigits(n) == Digits(n) { DigEq(n); }
  forall x: Opt ensures SNE(x) <==> NonEmpty(x) { if x.Some? && x.v.JStr? { LeftEq(x.v.s); RightEq(TrimL(x.v.s)); } }
}
lemma DayEq(s: seq<int>) ensures (SDayOf(s).AInt? <==> DateOk(s)) && (DateOk(s) ==> SDayOf(s).i == DayNum(s)) {
  reveal SDays();
  if |s| == 10 {
    assert SD2(s, 0) * 100 + SD2(s, 2) == Year(s);
    assert SD2(s, 5) == Month(s) && SD2(s, 8) == Day(s);
  }
}
lemma SumEq(es: seq<Exc>) ensures SSum(es) == SumAmt(es) && SNAged(es) == NAged(es) decreases |es| {
  reveal SSum(), SNAged();
  if |es| > 0 {
    SumEq(es[1..]);
    if |es| > 1 {
      SumEq(es[..|es| - 1]); SumEq(es[1..][..|es[1..]| - 1]);
      assert es[1..][..|es[1..]| - 1] == es[..|es| - 1][1..];
    }
  }
}
lemma ResEq(rs: seq<J>, id: seq<int>) ensures SRes(rs, id) == (if Documented(rs, id) then LastRes(rs, id).reason.t else []) && (Documented(rs, id) ==> LastRes(rs, id).reason.t != []) decreases |rs| {
  reveal SRes(); Bridge();
  if |rs| > 0 { ResEq(rs[..|rs| - 1], id); }
}
lemma VansSound(ps: seq<J>, ids: seq<seq<int>>, rs: seq<J>) ensures forall v :: v in Vans(ps, ids, rs) ==> v.id != [] && v.id !in ids && !Documented(rs, v.id) decreases |ps| {
  if |ps| > 0 { VansSound(ps[..|ps| - 1], ids, rs); }
}
lemma DocsSound(ps: seq<J>, ids: seq<seq<int>>, rs: seq<J>) ensures forall d :: d in Docs(ps, ids, rs) ==> d.id !in ids && Documented(rs, d.id) && d.reason == LastRes(rs, d.id).reason.t decreases |ps| {
  if |ps| > 0 { DocsSound(ps[..|ps| - 1], ids, rs); }
}
lemma FatesComplete(ps: seq<J>, ids: seq<seq<int>>, rs: seq<J>, k: nat) requires k < |ps|
  ensures var pid := GetJ(ps[k], U("exception_id")); var rc := GetJ(ps[k], U("reason_code"));
    NonEmpty(pid) && Trim(pid.v.s) !in ids ==>
    (!Documented(rs, Trim(pid.v.s)) ==> Van(Trim(pid.v.s), if NonEmpty(rc) then Trim(rc.v.s) else U("unclassified"), IsoDate(GetJ(ps[k], U("opened_date")))) in Vans(ps, ids, rs))
    && (Documented(rs, Trim(pid.v.s)) ==> Doc(Trim(pid.v.s), LastRes(rs, Trim(pid.v.s)).reason.t) in Docs(ps, ids, rs))
  decreases |ps|
{
  if k < |ps| - 1 { FatesComplete(ps[..|ps| - 1], ids, rs, k); assert ps[..|ps| - 1][k] == ps[k]; }
}
lemma Keys() ensures SAmtKey(0) == U("control_total_minor_units") && SAmtKey(1) == U("total_minor_units") && SAmtKey(2) == U("total_minor_units") && SAmtKey(3) == U("total_minor_units")
  ensures SPOP[0] == U("declared_population") && SPOP[1] == U("matched") && SPOP[2] == U("unmatched") && SPOP[3] == U("partially_matched") { }
lemma IdsEq(es: seq<Exc>) ensures forall x :: x in SIds(es) <==> x in Ids(es) {
  reveal SIds();
  forall x ensures x in SIds(es) <==> x in Ids(es) {
    if x in Ids(es) { var i :| 0 <= i < |Ids(es)| && Ids(es)[i] == x; assert es[i].id == x; }
    if x in SIds(es) { var i :| 0 <= i < |es| && es[i].id == x; assert Ids(es)[i] == x; }
  }
}
lemma MinorBound(x: Opt) ensures -MAXSAFE <= Minor(x) <= MAXSAFE { }
lemma DigitsVal(n: nat) ensures |Digits(n)| > 0 && SAllDig(Digits(n)) && SNum(Digits(n)) == n decreases n {
  reveal SAllDig(), SNum();
  if n >= 10 { DigitsVal(n / 10); assert Digits(n)[..|Digits(n)| - 1] == Digits(n / 10); }
}
lemma DispVal(m: int) requires -100000000000000000000000 < m < 100000000000000000000000 ensures SDispVal(Display(m)) == AInt(m) {
  var a := if m < 0 then -m else m;
  var q := a / 100; var f := a % 100;
  DigitsVal(q); DigitsVal(f);
  var d := Digits(q); var p := Pad2(f);
  assert q < 1000000000000000000000; assert IntText(q) == d;
  reveal SAllDig(), SNum();
  assert |p| == 2 && SAllDig(p) && SNum(p) == f by { if f < 10 { assert p == [48, 48 + f]; } else { assert p == Digits(f / 10) + [48 + f % 10]; assert Digits(f / 10) == [48 + f / 10]; } }
  var sg: seq<int> := if m < 0 then [45] else [];
  var s := sg + d + [46] + p;
  assert Display(m) == s;
  assert s[|s| - 3] == 46 && s[|s| - 2..] == p;
  var body := s[..|s| - 3];
  assert body == sg + d;
  if m < 0 { assert body[1..] == d; } else { assert body == d; assert d[0] != 45; }
}
lemma TotalsBound(pp: Opt) ensures var o := Compute(pp); SAbs(o.declTotal) <= MAXSAFE && SAbs(o.recValue) <= 3 * MAXSAFE && SAbs(o.valueBreak) <= 4 * MAXSAFE {
  reveal Compute();
}
lemma RejLen(x: Opt, w: seq<int>) ensures |MinorRej(x, w)| == SB(SAmt(x) == 0 && x != Some(JNum(0.0))) && |CountRej(x, w)| == SB(SCnt(x) == 0 && x != Some(JNum(0.0))) { reveal SWhole(); }
lemma ExcRejLen(a: seq<J>, n: nat) requires n <= |a| ensures |AllExcRejs(a, n)| == SBadExc(a[..n]) decreases n {
  reveal SBadExc(); Bridge();
  if n > 0 {
    ExcRejLen(a, n - 1); assert a[..n][..n - 1] == a[..n - 1];
    RejLen(GetJ(a[n - 1], U("amount_minor_units")), U("exceptions[") + Digits(n - 1) + U("].amount_minor_units"));
  }
}
lemma ExcRejIn(a: seq<J>, n: nat, i: nat) requires i < n <= |a| ensures forall r :: r in ExcRejs(a[i], i) ==> r in AllExcRejs(a, n) decreases n {
  if i < n - 1 { ExcRejIn(a, n - 1, i); }
}

// ---------------- The facts ----------------
lemma F1(pp: Opt) ensures var o := Compute(pp); o.recDate == SDate(SF(pp, U("reconciliation_date"))) && o.asOf == (if SDate(SF(pp, U("as_of"))).AText? then SDate(SF(pp, U("as_of"))) else o.recDate) { reveal Compute(); Bridge(); }
lemma F2(pp: Opt) ensures var o := Compute(pp); o.currency == (if SNE(SF(pp, U("currency"))) then SUp(STrim(SF(pp, U("currency")).v.s)) else U("USD")) { reveal Compute(); Bridge(); }
lemma F3(pp: Opt) ensures var o := Compute(pp); var t := SF(pp, U("ageing_tolerance_days")); o.tol == (if t.Some? && t.v.JNum? && t.v.r >= 0.0 then AInt(t.v.r.Floor) else NoInt) { reveal Compute(); Bridge(); }
lemma F4(pp: Opt) ensures var o := Compute(pp); o.declCount == SCnt(SG(pp, SPOP[0], U("record_count"))) && o.declTotal == SAmt(SG(pp, SPOP[0], SAmtKey(0))) { reveal Compute(); Bridge(); Keys(); }
lemma F5(pp: Opt) ensures var o := Compute(pp); o.matched == Bucket(SCnt(SG(pp, SPOP[1], U("record_count"))), SAmt(SG(pp, SPOP[1], SAmtKey(1)))) && o.unmatched == Bucket(SCnt(SG(pp, SPOP[2], U("record_count"))), SAmt(SG(pp, SPOP[2], SAmtKey(2)))) && o.partial == Bucket(SCnt(SG(pp, SPOP[3], U("record_count"))), SAmt(SG(pp, SPOP[3], SAmtKey(3)))) { reveal Compute(); Bridge(); Keys(); }
lemma F6(pp: Opt) ensures var o := Compute(pp); o.recCount == o.matched.count + o.unmatched.count + o.partial.count && o.recValue == o.matched.total + o.unmatched.total + o.partial.total && o.countBreak == o.recCount - o.declCount && o.valueBreak == o.recValue - o.declTotal { reveal Compute(); }
lemma F7(pp: Opt) ensures var o := Compute(pp); (o.countComplete <==> o.countBreak == 0) && (o.valueComplete <==> o.valueBreak == 0) && (o.complete <==> o.countComplete && o.valueComplete) { reveal Compute(); }
lemma F8(pp: Opt) ensures var o := Compute(pp); o.excCount == |o.exceptions| == |SX(pp)| { reveal Compute(); Bridge(); }
lemma F9(pp: Opt) ensures var o := Compute(pp); |o.exceptions| == |SX(pp)| && forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].id == (if SNE(SE(SX(pp)[i], U("exception_id"))) then STrim(SE(SX(pp)[i], U("exception_id")).v.s) else U("UNLABELLED-") + SDigits(i + 1)) { reveal Compute(); Bridge(); }
lemma F10(pp: Opt) ensures var o := Compute(pp); |o.exceptions| == |SX(pp)| && forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].reason == (if SNE(SE(SX(pp)[i], U("reason_code"))) then STrim(SE(SX(pp)[i], U("reason_code")).v.s) else U("unclassified")) && o.exceptions[i].odate == SDate(SE(SX(pp)[i], U("opened_date"))) && o.exceptions[i].amount == SAmt(SE(SX(pp)[i], U("amount_minor_units"))) { reveal Compute(); Bridge(); }
lemma F11(pp: Opt) ensures var o := Compute(pp); forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].age == (if o.asOf.AText? && o.exceptions[i].odate.AText? && SDayOf(o.asOf.t).AInt? && SDayOf(o.exceptions[i].odate.t).AInt? then AInt(if SDayOf(o.asOf.t).i >= SDayOf(o.exceptions[i].odate.t).i then SDayOf(o.asOf.t).i - SDayOf(o.exceptions[i].odate.t).i else 0) else NoInt) {
  reveal Compute(); var o := Compute(pp);
  forall i | 0 <= i < |o.exceptions| ensures o.exceptions[i].age == (if o.asOf.AText? && o.exceptions[i].odate.AText? && SDayOf(o.asOf.t).AInt? && SDayOf(o.exceptions[i].odate.t).AInt? then AInt(if SDayOf(o.asOf.t).i >= SDayOf(o.exceptions[i].odate.t).i then SDayOf(o.asOf.t).i - SDayOf(o.exceptions[i].odate.t).i else 0) else NoInt) {
    assert o.exceptions[i] == ExcOf(Arr(Get(pp, U("exceptions")))[i], i, o.asOf, o.tol);
    if o.asOf.AText? { DayEq(o.asOf.t); }
    if o.exceptions[i].odate.AText? { DayEq(o.exceptions[i].odate.t); }
  }
}
lemma F12(pp: Opt) ensures var o := Compute(pp); forall i :: 0 <= i < |o.exceptions| ==> (o.exceptions[i].aged <==> o.exceptions[i].age.AInt? && o.tol.AInt? && o.exceptions[i].age.i > o.tol.i) { reveal Compute(); }
lemma F13(pp: Opt) ensures var o := Compute(pp); forall i :: 0 <= i < |o.exceptions| ==> SDispVal(o.exceptions[i].display) == AInt(o.exceptions[i].amount) {
  reveal Compute(); var o := Compute(pp);
  forall i | 0 <= i < |o.exceptions| ensures SDispVal(o.exceptions[i].display) == AInt(o.exceptions[i].amount) { DispVal(o.exceptions[i].amount); }
}
lemma F14(pp: Opt) ensures var o := Compute(pp); SDispVal(o.declTotalDisp) == AInt(o.declTotal) && SDispVal(o.recValueDisp) == AInt(o.recValue) && SDispVal(o.valueBreakDisp) == AInt(o.valueBreak) && (SAbs(o.unexDiff) < 100000000000000000000000 ==> SDispVal(o.unexDiffDisp) == AInt(o.unexDiff)) {
  reveal Compute(); var o := Compute(pp); TotalsBound(pp);
  DispVal(o.declTotal); DispVal(o.recValue); DispVal(o.valueBreak);
  if SAbs(o.unexDiff) < 100000000000000000000000 { DispVal(o.unexDiff); }
}
lemma F15(pp: Opt) ensures var o := Compute(pp); o.agedCount == SNAged(o.exceptions) && o.unexTotal == SSum(o.exceptions) && o.unexDiff == o.valueBreak - o.unexTotal && (o.hasUnex <==> o.unexDiff != 0) { reveal Compute(); SumEq(Compute(pp).exceptions); }
lemma F16(pp: Opt) ensures var o := Compute(pp); o.attested <==> o.complete && o.agedCount == 0 && o.vanishedCount == 0 && !o.hasUnex { reveal Compute(); }
lemma F17(pp: Opt) ensures var o := Compute(pp); (o.contVerifiable <==> SF(pp, U("prior_period_exceptions")).Some? && SF(pp, U("prior_period_exceptions")).v != JNull) && o.priorCount == |SPrior(pp)| && o.vanishedCount == |o.vanished| && |o.vanished| + |o.docs| <= o.priorCount && (!o.contVerifiable ==> o.vanished == [] && o.docs == []) {
  reveal Compute(); Bridge(); var o := Compute(pp);
  var px := Get(pp, U("prior_period_exceptions"));
  if px.Some? && px.v != JNull && px.v.JArr? { var es := o.exceptions; FateLen(px.v.a, Ids(es), Arr(Get(pp, U("resolved_exceptions")))); }
}
lemma FateLen(ps: seq<J>, ids: seq<seq<int>>, rs: seq<J>) ensures |Vans(ps, ids, rs)| + |Docs(ps, ids, rs)| <= |ps| decreases |ps| { if |ps| > 0 { FateLen(ps[..|ps| - 1], ids, rs); } }
lemma F18(pp: Opt) ensures var o := Compute(pp); forall v :: v in o.vanished ==> v.id != [] && v.id !in SIds(o.exceptions) && SRes(SResv(pp), v.id) == [] {
  reveal Compute(); Bridge(); var o := Compute(pp); IdsEq(o.exceptions);
  var px := Get(pp, U("prior_period_exceptions")); var rs := Arr(Get(pp, U("resolved_exceptions")));
  if px.Some? && px.v != JNull { VansSound(if px.v.JArr? then px.v.a else [], Ids(o.exceptions), rs); }
  forall v | v in o.vanished ensures SRes(SResv(pp), v.id) == [] { ResEq(rs, v.id); }
}
lemma F19(pp: Opt) ensures var o := Compute(pp); forall d :: d in o.docs ==> d.id !in SIds(o.exceptions) && d.reason != [] && SRes(SResv(pp), d.id) == d.reason {
  reveal Compute(); Bridge(); var o := Compute(pp); IdsEq(o.exceptions);
  var px := Get(pp, U("prior_period_exceptions")); var rs := Arr(Get(pp, U("resolved_exceptions")));
  if px.Some? && px.v != JNull { DocsSound(if px.v.JArr? then px.v.a else [], Ids(o.exceptions), rs); }
  forall d | d in o.docs ensures d.reason != [] && SRes(SResv(pp), d.id) == d.reason { ResEq(rs, d.id); }
}
lemma F20(pp: Opt) ensures var o := Compute(pp); o.contVerifiable ==> forall k :: 0 <= k < |SPrior(pp)| && SPid(SPrior(pp)[k]) != [] && SPid(SPrior(pp)[k]) !in SIds(o.exceptions) ==> (SRes(SResv(pp), SPid(SPrior(pp)[k])) == [] ==> Van(SPid(SPrior(pp)[k]), if SNE(SE(SPrior(pp)[k], U("reason_code"))) then STrim(SE(SPrior(pp)[k], U("reason_code")).v.s) else U("unclassified"), SDate(SE(SPrior(pp)[k], U("opened_date")))) in o.vanished) && (SRes(SResv(pp), SPid(SPrior(pp)[k])) != [] ==> Doc(SPid(SPrior(pp)[k]), SRes(SResv(pp), SPid(SPrior(pp)[k]))) in o.docs) {
  reveal Compute(); Bridge(); var o := Compute(pp); IdsEq(o.exceptions);
  var rs := Arr(Get(pp, U("resolved_exceptions")));
  forall k | 0 <= k < |SPrior(pp)| && SPid(SPrior(pp)[k]) != [] && SPid(SPrior(pp)[k]) !in SIds(o.exceptions) && o.contVerifiable
    ensures (SRes(SResv(pp), SPid(SPrior(pp)[k])) == [] ==> Van(SPid(SPrior(pp)[k]), if SNE(SE(SPrior(pp)[k], U("reason_code"))) then STrim(SE(SPrior(pp)[k], U("reason_code")).v.s) else U("unclassified"), SDate(SE(SPrior(pp)[k], U("opened_date")))) in o.vanished) && (SRes(SResv(pp), SPid(SPrior(pp)[k])) != [] ==> Doc(SPid(SPrior(pp)[k]), SRes(SResv(pp), SPid(SPrior(pp)[k]))) in o.docs)
  {
    FatesComplete(SPrior(pp), Ids(o.exceptions), rs, k); ResEq(rs, SPid(SPrior(pp)[k]));
  }
}
lemma F21(pp: Opt) ensures var o := Compute(pp); var t := SF(pp, U("ageing_tolerance_days")); o.tol.NoInt? ==> |o.rejected| > 0 && o.rejected[0] == Rej(U("ageing_tolerance_days"), U("absent or not a non-negative number"), if t.None? then JNull else t.v) { reveal Compute(); Bridge(); }
lemma F22(pp: Opt) ensures var o := Compute(pp); |o.rejected| == SB(o.tol.NoInt?) + SBadPop(pp) + SBadExc(SX(pp)) + SB(SF(pp, U("prior_period_exceptions")).Some? && SF(pp, U("prior_period_exceptions")).v != JNull && !SF(pp, U("prior_period_exceptions")).v.JArr?) {
  reveal Compute(); Bridge(); Keys();
  var ea := Arr(Get(pp, U("exceptions"))); ExcRejLen(ea, |ea|); assert ea[..|ea|] == ea;
  var dp := Get(pp, U("declared_population"));
  RejLen(Get(dp, U("record_count")), U("declared_population.record_count")); RejLen(Get(dp, U("control_total_minor_units")), U("declared_population") + [46] + U("control_total_minor_units"));
  forall nm | nm in SPOP ensures |BucketRej(pp, nm)| == SB(SCnt(SG(pp, nm, U("record_count"))) == 0 && SG(pp, nm, U("record_count")) != Some(JNum(0.0))) + SB(SAmt(SG(pp, nm, U("total_minor_units"))) == 0 && SG(pp, nm, U("total_minor_units")) != Some(JNum(0.0))) {
    RejLen(Get(Get(pp, nm), U("record_count")), nm + U(".record_count")); RejLen(Get(Get(pp, nm), U("total_minor_units")), nm + [46] + U("total_minor_units"));
  }
}
lemma F23(pp: Opt) ensures var o := Compute(pp); forall k :: 0 <= k < 4 ==> SCnt(SG(pp, SPOP[k], U("record_count"))) == 0 && SG(pp, SPOP[k], U("record_count")) != Some(JNum(0.0)) ==> exists r :: r in o.rejected && r.where == SPOP[k] + U(".record_count") && r.reason == U("expected a non-negative integer count") {
  reveal Compute(); Bridge(); reveal SWhole(); var o := Compute(pp);
  forall k | 0 <= k < 4 && SCnt(SG(pp, SPOP[k], U("record_count"))) == 0 && SG(pp, SPOP[k], U("record_count")) != Some(JNum(0.0)) ensures exists r :: r in o.rejected && r.where == SPOP[k] + U(".record_count") && r.reason == U("expected a non-negative integer count") {
    var x := Get(Get(pp, SPOP[k]), U("record_count"));
    var r := CountRej(x, SPOP[k] + U(".record_count"))[0]; Keys();
    if k == 0 { assert r in CountRej(x, SPOP[k] + U(".record_count")) + MinorRej(Get(Get(pp, SPOP[k]), U("control_total_minor_units")), U("declared_population.control_total_minor_units")); }
    else { assert r in BucketRej(pp, SPOP[k]); if k == 1 { assert r in BucketRej(pp, U("matched")); } else if k == 2 { assert r in BucketRej(pp, U("unmatched")); } else { assert r in BucketRej(pp, U("partially_matched")); } }
  }
}
lemma F24(pp: Opt) ensures var o := Compute(pp); forall k :: 0 <= k < 4 ==> SAmt(SG(pp, SPOP[k], SAmtKey(k))) == 0 && SG(pp, SPOP[k], SAmtKey(k)) != Some(JNum(0.0)) ==> exists r :: r in o.rejected && r.where == SAmtW(k) && (SG(pp, SPOP[k], SAmtKey(k)).None? ==> r.reason == U("absent") && r.supplied == JNull) {
  reveal Compute(); Bridge(); reveal SWhole(); var o := Compute(pp);
  forall k | 0 <= k < 4 && SAmt(SG(pp, SPOP[k], SAmtKey(k))) == 0 && SG(pp, SPOP[k], SAmtKey(k)) != Some(JNum(0.0)) ensures exists r :: r in o.rejected && r.where == SAmtW(k) && (SG(pp, SPOP[k], SAmtKey(k)).None? ==> r.reason == U("absent") && r.supplied == JNull) {
    var x := Get(Get(pp, SPOP[k]), SAmtKey(k));
    var r := MinorRej(x, SAmtW(k))[0]; Keys();
    if k == 0 { assert r in CountRej(Get(Get(pp, SPOP[k]), U("record_count")), U("declared_population.record_count")) + MinorRej(x, SAmtW(k)); }
    else { assert r in BucketRej(pp, SPOP[k]); if k == 1 { assert r in BucketRej(pp, U("matched")); } else if k == 2 { assert r in BucketRej(pp, U("unmatched")); } else { assert r in BucketRej(pp, U("partially_matched")); } }
  }
}
lemma F25(pp: Opt) ensures var o := Compute(pp); |o.exceptions| == |SX(pp)| && forall i :: 0 <= i < |o.exceptions| ==> !SNE(SE(SX(pp)[i], U("reason_code"))) ==> Rej(U("exceptions[") + SDigits(i) + U("].reason_code"), U("absent"), JNull) in o.rejected {
  reveal Compute(); Bridge(); var o := Compute(pp); var ea := Arr(Get(pp, U("exceptions")));
  forall i | 0 <= i < |o.exceptions| && !SNE(SE(SX(pp)[i], U("reason_code"))) ensures Rej(U("exceptions[") + SDigits(i) + U("].reason_code"), U("absent"), JNull) in o.rejected {
    ExcRejIn(ea, |ea|, i); assert Rej(U("exceptions[") + Digits(i) + U("].reason_code"), U("absent"), JNull) in ExcRejs(ea[i], i);
  }
}
lemma F26(pp: Opt) ensures var o := Compute(pp); |o.rationale| == 4 + SB(o.agedCount > 0) + SB(o.hasUnex) && (o.rationale[1] == R_OK <==> o.complete) && (!o.contVerifiable ==> o.rationale[2] == R_UNVER) && o.rationale[|o.rationale| - 1] == R_LAST && o.note == NOTE {
  reveal Compute(); var o := Compute(pp);
  var cur := [32] + o.currency;
  if !o.complete { var t := U("Population does NOT reconcile: count break ") + IntText(o.countBreak) + U(", value break ") + o.valueBreakDisp + cur + U("."); var h := U("Population does NOT reconcile: count break "); assert |h| == 43; assert h[11] == "Population does NOT reconcile: count break "[11] as int == 'd' as int; assert R_OK[11] == "Population reconciles to the declared count and value."[11] as int == 'r' as int; assert t[11] == h[11]; }
}

lemma Head0(h: seq<int>, x: seq<int>) requires |h| > 0 ensures (h + x)[0] == h[0] { }

// ---------------- Witnesses ----------------
lemma WitnessText() ensures Display(-5) == U("-0.05") && Display(123456) == U("1234.56") && JSString(JArr([JNum(1.5), JNull, JStr(U("a"))])) == U("1.5,,a") && NumText(1.0 / 10000000.0) == U("1e-7") {
  assert Digits(5) == U("5"); assert Digits(1234) == U("1234"); assert Digits(56) == U("56");
  assert FracK(1.5, 0, 1) == FracK(1.5, 1, 10) == (1, 10); assert Strip(15, 0) == (15, 0); assert Digits(15) == U("15");
  assert FracK(1.0 / 10000000.0, 0, 1) == (7, 10000000) by { assert FracK(1.0 / 10000000.0, 7, 10000000) == (7, 10000000); }
}
lemma WitnessDays() ensures DayNum(U("2024-03-01")) - DayNum(U("2024-02-29")) == 1 && DayNum(U("2026-02-30")) == DayNum(U("2026-03-02")) && Age(AText(U("2026-07-31")), AText(U("2026-07-26"))) == AInt(5) && Age(AText(U("2026-07-31")), AText(U("2026-08-02"))) == AInt(0) && Age(AText(U("2026-07-31")), AText(U("2026-13-02"))) == NoInt { }

// ---------------- The twin ----------------
method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.recDate == SDate(SF(pp, U("reconciliation_date"))) && o.asOf == (if SDate(SF(pp, U("as_of"))).AText? then SDate(SF(pp, U("as_of"))) else o.recDate)
  ensures o.currency == (if SNE(SF(pp, U("currency"))) then SUp(STrim(SF(pp, U("currency")).v.s)) else U("USD"))
  ensures var t := SF(pp, U("ageing_tolerance_days")); o.tol == (if t.Some? && t.v.JNum? && t.v.r >= 0.0 then AInt(t.v.r.Floor) else NoInt)
  ensures o.declCount == SCnt(SG(pp, SPOP[0], U("record_count"))) && o.declTotal == SAmt(SG(pp, SPOP[0], SAmtKey(0)))
  ensures o.matched == Bucket(SCnt(SG(pp, SPOP[1], U("record_count"))), SAmt(SG(pp, SPOP[1], SAmtKey(1)))) && o.unmatched == Bucket(SCnt(SG(pp, SPOP[2], U("record_count"))), SAmt(SG(pp, SPOP[2], SAmtKey(2)))) && o.partial == Bucket(SCnt(SG(pp, SPOP[3], U("record_count"))), SAmt(SG(pp, SPOP[3], SAmtKey(3))))
  ensures o.recCount == o.matched.count + o.unmatched.count + o.partial.count && o.recValue == o.matched.total + o.unmatched.total + o.partial.total && o.countBreak == o.recCount - o.declCount && o.valueBreak == o.recValue - o.declTotal
  ensures (o.countComplete <==> o.countBreak == 0) && (o.valueComplete <==> o.valueBreak == 0) && (o.complete <==> o.countComplete && o.valueComplete)
  ensures o.excCount == |o.exceptions| == |SX(pp)|
  ensures forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].id == (if SNE(SE(SX(pp)[i], U("exception_id"))) then STrim(SE(SX(pp)[i], U("exception_id")).v.s) else U("UNLABELLED-") + SDigits(i + 1))
  ensures forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].reason == (if SNE(SE(SX(pp)[i], U("reason_code"))) then STrim(SE(SX(pp)[i], U("reason_code")).v.s) else U("unclassified")) && o.exceptions[i].odate == SDate(SE(SX(pp)[i], U("opened_date"))) && o.exceptions[i].amount == SAmt(SE(SX(pp)[i], U("amount_minor_units")))
  ensures forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].age == (if o.asOf.AText? && o.exceptions[i].odate.AText? && SDayOf(o.asOf.t).AInt? && SDayOf(o.exceptions[i].odate.t).AInt? then AInt(if SDayOf(o.asOf.t).i >= SDayOf(o.exceptions[i].odate.t).i then SDayOf(o.asOf.t).i - SDayOf(o.exceptions[i].odate.t).i else 0) else NoInt)
  ensures forall i :: 0 <= i < |o.exceptions| ==> (o.exceptions[i].aged <==> o.exceptions[i].age.AInt? && o.tol.AInt? && o.exceptions[i].age.i > o.tol.i)
  ensures forall i :: 0 <= i < |o.exceptions| ==> SDispVal(o.exceptions[i].display) == AInt(o.exceptions[i].amount)
  ensures SDispVal(o.declTotalDisp) == AInt(o.declTotal) && SDispVal(o.recValueDisp) == AInt(o.recValue) && SDispVal(o.valueBreakDisp) == AInt(o.valueBreak) && (SAbs(o.unexDiff) < 100000000000000000000000 ==> SDispVal(o.unexDiffDisp) == AInt(o.unexDiff))
  ensures o.agedCount == SNAged(o.exceptions) && o.unexTotal == SSum(o.exceptions) && o.unexDiff == o.valueBreak - o.unexTotal && (o.hasUnex <==> o.unexDiff != 0)
  ensures o.attested <==> o.complete && o.agedCount == 0 && o.vanishedCount == 0 && !o.hasUnex
  ensures (o.contVerifiable <==> SF(pp, U("prior_period_exceptions")).Some? && SF(pp, U("prior_period_exceptions")).v != JNull) && o.priorCount == |SPrior(pp)| && o.vanishedCount == |o.vanished| && |o.vanished| + |o.docs| <= o.priorCount && (!o.contVerifiable ==> o.vanished == [] && o.docs == [])
  ensures forall v :: v in o.vanished ==> v.id != [] && v.id !in SIds(o.exceptions) && SRes(SResv(pp), v.id) == []
  ensures forall d :: d in o.docs ==> d.id !in SIds(o.exceptions) && d.reason != [] && SRes(SResv(pp), d.id) == d.reason
  ensures o.contVerifiable ==> forall k :: 0 <= k < |SPrior(pp)| && SPid(SPrior(pp)[k]) != [] && SPid(SPrior(pp)[k]) !in SIds(o.exceptions) ==> (SRes(SResv(pp), SPid(SPrior(pp)[k])) == [] ==> Van(SPid(SPrior(pp)[k]), if SNE(SE(SPrior(pp)[k], U("reason_code"))) then STrim(SE(SPrior(pp)[k], U("reason_code")).v.s) else U("unclassified"), SDate(SE(SPrior(pp)[k], U("opened_date")))) in o.vanished) && (SRes(SResv(pp), SPid(SPrior(pp)[k])) != [] ==> Doc(SPid(SPrior(pp)[k]), SRes(SResv(pp), SPid(SPrior(pp)[k]))) in o.docs)
  ensures var t := SF(pp, U("ageing_tolerance_days")); o.tol.NoInt? ==> |o.rejected| > 0 && o.rejected[0] == Rej(U("ageing_tolerance_days"), U("absent or not a non-negative number"), if t.None? then JNull else t.v)
  ensures |o.rejected| == SB(o.tol.NoInt?) + SBadPop(pp) + SBadExc(SX(pp)) + SB(SF(pp, U("prior_period_exceptions")).Some? && SF(pp, U("prior_period_exceptions")).v != JNull && !SF(pp, U("prior_period_exceptions")).v.JArr?)
  ensures forall k :: 0 <= k < 4 ==> SCnt(SG(pp, SPOP[k], U("record_count"))) == 0 && SG(pp, SPOP[k], U("record_count")) != Some(JNum(0.0)) ==> exists r :: r in o.rejected && r.where == SPOP[k] + U(".record_count") && r.reason == U("expected a non-negative integer count")
  ensures forall k :: 0 <= k < 4 ==> SAmt(SG(pp, SPOP[k], SAmtKey(k))) == 0 && SG(pp, SPOP[k], SAmtKey(k)) != Some(JNum(0.0)) ==> exists r :: r in o.rejected && r.where == SAmtW(k) && (SG(pp, SPOP[k], SAmtKey(k)).None? ==> r.reason == U("absent") && r.supplied == JNull)
  ensures forall i :: 0 <= i < |o.exceptions| ==> !SNE(SE(SX(pp)[i], U("reason_code"))) ==> Rej(U("exceptions[") + SDigits(i) + U("].reason_code"), U("absent"), JNull) in o.rejected
  ensures |o.rationale| == 4 + SB(o.agedCount > 0) + SB(o.hasUnex) && (o.rationale[1] == R_OK <==> o.complete) && (!o.contVerifiable ==> o.rationale[2] == R_UNVER) && o.rationale[|o.rationale| - 1] == R_LAST && o.note == NOTE
{
  F1(pp);
  F2(pp);
  F3(pp);
  F4(pp);
  F5(pp);
  F6(pp);
  F7(pp);
  F8(pp);
  F9(pp);
  F10(pp);
  F11(pp);
  F12(pp);
  F13(pp);
  F14(pp);
  F15(pp);
  F16(pp);
  F17(pp);
  F18(pp);
  F19(pp);
  F20(pp);
  F21(pp);
  F22(pp);
  F23(pp);
  F24(pp);
  F25(pp);
  F26(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.recDate == SDate(SF(pp, U("reconciliation_date"))) && o.asOf == (if SDate(SF(pp, U("as_of"))).AText? then SDate(SF(pp, U("as_of"))) else o.recDate);
  assert o.currency == (if SNE(SF(pp, U("currency"))) then SUp(STrim(SF(pp, U("currency")).v.s)) else U("USD"));
  assert var t := SF(pp, U("ageing_tolerance_days")); o.tol == (if t.Some? && t.v.JNum? && t.v.r >= 0.0 then AInt(t.v.r.Floor) else NoInt);
  assert o.declCount == SCnt(SG(pp, SPOP[0], U("record_count"))) && o.declTotal == SAmt(SG(pp, SPOP[0], SAmtKey(0)));
  assert o.matched == Bucket(SCnt(SG(pp, SPOP[1], U("record_count"))), SAmt(SG(pp, SPOP[1], SAmtKey(1)))) && o.unmatched == Bucket(SCnt(SG(pp, SPOP[2], U("record_count"))), SAmt(SG(pp, SPOP[2], SAmtKey(2)))) && o.partial == Bucket(SCnt(SG(pp, SPOP[3], U("record_count"))), SAmt(SG(pp, SPOP[3], SAmtKey(3))));
  assert o.recCount == o.matched.count + o.unmatched.count + o.partial.count && o.recValue == o.matched.total + o.unmatched.total + o.partial.total && o.countBreak == o.recCount - o.declCount && o.valueBreak == o.recValue - o.declTotal;
  assert (o.countComplete <==> o.countBreak == 0) && (o.valueComplete <==> o.valueBreak == 0) && (o.complete <==> o.countComplete && o.valueComplete);
  assert o.excCount == |o.exceptions| == |SX(pp)|;
  assert forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].id == (if SNE(SE(SX(pp)[i], U("exception_id"))) then STrim(SE(SX(pp)[i], U("exception_id")).v.s) else U("UNLABELLED-") + SDigits(i + 1));
  assert forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].reason == (if SNE(SE(SX(pp)[i], U("reason_code"))) then STrim(SE(SX(pp)[i], U("reason_code")).v.s) else U("unclassified")) && o.exceptions[i].odate == SDate(SE(SX(pp)[i], U("opened_date"))) && o.exceptions[i].amount == SAmt(SE(SX(pp)[i], U("amount_minor_units")));
  assert forall i :: 0 <= i < |o.exceptions| ==> o.exceptions[i].age == (if o.asOf.AText? && o.exceptions[i].odate.AText? && SDayOf(o.asOf.t).AInt? && SDayOf(o.exceptions[i].odate.t).AInt? then AInt(if SDayOf(o.asOf.t).i >= SDayOf(o.exceptions[i].odate.t).i then SDayOf(o.asOf.t).i - SDayOf(o.exceptions[i].odate.t).i else 0) else NoInt);
  assert forall i :: 0 <= i < |o.exceptions| ==> (o.exceptions[i].aged <==> o.exceptions[i].age.AInt? && o.tol.AInt? && o.exceptions[i].age.i > o.tol.i);
  assert forall i :: 0 <= i < |o.exceptions| ==> SDispVal(o.exceptions[i].display) == AInt(o.exceptions[i].amount);
  assert SDispVal(o.declTotalDisp) == AInt(o.declTotal) && SDispVal(o.recValueDisp) == AInt(o.recValue) && SDispVal(o.valueBreakDisp) == AInt(o.valueBreak) && (SAbs(o.unexDiff) < 100000000000000000000000 ==> SDispVal(o.unexDiffDisp) == AInt(o.unexDiff));
  assert o.agedCount == SNAged(o.exceptions) && o.unexTotal == SSum(o.exceptions) && o.unexDiff == o.valueBreak - o.unexTotal && (o.hasUnex <==> o.unexDiff != 0);
  assert o.attested <==> o.complete && o.agedCount == 0 && o.vanishedCount == 0 && !o.hasUnex;
  assert (o.contVerifiable <==> SF(pp, U("prior_period_exceptions")).Some? && SF(pp, U("prior_period_exceptions")).v != JNull) && o.priorCount == |SPrior(pp)| && o.vanishedCount == |o.vanished| && |o.vanished| + |o.docs| <= o.priorCount && (!o.contVerifiable ==> o.vanished == [] && o.docs == []);
  assert forall v :: v in o.vanished ==> v.id != [] && v.id !in SIds(o.exceptions) && SRes(SResv(pp), v.id) == [];
  assert forall d :: d in o.docs ==> d.id !in SIds(o.exceptions) && d.reason != [] && SRes(SResv(pp), d.id) == d.reason;
  assert o.contVerifiable ==> forall k :: 0 <= k < |SPrior(pp)| && SPid(SPrior(pp)[k]) != [] && SPid(SPrior(pp)[k]) !in SIds(o.exceptions) ==> (SRes(SResv(pp), SPid(SPrior(pp)[k])) == [] ==> Van(SPid(SPrior(pp)[k]), if SNE(SE(SPrior(pp)[k], U("reason_code"))) then STrim(SE(SPrior(pp)[k], U("reason_code")).v.s) else U("unclassified"), SDate(SE(SPrior(pp)[k], U("opened_date")))) in o.vanished) && (SRes(SResv(pp), SPid(SPrior(pp)[k])) != [] ==> Doc(SPid(SPrior(pp)[k]), SRes(SResv(pp), SPid(SPrior(pp)[k]))) in o.docs);
  assert var t := SF(pp, U("ageing_tolerance_days")); o.tol.NoInt? ==> |o.rejected| > 0 && o.rejected[0] == Rej(U("ageing_tolerance_days"), U("absent or not a non-negative number"), if t.None? then JNull else t.v);
  assert |o.rejected| == SB(o.tol.NoInt?) + SBadPop(pp) + SBadExc(SX(pp)) + SB(SF(pp, U("prior_period_exceptions")).Some? && SF(pp, U("prior_period_exceptions")).v != JNull && !SF(pp, U("prior_period_exceptions")).v.JArr?);
  assert forall k :: 0 <= k < 4 ==> SCnt(SG(pp, SPOP[k], U("record_count"))) == 0 && SG(pp, SPOP[k], U("record_count")) != Some(JNum(0.0)) ==> exists r :: r in o.rejected && r.where == SPOP[k] + U(".record_count") && r.reason == U("expected a non-negative integer count");
  assert forall k :: 0 <= k < 4 ==> SAmt(SG(pp, SPOP[k], SAmtKey(k))) == 0 && SG(pp, SPOP[k], SAmtKey(k)) != Some(JNum(0.0)) ==> exists r :: r in o.rejected && r.where == SAmtW(k) && (SG(pp, SPOP[k], SAmtKey(k)).None? ==> r.reason == U("absent") && r.supplied == JNull);
  assert forall i :: 0 <= i < |o.exceptions| ==> !SNE(SE(SX(pp)[i], U("reason_code"))) ==> Rej(U("exceptions[") + SDigits(i) + U("].reason_code"), U("absent"), JNull) in o.rejected;
  assert |o.rationale| == 4 + SB(o.agedCount > 0) + SB(o.hasUnex) && (o.rationale[1] == R_OK <==> o.complete) && (!o.contVerifiable ==> o.rationale[2] == R_UNVER) && o.rationale[|o.rationale| - 1] == R_LAST && o.note == NOTE;
}
