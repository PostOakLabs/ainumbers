// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// ---- art-509 compute() ----

datatype Rej = Rej(where: str, reason: str, supplied: O)
datatype Ledger = Ledger(name: str, opening: int, pool: int)
datatype Ref = Ref(document: str, section: str, version: str, dated: str, supplied: bool)
datatype Meas = NoMeas | Amount(v: int) | Ratio(num: int, den: int)
datatype Test = Test(id: str, lbl: str, basis: str, comparator: O, measured: Meas, threshold: Meas, outcome: str, declared: bool, applied: bool, ids: seq<str>, description: str)
datatype By = NotSuppressed | By(test: str)
datatype Step = Step(id: str, lbl: str, basis: str, ledger: str, known: bool, position: int, source: str, claim: int, hasCap: bool, capV: int,
  capApplied: bool, payable: int, before: int, paid: int, shortfall: int, sup: By)
datatype Diff = Diff(id: str, inLadder: bool, recomputed: int, asserted: int, hasAsserted: bool)

const MaxSafe: int := 9007199254740991

predicate NonEmpty(v: Opt) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
function Str(v: Opt, fallback: str): str { if NonEmpty(v) then Trim(v.v.s) else fallback }
function Arr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
predicate SafeInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && -MaxSafe <= v.v.r.Floor <= MaxSafe }

// toMinorUnits: the amount and the rejection it records (at most one). None for the whole result is a TypeError.
datatype Amt = Amt(v: int, rej: seq<Rej>, threw: bool)
function Minor(v: Opt, where: str): Amt {
  if SafeInt(v) then Amt(v.v.r.Floor, [], false)
  else if v.None? || v.v.JNull? || (v.v.JStr? && |v.v.s| == 0) then Amt(0, [Rej(where, U("absent"), ONull)], false)
  else if Throws(v.v) then Amt(0, [], true)
  else
    var reason := if v.v.JNum? then U("not a safe integer number of minor units")
      else U("expected an integer number of minor units, got ") + (if v.v.JBool? then U("boolean") else if v.v.JStr? then U("string") else U("object"));
    Amt(0, [Rej(where, reason, if v.v.JNum? then OReal(v.v.r) else OStr(ToStr(v.v)))], false)
}

// Names that a plain JavaScript object already has. Used as a ledger name or step id they collide with
// Object.prototype members in the tool; the model stops with OutOfScope instead of following them.
predicate ProtoName(s: str) {
  s in {U("__proto__"), U("constructor"), U("toString"), U("valueOf"), U("hasOwnProperty"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toLocaleString"),
    U("__defineGetter__"), U("__defineSetter__"), U("__lookupGetter__"), U("__lookupSetter__")}
}

// ---- available funds ----

function Lookup(ls: seq<Ledger>, name: str): int decreases |ls| { if |ls| == 0 then -1 else if ls[0].name == name then 0 else var r := Lookup(ls[1..], name); if r < 0 then -1 else r + 1 }
function AddFunds(ls: seq<Ledger>, name: str, amount: int): seq<Ledger> {
  var k := Lookup(ls, name);
  if 0 <= k < |ls| then ls[k := Ledger(name, ls[k].pool + amount, ls[k].pool + amount)] else ls + [Ledger(name, amount, amount)]
}
datatype Funds = Funds(ledgers: seq<Ledger>, rej: seq<Rej>, threw: bool, outside: bool)
function ReadFunds(f: seq<J>, i: nat, acc: Funds): Funds
  requires i <= |f|
  decreases |f| - i
{
  if i == |f| then acc else
    var x := Some(f[i]);
    var name := Str(Prop(x, U("ledger")), U("LEDGER-") + IntStr(i + 1));
    var am := Prop(x, U("amount_minor_units"));
    var a := Minor(if am.Some? then am else Prop(x, U("amount")), U("available_funds[") + IntStr(i) + U("].amount_minor_units"));
    ReadFunds(f, i + 1, Funds(AddFunds(acc.ledgers, name, a.v), acc.rej + a.rej, acc.threw || a.threw, acc.outside || ProtoName(name)))
}
function AllFunds(pp: Opt): Funds {
  var f := Arr(Prop(pp, U("available_funds")));
  var bare := Prop(pp, U("available_funds_minor_units"));
  var r := if |f| == 0 && SafeInt(bare) then Funds([Ledger(U("combined"), bare.v.r.Floor, bare.v.r.Floor)], [], false, false)
           else ReadFunds(f, 0, Funds([], [], false, false));
  if |r.ledgers| == 0 then Funds([Ledger(U("combined"), 0, 0)], r.rej + [Rej(U("available_funds"), U("absent"), ONull)], r.threw, r.outside) else r
}

// ---- tests ----

const COMPARATORS: seq<str> := [U("gte"), U("gt"), U("lte"), U("lt"), U("eq")]
predicate Compare(l: int, r: int, c: str) {
  if c == U("gte") then l >= r else if c == U("gt") then l > r else if c == U("lte") then l <= r else if c == U("lt") then l < r else l == r
}
function Ids(a: seq<J>): seq<str> decreases |a| {
  if |a| == 0 then [] else (if NonEmpty(Some(a[0])) then [Trim(a[0].s)] else []) + Ids(a[1..])
}
datatype TestR = TestR(t: Test, rej: seq<Rej>, threw: bool)
function OneTest(raw: J, i: nat): TestR {
  var t := Some(raw);
  var w := U("tests[") + IntStr(i) + U("].");
  var id := Str(Prop(t, U("test_id")), U("TEST-") + IntStr(i + 1));
  var given := Str(Prop(t, U("comparator")), []);
  var ok := given in COMPARATORS;
  var cr := if ok then [] else [Rej(w + U("comparator"), if |given| == 0 then U("absent") else U("not one of gte, gt, lte, lt, eq"), if |given| == 0 then ONull else OStr(given))];
  var isRatio := Prop(t, U("measured_numerator")).Some? || Prop(t, U("threshold_numerator")).Some?;
  var mn := Minor(Prop(t, U("measured_numerator")), w + U("measured_numerator"));
  var md := Minor(Prop(t, U("measured_denominator")), w + U("measured_denominator"));
  var tn := Minor(Prop(t, U("threshold_numerator")), w + U("threshold_numerator"));
  var td := Minor(Prop(t, U("threshold_denominator")), w + U("threshold_denominator"));
  var mv := Minor(Prop(t, U("measured_value_minor_units")), w + U("measured_value_minor_units"));
  var tv := Minor(Prop(t, U("threshold_minor_units")), w + U("threshold_minor_units"));
  var outcome :=
    if !ok then U("undetermined")
    else if isRatio then
      (if md.v == 0 || td.v == 0 then U("undetermined")
       else var flip := (md.v < 0) != (td.v < 0); var left := mn.v * td.v; var right := tn.v * md.v;
         if Compare(if flip then right else left, if flip then left else right, given) then U("pass") else U("fail"))
    else if Compare(mv.v, tv.v, given) then U("pass") else U("fail");
  var ids := Ids(Arr(Prop(t, U("on_fail_suppress_step_ids"))));
  var declared := |ids| > 0;
  var test := Test(id, Str(Prop(t, U("label")), id), Str(Prop(t, U("basis")), U("Declared by the caller from the transaction documents.")),
    if ok then OStr(given) else ONull,
    if !ok then NoMeas else if isRatio then Ratio(mn.v, md.v) else Amount(mv.v),
    if !ok then NoMeas else if isRatio then Ratio(tn.v, td.v) else Amount(tv.v),
    outcome, declared, outcome == U("fail") && declared, ids,
    Str(Prop(t, U("on_fail_description")), if declared then U("The caller declared the step ids this test suppresses on failure.")
      else U("The caller declared no diversion for this test, so a failure suppresses nothing. Divert behaviour is never inferred here.")));
  if !ok then TestR(test, cr, false)
  else if isRatio then TestR(test, cr + mn.rej + md.rej + tn.rej + td.rej, mn.threw || md.threw || tn.threw || td.threw)
  else TestR(test, cr + mv.rej + tv.rej, mv.threw || tv.threw)
}
datatype Tests = Tests(tests: seq<Test>, rej: seq<Rej>, threw: bool)
function ReadTests(a: seq<J>, i: nat, acc: Tests): Tests
  requires i <= |a|
  decreases |a| - i
{
  if i == |a| then acc else
    var r := OneTest(a[i], i);
    ReadTests(a, i + 1, Tests(acc.tests + [r.t], acc.rej + r.rej, acc.threw || r.threw))
}
// The first applied test that lists the step id.
function Suppressor(ts: seq<Test>, id: str): By decreases |ts| {
  if |ts| == 0 then NotSuppressed else if ts[0].applied && id in ts[0].ids then By(ts[0].id) else Suppressor(ts[1..], id)
}

// ---- allocation ----

datatype Run = Run(steps: seq<Step>, ledgers: seq<Ledger>, rej: seq<Rej>, threw: bool, outside: bool)
function Allocate(payable: int, pool: int, suppressed: bool): int {
  if suppressed then 0 else if pool < payable then (if pool > 0 then pool else 0) else payable
}
function OneStep(raw: J, i: nat, ts: seq<Test>, r: Run, default: str): Run {
  var s := Some(raw);
  var w := U("priority_ladder[") + IntStr(i) + U("].");
  var id := Str(Prop(s, U("step_id")), U("STEP-") + IntStr(i + 1));
  var ledger := Str(Prop(s, U("ledger")), default);
  var k := Lookup(r.ledgers, ledger);
  var known := 0 <= k < |r.ledgers|;
  var lr := if known then [] else [Rej(w + U("ledger"), U("names a ledger that was not supplied in available_funds, so its pool is zero"), OStr(ledger))];
  var due := Prop(s, U("amount_due_minor_units"));
  var claim := Minor(if due.Some? then due else Prop(s, U("amount_minor_units")), w + U("amount_due_minor_units"));
  var capRaw := Prop(s, U("cap_minor_units"));
  var hasCap := capRaw.Some? && !capRaw.v.JNull?;
  var cap := if hasCap then Minor(capRaw, w + U("cap_minor_units")) else Amt(0, [], false);
  var capApplied := hasCap && cap.v < claim.v;
  var dueV := if capApplied then cap.v else claim.v;
  var sup := Suppressor(ts, id);
  var before := if known then r.ledgers[k].pool else 0;
  var payable := if dueV > 0 then dueV else 0;
  var paid := Allocate(payable, before, sup.By?);
  var src := if Prop(s, U("amount_source")) == Some(JStr(U("asserted"))) then U("asserted") else U("recomputed");
  var step := Step(id, Str(Prop(s, U("label")), id), Str(Prop(s, U("basis")), U("Declared by the caller from the transaction documents.")), ledger, known, i + 1, src,
    claim.v, hasCap, cap.v, capApplied, payable, before, paid, if sup.By? then 0 else payable - paid, sup);
  Run(r.steps + [step], if known then r.ledgers[k := Ledger(ledger, r.ledgers[k].opening, before - paid)] else r.ledgers,
    r.rej + lr + claim.rej + cap.rej, r.threw || claim.threw || cap.threw, r.outside || ProtoName(id) || ProtoName(ledger))
}
function Ladder(a: seq<J>, i: nat, ts: seq<Test>, r: Run, default: str): Run
  requires i <= |a|
  decreases |a| - i
{
  if i == |a| then r else Ladder(a, i + 1, ts, OneStep(a[i], i, ts, r, default), default)
}

// ---- comparison with asserted allocations ----

function FirstStep(steps: seq<Step>, id: str): int decreases |steps| { if |steps| == 0 then -1 else if steps[0].id == id then 0 else var r := FirstStep(steps[1..], id); if r < 0 then -1 else r + 1 }
datatype Rows = Rows(diff: seq<Diff>, seen: seq<str>, rej: seq<Rej>, threw: bool)
function Asserted(a: seq<J>, i: nat, steps: seq<Step>, acc: Rows): Rows
  requires i <= |a|
  decreases |a| - i
{
  if i == |a| then acc else
    var x := Some(a[i]);
    var id := Str(Prop(x, U("step_id")), U("ASSERTED-") + IntStr(i + 1));
    var am := Prop(x, U("amount_minor_units"));
    var m := Minor(if am.Some? then am else Prop(x, U("paid_minor_units")), U("asserted_allocations[") + IntStr(i) + U("].amount_minor_units"));
    var k := FirstStep(steps, id);
    var d := if 0 <= k < |steps| then Diff(id, true, steps[k].paid, m.v, true) else Diff(id, false, 0, m.v, true);
    Asserted(a, i + 1, steps, Rows(acc.diff + [d], acc.seen + [id], acc.rej + m.rej, acc.threw || m.threw))
}
function Unnamed(steps: seq<Step>, seen: seq<str>): seq<Diff> decreases |steps| {
  if |steps| == 0 then [] else (if steps[0].id in seen then [] else [Diff(steps[0].id, true, steps[0].paid, 0, false)]) + Unnamed(steps[1..], seen)
}
predicate Comparable(d: Diff) { d.inLadder && d.hasAsserted }
predicate Agrees(d: Diff) { Comparable(d) && d.recomputed == d.asserted }

// ---- totals ----

function SumOpening(l: seq<Ledger>): int decreases |l| { if |l| == 0 then 0 else l[0].opening + SumOpening(l[1..]) }
function SumPool(l: seq<Ledger>): int decreases |l| { if |l| == 0 then 0 else l[0].pool + SumPool(l[1..]) }
function SumPaid(s: seq<Step>): int decreases |s| { if |s| == 0 then 0 else s[0].paid + SumPaid(s[1..]) }
function SumShort(s: seq<Step>): int decreases |s| { if |s| == 0 then 0 else s[0].shortfall + SumShort(s[1..]) }
function SumPayable(s: seq<Step>): int decreases |s| { if |s| == 0 then 0 else (if s[0].sup.By? then 0 else s[0].payable) + SumPayable(s[1..]) }
function CountAsserted(s: seq<Step>): nat decreases |s| { if |s| == 0 then 0 else (if s[0].source == U("asserted") then 1 else 0) + CountAsserted(s[1..]) }
function FirstShort(s: seq<Step>): O decreases |s| { if |s| == 0 then ONull else if s[0].shortfall > 0 then OStr(s[0].id) else FirstShort(s[1..]) }

datatype Core = Core(period: str, currency: str, deal: str, ladderRef: Ref, ledgers: seq<Ledger>, available: int, steps: seq<Step>, tests: seq<Test>,
  firstUnfunded: O, paid: int, shortfall: int, residual: int, asserted: nat, state: str, diff: seq<Diff>, rejected: seq<Rej>, flags: seq<str>)
datatype Out = Threw | Outside | Result(c: Core)

function RefOf(pp: Opt): Ref {
  var r := Prop(pp, U("ladder_ref"));
  var u := U("UNSTATED");
  Ref(Str(Prop(r, U("document_ref")), u), Str(Prop(r, U("section_ref")), u), Str(Prop(r, U("version")), u), Str(Prop(r, U("dated")), u), r.Some? && !r.v.JNull?)
}
function Failed(t: seq<Test>): bool { exists i | 0 <= i < |t| :: t[i].outcome == U("fail") }
function Undetermined(t: seq<Test>): bool { exists i | 0 <= i < |t| :: t[i].outcome == U("undetermined") }
function State(assertedSupplied: bool, diff: seq<Diff>): str {
  if !assertedSupplied then U("recompute_only")
  else if (forall i | 0 <= i < |diff| :: Agrees(diff[i])) && (exists i | 0 <= i < |diff| :: Comparable(diff[i])) then U("matches") else U("differs")
}
function Flags(state: str, failed: bool, shortfall: int, undetermined: bool, asserted: nat, refSupplied: bool, nsteps: nat, available: int, nrej: nat): seq<str> {
  [U("WFALL_RECOMPUTED")]
  + [if state == U("recompute_only") then U("WFALL_RECOMPUTE_ONLY") else if state == U("matches") then U("WFALL_MATCHES") else U("WFALL_DIFFERS")]
  + (if failed then [U("WFALL_TEST_BREACH")] else []) + (if shortfall > 0 then [U("WFALL_SHORTFALL")] else [])
  + (if shortfall > 0 || failed || state == U("differs") then [U("ESCALATION_RAISED")] else [])
  + (if undetermined then [U("WFALL_TEST_UNDETERMINED")] else []) + (if asserted > 0 then [U("WFALL_ASSERTED_STEP_PRESENT")] else [])
  + (if !refSupplied then [U("WFALL_LADDER_REF_ABSENT")] else []) + (if nsteps == 0 then [U("WFALL_LADDER_EMPTY")] else [])
  + (if available == 0 then [U("WFALL_NO_AVAILABLE_FUNDS")] else []) + (if nrej > 0 then [U("WFALL_INPUTS_REJECTED")] else [])
}

function Params(pp: Opt): Opt { if Truthy(pp) then pp else Some(JObj([])) }
function TestsOf(pp: Opt): Tests { ReadTests(Arr(Prop(Params(pp), U("tests"))), 0, Tests([], [], false)) }
function RunOf(pp: Opt): Run {
  var f := AllFunds(Params(pp));
  var t := TestsOf(pp);
  Ladder(Arr(Prop(Params(pp), U("priority_ladder"))), 0, t.tests, Run([], f.ledgers, f.rej + t.rej, f.threw || t.threw, f.outside), if |f.ledgers| > 0 then f.ledgers[0].name else [])
}
predicate HasAsserted(pp: Opt) { var a := Prop(Params(pp), U("asserted_allocations")); a.Some? && !a.v.JNull? }
function RowsOf(pp: Opt): Rows {
  var run := RunOf(pp);
  if HasAsserted(pp) then Asserted(Arr(Prop(Params(pp), U("asserted_allocations"))), 0, run.steps, Rows([], [], run.rej, run.threw))
  else Rows([], [], run.rej, run.threw)
}
// upper is String.prototype.toUpperCase, a parameter.
function Compute(pp: Opt, upper: str -> str): Out {
  var p := Params(pp);
  var run := RunOf(pp);
  var rows := RowsOf(pp);
  if rows.threw then Threw else if run.outside then Outside else
  var f := AllFunds(p);
  var t := TestsOf(pp);
  var diff := if HasAsserted(pp) then rows.diff + Unnamed(run.steps, rows.seen) else [];
  var state := State(HasAsserted(pp), diff);
  var available := SumOpening(f.ledgers);
  var shortfall := SumShort(run.steps);
  var cur := Prop(p, U("currency"));
  var asserted := CountAsserted(run.steps);
  Result(Core(Str(Prop(p, U("period_label")), U("UNSTATED")), if NonEmpty(cur) then upper(Trim(cur.v.s)) else U("EUR"), Str(Prop(p, U("deal_ref")), U("UNSTATED")),
    RefOf(p), run.ledgers, available, run.steps, t.tests, FirstShort(run.steps), SumPaid(run.steps), shortfall, SumPool(run.ledgers), asserted, state, diff, rows.rej,
    Flags(state, Failed(t.tests), shortfall, Undetermined(t.tests), asserted, RefOf(p).supplied, |run.steps|, available, |rows.rej|)))
}

// ---- Specification ----

predicate Unique(l: seq<Ledger>) { forall i, j | 0 <= i < j < |l| :: l[i].name != l[j].name }
predicate Untouched(l: seq<Ledger>) { forall i | 0 <= i < |l| :: l[i].pool == l[i].opening }
function PaidFrom(s: seq<Step>, name: str): int decreases |s| { if |s| == 0 then 0 else (if s[0].ledger == name then s[0].paid else 0) + PaidFrom(s[1..], name) }
predicate ListedBy(ts: seq<Test>, id: str) { exists i | 0 <= i < |ts| :: ts[i].applied && id in ts[i].ids }
predicate StepOK(s: Step, ts: seq<Test>) {
  s.payable >= 0 && 0 <= s.paid <= s.payable && s.shortfall >= 0
  && (s.sup.By? <==> ListedBy(ts, s.id))
  && (s.sup.By? ==> s.paid == 0 && s.shortfall == 0)
  && (!s.sup.By? ==> s.paid + s.shortfall == s.payable && s.paid == (if s.before < s.payable then (if s.before > 0 then s.before else 0) else s.payable))
  && (!s.known ==> s.paid == 0)
  && s.payable == (var due := if s.hasCap && s.capV < s.claim then s.capV else s.claim; if due > 0 then due else 0)
}
ghost predicate Inv(r: Run, ts: seq<Test>) {
  Unique(r.ledgers)
  && (forall j | 0 <= j < |r.ledgers| :: r.ledgers[j].pool == r.ledgers[j].opening - PaidFrom(r.steps, r.ledgers[j].name))
  && SumPool(r.ledgers) == SumOpening(r.ledgers) - SumPaid(r.steps)
  && SumPaid(r.steps) + SumShort(r.steps) == SumPayable(r.steps)
  && (forall i | 0 <= i < |r.steps| :: StepOK(r.steps[i], ts))
}

lemma LookupOK(l: seq<Ledger>, name: str)
  ensures var k := Lookup(l, name); (k == -1 && forall i | 0 <= i < |l| :: l[i].name != name) || (0 <= k < |l| && l[k].name == name)
  decreases |l|
{
  if |l| > 0 && l[0].name != name { LookupOK(l[1..], name); assert forall i | 1 <= i < |l| :: l[i] == l[1..][i - 1]; }
}
lemma SuppressorOK(ts: seq<Test>, id: str)
  ensures Suppressor(ts, id).By? <==> ListedBy(ts, id)
  decreases |ts|
{
  if |ts| > 0 {
    SuppressorOK(ts[1..], id);
    assert forall i | 1 <= i < |ts| :: ts[i] == ts[1..][i - 1];
    if ListedBy(ts[1..], id) { var i :| 0 <= i < |ts[1..]| && ts[1..][i].applied && id in ts[1..][i].ids; assert ts[i + 1] == ts[1..][i]; }
  }
}
lemma Snoc(s: seq<Step>, x: Step, name: str)
  ensures SumPaid(s + [x]) == SumPaid(s) + x.paid
  ensures SumShort(s + [x]) == SumShort(s) + x.shortfall
  ensures SumPayable(s + [x]) == SumPayable(s) + (if x.sup.By? then 0 else x.payable)
  ensures PaidFrom(s + [x], name) == PaidFrom(s, name) + (if x.ledger == name then x.paid else 0)
  decreases |s|
{
  if |s| == 0 { assert s + [x] == [x]; } else { assert (s + [x])[1..] == s[1..] + [x]; Snoc(s[1..], x, name); }
}
lemma PoolUpdate(l: seq<Ledger>, k: int, x: Ledger)
  requires 0 <= k < |l| && x.opening == l[k].opening
  ensures SumPool(l[k := x]) == SumPool(l) - l[k].pool + x.pool
  ensures SumOpening(l[k := x]) == SumOpening(l)
  decreases |l|
{
  if k == 0 { assert l[k := x][1..] == l[1..]; } else { assert l[k := x][1..] == l[1..][k - 1 := x]; PoolUpdate(l[1..], k - 1, x); }
}
lemma StepInv(raw: J, i: nat, ts: seq<Test>, r: Run, default: str)
  requires Inv(r, ts)
  ensures var n := OneStep(raw, i, ts, r, default); Inv(n, ts) && |n.steps| == |r.steps| + 1 && SumOpening(n.ledgers) == SumOpening(r.ledgers)
{
  var n := OneStep(raw, i, ts, r, default);
  var x := n.steps[|r.steps|];
  assert n.steps == r.steps + [x];
  LookupOK(r.ledgers, x.ledger);
  SuppressorOK(ts, x.id);
  assert StepOK(x, ts);
  Snoc(r.steps, x, []);
  var k := Lookup(r.ledgers, x.ledger);
  if x.known {
    var nl := Ledger(x.ledger, r.ledgers[k].opening, x.before - x.paid);
    assert n.ledgers == r.ledgers[k := nl];
    PoolUpdate(r.ledgers, k, nl);
  } else {
    assert n.ledgers == r.ledgers;
  }
  forall j | 0 <= j < |n.ledgers|
    ensures n.ledgers[j].pool == n.ledgers[j].opening - PaidFrom(n.steps, n.ledgers[j].name)
  {
    Snoc(r.steps, x, n.ledgers[j].name);
  }
}
lemma LadderInv(a: seq<J>, i: nat, ts: seq<Test>, r: Run, default: str)
  requires i <= |a| && Inv(r, ts)
  ensures var n := Ladder(a, i, ts, r, default); Inv(n, ts) && |n.steps| == |r.steps| + |a| - i && SumOpening(n.ledgers) == SumOpening(r.ledgers)
  decreases |a| - i
{
  if i < |a| { StepInv(a[i], i, ts, r, default); LadderInv(a, i + 1, ts, OneStep(a[i], i, ts, r, default), default); }
}
lemma AddOK(l: seq<Ledger>, name: str, amount: int)
  requires Unique(l) && Untouched(l)
  ensures Unique(AddFunds(l, name, amount)) && Untouched(AddFunds(l, name, amount))
  ensures SumOpening(AddFunds(l, name, amount)) == SumOpening(l) + amount
{
  LookupOK(l, name);
  var k := Lookup(l, name);
  if 0 <= k < |l| {
    PoolUpdate2(l, k, Ledger(name, l[k].pool + amount, l[k].pool + amount));
  } else {
    OpenSnoc(l, Ledger(name, amount, amount));
  }
}
lemma PoolUpdate2(l: seq<Ledger>, k: int, x: Ledger)
  requires 0 <= k < |l|
  ensures SumOpening(l[k := x]) == SumOpening(l) - l[k].opening + x.opening
  decreases |l|
{
  if k == 0 { assert l[k := x][1..] == l[1..]; } else { assert l[k := x][1..] == l[1..][k - 1 := x]; PoolUpdate2(l[1..], k - 1, x); }
}
lemma OpenSnoc(l: seq<Ledger>, x: Ledger)
  ensures SumOpening(l + [x]) == SumOpening(l) + x.opening
  decreases |l|
{
  if |l| == 0 { assert l + [x] == [x]; } else { assert (l + [x])[1..] == l[1..] + [x]; OpenSnoc(l[1..], x); }
}
lemma FundsOK(f: seq<J>, i: nat, acc: Funds)
  requires i <= |f| && Unique(acc.ledgers) && Untouched(acc.ledgers)
  ensures var r := ReadFunds(f, i, acc); Unique(r.ledgers) && Untouched(r.ledgers)
  decreases |f| - i
{
  if i < |f| {
    var x := Some(f[i]);
    var name := Str(Prop(x, U("ledger")), U("LEDGER-") + IntStr(i + 1));
    var am := Prop(x, U("amount_minor_units"));
    var a := Minor(if am.Some? then am else Prop(x, U("amount")), U("available_funds[") + IntStr(i) + U("].amount_minor_units"));
    AddOK(acc.ledgers, name, a.v);
    FundsOK(f, i + 1, Funds(AddFunds(acc.ledgers, name, a.v), acc.rej + a.rej, acc.threw || a.threw, acc.outside || ProtoName(name)));
  }
}
lemma SameSums(l: seq<Ledger>)
  requires Untouched(l)
  ensures SumPool(l) == SumOpening(l)
  decreases |l|
{
  if |l| > 0 { SameSums(l[1..]); }
}
lemma AllFundsOK(pp: Opt)
  ensures var r := AllFunds(pp); Unique(r.ledgers) && Untouched(r.ledgers) && SumPool(r.ledgers) == SumOpening(r.ledgers)
{
  var f := Arr(Prop(pp, U("available_funds")));
  FundsOK(f, 0, Funds([], [], false, false));
  SameSums(AllFunds(pp).ledgers);
}
lemma RunOK(pp: Opt)
  ensures Inv(RunOf(pp), TestsOf(pp).tests)
  ensures |RunOf(pp).steps| == |Arr(Prop(Params(pp), U("priority_ladder")))| && SumOpening(RunOf(pp).ledgers) == SumOpening(AllFunds(Params(pp)).ledgers)
{
  var f := AllFunds(Params(pp));
  var t := TestsOf(pp);
  AllFundsOK(Params(pp));
  var start := Run([], f.ledgers, f.rej + t.rej, f.threw || t.threw, f.outside);
  assert Inv(start, t.tests);
  LadderInv(Arr(Prop(Params(pp), U("priority_ladder"))), 0, t.tests, start, if |f.ledgers| > 0 then f.ledgers[0].name else []);
}
lemma FirstShortOK(s: seq<Step>)
  requires forall i | 0 <= i < |s| :: s[i].shortfall >= 0
  ensures FirstShort(s) == ONull <==> forall i | 0 <= i < |s| :: s[i].shortfall == 0
  ensures SumShort(s) == 0 <==> FirstShort(s) == ONull
  ensures SumShort(s) >= 0
  decreases |s|
{
  if |s| > 0 { FirstShortOK(s[1..]); assert forall i | 1 <= i < |s| :: s[i] == s[1..][i - 1]; }
}
lemma TestsOK(a: seq<J>, i: nat, acc: Tests)
  requires i <= |a|
  requires forall k | 0 <= k < |acc.tests| :: acc.tests[k].applied ==> acc.tests[k].outcome == U("fail") && acc.tests[k].declared
  ensures var r := ReadTests(a, i, acc); |r.tests| == |acc.tests| + |a| - i && forall k | 0 <= k < |r.tests| :: r.tests[k].applied ==> r.tests[k].outcome == U("fail") && r.tests[k].declared
  decreases |a| - i
{
  if i < |a| {
    var r := OneTest(a[i], i);
    assert r.t.applied ==> r.t.outcome == U("fail") && r.t.declared;
    TestsOK(a, i + 1, Tests(acc.tests + [r.t], acc.rej + r.rej, acc.threw || r.threw));
  }
}

// A test's outcome, stated on exact ratios: the sign correction is equivalent to comparing the two quotients.
predicate CompareReal(l: real, r: real, c: str) {
  if c == U("gte") then l >= r else if c == U("gt") then l > r else if c == U("lte") then l <= r else if c == U("lt") then l < r else l == r
}
ghost predicate OutcomeOK(t: Test) {
  (t.comparator.ONull? ==> t.outcome == U("undetermined") && !t.applied)
  && (t.comparator.OStr? && t.measured.Amount? && t.threshold.Amount? ==> t.outcome == (if Compare(t.measured.v, t.threshold.v, t.comparator.s) then U("pass") else U("fail")))
  && (t.comparator.OStr? && t.measured.Ratio? && t.threshold.Ratio? ==>
    if t.measured.den == 0 || t.threshold.den == 0 then t.outcome == U("undetermined")
    else t.outcome == (if CompareReal(t.measured.num as real / t.measured.den as real, t.threshold.num as real / t.threshold.den as real, t.comparator.s) then U("pass") else U("fail")))
}
lemma Scale(a: real, b: real, m: real)
  requires m > 0.0
  ensures a >= b <==> a * m >= b * m
  ensures a > b <==> a * m > b * m
  ensures a == b <==> a * m == b * m
{ }
lemma Cross(mn: int, md: int, tn: int, td: int, c: str)
  requires md != 0 && td != 0
  ensures var flip := (md < 0) != (td < 0);
    Compare(if flip then tn * md else mn * td, if flip then mn * td else tn * md, c) == CompareReal(mn as real / md as real, tn as real / td as real, c)
{
  var a := mn as real / md as real;
  var b := tn as real / td as real;
  var p := md as real * td as real;
  assert a * p == (mn * td) as real by { assert a * md as real == mn as real; }
  assert b * p == (tn * md) as real by { assert b * td as real == tn as real; }
  if (md < 0) != (td < 0) {
    assert -p > 0.0;
    Scale(a, b, -p);
    assert a * (-p) == -((mn * td) as real) && b * (-p) == -((tn * md) as real);
  } else {
    assert p > 0.0;
    Scale(a, b, p);
  }
}
lemma OneOutcome(raw: J, i: nat)
  ensures OutcomeOK(OneTest(raw, i).t)
{
  var t := OneTest(raw, i).t;
  if t.comparator.OStr? && t.measured.Ratio? && t.threshold.Ratio? && t.measured.den != 0 && t.threshold.den != 0 {
    Cross(t.measured.num, t.measured.den, t.threshold.num, t.threshold.den, t.comparator.s);
  }
}
lemma OutcomesOK(a: seq<J>, i: nat, acc: Tests)
  requires i <= |a|
  requires forall k | 0 <= k < |acc.tests| :: OutcomeOK(acc.tests[k])
  ensures var r := ReadTests(a, i, acc); forall k | 0 <= k < |r.tests| :: OutcomeOK(r.tests[k])
  decreases |a| - i
{
  if i < |a| {
    var r := OneTest(a[i], i);
    OneOutcome(a[i], i);
    OutcomesOK(a, i + 1, Tests(acc.tests + [r.t], acc.rej + r.rej, acc.threw || r.threw));
  }
}
// A row from the asserted list is compared with the first step of that id. A row without an asserted figure is a ladder step.
opaque ghost predicate RowOK(d: Diff, steps: seq<Step>) {
  var k := FirstStep(steps, d.id);
  if d.hasAsserted then (d.inLadder <==> 0 <= k < |steps|) && (d.inLadder ==> d.recomputed == steps[k].paid)
  else d.inLadder && exists i | 0 <= i < |steps| :: steps[i].id == d.id && steps[i].paid == d.recomputed
}
lemma FirstStepOK(s: seq<Step>, id: str)
  ensures var k := FirstStep(s, id); (k == -1 && forall i | 0 <= i < |s| :: s[i].id != id) || (0 <= k < |s| && s[k].id == id)
  decreases |s|
{
  if |s| > 0 && s[0].id != id { FirstStepOK(s[1..], id); assert forall i | 1 <= i < |s| :: s[i] == s[1..][i - 1]; }
}
lemma RowsOK(a: seq<J>, i: nat, steps: seq<Step>, acc: Rows)
  requires i <= |a|
  requires forall k | 0 <= k < |acc.diff| :: RowOK(acc.diff[k], steps)
  ensures var r := Asserted(a, i, steps, acc); forall k | 0 <= k < |r.diff| :: RowOK(r.diff[k], steps)
  decreases |a| - i
{
  if i < |a| {
    var x := Some(a[i]);
    var id := Str(Prop(x, U("step_id")), U("ASSERTED-") + IntStr(i + 1));
    var am := Prop(x, U("amount_minor_units"));
    var m := Minor(if am.Some? then am else Prop(x, U("paid_minor_units")), U("asserted_allocations[") + IntStr(i) + U("].amount_minor_units"));
    var k := FirstStep(steps, id);
    var d := if 0 <= k < |steps| then Diff(id, true, steps[k].paid, m.v, true) else Diff(id, false, 0, m.v, true);
    FirstStepOK(steps, id);
    assert RowOK(d, steps) by { reveal RowOK(); }
    RowsOK(a, i + 1, steps, Rows(acc.diff + [d], acc.seen + [id], acc.rej + m.rej, acc.threw || m.threw));
  }
}
// Every step of the ladder is named by some row, unless an asserted row already used its id.
lemma UnnamedOK(all: seq<Step>, s: seq<Step>, seen: seq<str>)
  requires forall i | 0 <= i < |s| :: s[i] in all
  ensures var u := Unnamed(s, seen); (forall k | 0 <= k < |u| :: RowOK(u[k], all) && !u[k].hasAsserted) && forall i | 0 <= i < |s| :: s[i].id !in seen ==> exists k | 0 <= k < |u| :: u[k].id == s[i].id
  decreases |s|
{
  if |s| > 0 {
    UnnamedOK(all, s[1..], seen);
    var u := Unnamed(s, seen);
    var v := Unnamed(s[1..], seen);
    var h := if s[0].id in seen then [] else [Diff(s[0].id, true, s[0].paid, 0, false)];
    assert u == h + v;
    assert s[0] in all;
    var w :| 0 <= w < |all| && all[w] == s[0];
    forall k | 0 <= k < |u| ensures RowOK(u[k], all) && !u[k].hasAsserted {
      if k < |h| {
        assert u[k] == h[0] == Diff(s[0].id, true, s[0].paid, 0, false);
        assert all[w].id == u[k].id && all[w].paid == u[k].recomputed;
        reveal RowOK();
      } else { assert u[k] == v[k - |h|]; }
    }
    forall i | 0 <= i < |s| && s[i].id !in seen ensures exists k | 0 <= k < |u| :: u[k].id == s[i].id {
      if i == 0 { assert u[0].id == s[0].id; }
      else { assert s[i] == s[1..][i - 1]; var k :| 0 <= k < |v| && v[k].id == s[i].id; assert u[|h| + k] == v[k]; }
    }
  }
}
ghost predicate FlagsOK(c: Core) {
  (U("WFALL_SHORTFALL") in c.flags <==> c.shortfall > 0)
  && (U("WFALL_TEST_BREACH") in c.flags <==> exists i | 0 <= i < |c.tests| :: c.tests[i].outcome == U("fail"))
}
lemma FlagsLemma(state: str, failed: bool, shortfall: int, undetermined: bool, asserted: nat, refSupplied: bool, nsteps: nat, available: int, nrej: nat)
  ensures var f := Flags(state, failed, shortfall, undetermined, asserted, refSupplied, nsteps, available, nrej); (U("WFALL_SHORTFALL") in f <==> shortfall > 0) && (U("WFALL_TEST_BREACH") in f <==> failed)
{
  var a := U("WFALL_SHORTFALL"); var b := U("WFALL_TEST_BREACH");
  assert |a| == 15 && |b| == 17;
  assert |U("WFALL_RECOMPUTED")| == 16 && |U("WFALL_RECOMPUTE_ONLY")| == 20 && |U("WFALL_MATCHES")| == 13 && |U("WFALL_DIFFERS")| == 13;
  assert |U("ESCALATION_RAISED")| == 17 && |U("WFALL_TEST_UNDETERMINED")| == 23 && |U("WFALL_ASSERTED_STEP_PRESENT")| == 27;
  assert |U("WFALL_LADDER_REF_ABSENT")| == 23 && |U("WFALL_LADDER_EMPTY")| == 18 && |U("WFALL_NO_AVAILABLE_FUNDS")| == 24 && |U("WFALL_INPUTS_REJECTED")| == 21;
  assert U("ESCALATION_RAISED")[0] != b[0];
}

lemma DiffProps(pp: Opt)
  requires HasAsserted(pp)
  ensures var steps := RunOf(pp).steps; var d := RowsOf(pp).diff + Unnamed(steps, RowsOf(pp).seen);
    (forall k | 0 <= k < |d| :: RowOK(d[k], steps)) && forall i | 0 <= i < |steps| :: exists k | 0 <= k < |d| :: d[k].id == steps[i].id
{
  var run := RunOf(pp);
  var steps := run.steps;
  var a := Arr(Prop(Params(pp), U("asserted_allocations")));
  var start := Rows([], [], run.rej, run.threw);
  RowsOK(a, 0, steps, start);
  SeenOK(a, 0, steps, start);
  var rows := RowsOf(pp);
  var u := Unnamed(steps, rows.seen);
  var d := rows.diff + u;
  assert forall i | 0 <= i < |steps| :: steps[i] in steps;
  UnnamedOK(steps, steps, rows.seen);
  assert forall i | 0 <= i < |steps| :: steps[i] in steps;
  assert forall k | 0 <= k < |d| :: d[k] == if k < |rows.diff| then rows.diff[k] else u[k - |rows.diff|];
  forall i | 0 <= i < |steps| ensures exists k | 0 <= k < |d| :: d[k].id == steps[i].id {
    if steps[i].id in rows.seen {
      var j :| 0 <= j < |rows.seen| && rows.seen[j] == steps[i].id;
      assert d[j].id == steps[i].id;
    } else {
      var k :| 0 <= k < |u| && u[k].id == steps[i].id;
      assert d[|rows.diff| + k] == u[k];
    }
  }
}
lemma SeenOK(a: seq<J>, i: nat, steps: seq<Step>, acc: Rows)
  requires i <= |a|
  requires |acc.seen| == |acc.diff| && forall k | 0 <= k < |acc.diff| :: acc.seen[k] == acc.diff[k].id
  ensures var r := Asserted(a, i, steps, acc); |r.seen| == |r.diff| && forall k | 0 <= k < |r.diff| :: r.seen[k] == r.diff[k].id
  decreases |a| - i
{
  if i < |a| {
    var x := Some(a[i]);
    var id := Str(Prop(x, U("step_id")), U("ASSERTED-") + IntStr(i + 1));
    var am := Prop(x, U("amount_minor_units"));
    var m := Minor(if am.Some? then am else Prop(x, U("paid_minor_units")), U("asserted_allocations[") + IntStr(i) + U("].amount_minor_units"));
    var k := FirstStep(steps, id);
    var d := if 0 <= k < |steps| then Diff(id, true, steps[k].paid, m.v, true) else Diff(id, false, 0, m.v, true);
    SeenOK(a, i + 1, steps, Rows(acc.diff + [d], acc.seen + [id], acc.rej + m.rej, acc.threw || m.threw));
  }
}
method TwinCompute(pp: Opt, upper: str -> str) returns (o: Out)
  ensures o.Threw? <==> RowsOf(pp).threw
  ensures o.Result? ==> |o.c.steps| == |Arr(Prop(Params(pp), U("priority_ladder")))|
  ensures o.Result? ==> forall i | 0 <= i < |o.c.steps| :: StepOK(o.c.steps[i], o.c.tests)
  ensures o.Result? ==> forall k | 0 <= k < |o.c.tests| :: o.c.tests[k].applied ==> o.c.tests[k].outcome == U("fail") && o.c.tests[k].declared
  ensures o.Result? ==> Unique(o.c.ledgers)
  ensures o.Result? ==> forall j | 0 <= j < |o.c.ledgers| :: o.c.ledgers[j].pool == o.c.ledgers[j].opening - PaidFrom(o.c.steps, o.c.ledgers[j].name)
  ensures o.Result? ==> o.c.available == SumOpening(o.c.ledgers) && o.c.residual == o.c.available - o.c.paid
  ensures o.Result? ==> o.c.paid == SumPaid(o.c.steps) && o.c.shortfall == SumShort(o.c.steps) && o.c.paid + o.c.shortfall == SumPayable(o.c.steps)
  ensures o.Result? ==> o.c.shortfall >= 0 && (o.c.firstUnfunded == ONull <==> forall i | 0 <= i < |o.c.steps| :: o.c.steps[i].shortfall == 0)
  ensures o.Result? ==> (o.c.shortfall == 0 <==> o.c.firstUnfunded == ONull)
  ensures o.Result? ==> (o.c.state == U("recompute_only") <==> !HasAsserted(pp))
  ensures o.Result? ==> (o.c.state == U("matches") <==> HasAsserted(pp) && (forall i | 0 <= i < |o.c.diff| :: Agrees(o.c.diff[i])) && exists i | 0 <= i < |o.c.diff| :: Comparable(o.c.diff[i]))
  ensures o.Result? ==> forall k | 0 <= k < |o.c.tests| :: OutcomeOK(o.c.tests[k])
  ensures o.Result? ==> forall k | 0 <= k < |o.c.diff| :: RowOK(o.c.diff[k], o.c.steps)
  ensures o.Result? && HasAsserted(pp) ==> forall i | 0 <= i < |o.c.steps| :: exists k | 0 <= k < |o.c.diff| :: o.c.diff[k].id == o.c.steps[i].id
  ensures o.Result? ==> FlagsOK(o.c)
{
  o := Compute(pp, upper);
  if o.Result? {
    RunOK(pp);
    var t := TestsOf(pp);
    TestsOK(Arr(Prop(Params(pp), U("tests"))), 0, Tests([], [], false));
    FirstShortOK(RunOf(pp).steps);
    assert |U("recompute_only")| == 14 && |U("matches")| == 7 && |U("differs")| == 7;
    assert U("matches")[0] == 109 && U("differs")[0] == 100;
    OutcomesOK(Arr(Prop(Params(pp), U("tests"))), 0, Tests([], [], false));
    if HasAsserted(pp) { DiffProps(pp); }
    var c := o.c;
    FlagsLemma(c.state, Failed(c.tests), c.shortfall, Undetermined(c.tests), c.asserted, c.ladderRef.supplied, |c.steps|, c.available, |c.rejected|);
  }
}

// ---- Rendering to the tool's output shape (pinned by the comparison, not by a property) ----

function Disp(m: int): str {
  var a := if m < 0 then -m else m;
  var frac := a % 100;
  (if m < 0 then [45] else []) + NatStr(a / 100) + [46, 48 + frac / 10, 48 + frac % 10]
}
function F(k: string, v: O): (str, O) { (U(k), v) }
function S(s: str): O { OStr(s) }
function Money(k: string, m: int): seq<(str, O)> { [(U(k + "_minor_units"), OInt(m)), (U(k + "_display"), S(Disp(m)))] }
function MeasO(m: Meas): O {
  match m
  case NoMeas => ONull
  case Amount(v) => OObj([F("form", S(U("amount"))), F("amount_minor_units", OInt(v)), F("amount_display", S(Disp(v)))])
  case Ratio(n, d) => OObj([F("form", S(U("ratio"))), F("numerator", OInt(n)), F("denominator", OInt(d))])
}
function TestO(t: Test): O {
  OObj([F("test_id", S(t.id)), F("label", S(t.lbl)), F("basis", S(t.basis)), F("comparator", t.comparator), F("measured", MeasO(t.measured)),
    F("threshold", MeasO(t.threshold)), F("outcome", S(t.outcome)), F("divert_declared", OBool(t.declared)), F("divert_applied", OBool(t.applied)),
    F("suppress_step_ids", OArr(seq(|t.ids|, i requires 0 <= i < |t.ids| => OStr(t.ids[i])))), F("divert_description", S(t.description))])
}
function StepO(s: Step): O {
  OObj([F("step_id", S(s.id)), F("label", S(s.lbl)), F("basis", S(s.basis)), F("ledger", S(s.ledger)), F("ledger_supplied", OBool(s.known)),
      F("position", OInt(s.position)), F("amount_source", S(s.source))]
    + Money("claim", s.claim)
    + [F("cap_minor_units", if s.hasCap then OInt(s.capV) else ONull), F("cap_display", if s.hasCap then S(Disp(s.capV)) else ONull), F("cap_applied", OBool(s.capApplied))]
    + Money("due", s.payable) + Money("paid", s.paid) + Money("shortfall", s.shortfall)
    + [F("fully_paid", OBool(!s.sup.By? && s.shortfall == 0)), F("suppressed_by_test", if s.sup.By? then S(s.sup.test) else ONull)])
}
function DiffO(d: Diff, steps: seq<Step>): O {
  var diffv := d.recomputed - d.asserted;
  var c := d.inLadder && d.hasAsserted;
  OObj([F("step_id", S(d.id)), F("in_ladder", OBool(d.inLadder)),
    F("recomputed_minor_units", if d.inLadder then OInt(d.recomputed) else ONull), F("recomputed_display", if d.inLadder then S(Disp(d.recomputed)) else ONull),
    F("asserted_minor_units", if d.hasAsserted then OInt(d.asserted) else ONull), F("asserted_display", if d.hasAsserted then S(Disp(d.asserted)) else ONull),
    F("difference_minor_units", if c then OInt(diffv) else ONull), F("difference_display", if c then S(Disp(diffv)) else ONull), F("agrees", OBool(Agrees(d)))])
}
function LedgerO(l: Ledger): O { OObj([F("ledger", S(l.name))] + Money("opening", l.opening)) }
function ResidualO(l: Ledger): O { OObj([F("ledger", S(l.name))] + Money("opening", l.opening) + Money("residual", l.pool)) }
function RejO(r: Rej): O { OObj([F("where", S(r.where)), F("reason", S(r.reason)), F("supplied", r.supplied)]) }
function Render(c: Core): O {
  OObj([F("period_label", S(c.period)), F("deal_ref", S(c.deal)), F("currency", S(c.currency)), F("minor_unit_exponent", OInt(2)),
    F("ladder_ref", OObj([F("document_ref", S(c.ladderRef.document)), F("section_ref", S(c.ladderRef.section)), F("version", S(c.ladderRef.version)), F("dated", S(c.ladderRef.dated)), F("supplied", OBool(c.ladderRef.supplied))])),
    F("available_funds_by_ledger", OArr(MapO(LedgerO, c.ledgers)))]
    + Money("total_available", c.available)
    + [F("step_count", OInt(|c.steps|)), F("recomputed_step_count", OInt(|c.steps| - c.asserted)), F("asserted_step_count", OInt(c.asserted)),
      F("steps", OArr(MapO(StepO, c.steps))), F("first_unfunded_step", c.firstUnfunded)]
    + Money("total_paid", c.paid) + Money("total_shortfall", c.shortfall)
    + [F("residual_by_ledger", OArr(MapO(ResidualO, c.ledgers)))] + Money("residual", c.residual)
    + [F("test_results", OArr(MapO(TestO, c.tests))), F("comparison_state", S(c.state)),
      F("diff", OArr(seq(|c.diff|, i requires 0 <= i < |c.diff| => DiffO(c.diff[i], c.steps)))), F("rejected_inputs", OArr(MapO(RejO, c.rejected))),
      F("compliance_flags", OArr(seq(|c.flags|, i requires 0 <= i < |c.flags| => OStr(c.flags[i]))))])
}
method TwinComputeFull(pp: Opt, upper: str -> str) returns (threw: bool, outside: bool, o: O) {
  var r := TwinCompute(pp, upper);
  threw, outside, o := r.Threw?, r.Outside?, ONull;
  if r.Result? { o := Render(r.c); }
}

method AssertSpec(pp: Opt, upper: str -> str) {
  hide *;
  var o := TwinCompute(pp, upper);
  assert o.Threw? <==> RowsOf(pp).threw;
  assert o.Result? ==> |o.c.steps| == |Arr(Prop(Params(pp), U("priority_ladder")))|;
  assert o.Result? ==> forall i | 0 <= i < |o.c.steps| :: StepOK(o.c.steps[i], o.c.tests);
  assert o.Result? ==> forall k | 0 <= k < |o.c.tests| :: o.c.tests[k].applied ==> o.c.tests[k].outcome == U("fail") && o.c.tests[k].declared;
  assert o.Result? ==> Unique(o.c.ledgers);
  assert o.Result? ==> forall j | 0 <= j < |o.c.ledgers| :: o.c.ledgers[j].pool == o.c.ledgers[j].opening - PaidFrom(o.c.steps, o.c.ledgers[j].name);
  assert o.Result? ==> o.c.available == SumOpening(o.c.ledgers) && o.c.residual == o.c.available - o.c.paid;
  assert o.Result? ==> o.c.paid == SumPaid(o.c.steps) && o.c.shortfall == SumShort(o.c.steps) && o.c.paid + o.c.shortfall == SumPayable(o.c.steps);
  assert o.Result? ==> o.c.shortfall >= 0 && (o.c.firstUnfunded == ONull <==> forall i | 0 <= i < |o.c.steps| :: o.c.steps[i].shortfall == 0);
  assert o.Result? ==> (o.c.shortfall == 0 <==> o.c.firstUnfunded == ONull);
  assert o.Result? ==> (o.c.state == U("recompute_only") <==> !HasAsserted(pp));
  assert o.Result? ==> (o.c.state == U("matches") <==> HasAsserted(pp) && (forall i | 0 <= i < |o.c.diff| :: Agrees(o.c.diff[i])) && exists i | 0 <= i < |o.c.diff| :: Comparable(o.c.diff[i]));
  assert o.Result? ==> forall k | 0 <= k < |o.c.tests| :: OutcomeOK(o.c.tests[k]);
  assert o.Result? ==> forall k | 0 <= k < |o.c.diff| :: RowOK(o.c.diff[k], o.c.steps);
  assert o.Result? && HasAsserted(pp) ==> forall i | 0 <= i < |o.c.steps| :: exists k | 0 <= k < |o.c.diff| :: o.c.diff[k].id == o.c.steps[i].id;
  assert o.Result? ==> FlagsOK(o.c);
}

// ---- Witnesses ----

lemma WitnessAllocate()
  ensures Allocate(100, 250, false) == 100 && Allocate(100, 40, false) == 40 && Allocate(100, -5, false) == 0 && Allocate(100, 250, true) == 0
{ }
lemma WitnessCompare()
  ensures Compare(1, 1, U("gte")) && !Compare(1, 1, U("gt")) && Compare(1, 1, U("lte")) && !Compare(1, 1, U("lt")) && Compare(1, 1, U("eq"))
{
  assert U("gte") != U("gt") && U("lte")[0] != U("gte")[0] && U("eq")[0] != U("gte")[0] && U("lt")[0] != U("gt")[0];
}
lemma WitnessMinor()
  ensures Minor(Some(JNum(5.0, [53])), []) == Amt(5, [], false)
  ensures Minor(Some(JNum(0.5, [])), []).v == 0 && |Minor(Some(JNum(0.5, [])), []).rej| == 1
  ensures Minor(None, []).v == 0 && |Minor(None, []).rej| == 1
{ }
