// Model of the lookback completeness reconciliation: each declared period compares the source
// system record count with the extract count, then totals, gap and unverifiable period lists and
// an overall status are derived. Numbers are exact rationals. Objects carrying their own toString
// key, and numeric text with an exponent above 400, are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real, t: seq<char>) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA(items: seq<J>) | JO(keys: seq<seq<char>>, vals: seq<J>)

// Result of the JavaScript Number conversion: a finite value or not finite (NaN, Infinity).
datatype NumR = Fin(r: real) | NonFin

function Field(keys: seq<seq<char>>, vals: seq<J>, k: seq<char>): J
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JU else if keys[0] == k then vals[0] else Field(keys[1..], vals[1..], k)
}
function Get(v: J, k: seq<char>): J { if v.JO? then Field(v.keys, v.vals, k) else JU }

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x, t) => x != 0.0
  case JNaN => false
  case JInf(n) => true
  case JS(s) => s != []
  case JA(a) => true
  case JO(k, w) => true
}

// The JavaScript String conversion.
function Str(v: J): seq<char>
  decreases v
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(x, t) => t
  case JNaN => "NaN"
  case JInf(n) => if n then "-Infinity" else "Infinity"
  case JS(s) => s
  case JA(a) => Join(a)
  case JO(k, w) => "[object Object]"
}
function Join(a: seq<J>): seq<char>
  decreases a
{
  if |a| == 0 then []
  else
    var head := if a[0].JU? || a[0].JN? then [] else Str(a[0]);
    if |a| == 1 then head else head + "," + Join(a[1..])
}

// An object carrying its own toString key makes the conversion throw; such values are outside the model.
predicate Plain(v: J)
  decreases v
{
  match v
  case JA(a) => forall i :: 0 <= i < |a| ==> Plain(a[i])
  case JO(k, w) => "toString" !in k
  case _ => true
}

predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c as int == 11 || c as int == 12 || c as int == 160 ||
  c as int == 5760 || (8192 <= c as int <= 8202) || c as int == 8232 || c as int == 8233 || c as int == 8239 ||
  c as int == 8287 || c as int == 12288 || c as int == 65279
}
function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s
}
function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}
function Trim(s: seq<char>): seq<char> { TrimRight(TrimLeft(s)) }

// Text to number, following the JavaScript numeric string grammar.
function DigitVal(c: char): int
{
  if '0' <= c <= '9' then c as int - '0' as int
  else if 'a' <= c <= 'f' then c as int - 'a' as int + 10
  else if 'A' <= c <= 'F' then c as int - 'A' as int + 10
  else 99
}
function DigitRun(s: seq<char>, base: int): nat
  ensures DigitRun(s, base) <= |s|
  decreases |s|
{
  if |s| > 0 && DigitVal(s[0]) < base then 1 + DigitRun(s[1..], base) else 0
}
function IntVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else IntVal(s[..|s| - 1], base) * base + DigitVal(s[|s| - 1])
}
function Pow10(n: nat): real
  ensures Pow10(n) >= 1.0
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}
const MaxDouble: real := 17976931348623157.0 * Pow10(292)

// NumBig marks an exponent too large to model.
datatype Parsed = PNum(n: NumR) | PBig

function Signed(neg: bool, m: real): Parsed
{
  if m > MaxDouble then PNum(NonFin) else PNum(Fin(if neg then -m else m))
}
function Decimal(s: seq<char>): Parsed
{
  var neg := |s| > 0 && s[0] == '-';
  var u := if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s;
  if u == "Infinity" then PNum(NonFin) else
  var ni := DigitRun(u, 10);
  var ip := u[..ni];
  var r1 := u[ni..];
  var dot := |r1| > 0 && r1[0] == '.';
  var r2 := if dot then r1[1..] else r1;
  var nf := if dot then DigitRun(r2, 10) else 0;
  var fp := r2[..nf];
  var r3 := r2[nf..];
  if ni == 0 && nf == 0 then PNum(NonFin) else
  var mant := (IntVal(ip, 10) as real) + (IntVal(fp, 10) as real) / Pow10(nf);
  if |r3| == 0 then Signed(neg, mant) else
  if r3[0] != 'e' && r3[0] != 'E' then PNum(NonFin) else
  var e0 := r3[1..];
  var eneg := |e0| > 0 && e0[0] == '-';
  var ed := if |e0| > 0 && (e0[0] == '-' || e0[0] == '+') then e0[1..] else e0;
  if |ed| == 0 || DigitRun(ed, 10) != |ed| then PNum(NonFin) else
  var e := IntVal(ed, 10);
  if e > 400 || e < 0 then PBig else
  Signed(neg, if eneg then mant / Pow10(e) else mant * Pow10(e))
}
function StrNum(s: seq<char>): Parsed
{
  var t := Trim(s);
  if |t| == 0 then PNum(Fin(0.0))
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X' || t[1] == 'o' || t[1] == 'O' || t[1] == 'b' || t[1] == 'B') then
    var base := if t[1] == 'x' || t[1] == 'X' then 16 else if t[1] == 'o' || t[1] == 'O' then 8 else 2;
    var d := t[2..];
    if |d| == 0 || DigitRun(d, base) != |d| then PNum(NonFin) else Signed(false, IntVal(d, base) as real)
  else Decimal(t)
}
// The JavaScript Number conversion of a value.
function Parse(v: J): Parsed
{
  match v
  case JU => PNum(NonFin)
  case JN => PNum(Fin(0.0))
  case JB(b) => PNum(Fin(if b then 1.0 else 0.0))
  case JNum(x, t) => PNum(Fin(x))
  case JNaN => PNum(NonFin)
  case JInf(n) => PNum(NonFin)
  case JS(s) => StrNum(s)
  case JA(a) => StrNum(Str(v))
  case JO(k, w) => PNum(NonFin)
}
// Number(v), replaced by zero when it is not finite.
function Num0(v: J): real
{
  var p := Parse(v);
  if p.PNum? && p.n.Fin? then p.n.r else 0.0
}
predicate Numeric(v: J) { Plain(v) && (!(v.JS? || v.JA?) || Parse(v).PNum?) }

// Math.round(v * 100) / 100 in exact arithmetic.
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

datatype Period = Period(period_label: seq<char>, source_record_count: int, extract_record_count: int, dedup_record_count: int,
  duplicate_count: int, gap_count: int, coverage_pct: real, snapshot_available: bool, period_status: seq<char>)

datatype Out = Out(period_count: int, periods: seq<Period>, total_source_record_count: int, total_extract_record_count: int,
  total_duplicate_count: int, verifiable_source_count: int, verifiable_extract_count: int, overall_coverage_pct: real,
  gap_periods: seq<seq<char>>, unverifiable_periods: seq<seq<char>>, lookback_status: seq<char>)

const NoSnapshot: seq<char> := "unverifiable_no_snapshot"

function Periods(pp: J): seq<J>
{
  var v := Get(pp, "periods");
  if v.JA? then v.items else []
}
predicate InDomain(pp: J)
{
  forall p <- Periods(pp) :: Plain(Get(p, "period_label")) && Numeric(Get(p, "source_record_count")) && Numeric(Get(p, "extract_record_count")) && Numeric(Get(p, "dedup_record_count"))
}

// String(v == null ? '' : v).trim()
function Text(v: J): seq<char> { if v.JU? || v.JN? then [] else Trim(Str(v)) }
function LabelOf(p: J): seq<char> { if Text(Get(p, "period_label")) == [] then "unlabeled_period" else Text(Get(p, "period_label")) }
// Math.max(0, Math.trunc(x)); every negative value gives 0.
function Whole(x: real): nat { if x < 0.0 then 0 else x.Floor }
// Number(v) when finite, otherwise the default.
function NumOr(v: J, d: real): real
{
  var p := Parse(v);
  if p.PNum? && p.n.Fin? then p.n.r else d
}
function Coverage(extract: int, source: int): real
{
  if source > 0 then Round2((extract as real / source as real) * 100.0) else if extract > 0 then 0.0 else 100.0
}
function Status(snapshot: bool, gap: int, dup: int): seq<char>
{
  if !snapshot then NoSnapshot else if gap > 0 then "incomplete" else if dup > 0 then "complete_with_duplicates" else "complete"
}
function Reconcile(p: J): Period
{
  var src := Whole(NumOr(Get(p, "source_record_count"), 0.0));
  var ext := Whole(NumOr(Get(p, "extract_record_count"), 0.0));
  var ded := Whole(NumOr(Get(p, "dedup_record_count"), ext as real));
  var gap := if src - ext > 0 then src - ext else 0;
  var dup := if ext - ded > 0 then ext - ded else 0;
  var snap := Get(p, "snapshot_available") == JB(true);
  Period(LabelOf(p), src, ext, ded, dup, gap, Coverage(ext, src), snap, Status(snap, gap, dup))
}

function Sum(a: seq<int>): int
  decreases |a|
{
  if |a| == 0 then 0 else Sum(a[..|a| - 1]) + a[|a| - 1]
}
function Sources(ps: seq<Period>): seq<int> { seq(|ps|, i requires 0 <= i < |ps| => ps[i].source_record_count) }
function Extracts(ps: seq<Period>): seq<int> { seq(|ps|, i requires 0 <= i < |ps| => ps[i].extract_record_count) }
function Duplicates(ps: seq<Period>): seq<int> { seq(|ps|, i requires 0 <= i < |ps| => ps[i].duplicate_count) }
function VerifiableSources(ps: seq<Period>): seq<int> { seq(|ps|, i requires 0 <= i < |ps| => if ps[i].period_status != NoSnapshot then ps[i].source_record_count else 0) }
function VerifiableExtracts(ps: seq<Period>): seq<int> { seq(|ps|, i requires 0 <= i < |ps| => if ps[i].period_status != NoSnapshot then ps[i].extract_record_count else 0) }

// Number of periods with the given status.
function CountStatus(ps: seq<Period>, st: seq<char>): nat
  decreases |ps|
{
  if |ps| == 0 then 0 else CountStatus(ps[..|ps| - 1], st) + (if ps[|ps| - 1].period_status == st then 1 else 0)
}
function Labels(ps: seq<Period>, st: seq<char>): seq<seq<char>>
  ensures |Labels(ps, st)| == CountStatus(ps, st)
  decreases |ps|
{
  if |ps| == 0 then []
  else Labels(ps[..|ps| - 1], st) + (if ps[|ps| - 1].period_status == st then [ps[|ps| - 1].period_label] else [])
}
lemma LabelsAt(ps: seq<Period>, st: seq<char>)
  ensures forall i :: 0 <= i < |ps| && ps[i].period_status == st ==> CountStatus(ps[..i], st) < |Labels(ps, st)| && Labels(ps, st)[CountStatus(ps[..i], st)] == ps[i].period_label
  decreases |ps|
{
  if |ps| > 0 {
    var h := ps[..|ps| - 1];
    LabelsAt(h, st);
    forall i | 0 <= i < |ps| && ps[i].period_status == st
      ensures CountStatus(ps[..i], st) < |Labels(ps, st)| && Labels(ps, st)[CountStatus(ps[..i], st)] == ps[i].period_label
    {
      if i < |ps| - 1 { assert h[..i] == ps[..i]; assert h[i] == ps[i]; } else { assert ps[..i] == h; }
    }
  }
}
lemma CountWitness(ps: seq<Period>, st: seq<char>)
  ensures CountStatus(ps, st) > 0 <==> exists i :: 0 <= i < |ps| && ps[i].period_status == st
  decreases |ps|
{
  if |ps| > 0 {
    var h := ps[..|ps| - 1];
    CountWitness(h, st);
    assert forall i :: 0 <= i < |h| ==> h[i] == ps[i];
  }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.period_count == |Periods(pp)|
  ensures |o.periods| == |Periods(pp)|
  ensures forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].period_label == LabelOf(Periods(pp)[i])
  ensures forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].source_record_count == Whole(NumOr(Get(Periods(pp)[i], "source_record_count"), 0.0))
  ensures forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].extract_record_count == Whole(NumOr(Get(Periods(pp)[i], "extract_record_count"), 0.0))
  ensures forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].dedup_record_count == Whole(NumOr(Get(Periods(pp)[i], "dedup_record_count"), o.periods[i].extract_record_count as real))
  ensures forall i :: 0 <= i < |o.periods| ==> o.periods[i].duplicate_count == (if o.periods[i].extract_record_count > o.periods[i].dedup_record_count then o.periods[i].extract_record_count - o.periods[i].dedup_record_count else 0)
  ensures forall i :: 0 <= i < |o.periods| ==> o.periods[i].gap_count == (if o.periods[i].source_record_count > o.periods[i].extract_record_count then o.periods[i].source_record_count - o.periods[i].extract_record_count else 0)
  ensures forall i :: 0 <= i < |o.periods| && o.periods[i].source_record_count > 0 ==> o.periods[i].coverage_pct == Round2((o.periods[i].extract_record_count as real / o.periods[i].source_record_count as real) * 100.0)
  ensures forall i :: 0 <= i < |o.periods| && o.periods[i].source_record_count <= 0 ==> o.periods[i].coverage_pct == (if o.periods[i].extract_record_count > 0 then 0.0 else 100.0)
  ensures forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].snapshot_available == (Get(Periods(pp)[i], "snapshot_available") == JB(true))
  ensures forall i :: 0 <= i < |o.periods| ==> o.periods[i].period_status == (if !o.periods[i].snapshot_available then "unverifiable_no_snapshot" else if o.periods[i].gap_count > 0 then "incomplete" else if o.periods[i].duplicate_count > 0 then "complete_with_duplicates" else "complete")
  ensures o.total_source_record_count == Sum(Sources(o.periods))
  ensures o.total_extract_record_count == Sum(Extracts(o.periods))
  ensures o.total_duplicate_count == Sum(Duplicates(o.periods))
  ensures o.verifiable_source_count == Sum(VerifiableSources(o.periods))
  ensures o.verifiable_extract_count == Sum(VerifiableExtracts(o.periods))
  ensures o.overall_coverage_pct == (if o.verifiable_source_count > 0 then Round2((o.verifiable_extract_count as real / o.verifiable_source_count as real) * 100.0) else if o.verifiable_extract_count > 0 then 0.0 else 100.0)
  ensures |o.gap_periods| == CountStatus(o.periods, "incomplete")
  ensures forall i :: 0 <= i < |o.periods| && o.periods[i].period_status == "incomplete" ==> CountStatus(o.periods[..i], "incomplete") < |o.gap_periods| && o.gap_periods[CountStatus(o.periods[..i], "incomplete")] == o.periods[i].period_label
  ensures |o.unverifiable_periods| == CountStatus(o.periods, "unverifiable_no_snapshot")
  ensures forall i :: 0 <= i < |o.periods| && o.periods[i].period_status == "unverifiable_no_snapshot" ==> CountStatus(o.periods[..i], "unverifiable_no_snapshot") < |o.unverifiable_periods| && o.unverifiable_periods[CountStatus(o.periods[..i], "unverifiable_no_snapshot")] == o.periods[i].period_label
  ensures o.lookback_status == (if exists i :: 0 <= i < |o.periods| && o.periods[i].period_status == "unverifiable_no_snapshot" then "incomplete_unverifiable_periods_present" else if exists i :: 0 <= i < |o.periods| && o.periods[i].period_status == "incomplete" then "incomplete_gaps_present" else "complete")
{
  var src := Periods(pp);
  var ps := seq(|src|, i requires 0 <= i < |src| => Reconcile(src[i]));
  var unv := Labels(ps, NoSnapshot);
  var gaps := Labels(ps, "incomplete");
  var vs := Sum(VerifiableSources(ps));
  var ve := Sum(VerifiableExtracts(ps));
  o := Out(|ps|, ps, Sum(Sources(ps)), Sum(Extracts(ps)), Sum(Duplicates(ps)), vs, ve, Coverage(ve, vs), gaps, unv,
    if |unv| > 0 then "incomplete_unverifiable_periods_present" else if |gaps| > 0 then "incomplete_gaps_present" else "complete");
  LabelsAt(ps, "incomplete");
  LabelsAt(ps, NoSnapshot);
  CountWitness(ps, "incomplete");
  CountWitness(ps, NoSnapshot);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  reveal Periods, Sources, Extracts, Duplicates, VerifiableSources, VerifiableExtracts;
  var o := TwinCompute(pp);
  assert o.period_count == |Periods(pp)|;
  assert |o.periods| == |Periods(pp)|;
  assert forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].period_label == LabelOf(Periods(pp)[i]);
  assert forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].source_record_count == Whole(NumOr(Get(Periods(pp)[i], "source_record_count"), 0.0));
  assert forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].extract_record_count == Whole(NumOr(Get(Periods(pp)[i], "extract_record_count"), 0.0));
  assert forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].dedup_record_count == Whole(NumOr(Get(Periods(pp)[i], "dedup_record_count"), o.periods[i].extract_record_count as real));
  assert forall i :: 0 <= i < |o.periods| ==> o.periods[i].duplicate_count == (if o.periods[i].extract_record_count > o.periods[i].dedup_record_count then o.periods[i].extract_record_count - o.periods[i].dedup_record_count else 0);
  assert forall i :: 0 <= i < |o.periods| ==> o.periods[i].gap_count == (if o.periods[i].source_record_count > o.periods[i].extract_record_count then o.periods[i].source_record_count - o.periods[i].extract_record_count else 0);
  assert forall i :: 0 <= i < |o.periods| && o.periods[i].source_record_count > 0 ==> o.periods[i].coverage_pct == Round2((o.periods[i].extract_record_count as real / o.periods[i].source_record_count as real) * 100.0);
  assert forall i :: 0 <= i < |o.periods| && o.periods[i].source_record_count <= 0 ==> o.periods[i].coverage_pct == (if o.periods[i].extract_record_count > 0 then 0.0 else 100.0);
  assert forall i :: 0 <= i < |o.periods| && i < |Periods(pp)| ==> o.periods[i].snapshot_available == (Get(Periods(pp)[i], "snapshot_available") == JB(true));
  assert forall i :: 0 <= i < |o.periods| ==> o.periods[i].period_status == (if !o.periods[i].snapshot_available then "unverifiable_no_snapshot" else if o.periods[i].gap_count > 0 then "incomplete" else if o.periods[i].duplicate_count > 0 then "complete_with_duplicates" else "complete");
  assert o.total_source_record_count == Sum(Sources(o.periods));
  assert o.total_extract_record_count == Sum(Extracts(o.periods));
  assert o.total_duplicate_count == Sum(Duplicates(o.periods));
  assert o.verifiable_source_count == Sum(VerifiableSources(o.periods));
  assert o.verifiable_extract_count == Sum(VerifiableExtracts(o.periods));
  assert o.overall_coverage_pct == (if o.verifiable_source_count > 0 then Round2((o.verifiable_extract_count as real / o.verifiable_source_count as real) * 100.0) else if o.verifiable_extract_count > 0 then 0.0 else 100.0);
  assert |o.gap_periods| == CountStatus(o.periods, "incomplete");
  assert forall i :: 0 <= i < |o.periods| && o.periods[i].period_status == "incomplete" ==> CountStatus(o.periods[..i], "incomplete") < |o.gap_periods| && o.gap_periods[CountStatus(o.periods[..i], "incomplete")] == o.periods[i].period_label;
  assert |o.unverifiable_periods| == CountStatus(o.periods, "unverifiable_no_snapshot");
  assert forall i :: 0 <= i < |o.periods| && o.periods[i].period_status == "unverifiable_no_snapshot" ==> CountStatus(o.periods[..i], "unverifiable_no_snapshot") < |o.unverifiable_periods| && o.unverifiable_periods[CountStatus(o.periods[..i], "unverifiable_no_snapshot")] == o.periods[i].period_label;
  assert o.lookback_status == (if exists i :: 0 <= i < |o.periods| && o.periods[i].period_status == "unverifiable_no_snapshot" then "incomplete_unverifiable_periods_present" else if exists i :: 0 <= i < |o.periods| && o.periods[i].period_status == "incomplete" then "incomplete_gaps_present" else "complete");
}
