// Dafny model of compute() for 798-assess-sandbox-application-readiness.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Every clause is exact arithmetic on the exact values of the input numbers.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Hit = NoHit | Hit(reason: seq<int>, detail: seq<int>)
datatype Gap = Gap(id: seq<int>, status: seq<int>, mandatory: bool, cite: seq<int>, evidence: J)
datatype Breach = Breach(param: seq<int>, declared: real, cap: real, cite: seq<int>)
datatype Miss = Miss(safeguard: seq<int>, cite: seq<int>)
datatype Cites = Cites(profile: seq<int>, lbl: seq<int>, criteria: seq<(seq<int>, seq<int>)>, caps: seq<(seq<int>, seq<int>)>, safeguards: seq<int>, exitp: seq<int>)
datatype Out =
  | HashRef(code: seq<int>, reason: seq<int>, hdetail: seq<int>, warnings: seq<seq<int>>)
  | ProfRef(code: seq<int>, pdetail: seq<int>, warnings: seq<seq<int>>)
  | InvRef(code: seq<int>, fields: seq<seq<int>>, idetail: seq<int>, warnings: seq<seq<int>>)
  | CritRef(code: seq<int>, unknown: seq<J>, badStatus: seq<(seq<int>, J)>, known: seq<seq<int>>, cdetail: seq<int>, warnings: seq<seq<int>>)
  | Res(verdict: seq<int>, exitDeclared: bool, exitNote: J, gaps: seq<Gap>, breaches: seq<Breach>, missing: seq<Miss>, cites: Cites, warnings: seq<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key) }
predicate IsObj(x: Opt) { x.Some? && x.v.JObj? }
function Obj(x: Opt): seq<(seq<int>, J)> { if IsObj(x) then x.v.o else [] }
// pp is read as an object; anything else (an array too) reads as {}.
function F(pp: Opt, key: seq<int>): Opt { Lookup(Obj(pp), key) }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
predicate IsInt(r: real) { r.Floor as real == r }
const SAFE: real := 9007199254740991.0
const G_LABEL: seq<int> := U("Generic sandbox eligibility rubric (jurisdiction-neutral)")
const G_C_INNOVATION: seq<int> := U("generic rubric \U{2014} structural template follows the pinned CBOB note \U{00B6}18 i; fixes no jurisdiction rule")
const G_C_CONSUMER_BENEFIT: seq<int> := U("generic rubric \U{2014} template follows the pinned CBOB note \U{00B6}13 ii; fixes no jurisdiction rule")
const G_C_BENCHMARKING_VIABILITY: seq<int> := U("generic rubric \U{2014} template follows the pinned CBOB note \U{00B6}13 iii; fixes no jurisdiction rule")
const G_C_RESOURCES: seq<int> := U("generic rubric \U{2014} template follows the pinned CBOB note \U{00B6}13 iv; fixes no jurisdiction rule")
const G_C_CUSTOMER_RISK: seq<int> := U("generic rubric \U{2014} template follows the pinned CBOB note \U{00B6}13 v; fixes no jurisdiction rule")
const G_C_LEGAL_COMPATIBILITY: seq<int> := U("generic rubric \U{2014} template follows the pinned CBOB note \U{00B6}13 vi; fixes no jurisdiction rule")
const G_K_DURATION_MONTHS: seq<int> := U("generic rubric fixes no duration limit")
const G_K_CUSTOMER_CAP: seq<int> := U("tool default disclosed by this node for the generic profile \U{2014} no regulator fixes this number")
const G_K_VALUE_CAP_PER_CUSTOMER: seq<int> := U("generic rubric fixes no per-customer value limit")
const G_K_AGGREGATE_VALUE_CAP: seq<int> := U("generic rubric fixes no aggregate value limit")
const G_SG: seq<int> := U("generic rubric \U{2014} safeguards expectation follows the pinned CBOB note \U{00B6}19 iii\U{2013}vi as the structural template")
const G_EXIT: seq<int> := U("generic rubric \U{2014} exit plan expectation follows the pinned CBOB note \U{00B6}17 xii / \U{00B6}18 iv as the structural template")
const C_LABEL: seq<int> := U("Central Bank of The Bahamas \U{2014} Regulatory Sandbox Framework (Guidance Note issued 8 Oct 2026)")
const C_C_INNOVATION: seq<int> := U("CBOB Guidance Note \U{00B6}18 i \U{2014} innovation beneficial to The Bahamas, potential to promote financial inclusion")
const C_C_CONSUMER_BENEFIT: seq<int> := U("CBOB Guidance Note \U{00B6}13 ii \U{2014} enhance accessibility, efficiency, security and quality; broaden financial inclusion")
const C_C_BENCHMARKING_VIABILITY: seq<int> := U("CBOB Guidance Note \U{00B6}13 iii \U{2014} benchmarking and impact assessments demonstrating usefulness, functionality and viability")
const C_C_RESOURCES: seq<int> := U("CBOB Guidance Note \U{00B6}13 iv \U{2014} financial, human and technical resources sufficient to mitigate consumer risks")
const C_C_CUSTOMER_RISK: seq<int> := U("CBOB Guidance Note \U{00B6}13 v \U{2014} capacity of the technology to adversely impact customers or financial stability")
const C_C_LEGAL_COMPATIBILITY: seq<int> := U("CBOB Guidance Note \U{00B6}13 vi \U{2014} compatibility with existing laws, regulations and Central Bank policies; treated as mandatory because a wholesale incompatibility is what the pre-application feedback stage (\U{00B6}16 iii) screens out")
const C_K_DURATION_MONTHS: seq<int> := U("CBOB Guidance Note \U{00B6}28 \U{2014} the proposed testing stage may not exceed 12 months")
const C_K_CUSTOMER_CAP: seq<int> := U("CBOB Guidance Note \U{00B6}\U{00B6}17 v, 25, 27 \U{2014} customer limits are set per application by ORSAC; the source fixes no numeric cap, so none is asserted")
const C_K_VALUE_CAP_PER_CUSTOMER: seq<int> := U("CBOB Guidance Note \U{00B6}\U{00B6}17 v, 27 v \U{2014} transaction thresholds are set per application by ORSAC; no numeric cap fixed")
const C_K_AGGREGATE_VALUE_CAP: seq<int> := U("CBOB Guidance Note \U{00B6}\U{00B6}17 v, 27 v \U{2014} cash holding limits are set per application by ORSAC; no numeric cap fixed")
const C_SG: seq<int> := U("CBOB Guidance Note \U{00B6}19 iii\U{2013}vi \U{2014} data protection, informed consent and disclosure, customer redress; \U{00B6}12 v / \U{00B6}35 iii \U{2014} AML/CFT")
const C_EXIT: seq<int> := U("CBOB Guidance Note \U{00B6}17 xii \U{2014} application must include an exit-plan assessment; \U{00B6}18 iv \U{2014} ORSAC evaluates the exit strategy; \U{00B6}45 \U{2014} exit mechanics")
const NOTE_C: seq<int> := U("CBOB Guidance Note \U{00B6}17 xii and \U{00B6}18 iv \U{2014} an application without an exit plan is not assessable against the evaluation criteria")
const NOTE_G: seq<int> := U("generic rubric \U{2014} an application without an exit plan is not assessable (structural template: pinned CBOB note \U{00B6}17 xii)")
// JSON.stringify of a text value.
function HexDigit(d: int): int { if 0 <= d < 10 then 48 + d else 87 + d }
function Hex4(c: int): seq<int> requires 0 <= c < 65536 { [HexDigit(c / 4096), HexDigit((c / 256) % 16), HexDigit((c / 16) % 16), HexDigit(c % 16)] }
predicate IsHigh(c: int) { 0xD800 <= c <= 0xDBFF }
predicate IsLow(c: int) { 0xDC00 <= c <= 0xDFFF }
function EscUnit(s: seq<int>, i: int): seq<int> requires 0 <= i < |s| {
  var c := s[i];
  if c == 34 then U("\\\"") else if c == 92 then U("\\\\") else if c == 8 then U("\\b") else if c == 9 then U("\\t")
  else if c == 10 then U("\\n") else if c == 12 then U("\\f") else if c == 13 then U("\\r")
  else if 0 <= c < 32 then U("\\u") + Hex4(c)
  else if IsHigh(c) && !(i + 1 < |s| && IsLow(s[i + 1])) then U("\\u") + Hex4(c)
  else if IsLow(c) && !(i > 0 && IsHigh(s[i - 1])) then U("\\u") + Hex4(c)
  else [c]
}
function EscFrom(s: seq<int>, i: int): seq<int> requires 0 <= i <= |s| decreases |s| - i { if i == |s| then [] else EscUnit(s, i) + EscFrom(s, i + 1) }
function Quote(s: seq<int>): seq<int> { U("\"") + EscFrom(s, 0) + U("\"") }

const GENERIC: seq<int> := U("generic")
const CBOB: seq<int> := U("cbob")
const K_PROFILE: seq<int> := U("profile")
const K_CRIT: seq<int> := U("criteria")
const K_TP: seq<int> := U("test_parameters")
const K_SG: seq<int> := U("safeguards")
const K_EXIT: seq<int> := U("exit_plan")
const K_PRES: seq<int> := U("present")
const K_EV: seq<int> := U("evidence_ref")
const K_CID: seq<int> := U("criterion_id")
const K_STATUS: seq<int> := U("status")
const PROTO: seq<int> := U("__proto__")
const MET: seq<int> := U("met")
const PMET: seq<int> := U("partially_met")
const NMET: seq<int> := U("not_met")
const DUR: seq<int> := U("duration_months")
const CUST: seq<int> := U("customer_cap")
const VPC: seq<int> := U("value_cap_per_customer")
const AGG: seq<int> := U("aggregate_value_cap")
const ECT: seq<int> := U("eligible_customer_types")
const INNOV: seq<int> := U("innovation")
const CONS: seq<int> := U("consumer_benefit")
const BENCH: seq<int> := U("benchmarking_viability")
const RES: seq<int> := U("resources")
const CRISK: seq<int> := U("customer_risk")
const LEGAL: seq<int> := U("legal_compatibility")
const CRITERIA_IDS: seq<seq<int>> := [INNOV, CONS, BENCH, RES, CRISK, LEGAL]
const SORTED_IDS: seq<seq<int>> := [BENCH, CONS, CRISK, INNOV, LEGAL, RES]
const CAP_KEYS: seq<seq<int>> := [DUR, CUST, VPC, AGG]
const SORTED_CAPS: seq<seq<int>> := [AGG, CUST, DUR, VPC]
const S_REDRESS: seq<int> := U("consumer_redress")
const S_AML: seq<int> := U("aml_cft_controls")
const S_DATA: seq<int> := U("data_protection")
const S_DISC: seq<int> := U("disclosure_to_participants")
const SAFEGUARD_KEYS: seq<seq<int>> := [S_REDRESS, S_AML, S_DATA, S_DISC]
const ROW_KEYS: seq<seq<int>> := [K_CID, K_STATUS, K_EV]
const LIMIT: seq<int> := U("REFUSED_INPUT_HASH_LIMIT")
const UNSAFE: seq<int> := U("REFUSED_INPUT_UNSAFE_NUMBER")
const PDET: seq<int> := U("profile must be one of 'generic' | 'cbob'; got ")
const IDET: seq<int> := U("every required input must be present with its declared type; a missing, null or wrong-typed value is refused, never defaulted")
const CDET: seq<int> := U("every criterion_id must be one of the profile criteria and every status one of met | partially_met | not_met; the node never guesses")
const NE: seq<int> := U("NOT_ELIGIBLE")
const RWG: seq<int> := U("READY_WITH_GAPS")
const READY: seq<int> := U("READY")
const W_M: seq<int> := U("MANDATORY_CRITERION_NOT_MET")
const W_E: seq<int> := U("EXIT_PLAN_MISSING")
const W_B: seq<int> := U("PARAMETER_CAP_BREACHED")
const W_S: seq<int> := U("SAFEGUARDS_MISSING")

// ---- profile tables (data) ----
function Mand(p: seq<int>, id: seq<int>): bool { p == GENERIC || id == LEGAL }
function CritCite(p: seq<int>, id: seq<int>): seq<int> {
  if p == GENERIC then (if id == INNOV then G_C_INNOVATION else if id == CONS then G_C_CONSUMER_BENEFIT else if id == BENCH then G_C_BENCHMARKING_VIABILITY else if id == RES then G_C_RESOURCES else if id == CRISK then G_C_CUSTOMER_RISK else G_C_LEGAL_COMPATIBILITY)
  else (if id == INNOV then C_C_INNOVATION else if id == CONS then C_C_CONSUMER_BENEFIT else if id == BENCH then C_C_BENCHMARKING_VIABILITY else if id == RES then C_C_RESOURCES else if id == CRISK then C_C_CUSTOMER_RISK else C_C_LEGAL_COMPATIBILITY)
}
function CapCite(p: seq<int>, k: seq<int>): seq<int> {
  if p == GENERIC then (if k == DUR then G_K_DURATION_MONTHS else if k == CUST then G_K_CUSTOMER_CAP else if k == VPC then G_K_VALUE_CAP_PER_CUSTOMER else G_K_AGGREGATE_VALUE_CAP)
  else (if k == DUR then C_K_DURATION_MONTHS else if k == CUST then C_K_CUSTOMER_CAP else if k == VPC then C_K_VALUE_CAP_PER_CUSTOMER else C_K_AGGREGATE_VALUE_CAP)
}
// A cap the profile does not fix is 0 here and is never applied (CapSet false).
function CapSet(p: seq<int>, k: seq<int>): bool { (p == GENERIC && k == CUST) || (p != GENERIC && k == DUR) }
function CapVal(p: seq<int>, k: seq<int>): real { if p == GENERIC then 250.0 else 12.0 }
function SgCite(p: seq<int>): seq<int> { if p == GENERIC then G_SG else C_SG }
function Note(p: seq<int>): seq<int> { if p == CBOB then NOTE_C else NOTE_G }
function CitesOf(p: seq<int>): Cites {
  Cites(p, if p == GENERIC then G_LABEL else C_LABEL, seq(6, i requires 0 <= i < 6 => (CRITERIA_IDS[i], CritCite(p, CRITERIA_IDS[i]))), seq(4, i requires 0 <= i < 4 => (CAP_KEYS[i], CapCite(p, CAP_KEYS[i]))), SgCite(p), if p == GENERIC then G_EXIT else C_EXIT)
}

// ---- hashability walk: keys sorted by code unit, depth past 504 and more than 199000 values refused ----
function SLess(a: seq<int>, b: seq<int>): bool decreases |a| { if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else SLess(a[1..], b[1..]) }
function InsIdx(o: seq<(seq<int>, J)>, s: seq<nat>, j: nat): (r: seq<nat>)
  requires j < |o| && forall k :: 0 <= k < |s| ==> s[k] < |o|
  ensures |r| == |s| + 1 && forall k :: 0 <= k < |r| ==> r[k] < |o|
  decreases |s|
{
  if |s| == 0 then [j]
  else if SLess(o[j].0, o[s[0]].0) then [j] + s
  else [s[0]] + InsIdx(o, s[1..], j)
}
function SortIdx(o: seq<(seq<int>, J)>, k: nat): (r: seq<nat>)
  requires k <= |o|
  ensures |r| == k && forall m :: 0 <= m < |r| ==> r[m] < |o|
{
  if k == 0 then [] else InsIdx(o, SortIdx(o, k - 1), k - 1)
}
function NKids(v: J): nat { if v.JArr? then |v.a| else if v.JObj? then |v.o| else 0 }
function Walk(v: J, path: seq<int>, d: int, n: int): (Hit, int)
  decreases v, 1, 0
{
  if d > 504 then (Hit(LIMIT, path + U(": too_deep")), n)
  else if n + 1 > 199000 then (Hit(LIMIT, path + U(": too_many_values")), n + 1)
  else if v.JNum? && IsInt(v.r) && (v.r > SAFE || v.r < -SAFE) then (Hit(UNSAFE, path + U(": unsafe_integer")), n + 1)
  else if v.JArr? then WalkKids(v, [], 0, path, d, n + 1)
  else if v.JObj? then WalkKids(v, SortIdx(v.o, |v.o|), 0, path, d, n + 1)
  else (NoHit, n + 1)
}
// The children of an array in order, or of an object in key order (ix: the sorted key positions).
function WalkKids(v: J, ix: seq<nat>, i: nat, path: seq<int>, d: int, n: int): (Hit, int)
  requires i <= NKids(v) && (v.JObj? ==> |ix| == |v.o| && forall k :: 0 <= k < |ix| ==> ix[k] < |v.o|)
  decreases v, 0, NKids(v) - i
{
  if i == NKids(v) then (NoHit, n)
  else
    var r := if v.JArr? then Walk(v.a[i], path + U("[") + NatText(i) + U("]"), d + 1, n)
      else Walk(v.o[ix[i]].1, path + U(".") + v.o[ix[i]].0, d + 1, n);
    if r.0.Hit? then r else WalkKids(v, ix, i + 1, path, d, r.1)
}
function HashTop(pp: Opt): Hit { if IsObj(pp) then Walk(pp.v, U("pp"), 1, 0).0 else NoHit }
function Cut(d: seq<int>): seq<int> { if |d| > 200 then d[..200] else d }

// ---- profile ----
predicate Known(x: Opt) { x == Some(JStr(GENERIC)) || x == Some(JStr(CBOB)) }
function Got(x: Opt): seq<int> {
  if x.None? || x.v.JNull? then U("null") else if x.v.JStr? then Quote(x.v.s) else if x.v.JArr? then U("array")
  else if x.v.JNum? then U("number") else if x.v.JBool? then U("boolean") else U("object")
}

// ---- structural check ----
function IdOf(r: J): Opt { if r.JObj? then Lookup(r.o, K_CID) else None }
predicate Dup(rows: seq<J>, i: nat) requires i < |rows| {
  IdOf(rows[i]).Some? && IdOf(rows[i]).v.JStr? && IdOf(rows[i]).v.s != PROTO && exists j :: 0 <= j < i && IdOf(rows[j]) == IdOf(rows[i])
}
function Extra(o: seq<(seq<int>, J)>, pre: seq<int>): seq<seq<int>> decreases |o| { if |o| == 0 then [] else (if o[0].0 in ROW_KEYS then [] else [pre + o[0].0]) + Extra(o[1..], pre) }
function RowBad(rows: seq<J>, i: nat): seq<seq<int>> requires i < |rows| {
  var p := U("criteria[") + NatText(i) + U("]");
  if !rows[i].JObj? then [p]
  else
    var ev := Lookup(rows[i].o, K_EV);
    Extra(rows[i].o, p + U(".")) + (if Dup(rows, i) then [p + U(".criterion_id")] else []) + (if ev.Some? && !ev.v.JStr? then [p + U(".evidence_ref")] else [])
}
function RowsBad(rows: seq<J>, i: nat): seq<seq<int>> requires i <= |rows| decreases |rows| - i { if i == |rows| then [] else RowBad(rows, i) + RowsBad(rows, i + 1) }
predicate BInt(x: Opt, max: real) { x.Some? && x.v.JNum? && IsInt(x.v.r) && 0.0 <= x.v.r <= max }
predicate Count(v: J) { v.JNum? && 0.0 <= v.r <= SAFE }
predicate StrArr(v: J) { v.JArr? && forall k :: 0 <= k < |v.a| ==> v.a[k].JStr? }
function SgOne(sg: seq<(seq<int>, J)>, key: seq<int>): seq<seq<int>> {
  var s := Lookup(sg, key);
  if !(IsObj(s) && Lookup(s.v.o, K_PRES).Some? && Lookup(s.v.o, K_PRES).v.JBool?) then [K_SG + U(".") + key]
  else if Lookup(s.v.o, K_EV).Some? && !Lookup(s.v.o, K_EV).v.JStr? then [K_SG + U(".") + key + U(".evidence_ref")]
  else []
}
function Invalid(pp: Opt): seq<seq<int>> {
  var c := F(pp, K_CRIT);
  var tp := F(pp, K_TP);
  var sg := F(pp, K_SG);
  var ep := F(pp, K_EXIT);
  (if !(c.Some? && c.v.JArr?) || |c.v.a| == 0 then [K_CRIT] else RowsBad(c.v.a, 0))
  + (if !IsObj(tp) then [K_TP]
     else ((if !BInt(Lookup(tp.v.o, DUR), 1200.0) then [U("test_parameters.duration_months")] else [])
       + (if !BInt(Lookup(tp.v.o, CUST), 1000000000.0) then [U("test_parameters.customer_cap")] else [])
       + (if Lookup(tp.v.o, VPC).Some? && !Count(Lookup(tp.v.o, VPC).v) then [U("test_parameters.value_cap_per_customer")] else [])
       + (if Lookup(tp.v.o, AGG).Some? && !Count(Lookup(tp.v.o, AGG).v) then [U("test_parameters.aggregate_value_cap")] else [])
       + (if Lookup(tp.v.o, ECT).Some? && !StrArr(Lookup(tp.v.o, ECT).v) then [U("test_parameters.eligible_customer_types")] else [])))
  + (if !IsObj(sg) then [K_SG] else SgOne(sg.v.o, S_REDRESS) + SgOne(sg.v.o, S_AML) + SgOne(sg.v.o, S_DATA) + SgOne(sg.v.o, S_DISC))
  + (if IsObj(ep) && Lookup(ep.v.o, K_PRES).Some? && Lookup(ep.v.o, K_PRES).v.JBool? then [] else [K_EXIT])
}

// ---- criteria ids and statuses ----
predicate KnownId(r: J) { IdOf(r).Some? && IdOf(r).v.JStr? && IdOf(r).v.s in CRITERIA_IDS }
predicate GoodStatus(r: J) { r.JObj? && Lookup(r.o, K_STATUS) in {Some(JStr(MET)), Some(JStr(PMET)), Some(JStr(NMET))} }
function StrOrNull(x: Opt): J { if x.Some? && x.v.JStr? then x.v else JNull }
function Unk(rows: seq<J>, i: nat): seq<J> requires i <= |rows| decreases |rows| - i {
  if i == |rows| then []
  else (if !KnownId(rows[i]) then [StrOrNull(IdOf(rows[i]))] else []) + Unk(rows, i + 1)
}
function BadSt(rows: seq<J>, i: nat): seq<(seq<int>, J)> requires i <= |rows| decreases |rows| - i {
  if i == |rows| then []
  else (if KnownId(rows[i]) && !GoodStatus(rows[i]) then [(IdOf(rows[i]).v.s, StrOrNull(Lookup(rows[i].o, K_STATUS)))] else []) + BadSt(rows, i + 1)
}

// ---- assessment ----
function Find(rows: seq<J>, id: seq<int>): Opt decreases |rows| {
  if |rows| == 0 then None else if IdOf(rows[0]) == Some(JStr(id)) then Some(rows[0]) else Find(rows[1..], id)
}
function StOf(r: J): seq<int> { if r.JObj? && Lookup(r.o, K_STATUS).Some? && Lookup(r.o, K_STATUS).v.JStr? then Lookup(r.o, K_STATUS).v.s else [] }
function EvOf(r: J): J { if r.JObj? && Lookup(r.o, K_EV).Some? then Lookup(r.o, K_EV).v else JNull }
function GapsFrom(p: seq<int>, rows: seq<J>, k: nat): seq<Gap> requires k <= 6 decreases 6 - k {
  if k == 6 then []
  else
    var id := SORTED_IDS[k];
    var r := Find(rows, id);
    (if r.Some? && StOf(r.v) != MET then [Gap(id, StOf(r.v), Mand(p, id), CritCite(p, id), EvOf(r.v))] else []) + GapsFrom(p, rows, k + 1)
}
function BreachesFrom(p: seq<int>, tp: seq<(seq<int>, J)>, k: nat): seq<Breach> requires k <= 4 decreases 4 - k {
  if k == 4 then []
  else
    var key := SORTED_CAPS[k];
    var d := Lookup(tp, key);
    (if d.Some? && d.v.JNum? && CapSet(p, key) && d.v.r > CapVal(p, key) then [Breach(key, d.v.r, CapVal(p, key), CapCite(p, key))] else []) + BreachesFrom(p, tp, k + 1)
}
function MissFrom(p: seq<int>, sg: seq<(seq<int>, J)>, k: nat): seq<Miss> requires k <= 4 decreases 4 - k {
  if k == 4 then []
  else
    var s := Lookup(sg, SAFEGUARD_KEYS[k]);
    (if IsObj(s) && Lookup(s.v.o, K_PRES) == Some(JBool(true)) then [] else [Miss(SAFEGUARD_KEYS[k], SgCite(p))]) + MissFrom(p, sg, k + 1)
}
opaque function Assess(p: seq<int>, rows: seq<J>, tp: seq<(seq<int>, J)>, sg: seq<(seq<int>, J)>, ep: seq<(seq<int>, J)>): Out {
  var gaps := GapsFrom(p, rows, 0);
  var br := BreachesFrom(p, tp, 0);
  var miss := MissFrom(p, sg, 0);
  var ex := Lookup(ep, K_PRES) == Some(JBool(true));
  var mnm := exists k :: 0 <= k < |gaps| && gaps[k].mandatory && gaps[k].status == NMET;
  var verdict := if mnm || !ex then NE else if |gaps| > 0 || |br| > 0 || |miss| > 0 then RWG else READY;
  var w := (if mnm then [W_M] else []) + (if !ex then [W_E] else []) + (if |br| > 0 then [W_B] else []) + (if |miss| > 0 then [W_S] else []);
  Res(verdict, ex, if ex then JNull else JStr(Note(p)), gaps, br, miss, CitesOf(p), w)
}
function Rows(pp: Opt): seq<J> { var c := F(pp, K_CRIT); if c.Some? && c.v.JArr? then c.v.a else [] }
opaque function Compute(pp: Opt): Out {
  var h := HashTop(pp);
  var pn := F(pp, K_PROFILE);
  if h.Hit? then HashRef(U("unhashable_input"), h.reason, Cut(h.detail), [U("REFUSED_UNHASHABLE_INPUT")])
  else if !Known(pn) then ProfRef(U("unknown_profile"), PDET + Got(pn), [U("REFUSED_UNKNOWN_PROFILE")])
  else if |Invalid(pp)| > 0 then InvRef(U("invalid_input"), Invalid(pp), IDET, [U("REFUSED_INVALID_INPUT")])
  else
    var unk := Unk(Rows(pp), 0);
    var bs := BadSt(Rows(pp), 0);
    if |unk| > 0 || |bs| > 0 then CritRef(if |unk| > 0 then U("unknown_criterion") else U("invalid_status"), unk, bs, CRITERIA_IDS, CDET, [if |unk| > 0 then U("REFUSED_UNKNOWN_CRITERION") else U("REFUSED_INVALID_STATUS")])
    else Assess(pn.v.s, Rows(pp), Obj(F(pp, K_TP)), Obj(F(pp, K_SG)), Obj(F(pp, K_EXIT)))
}

// ---- specification helpers, written apart from the model's own functions ----
function SFlat(s: seq<seq<seq<int>>>): seq<seq<int>> decreases |s| { if |s| == 0 then [] else s[0] + SFlat(s[1..]) }
function Iff(b: bool, x: seq<int>): seq<seq<int>> { if b then [x] else [] }
function SCritBad(pp: Opt): seq<seq<int>> { var c := F(pp, K_CRIT); if c.Some? && c.v.JArr? && |c.v.a| > 0 then SFlat(seq(|c.v.a|, i requires 0 <= i < |c.v.a| => RowBad(c.v.a, i))) else [K_CRIT] }
function STpBad(tp: Opt): seq<seq<int>> { if !IsObj(tp) then [K_TP] else var t := tp.v.o; Iff(!BInt(Lookup(t, DUR), 1200.0), U("test_parameters.duration_months")) + Iff(!BInt(Lookup(t, CUST), 1000000000.0), U("test_parameters.customer_cap")) + Iff(Lookup(t, VPC).Some? && !Count(Lookup(t, VPC).v), U("test_parameters.value_cap_per_customer")) + Iff(Lookup(t, AGG).Some? && !Count(Lookup(t, AGG).v), U("test_parameters.aggregate_value_cap")) + Iff(Lookup(t, ECT).Some? && !StrArr(Lookup(t, ECT).v), U("test_parameters.eligible_customer_types")) }
function SSgBad(sg: Opt): seq<seq<int>> { if !IsObj(sg) then [K_SG] else SgOne(sg.v.o, U("consumer_redress")) + SgOne(sg.v.o, U("aml_cft_controls")) + SgOne(sg.v.o, U("data_protection")) + SgOne(sg.v.o, U("disclosure_to_participants")) }
function SEpBad(ep: Opt): seq<seq<int>> { Iff(!(IsObj(ep) && Lookup(ep.v.o, K_PRES).Some? && Lookup(ep.v.o, K_PRES).v.JBool?), K_EXIT) }
function SInvalid(pp: Opt): seq<seq<int>> { SCritBad(pp) + STpBad(F(pp, K_TP)) + SSgBad(F(pp, K_SG)) + SEpBad(F(pp, K_EXIT)) }
function SUnk(rows: seq<J>): seq<J> decreases |rows| { if |rows| == 0 then [] else (if KnownId(rows[0]) then [] else [StrOrNull(IdOf(rows[0]))]) + SUnk(rows[1..]) }
function SBad(rows: seq<J>): seq<(seq<int>, J)> decreases |rows| { if |rows| == 0 then [] else (if KnownId(rows[0]) && !GoodStatus(rows[0]) then [(IdOf(rows[0]).v.s, StrOrNull(Lookup(rows[0].o, K_STATUS)))] else []) + SBad(rows[1..]) }
function SId(r: J): seq<int> { if IdOf(r).Some? && IdOf(r).v.JStr? then IdOf(r).v.s else [] }
function SGap(p: seq<int>, r: J): Gap { Gap(SId(r), StOf(r), Mand(p, SId(r)), CritCite(p, SId(r)), EvOf(r)) }
function Num(t: seq<(seq<int>, J)>, k: seq<int>): real { if Lookup(t, k).Some? && Lookup(t, k).v.JNum? then Lookup(t, k).v.r else 0.0 }
function MissOne(p: seq<int>, sg: seq<(seq<int>, J)>, k: seq<int>): seq<Miss> { if IsObj(Lookup(sg, k)) && Lookup(Lookup(sg, k).v.o, K_PRES) == Some(JBool(true)) then [] else [Miss(k, SgCite(p))] }
predicate MandNotMet(gs: seq<Gap>) { exists g :: g in gs && g.mandatory && g.status == NMET }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures HashTop(pp).Hit? ==> o == HashRef(U("unhashable_input"), HashTop(pp).reason, if |HashTop(pp).detail| > 200 then HashTop(pp).detail[..200] else HashTop(pp).detail, [U("REFUSED_UNHASHABLE_INPUT")])
  ensures HashTop(pp).NoHit? && !Known(F(pp, K_PROFILE)) ==> o == ProfRef(U("unknown_profile"), PDET + Got(F(pp, K_PROFILE)), [U("REFUSED_UNKNOWN_PROFILE")])
  ensures HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) && |SInvalid(pp)| > 0 ==> o == InvRef(U("invalid_input"), SInvalid(pp), IDET, [U("REFUSED_INVALID_INPUT")])
  ensures HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) && |SInvalid(pp)| == 0 && |SUnk(Rows(pp))| + |SBad(Rows(pp))| > 0 ==> o == CritRef(if |SUnk(Rows(pp))| > 0 then U("unknown_criterion") else U("invalid_status"), SUnk(Rows(pp)), SBad(Rows(pp)), CRITERIA_IDS, CDET, [if |SUnk(Rows(pp))| > 0 then U("REFUSED_UNKNOWN_CRITERION") else U("REFUSED_INVALID_STATUS")])
  ensures o.Res? <==> HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) && |SInvalid(pp)| == 0 && |SUnk(Rows(pp))| + |SBad(Rows(pp))| == 0
  ensures o.Res? ==> F(pp, K_PROFILE) == Some(JStr(o.cites.profile)) && o.cites == CitesOf(o.cites.profile) && o.exitDeclared == (Lookup(Obj(F(pp, K_EXIT)), K_PRES) == Some(JBool(true))) && o.exitNote == (if o.exitDeclared then JNull else JStr(Note(o.cites.profile)))
  ensures o.Res? ==> forall k, l :: 0 <= k < l < |o.gaps| ==> SLess(o.gaps[k].id, o.gaps[l].id)
  ensures o.Res? ==> forall g :: g in o.gaps <==> exists i :: 0 <= i < |Rows(pp)| && StOf(Rows(pp)[i]) != MET && g == SGap(o.cites.profile, Rows(pp)[i])
  ensures o.Res? ==> var t := Obj(F(pp, K_TP)); o.breaches == if o.cites.profile == GENERIC then (if Num(t, CUST) > 250.0 then [Breach(CUST, Num(t, CUST), 250.0, G_K_CUSTOMER_CAP)] else []) else (if Num(t, DUR) > 12.0 then [Breach(DUR, Num(t, DUR), 12.0, C_K_DURATION_MONTHS)] else [])
  ensures o.Res? ==> var s := Obj(F(pp, K_SG)); var p := o.cites.profile; o.missing == MissOne(p, s, U("consumer_redress")) + MissOne(p, s, U("aml_cft_controls")) + MissOne(p, s, U("data_protection")) + MissOne(p, s, U("disclosure_to_participants"))
  ensures o.Res? ==> o.verdict == if MandNotMet(o.gaps) || !o.exitDeclared then U("NOT_ELIGIBLE") else if |o.gaps| + |o.breaches| + |o.missing| > 0 then U("READY_WITH_GAPS") else U("READY")
  ensures o.Res? ==> o.warnings == (if MandNotMet(o.gaps) then [U("MANDATORY_CRITERION_NOT_MET")] else []) + (if o.exitDeclared then [] else [U("EXIT_PLAN_MISSING")]) + (if |o.breaches| > 0 then [U("PARAMETER_CAP_BREACHED")] else []) + (if |o.missing| > 0 then [U("SAFEGUARDS_MISSING")] else [])
{
  o := Compute(pp);
  Dispatch(pp);
  InvalidEq(pp);
  UnkEq(Rows(pp), 0);
  BadEq(Rows(pp), 0);
  assert Rows(pp)[0..] == Rows(pp);
  if HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) { AssessFacts(F(pp, K_PROFILE).v.s, Rows(pp), Obj(F(pp, K_TP)), Obj(F(pp, K_SG)), Obj(F(pp, K_EXIT))); }
  if o.Res? { ResFacts(pp); }
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert HashTop(pp).Hit? ==> o == HashRef(U("unhashable_input"), HashTop(pp).reason, if |HashTop(pp).detail| > 200 then HashTop(pp).detail[..200] else HashTop(pp).detail, [U("REFUSED_UNHASHABLE_INPUT")]);
  assert HashTop(pp).NoHit? && !Known(F(pp, K_PROFILE)) ==> o == ProfRef(U("unknown_profile"), PDET + Got(F(pp, K_PROFILE)), [U("REFUSED_UNKNOWN_PROFILE")]);
  assert HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) && |SInvalid(pp)| > 0 ==> o == InvRef(U("invalid_input"), SInvalid(pp), IDET, [U("REFUSED_INVALID_INPUT")]);
  assert HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) && |SInvalid(pp)| == 0 && |SUnk(Rows(pp))| + |SBad(Rows(pp))| > 0 ==> o == CritRef(if |SUnk(Rows(pp))| > 0 then U("unknown_criterion") else U("invalid_status"), SUnk(Rows(pp)), SBad(Rows(pp)), CRITERIA_IDS, CDET, [if |SUnk(Rows(pp))| > 0 then U("REFUSED_UNKNOWN_CRITERION") else U("REFUSED_INVALID_STATUS")]);
  assert o.Res? <==> HashTop(pp).NoHit? && Known(F(pp, K_PROFILE)) && |SInvalid(pp)| == 0 && |SUnk(Rows(pp))| + |SBad(Rows(pp))| == 0;
  assert o.Res? ==> F(pp, K_PROFILE) == Some(JStr(o.cites.profile)) && o.cites == CitesOf(o.cites.profile) && o.exitDeclared == (Lookup(Obj(F(pp, K_EXIT)), K_PRES) == Some(JBool(true))) && o.exitNote == (if o.exitDeclared then JNull else JStr(Note(o.cites.profile)));
  assert o.Res? ==> forall k, l :: 0 <= k < l < |o.gaps| ==> SLess(o.gaps[k].id, o.gaps[l].id);
  assert o.Res? ==> forall g :: g in o.gaps <==> exists i :: 0 <= i < |Rows(pp)| && StOf(Rows(pp)[i]) != MET && g == SGap(o.cites.profile, Rows(pp)[i]);
  assert o.Res? ==> var t := Obj(F(pp, K_TP)); o.breaches == if o.cites.profile == GENERIC then (if Num(t, CUST) > 250.0 then [Breach(CUST, Num(t, CUST), 250.0, G_K_CUSTOMER_CAP)] else []) else (if Num(t, DUR) > 12.0 then [Breach(DUR, Num(t, DUR), 12.0, C_K_DURATION_MONTHS)] else []);
  assert o.Res? ==> var s := Obj(F(pp, K_SG)); var p := o.cites.profile; o.missing == MissOne(p, s, U("consumer_redress")) + MissOne(p, s, U("aml_cft_controls")) + MissOne(p, s, U("data_protection")) + MissOne(p, s, U("disclosure_to_participants"));
  assert o.Res? ==> o.verdict == if MandNotMet(o.gaps) || !o.exitDeclared then U("NOT_ELIGIBLE") else if |o.gaps| + |o.breaches| + |o.missing| > 0 then U("READY_WITH_GAPS") else U("READY");
  assert o.Res? ==> o.warnings == (if MandNotMet(o.gaps) then [U("MANDATORY_CRITERION_NOT_MET")] else []) + (if o.exitDeclared then [] else [U("EXIT_PLAN_MISSING")]) + (if |o.breaches| > 0 then [U("PARAMETER_CAP_BREACHED")] else []) + (if |o.missing| > 0 then [U("SAFEGUARDS_MISSING")] else []);
}

// ---- proofs ----
lemma Dispatch(pp: Opt)
  ensures Compute(pp) == if HashTop(pp).Hit? then HashRef(U("unhashable_input"), HashTop(pp).reason, Cut(HashTop(pp).detail), [U("REFUSED_UNHASHABLE_INPUT")])
    else if !Known(F(pp, K_PROFILE)) then ProfRef(U("unknown_profile"), PDET + Got(F(pp, K_PROFILE)), [U("REFUSED_UNKNOWN_PROFILE")])
    else if |Invalid(pp)| > 0 then InvRef(U("invalid_input"), Invalid(pp), IDET, [U("REFUSED_INVALID_INPUT")])
    else if |Unk(Rows(pp), 0)| > 0 || |BadSt(Rows(pp), 0)| > 0 then CritRef(if |Unk(Rows(pp), 0)| > 0 then U("unknown_criterion") else U("invalid_status"), Unk(Rows(pp), 0), BadSt(Rows(pp), 0), CRITERIA_IDS, CDET, [if |Unk(Rows(pp), 0)| > 0 then U("REFUSED_UNKNOWN_CRITERION") else U("REFUSED_INVALID_STATUS")])
    else Assess(F(pp, K_PROFILE).v.s, Rows(pp), Obj(F(pp, K_TP)), Obj(F(pp, K_SG)), Obj(F(pp, K_EXIT)))
{ reveal Compute(); }

lemma FlatRows(rows: seq<J>, i: nat) requires i <= |rows|
  ensures RowsBad(rows, i) == SFlat(seq(|rows| - i, k requires 0 <= k < |rows| - i => RowBad(rows, i + k)))
  decreases |rows| - i
{
  if i < |rows| {
    FlatRows(rows, i + 1);
    var s := seq(|rows| - i, k requires 0 <= k < |rows| - i => RowBad(rows, i + k));
    assert s[1..] == seq(|rows| - (i + 1), k requires 0 <= k < |rows| - (i + 1) => RowBad(rows, i + 1 + k));
  }
}
lemma InvalidEq(pp: Opt) ensures Invalid(pp) == SInvalid(pp)
{
  var c := F(pp, K_CRIT);
  if c.Some? && c.v.JArr? && |c.v.a| > 0 {
    FlatRows(c.v.a, 0);
    assert seq(|c.v.a| - 0, k requires 0 <= k < |c.v.a| - 0 => RowBad(c.v.a, 0 + k)) == seq(|c.v.a|, i requires 0 <= i < |c.v.a| => RowBad(c.v.a, i));
    assert RowsBad(c.v.a, 0) == SCritBad(pp);
  }
  var tp := F(pp, K_TP);
  if IsObj(tp) {
    var t := tp.v.o;
    assert STpBad(tp) == Iff(!BInt(Lookup(t, DUR), 1200.0), U("test_parameters.duration_months")) + Iff(!BInt(Lookup(t, CUST), 1000000000.0), U("test_parameters.customer_cap")) + Iff(Lookup(t, VPC).Some? && !Count(Lookup(t, VPC).v), U("test_parameters.value_cap_per_customer")) + Iff(Lookup(t, AGG).Some? && !Count(Lookup(t, AGG).v), U("test_parameters.aggregate_value_cap")) + Iff(Lookup(t, ECT).Some? && !StrArr(Lookup(t, ECT).v), U("test_parameters.eligible_customer_types"));
  }
}
lemma UnkEq(rows: seq<J>, i: nat) requires i <= |rows| ensures Unk(rows, i) == SUnk(rows[i..]) decreases |rows| - i
{ if i < |rows| { UnkEq(rows, i + 1); assert rows[i..][1..] == rows[i + 1..]; } }
lemma BadEq(rows: seq<J>, i: nat) requires i <= |rows| ensures BadSt(rows, i) == SBad(rows[i..]) decreases |rows| - i
{ if i < |rows| { BadEq(rows, i + 1); assert rows[i..][1..] == rows[i + 1..]; } }

lemma FlatEmpty(s: seq<seq<seq<int>>>) requires |SFlat(s)| == 0 ensures forall k :: 0 <= k < |s| ==> |s[k]| == 0 decreases |s|
{ if |s| > 0 { FlatEmpty(s[1..]); forall k | 1 <= k < |s| ensures |s[k]| == 0 { assert s[k] == s[1..][k - 1]; } } }
lemma AllKnown(rows: seq<J>) requires |SUnk(rows)| == 0 ensures forall i :: 0 <= i < |rows| ==> KnownId(rows[i]) decreases |rows|
{ if |rows| > 0 { AllKnown(rows[1..]); forall i | 1 <= i < |rows| ensures KnownId(rows[i]) { assert rows[i] == rows[1..][i - 1]; } } }
lemma ProtoNotId() ensures PROTO !in CRITERIA_IDS
{ assert PROTO[0] == 95; assert INNOV[0] != 95 && CONS[0] != 95 && BENCH[0] != 95 && RES[0] != 95 && CRISK[0] != 95 && LEGAL[0] != 95; }
lemma NoDup(pp: Opt) requires |SInvalid(pp)| == 0 && |SUnk(Rows(pp))| == 0
  ensures forall i, j :: 0 <= j < i < |Rows(pp)| ==> IdOf(Rows(pp)[j]) != IdOf(Rows(pp)[i])
{
  var rows := Rows(pp);
  var c := F(pp, K_CRIT);
  assert |SCritBad(pp)| == 0;
  assert c.Some? && c.v.JArr? && |c.v.a| > 0;
  var s := seq(|c.v.a|, i requires 0 <= i < |c.v.a| => RowBad(c.v.a, i));
  FlatEmpty(s);
  AllKnown(rows);
  ProtoNotId();
  forall i, j | 0 <= j < i < |rows| ensures IdOf(rows[j]) != IdOf(rows[i]) {
    assert |s[i]| == 0;
    if rows[i].JObj? { assert !Dup(rows, i); }
  }
}
lemma FindSome(rows: seq<J>, id: seq<int>)
  ensures Find(rows, id).Some? ==> exists i :: 0 <= i < |rows| && Find(rows, id).v == rows[i] && IdOf(rows[i]) == Some(JStr(id))
  decreases |rows|
{ if |rows| > 0 && IdOf(rows[0]) != Some(JStr(id)) { FindSome(rows[1..], id); if Find(rows, id).Some? { var i :| 0 <= i < |rows[1..]| && Find(rows[1..], id).v == rows[1..][i] && IdOf(rows[1..][i]) == Some(JStr(id)); assert rows[i + 1] == rows[1..][i]; } } }
lemma FindFirst(rows: seq<J>, id: seq<int>, i: nat) requires i < |rows| && IdOf(rows[i]) == Some(JStr(id)) && forall j :: 0 <= j < i ==> IdOf(rows[j]) != Some(JStr(id))
  ensures Find(rows, id) == Some(rows[i])
  decreases i
{ if i > 0 { assert rows[1..][i - 1] == rows[i]; FindFirst(rows[1..], id, i - 1); } }
lemma GapsMem(p: seq<int>, rows: seq<J>, k: nat) requires k <= 6
  ensures forall g :: g in GapsFrom(p, rows, k) <==> exists m :: k <= m < 6 && Find(rows, SORTED_IDS[m]).Some? && StOf(Find(rows, SORTED_IDS[m]).v) != MET && g == Gap(SORTED_IDS[m], StOf(Find(rows, SORTED_IDS[m]).v), Mand(p, SORTED_IDS[m]), CritCite(p, SORTED_IDS[m]), EvOf(Find(rows, SORTED_IDS[m]).v))
  decreases 6 - k
{ if k < 6 { GapsMem(p, rows, k + 1); } }
lemma SortedConst() ensures forall a, b :: 0 <= a < b < 6 ==> SLess(SORTED_IDS[a], SORTED_IDS[b])
{
  assert SLess(BENCH, CONS) && SLess(BENCH, CRISK) && SLess(BENCH, INNOV) && SLess(BENCH, LEGAL) && SLess(BENCH, RES);
  assert CONS[0] == CRISK[0] && CONS[1..] == U("onsumer_benefit") && CRISK[1..] == U("ustomer_risk") && SLess(CONS[1..], CRISK[1..]);
  assert SLess(CONS, CRISK) && SLess(CONS, INNOV) && SLess(CONS, LEGAL) && SLess(CONS, RES);
  assert SLess(CRISK, INNOV) && SLess(CRISK, LEGAL) && SLess(CRISK, RES) && SLess(INNOV, LEGAL) && SLess(INNOV, RES) && SLess(LEGAL, RES);
}
lemma GapsSorted(p: seq<int>, rows: seq<J>, k: nat) requires k <= 6
  ensures forall a :: 0 <= a < |GapsFrom(p, rows, k)| ==> exists m :: k <= m < 6 && GapsFrom(p, rows, k)[a].id == SORTED_IDS[m]
  ensures forall a, b :: 0 <= a < b < |GapsFrom(p, rows, k)| ==> SLess(GapsFrom(p, rows, k)[a].id, GapsFrom(p, rows, k)[b].id)
  decreases 6 - k
{
  if k < 6 {
    GapsSorted(p, rows, k + 1);
    SortedConst();
    var g := GapsFrom(p, rows, k);
    var t := GapsFrom(p, rows, k + 1);
    var r := Find(rows, SORTED_IDS[k]);
    if r.Some? && StOf(r.v) != MET {
      assert g == [g[0]] + t && g[0].id == SORTED_IDS[k];
      forall a | 0 <= a < |g| ensures exists m :: k <= m < 6 && g[a].id == SORTED_IDS[m] {
        if a == 0 { assert g[a].id == SORTED_IDS[k]; } else { assert g[a] == t[a - 1]; var m :| k + 1 <= m < 6 && t[a - 1].id == SORTED_IDS[m]; assert g[a].id == SORTED_IDS[m]; }
      }
      forall a, b | 0 <= a < b < |g| ensures SLess(g[a].id, g[b].id) {
        assert g[b] == t[b - 1];
        var m :| k + 1 <= m < 6 && t[b - 1].id == SORTED_IDS[m];
        if a == 0 { assert SLess(SORTED_IDS[k], SORTED_IDS[m]); } else { assert g[a] == t[a - 1]; }
      }
    } else {
      assert g == t;
      forall a | 0 <= a < |g| ensures exists m :: k <= m < 6 && g[a].id == SORTED_IDS[m] { var m :| k + 1 <= m < 6 && t[a].id == SORTED_IDS[m]; }
    }
  } else { assert GapsFrom(p, rows, k) == []; }
}
lemma GapsExact(pp: Opt, p: seq<int>) requires |SInvalid(pp)| == 0 && |SUnk(Rows(pp))| == 0
  ensures forall g :: g in GapsFrom(p, Rows(pp), 0) <==> exists i :: 0 <= i < |Rows(pp)| && StOf(Rows(pp)[i]) != MET && g == SGap(p, Rows(pp)[i])
{
  var rows := Rows(pp);
  GapsMem(p, rows, 0);
  NoDup(pp);
  AllKnown(rows);
  forall g ensures g in GapsFrom(p, rows, 0) <==> exists i :: 0 <= i < |rows| && StOf(rows[i]) != MET && g == SGap(p, rows[i]) {
    if g in GapsFrom(p, rows, 0) {
      var m :| 0 <= m < 6 && Find(rows, SORTED_IDS[m]).Some? && StOf(Find(rows, SORTED_IDS[m]).v) != MET && g == Gap(SORTED_IDS[m], StOf(Find(rows, SORTED_IDS[m]).v), Mand(p, SORTED_IDS[m]), CritCite(p, SORTED_IDS[m]), EvOf(Find(rows, SORTED_IDS[m]).v));
      FindSome(rows, SORTED_IDS[m]);
      var i :| 0 <= i < |rows| && Find(rows, SORTED_IDS[m]).v == rows[i] && IdOf(rows[i]) == Some(JStr(SORTED_IDS[m]));
      assert g == SGap(p, rows[i]);
    }
    if exists i :: 0 <= i < |rows| && StOf(rows[i]) != MET && g == SGap(p, rows[i]) {
      var i :| 0 <= i < |rows| && StOf(rows[i]) != MET && g == SGap(p, rows[i]);
      assert KnownId(rows[i]);
      var id := IdOf(rows[i]).v.s;
      assert id in SORTED_IDS;
      var m :| 0 <= m < 6 && SORTED_IDS[m] == id;
      FindFirst(rows, id, i);
      assert g == Gap(SORTED_IDS[m], StOf(Find(rows, SORTED_IDS[m]).v), Mand(p, SORTED_IDS[m]), CritCite(p, SORTED_IDS[m]), EvOf(Find(rows, SORTED_IDS[m]).v));
    }
  }
}
lemma KeysDistinct() ensures AGG != CUST && AGG != DUR && AGG != VPC && CUST != DUR && CUST != VPC && DUR != VPC && GENERIC != CBOB
{ assert |AGG| == 19 && |CUST| == 12 && |DUR| == 15 && |VPC| == 22 && |GENERIC| == 7 && |CBOB| == 4; }
lemma AssessFacts(p: seq<int>, rows: seq<J>, tp: seq<(seq<int>, J)>, sg: seq<(seq<int>, J)>, ep: seq<(seq<int>, J)>)
  requires p == GENERIC || p == CBOB
  ensures var o := Assess(p, rows, tp, sg, ep); o.Res? && o.gaps == GapsFrom(p, rows, 0) && o.cites == CitesOf(p) && o.cites.profile == p && o.exitDeclared == (Lookup(ep, K_PRES) == Some(JBool(true))) && o.exitNote == (if o.exitDeclared then JNull else JStr(Note(p)))
  ensures var o := Assess(p, rows, tp, sg, ep); o.breaches == if p == GENERIC then (if Num(tp, CUST) > 250.0 then [Breach(CUST, Num(tp, CUST), 250.0, G_K_CUSTOMER_CAP)] else []) else (if Num(tp, DUR) > 12.0 then [Breach(DUR, Num(tp, DUR), 12.0, C_K_DURATION_MONTHS)] else [])
  ensures var o := Assess(p, rows, tp, sg, ep); o.missing == MissOne(p, sg, U("consumer_redress")) + MissOne(p, sg, U("aml_cft_controls")) + MissOne(p, sg, U("data_protection")) + MissOne(p, sg, U("disclosure_to_participants"))
  ensures var o := Assess(p, rows, tp, sg, ep); o.verdict == (if MandNotMet(o.gaps) || !o.exitDeclared then U("NOT_ELIGIBLE") else if |o.gaps| + |o.breaches| + |o.missing| > 0 then U("READY_WITH_GAPS") else U("READY"))
  ensures var o := Assess(p, rows, tp, sg, ep); o.warnings == (if MandNotMet(o.gaps) then [U("MANDATORY_CRITERION_NOT_MET")] else []) + (if o.exitDeclared then [] else [U("EXIT_PLAN_MISSING")]) + (if |o.breaches| > 0 then [U("PARAMETER_CAP_BREACHED")] else []) + (if |o.missing| > 0 then [U("SAFEGUARDS_MISSING")] else [])
{
  reveal Assess();
  KeysDistinct();
  var gaps := GapsFrom(p, rows, 0);
  assert (exists k :: 0 <= k < |gaps| && gaps[k].mandatory && gaps[k].status == NMET) == MandNotMet(gaps) by {
    if MandNotMet(gaps) { var g :| g in gaps && g.mandatory && g.status == NMET; var k :| 0 <= k < |gaps| && gaps[k] == g; }
  }
}
lemma ResFacts(pp: Opt) requires Compute(pp).Res?
  ensures var o := Compute(pp); F(pp, K_PROFILE) == Some(JStr(o.cites.profile)) && o == Assess(o.cites.profile, Rows(pp), Obj(F(pp, K_TP)), Obj(F(pp, K_SG)), Obj(F(pp, K_EXIT)))
  ensures var o := Compute(pp); forall k, l :: 0 <= k < l < |o.gaps| ==> SLess(o.gaps[k].id, o.gaps[l].id)
  ensures var o := Compute(pp); forall g :: g in o.gaps <==> exists i :: 0 <= i < |Rows(pp)| && StOf(Rows(pp)[i]) != MET && g == SGap(o.cites.profile, Rows(pp)[i])
{
  Dispatch(pp);
  InvalidEq(pp);
  UnkEq(Rows(pp), 0);
  assert Rows(pp)[0..] == Rows(pp);
  var p := F(pp, K_PROFILE).v.s;
  AssessFacts(p, Rows(pp), Obj(F(pp, K_TP)), Obj(F(pp, K_SG)), Obj(F(pp, K_EXIT)));
  GapsSorted(p, Rows(pp), 0);
  GapsExact(pp, p);
}

// ---- witness lemmas ----
lemma WitnessWalk()
  ensures Walk(JNum(9007199254740992.0), U("pp"), 1, 0) == (Hit(UNSAFE, U("pp") + U(": unsafe_integer")), 1)
  ensures Walk(JNum(-9007199254740992.0), U("pp"), 1, 0).0.Hit? && Walk(JNum(9007199254740991.0), U("pp"), 1, 0) == (NoHit, 1) && Walk(JNum(-9007199254740991.0), U("pp"), 1, 0).0 == NoHit
  ensures Walk(JNull, U("pp"), 505, 7) == (Hit(LIMIT, U("pp") + U(": too_deep")), 7) && Walk(JNull, U("pp"), 504, 198999) == (NoHit, 199000)
  ensures Walk(JBool(true), U("pp"), 504, 199000) == (Hit(LIMIT, U("pp") + U(": too_many_values")), 199001)
{ }
lemma {:fuel SLess, 3} {:fuel InsIdx, 3} {:fuel SortIdx, 3} {:fuel WalkKids, 4} WitnessOrder()
  ensures Walk(JObj([(U("b"), JNum(9007199254740992.0)), (U("a"), JNum(-9007199254740992.0))]), U("pp"), 1, 0).0 == Hit(UNSAFE, U("pp") + U(".") + U("a") + U(": unsafe_integer"))
  ensures Walk(JArr([JNull, JNum(9007199254740992.0)]), U("pp"), 1, 0).0 == Hit(UNSAFE, U("pp") + U("[") + [49] + U("]") + U(": unsafe_integer"))
{
  assert U("a")[0] == 97 && U("b")[0] == 98;
  assert SLess(U("a"), U("b")) && !SLess(U("b"), U("a"));
  assert SortIdx([(U("b"), JNum(9007199254740992.0)), (U("a"), JNum(-9007199254740992.0))], 2) == [1, 0];
}
lemma WitnessChecks()
  ensures BInt(Some(JNum(1200.0)), 1200.0) && !BInt(Some(JNum(1201.0)), 1200.0) && !BInt(Some(JNum(12.5)), 1200.0) && BInt(Some(JNum(0.0)), 12.0) && !BInt(Some(JNum(-1.0)), 12.0) && !BInt(Some(JStr(U("12"))), 1200.0)
  ensures Count(JNum(9007199254740991.0)) && !Count(JNum(9007199254740992.0)) && Count(JNum(0.0)) && !Count(JNum(-0.5)) && StrArr(JArr([JStr([])])) && !StrArr(JArr([JNull]))
  ensures Got(None) == U("null") && Got(Some(JNull)) == U("null") && Got(Some(JArr([]))) == U("array") && Got(Some(JNum(1.0))) == U("number") && Got(Some(JBool(false))) == U("boolean") && Got(Some(JObj([]))) == U("object")
{ assert JArr([JNull]).a[0] == JNull; assert !JArr([JNull]).a[0].JStr?; }
lemma {:fuel Lookup, 3} {:fuel Extra, 3} WitnessRows()
  ensures var rows := [JObj([(K_CID, JStr(INNOV)), (U("x"), JNull)]), JNum(1.0), JObj([(K_CID, JStr(INNOV)), (K_EV, JNum(2.0))])]; RowBad(rows, 1) == [U("criteria[") + [49] + U("]")] && Dup(rows, 2) && !Dup(rows, 0) && RowBad(rows, 0) == [U("criteria[") + [48] + U("]") + U(".") + U("x")]
  ensures var rows := [JObj([(K_CID, JStr(PROTO))]), JObj([(K_CID, JStr(PROTO))])]; !Dup(rows, 1)
  ensures var r := JObj([(K_CID, JStr(INNOV)), (K_STATUS, JStr(U("MET")))]); KnownId(r) && !GoodStatus(r) && !KnownId(JObj([(K_CID, JStr(U("nope")))])) && GoodStatus(JObj([(K_STATUS, JStr(PMET))]))
{
  assert U("x") !in ROW_KEYS by { assert |U("x")| == 1; }
  assert K_EV in ROW_KEYS;
  var rows := [JObj([(K_CID, JStr(INNOV)), (U("x"), JNull)]), JNum(1.0), JObj([(K_CID, JStr(INNOV)), (K_EV, JNum(2.0))])];
  assert IdOf(rows[0]) == Some(JStr(INNOV)) && IdOf(rows[2]) == Some(JStr(INNOV));
  assert INNOV != PROTO by { assert |INNOV| == 10 && |PROTO| == 9; }
  assert Dup(rows, 2);
  assert U("x") != K_CID && U("x") != K_STATUS;
  assert Extra(rows[0].o, U("criteria[") + [48] + U("]") + U(".")) == [U("criteria[") + [48] + U("]") + U(".") + U("x")];
  assert U("MET") != MET && U("MET") != PMET && U("MET") != NMET by { assert U("MET")[0] == 77 && MET[0] == 109 && PMET[0] == 112 && NMET[0] == 110; }
  assert U("nope") !in CRITERIA_IDS by { assert |U("nope")| == 4; }
}
