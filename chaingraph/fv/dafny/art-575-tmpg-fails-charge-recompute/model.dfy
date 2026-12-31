// Model of the fails-charge recompute: each declared fail is validated, its charge is recomputed
// from par, days and reference rate, compared with the claimed charge inside the declared
// tolerance, and the rows are totalled into a verdict. Amounts are exact integers. A tolerance
// object carrying its own toString key is outside the modelled domain.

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

datatype Opt<T> = None | Some(v: T)

// Rows of a list that carry an entry, kept in order.
function Count<T>(a: seq<Opt<T>>): nat
  decreases |a|
{
  if |a| == 0 then 0 else Count(a[..|a| - 1]) + (if a[|a| - 1].Some? then 1 else 0)
}
function Somes<T>(a: seq<Opt<T>>): seq<T>
  ensures |Somes(a)| == Count(a)
  decreases |a|
{
  if |a| == 0 then [] else Somes(a[..|a| - 1]) + (if a[|a| - 1].Some? then [a[|a| - 1].v] else [])
}
lemma SomesAt<T>(a: seq<Opt<T>>)
  ensures forall i :: 0 <= i < |a| && a[i].Some? ==> Count(a[..i]) < |Somes(a)| && Somes(a)[Count(a[..i])] == a[i].v
  decreases |a|
{
  if |a| > 0 {
    var h := a[..|a| - 1];
    SomesAt(h);
    forall i | 0 <= i < |a| && a[i].Some?
      ensures Count(a[..i]) < |Somes(a)| && Somes(a)[Count(a[..i])] == a[i].v
    {
      if i < |a| - 1 { assert h[..i] == a[..i]; assert h[i] == a[i]; } else { assert a[..i] == h; }
    }
  }
}

datatype Det = Det(fail_id: seq<char>, par_amount_minor: int, days_failed: int, reference_rate_bps: int, rate_diff_bps: int,
  recomputed_charge_minor: int, claimed_charge_minor: Opt<int>, delta_minor: Opt<int>, verdict: seq<char>)
datatype Rej = Rej(where: seq<char>, reason: seq<char>, supplied: J)

datatype Out = Out(state: seq<char>, reason: Opt<seq<char>>, diff_tolerance_minor: Opt<int>, verdict: seq<char>, fail_count: int,
  determinations: seq<Det>, total_recomputed_charge_minor: int, total_claimed_charge_minor: Opt<int>,
  rejected_inputs: seq<Rej>, scope_note: seq<char>, clause_note: seq<char>)

const ScopeNote: seq<char> := "Performs arithmetic only over caller-declared par amounts, reference rates, and fail-day counts. Does not source, derive, or independently verify any fail status, par amount, or reference rate, and makes no TMPG/NY Fed endorsement claim."
const ClauseNote: seq<char> := "NY Fed Treasury Market Practices Group fails-charge trading practice (2016 revision): charge = max(0, 3% - reference rate) / 360 x par x days failed. Confirm the current practice text at newyorkfed.org before relying on a computed figure for a live claim."
const MaxSafe: real := 9007199254740991.0

function Declared(v: J): bool { !v.JU? && !v.JN? && v != JS("") }
predicate WholeNumber(v: J) { v.JNum? && v.x == v.x.Floor as real && 0.0 <= v.x <= MaxSafe }
function NonNegInt(v: J): Opt<int> { if WholeNumber(v) then Some(v.x.Floor) else None }
function PosInt(v: J): Opt<int> { if WholeNumber(v) && v.x > 0.0 then Some(v.x.Floor) else None }

// The fail list, cut to its first 500 rows.
function Fails(pp: J): seq<J>
{
  var v := Get(pp, "fails");
  if !v.JA? then [] else if |v.items| > 500 then v.items[..500] else v.items
}
predicate InDomain(pp: J)
{
  var t := Get(pp, "diff_tolerance_minor");
  Plain(t)
}

// The trimmed identifier, or the empty text when it is absent or not text.
function IdOf(row: J): seq<char> { var v := Get(row, "fail_id"); if v.JS? then Trim(v.s) else [] }
predicate Valid(row: J)
{
  IdOf(row) != [] && PosInt(Get(row, "par_amount_minor")).Some? && PosInt(Get(row, "days_failed")).Some? && NonNegInt(Get(row, "reference_rate_bps")).Some?
}
// An earlier row already took this identifier.
predicate Dup(r: seq<J>, i: int)
  requires 0 <= i < |r|
{
  exists j :: 0 <= j < i && Valid(r[j]) && IdOf(r[j]) == IdOf(r[i])
}
predicate Accepted(r: seq<J>, i: int)
  requires 0 <= i < |r|
{
  Valid(r[i]) && !Dup(r, i)
}

// par x days x (300 - rate) / (10000 x 360), rounded half up to a whole minor unit.
function Charge(par: int, days: int, rate: int): int
{
  var diff := if 300 - rate > 0 then 300 - rate else 0;
  (2 * (diff * par * days) + 3600000) / 7200000
}
function Abs(x: int): int { if x < 0 then -x else x }
function DetOf(row: J, tol: int): Det
  requires Valid(row)
{
  var par := PosInt(Get(row, "par_amount_minor")).v;
  var days := PosInt(Get(row, "days_failed")).v;
  var rate := NonNegInt(Get(row, "reference_rate_bps")).v;
  var c := Charge(par, days, rate);
  var claim := if Declared(Get(row, "claimed_charge_minor")) then NonNegInt(Get(row, "claimed_charge_minor")) else None;
  Det(IdOf(row), par, days, rate, if 300 - rate > 0 then 300 - rate else 0, c, claim,
    if claim.Some? then Some(c - claim.v) else None,
    if claim.None? then "INDETERMINATE" else if Abs(c - claim.v) <= tol then "MATCHES" else "DIVERGES")
}

function At(i: int, field: seq<char>): seq<char> { "fails[" + NatText(i) + "]." + field }
function NatText(n: int): seq<char>
  decreases n
{
  if 0 <= n < 10 then ["0123456789"[n]] else if n >= 10 then NatText(n / 10) + ["0123456789"[n % 10]] else []
}
// The rejection a row produces, if any.
function RejOf(r: seq<J>, i: int): Opt<Rej>
  requires 0 <= i < |r|
{
  var row := r[i];
  var id := IdOf(row);
  if id == [] then Some(Rej(At(i, "fail_id"), "absent", JN))
  else if Dup(r, i) then Some(Rej(At(i, "fail_id"), "duplicate fail_id", JS(id)))
  else if PosInt(Get(row, "par_amount_minor")).None? then Some(Rej(At(i, "par_amount_minor"), "absent or not a positive integer number of minor units", JS(id)))
  else if PosInt(Get(row, "days_failed")).None? then Some(Rej(At(i, "days_failed"), "absent or not a positive integer", JS(id)))
  else if NonNegInt(Get(row, "reference_rate_bps")).None? then Some(Rej(At(i, "reference_rate_bps"), "absent or not a non-negative integer number of basis points", JS(id)))
  else if Declared(Get(row, "claimed_charge_minor")) && NonNegInt(Get(row, "claimed_charge_minor")).None? then Some(Rej(At(i, "claimed_charge_minor"), "declared but not a non-negative safe integer number of minor units", JS(id)))
  else None
}
function DetRows(r: seq<J>, tol: int): seq<Opt<Det>>
{
  seq(|r|, i requires 0 <= i < |r| => if Accepted(r, i) then Some(DetOf(r[i], tol)) else None)
}
function RejRows(r: seq<J>): seq<Opt<Rej>>
{
  seq(|r|, i requires 0 <= i < |r| => RejOf(r, i))
}

function Sum(a: seq<int>): int
  decreases |a|
{
  if |a| == 0 then 0 else Sum(a[..|a| - 1]) + a[|a| - 1]
}
function Charges(d: seq<Det>): seq<int> { seq(|d|, i requires 0 <= i < |d| => d[i].recomputed_charge_minor) }
function Claims(d: seq<Det>): seq<int> { seq(|d|, i requires 0 <= i < |d| => if d[i].claimed_charge_minor.Some? then d[i].claimed_charge_minor.v else 0) }

predicate TolOk(pp: J) { Declared(Get(pp, "diff_tolerance_minor")) && NonNegInt(Get(pp, "diff_tolerance_minor")).Some? }
function Rows(pp: J): seq<J> { if TolOk(pp) then Fails(pp) else [] }
function TolValue(pp: J): int { if TolOk(pp) then NonNegInt(Get(pp, "diff_tolerance_minor")).v else 0 }
function TolRej(t: J): Rej
{
  if !Declared(t) then Rej("diff_tolerance_minor", "absent -- a diff tolerance must be declared, never defaulted", JN)
  else Rej("diff_tolerance_minor", "not a non-negative safe integer number of minor units", if t.JNum? || t.JNaN? || t.JInf? then t else JS(Str(t)))
}

method TwinCompute(pp: J) returns (o: Out)
  ensures !TolOk(pp) ==> o.rejected_inputs == [TolRej(Get(pp, "diff_tolerance_minor"))]
  ensures o.diff_tolerance_minor == (if TolOk(pp) then Some(NonNegInt(Get(pp, "diff_tolerance_minor")).v) else None)
  ensures var r := Rows(pp); |o.determinations| == Count(DetRows(r, TolValue(pp)))
  ensures var r := Rows(pp); forall i :: 0 <= i < |r| && Accepted(r, i) ==> Count(DetRows(r, TolValue(pp))[..i]) < |o.determinations| && o.determinations[Count(DetRows(r, TolValue(pp))[..i])] == DetOf(r[i], TolValue(pp))
  ensures var r := Rows(pp); TolOk(pp) ==> |o.rejected_inputs| == Count(RejRows(r))
  ensures var r := Rows(pp); TolOk(pp) ==> forall i :: 0 <= i < |r| && RejOf(r, i).Some? ==> Count(RejRows(r)[..i]) < |o.rejected_inputs| && o.rejected_inputs[Count(RejRows(r)[..i])] == RejOf(r, i).v
  ensures o.fail_count == |o.determinations|
  ensures o.state == (if |o.determinations| > 0 then "ran" else "did_not_run")
  ensures o.reason == (if |o.determinations| > 0 then None else if !TolOk(pp) then Some("diff_tolerance_not_declared") else Some("required_inputs_incomplete"))
  ensures o.verdict == (if |o.determinations| == 0 then "INDETERMINATE" else if exists i :: 0 <= i < |o.determinations| && o.determinations[i].verdict == "DIVERGES" then "DIVERGES" else if exists i :: 0 <= i < |o.determinations| && o.determinations[i].verdict == "INDETERMINATE" then "INDETERMINATE" else "MATCHES")
  ensures o.total_recomputed_charge_minor == Sum(Charges(o.determinations))
  ensures o.total_claimed_charge_minor == (if exists i :: 0 <= i < |o.determinations| && o.determinations[i].claimed_charge_minor.Some? then Some(Sum(Claims(o.determinations))) else None)
  ensures o.scope_note == ScopeNote
  ensures o.clause_note == ClauseNote
{
  hide Trim, TrimLeft, TrimRight, Str, NatText, Charge, DetOf, RejOf;
  var r := Rows(pp);
  var tol := TolValue(pp);
  var dets := Somes(DetRows(r, tol));
  var rej := if TolOk(pp) then Somes(RejRows(r)) else [TolRej(Get(pp, "diff_tolerance_minor"))];
  var diverges := exists i :: 0 <= i < |dets| && dets[i].verdict == "DIVERGES";
  var open := exists i :: 0 <= i < |dets| && dets[i].verdict == "INDETERMINATE";
  var claimed := exists i :: 0 <= i < |dets| && dets[i].claimed_charge_minor.Some?;
  var ran := |dets| > 0;
  o := Out(if ran then "ran" else "did_not_run",
    if ran then None else if !TolOk(pp) then Some("diff_tolerance_not_declared") else Some("required_inputs_incomplete"),
    if TolOk(pp) then Some(tol) else None,
    if !ran then "INDETERMINATE" else if diverges then "DIVERGES" else if open then "INDETERMINATE" else "MATCHES",
    |dets|, dets, Sum(Charges(dets)), if claimed then Some(Sum(Claims(dets))) else None, rej, ScopeNote, ClauseNote);
  SomesAt(DetRows(r, tol));
  SomesAt(RejRows(r));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  reveal Rows, DetRows, RejRows, TolOk, Declared, Charges, Claims, Accepted;
  var o := TwinCompute(pp);
  assert !TolOk(pp) ==> o.rejected_inputs == [TolRej(Get(pp, "diff_tolerance_minor"))];
  assert o.diff_tolerance_minor == (if TolOk(pp) then Some(NonNegInt(Get(pp, "diff_tolerance_minor")).v) else None);
  assert (var r := Rows(pp); |o.determinations| == Count(DetRows(r, TolValue(pp))));
  assert (var r := Rows(pp); forall i :: 0 <= i < |r| && Accepted(r, i) ==> Count(DetRows(r, TolValue(pp))[..i]) < |o.determinations| && o.determinations[Count(DetRows(r, TolValue(pp))[..i])] == DetOf(r[i], TolValue(pp)));
  assert (var r := Rows(pp); TolOk(pp) ==> |o.rejected_inputs| == Count(RejRows(r)));
  assert (var r := Rows(pp); TolOk(pp) ==> forall i :: 0 <= i < |r| && RejOf(r, i).Some? ==> Count(RejRows(r)[..i]) < |o.rejected_inputs| && o.rejected_inputs[Count(RejRows(r)[..i])] == RejOf(r, i).v);
  assert o.fail_count == |o.determinations|;
  assert o.state == (if |o.determinations| > 0 then "ran" else "did_not_run");
  assert o.reason == (if |o.determinations| > 0 then None else if !TolOk(pp) then Some("diff_tolerance_not_declared") else Some("required_inputs_incomplete"));
  assert o.verdict == (if |o.determinations| == 0 then "INDETERMINATE" else if exists i :: 0 <= i < |o.determinations| && o.determinations[i].verdict == "DIVERGES" then "DIVERGES" else if exists i :: 0 <= i < |o.determinations| && o.determinations[i].verdict == "INDETERMINATE" then "INDETERMINATE" else "MATCHES");
  assert o.total_recomputed_charge_minor == Sum(Charges(o.determinations));
  assert o.total_claimed_charge_minor == (if exists i :: 0 <= i < |o.determinations| && o.determinations[i].claimed_charge_minor.Some? then Some(Sum(Claims(o.determinations))) else None);
  assert o.scope_note == ScopeNote;
  assert o.clause_note == ClauseNote;
}
