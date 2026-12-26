// Model of compute().output_payload for art-499-check-safeguarding-reconciliation.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| {
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k)
}
// x.k: undefined unless x is a plain object holding k
function Get(x: Opt<J>, k: seq<int>): Opt<J> { match x case Some(JObj(o)) => Find(o, k) case _ => None }

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + Digits(-n) else Digits(n) }
predicate IsInt(r: real) { r.Floor as real == r }
const MAXSAFE: real := 9007199254740991.0
// typeof v === 'number' && Number.isSafeInteger(v)
predicate Safe(v: Opt<J>) { v.Some? && v.v.JNum? && IsInt(v.v.r) && -MAXSAFE <= v.v.r <= MAXSAFE }

// String(v); None for a number the model does not write (not a whole number below 10^21 in size)
function NumText(r: real): Opt<seq<int>> { if !IsInt(r) || r >= 1000000000000000000000.0 || r <= -1000000000000000000000.0 then None else Some(IntText(r.Floor)) }
function Str(x: J): Opt<seq<int>> decreases x, 1 {
  match x
  case JNull => Some(U("null"))
  case JBool(b) => Some(if b then U("true") else U("false"))
  case JNum(r) => NumText(r)
  case JStr(s) => Some(s)
  case JObj(_) => Some(U("[object Object]"))
  case JArr(a) => Join(a)
}
function Join(a: seq<J>): Opt<seq<int>> decreases a, 0 {
  if |a| == 0 then Some([])
  else
    var e := if a[0] == JNull then Some([]) else Str(a[0]);
    var r := Join(a[1..]);
    if e.None? || r.None? then None else Some(e.v + (if |a| > 1 then [44] else []) + r.v)
}
predicate NonEmptyStr(v: Opt<J>) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
predicate Present(v: Opt<J>) { v.Some? && v.v != JNull && (v.v.JStr? ==> |Trim(v.v.s)| > 0) }
predicate IsDig(c: int) { 48 <= c <= 57 }
// /^\d{4}-\d{2}-\d{2}$/
predicate IsoShape(s: seq<int>) { |s| == 10 && s[4] == 45 && s[7] == 45 && forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDig(s[i]) }
// toUpperCase for Latin-1 and a few more letters; None when the text has a code unit the model does not map
function Up1(c: int): Opt<seq<int>> {
  if 97 <= c <= 122 || (0xE0 <= c <= 0xFE && c != 0xF7) then Some([c - 32])
  else if c == 0xDF then Some([83, 83]) else if c == 0xFF then Some([0x178]) else if c == 0xB5 then Some([0x39C]) else if c == 0x17F then Some([83])
  else if c < 0x100 || c == 0x130 || c == 0x212A || 0xFF10 <= c <= 0xFF19 || c == 0xD83D || c == 0xDE00 then Some([c]) else None
}
function Upper(s: seq<int>): Opt<seq<int>> decreases |s| {
  if |s| == 0 then Some([])
  else var h := Up1(s[0]); var r := Upper(s[1..]); if h.None? || r.None? then None else Some(h.v + r.v)
}

// 2dp display of an integer number of minor units
function Pad2(n: nat): seq<int> requires n < 100 { if n < 10 then [48, 48 + n] else Digits(n) }
function Disp(m: int): seq<int> { var a := if m < 0 then -m else m; (if m < 0 then [45] else []) + Digits(a / 100) + [46] + Pad2(a % 100) }

datatype Sup = SNull | SNum(r: real) | SText(t: seq<int>)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: Sup)
function TypeOf(j: J): seq<int> { match j case JStr(_) => U("string") case JBool(_) => U("boolean") case _ => U("object") }
// toMinorUnits: the amount used, and the rejection if any; fits is false when String(v) is not written
datatype MU = MU(amt: int, rej: seq<Rej>, fits: bool)
function ToMinor(v: Opt<J>, where: seq<int>): MU {
  if Safe(v) then MU(v.v.r.Floor, [], true)
  else if v.None? || v.v == JNull || v.v == JStr([]) then MU(0, [Rej(where, U("absent"), SNull)], true)
  else match v.v
    case JNum(r) => MU(0, [Rej(where, U("not a safe integer number of minor units"), SNum(r))], true)
    case _ => var t := Str(v.v); MU(0, [Rej(where, U("expected an integer number of minor units, got ") + TypeOf(v.v), SText(if t.Some? then t.v else []))], t.Some?)
}

const TYPES: seq<seq<int>> := [U("relevant_funds_bank_account"), U("segregated_not_yet_placed"), U("relevant_assets"), U("insurance_or_guarantee")]
datatype Comp = Comp(ref: seq<int>, ctype: seq<int>, counted: bool, amount: int, disp: seq<int>, excluded: int)
datatype CR = CR(c: Comp, rej: seq<Rej>, fits: bool)
function Where(i: nat, f: string): seq<int> { U("safeguarding_resource_components[") + Digits(i) + U("].") + U(f) }
function OneComp(c0: J, i: nat): CR {
  var c := if c0.JObj? || c0.JArr? then Some(c0) else Some(JObj([]));
  var ar := Get(c, U("account_ref")); var ct := Get(c, U("component_type")); var me := Get(c, U("method"));
  var ref := if NonEmptyStr(ar) then Trim(ar.v.s) else U("UNLABELLED-") + Digits(i + 1);
  var st := if NonEmptyStr(ct) then Trim(ct.v.s) else if NonEmptyStr(me) then Trim(me.v.s) else [];
  var rec := st in TYPES;
  var tr := if st == [] then [Rej(Where(i, "component_type"), U("absent"), SNull)]
    else if !rec then [Rej(Where(i, "component_type"), U("not one of the four CASS 15.8.26R safeguarding resource component types"), SText(st))] else [];
  var am := Get(c, U("amount_minor_units"));
  var mu := ToMinor(if am.Some? then am else Get(c, U("amount")), Where(i, "amount_minor_units"));
  CR(Comp(ref, if rec then st else U("unclassified"), rec, if rec then mu.amt else 0, Disp(if rec then mu.amt else 0), if rec then 0 else mu.amt), tr + mu.rej, mu.fits)
}
function Comps(a: seq<J>, i: nat): seq<CR> decreases |a| { if |a| == 0 then [] else [OneComp(a[0], i)] + Comps(a[1..], i + 1) }
function SumC(c: seq<CR>): int decreases |c| { if |c| == 0 then 0 else SumC(c[..|c| - 1]) + c[|c| - 1].c.amount }
function SumT(c: seq<CR>, t: seq<int>): int decreases |c| { if |c| == 0 then 0 else SumT(c[..|c| - 1], t) + (if c[|c| - 1].c.ctype == t then c[|c| - 1].c.amount else 0) }
function RejC(c: seq<CR>): seq<Rej> decreases |c| { if |c| == 0 then [] else RejC(c[..|c| - 1]) + c[|c| - 1].rej }

datatype Verdict = Reconciled | Shortfall | Excess | Indeterminate
datatype Dir = Level | Below | Above | NotEvaluated
datatype Cite = Cite(key: seq<int>, id: seq<int>)
datatype Out = Out(asOf: Opt<seq<int>>, currency: seq<int>, external: bool, verdict: Verdict, dir: Dir,
  req: int, reqDisp: seq<int>, res: int, resDisp: seq<int>, diff: int, diffDisp: seq<int>, tol: int, tolDisp: seq<int>, within: bool,
  comps: seq<Comp>, subtotals: seq<(seq<int>, int, seq<int>)>, rejected: seq<Rej>, rationale: seq<seq<int>>, missing: seq<seq<int>>, fits: bool)

const EXPONENT: int := 2
const RULESET: seq<(seq<int>, seq<int>)> := [(U("ruleset_id"), U("FCA-CASS15-PS25-12")), (U("ruleset_label"), U("FCA CASS 15 safeguarding rules, as made by PS25/12")),
  (U("in_force_from"), U("2026-05-07")), (U("field_set_version"), U("1.0.0")), (U("sourced_from"), U("handbook.fca.org.uk")), (U("sourced_on"), U("2026-07-30"))]
// every citation's scheme, in-force date, mapper, mapping date and address
const CITE_FIXED: seq<(seq<int>, seq<int>)> := [(U("scheme"), U("fca-handbook")), (U("in_force_from"), U("2026-05-07")), (U("mapped_by"), U("AINumbers CASS15-K-1")),
  (U("mapped_at"), U("2026-07-30")), (U("uri"), U("https://handbook.fca.org.uk/handbook/cass15/cass15s8"))]
const NOTE: seq<int> := U("Deterministic UK CASS 15 safeguarding reconciliation check over a caller-supplied figure set for one declared as-of date. Single-run and stateless: this tool holds no records, runs on no schedule, and retains nothing. The verdict is an arithmetic comparison of the supplied safeguarding resource against the supplied safeguarding requirement. It is not a determination that the firm has or has not complied with CASS 15, it is not a regulatory filing, and it is not legal advice.")
const CITES: seq<Cite> := [Cite(U("internal_reconciliation"), U("CASS 15.8.10R")), Cite(U("internal_frequency"), U("CASS 15.8.19R")),
  Cite(U("external_reconciliation"), U("CASS 15.8.47R")), Cite(U("external_frequency"), U("CASS 15.8.42R")), Cite(U("safeguarding_resource"), U("CASS 15.8.26R")),
  Cite(U("safeguarding_requirement"), U("CASS 15.8.29G")), Cite(U("discrepancy_treatment"), U("CASS 15.8.50R"))]

function JoinC(s: seq<seq<int>>): seq<int> decreases |s| { if |s| == 0 then [] else if |s| == 1 then s[0] else s[0] + U(", ") + JoinC(s[1..]) }

function Rationale(cur: seq<int>, req: int, res: int, n: nat, diff: int, tol: int, ext: bool, nrej: nat, missing: seq<seq<int>>, v: Verdict): seq<seq<int>> {
  [U("Safeguarding requirement supplied as ") + Disp(req) + [32] + cur + U(" (CASS 15.8.29G).")]
  + [U("Safeguarding resource summed to ") + Disp(res) + [32] + cur + U(" across ") + Digits(n) + U(" supplied component") + (if n == 1 then [] else U("s")) + U(" (CASS 15.8.26R).")]
  + [U("Difference (resource minus requirement) is ") + Disp(diff) + [32] + cur + U("; declared tolerance is ") + Disp(tol) + [32] + cur + U(".")]
  + [U("Evaluated as a ") + (if ext then U("external") else U("internal")) + U(" safeguarding reconciliation (") + (if ext then U("CASS 15.8.47R") else U("CASS 15.8.10R"))
     + U("), which the firm performs no less than once each reconciliation day (") + (if ext then U("CASS 15.8.42R") else U("CASS 15.8.19R")) + U(").")]
  + (if n == 0 then [U("No resource components were supplied, so the resource total is zero by construction. The verdict below is an arithmetic result on that empty set, not a finding that the firm holds nothing.")] else [])
  + (if nrej > 0 then [Digits(nrej) + U(" supplied value") + (if nrej == 1 then U(" was") else U("s were")) + U(" not usable as an integer minor-unit amount or a recognised component type, and ")
       + (if nrej == 1 then U("was") else U("were")) + U(" treated as zero. Each one is named in rejected_inputs.")] else [])
  + [if |missing| > 0 then U("One or more required inputs are missing or blank (") + JoinC(missing) + U("). The verdict is INDETERMINATE: a reconciliation cannot be asserted on incomplete evidence, and no agreement verdict is emitted.")
     else if v == Shortfall then U("On these figures the resource is below the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to pay a shortfall into a relevant funds bank account, or invest it in relevant assets, by the end of the day on which the reconciliation is performed. This is an arithmetic finding about the figures supplied here. It is not a determination that the firm has breached CASS 15, which is for the firm's own records and its safeguarding auditor.")
     else if v == Excess then U("On these figures the resource exceeds the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to withdraw an excess from the accounts holding relevant funds or relevant assets. This is an arithmetic finding about the figures supplied here, not a determination about the firm's compliance.")
     else U("On these figures the resource and the requirement agree within the declared tolerance. This is an arithmetic finding about the figures supplied here, not an opinion on the completeness or accuracy of the underlying records.")]
}

opaque function Compute(pp0: Opt<J>): Out {
  var pp := if pp0.None? || pp0.v == JNull || pp0.v == JBool(false) || pp0.v == JNum(0.0) || pp0.v == JStr([]) then Some(JObj([])) else pp0;
  var ad := Get(pp, U("as_of_date")); var cu := Get(pp, U("currency")); var rt := Get(pp, U("reconciliation_type")); var tl := Get(pp, U("tolerance_minor_units"));
  var missing := (if Present(ad) then [] else [U("as_of_date")]) + (if Present(cu) then [] else [U("currency")])
    + (if Present(rt) then [] else [U("reconciliation_type")]) + (if Present(tl) then [] else [U("tolerance_minor_units")]);
  var asOf := if ad.Some? && ad.v.JStr? && IsoShape(ad.v.s) then Some(ad.v.s) else None;
  var up := if NonEmptyStr(cu) then Upper(Trim(cu.v.s)) else Some(U("GBP"));
  var cur := if up.Some? then up.v else [];
  var ext := rt == Some(JStr(U("external")));
  var r1 := Get(pp, U("safeguarding_requirement_minor_units")); var r2 := Get(pp, U("relevant_funds_total_minor_units"));
  var rq := ToMinor(if r1.Some? then r1 else if r2.Some? then r2 else Get(pp, U("relevant_funds_total")), U("safeguarding_requirement_minor_units"));
  var tm := ToMinor(if tl.None? || tl.v == JNull then Some(JNum(0.0)) else tl, U("tolerance_minor_units"));
  var tol := if tm.amt < 0 then -tm.amt else tm.amt;
  var c1 := Get(pp, U("safeguarding_resource_components")); var c2 := Get(pp, U("component_breakdown"));
  var sup := if c1.Some? && c1.v.JArr? then c1.v.a else if c2.Some? && c2.v.JArr? then c2.v.a else [];
  var cs := Comps(sup, 0);
  var res := SumC(cs);
  var diff := res - rq.amt;
  var within := (if diff < 0 then -diff else diff) <= tol;
  var v := if |missing| > 0 then Indeterminate else if within then Reconciled else if diff < 0 then Shortfall else Excess;
  var rej := rq.rej + tm.rej + RejC(cs);
  Out(asOf, cur, ext, v, if |missing| > 0 then NotEvaluated else if diff == 0 then Level else if diff < 0 then Below else Above,
    rq.amt, Disp(rq.amt), res, Disp(res), diff, Disp(diff), tol, Disp(tol), |missing| == 0 && within,
    seq(|cs|, i requires 0 <= i < |cs| => cs[i].c), seq(4, k requires 0 <= k < 4 => (TYPES[k], SumT(cs, TYPES[k]), Disp(SumT(cs, TYPES[k])))), rej,
    Rationale(cur, rq.amt, res, |cs|, diff, tol, ext, |rej|, missing, v), missing,
    up.Some? && rq.fits && tm.fits && forall i :: 0 <= i < |cs| ==> cs[i].fits)
}

// ---- specification helpers ----
function N(pp: Opt<J>): Opt<J> { if pp.None? || pp.v == JNull || pp.v == JBool(false) || pp.v == JNum(0.0) || pp.v == JStr([]) then Some(JObj([])) else pp }
const REQ: seq<seq<int>> := [U("as_of_date"), U("currency"), U("reconciliation_type"), U("tolerance_minor_units")]
function Supplied(pp: Opt<J>): seq<J> {
  var c1 := Get(N(pp), U("safeguarding_resource_components")); var c2 := Get(N(pp), U("component_breakdown"));
  if c1.Some? && c1.v.JArr? then c1.v.a else if c2.Some? && c2.v.JArr? then c2.v.a else []
}
function ReqIn(pp: Opt<J>): Opt<J> {
  var r1 := Get(N(pp), U("safeguarding_requirement_minor_units")); var r2 := Get(N(pp), U("relevant_funds_total_minor_units"));
  if r1.Some? then r1 else if r2.Some? then r2 else Get(N(pp), U("relevant_funds_total"))
}
function SafeVal(v: Opt<J>): int { if Safe(v) then v.v.r.Floor else 0 }
function AmtIn(c0: J): Opt<J> {
  var c := if c0.JObj? || c0.JArr? then Some(c0) else Some(JObj([]));
  if Get(c, U("amount_minor_units")).Some? then Get(c, U("amount_minor_units")) else Get(c, U("amount"))
}
function AbsI(x: int): int { if x < 0 then -x else x }
function SumAmt(c: seq<Comp>): int decreases |c| { if |c| == 0 then 0 else c[0].amount + SumAmt(c[1..]) }
function SumOf(c: seq<Comp>, t: seq<int>): int decreases |c| { if |c| == 0 then 0 else (if c[0].ctype == t then c[0].amount else 0) + SumOf(c[1..], t) }
// a display text read back: optional minus, digits with one dot, read as a whole number of minor units
function ReadDigits(t: seq<int>): int decreases |t| { if |t| == 0 then 0 else ReadDigits(t[..|t| - 1]) * 10 + (t[|t| - 1] - 48) }
function ReadDisp(t: seq<int>): int {
  var neg := |t| > 0 && t[0] == 45; var b := if neg then t[1..] else t;
  var v := if |b| >= 3 then ReadDigits(b[..|b| - 3] + b[|b| - 2..]) else -1; if neg then -v else v
}
predicate DispShape(t: seq<int>) { |t| >= 4 && t[|t| - 3] == 46 && forall i :: 0 <= i < |t| && i != |t| - 3 ==> (IsDig(t[i]) || (i == 0 && t[i] == 45)) }

// rejections, as the kernel's toMinorUnits and component checks write them
function TolIn(pp: Opt<J>): Opt<J> { var t := Get(N(pp), U("tolerance_minor_units")); if t.None? || t.v == JNull then Some(JNum(0.0)) else t }
function SRej(v: Opt<J>, w: seq<int>): seq<Rej> {
  if Safe(v) then [] else if v.None? || v.v == JNull || v.v == JStr([]) then [Rej(w, U("absent"), SNull)]
  else if v.v.JNum? then [Rej(w, U("not a safe integer number of minor units"), SNum(v.v.r))]
  else [Rej(w, U("expected an integer number of minor units, got ") + (if v.v.JStr? then U("string") else if v.v.JBool? then U("boolean") else U("object")), SText(if Str(v.v).Some? then Str(v.v).v else []))]
}
function SCompType(c0: J): seq<int> {
  var c := if c0.JObj? || c0.JArr? then Some(c0) else Some(JObj([]));
  var ct := Get(c, U("component_type")); var me := Get(c, U("method"));
  if NonEmptyStr(ct) then Trim(ct.v.s) else if NonEmptyStr(me) then Trim(me.v.s) else []
}
function STypeRej(c0: J, i: nat): seq<Rej> {
  var st := SCompType(c0); var w := U("safeguarding_resource_components[") + Digits(i) + U("].") + U("component_type");
  if st == [] then [Rej(w, U("absent"), SNull)] else if st !in TYPES then [Rej(w, U("not one of the four CASS 15.8.26R safeguarding resource component types"), SText(st))] else []
}
function SAllRej(a: seq<J>, n: nat): seq<Rej> requires n <= |a| decreases n {
  if n == 0 then [] else SAllRej(a, n - 1) + STypeRej(a[n - 1], n - 1) + SRej(AmtIn(a[n - 1]), U("safeguarding_resource_components[") + Digits(n - 1) + U("].") + U("amount_minor_units"))
}
// the missing fields joined with ", ", built from the left
function SJoin(s: seq<seq<int>>): seq<int> decreases |s| { if |s| == 0 then [] else if |s| == 1 then s[0] else SJoin(s[..|s| - 1]) + U(", ") + s[|s| - 1] }

// ---- lemmas ----
lemma DigitsRead(n: nat) ensures ReadDigits(Digits(n)) == n && |Digits(n)| >= 1 && forall i :: 0 <= i < |Digits(n)| ==> IsDig(Digits(n)[i]) decreases n {
  if n >= 10 { DigitsRead(n / 10); assert Digits(n)[..|Digits(n)| - 1] == Digits(n / 10); }
}
lemma DispRead(m: int) ensures ReadDisp(Disp(m)) == m && DispShape(Disp(m)) {
  var a := if m < 0 then -m else m; DigitsRead(a / 100);
  var d := Digits(a / 100); var p := Pad2(a % 100);
  if a % 100 >= 10 { DigitsRead(a % 100); assert |p| == 2; }
  var b := d + [46] + p;
  assert b[..|b| - 3] + b[|b| - 2..] == d + p;
  LReadApp(d, p);
  if m < 0 { assert Disp(m) == [45] + b; assert Disp(m)[1..] == b; } else { assert Disp(m) == b; }
}
lemma LReadApp(d: seq<int>, p: seq<int>) requires |p| == 2 ensures ReadDigits(d + p) == ReadDigits(d) * 100 + (p[0] - 48) * 10 + (p[1] - 48) {
  assert (d + p)[..|d + p| - 1] == d + [p[0]]; assert (d + [p[0]])[..|d| ] == d;
}
lemma CompsAt(a: seq<J>, j: nat) ensures |Comps(a, j)| == |a| && forall i :: 0 <= i < |a| ==> Comps(a, j)[i] == OneComp(a[i], j + i) decreases |a| {
  if |a| > 0 { CompsAt(a[1..], j + 1); }
}
lemma SumMap(cs: seq<CR>) ensures SumC(cs) == SumAmt(seq(|cs|, i requires 0 <= i < |cs| => cs[i].c)) decreases |cs| {
  if |cs| > 0 { var m := seq(|cs|, i requires 0 <= i < |cs| => cs[i].c); SumMap(cs[..|cs| - 1]); assert m[..|cs| - 1] == seq(|cs| - 1, i requires 0 <= i < |cs| - 1 => cs[..|cs| - 1][i].c); SumBack(m); }
}
lemma SumBack(m: seq<Comp>) requires |m| > 0 ensures SumAmt(m) == SumAmt(m[..|m| - 1]) + m[|m| - 1].amount decreases |m| {
  if |m| > 1 { SumBack(m[1..]); assert m[1..][..|m| - 2] == m[1..|m| - 1]; assert m[..|m| - 1][1..] == m[1..|m| - 1]; }
}
lemma SumTMap(cs: seq<CR>, t: seq<int>) ensures SumT(cs, t) == SumOf(seq(|cs|, i requires 0 <= i < |cs| => cs[i].c), t) decreases |cs| {
  if |cs| > 0 { var m := seq(|cs|, i requires 0 <= i < |cs| => cs[i].c); SumTMap(cs[..|cs| - 1], t); assert m[..|cs| - 1] == seq(|cs| - 1, i requires 0 <= i < |cs| - 1 => cs[..|cs| - 1][i].c); SumOfBack(m, t); }
}
lemma SumOfBack(m: seq<Comp>, t: seq<int>) requires |m| > 0 ensures SumOf(m, t) == SumOf(m[..|m| - 1], t) + (if m[|m| - 1].ctype == t then m[|m| - 1].amount else 0) decreases |m| {
  if |m| > 1 { SumOfBack(m[1..], t); assert m[1..][..|m| - 2] == m[1..|m| - 1]; assert m[..|m| - 1][1..] == m[1..|m| - 1]; }
}
lemma TypesFacts() ensures |TYPES| == 4 && |TYPES[0]| == 27 && |TYPES[1]| == 25 && |TYPES[2]| == 15 && |TYPES[3]| == 22 {}
lemma OneOf(t: seq<int>, a: int) requires t in TYPES || a == 0
  ensures (if t == TYPES[0] then a else 0) + (if t == TYPES[1] then a else 0) + (if t == TYPES[2] then a else 0) + (if t == TYPES[3] then a else 0) == a
{ TypesFacts(); }
// counted amounts carry one of the four types and the rest are 0, so the four subtotals add up to the total
lemma SplitSum(c: seq<Comp>) requires forall i :: 0 <= i < |c| ==> (c[i].ctype in TYPES || c[i].amount == 0)
  ensures SumAmt(c) == SumOf(c, TYPES[0]) + SumOf(c, TYPES[1]) + SumOf(c, TYPES[2]) + SumOf(c, TYPES[3]) decreases |c| {
  if |c| > 0 { assert forall i :: 0 <= i < |c| - 1 ==> c[1..][i] == c[i + 1]; SplitSum(c[1..]); OneOf(c[0].ctype, c[0].amount); }
}
lemma UpperNoLower(s: seq<int>) ensures Upper(s).Some? ==> forall i :: 0 <= i < |Upper(s).v| ==> !(97 <= Upper(s).v[i] <= 122) decreases |s| {
  if |s| > 0 { UpperNoLower(s[1..]); }
}
lemma ToMinorAmt(v: Opt<J>, w: seq<int>) ensures ToMinor(v, w).amt == SafeVal(v) {}
lemma G1(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.verdict == (if |o.missing| > 0 then Indeterminate else if AbsI(o.diff) <= o.tol then Reconciled else if o.diff < 0 then Shortfall else Excess)
  ensures o.dir == (if |o.missing| > 0 then NotEvaluated else if o.diff == 0 then Level else if o.diff < 0 then Below else Above)
  ensures o.within == (|o.missing| == 0 && AbsI(o.diff) <= o.tol) && o.diff == o.res - o.req
  ensures o.external <==> Get(N(pp), U("reconciliation_type")) == Some(JStr(U("external")))
  ensures o.rationale == [U("Safeguarding requirement supplied as ") + o.reqDisp + [32] + o.currency + U(" (CASS 15.8.29G)."), U("Safeguarding resource summed to ") + o.resDisp + [32] + o.currency + U(" across ") + Digits(|o.comps|) + U(" supplied component") + (if |o.comps| == 1 then [] else U("s")) + U(" (CASS 15.8.26R)."), U("Difference (resource minus requirement) is ") + o.diffDisp + [32] + o.currency + U("; declared tolerance is ") + o.tolDisp + [32] + o.currency + U("."), U("Evaluated as a ") + (if o.external then U("external") else U("internal")) + U(" safeguarding reconciliation (") + (if o.external then U("CASS 15.8.47R") else U("CASS 15.8.10R")) + U("), which the firm performs no less than once each reconciliation day (") + (if o.external then U("CASS 15.8.42R") else U("CASS 15.8.19R")) + U(").")] + (if |o.comps| == 0 then [U("No resource components were supplied, so the resource total is zero by construction. The verdict below is an arithmetic result on that empty set, not a finding that the firm holds nothing.")] else []) + (if |o.rejected| > 0 then [Digits(|o.rejected|) + U(" supplied value") + (if |o.rejected| == 1 then U(" was") else U("s were")) + U(" not usable as an integer minor-unit amount or a recognised component type, and ") + (if |o.rejected| == 1 then U("was") else U("were")) + U(" treated as zero. Each one is named in rejected_inputs.")] else []) + [if |o.missing| > 0 then U("One or more required inputs are missing or blank (") + JoinC(o.missing) + U("). The verdict is INDETERMINATE: a reconciliation cannot be asserted on incomplete evidence, and no agreement verdict is emitted.") else if o.verdict == Shortfall then U("On these figures the resource is below the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to pay a shortfall into a relevant funds bank account, or invest it in relevant assets, by the end of the day on which the reconciliation is performed. This is an arithmetic finding about the figures supplied here. It is not a determination that the firm has breached CASS 15, which is for the firm's own records and its safeguarding auditor.") else if o.verdict == Excess then U("On these figures the resource exceeds the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to withdraw an excess from the accounts holding relevant funds or relevant assets. This is an arithmetic finding about the figures supplied here, not a determination about the firm's compliance.") else U("On these figures the resource and the requirement agree within the declared tolerance. This is an arithmetic finding about the figures supplied here, not an opinion on the completeness or accuracy of the underlying records.")]
  ensures !NonEmptyStr(Get(N(pp), U("currency"))) ==> o.currency == U("GBP")
{ reveal Compute(); }
lemma G2(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.missing == (if Present(Get(N(pp), U("as_of_date"))) then [] else [U("as_of_date")]) + (if Present(Get(N(pp), U("currency"))) then [] else [U("currency")]) + (if Present(Get(N(pp), U("reconciliation_type"))) then [] else [U("reconciliation_type")]) + (if Present(Get(N(pp), U("tolerance_minor_units"))) then [] else [U("tolerance_minor_units")])
{ reveal Compute(); }
lemma G3(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.res == SumAmt(o.comps) && |o.comps| == |Supplied(pp)|
  ensures |o.subtotals| == 4 && forall k :: 0 <= k < 4 ==> o.subtotals[k].0 == TYPES[k] && o.subtotals[k].1 == SumOf(o.comps, TYPES[k])
  ensures forall i :: 0 <= i < |o.comps| ==> (o.comps[i].counted ==> o.comps[i].ctype in TYPES && o.comps[i].excluded == 0) && (!o.comps[i].counted ==> o.comps[i].ctype == U("unclassified") && o.comps[i].amount == 0)
  ensures forall i :: 0 <= i < |o.comps| ==> o.comps[i].amount + o.comps[i].excluded == SafeVal(AmtIn(Supplied(pp)[i]))
  ensures o.res == o.subtotals[0].1 + o.subtotals[1].1 + o.subtotals[2].1 + o.subtotals[3].1
{
  reveal Compute();
  var sup := Supplied(pp); var cs := Comps(sup, 0);
  CompsAt(sup, 0); SumMap(cs);
  SumTMap(cs, TYPES[0]); SumTMap(cs, TYPES[1]); SumTMap(cs, TYPES[2]); SumTMap(cs, TYPES[3]);
  forall i | 0 <= i < |sup| ensures cs[i].c.amount + cs[i].c.excluded == SafeVal(AmtIn(sup[i])) {
    ToMinorAmt(AmtIn(sup[i]), Where(i, "amount_minor_units"));
  }
  assert U("unclassified") !in TYPES;
  SplitSum(o.comps);
}
lemma G4(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.req == SafeVal(ReqIn(pp)) && o.tol == AbsI(SafeVal(Get(N(pp), U("tolerance_minor_units"))))
{
  reveal Compute();
  var r1 := Get(N(pp), U("safeguarding_requirement_minor_units")); var r2 := Get(N(pp), U("relevant_funds_total_minor_units"));
  ToMinorAmt(ReqIn(pp), U("safeguarding_requirement_minor_units"));
  var tl := Get(N(pp), U("tolerance_minor_units"));
  ToMinorAmt(if tl.None? || tl.v == JNull then Some(JNum(0.0)) else tl, U("tolerance_minor_units"));
}
lemma G5(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures ReadDisp(o.reqDisp) == o.req && ReadDisp(o.resDisp) == o.res && ReadDisp(o.diffDisp) == o.diff && ReadDisp(o.tolDisp) == o.tol && DispShape(o.reqDisp) && DispShape(o.resDisp) && DispShape(o.diffDisp) && DispShape(o.tolDisp)
  ensures (forall i :: 0 <= i < |o.comps| ==> ReadDisp(o.comps[i].disp) == o.comps[i].amount && DispShape(o.comps[i].disp)) && forall k :: 0 <= k < |o.subtotals| ==> ReadDisp(o.subtotals[k].2) == o.subtotals[k].1 && DispShape(o.subtotals[k].2)
{
  reveal Compute();
  DispRead(o.req); DispRead(o.res); DispRead(o.diff); DispRead(o.tol);
  var sup := Supplied(pp); var cs := Comps(sup, 0); CompsAt(sup, 0);
  forall i | 0 <= i < |o.comps| ensures ReadDisp(o.comps[i].disp) == o.comps[i].amount && DispShape(o.comps[i].disp) { DispRead(o.comps[i].amount); }
  forall k | 0 <= k < |o.subtotals| ensures ReadDisp(o.subtotals[k].2) == o.subtotals[k].1 && DispShape(o.subtotals[k].2) { DispRead(o.subtotals[k].1); }
}
lemma G6(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.fits ==> forall i :: 0 <= i < |o.currency| ==> !(97 <= o.currency[i] <= 122)
  ensures o.asOf.Some? ==> |o.asOf.v| == 10 && o.asOf.v[4] == 45 && o.asOf.v[7] == 45 && (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDig(o.asOf.v[i])) && Get(N(pp), U("as_of_date")) == Some(JStr(o.asOf.v))
{
  reveal Compute();
  var cu := Get(N(pp), U("currency"));
  if NonEmptyStr(cu) { UpperNoLower(Trim(cu.v.s)); }
}

lemma SRejSame(v: Opt<J>, w: seq<int>) ensures ToMinor(v, w).rej == SRej(v, w) {}
lemma CompRej(c0: J, i: nat) ensures OneComp(c0, i).rej == STypeRej(c0, i) + SRej(AmtIn(c0), Where(i, "amount_minor_units")) {
  var c := if c0.JObj? || c0.JArr? then Some(c0) else Some(JObj([]));
  var am := Get(c, U("amount_minor_units"));
  SRejSame(if am.Some? then am else Get(c, U("amount")), Where(i, "amount_minor_units"));
}
lemma RejPrefix(a: seq<J>, n: nat) requires n <= |a| == |Comps(a, 0)| ensures RejC(Comps(a, 0)[..n]) == SAllRej(a, n) decreases n {
  CompsAt(a, 0);
  if n > 0 {
    RejPrefix(a, n - 1); var cs := Comps(a, 0);
    assert cs[..n][..n - 1] == cs[..n - 1];
    CompRej(a[n - 1], n - 1);
  }
}
lemma SJoinCons(s: seq<seq<int>>) requires |s| >= 2 ensures SJoin(s) == s[0] + U(", ") + SJoin(s[1..]) decreases |s| {
  if |s| > 2 { SJoinCons(s[..|s| - 1]); assert s[..|s| - 1][1..] == s[1..][..|s| - 2]; }
  else { assert s[1..] == [s[1]]; }
}
lemma JoinSame(s: seq<seq<int>>) ensures JoinC(s) == SJoin(s) decreases |s| { if |s| >= 2 { SJoinCons(s); JoinSame(s[1..]); } }
lemma G7(pp: Opt<J>, o: Out) requires o == Compute(pp)
  ensures o.rejected == SRej(ReqIn(pp), U("safeguarding_requirement_minor_units")) + SRej(TolIn(pp), U("tolerance_minor_units")) + SAllRej(Supplied(pp), |Supplied(pp)|)
  ensures JoinC(o.missing) == SJoin(o.missing)
{
  reveal Compute();
  SRejSame(ReqIn(pp), U("safeguarding_requirement_minor_units")); SRejSame(TolIn(pp), U("tolerance_minor_units"));
  var sup := Supplied(pp); var cs := Comps(sup, 0); CompsAt(sup, 0);
  RejPrefix(sup, |sup|); assert cs[..|sup|] == cs;
  JoinSame(o.missing);
}
method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.verdict == (if |o.missing| > 0 then Indeterminate else if AbsI(o.diff) <= o.tol then Reconciled else if o.diff < 0 then Shortfall else Excess)
  ensures o.dir == (if |o.missing| > 0 then NotEvaluated else if o.diff == 0 then Level else if o.diff < 0 then Below else Above)
  ensures o.within == (|o.missing| == 0 && AbsI(o.diff) <= o.tol)
  ensures o.diff == o.res - o.req
  ensures o.missing == (if Present(Get(N(pp), U("as_of_date"))) then [] else [U("as_of_date")]) + (if Present(Get(N(pp), U("currency"))) then [] else [U("currency")]) + (if Present(Get(N(pp), U("reconciliation_type"))) then [] else [U("reconciliation_type")]) + (if Present(Get(N(pp), U("tolerance_minor_units"))) then [] else [U("tolerance_minor_units")])
  ensures o.req == SafeVal(ReqIn(pp))
  ensures o.tol == AbsI(SafeVal(Get(N(pp), U("tolerance_minor_units"))))
  ensures o.res == SumAmt(o.comps)
  ensures |o.comps| == |Supplied(pp)|
  ensures |o.subtotals| == 4 && forall k :: 0 <= k < 4 ==> o.subtotals[k].0 == TYPES[k] && o.subtotals[k].1 == SumOf(o.comps, TYPES[k])
  ensures o.res == o.subtotals[0].1 + o.subtotals[1].1 + o.subtotals[2].1 + o.subtotals[3].1
  ensures forall i :: 0 <= i < |o.comps| ==> (o.comps[i].counted ==> o.comps[i].ctype in TYPES && o.comps[i].excluded == 0) && (!o.comps[i].counted ==> o.comps[i].ctype == U("unclassified") && o.comps[i].amount == 0)
  ensures forall i :: 0 <= i < |o.comps| ==> o.comps[i].amount + o.comps[i].excluded == SafeVal(AmtIn(Supplied(pp)[i]))
  ensures ReadDisp(o.reqDisp) == o.req && ReadDisp(o.resDisp) == o.res && ReadDisp(o.diffDisp) == o.diff && ReadDisp(o.tolDisp) == o.tol && DispShape(o.reqDisp) && DispShape(o.resDisp) && DispShape(o.diffDisp) && DispShape(o.tolDisp)
  ensures (forall i :: 0 <= i < |o.comps| ==> ReadDisp(o.comps[i].disp) == o.comps[i].amount && DispShape(o.comps[i].disp)) && forall k :: 0 <= k < |o.subtotals| ==> ReadDisp(o.subtotals[k].2) == o.subtotals[k].1 && DispShape(o.subtotals[k].2)
  ensures !NonEmptyStr(Get(N(pp), U("currency"))) ==> o.currency == U("GBP")
  ensures o.fits ==> forall i :: 0 <= i < |o.currency| ==> !(97 <= o.currency[i] <= 122)
  ensures o.asOf.Some? ==> |o.asOf.v| == 10 && o.asOf.v[4] == 45 && o.asOf.v[7] == 45 && (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDig(o.asOf.v[i])) && Get(N(pp), U("as_of_date")) == Some(JStr(o.asOf.v))
  ensures o.external <==> Get(N(pp), U("reconciliation_type")) == Some(JStr(U("external")))
  ensures o.rationale == [U("Safeguarding requirement supplied as ") + o.reqDisp + [32] + o.currency + U(" (CASS 15.8.29G)."), U("Safeguarding resource summed to ") + o.resDisp + [32] + o.currency + U(" across ") + Digits(|o.comps|) + U(" supplied component") + (if |o.comps| == 1 then [] else U("s")) + U(" (CASS 15.8.26R)."), U("Difference (resource minus requirement) is ") + o.diffDisp + [32] + o.currency + U("; declared tolerance is ") + o.tolDisp + [32] + o.currency + U("."), U("Evaluated as a ") + (if o.external then U("external") else U("internal")) + U(" safeguarding reconciliation (") + (if o.external then U("CASS 15.8.47R") else U("CASS 15.8.10R")) + U("), which the firm performs no less than once each reconciliation day (") + (if o.external then U("CASS 15.8.42R") else U("CASS 15.8.19R")) + U(").")] + (if |o.comps| == 0 then [U("No resource components were supplied, so the resource total is zero by construction. The verdict below is an arithmetic result on that empty set, not a finding that the firm holds nothing.")] else []) + (if |o.rejected| > 0 then [Digits(|o.rejected|) + U(" supplied value") + (if |o.rejected| == 1 then U(" was") else U("s were")) + U(" not usable as an integer minor-unit amount or a recognised component type, and ") + (if |o.rejected| == 1 then U("was") else U("were")) + U(" treated as zero. Each one is named in rejected_inputs.")] else []) + [if |o.missing| > 0 then U("One or more required inputs are missing or blank (") + SJoin(o.missing) + U("). The verdict is INDETERMINATE: a reconciliation cannot be asserted on incomplete evidence, and no agreement verdict is emitted.") else if o.verdict == Shortfall then U("On these figures the resource is below the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to pay a shortfall into a relevant funds bank account, or invest it in relevant assets, by the end of the day on which the reconciliation is performed. This is an arithmetic finding about the figures supplied here. It is not a determination that the firm has breached CASS 15, which is for the firm's own records and its safeguarding auditor.") else if o.verdict == Excess then U("On these figures the resource exceeds the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to withdraw an excess from the accounts holding relevant funds or relevant assets. This is an arithmetic finding about the figures supplied here, not a determination about the firm's compliance.") else U("On these figures the resource and the requirement agree within the declared tolerance. This is an arithmetic finding about the figures supplied here, not an opinion on the completeness or accuracy of the underlying records.")]
  ensures o.rejected == SRej(ReqIn(pp), U("safeguarding_requirement_minor_units")) + SRej(TolIn(pp), U("tolerance_minor_units")) + SAllRej(Supplied(pp), |Supplied(pp)|)
{
  hide *;
  o := Compute(pp);
  G1(pp, o); G2(pp, o); G3(pp, o); G4(pp, o); G5(pp, o); G6(pp, o); G7(pp, o);
}
method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt<J>)
{
  hide *;
  reveal TYPES, AbsI;
  var o := TwinCompute(pp);
  assert o.verdict == (if |o.missing| > 0 then Indeterminate else if AbsI(o.diff) <= o.tol then Reconciled else if o.diff < 0 then Shortfall else Excess);
  assert o.dir == (if |o.missing| > 0 then NotEvaluated else if o.diff == 0 then Level else if o.diff < 0 then Below else Above);
  assert o.within == (|o.missing| == 0 && AbsI(o.diff) <= o.tol);
  assert o.diff == o.res - o.req;
  assert o.missing == (if Present(Get(N(pp), U("as_of_date"))) then [] else [U("as_of_date")]) + (if Present(Get(N(pp), U("currency"))) then [] else [U("currency")]) + (if Present(Get(N(pp), U("reconciliation_type"))) then [] else [U("reconciliation_type")]) + (if Present(Get(N(pp), U("tolerance_minor_units"))) then [] else [U("tolerance_minor_units")]);
  assert o.req == SafeVal(ReqIn(pp));
  assert o.tol == AbsI(SafeVal(Get(N(pp), U("tolerance_minor_units"))));
  assert o.res == SumAmt(o.comps);
  assert |o.comps| == |Supplied(pp)|;
  assert |o.subtotals| == 4 && forall k :: 0 <= k < 4 ==> o.subtotals[k].0 == TYPES[k] && o.subtotals[k].1 == SumOf(o.comps, TYPES[k]);
  assert o.res == o.subtotals[0].1 + o.subtotals[1].1 + o.subtotals[2].1 + o.subtotals[3].1;
  assert forall i :: 0 <= i < |o.comps| ==> (o.comps[i].counted ==> o.comps[i].ctype in TYPES && o.comps[i].excluded == 0) && (!o.comps[i].counted ==> o.comps[i].ctype == U("unclassified") && o.comps[i].amount == 0);
  assert forall i :: 0 <= i < |o.comps| ==> o.comps[i].amount + o.comps[i].excluded == SafeVal(AmtIn(Supplied(pp)[i]));
  assert ReadDisp(o.reqDisp) == o.req && ReadDisp(o.resDisp) == o.res && ReadDisp(o.diffDisp) == o.diff && ReadDisp(o.tolDisp) == o.tol && DispShape(o.reqDisp) && DispShape(o.resDisp) && DispShape(o.diffDisp) && DispShape(o.tolDisp);
  assert (forall i :: 0 <= i < |o.comps| ==> ReadDisp(o.comps[i].disp) == o.comps[i].amount && DispShape(o.comps[i].disp)) && forall k :: 0 <= k < |o.subtotals| ==> ReadDisp(o.subtotals[k].2) == o.subtotals[k].1 && DispShape(o.subtotals[k].2);
  assert !NonEmptyStr(Get(N(pp), U("currency"))) ==> o.currency == U("GBP");
  assert o.fits ==> forall i :: 0 <= i < |o.currency| ==> !(97 <= o.currency[i] <= 122);
  assert o.asOf.Some? ==> |o.asOf.v| == 10 && o.asOf.v[4] == 45 && o.asOf.v[7] == 45 && (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDig(o.asOf.v[i])) && Get(N(pp), U("as_of_date")) == Some(JStr(o.asOf.v));
  assert o.external <==> Get(N(pp), U("reconciliation_type")) == Some(JStr(U("external")));
  assert o.rationale == [U("Safeguarding requirement supplied as ") + o.reqDisp + [32] + o.currency + U(" (CASS 15.8.29G)."), U("Safeguarding resource summed to ") + o.resDisp + [32] + o.currency + U(" across ") + Digits(|o.comps|) + U(" supplied component") + (if |o.comps| == 1 then [] else U("s")) + U(" (CASS 15.8.26R)."), U("Difference (resource minus requirement) is ") + o.diffDisp + [32] + o.currency + U("; declared tolerance is ") + o.tolDisp + [32] + o.currency + U("."), U("Evaluated as a ") + (if o.external then U("external") else U("internal")) + U(" safeguarding reconciliation (") + (if o.external then U("CASS 15.8.47R") else U("CASS 15.8.10R")) + U("), which the firm performs no less than once each reconciliation day (") + (if o.external then U("CASS 15.8.42R") else U("CASS 15.8.19R")) + U(").")] + (if |o.comps| == 0 then [U("No resource components were supplied, so the resource total is zero by construction. The verdict below is an arithmetic result on that empty set, not a finding that the firm holds nothing.")] else []) + (if |o.rejected| > 0 then [Digits(|o.rejected|) + U(" supplied value") + (if |o.rejected| == 1 then U(" was") else U("s were")) + U(" not usable as an integer minor-unit amount or a recognised component type, and ") + (if |o.rejected| == 1 then U("was") else U("were")) + U(" treated as zero. Each one is named in rejected_inputs.")] else []) + [if |o.missing| > 0 then U("One or more required inputs are missing or blank (") + SJoin(o.missing) + U("). The verdict is INDETERMINATE: a reconciliation cannot be asserted on incomplete evidence, and no agreement verdict is emitted.") else if o.verdict == Shortfall then U("On these figures the resource is below the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to pay a shortfall into a relevant funds bank account, or invest it in relevant assets, by the end of the day on which the reconciliation is performed. This is an arithmetic finding about the figures supplied here. It is not a determination that the firm has breached CASS 15, which is for the firm's own records and its safeguarding auditor.") else if o.verdict == Excess then U("On these figures the resource exceeds the requirement by more than the declared tolerance. CASS 15.8.50R requires a firm to withdraw an excess from the accounts holding relevant funds or relevant assets. This is an arithmetic finding about the figures supplied here, not a determination about the firm's compliance.") else U("On these figures the resource and the requirement agree within the declared tolerance. This is an arithmetic finding about the figures supplied here, not an opinion on the completeness or accuracy of the underlying records.")];
  assert o.rejected == SRej(ReqIn(pp), U("safeguarding_requirement_minor_units")) + SRej(TolIn(pp), U("tolerance_minor_units")) + SAllRej(Supplied(pp), |Supplied(pp)|);
  assert o.verdict == Shortfall ==> o.diff < -o.tol && o.res < o.req;
}
// witnesses
lemma WitnessDisplay() ensures Disp(-5) == U("-0.05") && Disp(12345) == U("123.45") && Disp(100) == U("1.00") { assert Digits(1) == [49]; assert Digits(12) == [49, 50]; assert Digits(123) == [49, 50, 51]; assert Digits(45) == [52, 53]; }
lemma WitnessComponent()
  ensures OneComp(JObj([(U("component_type"), JStr(U(" relevant_assets "))), (U("amount_minor_units"), JNum(994.0))]), 0).c == Comp(U("UNLABELLED-1"), U("relevant_assets"), true, 994, U("9.94"), 0)
  ensures OneComp(JObj([(U("component_type"), JStr(U("petty_cash_tin"))), (U("amount"), JNum(999.0))]), 1).c == Comp(U("UNLABELLED-2"), U("unclassified"), false, 0, U("0.00"), 999)
  ensures ToMinor(Some(JNum(0.5)), U("x")) == MU(0, [Rej(U("x"), U("not a safe integer number of minor units"), SNum(0.5))], true)
{
  assert Trim(U(" relevant_assets ")) == U("relevant_assets") by { assert TrimL(U(" relevant_assets ")) == U("relevant_assets "); assert TrimR(U("relevant_assets ")) == U("relevant_assets"); }
  assert U("relevant_assets") in TYPES; assert U("petty_cash_tin") !in TYPES;
}
