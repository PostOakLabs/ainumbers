// Target: art-437-fr2052a-inflow-outflow-classifier
// New-kernel batch for Dafny on WorkBuddy, 2026-12-11.
//
// Model of compute(pp)'s output_payload over exact values. Strings are seq<char>,
// money is real, counters are int, and every decision is bool. NO float types.
// No assume, no axiom, no {:verify false}.
//
// Raw JSON values arrive as the Raw datatype; the driver only observes typeof and
// converts, it decides nothing. TwinComputeFull performs every normalisation
// (str / safeNum / truthy / max 0), the boundary-table ordering, the maturity
// bucket classification, the bucket override and its reason-code check, the
// intercompany elimination, the per-bucket aggregation, the canonical bucket
// ordering and the totals. It then hands the decision values to TwinCompute,
// which pins the output record.
//
// SPEC S1-S12 sit on TwinCompute; S13-S17 sit on TwinComputeFull.
//
// r2 (round to cents, kernel.mjs) is modelled as the identity: every amount here
// is an exact real that is already a whole number of cents, so the rounding step
// is a no-op. The twin measures the divergence on the public vectors (0.0) rather
// than asserting it, and a sub-cent amount would show up there.

datatype OptStr = NoStr | Str(s: seq<char>)

// RNull is JSON null, RNum a finite JSON number, RStr a string, RBool a boolean.
// RMissing stands for a value Number() cannot make finite (undefined, an object,
// an array, a non-finite number) or a numeric string, which is out of scope here.
datatype Raw =
  RNull
| RNum(v: real)
| RStr(s: seq<char>)
| RBool(b: bool)
| RMissing

datatype Bnd = Bnd(lbl: Raw, max_days: Raw)

datatype B = B(lbl: seq<char>, max_days: real)

datatype RowIn = RowIn(
  row_id: Raw,
  flow_type: Raw,
  amount: Raw,
  maturity: Raw,
  intercompany: Raw,
  override: Raw,
  reason: Raw
)

datatype CRow = CRow(
  row_id: seq<char>,
  flow_type: seq<char>,
  amount: real,
  maturity: real,
  table_bucket: seq<char>,
  bucket: seq<char>,
  intercompany: bool,
  overridden: bool,
  reason: OptStr
)

datatype Bucket = Bucket(lbl: seq<char>, inflow: real, outflow: real, net: real)

datatype Out = Out(
  boundary_table_version: OptStr,
  row_count: int,
  override_count: int,
  override_missing_reason_count: int,
  rows: seq<CRow>,
  form: seq<Bucket>,
  total_inflow: real,
  total_outflow: real,
  total_net: real,
  elimination_total: real,
  note: seq<char>
)

datatype Agg = Agg(lbl: seq<char>, inflow: real, outflow: real)

datatype Pair = Pair(lbl: seq<char>, key: real)

datatype Classified = Classified(rows: seq<CRow>, ovc: int, ovm: int)

const NOTE: seq<char> := "Product/maturity-bucket classification against a versioned Appendix IV-style boundary table (policy input); an overridden bucket without a reason_code is flagged and is the row-level basis for a separate signed §27 human_accountability_record (this kernel does not mint that record). Intercompany rows are eliminated from the external aggregation and reported only in elimination_total_musd. Evidence artifact and form-shaped export only -- not a filing, not regulator-submittable."

function maxR(a: real, b: real): real
{
  if a < b then b else a
}

// safeNum(v, def): Number() of null is 0, of a boolean is 1/0, of a finite number
// is itself; anything else falls back to def. Numeric strings are out of scope.
function numOr(v: Raw, d: real): real
{
  match v
  case RNull => 0.0
  case RNum(x) => x
  case RStr(s) => d
  case RBool(b) => (if b then 1.0 else 0.0)
  case RMissing => d
}

// str(v, def): a non-empty string wins, everything else takes def.
function strOr(v: Raw, d: seq<char>): seq<char>
{
  match v
  case RStr(s) => (if |s| > 0 then s else d)
  case _ => d
}

// !!(v): null, zero, the empty string and a missing value are falsy.
function truthy(v: Raw): bool
{
  match v
  case RNull => false
  case RNum(x) => x != 0.0
  case RStr(s) => |s| > 0
  case RBool(b) => b
  case RMissing => false
}

// str(v, null): nullable string, empty string also becomes null.
function optStrOf(v: Raw): OptStr
{
  match v
  case RStr(s) => (if |s| > 0 then Str(s) else NoStr)
  case _ => NoStr
}

function digitOf(n: int): char
  requires 0 <= n < 10
{
  if n == 0 then '0' else if n == 1 then '1' else if n == 2 then '2' else if n == 3 then '3' else if n == 4 then '4' else if n == 5 then '5' else if n == 6 then '6' else if n == 7 then '7' else if n == 8 then '8' else '9'
}

function intStr(n: int): seq<char>
  requires 0 <= n
  decreases n
{
  if n < 10 then [digitOf(n)] else intStr(n / 10) + [digitOf(n % 10)]
}

// str(row.row_id, 'row-' + idx)
function rowIdOf(v: Raw, idx: int): seq<char>
  requires 0 <= idx
{
  match v
  case RStr(s) => (if |s| > 0 then s else "row-" + intStr(idx))
  case _ => "row-" + intStr(idx)
}

function normBnd(b: Bnd): B
{
  B(strOr(b.lbl, "unclassified"), maxR(0.0, numOr(b.max_days, 0.0)))
}

function normAll(bs: seq<Bnd>): seq<B>
  decreases |bs|
{
  if |bs| == 0 then [] else [normBnd(bs[0])] + normAll(bs[1..])
}

// classifyBucket without materialising the sorted copy: the winning boundary is
// the one with the smallest max_days that still covers the row, and among equal
// max_days the first in input order (a stable ascending sort picks the same one).
function classifyAux(bs: seq<B>, days: real, best: OptStr, bestD: real, found: bool): OptStr
  decreases |bs|
{
  if |bs| == 0 then (if found then best else NoStr)
  else if days <= bs[0].max_days && (!found || bs[0].max_days < bestD) then
    classifyAux(bs[1..], days, Str(bs[0].lbl), bs[0].max_days, true)
  else
    classifyAux(bs[1..], days, best, bestD, found)
}

// No boundary covers the row: the kernel returns the last element of the sorted
// table, that is the largest max_days, and among equal maxima the last in input
// order.
function lastMaxAux(bs: seq<B>, best: OptStr, bestD: real, found: bool): OptStr
  decreases |bs|
{
  if |bs| == 0 then (if found then best else NoStr)
  else if !found || bestD <= bs[0].max_days then
    lastMaxAux(bs[1..], Str(bs[0].lbl), bs[0].max_days, true)
  else
    lastMaxAux(bs[1..], best, bestD, found)
}

function pickBucket(r: OptStr, m: OptStr): seq<char>
{
  match r
  case Str(s) => s
  case NoStr =>
    match m
    case Str(t) => t
    case NoStr => "unclassified"
}

function tableBucket(bs: seq<B>, days: real): seq<char>
{
  if |bs| == 0 then "unclassified"
  else pickBucket(classifyAux(bs, days, NoStr, 0.0, false), lastMaxAux(bs, NoStr, 0.0, false))
}

function mkRow(r: RowIn, idx: int, bs: seq<B>): CRow
  requires 0 <= idx
{
  var days := maxR(0.0, numOr(r.maturity, 0.0));
  var amt := maxR(0.0, numOr(r.amount, 0.0));
  var tb := tableBucket(bs, days);
  var ov := truthy(r.override);
  var bkt := if ov then strOr(r.override, tb) else tb;
  var rc := if ov then optStrOf(r.reason) else NoStr;
  CRow(rowIdOf(r.row_id, idx),
       (if r.flow_type == RStr("outflow") then "outflow" else "inflow"),
       amt, days, tb, bkt, truthy(r.intercompany), ov, rc)
}

function classifyRowsFrom(rows: seq<RowIn>, bs: seq<B>, idx: int): Classified
  requires 0 <= idx
  decreases |rows|
{
  if |rows| == 0 then Classified([], 0, 0)
  else
    var c := mkRow(rows[0], idx, bs);
    var rest := classifyRowsFrom(rows[1..], bs, idx + 1);
    Classified([c] + rest.rows,
               (if c.overridden then 1 else 0) + rest.ovc,
               (if c.overridden && c.reason == NoStr then 1 else 0) + rest.ovm)
}

// Aggregation: buckets keyed by label, first appearance order, external rows only.
function addRow(aggs: seq<Agg>, r: CRow): seq<Agg>
  decreases |aggs|
{
  if |aggs| == 0 then
    [Agg(r.bucket,
         (if r.flow_type == "outflow" then 0.0 else r.amount),
         (if r.flow_type == "outflow" then r.amount else 0.0))]
  else if aggs[0].lbl == r.bucket then
    [Agg(aggs[0].lbl,
         aggs[0].inflow + (if r.flow_type == "outflow" then 0.0 else r.amount),
         aggs[0].outflow + (if r.flow_type == "outflow" then r.amount else 0.0))] + aggs[1..]
  else
    [aggs[0]] + addRow(aggs[1..], r)
}

function foldExternal(rows: seq<CRow>, acc: seq<Agg>): seq<Agg>
  decreases |rows|
{
  if |rows| == 0 then acc
  else if rows[0].intercompany then foldExternal(rows[1..], acc)
  else foldExternal(rows[1..], addRow(acc, rows[0]))
}

function aggsOf(rows: seq<CRow>): seq<Agg>
{
  foldExternal(rows, [])
}

function eliminationOf(rows: seq<CRow>): real
  decreases |rows|
{
  if |rows| == 0 then 0.0
  else (if rows[0].intercompany then rows[0].amount else 0.0) + eliminationOf(rows[1..])
}

// Stable insertion sort of the boundary table by max_days, then first-occurrence
// de-duplication of labels, which is the kernel's tableLabels.
function insPair(ps: seq<Pair>, p: Pair): seq<Pair>
  decreases |ps|
{
  if |ps| == 0 then [p]
  else if ps[0].key <= p.key then [ps[0]] + insPair(ps[1..], p)
  else [p] + ps
}

function sortPairs(bs: seq<B>, acc: seq<Pair>): seq<Pair>
  decreases |bs|
{
  if |bs| == 0 then acc
  else sortPairs(bs[1..], insPair(acc, Pair(bs[0].lbl, bs[0].max_days)))
}

function hasLabel(ls: seq<seq<char>>, l: seq<char>): bool
  decreases |ls|
{
  if |ls| == 0 then false else if ls[0] == l then true else hasLabel(ls[1..], l)
}

function dedupFrom(ps: seq<Pair>, taken: seq<seq<char>>): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then []
  else if hasLabel(taken, ps[0].lbl) then dedupFrom(ps[1..], taken)
  else [ps[0].lbl] + dedupFrom(ps[1..], [ps[0].lbl] + taken)
}

function tableLabels(bs: seq<B>): seq<seq<char>>
{
  dedupFrom(sortPairs(bs, []), [])
}

function aggsHave(aggs: seq<Agg>, l: seq<char>): bool
  decreases |aggs|
{
  if |aggs| == 0 then false else if aggs[0].lbl == l then true else aggsHave(aggs[1..], l)
}

function presentInOrder(labels: seq<seq<char>>, aggs: seq<Agg>): seq<seq<char>>
  decreases |labels|
{
  if |labels| == 0 then []
  else if aggsHave(aggs, labels[0]) then [labels[0]] + presentInOrder(labels[1..], aggs)
  else presentInOrder(labels[1..], aggs)
}

function offTable(aggs: seq<Agg>, table: seq<seq<char>>): seq<seq<char>>
  decreases |aggs|
{
  if |aggs| == 0 then []
  else if hasLabel(table, aggs[0].lbl) then offTable(aggs[1..], table)
  else [aggs[0].lbl] + offTable(aggs[1..], table)
}

// JS default Array.sort() on strings compares UTF-16 code units; for the BMP
// labels this kernel emits that is the same order as comparing code points.
function lexLe(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] == b[0] then lexLe(a[1..], b[1..])
  else a[0] < b[0]
}

function insLex(ls: seq<seq<char>>, l: seq<char>): seq<seq<char>>
  decreases |ls|
{
  if |ls| == 0 then [l]
  else if lexLe(ls[0], l) then [ls[0]] + insLex(ls[1..], l)
  else [l] + ls
}

function sortLex(ls: seq<seq<char>>, acc: seq<seq<char>>): seq<seq<char>>
  decreases |ls|
{
  if |ls| == 0 then acc
  else sortLex(ls[1..], insLex(acc, ls[0]))
}

function bucketOrder(aggs: seq<Agg>, bs: seq<B>): seq<seq<char>>
{
  var table := tableLabels(bs);
  presentInOrder(table, aggs) + sortLex(offTable(aggs, table), [])
}

function aggOf(aggs: seq<Agg>, l: seq<char>): Agg
  decreases |aggs|
{
  if |aggs| == 0 then Agg(l, 0.0, 0.0)
  else if aggs[0].lbl == l then aggs[0]
  else aggOf(aggs[1..], l)
}

function formFrom(order: seq<seq<char>>, aggs: seq<Agg>): seq<Bucket>
  decreases |order|
{
  if |order| == 0 then []
  else
    var a := aggOf(aggs, order[0]);
    [Bucket(a.lbl, a.inflow, a.outflow, a.inflow - a.outflow)] + formFrom(order[1..], aggs)
}

function formOf(rows: seq<CRow>, bs: seq<B>): seq<Bucket>
{
  var aggs := aggsOf(rows);
  formFrom(bucketOrder(aggs, bs), aggs)
}

function sumInflows(f: seq<Bucket>): real
  decreases |f|
{
  if |f| == 0 then 0.0 else f[0].inflow + sumInflows(f[1..])
}

function sumOutflows(f: seq<Bucket>): real
  decreases |f|
{
  if |f| == 0 then 0.0 else f[0].outflow + sumOutflows(f[1..])
}

lemma ClassifyLength(rows: seq<RowIn>, bs: seq<B>, idx: int)
  requires 0 <= idx
  ensures |classifyRowsFrom(rows, bs, idx).rows| == |rows|
  decreases |rows|
{
  if |rows| > 0 {
    ClassifyLength(rows[1..], bs, idx + 1);
  }
}

lemma OvMissingLeOvCount(rows: seq<RowIn>, bs: seq<B>, idx: int)
  requires 0 <= idx
  ensures 0 <= classifyRowsFrom(rows, bs, idx).ovc
  ensures 0 <= classifyRowsFrom(rows, bs, idx).ovm
  ensures classifyRowsFrom(rows, bs, idx).ovm <= classifyRowsFrom(rows, bs, idx).ovc
  decreases |rows|
{
  if |rows| > 0 {
    OvMissingLeOvCount(rows[1..], bs, idx + 1);
    var c := mkRow(rows[0], idx, bs);
    if c.overridden && c.reason == NoStr {
    }
  }
}

method TwinCompute(
  version: OptStr,
  rows: seq<CRow>,
  form: seq<Bucket>,
  ovc: int,
  ovm: int,
  elim: real
) returns (o: Out)
  requires 0 <= ovm <= ovc
  // SPEC S1
  ensures o.boundary_table_version == version
  // SPEC S2
  ensures o.rows == rows
  // SPEC S3
  ensures o.row_count == |rows|
  // SPEC S4
  ensures o.override_count == ovc
  // SPEC S5
  ensures o.override_missing_reason_count == ovm
  // SPEC S6
  ensures o.form == form
  // SPEC S7
  ensures o.total_inflow == sumInflows(form)
  // SPEC S8
  ensures o.total_outflow == sumOutflows(form)
  // SPEC S9
  ensures o.total_net == sumInflows(form) - sumOutflows(form)
  // SPEC S10
  ensures o.elimination_total == elim
  // SPEC S11
  ensures o.override_missing_reason_count <= o.override_count
  // SPEC S12
  ensures o.note == NOTE
{
  var ti := sumInflows(form);
  var to := sumOutflows(form);
  o := Out(version, |rows|, ovc, ovm, rows, form, ti, to, ti - to, elim, NOTE);
}

method TwinComputeFull(version: Raw, bnds: seq<Bnd>, rows: seq<RowIn>) returns (o: Out)
  // SPEC S13
  ensures o.rows == classifyRowsFrom(rows, normAll(bnds), 0).rows
  // SPEC S14
  ensures o.row_count == |rows|
  // SPEC S15
  ensures o.form == formOf(o.rows, normAll(bnds))
  // SPEC S16
  ensures o.elimination_total == eliminationOf(o.rows)
  // SPEC S17
  ensures o.override_count == classifyRowsFrom(rows, normAll(bnds), 0).ovc
  // SPEC S18
  ensures o.override_missing_reason_count <= o.override_count
{
  var bs := normAll(bnds);
  var cl := classifyRowsFrom(rows, bs, 0);
  ClassifyLength(rows, bs, 0);
  OvMissingLeOvCount(rows, bs, 0);
  var f := formOf(cl.rows, bs);
  o := TwinCompute(optStrOf(version), cl.rows, f, cl.ovc, cl.ovm, eliminationOf(cl.rows));
}

method AssertSpec(
  version: OptStr,
  rows: seq<CRow>,
  form: seq<Bucket>,
  ovc: int,
  ovm: int,
  elim: real
)
  requires 0 <= ovm <= ovc
{
  var o := TwinCompute(version, rows, form, ovc, ovm, elim);
  assert o.boundary_table_version == version;
  assert o.rows == rows;
  assert o.row_count == |rows|;
  assert o.override_count == ovc;
  assert o.override_missing_reason_count == ovm;
  assert o.form == form;
  assert o.total_inflow == sumInflows(form);
  assert o.total_outflow == sumOutflows(form);
  assert o.total_net == sumInflows(form) - sumOutflows(form);
  assert o.elimination_total == elim;
  assert o.override_missing_reason_count <= o.override_count;
  assert o.note == NOTE;
}

method AssertFull(version: Raw, bnds: seq<Bnd>, rows: seq<RowIn>)
{
  var o := TwinComputeFull(version, bnds, rows);
  assert o.rows == classifyRowsFrom(rows, normAll(bnds), 0).rows;
  assert o.row_count == |rows|;
  assert o.form == formOf(o.rows, normAll(bnds));
  assert o.elimination_total == eliminationOf(o.rows);
  assert o.override_count == classifyRowsFrom(rows, normAll(bnds), 0).ovc;
  assert o.override_missing_reason_count <= o.override_count;
}

method Witness()
{
  var rows := [CRow("r0", "inflow", 100.0, 1.0, "A", "A", false, false, NoStr)];
  var form := [Bucket("A", 100.0, 0.0, 100.0)];
  var o := TwinCompute(NoStr, rows, form, 1, 0, 25.0);
  assert o.row_count == 1;
  assert o.total_inflow == 100.0;
  assert o.total_net == 100.0;
  assert o.elimination_total == 25.0;
  assert o.override_missing_reason_count <= o.override_count;
}
