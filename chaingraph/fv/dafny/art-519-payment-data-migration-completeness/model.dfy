// Dafny model of compute() for art-519-payment-data-migration-completeness.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Counts and amounts are exact integers. The kernel adds them as doubles, which is exact while every
// intermediate stays within 2^53; fits is false where that bound could be crossed (or where the model does not
// cover a text), and the driver refuses those inputs.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype R = R(where: seq<int>, reason: seq<int>, supplied: J)
datatype Ex = Ex(code: seq<int>, cnt: int, val: int, disp: seq<int>)
datatype Part = Part(lab: seq<int>, src: int, st: int, stD: seq<int>, tgt: int, tt: int, ttD: seq<int>, ex: seq<Ex>, exC: int, exV: int, exVD: seq<int>,
  expC: int, expV: int, expVD: seq<int>, cVar: int, vVar: int, vVarD: seq<int>, cOk: bool, vOk: bool, pOk: bool, sampled: bool, sSize: int, sDisc: int)
datatype Rule = Rule(field: seq<int>, desc: MText)
datatype Out = Out(fits: bool, mid: MText, asOf: MText, cur: seq<int>, tol: int, n: int, parts: seq<Part>, nVar: int, aCnt: int, aVal: int, aValD: seq<int>,
  aOk: bool, allOk: bool, incons: bool, rules: seq<Rule>, nObs: int, undecl: seq<seq<int>>, nSampled: int, discTotal: int, anySampled: bool, complete: bool,
  rej: seq<R>, rat: seq<seq<int>>, note: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
opaque function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const TWO53: int := 9007199254740992
const MAXSAFE: int := 9007199254740991
const NO_PARTS: seq<int> := U("No partitions were declared; there is nothing to reconcile.")
const RAT_LAST: seq<int> := U("This is a deterministic reconciliation over caller-declared source/target counts and control totals. It does not read the source or target dataset and is not a determination that any underlying data quality control has been met.")
const NOTE: seq<int> := U("Deterministic payment data migration completeness verifier over caller-declared per-partition source/target record counts and control totals, known exclusions with reasons, declared transformation rules, and observed changed fields. Checks per-partition and aggregate-vs-partition completeness (a reconciling aggregate over broken partitions is the finding), transformation coverage, and flags any partition verified by sampling only as a residual-risk statement rather than a completeness verdict. Never reads a source or target dataset.")
const T_INCONS: seq<int> := U(" individual partitions do not -- this is the failure the aggregate alone conceals.")
const T_SAMPLED: seq<int> := U(" discrepancy(ies) found in-sample) -- this is a residual-risk statement, not a completeness verdict, and suppresses MIGR_COMPLETE for the migration as a whole.")

// ---- JSON field access: pp || {} and (x && typeof x === 'object' ? x : {}); arrays have none of these fields. ----
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
function FieldJ(j: J, key: seq<int>): Opt { if j.JObj? then LookupPairs(j.o, key) else None }
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? then FieldJ(pp.v, key) else None }
function ListOf(o: Opt): seq<J> { if o.Some? && o.v.JArr? then o.v.a else [] }

// ---- Text ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
// isNonEmptyString(v) ? v.trim() : dflt
function Txt(o: Opt, dflt: seq<int>): seq<int> { if o.Some? && o.v.JStr? && |Trim(o.v.s)| > 0 then Trim(o.v.s) else dflt }
function MTxt(o: Opt): MText { if o.Some? && o.v.JStr? && |Trim(o.v.s)| > 0 then AText(Trim(o.v.s)) else NoText }
// toUpperCase() of ASCII text (fits is false for other text).
function Upper(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else [if 97 <= s[0] <= 122 then s[0] - 32 else s[0]] + Upper(s[1..]) }

function Digit(d: int): int { 48 + d }
function Nat(n: nat): seq<int> decreases n { if n < 10 then [Digit(n)] else Nat(n / 10) + [Digit(n % 10)] }
function IntText(i: int): seq<int> { if i < 0 then [45] + Nat(-i) else Nat(i) }
function Pad2(s: seq<int>): seq<int> { if |s| < 2 then [48] + s else s }
function Abs(x: int): int { if x < 0 then -x else x }
// display(minor): sign, whole units, '.', two-digit minor units.
function Disp(x: int): seq<int> {
  var a := Abs(x);
  (if a == x then [] else [45]) + Nat(a / 100) + [46] + Pad2(Nat(a % 100))
}
predicate IsDig(c: int) { 48 <= c <= 57 }
// /^\d{4}-\d{2}-\d{2}$/
predicate IsoDate(s: seq<int>) {
  |s| == 10 && IsDig(s[0]) && IsDig(s[1]) && IsDig(s[2]) && IsDig(s[3]) && s[4] == 45 && IsDig(s[5]) && IsDig(s[6]) && s[7] == 45 && IsDig(s[8]) && IsDig(s[9])
}

// ---- Numbers and their rejected_inputs entries ----
predicate SafeInt(o: Opt) { o.Some? && o.v.JNum? && o.v.r == o.v.r.Floor as real && -MAXSAFE <= o.v.r.Floor <= MAXSAFE }
function MinorV(o: Opt): int { if SafeInt(o) then o.v.r.Floor else 0 }
predicate CountOk(o: Opt) { o.Some? && o.v.JNum? && o.v.r == o.v.r.Floor as real && o.v.r >= 0.0 }
function CountV(o: Opt): int { if CountOk(o) then o.v.r.Floor else 0 }
function TypeOf(v: J): seq<int> {
  match v case JNull => U("object") case JBool(_) => U("boolean") case JNum(_) => U("number") case JStr(_) => U("string") case JArr(_) => U("object") case JObj(_) => U("object")
}
// String(v) for a value inside an array: null becomes "", arrays join with ",".
// Numbers are written only when they are integers within 2^53 (NoText otherwise: not modelled).
function ElemStr(v: J): MText decreases v, 1 {
  match v
  case JNull => AText([])
  case JBool(b) => AText(if b then U("true") else U("false"))
  case JNum(r) => if r == r.Floor as real && -TWO53 <= r.Floor <= TWO53 then AText(IntText(r.Floor)) else NoText
  case JStr(s) => AText(s)
  case JObj(_) => AText(U("[object Object]"))
  case JArr(a) => JoinStr(a)
}
function JoinStr(a: seq<J>): MText decreases a, 0 {
  if |a| == 0 then AText([])
  else
    var h := ElemStr(a[0]);
    var t := JoinStr(a[1..]);
    if h.NoText? || t.NoText? then NoText else AText(h.t + (if |a| > 1 then [44] else []) + t.t)
}
function StrOf(v: J): MText { if v.JArr? then JoinStr(v.a) else ElemStr(v) }
function StrJ(v: J): J { var st := StrOf(v); JStr(if st.AText? then st.t else []) }
predicate Absent(o: Opt) { o.None? || o.v == JNull || o.v == JStr([]) }
predicate TextFits(o: Opt) { Absent(o) || (o.Some? && (o.v.JNum? || StrOf(o.v).AText?)) }
function MinorRej(o: Opt, where: seq<int>): seq<R> {
  if SafeInt(o) then []
  else if Absent(o) then [R(where, U("absent"), JNull)]
  else if o.v.JNum? then [R(where, U("not a safe integer number of minor units"), o.v)]
  else [R(where, U("expected an integer number of minor units, got ") + TypeOf(o.v), StrJ(o.v))]
}
function CountRej(o: Opt, where: seq<int>): seq<R> {
  if CountOk(o) then []
  else if Absent(o) then [R(where, U("absent"), JNull)]
  else [R(where, U("expected a non-negative integer count"), if o.v.JNum? then o.v else StrJ(o.v))]
}

// ---- Exclusions ----
function Pre(lab: seq<int>): seq<int> { U("partitions[") + lab + U("].") }
function ExW(lab: seq<int>, j: nat, f: seq<int>): seq<int> { Pre(lab) + U("known_exclusions[") + Nat(j) + U("].") + f }
function OneEx(e: J): Ex {
  var v := MinorV(FieldJ(e, U("excluded_value_minor_units")));
  Ex(Txt(FieldJ(e, U("reason_code")), U("unclassified")), CountV(FieldJ(e, U("excluded_record_count"))), v, Disp(v))
}
function OneExRej(e: J, j: nat, lab: seq<int>): seq<R> {
  var rc := if MTxt(FieldJ(e, U("reason_code"))).NoText? then [R(ExW(lab, j, U("reason_code")), U("absent"), JNull)] else [];
  rc + CountRej(FieldJ(e, U("excluded_record_count")), ExW(lab, j, U("excluded_record_count")))
  + MinorRej(FieldJ(e, U("excluded_value_minor_units")), ExW(lab, j, U("excluded_value_minor_units")))
}
function ExRejP(es: seq<J>, n: nat, lab: seq<int>): seq<R> requires n <= |es| decreases n { if n == 0 then [] else ExRejP(es, n - 1, lab) + OneExRej(es[n - 1], n - 1, lab) }
function Exs(es: seq<J>): seq<Ex> { seq(|es|, j requires 0 <= j < |es| => OneEx(es[j])) }
function SumC(es: seq<Ex>, n: nat): int requires n <= |es| decreases n { if n == 0 then 0 else SumC(es, n - 1) + es[n - 1].cnt }
function SumV(es: seq<Ex>, n: nat): int requires n <= |es| decreases n { if n == 0 then 0 else SumV(es, n - 1) + es[n - 1].val }

// ---- Partitions ----
function ExList(raw: J): seq<J> { ListOf(FieldJ(raw, U("known_exclusions"))) }
function SV(raw: J): Opt { FieldJ(raw, U("sample_verification")) }
predicate Smp(raw: J) { Field(SV(raw), U("sampled")) == Some(JBool(true)) }
function Label(raw: J, i: nat): seq<int> { Txt(FieldJ(raw, U("partition_label")), U("PARTITION-") + Nat(i + 1)) }
function OnePart(raw: J, i: nat, tol: int): Part {
  var src := CountV(FieldJ(raw, U("source_record_count")));
  var st := MinorV(FieldJ(raw, U("source_control_total_minor_units")));
  var tgt := CountV(FieldJ(raw, U("target_record_count")));
  var tt := MinorV(FieldJ(raw, U("target_control_total_minor_units")));
  var ex := Exs(ExList(raw));
  var ec := SumC(ex, |ex|);
  var ev := SumV(ex, |ex|);
  var expc := src - ec;
  var expv := st - ev;
  var cv := tgt - expc;
  var vv := tt - expv;
  var smp := Smp(raw);
  var ss := if smp then CountV(Field(SV(raw), U("sample_size"))) else 0;
  var sd := if smp then CountV(Field(SV(raw), U("discrepancies_found"))) else 0;
  var cok := cv == 0;
  var vok := Abs(vv) <= tol;
  Part(Label(raw, i), src, st, Disp(st), tgt, tt, Disp(tt), ex, ec, ev, Disp(ev), expc, expv, Disp(expv), cv, vv, Disp(vv), cok, vok, cok && vok, smp, ss, sd)
}
function OnePartRej(raw: J, i: nat): seq<R> {
  var p := Pre(Label(raw, i));
  var smp := if Smp(raw) then CountRej(Field(SV(raw), U("sample_size")), p + U("sample_verification.sample_size")) + CountRej(Field(SV(raw), U("discrepancies_found")), p + U("sample_verification.discrepancies_found")) else [];
  CountRej(FieldJ(raw, U("source_record_count")), p + U("source_record_count")) + MinorRej(FieldJ(raw, U("source_control_total_minor_units")), p + U("source_control_total_minor_units"))
  + CountRej(FieldJ(raw, U("target_record_count")), p + U("target_record_count")) + MinorRej(FieldJ(raw, U("target_control_total_minor_units")), p + U("target_control_total_minor_units"))
  + ExRejP(ExList(raw), |ExList(raw)|, Label(raw, i)) + smp
}
function PartRejP(a: seq<J>, n: nat): seq<R> requires n <= |a| decreases n { if n == 0 then [] else PartRejP(a, n - 1) + OnePartRej(a[n - 1], n - 1) }
predicate PartTextOk(raw: J) {
  TextFits(FieldJ(raw, U("source_record_count"))) && TextFits(FieldJ(raw, U("source_control_total_minor_units"))) && TextFits(FieldJ(raw, U("target_record_count"))) && TextFits(FieldJ(raw, U("target_control_total_minor_units")))
  && (forall e :: e in ExList(raw) ==> TextFits(FieldJ(e, U("excluded_record_count"))) && TextFits(FieldJ(e, U("excluded_value_minor_units"))))
  && (Smp(raw) ==> TextFits(Field(SV(raw), U("sample_size"))) && TextFits(Field(SV(raw), U("discrepancies_found"))))
}

// ---- Aggregates over the partitions ----
function SumCV(ps: seq<Part>, n: nat): int requires n <= |ps| decreases n { if n == 0 then 0 else SumCV(ps, n - 1) + ps[n - 1].cVar }
function SumVV(ps: seq<Part>, n: nat): int requires n <= |ps| decreases n { if n == 0 then 0 else SumVV(ps, n - 1) + ps[n - 1].vVar }
function NotOkP(ps: seq<Part>, n: nat): nat requires n <= |ps| decreases n { if n == 0 then 0 else NotOkP(ps, n - 1) + (if ps[n - 1].pOk then 0 else 1) }
function SampledP(ps: seq<Part>, n: nat): nat requires n <= |ps| decreases n { if n == 0 then 0 else SampledP(ps, n - 1) + (if ps[n - 1].sampled then 1 else 0) }
function DiscP(ps: seq<Part>, n: nat): int requires n <= |ps| decreases n { if n == 0 then 0 else DiscP(ps, n - 1) + ps[n - 1].sDisc }
function ExAbs(es: seq<Ex>, n: nat): int requires n <= |es| decreases n { if n == 0 then 0 else ExAbs(es, n - 1) + Abs(es[n - 1].cnt) + Abs(es[n - 1].val) }
function PAbs(p: Part): int { Abs(p.src) + Abs(p.tgt) + Abs(p.st) + Abs(p.tt) + ExAbs(p.ex, |p.ex|) + Abs(p.sSize) + Abs(p.sDisc) }
function BoundP(ps: seq<Part>, n: nat): int requires n <= |ps| decreases n { if n == 0 then 0 else BoundP(ps, n - 1) + PAbs(ps[n - 1]) }

// ---- Transformation rules and observed fields ----
function OneRule(r: J, i: nat): Rule { Rule(Txt(FieldJ(r, U("field")), U("UNLABELLED-") + Nat(i + 1)), MTxt(FieldJ(r, U("description")))) }
function RuleRejP(a: seq<J>, n: nat): seq<R> requires n <= |a| decreases n {
  if n == 0 then [] else RuleRejP(a, n - 1) + (if MTxt(FieldJ(a[n - 1], U("field"))).NoText? then [R(U("declared_transformation_rules[") + Nat(n - 1) + U("].field"), U("absent"), JNull)] else [])
}
function Fields(rs: seq<Rule>): seq<seq<int>> { seq(|rs|, i requires 0 <= i < |rs| => rs[i].field) }
function ObsP(a: seq<J>, n: nat): seq<seq<int>> requires n <= |a| decreases n {
  if n == 0 then [] else ObsP(a, n - 1) + (if a[n - 1].JStr? && |Trim(a[n - 1].s)| > 0 then [Trim(a[n - 1].s)] else [])
}
function UndeclP(obs: seq<seq<int>>, n: nat, fs: seq<seq<int>>): seq<seq<int>> requires n <= |obs| decreases n {
  if n == 0 then [] else UndeclP(obs, n - 1, fs) + (if obs[n - 1] in fs then [] else [obs[n - 1]])
}
function JoinC(fs: seq<seq<int>>): seq<int> decreases |fs| { if |fs| == 0 then [] else if |fs| == 1 then fs[0] else fs[0] + U(", ") + JoinC(fs[1..]) }

// ---- Top-level fields ----
function Tol(pp: Opt): int { var t := Field(pp, U("reconciliation_tolerance_minor_units")); if t.Some? && t.v.JNum? && t.v.r >= 0.0 then t.v.r.Floor else 0 }
function Cur(pp: Opt): seq<int> { var c := MTxt(Field(pp, U("currency"))); if c.AText? then Upper(c.t) else U("USD") }
function AsOf(pp: Opt): MText { var a := Field(pp, U("as_of")); if a.Some? && a.v.JStr? && IsoDate(a.v.s) then AText(a.v.s) else NoText }

// ---- Rationale ----
function RatFirst(n: nat, nv: nat, tol: int, cur: seq<int>): seq<int> {
  if n > 0 then Nat(n) + U(" declared partition") + (if n == 1 then [] else U("s")) + U(" evaluated; ") + IntText(n - nv) + U(" of ") + Nat(n) + U(" reconcile in both count and value within the declared ") + Disp(tol) + U(" ") + cur + U(" tolerance.")
  else NO_PARTS
}
function RatAgg(ok: bool, acv: int, avv: int, cur: seq<int>): seq<int> {
  (if ok then U("Aggregate (sum of declared partitions) reconciles: count variance ") else U("Aggregate does NOT reconcile: count variance ")) + IntText(acv) + U(", value variance ") + Disp(avv) + U(" ") + cur + U(".")
}
function Rationale(n: nat, nv: nat, tol: int, cur: seq<int>, aok: bool, acv: int, avv: int, incons: bool, undecl: seq<seq<int>>, ns: nat, sdt: int): seq<seq<int>> {
  [RatFirst(n, nv, tol, cur), RatAgg(aok, acv, avv, cur)]
  + (if incons then [U("The aggregate reconciles while ") + Nat(nv) + U(" of ") + Nat(n) + T_INCONS] else [])
  + (if |undecl| > 0 then [Nat(|undecl|) + U(" observed changed field(s) have no declared transformation rule: ") + JoinC(undecl) + U(".")] else [])
  + (if ns > 0 then [Nat(ns) + U(" of ") + Nat(n) + U(" partition(s) were verified by sampling only (") + IntText(sdt) + T_SAMPLED] else [])
  + [RAT_LAST]
}

function PartsIn(pp: Opt): seq<J> { ListOf(Field(pp, U("partitions"))) }
function RulesIn(pp: Opt): seq<J> { ListOf(Field(pp, U("declared_transformation_rules"))) }
function ObsIn(pp: Opt): seq<J> { ListOf(Field(pp, U("observed_changed_fields"))) }
function Parts(pp: Opt): seq<Part> { var a := PartsIn(pp); var tol := Tol(pp); seq(|a|, i requires 0 <= i < |a| => OnePart(a[i], i, tol)) }
function Rules(pp: Opt): seq<Rule> { var a := RulesIn(pp); seq(|a|, i requires 0 <= i < |a| => OneRule(a[i], i)) }
predicate Fits(pp: Opt, parts: seq<Part>, cur: seq<int>) {
  BoundP(parts, |parts|) <= TWO53 && Tol(pp) <= TWO53 && (forall raw :: raw in PartsIn(pp) ==> PartTextOk(raw)) && (forall k :: 0 <= k < |cur| ==> cur[k] < 128)
}

opaque function Compute(pp: Opt): Out {
  var tol := Tol(pp);
  var parts := Parts(pp);
  var rules := Rules(pp);
  var obs := ObsP(ObsIn(pp), |ObsIn(pp)|);
  var undecl := UndeclP(obs, |obs|, Fields(rules));
  var n := |parts|;
  var nv := NotOkP(parts, n);
  var acv := SumCV(parts, n);
  var avv := SumVV(parts, n);
  var aok := acv == 0 && Abs(avv) <= tol;
  var allok := n > 0 && nv == 0;
  var incons := n > 1 && aok && !allok;
  var ns := SampledP(parts, n);
  var sdt := DiscP(parts, n);
  var complete := n > 0 && allok && !incons && |undecl| == 0 && ns == 0;
  var cur := Cur(pp);
  Out(Fits(pp, parts, cur), MTxt(Field(pp, U("migration_id"))), AsOf(pp), cur, tol, n, parts, nv, acv, avv, Disp(avv), aok, allok, incons, rules, |obs|, undecl, ns, sdt, ns > 0, complete,
      PartRejP(PartsIn(pp), |PartsIn(pp)|) + RuleRejP(RulesIn(pp), |RulesIn(pp)|), Rationale(n, nv, tol, cur, aok, acv, avv, incons, undecl, ns, sdt), NOTE)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.fits <==> SBound(o.parts) <= TWO53 && o.tol <= TWO53 && STextOk(pp) && (forall k :: 0 <= k < |o.cur| ==> o.cur[k] < 128)
  ensures o.n == |o.parts| && |o.parts| == |SList(pp, U("partitions"))|
  ensures forall k :: 0 <= k < |o.parts| ==> o.parts[k].lab == SLabel(pp, k) && o.parts[k].src == SCnt(SPF(pp, k, U("source_record_count"))) && o.parts[k].tgt == SCnt(SPF(pp, k, U("target_record_count"))) && o.parts[k].st == SMinor(SPF(pp, k, U("source_control_total_minor_units"))) && o.parts[k].tt == SMinor(SPF(pp, k, U("target_control_total_minor_units")))
  ensures forall k :: 0 <= k < |o.parts| ==> |o.parts[k].ex| == |SEL(pp, k)| && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].code == STxt(SEF(pp, k, j, U("reason_code")), U("unclassified")) && o.parts[k].ex[j].cnt == SCnt(SEF(pp, k, j, U("excluded_record_count"))) && o.parts[k].ex[j].val == SMinor(SEF(pp, k, j, U("excluded_value_minor_units")))
  ensures forall k :: 0 <= k < |o.parts| ==> o.parts[k].exC == SExC(o.parts[k].ex, |o.parts[k].ex|) && o.parts[k].exV == SExV(o.parts[k].ex, |o.parts[k].ex|)
  ensures forall k :: 0 <= k < |o.parts| ==> o.parts[k].expC == o.parts[k].src - o.parts[k].exC && o.parts[k].cVar == o.parts[k].tgt - o.parts[k].expC
  ensures forall k :: 0 <= k < |o.parts| ==> o.parts[k].expV == o.parts[k].st - o.parts[k].exV && o.parts[k].vVar == o.parts[k].tt - o.parts[k].expV
  ensures forall k :: 0 <= k < |o.parts| ==> (o.parts[k].cOk <==> o.parts[k].cVar == 0) && (o.parts[k].vOk <==> -o.tol <= o.parts[k].vVar <= o.tol) && (o.parts[k].pOk <==> o.parts[k].cOk && o.parts[k].vOk)
  ensures forall k :: 0 <= k < |o.parts| ==> (o.parts[k].sampled <==> SSF(pp, k, U("sampled")) == Some(JBool(true))) && o.parts[k].sSize == (if o.parts[k].sampled then SCnt(SSF(pp, k, U("sample_size"))) else 0) && o.parts[k].sDisc == (if o.parts[k].sampled then SCnt(SSF(pp, k, U("discrepancies_found"))) else 0)
  ensures forall k :: 0 <= k < |o.parts| ==> o.parts[k].stD == SDisp(o.parts[k].st) && o.parts[k].ttD == SDisp(o.parts[k].tt) && o.parts[k].exVD == SDisp(o.parts[k].exV) && o.parts[k].expVD == SDisp(o.parts[k].expV) && o.parts[k].vVarD == SDisp(o.parts[k].vVar) && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].disp == SDisp(o.parts[k].ex[j].val)
  ensures o.tol == (if SF(pp, U("reconciliation_tolerance_minor_units")).Some? && SF(pp, U("reconciliation_tolerance_minor_units")).v.JNum? && SF(pp, U("reconciliation_tolerance_minor_units")).v.r >= 0.0 then SF(pp, U("reconciliation_tolerance_minor_units")).v.r.Floor else 0)
  ensures o.cur == (if SMT(SF(pp, U("currency"))).AText? then SUp(SMT(SF(pp, U("currency"))).t) else U("USD"))
  ensures o.mid == SMT(SF(pp, U("migration_id"))) && o.asOf == (if SF(pp, U("as_of")).Some? && SF(pp, U("as_of")).v.JStr? && SIso(SF(pp, U("as_of")).v.s) then AText(SF(pp, U("as_of")).v.s) else NoText)
  ensures o.nVar == SNotOk(o.parts, |o.parts|)
  ensures o.aCnt == SSumCV(o.parts, |o.parts|) && o.aVal == SSumVV(o.parts, |o.parts|) && o.aValD == SDisp(o.aVal)
  ensures o.aOk <==> o.aCnt == 0 && -o.tol <= o.aVal <= o.tol
  ensures o.allOk <==> |o.parts| > 0 && forall k :: 0 <= k < |o.parts| ==> o.parts[k].pOk
  ensures o.incons <==> |o.parts| > 1 && o.aOk && !o.allOk
  ensures |o.rules| == |SList(pp, U("declared_transformation_rules"))| && forall i :: 0 <= i < |o.rules| ==> o.rules[i].field == STxt(SRF(pp, i, U("field")), U("UNLABELLED-") + SDec(i + 1)) && o.rules[i].desc == SMT(SRF(pp, i, U("description")))
  ensures o.nObs == |SObs(SList(pp, U("observed_changed_fields")))| && o.undecl == SUndecl(SObs(SList(pp, U("observed_changed_fields"))), o.rules)
  ensures o.nSampled == SNSampled(o.parts, |o.parts|) && o.discTotal == SDiscSum(o.parts, |o.parts|) && (o.anySampled <==> o.nSampled > 0)
  ensures o.complete <==> o.allOk && !o.incons && o.undecl == [] && !o.anySampled
  ensures 0 <= o.nVar <= o.n && 0 <= o.nSampled <= o.n && (o.allOk <==> o.n > 0 && o.nVar == 0) && (o.complete ==> o.nSampled == 0 && o.nObs >= 0) && (o.incons ==> o.n >= 2 && o.nVar >= 1)
  ensures o.rej == SPRej(pp, |SList(pp, U("partitions"))|) + SRRej(pp, |SList(pp, U("declared_transformation_rules"))|)
  ensures |o.rat| == 3 + (if o.incons then 1 else 0) + (if o.undecl != [] then 1 else 0) + (if o.anySampled then 1 else 0) && o.rat[|o.rat| - 1] == RAT_LAST && o.note == NOTE
  ensures o.rat[0] == (if o.n > 0 then SDec(o.n) + U(" declared partition") + (if o.n == 1 then [] else U("s")) + U(" evaluated; ") + SInt(o.n - o.nVar) + U(" of ") + SDec(o.n) + U(" reconcile in both count and value within the declared ") + SDisp(o.tol) + U(" ") + o.cur + U(" tolerance.") else NO_PARTS)
  ensures o.rat[1] == (if o.aOk then U("Aggregate (sum of declared partitions) reconciles: count variance ") else U("Aggregate does NOT reconcile: count variance ")) + SInt(o.aCnt) + U(", value variance ") + SDisp(o.aVal) + U(" ") + o.cur + U(".")
  ensures o.incons ==> o.rat[2] == U("The aggregate reconciles while ") + SDec(o.nVar) + U(" of ") + SDec(o.n) + T_INCONS
  ensures o.undecl != [] ==> o.rat[if o.incons then 3 else 2] == SDec(|o.undecl|) + U(" observed changed field(s) have no declared transformation rule: ") + SJoin(o.undecl) + U(".")
  ensures o.anySampled ==> o.rat[|o.rat| - 2] == SDec(o.nSampled) + U(" of ") + SDec(o.n) + U(" partition(s) were verified by sampling only (") + SInt(o.discTotal) + T_SAMPLED
{
  o := Compute(pp);
  A1(pp); A2(pp); A2b(pp); A2c(pp); A2d(pp); A3(pp); A4(pp); A5(pp); A6(pp); A7(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

// ---- Specification helpers, separate from the model's functions ----
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None }
opaque function SList(pp: Opt, key: seq<int>): seq<J> { var f := SF(pp, key); if f.Some? && f.v.JArr? then f.v.a else [] }
opaque function SObjF(j: J, key: seq<int>): Opt { if j.JObj? then LookupPairs(j.o, key) else None }
opaque function SOF(o: Opt, key: seq<int>): Opt { if o.Some? && o.v.JObj? then LookupPairs(o.v.o, key) else None }
opaque function SPF(pp: Opt, k: int, key: seq<int>): Opt { var l := SList(pp, U("partitions")); if 0 <= k < |l| then SObjF(l[k], key) else None }
opaque function SEL(pp: Opt, k: int): seq<J> { var f := SPF(pp, k, U("known_exclusions")); if f.Some? && f.v.JArr? then f.v.a else [] }
opaque function SEF(pp: Opt, k: int, j: int, key: seq<int>): Opt { var l := SEL(pp, k); if 0 <= j < |l| then SObjF(l[j], key) else None }
opaque function SSF(pp: Opt, k: int, key: seq<int>): Opt { SOF(SPF(pp, k, U("sample_verification")), key) }
opaque function SRF(pp: Opt, i: int, key: seq<int>): Opt { var l := SList(pp, U("declared_transformation_rules")); if 0 <= i < |l| then SObjF(l[i], key) else None }
opaque function SAbs(x: int): int { if x >= 0 then x else 0 - x }
opaque predicate SSafe(o: Opt) { o.Some? && o.v.JNum? && o.v.r.Floor as real == o.v.r && SAbs(o.v.r.Floor) <= MAXSAFE }
opaque function SMinor(o: Opt): int { if o.Some? && o.v.JNum? && SSafe(o) then o.v.r.Floor else 0 }
opaque predicate SCntOk(o: Opt) { o.Some? && o.v.JNum? && o.v.r.Floor as real == o.v.r && o.v.r.Floor >= 0 }
opaque function SCnt(o: Opt): int { if o.Some? && o.v.JNum? && SCntOk(o) then o.v.r.Floor else 0 }
opaque function STxt(o: Opt, d: seq<int>): seq<int> { if o.Some? && o.v.JStr? && Trim(o.v.s) != [] then Trim(o.v.s) else d }
opaque function SMT(o: Opt): MText { if o.Some? && o.v.JStr? && Trim(o.v.s) != [] then AText(Trim(o.v.s)) else NoText }
opaque function SDec(n: nat): seq<int> { if n <= 9 then [48 + n] else SDec(n / 10) + [48 + n % 10] }
opaque function SInt(x: int): seq<int> { if x >= 0 then SDec(x) else [45] + SDec(0 - x) }
// display: the digits of |x| / 100, a point, then the tens and units digits of |x| % 100.
opaque function SDisp(x: int): seq<int> { var a := if x < 0 then -x else x; (if x < 0 then [45] else []) + SDec(a / 100) + [46] + [48 + (a % 100) / 10, 48 + a % 10] }
opaque predicate SIso(s: seq<int>) { |s| == 10 && (forall k :: 0 <= k < 10 && k != 4 && k != 7 ==> 48 <= s[k] <= 57) && s[4] == 45 && s[7] == 45 }
opaque function SUp(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
opaque function SLabel(pp: Opt, k: nat): seq<int> { STxt(SPF(pp, k, U("partition_label")), U("PARTITION-") + SDec(k + 1)) }
opaque function SExC(es: seq<Ex>, n: int): int requires 0 <= n <= |es| { if n == 0 then 0 else SExC(es, n - 1) + es[n - 1].cnt }
opaque function SExV(es: seq<Ex>, n: int): int requires 0 <= n <= |es| { if n == 0 then 0 else SExV(es, n - 1) + es[n - 1].val }
opaque function SNotOk(ps: seq<Part>, n: int): int requires 0 <= n <= |ps| { if n == 0 then 0 else SNotOk(ps, n - 1) + (if !ps[n - 1].pOk then 1 else 0) }
opaque function SSumCV(ps: seq<Part>, n: int): int requires 0 <= n <= |ps| { if n == 0 then 0 else SSumCV(ps, n - 1) + ps[n - 1].cVar }
opaque function SSumVV(ps: seq<Part>, n: int): int requires 0 <= n <= |ps| { if n == 0 then 0 else SSumVV(ps, n - 1) + ps[n - 1].vVar }
opaque function SNSampled(ps: seq<Part>, n: int): int requires 0 <= n <= |ps| { if n == 0 then 0 else SNSampled(ps, n - 1) + (if ps[n - 1].sampled then 1 else 0) }
opaque function SDiscSum(ps: seq<Part>, n: int): int requires 0 <= n <= |ps| { if n == 0 then 0 else SDiscSum(ps, n - 1) + ps[n - 1].sDisc }
// Every count and amount a partition holds, in absolute value: a bound on every sum and difference the kernel forms.
opaque function SExAbs(es: seq<Ex>, n: int): int requires 0 <= n <= |es| { if n == 0 then 0 else SExAbs(es, n - 1) + SAbs(es[n - 1].cnt) + SAbs(es[n - 1].val) }
opaque function SBoundN(ps: seq<Part>, n: int): int requires 0 <= n <= |ps| {
  if n == 0 then 0 else var p := ps[n - 1]; SBoundN(ps, n - 1) + SAbs(p.src) + SAbs(p.tgt) + SAbs(p.st) + SAbs(p.tt) + SExAbs(p.ex, |p.ex|) + SAbs(p.sSize) + SAbs(p.sDisc)
}
opaque function SBound(ps: seq<Part>): int { SBoundN(ps, |ps|) }
// String() of a value: null inside an array is empty, an array joins its elements with commas.
opaque function SStrE(v: J): MText decreases v, 1 {
  match v case JNull => AText([]) case JBool(b) => AText(if b then U("true") else U("false")) case JNum(r) => (if r.Floor as real == r && SAbs(r.Floor) <= TWO53 then AText(SInt(r.Floor)) else NoText)
  case JStr(s) => AText(s) case JObj(_) => AText(U("[object Object]")) case JArr(a) => SStrA(a)
}
opaque function SStrA(a: seq<J>): MText decreases a, 0 {
  if a == [] then AText([]) else match (SStrE(a[0]), SStrA(a[1..])) case (AText(x), AText(y)) => AText(if |a| == 1 then x else x + [44] + y) case _ => NoText
}
opaque function SStr(v: J): MText { if v.JArr? then SStrA(v.a) else SStrE(v) }
opaque predicate SFitsText(o: Opt) { o.None? || o.v.JNull? || o.v.JNum? || o.v == JStr([]) || SStr(o.v).AText? }
opaque predicate STextOk(pp: Opt) {
  forall k :: 0 <= k < |SList(pp, U("partitions"))| ==>
    SFitsText(SPF(pp, k, U("source_record_count"))) && SFitsText(SPF(pp, k, U("source_control_total_minor_units"))) && SFitsText(SPF(pp, k, U("target_record_count"))) && SFitsText(SPF(pp, k, U("target_control_total_minor_units")))
    && (forall j :: 0 <= j < |SEL(pp, k)| ==> SFitsText(SEF(pp, k, j, U("excluded_record_count"))) && SFitsText(SEF(pp, k, j, U("excluded_value_minor_units"))))
    && (SSF(pp, k, U("sampled")) == Some(JBool(true)) ==> SFitsText(SSF(pp, k, U("sample_size"))) && SFitsText(SSF(pp, k, U("discrepancies_found"))))
}
// The observed changed fields that are non-empty text, trimmed; and those no declared rule names.
opaque function SObs(a: seq<J>): seq<seq<int>> decreases |a| { if a == [] then [] else SObs(a[..|a| - 1]) + (match a[|a| - 1] case JStr(s) => (if Trim(s) != [] then [Trim(s)] else []) case _ => []) }
opaque function SUndecl(obs: seq<seq<int>>, rs: seq<Rule>): seq<seq<int>> decreases |obs| {
  if obs == [] then [] else SUndecl(obs[..|obs| - 1], rs) + (if exists i :: 0 <= i < |rs| && rs[i].field == obs[|obs| - 1] then [] else [obs[|obs| - 1]])
}
opaque function SJoin(fs: seq<seq<int>>): seq<int> decreases |fs| { if fs == [] then [] else if |fs| == 1 then fs[0] else SJoin(fs[..|fs| - 1]) + U(", ") + fs[|fs| - 1] }
// The rejected_inputs entries, in the kernel's order.
opaque function SKind(v: J): seq<int> { match v case JStr(_) => U("string") case JBool(_) => U("boolean") case _ => U("object") }
opaque function SText(v: J): J { match SStr(v) case AText(t) => JStr(t) case NoText => JStr([]) }
opaque predicate SAbsent(o: Opt) { match o case None => true case Some(JNull) => true case Some(JStr(s)) => s == [] case _ => false }
opaque function SMinRej(o: Opt, w: seq<int>): seq<R> {
  if SSafe(o) then [] else if SAbsent(o) then [R(w, U("absent"), JNull)]
  else match o case Some(JNum(r)) => [R(w, U("not a safe integer number of minor units"), JNum(r))] case Some(v) => [R(w, U("expected an integer number of minor units, got ") + SKind(v), SText(v))] case None => []
}
opaque function SCntRej(o: Opt, w: seq<int>): seq<R> {
  if SCntOk(o) then [] else if SAbsent(o) then [R(w, U("absent"), JNull)]
  else match o case Some(JNum(r)) => [R(w, U("expected a non-negative integer count"), JNum(r))] case Some(v) => [R(w, U("expected a non-negative integer count"), SText(v))] case None => []
}
opaque function SPre(pp: Opt, k: nat): seq<int> { U("partitions[") + SLabel(pp, k) + U("].") }
opaque function SERej(pp: Opt, k: nat, n: int): seq<R> requires 0 <= n {
  if n == 0 then [] else
    var w := SPre(pp, k) + U("known_exclusions[") + SDec(n - 1) + U("].");
    SERej(pp, k, n - 1) + (if SMT(SEF(pp, k, n - 1, U("reason_code"))) == NoText then [R(w + U("reason_code"), U("absent"), JNull)] else [])
    + SCntRej(SEF(pp, k, n - 1, U("excluded_record_count")), w + U("excluded_record_count")) + SMinRej(SEF(pp, k, n - 1, U("excluded_value_minor_units")), w + U("excluded_value_minor_units"))
}
opaque function SOnePRej(pp: Opt, k: nat): seq<R> {
  var w := SPre(pp, k);
  SCntRej(SPF(pp, k, U("source_record_count")), w + U("source_record_count")) + SMinRej(SPF(pp, k, U("source_control_total_minor_units")), w + U("source_control_total_minor_units"))
  + SCntRej(SPF(pp, k, U("target_record_count")), w + U("target_record_count")) + SMinRej(SPF(pp, k, U("target_control_total_minor_units")), w + U("target_control_total_minor_units"))
  + SERej(pp, k, |SEL(pp, k)|)
  + (if SSF(pp, k, U("sampled")) == Some(JBool(true)) then SCntRej(SSF(pp, k, U("sample_size")), w + U("sample_verification.sample_size")) + SCntRej(SSF(pp, k, U("discrepancies_found")), w + U("sample_verification.discrepancies_found")) else [])
}
opaque function SPRej(pp: Opt, n: int): seq<R> requires 0 <= n { if n == 0 then [] else SPRej(pp, n - 1) + SOnePRej(pp, n - 1) }
opaque function SRRej(pp: Opt, n: int): seq<R> requires 0 <= n {
  if n == 0 then [] else SRRej(pp, n - 1) + (if SMT(SRF(pp, n - 1, U("field"))) == NoText then [R(U("declared_transformation_rules[") + SDec(n - 1) + U("].field"), U("absent"), JNull)] else [])
}

// ---- Proofs ----
lemma DecNat(n: nat) ensures SDec(n) == Nat(n) decreases n { reveal SDec(); if n > 9 { DecNat(n / 10); } }
lemma IntEq(x: int) ensures SInt(x) == IntText(x) { reveal SInt(); if x >= 0 { DecNat(x); } else { DecNat(-x); } }
lemma Pad(r: nat) requires r < 100 ensures Pad2(Nat(r)) == [48 + r / 10, 48 + r % 10] { }
lemma DispEq(x: int) ensures Disp(x) == SDisp(x) { reveal SDisp(); var a := if x < 0 then -x else x; DecNat(a / 100); Pad(a % 100); }
lemma UpEq(s: seq<int>) ensures Upper(s) == SUp(s) decreases |s| { reveal SUp(); if |s| > 0 { UpEq(s[1..]); } }
lemma JoinEq(fs: seq<seq<int>>) ensures JoinC(fs) == SJoin(fs) decreases |fs| {
  reveal SJoin();
  if |fs| > 2 { JoinEq(fs[1..]); JoinEq(fs[..|fs| - 1]); JoinEq(fs[1..][..|fs[1..]| - 1]); assert fs[1..][..|fs[1..]| - 1] == fs[..|fs| - 1][1..]; JoinEq(fs[..|fs| - 1][1..]); JoinShift(fs); }
  else if |fs| == 2 { assert fs[..1] == [fs[0]]; assert JoinC(fs[1..]) == fs[1]; }
}
lemma JoinShift(fs: seq<seq<int>>) requires |fs| > 2 ensures JoinC(fs) == JoinC(fs[..|fs| - 1]) + U(", ") + fs[|fs| - 1] decreases |fs| {
  if |fs| == 3 { assert fs[..2][1..] == [fs[1]]; assert fs[1..][1..] == [fs[2]]; assert JoinC(fs[1..]) == fs[1] + U(", ") + fs[2]; assert JoinC(fs[..2]) == fs[0] + U(", ") + fs[1]; }
  else { JoinShift(fs[1..]); assert fs[1..][..|fs[1..]| - 1] == fs[..|fs| - 1][1..]; }
}

lemma StrE(v: J) ensures ElemStr(v) == SStrE(v) decreases v, 1 {
  reveal SStrE(), SAbs();
  match v { case JArr(a) => StrA(a); case JNum(r) => if r.Floor as real == r { IntEq(r.Floor); } case _ => }
}
lemma StrA(a: seq<J>) ensures JoinStr(a) == SStrA(a) decreases a, 0 {
  reveal SStrA();
  if a != [] { StrE(a[0]); StrA(a[1..]); }
}
lemma StrEq(v: J) ensures StrOf(v) == SStr(v) { reveal SStr(); if v.JArr? { StrA(v.a); } else { StrE(v); } }
lemma FieldsEq()
  ensures forall o: Opt :: SSafe(o) == SafeInt(o)
  ensures forall o: Opt :: SMinor(o) == MinorV(o)
  ensures forall o: Opt :: SCntOk(o) == CountOk(o)
  ensures forall o: Opt :: SCnt(o) == CountV(o)
  ensures forall o: Opt, d :: STxt(o, d) == Txt(o, d)
  ensures forall o: Opt :: SMT(o) == MTxt(o)
  ensures forall j: J, k :: SObjF(j, k) == FieldJ(j, k)
  ensures forall o: Opt, k :: SOF(o, k) == Field(o, k)
  ensures forall x :: SAbs(x) == Abs(x)
  ensures forall o: Opt :: SAbsent(o) == Absent(o)
  ensures forall o: Opt :: SFitsText(o) == TextFits(o)
  ensures forall o: Opt, w :: SMinRej(o, w) == MinorRej(o, w)
  ensures forall o: Opt, w :: SCntRej(o, w) == CountRej(o, w)
{
  reveal SSafe(), SMinor(), SCntOk(), SCnt(), STxt(), SMT(), SObjF(), SOF(), SAbs(), SAbsent(), SFitsText(), SMinRej(), SCntRej(), SKind(), SText();
  forall o: Opt ensures SFitsText(o) == TextFits(o) { if o.Some? { StrEq(o.v); } }
  forall o: Opt, w ensures SMinRej(o, w) == MinorRej(o, w) && SCntRej(o, w) == CountRej(o, w) {
    if o.Some? { StrEq(o.v); match o.v { case JNull => case JBool(_) => case JNum(_) => case JStr(_) => case JArr(_) => case JObj(_) => } }
  }
}

lemma PartsEq(pp: Opt)
  ensures SList(pp, U("partitions")) == PartsIn(pp) && SList(pp, U("declared_transformation_rules")) == RulesIn(pp) && SList(pp, U("observed_changed_fields")) == ObsIn(pp)
  ensures forall k, key :: 0 <= k < |PartsIn(pp)| ==> SPF(pp, k, key) == FieldJ(PartsIn(pp)[k], key)
  ensures forall k :: 0 <= k < |PartsIn(pp)| ==> SEL(pp, k) == ExList(PartsIn(pp)[k])
  ensures forall k, j, key :: 0 <= k < |PartsIn(pp)| && 0 <= j < |ExList(PartsIn(pp)[k])| ==> SEF(pp, k, j, key) == FieldJ(ExList(PartsIn(pp)[k])[j], key)
  ensures forall k, key :: 0 <= k < |PartsIn(pp)| ==> SSF(pp, k, key) == Field(SV(PartsIn(pp)[k]), key)
  ensures forall i, key :: 0 <= i < |RulesIn(pp)| ==> SRF(pp, i, key) == FieldJ(RulesIn(pp)[i], key)
  ensures forall k: nat :: k < |PartsIn(pp)| ==> SLabel(pp, k) == Label(PartsIn(pp)[k], k)
  ensures forall key :: SF(pp, key) == Field(pp, key)
{
  reveal SF(), SList(), SObjF(), SOF(), SPF(), SEL(), SEF(), SSF(), SRF(), SLabel();
  FieldsEq();
  forall k: nat | k < |PartsIn(pp)| ensures SLabel(pp, k) == Label(PartsIn(pp)[k], k) { DecNat(k + 1); }
}

lemma C(pp: Opt) ensures var o := Compute(pp); (o.parts == Parts(pp) && o.rules == Rules(pp) && o.tol == Tol(pp) && o.cur == Cur(pp) && o.n == |o.parts| && o.nVar == NotOkP(o.parts, o.n) && o.aCnt == SumCV(o.parts, o.n) && o.aVal == SumVV(o.parts, o.n) && o.nSampled == SampledP(o.parts, o.n) && o.discTotal == DiscP(o.parts, o.n) && o.aOk == (o.aCnt == 0 && Abs(o.aVal) <= o.tol) && o.allOk == (o.n > 0 && o.nVar == 0) && o.incons == (o.n > 1 && o.aOk && !o.allOk) && o.anySampled == (o.nSampled > 0) && o.complete == (o.n > 0 && o.allOk && !o.incons && |o.undecl| == 0 && o.nSampled == 0) && o.undecl == UndeclP(ObsP(ObsIn(pp), |ObsIn(pp)|), |ObsP(ObsIn(pp), |ObsIn(pp)|)|, Fields(o.rules)) && o.nObs == |ObsP(ObsIn(pp), |ObsIn(pp)|)| && o.fits == Fits(pp, o.parts, o.cur) && o.mid == MTxt(Field(pp, U("migration_id"))) && o.asOf == AsOf(pp) && o.aValD == Disp(o.aVal) && o.rej == PartRejP(PartsIn(pp), |PartsIn(pp)|) + RuleRejP(RulesIn(pp), |RulesIn(pp)|) && o.note == NOTE && o.rat == Rationale(o.n, o.nVar, o.tol, o.cur, o.aOk, o.aCnt, o.aVal, o.incons, o.undecl, o.nSampled, o.discTotal))
{ reveal Compute(); }

lemma SumsEq(ps: seq<Part>, n: nat) requires n <= |ps|
  ensures NotOkP(ps, n) == SNotOk(ps, n) && SumCV(ps, n) == SSumCV(ps, n) && SumVV(ps, n) == SSumVV(ps, n) && SampledP(ps, n) == SNSampled(ps, n) && DiscP(ps, n) == SDiscSum(ps, n) && BoundP(ps, n) == SBoundN(ps, n)
  ensures NotOkP(ps, n) <= n && SampledP(ps, n) <= n && (NotOkP(ps, n) == 0 <==> forall k :: 0 <= k < n ==> ps[k].pOk)
  decreases n
{ reveal SNotOk(), SSumCV(), SSumVV(), SNSampled(), SDiscSum(), SBoundN(); FieldsEq(); if n > 0 { SumsEq(ps, n - 1); ExEq(ps[n - 1].ex, |ps[n - 1].ex|); } }
lemma ExEq(es: seq<Ex>, n: nat) requires n <= |es| ensures SumC(es, n) == SExC(es, n) && SumV(es, n) == SExV(es, n) && ExAbs(es, n) == SExAbs(es, n) decreases n
{ reveal SExC(), SExV(), SExAbs(); FieldsEq(); if n > 0 { ExEq(es, n - 1); } }

// The partitions, field by field.
lemma A1(pp: Opt)
  ensures var o := Compute(pp); o.n == |o.parts| && |o.parts| == |SList(pp, U("partitions"))|
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> o.parts[k].lab == SLabel(pp, k) && o.parts[k].src == SCnt(SPF(pp, k, U("source_record_count"))) && o.parts[k].tgt == SCnt(SPF(pp, k, U("target_record_count"))) && o.parts[k].st == SMinor(SPF(pp, k, U("source_control_total_minor_units"))) && o.parts[k].tt == SMinor(SPF(pp, k, U("target_control_total_minor_units")))
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> |o.parts[k].ex| == |SEL(pp, k)| && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].code == STxt(SEF(pp, k, j, U("reason_code")), U("unclassified")) && o.parts[k].ex[j].cnt == SCnt(SEF(pp, k, j, U("excluded_record_count"))) && o.parts[k].ex[j].val == SMinor(SEF(pp, k, j, U("excluded_value_minor_units")))
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> o.parts[k].exC == SExC(o.parts[k].ex, |o.parts[k].ex|) && o.parts[k].exV == SExV(o.parts[k].ex, |o.parts[k].ex|)
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> o.parts[k].expC == o.parts[k].src - o.parts[k].exC && o.parts[k].cVar == o.parts[k].tgt - o.parts[k].expC
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> o.parts[k].expV == o.parts[k].st - o.parts[k].exV && o.parts[k].vVar == o.parts[k].tt - o.parts[k].expV
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> (o.parts[k].cOk <==> o.parts[k].cVar == 0) && (o.parts[k].vOk <==> -o.tol <= o.parts[k].vVar <= o.tol) && (o.parts[k].pOk <==> o.parts[k].cOk && o.parts[k].vOk)
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> (o.parts[k].sampled <==> SSF(pp, k, U("sampled")) == Some(JBool(true))) && o.parts[k].sSize == (if o.parts[k].sampled then SCnt(SSF(pp, k, U("sample_size"))) else 0) && o.parts[k].sDisc == (if o.parts[k].sampled then SCnt(SSF(pp, k, U("discrepancies_found"))) else 0)
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.parts| ==> o.parts[k].stD == SDisp(o.parts[k].st) && o.parts[k].ttD == SDisp(o.parts[k].tt) && o.parts[k].exVD == SDisp(o.parts[k].exV) && o.parts[k].expVD == SDisp(o.parts[k].expV) && o.parts[k].vVarD == SDisp(o.parts[k].vVar) && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].disp == SDisp(o.parts[k].ex[j].val)
{
  C(pp); PartsEq(pp); FieldsEq();
  var o := Compute(pp); var a := PartsIn(pp);
  forall k | 0 <= k < |o.parts| ensures o.parts[k].exC == SExC(o.parts[k].ex, |o.parts[k].ex|) && o.parts[k].exV == SExV(o.parts[k].ex, |o.parts[k].ex|) && o.parts[k].stD == SDisp(o.parts[k].st) && o.parts[k].ttD == SDisp(o.parts[k].tt) && o.parts[k].exVD == SDisp(o.parts[k].exV) && o.parts[k].expVD == SDisp(o.parts[k].expV) && o.parts[k].vVarD == SDisp(o.parts[k].vVar) && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].disp == SDisp(o.parts[k].ex[j].val) {
    var p := o.parts[k];
    ExEq(p.ex, |p.ex|);
    DispEq(p.st); DispEq(p.tt); DispEq(p.exV); DispEq(p.expV); DispEq(p.vVar);
    forall j | 0 <= j < |p.ex| ensures p.ex[j].disp == SDisp(p.ex[j].val) { DispEq(p.ex[j].val); }
  }
}

// Fits, the top-level fields and the aggregates.
lemma TextEq(pp: Opt) ensures STextOk(pp) <==> (forall raw :: raw in PartsIn(pp) ==> PartTextOk(raw))
{
  PartsEq(pp); FieldsEq(); var a := PartsIn(pp);
  reveal STextOk();
  if forall raw :: raw in a ==> PartTextOk(raw) {
    forall k | 0 <= k < |a| ensures (forall j :: 0 <= j < |SEL(pp, k)| ==> SFitsText(SEF(pp, k, j, U("excluded_record_count"))) && SFitsText(SEF(pp, k, j, U("excluded_value_minor_units")))) {
      assert a[k] in a; var el := ExList(a[k]);
      forall j | 0 <= j < |SEL(pp, k)| ensures SFitsText(SEF(pp, k, j, U("excluded_record_count"))) && SFitsText(SEF(pp, k, j, U("excluded_value_minor_units"))) { assert el[j] in el; }
    }
    forall k | 0 <= k < |a| ensures SFitsText(SPF(pp, k, U("source_record_count"))) && SFitsText(SPF(pp, k, U("source_control_total_minor_units"))) && SFitsText(SPF(pp, k, U("target_record_count"))) && SFitsText(SPF(pp, k, U("target_control_total_minor_units"))) && (SSF(pp, k, U("sampled")) == Some(JBool(true)) ==> SFitsText(SSF(pp, k, U("sample_size"))) && SFitsText(SSF(pp, k, U("discrepancies_found")))) { assert a[k] in a; }
  }
  if STextOk(pp) {
    forall raw | raw in a ensures PartTextOk(raw) {
      var k :| 0 <= k < |a| && a[k] == raw;
      forall e | e in ExList(raw) ensures TextFits(FieldJ(e, U("excluded_record_count"))) && TextFits(FieldJ(e, U("excluded_value_minor_units"))) { var j :| 0 <= j < |ExList(raw)| && ExList(raw)[j] == e; }
    }
  }
}
lemma A2(pp: Opt)
  ensures var o := Compute(pp); o.fits <==> SBound(o.parts) <= TWO53 && o.tol <= TWO53 && STextOk(pp) && (forall k :: 0 <= k < |o.cur| ==> o.cur[k] < 128)
{
  C(pp); reveal SBound();
  var o := Compute(pp);
  SumsEq(o.parts, |o.parts|); TextEq(pp);
}
lemma A2b(pp: Opt)
  ensures var o := Compute(pp); o.tol == (if SF(pp, U("reconciliation_tolerance_minor_units")).Some? && SF(pp, U("reconciliation_tolerance_minor_units")).v.JNum? && SF(pp, U("reconciliation_tolerance_minor_units")).v.r >= 0.0 then SF(pp, U("reconciliation_tolerance_minor_units")).v.r.Floor else 0)
{
  C(pp); reveal SF();
}
lemma A2c(pp: Opt)
  ensures var o := Compute(pp); o.cur == (if SMT(SF(pp, U("currency"))).AText? then SUp(SMT(SF(pp, U("currency"))).t) else U("USD"))
{
  C(pp); reveal SF(), SMT();
  var c := MTxt(Field(pp, U("currency")));
  if c.AText? { UpEq(c.t); }
}
lemma A2d(pp: Opt)
  ensures var o := Compute(pp); o.mid == SMT(SF(pp, U("migration_id"))) && o.asOf == (if SF(pp, U("as_of")).Some? && SF(pp, U("as_of")).v.JStr? && SIso(SF(pp, U("as_of")).v.s) then AText(SF(pp, U("as_of")).v.s) else NoText)
{
  C(pp); reveal SF(), SMT();
  var t := Field(pp, U("as_of"));
  if t.Some? && t.v.JStr? { assert IsoDate(t.v.s) <==> SIso(t.v.s) by { reveal SIso(); if IsoDate(t.v.s) { forall k | 0 <= k < 10 && k != 4 && k != 7 ensures 48 <= t.v.s[k] <= 57 { } } } }
}

lemma A3(pp: Opt)
  ensures var o := Compute(pp); o.nVar == SNotOk(o.parts, |o.parts|)
  ensures var o := Compute(pp); o.aCnt == SSumCV(o.parts, |o.parts|) && o.aVal == SSumVV(o.parts, |o.parts|) && o.aValD == SDisp(o.aVal)
  ensures var o := Compute(pp); o.aOk <==> o.aCnt == 0 && -o.tol <= o.aVal <= o.tol
  ensures var o := Compute(pp); o.allOk <==> |o.parts| > 0 && forall k :: 0 <= k < |o.parts| ==> o.parts[k].pOk
  ensures var o := Compute(pp); o.incons <==> |o.parts| > 1 && o.aOk && !o.allOk
  ensures var o := Compute(pp); o.nSampled == SNSampled(o.parts, |o.parts|) && o.discTotal == SDiscSum(o.parts, |o.parts|) && (o.anySampled <==> o.nSampled > 0)
  ensures var o := Compute(pp); 0 <= o.nVar <= o.n && 0 <= o.nSampled <= o.n && (o.allOk <==> o.n > 0 && o.nVar == 0) && (o.complete ==> o.nSampled == 0 && o.nObs >= 0) && (o.incons ==> o.n >= 2 && o.nVar >= 1)
{
  C(pp); var o := Compute(pp); SumsEq(o.parts, |o.parts|); DispEq(o.aVal);
}

lemma RulesFacts(pp: Opt)
  ensures var o := Compute(pp); |o.rules| == |SList(pp, U("declared_transformation_rules"))| && forall i :: 0 <= i < |o.rules| ==> o.rules[i].field == STxt(SRF(pp, i, U("field")), U("UNLABELLED-") + SDec(i + 1)) && o.rules[i].desc == SMT(SRF(pp, i, U("description")))
{
  C(pp); PartsEq(pp); FieldsEq();
  var o := Compute(pp);
  forall i | 0 <= i < |o.rules| ensures o.rules[i].field == STxt(SRF(pp, i, U("field")), U("UNLABELLED-") + SDec(i + 1)) { DecNat(i + 1); }
}
lemma ObsEq(a: seq<J>, n: nat) requires n <= |a| ensures ObsP(a, n) == SObs(a[..n]) decreases n {
  reveal SObs();
  if n > 0 { ObsEq(a, n - 1); assert a[..n][..n - 1] == a[..n - 1]; assert a[..n][n - 1] == a[n - 1]; }
}
lemma UndeclEq(obs: seq<seq<int>>, n: nat, rs: seq<Rule>) requires n <= |obs| ensures UndeclP(obs, n, Fields(rs)) == SUndecl(obs[..n], rs) decreases n {
  reveal SUndecl();
  if n > 0 {
    UndeclEq(obs, n - 1, rs); assert obs[..n][..n - 1] == obs[..n - 1]; assert obs[..n][n - 1] == obs[n - 1];
    var f := obs[n - 1];
    assert (f in Fields(rs)) <==> exists i :: 0 <= i < |rs| && rs[i].field == f by {
      if f in Fields(rs) { var i :| 0 <= i < |Fields(rs)| && Fields(rs)[i] == f; assert rs[i].field == f; }
      if exists i :: 0 <= i < |rs| && rs[i].field == f { var i :| 0 <= i < |rs| && rs[i].field == f; assert Fields(rs)[i] == f; }
    }
  }
}

// Rules, observed fields, completeness.
lemma A4(pp: Opt)
  ensures var o := Compute(pp); |o.rules| == |SList(pp, U("declared_transformation_rules"))| && forall i :: 0 <= i < |o.rules| ==> o.rules[i].field == STxt(SRF(pp, i, U("field")), U("UNLABELLED-") + SDec(i + 1)) && o.rules[i].desc == SMT(SRF(pp, i, U("description")))
  ensures var o := Compute(pp); o.nObs == |SObs(SList(pp, U("observed_changed_fields")))| && o.undecl == SUndecl(SObs(SList(pp, U("observed_changed_fields"))), o.rules)
  ensures var o := Compute(pp); o.complete <==> o.allOk && !o.incons && o.undecl == [] && !o.anySampled
{
  RulesFacts(pp); C(pp); PartsEq(pp);
  var o := Compute(pp); var a := ObsIn(pp);
  ObsEq(a, |a|); assert a[..|a|] == a;
  var obs := ObsP(a, |a|);
  UndeclEq(obs, |obs|, o.rules); assert obs[..|obs|] == obs;
}

// The rejected inputs.
lemma ExRejEq(pp: Opt, k: nat, n: nat) requires k < |PartsIn(pp)| && n <= |ExList(PartsIn(pp)[k])|
  ensures ExRejP(ExList(PartsIn(pp)[k]), n, Label(PartsIn(pp)[k], k)) == SERej(pp, k, n) decreases n
{
  reveal SERej(), SPre();
  PartsEq(pp); FieldsEq();
  if n > 0 { ExRejEq(pp, k, n - 1); DecNat(n - 1); }
}
lemma OnePRejEq(pp: Opt, k: nat) requires k < |PartsIn(pp)| ensures OnePartRej(PartsIn(pp)[k], k) == SOnePRej(pp, k)
{
  reveal SOnePRej(), SPre();
  PartsEq(pp); FieldsEq();
  ExRejEq(pp, k, |ExList(PartsIn(pp)[k])|);
}
lemma PRejEq(pp: Opt, n: nat) requires n <= |PartsIn(pp)| ensures PartRejP(PartsIn(pp), n) == SPRej(pp, n) decreases n
{
  reveal SPRej();
  if n > 0 { PRejEq(pp, n - 1); OnePRejEq(pp, n - 1); }
}
lemma RRejEq(pp: Opt, n: nat) requires n <= |RulesIn(pp)| ensures RuleRejP(RulesIn(pp), n) == SRRej(pp, n) decreases n
{
  reveal SRRej();
  if n > 0 { RRejEq(pp, n - 1); PartsEq(pp); FieldsEq(); DecNat(n - 1); }
}
lemma A5(pp: Opt)
  ensures var o := Compute(pp); o.rej == SPRej(pp, |SList(pp, U("partitions"))|) + SRRej(pp, |SList(pp, U("declared_transformation_rules"))|)
{
  C(pp); PartsEq(pp); PRejEq(pp, |PartsIn(pp)|); RRejEq(pp, |RulesIn(pp)|);
}

// The rationale.
lemma RatShape(n: nat, nv: nat, tol: int, cur: seq<int>, aok: bool, acv: int, avv: int, incons: bool, undecl: seq<seq<int>>, ns: nat, sdt: int)
  ensures var r := Rationale(n, nv, tol, cur, aok, acv, avv, incons, undecl, ns, sdt);
    |r| == 3 + (if incons then 1 else 0) + (if |undecl| > 0 then 1 else 0) + (if ns > 0 then 1 else 0) && r[|r| - 1] == RAT_LAST && r[0] == RatFirst(n, nv, tol, cur) && r[1] == RatAgg(aok, acv, avv, cur)
    && (incons ==> r[2] == U("The aggregate reconciles while ") + Nat(nv) + U(" of ") + Nat(n) + T_INCONS)
    && (|undecl| > 0 ==> r[if incons then 3 else 2] == Nat(|undecl|) + U(" observed changed field(s) have no declared transformation rule: ") + JoinC(undecl) + U("."))
    && (ns > 0 ==> r[|r| - 2] == Nat(ns) + U(" of ") + Nat(n) + U(" partition(s) were verified by sampling only (") + IntText(sdt) + T_SAMPLED)
{}
lemma A6(pp: Opt)
  ensures var o := Compute(pp); |o.rat| == 3 + (if o.incons then 1 else 0) + (if o.undecl != [] then 1 else 0) + (if o.anySampled then 1 else 0) && o.rat[|o.rat| - 1] == RAT_LAST && o.note == NOTE
  ensures var o := Compute(pp); o.rat[0] == (if o.n > 0 then SDec(o.n) + U(" declared partition") + (if o.n == 1 then [] else U("s")) + U(" evaluated; ") + SInt(o.n - o.nVar) + U(" of ") + SDec(o.n) + U(" reconcile in both count and value within the declared ") + SDisp(o.tol) + U(" ") + o.cur + U(" tolerance.") else NO_PARTS)
  ensures var o := Compute(pp); o.rat[1] == (if o.aOk then U("Aggregate (sum of declared partitions) reconciles: count variance ") else U("Aggregate does NOT reconcile: count variance ")) + SInt(o.aCnt) + U(", value variance ") + SDisp(o.aVal) + U(" ") + o.cur + U(".")
{
  C(pp); var o := Compute(pp);
  RatShape(o.n, o.nVar, o.tol, o.cur, o.aOk, o.aCnt, o.aVal, o.incons, o.undecl, o.nSampled, o.discTotal);
  DecNat(o.n); IntEq(o.n - o.nVar); IntEq(o.aCnt); DispEq(o.tol); DispEq(o.aVal);
}
lemma A7(pp: Opt)
  ensures var o := Compute(pp); |o.rat| == 3 + (if o.incons then 1 else 0) + (if o.undecl != [] then 1 else 0) + (if o.anySampled then 1 else 0) && 0 <= o.nSampled && 0 <= o.nVar && o.n == |o.parts|
  ensures var o := Compute(pp); o.incons ==> o.rat[2] == U("The aggregate reconciles while ") + SDec(o.nVar) + U(" of ") + SDec(o.n) + T_INCONS
  ensures var o := Compute(pp); o.undecl != [] ==> o.rat[if o.incons then 3 else 2] == SDec(|o.undecl|) + U(" observed changed field(s) have no declared transformation rule: ") + SJoin(o.undecl) + U(".")
  ensures var o := Compute(pp); o.anySampled ==> o.rat[|o.rat| - 2] == SDec(o.nSampled) + U(" of ") + SDec(o.n) + U(" partition(s) were verified by sampling only (") + SInt(o.discTotal) + T_SAMPLED
{
  C(pp); var o := Compute(pp); A6(pp);
  RatShape(o.n, o.nVar, o.tol, o.cur, o.aOk, o.aCnt, o.aVal, o.incons, o.undecl, o.nSampled, o.discTotal);
  DecNat(o.n); DecNat(o.nVar); DecNat(|o.undecl|); DecNat(o.nSampled); IntEq(o.discTotal); JoinEq(o.undecl);
}

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.fits <==> SBound(o.parts) <= TWO53 && o.tol <= TWO53 && STextOk(pp) && (forall k :: 0 <= k < |o.cur| ==> o.cur[k] < 128);
  assert o.n == |o.parts| && |o.parts| == |SList(pp, U("partitions"))|;
  assert forall k :: 0 <= k < |o.parts| ==> o.parts[k].lab == SLabel(pp, k) && o.parts[k].src == SCnt(SPF(pp, k, U("source_record_count"))) && o.parts[k].tgt == SCnt(SPF(pp, k, U("target_record_count"))) && o.parts[k].st == SMinor(SPF(pp, k, U("source_control_total_minor_units"))) && o.parts[k].tt == SMinor(SPF(pp, k, U("target_control_total_minor_units")));
  assert forall k :: 0 <= k < |o.parts| ==> |o.parts[k].ex| == |SEL(pp, k)| && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].code == STxt(SEF(pp, k, j, U("reason_code")), U("unclassified")) && o.parts[k].ex[j].cnt == SCnt(SEF(pp, k, j, U("excluded_record_count"))) && o.parts[k].ex[j].val == SMinor(SEF(pp, k, j, U("excluded_value_minor_units")));
  assert forall k :: 0 <= k < |o.parts| ==> o.parts[k].exC == SExC(o.parts[k].ex, |o.parts[k].ex|) && o.parts[k].exV == SExV(o.parts[k].ex, |o.parts[k].ex|);
  assert forall k :: 0 <= k < |o.parts| ==> o.parts[k].expC == o.parts[k].src - o.parts[k].exC && o.parts[k].cVar == o.parts[k].tgt - o.parts[k].expC;
  assert forall k :: 0 <= k < |o.parts| ==> o.parts[k].expV == o.parts[k].st - o.parts[k].exV && o.parts[k].vVar == o.parts[k].tt - o.parts[k].expV;
  assert forall k :: 0 <= k < |o.parts| ==> (o.parts[k].cOk <==> o.parts[k].cVar == 0) && (o.parts[k].vOk <==> -o.tol <= o.parts[k].vVar <= o.tol) && (o.parts[k].pOk <==> o.parts[k].cOk && o.parts[k].vOk);
  assert forall k :: 0 <= k < |o.parts| ==> (o.parts[k].sampled <==> SSF(pp, k, U("sampled")) == Some(JBool(true))) && o.parts[k].sSize == (if o.parts[k].sampled then SCnt(SSF(pp, k, U("sample_size"))) else 0) && o.parts[k].sDisc == (if o.parts[k].sampled then SCnt(SSF(pp, k, U("discrepancies_found"))) else 0);
  assert forall k :: 0 <= k < |o.parts| ==> o.parts[k].stD == SDisp(o.parts[k].st) && o.parts[k].ttD == SDisp(o.parts[k].tt) && o.parts[k].exVD == SDisp(o.parts[k].exV) && o.parts[k].expVD == SDisp(o.parts[k].expV) && o.parts[k].vVarD == SDisp(o.parts[k].vVar) && forall j :: 0 <= j < |o.parts[k].ex| ==> o.parts[k].ex[j].disp == SDisp(o.parts[k].ex[j].val);
  assert o.tol == (if SF(pp, U("reconciliation_tolerance_minor_units")).Some? && SF(pp, U("reconciliation_tolerance_minor_units")).v.JNum? && SF(pp, U("reconciliation_tolerance_minor_units")).v.r >= 0.0 then SF(pp, U("reconciliation_tolerance_minor_units")).v.r.Floor else 0);
  assert o.cur == (if SMT(SF(pp, U("currency"))).AText? then SUp(SMT(SF(pp, U("currency"))).t) else U("USD"));
  assert o.mid == SMT(SF(pp, U("migration_id"))) && o.asOf == (if SF(pp, U("as_of")).Some? && SF(pp, U("as_of")).v.JStr? && SIso(SF(pp, U("as_of")).v.s) then AText(SF(pp, U("as_of")).v.s) else NoText);
  assert o.nVar == SNotOk(o.parts, |o.parts|);
  assert o.aCnt == SSumCV(o.parts, |o.parts|) && o.aVal == SSumVV(o.parts, |o.parts|) && o.aValD == SDisp(o.aVal);
  assert o.aOk <==> o.aCnt == 0 && -o.tol <= o.aVal <= o.tol;
  assert o.allOk <==> |o.parts| > 0 && forall k :: 0 <= k < |o.parts| ==> o.parts[k].pOk;
  assert o.incons <==> |o.parts| > 1 && o.aOk && !o.allOk;
  assert |o.rules| == |SList(pp, U("declared_transformation_rules"))| && forall i :: 0 <= i < |o.rules| ==> o.rules[i].field == STxt(SRF(pp, i, U("field")), U("UNLABELLED-") + SDec(i + 1)) && o.rules[i].desc == SMT(SRF(pp, i, U("description")));
  assert o.nObs == |SObs(SList(pp, U("observed_changed_fields")))| && o.undecl == SUndecl(SObs(SList(pp, U("observed_changed_fields"))), o.rules);
  assert o.nSampled == SNSampled(o.parts, |o.parts|) && o.discTotal == SDiscSum(o.parts, |o.parts|) && (o.anySampled <==> o.nSampled > 0);
  assert o.complete <==> o.allOk && !o.incons && o.undecl == [] && !o.anySampled;
  assert 0 <= o.nVar <= o.n && 0 <= o.nSampled <= o.n && (o.allOk <==> o.n > 0 && o.nVar == 0) && (o.complete ==> o.nSampled == 0 && o.nObs >= 0) && (o.incons ==> o.n >= 2 && o.nVar >= 1);
  assert o.rej == SPRej(pp, |SList(pp, U("partitions"))|) + SRRej(pp, |SList(pp, U("declared_transformation_rules"))|);
  assert |o.rat| == 3 + (if o.incons then 1 else 0) + (if o.undecl != [] then 1 else 0) + (if o.anySampled then 1 else 0) && o.rat[|o.rat| - 1] == RAT_LAST && o.note == NOTE;
  assert o.rat[0] == (if o.n > 0 then SDec(o.n) + U(" declared partition") + (if o.n == 1 then [] else U("s")) + U(" evaluated; ") + SInt(o.n - o.nVar) + U(" of ") + SDec(o.n) + U(" reconcile in both count and value within the declared ") + SDisp(o.tol) + U(" ") + o.cur + U(" tolerance.") else NO_PARTS);
  assert o.rat[1] == (if o.aOk then U("Aggregate (sum of declared partitions) reconciles: count variance ") else U("Aggregate does NOT reconcile: count variance ")) + SInt(o.aCnt) + U(", value variance ") + SDisp(o.aVal) + U(" ") + o.cur + U(".");
  assert o.incons ==> o.rat[2] == U("The aggregate reconciles while ") + SDec(o.nVar) + U(" of ") + SDec(o.n) + T_INCONS;
  assert o.undecl != [] ==> o.rat[if o.incons then 3 else 2] == SDec(|o.undecl|) + U(" observed changed field(s) have no declared transformation rule: ") + SJoin(o.undecl) + U(".");
  assert o.anySampled ==> o.rat[|o.rat| - 2] == SDec(o.nSampled) + U(" of ") + SDec(o.n) + U(" partition(s) were verified by sampling only (") + SInt(o.discTotal) + T_SAMPLED;
}

// ---- Witnesses ----

// display() writes a sign, the whole units and two minor-unit digits, and text is upper-cased.
lemma WitnessDisplay()
  ensures Disp(-5) == [45, 48, 46, 48, 53] && Disp(12345) == [49, 50, 51, 46, 52, 53] && Disp(0) == [48, 46, 48, 48]
  ensures Upper([101, 117, 114]) == [69, 85, 82]
{
  assert Nat(0) == [48] && Nat(5) == [53] && Nat(45) == [52, 53] && Nat(123) == [49, 50, 51];
}

// Two partitions whose count variances are +5 and -5 net to an aggregate of 0 while both break: the
// aggregate reconciles, yet two of two partitions are not complete (the partition-inconsistent case).
lemma WitnessNetOut()
  ensures var p1 := Part([], 10, 0, [], 15, 0, [], [], 0, 0, [], 10, 0, [], 5, 0, [], false, true, false, false, 0, 0);
          var p2 := Part([], 10, 0, [], 5, 0, [], [], 0, 0, [], 10, 0, [], -5, 0, [], false, true, false, false, 0, 0);
          SumCV([p1, p2], 2) == 0 && SumVV([p1, p2], 2) == 0 && NotOkP([p1, p2], 2) == 2
  ensures var e := [Ex([], 3, 250, []), Ex([], 2, -50, [])]; SumC(e, 2) == 5 && SumV(e, 2) == 200
{
}
