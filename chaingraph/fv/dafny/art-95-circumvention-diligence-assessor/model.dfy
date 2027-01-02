// Circumvention diligence assessor: scores due-diligence evidence and a
// no-Russia clause for controlled goods, then reports a diligence grade,
// a liability allocation, documentation gaps and a diversion-risk flag.
// Raw values arrive as tagged values; every default, test, weight, threshold,
// rounding step and fault condition is applied here.

datatype NumIn = NNaN | NPosInf | NNegInf | NFin(num: int, den: int)

datatype J =
  JMiss
| JNull
| JBool(b: bool)
| JNum(n: NumIn)
| JStr(s: string)
| JArr(a: seq<J>)
| JObj(kv: seq<(string, J)>)
| JBig(s: string)
| JOther

datatype Input = Input(
  ppNull: bool,
  tx: J,
  goods: J,
  jur: J,
  clause: J,
  dd: J
)

datatype Output = Output(
  diligenceGrade: string,
  ddScorePct: int,
  liabilityAllocation: string,
  noRussiaClauseStatus: J,
  controlledGoodsFlag: bool,
  ddGaps: seq<string>,
  diversionRiskFlag: bool,
  eu20thPackageNote: string,
  keyDateEu20th: string,
  referenceVersion: string,
  note: string
)

datatype Result = Fault(field: string) | Ok(payload: Output)

const EuDate: string := "2026-04-23"
const EuNote: string := "EU 20th sanctions package (2026-04-23) mandates no-Russia clause for controlled goods. Documented due diligence shifts liability to the buyer. Verify current scope against EU Official Journal."
const RefVersion: string := "2026-06"
const NoteText: string := "DECISION-SUPPORT DRAFT. Not legal advice. Consult EU sanctions legal counsel. Verify controlled-goods categories against current EU Reg. 833/2014 as amended by the 20th package."
const GapKyc: string := "KYC on immediate counterparty not documented"
const GapUbo: string := "Ultimate beneficial owner verification not documented"
const GapEndUse: string := "End-use certificate from buyer not documented"
const GapDiversion: string := "Diversion-check (destination vs declared end-user) not documented"
const GapNoRussia: string := "No-Russia clause absent — EU 20th package requires it for controlled goods (2026-04-23)"

// ---- integer rounding ----

function FloorDiv(a: int, b: int): int
  requires b > 0
{
  if a >= 0 then a / b else -((-a + b - 1) / b)
}

// Math.round(n / d) for d > 0: half ties go toward positive infinity.
function RoundHalfUpDiv(n: int, d: int): int
  requires d > 0
{
  FloorDiv(2 * n + d, 2 * d)
}

// ---- substring and list tests ----

// True when needle[j..] matches hay[k+j..].
function {:fuel 40} MatchAt(hay: string, needle: string, k: int, j: int): bool
  requires 0 <= k && 0 <= j
  decreases |needle| - j
{
  if j >= |needle| then true
  else if k + j >= |hay| then false
  else if hay[k + j] != needle[j] then false
  else MatchAt(hay, needle, k, j + 1)
}

// True when needle occurs in hay at or after position k.
function {:fuel 40} ContainsFrom(hay: string, needle: string, k: int): bool
  requires 0 <= k <= |hay|
  decreases |hay| - k
{
  if |needle| == 0 then true
  else if k + |needle| > |hay| then false
  else if MatchAt(hay, needle, k, 0) then true
  else ContainsFrom(hay, needle, k + 1)
}

function {:fuel 40} Contains(hay: string, needle: string): bool
{
  ContainsFrom(hay, needle, 0)
}

// True when some list element is exactly the string s.
function {:fuel 24} AnyEqFrom(a: seq<J>, s: string, k: int): bool
  requires 0 <= k <= |a|
  decreases |a| - k
{
  if k >= |a| then false
  else if a[k].JStr? && a[k].s == s then true
  else AnyEqFrom(a, s, k + 1)
}

function AnyEq(a: seq<J>, s: string): bool
{
  AnyEqFrom(a, s, 0)
}

// True when some string element contains x or contains y.
function {:fuel 24} AnyHasFrom(a: seq<J>, x: string, y: string, k: int): bool
  requires 0 <= k <= |a|
  decreases |a| - k
{
  if k >= |a| then false
  else if a[k].JStr? && (Contains(a[k].s, x) || Contains(a[k].s, y)) then true
  else AnyHasFrom(a, x, y, k + 1)
}

function AnyHas(a: seq<J>, x: string, y: string): bool
{
  AnyHasFrom(a, x, y, 0)
}

// True when every element of the list is a string.
function {:fuel 24} AllStrFrom(a: seq<J>, k: int): bool
  requires 0 <= k <= |a|
  decreases |a| - k
{
  if k >= |a| then true
  else a[k].JStr? && AllStrFrom(a, k + 1)
}

function AllStr(a: seq<J>): bool
{
  AllStrFrom(a, 0)
}

// ---- value reading ----

function Truthy(j: J): bool
{
  if j.JMiss? || j.JNull? then false
  else if j.JBool? then j.b
  else if j.JNum? then (if j.n.NFin? then j.n.num != 0 else if j.n.NNaN? then false else true)
  else if j.JStr? then j.s != ""
  else if j.JBig? then j.s != "0"
  else true
}

// Goods text after the missing-value default; a string here is already lowercase.
function GoodsText(g: J): string
{
  if g.JMiss? then "general" else if g.JStr? then g.s else ""
}

// Jurisdiction text: a string is already lowercase, any other allowed value is falsy.
function JurText(j: J): string
{
  if j.JStr? then j.s else ""
}

// ---- model rules ----

function IsControlled(gs: string): bool
{
  Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods")
    || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts")
    || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology")
    || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods")
}

function ScoreOf(i: Input): int
{
  var evs := if i.dd.JArr? then i.dd.a else [];
  (if AnyHas(evs, "kyc counterparty", "kyc_counterparty") then 20 else 0)
    + (if AnyHas(evs, "beneficial owner check", "beneficial_owner_check") then 20 else 0)
    + (if AnyHas(evs, "end use certificate", "end_use_certificate") then 20 else 0)
    + (if AnyHas(evs, "diversion check", "diversion_check") then 15 else 0)
    + (if AnyHas(evs, "no russia clause", "no_russia_clause") then 15 else 0)
    + (if AnyHas(evs, "transaction monitoring", "transaction_monitoring") then 10 else 0)
    + (if i.clause == JStr("present") && !AnyEq(evs, "no_russia_clause") then 15 else 0)
}

function GradeOf(pct: int): string
{
  if pct >= 90 then "A"
  else if pct >= 75 then "B"
  else if pct >= 55 then "C"
  else if pct >= 35 then "D"
  else "F"
}

function LiabilityOf(controlled: bool, clausePresent: bool, ddAdequate: bool): string
{
  if !controlled then "not_applicable"
  else if clausePresent && ddAdequate then "liability_shifted_to_buyer"
  else if clausePresent && !ddAdequate then "partial_seller_liability"
  else "seller_liable"
}

function GapsOf(i: Input): seq<string>
{
  var evs := if i.dd.JArr? then i.dd.a else [];
  var gs := GoodsText(i.goods);
  (if !AnyEq(evs, "kyc") && !AnyEq(evs, "kyc_counterparty") then [GapKyc] else [])
    + (if !AnyEq(evs, "beneficial") && !AnyEq(evs, "ubo") then [GapUbo] else [])
    + (if !AnyEq(evs, "end_use") && !AnyEq(evs, "end use") then [GapEndUse] else [])
    + (if !AnyEq(evs, "diversion") && !AnyEq(evs, "country") then [GapDiversion] else [])
    + (if i.clause != JStr("present") && IsControlled(gs) then [GapNoRussia] else [])
}

function DiversionOf(i: Input): bool
{
  var cj := JurText(i.jur);
  Contains(cj, "ae") || Contains(cj, "tr") || Contains(cj, "am") || Contains(cj, "ge")
    || Contains(cj, "kz") || Contains(cj, "rs") || Contains(cj, "in") || Contains(cj, "hk")
}

function FaultOf(i: Input): string
{
  if i.ppNull then "policy_parameters"
  else if i.tx.JNull? then "transaction"
  else if !(i.goods.JMiss? || i.goods.JStr?) then "goods_category"
  else if !(i.dd.JMiss? || (i.dd.JArr? && AllStr(i.dd.a))) then "dd_evidence"
  else if Truthy(i.jur) && !i.jur.JStr? then "counterparty_jurisdiction"
  else ""
}

function Compute(i: Input): Output
{
  var gs := GoodsText(i.goods);
  var controlled := IsControlled(gs);
  var score := ScoreOf(i);
  var pct := RoundHalfUpDiv(score * 100, 100);
  var clausePresent := i.clause == JStr("present");
  var ddAdequate := pct >= 75;
  Output(
    GradeOf(pct),
    pct,
    LiabilityOf(controlled, clausePresent, ddAdequate),
    (if i.clause.JMiss? then JStr("absent") else i.clause),
    controlled,
    GapsOf(i),
    DiversionOf(i),
    EuNote,
    EuDate,
    RefVersion,
    NoteText
  )
}

// ---- TwinCompute: one restated property per output field and fault ----

method TwinCompute(i: Input) returns (o: Result)
  ensures o.Fault? <==> (i.ppNull || i.tx.JNull? || (!i.goods.JMiss? && !i.goods.JStr?) || (!i.dd.JMiss? && (!i.dd.JArr? || !AllStr(i.dd.a))) || (Truthy(i.jur) && !i.jur.JStr?))
  ensures o.Fault? ==> o.field == (if i.ppNull then "policy_parameters" else if i.tx.JNull? then "transaction" else if !(i.goods.JMiss? || i.goods.JStr?) then "goods_category" else if !(i.dd.JMiss? || (i.dd.JArr? && AllStr(i.dd.a))) then "dd_evidence" else "counterparty_jurisdiction")
  ensures o.Ok? ==> var evs := if i.dd.JArr? then i.dd.a else []; var s := (if AnyHas(evs, "kyc counterparty", "kyc_counterparty") then 20 else 0) + (if AnyHas(evs, "beneficial owner check", "beneficial_owner_check") then 20 else 0) + (if AnyHas(evs, "end use certificate", "end_use_certificate") then 20 else 0) + (if AnyHas(evs, "diversion check", "diversion_check") then 15 else 0) + (if AnyHas(evs, "no russia clause", "no_russia_clause") then 15 else 0) + (if AnyHas(evs, "transaction monitoring", "transaction_monitoring") then 10 else 0) + (if i.clause == JStr("present") && !AnyEq(evs, "no_russia_clause") then 15 else 0); o.payload.ddScorePct == RoundHalfUpDiv(s * 100, 100)
  ensures o.Ok? ==> o.payload.diligenceGrade == (if o.payload.ddScorePct >= 90 then "A" else if o.payload.ddScorePct >= 75 then "B" else if o.payload.ddScorePct >= 55 then "C" else if o.payload.ddScorePct >= 35 then "D" else "F")
  ensures o.Ok? ==> var gs := if i.goods.JMiss? then "general" else i.goods.s; o.payload.liabilityAllocation == (if !(Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods") || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts") || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology") || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods")) then "not_applicable" else if i.clause == JStr("present") && o.payload.ddScorePct >= 75 then "liability_shifted_to_buyer" else if i.clause == JStr("present") && !(o.payload.ddScorePct >= 75) then "partial_seller_liability" else "seller_liable")
  ensures o.Ok? ==> o.payload.noRussiaClauseStatus == (if i.clause.JMiss? then JStr("absent") else i.clause)
  ensures o.Ok? ==> var gs := if i.goods.JMiss? then "general" else i.goods.s; o.payload.controlledGoodsFlag == (Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods") || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts") || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology") || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods"))
  ensures o.Ok? ==> var evs := if i.dd.JArr? then i.dd.a else []; var gs := if i.goods.JMiss? then "general" else i.goods.s; o.payload.ddGaps == ((if !AnyEq(evs, "kyc") && !AnyEq(evs, "kyc_counterparty") then ["KYC on immediate counterparty not documented"] else []) + (if !AnyEq(evs, "beneficial") && !AnyEq(evs, "ubo") then ["Ultimate beneficial owner verification not documented"] else []) + (if !AnyEq(evs, "end_use") && !AnyEq(evs, "end use") then ["End-use certificate from buyer not documented"] else []) + (if !AnyEq(evs, "diversion") && !AnyEq(evs, "country") then ["Diversion-check (destination vs declared end-user) not documented"] else []) + (if i.clause != JStr("present") && (Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods") || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts") || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology") || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods")) then ["No-Russia clause absent — EU 20th package requires it for controlled goods (2026-04-23)"] else []))
  ensures o.Ok? ==> o.payload.diversionRiskFlag == (Contains(JurText(i.jur), "ae") || Contains(JurText(i.jur), "tr") || Contains(JurText(i.jur), "am") || Contains(JurText(i.jur), "ge") || Contains(JurText(i.jur), "kz") || Contains(JurText(i.jur), "rs") || Contains(JurText(i.jur), "in") || Contains(JurText(i.jur), "hk"))
  ensures o.Ok? ==> o.payload.eu20thPackageNote == "EU 20th sanctions package (2026-04-23) mandates no-Russia clause for controlled goods. Documented due diligence shifts liability to the buyer. Verify current scope against EU Official Journal."
  ensures o.Ok? ==> o.payload.keyDateEu20th == "2026-04-23"
  ensures o.Ok? ==> o.payload.referenceVersion == "2026-06"
  ensures o.Ok? ==> o.payload.note == "DECISION-SUPPORT DRAFT. Not legal advice. Consult EU sanctions legal counsel. Verify controlled-goods categories against current EU Reg. 833/2014 as amended by the 20th package."
{
  if FaultOf(i) != "" {
    o := Fault(FaultOf(i));
  } else {
    o := Ok(Compute(i));
  }
}

method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}

method AssertSpec(i: Input)
{
  hide *;
  var o := TwinCompute(i);
  assert o.Fault? <==> (i.ppNull || i.tx.JNull? || (!i.goods.JMiss? && !i.goods.JStr?) || (!i.dd.JMiss? && (!i.dd.JArr? || !AllStr(i.dd.a))) || (Truthy(i.jur) && !i.jur.JStr?));
  assert o.Fault? ==> o.field == (if i.ppNull then "policy_parameters" else if i.tx.JNull? then "transaction" else if !(i.goods.JMiss? || i.goods.JStr?) then "goods_category" else if !(i.dd.JMiss? || (i.dd.JArr? && AllStr(i.dd.a))) then "dd_evidence" else "counterparty_jurisdiction");
  assert o.Ok? ==> var evs := if i.dd.JArr? then i.dd.a else []; var s := (if AnyHas(evs, "kyc counterparty", "kyc_counterparty") then 20 else 0) + (if AnyHas(evs, "beneficial owner check", "beneficial_owner_check") then 20 else 0) + (if AnyHas(evs, "end use certificate", "end_use_certificate") then 20 else 0) + (if AnyHas(evs, "diversion check", "diversion_check") then 15 else 0) + (if AnyHas(evs, "no russia clause", "no_russia_clause") then 15 else 0) + (if AnyHas(evs, "transaction monitoring", "transaction_monitoring") then 10 else 0) + (if i.clause == JStr("present") && !AnyEq(evs, "no_russia_clause") then 15 else 0); o.payload.ddScorePct == RoundHalfUpDiv(s * 100, 100);
  assert o.Ok? ==> o.payload.diligenceGrade == (if o.payload.ddScorePct >= 90 then "A" else if o.payload.ddScorePct >= 75 then "B" else if o.payload.ddScorePct >= 55 then "C" else if o.payload.ddScorePct >= 35 then "D" else "F");
  assert o.Ok? ==> var gs := if i.goods.JMiss? then "general" else i.goods.s; o.payload.liabilityAllocation == (if !(Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods") || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts") || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology") || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods")) then "not_applicable" else if i.clause == JStr("present") && o.payload.ddScorePct >= 75 then "liability_shifted_to_buyer" else if i.clause == JStr("present") && !(o.payload.ddScorePct >= 75) then "partial_seller_liability" else "seller_liable");
  assert o.Ok? ==> o.payload.noRussiaClauseStatus == (if i.clause.JMiss? then JStr("absent") else i.clause);
  assert o.Ok? ==> var gs := if i.goods.JMiss? then "general" else i.goods.s; o.payload.controlledGoodsFlag == (Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods") || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts") || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology") || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods"));
  assert o.Ok? ==> var evs := if i.dd.JArr? then i.dd.a else []; var gs := if i.goods.JMiss? then "general" else i.goods.s; o.payload.ddGaps == ((if !AnyEq(evs, "kyc") && !AnyEq(evs, "kyc_counterparty") then ["KYC on immediate counterparty not documented"] else []) + (if !AnyEq(evs, "beneficial") && !AnyEq(evs, "ubo") then ["Ultimate beneficial owner verification not documented"] else []) + (if !AnyEq(evs, "end_use") && !AnyEq(evs, "end use") then ["End-use certificate from buyer not documented"] else []) + (if !AnyEq(evs, "diversion") && !AnyEq(evs, "country") then ["Diversion-check (destination vs declared end-user) not documented"] else []) + (if i.clause != JStr("present") && (Contains(gs, "dual_use") || Contains(gs, "firearms") || Contains(gs, "military_goods") || Contains(gs, "advanced_technology") || Contains(gs, "aviation_parts") || Contains(gs, "maritime_parts") || Contains(gs, "luxury_goods") || Contains(gs, "critical_industrial") || Contains(gs, "quantum_technology") || Contains(gs, "semiconductor") || Contains(gs, "battlefield_goods")) then ["No-Russia clause absent — EU 20th package requires it for controlled goods (2026-04-23)"] else []));
  assert o.Ok? ==> o.payload.diversionRiskFlag == (Contains(JurText(i.jur), "ae") || Contains(JurText(i.jur), "tr") || Contains(JurText(i.jur), "am") || Contains(JurText(i.jur), "ge") || Contains(JurText(i.jur), "kz") || Contains(JurText(i.jur), "rs") || Contains(JurText(i.jur), "in") || Contains(JurText(i.jur), "hk"));
  assert o.Ok? ==> o.payload.eu20thPackageNote == "EU 20th sanctions package (2026-04-23) mandates no-Russia clause for controlled goods. Documented due diligence shifts liability to the buyer. Verify current scope against EU Official Journal.";
  assert o.Ok? ==> o.payload.keyDateEu20th == "2026-04-23";
  assert o.Ok? ==> o.payload.referenceVersion == "2026-06";
  assert o.Ok? ==> o.payload.note == "DECISION-SUPPORT DRAFT. Not legal advice. Consult EU sanctions legal counsel. Verify controlled-goods categories against current EU Reg. 833/2014 as amended by the 20th package.";
}

// ---- concrete example inputs ----

function FixtureDefault(): Input
{
  Input(false, JMiss, JMiss, JMiss, JMiss, JMiss)
}

function FixtureControlled35(): Input
{
  Input(false, JMiss, JStr("dual_use"), JStr("tr"), JStr("present"),
    JArr([JStr("kyc_counterparty"), JStr("no_russia_clause")]))
}

function FixtureGeneralNoClause(): Input
{
  Input(false, JMiss, JStr("general"), JStr("de"), JStr("absent"),
    JArr([JStr("kyc"), JStr("ubo"), JStr("end_use"), JStr("country")]))
}

function FixtureFalsyJur(): Input
{
  Input(false, JMiss, JStr("dual_use"), JNum(NFin(0, 1)), JStr("present"),
    JArr([JStr("kyc_counterparty"), JStr("no_russia_clause")]))
}

function FixtureBadPp(): Input
{
  Input(true, JMiss, JMiss, JMiss, JMiss, JMiss)
}

function FixtureBadTx(): Input
{
  Input(false, JNull, JMiss, JMiss, JMiss, JMiss)
}

function FixtureBadGoods(): Input
{
  Input(false, JMiss, JNum(NFin(5, 1)), JMiss, JMiss, JMiss)
}

function FixtureBadDdNull(): Input
{
  Input(false, JMiss, JMiss, JMiss, JMiss, JNull)
}

function FixtureBadDdItem(): Input
{
  Input(false, JMiss, JMiss, JMiss, JMiss, JArr([JStr("kyc"), JNum(NFin(1, 1))]))
}

function FixtureBadJur(): Input
{
  Input(false, JMiss, JMiss, JNum(NFin(5, 1)), JMiss, JMiss)
}

// ---- ground facts about the published default input ----

lemma IsControlledGeneralFalse()
  ensures IsControlled("general") == false
{
}

lemma DiversionEmptyFalse()
  ensures DiversionOf(Input(false, JMiss, JMiss, JMiss, JMiss, JMiss)) == false
{
}

lemma ScoreDefault()
  ensures ScoreOf(FixtureDefault()) == 0
{
}

lemma GapsDefault()
  ensures GapsOf(FixtureDefault()) == [GapKyc, GapUbo, GapEndUse, GapDiversion]
{
  IsControlledGeneralFalse();
}

lemma WitnessDefault()
  ensures Compute(FixtureDefault()) == Output("F", 0, "not_applicable", JStr("absent"), false,
    [GapKyc, GapUbo, GapEndUse, GapDiversion], false, EuNote, EuDate, RefVersion, NoteText)
{
  IsControlledGeneralFalse();
  DiversionEmptyFalse();
  ScoreDefault();
  GapsDefault();
}


// ---- ground facts about the controlled-goods example ----

lemma IsControlledDualUseTrue()
  ensures IsControlled("dual_use") == true
{
}

lemma DiversionTrTrue()
  ensures DiversionOf(Input(false, JMiss, JMiss, JStr("tr"), JMiss, JMiss)) == true
{
}

lemma AnyHasControlledKyc()
  ensures AnyHas([JStr("kyc_counterparty"), JStr("no_russia_clause")], "kyc counterparty", "kyc_counterparty") == true
{
}

lemma AnyHasControlledBeneficial()
  ensures AnyHas([JStr("kyc_counterparty"), JStr("no_russia_clause")], "beneficial owner check", "beneficial_owner_check") == false
{
}

lemma AnyHasControlledEndUse()
  ensures AnyHas([JStr("kyc_counterparty"), JStr("no_russia_clause")], "end use certificate", "end_use_certificate") == false
{
}

lemma AnyHasControlledDiversion()
  ensures AnyHas([JStr("kyc_counterparty"), JStr("no_russia_clause")], "diversion check", "diversion_check") == false
{
}

lemma AnyHasControlledNoRussia()
  ensures AnyHas([JStr("kyc_counterparty"), JStr("no_russia_clause")], "no russia clause", "no_russia_clause") == true
{
}

lemma AnyHasControlledMonitoring()
  ensures AnyHas([JStr("kyc_counterparty"), JStr("no_russia_clause")], "transaction monitoring", "transaction_monitoring") == false
{
}

lemma AnyEqControlledNoRussia()
  ensures AnyEq([JStr("kyc_counterparty"), JStr("no_russia_clause")], "no_russia_clause") == true
{
}

lemma ScoreControlled35()
  ensures ScoreOf(FixtureControlled35()) == 35
{
  AnyHasControlledKyc(); AnyHasControlledBeneficial(); AnyHasControlledEndUse();
  AnyHasControlledDiversion(); AnyHasControlledNoRussia(); AnyHasControlledMonitoring();
  AnyEqControlledNoRussia();
}

lemma GapsControlled35()
  ensures GapsOf(FixtureControlled35()) == [GapUbo, GapEndUse, GapDiversion]
{
  IsControlledDualUseTrue();
  AnyEqControlledNoRussia();
}

lemma WitnessControlled35()
  ensures Compute(FixtureControlled35()) == Output("D", 35, "partial_seller_liability", JStr("present"), true,
    [GapUbo, GapEndUse, GapDiversion], true, EuNote, EuDate, RefVersion, NoteText)
{
  IsControlledDualUseTrue();
  DiversionTrTrue();
  ScoreControlled35();
  GapsControlled35();
}
