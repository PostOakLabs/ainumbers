// 785-qr-golive-readiness -- exact-integer Dafny model.
// QR scheme pilot/production/cross-border (and gov_payment_programme) go-live
// readiness assessor: weighted blocking + advisory gates with a Level One
// principles checklist. No real numbers, no escape hatches.

const DEFAULT_PROFILE := "qr_scheme"
const GOV_PROFILE := "gov_payment_programme"
const GO_THRESHOLD_BP := 9750
const WEIGHT_MIN_BP := 0
const WEIGHT_MAX_BP := 5000
const WEIGHT_SUM_BP := 10000
const UAT_COUNT_MAX := 1000000
const PRINCIPLES_MAX := 1000

// ---------- output datatypes ----------

datatype OptStr = ONone | OSome(value: string)
datatype OptInt = INone | ISome(value: int)

datatype BF = BF(gate_id: string, category: string, evidence_ref: OptStr)
datatype Condition = Condition(gate_id: string, category: string, status: string, kind: string, evidence_ref: OptStr)
datatype Principle = Principle(principle_id: string, status: string)

datatype Output = Output(
  refusal: bool,
  reason: string,
  verdict: OptStr,
  score_bp: OptInt,
  go_threshold_bp: int,
  phase: OptStr,
  blocking_failures: seq<BF>,
  conditions: seq<Condition>,
  principles_summary: seq<Principle>,
  warn_count: int,
  phase_next: OptStr,
  profile: OptStr
)

// ---------- input datatypes (type conversion happens in twin-driver.js) ----------

datatype EvTag = EAbsent | EPresent(s: string) | EInvalid
datatype GateIn = GateOk(gate_id: string, status: string, ev: EvTag) | GateBad
datatype WVal = WInt(n: int) | WOther
datatype WEntry = WEntry(key: string, val: WVal)
datatype WeightsIn = WAbsent | WInvalid | WMap(entries: seq<WEntry>)
datatype JVal = JNum(n: int) | JBad
datatype UatIn = UAbsent | UInvalid | UObj(has_mandatory: bool, mandatory: JVal, has_passed: bool, passed: JVal, has_open: bool, open_sev1: JVal)
datatype PrincIn = PValid(principle_id: string, status: string) | PInvalid
datatype PrinciplesIn = PAbsent | PInvalidList | PList(items: seq<PrincIn>)
datatype RawIn = RawIn(profile: string, phase: string, gates: seq<GateIn>, weights: WeightsIn, uat: UatIn, principles: PrinciplesIn)

// ---------- internal datatypes ----------

datatype Gate = Gate(gate_id: string, category: string, weight: nat, blocking: seq<string>)
datatype OptW = WNone | WSome(v: WVal)
datatype GateEntry = GE(gate_id: string, status: string, evidence_ref: OptStr)
datatype OptEntry = ENone | ESome(e: GateEntry)
datatype Resolved = Resolved(gate_id: string, category: string, status: string, blocking: bool, weight_bp: nat, evidence_ref: OptStr)
datatype WeightResult = WeightRefused(reason: string) | WeightOk(weights: seq<nat>)
datatype GateCollect = GRefused(reason: string) | GAccepted(entries: seq<GateEntry>)
datatype UatCheck = UatRefused | UatOk(failed: bool)
datatype PrincCheck = PrRefused(reason: string) | PrOk(summary: seq<Principle>)

// ---------- integer formatting ----------

function DigitChar(d: int): char {
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

function {:fuel 8} NatToString(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToString(n / 10) + [DigitChar(n % 10)]
}

// ---------- catalogue ----------

function QrCatalogue(): seq<Gate> {
  [
    Gate("participant_certification", "certification", 2000, ["pilot", "production", "cross_border"]),
    Gate("uat_completion", "UAT", 2000, ["pilot", "production", "cross_border"]),
    Gate("config_signoff", "configuration sign-off", 1000, ["pilot", "production", "cross_border"]),
    Gate("operating_procedures", "operating procedures", 1500, ["pilot", "production", "cross_border"]),
    Gate("support_cover", "incident and support cover", 1500, ["pilot", "production", "cross_border"]),
    Gate("communications", "communications", 1000, ["production", "cross_border"]),
    Gate("link_agreements", "cross-border link agreements", 1000, ["cross_border"])
  ]
}

function GovCatalogue(): seq<Gate> {
  [
    Gate("sit_exit", "SIT exit", 1000, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("uat_exit", "UAT exit", 1500, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("security_pci_scope", "security review: PCI-DSS scope", 1000, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("security_rbac", "security review: role-based access", 1000, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("security_mfa", "security review: MFA", 800, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("security_audit_trail", "security review: audit trail", 700, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("data_migration", "data migration complete", 1000, ["agency_wave", "full_rollout"]),
    Gate("reconciliation_parallel_run", "reconciliation parallel run", 1000, ["agency_wave", "full_rollout"]),
    Gate("training_change_management", "training and change management", 800, []),
    Gate("support_incident_cover", "support and incident cover", 700, ["agency_pilot", "agency_wave", "full_rollout"]),
    Gate("agency_signoff", "agency sign-off", 500, ["agency_pilot", "agency_wave", "full_rollout"])
  ]
}

function Catalogue(profile: string): seq<Gate> {
  if profile == GOV_PROFILE then GovCatalogue() else QrCatalogue()
}

function Phases(profile: string): seq<string> {
  if profile == GOV_PROFILE then ["agency_pilot", "agency_wave", "full_rollout"]
  else ["pilot", "production", "cross_border"]
}

function PhasesText(profile: string): string {
  if profile == GOV_PROFILE then "agency_pilot, agency_wave, full_rollout"
  else "pilot, production, cross_border"
}

function UatGate(profile: string): string {
  if profile == GOV_PROFILE then "uat_exit" else "uat_completion"
}

function PhaseNextOf(profile: string, phase: string): OptStr {
  if profile == GOV_PROFILE then
    (if phase == "agency_pilot" then OSome("agency_wave")
     else if phase == "agency_wave" then OSome("full_rollout")
     else ONone)
  else
    (if phase == "pilot" then OSome("production")
     else if phase == "production" then OSome("cross_border")
     else ONone)
}

// ---------- small predicates ----------

function IsStatus(s: string): bool {
  s == "met" || s == "partially_met" || s == "not_met" || s == "not_applicable"
}

function IsPrincipleId(s: string): bool {
  s == "instant_payment" || s == "interoperable" || s == "pay_everywhere"
    || s == "inclusive_governance" || s == "low_fees" || s == "safe_payments"
    || s == "shared_capabilities"
}

function Factor2(s: string): nat {
  if s == "met" then 2
  else if s == "partially_met" then 1
  else 0
}

function MemberStr(s: string, xs: seq<string>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0] == s then true
  else MemberStr(s, xs[1..])
}

function HasGate(cat: seq<Gate>, id: string): bool
  decreases |cat|
{
  if |cat| == 0 then false
  else if cat[0].gate_id == id then true
  else HasGate(cat[1..], id)
}

function HasEntry(es: seq<GateEntry>, id: string): bool
  decreases |es|
{
  if |es| == 0 then false
  else if es[0].gate_id == id then true
  else HasEntry(es[1..], id)
}

// ---------- weights resolution ----------

function {:fuel 20} LookupW(es: seq<WEntry>, id: string): OptW
  decreases |es|
{
  if |es| == 0 then WNone
  else if es[0].key == id then WSome(es[0].val)
  else LookupW(es[1..], id)
}

function {:fuel 20} ResolveWeightsAux(cat: seq<Gate>, es: seq<WEntry>, i: nat, acc: seq<nat>, sum: nat): WeightResult
  requires i <= |cat|
  decreases |cat| - i
  ensures match ResolveWeightsAux(cat, es, i, acc, sum) case WeightOk(ws) => |ws| == |acc| + (|cat| - i) case WeightRefused(_) => true
{
  if i == |cat| then
    (if sum == WEIGHT_SUM_BP then WeightOk(acc)
     else WeightRefused("applicable gate weights must sum to 10000 bp, got " + NatToString(sum)))
  else
    var g := cat[i];
    var w := LookupW(es, g.gate_id);
    match w
    case WNone =>
      ResolveWeightsAux(cat, es, i + 1, acc + [g.weight], sum + g.weight)
    case WSome(v) =>
      match v
      case WInt(n) =>
        (if n < WEIGHT_MIN_BP || n > WEIGHT_MAX_BP then
           WeightRefused("weight for " + g.gate_id + " outside pinned bounds [0, 5000] bp")
         else
           ResolveWeightsAux(cat, es, i + 1, acc + [n as nat], sum + (n as nat)))
      case WOther =>
        WeightRefused("weight for " + g.gate_id + " outside pinned bounds [0, 5000] bp")
}

function {:opaque} ResolveWeights(cat: seq<Gate>, w: WeightsIn): WeightResult
  ensures match ResolveWeights(cat, w) case WeightOk(ws) => |ws| == |cat| case WeightRefused(_) => true
{
  match w
  case WAbsent => ResolveWeightsAux(cat, [], 0, [], 0)
  case WInvalid => WeightRefused("weights must be an object of {gate_id: weight_bp}")
  case WMap(es) => ResolveWeightsAux(cat, es, 0, [], 0)
}

// ---------- gates validation ----------

function EvReason(gid: string, ev: EvTag): OptStr {
  match ev
  case EAbsent => ONone
  case EPresent(_) => ONone
  case EInvalid => OSome("evidence_ref for " + gid + " must be a string when present")
}

function EvOpt(ev: EvTag): OptStr {
  match ev
  case EPresent(s) => OSome(s)
  case EAbsent => ONone
  case EInvalid => ONone
}

function CollectGatesAux(cat: seq<Gate>, gates: seq<GateIn>, i: nat, acc: seq<GateEntry>): GateCollect
  requires i <= |gates|
  requires forall e :: e in acc ==> IsStatus(e.status) && HasGate(cat, e.gate_id)
  decreases |gates| - i
  ensures match CollectGatesAux(cat, gates, i, acc) case GAccepted(es) =>
      (forall e :: e in es ==> IsStatus(e.status) && HasGate(cat, e.gate_id)) && (forall e :: e in acc ==> e in es)
    case GRefused(_) => true
{
  if i == |gates| then GAccepted(acc)
  else
    match gates[i]
    case GateBad => GRefused("unknown gate_id in gates array")
    case GateOk(gid, status, ev) =>
      if !HasGate(cat, gid) then GRefused("unknown gate_id in gates array")
      else if HasEntry(acc, gid) then GRefused("duplicate gate_id " + gid + " in gates array")
      else if !IsStatus(status) then GRefused("status for " + gid + " must be one of met, partially_met, not_met, not_applicable")
      else
        match EvReason(gid, ev)
        case OSome(msg) => GRefused(msg)
        case ONone => CollectGatesAux(cat, gates, i + 1, acc + [GE(gid, status, EvOpt(ev))])
}

function {:opaque} CollectGates(cat: seq<Gate>, gates: seq<GateIn>): GateCollect
  ensures match CollectGates(cat, gates) case GAccepted(es) => forall e :: e in es ==> IsStatus(e.status) && HasGate(cat, e.gate_id) case GRefused(_) => true
{
  CollectGatesAux(cat, gates, 0, [])
}

function {:opaque} FindGate(es: seq<GateEntry>, id: string): OptEntry
  ensures match FindGate(es, id) case ENone => true case ESome(e) => e in es && e.gate_id == id
  decreases |es|
{
  if |es| == 0 then ENone
  else if es[0].gate_id == id then ESome(es[0])
  else FindGate(es[1..], id)
}

// ---------- uat summary ----------

function ValidCount(has_field: bool, v: JVal): bool {
  has_field && (match v case JNum(n) => 0 <= n && n <= UAT_COUNT_MAX case JBad => false)
}

function CountOf(v: JVal): int {
  match v case JNum(n) => n case JBad => 0
}

function UatWillFail(u: UatIn): bool {
  match u
  case UAbsent => false
  case UInvalid => false
  case UObj(hm, m, hp, p, ho, o) =>
    ValidCount(hm, m) && ValidCount(hp, p) && ValidCount(ho, o)
      && (CountOf(o) > 0 || CountOf(p) < CountOf(m))
}

function CheckUat(u: UatIn): UatCheck {
  match u
  case UAbsent => UatOk(false)
  case UInvalid => UatRefused
  case UObj(hm, m, hp, p, ho, o) =>
    if !ValidCount(hm, m) || !ValidCount(hp, p) || !ValidCount(ho, o) then UatRefused
    else if CountOf(o) > 0 || CountOf(p) < CountOf(m) then UatOk(true)
    else UatOk(false)
}

// ---------- principles checklist ----------

function CheckPrinciplesAux(items: seq<PrincIn>, i: nat, acc: seq<Principle>): PrincCheck
  requires i <= |items|
  requires forall p :: p in acc ==> IsStatus(p.status) && IsPrincipleId(p.principle_id)
  decreases |items| - i
  ensures match CheckPrinciplesAux(items, i, acc) case PrOk(sum) =>
      |sum| == |acc| + (|items| - i)
        && (forall p :: p in sum ==> IsStatus(p.status) && IsPrincipleId(p.principle_id))
        && (forall p :: p in acc ==> p in sum)
    case PrRefused(_) => true
{
  if i == |items| then PrOk(acc)
  else
    match items[i]
    case PInvalid => PrRefused("principles must be an array of {principle_id, status}")
    case PValid(pid, status) =>
      if !IsStatus(status) then PrRefused("principles must be an array of {principle_id, status}")
      else if !IsPrincipleId(pid) then
        PrRefused("principle_id must be one of instant_payment, interoperable, pay_everywhere, inclusive_governance, low_fees, safe_payments, shared_capabilities")
      else CheckPrinciplesAux(items, i + 1, acc + [Principle(pid, status)])
}

function {:opaque} CheckPrinciples(p: PrinciplesIn): PrincCheck
  ensures match CheckPrinciples(p) case PrOk(sum) =>
      |sum| <= PRINCIPLES_MAX
        && (forall q :: q in sum ==> IsStatus(q.status) && IsPrincipleId(q.principle_id))
    case PrRefused(_) => true
{
  match p
  case PAbsent => PrOk([])
  case PInvalidList => PrRefused("principles must be an array of {principle_id, status}")
  case PList(items) =>
    if |items| > PRINCIPLES_MAX then PrRefused("principles must be an array of {principle_id, status}")
    else CheckPrinciplesAux(items, 0, [])
}

// ---------- resolution ----------

function UatOverrideEntry(entries: seq<GateEntry>, uatGate: string): GateEntry {
  var e := FindGate(entries, uatGate);
  match e
  case ENone => GE(uatGate, "not_met", ONone)
  case ESome(x) => GE(uatGate, "not_met", x.evidence_ref)
}

function ResolveOne(g: Gate, w: nat, entry: OptEntry, blocking: bool): Resolved {
  match entry
  case ENone => Resolved(g.gate_id, g.category, "not_met", blocking, w, ONone)
  case ESome(e) => Resolved(g.gate_id, g.category, e.status, blocking, w, e.evidence_ref)
}

function {:opaque} BuildResolved(cat: seq<Gate>, ws: seq<nat>, entries: seq<GateEntry>, phase: string, uatGate: string, uatFailed: bool): seq<Resolved>
  requires |ws| == |cat|
  requires forall e :: e in entries ==> IsStatus(e.status)
  decreases |cat|
  ensures (|BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)| as int) == (|cat| as int)
  ensures forall k :: 0 <= k < |cat| ==> BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)[k].gate_id == cat[k].gate_id
  ensures forall k :: 0 <= k < |cat| ==> BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)[k].category == cat[k].category
  ensures forall k :: 0 <= k < |cat| ==> BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)[k].weight_bp == ws[k]
  ensures forall k :: 0 <= k < |cat| ==> BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)[k].blocking == MemberStr(phase, cat[k].blocking)
  ensures forall k :: 0 <= k < |cat| ==> IsStatus(BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)[k].status)
  ensures uatFailed ==> forall k :: 0 <= k < |cat| && cat[k].gate_id == uatGate ==> BuildResolved(cat, ws, entries, phase, uatGate, uatFailed)[k].status == "not_met"
{
  if |cat| == 0 then []
  else
    var g := cat[0];
    var e := if uatFailed && g.gate_id == uatGate then ESome(UatOverrideEntry(entries, uatGate)) else FindGate(entries, g.gate_id);
    [ResolveOne(g, ws[0], e, MemberStr(phase, g.blocking))] + BuildResolved(cat[1..], ws[1..], entries, phase, uatGate, uatFailed)
}

function CountMissing(cat: seq<Gate>, entries: seq<GateEntry>, uatGate: string, uatFailed: bool): nat
  decreases |cat|
{
  if |cat| == 0 then 0
  else
    var g := cat[0];
    var e := if uatFailed && g.gate_id == uatGate then ESome(UatOverrideEntry(entries, uatGate)) else FindGate(entries, g.gate_id);
    (match e case ENone => 1 case ESome(_) => 0) + CountMissing(cat[1..], entries, uatGate, uatFailed)
}

// ---------- blocking failures, conditions, score ----------

function {:opaque} BlockingOf(rs: seq<Resolved>): seq<BF>
  ensures |BlockingOf(rs)| <= |rs|
  decreases |rs|
{
  if |rs| == 0 then []
  else
    var r := rs[0];
    if r.blocking && r.status == "not_met" then [BF(r.gate_id, r.category, r.evidence_ref)] + BlockingOf(rs[1..])
    else BlockingOf(rs[1..])
}

function {:opaque} ConditionsOf(rs: seq<Resolved>): seq<Condition>
  ensures |ConditionsOf(rs)| <= |rs|
  ensures forall c :: c in ConditionsOf(rs) ==> c.kind == "advisory_not_met" || c.kind == "blocking_partially_met"
  decreases |rs|
{
  if |rs| == 0 then []
  else
    var r := rs[0];
    var rest := ConditionsOf(rs[1..]);
    if r.status == "not_applicable" || r.status == "met" then rest
    else if !r.blocking then [Condition(r.gate_id, r.category, r.status, "advisory_not_met", r.evidence_ref)] + rest
    else if r.status == "partially_met" then [Condition(r.gate_id, r.category, r.status, "blocking_partially_met", r.evidence_ref)] + rest
    else rest
}

function ScoreLoop(rs: seq<Resolved>, i: nat, den: nat, num2: nat): int
  requires i <= |rs|
  requires num2 <= 2 * den
  decreases |rs| - i
  ensures ScoreLoop(rs, i, den, num2) >= 0 && ScoreLoop(rs, i, den, num2) <= 10000
{
  if i == |rs| then
    (if den > 0 then (2 * num2 * 5000 + den) / (2 * den) else 0)
  else
    var r := rs[i];
    if r.status == "not_applicable" then ScoreLoop(rs, i + 1, den, num2)
    else
      (if r.status == "met" then ScoreLoop(rs, i + 1, den + r.weight_bp, num2 + 2 * r.weight_bp)
       else if r.status == "partially_met" then ScoreLoop(rs, i + 1, den + r.weight_bp, num2 + r.weight_bp)
       else ScoreLoop(rs, i + 1, den + r.weight_bp, num2))
}

function {:opaque} ScoreBp(rs: seq<Resolved>): int
  ensures 0 <= ScoreBp(rs) <= 10000
{
  ScoreLoop(rs, 0, 0, 0)
}

function Den(rs: seq<Resolved>): nat
  decreases |rs|
{
  if |rs| == 0 then 0
  else (if rs[0].status == "not_applicable" then 0 else rs[0].weight_bp) + Den(rs[1..])
}

function Num2(rs: seq<Resolved>): nat
  decreases |rs|
{
  if |rs| == 0 then 0
  else (if rs[0].status == "not_applicable" then 0 else rs[0].weight_bp * Factor2(rs[0].status)) + Num2(rs[1..])
}

function VerdictOf(blockingCount: nat, score: int): string {
  if blockingCount > 0 then "NO_GO"
  else if score >= GO_THRESHOLD_BP then "GO"
  else "GO_WITH_CONDITIONS"
}

function ScoreInRange(o: OptInt): bool {
  match o
  case INone => false
  case ISome(s) => 0 <= s && s <= 10000
}

function ScoreGe(o: OptInt, t: int): bool {
  match o
  case INone => false
  case ISome(s) => s >= t
}

function Refused(reason: string): Output {
  Output(true, reason, ONone, INone, 0, ONone, [], [], [], 1, ONone, ONone)
}

// ---------- assembly of the accepted output ----------

method Assemble(r: RawIn, cat: seq<Gate>, ws: seq<nat>, entries: seq<GateEntry>, uatFailed: bool, prins: seq<Principle>) returns (o: Output)
  requires |ws| == |cat|
  requires cat == Catalogue(r.profile)
  requires r.profile == DEFAULT_PROFILE || r.profile == GOV_PROFILE
  requires MemberStr(r.phase, Phases(r.profile))
  requires forall e :: e in entries ==> IsStatus(e.status)
  requires |prins| <= PRINCIPLES_MAX
  ensures !o.refusal
  ensures o.go_threshold_bp == GO_THRESHOLD_BP
  ensures o.phase == OSome(r.phase)
  ensures r.profile == DEFAULT_PROFILE ==> o.profile == ONone
  ensures r.profile == GOV_PROFILE ==> o.profile == OSome(GOV_PROFILE)
  ensures o.verdict == OSome("GO") || o.verdict == OSome("GO_WITH_CONDITIONS") || o.verdict == OSome("NO_GO")
  ensures o.verdict == OSome("NO_GO") <==> |o.blocking_failures| > 0
  ensures o.verdict == OSome("GO") <==> |o.blocking_failures| == 0 && ScoreGe(o.score_bp, GO_THRESHOLD_BP)
  ensures o.verdict == OSome("GO_WITH_CONDITIONS") <==> |o.blocking_failures| == 0 && !ScoreGe(o.score_bp, GO_THRESHOLD_BP)
  ensures o.verdict == OSome("NO_GO") ==> |o.conditions| == 0
  ensures ScoreInRange(o.score_bp)
  ensures 0 <= o.warn_count <= 3
  ensures |o.blocking_failures| > 0 ==> o.warn_count >= 1
  ensures |o.blocking_failures| <= |cat| && |o.conditions| <= |cat|
  ensures |o.principles_summary| <= PRINCIPLES_MAX
  ensures o.phase_next == ONone <==> (o.phase == OSome("cross_border") || o.phase == OSome("full_rollout"))
  ensures forall c :: c in o.conditions ==> c.kind == "advisory_not_met" || c.kind == "blocking_partially_met"
{
  var rs := BuildResolved(cat, ws, entries, r.phase, UatGate(r.profile), uatFailed);
  var bfs := BlockingOf(rs);
  var sc := ScoreBp(rs);
  var verdict := VerdictOf(|bfs|, sc);
  var conds := if verdict != "NO_GO" then ConditionsOf(rs) else [];
  var missing := CountMissing(cat, entries, UatGate(r.profile), uatFailed);
  var warn := (if uatFailed then 1 else 0) + (if missing > 0 then 1 else 0) + (if |bfs| > 0 then 1 else 0);
  var nxt := PhaseNextOf(r.profile, r.phase);
  var prof := if r.profile == DEFAULT_PROFILE then ONone else OSome(r.profile);
  assert PhaseNextOf(r.profile, r.phase) == ONone <==> (r.phase == "cross_border" || r.phase == "full_rollout");
  o := Output(false, "", OSome(verdict), ISome(sc), GO_THRESHOLD_BP, OSome(r.phase), bfs, conds, prins, warn, nxt, prof);
}

// ---------- the scored contract method ----------

method TwinCompute(r: RawIn) returns (o: Output)
  ensures o.refusal ==> o.verdict == ONone && o.score_bp == INone && o.phase == ONone && o.phase_next == ONone && o.profile == ONone
  ensures o.refusal ==> o.warn_count == 1
  ensures o.refusal ==> |o.blocking_failures| == 0 && |o.conditions| == 0 && |o.principles_summary| == 0
  ensures !o.refusal ==> o.go_threshold_bp == 9750
  ensures !o.refusal ==> o.phase == OSome(r.phase)
  ensures !o.refusal ==> r.profile == DEFAULT_PROFILE || r.profile == GOV_PROFILE
  ensures !o.refusal ==> MemberStr(r.phase, Phases(r.profile))
  ensures !o.refusal ==> |r.gates| > 0
  ensures !o.refusal ==> (r.profile == DEFAULT_PROFILE ==> o.profile == ONone)
  ensures !o.refusal ==> (r.profile == GOV_PROFILE ==> o.profile == OSome(GOV_PROFILE))
  ensures !o.refusal ==> o.verdict == OSome("GO") || o.verdict == OSome("GO_WITH_CONDITIONS") || o.verdict == OSome("NO_GO")
  ensures !o.refusal ==> (o.verdict == OSome("NO_GO") <==> |o.blocking_failures| > 0)
  ensures !o.refusal ==> (o.verdict == OSome("GO") <==> |o.blocking_failures| == 0 && ScoreGe(o.score_bp, GO_THRESHOLD_BP))
  ensures !o.refusal ==> (o.verdict == OSome("GO_WITH_CONDITIONS") <==> |o.blocking_failures| == 0 && !ScoreGe(o.score_bp, GO_THRESHOLD_BP))
  ensures !o.refusal ==> (o.verdict == OSome("NO_GO") ==> |o.conditions| == 0)
  ensures !o.refusal ==> ScoreInRange(o.score_bp)
  ensures !o.refusal ==> 0 <= o.warn_count <= 3
  ensures !o.refusal && |o.blocking_failures| > 0 ==> o.warn_count >= 1
  ensures !o.refusal ==> |o.blocking_failures| <= |Catalogue(r.profile)| && |o.conditions| <= |Catalogue(r.profile)|
  ensures !o.refusal ==> |o.principles_summary| <= 1000
  ensures !o.refusal ==> (o.phase_next == ONone <==> (o.phase == OSome("cross_border") || o.phase == OSome("full_rollout")))
  ensures r.profile != DEFAULT_PROFILE && r.profile != GOV_PROFILE ==> o.refusal && o.reason == "profile must be one of qr_scheme, gov_payment_programme"
{
  if r.profile != DEFAULT_PROFILE && r.profile != GOV_PROFILE {
    o := Refused("profile must be one of qr_scheme, gov_payment_programme");
    return;
  }
  if !MemberStr(r.phase, Phases(r.profile)) {
    o := Refused("phase must be one of " + PhasesText(r.profile));
    return;
  }
  if |r.gates| == 0 {
    o := Refused("gates must be a non-empty array of {gate_id, status, evidence_ref?}");
    return;
  }
  var cat := Catalogue(r.profile);
  match ResolveWeights(cat, r.weights) {
    case WeightRefused(reason) =>
      o := Refused(reason);
      return;
    case WeightOk(ws) =>
      match CollectGates(cat, r.gates) {
        case GRefused(reason) =>
          o := Refused(reason);
          return;
        case GAccepted(entries) =>
          match CheckUat(r.uat) {
            case UatRefused =>
              o := Refused("uat_summary must be {mandatory_cases, passed, open_sev1} non-negative safe integers up to 1000000");
              return;
            case UatOk(uatFailed) =>
              match CheckPrinciples(r.principles) {
                case PrRefused(reason) =>
                  o := Refused(reason);
                  return;
                case PrOk(prins) =>
                  o := Assemble(r, cat, ws, entries, uatFailed, prins);
              }
          }
      }
  }
}

method TwinComputeFull(r: RawIn) returns (o: Output)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.refusal ==> o.verdict == ONone && o.score_bp == INone && o.phase == ONone && o.phase_next == ONone && o.profile == ONone;
  assert o.refusal ==> o.warn_count == 1;
  assert o.refusal ==> |o.blocking_failures| == 0 && |o.conditions| == 0 && |o.principles_summary| == 0;
  assert !o.refusal ==> o.go_threshold_bp == 9750;
  assert !o.refusal ==> o.phase == OSome(r.phase);
  assert !o.refusal ==> r.profile == DEFAULT_PROFILE || r.profile == GOV_PROFILE;
  assert !o.refusal ==> MemberStr(r.phase, Phases(r.profile));
  assert !o.refusal ==> |r.gates| > 0;
  assert !o.refusal ==> (r.profile == DEFAULT_PROFILE ==> o.profile == ONone);
  assert !o.refusal ==> (r.profile == GOV_PROFILE ==> o.profile == OSome(GOV_PROFILE));
  assert !o.refusal ==> o.verdict == OSome("GO") || o.verdict == OSome("GO_WITH_CONDITIONS") || o.verdict == OSome("NO_GO");
  assert !o.refusal ==> (o.verdict == OSome("NO_GO") <==> |o.blocking_failures| > 0);
  assert !o.refusal ==> (o.verdict == OSome("GO") <==> |o.blocking_failures| == 0 && ScoreGe(o.score_bp, GO_THRESHOLD_BP));
  assert !o.refusal ==> (o.verdict == OSome("GO_WITH_CONDITIONS") <==> |o.blocking_failures| == 0 && !ScoreGe(o.score_bp, GO_THRESHOLD_BP));
  assert !o.refusal ==> (o.verdict == OSome("NO_GO") ==> |o.conditions| == 0);
  assert !o.refusal ==> ScoreInRange(o.score_bp);
  assert !o.refusal ==> 0 <= o.warn_count <= 3;
  assert !o.refusal && |o.blocking_failures| > 0 ==> o.warn_count >= 1;
  assert !o.refusal ==> |o.blocking_failures| <= |Catalogue(r.profile)| && |o.conditions| <= |Catalogue(r.profile)|;
  assert !o.refusal ==> |o.principles_summary| <= 1000;
  assert !o.refusal ==> (o.phase_next == ONone <==> (o.phase == OSome("cross_border") || o.phase == OSome("full_rollout")));
  assert r.profile != DEFAULT_PROFILE && r.profile != GOV_PROFILE ==> o.refusal && o.reason == "profile must be one of qr_scheme, gov_payment_programme";
}

// ---------- witness lemmas ----------

lemma LemmaScoreWitness()
  ensures ScoreBp([Resolved("a", "ca", "met", true, 6000, ONone), Resolved("b", "cb", "partially_met", false, 4000, ONone)]) == 8000
  ensures ScoreBp([Resolved("a", "ca", "met", true, 6000, ONone), Resolved("b", "cb", "partially_met", false, 4000, ONone), Resolved("c", "cc", "not_applicable", false, 250000, ONone)]) == 8000
  ensures ScoreBp([Resolved("a", "ca", "met", true, 2000, ONone), Resolved("b", "cb", "met", true, 2000, ONone), Resolved("c", "cc", "met", true, 1000, ONone), Resolved("d", "cd", "met", true, 1500, ONone), Resolved("e", "ce", "met", true, 1500, ONone), Resolved("f", "cf", "met", true, 1000, ONone), Resolved("g", "cg", "met", true, 1000, ONone)]) == 10000
{
  reveal ScoreBp();
}

lemma LemmaVerdictWitness()
  ensures VerdictOf(1, 10000) == "NO_GO"
  ensures VerdictOf(0, 9750) == "GO"
  ensures VerdictOf(0, 9749) == "GO_WITH_CONDITIONS"
{
}

lemma LemmaUatWitness()
  ensures CheckUat(UObj(true, JNum(48), true, JNum(48), true, JNum(1))) == UatOk(true)
  ensures CheckUat(UObj(true, JNum(48), true, JNum(48), true, JNum(0))) == UatOk(false)
  ensures CheckUat(UInvalid) == UatRefused
  ensures CheckUat(UObj(true, JNum(48), true, JNum(47), true, JNum(0))) == UatOk(true)
{
}

lemma LemmaWeightsWitness()
  ensures ResolveWeights([Gate("g1", "c1", 5000, []), Gate("g2", "c2", 5000, [])], WAbsent) == WeightOk([5000, 5000])
  ensures ResolveWeights([Gate("g1", "c1", 1000, [])], WAbsent) == WeightRefused("applicable gate weights must sum to 10000 bp, got 1000")
  ensures ResolveWeights([Gate("g1", "c1", 5000, []), Gate("g2", "c2", 5000, [])], WInvalid) == WeightRefused("weights must be an object of {gate_id: weight_bp}")
{
  reveal ResolveWeights();
}
