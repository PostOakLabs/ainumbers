// Model of compute() for art-504-classify-carf-reportable (CARF / DAC8 reportable-user and transaction classifier).
// Text is a sequence of UTF-16 code units.

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
function U(t: string): (r: seq<int>) ensures |r| == |t| { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// String.prototype.trim white space (WhiteSpace and LineTerminator code units).
predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

const SAFE: real := 9007199254740992.0
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function Abs(x: real): real { if x < 0.0 then -x else x }

function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Field(v: Opt<J>, k: string): Opt<J> { if v.Some? && v.v.JObj? then Get(v.v.o, U(k)) else None }
// `raw && typeof raw === 'object' ? raw : {}`: objects and arrays stay; arrays have none of the named fields.
function Obj(j: J): Opt<J> { if j.JObj? || j.JArr? then Some(j) else None }
predicate NE(v: Opt<J>) { v.Some? && v.v.JStr? && |TrimR(TrimL(v.v.s))| > 0 }
function Str(v: Opt<J>, def: seq<int>): seq<int> { if NE(v) then v.v.s else def }
function StrArrA(a: seq<J>): seq<seq<int>> { if |a| == 0 then [] else (if NE(Some(a[0])) then [a[0].s] else []) + StrArrA(a[1..]) }
function StrArr(v: Opt<J>): seq<seq<int>> { match v case Some(JArr(a)) => StrArrA(a) case _ => [] }
function Arr(v: Opt<J>): seq<J> { match v case Some(JArr(a)) => a case _ => [] }
function Join(xs: seq<seq<int>>, sep: seq<int>): seq<int> { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + Join(xs[1..], sep) }

// String(value) inside a template literal. Bad: the kernel throws (an object with its own toString key), or a number
// other than a whole number up to 2^53 in size, whose shortest round-trip digits the model does not compute.
datatype SR = Ok(s: seq<int>) | Bad
function TSJ(j: J): SR decreases j, 1 {
  match j
  case JNull => Ok(U("null"))
  case JBool(b) => Ok(if b then U("true") else U("false"))
  case JNum(r) => if r.Floor as real == r && Abs(r) <= SAFE then Ok(IntText(r.Floor)) else Bad
  case JStr(s) => Ok(s)
  case JObj(o) => if Get(o, U("toString")).Some? then Bad else Ok(U("[object Object]"))
  case JArr(a) => JoinFrom(a, 0)
}
// Array.prototype.join(","): null elements print as "".
function JoinFrom(a: seq<J>, i: nat): SR decreases JArr(a), 0, |a| - i {
  if i >= |a| then Ok([])
  else
    var e := if a[i].JNull? then Ok([]) else TSJ(a[i]);
    var rest := JoinFrom(a, i + 1);
    if e.Bad? || rest.Bad? then Bad else Ok(e.s + (if i + 1 < |a| then [44] else []) + rest.s)
}
function TS(v: Opt<J>): SR { match v case None => Ok(U("undefined")) case Some(j) => TSJ(j) }

// Object.prototype properties, which a property read finds on any object without that own key.
function ProtoNames(): seq<seq<int>> {
  [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"),
   U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]
}
// declared[required_field] is neither undefined, null nor '' (declared_fields an object, else {}).
predicate Present(decl: Opt<J>, k: seq<int>) {
  match decl
  case Some(JObj(o)) => (match Get(o, k) case Some(v) => v != JNull && v != JStr([]) case None => k in ProtoNames())
  case _ => k in ProtoNames()
}

datatype Step = Step(code: seq<int>, step: seq<int>, detail: seq<int>)
datatype Jd = Jd(ref: seq<int>, question: seq<int>, because: seq<int>, resolving: seq<int>, decidedBy: seq<int>)
datatype TV = TV(ref: seq<int>, cls: seq<int>, rep: seq<int>, reason: seq<int>)
datatype RV = RV(ref: seq<int>, et: Opt<seq<int>>, ur: seq<int>, reason: seq<int>, matched: seq<seq<int>>, steps: seq<Step>, tvs: seq<TV>, js: seq<Jd>, supp: int, raised: int)
datatype Ctx = Ctx(res: seq<seq<int>>, cls: seq<seq<int>>, supp: seq<seq<int>>, rules: seq<J>, owner: seq<int>)

function EntityType(r: Opt<J>): Opt<seq<int>> { var v := Field(r, "entity_type"); if v == Some(JStr(U("individual"))) || v == Some(JStr(U("entity"))) then Some(v.v.s) else None }
function SelfCert(v: Opt<J>): Opt<seq<int>> {
  if v == Some(JStr(U("valid"))) || v == Some(JStr(U("missing"))) || v == Some(JStr(U("unreliable"))) || v == Some(JStr(U("pending"))) then Some(v.v.s) else None
}
function RecRef(r: Opt<J>, idx: nat): seq<int> { Str(Field(r, "record_ref"), U("records[") + IntText(idx) + U("]")) }
function Q(s: seq<int>): seq<int> { [34] + s + [34] }

// Every addStep call for one record, in order, before suppression. None: a template text the kernel cannot build.
function FixedSteps(r: Opt<J>): Opt<seq<Step>> {
  var et := EntityType(r); var sc := SelfCert(Field(r, "self_certification_status"));
  var t1 := TS(Field(r, "entity_type")); var t2 := TS(Field(r, "self_certification_status"));
  if (et.None? && t1.Bad?) || (sc.None? && t2.Bad?) then None else
  Some((if et.None? then [Step(U("DD-ENTITYTYPE-001"), U("account-holder classification"), U("entity_type ") + Q(t1.s) + U(" is not one of individual or entity."))] else [])
  + (if sc.None? then [Step(U("DD-SELFCERT-STATUS-001"), U("self-certification collection"), U("self_certification_status ") + Q(t2.s) + U(" is not one of valid, missing, unreliable or pending."))] else [])
  + (if sc == Some(U("missing")) then [Step(U("DD-SELFCERT-MISSING-001"), U("self-certification collection"), U("No self-certification has been obtained for this user."))]
     else if sc == Some(U("unreliable")) then [Step(U("DD-SELFCERT-UNRELIABLE-001"), U("self-certification reasonableness"), U("The self-certification on file has been marked unreliable and has not been cured."))]
     else if sc == Some(U("pending")) then [Step(U("DD-SELFCERT-PENDING-001"), U("self-certification collection"), U("A self-certification has been requested but not yet received."))] else [])
  + (if sc == Some(U("valid")) && |StrArr(Field(r, "claimed_tax_residences"))| == 0 then [Step(U("DD-RESIDENCE-ABSENT-001"), U("claimed residence capture"), U("The self-certification is marked valid but declares no tax residence."))] else [])
  + (if et == Some(U("entity")) && |Arr(Field(r, "controlling_persons"))| == 0 && Field(r, "controlling_persons_required") == Some(JBool(true)) then [Step(U("DD-CONTROLPERSON-ABSENT-001"), U("controlling-person identification"), U("The record is an entity whose controlling persons are declared required, and none are supplied."))] else []))
}
function CpSteps(cps: seq<J>, ref: seq<int>, k: nat): Opt<seq<Step>> decreases |cps| - k {
  if k >= |cps| then Some([]) else
  var cp := Obj(cps[k]);
  var cpRef := Str(Field(cp, "controlling_person_ref"), ref + U(".controlling_persons[") + IntText(k) + U("]"));
  var t := TS(Field(cp, "self_certification_status"));
  var rest := CpSteps(cps, ref, k + 1);
  var bad := SelfCert(Field(cp, "self_certification_status")) != Some(U("valid"));
  if rest.None? || (bad && t.Bad?) then None
  else Some((if bad then [Step(U("DD-CONTROLPERSON-SELFCERT-001"), U("controlling-person self-certification"), U("Controlling person ") + cpRef + U(" has self_certification_status ") + Q(t.s) + U("."))] else []) + rest.v)
}
function RuleSteps(rules: seq<J>, r: Opt<J>, et: Opt<seq<int>>): seq<Step> {
  if |rules| == 0 then [] else
  var ro := Obj(rules[0]);
  var code := Field(ro, "rule_code");
  var applies := Str(Field(ro, "applies_to"), U("all"));
  var rf := Str(Field(ro, "required_field"), []);
  var here := NE(code) && (applies == U("all") || (et.Some? && applies == et.v)) && !(rf != [] && Present(Field(r, "declared_fields"), rf));
  (if here then [Step(code.v.s, Str(Field(ro, "step"), U("caller-declared due-diligence step")), Str(Field(ro, "description"), U("Required field ") + Q(rf) + U(" is absent (rule ") + code.v.s + U(").")))] else [])
  + RuleSteps(rules[1..], r, et)
}
opaque function Raised(r: Opt<J>, ref: seq<int>, rules: seq<J>): Opt<seq<Step>> {
  var a := FixedSteps(r); var b := CpSteps(Arr(Field(r, "controlling_persons")), ref, 0);
  if a.None? || b.None? then None else Some(a.v + b.v + RuleSteps(rules, r, EntityType(r)))
}
function Keep(ss: seq<Step>, supp: seq<seq<int>>): seq<Step> { if |ss| == 0 then [] else (if ss[0].code in supp then [] else [ss[0]]) + Keep(ss[1..], supp) }

function CpRes(cps: seq<J>): seq<seq<int>> { if |cps| == 0 then [] else StrArr(Field(Obj(cps[0]), "claimed_tax_residences")) + CpRes(cps[1..]) }
function In(xs: seq<seq<int>>, inset: seq<seq<int>>): seq<seq<int>> { if |xs| == 0 then [] else (if xs[0] in inset then [xs[0]] else []) + In(xs[1..], inset) }
predicate LexLt(a: seq<int>, b: seq<int>) decreases |a| { if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLt(a[1..], b[1..]) }
function Ins(x: seq<int>, s: seq<seq<int>>): seq<seq<int>> { if |s| == 0 then [x] else if LexLt(x, s[0]) then [x] + s else [s[0]] + Ins(x, s[1..]) }
function Sort(s: seq<seq<int>>): seq<seq<int>> { if |s| == 0 then [] else Ins(s[|s| - 1], Sort(s[..|s| - 1])) }
predicate Sorted(s: seq<seq<int>>) { forall i :: 0 <= i < |s| - 1 ==> !LexLt(s[i + 1], s[i]) }

function TxAt(ts: seq<J>, ref: seq<int>, ur: seq<int>, c: Ctx, k: nat): TV requires k < |ts| {
  var t := Obj(ts[k]);
  var tref := Str(Field(t, "transaction_ref"), ref + U(".transactions[") + IntText(k) + U("]"));
  var cl := Str(Field(t, "transaction_class"), []);
  if |c.cls| == 0 then TV(tref, cl, U("undetermined"), U("No reportable transaction classes were declared."))
  else if cl == [] then TV(tref, [], U("undetermined"), U("The transaction carries no transaction_class."))
  else if ur == U("undetermined") then TV(tref, cl, U("undetermined"), U("The user is not yet classifiable, so the transaction cannot be classified."))
  else if ur == U("not_reportable") then TV(tref, cl, U("not_reportable"), U("The user is not a reportable user."))
  else if cl in c.cls then TV(tref, cl, U("reportable"), U("The transaction class is within the declared reportable set for a reportable user."))
  else TV(tref, cl, U("not_reportable"), U("The transaction class is outside the declared reportable set."))
}
function TxV(ts: seq<J>, ref: seq<int>, ur: seq<int>, c: Ctx, k: nat): seq<TV> decreases |ts| - k {
  if k >= |ts| then [] else [TxAt(ts, ref, ur, c, k)] + TxV(ts, ref, ur, c, k + 1)
}
function TxJ(tvs: seq<TV>, c: Ctx): seq<Jd> {
  if |tvs| == 0 then [] else
  (if |c.cls| == 0 then [Jd(tvs[0].ref, U("Is this transaction a reportable transaction?"), U("No reportable transaction classes were declared for this reporting jurisdiction."), U("reportable_transaction_classes"), c.owner)]
   else if tvs[0].cls == [] then [Jd(tvs[0].ref, U("Is this transaction a reportable transaction?"), U("The transaction carries no transaction_class."), U("transaction_class on the transaction record"), c.owner)] else []) + TxJ(tvs[1..], c)
}
function Codes(ss: seq<Step>): seq<seq<int>> { if |ss| == 0 then [] else [ss[0].code] + Codes(ss[1..]) }

function RVf(raw: J, idx: nat, c: Ctx): RV requires Raised(Obj(raw), RecRef(Obj(raw), idx), c.rules).Some? {
  var r := Obj(raw);
  var ref := RecRef(r, idx);
  var raised := Raised(r, ref, c.rules).v;
  var steps := Keep(raised, c.supp);
  var matched := Sort(In(StrArr(Field(r, "claimed_tax_residences")) + CpRes(Arr(Field(r, "controlling_persons"))), c.res));
  var ur := if |c.res| == 0 then U("undetermined") else if |steps| > 0 then U("undetermined") else if |matched| > 0 then U("reportable") else U("not_reportable");
  var reason := if |c.res| == 0 then U("No reportable residence jurisdictions were declared, so no claimed residence can be classified.")
    else if |steps| > 0 then U("One or more due-diligence steps are unsatisfied, so the claimed residence cannot be relied on.")
    else if |matched| > 0 then U("Claimed residence in ") + Join(matched, U(", ")) + U(" is within the declared reportable set.")
    else U("No claimed residence, and no controlling-person residence, falls within the declared reportable set.");
  var uj := if |c.res| == 0 then [Jd(ref, U("Is this user a reportable user?"), U("The set of residence jurisdictions this reporting jurisdiction treats as reportable has not been declared."), U("reportable_residence_jurisdictions"), c.owner)]
    else if |steps| > 0 then [Jd(ref, U("Is this user a reportable user?"), U("Due diligence is incomplete: ") + Join(Codes(steps), U(", ")) + U("."), U("a cured self-certification or the missing field named in each unsatisfied step"), c.owner)] else [];
  var tvs := TxV(Arr(Field(r, "transactions")), ref, ur, c, 0);
  RV(ref, EntityType(r), ur, reason, matched, steps, tvs, uj + TxJ(tvs, c), |raised| - |steps|, |raised|)
}

// ---- aggregates ----
function SumSteps(rvs: seq<RV>): int { if |rvs| == 0 then 0 else |rvs[0].steps| + SumSteps(rvs[1..]) }
function SumSupp(rvs: seq<RV>): int { if |rvs| == 0 then 0 else rvs[0].supp + SumSupp(rvs[1..]) }
function SumRaised(rvs: seq<RV>): int { if |rvs| == 0 then 0 else rvs[0].raised + SumRaised(rvs[1..]) }
function AllJ(rvs: seq<RV>): seq<Jd> { if |rvs| == 0 then [] else rvs[0].js + AllJ(rvs[1..]) }
function AllTv(rvs: seq<RV>): seq<TV> { if |rvs| == 0 then [] else rvs[0].tvs + AllTv(rvs[1..]) }
function CountUr(rvs: seq<RV>, u: seq<int>): int { if |rvs| == 0 then 0 else (if rvs[0].ur == u then 1 else 0) + CountUr(rvs[1..], u) }
function KeyOf(t: TV): seq<int> { if t.cls == [] then U("(unclassified)") else t.cls }
function CountTx(ts: seq<TV>, k: seq<int>, rep: seq<int>): int { if |ts| == 0 then 0 else (if KeyOf(ts[0]) == k && ts[0].rep == rep then 1 else 0) + CountTx(ts[1..], k, rep) }
// Keys in first-appearance order. A key named like an Object.prototype property already reads as truthy, so the
// kernel never creates it (and adds its count to the built-in object instead).
function Firsts(ks: seq<seq<int>>): seq<seq<int>> { if |ks| == 0 then [] else var f := Firsts(ks[..|ks| - 1]); var k := ks[|ks| - 1]; if k in f || k in ProtoNames() then f else f + [k] }
function Keys(ts: seq<TV>): seq<seq<int>> { if |ts| == 0 then [] else [KeyOf(ts[0])] + Keys(ts[1..]) }
// An array-index key ("0", "1", ... below 2^32 - 1, no leading zero) comes first in ascending order, as JavaScript orders object keys.
predicate AllDig(s: seq<int>) { forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 }
function DigVal(s: seq<int>): nat requires AllDig(s) decreases |s| { if |s| == 0 then 0 else DigVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) as nat }
predicate IsIdx(s: seq<int>) { |s| > 0 && AllDig(s) && (s[0] != 48 || |s| == 1) && |s| <= 10 && DigVal(s) < 4294967295 }
function NumLt(a: seq<int>, b: seq<int>): bool { |a| < |b| || (|a| == |b| && LexLt(a, b)) }
function InsN(x: seq<int>, s: seq<seq<int>>): seq<seq<int>> { if |s| == 0 then [x] else if NumLt(x, s[0]) then [x] + s else [s[0]] + InsN(x, s[1..]) }
function SortN(s: seq<seq<int>>): seq<seq<int>> { if |s| == 0 then [] else InsN(s[|s| - 1], SortN(s[..|s| - 1])) }
function Idx(ks: seq<seq<int>>, want: bool): seq<seq<int>> { if |ks| == 0 then [] else (if IsIdx(ks[0]) == want then [ks[0]] else []) + Idx(ks[1..], want) }
function TC(ts: seq<TV>): seq<(seq<int>, int, int, int)> {
  var ks := Firsts(Keys(ts)); var order := SortN(Idx(ks, true)) + Idx(ks, false);
  seq(|order|, i requires 0 <= i < |order| => (order[i], CountTx(ts, order[i], U("reportable")), CountTx(ts, order[i], U("not_reportable")), CountTx(ts, order[i], U("undetermined"))))
}

datatype Out = Out(rj: seq<int>, sv: seq<int>, rp: seq<int>, count: int, rvs: seq<RV>, jr: seq<Jd>, jrc: int, uc: (int, int, int), tc: seq<(seq<int>, int, int, int)>,
  usc: int, rrj: seq<seq<int>>, rtc: seq<seq<int>>, src: seq<seq<int>>, ssc: int, note: seq<int>) | Refused

function N(pp: Opt<J>): Opt<J> { if pp.Some? && pp.v.JObj? then pp else None }
function MkCtx(pp: Opt<J>): Ctx {
  Ctx(StrArr(Field(pp, "reportable_residence_jurisdictions")), StrArr(Field(pp, "reportable_transaction_classes")), StrArr(Field(pp, "suppressed_rule_codes")),
    Arr(Field(pp, "due_diligence_rules")), Str(Field(pp, "judgment_owner_role"), U("undeclared (supply judgment_owner_role to name the accountable role)")))
}
function Recs(pp: Opt<J>): seq<J> { Arr(Field(pp, "records")) }
// Scope: every record's template texts can be built (else the kernel throws or prints a number the model does not format),
// and no record's declared_fields is an array.
predicate InScope(pp: Opt<J>) {
  forall i :: 0 <= i < |Recs(pp)| ==> Raised(Obj(Recs(pp)[i]), RecRef(Obj(Recs(pp)[i]), i), MkCtx(pp).rules).Some? && !(Field(Obj(Recs(pp)[i]), "declared_fields").Some? && Field(Obj(Recs(pp)[i]), "declared_fields").v.JArr?)
}
const NOTE := U("Deterministic CARF and DAC8 reportability classifier over a caller-declared record set. The reportable residence set, the reportable transaction classes, the due-diligence rule set and the schema version are pinned policy inputs, never kernel source, so this states no view on how any jurisdiction has transposed CARF or DAC8. A suppressed rule_code produces no unsatisfied step at all for any record. Every undetermined verdict carries a judgment_required entry naming what is undetermined, which input resolves it and who decides. This classifies only: it computes no tax liability, it does not submit or transmit anything, it makes no claim that its output is submittable, and it is not legal or tax advice.")
opaque function Compute(pp0: Opt<J>): Out
{
  var pp := N(pp0);
  if !InScope(pp) then Refused else
  var c := MkCtx(pp); var recs := Recs(pp);
  var rvs := seq(|recs|, i requires 0 <= i < |recs| => RVf(recs[i], i, c));
  var jr := AllJ(rvs);
  Out(Str(Field(pp, "reporting_jurisdiction"), []), Str(Field(pp, "schema_version"), []), Str(Field(pp, "reporting_period"), []), |recs|, rvs, jr, |jr|,
    (CountUr(rvs, U("reportable")), CountUr(rvs, U("not_reportable")), CountUr(rvs, U("undetermined"))), TC(AllTv(rvs)),
    SumSteps(rvs), c.res, c.cls, c.supp, SumSupp(rvs), NOTE)
}

// ---------- helpers for the clauses ----------
function SuppIn(ss: seq<Step>, supp: seq<seq<int>>): int { if |ss| == 0 then 0 else (if ss[0].code in supp then 1 else 0) + SuppIn(ss[1..], supp) }
// Raised steps whose rule code is suppressed, over the records from index i on.
function SuppSum(pp: Opt<J>, i: nat): int requires InScope(pp) decreases |Recs(pp)| - i {
  if i >= |Recs(pp)| then 0 else SuppIn(Raised(Obj(Recs(pp)[i]), RecRef(Obj(Recs(pp)[i]), i), MkCtx(pp).rules).v, MkCtx(pp).supp) + SuppSum(pp, i + 1)
}
function CntNC(tvs: seq<TV>, noc: bool): int { if |tvs| == 0 then 0 else (if noc || tvs[0].cls == [] then 1 else 0) + CntNC(tvs[1..], noc) }
// Judgments due: one per undetermined user, one per transaction with no declared classes or no class.
function UJ(rvs: seq<RV>, noc: bool): int { if |rvs| == 0 then 0 else (if rvs[0].ur == U("undetermined") then 1 else 0) + CntNC(rvs[0].tvs, noc) + UJ(rvs[1..], noc) }

// ---------- proofs ----------
lemma KeepFacts(ss: seq<Step>, supp: seq<seq<int>>)
  ensures |ss| - |Keep(ss, supp)| == SuppIn(ss, supp)
  ensures forall k :: 0 <= k < |Keep(ss, supp)| ==> Keep(ss, supp)[k].code !in supp
{ if |ss| > 0 { KeepFacts(ss[1..], supp); } }
lemma LexAsym(a: seq<int>, b: seq<int>) ensures LexLt(a, b) ==> !LexLt(b, a) decreases |a| { if |a| > 0 && |b| > 0 && a[0] == b[0] { LexAsym(a[1..], b[1..]); } }
lemma InsFacts(x: seq<int>, s: seq<seq<int>>) requires Sorted(s)
  ensures Sorted(Ins(x, s)) && multiset(Ins(x, s)) == multiset(s) + multiset{x} && |Ins(x, s)| == |s| + 1 && (Ins(x, s)[0] == x || (|s| > 0 && Ins(x, s)[0] == s[0]))
{
  if |s| > 0 {
    LexAsym(x, s[0]);
    if !LexLt(x, s[0]) {
      assert Sorted(s[1..]) by { forall i | 0 <= i < |s[1..]| - 1 ensures !LexLt(s[1..][i + 1], s[1..][i]) { assert s[1..][i] == s[i + 1]; } }
      InsFacts(x, s[1..]);
      assert s == [s[0]] + s[1..];
    }
  }
}
lemma SortFacts(s: seq<seq<int>>) ensures Sorted(Sort(s)) && multiset(Sort(s)) == multiset(s) decreases |s|
{
  if |s| > 0 { SortFacts(s[..|s| - 1]); InsFacts(s[|s| - 1], Sort(s[..|s| - 1])); assert s == s[..|s| - 1] + [s[|s| - 1]]; }
}
lemma TxVAt(ts: seq<J>, ref: seq<int>, ur: seq<int>, c: Ctx, j: nat)
  ensures |TxV(ts, ref, ur, c, j)| == (if j >= |ts| then 0 else |ts| - j)
  ensures forall k :: 0 <= k < |TxV(ts, ref, ur, c, j)| ==> j + k < |ts| && TxV(ts, ref, ur, c, j)[k] == TxAt(ts, ref, ur, c, j + k)
  decreases |ts| - j
{ if j < |ts| { TxVAt(ts, ref, ur, c, j + 1); } }
lemma TxJFacts(tvs: seq<TV>, c: Ctx)
  ensures |TxJ(tvs, c)| == CntNC(tvs, |c.cls| == 0) && forall x :: x in TxJ(tvs, c) ==> x.decidedBy == c.owner
{ if |tvs| > 0 { TxJFacts(tvs[1..], c); } }
lemma RVFacts(raw: J, idx: nat, c: Ctx) requires Raised(Obj(raw), RecRef(Obj(raw), idx), c.rules).Some?
  ensures var v := RVf(raw, idx, c); |v.js| == (if v.ur == U("undetermined") then 1 else 0) + CntNC(v.tvs, |c.cls| == 0)
  ensures var v := RVf(raw, idx, c); forall x :: x in v.js ==> x.decidedBy == c.owner
  ensures var v := RVf(raw, idx, c); v.ur == U("undetermined") ==> |v.js| > 0 && v.js[0].ref == v.ref && v.js[0].question == U("Is this user a reportable user?")
  ensures var v := RVf(raw, idx, c); v.supp == SuppIn(Raised(Obj(raw), RecRef(Obj(raw), idx), c.rules).v, c.supp) && v.ur in [U("reportable"), U("not_reportable"), U("undetermined")]
  ensures var v := RVf(raw, idx, c); Sorted(v.matched) && multiset(v.matched) == multiset(In(StrArr(Field(Obj(raw), "claimed_tax_residences")) + CpRes(Arr(Field(Obj(raw), "controlling_persons"))), c.res))
  ensures var v := RVf(raw, idx, c); forall k :: 0 <= k < |v.steps| ==> v.steps[k].code !in c.supp
  ensures var v := RVf(raw, idx, c); |v.tvs| == |Arr(Field(Obj(raw), "transactions"))| && forall k :: 0 <= k < |v.tvs| ==> v.tvs[k] == TxAt(Arr(Field(Obj(raw), "transactions")), v.ref, v.ur, c, k)
{
  var v := RVf(raw, idx, c);
  var raised := Raised(Obj(raw), RecRef(Obj(raw), idx), c.rules).v;
  KeepFacts(raised, c.supp);
  TxJFacts(v.tvs, c);
  SortFacts(In(StrArr(Field(Obj(raw), "claimed_tax_residences")) + CpRes(Arr(Field(Obj(raw), "controlling_persons"))), c.res));
  TxVAt(Arr(Field(Obj(raw), "transactions")), v.ref, v.ur, c, 0);
}
lemma AllJFacts(rvs: seq<RV>, owner: seq<int>, noc: bool)
  requires forall i :: 0 <= i < |rvs| ==> (forall x :: x in rvs[i].js ==> x.decidedBy == owner) && |rvs[i].js| == (if rvs[i].ur == U("undetermined") then 1 else 0) + CntNC(rvs[i].tvs, noc)
  ensures |AllJ(rvs)| == UJ(rvs, noc) && (forall x :: x in AllJ(rvs) ==> x.decidedBy == owner) && (forall i, x :: 0 <= i < |rvs| && x in rvs[i].js ==> x in AllJ(rvs))
{
  if |rvs| > 0 {
    AllJFacts(rvs[1..], owner, noc);
    forall i, x | 0 <= i < |rvs| && x in rvs[i].js ensures x in AllJ(rvs) { if i > 0 { assert rvs[1..][i - 1] == rvs[i]; } }
  }
}
lemma Distinct3() ensures U("reportable") != U("not_reportable") && U("reportable") != U("undetermined") && U("not_reportable") != U("undetermined")
{ assert U("reportable")[0] == 114; assert U("not_reportable")[0] == 110; assert U("undetermined")[0] == 117; }
lemma CountUrSum(rvs: seq<RV>) requires forall i :: 0 <= i < |rvs| ==> rvs[i].ur in [U("reportable"), U("not_reportable"), U("undetermined")]
  ensures CountUr(rvs, U("reportable")) + CountUr(rvs, U("not_reportable")) + CountUr(rvs, U("undetermined")) == |rvs|
{
  if |rvs| > 0 {
    Distinct3();
    CountUrSum(rvs[1..]);
    var u := rvs[0].ur;
    assert u == U("reportable") || u == U("not_reportable") || u == U("undetermined");
  }
}
lemma SuppSumFacts(pp: Opt<J>, rvs: seq<RV>, i: nat) requires InScope(pp) && |rvs| == |Recs(pp)| && i <= |rvs|
  requires forall k :: 0 <= k < |rvs| ==> rvs[k].supp == SuppIn(Raised(Obj(Recs(pp)[k]), RecRef(Obj(Recs(pp)[k]), k), MkCtx(pp).rules).v, MkCtx(pp).supp)
  ensures SumSupp(rvs[i..]) == SuppSum(pp, i) decreases |rvs| - i
{ if i < |rvs| { SuppSumFacts(pp, rvs, i + 1); assert rvs[i..][1..] == rvs[i + 1..]; } }
lemma TCFacts(ts: seq<TV>)
  ensures forall e :: 0 <= e < |TC(ts)| ==> TC(ts)[e].0 !in ProtoNames() && TC(ts)[e].1 == CountTx(ts, TC(ts)[e].0, U("reportable")) && TC(ts)[e].2 == CountTx(ts, TC(ts)[e].0, U("not_reportable")) && TC(ts)[e].3 == CountTx(ts, TC(ts)[e].0, U("undetermined"))
{
  var ks := Firsts(Keys(ts));
  FirstsNoProto(Keys(ts));
  IdxSub(ks, true); IdxSub(ks, false); SortNSub(Idx(ks, true));
}
lemma FirstsNoProto(ks: seq<seq<int>>) ensures forall k :: k in Firsts(ks) ==> k !in ProtoNames() decreases |ks| { if |ks| > 0 { FirstsNoProto(ks[..|ks| - 1]); } }
lemma IdxSub(ks: seq<seq<int>>, w: bool) ensures forall k :: k in Idx(ks, w) ==> k in ks { if |ks| > 0 { IdxSub(ks[1..], w); } }
lemma InsNSub(x: seq<int>, s: seq<seq<int>>) ensures forall k :: k in InsN(x, s) ==> k == x || k in s { if |s| > 0 { InsNSub(x, s[1..]); } }
lemma SortNSub(s: seq<seq<int>>) ensures forall k :: k in SortN(s) ==> k in s decreases |s| { if |s| > 0 { SortNSub(s[..|s| - 1]); InsNSub(s[|s| - 1], SortN(s[..|s| - 1])); } }

lemma PropsZ(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
{ reveal Compute(); }

lemma TxAtFacts(ts: seq<J>, ref: seq<int>, ur: seq<int>, c: Ctx, k: nat) requires k < |ts|
  ensures var t := TxAt(ts, ref, ur, c, k); (t.rep, t.reason) == (if |c.cls| == 0 then (U("undetermined"), U("No reportable transaction classes were declared.")) else if t.cls == [] then (U("undetermined"), U("The transaction carries no transaction_class.")) else if ur == U("undetermined") then (U("undetermined"), U("The user is not yet classifiable, so the transaction cannot be classified.")) else if ur == U("not_reportable") then (U("not_reportable"), U("The user is not a reportable user.")) else if t.cls in c.cls then (U("reportable"), U("The transaction class is within the declared reportable set for a reportable user.")) else (U("not_reportable"), U("The transaction class is outside the declared reportable set.")))
{ }

lemma TxAtRef(ts: seq<J>, ref: seq<int>, ur: seq<int>, c: Ctx, k: nat) requires k < |ts|
  ensures TxAt(ts, ref, ur, c, k).ref == Str(Field(Obj(ts[k]), "transaction_ref"), ref + U(".transactions[") + IntText(k) + U("]")) && TxAt(ts, ref, ur, c, k).cls == Str(Field(Obj(ts[k]), "transaction_class"), [])
{ }

lemma PropsA(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.rj == Str(Field(N(pp), "reporting_jurisdiction"), []) && o.sv == Str(Field(N(pp), "schema_version"), []) && o.rp == Str(Field(N(pp), "reporting_period"), [])
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures var o := Compute(pp); o.Out? ==> o.rrj == StrArr(Field(N(pp), "reportable_residence_jurisdictions")) && o.rtc == StrArr(Field(N(pp), "reportable_transaction_classes")) && o.src == StrArr(Field(N(pp), "suppressed_rule_codes"))
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ref == Str(Field(Obj(Recs(N(pp))[i]), "record_ref"), U("records[") + IntText(i) + U("]"))
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].et == (if Field(Obj(Recs(N(pp))[i]), "entity_type") == Some(JStr(U("individual"))) || Field(Obj(Recs(N(pp))[i]), "entity_type") == Some(JStr(U("entity"))) then Some(Field(Obj(Recs(N(pp))[i]), "entity_type").v.s) else None)
  ensures var o := Compute(pp); o.Out? ==> o.note == NOTE
{
  reveal Compute();
}

lemma PropsB(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ref == Str(Field(Obj(Recs(N(pp))[i]), "record_ref"), U("records[") + IntText(i) + U("]"))
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].steps == Keep(Raised(Obj(Recs(N(pp))[i]), o.rvs[i].ref, Arr(Field(N(pp), "due_diligence_rules"))).v, o.src)
  ensures var o := Compute(pp); o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].steps| ==> o.rvs[i].steps[k].code !in o.src
  ensures var o := Compute(pp); o.Out? ==> o.usc == SumSteps(o.rvs) && o.ssc == SuppSum(N(pp), 0)
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ur == (if |o.rrj| == 0 || |o.rvs[i].steps| > 0 then U("undetermined") else if |o.rvs[i].matched| > 0 then U("reportable") else U("not_reportable"))
{
  reveal Compute();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    var c := MkCtx(q); var recs := Recs(q);
    forall i | 0 <= i < |recs| { RVFacts(recs[i], i, c); }
    SuppSumFacts(q, o.rvs, 0);
    assert o.rvs[0..] == o.rvs;
  }
}

lemma PropsC(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> Sorted(o.rvs[i].matched) && multiset(o.rvs[i].matched) == multiset(In(StrArr(Field(Obj(Recs(N(pp))[i]), "claimed_tax_residences")) + CpRes(Arr(Field(Obj(Recs(N(pp))[i]), "controlling_persons"))), o.rrj))
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].reason == (if |o.rrj| == 0 then U("No reportable residence jurisdictions were declared, so no claimed residence can be classified.") else if |o.rvs[i].steps| > 0 then U("One or more due-diligence steps are unsatisfied, so the claimed residence cannot be relied on.") else if |o.rvs[i].matched| > 0 then U("Claimed residence in ") + Join(o.rvs[i].matched, U(", ")) + U(" is within the declared reportable set.") else U("No claimed residence, and no controlling-person residence, falls within the declared reportable set."))
{
  reveal Compute();
  var q := N(pp);
  if InScope(q) {
    var c := MkCtx(q); var recs := Recs(q);
    forall i | 0 <= i < |recs| { RVFacts(recs[i], i, c); }
  }
}

lemma PropsE(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> |o.rvs[i].tvs| == |Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))|
  ensures var o := Compute(pp); o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ==> o.rvs[i].tvs[k].ref == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_ref"), o.rvs[i].ref + U(".transactions[") + IntText(k) + U("]")) && o.rvs[i].tvs[k].cls == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_class"), [])
{
  reveal Compute();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    var c := MkCtx(q); var recs := Recs(q);
    assert o.rtc == c.cls;
    forall i | 0 <= i < |recs| { RVFacts(recs[i], i, c); }
    forall i, k | 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ensures o.rvs[i].tvs[k].ref == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_ref"), o.rvs[i].ref + U(".transactions[") + IntText(k) + U("]")) && o.rvs[i].tvs[k].cls == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_class"), []) {
      RVFacts(recs[i], i, c);
      TxAtRef(Arr(Field(Obj(recs[i]), "transactions")), o.rvs[i].ref, o.rvs[i].ur, c, k);
    }
  }
}

lemma PropsF(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> |o.rvs[i].tvs| == |Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))|
  ensures var o := Compute(pp); o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ==> (o.rvs[i].tvs[k].rep, o.rvs[i].tvs[k].reason) == (if |o.rtc| == 0 then (U("undetermined"), U("No reportable transaction classes were declared.")) else if o.rvs[i].tvs[k].cls == [] then (U("undetermined"), U("The transaction carries no transaction_class.")) else if o.rvs[i].ur == U("undetermined") then (U("undetermined"), U("The user is not yet classifiable, so the transaction cannot be classified.")) else if o.rvs[i].ur == U("not_reportable") then (U("not_reportable"), U("The user is not a reportable user.")) else if o.rvs[i].tvs[k].cls in o.rtc then (U("reportable"), U("The transaction class is within the declared reportable set for a reportable user.")) else (U("not_reportable"), U("The transaction class is outside the declared reportable set.")))
{
  reveal Compute();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    var c := MkCtx(q); var recs := Recs(q);
    assert o.rtc == c.cls;
    forall i | 0 <= i < |recs| { RVFacts(recs[i], i, c); }
    forall i, k | 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ensures (o.rvs[i].tvs[k].rep, o.rvs[i].tvs[k].reason) == (if |o.rtc| == 0 then (U("undetermined"), U("No reportable transaction classes were declared.")) else if o.rvs[i].tvs[k].cls == [] then (U("undetermined"), U("The transaction carries no transaction_class.")) else if o.rvs[i].ur == U("undetermined") then (U("undetermined"), U("The user is not yet classifiable, so the transaction cannot be classified.")) else if o.rvs[i].ur == U("not_reportable") then (U("not_reportable"), U("The user is not a reportable user.")) else if o.rvs[i].tvs[k].cls in o.rtc then (U("reportable"), U("The transaction class is within the declared reportable set for a reportable user.")) else (U("not_reportable"), U("The transaction class is outside the declared reportable set."))) {
      RVFacts(recs[i], i, c);
      TxAtFacts(Arr(Field(Obj(recs[i]), "transactions")), o.rvs[i].ref, o.rvs[i].ur, c, k);
    }
  }
}

lemma PropsD(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures var o := Compute(pp); o.Out? ==> o.jrc == |o.jr| && o.jrc == UJ(o.rvs, |o.rtc| == 0)
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.rvs| && o.rvs[i].ur == U("undetermined") ==> exists j :: 0 <= j < |o.jr| && o.jr[j].ref == o.rvs[i].ref && o.jr[j].question == U("Is this user a reportable user?")
  ensures var o := Compute(pp); o.Out? ==> forall j :: 0 <= j < |o.jr| ==> o.jr[j].decidedBy == Str(Field(N(pp), "judgment_owner_role"), U("undeclared (supply judgment_owner_role to name the accountable role)"))
  ensures var o := Compute(pp); o.Out? ==> o.uc == (CountUr(o.rvs, U("reportable")), CountUr(o.rvs, U("not_reportable")), CountUr(o.rvs, U("undetermined"))) && o.uc.0 + o.uc.1 + o.uc.2 == o.count
  ensures var o := Compute(pp); o.Out? ==> forall e :: 0 <= e < |o.tc| ==> o.tc[e].0 !in ProtoNames() && o.tc[e].1 == CountTx(AllTv(o.rvs), o.tc[e].0, U("reportable")) && o.tc[e].2 == CountTx(AllTv(o.rvs), o.tc[e].0, U("not_reportable")) && o.tc[e].3 == CountTx(AllTv(o.rvs), o.tc[e].0, U("undetermined"))
{
  reveal Compute();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    var c := MkCtx(q); var recs := Recs(q);
    forall i | 0 <= i < |recs| { RVFacts(recs[i], i, c); }
    AllJFacts(o.rvs, c.owner, |c.cls| == 0);
    CountUrSum(o.rvs);
    TCFacts(AllTv(o.rvs));
    forall i | 0 <= i < |o.rvs| && o.rvs[i].ur == U("undetermined")
      ensures exists j :: 0 <= j < |o.jr| && o.jr[j].ref == o.rvs[i].ref && o.jr[j].question == U("Is this user a reportable user?")
    { var x := o.rvs[i].js[0]; assert x in o.jr; var j :| 0 <= j < |o.jr| && o.jr[j] == x; }
  }
}


method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.Refused? <==> !InScope(N(pp))
  ensures o.Out? ==> o.rj == Str(Field(N(pp), "reporting_jurisdiction"), []) && o.sv == Str(Field(N(pp), "schema_version"), []) && o.rp == Str(Field(N(pp), "reporting_period"), [])
  ensures o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count
  ensures o.Out? ==> o.rrj == StrArr(Field(N(pp), "reportable_residence_jurisdictions")) && o.rtc == StrArr(Field(N(pp), "reportable_transaction_classes")) && o.src == StrArr(Field(N(pp), "suppressed_rule_codes"))
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ref == Str(Field(Obj(Recs(N(pp))[i]), "record_ref"), U("records[") + IntText(i) + U("]"))
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].et == (if Field(Obj(Recs(N(pp))[i]), "entity_type") == Some(JStr(U("individual"))) || Field(Obj(Recs(N(pp))[i]), "entity_type") == Some(JStr(U("entity"))) then Some(Field(Obj(Recs(N(pp))[i]), "entity_type").v.s) else None)
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].steps == Keep(Raised(Obj(Recs(N(pp))[i]), o.rvs[i].ref, Arr(Field(N(pp), "due_diligence_rules"))).v, o.src)
  ensures o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].steps| ==> o.rvs[i].steps[k].code !in o.src
  ensures o.Out? ==> o.usc == SumSteps(o.rvs) && o.ssc == SuppSum(N(pp), 0)
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ur == (if |o.rrj| == 0 || |o.rvs[i].steps| > 0 then U("undetermined") else if |o.rvs[i].matched| > 0 then U("reportable") else U("not_reportable"))
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> Sorted(o.rvs[i].matched) && multiset(o.rvs[i].matched) == multiset(In(StrArr(Field(Obj(Recs(N(pp))[i]), "claimed_tax_residences")) + CpRes(Arr(Field(Obj(Recs(N(pp))[i]), "controlling_persons"))), o.rrj))
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].reason == (if |o.rrj| == 0 then U("No reportable residence jurisdictions were declared, so no claimed residence can be classified.") else if |o.rvs[i].steps| > 0 then U("One or more due-diligence steps are unsatisfied, so the claimed residence cannot be relied on.") else if |o.rvs[i].matched| > 0 then U("Claimed residence in ") + Join(o.rvs[i].matched, U(", ")) + U(" is within the declared reportable set.") else U("No claimed residence, and no controlling-person residence, falls within the declared reportable set."))
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> |o.rvs[i].tvs| == |Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))|
  ensures o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ==> o.rvs[i].tvs[k].ref == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_ref"), o.rvs[i].ref + U(".transactions[") + IntText(k) + U("]")) && o.rvs[i].tvs[k].cls == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_class"), [])
  ensures o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ==> (o.rvs[i].tvs[k].rep, o.rvs[i].tvs[k].reason) == (if |o.rtc| == 0 then (U("undetermined"), U("No reportable transaction classes were declared.")) else if o.rvs[i].tvs[k].cls == [] then (U("undetermined"), U("The transaction carries no transaction_class.")) else if o.rvs[i].ur == U("undetermined") then (U("undetermined"), U("The user is not yet classifiable, so the transaction cannot be classified.")) else if o.rvs[i].ur == U("not_reportable") then (U("not_reportable"), U("The user is not a reportable user.")) else if o.rvs[i].tvs[k].cls in o.rtc then (U("reportable"), U("The transaction class is within the declared reportable set for a reportable user.")) else (U("not_reportable"), U("The transaction class is outside the declared reportable set.")))
  ensures o.Out? ==> o.jrc == |o.jr| && o.jrc == UJ(o.rvs, |o.rtc| == 0)
  ensures o.Out? ==> forall i :: 0 <= i < |o.rvs| && o.rvs[i].ur == U("undetermined") ==> exists j :: 0 <= j < |o.jr| && o.jr[j].ref == o.rvs[i].ref && o.jr[j].question == U("Is this user a reportable user?")
  ensures o.Out? ==> forall j :: 0 <= j < |o.jr| ==> o.jr[j].decidedBy == Str(Field(N(pp), "judgment_owner_role"), U("undeclared (supply judgment_owner_role to name the accountable role)"))
  ensures o.Out? ==> o.uc == (CountUr(o.rvs, U("reportable")), CountUr(o.rvs, U("not_reportable")), CountUr(o.rvs, U("undetermined"))) && o.uc.0 + o.uc.1 + o.uc.2 == o.count
  ensures o.Out? ==> forall e :: 0 <= e < |o.tc| ==> o.tc[e].0 !in ProtoNames() && o.tc[e].1 == CountTx(AllTv(o.rvs), o.tc[e].0, U("reportable")) && o.tc[e].2 == CountTx(AllTv(o.rvs), o.tc[e].0, U("not_reportable")) && o.tc[e].3 == CountTx(AllTv(o.rvs), o.tc[e].0, U("undetermined"))
  ensures o.Out? ==> o.note == NOTE
{
  o := Compute(pp);
  PropsZ(pp); PropsA(pp); PropsB(pp); PropsC(pp); PropsE(pp); PropsF(pp); PropsD(pp);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  var o := TwinCompute(pp);
  assert o.Refused? <==> !InScope(N(pp));
  assert o.Out? ==> o.rj == Str(Field(N(pp), "reporting_jurisdiction"), []) && o.sv == Str(Field(N(pp), "schema_version"), []) && o.rp == Str(Field(N(pp), "reporting_period"), []);
  assert o.Out? ==> o.count == |Recs(N(pp))| && |o.rvs| == o.count;
  assert o.Out? ==> o.rrj == StrArr(Field(N(pp), "reportable_residence_jurisdictions")) && o.rtc == StrArr(Field(N(pp), "reportable_transaction_classes")) && o.src == StrArr(Field(N(pp), "suppressed_rule_codes"));
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ref == Str(Field(Obj(Recs(N(pp))[i]), "record_ref"), U("records[") + IntText(i) + U("]"));
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].et == (if Field(Obj(Recs(N(pp))[i]), "entity_type") == Some(JStr(U("individual"))) || Field(Obj(Recs(N(pp))[i]), "entity_type") == Some(JStr(U("entity"))) then Some(Field(Obj(Recs(N(pp))[i]), "entity_type").v.s) else None);
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].steps == Keep(Raised(Obj(Recs(N(pp))[i]), o.rvs[i].ref, Arr(Field(N(pp), "due_diligence_rules"))).v, o.src);
  assert o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].steps| ==> o.rvs[i].steps[k].code !in o.src;
  assert o.Out? ==> o.usc == SumSteps(o.rvs) && o.ssc == SuppSum(N(pp), 0);
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].ur == (if |o.rrj| == 0 || |o.rvs[i].steps| > 0 then U("undetermined") else if |o.rvs[i].matched| > 0 then U("reportable") else U("not_reportable"));
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> Sorted(o.rvs[i].matched) && multiset(o.rvs[i].matched) == multiset(In(StrArr(Field(Obj(Recs(N(pp))[i]), "claimed_tax_residences")) + CpRes(Arr(Field(Obj(Recs(N(pp))[i]), "controlling_persons"))), o.rrj));
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> o.rvs[i].reason == (if |o.rrj| == 0 then U("No reportable residence jurisdictions were declared, so no claimed residence can be classified.") else if |o.rvs[i].steps| > 0 then U("One or more due-diligence steps are unsatisfied, so the claimed residence cannot be relied on.") else if |o.rvs[i].matched| > 0 then U("Claimed residence in ") + Join(o.rvs[i].matched, U(", ")) + U(" is within the declared reportable set.") else U("No claimed residence, and no controlling-person residence, falls within the declared reportable set."));
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| ==> |o.rvs[i].tvs| == |Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))|;
  assert o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ==> o.rvs[i].tvs[k].ref == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_ref"), o.rvs[i].ref + U(".transactions[") + IntText(k) + U("]")) && o.rvs[i].tvs[k].cls == Str(Field(Obj(Arr(Field(Obj(Recs(N(pp))[i]), "transactions"))[k]), "transaction_class"), []);
  assert o.Out? ==> forall i, k :: 0 <= i < |o.rvs| && 0 <= k < |o.rvs[i].tvs| ==> (o.rvs[i].tvs[k].rep, o.rvs[i].tvs[k].reason) == (if |o.rtc| == 0 then (U("undetermined"), U("No reportable transaction classes were declared.")) else if o.rvs[i].tvs[k].cls == [] then (U("undetermined"), U("The transaction carries no transaction_class.")) else if o.rvs[i].ur == U("undetermined") then (U("undetermined"), U("The user is not yet classifiable, so the transaction cannot be classified.")) else if o.rvs[i].ur == U("not_reportable") then (U("not_reportable"), U("The user is not a reportable user.")) else if o.rvs[i].tvs[k].cls in o.rtc then (U("reportable"), U("The transaction class is within the declared reportable set for a reportable user.")) else (U("not_reportable"), U("The transaction class is outside the declared reportable set.")));
  assert o.Out? ==> o.jrc == |o.jr| && o.jrc == UJ(o.rvs, |o.rtc| == 0);
  assert o.Out? ==> forall i :: 0 <= i < |o.rvs| && o.rvs[i].ur == U("undetermined") ==> exists j :: 0 <= j < |o.jr| && o.jr[j].ref == o.rvs[i].ref && o.jr[j].question == U("Is this user a reportable user?");
  assert o.Out? ==> forall j :: 0 <= j < |o.jr| ==> o.jr[j].decidedBy == Str(Field(N(pp), "judgment_owner_role"), U("undeclared (supply judgment_owner_role to name the accountable role)"));
  assert o.Out? ==> o.uc == (CountUr(o.rvs, U("reportable")), CountUr(o.rvs, U("not_reportable")), CountUr(o.rvs, U("undetermined"))) && o.uc.0 + o.uc.1 + o.uc.2 == o.count;
  assert o.Out? ==> forall e :: 0 <= e < |o.tc| ==> o.tc[e].0 !in ProtoNames() && o.tc[e].1 == CountTx(AllTv(o.rvs), o.tc[e].0, U("reportable")) && o.tc[e].2 == CountTx(AllTv(o.rvs), o.tc[e].0, U("not_reportable")) && o.tc[e].3 == CountTx(AllTv(o.rvs), o.tc[e].0, U("undetermined"));
  assert o.Out? ==> o.note == NOTE;
}

// Witness: residences sort by UTF-16 code units, upper case before lower case.
lemma WitnessSort() ensures Sort([U("fr"), U("FR"), U("DE")]) == [U("DE"), U("FR"), U("fr")]
{
  var a, b, c := U("fr"), U("FR"), U("DE");
  assert LexLt(b, a); assert LexLt(c, b);
  assert [a, b, c][..2] == [a, b] && [a, b][..1] == [a] && [a][..0] == [];
  assert Sort([a]) == [a];
  assert Sort([a, b]) == Ins(b, [a]) == [b, a];
  assert Sort([a, b, c]) == Ins(c, [b, a]) == [c, b, a];
}

// Witness: String() of an array joins with commas and prints null as nothing; an object with its own toString key makes the kernel throw.
lemma WitnessText()
  ensures TSJ(JArr([JNum(1.0), JNull, JStr(U("a"))])) == Ok(U("1,,a"))
  ensures TSJ(JObj([(U("toString"), JNum(1.0))])).Bad? && TSJ(JNum(0.5)).Bad?
{ assert (0.5).Floor == 0; }

// Witness: "10" is an array-index key and sorts after "2"; "01" is not an index key.
lemma WitnessKeys() ensures IsIdx(U("10")) && IsIdx(U("2")) && !IsIdx(U("01")) && NumLt(U("2"), U("10"))
{ assert DigVal(U("10")) == 10; assert U("01")[0] == 48; }
