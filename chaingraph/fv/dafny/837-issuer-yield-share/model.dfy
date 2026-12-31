// Dafny model of compute() for 837-issuer-yield-share.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// A number comes with its exact value and its JavaScript text (String(x)), which the model
// uses only where the kernel writes String(x) into a refusal detail.

datatype J = JNull | JBool(b: bool) | JNum(r: real, t: seq<int>) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AInt(i: int)
datatype MRef = NoRef | ARef(t: seq<int>)
datatype Share = Share(role: seq<int>, isBp: bool, bp: int, amount: int)
datatype Tr = Tr(index: int, payer: seq<int>, funded: seq<int>, value: int, cond: seq<int>, payerIssuer: bool, fundedIssuer: bool, ruleRef: seq<int>)
datatype Out = Refused(profile: MText, rverdict: seq<int>, because: seq<int>, detail: MText, rmanual: bool)
  | Ok(profileT: seq<int>, proposed: bool, verdict: seq<int>, basis: seq<int>, days: int, avg: MInt, bp: MInt, declIncome: MInt, income: int,
       shares: seq<Share>, allocSum: int, conserving: bool, trace: seq<Tr>, flags: seq<seq<int>>, factsOnly: bool, noOpinion: bool, manual: bool)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const MAXSAFE: real := 9007199254740991.0
const MAX_DEPTH: int := 504
const MAX_VALUES: int := 199000
const GENIUS: seq<int> := U("genius_enacted")
const HASHR: seq<int> := U("input_not_hashable")
const PROF: seq<int> := U("profile_must_be_genius_enacted")
const DAYS: seq<int> := U("period_days_must_be_integer_1_to_366")
const DECL: seq<int> := U("reserve_income_minor_must_be_nonnegative_integer")
const AVG: seq<int> := U("avg_reserve_value_minor_must_be_nonnegative_integer")
const YBP: seq<int> := U("reserve_yield_bp_must_be_") + U("integer_0_to_100000")
const INCX: seq<int> := U("reserve_income_minor_exceeds_max_safe_integer")
const SPLIT: seq<int> := U("split_must_be_array_1_to_16")
const ROLE: seq<int> := U("split_party_role_must_be_snake_case")
const ONE: seq<int> := U("split_entry_needs_exactly_one_of_share_bp_or_fixed_minor")
const SBP: seq<int> := U("share_bp_must_be_integer_0_to_10000")
const FIX: seq<int> := U("fixed_minor_must_be_nonnegative_integer")
const ALLX: seq<int> := U("allocated_share_sum_") + U("exceeds_max_safe_integer")
const RPRES: seq<int> := U("holder_rewards_must_be_") + U("present_use_empty_array")
const RARR: seq<int> := U("holder_rewards_must_be_array_0_to_64")
const PAYER: seq<int> := U("reward_payer_role_must_be_enumerated")
const FUND: seq<int> := U("reward_funded_from_must_be_enumerated")
const VAL: seq<int> := U("reward_value_minor_must_be_") + U("nonnegative_integer")
const COND: seq<int> := U("reward_conditioned_on_must_be_enumerated")
const F_PAID: seq<int> := U("ISSUER_PAID_HOLDER_YIELD")
const F_FUND: seq<int> := U("REWARD_FUNDED_FROM_ISSUER_SHARE")
const F_SPLIT: seq<int> := U("SPLIT_NOT_CONSERVING")
const V_PRES: seq<int> := U("ISSUER_YIELD_PRESENT")
const V_REV: seq<int> := U("REVIEW")
const V_NO: seq<int> := U("NO_ISSUER_YIELD")
const RESERVE: seq<int> := U("reserve_income")
const ISSUERS: set<seq<int>> := {U("issuer"), U("permitted_issuer"), U("foreign_issuer")}
const PAYERS: set<seq<int>> := {U("issuer"), U("permitted_issuer"), U("foreign_issuer"), U("platform"), U("distributor"), U("custodian")}
const FUNDS: set<seq<int>> := {U("reserve_income"), U("distributor_margin"), U("other")}
const CONDS: set<seq<int>> := {U("holding"), U("activity"), U("none")}

function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function Take(t: seq<int>, n: nat): seq<int> { if |t| <= n then t else t[..n] }

function Get(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else Get(ps[1..], k) }
// Property read: a member of an object, nothing on any other value (none of the names read is inherited).
function Field(v: J, k: seq<int>): Opt { if v.JObj? then Get(v.o, k) else None }
predicate Falsy(v: Opt) { v.None? || v.v.JNull? || v.v == JBool(false) || (v.v.JNum? && v.v.r == 0.0) || v.v == JStr([]) }
// `x || {}`
function OrE(v: Opt): J { if Falsy(v) then JObj([]) else v.v }
predicate Nullish(v: Opt) { v.None? || v.v.JNull? }
predicate SafeInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && -MAXSAFE <= v.v.r <= MAXSAFE }
function IntOf(v: Opt): int requires v.Some? && v.v.JNum? { v.v.r.Floor }

// String(v) for a JSON value; show(v) writes 'absent' for undefined and null.
function Str(v: J): seq<int> decreases v, 1 {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => Join(v, a, 0)
}
function Join(parent: J, a: seq<J>, i: nat): seq<int> requires parent == JArr(a) && i <= |a| decreases parent, 0, |a| - i {
  if i == |a| then [] else (if i > 0 then [44] else []) + (if a[i].JNull? then [] else Str(a[i])) + Join(parent, a, i + 1)
}
function Show(v: Opt): seq<int> { if Nullish(v) then U("absent") else Str(v.v) }
function TypeOf(v: J): seq<int> { match v case JStr(_) => U("string") case JNum(_, _) => U("number") case JBool(_) => U("boolean") case _ => U("object") }
// show(Array.isArray(x) ? x.length : (x == null ? null : typeof x))
function ShowShape(v: Opt): seq<int> { if Nullish(v) then U("absent") else if v.v.JArr? then NatText(|v.v.a|) else TypeOf(v.v) }

// ---- hashability walk: keys in sorted order (code-unit order), first refusal wins ----
predicate KeyLess(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && KeyLess(a[1..], b[1..]))) }
function MinIdx(ps: seq<(seq<int>, J)>): nat requires |ps| > 0 ensures MinIdx(ps) < |ps| decreases |ps| {
  if |ps| == 1 then 0 else (var m := MinIdx(ps[1..]) + 1; if KeyLess(ps[m].0, ps[0].0) then m else 0)
}
predicate Unsafe(r: real) { r == r.Floor as real && (r > MAXSAFE || r < -MAXSAFE) }
function Walk(v: J, path: seq<int>, d: int, n: int): (MRef, int) decreases v, 2 {
  if d > MAX_DEPTH then (ARef(U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": too_deep")), n)
  else if n + 1 > MAX_VALUES then (ARef(U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": too_many_values")), n + 1)
  else match v
    case JNum(r, _) => if Unsafe(r) then (ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": unsafe_integer")), n + 1) else (NoRef, n + 1)
    case JArr(a) => WalkArr(v, a, 0, |a|, path, d + 1, (NoRef, n + 1))
    case JObj(ps) => WalkObj(v, ps, path, d + 1, (NoRef, n + 1))
    case _ => (NoRef, n + 1)
}
// The array walk splits the index range in halves (same left-to-right order) so the compiled twin's stack stays shallow.
function WalkArr(parent: J, a: seq<J>, lo: nat, hi: nat, path: seq<int>, d: int, w: (MRef, int)): (MRef, int)
  requires parent == JArr(a) && lo <= hi <= |a| decreases parent, 1, hi - lo {
  if w.0.ARef? || lo == hi then w
  else if hi - lo == 1 then Walk(a[lo], path + [91] + NatText(lo) + [93], d, w.1)
  else WalkArr(parent, a, (lo + hi) / 2, hi, path, d, WalkArr(parent, a, lo, (lo + hi) / 2, path, d, w))
}
function Drop(ps: seq<(seq<int>, J)>, m: nat): seq<(seq<int>, J)> requires m < |ps| { ps[..m] + ps[m + 1..] }
function WalkObj(parent: J, ps: seq<(seq<int>, J)>, path: seq<int>, d: int, w: (MRef, int)): (MRef, int)
  requires parent.JObj? && forall p :: p in ps ==> p in parent.o decreases parent, 1, |ps| {
  if w.0.ARef? || |ps| == 0 then w else
  assert ps[MinIdx(ps)] in parent.o;
  WalkObj(parent, Drop(ps, MinIdx(ps)), path, d, Walk(ps[MinIdx(ps)].1, path + [46] + ps[MinIdx(ps)].0, d, w.1))
}

// ---- split entries ----
predicate RoleOk(v: Opt) { v.Some? && v.v.JStr? && 3 <= |v.v.s| <= 24 && forall i :: 0 <= i < |v.v.s| ==> (97 <= v.v.s[i] <= 122 || v.v.s[i] == 95) }
datatype ERes = EBad(reason: seq<int>, detail: seq<int>) | EGood
function EntryCheck(x: J): ERes {
  var e := OrE(Some(x));
  var role := Field(e, U("party_role"));
  var b := Field(e, U("share_bp"));
  var f := Field(e, U("fixed_minor"));
  if !RoleOk(role) then EBad(ROLE, Take(Show(role), 40))
  else if !Nullish(b) == !Nullish(f) then EBad(ONE, role.v.s)
  else if !Nullish(b) then (if !SafeInt(b) || IntOf(b) < 0 || IntOf(b) > 10000 then EBad(SBP, Show(b)) else EGood)
  else if !SafeInt(f) || IntOf(f) < 0 then EBad(FIX, Show(f)) else EGood
}
function ShareOf(x: J, income: int): Share requires EntryCheck(x).EGood? {
  var e := OrE(Some(x));
  var b := Field(e, U("share_bp"));
  if !Nullish(b) then Share(Field(e, U("party_role")).v.s, true, IntOf(b), income * IntOf(b) / 10000)
  else Share(Field(e, U("party_role")).v.s, false, 0, IntOf(Field(e, U("fixed_minor"))))
}
function FirstBadE(a: seq<J>, i: nat): nat requires i <= |a|
  ensures i <= FirstBadE(a, i) <= |a| && (forall j :: i <= j < FirstBadE(a, i) ==> EntryCheck(a[j]).EGood?) && (FirstBadE(a, i) < |a| ==> EntryCheck(a[FirstBadE(a, i)]).EBad?) decreases |a| - i {
  if i == |a| || EntryCheck(a[i]).EBad? then i else FirstBadE(a, i + 1)
}
function SumAmt(s: seq<Share>): int decreases |s| { if |s| == 0 then 0 else SumAmt(s[..|s| - 1]) + s[|s| - 1].amount }
predicate HasBp(s: seq<Share>) { exists i :: 0 <= i < |s| && s[i].isBp }
function SumBp(s: seq<Share>): int decreases |s| { if |s| == 0 then 0 else SumBp(s[..|s| - 1]) + s[|s| - 1].bp }

// ---- holder rewards ----
function RewardCheck(x: J): ERes {
  var r := OrE(Some(x));
  var p := Field(r, U("payer_role"));
  var f := Field(r, U("funded_from"));
  var v := Field(r, U("value_minor"));
  var c := Field(r, U("conditioned_on"));
  if !(p.Some? && p.v.JStr? && p.v.s in PAYERS) then EBad(PAYER, Take(Show(p), 40))
  else if !(f.Some? && f.v.JStr? && f.v.s in FUNDS) then EBad(FUND, Take(Show(f), 40))
  else if !SafeInt(v) || IntOf(v) < 0 then EBad(VAL, Show(v))
  else if !(c.Some? && c.v.JStr? && c.v.s in CONDS) then EBad(COND, Take(Show(c), 40))
  else EGood
}
function TraceOf(x: J, i: int): Tr requires RewardCheck(x).EGood? {
  var r := OrE(Some(x));
  var p := Field(r, U("payer_role")).v.s;
  var f := Field(r, U("funded_from")).v.s;
  Tr(i, p, f, IntOf(Field(r, U("value_minor"))), Field(r, U("conditioned_on")).v.s, p in ISSUERS, f == RESERVE, U("issuer_yield_prohibition"))
}
function FirstBadR(a: seq<J>, i: nat): nat requires i <= |a|
  ensures i <= FirstBadR(a, i) <= |a| && (forall j :: i <= j < FirstBadR(a, i) ==> RewardCheck(a[j]).EGood?) && (FirstBadR(a, i) < |a| ==> RewardCheck(a[FirstBadR(a, i)]).EBad?) decreases |a| - i {
  if i == |a| || RewardCheck(a[i]).EBad? then i else FirstBadR(a, i + 1)
}

// ---- compute() ----
function Refuse(P: J, because: seq<int>, detail: seq<int>): Out {
  var pr := Field(P, U("profile"));
  Refused(if pr.Some? && pr.v.JStr? then AText(pr.v.s) else NoText, U("refused"), because, if |detail| == 0 then NoText else AText(detail), true)
}
function Compute(pp: Opt): Out {
  var P := OrE(pp);
  var hr := Walk(P, U("pp"), 1, 0).0;
  if hr.ARef? then Refuse(P, HASHR, Take(hr.t, 120))
  else if Field(P, U("profile")) != Some(JStr(GENIUS)) then Refuse(P, PROF, Take(Show(Field(P, U("profile"))), 60))
  else
  var per := OrE(Field(P, U("period")));
  var days := Field(per, U("days"));
  if !SafeInt(days) || IntOf(days) < 1 || IntOf(days) > 366 then Refuse(P, DAYS, Show(days))
  else
  var dec := Field(per, U("reserve_income_minor"));
  var avg := Field(per, U("avg_reserve_value_minor"));
  var bp := Field(per, U("reserve_yield_bp"));
  if !Nullish(dec) && (!SafeInt(dec) || IntOf(dec) < 0) then Refuse(P, DECL, Show(dec))
  else if Nullish(dec) && (!SafeInt(avg) || IntOf(avg) < 0) then Refuse(P, AVG, Show(avg))
  else if Nullish(dec) && (!SafeInt(bp) || IntOf(bp) < 0 || IntOf(bp) > 100000) then Refuse(P, YBP, Show(bp))
  else
  var income := if !Nullish(dec) then IntOf(dec) else (IntOf(avg) * IntOf(bp) / 10000) * IntOf(days) / 365;
  if income as real > MAXSAFE then Refuse(P, INCX, U("recomputed income above 9007199254740991"))
  else
  var split := Field(P, U("split"));
  if !(split.Some? && split.v.JArr? && 1 <= |split.v.a| <= 16) then Refuse(P, SPLIT, ShowShape(split))
  else
  var sa := split.v.a;
  var k := FirstBadE(sa, 0);
  if k < |sa| then Refuse(P, EntryCheck(sa[k]).reason, EntryCheck(sa[k]).detail)
  else
  var shares := seq(|sa|, i requires 0 <= i < |sa| => ShareOf(sa[i], income));
  var alloc := SumAmt(shares);
  if alloc as real > MAXSAFE then Refuse(P, ALLX, U("split amounts sum above 9007199254740991"))
  else
  var rw := Field(P, U("holder_rewards"));
  if Nullish(rw) then Refuse(P, RPRES, U("absent"))
  else if !(rw.v.JArr? && |rw.v.a| <= 64) then Refuse(P, RARR, ShowShape(rw))
  else
  var ra := rw.v.a;
  var q := FirstBadR(ra, 0);
  if q < |ra| then Refuse(P, RewardCheck(ra[q]).reason, RewardCheck(ra[q]).detail)
  else
  var trace := seq(|ra|, i requires 0 <= i < |ra| => TraceOf(ra[i], i));
  var paid := exists i :: 0 <= i < |trace| && trace[i].payerIssuer;
  var funded := exists i :: 0 <= i < |trace| && trace[i].fundedIssuer && !trace[i].payerIssuer;
  var conserving := alloc == income && (!HasBp(shares) || SumBp(shares) == 10000);
  var flags := (if paid then [F_PAID] else []) + (if funded then [F_FUND] else []) + (if !conserving then [F_SPLIT] else []);
  var verdict := if paid then V_PRES else if funded then V_REV else V_NO;
  Ok(GENIUS, false, verdict, if !Nullish(dec) then U("declared_reserve_income_minor") else U("recomputed_from_yield_bp"), IntOf(days),
     if !Nullish(dec) then NoInt else AInt(IntOf(avg)), if !Nullish(dec) then NoInt else AInt(IntOf(bp)), if !Nullish(dec) then AInt(IntOf(dec)) else NoInt,
     income, shares, alloc, conserving, trace, flags, true, true, verdict != V_NO || |flags| > 0)
}

// ---- specification helpers (separate from the model's functions) ----
const MSI: int := 9007199254740991
function SLook(ps: seq<(seq<int>, J)>, k: seq<int>, i: nat): Opt requires i <= |ps| decreases |ps| - i {
  if i == |ps| then None else if ps[i].0 == k then Some(ps[i].1) else SLook(ps, k, i + 1)
}
function SF(v: J, k: seq<int>): Opt { match v case JObj(ps) => SLook(ps, k, 0) case _ => None }
function SOr(x: Opt): J { if x == None || x == Some(JNull) || x == Some(JBool(false)) || x == Some(JStr([])) || (x.Some? && x.v.JNum? && x.v.r == 0.0) then JObj([]) else x.v }
function SV(pp: Opt): J { SOr(pp) }
predicate SHas(x: Opt) { x != None && x != Some(JNull) }
predicate SIntIn(x: Opt, lo: int, hi: int) { x.Some? && x.v.JNum? && x.v.r.Floor as real == x.v.r && lo <= x.v.r.Floor <= hi }
function SN(x: Opt): int { if x.Some? && x.v.JNum? then x.v.r.Floor else 0 }
function STxt(t: seq<int>): MText { if t == [] then NoText else AText(t) }
predicate SNoUnsafe(v: J) decreases v {
  match v
  case JNum(r, _) => !(r.Floor as real == r && (r.Floor > MSI || r.Floor < -MSI))
  case JArr(a) => forall i :: 0 <= i < |a| ==> SNoUnsafe(a[i])
  case JObj(ps) => forall i :: 0 <= i < |ps| ==> SNoUnsafe(ps[i].1)
  case _ => true
}
function SPer(pp: Opt): J { SOr(SF(SV(pp), U("period"))) }
function SDays(pp: Opt): Opt { SF(SPer(pp), U("days")) }
function SDec(pp: Opt): Opt { SF(SPer(pp), U("reserve_income_minor")) }
function SAvg(pp: Opt): Opt { SF(SPer(pp), U("avg_reserve_value_minor")) }
function SBp(pp: Opt): Opt { SF(SPer(pp), U("reserve_yield_bp")) }
predicate SDecl(pp: Opt) { SHas(SDec(pp)) }
opaque predicate SPre1(pp: Opt) { Walk(SV(pp), U("pp"), 1, 0).0.NoRef? }
opaque predicate SPre2(pp: Opt) { SPre1(pp) && SF(SV(pp), U("profile")) == Some(JStr(U("genius_enacted"))) }
opaque predicate SPre3(pp: Opt) { SPre2(pp) && SIntIn(SDays(pp), 1, 366) }
opaque predicate SPre4(pp: Opt) { SPre3(pp) && (if SDecl(pp) then SIntIn(SDec(pp), 0, MSI) else SIntIn(SAvg(pp), 0, MSI) && SIntIn(SBp(pp), 0, 100000)) }
function SInc(pp: Opt): int { if SDecl(pp) then SN(SDec(pp)) else SN(SAvg(pp)) * SN(SBp(pp)) / 10000 * SN(SDays(pp)) / 365 }
opaque predicate SPre5(pp: Opt) { SPre4(pp) && SInc(pp) <= MSI }
function SSplitV(pp: Opt): Opt { SF(SV(pp), U("split")) }
function SSplit(pp: Opt): seq<J> { if SSplitV(pp).Some? && SSplitV(pp).v.JArr? then SSplitV(pp).v.a else [] }
opaque predicate SPre6(pp: Opt) { SPre5(pp) && SSplitV(pp).Some? && SSplitV(pp).v.JArr? && 1 <= |SSplit(pp)| <= 16 }
function SE(x: J): J { SOr(Some(x)) }
opaque predicate SRoleOk(x: J) { var r := SF(SE(x), U("party_role")); r.Some? && r.v.JStr? && 3 <= |r.v.s| <= 24 && forall i :: 0 <= i < |r.v.s| ==> r.v.s[i] == 95 || 97 <= r.v.s[i] <= 122 }
opaque predicate SOneOk(x: J) { SHas(SF(SE(x), U("share_bp"))) != SHas(SF(SE(x), U("fixed_minor"))) }
opaque predicate SIsBp(x: J) { SHas(SF(SE(x), U("share_bp"))) }
opaque predicate SValOk(x: J) { if SIsBp(x) then SIntIn(SF(SE(x), U("share_bp")), 0, 10000) else SIntIn(SF(SE(x), U("fixed_minor")), 0, MSI) }
opaque predicate SEntOk(x: J) { SRoleOk(x) && SOneOk(x) && SValOk(x) }
function SAmt(x: J, inc: int): int { if SIsBp(x) then inc * SN(SF(SE(x), U("share_bp"))) / 10000 else SN(SF(SE(x), U("fixed_minor"))) }
function SSumIn(a: seq<J>, inc: int): int decreases |a| { if a == [] then 0 else SAmt(a[0], inc) + SSumIn(a[1..], inc) }
opaque predicate SPre7(pp: Opt) { SPre6(pp) && forall i :: 0 <= i < |SSplit(pp)| ==> SEntOk(SSplit(pp)[i]) }
opaque predicate SPre8(pp: Opt) { SPre7(pp) && SSumIn(SSplit(pp), SInc(pp)) <= MSI }
function SRw(pp: Opt): Opt { SF(SV(pp), U("holder_rewards")) }
function SRews(pp: Opt): seq<J> { if SRw(pp).Some? && SRw(pp).v.JArr? then SRw(pp).v.a else [] }
opaque predicate SPre9(pp: Opt) { SPre8(pp) && SHas(SRw(pp)) }
opaque predicate SPre10(pp: Opt) { SPre9(pp) && SRw(pp).Some? && SRw(pp).v.JArr? && |SRews(pp)| <= 64 }
function SRf(x: J, k: string): Opt { SF(SE(x), U(k)) }
predicate SIn(x: Opt, ws: seq<seq<int>>) { x.Some? && x.v.JStr? && exists i :: 0 <= i < |ws| && ws[i] == x.v.s }
opaque predicate SPayOk(x: J) { SIn(SRf(x, "payer_role"), [U("issuer"), U("permitted_issuer"), U("foreign_issuer"), U("platform"), U("distributor"), U("custodian")]) }
opaque predicate SFundOk(x: J) { SIn(SRf(x, "funded_from"), [U("reserve_income"), U("distributor_margin"), U("other")]) }
opaque predicate SVOk(x: J) { SIntIn(SRf(x, "value_minor"), 0, MSI) }
opaque predicate SCondOk(x: J) { SIn(SRf(x, "conditioned_on"), [U("holding"), U("activity"), U("none")]) }
opaque predicate SRewOk(x: J) { SPayOk(x) && SFundOk(x) && SVOk(x) && SCondOk(x) }
function SSumS(s: seq<Share>): int decreases |s| { if s == [] then 0 else s[0].amount + SSumS(s[1..]) }
function SBpS(s: seq<Share>): int decreases |s| { if s == [] then 0 else s[0].bp + SBpS(s[1..]) }
lemma Chain(pp: Opt) ensures (SPre10(pp) ==> SPre9(pp)) && (SPre9(pp) ==> SPre8(pp)) && (SPre8(pp) ==> SPre7(pp)) && (SPre7(pp) ==> SPre6(pp)) && (SPre6(pp) ==> SPre5(pp)) && (SPre5(pp) ==> SPre4(pp)) && (SPre4(pp) ==> SPre3(pp)) && (SPre3(pp) ==> SPre2(pp)) && (SPre2(pp) ==> SPre1(pp)) {
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10();
}

// ---- proofs: the specification helpers read the same values as the model ----
lemma LookEq(ps: seq<(seq<int>, J)>, k: seq<int>, i: nat) requires i <= |ps| ensures SLook(ps, k, i) == Get(ps[i..], k) decreases |ps| - i {
  if i < |ps| { LookEq(ps, k, i + 1); assert ps[i..][1..] == ps[i + 1..]; }
}
lemma FEq(v: J, k: seq<int>) ensures SF(v, k) == Field(v, k) { if v.JObj? { LookEq(v.o, k, 0); assert v.o[0..] == v.o; } }
lemma Distinct()
  ensures |HASHR| == 18 && |PROF| == 30 && |DAYS| == 36 && |DECL| == 48 && |AVG| == 51 && |YBP| == 44 && |INCX| == 45 && |SPLIT| == 27 && |ROLE| == 35 && |ONE| == 56
  ensures |SBP| == 35 && |FIX| == 39 && |ALLX| == 44 && |RPRES| == 46 && |RARR| == 36 && |PAYER| == 36 && |FUND| == 37 && |VAL| == 46 && |COND| == 40
  ensures DAYS[0] != RARR[0] && DAYS[0] != PAYER[0] && RARR[0] != PAYER[0] && YBP[0] != ALLX[0] && ROLE[1] != SBP[1] && RPRES[0] != VAL[0]
  ensures V_PRES != V_REV && V_PRES != V_NO && V_REV != V_NO
{
  assert DAYS[0] == 'p' as int && RARR[0] == 'h' as int && PAYER[0] == 'r' as int && YBP[0] == 'r' as int && ALLX[0] == 'a' as int;
  assert ROLE[1] == 'p' as int && SBP[1] == 'h' as int && RPRES[0] == 'h' as int && VAL[0] == 'r' as int;
}
lemma UnsafeWalk(v: J, path: seq<int>, d: int, n: int) requires !SNoUnsafe(v) ensures Walk(v, path, d, n).0.ARef? decreases v, 2 {
  if d > MAX_DEPTH || n + 1 > MAX_VALUES {} else {
    match v
    case JArr(a) => { var i :| 0 <= i < |a| && !SNoUnsafe(a[i]); UnsafeArr(v, a, 0, |a|, i, path, d + 1, (NoRef, n + 1)); }
    case JObj(ps) => { var i :| 0 <= i < |ps| && !SNoUnsafe(ps[i].1); UnsafeObj(v, ps, i, path, d + 1, (NoRef, n + 1)); }
    case JNum(r, _) => {}
  }
}
lemma UnsafeArr(parent: J, a: seq<J>, lo: nat, hi: nat, i: nat, path: seq<int>, d: int, w: (MRef, int))
  requires parent == JArr(a) && lo <= i < hi <= |a| && !SNoUnsafe(a[i]) ensures WalkArr(parent, a, lo, hi, path, d, w).0.ARef? decreases parent, 1, hi - lo {
  if w.0.ARef? {} else if hi - lo == 1 { UnsafeWalk(a[lo], path + [91] + NatText(lo) + [93], d, w.1); }
  else {
    var mid := (lo + hi) / 2;
    if i < mid { UnsafeArr(parent, a, lo, mid, i, path, d, w); RefArr(parent, a, mid, hi, path, d, WalkArr(parent, a, lo, mid, path, d, w)); }
    else { UnsafeArr(parent, a, mid, hi, i, path, d, WalkArr(parent, a, lo, mid, path, d, w)); }
  }
}
lemma RefArr(parent: J, a: seq<J>, lo: nat, hi: nat, path: seq<int>, d: int, w: (MRef, int))
  requires parent == JArr(a) && lo <= hi <= |a| && w.0.ARef? ensures WalkArr(parent, a, lo, hi, path, d, w).0.ARef? {}
lemma UnsafeObj(parent: J, ps: seq<(seq<int>, J)>, i: nat, path: seq<int>, d: int, w: (MRef, int))
  requires parent.JObj? && (forall p :: p in ps ==> p in parent.o) && i < |ps| && !SNoUnsafe(ps[i].1)
  ensures WalkObj(parent, ps, path, d, w).0.ARef? decreases parent, 1, |ps| {
  if w.0.ARef? {} else {
    var m := MinIdx(ps);
    assert ps[m] in parent.o;
    var inner := Walk(ps[m].1, path + [46] + ps[m].0, d, w.1);
    forall p | p in Drop(ps, m) ensures p in parent.o { }
    if m == i { UnsafeWalk(ps[m].1, path + [46] + ps[m].0, d, w.1); RefObj(parent, Drop(ps, m), path, d, inner); }
    else { var j := if i < m then i else i - 1; assert Drop(ps, m)[j] == ps[i]; UnsafeObj(parent, Drop(ps, m), j, path, d, inner); }
  }
}
lemma RefObj(parent: J, ps: seq<(seq<int>, J)>, path: seq<int>, d: int, w: (MRef, int))
  requires parent.JObj? && (forall p :: p in ps ==> p in parent.o) && w.0.ARef? ensures WalkObj(parent, ps, path, d, w) == w {}

// ---- proofs: one split entry and one reward ----
lemma EntryL(x: J, inc: int)
  ensures EntryCheck(x).EGood? <==> SEntOk(x)
  ensures EntryCheck(x).EBad? ==> (EntryCheck(x).reason == ROLE <==> !SRoleOk(x)) && (EntryCheck(x).reason == ONE <==> SRoleOk(x) && !SOneOk(x))
  ensures EntryCheck(x).EBad? ==> (EntryCheck(x).reason == SBP <==> SRoleOk(x) && SOneOk(x) && SIsBp(x)) && (EntryCheck(x).reason == FIX <==> SRoleOk(x) && SOneOk(x) && !SIsBp(x))
  ensures EntryCheck(x).EGood? ==> var s := ShareOf(x, inc); SF(SE(x), U("party_role")) == Some(JStr(s.role)) && s.isBp == SIsBp(x) && s.bp == (if s.isBp then SN(SF(SE(x), U("share_bp"))) else 0) && s.amount == SAmt(x, inc)
  ensures EntryCheck(x).EGood? && SIsBp(x) ==> 0 <= ShareOf(x, inc).bp <= 10000
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Distinct();
  var e := OrE(Some(x)); assert SE(x) == e;
  FEq(e, U("party_role")); FEq(e, U("share_bp")); FEq(e, U("fixed_minor"));
}
lemma RewardL(x: J, i: int)
  ensures RewardCheck(x).EGood? <==> SRewOk(x)
  ensures RewardCheck(x).EBad? ==> (RewardCheck(x).reason == PAYER <==> !SPayOk(x)) && (RewardCheck(x).reason == FUND <==> SPayOk(x) && !SFundOk(x))
  ensures RewardCheck(x).EBad? ==> (RewardCheck(x).reason == VAL <==> SPayOk(x) && SFundOk(x) && !SVOk(x)) && (RewardCheck(x).reason == COND <==> SPayOk(x) && SFundOk(x) && SVOk(x))
  ensures RewardCheck(x).EGood? ==> var t := TraceOf(x, i); t.index == i && SRf(x, "payer_role") == Some(JStr(t.payer)) && SRf(x, "funded_from") == Some(JStr(t.funded)) && SRf(x, "conditioned_on") == Some(JStr(t.cond)) && SN(SRf(x, "value_minor")) == t.value && t.ruleRef == U("issuer_yield_prohibition")
  ensures RewardCheck(x).EGood? ==> var t := TraceOf(x, i); (t.payerIssuer <==> t.payer == U("issuer") || t.payer == U("permitted_issuer") || t.payer == U("foreign_issuer")) && (t.fundedIssuer <==> t.funded == U("reserve_income"))
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Distinct();
  var r := OrE(Some(x)); assert SE(x) == r;
  FEq(r, U("payer_role")); FEq(r, U("funded_from")); FEq(r, U("value_minor")); FEq(r, U("conditioned_on"));
  var p := Field(r, U("payer_role")); var f := Field(r, U("funded_from")); var c := Field(r, U("conditioned_on"));
  var PW := [U("issuer"), U("permitted_issuer"), U("foreign_issuer"), U("platform"), U("distributor"), U("custodian")];
  var FW := [U("reserve_income"), U("distributor_margin"), U("other")];
  var CW := [U("holding"), U("activity"), U("none")];
  assert (p.Some? && p.v.JStr? && p.v.s in PAYERS) <==> SIn(p, PW) by { if p.Some? && p.v.JStr? && p.v.s in PAYERS { assert p.v.s in set w | w in PW; } }
  assert (f.Some? && f.v.JStr? && f.v.s in FUNDS) <==> SIn(f, FW) by { if f.Some? && f.v.JStr? && f.v.s in FUNDS { assert f.v.s in set w | w in FW; } }
  assert (c.Some? && c.v.JStr? && c.v.s in CONDS) <==> SIn(c, CW) by { if c.Some? && c.v.JStr? && c.v.s in CONDS { assert c.v.s in set w | w in CW; } }
}

// ---- proofs: the loops ----
lemma FirstE(a: seq<J>, m: nat) requires m <= |a|
  ensures (forall j :: m <= j < FirstBadE(a, m) ==> EntryCheck(a[j]).EGood?) && (FirstBadE(a, m) < |a| ==> EntryCheck(a[FirstBadE(a, m)]).EBad?) decreases |a| - m {
  if m < |a| && EntryCheck(a[m]).EGood? { FirstE(a, m + 1); }
}
lemma FirstR(a: seq<J>, m: nat) requires m <= |a|
  ensures (forall j :: m <= j < FirstBadR(a, m) ==> RewardCheck(a[j]).EGood?) && (FirstBadR(a, m) < |a| ==> RewardCheck(a[FirstBadR(a, m)]).EBad?) decreases |a| - m {
  if m < |a| && RewardCheck(a[m]).EGood? { FirstR(a, m + 1); }
}
lemma SumL(s: seq<Share>, a: seq<J>, inc: int) requires |s| == |a| && forall i :: 0 <= i < |s| ==> s[i].amount == SAmt(a[i], inc)
  ensures SSumS(s) == SSumIn(a, inc) decreases |a| { if a != [] { SumL(s[1..], a[1..], inc); } }
lemma SumBack(s: seq<Share>) ensures SumAmt(s) == SSumS(s) && SumBp(s) == SBpS(s) decreases |s| {
  if s != [] { SumBack(s[..|s| - 1]); SumApp(s[..|s| - 1], s[|s| - 1]); assert s[..|s| - 1] + [s[|s| - 1]] == s; }
}
lemma SumApp(s: seq<Share>, x: Share) ensures SSumS(s + [x]) == SSumS(s) + x.amount && SBpS(s + [x]) == SBpS(s) + x.bp decreases |s| {
  if s != [] { SumApp(s[1..], x); assert (s + [x])[1..] == s[1..] + [x]; }
}
lemma SumNonneg(s: seq<Share>) requires forall i :: 0 <= i < |s| ==> s[i].amount >= 0 ensures SSumS(s) >= 0 decreases |s| { if s != [] { SumNonneg(s[1..]); } }

// ---- proofs: the stages of compute() ----
lemma Read(pp: Opt)
  ensures SV(pp) == OrE(pp) && SF(SV(pp), U("profile")) == Field(OrE(pp), U("profile")) && SF(SV(pp), U("period")) == Field(OrE(pp), U("period"))
  ensures SDays(pp) == Field(OrE(Field(OrE(pp), U("period"))), U("days")) && SDec(pp) == Field(OrE(Field(OrE(pp), U("period"))), U("reserve_income_minor"))
  ensures SAvg(pp) == Field(OrE(Field(OrE(pp), U("period"))), U("avg_reserve_value_minor")) && SBp(pp) == Field(OrE(Field(OrE(pp), U("period"))), U("reserve_yield_bp"))
  ensures SSplitV(pp) == Field(OrE(pp), U("split")) && SRw(pp) == Field(OrE(pp), U("holder_rewards"))
  ensures !SNoUnsafe(SV(pp)) ==> Walk(SV(pp), U("pp"), 1, 0).0.ARef?
{
  var P := OrE(pp);
  FEq(P, U("profile")); FEq(P, U("period")); FEq(P, U("split")); FEq(P, U("holder_rewards"));
  var per := OrE(Field(P, U("period")));
  FEq(per, U("days")); FEq(per, U("reserve_income_minor")); FEq(per, U("avg_reserve_value_minor")); FEq(per, U("reserve_yield_bp"));
  if !SNoUnsafe(SV(pp)) { UnsafeWalk(SV(pp), U("pp"), 1, 0); }
}
// Up to the split loop.
lemma Early(pp: Opt) ensures var o := Compute(pp);
  (!SNoUnsafe(SV(pp)) ==> o.Refused? && o.because == HASHR) && (o.Refused? && o.because == HASHR <==> !SPre1(pp)) && (o.Refused? && o.because == HASHR ==> o.detail == (if Walk(SV(pp), U("pp"), 1, 0).0.ARef? then STxt(Take(Walk(SV(pp), U("pp"), 1, 0).0.t, 120)) else NoText)) &&
  (o.Refused? && o.because == PROF <==> SPre1(pp) && !SPre2(pp)) && (o.Refused? && o.because == PROF ==> o.detail == STxt(Take(Show(SF(SV(pp), U("profile"))), 60))) &&
  (o.Refused? && o.because == DAYS <==> SPre2(pp) && !SIntIn(SDays(pp), 1, 366)) && (o.Refused? && o.because == DAYS ==> o.detail == STxt(Show(SDays(pp)))) &&
  (o.Refused? && o.because == DECL <==> SPre3(pp) && SDecl(pp) && !SIntIn(SDec(pp), 0, MSI)) && (o.Refused? && o.because == AVG <==> SPre3(pp) && !SDecl(pp) && !SIntIn(SAvg(pp), 0, MSI)) &&
  (o.Refused? && o.because == YBP <==> SPre3(pp) && !SDecl(pp) && SIntIn(SAvg(pp), 0, MSI) && !SIntIn(SBp(pp), 0, 100000)) && (o.Refused? && o.because == INCX <==> SPre4(pp) && SInc(pp) > MSI) &&
  (o.Refused? && o.because == SPLIT <==> SPre5(pp) && !(SSplitV(pp).Some? && SSplitV(pp).v.JArr? && 1 <= |SSplit(pp)| <= 16)) &&
  (o.Refused? ==> o.profile == (if SF(SV(pp), U("profile")).Some? && SF(SV(pp), U("profile")).v.JStr? then AText(SF(SV(pp), U("profile")).v.s) else NoText) && o.rverdict == U("refused") && o.rmanual) &&
  (SPre5(pp) ==> 0 <= SInc(pp)) &&
  (!SPre6(pp) ==> o.Refused? && o.because in {HASHR, PROF, DAYS, DECL, AVG, YBP, INCX, SPLIT}) &&
  (SPre6(pp) ==> o.Refused? ==> o.because !in {HASHR, PROF, DAYS, DECL, AVG, YBP, INCX, SPLIT})
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct();
  var P := OrE(pp);
  var hr := Walk(P, U("pp"), 1, 0).0;
  if SPre6(pp) { Late(pp); }
}
// From the split loop to the end, under the early stages.
lemma Late(pp: Opt) requires SPre6(pp) ensures var o := Compute(pp); o.Refused? ==> o.because in {ROLE, ONE, SBP, FIX, ALLX, RPRES, RARR, PAYER, FUND, VAL, COND} {
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct();
  var P := OrE(pp); var sa := Field(P, U("split")).v.a;
  var k := FirstBadE(sa, 0);
  if k < |sa| { EntryL(sa[k], SInc(pp)); }
  else {
    var rw := Field(P, U("holder_rewards"));
    if !Nullish(rw) && rw.v.JArr? && |rw.v.a| <= 64 { var q := FirstBadR(rw.v.a, 0); if q < |rw.v.a| { RewardL(rw.v.a[q], q); } }
  }
}
lemma Mid(pp: Opt) requires SPre6(pp) ensures var o := Compute(pp); var a := SSplit(pp);
  (o.Refused? && o.because == ROLE <==> exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SEntOk(a[j])) && !SRoleOk(a[i])) &&
  (o.Refused? && o.because == ONE <==> exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SEntOk(a[j])) && SRoleOk(a[i]) && !SOneOk(a[i])) &&
  (o.Refused? && o.because == SBP <==> exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SEntOk(a[j])) && SRoleOk(a[i]) && SOneOk(a[i]) && SIsBp(a[i]) && !SValOk(a[i])) &&
  (o.Refused? && o.because == FIX <==> exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SEntOk(a[j])) && SRoleOk(a[i]) && SOneOk(a[i]) && !SIsBp(a[i]) && !SValOk(a[i])) &&
  (!SPre7(pp) ==> o.Refused? && o.because in {ROLE, ONE, SBP, FIX}) &&
  (SPre7(pp) ==> o.Refused? ==> o.because !in {ROLE, ONE, SBP, FIX})
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct();
  var P := OrE(pp); var sa := Field(P, U("split")).v.a; var inc := SInc(pp);
  assert sa == SSplit(pp);
  forall x | x in sa { EntryL(x, inc); }
  var k := FirstBadE(sa, 0);
  if k < |sa| { EntryL(sa[k], inc); }
  else if SPre7(pp) { Mid2(pp); }
}
lemma Mid2(pp: Opt) requires SPre7(pp) ensures var o := Compute(pp);
  (o.Refused? && o.because == ALLX <==> SSumIn(SSplit(pp), SInc(pp)) > MSI) &&
  (o.Refused? ==> o.because !in {ROLE, ONE, SBP, FIX}) &&
  (!SPre8(pp) ==> o.Refused? && o.because == ALLX) &&
  (SPre8(pp) ==> o.Refused? ==> o.because != ALLX)
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct();
  var P := OrE(pp); var sa := Field(P, U("split")).v.a; var inc := SInc(pp);
  assert sa == SSplit(pp);
  forall i | 0 <= i < |sa| ensures EntryCheck(sa[i]).EGood? && ShareOf(sa[i], inc).amount == SAmt(sa[i], inc) { EntryL(sa[i], inc); }
  var shares := seq(|sa|, i requires 0 <= i < |sa| => ShareOf(sa[i], inc));
  SumL(shares, sa, inc); SumBack(shares);
  if SPre8(pp) { Late2(pp); }
}
lemma Late2(pp: Opt) requires SPre8(pp) ensures var o := Compute(pp); o.Refused? ==> o.because in {RPRES, RARR, PAYER, FUND, VAL, COND} {
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct();
  var P := OrE(pp); var sa := Field(P, U("split")).v.a; var inc := SInc(pp);
  FirstE(sa, 0);
  forall i | 0 <= i < |sa| ensures EntryCheck(sa[i]).EGood? ==> ShareOf(sa[i], inc).amount == SAmt(sa[i], inc) { EntryL(sa[i], inc); }
  forall x | x in sa { EntryL(x, inc); }
  var shares := seq(|sa|, i requires 0 <= i < |sa| => ShareOf(sa[i], inc));
  SumL(shares, sa, inc); SumBack(shares);
  var rw := Field(P, U("holder_rewards"));
  if !Nullish(rw) && rw.v.JArr? && |rw.v.a| <= 64 { var q := FirstBadR(rw.v.a, 0); if q < |rw.v.a| { RewardL(rw.v.a[q], q); } }
}
lemma Rew(pp: Opt) requires SPre8(pp) ensures var o := Compute(pp); var a := SRews(pp);
  (o.Refused? && o.because == RPRES <==> !SHas(SRw(pp))) && (o.Refused? && o.because == RARR <==> SPre9(pp) && !(SRw(pp).Some? && SRw(pp).v.JArr? && |SRews(pp)| <= 64)) &&
  (o.Refused? && o.because == PAYER <==> SPre10(pp) && exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SRewOk(a[j])) && !SPayOk(a[i])) &&
  (o.Refused? && o.because == FUND <==> SPre10(pp) && exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SRewOk(a[j])) && SPayOk(a[i]) && !SFundOk(a[i])) &&
  (o.Refused? && o.because == VAL <==> SPre10(pp) && exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SRewOk(a[j])) && SPayOk(a[i]) && SFundOk(a[i]) && !SVOk(a[i])) &&
  (o.Refused? && o.because == COND <==> SPre10(pp) && exists i :: 0 <= i < |a| && (forall j :: 0 <= j < i ==> SRewOk(a[j])) && SPayOk(a[i]) && SFundOk(a[i]) && SVOk(a[i]) && !SCondOk(a[i])) &&
  (o.Ok? <==> SPre10(pp) && forall i :: 0 <= i < |a| ==> SRewOk(a[i]))
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct();
  var P := OrE(pp); var sa := Field(P, U("split")).v.a; var inc := SInc(pp);
  FirstE(sa, 0);
  forall i | 0 <= i < |sa| ensures EntryCheck(sa[i]).EGood? ==> ShareOf(sa[i], inc).amount == SAmt(sa[i], inc) { EntryL(sa[i], inc); }
  forall x | x in sa { EntryL(x, inc); }
  var shares := seq(|sa|, i requires 0 <= i < |sa| => ShareOf(sa[i], inc));
  SumL(shares, sa, inc); SumBack(shares);
  var rw := Field(P, U("holder_rewards"));
  if !Nullish(rw) && rw.v.JArr? && |rw.v.a| <= 64 {
    var ra := rw.v.a; assert ra == SRews(pp);
    FirstR(ra, 0);
    forall x | x in ra { RewardL(x, 0); }
    var q := FirstBadR(ra, 0);
    if q < |ra| { RewardL(ra[q], q); }
  }
}
lemma OkL(pp: Opt) requires Compute(pp).Ok? ensures var o := Compute(pp);
  o.profileT == U("genius_enacted") && !o.proposed && o.factsOnly && o.noOpinion && o.days == SN(SDays(pp)) && 1 <= o.days <= 366 &&
  o.basis == (if SDecl(pp) then U("declared_reserve_income_minor") else U("recomputed_from_yield_bp")) &&
  o.avg == (if SDecl(pp) then NoInt else AInt(SN(SAvg(pp)))) && o.bp == (if SDecl(pp) then NoInt else AInt(SN(SBp(pp)))) && o.declIncome == (if SDecl(pp) then AInt(SN(SDec(pp))) else NoInt) &&
  o.income == (if SDecl(pp) then SN(SDec(pp)) else SN(SAvg(pp)) * SN(SBp(pp)) / 10000 * o.days / 365) && 0 <= o.income <= MSI && 0 <= o.allocSum <= MSI &&
  |o.shares| == |SSplit(pp)| && 1 <= |o.shares| <= 16 &&
  (forall i :: 0 <= i < |o.shares| ==> SF(SE(SSplit(pp)[i]), U("party_role")) == Some(JStr(o.shares[i].role)) && o.shares[i].isBp == SIsBp(SSplit(pp)[i])) &&
  (forall i :: 0 <= i < |o.shares| ==> o.shares[i].bp == (if o.shares[i].isBp then SN(SF(SE(SSplit(pp)[i]), U("share_bp"))) else 0) && o.shares[i].amount == (if o.shares[i].isBp then o.income * o.shares[i].bp / 10000 else SN(SF(SE(SSplit(pp)[i]), U("fixed_minor"))))) &&
  (forall i :: 0 <= i < |o.shares| && o.shares[i].isBp ==> 0 <= o.shares[i].bp <= 10000 && 0 <= o.shares[i].amount <= o.income) &&
  o.allocSum == SSumS(o.shares) && (o.conserving <==> o.allocSum == o.income && ((forall i :: 0 <= i < |o.shares| ==> !o.shares[i].isBp) || SBpS(o.shares) == 10000)) &&
  |o.trace| == |SRews(pp)| <= 64 &&
  (forall i :: 0 <= i < |o.trace| ==> o.trace[i].index == i && SRf(SRews(pp)[i], "payer_role") == Some(JStr(o.trace[i].payer)) && SRf(SRews(pp)[i], "funded_from") == Some(JStr(o.trace[i].funded)) && SRf(SRews(pp)[i], "conditioned_on") == Some(JStr(o.trace[i].cond)) && SVOk(SRews(pp)[i]) && SN(SRf(SRews(pp)[i], "value_minor")) == o.trace[i].value && o.trace[i].ruleRef == U("issuer_yield_prohibition")) &&
  (forall i :: 0 <= i < |o.trace| ==> (o.trace[i].payerIssuer <==> o.trace[i].payer == U("issuer") || o.trace[i].payer == U("permitted_issuer") || o.trace[i].payer == U("foreign_issuer")) && (o.trace[i].fundedIssuer <==> o.trace[i].funded == U("reserve_income"))) &&
  o.flags == (if exists i :: 0 <= i < |o.trace| && o.trace[i].payerIssuer then [U("ISSUER_PAID_HOLDER_YIELD")] else []) + (if exists i :: 0 <= i < |o.trace| && o.trace[i].fundedIssuer && !o.trace[i].payerIssuer then [U("REWARD_FUNDED_FROM_ISSUER_SHARE")] else []) + (if o.conserving then [] else [U("SPLIT_NOT_CONSERVING")]) &&
  o.verdict == (if exists i :: 0 <= i < |o.trace| && o.trace[i].payerIssuer then U("ISSUER_YIELD_PRESENT") else if exists i :: 0 <= i < |o.trace| && o.trace[i].fundedIssuer then U("REVIEW") else U("NO_ISSUER_YIELD")) &&
  (o.manual <==> |o.flags| > 0)
{
  reveal SPre1(), SPre2(), SPre3(), SPre4(), SPre5(), SPre6(), SPre7(), SPre8(), SPre9(), SPre10(), SRoleOk(), SOneOk(), SIsBp(), SValOk(), SEntOk(), SPayOk(), SFundOk(), SVOk(), SCondOk(), SRewOk();
  Read(pp); Distinct(); Early(pp);
  var o := Compute(pp);
  var P := OrE(pp); var sa := Field(P, U("split")).v.a; var inc := SInc(pp);
  assert sa == SSplit(pp) && o.income == inc;
  FirstE(sa, 0);
  forall i | 0 <= i < |sa| ensures EntryCheck(sa[i]).EGood? { }
  forall i | 0 <= i < |sa| ensures var s := ShareOf(sa[i], inc); SF(SE(sa[i]), U("party_role")) == Some(JStr(s.role)) && s.isBp == SIsBp(sa[i]) && s.bp == (if s.isBp then SN(SF(SE(sa[i]), U("share_bp"))) else 0) && s.amount == SAmt(sa[i], inc) && (SIsBp(sa[i]) ==> 0 <= s.bp <= 10000) { EntryL(sa[i], inc); }
  var shares := seq(|sa|, i requires 0 <= i < |sa| => ShareOf(sa[i], inc));
  assert o.shares == shares;
  forall i | 0 <= i < |shares| ensures shares[i].isBp ==> 0 <= shares[i].amount <= inc { if shares[i].isBp { assert 0 <= inc * shares[i].bp / 10000 <= inc by { MulDiv(inc, shares[i].bp); } } }
  forall i | 0 <= i < |shares| ensures shares[i].amount >= 0 { if shares[i].isBp { MulDiv(inc, shares[i].bp); } }
  SumBack(shares); SumNonneg(shares);
  assert o.allocSum == SumAmt(shares);
  assert o.conserving == (SumAmt(shares) == inc && (!HasBp(shares) || SumBp(shares) == 10000));
  var ra := Field(P, U("holder_rewards")).v.a; assert ra == SRews(pp);
  FirstR(ra, 0);
  forall i | 0 <= i < |ra| ensures RewardCheck(ra[i]).EGood? { }
  forall i | 0 <= i < |ra| ensures var t := TraceOf(ra[i], i); t.index == i && SRf(ra[i], "payer_role") == Some(JStr(t.payer)) && SRf(ra[i], "funded_from") == Some(JStr(t.funded)) && SRf(ra[i], "conditioned_on") == Some(JStr(t.cond)) && SN(SRf(ra[i], "value_minor")) == t.value && t.ruleRef == U("issuer_yield_prohibition") && SVOk(ra[i]) && ((t.payerIssuer <==> t.payer == U("issuer") || t.payer == U("permitted_issuer") || t.payer == U("foreign_issuer")) && (t.fundedIssuer <==> t.funded == U("reserve_income"))) { RewardL(ra[i], i); }
}
lemma MulDiv(inc: int, b: int) requires 0 <= inc && 0 <= b <= 10000 ensures 0 <= inc * b / 10000 <= inc {
  assert inc * b <= inc * 10000;
}

// ---- the twin ----
method TwinCompute(pp: Opt) returns (o: Out)
  ensures !SNoUnsafe(SV(pp)) ==> o.Refused? && o.because == HASHR
  ensures o.Refused? && o.because == HASHR <==> !SPre1(pp)
  ensures o.Refused? && o.because == HASHR ==> o.detail == (if Walk(SV(pp), U("pp"), 1, 0).0.ARef? then STxt(Take(Walk(SV(pp), U("pp"), 1, 0).0.t, 120)) else NoText)
  ensures o.Refused? && o.because == PROF <==> SPre1(pp) && !SPre2(pp)
  ensures o.Refused? && o.because == PROF ==> o.detail == STxt(Take(Show(SF(SV(pp), U("profile"))), 60))
  ensures o.Refused? && o.because == DAYS <==> SPre2(pp) && !SIntIn(SDays(pp), 1, 366)
  ensures o.Refused? && o.because == DAYS ==> o.detail == STxt(Show(SDays(pp)))
  ensures o.Refused? && o.because == DECL <==> SPre3(pp) && SDecl(pp) && !SIntIn(SDec(pp), 0, MSI)
  ensures o.Refused? && o.because == AVG <==> SPre3(pp) && !SDecl(pp) && !SIntIn(SAvg(pp), 0, MSI)
  ensures o.Refused? && o.because == YBP <==> SPre3(pp) && !SDecl(pp) && SIntIn(SAvg(pp), 0, MSI) && !SIntIn(SBp(pp), 0, 100000)
  ensures o.Refused? && o.because == INCX <==> SPre4(pp) && SInc(pp) > MSI
  ensures o.Refused? && o.because == SPLIT <==> SPre5(pp) && !(SSplitV(pp).Some? && SSplitV(pp).v.JArr? && 1 <= |SSplit(pp)| <= 16)
  ensures o.Refused? && o.because == ROLE <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && !SRoleOk(SSplit(pp)[i])
  ensures o.Refused? && o.because == ONE <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && SRoleOk(SSplit(pp)[i]) && !SOneOk(SSplit(pp)[i])
  ensures o.Refused? && o.because == SBP <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && SRoleOk(SSplit(pp)[i]) && SOneOk(SSplit(pp)[i]) && SIsBp(SSplit(pp)[i]) && !SValOk(SSplit(pp)[i])
  ensures o.Refused? && o.because == FIX <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && SRoleOk(SSplit(pp)[i]) && SOneOk(SSplit(pp)[i]) && !SIsBp(SSplit(pp)[i]) && !SValOk(SSplit(pp)[i])
  ensures o.Refused? && o.because == ALLX <==> SPre7(pp) && SSumIn(SSplit(pp), SInc(pp)) > MSI
  ensures o.Refused? && o.because == RPRES <==> SPre8(pp) && !SHas(SRw(pp))
  ensures o.Refused? && o.because == RARR <==> SPre9(pp) && !(SRw(pp).Some? && SRw(pp).v.JArr? && |SRews(pp)| <= 64)
  ensures o.Refused? && o.because == PAYER <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && !SPayOk(SRews(pp)[i])
  ensures o.Refused? && o.because == FUND <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && SPayOk(SRews(pp)[i]) && !SFundOk(SRews(pp)[i])
  ensures o.Refused? && o.because == VAL <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && SPayOk(SRews(pp)[i]) && SFundOk(SRews(pp)[i]) && !SVOk(SRews(pp)[i])
  ensures o.Refused? && o.because == COND <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && SPayOk(SRews(pp)[i]) && SFundOk(SRews(pp)[i]) && SVOk(SRews(pp)[i]) && !SCondOk(SRews(pp)[i])
  ensures o.Ok? <==> SPre10(pp) && forall i :: 0 <= i < |SRews(pp)| ==> SRewOk(SRews(pp)[i])
  ensures o.Refused? ==> o.profile == (if SF(SV(pp), U("profile")).Some? && SF(SV(pp), U("profile")).v.JStr? then AText(SF(SV(pp), U("profile")).v.s) else NoText) && o.rverdict == U("refused") && o.rmanual
  ensures o.Ok? ==> o.profileT == U("genius_enacted") && !o.proposed && o.factsOnly && o.noOpinion
  ensures o.Ok? ==> o.days == SN(SDays(pp)) && 1 <= o.days <= 366
  ensures o.Ok? ==> o.basis == (if SDecl(pp) then U("declared_reserve_income_minor") else U("recomputed_from_yield_bp"))
  ensures o.Ok? ==> o.avg == (if SDecl(pp) then NoInt else AInt(SN(SAvg(pp)))) && o.bp == (if SDecl(pp) then NoInt else AInt(SN(SBp(pp)))) && o.declIncome == (if SDecl(pp) then AInt(SN(SDec(pp))) else NoInt)
  ensures o.Ok? ==> o.income == (if SDecl(pp) then SN(SDec(pp)) else SN(SAvg(pp)) * SN(SBp(pp)) / 10000 * o.days / 365)
  ensures o.Ok? ==> 0 <= o.income <= MSI && 0 <= o.allocSum <= MSI
  ensures o.Ok? ==> |o.shares| == |SSplit(pp)| && 1 <= |o.shares| <= 16
  ensures o.Ok? ==> forall i :: 0 <= i < |o.shares| ==> SF(SE(SSplit(pp)[i]), U("party_role")) == Some(JStr(o.shares[i].role)) && o.shares[i].isBp == SIsBp(SSplit(pp)[i])
  ensures o.Ok? ==> forall i :: 0 <= i < |o.shares| ==> o.shares[i].bp == (if o.shares[i].isBp then SN(SF(SE(SSplit(pp)[i]), U("share_bp"))) else 0) && o.shares[i].amount == (if o.shares[i].isBp then o.income * o.shares[i].bp / 10000 else SN(SF(SE(SSplit(pp)[i]), U("fixed_minor"))))
  ensures o.Ok? ==> forall i :: 0 <= i < |o.shares| && o.shares[i].isBp ==> 0 <= o.shares[i].bp <= 10000 && 0 <= o.shares[i].amount <= o.income
  ensures o.Ok? ==> o.allocSum == SSumS(o.shares)
  ensures o.Ok? ==> (o.conserving <==> o.allocSum == o.income && ((forall i :: 0 <= i < |o.shares| ==> !o.shares[i].isBp) || SBpS(o.shares) == 10000))
  ensures o.Ok? ==> |o.trace| == |SRews(pp)| <= 64
  ensures o.Ok? ==> forall i :: 0 <= i < |o.trace| ==> o.trace[i].index == i && SRf(SRews(pp)[i], "payer_role") == Some(JStr(o.trace[i].payer)) && SRf(SRews(pp)[i], "funded_from") == Some(JStr(o.trace[i].funded)) && SRf(SRews(pp)[i], "conditioned_on") == Some(JStr(o.trace[i].cond)) && SVOk(SRews(pp)[i]) && SN(SRf(SRews(pp)[i], "value_minor")) == o.trace[i].value && o.trace[i].ruleRef == U("issuer_yield_prohibition")
  ensures o.Ok? ==> forall i :: 0 <= i < |o.trace| ==> (o.trace[i].payerIssuer <==> o.trace[i].payer == U("issuer") || o.trace[i].payer == U("permitted_issuer") || o.trace[i].payer == U("foreign_issuer")) && (o.trace[i].fundedIssuer <==> o.trace[i].funded == U("reserve_income"))
  ensures o.Ok? ==> o.flags == (if exists i :: 0 <= i < |o.trace| && o.trace[i].payerIssuer then [U("ISSUER_PAID_HOLDER_YIELD")] else []) + (if exists i :: 0 <= i < |o.trace| && o.trace[i].fundedIssuer && !o.trace[i].payerIssuer then [U("REWARD_FUNDED_FROM_ISSUER_SHARE")] else []) + (if o.conserving then [] else [U("SPLIT_NOT_CONSERVING")])
  ensures o.Ok? ==> o.verdict == (if exists i :: 0 <= i < |o.trace| && o.trace[i].payerIssuer then U("ISSUER_YIELD_PRESENT") else if exists i :: 0 <= i < |o.trace| && o.trace[i].fundedIssuer then U("REVIEW") else U("NO_ISSUER_YIELD"))
  ensures o.Ok? ==> (o.manual <==> |o.flags| > 0)
{
  o := Compute(pp);
  Distinct(); Chain(pp);
  Early(pp);
  if SPre6(pp) { Mid(pp); }
  if SPre7(pp) { Mid2(pp); }
  if SPre8(pp) { Rew(pp); }
  if o.Ok? { OkL(pp); }
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert !SNoUnsafe(SV(pp)) ==> o.Refused? && o.because == HASHR;
  assert o.Refused? && o.because == HASHR <==> !SPre1(pp);
  assert o.Refused? && o.because == HASHR ==> o.detail == (if Walk(SV(pp), U("pp"), 1, 0).0.ARef? then STxt(Take(Walk(SV(pp), U("pp"), 1, 0).0.t, 120)) else NoText);
  assert o.Refused? && o.because == PROF <==> SPre1(pp) && !SPre2(pp);
  assert o.Refused? && o.because == PROF ==> o.detail == STxt(Take(Show(SF(SV(pp), U("profile"))), 60));
  assert o.Refused? && o.because == DAYS <==> SPre2(pp) && !SIntIn(SDays(pp), 1, 366);
  assert o.Refused? && o.because == DAYS ==> o.detail == STxt(Show(SDays(pp)));
  assert o.Refused? && o.because == DECL <==> SPre3(pp) && SDecl(pp) && !SIntIn(SDec(pp), 0, MSI);
  assert o.Refused? && o.because == AVG <==> SPre3(pp) && !SDecl(pp) && !SIntIn(SAvg(pp), 0, MSI);
  assert o.Refused? && o.because == YBP <==> SPre3(pp) && !SDecl(pp) && SIntIn(SAvg(pp), 0, MSI) && !SIntIn(SBp(pp), 0, 100000);
  assert o.Refused? && o.because == INCX <==> SPre4(pp) && SInc(pp) > MSI;
  assert o.Refused? && o.because == SPLIT <==> SPre5(pp) && !(SSplitV(pp).Some? && SSplitV(pp).v.JArr? && 1 <= |SSplit(pp)| <= 16);
  assert o.Refused? && o.because == ROLE <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && !SRoleOk(SSplit(pp)[i]);
  assert o.Refused? && o.because == ONE <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && SRoleOk(SSplit(pp)[i]) && !SOneOk(SSplit(pp)[i]);
  assert o.Refused? && o.because == SBP <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && SRoleOk(SSplit(pp)[i]) && SOneOk(SSplit(pp)[i]) && SIsBp(SSplit(pp)[i]) && !SValOk(SSplit(pp)[i]);
  assert o.Refused? && o.because == FIX <==> SPre6(pp) && exists i :: 0 <= i < |SSplit(pp)| && (forall j :: 0 <= j < i ==> SEntOk(SSplit(pp)[j])) && SRoleOk(SSplit(pp)[i]) && SOneOk(SSplit(pp)[i]) && !SIsBp(SSplit(pp)[i]) && !SValOk(SSplit(pp)[i]);
  assert o.Refused? && o.because == ALLX <==> SPre7(pp) && SSumIn(SSplit(pp), SInc(pp)) > MSI;
  assert o.Refused? && o.because == RPRES <==> SPre8(pp) && !SHas(SRw(pp));
  assert o.Refused? && o.because == RARR <==> SPre9(pp) && !(SRw(pp).Some? && SRw(pp).v.JArr? && |SRews(pp)| <= 64);
  assert o.Refused? && o.because == PAYER <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && !SPayOk(SRews(pp)[i]);
  assert o.Refused? && o.because == FUND <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && SPayOk(SRews(pp)[i]) && !SFundOk(SRews(pp)[i]);
  assert o.Refused? && o.because == VAL <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && SPayOk(SRews(pp)[i]) && SFundOk(SRews(pp)[i]) && !SVOk(SRews(pp)[i]);
  assert o.Refused? && o.because == COND <==> SPre10(pp) && exists i :: 0 <= i < |SRews(pp)| && (forall j :: 0 <= j < i ==> SRewOk(SRews(pp)[j])) && SPayOk(SRews(pp)[i]) && SFundOk(SRews(pp)[i]) && SVOk(SRews(pp)[i]) && !SCondOk(SRews(pp)[i]);
  assert o.Ok? <==> SPre10(pp) && forall i :: 0 <= i < |SRews(pp)| ==> SRewOk(SRews(pp)[i]);
  assert o.Refused? ==> o.profile == (if SF(SV(pp), U("profile")).Some? && SF(SV(pp), U("profile")).v.JStr? then AText(SF(SV(pp), U("profile")).v.s) else NoText) && o.rverdict == U("refused") && o.rmanual;
  assert o.Ok? ==> o.profileT == U("genius_enacted") && !o.proposed && o.factsOnly && o.noOpinion;
  assert o.Ok? ==> o.days == SN(SDays(pp)) && 1 <= o.days <= 366;
  assert o.Ok? ==> o.basis == (if SDecl(pp) then U("declared_reserve_income_minor") else U("recomputed_from_yield_bp"));
  assert o.Ok? ==> o.avg == (if SDecl(pp) then NoInt else AInt(SN(SAvg(pp)))) && o.bp == (if SDecl(pp) then NoInt else AInt(SN(SBp(pp)))) && o.declIncome == (if SDecl(pp) then AInt(SN(SDec(pp))) else NoInt);
  assert o.Ok? ==> o.income == (if SDecl(pp) then SN(SDec(pp)) else SN(SAvg(pp)) * SN(SBp(pp)) / 10000 * o.days / 365);
  assert o.Ok? ==> 0 <= o.income <= MSI && 0 <= o.allocSum <= MSI;
  assert o.Ok? ==> |o.shares| == |SSplit(pp)| && 1 <= |o.shares| <= 16;
  assert o.Ok? ==> forall i :: 0 <= i < |o.shares| ==> SF(SE(SSplit(pp)[i]), U("party_role")) == Some(JStr(o.shares[i].role)) && o.shares[i].isBp == SIsBp(SSplit(pp)[i]);
  assert o.Ok? ==> forall i :: 0 <= i < |o.shares| ==> o.shares[i].bp == (if o.shares[i].isBp then SN(SF(SE(SSplit(pp)[i]), U("share_bp"))) else 0) && o.shares[i].amount == (if o.shares[i].isBp then o.income * o.shares[i].bp / 10000 else SN(SF(SE(SSplit(pp)[i]), U("fixed_minor"))));
  assert o.Ok? ==> forall i :: 0 <= i < |o.shares| && o.shares[i].isBp ==> 0 <= o.shares[i].bp <= 10000 && 0 <= o.shares[i].amount <= o.income;
  assert o.Ok? ==> o.allocSum == SSumS(o.shares);
  assert o.Ok? ==> (o.conserving <==> o.allocSum == o.income && ((forall i :: 0 <= i < |o.shares| ==> !o.shares[i].isBp) || SBpS(o.shares) == 10000));
  assert o.Ok? ==> |o.trace| == |SRews(pp)| <= 64;
  assert o.Ok? ==> forall i :: 0 <= i < |o.trace| ==> o.trace[i].index == i && SRf(SRews(pp)[i], "payer_role") == Some(JStr(o.trace[i].payer)) && SRf(SRews(pp)[i], "funded_from") == Some(JStr(o.trace[i].funded)) && SRf(SRews(pp)[i], "conditioned_on") == Some(JStr(o.trace[i].cond)) && SVOk(SRews(pp)[i]) && SN(SRf(SRews(pp)[i], "value_minor")) == o.trace[i].value && o.trace[i].ruleRef == U("issuer_yield_prohibition");
  assert o.Ok? ==> forall i :: 0 <= i < |o.trace| ==> (o.trace[i].payerIssuer <==> o.trace[i].payer == U("issuer") || o.trace[i].payer == U("permitted_issuer") || o.trace[i].payer == U("foreign_issuer")) && (o.trace[i].fundedIssuer <==> o.trace[i].funded == U("reserve_income"));
  assert o.Ok? ==> o.flags == (if exists i :: 0 <= i < |o.trace| && o.trace[i].payerIssuer then [U("ISSUER_PAID_HOLDER_YIELD")] else []) + (if exists i :: 0 <= i < |o.trace| && o.trace[i].fundedIssuer && !o.trace[i].payerIssuer then [U("REWARD_FUNDED_FROM_ISSUER_SHARE")] else []) + (if o.conserving then [] else [U("SPLIT_NOT_CONSERVING")]);
  assert o.Ok? ==> o.verdict == (if exists i :: 0 <= i < |o.trace| && o.trace[i].payerIssuer then U("ISSUER_YIELD_PRESENT") else if exists i :: 0 <= i < |o.trace| && o.trace[i].fundedIssuer then U("REVIEW") else U("NO_ISSUER_YIELD"));
  assert o.Ok? ==> (o.manual <==> |o.flags| > 0);
}

// ---- witness lemmas ----
// 2^53 under a member is named by the hash walk with its path; 2^53 - 1 is not.
lemma WitnessUnsafe()
  ensures Walk(JObj([(U("x"), JNum(9007199254740992.0, U("9007199254740992")))]), U("pp"), 1, 0).0 == ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: pp.x: unsafe_integer"))
  ensures Walk(JObj([(U("x"), JNum(9007199254740991.0, U("9007199254740991")))]), U("pp"), 1, 0).0 == NoRef
{
  var a := JObj([(U("x"), JNum(9007199254740992.0, U("9007199254740992")))]);
  assert WalkObj(a, a.o, U("pp"), 2, (NoRef, 1)) == WalkObj(a, [], U("pp"), 2, Walk(JNum(9007199254740992.0, U("9007199254740992")), U("pp") + [46] + U("x"), 2, 1));
  var b := JObj([(U("x"), JNum(9007199254740991.0, U("9007199254740991")))]);
  assert WalkObj(b, b.o, U("pp"), 2, (NoRef, 1)) == WalkObj(b, [], U("pp"), 2, Walk(JNum(9007199254740991.0, U("9007199254740991")), U("pp") + [46] + U("x"), 2, 1));
}
// An average of 250,000,000 at 425 bp over 30 days: the yearly yield is floored (10,625,000), then the day accrual (873,287);
// a 3,333 bp share of that is floored to 291,066, and a two-letter role is refused with its text.
lemma WitnessFloors()
  ensures (250000000 * 425 / 10000) * 30 / 365 == 873287
  ensures ShareOf(JObj([(U("party_role"), JStr(U("issuer"))), (U("share_bp"), JNum(3333.0, U("3333")))]), 873287) == Share(U("issuer"), true, 3333, 291066)
  ensures EntryCheck(JObj([(U("party_role"), JStr(U("ab"))), (U("fixed_minor"), JNum(1.0, U("1")))])) == EBad(ROLE, U("ab"))
  ensures EntryCheck(JObj([(U("party_role"), JStr(U("abc"))), (U("fixed_minor"), JNum(1.0, U("1"))), (U("share_bp"), JNull)])).EGood?
{
  var e := JObj([(U("party_role"), JStr(U("issuer"))), (U("share_bp"), JNum(3333.0, U("3333")))]);
  assert Field(e, U("share_bp")) == Some(JNum(3333.0, U("3333"))) by { assert U("party_role") != U("share_bp"); }
  var f := JObj([(U("party_role"), JStr(U("ab"))), (U("fixed_minor"), JNum(1.0, U("1")))]);
  assert Field(f, U("party_role")) == Some(JStr(U("ab")));
  assert !RoleOk(Some(JStr(U("ab"))));
  var g := JObj([(U("party_role"), JStr(U("abc"))), (U("fixed_minor"), JNum(1.0, U("1"))), (U("share_bp"), JNull)]);
  assert U("party_role") != U("fixed_minor") && U("party_role") != U("share_bp") && U("fixed_minor") != U("share_bp");
  assert Field(g, U("party_role")) == Some(JStr(U("abc"))) && Field(g, U("fixed_minor")) == Some(JNum(1.0, U("1"))) && Field(g, U("share_bp")) == Some(JNull);
  assert RoleOk(Some(JStr(U("abc"))));
}
