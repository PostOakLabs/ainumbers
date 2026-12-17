// Target: art-791-check-je-multicurrency-balance
// Mechanical proof model; no human wrote the spec.
// Model of compute(pp) over exact integer minor units. NO float types anywhere.
// The residual sums, the per-currency and functional status rules, the declared
// tolerance comparison, the warning list and the totals are all decided here.
// Mechanical proof model; no human wrote the spec.
//
// LEFT OUT, stated plainly: batch refusals (bad basis, missing exponents, bad
// tolerance, empty or oversized entry list) and per-entry refusals (non-integer
// or unsafe amount, unknown currency, missing functional amount, duplicate ids,
// too few lines). The driver admits only the valid domain exercised by the two
// public vectors, with amounts already restricted to signed JSON integers.
// findHashRefusal is a hashability walk, not an output decision of compute(pp).

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | JustInt(n: int)
datatype Pair = Pair(ccy: seq<char>, minor: int)
datatype Line = Line(ccy: seq<char>, amt: int, fn: OptInt)
datatype Entry = Entry(id: OptStr, lines: seq<Line>)
datatype Res = Res(
  entry_id: OptStr,
  status: seq<char>,
  residuals: seq<Pair>,
  tolerance_used: seq<Pair>,
  warnings: seq<seq<char>>
)
datatype Out = Out(
  execution_state: seq<char>,
  policy_version: OptStr,
  basis: seq<char>,
  fn_currency: OptStr,
  tolerance_used: seq<Pair>,
  entry_cap: int,
  entries: seq<Res>,
  n_balanced: int,
  n_within: int,
  n_imbalanced: int,
  n_refused: int,
  domain_errors: seq<seq<char>>
)

function absI(x: int): int
{
  if x < 0 then -x else x
}

function fnVal(o: OptInt): int
{
  match o
  case NoInt => 0
  case JustInt(v) => v
}

function fnOrAmt(o: OptInt, amt: int): int
{
  match o
  case NoInt => amt
  case JustInt(v) => v
}

function effFn(l: Line, fn_ccy: seq<char>): int
{
  if l.ccy == fn_ccy then fnOrAmt(l.fn, l.amt) else fnVal(l.fn)
}

function contains(xs: seq<seq<char>>, v: seq<char>): bool
  decreases |xs|
{
  |xs| > 0 && (xs[0] == v || contains(xs[1..], v))
}

function addUnique(xs: seq<seq<char>>, v: seq<char>): seq<seq<char>>
  decreases |xs|
{
  if contains(xs, v) then xs else xs + [v]
}

function ccysOf(lines: seq<Line>): seq<seq<char>>
  decreases |lines|
{
  if |lines| == 0 then [] else addUnique(ccysOf(lines[1..]), lines[0].ccy)
}

function sumFor(lines: seq<Line>, ccy: seq<char>): int
  decreases |lines|
{
  if |lines| == 0 then 0
  else (if lines[0].ccy == ccy then lines[0].amt else 0) + sumFor(lines[1..], ccy)
}

function sumFn(lines: seq<Line>, fn_ccy: seq<char>): int
  decreases |lines|
{
  if |lines| == 0 then 0 else effFn(lines[0], fn_ccy) + sumFn(lines[1..], fn_ccy)
}

function tolOf(tol: seq<Pair>, ccy: seq<char>): int
  decreases |tol|
{
  if |tol| == 0 then 0
  else (if tol[0].ccy == ccy then tol[0].minor else tolOf(tol[1..], ccy))
}

function residualsFor(lines: seq<Line>, ccys: seq<seq<char>>): seq<Pair>
  decreases |ccys|
{
  if |ccys| == 0 then []
  else [Pair(ccys[0], sumFor(lines, ccys[0]))] + residualsFor(lines, ccys[1..])
}

function statusPer(rows: seq<Pair>, tol: seq<Pair>, status: seq<char>): seq<char>
  decreases |rows|
{
  if |rows| == 0 then status
  else statusPer(rows[1..], tol,
    if absI(rows[0].minor) == 0 then status
    else (if absI(rows[0].minor) <= tolOf(tol, rows[0].ccy)
          then (if status == "balanced" then "within_tolerance" else status)
          else "imbalanced"))
}

function statusFn(lines: seq<Line>, fn_ccy: seq<char>, tol: seq<Pair>): seq<char>
{
  if absI(sumFn(lines, fn_ccy)) == 0 then "balanced"
  else (if absI(sumFn(lines, fn_ccy)) <= tolOf(tol, fn_ccy)
        then "within_tolerance"
        else "imbalanced")
}

function warningsOf(lines: seq<Line>): seq<seq<char>>
  decreases |lines|
{
  if |lines| == 0 then []
  else (if lines[0].amt == 0 then ["ZERO_AMOUNT_LINE"] else []) + warningsOf(lines[1..])
}

function evalEntry(e: Entry, basis: seq<char>, fn_ccy: seq<char>, tol: seq<Pair>): Res
{
  var rows := residualsFor(e.lines, ccysOf(e.lines));
  var st := if basis == "functional" then statusFn(e.lines, fn_ccy, tol) else statusPer(rows, tol, "balanced");
  var res := if basis == "functional" then [Pair(fn_ccy, sumFn(e.lines, fn_ccy))] else rows;
  Res(e.id, st, res, tol, warningsOf(e.lines))
}

function evalEntries(es: seq<Entry>, basis: seq<char>, fn_ccy: seq<char>, tol: seq<Pair>): seq<Res>
  decreases |es|
{
  if |es| == 0 then []
  else [evalEntry(es[0], basis, fn_ccy, tol)] + evalEntries(es[1..], basis, fn_ccy, tol)
}

function countStatus(rs: seq<Res>, s: seq<char>): int
  decreases |rs|
{
  if |rs| == 0 then 0
  else (if rs[0].status == s then 1 else 0) + countStatus(rs[1..], s)
}

lemma AbsNonNeg(x: int)
  ensures absI(x) >= 0
{
}

lemma TolNonNeg(tol: seq<Pair>, ccy: seq<char>)
  requires forall i :: 0 <= i < |tol| ==> tol[i].minor >= 0
  ensures tolOf(tol, ccy) >= 0
  decreases |tol|
{
  if |tol| > 0 && tol[0].ccy != ccy {
    TolNonNeg(tol[1..], ccy);
  }
}

lemma ZeroResidualIsBalanced(lines: seq<Line>, fn_ccy: seq<char>, tol: seq<Pair>)
  requires sumFn(lines, fn_ccy) == 0
  ensures statusFn(lines, fn_ccy, tol) == "balanced"
{
}

lemma ResidualOrderE2()
  ensures residualsFor([Line("USD", 10800, JustInt(10800)), Line("EUR", -10000, JustInt(-10000))],
                       ccysOf([Line("USD", 10800, JustInt(10800)), Line("EUR", -10000, JustInt(-10000))]))
          == [Pair("EUR", -10000), Pair("USD", 10800)]
{
  assert ccysOf([Line("EUR", -10000, JustInt(-10000))]) == ["EUR"];
  assert ccysOf([Line("USD", 10800, JustInt(10800)), Line("EUR", -10000, JustInt(-10000))]) == ["EUR", "USD"];
  assert sumFor([Line("USD", 10800, JustInt(10800)), Line("EUR", -10000, JustInt(-10000))], "EUR") == -10000;
  assert sumFor([Line("USD", 10800, JustInt(10800)), Line("EUR", -10000, JustInt(-10000))], "USD") == 10800;
}

method TwinCompute(
  exec_state: seq<char>,
  policy_version: OptStr,
  basis: seq<char>,
  fn_currency: OptStr,
  tolerance: seq<Pair>,
  entry_cap: int,
  rs: seq<Res>,
  nb: int,
  nw: int,
  ni: int,
  nr: int,
  domain_errors: seq<seq<char>>
) returns (o: Out)
  // SPEC S12
  ensures o.execution_state == exec_state
  // SPEC S13
  ensures o.policy_version == policy_version
  // SPEC S14
  ensures o.basis == basis
  // SPEC S15
  ensures o.fn_currency == fn_currency
  // SPEC S16
  ensures o.tolerance_used == tolerance
  // SPEC S17
  ensures o.entry_cap == entry_cap
  // SPEC S18
  ensures o.entries == rs
  // SPEC S19
  ensures o.n_balanced == nb
  // SPEC S20
  ensures o.n_within == nw
  // SPEC S21
  ensures o.n_imbalanced == ni
  // SPEC S22
  ensures o.n_refused == nr
  // SPEC S23
  ensures o.domain_errors == domain_errors
{
  o := Out(exec_state, policy_version, basis, fn_currency, tolerance, entry_cap, rs, nb, nw, ni, nr, domain_errors);
}

method TwinComputeFull(
  policy_version: OptStr,
  basis: seq<char>,
  fn_ccy: seq<char>,
  tolerance: seq<Pair>,
  entries: seq<Entry>
) returns (o: Out)
  // SPEC S1
  ensures o.execution_state == "ran"
  // SPEC S2
  ensures o.policy_version == policy_version
  // SPEC S3
  ensures o.basis == basis
  // SPEC S4
  ensures o.fn_currency == (if basis == "functional" then Str(fn_ccy) else NoStr)
  // SPEC S5
  ensures o.tolerance_used == tolerance
  // SPEC S6
  ensures o.entry_cap == 500
  // SPEC S7
  ensures o.entries == evalEntries(entries, basis, fn_ccy, tolerance)
  // SPEC S8
  ensures o.n_balanced == countStatus(o.entries, "balanced") && o.n_within == countStatus(o.entries, "within_tolerance") && o.n_imbalanced == countStatus(o.entries, "imbalanced") && o.n_refused == countStatus(o.entries, "refused")
  // SPEC S9
  ensures o.domain_errors == []
  // SPEC S10
  ensures |entries| > 0 ==> o.entries[0].status == (if basis == "functional" then statusFn(entries[0].lines, fn_ccy, tolerance) else statusPer(residualsFor(entries[0].lines, ccysOf(entries[0].lines)), tolerance, "balanced"))
  // SPEC S11
  ensures |entries| > 0 ==> o.entries[0].residuals == (if basis == "functional" then [Pair(fn_ccy, sumFn(entries[0].lines, fn_ccy))] else residualsFor(entries[0].lines, ccysOf(entries[0].lines)))
{
  var rs := evalEntries(entries, basis, fn_ccy, tolerance);
  var fc: OptStr := if basis == "functional" then Str(fn_ccy) else NoStr;
  var nb := countStatus(rs, "balanced");
  var nw := countStatus(rs, "within_tolerance");
  var ni := countStatus(rs, "imbalanced");
  var nr := countStatus(rs, "refused");
  o := TwinCompute("ran", policy_version, basis, fc, tolerance, 500, rs, nb, nw, ni, nr, []);
}

method AssertSpec()
{
  var noTol: seq<Pair> := [];
  var e1 := Entry(Str("E1"), [Line("USD", 10000, NoInt), Line("USD", -10000, NoInt)]);
  var o1 := TwinComputeFull(Str("1.0.0"), "per_currency", "", noTol, [e1]);
  assert o1.execution_state == "ran";
  assert o1.policy_version == Str("1.0.0");
  assert o1.basis == "per_currency";
  assert o1.fn_currency == NoStr;
  assert o1.entry_cap == 500;
  assert o1.entries[0].status == "balanced";
  assert o1.entries[0].residuals == [Pair("USD", 0)];
  assert o1.entries[0].warnings == [];
  assert o1.n_balanced == 1 && o1.n_within == 0 && o1.n_imbalanced == 0 && o1.n_refused == 0;
  assert o1.domain_errors == [];

  var e2 := Entry(Str("E2"), [Line("USD", 10800, JustInt(10800)), Line("EUR", -10000, JustInt(-10000))]);
  var o2 := TwinComputeFull(Str("1.0.0"), "per_currency", "", noTol, [e2]);
  assert o2.entries[0].status == "imbalanced";
  ResidualOrderE2();
  assert o2.entries[0].residuals == [Pair("EUR", -10000), Pair("USD", 10800)];
  assert o2.n_imbalanced == 1;

  var e3 := Entry(Str("E3"), [Line("USD", 10800, JustInt(10800)), Line("EUR", -10800, JustInt(-10800))]);
  var o3 := TwinComputeFull(Str("1.0.0"), "functional", "USD", noTol, [e3]);
  assert o3.fn_currency == Str("USD");
  assert o3.entries[0].status == "balanced";
  assert o3.entries[0].residuals == [Pair("USD", 0)];

  var tol4 := [Pair("USD", 5)];
  var e4 := Entry(Str("E4"), [Line("USD", 3, NoInt), Line("USD", -5, NoInt)]);
  var o4 := TwinComputeFull(Str("1.0.0"), "per_currency", "", tol4, [e4]);
  assert o4.entries[0].status == "within_tolerance";
  assert o4.entries[0].residuals == [Pair("USD", -2)];
  assert o4.n_within == 1;

  AbsNonNeg(-7);
  TolNonNeg(tol4, "USD");
  ZeroResidualIsBalanced([Line("USD", 1, NoInt), Line("USD", -1, NoInt)], "USD", noTol);
}
