// Model of art-507-determine-deposit-insurance-coverage compute().output_payload.
// Text is a sequence of UTF-16 code units; numbers are exact reals; money is exact integers.
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MBool = NoBool | ABool(b: bool)

datatype URec = URec(ref: seq<int>, orc: MText, field: seq<int>, reason: seq<int>, bal: MInt, exc: bool, alt: bool, pt: bool)
datatype Det = Det(ref: seq<int>, orc: seq<int>, grp: seq<int>, bal: int, pt: bool, units: int)
datatype Tri = TU(u: URec) | TD(d: Det)
datatype Group = Group(orc: seq<int>, key: seq<int>, count: int, refs: seq<seq<int>>, bal: int, units: int, allowance: int, insured: int, uninsured: int, full: bool, pt: bool)
datatype Code = Code(code: seq<int>, dep: int, holders: int, bal: int, insured: int, uninsured: int, fullc: int, uninsc: int, undetc: int)
datatype MF = MF(field: seq<int>, count: int)
datatype Summary = Summary(codes: int, holders: int, supplied: int, determined: int, fullc: int, uninsc: int, undetc: int, bal: int, insured: int, uninsured: int, currency: seq<int>, scale: MInt)
datatype Out = Out(asOf: MText, inst: seq<int>, smdia: MInt, declared: MBool, declCount: MInt, certTest: MBool, certDate: MText, certRole: seq<int>, certPresent: bool,
  summary: Summary, codes: seq<Code>, groups: seq<Group>, undet: seq<URec>, missing: seq<MF>, rationale: seq<seq<int>>)

const MAXS: int := 9007199254740991
const BOUNDARY: seq<int> := U("This computes insured and uninsured amounts from the account records supplied to it. It carries no claim that the Federal Deposit Insurance Corporation would accept the result, it does not serve as a filing, it does not produce the submission format section 370.10 prescribes, and it offers no deposit insurance advice. Whether coverage is correct for any particular depositor is decided under 12 CFR part 330 by the institution and its counsel, never here.")
const SMDIAISINPUT: seq<int> := U("The standard maximum deposit insurance amount is supplied by the caller and no statutory amount is held in this kernel. A maintained figure would go stale the moment it moved and would assert a statutory fact this surface is not entitled to assert. With no amount supplied nothing is estimated: every record is reported as undeterminable naming smdia.")
const NORULETABLE: seq<int> := U("Ownership right and capacity codes are opaque strings used for grouping and reporting only. Nothing in this computation branches on the text of a code, and no table of part 330 ownership categories or allowance rules is held here. How many separate insurance allowances a group is entitled to arrives as coverage_units, derived from the caller record, because that determination belongs to the institution and its counsel.")
const COVEREDSTATUSBASIS: seq<int> := U("Whether this institution has the two million or more deposit accounts that make it a covered institution under section 370.2 is a caller declaration. No account census is performed here and no covered status is asserted by this surface.")
const CERTIFICATIONBASIS: seq<int> := U("The section 370.10 certification confirms that the institution tested its information technology system during the preceding twelve months and is signed by the chief executive officer or the chief operating officer. That confirmation and its date are caller-supplied assertions. They are echoed unchanged, they are never computed from a clock, and nothing here verifies that any testing occurred. The signature itself is evaluated as a section 27 approval record at threshold N=1 by art-503-build-dual-control-certification; no certification surface is built here.")
const ALTERNATIVERECORDKEEPINGBASIS: seq<int> := U("Where an account is maintained under the alternative recordkeeping provisions of section 370.4, the beneficial ownership detail sits with a third party and section 370.3 contemplates the Corporation supplying it after failure. The institution system cannot calculate coverage for those accounts from its own records, so they are reported as undeterminable rather than estimated. That is the correct answer under the rule, not a failure of this computation.")
const RSMDIA: seq<int> := U("No standard maximum deposit insurance amount was supplied. No statutory amount is held in this kernel, so no insured amount can be calculated for any account and none is estimated.")
const RORC: seq<int> := U("The record names no ownership right and capacity code. Section 370.10 reports coverage by that code and insurance allowances attach to it, so coverage cannot be calculated without one.")
const RBAL: seq<int> := U("The balance is absent or is not an integer number of minor units. Money is fixed point here and a malformed balance is never coerced or rounded, because a silently repaired figure produces a confident total that is wrong.")
const RNEG: seq<int> := U("The balance is negative. A negative deposit balance is not an insurable amount, so it is reported rather than netted into a total where it would quietly reduce the uninsured figure.")
const REXC: seq<int> := U("The record is flagged as an exception, so the fields needed to calculate its coverage are not settled. An exception resolves to a stated coverage treatment or it remains undeterminable; it is never assumed to be fully insured.")
const RGRP: seq<int> := U("The record names no aggregation group. Balances held in the same ownership right and capacity by the same holder combine before an allowance is applied, so an account that cannot be placed in a group cannot be given an insured amount.")
const RBCPT: seq<int> := U("The record is flagged pass-through eligible, so its allowance depends on the number of beneficial owners, and no usable beneficiary count of one or more was supplied. Pass-through coverage is never assumed for an unstated number of beneficiaries.")
const RBC: seq<int> := U("The record is flagged for per-beneficiary coverage and no usable beneficiary count of one or more was supplied, so the number of allowances the group receives cannot be established.")
const MONEY: seq<int> := U("All amounts are integer minor units and all arithmetic is fixed point. No floating point operation is performed on money, and a balance that is not an integer is reported as undeterminable rather than coerced or rounded.")
const NOTE: seq<int> := U("Deterministic deposit insurance coverage determination by ownership right and capacity. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It computes insured and uninsured amounts from supplied records against a caller-supplied standard maximum deposit insurance amount, and it names the missing field for every account it cannot calculate. It holds no part 330 rule table, asserts no covered status, verifies no certification, reads no clock, and is not a filing and not deposit insurance advice.")
const FSMDIA: seq<int> := U("smdia")
const FORC: seq<int> := U("ownership_right_and_capacity")
const FBAL: seq<int> := U("balance")
const FALT: seq<int> := U("beneficial_ownership_detail_from_alternative_recordkeeping_entity")
const FEXC: seq<int> := U("exception_resolution")
const FGRP: seq<int> := U("insurance_aggregation_key")
const FBC: seq<int> := U("beneficiary_count")
const UNSTATED: seq<int> := U("UNSTATED")

// ---------- reading the input, as the kernel does ----------
function Lookup(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else Lookup(ps[1..], k) }
function Get(x: Opt, k: seq<int>): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, k) else None }
function AsObj(x: Opt): Opt { if x.Some? && x.v.JObj? then x else Some(JObj([])) }
function AsArr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function StrOrNull(v: Opt): MText { if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then AText(Trim(v.v.s)) else NoText }
function StrOr(v: Opt, fb: seq<int>): seq<int> { if StrOrNull(v).AText? then StrOrNull(v).t else fb }
function SafeInt(v: Opt): MInt { if v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && -MAXS <= v.v.r.Floor <= MAXS then AnInt(v.v.r.Floor) else NoInt }
function PosInt(v: Opt): MInt { if SafeInt(v).AnInt? && SafeInt(v).n >= 1 then SafeInt(v) else NoInt }
function BoolOrNull(v: Opt): MBool { if v.Some? && v.v.JBool? then ABool(v.v.b) else NoBool }
predicate IsTrue(v: Opt) { v == Some(JBool(true)) }
predicate IsDig(c: int) { '0' as int <= c <= '9' as int }
function IsoDate(v: Opt): MText {
  if v.Some? && v.v.JStr? && |v.v.s| >= 10 && IsDig(v.v.s[0]) && IsDig(v.v.s[1]) && IsDig(v.v.s[2]) && IsDig(v.v.s[3]) && v.v.s[4] == '-' as int
    && IsDig(v.v.s[5]) && IsDig(v.v.s[6]) && v.v.s[7] == '-' as int && IsDig(v.v.s[8]) && IsDig(v.v.s[9]) then AText(v.v.s[..10]) else NoText
}
function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }
function NumStr(n: int): seq<int> { if n < 0 then ['-' as int] + IntStr(-n) else IntStr(n) }

// ---------- triage of each record ----------
function MkU(ref: seq<int>, orc: MText, f: seq<int>, why: seq<int>, bal: MInt, exc: bool, alt: bool, pt: bool): Tri { TU(URec(ref, orc, f, why, bal, exc, alt, pt)) }
function Triage(i: nat, r: Opt, ok: bool): Tri {
  var ref := StrOr(Get(r, U("account_ref")), U("ACCOUNT-") + IntStr(i + 1));
  var orc := StrOrNull(Get(r, U("ownership_right_and_capacity")));
  var bal := SafeInt(Get(r, U("balance")));
  var exc := IsTrue(Get(r, U("exception_flag")));
  var alt := IsTrue(Get(r, U("alternative_recordkeeping")));
  var pt := IsTrue(Get(r, U("pass_through_eligible")));
  var per := IsTrue(Get(r, U("per_beneficiary_coverage"))) || pt;
  var bc := PosInt(Get(r, U("beneficiary_count")));
  var grp := StrOrNull(Get(r, U("insurance_aggregation_key")));
  if !ok then MkU(ref, orc, FSMDIA, RSMDIA, bal, exc, alt, pt)
  else if orc.NoText? then MkU(ref, orc, FORC, RORC, bal, exc, alt, pt)
  else if bal.NoInt? then MkU(ref, orc, FBAL, RBAL, bal, exc, alt, pt)
  else if bal.n < 0 then MkU(ref, orc, FBAL, RNEG, bal, exc, alt, pt)
  else if alt then MkU(ref, orc, FALT, ALTERNATIVERECORDKEEPINGBASIS, bal, exc, alt, pt)
  else if exc then MkU(ref, orc, FEXC, REXC, bal, exc, alt, pt)
  else if grp.NoText? then MkU(ref, orc, FGRP, RGRP, bal, exc, alt, pt)
  else if per && bc.NoInt? then MkU(ref, orc, FBC, if pt then RBCPT else RBC, bal, exc, alt, pt)
  else TD(Det(ref, orc.t, grp.t, bal.n, pt, if per then bc.n else 1))
}
function Tris(rs: seq<J>, i: nat, ok: bool): seq<Tri> requires i <= |rs| decreases |rs| - i { if i == |rs| then [] else [Triage(i, AsObj(Some(rs[i])), ok)] + Tris(rs, i + 1, ok) }
function UndetsOf(ts: seq<Tri>): seq<URec> decreases |ts| { if |ts| == 0 then [] else (if ts[0].TU? then [ts[0].u] else []) + UndetsOf(ts[1..]) }
function DetsOf(ts: seq<Tri>): seq<Det> decreases |ts| { if |ts| == 0 then [] else (if ts[0].TD? then [ts[0].d] else []) + DetsOf(ts[1..]) }

// ---------- aggregation groups, in order of first appearance ----------
function GKeys(ds: seq<Det>, acc: seq<(seq<int>, seq<int>)>): seq<(seq<int>, seq<int>)> decreases |ds| { if |ds| == 0 then acc else GKeys(ds[1..], if (ds[0].orc, ds[0].grp) in acc then acc else acc + [(ds[0].orc, ds[0].grp)]) }
function Members(ds: seq<Det>, k: (seq<int>, seq<int>)): seq<Det> decreases |ds| { if |ds| == 0 then [] else (if (ds[0].orc, ds[0].grp) == k then [ds[0]] else []) + Members(ds[1..], k) }
function MaxUnits(ms: seq<Det>, m: int): int decreases |ms| { if |ms| == 0 then m else MaxUnits(ms[1..], if ms[0].units > m then ms[0].units else m) }
function MkGroup(ds: seq<Det>, k: (seq<int>, seq<int>), smdia: int): Group {
  var ms := Members(ds, k); var bal := Sum(seq(|ms|, t requires 0 <= t < |ms| => ms[t].bal)); var u := MaxUnits(ms, 0); var a := smdia * u; var ins := if bal < a then bal else a;
  Group(k.0, k.1, |ms|, seq(|ms|, t requires 0 <= t < |ms| => ms[t].ref), bal, u, a, ins, bal - ins, bal - ins == 0, exists t :: 0 <= t < |ms| && ms[t].pt)
}
function Groups(ds: seq<Det>, ks: seq<(seq<int>, seq<int>)>, smdia: int): seq<Group> { seq(|ks|, j requires 0 <= j < |ks| => MkGroup(ds, ks[j], smdia)) }

// ---------- roll-up by ownership right and capacity code ----------
function CKeys(gs: seq<Group>, acc: seq<seq<int>>): seq<seq<int>> decreases |gs| { if |gs| == 0 then acc else CKeys(gs[1..], if gs[0].orc in acc then acc else acc + [gs[0].orc]) }
function GOf(gs: seq<Group>, c: seq<int>): seq<Group> decreases |gs| { if |gs| == 0 then [] else (if gs[0].orc == c then [gs[0]] else []) + GOf(gs[1..], c) }
function Sum(xs: seq<int>): int decreases |xs| { if |xs| == 0 then 0 else xs[0] + Sum(xs[1..]) }
function CodeName(u: URec): seq<int> { if u.orc.AText? then u.orc.t else UNSTATED }
function UCount(us: seq<URec>, c: seq<int>): int { Sum(seq(|us|, t requires 0 <= t < |us| => if CodeName(us[t]) == c then 1 else 0)) }
function MkCode(gs: seq<Group>, us: seq<URec>, c: seq<int>): Code {
  var m := GOf(gs, c);
  Code(c, Sum(seq(|m|, i requires 0 <= i < |m| => m[i].count)), |m|, Sum(seq(|m|, i requires 0 <= i < |m| => m[i].bal)),
    Sum(seq(|m|, i requires 0 <= i < |m| => m[i].insured)), Sum(seq(|m|, i requires 0 <= i < |m| => m[i].uninsured)),
    Sum(seq(|m|, i requires 0 <= i < |m| => if m[i].full then m[i].count else 0)), Sum(seq(|m|, i requires 0 <= i < |m| => if m[i].full then 0 else m[i].count)), UCount(us, c))
}
function Codes(gs: seq<Group>, us: seq<URec>, cs: seq<seq<int>>): seq<Code> { seq(|cs|, k requires 0 <= k < |cs| => MkCode(gs, us, cs[k])) }

// ---------- missing fields, in order of first appearance ----------
function MKeys(us: seq<URec>, acc: seq<seq<int>>): seq<seq<int>> decreases |us| { if |us| == 0 then acc else MKeys(us[1..], if us[0].field in acc then acc else acc + [us[0].field]) }
function MCount(us: seq<URec>, f: seq<int>): int { Sum(seq(|us|, t requires 0 <= t < |us| => if us[t].field == f then 1 else 0)) }
function MFs(us: seq<URec>, fs: seq<seq<int>>): seq<MF> { seq(|fs|, k requires 0 <= k < |fs| => MF(fs[k], MCount(us, fs[k]))) }

// ---------- rationale ----------
function Pl(n: int, one: seq<int>, many: seq<int>): seq<int> { if n == 1 then one else many }
function MFList(ms: seq<MF>): seq<int> decreases |ms| { if |ms| == 0 then [] else ms[0].field + U(" (") + NumStr(ms[0].count) + U(")") + (if |ms| > 1 then U(", ") else []) + MFList(ms[1..]) }
function Rationale(inst: seq<int>, asOf: MText, n: int, smdia: MInt, s: Summary, ms: seq<MF>): seq<seq<int>> {
  [U("Deposit insurance coverage computed for institution reference ") + inst + (if asOf.NoText? then U(" with no as-of date supplied") else U(" as of ") + asOf.t) + U(", over ") + NumStr(n) + U(" supplied deposit account record") + Pl(n, [], U("s")) + U("."),
   if smdia.AnInt? then U("The standard maximum deposit insurance amount applied is ") + NumStr(smdia.n) + U(" minor units, supplied by the caller. ") + SMDIAISINPUT
   else U("No standard maximum deposit insurance amount was supplied, so no account could be given an insured amount and every supplied record is reported as undeterminable naming smdia. ") + SMDIAISINPUT,
   NumStr(s.determined) + U(" account") + Pl(s.determined, [], U("s")) + U(" across ") + NumStr(s.holders) + U(" aggregation group") + Pl(s.holders, [], U("s")) + U(" and ") + NumStr(s.codes) + U(" ownership right and capacity code") + Pl(s.codes, [], U("s"))
     + U(" were determined: ") + NumStr(s.insured) + U(" minor units insured and ") + NumStr(s.uninsured) + U(" uninsured against an aggregated balance of ") + NumStr(s.bal) + U("."),
   NumStr(s.fullc) + U(" account") + Pl(s.fullc, U(" is"), U("s are")) + U(" fully insured and ") + NumStr(s.uninsc) + U(" hold") + Pl(s.uninsc, U("s"), []) + U(" uninsured deposits. Balances combine within an ownership right and capacity for the same holder before an allowance is applied, and a group receives the largest allowance count stated for it rather than the sum across its accounts, so repeating a beneficiary set across accounts never multiplies coverage."),
   if s.undetc > 0 then NumStr(s.undetc) + U(" account") + Pl(s.undetc, [], U("s")) + U(" could not be calculated and ") + Pl(s.undetc, U("is"), U("are")) + U(" reported individually with the missing field named: ") + MFList(ms) + U(". Section 370.10 asks for exactly this population, so it is a reported result rather than an error.")
   else U("Every supplied account carried the fields needed to calculate its coverage, so the undeterminable population is empty."),
   NORULETABLE, CERTIFICATIONBASIS, COVEREDSTATUSBASIS, BOUNDARY]
}

function PRecs(pp: Opt): seq<J> { AsArr(Get(pp, U("account_records"))) }
function PSmdia(pp: Opt): MInt { var s := SafeInt(Get(pp, U("smdia"))); if s.AnInt? && s.n >= 0 then s else NoInt }
function PUs(pp: Opt): seq<URec> { UndetsOf(Tris(PRecs(pp), 0, PSmdia(pp).AnInt?)) }
function PDs(pp: Opt): seq<Det> { DetsOf(Tris(PRecs(pp), 0, PSmdia(pp).AnInt?)) }
function PGs(pp: Opt): seq<Group> { Groups(PDs(pp), GKeys(PDs(pp), []), if PSmdia(pp).AnInt? then PSmdia(pp).n else 0) }
function PCs(pp: Opt): seq<Code> { Codes(PGs(pp), PUs(pp), CKeys(PGs(pp), [])) }
function PMs(pp: Opt): seq<MF> { MFs(PUs(pp), MKeys(PUs(pp), [])) }
function PSum(pp: Opt): Summary {
  var cs := PCs(pp);
  Summary(|cs|, |PGs(pp)|, |PRecs(pp)|, Sum(seq(|cs|, i requires 0 <= i < |cs| => cs[i].dep)), Sum(seq(|cs|, i requires 0 <= i < |cs| => cs[i].fullc)), Sum(seq(|cs|, i requires 0 <= i < |cs| => cs[i].uninsc)), |PUs(pp)|,
    Sum(seq(|cs|, i requires 0 <= i < |cs| => cs[i].bal)), Sum(seq(|cs|, i requires 0 <= i < |cs| => cs[i].insured)), Sum(seq(|cs|, i requires 0 <= i < |cs| => cs[i].uninsured)),
    StrOr(Get(pp, U("currency")), UNSTATED), PosInt(Get(pp, U("minor_unit_scale"))))
}
opaque function Compute(pp: Opt): Out {
  var cert := AsObj(Get(pp, U("certification_assertion")));
  var inst := StrOr(Get(pp, U("institution_ref")), UNSTATED);
  var asOf := IsoDate(Get(pp, U("as_of_date")));
  Out(asOf, inst, PSmdia(pp), BoolOrNull(Get(pp, U("covered_institution_declared"))), SafeInt(Get(pp, U("declared_deposit_account_count"))),
    BoolOrNull(Get(cert, U("testing_performed_in_preceding_twelve_months"))), IsoDate(Get(cert, U("assertion_date"))), StrOr(Get(cert, U("signer_role")), UNSTATED),
    Get(cert, U("testing_performed_in_preceding_twelve_months")).Some?,
    PSum(pp), PCs(pp), PGs(pp), PUs(pp), PMs(pp), Rationale(inst, asOf, |PRecs(pp)|, PSmdia(pp), PSum(pp), PMs(pp)))
}

// ---------- specification helpers, written separately from the model ----------
function SLook(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else SLook(ps[1..], k) }
function SGet(x: Opt, k: seq<int>): Opt { if x.Some? && x.v.JObj? then SLook(x.v.o, k) else None }
function SObj(x: Opt): Opt { if x.Some? && x.v.JObj? then x else Some(JObj([])) }
function SRecs(pp: Opt): seq<J> { var x := SGet(pp, U("account_records")); if x.Some? && x.v.JArr? then x.v.a else [] }
predicate SWs(c: int) { c in {0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF} || 0x2000 <= c <= 0x200A }
function STrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && SWs(s[0]) then STrimL(s[1..]) else s }
function STrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && SWs(s[|s| - 1]) then STrimR(s[..|s| - 1]) else s }
function SText(v: Opt): MText { if v.Some? && v.v.JStr? && STrimR(STrimL(v.v.s)) != [] then AText(STrimR(STrimL(v.v.s))) else NoText }
function SStrOr(v: Opt): seq<int> { if SText(v).AText? then SText(v).t else UNSTATED }
function SSafe(v: Opt): MInt { if v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && (if v.v.r < 0.0 then -v.v.r else v.v.r) <= MAXS as real then AnInt(v.v.r.Floor) else NoInt }
function SAtLeast(m: MInt, lo: int): MInt { if m.AnInt? && m.n >= lo then m else NoInt }
function SBool(v: Opt): MBool { if v.Some? && v.v.JBool? then ABool(v.v.b) else NoBool }
predicate SD(c: int) { 48 <= c <= 57 }
function SIso(v: Opt): MText { if v.Some? && v.v.JStr? && |v.v.s| >= 10 && (forall i :: i in {0, 1, 2, 3, 5, 6, 8, 9} ==> SD(v.v.s[i])) && v.v.s[4] == 45 && v.v.s[7] == 45 then AText(v.v.s[..10]) else NoText }
function SDec(n: nat): seq<int> decreases n { if n >= 10 then SDec(n / 10) + [48 + n % 10] else [48 + n] }
function SNum(n: int): seq<int> { if n >= 0 then SDec(n) else [45] + SDec(-n) }
function SFlag(r: Opt, k: seq<int>): bool { SGet(r, k) == Some(JBool(true)) }

// The field an account record is missing, in the kernel's order of checks, or none.
function SMiss(r: Opt, ok: bool): MText {
  var bal := SSafe(SGet(r, U("balance")));
  if !ok then AText(FSMDIA)
  else if SText(SGet(r, U("ownership_right_and_capacity"))).NoText? then AText(FORC)
  else if bal.NoInt? || bal.n < 0 then AText(FBAL)
  else if SFlag(r, U("alternative_recordkeeping")) then AText(FALT)
  else if SFlag(r, U("exception_flag")) then AText(FEXC)
  else if SText(SGet(r, U("insurance_aggregation_key"))).NoText? then AText(FGRP)
  else if (SFlag(r, U("per_beneficiary_coverage")) || SFlag(r, U("pass_through_eligible"))) && SAtLeast(SSafe(SGet(r, U("beneficiary_count"))), 1).NoInt? then AText(FBC)
  else NoText
}
function SReason(r: Opt, f: seq<int>): seq<int> {
  if f == FSMDIA then RSMDIA else if f == FORC then RORC else if f == FBAL then (if SSafe(SGet(r, U("balance"))).NoInt? then RBAL else RNEG)
  else if f == FALT then ALTERNATIVERECORDKEEPINGBASIS else if f == FEXC then REXC else if f == FGRP then RGRP else if SFlag(r, U("pass_through_eligible")) then RBCPT else RBC
}
function SRef(i: nat, r: Opt): seq<int> { if SText(SGet(r, U("account_ref"))).AText? then SText(SGet(r, U("account_ref"))).t else U("ACCOUNT-") + SDec(i + 1) }
function SUndets(rs: seq<J>, i: nat, ok: bool): seq<URec> requires i <= |rs| decreases |rs| - i {
  if i == |rs| then [] else
  var r := SObj(Some(rs[i])); var f := SMiss(r, ok);
  (if f.AText? then [URec(SRef(i, r), SText(SGet(r, U("ownership_right_and_capacity"))), f.t, SReason(r, f.t), SSafe(SGet(r, U("balance"))), SFlag(r, U("exception_flag")), SFlag(r, U("alternative_recordkeeping")), SFlag(r, U("pass_through_eligible")))] else []) + SUndets(rs, i + 1, ok)
}
function SDets(rs: seq<J>, i: nat, ok: bool): seq<Det> requires i <= |rs| decreases |rs| - i {
  if i == |rs| then [] else
  var r := SObj(Some(rs[i])); var per := SFlag(r, U("per_beneficiary_coverage")) || SFlag(r, U("pass_through_eligible"));
  (if SMiss(r, ok).NoText? then [Det(SRef(i, r), SText(SGet(r, U("ownership_right_and_capacity"))).t, SText(SGet(r, U("insurance_aggregation_key"))).t, SSafe(SGet(r, U("balance"))).n,
    SFlag(r, U("pass_through_eligible")), if per then SSafe(SGet(r, U("beneficiary_count"))).n else 1)] else []) + SDets(rs, i + 1, ok)
}
// Keys in order of first appearance.
function SFirst<T(==)>(xs: seq<T>, acc: seq<T>): seq<T> decreases |xs| { if |xs| == 0 then acc else SFirst(xs[1..], if xs[0] in acc then acc else acc + [xs[0]]) }
function SSel(ds: seq<Det>, k: (seq<int>, seq<int>)): seq<Det> decreases |ds| { if |ds| == 0 then [] else if (ds[0].orc, ds[0].grp) == k then [ds[0]] + SSel(ds[1..], k) else SSel(ds[1..], k) }
function SGSel(gs: seq<Group>, c: seq<int>): seq<Group> decreases |gs| { if |gs| == 0 then [] else if gs[0].orc == c then [gs[0]] + SGSel(gs[1..], c) else SGSel(gs[1..], c) }
function SSum(xs: seq<int>): int decreases |xs| { if |xs| == 0 then 0 else SSum(xs[..|xs| - 1]) + xs[|xs| - 1] }
function SCode(u: URec): seq<int> { match u.orc case AText(t) => t case NoText => UNSTATED }
function SList(ms: seq<MF>): seq<int> decreases |ms| { if |ms| == 0 then [] else if |ms| == 1 then ms[0].field + U(" (") + SNum(ms[0].count) + U(")") else ms[0].field + U(" (") + SNum(ms[0].count) + U("), ") + SList(ms[1..]) }
function SMaxU(ms: seq<Det>): int decreases |ms| { if |ms| == 0 then 0 else var r := SMaxU(ms[..|ms| - 1]); if ms[|ms| - 1].units > r then ms[|ms| - 1].units else r }
function SS(n: int): seq<int> { if n == 1 then [] else U("s") }
function DKeys(ds: seq<Det>): seq<(seq<int>, seq<int>)> { seq(|ds|, i requires 0 <= i < |ds| => (ds[i].orc, ds[i].grp)) }
function GCodes(gs: seq<Group>): seq<seq<int>> { seq(|gs|, i requires 0 <= i < |gs| => gs[i].orc) }
function UFields(us: seq<URec>): seq<seq<int>> { seq(|us|, i requires 0 <= i < |us| => us[i].field) }

// ---------- lemmas: the model agrees with the specification helpers ----------
lemma LookEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures Lookup(ps, k) == SLook(ps, k) decreases |ps| { if |ps| > 0 { LookEq(ps[1..], k); } }
lemma WsEq(c: int) ensures IsWs(c) <==> SWs(c) { }
lemma TrimLEq(s: seq<int>) ensures TrimL(s) == STrimL(s) decreases |s| { if |s| > 0 { WsEq(s[0]); TrimLEq(s[1..]); } }
lemma TrimREq(s: seq<int>) ensures TrimR(s) == STrimR(s) decreases |s| { if |s| > 0 { WsEq(s[|s| - 1]); TrimREq(s[..|s| - 1]); } }
lemma DecEq(n: nat) ensures IntStr(n) == SDec(n) decreases n { if n >= 10 { DecEq(n / 10); } }
lemma IsoEq(v: Opt) ensures IsoDate(v) == SIso(v) {
  if v.Some? && v.v.JStr? && |v.v.s| >= 10 {
    var s := v.v.s;
    assert (forall i :: i in {0, 1, 2, 3, 5, 6, 8, 9} ==> SD(s[i])) <==> (SD(s[0]) && SD(s[1]) && SD(s[2]) && SD(s[3]) && SD(s[5]) && SD(s[6]) && SD(s[8]) && SD(s[9])) by {
      if SD(s[0]) && SD(s[1]) && SD(s[2]) && SD(s[3]) && SD(s[5]) && SD(s[6]) && SD(s[8]) && SD(s[9]) { forall i | i in {0, 1, 2, 3, 5, 6, 8, 9} ensures SD(s[i]) { } }
      if forall i :: i in {0, 1, 2, 3, 5, 6, 8, 9} ==> SD(s[i]) { assert 0 in {0, 1, 2, 3, 5, 6, 8, 9} && 1 in {0, 1, 2, 3, 5, 6, 8, 9} && 2 in {0, 1, 2, 3, 5, 6, 8, 9} && 3 in {0, 1, 2, 3, 5, 6, 8, 9}; assert 5 in {0, 1, 2, 3, 5, 6, 8, 9} && 6 in {0, 1, 2, 3, 5, 6, 8, 9} && 8 in {0, 1, 2, 3, 5, 6, 8, 9} && 9 in {0, 1, 2, 3, 5, 6, 8, 9}; }
    }
  }
}
lemma Prims()
  ensures forall x: Opt, k: seq<int> :: Get(x, k) == SGet(x, k)
  ensures forall v: Opt :: StrOrNull(v) == SText(v) && SafeInt(v) == SSafe(v) && IsoDate(v) == SIso(v) && BoolOrNull(v) == SBool(v)
  ensures forall n: nat :: IntStr(n) == SDec(n)
  ensures forall n: int :: NumStr(n) == SNum(n)
{
  forall ps: seq<(seq<int>, J)>, k: seq<int> ensures Lookup(ps, k) == SLook(ps, k) { LookEq(ps, k); }
  forall s: seq<int> ensures TrimL(s) == STrimL(s) && TrimR(s) == STrimR(s) { TrimLEq(s); TrimREq(s); }
  forall n: nat ensures IntStr(n) == SDec(n) { DecEq(n); }
  forall v: Opt ensures IsoDate(v) == SIso(v) { IsoEq(v); }
  forall v: Opt ensures StrOrNull(v) == SText(v) { if v.Some? && v.v.JStr? { assert Trim(v.v.s) == STrimR(STrimL(v.v.s)); } }
}
lemma TriEq(i: nat, r: Opt, ok: bool)
  ensures Triage(i, r, ok).TU? <==> SMiss(r, ok).AText?
  ensures Triage(i, r, ok).TU? ==> Triage(i, r, ok).u == URec(SRef(i, r), SText(SGet(r, U("ownership_right_and_capacity"))), SMiss(r, ok).t, SReason(r, SMiss(r, ok).t), SSafe(SGet(r, U("balance"))), SFlag(r, U("exception_flag")), SFlag(r, U("alternative_recordkeeping")), SFlag(r, U("pass_through_eligible")))
  ensures Triage(i, r, ok).TD? ==> Triage(i, r, ok).d == Det(SRef(i, r), SText(SGet(r, U("ownership_right_and_capacity"))).t, SText(SGet(r, U("insurance_aggregation_key"))).t, SSafe(SGet(r, U("balance"))).n, SFlag(r, U("pass_through_eligible")), if SFlag(r, U("per_beneficiary_coverage")) || SFlag(r, U("pass_through_eligible")) then SSafe(SGet(r, U("beneficiary_count"))).n else 1)
  ensures Triage(i, r, ok).TD? ==> Triage(i, r, ok).d.units >= 1
{ Prims(); }
lemma ListsEq(rs: seq<J>, i: nat, ok: bool) requires i <= |rs|
  ensures UndetsOf(Tris(rs, i, ok)) == SUndets(rs, i, ok) && DetsOf(Tris(rs, i, ok)) == SDets(rs, i, ok)
  ensures forall t :: 0 <= t < |SDets(rs, i, ok)| ==> SDets(rs, i, ok)[t].units >= 1
  ensures !ok ==> SDets(rs, i, ok) == []
  decreases |rs| - i
{
  if i < |rs| {
    ListsEq(rs, i + 1, ok); TriEq(i, AsObj(Some(rs[i])), ok); Prims();
    var t := Tris(rs, i, ok);
    assert t[1..] == Tris(rs, i + 1, ok);
    assert AsObj(Some(rs[i])) == SObj(Some(rs[i]));
  }
}
lemma GKeysEq(ds: seq<Det>, acc: seq<(seq<int>, seq<int>)>) ensures GKeys(ds, acc) == SFirst(DKeys(ds), acc) decreases |ds| {
  if |ds| > 0 { assert DKeys(ds)[1..] == DKeys(ds[1..]); GKeysEq(ds[1..], if (ds[0].orc, ds[0].grp) in acc then acc else acc + [(ds[0].orc, ds[0].grp)]); }
}
lemma CKeysEq(gs: seq<Group>, acc: seq<seq<int>>) ensures CKeys(gs, acc) == SFirst(GCodes(gs), acc) decreases |gs| {
  if |gs| > 0 { assert GCodes(gs)[1..] == GCodes(gs[1..]); CKeysEq(gs[1..], if gs[0].orc in acc then acc else acc + [gs[0].orc]); }
}
lemma MKeysEq(us: seq<URec>, acc: seq<seq<int>>) ensures MKeys(us, acc) == SFirst(UFields(us), acc) decreases |us| {
  if |us| > 0 { assert UFields(us)[1..] == UFields(us[1..]); MKeysEq(us[1..], if us[0].field in acc then acc else acc + [us[0].field]); }
}
lemma MembersEq(ds: seq<Det>, k: (seq<int>, seq<int>))
  ensures Members(ds, k) == SSel(ds, k)
  ensures k in DKeys(ds) ==> |SSel(ds, k)| > 0
  ensures forall t :: 0 <= t < |SSel(ds, k)| ==> SSel(ds, k)[t] in ds
  decreases |ds|
{ if |ds| > 0 { MembersEq(ds[1..], k); assert DKeys(ds) == [(ds[0].orc, ds[0].grp)] + DKeys(ds[1..]); } }
lemma GOfSub(gs: seq<Group>, c: seq<int>) ensures forall t :: 0 <= t < |GOf(gs, c)| ==> GOf(gs, c)[t] in gs decreases |gs| { if |gs| > 0 { GOfSub(gs[1..], c); } }
lemma GOfEq(gs: seq<Group>, c: seq<int>) ensures GOf(gs, c) == SGSel(gs, c) decreases |gs| { if |gs| > 0 { GOfEq(gs[1..], c); } }
lemma SFront(xs: seq<int>) requires |xs| > 0 ensures SSum(xs) == xs[0] + SSum(xs[1..]) decreases |xs| {
  if |xs| > 1 { SFront(xs[..|xs| - 1]); assert xs[..|xs| - 1][1..] == xs[1..][..|xs[1..]| - 1]; } else { assert xs[1..] == []; assert xs[..0] == []; }
}
lemma SumEq(xs: seq<int>) ensures Sum(xs) == SSum(xs) decreases |xs| { if |xs| > 0 { SumEq(xs[1..]); SFront(xs); } }
lemma SumsEq() ensures forall xs: seq<int> :: Sum(xs) == SSum(xs) { forall xs: seq<int> ensures Sum(xs) == SSum(xs) { SumEq(xs); } }
lemma SumLin(a: seq<int>, b: seq<int>, c: seq<int>) requires |a| == |b| == |c| && forall i :: 0 <= i < |a| ==> a[i] + b[i] == c[i] ensures SSum(a) + SSum(b) == SSum(c) decreases |a| {
  if |a| > 0 { SumLin(a[..|a| - 1], b[..|b| - 1], c[..|c| - 1]); }
}
function Mx(a: int, b: int): int { if a > b then a else b }
lemma SMaxFront(ms: seq<Det>) requires |ms| > 0 ensures SMaxU(ms) == Mx(ms[0].units, SMaxU(ms[1..])) decreases |ms| {
  if |ms| > 1 { SMaxFront(ms[..|ms| - 1]); assert ms[..|ms| - 1][1..] == ms[1..][..|ms[1..]| - 1]; } else { assert ms[1..] == []; assert ms[..0] == []; }
}
lemma MaxEq(ms: seq<Det>, m0: int) requires m0 >= 0 ensures MaxUnits(ms, m0) == Mx(m0, SMaxU(ms)) decreases |ms| {
  if |ms| > 0 { SMaxFront(ms); MaxEq(ms[1..], if ms[0].units > m0 then ms[0].units else m0); }
}
lemma ListEq(ms: seq<MF>) ensures MFList(ms) == SList(ms) decreases |ms| { Prims(); if |ms| > 0 { ListEq(ms[1..]); } }

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.asOf == SIso(SGet(pp, U("as_of_date"))) && o.inst == SStrOr(SGet(pp, U("institution_ref"))) && o.summary.currency == SStrOr(SGet(pp, U("currency")))
{
  reveal Compute(); Prims();
}
lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); o.smdia == SAtLeast(SSafe(SGet(pp, U("smdia"))), 0) && o.summary.scale == SAtLeast(SSafe(SGet(pp, U("minor_unit_scale"))), 1)
{
  reveal Compute(); Prims();
}
lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.declared == SBool(SGet(pp, U("covered_institution_declared"))) && o.declCount == SSafe(SGet(pp, U("declared_deposit_account_count")))
{
  reveal Compute(); Prims();
}
lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); var c := SObj(SGet(pp, U("certification_assertion"))); o.certTest == SBool(SGet(c, U("testing_performed_in_preceding_twelve_months"))) && o.certDate == SIso(SGet(c, U("assertion_date"))) && o.certRole == SStrOr(SGet(c, U("signer_role"))) && (o.certPresent <==> SGet(c, U("testing_performed_in_preceding_twelve_months")).Some?)
{
  reveal Compute(); Prims();
}
lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); o.undet == SUndets(SRecs(pp), 0, o.smdia.AnInt?)
{
  reveal Compute(); Prims(); ListsEq(PRecs(pp), 0, PSmdia(pp).AnInt?);
}
lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); |o.groups| == |SFirst(DKeys(SDets(SRecs(pp), 0, o.smdia.AnInt?)), [])| && forall j :: 0 <= j < |o.groups| ==> (o.groups[j].orc, o.groups[j].key) == SFirst(DKeys(SDets(SRecs(pp), 0, o.smdia.AnInt?)), [])[j]
{
  reveal Compute(); Prims(); ListsEq(PRecs(pp), 0, PSmdia(pp).AnInt?); GKeysEq(PDs(pp), []);
}
lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); forall j :: 0 <= j < |o.groups| ==> var m := SSel(SDets(SRecs(pp), 0, o.smdia.AnInt?), (o.groups[j].orc, o.groups[j].key)); o.groups[j].count == |m| && o.groups[j].refs == seq(|m|, t requires 0 <= t < |m| => m[t].ref) && o.groups[j].bal == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].bal)) && (o.groups[j].pt <==> exists t :: 0 <= t < |m| && m[t].pt)
{
  reveal Compute(); Prims(); ListsEq(PRecs(pp), 0, PSmdia(pp).AnInt?); SumsEq(); var ds := PDs(pp); forall k: (seq<int>, seq<int>) { MembersEq(ds, k); }
}
lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); forall j :: 0 <= j < |o.groups| ==> o.groups[j].units == SMaxU(SSel(SDets(SRecs(pp), 0, o.smdia.AnInt?), (o.groups[j].orc, o.groups[j].key)))
{
  reveal Compute(); ListsEq(PRecs(pp), 0, PSmdia(pp).AnInt?); Prims();
  var o := Compute(pp); var ds := PDs(pp); var ks := GKeys(ds, []);
  assert PRecs(pp) == SRecs(pp);
  assert ds == SDets(SRecs(pp), 0, o.smdia.AnInt?);
  assert o.groups == Groups(ds, ks, if PSmdia(pp).AnInt? then PSmdia(pp).n else 0);
  forall j | 0 <= j < |o.groups| ensures o.groups[j].units == SMaxU(SSel(ds, (o.groups[j].orc, o.groups[j].key))) {
    var k := ks[j]; assert o.groups[j] == MkGroup(ds, k, if PSmdia(pp).AnInt? then PSmdia(pp).n else 0);
    MembersEq(ds, k); MaxEq(SSel(ds, k), 0);
  }
}
lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); forall j :: 0 <= j < |o.groups| ==> o.smdia.AnInt? && o.groups[j].allowance == o.smdia.n * o.groups[j].units && o.groups[j].insured == (if o.groups[j].bal < o.groups[j].allowance then o.groups[j].bal else o.groups[j].allowance) && o.groups[j].uninsured == o.groups[j].bal - o.groups[j].insured && (o.groups[j].full <==> o.groups[j].uninsured == 0)
{
  reveal Compute(); ListsEq(PRecs(pp), 0, PSmdia(pp).AnInt?); Prims(); if !PSmdia(pp).AnInt? { assert PDs(pp) == []; assert GKeys([], []) == []; }
}
lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); |o.codes| == |SFirst(GCodes(o.groups), [])| && forall k :: 0 <= k < |o.codes| ==> o.codes[k].code == SFirst(GCodes(o.groups), [])[k]
{
  reveal Compute(); CKeysEq(PGs(pp), []);
}
lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.codes| ==> var m := SGSel(o.groups, o.codes[k].code); o.codes[k].holders == |m| && o.codes[k].dep == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].count)) && o.codes[k].bal == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].bal)) && o.codes[k].insured == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].insured)) && o.codes[k].uninsured == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].uninsured))
{
  reveal Compute(); SumsEq(); var gs := PGs(pp); forall c: seq<int> { GOfEq(gs, c); }
}
lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.codes| ==> var m := SGSel(o.groups, o.codes[k].code); o.codes[k].fullc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then m[t].count else 0)) && o.codes[k].uninsc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then 0 else m[t].count)) && o.codes[k].undetc == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if SCode(o.undet[t]) == o.codes[k].code then 1 else 0))
{
  reveal Compute(); SumsEq(); var o := Compute(pp); var gs := PGs(pp); var us := PUs(pp); var ks := CKeys(gs, []);
  assert o.codes == Codes(gs, us, ks); assert o.undet == us; assert o.groups == gs;
  forall k | 0 <= k < |o.codes| ensures var m := SGSel(o.groups, o.codes[k].code); o.codes[k].fullc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then m[t].count else 0)) && o.codes[k].uninsc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then 0 else m[t].count)) && o.codes[k].undetc == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if SCode(o.undet[t]) == o.codes[k].code then 1 else 0)) {
    var c := ks[k]; GOfEq(gs, c); var m := GOf(gs, c);
    assert o.codes[k] == MkCode(gs, us, c);
    assert seq(|m|, i requires 0 <= i < |m| => if m[i].full then m[i].count else 0) == seq(|m|, t requires 0 <= t < |m| => if m[t].full then m[t].count else 0);
    assert seq(|m|, i requires 0 <= i < |m| => if m[i].full then 0 else m[i].count) == seq(|m|, t requires 0 <= t < |m| => if m[t].full then 0 else m[t].count);
    assert seq(|us|, t requires 0 <= t < |us| => if CodeName(us[t]) == c then 1 else 0) == seq(|o.undet|, t requires 0 <= t < |o.undet| => if SCode(o.undet[t]) == o.codes[k].code then 1 else 0);
  }
}
lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); o.summary.codes == |o.codes| && o.summary.holders == |o.groups| && o.summary.supplied == |SRecs(pp)| && o.summary.undetc == |o.undet|
{
  reveal Compute(); Prims();
}
lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); o.summary.determined == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].dep)) && o.summary.fullc == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].fullc)) && o.summary.uninsc == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsc))
{
  reveal Compute(); SumsEq(); var o := Compute(pp); var cs := PCs(pp); assert o.codes == cs; assert o.summary == PSum(pp);
  assert seq(|cs|, i requires 0 <= i < |cs| => cs[i].dep) == seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].dep);
  assert seq(|cs|, i requires 0 <= i < |cs| => cs[i].fullc) == seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].fullc);
  assert seq(|cs|, i requires 0 <= i < |cs| => cs[i].uninsc) == seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsc);
}
lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); o.summary.bal == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].bal)) && o.summary.insured == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].insured)) && o.summary.uninsured == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsured))
{
  reveal Compute(); SumsEq(); var o := Compute(pp); var cs := PCs(pp); assert o.codes == cs; assert o.summary == PSum(pp);
  assert seq(|cs|, i requires 0 <= i < |cs| => cs[i].bal) == seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].bal);
  assert seq(|cs|, i requires 0 <= i < |cs| => cs[i].insured) == seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].insured);
  assert seq(|cs|, i requires 0 <= i < |cs| => cs[i].uninsured) == seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsured);
}
lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); o.summary.insured + o.summary.uninsured == o.summary.bal && forall k :: 0 <= k < |o.codes| ==> o.codes[k].insured + o.codes[k].uninsured == o.codes[k].bal
{
  reveal Compute(); SumsEq(); var o := Compute(pp); var gs := PGs(pp); var us := PUs(pp); var ks := CKeys(gs, []);
  assert o.codes == Codes(gs, us, ks); assert o.summary == PSum(pp);
  forall k | 0 <= k < |o.codes| ensures o.codes[k].insured + o.codes[k].uninsured == o.codes[k].bal {
    var c := ks[k]; GOfSub(gs, c); var m := GOf(gs, c);
    assert o.codes[k] == MkCode(gs, us, c);
    var a := seq(|m|, i requires 0 <= i < |m| => m[i].insured); var b := seq(|m|, i requires 0 <= i < |m| => m[i].uninsured); var d := seq(|m|, i requires 0 <= i < |m| => m[i].bal);
    forall i | 0 <= i < |m| ensures a[i] + b[i] == d[i] { var j :| 0 <= j < |gs| && gs[j] == m[i]; }
    SumLin(a, b, d);
  }
  var cs := o.codes;
  var a := seq(|cs|, i requires 0 <= i < |cs| => cs[i].insured); var b := seq(|cs|, i requires 0 <= i < |cs| => cs[i].uninsured); var d := seq(|cs|, i requires 0 <= i < |cs| => cs[i].bal);
  SumLin(a, b, d);
}
lemma Fact16(pp: Opt)
  ensures var o := Compute(pp); |o.missing| == |SFirst(UFields(o.undet), [])| && forall k :: 0 <= k < |o.missing| ==> o.missing[k].field == SFirst(UFields(o.undet), [])[k] && o.missing[k].count == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if o.undet[t].field == o.missing[k].field then 1 else 0))
{
  reveal Compute(); SumsEq(); MKeysEq(PUs(pp), []); var o := Compute(pp); var us := PUs(pp); var fs := MKeys(us, []);
  assert o.missing == MFs(us, fs); assert o.undet == us;
  forall k | 0 <= k < |o.missing| ensures o.missing[k].count == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if o.undet[t].field == o.missing[k].field then 1 else 0)) {
    assert o.missing[k] == MF(fs[k], MCount(us, fs[k]));
    assert seq(|us|, t requires 0 <= t < |us| => if us[t].field == fs[k] then 1 else 0) == seq(|o.undet|, t requires 0 <= t < |o.undet| => if o.undet[t].field == o.missing[k].field then 1 else 0);
  }
}
lemma Fact17(pp: Opt)
  ensures |Compute(pp).rationale| == 9
  ensures var o := Compute(pp); |o.rationale| == 9 && o.rationale[5..] == [NORULETABLE, CERTIFICATIONBASIS, COVEREDSTATUSBASIS, BOUNDARY]
{
  reveal Compute();
}
lemma Fact18(pp: Opt)
  ensures |Compute(pp).rationale| == 9
  ensures var o := Compute(pp); o.rationale[0] == U("Deposit insurance coverage computed for institution reference ") + o.inst + (match o.asOf case NoText => U(" with no as-of date supplied") case AText(d) => U(" as of ") + d) + U(", over ") + SNum(o.summary.supplied) + U(" supplied deposit account record") + SS(o.summary.supplied) + U(".")
{
  reveal Compute(); Prims();
}
lemma Fact19(pp: Opt)
  ensures |Compute(pp).rationale| == 9
  ensures var o := Compute(pp); o.rationale[1] == (if o.smdia.NoInt? then U("No standard maximum deposit insurance amount was supplied, so no account could be given an insured amount and every supplied record is reported as undeterminable naming smdia. ") else U("The standard maximum deposit insurance amount applied is ") + SNum(o.smdia.n) + U(" minor units, supplied by the caller. ")) + SMDIAISINPUT
{
  reveal Compute(); Prims();
}
lemma Fact20(pp: Opt)
  ensures |Compute(pp).rationale| == 9
  ensures var o := Compute(pp); o.rationale[2] == SNum(o.summary.determined) + U(" account") + SS(o.summary.determined) + U(" across ") + SNum(o.summary.holders) + U(" aggregation group") + SS(o.summary.holders) + U(" and ") + SNum(o.summary.codes) + U(" ownership right and capacity code") + SS(o.summary.codes) + U(" were determined: ") + SNum(o.summary.insured) + U(" minor units insured and ") + SNum(o.summary.uninsured) + U(" uninsured against an aggregated balance of ") + SNum(o.summary.bal) + U(".")
{
  reveal Compute(); Prims();
}
lemma Fact21(pp: Opt)
  ensures |Compute(pp).rationale| == 9
  ensures var o := Compute(pp); o.rationale[3] == SNum(o.summary.fullc) + (if o.summary.fullc == 1 then U(" account is") else U(" accounts are")) + U(" fully insured and ") + SNum(o.summary.uninsc) + U(" hold") + (if o.summary.uninsc == 1 then U("s") else []) + U(" uninsured deposits. Balances combine within an ownership right and capacity for the same holder before an allowance is applied, and a group receives the largest allowance count stated for it rather than the sum across its accounts, so repeating a beneficiary set across accounts never multiplies coverage.")
{
  reveal Compute(); Prims();
}
lemma Fact22(pp: Opt)
  ensures |Compute(pp).rationale| == 9
  ensures var o := Compute(pp); o.rationale[4] == (if o.undet == [] then U("Every supplied account carried the fields needed to calculate its coverage, so the undeterminable population is empty.") else SNum(|o.undet|) + U(" account") + SS(|o.undet|) + U(" could not be calculated and ") + (if |o.undet| == 1 then U("is") else U("are")) + U(" reported individually with the missing field named: ") + SList(o.missing) + U(". Section 370.10 asks for exactly this population, so it is a reported result rather than an error."))
{
  reveal Compute(); Prims(); ListEq(PMs(pp));
}
lemma Witness1()
  ensures var g := MkGroup([Det(U("A"), U("SGL"), U("H"), 30, false, 1), Det(U("B"), U("JNT"), U("H"), 9, false, 1), Det(U("C"), U("SGL"), U("H"), 5, true, 2)], (U("SGL"), U("H")), 10);
    g.count == 2 && g.bal == 35 && g.units == 2 && g.allowance == 20 && g.insured == 20 && g.uninsured == 15 && !g.full && g.pt
{
  var ds := [Det(U("A"), U("SGL"), U("H"), 30, false, 1), Det(U("B"), U("JNT"), U("H"), 9, false, 1), Det(U("C"), U("SGL"), U("H"), 5, true, 2)];
  assert U("JNT")[0] != U("SGL")[0];
  assert Members(ds, (U("SGL"), U("H"))) == [ds[0], ds[2]];
  var ms := Members(ds, (U("SGL"), U("H")));
  assert seq(|ms|, t requires 0 <= t < |ms| => ms[t].bal) == [30, 5];
  assert Sum([30, 5]) == 35;
}
lemma Witness2()
  ensures Triage(0, Some(JObj([(U("ownership_right_and_capacity"), JStr(U(" T "))), (U("balance"), JNum(5.0)), (U("pass_through_eligible"), JBool(true)), (U("insurance_aggregation_key"), JStr(U("H")))])), true)
    == TU(URec(U("ACCOUNT-1"), AText(U("T")), FBC, RBCPT, AnInt(5), false, false, true))
{
  assert U("alternative_recordkeeping")[0] != U("insurance_aggregation_key")[0];
  var r := Some(JObj([(U("ownership_right_and_capacity"), JStr(U(" T "))), (U("balance"), JNum(5.0)), (U("pass_through_eligible"), JBool(true)), (U("insurance_aggregation_key"), JStr(U("H")))]));
  assert U("account_ref") != U("ownership_right_and_capacity") && U("account_ref") != U("balance") && U("account_ref") != U("pass_through_eligible") && U("account_ref") != U("insurance_aggregation_key");
  assert Get(r, U("account_ref")) == None;
  assert U("balance") != U("ownership_right_and_capacity");
  assert Get(r, U("balance")) == Some(JNum(5.0));
  assert Trim(U(" T ")) == U("T") by { assert TrimL(U(" T ")) == U("T "); assert TrimR(U("T ")) == U("T"); }
  assert IntStr(1) == U("1");
  assert U("beneficiary_count") != U("ownership_right_and_capacity") && U("beneficiary_count") != U("balance") && U("beneficiary_count") != U("pass_through_eligible") && U("beneficiary_count") != U("insurance_aggregation_key");
  assert U("exception_flag") != U("ownership_right_and_capacity") && U("exception_flag") != U("balance") && U("exception_flag") != U("pass_through_eligible") && U("exception_flag") != U("insurance_aggregation_key");
  assert U("alternative_recordkeeping") != U("ownership_right_and_capacity") && U("alternative_recordkeeping") != U("balance") && U("alternative_recordkeeping") != U("pass_through_eligible") && U("alternative_recordkeeping") != U("insurance_aggregation_key");
  assert U("per_beneficiary_coverage") != U("ownership_right_and_capacity") && U("per_beneficiary_coverage") != U("balance") && U("per_beneficiary_coverage") != U("pass_through_eligible") && U("per_beneficiary_coverage") != U("insurance_aggregation_key");
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.asOf == SIso(SGet(pp, U("as_of_date"))) && o.inst == SStrOr(SGet(pp, U("institution_ref"))) && o.summary.currency == SStrOr(SGet(pp, U("currency")))
  ensures o.smdia == SAtLeast(SSafe(SGet(pp, U("smdia"))), 0) && o.summary.scale == SAtLeast(SSafe(SGet(pp, U("minor_unit_scale"))), 1)
  ensures o.declared == SBool(SGet(pp, U("covered_institution_declared"))) && o.declCount == SSafe(SGet(pp, U("declared_deposit_account_count")))
  ensures var c := SObj(SGet(pp, U("certification_assertion"))); o.certTest == SBool(SGet(c, U("testing_performed_in_preceding_twelve_months"))) && o.certDate == SIso(SGet(c, U("assertion_date"))) && o.certRole == SStrOr(SGet(c, U("signer_role"))) && (o.certPresent <==> SGet(c, U("testing_performed_in_preceding_twelve_months")).Some?)
  ensures o.undet == SUndets(SRecs(pp), 0, o.smdia.AnInt?)
  ensures |o.groups| == |SFirst(DKeys(SDets(SRecs(pp), 0, o.smdia.AnInt?)), [])| && forall j :: 0 <= j < |o.groups| ==> (o.groups[j].orc, o.groups[j].key) == SFirst(DKeys(SDets(SRecs(pp), 0, o.smdia.AnInt?)), [])[j]
  ensures forall j :: 0 <= j < |o.groups| ==> var m := SSel(SDets(SRecs(pp), 0, o.smdia.AnInt?), (o.groups[j].orc, o.groups[j].key)); o.groups[j].count == |m| && o.groups[j].refs == seq(|m|, t requires 0 <= t < |m| => m[t].ref) && o.groups[j].bal == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].bal)) && (o.groups[j].pt <==> exists t :: 0 <= t < |m| && m[t].pt)
  ensures forall j :: 0 <= j < |o.groups| ==> o.groups[j].units == SMaxU(SSel(SDets(SRecs(pp), 0, o.smdia.AnInt?), (o.groups[j].orc, o.groups[j].key)))
  ensures forall j :: 0 <= j < |o.groups| ==> o.smdia.AnInt? && o.groups[j].allowance == o.smdia.n * o.groups[j].units && o.groups[j].insured == (if o.groups[j].bal < o.groups[j].allowance then o.groups[j].bal else o.groups[j].allowance) && o.groups[j].uninsured == o.groups[j].bal - o.groups[j].insured && (o.groups[j].full <==> o.groups[j].uninsured == 0)
  ensures |o.codes| == |SFirst(GCodes(o.groups), [])| && forall k :: 0 <= k < |o.codes| ==> o.codes[k].code == SFirst(GCodes(o.groups), [])[k]
  ensures forall k :: 0 <= k < |o.codes| ==> var m := SGSel(o.groups, o.codes[k].code); o.codes[k].holders == |m| && o.codes[k].dep == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].count)) && o.codes[k].bal == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].bal)) && o.codes[k].insured == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].insured)) && o.codes[k].uninsured == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].uninsured))
  ensures forall k :: 0 <= k < |o.codes| ==> var m := SGSel(o.groups, o.codes[k].code); o.codes[k].fullc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then m[t].count else 0)) && o.codes[k].uninsc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then 0 else m[t].count)) && o.codes[k].undetc == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if SCode(o.undet[t]) == o.codes[k].code then 1 else 0))
  ensures o.summary.codes == |o.codes| && o.summary.holders == |o.groups| && o.summary.supplied == |SRecs(pp)| && o.summary.undetc == |o.undet|
  ensures o.summary.determined == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].dep)) && o.summary.fullc == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].fullc)) && o.summary.uninsc == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsc))
  ensures o.summary.bal == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].bal)) && o.summary.insured == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].insured)) && o.summary.uninsured == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsured))
  ensures o.summary.insured + o.summary.uninsured == o.summary.bal && forall k :: 0 <= k < |o.codes| ==> o.codes[k].insured + o.codes[k].uninsured == o.codes[k].bal
  ensures |o.missing| == |SFirst(UFields(o.undet), [])| && forall k :: 0 <= k < |o.missing| ==> o.missing[k].field == SFirst(UFields(o.undet), [])[k] && o.missing[k].count == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if o.undet[t].field == o.missing[k].field then 1 else 0))
  ensures |o.rationale| == 9 && o.rationale[5..] == [NORULETABLE, CERTIFICATIONBASIS, COVEREDSTATUSBASIS, BOUNDARY]
  ensures o.rationale[0] == U("Deposit insurance coverage computed for institution reference ") + o.inst + (match o.asOf case NoText => U(" with no as-of date supplied") case AText(d) => U(" as of ") + d) + U(", over ") + SNum(o.summary.supplied) + U(" supplied deposit account record") + SS(o.summary.supplied) + U(".")
  ensures o.rationale[1] == (if o.smdia.NoInt? then U("No standard maximum deposit insurance amount was supplied, so no account could be given an insured amount and every supplied record is reported as undeterminable naming smdia. ") else U("The standard maximum deposit insurance amount applied is ") + SNum(o.smdia.n) + U(" minor units, supplied by the caller. ")) + SMDIAISINPUT
  ensures o.rationale[2] == SNum(o.summary.determined) + U(" account") + SS(o.summary.determined) + U(" across ") + SNum(o.summary.holders) + U(" aggregation group") + SS(o.summary.holders) + U(" and ") + SNum(o.summary.codes) + U(" ownership right and capacity code") + SS(o.summary.codes) + U(" were determined: ") + SNum(o.summary.insured) + U(" minor units insured and ") + SNum(o.summary.uninsured) + U(" uninsured against an aggregated balance of ") + SNum(o.summary.bal) + U(".")
  ensures o.rationale[3] == SNum(o.summary.fullc) + (if o.summary.fullc == 1 then U(" account is") else U(" accounts are")) + U(" fully insured and ") + SNum(o.summary.uninsc) + U(" hold") + (if o.summary.uninsc == 1 then U("s") else []) + U(" uninsured deposits. Balances combine within an ownership right and capacity for the same holder before an allowance is applied, and a group receives the largest allowance count stated for it rather than the sum across its accounts, so repeating a beneficiary set across accounts never multiplies coverage.")
  ensures o.rationale[4] == (if o.undet == [] then U("Every supplied account carried the fields needed to calculate its coverage, so the undeterminable population is empty.") else SNum(|o.undet|) + U(" account") + SS(|o.undet|) + U(" could not be calculated and ") + (if |o.undet| == 1 then U("is") else U("are")) + U(" reported individually with the missing field named: ") + SList(o.missing) + U(". Section 370.10 asks for exactly this population, so it is a reported result rather than an error."))
{
  o := Compute(pp);
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  Fact11(pp);
  Fact12(pp);
  Fact13(pp);
  Fact14(pp);
  Fact15(pp);
  Fact16(pp);
  Fact17(pp);
  Fact18(pp);
  Fact19(pp);
  Fact20(pp);
  Fact21(pp);
  Fact22(pp);
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.asOf == SIso(SGet(pp, U("as_of_date"))) && o.inst == SStrOr(SGet(pp, U("institution_ref"))) && o.summary.currency == SStrOr(SGet(pp, U("currency")));
  assert o.smdia == SAtLeast(SSafe(SGet(pp, U("smdia"))), 0) && o.summary.scale == SAtLeast(SSafe(SGet(pp, U("minor_unit_scale"))), 1);
  assert o.declared == SBool(SGet(pp, U("covered_institution_declared"))) && o.declCount == SSafe(SGet(pp, U("declared_deposit_account_count")));
  assert var c := SObj(SGet(pp, U("certification_assertion"))); o.certTest == SBool(SGet(c, U("testing_performed_in_preceding_twelve_months"))) && o.certDate == SIso(SGet(c, U("assertion_date"))) && o.certRole == SStrOr(SGet(c, U("signer_role"))) && (o.certPresent <==> SGet(c, U("testing_performed_in_preceding_twelve_months")).Some?);
  assert o.undet == SUndets(SRecs(pp), 0, o.smdia.AnInt?);
  assert |o.groups| == |SFirst(DKeys(SDets(SRecs(pp), 0, o.smdia.AnInt?)), [])| && forall j :: 0 <= j < |o.groups| ==> (o.groups[j].orc, o.groups[j].key) == SFirst(DKeys(SDets(SRecs(pp), 0, o.smdia.AnInt?)), [])[j];
  assert forall j :: 0 <= j < |o.groups| ==> var m := SSel(SDets(SRecs(pp), 0, o.smdia.AnInt?), (o.groups[j].orc, o.groups[j].key)); o.groups[j].count == |m| && o.groups[j].refs == seq(|m|, t requires 0 <= t < |m| => m[t].ref) && o.groups[j].bal == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].bal)) && (o.groups[j].pt <==> exists t :: 0 <= t < |m| && m[t].pt);
  assert forall j :: 0 <= j < |o.groups| ==> o.groups[j].units == SMaxU(SSel(SDets(SRecs(pp), 0, o.smdia.AnInt?), (o.groups[j].orc, o.groups[j].key)));
  assert forall j :: 0 <= j < |o.groups| ==> o.smdia.AnInt? && o.groups[j].allowance == o.smdia.n * o.groups[j].units && o.groups[j].insured == (if o.groups[j].bal < o.groups[j].allowance then o.groups[j].bal else o.groups[j].allowance) && o.groups[j].uninsured == o.groups[j].bal - o.groups[j].insured && (o.groups[j].full <==> o.groups[j].uninsured == 0);
  assert |o.codes| == |SFirst(GCodes(o.groups), [])| && forall k :: 0 <= k < |o.codes| ==> o.codes[k].code == SFirst(GCodes(o.groups), [])[k];
  assert forall k :: 0 <= k < |o.codes| ==> var m := SGSel(o.groups, o.codes[k].code); o.codes[k].holders == |m| && o.codes[k].dep == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].count)) && o.codes[k].bal == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].bal)) && o.codes[k].insured == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].insured)) && o.codes[k].uninsured == SSum(seq(|m|, t requires 0 <= t < |m| => m[t].uninsured));
  assert forall k :: 0 <= k < |o.codes| ==> var m := SGSel(o.groups, o.codes[k].code); o.codes[k].fullc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then m[t].count else 0)) && o.codes[k].uninsc == SSum(seq(|m|, t requires 0 <= t < |m| => if m[t].full then 0 else m[t].count)) && o.codes[k].undetc == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if SCode(o.undet[t]) == o.codes[k].code then 1 else 0));
  assert o.summary.codes == |o.codes| && o.summary.holders == |o.groups| && o.summary.supplied == |SRecs(pp)| && o.summary.undetc == |o.undet|;
  assert o.summary.determined == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].dep)) && o.summary.fullc == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].fullc)) && o.summary.uninsc == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsc));
  assert o.summary.bal == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].bal)) && o.summary.insured == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].insured)) && o.summary.uninsured == SSum(seq(|o.codes|, k requires 0 <= k < |o.codes| => o.codes[k].uninsured));
  assert o.summary.insured + o.summary.uninsured == o.summary.bal && forall k :: 0 <= k < |o.codes| ==> o.codes[k].insured + o.codes[k].uninsured == o.codes[k].bal;
  assert |o.missing| == |SFirst(UFields(o.undet), [])| && forall k :: 0 <= k < |o.missing| ==> o.missing[k].field == SFirst(UFields(o.undet), [])[k] && o.missing[k].count == SSum(seq(|o.undet|, t requires 0 <= t < |o.undet| => if o.undet[t].field == o.missing[k].field then 1 else 0));
  assert |o.rationale| == 9 && o.rationale[5..] == [NORULETABLE, CERTIFICATIONBASIS, COVEREDSTATUSBASIS, BOUNDARY];
  assert o.rationale[0] == U("Deposit insurance coverage computed for institution reference ") + o.inst + (match o.asOf case NoText => U(" with no as-of date supplied") case AText(d) => U(" as of ") + d) + U(", over ") + SNum(o.summary.supplied) + U(" supplied deposit account record") + SS(o.summary.supplied) + U(".");
  assert o.rationale[1] == (if o.smdia.NoInt? then U("No standard maximum deposit insurance amount was supplied, so no account could be given an insured amount and every supplied record is reported as undeterminable naming smdia. ") else U("The standard maximum deposit insurance amount applied is ") + SNum(o.smdia.n) + U(" minor units, supplied by the caller. ")) + SMDIAISINPUT;
  assert o.rationale[2] == SNum(o.summary.determined) + U(" account") + SS(o.summary.determined) + U(" across ") + SNum(o.summary.holders) + U(" aggregation group") + SS(o.summary.holders) + U(" and ") + SNum(o.summary.codes) + U(" ownership right and capacity code") + SS(o.summary.codes) + U(" were determined: ") + SNum(o.summary.insured) + U(" minor units insured and ") + SNum(o.summary.uninsured) + U(" uninsured against an aggregated balance of ") + SNum(o.summary.bal) + U(".");
  assert o.rationale[3] == SNum(o.summary.fullc) + (if o.summary.fullc == 1 then U(" account is") else U(" accounts are")) + U(" fully insured and ") + SNum(o.summary.uninsc) + U(" hold") + (if o.summary.uninsc == 1 then U("s") else []) + U(" uninsured deposits. Balances combine within an ownership right and capacity for the same holder before an allowance is applied, and a group receives the largest allowance count stated for it rather than the sum across its accounts, so repeating a beneficiary set across accounts never multiplies coverage.");
  assert o.rationale[4] == (if o.undet == [] then U("Every supplied account carried the fields needed to calculate its coverage, so the undeterminable population is empty.") else SNum(|o.undet|) + U(" account") + SS(|o.undet|) + U(" could not be calculated and ") + (if |o.undet| == 1 then U("is") else U("are")) + U(" reported individually with the missing field named: ") + SList(o.missing) + U(". Section 370.10 asks for exactly this population, so it is a reported result rather than an error."));
}
