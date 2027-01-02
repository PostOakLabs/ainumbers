datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Spec = Spec(id: seq<int>, cls: seq<int>, lbl: seq<int>, typ: seq<int>, dec: seq<int>, shipped: bool, pin: J, sup: Opt<J>, decl: Opt<J>)
// A declaration lookup in the kernel's plain object: an own entry, an entry of the object set as its
// prototype through the key "__proto__", or a property every object inherits.
datatype DV = Undef | Val(j: J) | Inherited

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---------------------------------------------------------------- JSON access
opaque function Look(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Look(o[1..], k) }
function Get(v: J, k: seq<int>): Opt<J> { if v.JObj? then Look(v.o, k) else None }
function G(v: J, k: string): Opt<J> { Get(v, U(k)) }
function ObjJ(v: Opt<J>): J { if v.Some? && v.v.JObj? then v.v else JObj([]) }
function Arr(v: Opt<J>): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
predicate Present(v: Opt<J>) { v.Some? && !v.v.JNull? }
predicate IsS(v: Opt<J>, t: string) { v == Some(JStr(U(t))) }

// ---------------------------------------------------------------- text
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
opaque function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
opaque function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
predicate NES(v: Opt<J>) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
function Str(v: Opt<J>, fb: seq<int>): seq<int> { if NES(v) then Trim(v.v.s) else fb }
function StrN(v: Opt<J>): Opt<seq<int>> { if NES(v) then Some(Trim(v.v.s)) else None }
function OS(x: Opt<seq<int>>): J { if x.Some? then JStr(x.v) else JNull }
predicate Dg(c: int) { 48 <= c <= 57 }
predicate IsoShape(s: seq<int>) { |s| == 10 && Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) && s[4] == 45 && Dg(s[5]) && Dg(s[6]) && s[7] == 45 && Dg(s[8]) && Dg(s[9]) }
predicate Year4(s: seq<int>) { |s| == 4 && Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) }
function IsoN(v: Opt<J>): Opt<seq<int>> { if v.Some? && v.v.JStr? && IsoShape(v.v.s) then Some(v.v.s) else None }
opaque predicate LexLe(a: seq<int>, b: seq<int>) decreases |a| { |a| == 0 || (|b| > 0 && (a[0] < b[0] || (a[0] == b[0] && LexLe(a[1..], b[1..])))) }
opaque function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function NT(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function N(n: int): J { JNum(n as real) }
predicate PrefixOf(p: seq<int>, s: seq<int>) { |p| <= |s| && s[..|p|] == p }
function Pl(n: int, one: string, many: string): seq<int> { if n == 1 then U(one) else U(many) }

// ---------------------------------------------------------------- citations
opaque function YEAR_ONLY(): seq<int> { U("in_force_from is a bare four-digit year, which does not satisfy the pinned citation requirement; a full ISO date is required") }
opaque function NOT_ISO(): seq<int> { U("in_force_from is not a full ISO yyyy-mm-dd date") }
const MAPPED_BY := U("AINumbers SECZ-K-1")
const MAPPED_AT := U("2026-07-31")

function CiteProblems(c: J): seq<seq<int>> {
  var f := StrN(G(c, "in_force_from"));
  (if StrN(G(c, "scheme")).None? then [U("scheme absent")] else [])
  + (if StrN(G(c, "id")).None? then [U("id absent")] else [])
  + (if f.None? then [U("in_force_from absent")]
     else if IsoShape(f.v) then []
     else if Year4(f.v) then [YEAR_ONLY()]
     else [NOT_ISO()])
}
opaque function Rejected(c: J, where: seq<int>): J {
  JObj([(U("where"), JStr(where)), (U("reasons"), JArr(seq(|CiteProblems(c)|, i requires 0 <= i < |CiteProblems(c)| => JStr(CiteProblems(c)[i])))),
        (U("supplied_id"), OS(StrN(G(c, "id")))), (U("supplied_in_force_from"), OS(StrN(G(c, "in_force_from"))))])
}
opaque function Accepted(c: J): J {
  var base := [(U("scheme"), OS(StrN(G(c, "scheme")))), (U("id"), OS(StrN(G(c, "id")))), (U("in_force_from"), OS(StrN(G(c, "in_force_from")))),
               (U("mapped_by"), JStr(Str(G(c, "mapped_by"), MAPPED_BY))), (U("mapped_at"), JStr(Str(G(c, "mapped_at"), MAPPED_AT)))];
  var withUri := base + (if NES(G(c, "uri")) then [(U("uri"), JStr(Trim(G(c, "uri").v.s)))] else []);
  var sup := ObjJ(G(c, "superseded_by"));
  JObj(withUri + (if Present(G(c, "superseded_by")) then
    [(U("superseded_by"), JObj([(U("scheme"), JStr(Str(G(sup, "scheme"), if StrN(G(c, "scheme")).Some? then StrN(G(c, "scheme")).v else []))), (U("id"), JStr(Str(G(sup, "id"), U("UNSTATED")))),
      (U("in_force_from"), OS(IsoN(G(sup, "in_force_from")))), (U("mapped_by"), JStr(Str(G(sup, "mapped_by"), MAPPED_BY))), (U("mapped_at"), JStr(Str(G(sup, "mapped_at"), MAPPED_AT)))]))]
   else []))
}
// validateCitation: the accepted citation (None when rejected) and the rejection entries it adds.
function Validate(raw: Opt<J>, where: seq<int>): (Opt<J>, seq<J>) {
  var c := ObjJ(raw);
  if |CiteProblems(c)| > 0 then (None, [Rejected(c, where)]) else (Some(Accepted(c)), [])
}

// ---------------------------------------------------------------- declarations
predicate InheritedName(k: seq<int>) {
  k in {U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"),
        U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("toLocaleString")}
}
// Own entries (last write wins) and the object last assigned through "__proto__".
opaque function DeclOwn(ds: seq<J>, k: seq<int>): Opt<J> decreases |ds| {
  if |ds| == 0 then None
  else var d := ObjJ(Some(ds[|ds| - 1])); var id := StrN(G(d, "duty_id"));
    if id == Some(k) && k != U("__proto__") then Some(d) else DeclOwn(ds[..|ds| - 1], k)
}
function DeclProto(ds: seq<J>): Opt<J> { DeclOwn'(ds) }
opaque function DeclOwn'(ds: seq<J>): Opt<J> decreases |ds| {
  if |ds| == 0 then None
  else var d := ObjJ(Some(ds[|ds| - 1])); if StrN(G(d, "duty_id")) == Some(U("__proto__")) then Some(d) else DeclOwn'(ds[..|ds| - 1])
}
function DeclLook(ds: seq<J>, k: seq<int>): DV {
  if k == U("__proto__") then (if DeclProto(ds).Some? then Val(DeclProto(ds).v) else Inherited)
  else if DeclOwn(ds, k).Some? then Val(DeclOwn(ds, k).v)
  else if DeclProto(ds).Some? && Get(DeclProto(ds).v, k).Some? then Val(Get(DeclProto(ds).v, k).v)
  else if InheritedName(k) then Inherited
  else Undef
}
function DvObj(d: DV): J { if d.Val? then ObjJ(Some(d.j)) else JObj([]) }

// ---------------------------------------------------------------- accountability records
function IdOf(r: J): Opt<seq<int>> { var idn := G(r, "identity"); if idn.Some? && idn.v.JObj? then StrN(G(idn.v, "id")) else None }
predicate Conformant(r: J) {
  var proof := G(ObjJ(G(r, "audit_signature")), "proof");
  var vm := if proof.Some? && proof.v.JObj? && G(proof.v, "verificationMethod").Some? && G(proof.v, "verificationMethod").v.JStr? then G(proof.v, "verificationMethod").v.s else [];
  proof.Some? && proof.v.JObj? && IdOf(r).Some? && IsS(G(proof.v, "cryptosuite"), "eddsa-jcs-2022") && PrefixOf(IdOf(r).v, vm)
}
predicate AgentNoMandate(r: J) { IsS(G(ObjJ(G(r, "identity")), "actor_type"), "agent") && !Present(G(r, "human_role_mandate")) }
// The kernel's filters, each over a list of records in order.
opaque function ForDuty(rs: seq<J>, id: seq<int>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if StrN(G(rs[0], "duty_id")) == Some(id) then [rs[0]] else []) + ForDuty(rs[1..], id) }
opaque function OfRole(rs: seq<J>, role: seq<int>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if G(rs[0], "role") == Some(JStr(role)) then [rs[0]] else []) + OfRole(rs[1..], role) }
opaque function OfType(rs: seq<J>, t: seq<int>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if G(rs[0], "record_type") == Some(JStr(t)) then [rs[0]] else []) + OfType(rs[1..], t) }
opaque function Conf(rs: seq<J>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if Conformant(rs[0]) then [rs[0]] else []) + Conf(rs[1..]) }
opaque function Agents(rs: seq<J>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if AgentNoMandate(rs[0]) then [rs[0]] else []) + Agents(rs[1..]) }
opaque function Counted(rs: seq<J>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if !AgentNoMandate(rs[0]) then [rs[0]] else []) + Counted(rs[1..]) }
// Distinct identity ids in first-seen order.
opaque function Distinct(rs: seq<J>, seen: seq<seq<int>>): seq<seq<int>> decreases |rs| {
  if |rs| == 0 then seen else var id := IdOf(rs[0]); Distinct(rs[1..], if id.Some? && id.v !in seen then seen + [id.v] else seen)
}
opaque function Common(xs: seq<seq<int>>, ys: seq<seq<int>>): seq<seq<int>> decreases |xs| { if |xs| == 0 then [] else (if xs[0] in ys then [xs[0]] else []) + Common(xs[1..], ys) }
opaque function Finding(code: string, duty: seq<int>, role: seq<int>, id: Opt<seq<int>>, detail: string): J {
  JObj([(U("code"), JStr(U(code))), (U("duty_id"), JStr(duty)), (U("role"), JStr(role)), (U("identity_id"), OS(id)), (U("detail"), JStr(U(detail)))])
}
const AGENT_CODE := "ART5_AGENT_WITHOUT_HUMAN_ROLE_MANDATE"
const SELF_CODE := "ART5_PERFORMER_IS_ALSO_APPROVER"
opaque function AGENT_DETAIL(): string { "An agent identity filed this sign-off and carries no explicit human-role mandate, so under SPEC.md §27.8 it does not satisfy the role. The record is carried and is not counted toward the trail." }
opaque function SELF_DETAIL(): string { "The same identity performed and approved this duty. The records are counted as supplied, and the concentration is reported here rather than resolved by this tool." }
opaque function R_BLOCKED(): seq<int> { U("A rejection record is present for this role on this duty, which blocks the role outright.") }
opaque function R_SAT(): seq<int> { U("At least one signed record names a distinct identity in this role on this duty.") }
opaque function R_UNSIGNED(): seq<int> { U("Sign-off records were supplied for this role but none carries a §16 proof bound to the named identity. An unsigned record is not conformant §27 evidence, so the role is held rather than passed.") }
opaque function R_NONE(): seq<int> { U("No qualifying signed record for this role on this duty. Absent evidence holds; it is never a fall-through pass.") }
const ROLES := [U("performer"), U("approver")]
const APPROVAL := U("approval")
const REJECTION := U("rejection")

datatype RoleR = RoleR(approvals: int, unsigned: int, rejections: int, ids: seq<seq<int>>, sat: bool, reason: seq<int>, finds: seq<J>)
function RoleOf(forDuty: seq<J>, duty: seq<int>, role: seq<int>): RoleR {
  var ofRole := OfRole(forDuty, role);
  var appr := OfType(ofRole, APPROVAL);
  var rej := OfType(ofRole, REJECTION);
  var conf := Conf(appr);
  var bad := Agents(conf);
  var ids := Distinct(Counted(conf), []);
  var blocked := |rej| > 0;
  var sat := |ids| >= 1 && !blocked;
  var unsigned := |appr| - |conf|;
  RoleR(|appr|, unsigned, |rej|, ids, sat,
    if blocked then R_BLOCKED() else if sat then R_SAT() else if unsigned > 0 then R_UNSIGNED() else R_NONE(),
    seq(|bad|, k requires 0 <= k < |bad| => Finding(AGENT_CODE, duty, role, IdOf(bad[k]), AGENT_DETAIL())))
}
datatype TrailR = TrailR(count: int, p: RoleR, a: RoleR, nsat: int, sat: bool, finds: seq<J>)
function Trail(recs: seq<J>, duty: seq<int>): TrailR {
  var forDuty := ForDuty(recs, duty);
  var p := RoleOf(forDuty, duty, ROLES[0]);
  var a := RoleOf(forDuty, duty, ROLES[1]);
  var selfA := Common(p.ids, a.ids);
  TrailR(|forDuty|, p, a, (if p.sat then 1 else 0) + (if a.sat then 1 else 0), p.sat && a.sat,
    p.finds + a.finds + seq(|selfA|, k requires 0 <= k < |selfA| => Finding(SELF_CODE, duty, ROLES[1], Some(selfA[k]), SELF_DETAIL())))
}
function RoleAt(t: TrailR, k: int): RoleR { if k == 0 then t.p else t.a }
opaque function DutySetJ(): J { JObj([(U("duty_set_id"), JStr(U("EU-SECR-ART5-PARAGRAPHS"))), (U("duty_set_label"), JStr(U("The duties stated in Article 5 of Regulation (EU) 2017/2402, as amended by Regulation (EU) 2021/557"))), (U("shipped_duty_count"), JNum(7.0)), (U("exhaustive"), JBool(false)), (U("exhaustiveness_note"), JStr(U("This is the Article 5 paragraph set, not a maintained template or field set, and it is not presented as an exhaustive statement of everything an institutional investor must do. A caller may declare additional duties carrying their own pinned citations."))), (U("field_set_version"), JStr(U("1.0.0")))]) }
opaque function CitationsJ(): J { JObj([(U("art5_1_a_credit_granting"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(1)(a)"))), (U("in_force_from"), JStr(U("2021-04-09"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2021/557/oj")))])), (U("art5_1_c_risk_retention"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(1)(c)"))), (U("in_force_from"), JStr(U("2021-04-09"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2021/557/oj")))])), (U("art5_1_e_disclosure"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(1)(e)"))), (U("in_force_from"), JStr(U("2021-04-09"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2021/557/oj")))])), (U("art5_3_risk_assessment"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(3)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))])), (U("art5_4_ongoing_monitoring"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(4)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))])), (U("art5_4_b_stress_testing"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(4)(b)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))])), (U("art5_4_d_internal_reporting"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(4)(d)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))])), (U("art7_investor_report"), JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 7(1)(e)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))]))]) }
opaque function Txt_override_handling(): seq<int> { U("A §27.5 override is time-boxed and its expiry can only be judged against an instant. This kernel reads no clock, so an override record NEVER satisfies a sign-off here and is reported instead. On expiry an override lapses and the underlying policy reverts; it can never become a silent permanent auto-pass through this surface.") }
opaque function Txt_distinctness_basis(): seq<int> { U("Roles count DISTINCT identity.id (SPEC.md §27.3), never records and never signing keys. One human rotating keys, or signing twice, counts once.") }
opaque function Txt_no_ratio_published(): seq<int> { U("This artifact publishes counts and a named gap list. It deliberately publishes no coverage ratio, no percentage of duties met and no score, because a proportion invites a reader to treat a partial record as partial compliance.") }
opaque function Txt_no_adequacy_claim(): seq<int> { U("Every status recorded here is evidence OF a human act. Nothing here states that the diligence performed was adequate, that a duty was discharged to any supervisor satisfaction, or that any regulator has accepted anything.") }
opaque function Txt_not_a_filing(): seq<int> { U("This is an evidence record assembled for the investor own file. It is not a regulatory filing, it is not submittable to any competent authority, and it does not discharge Article 5.") }
opaque function Txt_note(): seq<int> { U("Deterministic Article 5 due-diligence evidence record for one securitisation position over one stated period. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It records which duties the investor declares performed, the evidence references behind each, what remains outstanding as a named gap list, and the §27 accountability trail naming who signed each off. It performs none of the duties, recomputes no underlying arithmetic, reads no disclosure template, publishes no coverage ratio, and expresses no view on whether the diligence was adequate. It is not a filing and not legal advice.") }
opaque function Shipped(): (r: seq<Spec>)
  ensures |r| == 7 && forall k :: 0 <= k < 7 ==> r[k].shipped
{ [Spec(U("verify_credit_granting_standards"), U("verification_before_holding"), U("Verify that the originator or original lender grants credits on the same sound and well-defined criteria it applies to non-securitised exposures."), U("The originator credit policy, and the investor record of the comparison made against its non-securitised book."), U("The investor investment or credit function that performed the verification. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(1)(a)"))), (U("in_force_from"), JStr(U("2021-04-09"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2021/557/oj")))]), None, None), Spec(U("verify_risk_retention"), U("verification_before_holding"), U("Verify that the originator, sponsor or original lender retains a material net economic interest of not less than 5 percent and discloses it to institutional investors."), U("The retention statement in the transaction documents, the retention holder identity, and the retention form relied on."), U("The investor function that performed the retention verification. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(1)(c)"))), (U("in_force_from"), JStr(U("2021-04-09"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2021/557/oj")))]), None, None), Spec(U("verify_article_7_disclosure"), U("verification_before_holding"), U("Verify that the originator, sponsor or securitisation special purpose entity has made available the information required by Article 7."), U("The reference to where the information was made available, and the investor record of having obtained it. Availability is what is verified; the content of any disclosure template is not assessed here."), U("The investor function that obtained the information. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(1)(e)"))), (U("in_force_from"), JStr(U("2021-04-09"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2021/557/oj")))]), None, None), Spec(U("assess_risk_characteristics"), U("assessment_before_holding"), U("Carry out a due-diligence assessment enabling the risks of the position to be assessed, covering the risk characteristics of the position and of the underlying exposures, and the structural features of the transaction."), U("The written pre-investment assessment, and the source data and structural analysis it rests on."), U("The investor function that carried out the assessment. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(3)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))]), None, None), Spec(U("monitor_ongoing_performance"), U("ongoing_monitoring"), U("Establish written procedures to monitor, on an ongoing basis and for the life of the position, the performance of the position and of the underlying exposures."), U("The written monitoring procedure, and the monitoring output for this period, including any waterfall recomputation performed on the period investor report."), U("The investor function that operates the monitoring procedure. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(4)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))]), None, None), Spec(U("perform_stress_tests"), U("ongoing_monitoring"), U("Perform regular stress tests on the cash flows and collateral values supporting the underlying exposures, proportionate to the risk of the position."), U("The stress test run for this period, its assumptions, and the record of who ran it."), U("The investor risk function that owns the stress testing. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(4)(b)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))]), None, None), Spec(U("report_internally"), U("ongoing_monitoring"), U("Ensure internal reporting to the management body so that material risks arising from the position are known and are managed."), U("The internal report covering this position and period, and the record of it reaching the management body."), U("The investor management body, on the report placed before it. This tool does not decide it."), true, JObj([(U("scheme"), JStr(U("eu-regulation"))), (U("id"), JStr(U("Regulation (EU) 2017/2402 Article 5(4)(d)"))), (U("in_force_from"), JStr(U("2019-01-01"))), (U("mapped_by"), JStr(U("AINumbers SECZ-K-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U("https://eur-lex.europa.eu/eli/reg/2017/2402/oj")))]), None, None)] }
// ---------------------------------------------------------------- duties
opaque function ADD_LABEL(): seq<int> { U("A duty declared by the caller beyond the Article 5 paragraph set shipped with this tool.") }
opaque function INVESTOR_DECIDES(): seq<int> { U("The institutional investor holding the position, from its own records. This tool does not decide it.") }
opaque function JW_DEFAULT(): seq<int> { U("The caller declared that a judgment is required on this duty but did not name what is undetermined. That omission is itself the thing to resolve.") }
opaque function JR_DEFAULT(): seq<int> { U("Not named by the caller. Name the input that would settle the question.") }
datatype St = CitationUnusable | JudgmentRequired | Outstanding | AssertedWithoutEvidence | EvidenceUnsigned | Performed
datatype Src = CallerSupplied | Absent | ShippedPin
opaque function StName(s: St): seq<int> {
  match s
  case CitationUnusable => U("citation_unusable") case JudgmentRequired => U("judgment_required") case Outstanding => U("outstanding")
  case AssertedWithoutEvidence => U("asserted_without_evidence") case EvidenceUnsigned => U("evidence_unsigned") case Performed => U("performed")
}
opaque function SrcName(s: Src): seq<int> { match s case CallerSupplied => U("caller_supplied") case Absent => U("absent") case ShippedPin => U("shipped_pin") }
opaque function Basis(s: St): seq<int> {
  match s
  case CitationUnusable => U("The citation supplied for this duty was rejected, so the duty is carried without a usable pinned provision and is treated as outstanding.")
  case JudgmentRequired => U("The caller declared that this duty turns on a question the facts supplied do not settle. What is undetermined, which input resolves it, and who decides are all named.")
  case Outstanding => U("The investor has not declared this duty performed for this position and period. Absent evidence holds; nothing here treats silence as performance.")
  case AssertedWithoutEvidence => U("The duty is declared performed but no evidence reference was supplied, so the record has nothing behind the assertion.")
  case EvidenceUnsigned => U("The duty is declared performed and evidence is named, but the accountability trail is not satisfied, so no conformant signed record shows who stands behind it.")
  case Performed => U("The duty is declared performed, evidence is named, and a conformant signed record names both a performer and an approver by distinct identity. This records evidence of a human act. It is not a statement that what was done was adequate.")
}
opaque function Missing(s: St): seq<int> {
  match s
  case Outstanding => U("The duty is not declared performed for this position and period.")
  case AssertedWithoutEvidence => U("The duty is declared performed but names no evidence.")
  case EvidenceUnsigned => U("The duty names evidence but no conformant signed record satisfies both required roles.")
  case _ => U("The citation supplied for this duty was rejected, so the duty has no usable pinned provision.")
}
datatype Per = Per(bounds: bool, start: seq<int>, end: seq<int>)
datatype JR = JR(what: seq<int>, resolving: seq<int>, decider: seq<int>, complete: bool)
datatype Duty = Duty(id: seq<int>, position: int, cls: seq<int>, lbl: seq<int>, citation: Opt<J>, source: Src, typ: seq<int>, performed: bool, evidence: seq<J>, jr: Opt<JR>, trail: TrailR, status: St, basis: seq<int>, dec: seq<int>, note: Opt<seq<int>>)
datatype Out = Out(position_ref: seq<int>, deal_ref: seq<int>, investor_ref: seq<int>, plabel: seq<int>, start: Opt<seq<int>>, end: Opt<seq<int>>, bounds: bool, order: bool, duties: seq<Duty>, performed: int, outs: seq<J>, juds: seq<J>, finds: seq<J>, overrides: int, rejected: seq<J>, rationale: seq<seq<int>>)
datatype EvalR = EvalR(d: Duty, rej: seq<J>)

function CitId(c: Opt<J>): J { if c.Some? && G(c.v, "id").Some? then G(c.v, "id").v else JNull }
function EvItem(id: seq<int>, j: int, e: J, p: Per): J {
  var ev := ObjJ(Some(e)); var dated := IsoN(G(ev, "dated"));
  JObj([(U("evidence_ref"), JStr(Str(G(ev, "evidence_ref"), id + U("-EV-") + NT(j + 1)))), (U("evidence_type"), JStr(Str(G(ev, "evidence_type"), U("unstated")))),
    (U("description"), JStr(Str(G(ev, "description"), U("No description supplied.")))), (U("dated"), OS(dated)),
    (U("within_period"), if dated.Some? && p.bounds then JBool(LexLe(p.start, dated.v) && LexLe(dated.v, p.end)) else JNull)])
}
function DeclFor(s: Spec, ds: seq<J>): J { if s.shipped then DvObj(DeclLook(ds, s.id)) else ObjJ(s.decl) }
opaque function Evaluate(s: Spec, i: int, ds: seq<J>, recs: seq<J>, p: Per): EvalR {
  var decl := DeclFor(s, ds);
  var supplied := if Present(G(decl, "citation")) then Validate(G(decl, "citation"), U("duty_declarations[") + s.id + U("].citation")) else (None, []);
  var cit := if supplied.0.Some? then supplied.0 else if s.shipped then Some(s.pin) else s.sup;
  var source := if supplied.0.Some? then CallerSupplied else if cit.None? then Absent else if s.shipped then ShippedPin else CallerSupplied;
  var evs := Arr(G(decl, "evidence"));
  var evidence := seq(|evs|, j requires 0 <= j < |evs| => EvItem(s.id, j, evs[j], p));
  var jrIn := ObjJ(G(decl, "judgment_required"));
  var jrD := Present(G(decl, "judgment_required"));
  var trail := Trail(recs, s.id);
  var performed := G(decl, "performed") == Some(JBool(true));
  var status := if cit.None? then CitationUnusable else if jrD then JudgmentRequired else if !performed then Outstanding
    else if |evidence| == 0 then AssertedWithoutEvidence else if !trail.sat then EvidenceUnsigned else Performed;
  EvalR(Duty(s.id, i + 1, s.cls, s.lbl, cit, source, s.typ, performed, evidence,
    if jrD then Some(JR(Str(G(jrIn, "what_is_undetermined"), JW_DEFAULT()), Str(G(jrIn, "resolving_input"), JR_DEFAULT()), Str(G(jrIn, "decided_by"), s.dec),
      NES(G(jrIn, "what_is_undetermined")) && NES(G(jrIn, "resolving_input")) && NES(G(jrIn, "decided_by")))) else None,
    trail, status, Basis(status), s.dec, StrN(G(decl, "note"))), supplied.1)
}
function AddWhere(k: int): seq<int> { U("additional_duties[") + NT(k) + U("].citation") }
function AddSpec(d0: J, i: int, ds: seq<J>): Spec {
  var d := ObjJ(Some(d0));
  var id := Str(G(d, "duty_id"), U("ADDITIONAL-") + NT(i + 1));
  var dl := DeclLook(ds, id);
  Spec(id, Str(G(d, "duty_class"), U("caller_declared")), Str(G(d, "label"), ADD_LABEL()),
    Str(G(d, "typical_evidence"), U("As declared by the caller.")), Str(G(d, "decided_by"), INVESTOR_DECIDES()), false, JNull,
    Validate(G(d, "citation"), AddWhere(i)).0, Some(if dl != Undef then DvObj(dl) else ObjJ(G(d, "declaration"))))
}
opaque function Flat(xs: seq<seq<J>>): seq<J> decreases |xs| { if |xs| == 0 then [] else xs[0] + Flat(xs[1..]) }
opaque function Sum(xs: seq<int>): int decreases |xs| { if |xs| == 0 then 0 else xs[0] + Sum(xs[1..]) }
predicate Outst(s: St) { s in {Outstanding, AssertedWithoutEvidence, EvidenceUnsigned, CitationUnusable} }
predicate Falsy(pp: Opt<J>) { pp.None? || pp.v.JNull? || pp.v == JBool(false) || pp.v == JNum(0.0) || pp.v == JStr([]) }
function JRWhat(x: Opt<JR>): seq<int> { if x.Some? then x.v.what else [] }
function JRRes(x: Opt<JR>): seq<int> { if x.Some? then x.v.resolving else [] }
function JRDec(x: Opt<JR>): seq<int> { if x.Some? then x.v.decider else [] }

// The parts of the input the computation reads.
function P0(pp: Opt<J>): J { if Falsy(pp) then JObj([]) else pp.v }
function Adds(p0: J): seq<J> { Arr(G(p0, "additional_duties")) }
function AddAt(p0: J, k: int): J requires 0 <= k < |Adds(p0)| { ObjJ(Some(Adds(p0)[k])) }
function DS(p0: J): seq<J> { Arr(G(p0, "duty_declarations")) }
function Recs(p0: J): seq<J> { var r := Arr(G(p0, "accountability_records")); seq(|r|, i requires 0 <= i < |r| => ObjJ(Some(r[i]))) }
function PStart(p0: J): Opt<seq<int>> { IsoN(G(ObjJ(G(p0, "period")), "start_date")) }
function PEnd(p0: J): Opt<seq<int>> { IsoN(G(ObjJ(G(p0, "period")), "end_date")) }
function PerOf(p0: J): Per { Per(PStart(p0).Some? && PEnd(p0).Some?, if PStart(p0).Some? then PStart(p0).v else [], if PEnd(p0).Some? then PEnd(p0).v else []) }
function Specs(p0: J): seq<Spec> { Shipped() + seq(|Adds(p0)|, i requires 0 <= i < |Adds(p0)| => AddSpec(Adds(p0)[i], i, DS(p0))) }
function RS(p0: J): seq<EvalR> { seq(|Specs(p0)|, i requires 0 <= i < |Specs(p0)| => Evaluate(Specs(p0)[i], i, DS(p0), Recs(p0), PerOf(p0))) }

function OutE(d: Duty): seq<J> {
  if Outst(d.status) then [JObj([(U("duty_id"), JStr(d.id)), (U("label"), JStr(d.lbl)), (U("citation_id"), CitId(d.citation)), (U("status"), JStr(StName(d.status))), (U("what_is_missing"), JStr(Missing(d.status))), (U("decided_by"), JStr(d.dec))])] else []
}
function JudE(d: Duty): seq<J> {
  if d.status == JudgmentRequired then [JObj([(U("duty_id"), JStr(d.id)), (U("label"), JStr(d.lbl)), (U("citation_id"), CitId(d.citation)), (U("what_is_undetermined"), JStr(JRWhat(d.jr))), (U("resolving_input"), JStr(JRRes(d.jr))), (U("decided_by"), JStr(JRDec(d.jr)))])] else []
}
opaque function Rationale(pr: seq<int>, dr: seq<int>, ir: seq<int>, pl: seq<int>, st: Opt<seq<int>>, en: Opt<seq<int>>, bounds: bool, order: bool, n: int, adds: int, performed: int, outs: int, juds: int, rej: int, ov: int): seq<seq<int>>
  requires bounds ==> st.Some? && en.Some?
{
  [U("Article 5 due-diligence evidence recorded for position ") + pr + U(" on deal ") + dr + U(", held by investor ") + ir + U(", for period ") + pl
      + (if bounds then U(" running ") + st.v + U(" to ") + en.v else []) + U(".")]
    + (if !bounds then [U("The period is not fully bounded, so no piece of evidence can be placed inside or outside it. Each evidence reference is carried with within_period left null rather than guessed.")]
       else if !order then [U("The declared period start falls after the declared period end. The dates are carried exactly as supplied and are not reordered, because silently repairing a period would change which evidence appears to belong to it.")] else [])
    + [NT(n) + U(" duties are recorded: the 7 Article 5 paragraph duties shipped with this tool, plus ") + NT(adds) + U(" declared by the caller. The shipped set is the Article 5 paragraph set and is never presented as an exhaustive statement of everything an investor must do.")]
    + [NT(performed) + U(" of the ") + NT(n) + U(" duties carry a performance declaration, named evidence, and a signed record naming both a performer and an approver by distinct identity.")]
    + [if outs == 0 then U("No duty is outstanding on the record supplied. That is a statement about what was supplied, not a finding that the investor diligence was adequate.")
       else NT(outs) + U(" ") + Pl(outs, "duty is", "duties are") + U(" outstanding, each named in the gap list with what is missing against it. No proportion or coverage figure is published anywhere in this artifact, because a percentage would invite a reader to treat a partial record as partial compliance.")]
    + (if juds > 0 then [NT(juds) + U(" ") + Pl(juds, "duty turns", "duties turn") + U(" on a question the facts supplied do not settle. Each names what is undetermined, which input resolves it, and who decides, rather than carrying a bare flag.")] else [])
    + (if rej > 0 then [NT(rej) + U(" supplied citation") + Pl(rej, " was", "s were") + U(" rejected for not carrying a full ISO in_force_from date. A bare four-digit year does not pin a provision to a version, so the shipped pinned citation stands where one exists and the duty is carried as unusable where none does.")] else [])
    + (if ov > 0 then [U("Override records were supplied. This kernel reads no clock, so a time-boxed override expiry cannot be judged here. No override satisfies a sign-off through this surface; each is carried and reported.")] else [])
    + [U("Every status here is evidence of a human act. Nothing in this artifact states that the diligence performed was adequate, that any duty was discharged to a supervisor satisfaction, or that any regulator has accepted anything. Those are for the investor and its supervisor."),
       U("No Article 7 disclosure template is read, validated or asserted anywhere in this tool. Where a duty concerns Article 7 information, what is recorded is that the information was obtained, never an assessment of a template field set.")]
}

function FindsOf(ds: seq<Duty>): seq<J> { Flat(seq(|ds|, i requires 0 <= i < |ds| => ds[i].trail.finds)) }
function OutsOf(ds: seq<Duty>): seq<J> { Flat(seq(|ds|, i requires 0 <= i < |ds| => OutE(ds[i]))) }
function JudsOf(ds: seq<Duty>): seq<J> { Flat(seq(|ds|, i requires 0 <= i < |ds| => JudE(ds[i]))) }
function PerfOf(ds: seq<Duty>): int { Sum(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == Performed then 1 else 0)) }
function DutiesOf(rs: seq<EvalR>): seq<Duty> { seq(|rs|, i requires 0 <= i < |rs| => rs[i].d) }
function RejD(rs: seq<EvalR>): seq<J> { Flat(seq(|rs|, i requires 0 <= i < |rs| => rs[i].rej)) }
function RejA(p0: J): seq<J> { Flat(seq(|Adds(p0)|, k requires 0 <= k < |Adds(p0)| => Validate(G(AddAt(p0, k), "citation"), AddWhere(k)).1)) }

opaque function Compute(pp: Opt<J>): Out {
  var p0 := P0(pp);
  var position_ref := Str(G(p0, "position_ref"), U("UNSTATED"));
  var deal_ref := Str(G(p0, "deal_ref"), U("UNSTATED"));
  var investor_ref := Str(G(p0, "investor_ref"), U("UNSTATED"));
  var plabel := Str(G(ObjJ(G(p0, "period")), "label"), Str(G(p0, "period_label"), U("UNSTATED")));
  var st := PStart(p0); var en := PEnd(p0);
  var bounds := st.Some? && en.Some?;
  var order := !bounds || LexLe(st.v, en.v);
  var adds := Adds(p0);
  var ov := |OfType(Recs(p0), U("override"))|;
  var rs := RS(p0);
  var duties := DutiesOf(rs);
  var rejected := RejA(p0) + RejD(rs);
  var finds := FindsOf(duties);
  var outs := OutsOf(duties);
  var juds := JudsOf(duties);
  var performed := PerfOf(duties);
  Out(position_ref, deal_ref, investor_ref, plabel, st, en, bounds, order, duties, performed, outs, juds, finds, ov, rejected,
    Rationale(position_ref, deal_ref, investor_ref, plabel, st, en, bounds, order, |duties|, |adds|, performed, |outs|, |juds|, |rejected|, ov))
}

lemma DutyAt(pp: Opt<J>, i: int)
  requires 0 <= i < 7 + |Adds(P0(pp))|
  ensures var p0 := P0(pp); |Specs(p0)| == 7 + |Adds(p0)| && |Compute(pp).duties| == |Specs(p0)| && Compute(pp).duties[i] == Evaluate(Specs(p0)[i], i, DS(p0), Recs(p0), PerOf(p0)).d && Compute(pp).start == PStart(p0) && Compute(pp).end == PEnd(p0) && Compute(pp).bounds == PerOf(p0).bounds
{
  reveal Compute();
}
// ---------------------------------------------------------------- specification
ghost function DeclOf(pp: Opt<J>, i: int, id: seq<int>): J {
  var p0 := P0(pp); var dl := DeclLook(DS(p0), id);
  if i < 7 || dl != Undef then DvObj(dl) else if i - 7 < |Adds(p0)| then ObjJ(G(AddAt(p0, i - 7), "declaration")) else JObj([])
}

lemma Top(pp: Opt<J>)
  ensures var o := Compute(pp); o.position_ref == Str(G(P0(pp), "position_ref"), U("UNSTATED")) && o.deal_ref == Str(G(P0(pp), "deal_ref"), U("UNSTATED")) && o.investor_ref == Str(G(P0(pp), "investor_ref"), U("UNSTATED"))
  ensures var o := Compute(pp); o.plabel == Str(G(ObjJ(G(P0(pp), "period")), "label"), Str(G(P0(pp), "period_label"), U("UNSTATED"))) && o.start == IsoN(G(ObjJ(G(P0(pp), "period")), "start_date")) && o.end == IsoN(G(ObjJ(G(P0(pp), "period")), "end_date"))
  ensures var o := Compute(pp); o.bounds == (o.start.Some? && o.end.Some?) && o.order == (!o.bounds || LexLe(o.start.v, o.end.v))
  ensures var o := Compute(pp); |o.duties| == 7 + |Adds(P0(pp))|
{
  reveal Compute();
}

lemma Duty1(pp: Opt<J>, i: int)
  requires 0 <= i < 7 + |Adds(P0(pp))|
  ensures |Compute(pp).duties| == 7 + |Adds(P0(pp))|
  ensures var o := Compute(pp); o.bounds == (o.start.Some? && o.end.Some?)
  ensures var o := Compute(pp); o.duties[i].position == i + 1 && o.duties[i].id == (if i < 7 then Shipped()[i].id else Str(G(AddAt(P0(pp), i - 7), "duty_id"), U("ADDITIONAL-") + NT(i - 6)))
  ensures var o := Compute(pp); i < 7 ==> o.duties[i].cls == Shipped()[i].cls && o.duties[i].lbl == Shipped()[i].lbl && o.duties[i].typ == Shipped()[i].typ && o.duties[i].dec == Shipped()[i].dec
  ensures var o := Compute(pp); 7 <= i ==> var a := AddAt(P0(pp), i - 7); o.duties[i].cls == Str(G(a, "duty_class"), U("caller_declared")) && o.duties[i].lbl == Str(G(a, "label"), ADD_LABEL()) && o.duties[i].typ == Str(G(a, "typical_evidence"), U("As declared by the caller.")) && o.duties[i].dec == Str(G(a, "decided_by"), INVESTOR_DECIDES())
{
  DutyAt(pp, i);
  var p0 := P0(pp); var s := Specs(p0)[i];
  reveal Evaluate();
  if i >= 7 { assert s == AddSpec(Adds(p0)[i - 7], i - 7, DS(p0)); } else { assert s == Shipped()[i]; }
  assert DeclFor(s, DS(p0)) == DeclOf(pp, i, s.id);
}

lemma Duty2(pp: Opt<J>, i: int)
  requires 0 <= i < 7 + |Adds(P0(pp))|
  ensures |Compute(pp).duties| == 7 + |Adds(P0(pp))|
  ensures var o := Compute(pp); o.bounds == (o.start.Some? && o.end.Some?)
  ensures var o := Compute(pp); var c := ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")); o.duties[i].citation == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(c)| == 0 then Some(Accepted(c)) else if i < 7 then Some(Shipped()[i].pin) else if |CiteProblems(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))| == 0 then Some(Accepted(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))) else None)
  ensures var o := Compute(pp); o.duties[i].source == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")))| == 0 then CallerSupplied else if o.duties[i].citation.None? then Absent else if i < 7 then ShippedPin else CallerSupplied)
  ensures var o := Compute(pp); o.duties[i].performed == (G(DeclOf(pp, i, o.duties[i].id), "performed") == Some(JBool(true))) && o.duties[i].note == StrN(G(DeclOf(pp, i, o.duties[i].id), "note"))
  ensures var o := Compute(pp); var q := G(DeclOf(pp, i, o.duties[i].id), "judgment_required"); var w := ObjJ(q); o.duties[i].jr == (if Present(q) then Some(JR(Str(G(w, "what_is_undetermined"), JW_DEFAULT()), Str(G(w, "resolving_input"), JR_DEFAULT()), Str(G(w, "decided_by"), o.duties[i].dec), NES(G(w, "what_is_undetermined")) && NES(G(w, "resolving_input")) && NES(G(w, "decided_by")))) else None)
  ensures var o := Compute(pp); o.duties[i].status == (if o.duties[i].citation.None? then CitationUnusable else if o.duties[i].jr.Some? then JudgmentRequired else if !o.duties[i].performed then Outstanding else if |o.duties[i].evidence| == 0 then AssertedWithoutEvidence else if !o.duties[i].trail.sat then EvidenceUnsigned else Performed) && o.duties[i].basis == Basis(o.duties[i].status)
  ensures var o := Compute(pp); var c := ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")); RS(P0(pp))[i].rej == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(c)| > 0 then [Rejected(c, U("duty_declarations[") + o.duties[i].id + U("].citation"))] else [])
{
  DutyAt(pp, i);
  var p0 := P0(pp); var s := Specs(p0)[i];
  reveal Evaluate();
  if i >= 7 { assert s == AddSpec(Adds(p0)[i - 7], i - 7, DS(p0)); } else { assert s == Shipped()[i]; }
  assert DeclFor(s, DS(p0)) == DeclOf(pp, i, s.id);
}

lemma Duty3(pp: Opt<J>, i: int)
  requires 0 <= i < 7 + |Adds(P0(pp))|
  ensures |Compute(pp).duties| == 7 + |Adds(P0(pp))|
  ensures var o := Compute(pp); o.bounds == (o.start.Some? && o.end.Some?)
  ensures var o := Compute(pp); var evs := Arr(G(DeclOf(pp, i, o.duties[i].id), "evidence")); |o.duties[i].evidence| == |evs| && forall j :: 0 <= j < |evs| ==> var ev := ObjJ(Some(evs[j])); var dt := IsoN(G(ev, "dated")); o.duties[i].evidence[j] == JObj([(U("evidence_ref"), JStr(Str(G(ev, "evidence_ref"), o.duties[i].id + U("-EV-") + NT(j + 1)))), (U("evidence_type"), JStr(Str(G(ev, "evidence_type"), U("unstated")))), (U("description"), JStr(Str(G(ev, "description"), U("No description supplied.")))), (U("dated"), OS(dt)), (U("within_period"), if dt.Some? && o.bounds then JBool(LexLe(o.start.v, dt.v) && LexLe(dt.v, o.end.v)) else JNull)])
{
  DutyAt(pp, i);
  var p0 := P0(pp); var s := Specs(p0)[i];
  reveal Evaluate();
  if i >= 7 { assert s == AddSpec(Adds(p0)[i - 7], i - 7, DS(p0)); } else { assert s == Shipped()[i]; }
  assert DeclFor(s, DS(p0)) == DeclOf(pp, i, s.id);
}

lemma Duty4(pp: Opt<J>, i: int)
  requires 0 <= i < 7 + |Adds(P0(pp))|
  ensures |Compute(pp).duties| == 7 + |Adds(P0(pp))|
  ensures var o := Compute(pp); o.bounds == (o.start.Some? && o.end.Some?)
  ensures var o := Compute(pp); o.duties[i].trail.count == |ForDuty(Recs(P0(pp)), o.duties[i].id)| && o.duties[i].trail.nsat == (if o.duties[i].trail.p.sat then 1 else 0) + (if o.duties[i].trail.a.sat then 1 else 0) && o.duties[i].trail.sat == (o.duties[i].trail.nsat == 2)
  ensures var o := Compute(pp); forall k :: 0 <= k < 2 ==> var r := RoleAt(o.duties[i].trail, k); var x := OfRole(ForDuty(Recs(P0(pp)), o.duties[i].id), ROLES[k]); var ap := OfType(x, APPROVAL); r.approvals == |ap| && r.unsigned == |ap| - |Conf(ap)| && r.rejections == |OfType(x, REJECTION)| && r.ids == Distinct(Counted(Conf(ap)), []) && r.finds == seq(|Agents(Conf(ap))|, m requires 0 <= m < |Agents(Conf(ap))| => Finding(AGENT_CODE, o.duties[i].id, ROLES[k], IdOf(Agents(Conf(ap))[m]), AGENT_DETAIL()))
  ensures var o := Compute(pp); forall k :: 0 <= k < 2 ==> var r := RoleAt(o.duties[i].trail, k); r.sat == (|r.ids| >= 1 && r.rejections == 0) && r.reason == (if r.rejections > 0 then R_BLOCKED() else if r.sat then R_SAT() else if r.unsigned > 0 then R_UNSIGNED() else R_NONE())
  ensures var o := Compute(pp); var t := o.duties[i].trail; var both := Common(t.p.ids, t.a.ids); t.finds == t.p.finds + t.a.finds + seq(|both|, m requires 0 <= m < |both| => Finding(SELF_CODE, o.duties[i].id, ROLES[1], Some(both[m]), SELF_DETAIL()))
{
  DutyAt(pp, i);
  var p0 := P0(pp); var s := Specs(p0)[i];
  reveal Evaluate();
  if i >= 7 { assert s == AddSpec(Adds(p0)[i - 7], i - 7, DS(p0)); } else { assert s == Shipped()[i]; }
  assert DeclFor(s, DS(p0)) == DeclOf(pp, i, s.id);
}

lemma Rest(pp: Opt<J>)
  ensures |Compute(pp).duties| == 7 + |Adds(P0(pp))|
  ensures var o := Compute(pp); o.bounds == (o.start.Some? && o.end.Some?) && o.order == (!o.bounds || LexLe(o.start.v, o.end.v))
  ensures var o := Compute(pp); var ds := o.duties; o.finds == Flat(seq(|ds|, i requires 0 <= i < |ds| => ds[i].trail.finds))
  ensures var o := Compute(pp); var ds := o.duties; o.outs == Flat(seq(|ds|, i requires 0 <= i < |ds| => if Outst(ds[i].status) then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("status"), JStr(StName(ds[i].status))), (U("what_is_missing"), JStr(Missing(ds[i].status))), (U("decided_by"), JStr(ds[i].dec))])] else []))
  ensures var o := Compute(pp); var ds := o.duties; o.juds == Flat(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == JudgmentRequired then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("what_is_undetermined"), JStr(JRWhat(ds[i].jr))), (U("resolving_input"), JStr(JRRes(ds[i].jr))), (U("decided_by"), JStr(JRDec(ds[i].jr)))])] else []))
  ensures var o := Compute(pp); var ds := o.duties; o.performed == Sum(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == Performed then 1 else 0)) && o.overrides == |OfType(Recs(P0(pp)), U("override"))|
  ensures var o := Compute(pp); var ds := o.duties; var p0 := P0(pp); o.rejected == Flat(seq(|Adds(p0)|, k requires 0 <= k < |Adds(p0)| => var c := ObjJ(G(AddAt(p0, k), "citation")); if |CiteProblems(c)| > 0 then [Rejected(c, AddWhere(k))] else [])) + Flat(seq(|ds|, i requires 0 <= i < |ds| => var c := ObjJ(G(DeclOf(pp, i, ds[i].id), "citation")); if Present(G(DeclOf(pp, i, ds[i].id), "citation")) && |CiteProblems(c)| > 0 then [Rejected(c, U("duty_declarations[") + ds[i].id + U("].citation"))] else []))
  ensures var o := Compute(pp); o.rationale == Rationale(o.position_ref, o.deal_ref, o.investor_ref, o.plabel, o.start, o.end, o.bounds, o.order, |o.duties|, |Adds(P0(pp))|, o.performed, |o.outs|, |o.juds|, |o.rejected|, o.overrides)
{
  Top(pp);
  var o := Compute(pp); var p0 := P0(pp); var rs := RS(p0);
  forall i | 0 <= i < |o.duties| ensures var c := ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")); RS(P0(pp))[i].rej == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(c)| > 0 then [Rejected(c, U("duty_declarations[") + o.duties[i].id + U("].citation"))] else []) { Duty2(pp, i); }
  reveal Compute();
  assert o.duties == DutiesOf(rs) && o.finds == FindsOf(o.duties) && o.outs == OutsOf(o.duties) && o.juds == JudsOf(o.duties) && o.performed == PerfOf(o.duties) && o.rejected == RejA(p0) + RejD(rs);
  var ds := o.duties;
  assert seq(|ds|, i requires 0 <= i < |ds| => OutE(ds[i])) == seq(|ds|, i requires 0 <= i < |ds| => if Outst(ds[i].status) then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("status"), JStr(StName(ds[i].status))), (U("what_is_missing"), JStr(Missing(ds[i].status))), (U("decided_by"), JStr(ds[i].dec))])] else []);
  assert seq(|ds|, i requires 0 <= i < |ds| => JudE(ds[i])) == seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == JudgmentRequired then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("what_is_undetermined"), JStr(JRWhat(ds[i].jr))), (U("resolving_input"), JStr(JRRes(ds[i].jr))), (U("decided_by"), JStr(JRDec(ds[i].jr)))])] else []);
  assert seq(|Adds(p0)|, k requires 0 <= k < |Adds(p0)| => Validate(G(AddAt(p0, k), "citation"), AddWhere(k)).1) == seq(|Adds(p0)|, k requires 0 <= k < |Adds(p0)| => var c := ObjJ(G(AddAt(p0, k), "citation")); if |CiteProblems(c)| > 0 then [Rejected(c, AddWhere(k))] else []);
  assert seq(|rs|, i requires 0 <= i < |rs| => rs[i].rej) == seq(|ds|, i requires 0 <= i < |ds| => var c := ObjJ(G(DeclOf(pp, i, ds[i].id), "citation")); if Present(G(DeclOf(pp, i, ds[i].id), "citation")) && |CiteProblems(c)| > 0 then [Rejected(c, U("duty_declarations[") + ds[i].id + U("].citation"))] else []);
}

// Witness: with no input every shipped duty is present and the first is outstanding under its shipped pin.
lemma WitnessEmpty()
  ensures Compute(None).position_ref == U("UNSTATED") && |Compute(None).duties| == 7 && Compute(None).overrides == 0
  ensures Compute(None).duties[0].status == Outstanding && Compute(None).duties[0].citation == Some(Shipped()[0].pin) && Compute(None).duties[0].source == ShippedPin
{
  Top(None); Rest(None); Duty2(None, 0); reveal Shipped(), Look(), DeclOwn(), DeclOwn'(), ForDuty(), OfRole(), OfType(), Conf(), Agents(), Counted(), Distinct(), TrimL(), TrimR();
}

// Witness: a start date after the end date gives a bounded period whose order is invalid.
lemma WitnessOrder()
  ensures var o := Compute(Some(JObj([(U("period"), JObj([(U("start_date"), JStr(U("3025-01-01"))), (U("end_date"), JStr(U("2025-01-01")))]))]))); o.bounds && !o.order
{
  reveal Look(), LexLe();
  Top(Some(JObj([(U("period"), JObj([(U("start_date"), JStr(U("3025-01-01"))), (U("end_date"), JStr(U("2025-01-01")))]))])));
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.position_ref == Str(G(P0(pp), "position_ref"), U("UNSTATED")) && o.deal_ref == Str(G(P0(pp), "deal_ref"), U("UNSTATED")) && o.investor_ref == Str(G(P0(pp), "investor_ref"), U("UNSTATED"))
  ensures o.plabel == Str(G(ObjJ(G(P0(pp), "period")), "label"), Str(G(P0(pp), "period_label"), U("UNSTATED"))) && o.start == IsoN(G(ObjJ(G(P0(pp), "period")), "start_date")) && o.end == IsoN(G(ObjJ(G(P0(pp), "period")), "end_date"))
  ensures o.bounds == (o.start.Some? && o.end.Some?) && o.order == (!o.bounds || LexLe(o.start.v, o.end.v))
  ensures |o.duties| == 7 + |Adds(P0(pp))|
  ensures forall i :: 0 <= i < |o.duties| ==> o.duties[i].position == i + 1 && o.duties[i].id == (if i < 7 then Shipped()[i].id else Str(G(AddAt(P0(pp), i - 7), "duty_id"), U("ADDITIONAL-") + NT(i - 6)))
  ensures forall i :: 0 <= i < 7 ==> o.duties[i].cls == Shipped()[i].cls && o.duties[i].lbl == Shipped()[i].lbl && o.duties[i].typ == Shipped()[i].typ && o.duties[i].dec == Shipped()[i].dec
  ensures forall i :: 7 <= i < |o.duties| ==> var a := AddAt(P0(pp), i - 7); o.duties[i].cls == Str(G(a, "duty_class"), U("caller_declared")) && o.duties[i].lbl == Str(G(a, "label"), ADD_LABEL()) && o.duties[i].typ == Str(G(a, "typical_evidence"), U("As declared by the caller.")) && o.duties[i].dec == Str(G(a, "decided_by"), INVESTOR_DECIDES())
  ensures forall i :: 0 <= i < |o.duties| ==> var c := ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")); o.duties[i].citation == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(c)| == 0 then Some(Accepted(c)) else if i < 7 then Some(Shipped()[i].pin) else if |CiteProblems(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))| == 0 then Some(Accepted(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))) else None)
  ensures forall i :: 0 <= i < |o.duties| ==> o.duties[i].source == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")))| == 0 then CallerSupplied else if o.duties[i].citation.None? then Absent else if i < 7 then ShippedPin else CallerSupplied)
  ensures forall i :: 0 <= i < |o.duties| ==> o.duties[i].performed == (G(DeclOf(pp, i, o.duties[i].id), "performed") == Some(JBool(true))) && o.duties[i].note == StrN(G(DeclOf(pp, i, o.duties[i].id), "note"))
  ensures forall i :: 0 <= i < |o.duties| ==> var q := G(DeclOf(pp, i, o.duties[i].id), "judgment_required"); var w := ObjJ(q); o.duties[i].jr == (if Present(q) then Some(JR(Str(G(w, "what_is_undetermined"), JW_DEFAULT()), Str(G(w, "resolving_input"), JR_DEFAULT()), Str(G(w, "decided_by"), o.duties[i].dec), NES(G(w, "what_is_undetermined")) && NES(G(w, "resolving_input")) && NES(G(w, "decided_by")))) else None)
  ensures forall i :: 0 <= i < |o.duties| ==> var evs := Arr(G(DeclOf(pp, i, o.duties[i].id), "evidence")); |o.duties[i].evidence| == |evs| && forall j :: 0 <= j < |evs| ==> var ev := ObjJ(Some(evs[j])); var dt := IsoN(G(ev, "dated")); o.duties[i].evidence[j] == JObj([(U("evidence_ref"), JStr(Str(G(ev, "evidence_ref"), o.duties[i].id + U("-EV-") + NT(j + 1)))), (U("evidence_type"), JStr(Str(G(ev, "evidence_type"), U("unstated")))), (U("description"), JStr(Str(G(ev, "description"), U("No description supplied.")))), (U("dated"), OS(dt)), (U("within_period"), if dt.Some? && o.bounds then JBool(LexLe(o.start.v, dt.v) && LexLe(dt.v, o.end.v)) else JNull)])
  ensures forall i :: 0 <= i < |o.duties| ==> o.duties[i].status == (if o.duties[i].citation.None? then CitationUnusable else if o.duties[i].jr.Some? then JudgmentRequired else if !o.duties[i].performed then Outstanding else if |o.duties[i].evidence| == 0 then AssertedWithoutEvidence else if !o.duties[i].trail.sat then EvidenceUnsigned else Performed) && o.duties[i].basis == Basis(o.duties[i].status)
  ensures forall i :: 0 <= i < |o.duties| ==> o.duties[i].trail.count == |ForDuty(Recs(P0(pp)), o.duties[i].id)| && o.duties[i].trail.nsat == (if o.duties[i].trail.p.sat then 1 else 0) + (if o.duties[i].trail.a.sat then 1 else 0) && o.duties[i].trail.sat == (o.duties[i].trail.nsat == 2)
  ensures forall i, k :: 0 <= i < |o.duties| && 0 <= k < 2 ==> var r := RoleAt(o.duties[i].trail, k); var x := OfRole(ForDuty(Recs(P0(pp)), o.duties[i].id), ROLES[k]); var ap := OfType(x, APPROVAL); r.approvals == |ap| && r.unsigned == |ap| - |Conf(ap)| && r.rejections == |OfType(x, REJECTION)| && r.ids == Distinct(Counted(Conf(ap)), []) && r.finds == seq(|Agents(Conf(ap))|, m requires 0 <= m < |Agents(Conf(ap))| => Finding(AGENT_CODE, o.duties[i].id, ROLES[k], IdOf(Agents(Conf(ap))[m]), AGENT_DETAIL()))
  ensures forall i, k :: 0 <= i < |o.duties| && 0 <= k < 2 ==> var r := RoleAt(o.duties[i].trail, k); r.sat == (|r.ids| >= 1 && r.rejections == 0) && r.reason == (if r.rejections > 0 then R_BLOCKED() else if r.sat then R_SAT() else if r.unsigned > 0 then R_UNSIGNED() else R_NONE())
  ensures forall i :: 0 <= i < |o.duties| ==> var t := o.duties[i].trail; var both := Common(t.p.ids, t.a.ids); t.finds == t.p.finds + t.a.finds + seq(|both|, m requires 0 <= m < |both| => Finding(SELF_CODE, o.duties[i].id, ROLES[1], Some(both[m]), SELF_DETAIL()))
  ensures var ds := o.duties; o.finds == Flat(seq(|ds|, i requires 0 <= i < |ds| => ds[i].trail.finds))
  ensures var ds := o.duties; o.outs == Flat(seq(|ds|, i requires 0 <= i < |ds| => if Outst(ds[i].status) then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("status"), JStr(StName(ds[i].status))), (U("what_is_missing"), JStr(Missing(ds[i].status))), (U("decided_by"), JStr(ds[i].dec))])] else []))
  ensures var ds := o.duties; o.juds == Flat(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == JudgmentRequired then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("what_is_undetermined"), JStr(JRWhat(ds[i].jr))), (U("resolving_input"), JStr(JRRes(ds[i].jr))), (U("decided_by"), JStr(JRDec(ds[i].jr)))])] else []))
  ensures var ds := o.duties; o.performed == Sum(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == Performed then 1 else 0)) && o.overrides == |OfType(Recs(P0(pp)), U("override"))|
  ensures var ds := o.duties; var p0 := P0(pp); o.rejected == Flat(seq(|Adds(p0)|, k requires 0 <= k < |Adds(p0)| => var c := ObjJ(G(AddAt(p0, k), "citation")); if |CiteProblems(c)| > 0 then [Rejected(c, AddWhere(k))] else [])) + Flat(seq(|ds|, i requires 0 <= i < |ds| => var c := ObjJ(G(DeclOf(pp, i, ds[i].id), "citation")); if Present(G(DeclOf(pp, i, ds[i].id), "citation")) && |CiteProblems(c)| > 0 then [Rejected(c, U("duty_declarations[") + ds[i].id + U("].citation"))] else []))
  ensures o.rationale == Rationale(o.position_ref, o.deal_ref, o.investor_ref, o.plabel, o.start, o.end, o.bounds, o.order, |o.duties|, |Adds(P0(pp))|, o.performed, |o.outs|, |o.juds|, |o.rejected|, o.overrides)
{
  o := Compute(pp);
  Top(pp);
  Rest(pp);
  forall i | 0 <= i < |o.duties| ensures o.duties[i].position == i + 1 && o.duties[i].id == (if i < 7 then Shipped()[i].id else Str(G(AddAt(P0(pp), i - 7), "duty_id"), U("ADDITIONAL-") + NT(i - 6))) { Duty1(pp, i); }
  forall i | 0 <= i < 7 ensures o.duties[i].cls == Shipped()[i].cls && o.duties[i].lbl == Shipped()[i].lbl && o.duties[i].typ == Shipped()[i].typ && o.duties[i].dec == Shipped()[i].dec { Duty1(pp, i); }
  forall i | 7 <= i < |o.duties| ensures var a := AddAt(P0(pp), i - 7); o.duties[i].cls == Str(G(a, "duty_class"), U("caller_declared")) && o.duties[i].lbl == Str(G(a, "label"), ADD_LABEL()) && o.duties[i].typ == Str(G(a, "typical_evidence"), U("As declared by the caller.")) && o.duties[i].dec == Str(G(a, "decided_by"), INVESTOR_DECIDES()) { Duty1(pp, i); }
  forall i | 0 <= i < |o.duties| ensures var c := ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")); o.duties[i].citation == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(c)| == 0 then Some(Accepted(c)) else if i < 7 then Some(Shipped()[i].pin) else if |CiteProblems(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))| == 0 then Some(Accepted(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))) else None) { Duty2(pp, i); }
  forall i | 0 <= i < |o.duties| ensures o.duties[i].source == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")))| == 0 then CallerSupplied else if o.duties[i].citation.None? then Absent else if i < 7 then ShippedPin else CallerSupplied) { Duty2(pp, i); }
  forall i | 0 <= i < |o.duties| ensures o.duties[i].performed == (G(DeclOf(pp, i, o.duties[i].id), "performed") == Some(JBool(true))) && o.duties[i].note == StrN(G(DeclOf(pp, i, o.duties[i].id), "note")) { Duty2(pp, i); }
  forall i | 0 <= i < |o.duties| ensures var q := G(DeclOf(pp, i, o.duties[i].id), "judgment_required"); var w := ObjJ(q); o.duties[i].jr == (if Present(q) then Some(JR(Str(G(w, "what_is_undetermined"), JW_DEFAULT()), Str(G(w, "resolving_input"), JR_DEFAULT()), Str(G(w, "decided_by"), o.duties[i].dec), NES(G(w, "what_is_undetermined")) && NES(G(w, "resolving_input")) && NES(G(w, "decided_by")))) else None) { Duty2(pp, i); }
  forall i | 0 <= i < |o.duties| ensures var evs := Arr(G(DeclOf(pp, i, o.duties[i].id), "evidence")); |o.duties[i].evidence| == |evs| && forall j :: 0 <= j < |evs| ==> var ev := ObjJ(Some(evs[j])); var dt := IsoN(G(ev, "dated")); o.duties[i].evidence[j] == JObj([(U("evidence_ref"), JStr(Str(G(ev, "evidence_ref"), o.duties[i].id + U("-EV-") + NT(j + 1)))), (U("evidence_type"), JStr(Str(G(ev, "evidence_type"), U("unstated")))), (U("description"), JStr(Str(G(ev, "description"), U("No description supplied.")))), (U("dated"), OS(dt)), (U("within_period"), if dt.Some? && o.bounds then JBool(LexLe(o.start.v, dt.v) && LexLe(dt.v, o.end.v)) else JNull)]) { Duty3(pp, i); }
  forall i | 0 <= i < |o.duties| ensures o.duties[i].status == (if o.duties[i].citation.None? then CitationUnusable else if o.duties[i].jr.Some? then JudgmentRequired else if !o.duties[i].performed then Outstanding else if |o.duties[i].evidence| == 0 then AssertedWithoutEvidence else if !o.duties[i].trail.sat then EvidenceUnsigned else Performed) && o.duties[i].basis == Basis(o.duties[i].status) { Duty2(pp, i); }
  forall i | 0 <= i < |o.duties| ensures o.duties[i].trail.count == |ForDuty(Recs(P0(pp)), o.duties[i].id)| && o.duties[i].trail.nsat == (if o.duties[i].trail.p.sat then 1 else 0) + (if o.duties[i].trail.a.sat then 1 else 0) && o.duties[i].trail.sat == (o.duties[i].trail.nsat == 2) { Duty4(pp, i); }
  forall i, k | 0 <= i < |o.duties| && 0 <= k < 2 ensures var r := RoleAt(o.duties[i].trail, k); var x := OfRole(ForDuty(Recs(P0(pp)), o.duties[i].id), ROLES[k]); var ap := OfType(x, APPROVAL); r.approvals == |ap| && r.unsigned == |ap| - |Conf(ap)| && r.rejections == |OfType(x, REJECTION)| && r.ids == Distinct(Counted(Conf(ap)), []) && r.finds == seq(|Agents(Conf(ap))|, m requires 0 <= m < |Agents(Conf(ap))| => Finding(AGENT_CODE, o.duties[i].id, ROLES[k], IdOf(Agents(Conf(ap))[m]), AGENT_DETAIL())) { Duty4(pp, i); }
  forall i, k | 0 <= i < |o.duties| && 0 <= k < 2 ensures var r := RoleAt(o.duties[i].trail, k); r.sat == (|r.ids| >= 1 && r.rejections == 0) && r.reason == (if r.rejections > 0 then R_BLOCKED() else if r.sat then R_SAT() else if r.unsigned > 0 then R_UNSIGNED() else R_NONE()) { Duty4(pp, i); }
  forall i | 0 <= i < |o.duties| ensures var t := o.duties[i].trail; var both := Common(t.p.ids, t.a.ids); t.finds == t.p.finds + t.a.finds + seq(|both|, m requires 0 <= m < |both| => Finding(SELF_CODE, o.duties[i].id, ROLES[1], Some(both[m]), SELF_DETAIL())) { Duty4(pp, i); }
}

method AssertSpec(pp: Opt<J>)
{
  var o := TwinCompute(pp);
  assert o.position_ref == Str(G(P0(pp), "position_ref"), U("UNSTATED")) && o.deal_ref == Str(G(P0(pp), "deal_ref"), U("UNSTATED")) && o.investor_ref == Str(G(P0(pp), "investor_ref"), U("UNSTATED"));
  assert o.plabel == Str(G(ObjJ(G(P0(pp), "period")), "label"), Str(G(P0(pp), "period_label"), U("UNSTATED"))) && o.start == IsoN(G(ObjJ(G(P0(pp), "period")), "start_date")) && o.end == IsoN(G(ObjJ(G(P0(pp), "period")), "end_date"));
  assert o.bounds == (o.start.Some? && o.end.Some?) && o.order == (!o.bounds || LexLe(o.start.v, o.end.v));
  assert |o.duties| == 7 + |Adds(P0(pp))|;
  assert forall i :: 0 <= i < |o.duties| ==> o.duties[i].position == i + 1 && o.duties[i].id == (if i < 7 then Shipped()[i].id else Str(G(AddAt(P0(pp), i - 7), "duty_id"), U("ADDITIONAL-") + NT(i - 6)));
  assert forall i :: 0 <= i < 7 ==> o.duties[i].cls == Shipped()[i].cls && o.duties[i].lbl == Shipped()[i].lbl && o.duties[i].typ == Shipped()[i].typ && o.duties[i].dec == Shipped()[i].dec;
  assert forall i :: 7 <= i < |o.duties| ==> var a := AddAt(P0(pp), i - 7); o.duties[i].cls == Str(G(a, "duty_class"), U("caller_declared")) && o.duties[i].lbl == Str(G(a, "label"), ADD_LABEL()) && o.duties[i].typ == Str(G(a, "typical_evidence"), U("As declared by the caller.")) && o.duties[i].dec == Str(G(a, "decided_by"), INVESTOR_DECIDES());
  assert forall i :: 0 <= i < |o.duties| ==> var c := ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")); o.duties[i].citation == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(c)| == 0 then Some(Accepted(c)) else if i < 7 then Some(Shipped()[i].pin) else if |CiteProblems(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))| == 0 then Some(Accepted(ObjJ(G(AddAt(P0(pp), i - 7), "citation")))) else None);
  assert forall i :: 0 <= i < |o.duties| ==> o.duties[i].source == (if Present(G(DeclOf(pp, i, o.duties[i].id), "citation")) && |CiteProblems(ObjJ(G(DeclOf(pp, i, o.duties[i].id), "citation")))| == 0 then CallerSupplied else if o.duties[i].citation.None? then Absent else if i < 7 then ShippedPin else CallerSupplied);
  assert forall i :: 0 <= i < |o.duties| ==> o.duties[i].performed == (G(DeclOf(pp, i, o.duties[i].id), "performed") == Some(JBool(true))) && o.duties[i].note == StrN(G(DeclOf(pp, i, o.duties[i].id), "note"));
  assert forall i :: 0 <= i < |o.duties| ==> var q := G(DeclOf(pp, i, o.duties[i].id), "judgment_required"); var w := ObjJ(q); o.duties[i].jr == (if Present(q) then Some(JR(Str(G(w, "what_is_undetermined"), JW_DEFAULT()), Str(G(w, "resolving_input"), JR_DEFAULT()), Str(G(w, "decided_by"), o.duties[i].dec), NES(G(w, "what_is_undetermined")) && NES(G(w, "resolving_input")) && NES(G(w, "decided_by")))) else None);
  assert forall i :: 0 <= i < |o.duties| ==> var evs := Arr(G(DeclOf(pp, i, o.duties[i].id), "evidence")); |o.duties[i].evidence| == |evs| && forall j :: 0 <= j < |evs| ==> var ev := ObjJ(Some(evs[j])); var dt := IsoN(G(ev, "dated")); o.duties[i].evidence[j] == JObj([(U("evidence_ref"), JStr(Str(G(ev, "evidence_ref"), o.duties[i].id + U("-EV-") + NT(j + 1)))), (U("evidence_type"), JStr(Str(G(ev, "evidence_type"), U("unstated")))), (U("description"), JStr(Str(G(ev, "description"), U("No description supplied.")))), (U("dated"), OS(dt)), (U("within_period"), if dt.Some? && o.bounds then JBool(LexLe(o.start.v, dt.v) && LexLe(dt.v, o.end.v)) else JNull)]);
  assert forall i :: 0 <= i < |o.duties| ==> o.duties[i].status == (if o.duties[i].citation.None? then CitationUnusable else if o.duties[i].jr.Some? then JudgmentRequired else if !o.duties[i].performed then Outstanding else if |o.duties[i].evidence| == 0 then AssertedWithoutEvidence else if !o.duties[i].trail.sat then EvidenceUnsigned else Performed) && o.duties[i].basis == Basis(o.duties[i].status);
  assert forall i :: 0 <= i < |o.duties| ==> o.duties[i].trail.count == |ForDuty(Recs(P0(pp)), o.duties[i].id)| && o.duties[i].trail.nsat == (if o.duties[i].trail.p.sat then 1 else 0) + (if o.duties[i].trail.a.sat then 1 else 0) && o.duties[i].trail.sat == (o.duties[i].trail.nsat == 2);
  assert forall i, k :: 0 <= i < |o.duties| && 0 <= k < 2 ==> var r := RoleAt(o.duties[i].trail, k); var x := OfRole(ForDuty(Recs(P0(pp)), o.duties[i].id), ROLES[k]); var ap := OfType(x, APPROVAL); r.approvals == |ap| && r.unsigned == |ap| - |Conf(ap)| && r.rejections == |OfType(x, REJECTION)| && r.ids == Distinct(Counted(Conf(ap)), []) && r.finds == seq(|Agents(Conf(ap))|, m requires 0 <= m < |Agents(Conf(ap))| => Finding(AGENT_CODE, o.duties[i].id, ROLES[k], IdOf(Agents(Conf(ap))[m]), AGENT_DETAIL()));
  assert forall i, k :: 0 <= i < |o.duties| && 0 <= k < 2 ==> var r := RoleAt(o.duties[i].trail, k); r.sat == (|r.ids| >= 1 && r.rejections == 0) && r.reason == (if r.rejections > 0 then R_BLOCKED() else if r.sat then R_SAT() else if r.unsigned > 0 then R_UNSIGNED() else R_NONE());
  assert forall i :: 0 <= i < |o.duties| ==> var t := o.duties[i].trail; var both := Common(t.p.ids, t.a.ids); t.finds == t.p.finds + t.a.finds + seq(|both|, m requires 0 <= m < |both| => Finding(SELF_CODE, o.duties[i].id, ROLES[1], Some(both[m]), SELF_DETAIL()));
  assert var ds := o.duties; o.finds == Flat(seq(|ds|, i requires 0 <= i < |ds| => ds[i].trail.finds));
  assert var ds := o.duties; o.outs == Flat(seq(|ds|, i requires 0 <= i < |ds| => if Outst(ds[i].status) then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("status"), JStr(StName(ds[i].status))), (U("what_is_missing"), JStr(Missing(ds[i].status))), (U("decided_by"), JStr(ds[i].dec))])] else []));
  assert var ds := o.duties; o.juds == Flat(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == JudgmentRequired then [JObj([(U("duty_id"), JStr(ds[i].id)), (U("label"), JStr(ds[i].lbl)), (U("citation_id"), CitId(ds[i].citation)), (U("what_is_undetermined"), JStr(JRWhat(ds[i].jr))), (U("resolving_input"), JStr(JRRes(ds[i].jr))), (U("decided_by"), JStr(JRDec(ds[i].jr)))])] else []));
  assert var ds := o.duties; o.performed == Sum(seq(|ds|, i requires 0 <= i < |ds| => if ds[i].status == Performed then 1 else 0)) && o.overrides == |OfType(Recs(P0(pp)), U("override"))|;
  assert var ds := o.duties; var p0 := P0(pp); o.rejected == Flat(seq(|Adds(p0)|, k requires 0 <= k < |Adds(p0)| => var c := ObjJ(G(AddAt(p0, k), "citation")); if |CiteProblems(c)| > 0 then [Rejected(c, AddWhere(k))] else [])) + Flat(seq(|ds|, i requires 0 <= i < |ds| => var c := ObjJ(G(DeclOf(pp, i, ds[i].id), "citation")); if Present(G(DeclOf(pp, i, ds[i].id), "citation")) && |CiteProblems(c)| > 0 then [Rejected(c, U("duty_declarations[") + ds[i].id + U("].citation"))] else []));
  assert o.rationale == Rationale(o.position_ref, o.deal_ref, o.investor_ref, o.plabel, o.start, o.end, o.bounds, o.order, |o.duties|, |Adds(P0(pp))|, o.performed, |o.outs|, |o.juds|, |o.rejected|, o.overrides);
}
