// Dafny model of compute() for art-537-qfc-recordkeeping-file-validator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// Money and counts are exact integers. The kernel adds amounts in doubles, so each running total is
// rounded to the nearest double (ties to even) after each addition, as the kernel's reduce does.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MNat = NoNat | ANat(n: nat)
datatype Err = Err(rowRef: seq<int>, pid: MText, field: seq<int>, reason: seq<int>)
datatype MErr = NoErr | AnErr(e: Err)
datatype Conf = Conf(cp: seq<int>, notional: nat, collateral: nat)
datatype Mis = Mis(field: seq<int>, fileValue: nat, control: MNat, reason: seq<int>)
datatype Out = Out(asOf: MText, inst: seq<int>, positions: nat, counterparties: nat, notional: nat, collateral: nat,
  errors: seq<Err>, conforming: nat, supplied: nat, ctSupplied: bool, ct: Opt, mismatches: seq<Mis>, totalsMismatch: bool,
  gate: MText, state: seq<int>, reason: MText, codeNote: seq<int>, saltNote: seq<int>, rationale: seq<seq<int>>,
  boundary: seq<int>, note: seq<int>, beyond: bool)

const NO_RULE_TABLE: seq<int> := U("QFC type and currency code on each file row are opaque strings. Nothing in this computation branches on the text of either, and no table of part 371 QFC contract-type codes or currency codes is held here.")
const SALTING_NOTE: seq<int> := U("Position identifier and counterparty identifier are enumerable low-entropy identifiers within the meaning of SPEC.md section 25.1. Both arrive at this kernel already salted (sha256-salted@1); the kernel uses each only to detect a repeated position or count distinct counterparties, and no raw identifier or salt ever enters this computation.")
const BOUNDARY: seq<int> := U("This validates the shape of a supplied 12 CFR part 371 qualified-financial-contract recordkeeping file against the appendix's published record layout and ties the file's declared totals to a supplied control-total summary. It is not a filing, it does not produce the part 371 appendix submission format, it carries no claim that the FDIC or the institution's primary regulator would accept the file, and it offers no advice on whether a particular contract is a covered QFC. That determination is made under 12 CFR part 371 by the institution and its counsel, never here.")
const NOTE: seq<int> := U("Deterministic 12 CFR part 371 recordkeeping-file shape validator and totals reconciler. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It validates the file's own declared rows against the part 371 appendix record layout and ties the file's totals to a supplied control-total summary, reporting a shape defect and a totals mismatch as two separate, never-merged findings. It holds no QFC-type or currency-code rule table and is not a filing.")
const NO_CT_REASON: seq<int> := U("no_control_totals_supplied: the file's totals cannot be reconciled without a tied control-total summary.")
const TIE_TEXT: seq<int> := U("The file's totals tie out exactly against the supplied control-total summary across every tied field.")
const R_MISSING: seq<int> := U("The supplied control-total summary is missing or carries a malformed value for this field, so the tie-out cannot be confirmed. An unconfirmable tie-out is reported as a mismatch, never as a pass.")
const R_DIFF: seq<int> := U("The file's declared total for this field does not equal the tied control-total summary.")
const FOUR: seq<seq<int>> := [U("position_count"), U("distinct_counterparty_count"), U("notional_minor_units"), U("collateral_minor_units")]
const TWO53: nat := 9007199254740992
const E21: nat := 1000000000000000000000

// ---- Model ----

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0A || c == 0x0B || c == 0x0C || c == 0x0D || c == 0x20 || c == 0xA0 || c == 0x1680 || (0x2000 <= c <= 0x200A)
  || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

function Get(ms: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ms| { if |ms| == 0 then None else if ms[0].0 == k then Some(ms[0].1) else Get(ms[1..], k) }
function Members(v: Opt): seq<(seq<int>, J)> { if v.Some? && v.v.JObj? then v.v.o else [] }
function RowMs(r: J): seq<(seq<int>, J)> { if r.JObj? then r.o else [] }
function RowsOf(pp: Opt): seq<J> { var v := Get(Members(pp), U("file_records")); if v.Some? && v.v.JArr? then v.v.a else [] }
function Text(v: Opt): MText { if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then AText(Trim(v.v.s)) else NoText }
function SafeNat(v: Opt): MNat { if v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && 0.0 <= v.v.r <= 9007199254740991.0 then ANat(v.v.r.Floor) else NoNat }

predicate IsDigit(c: int) { 48 <= c <= 57 }
function DateOf(v: Opt): MText {
  if v.Some? && v.v.JStr? && |v.v.s| >= 10 && IsDigit(v.v.s[0]) && IsDigit(v.v.s[1]) && IsDigit(v.v.s[2]) && IsDigit(v.v.s[3]) && v.v.s[4] == 45
    && IsDigit(v.v.s[5]) && IsDigit(v.v.s[6]) && v.v.s[7] == 45 && IsDigit(v.v.s[8]) && IsDigit(v.v.s[9]) then AText(v.v.s[..10]) else NoText
}

function Dec(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Dec(n / 10) + [48 + n % 10] }
function Plural(n: nat): seq<int> { if n == 1 then [] else U("s") }

function FirstBad(ms: seq<(seq<int>, J)>): MText {
  if Text(Get(ms, U("position_id"))).NoText? then AText(U("position_id"))
  else if Text(Get(ms, U("counterparty_id"))).NoText? then AText(U("counterparty_id"))
  else if Text(Get(ms, U("qfc_type"))).NoText? then AText(U("qfc_type"))
  else if Text(Get(ms, U("currency_code"))).NoText? then AText(U("currency_code"))
  else if SafeNat(Get(ms, U("notional_minor_units"))).NoNat? then AText(U("notional_minor_units"))
  else if SafeNat(Get(ms, U("collateral_minor_units"))).NoNat? then AText(U("collateral_minor_units"))
  else NoText
}
function RowRef(ms: seq<(seq<int>, J)>, i: nat): seq<int> { var t := Text(Get(ms, U("row_ref"))); if t.AText? then t.t else U("ROW-") + Dec(i + 1) }
function Pid(ms: seq<(seq<int>, J)>): MText { Text(Get(ms, U("position_id"))) }

// The first earlier row, from j on, that conforms in shape and carries the same position identifier as row i.
predicate Same(rows: seq<J>, j: nat, i: nat) requires j < |rows| && i < |rows| { FirstBad(RowMs(rows[j])).NoText? && Pid(RowMs(rows[j])) == Pid(RowMs(rows[i])) }
function FirstSame(rows: seq<J>, i: nat, j: nat): MNat requires i < |rows| decreases i - j {
  if j >= i then NoNat else if Same(rows, j, i) then ANat(j) else FirstSame(rows, i, j + 1)
}

function MissingReason(f: seq<int>): seq<int> { U("The row is missing or carries a malformed value for ") + f + U(". The part 371 appendix record layout requires this field on every row, and a malformed value is reported rather than coerced or dropped.") }
function DupReason(p: seq<int>, r: seq<int>): seq<int> { U("The position identifier ") + p + U(" already appears on a conforming row (") + r + U("). The part 371 appendix reports one row per position; a repeated position identifier is a file-shape defect, never merged silently into one total.") }

function RowErr(rows: seq<J>, i: nat): MErr requires i < |rows| {
  var ms := RowMs(rows[i]);
  var fb := FirstBad(ms);
  if fb.AText? then AnErr(Err(RowRef(ms, i), Pid(ms), fb.t, MissingReason(fb.t)))
  else var f := FirstSame(rows, i, 0);
    if f.ANat? && f.n < |rows| then AnErr(Err(RowRef(ms, i), Pid(ms), U("position_id"), DupReason(Pid(ms).t, RowRef(RowMs(rows[f.n]), f.n)))) else NoErr
}
function ConfOf(ms: seq<(seq<int>, J)>): Conf {
  var c := Text(Get(ms, U("counterparty_id"))); var n := SafeNat(Get(ms, U("notional_minor_units"))); var l := SafeNat(Get(ms, U("collateral_minor_units")));
  Conf(if c.AText? then c.t else [], if n.ANat? then n.n else 0, if l.ANat? then l.n else 0)
}

function Walk(rows: seq<J>, n: nat): (seq<Err>, seq<Conf>) requires n <= |rows| decreases n {
  if n == 0 then ([], []) else
  var w := Walk(rows, n - 1);
  var r := RowErr(rows, n - 1);
  if r.AnErr? then (w.0 + [r.e], w.1) else (w.0, w.1 + [ConfOf(RowMs(rows[n - 1]))])
}

function Distinct(s: seq<seq<int>>): seq<seq<int>> decreases |s| {
  if |s| == 0 then [] else var d := Distinct(s[..|s| - 1]); if s[|s| - 1] in d then d else d + [s[|s| - 1]]
}

// The spacing of doubles at n: the smallest power of two u from the given one with n < u * 2^53.
function Ulp(n: nat, u: nat): nat requires u >= 1 ensures Ulp(n, u) >= u decreases n + 1 - u { if n < u * TWO53 then u else Ulp(n, 2 * u) }
// The double nearest to a non-negative integer, ties to even.
function RoundD(n: nat): nat {
  if n < TWO53 then n else
  var u := Ulp(n, 1); var q := n / u; var r := n % u;
  if 2 * r > u || (2 * r == u && q % 2 == 1) then (q + 1) * u else q * u
}
function DFold(s: seq<nat>): nat decreases |s| { if |s| == 0 then 0 else RoundD(DFold(s[..|s| - 1]) + s[|s| - 1]) }

function Cps(c: seq<Conf>): seq<seq<int>> { seq(|c|, k requires 0 <= k < |c| => c[k].cp) }
function Notionals(c: seq<Conf>): seq<nat> { seq(|c|, k requires 0 <= k < |c| => c[k].notional) }
function Collaterals(c: seq<Conf>): seq<nat> { seq(|c|, k requires 0 <= k < |c| => c[k].collateral) }

function MisOne(ct: seq<(seq<int>, J)>, k: nat, fv: nat): seq<Mis> requires k < 4 {
  var cv := SafeNat(Get(ct, FOUR[k]));
  if cv.NoNat? then [Mis(FOUR[k], fv, NoNat, R_MISSING)] else if cv.n != fv then [Mis(FOUR[k], fv, cv, R_DIFF)] else []
}

function Join(p: seq<seq<int>>): seq<int> decreases |p| { if |p| == 0 then [] else if |p| == 1 then p[0] else p[0] + U(", ") + Join(p[1..]) }
function ErrParts(e: seq<Err>): seq<seq<int>> decreases |e| { if |e| == 0 then [] else [e[0].rowRef + U(" (") + e[0].field + U(")")] + ErrParts(e[1..]) }
function CtlText(c: MNat): seq<int> { if c.ANat? then Dec(c.n) else U("null") }
function Pow10(n: nat): nat ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
// JavaScript's text for an integer double below 10^21: below 2^53 every digit; above, the fewest leading digits
// (padded with zeros) whose value rounds back to the same double, the closer one when two do, the even one on a tie.
function Shortest(d: nat, k: nat): seq<int> decreases |Dec(d)| - k {
  var len := |Dec(d)|;
  if k >= len then Dec(d) else
  var p := Pow10(len - k); DivNat(d, p); var lo: nat := d / p * p; var hi := lo + p;
  var okLo := RoundD(lo) == d; var okHi := RoundD(hi) == d;
  if okLo && okHi then (if d - lo < hi - d || (d - lo == hi - d && (lo / p) % 2 == 0) then Dec(lo) else Dec(hi))
  else if okLo then Dec(lo) else if okHi then Dec(hi) else Shortest(d, k + 1)
}
lemma DivNat(d: nat, p: nat) requires p >= 1 ensures 0 <= d / p * p <= d { var q := d / p; var r := d % p; assert d == q * p + r; if q < 0 { assert q * p <= -p; } }
function NumText(d: nat): seq<int> { if d < TWO53 then Dec(d) else Shortest(d, 1) }
function MisParts(m: seq<Mis>): seq<seq<int>> decreases |m| { if |m| == 0 then [] else [m[0].field + U(" (file ") + NumText(m[0].fileValue) + U(", control ") + CtlText(m[0].control) + U(")")] + MisParts(m[1..]) }

function Line0(inst: seq<int>, asOf: MText, n: nat): seq<int> {
  U("Part 371 recordkeeping file validation for institution reference ") + inst + (if asOf.NoText? then U(" with no as-of date supplied") else U(" as of ") + asOf.t)
  + U(", over ") + Dec(n) + U(" supplied file row") + Plural(n) + U(".")
}
function Line1(errs: seq<Err>, nconf: nat): seq<int> {
  if |errs| == 0 then U("Every supplied row conforms to the part 371 appendix record layout: ") + Dec(nconf) + U(" row") + Plural(nconf) + U(" carried every required field and no position identifier repeated.")
  else Dec(|errs|) + U(" row") + Plural(|errs|) + U(" did not conform and ") + (if |errs| == 1 then U("is") else U("are")) + U(" excluded from the file totals, each with the defect named: ") + Join(ErrParts(errs)) + U(".")
}
function Line2(sup: bool, mis: seq<Mis>): seq<int> {
  if !sup then NO_CT_REASON else if |mis| == 0 then TIE_TEXT
  else Dec(|mis|) + U(" tied field") + Plural(|mis|) + U(" did not reconcile against the supplied control-total summary, reported individually rather than netted: ") + Join(MisParts(mis)) + U(".")
}
predicate Beyond(m: seq<Mis>) { exists i :: 0 <= i < |m| && m[i].fileValue >= E21 }

opaque function Compute(pp: Opt): Out {
  var ms := Members(pp);
  var asOf := DateOf(Get(ms, U("as_of_date")));
  var it := Text(Get(ms, U("institution_ref")));
  var inst := if it.AText? then it.t else U("UNSTATED");
  var rows := RowsOf(pp);
  var w := Walk(rows, |rows|);
  var errs := w.0;
  var confs := w.1;
  var positions := |confs|;
  var cps := |Distinct(Cps(confs))|;
  var notional := DFold(Notionals(confs));
  var collateral := DFold(Collaterals(confs));
  var ctv := Get(ms, U("control_totals"));
  var sup := ctv.Some? && ctv.v.JObj?;
  var mis := if sup then MisOne(ctv.v.o, 0, positions) + MisOne(ctv.v.o, 1, cps) + MisOne(ctv.v.o, 2, notional) + MisOne(ctv.v.o, 3, collateral) else [];
  var gate := if !sup then NoText else if |errs| > 0 then AText(U("review_required")) else if |mis| > 0 then AText(U("escalate")) else AText(U("auto_pass"));
  Out(asOf, inst, positions, cps, notional, collateral, errs, positions, |rows|, sup, if sup then ctv else None, mis, |mis| > 0,
    gate, if sup then U("ran") else U("did_not_run"), if sup then NoText else AText(NO_CT_REASON), NO_RULE_TABLE, SALTING_NOTE,
    [Line0(inst, asOf, |rows|), Line1(errs, positions), Line2(sup, mis), NO_RULE_TABLE, SALTING_NOTE, BOUNDARY], BOUNDARY, NOTE, Beyond(mis))
}

// ---- Specification helpers (opaque; revealed only in the lemmas) ----

const SWS: set<int> := {9, 10, 11, 12, 13, 32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279}
const SSIX: seq<seq<int>> := [U("position_id"), U("counterparty_id"), U("qfc_type"), U("currency_code"), U("notional_minor_units"), U("collateral_minor_units")]
const SFOUR: seq<seq<int>> := [U("position_count"), U("distinct_counterparty_count"), U("notional_minor_units"), U("collateral_minor_units")]

ghost opaque function SFind(ms: seq<(seq<int>, J)>, k: seq<int>, i: nat): Opt decreases |ms| - i { if i >= |ms| then None else if ms[i].0 == k then Some(ms[i].1) else SFind(ms, k, i + 1) }
ghost opaque function SMem(v: Opt, k: seq<int>): Opt { if v.Some? && v.v.JObj? then SFind(v.v.o, k, 0) else None }
ghost opaque function SLead(s: seq<int>, i: nat): nat decreases |s| - i { if i < |s| && s[i] in SWS then SLead(s, i + 1) else i }
ghost opaque function SEnd(s: seq<int>, a: nat, j: nat): nat decreases j { if a < j <= |s| && s[j - 1] in SWS then SEnd(s, a, j - 1) else j }
ghost opaque function STrim(s: seq<int>): seq<int> { var a := SLead(s, 0); var b := SEnd(s, a, |s|); if a <= b <= |s| then s[a..b] else [] }
ghost opaque function SStr(v: Opt): seq<int> { if v.Some? && v.v.JStr? then STrim(v.v.s) else [] }
ghost opaque function SNat(v: Opt): MNat { if v.Some? && v.v.JNum? && v.v.r >= 0.0 && v.v.r < 9007199254740992.0 && v.v.r.Floor as real == v.v.r then ANat(v.v.r.Floor) else NoNat }
ghost opaque function SRows(pp: Opt): seq<J> { var v := SMem(pp, U("file_records")); if v.Some? && v.v.JArr? then v.v.a else [] }
ghost opaque function SField(pp: Opt, i: nat, f: seq<int>): Opt { if i < |SRows(pp)| then SMem(Some(SRows(pp)[i]), f) else None }
ghost opaque function SBadFrom(pp: Opt, i: nat, k: nat): seq<int> decreases 6 - k {
  if k >= 6 then [] else if (if k < 4 then SStr(SField(pp, i, SSIX[k])) == [] else SNat(SField(pp, i, SSIX[k])).NoNat?) then SSIX[k] else SBadFrom(pp, i, k + 1)
}
// The first required field, in the layout's order, that row i lacks or carries malformed; empty when it has them all.
ghost opaque function SBad(pp: Opt, i: nat): seq<int> { SBadFrom(pp, i, 0) }
ghost opaque function SPidT(pp: Opt, i: nat): seq<int> { SStr(SField(pp, i, U("position_id"))) }
ghost opaque function SPid(pp: Opt, i: nat): MText { if SPidT(pp, i) != [] then AText(SPidT(pp, i)) else NoText }
// Row i conforms: it has every field, and no earlier row with every field carries its position identifier.
ghost opaque predicate SConf(pp: Opt, i: nat) { SBad(pp, i) == [] && forall j :: 0 <= j < i && SBad(pp, j) == [] ==> SPidT(pp, j) != SPidT(pp, i) }
ghost opaque function SErrUpTo(pp: Opt, n: nat): seq<nat> decreases n { if n == 0 then [] else SErrUpTo(pp, n - 1) + (if SConf(pp, n - 1) then [] else [n - 1]) }
ghost opaque function SConfUpTo(pp: Opt, n: nat): seq<nat> decreases n { if n == 0 then [] else SConfUpTo(pp, n - 1) + (if SConf(pp, n - 1) then [n - 1] else []) }
ghost opaque function SErrIdx(pp: Opt): seq<nat> { SErrUpTo(pp, |SRows(pp)|) }
ghost opaque function SConfIdx(pp: Opt): seq<nat> { SConfUpTo(pp, |SRows(pp)|) }
ghost opaque function SDecAcc(n: nat, acc: seq<int>): seq<int> decreases n { if n < 10 then [48 + n] + acc else SDecAcc(n / 10, [48 + n % 10] + acc) }
ghost opaque function SDec(n: nat): seq<int> { SDecAcc(n, []) }
ghost opaque function SRowRef(pp: Opt, i: nat): seq<int> { var t := SStr(SField(pp, i, U("row_ref"))); if t != [] then t else U("ROW-") + SDec(i + 1) }
ghost opaque function SVal(pp: Opt, i: nat, f: seq<int>): nat { var v := SNat(SField(pp, i, f)); if v.ANat? then v.n else 0 }
ghost opaque function SVals(pp: Opt, f: seq<int>): seq<nat> { var c := SConfIdx(pp); seq(|c|, k requires 0 <= k < |c| => SVal(pp, c[k], f)) }
ghost opaque function SCps(pp: Opt): seq<seq<int>> { var c := SConfIdx(pp); seq(|c|, k requires 0 <= k < |c| => SStr(SField(pp, c[k], U("counterparty_id")))) }
ghost opaque function SSum(s: seq<nat>): nat decreases |s| { if |s| == 0 then 0 else s[0] + SSum(s[1..]) }
ghost opaque function SExp(n: nat): nat decreases n { if n < TWO53 then 0 else 1 + SExp(n / 2) }
ghost opaque function SPow2(e: nat): nat ensures SPow2(e) >= 1 decreases e { if e == 0 then 1 else 2 * SPow2(e - 1) }
// The double nearest n: below 2^53 n itself; above, the nearer multiple of the spacing, the even multiple on a tie.
ghost opaque function SNear(n: nat): nat {
  if n < TWO53 then n else var u := SPow2(SExp(n)); var r := n % u; var lo := n - r;
  if r * 2 < u || (r * 2 == u && (lo / u) % 2 == 0) then lo else lo + u
}
// Adding left to right, each running total held as a double.
ghost opaque function SFoldD(s: seq<nat>): nat decreases |s| { if |s| == 0 then 0 else SNear(SFoldD(s[..|s| - 1]) + s[|s| - 1]) }
ghost opaque function SJoin(p: seq<seq<int>>): seq<int> decreases |p| { if |p| == 0 then [] else if |p| == 1 then p[0] else SJoin(p[..|p| - 1]) + U(", ") + p[|p| - 1] }
ghost opaque function SFieldIdx(f: seq<int>): nat {
  if f == U("position_count") then 0 else if f == U("distinct_counterparty_count") then 1 else if f == U("notional_minor_units") then 2 else if f == U("collateral_minor_units") then 3 else 4
}
ghost opaque function SFileVal(o: Out, k: nat): nat { if k == 0 then o.positions else if k == 1 then o.counterparties else if k == 2 then o.notional else o.collateral }
ghost opaque function SCtl(pp: Opt, k: nat): MNat { if k < 4 then SNat(SMem(SMem(pp, U("control_totals")), SFOUR[k])) else NoNat }
ghost opaque function SDate(pp: Opt): MText {
  var v := SMem(pp, U("as_of_date"));
  if v.Some? && v.v.JStr? && |v.v.s| >= 10 && (forall i :: i in [0, 1, 2, 3, 5, 6, 8, 9] ==> 48 <= v.v.s[i] <= 57) && v.v.s[4] == 45 && v.v.s[7] == 45 then AText(v.v.s[..10]) else NoText
}
ghost opaque function SErrParts(e: seq<Err>): seq<seq<int>> { seq(|e|, k requires 0 <= k < |e| => e[k].rowRef + U(" (") + e[k].field + U(")")) }
ghost opaque function SMisParts(m: seq<Mis>): seq<seq<int>> { seq(|m|, k requires 0 <= k < |m| => m[k].field + U(" (file ") + NumText(m[k].fileValue) + U(", control ") + (if m[k].control.ANat? then SDec(m[k].control.n) else U("null")) + U(")")) }

// ---- Lemmas: the model's helpers agree with the specification's ----

lemma FindGet(ms: seq<(seq<int>, J)>, k: seq<int>, i: nat)
  requires i <= |ms|
  ensures SFind(ms, k, i) == Get(ms[i..], k)
  decreases |ms| - i
{
  reveal SFind();
  if i < |ms| { FindGet(ms, k, i + 1); assert ms[i..][1..] == ms[i + 1..]; }
}

lemma MemSame(v: Opt, k: seq<int>)
  ensures SMem(v, k) == Get(Members(v), k)
{
  reveal SMem();
  if v.Some? && v.v.JObj? { FindGet(v.v.o, k, 0); assert v.v.o[0..] == v.v.o; }
}

lemma WsSame(c: int) ensures IsWs(c) <==> c in SWS { }

lemma LeadSame(s: seq<int>, i: nat)
  requires i <= |s|
  ensures i <= SLead(s, i) <= |s| && TrimL(s[i..]) == s[SLead(s, i)..]
  decreases |s| - i
{
  reveal SLead();
  if i < |s| { WsSame(s[i]); }
  if i < |s| && IsWs(s[i]) { assert s[i..][1..] == s[i + 1..]; LeadSame(s, i + 1); }
}

lemma EndSame(s: seq<int>, a: nat, j: nat)
  requires a <= j <= |s|
  ensures a <= SEnd(s, a, j) <= j && TrimR(s[a..j]) == s[a..SEnd(s, a, j)]
  decreases j
{
  reveal SEnd();
  if a < j { WsSame(s[j - 1]); }
  if a < j && IsWs(s[j - 1]) { assert s[a..j][..j - a - 1] == s[a..j - 1]; EndSame(s, a, j - 1); }
}

lemma TrimSame(s: seq<int>)
  ensures STrim(s) == Trim(s)
{
  reveal STrim();
  LeadSame(s, 0); assert s[0..] == s;
  var a := SLead(s, 0);
  EndSame(s, a, |s|); assert s[a..] == s[a..|s|];
}

lemma StrSame(v: Opt)
  ensures SStr(v) == (if Text(v).AText? then Text(v).t else [])
{
  reveal SStr();
  if v.Some? && v.v.JStr? { TrimSame(v.v.s); }
}

lemma NatSame(v: Opt) ensures SNat(v) == SafeNat(v) { reveal SNat(); }

lemma RowsSame(pp: Opt) ensures SRows(pp) == RowsOf(pp) { reveal SRows(); MemSame(pp, U("file_records")); }

lemma FieldSame(pp: Opt, i: nat, f: seq<int>)
  requires i < |RowsOf(pp)|
  ensures SField(pp, i, f) == Get(RowMs(RowsOf(pp)[i]), f)
{
  reveal SField(); RowsSame(pp); MemSame(Some(RowsOf(pp)[i]), f);
}

lemma BadSame(pp: Opt, i: nat)
  requires i < |RowsOf(pp)|
  ensures var fb := FirstBad(RowMs(RowsOf(pp)[i])); SBad(pp, i) == (if fb.AText? then fb.t else [])
{
  reveal SBad(), SBadFrom();
  var ms := RowMs(RowsOf(pp)[i]);
  forall k | 0 <= k < 6 ensures SField(pp, i, SSIX[k]) == Get(ms, SSIX[k]) && SStr(SField(pp, i, SSIX[k])) == (if Text(Get(ms, SSIX[k])).AText? then Text(Get(ms, SSIX[k])).t else []) && SNat(SField(pp, i, SSIX[k])) == SafeNat(Get(ms, SSIX[k])) {
    FieldSame(pp, i, SSIX[k]); StrSame(Get(ms, SSIX[k])); NatSame(Get(ms, SSIX[k]));
  }
  assert SBadFrom(pp, i, 6) == [];
  assert SBadFrom(pp, i, 5) == (if SNat(SField(pp, i, SSIX[5])).NoNat? then SSIX[5] else []);
  assert SBadFrom(pp, i, 4) == (if SNat(SField(pp, i, SSIX[4])).NoNat? then SSIX[4] else SBadFrom(pp, i, 5));
  assert SBadFrom(pp, i, 3) == (if SStr(SField(pp, i, SSIX[3])) == [] then SSIX[3] else SBadFrom(pp, i, 4));
  assert SBadFrom(pp, i, 2) == (if SStr(SField(pp, i, SSIX[2])) == [] then SSIX[2] else SBadFrom(pp, i, 3));
  assert SBadFrom(pp, i, 1) == (if SStr(SField(pp, i, SSIX[1])) == [] then SSIX[1] else SBadFrom(pp, i, 2));
  assert SBadFrom(pp, i, 0) == (if SStr(SField(pp, i, SSIX[0])) == [] then SSIX[0] else SBadFrom(pp, i, 1));
  forall k | 0 <= k < 4 ensures Text(Get(ms, SSIX[k])).AText? ==> Text(Get(ms, SSIX[k])).t != [] { }
}

lemma PidSame(pp: Opt, i: nat)
  requires i < |RowsOf(pp)|
  ensures var p := Pid(RowMs(RowsOf(pp)[i])); SPid(pp, i) == p && SPidT(pp, i) == (if p.AText? then p.t else [])
{
  reveal SPid(), SPidT();
  FieldSame(pp, i, U("position_id")); StrSame(Get(RowMs(RowsOf(pp)[i]), U("position_id")));
}

lemma DecAcc(n: nat, acc: seq<int>)
  ensures SDecAcc(n, acc) == Dec(n) + acc
  decreases n
{
  reveal SDecAcc();
  if n >= 10 { DecAcc(n / 10, [48 + n % 10] + acc); assert Dec(n / 10) + ([48 + n % 10] + acc) == (Dec(n / 10) + [48 + n % 10]) + acc; }
}

lemma DecSame(n: nat) ensures SDec(n) == Dec(n) { reveal SDec(); DecAcc(n, []); assert Dec(n) + [] == Dec(n); }

lemma RowRefSame(pp: Opt, i: nat)
  requires i < |RowsOf(pp)|
  ensures SRowRef(pp, i) == RowRef(RowMs(RowsOf(pp)[i]), i)
{
  reveal SRowRef();
  FieldSame(pp, i, U("row_ref")); StrSame(Get(RowMs(RowsOf(pp)[i]), U("row_ref"))); DecSame(i + 1);
}

lemma FirstSameFacts(rows: seq<J>, i: nat, j: nat)
  requires i < |rows| && j <= i
  ensures var f := FirstSame(rows, i, j); f.ANat? ==> j <= f.n < i && Same(rows, f.n, i) && forall m :: j <= m < f.n ==> !Same(rows, m, i)
  ensures FirstSame(rows, i, j).NoNat? ==> forall m :: j <= m < i ==> !Same(rows, m, i)
  decreases i - j
{
  if j < i && !Same(rows, j, i) { FirstSameFacts(rows, i, j + 1); }
}

// Same(j, i) for a row i with every field is exactly: row j has every field and the same position identifier.
lemma SameSpec(pp: Opt, j: nat, i: nat)
  requires j < |RowsOf(pp)| && i < |RowsOf(pp)| && SBad(pp, i) == []
  ensures Same(RowsOf(pp), j, i) <==> SBad(pp, j) == [] && SPidT(pp, j) == SPidT(pp, i)
{
  BadSame(pp, i); BadSame(pp, j); PidSame(pp, i); PidSame(pp, j);
  var rows := RowsOf(pp);
  assert FirstBad(RowMs(rows[i])).NoText? ==> Pid(RowMs(rows[i])).AText? && Pid(RowMs(rows[i])).t != [];
  assert FirstBad(RowMs(rows[j])).NoText? ==> Pid(RowMs(rows[j])).AText? && Pid(RowMs(rows[j])).t != [];
}

lemma ConfSame(pp: Opt, i: nat)
  requires i < |RowsOf(pp)|
  ensures SConf(pp, i) <==> RowErr(RowsOf(pp), i).NoErr?
{
  reveal SConf();
  var rows := RowsOf(pp);
  BadSame(pp, i);
  if SBad(pp, i) == [] {
    FirstSameFacts(rows, i, 0);
    forall j | 0 <= j < i ensures Same(rows, j, i) <==> SBad(pp, j) == [] && SPidT(pp, j) == SPidT(pp, i) { SameSpec(pp, j, i); }
  }
}

lemma ErrFacts(pp: Opt, i: nat)
  requires i < |RowsOf(pp)| && RowErr(RowsOf(pp), i).AnErr?
  ensures var e := RowErr(RowsOf(pp), i).e; e.rowRef == SRowRef(pp, i) && e.pid == SPid(pp, i) && e.field == (if SBad(pp, i) != [] then SBad(pp, i) else U("position_id"))
  ensures var e := RowErr(RowsOf(pp), i).e; SBad(pp, i) != [] ==> e.reason == U("The row is missing or carries a malformed value for ") + e.field + U(". The part 371 appendix record layout requires this field on every row, and a malformed value is reported rather than coerced or dropped.")
  ensures var e := RowErr(RowsOf(pp), i).e; SBad(pp, i) == [] ==> exists j :: 0 <= j < i && SConf(pp, j) && SPidT(pp, j) == SPidT(pp, i) && e.reason == U("The position identifier ") + SPidT(pp, i) + U(" already appears on a conforming row (") + SRowRef(pp, j) + U("). The part 371 appendix reports one row per position; a repeated position identifier is a file-shape defect, never merged silently into one total.")
{
  var rows := RowsOf(pp);
  BadSame(pp, i); PidSame(pp, i); RowRefSame(pp, i);
  if SBad(pp, i) == [] {
    FirstSameFacts(rows, i, 0);
    var j := FirstSame(rows, i, 0).n;
    SameSpec(pp, j, i); RowRefSame(pp, j);
    reveal SConf();
    forall m | 0 <= m < j && SBad(pp, m) == [] ensures SPidT(pp, m) != SPidT(pp, j) { SameSpec(pp, m, i); }
    assert SConf(pp, j);
  }
}

lemma WalkFacts(pp: Opt, n: nat)
  requires n <= |RowsOf(pp)|
  ensures var w := Walk(RowsOf(pp), n); |w.0| == |SErrUpTo(pp, n)| && |w.1| == |SConfUpTo(pp, n)| && |SErrUpTo(pp, n)| + |SConfUpTo(pp, n)| == n
  ensures var w := Walk(RowsOf(pp), n); var e := SErrUpTo(pp, n); forall k :: 0 <= k < |e| ==> e[k] < n && !SConf(pp, e[k]) && RowErr(RowsOf(pp), e[k]) == AnErr(w.0[k])
  ensures var w := Walk(RowsOf(pp), n); var c := SConfUpTo(pp, n); forall k :: 0 <= k < |c| ==> c[k] < n && SConf(pp, c[k]) && w.1[k] == ConfOf(RowMs(RowsOf(pp)[c[k]]))
  decreases n
{
  reveal SErrUpTo(), SConfUpTo();
  if n > 0 { WalkFacts(pp, n - 1); ConfSame(pp, n - 1); }
}

lemma ConfVals(pp: Opt, i: nat)
  requires i < |RowsOf(pp)| && SConf(pp, i)
  ensures var c := ConfOf(RowMs(RowsOf(pp)[i])); c.cp == SStr(SField(pp, i, U("counterparty_id"))) && c.notional == SVal(pp, i, U("notional_minor_units")) && c.collateral == SVal(pp, i, U("collateral_minor_units"))
{
  reveal SVal(); reveal SConf();
  var ms := RowMs(RowsOf(pp)[i]);
  BadSame(pp, i);
  FieldSame(pp, i, U("counterparty_id")); StrSame(Get(ms, U("counterparty_id")));
  FieldSame(pp, i, U("notional_minor_units")); NatSame(Get(ms, U("notional_minor_units")));
  FieldSame(pp, i, U("collateral_minor_units")); NatSame(Get(ms, U("collateral_minor_units")));
}

lemma ListsSame(pp: Opt)
  ensures var rows := RowsOf(pp); var w := Walk(rows, |rows|); Cps(w.1) == SCps(pp) && Notionals(w.1) == SVals(pp, U("notional_minor_units")) && Collaterals(w.1) == SVals(pp, U("collateral_minor_units"))
{
  reveal SCps(), SVals(), SConfIdx();
  var rows := RowsOf(pp);
  RowsSame(pp);
  WalkFacts(pp, |rows|);
  var c := SConfUpTo(pp, |rows|);
  forall k | 0 <= k < |c| ensures ConfOf(RowMs(rows[c[k]])).cp == SStr(SField(pp, c[k], U("counterparty_id"))) && ConfOf(RowMs(rows[c[k]])).notional == SVal(pp, c[k], U("notional_minor_units")) && ConfOf(RowMs(rows[c[k]])).collateral == SVal(pp, c[k], U("collateral_minor_units")) { ConfVals(pp, c[k]); }
}

lemma DistinctCard(s: seq<seq<int>>)
  ensures (set x | x in Distinct(s)) == (set x | x in s) && |Distinct(s)| == |set x | x in s| && |Distinct(s)| <= |s|
  decreases |s|
{
  if |s| > 0 {
    var p := s[..|s| - 1]; var x := s[|s| - 1];
    DistinctCard(p);
    assert s == p + [x];
    assert (set y | y in s) == (set y | y in p) + {x};
    var d := Distinct(p);
    if x !in d { assert (set y | y in d + [x]) == (set y | y in d) + {x}; }
  }
}

// ---- Doubles ----

lemma DivUnique(n: int, d: int, q: int, r: int)
  requires d > 0 && n == q * d + r && 0 <= r < d
  ensures n / d == q && n % d == r
{
  var q2 := n / d; var r2 := n % d;
  assert n == q2 * d + r2 && 0 <= r2 < d;
  if q2 > q { assert q2 * d >= (q + 1) * d by { MulLeR(q + 1, q2, d); } assert (q + 1) * d == q * d + d; assert false; }
  if q2 < q { assert q * d >= (q2 + 1) * d by { MulLeR(q2 + 1, q, d); } assert (q2 + 1) * d == q2 * d + d; assert false; }
}

lemma MulLeR(x: int, y: int, z: int) requires x <= y && z >= 0 ensures x * z <= y * z { }

lemma DivDiv(n: nat, u: nat)
  requires u >= 1
  ensures n / u / 2 == n / (2 * u)
{
  var q := n / u; var r := n % u; var a := q / 2; var b := q % 2;
  assert q == 2 * a + b;
  assert n == q * u + r;
  assert q * u == a * (2 * u) + b * u;
  assert 0 <= b * u <= u;
  DivUnique(n, 2 * u, a, b * u + r);
}

lemma LtDiv(n: nat, u: nat)
  requires u >= 1
  ensures n < u * TWO53 <==> n / u < TWO53
{
  var q := n / u; var r := n % u;
  assert n == q * u + r;
  if q >= TWO53 { MulLeR(TWO53, q, u); }
  if q < TWO53 { MulLeR(q + 1, TWO53, u); assert (q + 1) * u == q * u + u; }
}

lemma UlpSame(n: nat, u: nat)
  requires u >= 1
  ensures Ulp(n, u) == u * SPow2(SExp(n / u))
  decreases n + 1 - u
{
  reveal SExp(), SPow2();
  LtDiv(n, u);
  if n >= u * TWO53 { UlpSame(n, 2 * u); DivDiv(n, u); }
}

lemma RoundSame(n: nat)
  ensures RoundD(n) == SNear(n)
{
  reveal SNear();
  if n >= TWO53 {
    UlpSame(n, 1);
    assert n / 1 == n;
    var u := Ulp(n, 1);
    var q := n / u; var r := n % u;
    assert n == q * u + r;
    DivUnique(n - r, u, q, 0);
  }
}

lemma FoldSame(s: seq<nat>)
  ensures SFoldD(s) == DFold(s)
  decreases |s|
{
  reveal SFoldD();
  if |s| > 0 { FoldSame(s[..|s| - 1]); RoundSame(DFold(s[..|s| - 1]) + s[|s| - 1]); }
}

lemma SumLast(s: seq<nat>)
  requires |s| > 0
  ensures SSum(s) == SSum(s[..|s| - 1]) + s[|s| - 1]
  decreases |s|
{
  reveal SSum();
  if |s| > 1 { SumLast(s[1..]); assert s[1..][..|s[1..]| - 1] == s[..|s| - 1][1..]; }
}

// While the exact total stays below 2^53, every running total is exact.
lemma FoldExact(s: seq<nat>)
  ensures SSum(s) < TWO53 ==> SFoldD(s) == SSum(s)
  decreases |s|
{
  reveal SFoldD(), SNear(), SSum();
  if |s| > 0 {
    SumLast(s); FoldExact(s[..|s| - 1]);
    if SSum(s) < TWO53 {
      var p := s[..|s| - 1];
      assert SFoldD(p) == SSum(p);
      assert SFoldD(p) + s[|s| - 1] == SSum(s);
      assert SFoldD(s) == SNear(SFoldD(p) + s[|s| - 1]);
      assert SNear(SSum(s)) == SSum(s);
    }
  }
}

// ---- Text ----

lemma JoinSnoc(p: seq<seq<int>>, x: seq<int>)
  requires |p| >= 1
  ensures Join(p + [x]) == Join(p) + U(", ") + x
  decreases |p|
{
  if |p| == 1 { assert (p + [x])[1..] == [x]; }
  else { assert (p + [x])[1..] == p[1..] + [x]; JoinSnoc(p[1..], x); }
}

lemma JoinSame(p: seq<seq<int>>)
  ensures SJoin(p) == Join(p)
  decreases |p|
{
  reveal SJoin();
  if |p| >= 2 { JoinSame(p[..|p| - 1]); JoinSnoc(p[..|p| - 1], p[|p| - 1]); assert p[..|p| - 1] + [p[|p| - 1]] == p; }
}

lemma ErrPartsSame(e: seq<Err>)
  ensures ErrParts(e) == SErrParts(e)
  decreases |e|
{
  reveal SErrParts();
  if |e| > 0 { ErrPartsSame(e[1..]); }
}

lemma MisPartsSame(m: seq<Mis>)
  ensures MisParts(m) == SMisParts(m)
  decreases |m|
{
  reveal SMisParts();
  if |m| > 0 { MisPartsSame(m[1..]); if m[0].control.ANat? { DecSame(m[0].control.n); } }
}

lemma FourNames()
  ensures |U("position_count")| == 14 && |U("distinct_counterparty_count")| == 27 && |U("notional_minor_units")| == 20 && |U("collateral_minor_units")| == 22
{ }

lemma CatIncr(a: seq<Mis>, b: seq<Mis>)
  requires forall i, j :: 0 <= i < j < |a| ==> SFieldIdx(a[i].field) < SFieldIdx(a[j].field)
  requires forall i, j :: 0 <= i < j < |b| ==> SFieldIdx(b[i].field) < SFieldIdx(b[j].field)
  requires forall x, y :: x in a && y in b ==> SFieldIdx(x.field) < SFieldIdx(y.field)
  ensures forall i, j :: 0 <= i < j < |a + b| ==> SFieldIdx((a + b)[i].field) < SFieldIdx((a + b)[j].field)
{
  forall i, j | 0 <= i < j < |a + b| ensures SFieldIdx((a + b)[i].field) < SFieldIdx((a + b)[j].field) {
    if j < |a| { assert (a + b)[i] == a[i] && (a + b)[j] == a[j]; }
    else if i >= |a| { assert (a + b)[i] == b[i - |a|] && (a + b)[j] == b[j - |a|]; }
    else { assert (a + b)[i] == a[i] && (a + b)[j] == b[j - |a|]; assert a[i] in a && b[j - |a|] in b; }
  }
}

lemma MisOneFacts(pp: Opt, k: nat, fv: nat)
  requires k < 4 && Get(Members(pp), U("control_totals")).Some? && Get(Members(pp), U("control_totals")).v.JObj?
  ensures var m := MisOne(Get(Members(pp), U("control_totals")).v.o, k, fv); |m| <= 1 && (|m| == 1 <==> SCtl(pp, k) != ANat(fv)) && forall x :: x in m ==> SFieldIdx(x.field) == k && x.fileValue == fv && x.control == SCtl(pp, k) && x.reason == (if x.control.NoNat? then R_MISSING else R_DIFF)
{
  reveal SCtl(), SFieldIdx();
  FourNames();
  MemSame(pp, U("control_totals"));
  MemSame(SMem(pp, U("control_totals")), SFOUR[k]);
  NatSame(SMem(SMem(pp, U("control_totals")), SFOUR[k]));
  assert U("position_count")[0] == 'p' as int && U("notional_minor_units")[0] == 'n' as int;
}

lemma GA(pp: Opt)
  ensures var o := Compute(pp); o.supplied == |SRows(pp)|
  ensures var o := Compute(pp); o.conforming + |o.errors| == o.supplied && o.positions == o.conforming
  ensures var o := Compute(pp); |o.errors| == |SErrIdx(pp)| && forall k :: 0 <= k < |o.errors| ==> o.errors[k].rowRef == SRowRef(pp, SErrIdx(pp)[k]) && o.errors[k].pid == SPid(pp, SErrIdx(pp)[k])
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.errors| ==> o.errors[k].field == (if SBad(pp, SErrIdx(pp)[k]) != [] then SBad(pp, SErrIdx(pp)[k]) else U("position_id"))
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.errors| && SBad(pp, SErrIdx(pp)[k]) != [] ==> o.errors[k].reason == U("The row is missing or carries a malformed value for ") + o.errors[k].field + U(". The part 371 appendix record layout requires this field on every row, and a malformed value is reported rather than coerced or dropped.")
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.errors| && SBad(pp, SErrIdx(pp)[k]) == [] ==> exists j :: 0 <= j < SErrIdx(pp)[k] && SConf(pp, j) && SPidT(pp, j) == SPidT(pp, SErrIdx(pp)[k]) && o.errors[k].reason == U("The position identifier ") + SPidT(pp, SErrIdx(pp)[k]) + U(" already appears on a conforming row (") + SRowRef(pp, j) + U("). The part 371 appendix reports one row per position; a repeated position identifier is a file-shape defect, never merged silently into one total.")
{
  reveal Compute(), SErrIdx();
  var rows := RowsOf(pp);
  RowsSame(pp);
  WalkFacts(pp, |rows|);
  var e := SErrUpTo(pp, |rows|);
  var o := Compute(pp);
  forall k | 0 <= k < |o.errors| ensures (var i := e[k]; o.errors[k].rowRef == SRowRef(pp, i) && o.errors[k].pid == SPid(pp, i) && o.errors[k].field == (if SBad(pp, i) != [] then SBad(pp, i) else U("position_id")) && (SBad(pp, i) != [] ==> o.errors[k].reason == U("The row is missing or carries a malformed value for ") + o.errors[k].field + U(". The part 371 appendix record layout requires this field on every row, and a malformed value is reported rather than coerced or dropped.")) && (SBad(pp, i) == [] ==> exists j :: 0 <= j < i && SConf(pp, j) && SPidT(pp, j) == SPidT(pp, i) && o.errors[k].reason == U("The position identifier ") + SPidT(pp, i) + U(" already appears on a conforming row (") + SRowRef(pp, j) + U("). The part 371 appendix reports one row per position; a repeated position identifier is a file-shape defect, never merged silently into one total.")))
  { ErrFacts(pp, e[k]); }
}

lemma GB(pp: Opt)
  ensures var o := Compute(pp); o.counterparties == |set c | c in SCps(pp)|
  ensures var o := Compute(pp); o.counterparties <= o.positions && (o.positions > 0 ==> o.counterparties > 0)
  ensures var o := Compute(pp); o.notional == SFoldD(SVals(pp, U("notional_minor_units"))) && o.collateral == SFoldD(SVals(pp, U("collateral_minor_units")))
  ensures var o := Compute(pp); (SSum(SVals(pp, U("notional_minor_units"))) < TWO53 ==> o.notional == SSum(SVals(pp, U("notional_minor_units")))) && (SSum(SVals(pp, U("collateral_minor_units"))) < TWO53 ==> o.collateral == SSum(SVals(pp, U("collateral_minor_units"))))
{
  reveal Compute(), SConfIdx();
  var rows := RowsOf(pp);
  var w := Walk(rows, |rows|);
  ListsSame(pp);
  DistinctCard(Cps(w.1));
  FoldSame(Notionals(w.1)); FoldSame(Collaterals(w.1));
  FoldExact(Notionals(w.1)); FoldExact(Collaterals(w.1));
  if |w.1| > 0 { assert Cps(w.1)[0] in (set c | c in Cps(w.1)); assert (set c | c in Cps(w.1)) != {}; }
}

ghost predicate MisK(m: seq<Mis>, pp: Opt, k: nat, fv: nat) {
  |m| <= 1 && (|m| == 1 <==> SCtl(pp, k) != ANat(fv)) && forall x :: x in m ==> SFieldIdx(x.field) == k && x.fileValue == fv && x.control == SCtl(pp, k) && x.reason == (if x.control.NoNat? then R_MISSING else R_DIFF)
}

lemma Cat4Order(m0: seq<Mis>, m1: seq<Mis>, m2: seq<Mis>, m3: seq<Mis>, pp: Opt, f: seq<nat>)
  requires |f| == 4 && MisK(m0, pp, 0, f[0]) && MisK(m1, pp, 1, f[1]) && MisK(m2, pp, 2, f[2]) && MisK(m3, pp, 3, f[3])
  ensures var mis := m0 + m1 + m2 + m3; forall i :: 0 <= i < |mis| ==> SFieldIdx(mis[i].field) < 4 && forall j :: i < j < |mis| ==> SFieldIdx(mis[i].field) < SFieldIdx(mis[j].field)
{
  CatIncr(m0, m1); CatIncr(m0 + m1, m2); CatIncr(m0 + m1 + m2, m3);
  var mis := m0 + m1 + m2 + m3;
  forall i | 0 <= i < |mis| ensures SFieldIdx(mis[i].field) < 4 { assert mis[i] in mis; }
}

lemma Cat4Has(m0: seq<Mis>, m1: seq<Mis>, m2: seq<Mis>, m3: seq<Mis>, pp: Opt, f: seq<nat>)
  requires |f| == 4 && MisK(m0, pp, 0, f[0]) && MisK(m1, pp, 1, f[1]) && MisK(m2, pp, 2, f[2]) && MisK(m3, pp, 3, f[3])
  ensures var mis := m0 + m1 + m2 + m3; forall k :: 0 <= k < 4 ==> ((exists x :: x in mis && SFieldIdx(x.field) == k) <==> SCtl(pp, k) != ANat(f[k]))
  ensures var mis := m0 + m1 + m2 + m3; forall x :: x in mis ==> SFieldIdx(x.field) < 4 && x.fileValue == f[SFieldIdx(x.field)] && x.control == SCtl(pp, SFieldIdx(x.field)) && x.reason == (if x.control.NoNat? then R_MISSING else R_DIFF)
{
  var mis: seq<Mis> := m0 + m1 + m2 + m3;
  forall k | 0 <= k < 4 ensures (exists x: Mis :: x in mis && SFieldIdx(x.field) == k) <==> SCtl(pp, k) != ANat(f[k]) {
    var mk := if k == 0 then m0 else if k == 1 then m1 else if k == 2 then m2 else m3;
    if |mk| == 1 { assert mk[0] in mk; assert mk[0] in mis; }
  }
}

lemma MisList(ct: seq<(seq<int>, J)>, pp: Opt, f: seq<nat>)
  requires |f| == 4 && Get(Members(pp), U("control_totals")) == Some(JObj(ct))
  ensures MisK(MisOne(ct, 0, f[0]), pp, 0, f[0]) && MisK(MisOne(ct, 1, f[1]), pp, 1, f[1]) && MisK(MisOne(ct, 2, f[2]), pp, 2, f[2]) && MisK(MisOne(ct, 3, f[3]), pp, 3, f[3])
{
  MisOneFacts(pp, 0, f[0]); MisOneFacts(pp, 1, f[1]); MisOneFacts(pp, 2, f[2]); MisOneFacts(pp, 3, f[3]);
}

lemma GC1(pp: Opt)
  ensures var o := Compute(pp); o.ctSupplied <==> SMem(pp, U("control_totals")).Some? && SMem(pp, U("control_totals")).v.JObj?
  ensures var o := Compute(pp); o.ct == (if o.ctSupplied then SMem(pp, U("control_totals")) else None)
  ensures var o := Compute(pp); !o.ctSupplied ==> o.mismatches == [] && o.gate == NoText && o.state == U("did_not_run") && o.reason == AText(NO_CT_REASON)
  ensures var o := Compute(pp); o.ctSupplied ==> o.state == U("ran") && o.reason == NoText && o.gate == AText(if |o.errors| > 0 then U("review_required") else if o.totalsMismatch then U("escalate") else U("auto_pass"))
  ensures var o := Compute(pp); o.totalsMismatch <==> |o.mismatches| > 0
{
  reveal Compute();
  MemSame(pp, U("control_totals"));
}

lemma GC2(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.mismatches| ==> SFieldIdx(o.mismatches[i].field) < 4 && forall j :: i < j < |o.mismatches| ==> SFieldIdx(o.mismatches[i].field) < SFieldIdx(o.mismatches[j].field)
  ensures var o := Compute(pp); forall k :: 0 <= k < 4 ==> ((exists x :: x in o.mismatches && SFieldIdx(x.field) == k) <==> o.ctSupplied && SCtl(pp, k) != ANat(SFileVal(o, k)))
  ensures var o := Compute(pp); forall x :: x in o.mismatches ==> x.fileValue == SFileVal(o, SFieldIdx(x.field)) && x.control == SCtl(pp, SFieldIdx(x.field)) && x.reason == (if x.control.NoNat? then R_MISSING else R_DIFF)
{
  var o := Compute(pp);
  var ctv := Get(Members(pp), U("control_totals"));
  MemSame(pp, U("control_totals"));
  GC1(pp);
  var f := [o.positions, o.counterparties, o.notional, o.collateral];
  assert forall k :: 0 <= k < 4 ==> SFileVal(o, k) == f[k] by { reveal SFileVal(); }
  if ctv.Some? && ctv.v.JObj? {
    MisList(ctv.v.o, pp, f);
    Cat4Order(MisOne(ctv.v.o, 0, f[0]), MisOne(ctv.v.o, 1, f[1]), MisOne(ctv.v.o, 2, f[2]), MisOne(ctv.v.o, 3, f[3]), pp, f);
    Cat4Has(MisOne(ctv.v.o, 0, f[0]), MisOne(ctv.v.o, 1, f[1]), MisOne(ctv.v.o, 2, f[2]), MisOne(ctv.v.o, 3, f[3]), pp, f);
    assert o.mismatches == MisOne(ctv.v.o, 0, f[0]) + MisOne(ctv.v.o, 1, f[1]) + MisOne(ctv.v.o, 2, f[2]) + MisOne(ctv.v.o, 3, f[3]) by { reveal Compute(); }
  }
}

lemma GD(pp: Opt)
  ensures var o := Compute(pp); o.asOf == SDate(pp)
  ensures var o := Compute(pp); o.inst == (if SStr(SMem(pp, U("institution_ref"))) != [] then SStr(SMem(pp, U("institution_ref"))) else U("UNSTATED"))
  ensures var o := Compute(pp); o.codeNote == NO_RULE_TABLE && o.saltNote == SALTING_NOTE && o.boundary == BOUNDARY && o.note == NOTE && |o.rationale| == 6 && o.rationale[3..] == [NO_RULE_TABLE, SALTING_NOTE, BOUNDARY]
  ensures var o := Compute(pp); o.rationale[0] == U("Part 371 recordkeeping file validation for institution reference ") + o.inst + (if o.asOf.NoText? then U(" with no as-of date supplied") else U(" as of ") + o.asOf.t) + U(", over ") + SDec(o.supplied) + U(" supplied file row") + (if o.supplied == 1 then [] else U("s")) + U(".")
  ensures var o := Compute(pp); o.rationale[1] == (if |o.errors| == 0 then U("Every supplied row conforms to the part 371 appendix record layout: ") + SDec(o.conforming) + U(" row") + (if o.conforming == 1 then [] else U("s")) + U(" carried every required field and no position identifier repeated.") else SDec(|o.errors|) + U(" row") + (if |o.errors| == 1 then [] else U("s")) + U(" did not conform and ") + (if |o.errors| == 1 then U("is") else U("are")) + U(" excluded from the file totals, each with the defect named: ") + SJoin(SErrParts(o.errors)) + U("."))
  ensures var o := Compute(pp); o.rationale[2] == (if !o.ctSupplied then NO_CT_REASON else if o.mismatches == [] then TIE_TEXT else SDec(|o.mismatches|) + U(" tied field") + (if |o.mismatches| == 1 then [] else U("s")) + U(" did not reconcile against the supplied control-total summary, reported individually rather than netted: ") + SJoin(SMisParts(o.mismatches)) + U("."))
  ensures var o := Compute(pp); o.beyond <==> exists i :: 0 <= i < |o.mismatches| && o.mismatches[i].fileValue >= E21
{
  reveal Compute(), SDate();
  var o := Compute(pp);
  MemSame(pp, U("as_of_date")); MemSame(pp, U("institution_ref")); StrSame(Get(Members(pp), U("institution_ref")));
  DecSame(o.supplied); DecSame(o.conforming); DecSame(|o.errors|); DecSame(|o.mismatches|);
  ErrPartsSame(o.errors); JoinSame(ErrParts(o.errors));
  MisPartsSame(o.mismatches); JoinSame(MisParts(o.mismatches));
}

// ---- Witnesses ----

// Running totals past 2^53 round to the nearest double, ties to even: 2^53 - 1 plus 2 is 2^53 + 1, a tie that rounds down to 2^53,
// while 2^53 + 3 rounds up to 2^53 + 4.
lemma WitnessRounding()
  ensures RoundD(9007199254740993) == 9007199254740992 && RoundD(9007199254740995) == 9007199254740996
  ensures DFold([9007199254740991, 2]) == 9007199254740992 && DFold([9007199254740991, 1, 1]) == 9007199254740992
{
  assert Ulp(9007199254740993, 2) == 2 && Ulp(9007199254740995, 2) == 2;
  assert [9007199254740991, 2][..1] == [9007199254740991] && [9007199254740991, 1, 1][..2] == [9007199254740991, 1] && [9007199254740991, 1][..1] == [9007199254740991];
}

// Trimming drops every JavaScript white space at both ends (no-break space, byte-order mark, line separator, ideographic space)
// and keeps inner ones; a row whose position identifier is only white space lacks it.
lemma WitnessTrim()
  ensures Trim([0xA0, 80, 0x20, 49, 0xFEFF, 0x2028]) == [80, 0x20, 49] && Trim([0x3000, 0x09]) == []
  ensures FirstBad([(U("position_id"), JStr([0x20, 0xA0]))]) == AText(U("position_id"))
  ensures FirstBad([(U("position_id"), JStr(U("P1"))), (U("counterparty_id"), JStr(U("C1"))), (U("qfc_type"), JStr(U("swap"))), (U("currency_code"), JStr(U("USD"))), (U("notional_minor_units"), JNum(9007199254740991.0)), (U("collateral_minor_units"), JNum(9007199254740992.0))]) == AText(U("collateral_minor_units"))
{
  assert [0xA0, 80, 0x20, 49, 0xFEFF, 0x2028][1..] == [80, 0x20, 49, 0xFEFF, 0x2028];
  assert [80, 0x20, 49, 0xFEFF, 0x2028][..4] == [80, 0x20, 49, 0xFEFF] && [80, 0x20, 49, 0xFEFF][..3] == [80, 0x20, 49];
  assert [0x3000, 0x09][1..] == [0x09] && [0x09][1..] == [];
  assert [0x20, 0xA0][1..] == [0xA0] && [0xA0][1..] == [];
  assert U("P1") == [80, 49];
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.supplied == |SRows(pp)|
  ensures o.conforming + |o.errors| == o.supplied && o.positions == o.conforming
  ensures |o.errors| == |SErrIdx(pp)| && forall k :: 0 <= k < |o.errors| ==> o.errors[k].rowRef == SRowRef(pp, SErrIdx(pp)[k]) && o.errors[k].pid == SPid(pp, SErrIdx(pp)[k])
  ensures forall k :: 0 <= k < |o.errors| ==> o.errors[k].field == (if SBad(pp, SErrIdx(pp)[k]) != [] then SBad(pp, SErrIdx(pp)[k]) else U("position_id"))
  ensures forall k :: 0 <= k < |o.errors| && SBad(pp, SErrIdx(pp)[k]) != [] ==> o.errors[k].reason == U("The row is missing or carries a malformed value for ") + o.errors[k].field + U(". The part 371 appendix record layout requires this field on every row, and a malformed value is reported rather than coerced or dropped.")
  ensures forall k :: 0 <= k < |o.errors| && SBad(pp, SErrIdx(pp)[k]) == [] ==> exists j :: 0 <= j < SErrIdx(pp)[k] && SConf(pp, j) && SPidT(pp, j) == SPidT(pp, SErrIdx(pp)[k]) && o.errors[k].reason == U("The position identifier ") + SPidT(pp, SErrIdx(pp)[k]) + U(" already appears on a conforming row (") + SRowRef(pp, j) + U("). The part 371 appendix reports one row per position; a repeated position identifier is a file-shape defect, never merged silently into one total.")
  ensures o.counterparties == |set c | c in SCps(pp)|
  ensures o.counterparties <= o.positions && (o.positions > 0 ==> o.counterparties > 0)
  ensures o.notional == SFoldD(SVals(pp, U("notional_minor_units"))) && o.collateral == SFoldD(SVals(pp, U("collateral_minor_units")))
  ensures (SSum(SVals(pp, U("notional_minor_units"))) < TWO53 ==> o.notional == SSum(SVals(pp, U("notional_minor_units")))) && (SSum(SVals(pp, U("collateral_minor_units"))) < TWO53 ==> o.collateral == SSum(SVals(pp, U("collateral_minor_units"))))
  ensures o.ctSupplied <==> SMem(pp, U("control_totals")).Some? && SMem(pp, U("control_totals")).v.JObj?
  ensures o.ct == (if o.ctSupplied then SMem(pp, U("control_totals")) else None)
  ensures !o.ctSupplied ==> o.mismatches == [] && o.gate == NoText && o.state == U("did_not_run") && o.reason == AText(NO_CT_REASON)
  ensures o.ctSupplied ==> o.state == U("ran") && o.reason == NoText && o.gate == AText(if |o.errors| > 0 then U("review_required") else if o.totalsMismatch then U("escalate") else U("auto_pass"))
  ensures o.totalsMismatch <==> |o.mismatches| > 0
  ensures forall i :: 0 <= i < |o.mismatches| ==> SFieldIdx(o.mismatches[i].field) < 4 && forall j :: i < j < |o.mismatches| ==> SFieldIdx(o.mismatches[i].field) < SFieldIdx(o.mismatches[j].field)
  ensures forall k :: 0 <= k < 4 ==> ((exists x :: x in o.mismatches && SFieldIdx(x.field) == k) <==> o.ctSupplied && SCtl(pp, k) != ANat(SFileVal(o, k)))
  ensures forall x :: x in o.mismatches ==> x.fileValue == SFileVal(o, SFieldIdx(x.field)) && x.control == SCtl(pp, SFieldIdx(x.field)) && x.reason == (if x.control.NoNat? then R_MISSING else R_DIFF)
  ensures o.asOf == SDate(pp)
  ensures o.inst == (if SStr(SMem(pp, U("institution_ref"))) != [] then SStr(SMem(pp, U("institution_ref"))) else U("UNSTATED"))
  ensures o.codeNote == NO_RULE_TABLE && o.saltNote == SALTING_NOTE && o.boundary == BOUNDARY && o.note == NOTE && |o.rationale| == 6 && o.rationale[3..] == [NO_RULE_TABLE, SALTING_NOTE, BOUNDARY]
  ensures o.rationale[0] == U("Part 371 recordkeeping file validation for institution reference ") + o.inst + (if o.asOf.NoText? then U(" with no as-of date supplied") else U(" as of ") + o.asOf.t) + U(", over ") + SDec(o.supplied) + U(" supplied file row") + (if o.supplied == 1 then [] else U("s")) + U(".")
  ensures o.rationale[1] == (if |o.errors| == 0 then U("Every supplied row conforms to the part 371 appendix record layout: ") + SDec(o.conforming) + U(" row") + (if o.conforming == 1 then [] else U("s")) + U(" carried every required field and no position identifier repeated.") else SDec(|o.errors|) + U(" row") + (if |o.errors| == 1 then [] else U("s")) + U(" did not conform and ") + (if |o.errors| == 1 then U("is") else U("are")) + U(" excluded from the file totals, each with the defect named: ") + SJoin(SErrParts(o.errors)) + U("."))
  ensures o.rationale[2] == (if !o.ctSupplied then NO_CT_REASON else if o.mismatches == [] then TIE_TEXT else SDec(|o.mismatches|) + U(" tied field") + (if |o.mismatches| == 1 then [] else U("s")) + U(" did not reconcile against the supplied control-total summary, reported individually rather than netted: ") + SJoin(SMisParts(o.mismatches)) + U("."))
  ensures o.beyond <==> exists i :: 0 <= i < |o.mismatches| && o.mismatches[i].fileValue >= E21
{
  o := Compute(pp);
  GA(pp); GB(pp); GC1(pp); GC2(pp); GD(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.supplied == |SRows(pp)|;
  assert o.conforming + |o.errors| == o.supplied && o.positions == o.conforming;
  assert |o.errors| == |SErrIdx(pp)| && forall k :: 0 <= k < |o.errors| ==> o.errors[k].rowRef == SRowRef(pp, SErrIdx(pp)[k]) && o.errors[k].pid == SPid(pp, SErrIdx(pp)[k]);
  assert forall k :: 0 <= k < |o.errors| ==> o.errors[k].field == (if SBad(pp, SErrIdx(pp)[k]) != [] then SBad(pp, SErrIdx(pp)[k]) else U("position_id"));
  assert forall k :: 0 <= k < |o.errors| && SBad(pp, SErrIdx(pp)[k]) != [] ==> o.errors[k].reason == U("The row is missing or carries a malformed value for ") + o.errors[k].field + U(". The part 371 appendix record layout requires this field on every row, and a malformed value is reported rather than coerced or dropped.");
  assert forall k :: 0 <= k < |o.errors| && SBad(pp, SErrIdx(pp)[k]) == [] ==> exists j :: 0 <= j < SErrIdx(pp)[k] && SConf(pp, j) && SPidT(pp, j) == SPidT(pp, SErrIdx(pp)[k]) && o.errors[k].reason == U("The position identifier ") + SPidT(pp, SErrIdx(pp)[k]) + U(" already appears on a conforming row (") + SRowRef(pp, j) + U("). The part 371 appendix reports one row per position; a repeated position identifier is a file-shape defect, never merged silently into one total.");
  assert o.counterparties == |set c | c in SCps(pp)|;
  assert o.counterparties <= o.positions && (o.positions > 0 ==> o.counterparties > 0);
  assert o.notional == SFoldD(SVals(pp, U("notional_minor_units"))) && o.collateral == SFoldD(SVals(pp, U("collateral_minor_units")));
  assert (SSum(SVals(pp, U("notional_minor_units"))) < TWO53 ==> o.notional == SSum(SVals(pp, U("notional_minor_units")))) && (SSum(SVals(pp, U("collateral_minor_units"))) < TWO53 ==> o.collateral == SSum(SVals(pp, U("collateral_minor_units"))));
  assert o.ctSupplied <==> SMem(pp, U("control_totals")).Some? && SMem(pp, U("control_totals")).v.JObj?;
  assert o.ct == (if o.ctSupplied then SMem(pp, U("control_totals")) else None);
  assert !o.ctSupplied ==> o.mismatches == [] && o.gate == NoText && o.state == U("did_not_run") && o.reason == AText(NO_CT_REASON);
  assert o.ctSupplied ==> o.state == U("ran") && o.reason == NoText && o.gate == AText(if |o.errors| > 0 then U("review_required") else if o.totalsMismatch then U("escalate") else U("auto_pass"));
  assert o.totalsMismatch <==> |o.mismatches| > 0;
  assert forall i :: 0 <= i < |o.mismatches| ==> SFieldIdx(o.mismatches[i].field) < 4 && forall j :: i < j < |o.mismatches| ==> SFieldIdx(o.mismatches[i].field) < SFieldIdx(o.mismatches[j].field);
  assert forall k :: 0 <= k < 4 ==> ((exists x :: x in o.mismatches && SFieldIdx(x.field) == k) <==> o.ctSupplied && SCtl(pp, k) != ANat(SFileVal(o, k)));
  assert forall x :: x in o.mismatches ==> x.fileValue == SFileVal(o, SFieldIdx(x.field)) && x.control == SCtl(pp, SFieldIdx(x.field)) && x.reason == (if x.control.NoNat? then R_MISSING else R_DIFF);
  assert o.asOf == SDate(pp);
  assert o.inst == (if SStr(SMem(pp, U("institution_ref"))) != [] then SStr(SMem(pp, U("institution_ref"))) else U("UNSTATED"));
  assert o.codeNote == NO_RULE_TABLE && o.saltNote == SALTING_NOTE && o.boundary == BOUNDARY && o.note == NOTE && |o.rationale| == 6 && o.rationale[3..] == [NO_RULE_TABLE, SALTING_NOTE, BOUNDARY];
  assert o.rationale[0] == U("Part 371 recordkeeping file validation for institution reference ") + o.inst + (if o.asOf.NoText? then U(" with no as-of date supplied") else U(" as of ") + o.asOf.t) + U(", over ") + SDec(o.supplied) + U(" supplied file row") + (if o.supplied == 1 then [] else U("s")) + U(".");
  assert o.rationale[1] == (if |o.errors| == 0 then U("Every supplied row conforms to the part 371 appendix record layout: ") + SDec(o.conforming) + U(" row") + (if o.conforming == 1 then [] else U("s")) + U(" carried every required field and no position identifier repeated.") else SDec(|o.errors|) + U(" row") + (if |o.errors| == 1 then [] else U("s")) + U(" did not conform and ") + (if |o.errors| == 1 then U("is") else U("are")) + U(" excluded from the file totals, each with the defect named: ") + SJoin(SErrParts(o.errors)) + U("."));
  assert o.rationale[2] == (if !o.ctSupplied then NO_CT_REASON else if o.mismatches == [] then TIE_TEXT else SDec(|o.mismatches|) + U(" tied field") + (if |o.mismatches| == 1 then [] else U("s")) + U(" did not reconcile against the supplied control-total summary, reported individually rather than netted: ") + SJoin(SMisParts(o.mismatches)) + U("."));
  assert o.beyond <==> exists i :: 0 <= i < |o.mismatches| && o.mismatches[i].fileValue >= E21;
}
