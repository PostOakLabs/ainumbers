// Target: art-238-classify-annex3-decisioning-obligations
//
// Model of compute(pp) for the EU AI Act Annex III 5(b)/5(c) decisioning
// obligations classifier. Input values arrive tagged with their JavaScript type;
// truthiness, the boolean tests, trimming and lower-casing are decided here.
// Strings read from the input are sequences of UTF-16 code units.
//
// Known difference: for high-risk systems outside creditworthiness and life or health insurance pricing it requires a fundamental rights impact assessment from every deployer without asking whether the deployer is a public body or a private entity providing public services, and it cites the log-keeping paragraph for this duty.
//
// Domain: a category holding a code unit whose lower-case mapping is not
// modelled is reported as out of domain.

module Text {
  export
    provides ScopeNote, BasisOutOfScope, BasisInScope, ExtendsTool, ExtendsNote, TableVersion, DateNote
    provides LogObligation, DeployerObligation, Register5b, Register5c, RegisterOther
    provides GapLog, GapFria, GapOversight, GapDb, DoLog, DoFria, DoOversight, DoDb, ActionFor, Facts

  function ScopeNote(): string { "System classified as NOT high-risk by run_ai_act_highrisk_fit (art-64). Art 12 logging and Art 26 deployer obligations do not apply to this system. Re-run base classification if use case changes." }
  function BasisOutOfScope(): string { "EU AI Act (Reg. 2024/1689) Annex III 5(b), 5(c); Art 12(2); Art 26(6)" }
  function BasisInScope(): string { "EU AI Act (Reg. 2024/1689) Annex III 5(b), 5(c); Art 12(2) (decision logging); Art 26(6) (deployer duties + FRIA); Art 27(1) (EU database registration)" }
  function ExtendsTool(): string { "run_ai_act_highrisk_fit (art-64)" }
  function ExtendsNote(): string { "This node extends run_ai_act_highrisk_fit with FS-specific Art 12 and Art 26 obligations. Run art-64 first to confirm is_high_risk=true." }
  function TableVersion(): string { "EU-AIA-ANNEX3-FS-2024-1689-R1" }
  function DateNote(): string { "Digital Omnibus amendments (European Parliament final approval, 16 June 2026) confirm Annex III high-risk obligations move to 2 December 2027." }
  function LogObligation(): string { "Log model identifier, model version, input digest, output digest, decision label, event timestamp, override flag, and a structural subject reference (synthetic/opaque case ID, never a real natural-person identifier). Retain >= 6 months." }
  function DeployerObligation(): string { "Deployer: conduct FRIA before deployment for Annex III 5(b)/(5)(c) systems. Maintain human oversight mechanism." }
  function Register5b(): string { "Register creditworthiness AI system in EU AI Act public database before deployment." }
  function Register5c(): string { "Register life/health insurance pricing AI system in EU AI Act public database before deployment." }
  function RegisterOther(): string { "Register high-risk AI system in EU AI Act public database before deployment." }
  function GapLog(): string { "Art 12(2): logging not yet implemented" }
  function GapFria(): string { "Art 26(6): FRIA not completed" }
  function GapOversight(): string { "Art 26(6): human oversight mechanism not in place" }
  function GapDb(): string { "Art 27(1): EU AI Act database registration not completed" }
  function DoLog(): string { "Implement Art 12-conformant decision log records (use build_ai_decision_log_record)." }
  function DoFria(): string { "Complete Fundamental Rights Impact Assessment (FRIA) before deployment." }
  function DoOversight(): string { "Implement human oversight mechanism (Art 26(6)) — must be present at deployment." }
  function DoDb(): string { "Register in EU AI Act public database at https://database.ai.ec.europa.eu before deployment." }

  function ActionFor(gap: string): string
  {
    if gap == GapLog() then DoLog()
    else if gap == GapFria() then DoFria()
    else if gap == GapOversight() then DoOversight()
    else DoDb()
  }

  lemma Facts()
    ensures GapLog() != GapFria() && GapLog() != GapOversight() && GapLog() != GapDb()
    ensures GapFria() != GapOversight() && GapFria() != GapDb() && GapOversight() != GapDb()
    ensures DoLog() != DoFria() && DoLog() != DoOversight() && DoLog() != DoDb()
    ensures DoFria() != DoOversight() && DoFria() != DoDb() && DoOversight() != DoDb()
    ensures ActionFor(GapLog()) == DoLog() && ActionFor(GapFria()) == DoFria()
    ensures ActionFor(GapOversight()) == DoOversight() && ActionFor(GapDb()) == DoDb()
  {
  }
}

datatype JsVal = Nullish | Bool(b: bool) | Num(text: string) | BigInt(text: string) | Str(units: seq<int>) | Obj

predicate Truthy(v: JsVal)
{
  match v
  case Nullish => false
  case Bool(b) => b
  case Num(t) => t != "0" && t != "NaN"
  case BigInt(t) => t != "0"
  case Str(u) => |u| > 0
  case Obj => true
}

opaque predicate SafeBool(v: JsVal)
{
  (v.Bool? && v.b) || (v.Str? && v.units == [116, 114, 117, 101]) || (v.Num? && v.text == "1")
}

predicate IsSpace(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

opaque function TrimStart(s: seq<int>): seq<int>
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

opaque function TrimEnd(s: seq<int>): seq<int>
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function SafeStr(v: JsVal): seq<int>
{
  if v.Str? then TrimEnd(TrimStart(v.units)) else []
}

function LowerUnit(c: int): seq<int>
{
  if 65 <= c <= 90 || (192 <= c <= 222 && c != 215) then [c + 32]
  else if c == 304 then [105, 775]
  else if c == 8490 then [107]
  else [c]
}

// Code units whose lower-case form LowerUnit gives exactly.
opaque predicate Modelled(c: int)
{
  c < 256 || c == 304 || c == 8490 || 8192 <= c <= 8303 || 12288 <= c <= 40959 || 44032 <= c <= 55295 || 55356 <= c <= 55358 || 56320 <= c <= 57343 || c == 65279
}

opaque function LowerFrom(s: seq<int>, acc: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 then acc else LowerFrom(s[1..], acc + LowerUnit(s[0]))
}

function Unknown(): seq<int> { [117, 110, 107, 110, 111, 119, 110] }

opaque function RawCategory(v: JsVal): seq<int>
{
  if Truthy(v) then SafeStr(v) else Unknown()
}

opaque function Category(v: JsVal): seq<int>
{
  LowerFrom(RawCategory(v), [])
}

opaque function Role(v: JsVal): seq<int>
{
  LowerFrom(if Truthy(v) then SafeStr(v) else [], [])
}

opaque function Contains(s: seq<int>, sub: seq<int>): bool
{
  if |sub| == 0 then true
  else if |s| < |sub| then false
  else if s[0..|sub|] == sub then true
  else Contains(s[1..], sub)
}

// "5b" or "credit"
opaque predicate Is5b(category: seq<int>)
{
  Contains(category, [53, 98]) || Contains(category, [99, 114, 101, 100, 105, 116])
}

// "5c" or "insurance"
opaque predicate Is5c(category: seq<int>)
{
  Contains(category, [53, 99]) || Contains(category, [105, 110, 115, 117, 114, 97, 110, 99, 101])
}

// "deployer", "both", empty or "unknown"
opaque function Art26Applies(role: seq<int>): bool
{
  role == [100, 101, 112, 108, 111, 121, 101, 114] || role == [98, 111, 116, 104] || |role| == 0 || role == Unknown()
}

function GapCount(logging: bool, fria: bool, oversight: bool, db: bool, art26: bool): int
{
  (if !logging then 1 else 0)
  + (if art26 && !fria then 1 else 0)
  + (if art26 && !oversight then 1 else 0)
  + (if !db then 1 else 0)
}

function AllClear(logging: bool, fria: bool, oversight: bool, db: bool, art26: bool): bool
{
  logging && (!art26 || (fria && oversight)) && db
}

function ScopeVerdictOf(isHighRisk: bool, category: seq<int>): string
{
  if !isHighRisk then "OUT_OF_SCOPE"
  else if Is5b(category) then "ANNEX3_5B_CREDITWORTHINESS"
  else if Is5c(category) then "ANNEX3_5C_LIFE_HEALTH_INSURANCE"
  else "ANNEX3_HIGH_RISK_OTHER_FS"
}

lemma GapCountZeroIffAllClear(logging: bool, fria: bool, oversight: bool, db: bool, art26: bool)
  ensures (GapCount(logging, fria, oversight, db, art26) == 0) == AllClear(logging, fria, oversight, db, art26)
{
}

lemma GapCountNonneg(logging: bool, fria: bool, oversight: bool, db: bool, art26: bool)
  ensures GapCount(logging, fria, oversight, db, art26) >= 0
{
}

lemma ScopeVerdictEnum(category: seq<int>)
  ensures ScopeVerdictOf(true, category) == "ANNEX3_5B_CREDITWORTHINESS"
       || ScopeVerdictOf(true, category) == "ANNEX3_5C_LIFE_HEALTH_INSURANCE"
       || ScopeVerdictOf(true, category) == "ANNEX3_HIGH_RISK_OTHER_FS"
{
}

opaque predicate NoAsciiUpper(s: seq<int>)
{
  forall i | 0 <= i < |s| :: !(65 <= s[i] <= 90)
}

lemma LowerHasNoAsciiUpper(s: seq<int>, acc: seq<int>)
  requires NoAsciiUpper(acc)
  ensures NoAsciiUpper(LowerFrom(s, acc))
  decreases |s|
{
  reveal LowerFrom(), NoAsciiUpper();
  if |s| > 0 {
    LowerHasNoAsciiUpper(s[1..], acc + LowerUnit(s[0]));
  }
}

datatype Obligation = Obligation(article: string, obligation: string, status: string)

datatype Out = Out(
  outOfDomain: bool,
  isHighRisk: bool,
  annex3Category: seq<int>,
  scopeVerdict: string,
  scopeNote: string,
  is5b: bool,
  is5c: bool,
  art12Logging: bool,
  friaRequired: bool,
  dbRegistration: bool,
  art26Applies: bool,
  obligations: seq<Obligation>,
  gaps: seq<string>,
  doNow: seq<string>,
  allMet: bool,
  enforcementReadiness: string,
  regulatoryBasis: string,
  extendsTool: string,
  extendsNote: string,
  tableVersion: string,
  dateOriginal: string,
  dateProposed: string,
  dateNote: string
)

method TwinCompute(high: JsVal, category: JsVal, role: JsVal, oversight: JsVal, fria: JsVal, db: JsVal, logging: JsVal) returns (o: Out)
  ensures o.isHighRisk == SafeBool(high)
  ensures o.annex3Category == (if !SafeBool(high) && |Category(category)| == 0 then Unknown() else Category(category))
  ensures o.is5b == (if SafeBool(high) then Is5b(Category(category)) else false)
  ensures o.is5c == (if SafeBool(high) then Is5c(Category(category)) else false)
  ensures o.scopeVerdict == (if !SafeBool(high) then "OUT_OF_SCOPE" else if Is5b(Category(category)) then "ANNEX3_5B_CREDITWORTHINESS" else if Is5c(Category(category)) then "ANNEX3_5C_LIFE_HEALTH_INSURANCE" else "ANNEX3_HIGH_RISK_OTHER_FS")
  ensures o.art12Logging == SafeBool(high)
  ensures o.dbRegistration == SafeBool(high)
  ensures o.art26Applies == (SafeBool(high) && Art26Applies(Role(role)))
  ensures o.friaRequired == o.art26Applies
  ensures |o.gaps| == (if SafeBool(high) then GapCount(SafeBool(logging), SafeBool(fria), SafeBool(oversight), SafeBool(db), Art26Applies(Role(role))) else 0)
  ensures |o.doNow| == |o.gaps|
  ensures |o.obligations| == (if SafeBool(high) then 2 + (if Art26Applies(Role(role)) then 1 else 0) else 0)
  ensures o.allMet == (SafeBool(high) && AllClear(SafeBool(logging), SafeBool(fria), SafeBool(oversight), SafeBool(db), Art26Applies(Role(role))))
  ensures o.enforcementReadiness == (if SafeBool(high) then (if AllClear(SafeBool(logging), SafeBool(fria), SafeBool(oversight), SafeBool(db), Art26Applies(Role(role))) then "READY" else "NOT_READY") else "")
  ensures o.dateOriginal == "2026-08-02"
  ensures o.dateProposed == "2027-12-02"
  ensures o.outOfDomain == !(forall i | 0 <= i < |RawCategory(category)| :: Modelled(RawCategory(category)[i]))
  ensures o.scopeNote == (if SafeBool(high) then "" else Text.ScopeNote())
  ensures o.regulatoryBasis == (if SafeBool(high) then Text.BasisInScope() else Text.BasisOutOfScope())
  ensures o.extendsTool == (if SafeBool(high) then Text.ExtendsTool() else "")
  ensures o.extendsNote == (if SafeBool(high) then Text.ExtendsNote() else "")
  ensures o.tableVersion == Text.TableVersion()
  ensures o.dateNote == Text.DateNote()
  ensures SafeBool(high) ==> o.obligations[0] == Obligation("Art 12(2)", Text.LogObligation(), if SafeBool(logging) then "IMPLEMENTED" else "REQUIRED")
  ensures SafeBool(high) && Art26Applies(Role(role)) ==> o.obligations[1] == Obligation("Art 26(6)", Text.DeployerObligation(), if SafeBool(fria) && SafeBool(oversight) then "IMPLEMENTED" else "REQUIRED")
  ensures SafeBool(high) ==> o.obligations[|o.obligations| - 1] == Obligation("Art 27(1)", if o.is5b then Text.Register5b() else if o.is5c then Text.Register5c() else Text.RegisterOther(), if SafeBool(db) then "IMPLEMENTED" else "REQUIRED")
  ensures (Text.GapLog() in o.gaps) == (SafeBool(high) && !SafeBool(logging))
  ensures (Text.GapFria() in o.gaps) == (o.art26Applies && !SafeBool(fria))
  ensures (Text.GapOversight() in o.gaps) == (o.art26Applies && !SafeBool(oversight))
  ensures (Text.GapDb() in o.gaps) == (SafeBool(high) && !SafeBool(db))
  ensures forall i | 0 <= i < |o.gaps| :: o.doNow[i] == Text.ActionFor(o.gaps[i])
  ensures SafeBool(high) ==> ((forall k | 0 <= k < |o.obligations| :: o.obligations[k].status == "IMPLEMENTED") <==> |o.gaps| == 0)
  ensures forall i | 0 <= i < |o.annex3Category| :: !(65 <= o.annex3Category[i] <= 90)
{
  Text.Facts();
  var isHigh := SafeBool(high);
  var cat := Category(category);
  reveal NoAsciiUpper();
  LowerHasNoAsciiUpper(RawCategory(category), []);
  reveal Category();
  var ood := !(forall i | 0 <= i < |RawCategory(category)| :: Modelled(RawCategory(category)[i]));
  if !isHigh {
    var shown := if |cat| == 0 then Unknown() else cat;
    o := Out(ood, false, shown, "OUT_OF_SCOPE", Text.ScopeNote(), false, false, false, false, false, false,
             [], [], [], false, "", Text.BasisOutOfScope(), "", "", Text.TableVersion(),
             "2026-08-02", "2027-12-02", Text.DateNote());
    return;
  }
  var b5 := Is5b(cat);
  var c5 := Is5c(cat);
  var a26 := Art26Applies(Role(role));
  var hasOversight := SafeBool(oversight);
  var friaDone := SafeBool(fria);
  var registered := SafeBool(db);
  var logged := SafeBool(logging);

  var obligations := [Obligation("Art 12(2)", Text.LogObligation(), if logged then "IMPLEMENTED" else "REQUIRED")];
  var gaps: seq<string> := [];
  var doNow: seq<string> := [];
  if !logged {
    gaps := gaps + [Text.GapLog()];
    doNow := doNow + [Text.DoLog()];
  }
  if a26 {
    obligations := obligations + [Obligation("Art 26(6)", Text.DeployerObligation(), if friaDone && hasOversight then "IMPLEMENTED" else "REQUIRED")];
    if !friaDone {
      gaps := gaps + [Text.GapFria()];
      doNow := doNow + [Text.DoFria()];
    }
    if !hasOversight {
      gaps := gaps + [Text.GapOversight()];
      doNow := doNow + [Text.DoOversight()];
    }
  }
  obligations := obligations + [Obligation("Art 27(1)", if b5 then Text.Register5b() else if c5 then Text.Register5c() else Text.RegisterOther(), if registered then "IMPLEMENTED" else "REQUIRED")];
  if !registered {
    gaps := gaps + [Text.GapDb()];
    doNow := doNow + [Text.DoDb()];
  }

  var verdict := if b5 then "ANNEX3_5B_CREDITWORTHINESS" else if c5 then "ANNEX3_5C_LIFE_HEALTH_INSURANCE" else "ANNEX3_HIGH_RISK_OTHER_FS";
  var clear := |gaps| == 0;
  o := Out(ood, true, cat, verdict, "", b5, c5, true, a26, true, a26, obligations, gaps, doNow, clear,
           if clear then "READY" else "NOT_READY", Text.BasisInScope(), Text.ExtendsTool(), Text.ExtendsNote(),
           Text.TableVersion(), "2026-08-02", "2027-12-02", Text.DateNote());
}

method TwinComputeFull(high: JsVal, category: JsVal, role: JsVal, oversight: JsVal, fria: JsVal, db: JsVal, logging: JsVal) returns (o: Out)
{
  o := TwinCompute(high, category, role, oversight, fria, db, logging);
}

method AssertSpec(high: JsVal, category: JsVal, role: JsVal, oversight: JsVal, fria: JsVal, db: JsVal, logging: JsVal)
{
  var o := TwinCompute(high, category, role, oversight, fria, db, logging);
  assert o.isHighRisk == SafeBool(high);
  assert o.annex3Category == (if !SafeBool(high) && |Category(category)| == 0 then Unknown() else Category(category));
  assert o.is5b == (if SafeBool(high) then Is5b(Category(category)) else false);
  assert o.is5c == (if SafeBool(high) then Is5c(Category(category)) else false);
  assert o.scopeVerdict == (if !SafeBool(high) then "OUT_OF_SCOPE" else if Is5b(Category(category)) then "ANNEX3_5B_CREDITWORTHINESS" else if Is5c(Category(category)) then "ANNEX3_5C_LIFE_HEALTH_INSURANCE" else "ANNEX3_HIGH_RISK_OTHER_FS");
  assert o.art12Logging == SafeBool(high);
  assert o.dbRegistration == SafeBool(high);
  assert o.art26Applies == (SafeBool(high) && Art26Applies(Role(role)));
  assert o.friaRequired == o.art26Applies;
  assert |o.gaps| == (if SafeBool(high) then GapCount(SafeBool(logging), SafeBool(fria), SafeBool(oversight), SafeBool(db), Art26Applies(Role(role))) else 0);
  assert |o.doNow| == |o.gaps|;
  assert |o.obligations| == (if SafeBool(high) then 2 + (if Art26Applies(Role(role)) then 1 else 0) else 0);
  assert o.allMet == (SafeBool(high) && AllClear(SafeBool(logging), SafeBool(fria), SafeBool(oversight), SafeBool(db), Art26Applies(Role(role))));
  assert o.enforcementReadiness == (if SafeBool(high) then (if AllClear(SafeBool(logging), SafeBool(fria), SafeBool(oversight), SafeBool(db), Art26Applies(Role(role))) then "READY" else "NOT_READY") else "");
  assert o.dateOriginal == "2026-08-02";
  assert o.dateProposed == "2027-12-02";
  assert o.outOfDomain == !(forall i | 0 <= i < |RawCategory(category)| :: Modelled(RawCategory(category)[i]));
  assert o.scopeNote == (if SafeBool(high) then "" else Text.ScopeNote());
  assert o.regulatoryBasis == (if SafeBool(high) then Text.BasisInScope() else Text.BasisOutOfScope());
  assert o.extendsTool == (if SafeBool(high) then Text.ExtendsTool() else "");
  assert o.extendsNote == (if SafeBool(high) then Text.ExtendsNote() else "");
  assert o.tableVersion == Text.TableVersion();
  assert o.dateNote == Text.DateNote();
  assert SafeBool(high) ==> o.obligations[0] == Obligation("Art 12(2)", Text.LogObligation(), if SafeBool(logging) then "IMPLEMENTED" else "REQUIRED");
  assert SafeBool(high) && Art26Applies(Role(role)) ==> o.obligations[1] == Obligation("Art 26(6)", Text.DeployerObligation(), if SafeBool(fria) && SafeBool(oversight) then "IMPLEMENTED" else "REQUIRED");
  assert SafeBool(high) ==> o.obligations[|o.obligations| - 1] == Obligation("Art 27(1)", if o.is5b then Text.Register5b() else if o.is5c then Text.Register5c() else Text.RegisterOther(), if SafeBool(db) then "IMPLEMENTED" else "REQUIRED");
  assert (Text.GapLog() in o.gaps) == (SafeBool(high) && !SafeBool(logging));
  assert (Text.GapFria() in o.gaps) == (o.art26Applies && !SafeBool(fria));
  assert (Text.GapOversight() in o.gaps) == (o.art26Applies && !SafeBool(oversight));
  assert (Text.GapDb() in o.gaps) == (SafeBool(high) && !SafeBool(db));
  assert forall i | 0 <= i < |o.gaps| :: o.doNow[i] == Text.ActionFor(o.gaps[i]);
  assert SafeBool(high) ==> ((forall k | 0 <= k < |o.obligations| :: o.obligations[k].status == "IMPLEMENTED") <==> |o.gaps| == 0);
  assert forall i | 0 <= i < |o.annex3Category| :: !(65 <= o.annex3Category[i] <= 90);
}
