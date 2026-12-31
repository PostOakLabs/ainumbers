// Target: art-66-fria-postmarket-monitoring-builder
//
// Model of compute(pp).output_payload over the raw input, tagged (JV). All
// defaults, lookups and coercions are here; the driver only tags and shapes.
// Scores are exact reals. round1(v) = floor(v*10 + 1/2)/10 models toFixed(1).
// When a status / oversight / logging value names an Object.prototype member,
// `v in TABLE` is true and the JS score becomes NaN: friaNaN / overallNaN mark
// that, and the real fields then hold the value with those scores taken as 0.

// Constant text of the payload; callers see the names only.
module Text {
  export provides Label, Remediation, OversightPass, OversightWarn, OversightFail, LoggingPass, LoggingWarn, LoggingFail, Skel, IncidentNote, RecUnmapped, RecMapped, BaseRights, WorkerRight, AccessRight, DateNote, TopNote reveals Metric, Skeleton

  datatype Metric = Metric(metric: string, frequency: string, threshold: string, action: string)
  datatype Skeleton = Skeleton(note: string, metrics: seq<Metric>, reviewCadence: string, responsibleFunction: string, dateNote: string)

  function Label(i: int): string
  {
    if i == 0 then "Description of intended use, deployment context, and decision impact (Art 27)"
    else if i == 1 then "Categories of affected persons (consumers, workers, applicants) and population size (Art 27)"
    else if i == 2 then "Fundamental rights and non-discrimination risks identification (Art 27)"
    else if i == 3 then "Human-oversight measures and escalation procedures (Arts 14+27)"
    else if i == 4 then "Risk mitigation measures and residual-risk acceptance (Art 27)"
    else "Internal governance: responsible function, review cadence, sign-off (Art 27)"
  }

  function Remediation(i: int): string
  {
    "Complete: " + Label(i) + ". Verify requirement against EU AI Act Art 27 consolidated text."
  }

  function OversightPass(): string
  {
    "PASS \U{2014} meaningful human oversight in place (Art 14)"
  }

  function OversightWarn(): string
  {
    "WARNING \U{2014} oversight is nominal; upgrade to meaningful review with documented escalation path (Art 14)"
  }

  function OversightFail(): string
  {
    "FAIL \U{2014} no human-oversight mechanism. Art 14 requires deployers to assign oversight to qualified staff with authority to intervene."
  }

  function LoggingPass(): string
  {
    "PASS \U{2014} full-traceability logging (Art 12)"
  }

  function LoggingWarn(): string
  {
    "WARNING \U{2014} partial logging; implement complete audit-log trail required by Art 12"
  }

  function LoggingFail(): string
  {
    "FAIL \U{2014} no logging. Art 12 requires automatic logging of events enabling post-hoc review."
  }

  function Skel(): Skeleton
  {
    Skeleton("DECISION-SUPPORT SKELETON \U{2014} not a legally-compliant Art 72 post-market monitoring plan. Review and complete with qualified compliance staff.", [Metric("Model accuracy on live data vs validation baseline", "Monthly", "Alert if >5% drift", "Model review and re-validation"), Metric("Adverse decision rate by demographic group", "Quarterly", "Alert on statistically significant disparity", "Fairness audit + Art 10 data review"), Metric("Serious-incident count (Art 73)", "Continuous", "Any serious incident", "Art 73 notification within deadline \U{2014} verify current deadline against consolidated text"), Metric("Human-oversight intervention rate", "Monthly", "Alert if intervention rate > 20% (review automation level)", "Oversight design review"), Metric("Logging completeness", "Weekly", "100% \U{2014} zero gaps", "Logging system repair + gap audit")], "Annual full review + ad-hoc review on material change (new use case, model retrain, regulatory update)", "[Assign: Model Risk / AI Governance / Chief Risk Officer]", "Art 72 post-market monitoring obligations: verify target date (Digital Omnibus: 2 Dec 2027; else 2 Aug 2026) against current Official Journal status.")
  }

  function IncidentNote(): string
  {
    "DECISION-SUPPORT ONLY \U{2014} verify Art 73 notification requirements, deadlines, and the designated market-surveillance authority (MSA) for your jurisdiction against consolidated AI Act Art 73 text. Deadlines vary by incident severity."
  }

  function RecUnmapped(): string
  {
    "Map the Art 73 serious-incident reporting path now: identify your national market-surveillance authority, determine notification deadline (verify against Art 73 text), assign internal incident-triage function."
  }

  function RecMapped(): string
  {
    "Art 73 path mapped. Verify MSA contact + deadline against current national AI Act enforcement guidance."
  }

  function BaseRights(): seq<string>
  {
    ["Non-discrimination and equality (Art 21 EU Charter)", "Data protection and privacy (Art 8 EU Charter, GDPR)", "Human dignity (Art 1 EU Charter)"]
  }

  function WorkerRight(): string
  {
    "Fair working conditions (Art 31 EU Charter)"
  }

  function AccessRight(): string
  {
    "Access to essential services (housing, financial services)"
  }

  function DateNote(): string
  {
    "Art 27 FRIA + Art 72 post-market monitoring: Digital Omnibus proposes 2 Dec 2027 (provisional agreement 7 May 2026, pending formal adoption). Verify status against Official Journal. Original date: 2 Aug 2026."
  }

  function TopNote(): string
  {
    "PREPARE-AHEAD \U{2014} Decision-support draft. FRIA/monitoring outputs are NOT legal assessments or compliance certificates. Complete with qualified legal and compliance staff. Verify all Art references against EU AI Act (Reg. 2024/1689) consolidated text at https://eur-lex.europa.eu/eli/reg/2024/1689/oj."
  }

}
import opened Text

function {:opaque} round1(v: real): real
  ensures v - 0.05 <= round1(v) <= v + 0.05
  ensures 0.0 <= v <= 100.0 ==> 0.0 <= round1(v) <= 100.0
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function grade(s: real): seq<char>
{
  if s >= 85.0 then "A"
  else if s >= 70.0 then "B"
  else if s >= 55.0 then "C"
  else if s >= 40.0 then "D"
  else "F"
}

// Raw JS value. h = driver handle used only to echo the value back.
datatype JV = Undef | Null | Bool(b: bool) | Num(h: int) | Str(s: string) | Arr(h: int, items: seq<JV>) | Obj(h: int, m: map<string, JV>) | Exotic(h: int)

datatype Gap = Gap(element: string, caption: string, status: JV, remediation: string)

datatype Out = Out(
  friaScore: real,
  overallScore: real,
  friaGrade: seq<char>,
  gapsCount: int,
  incidentMapped: bool,
  friaNaN: bool,
  overallNaN: bool,
  outOfDomain: bool,
  useCase: JV,
  affectedPersons: JV,
  automationLevel: JV,
  gaps: seq<Gap>,
  oversightVerdict: string,
  loggingVerdict: string,
  skeleton: Skeleton,
  incidentNote: string,
  recommendation: string,
  rights: seq<string>,
  dateNote: string,
  note: string
)

// obj[k] for the keys compute() reads.
function {:opaque} Prop(v: JV, k: string): JV
{
  if v.Obj? && k in v.m then v.m[k] else Undef
}

// Destructuring default: applies to undefined only.
function {:opaque} Def(v: JV, k: string, d: JV): JV
{
  if Prop(v, k).Undef? then d else Prop(v, k)
}

// String(v), with every value that can match no table key or id collapsed to "".
function {:opaque} Key(v: JV): string
{
  match v
  case Str(s) => s
  case Arr(_, xs) => if |xs| == 1 then Key(xs[0]) else ""
  case _ => ""
}

predicate {:opaque} HasExotic(v: JV)
{
  v.Exotic? || (v.Arr? && exists i | 0 <= i < |v.items| :: HasExotic(v.items[i]))
}

// `v in TABLE` also finds Object.prototype members.
predicate {:opaque} IsProtoName(k: string)
{
  k == "constructor" || k == "__defineGetter__" || k == "__defineSetter__" || k == "hasOwnProperty" || k == "__lookupGetter__" || k == "__lookupSetter__" || k == "isPrototypeOf" || k == "propertyIsEnumerable" || k == "toString" || k == "valueOf" || k == "__proto__" || k == "toLocaleString"
}

// for..of over fria: a string yields characters, which have no .element.
function {:opaque} Entries(pp: JV): seq<JV>
{
  var f := Prop(pp, "fria");
  if f.Arr? then f.items else []
}

// Own property friaMap[id]: the last entry whose element names id. A falsy
// element can never name an id, so the truthiness test needs no extra clause.
function {:opaque} Own(xs: seq<JV>, id: string): JV
{
  if |xs| == 0 then Undef
  else if Key(Prop(xs[|xs| - 1], "element")) == id then xs[|xs| - 1]
  else Own(xs[..|xs| - 1], id)
}

// friaMap's prototype after `friaMap["__proto__"] = f`. Once the prototype has an
// own "__proto__" key, later assignments create an own property instead.
function {:opaque} ProtoOf(xs: seq<JV>): JV
{
  if |xs| == 0 then Undef
  else
    var p := ProtoOf(xs[..|xs| - 1]);
    var f := xs[|xs| - 1];
    if Key(Prop(f, "element")) == "__proto__" && !(p.Obj? && "__proto__" in p.m) then f else p
}

function {:opaque} Id(i: int): string
{
  if i == 0 then "purpose" else if i == 1 then "persons" else if i == 2 then "rights" else if i == 3 then "oversight" else if i == 4 then "mitigation" else "governance"
}

// friaMap[id]?.status ?? 'not-started'
function {:opaque} Status(pp: JV, i: int): JV
{
  var own := Own(Entries(pp), Id(i));
  var entry := if own.Undef? then Prop(ProtoOf(Entries(pp)), Id(i)) else own;
  var s := Prop(entry, "status");
  if s.Undef? || s.Null? then Str("not-started") else s
}

predicate {:opaque} Done(pp: JV, i: int)
{
  Status(pp, i) == Str("complete")
}

predicate {:opaque} FriaPoisoned(pp: JV)
{
  IsProtoName(Key(Status(pp, 0))) || IsProtoName(Key(Status(pp, 1))) || IsProtoName(Key(Status(pp, 2))) || IsProtoName(Key(Status(pp, 3))) || IsProtoName(Key(Status(pp, 4))) || IsProtoName(Key(Status(pp, 5)))
}

// Element score (0, 2 or 4); all zero when the JS total is NaN.
function {:opaque} F(pp: JV, i: int): int
  ensures 0 <= F(pp, i) <= 4
{
  if FriaPoisoned(pp) then 0
  else if Key(Status(pp, i)) == "complete" then 4
  else if Key(Status(pp, i)) == "partial" then 2
  else 0
}

function {:opaque} Oversight(pp: JV): JV { Def(pp, "human_oversight", Str("nominal")) }
function {:opaque} Logging(pp: JV): JV { Def(pp, "logging", Str("none")) }
function {:opaque} Monitoring(pp: JV): JV { Def(pp, "monitoring_plan", Str("none")) }

function {:opaque} OversightScore(pp: JV): int
  ensures 0 <= OversightScore(pp) <= 4
{
  var k := Key(Oversight(pp));
  if k == "meaningful" then 4 else if k == "nominal" then 2 else 0
}

function {:opaque} LoggingScore(pp: JV): int
  ensures 0 <= LoggingScore(pp) <= 4
{
  var k := Key(Logging(pp));
  if k == "full-traceability" then 4 else if k == "partial" then 2 else 0
}

function {:opaque} MonitorScore(pp: JV): int
  ensures 0 <= MonitorScore(pp) <= 100
{
  if Monitoring(pp) == Str("defined") then 100 else if Monitoring(pp) == Str("partial") then 50 else 0
}

predicate {:opaque} IncidentMapped(pp: JV)
{
  Def(pp, "incident_reporting", Str("not-mapped")) != Str("not-mapped")
}

function {:opaque} DeploymentOf(pp: JV): JV
{
  Def(pp, "deployment", Obj(0, map["use_case" := Str("credit-scoring"), "affected_persons" := Str("consumers"), "automation_level" := Str("human-review")]))
}

predicate {:opaque} OutOfDomain(pp: JV)
{
  pp.Exotic? || DeploymentOf(pp).Exotic? || Prop(pp, "fria").Exotic? || HasExotic(Oversight(pp)) || HasExotic(Logging(pp)) || exists i | 0 <= i < |Entries(pp)| :: Entries(pp)[i].Exotic? || HasExotic(Prop(Entries(pp)[i], "element")) || HasExotic(Prop(Entries(pp)[i], "status"))
}

// One gap, or none. Opaque except for its length.
function {:opaque} GapIf(pp: JV, i: int): seq<Gap>
  ensures |GapIf(pp, i)| == (if Done(pp, i) then 0 else 1)
{
  if Done(pp, i) then []
  else [Gap(Id(i), Label(i), Status(pp, i), Remediation(i))]
}

// fria_gaps in element order.
function {:opaque} AllGaps(pp: JV): seq<Gap>
  ensures |AllGaps(pp)| == (if Done(pp, 0) then 0 else 1) + (if Done(pp, 1) then 0 else 1) + (if Done(pp, 2) then 0 else 1) + (if Done(pp, 3) then 0 else 1) + (if Done(pp, 4) then 0 else 1) + (if Done(pp, 5) then 0 else 1)
{
  GapIf(pp, 0) + GapIf(pp, 1) + GapIf(pp, 2) + GapIf(pp, 3) + GapIf(pp, 4) + GapIf(pp, 5)
}

// Named conditions and fields: they keep string literals out of the contract.
function {:opaque} UseCase(pp: JV): JV { Prop(DeploymentOf(pp), "use_case") }
function {:opaque} Affected(pp: JV): JV { Prop(DeploymentOf(pp), "affected_persons") }
function {:opaque} Automation(pp: JV): JV { Prop(DeploymentOf(pp), "automation_level") }
predicate {:opaque} Meaningful(pp: JV) { Oversight(pp) == Str("meaningful") }
predicate {:opaque} Nominal(pp: JV) { Oversight(pp) == Str("nominal") }
predicate {:opaque} FullTrace(pp: JV) { Logging(pp) == Str("full-traceability") }
predicate {:opaque} PartialTrace(pp: JV) { Logging(pp) == Str("partial") }
predicate {:opaque} WorkersAffected(pp: JV) { Affected(pp) == Str("workers") }
predicate {:opaque} EssentialService(pp: JV) { UseCase(pp) == Str("credit-scoring") || UseCase(pp) == Str("insurance-pricing") }

// fria_score and overall_score: the arithmetic is proved here, away from TwinCompute.
function {:opaque} FriaScore(total: int): real
  requires 0 <= total <= 24
  ensures 0.0 <= FriaScore(total) <= 100.0
  ensures total as real / 24.0 * 100.0 - 0.05 <= FriaScore(total) <= total as real / 24.0 * 100.0 + 0.05
{
  round1(total as real / 24.0 * 100.0)
}

function {:opaque} Overall(fria: real, os: int, ls: int, ms: int): real
  requires 0.0 <= fria <= 100.0 && 0 <= os <= 4 && 0 <= ls <= 4 && 0 <= ms <= 100
  ensures 0.0 <= Overall(fria, os, ls, ms) <= 100.0
  ensures fria * 0.45 + os as real / 4.0 * 100.0 * 0.25 + ls as real / 4.0 * 100.0 * 0.15 + ms as real * 0.15 - 0.05 <= Overall(fria, os, ls, ms) <= fria * 0.45 + os as real / 4.0 * 100.0 * 0.25 + ls as real / 4.0 * 100.0 * 0.15 + ms as real * 0.15 + 0.05
{
  round1(fria * 0.45 + os as real / 4.0 * 100.0 * 0.25 + ls as real / 4.0 * 100.0 * 0.15 + ms as real * 0.15)
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round1Mono(a: real, b: real)
  requires a <= b
  ensures round1(a) <= round1(b)
{
  reveal round1();
  assert a * 10.0 + 0.5 <= b * 10.0 + 0.5;
  FloorMono(a * 10.0 + 0.5, b * 10.0 + 0.5);
}

lemma Round1Upper(v: real)
  ensures round1(v) <= v + 0.05
{
  reveal round1();
  var m := (v * 10.0 + 0.5).Floor;
  assert (m as real) <= v * 10.0 + 0.5;
}

lemma Round1Lower(v: real)
  ensures round1(v) >= v - 0.05
{
  reveal round1();
  var m := (v * 10.0 + 0.5).Floor;
  assert v * 10.0 + 0.5 < (m as real) + 1.0;
}

lemma Round1Le100(v: real)
  requires v <= 100.0
  ensures round1(v) <= 100.0
{
  reveal round1();
  var y := v * 10.0 + 0.5;
  assert y <= 1000.5;
  FloorMono(y, 1000.5);
  assert y.Floor <= (1000.5).Floor;
  assert (1000.5).Floor == 1000;
}

lemma Round1Nonneg(v: real)
  requires v >= 0.0
  ensures round1(v) >= 0.0
{
  reveal round1();
  var y := v * 10.0 + 0.5;
  assert y >= 0.5;
  assert (y.Floor as real) >= 0.0;
}

// SPEC M1: fria fraction is monotone in each element score.
lemma FriaRawMono(f0a: int, f1a: int, f2a: int, f3a: int, f4a: int, f5a: int,
  f0b: int, f1b: int, f2b: int, f3b: int, f4b: int, f5b: int)
  requires f0a <= f0b && f1a <= f1b && f2a <= f2b && f3a <= f3b && f4a <= f4b && f5a <= f5b
  ensures (f0a + f1a + f2a + f3a + f4a + f5a) <= (f0b + f1b + f2b + f3b + f4b + f5b)
{
}

method TwinCompute(pp: JV) returns (o: Out)
  // SPEC S1
  ensures 0.0 <= o.friaScore <= 100.0
  // SPEC S2
  ensures 0.0 <= o.overallScore <= 100.0
  // SPEC S3
  ensures o.friaScore >= 85.0 ==> o.friaGrade == "A"
  // SPEC S4
  ensures o.friaScore >= 70.0 && o.friaScore < 85.0 ==> o.friaGrade == "B"
  // SPEC S5
  ensures o.friaScore >= 55.0 && o.friaScore < 70.0 ==> o.friaGrade == "C"
  // SPEC S6
  ensures o.friaScore >= 40.0 && o.friaScore < 55.0 ==> o.friaGrade == "D"
  // SPEC S7
  ensures o.friaScore < 40.0 ==> o.friaGrade == "F"
  // SPEC S8
  ensures 0 <= o.gapsCount <= 6
  // SPEC S9
  ensures o.overallScore <= o.friaScore * 0.45 + (OversightScore(pp) as real) / 4.0 * 100.0 * 0.25 + (LoggingScore(pp) as real) / 4.0 * 100.0 * 0.15 + (MonitorScore(pp) as real) * 0.15 + 0.05
  // SPEC S10
  ensures o.overallScore >= o.friaScore * 0.45 + (OversightScore(pp) as real) / 4.0 * 100.0 * 0.25 + (LoggingScore(pp) as real) / 4.0 * 100.0 * 0.15 + (MonitorScore(pp) as real) * 0.15 - 0.05
  // SPEC S11
  ensures o.friaScore <= (F(pp, 0) + F(pp, 1) + F(pp, 2) + F(pp, 3) + F(pp, 4) + F(pp, 5)) as real / 24.0 * 100.0 + 0.05
  // SPEC S12
  ensures o.friaScore >= (F(pp, 0) + F(pp, 1) + F(pp, 2) + F(pp, 3) + F(pp, 4) + F(pp, 5)) as real / 24.0 * 100.0 - 0.05
  // S13
  ensures o.incidentMapped == IncidentMapped(pp)
  // SPEC S14: fria_gaps counts exactly the elements whose status is not complete.
  ensures o.gapsCount == (if Done(pp, 0) then 0 else 1) + (if Done(pp, 1) then 0 else 1) + (if Done(pp, 2) then 0 else 1) + (if Done(pp, 3) then 0 else 1) + (if Done(pp, 4) then 0 else 1) + (if Done(pp, 5) then 0 else 1)
  // Added: every remaining output field.
  ensures o.friaNaN == FriaPoisoned(pp)
  ensures o.overallNaN == (FriaPoisoned(pp) || IsProtoName(Key(Oversight(pp))) || IsProtoName(Key(Logging(pp))))
  ensures o.outOfDomain == OutOfDomain(pp)
  ensures o.useCase == UseCase(pp)
  ensures o.affectedPersons == Affected(pp)
  ensures o.automationLevel == Automation(pp)
  ensures o.gaps == AllGaps(pp)
  ensures o.gapsCount == |o.gaps|
  ensures o.oversightVerdict == (if Meaningful(pp) then OversightPass() else if Nominal(pp) then OversightWarn() else OversightFail())
  ensures o.loggingVerdict == (if FullTrace(pp) then LoggingPass() else if PartialTrace(pp) then LoggingWarn() else LoggingFail())
  ensures o.skeleton == Skel()
  ensures o.incidentNote == IncidentNote()
  ensures o.recommendation == (if IncidentMapped(pp) then RecMapped() else RecUnmapped())
  ensures o.rights == BaseRights() + (if WorkersAffected(pp) then [WorkerRight()] else []) + (if EssentialService(pp) then [AccessRight()] else [])
  ensures o.dateNote == DateNote()
  ensures o.note == TopNote()
{
  var f0, f1, f2, f3, f4, f5 := F(pp, 0), F(pp, 1), F(pp, 2), F(pp, 3), F(pp, 4), F(pp, 5);
  var oversightScore, loggingScore, monitorScore := OversightScore(pp), LoggingScore(pp), MonitorScore(pp);
  var total := f0 + f1 + f2 + f3 + f4 + f5;
  var fscore := FriaScore(total);
  var oscore := Overall(fscore, oversightScore, loggingScore, monitorScore);

  var gaps := AllGaps(pp);

  var friaNaN := FriaPoisoned(pp);
  var overallNaN := friaNaN || IsProtoName(Key(Oversight(pp))) || IsProtoName(Key(Logging(pp)));

  var rights := BaseRights();
  if WorkersAffected(pp) {
    rights := rights + [WorkerRight()];
  }
  if EssentialService(pp) {
    rights := rights + [AccessRight()];
  }

  var ovText := if Meaningful(pp) then OversightPass() else if Nominal(pp) then OversightWarn() else OversightFail();
  var lgText := if FullTrace(pp) then LoggingPass() else if PartialTrace(pp) then LoggingWarn() else LoggingFail();
  var mapped := IncidentMapped(pp);

  o := Out(fscore, oscore, grade(fscore), |gaps|, mapped, friaNaN, overallNaN, OutOfDomain(pp),
    UseCase(pp), Affected(pp), Automation(pp),
    gaps, ovText, lgText, Skel(), IncidentNote(), if mapped then RecMapped() else RecUnmapped(), rights, DateNote(), TopNote());
}

method TwinComputeFull(pp: JV) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JV)
{
  var o := TwinCompute(pp);
  assert 0.0 <= o.friaScore <= 100.0;
  assert 0.0 <= o.overallScore <= 100.0;
  assert o.friaScore >= 85.0 ==> o.friaGrade == "A";
  assert o.friaScore >= 70.0 && o.friaScore < 85.0 ==> o.friaGrade == "B";
  assert o.friaScore >= 55.0 && o.friaScore < 70.0 ==> o.friaGrade == "C";
  assert o.friaScore >= 40.0 && o.friaScore < 55.0 ==> o.friaGrade == "D";
  assert o.friaScore < 40.0 ==> o.friaGrade == "F";
  assert 0 <= o.gapsCount <= 6;
  assert o.overallScore <= o.friaScore * 0.45 + (OversightScore(pp) as real) / 4.0 * 100.0 * 0.25 + (LoggingScore(pp) as real) / 4.0 * 100.0 * 0.15 + (MonitorScore(pp) as real) * 0.15 + 0.05;
  assert o.overallScore >= o.friaScore * 0.45 + (OversightScore(pp) as real) / 4.0 * 100.0 * 0.25 + (LoggingScore(pp) as real) / 4.0 * 100.0 * 0.15 + (MonitorScore(pp) as real) * 0.15 - 0.05;
  assert o.friaScore <= (F(pp, 0) + F(pp, 1) + F(pp, 2) + F(pp, 3) + F(pp, 4) + F(pp, 5)) as real / 24.0 * 100.0 + 0.05;
  assert o.friaScore >= (F(pp, 0) + F(pp, 1) + F(pp, 2) + F(pp, 3) + F(pp, 4) + F(pp, 5)) as real / 24.0 * 100.0 - 0.05;
  assert o.incidentMapped == IncidentMapped(pp);
  assert o.gapsCount == (if Done(pp, 0) then 0 else 1) + (if Done(pp, 1) then 0 else 1) + (if Done(pp, 2) then 0 else 1) + (if Done(pp, 3) then 0 else 1) + (if Done(pp, 4) then 0 else 1) + (if Done(pp, 5) then 0 else 1);
  assert o.friaNaN == FriaPoisoned(pp);
  assert o.overallNaN == (FriaPoisoned(pp) || IsProtoName(Key(Oversight(pp))) || IsProtoName(Key(Logging(pp))));
  assert o.outOfDomain == OutOfDomain(pp);
  assert o.useCase == UseCase(pp);
  assert o.affectedPersons == Affected(pp);
  assert o.automationLevel == Automation(pp);
  assert o.gaps == AllGaps(pp);
  assert o.gapsCount == |o.gaps|;
  assert o.oversightVerdict == (if Meaningful(pp) then OversightPass() else if Nominal(pp) then OversightWarn() else OversightFail());
  assert o.loggingVerdict == (if FullTrace(pp) then LoggingPass() else if PartialTrace(pp) then LoggingWarn() else LoggingFail());
  assert o.skeleton == Skel();
  assert o.incidentNote == IncidentNote();
  assert o.recommendation == (if IncidentMapped(pp) then RecMapped() else RecUnmapped());
  assert o.rights == BaseRights() + (if WorkersAffected(pp) then [WorkerRight()] else []) + (if EssentialService(pp) then [AccessRight()] else []);
  assert o.dateNote == DateNote();
  assert o.note == TopNote();
}
