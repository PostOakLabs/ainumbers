// Target: 836-payment-services-activity-classifier
// Model of compute(pp): refusals, fact reading, class triggering, exclusions,
// suppression, conflicts, transition note and flags. Profile tables are copied from
// the kernel. The driver only converts JS values and shapes the output object.
// Not modelled: accepted_profiles list and the constant not_legal_advice field.

datatype Fact = Absent | IsBool(b: bool) | NonBool(text: string)
datatype Acts = Acts(a0: Fact, a1: Fact, a2: Fact, a3: Fact, a4: Fact, a5: Fact, a6: Fact, a7: Fact, a8: Fact, a9: Fact, a10: Fact)
datatype Facts = Facts(holds: bool, exec: bool, issue: bool, acquire: bool, remit: bool, initiate: bool, accounts: bool, tech: bool, wallet: bool, agent: bool, limited: bool)
datatype Input = Input(profileIsString: bool, profile: string, actsIsObject: bool, acts: Acts, licenceIsString: bool, licence: string)
datatype Rej = Rej(place: string, supplied: string)
datatype Cls = Cls(id: string, triggeredBy: seq<string>, source: string, suppressed: bool)
datatype Excl = Excl(id: string, applied: bool, reason: string)
datatype Conflict = Conflict(id: string, detail: string)
datatype Note = NoNote | JustNote(text: string)
datatype Out = Out(refused: bool, refusal: string, rejected: seq<Rej>, classes: seq<Cls>, exclusions: seq<Excl>,
  conflicts: seq<Conflict>, note: Note, noteIssued: bool, status: string, warnings: seq<string>)

opaque function Text1(): string { "consultation response section IV (proposed Payment Handling Provider definition)" }
opaque function Text2(): string { "consultation response section V (refined Payment Technology Provider definition)" }
opaque function Text3(): string { "consultation response sections I and III (Digital Facility Provider custody scope)" }
opaque function Text4(): string { "the exclusion cannot hold while the provider participates in the payment flow or holds customer funds; third-party-asset custody remains under the parallel digital-assets regime" }
opaque function Text5(): string { "sole technical or connectivity infrastructure outside the payment flow; the refined definition excludes the sole provision of communication or messaging infrastructure" }
opaque function Text6(): string { "no commercial-agent exclusion is recorded in the proposed regime text; consultation respondents sought closed-loop and intra-group exclusions and the Authority deferred final perimeter drafting" }
opaque function Text7(): string { "no limited-network exclusion is recorded in the proposed regime text; consultation respondents sought closed-loop exclusions and the perimeter drafting continues" }
opaque function Text8(): string { "Annex I Part A service categories, read with Article 3(1) exclusions" }
opaque function Text9(): string { "the exclusion expressly does not cover payment initiation or account information services, cannot hold where the provider enters into possession of the funds, and does not carry a declared payment execution, instrument issuing or acquiring, or money remittance activity" }
opaque function Text10(): string { "technical service providers support the provision of payment services without entering at any time into possession of the funds to be transferred" }
opaque function Text11(): string { "an exclusion can only be read where the declared activity set is that of a one-sided commercial agent; the declared facts include payment-flow participation" }
opaque function Text12(): string { "payment transactions between payer and payee through a commercial agent authorised to negotiate or conclude the sale or purchase on behalf of either the payer or the payee but not both are excluded" }
opaque function Text13(): string { "the limited-way instrument exclusion does not carry general funds handling or money remittance" }
opaque function Text14(): string { "services based on specific payment instruments usable only in a limited way, on the issuer\U{2019}s premises, in a limited network of service providers with direct commercial agreements, or for a very limited range of goods or services, are excluded" }
opaque function Text15(): string { "Schedule 1 Part 1 paragraph 1, read with Part 2 exclusions" }
opaque function Text16(): string { "Schedule 1 Part 1 paragraph 1(c)" }
opaque function Text17(): string { "Schedule 1 Part 1 paragraph 1(e)" }
opaque function Text18(): string { "Schedule 1 Part 1 paragraph 1(f)" }
opaque function Text19(): string { "Schedule 1 Part 1 paragraph 1(g)" }
opaque function Text20(): string { "Schedule 1 Part 1 paragraph 1(h)" }
opaque function Text21(): string { "the exclusion expressly excludes payment initiation and account information services, cannot hold where the provider is in possession of the funds, and does not carry a declared payment execution, instrument issuing or acquiring, or money remittance activity" }
opaque function Text22(): string { "technical service providers support the provision of payment services without the provider entering at any time into possession of the funds to be transferred" }
opaque function Text23(): string { "payment transactions between the payer and the payee through a commercial agent authorised in an agreement to negotiate or conclude the sale or purchase on behalf of either the payer or the payee but not both do not constitute payment services" }
opaque function Text24(): string { "services based on specific payment instruments that can be used only in a limited way, including instruments limited to the issuer\U{2019}s premises, a limited network of service providers with direct commercial agreements, or a very limited range of goods or services, are excluded" }
opaque function Text25(): string { "the firm declares a technology-only model while also holding customer funds; the technical-service exclusion cannot hold while the provider is in possession of the funds, so a funds-handling reading applies" }
opaque function Text26(): string { "the permitted custody for this class is limited to the provider\U{2019}s own stablecoins and does not extend to other stablecoins, unrelated digital assets or third-party customer funds" }
opaque function Text27(): string { "existing money service businesses are expected to transition to the proposed Act; the proposed Act replaces the Money Service Business Act 2016" }
opaque function Text28(): string { "the regime is proposed, not enacted: the licence classes, perimeter and transition arrangements remain subject to the Bill\U{2019}s drafting; no firm may treat this reading as an enacted licence determination" }

predicate IsTrue(x: Fact) { x.IsBool? && x.b }

opaque function ReadFacts(a: Acts): Facts {
  Facts(IsTrue(a.a0), IsTrue(a.a1), IsTrue(a.a2), IsTrue(a.a3), IsTrue(a.a4), IsTrue(a.a5), IsTrue(a.a6), IsTrue(a.a7), IsTrue(a.a8), IsTrue(a.a9), IsTrue(a.a10))
}

function RejOne(x: Fact, name: string): seq<Rej> {
  if x.NonBool? then [Rej("activities." + name, x.text)] else []
}

opaque function Rejected(a: Acts): seq<Rej> {
  RejOne(a.a0, "holds_customer_funds") +
  RejOne(a.a1, "executes_transfers") +
  RejOne(a.a2, "issues_payment_instruments") +
  RejOne(a.a3, "acquires_transactions") +
  RejOne(a.a4, "money_remittance") +
  RejOne(a.a5, "initiates_payments_without_holding_funds") +
  RejOne(a.a6, "provides_account_information") +
  RejOne(a.a7, "technical_service_only") +
  RejOne(a.a8, "operates_stored_value_wallet") +
  RejOne(a.a9, "commercial_agent_for_one_side") +
  RejOne(a.a10, "limited_network")
}

predicate AnyNonBool(a: Acts) { a.a0.NonBool? || a.a1.NonBool? || a.a2.NonBool? || a.a3.NonBool? || a.a4.NonBool? || a.a5.NonBool? || a.a6.NonBool? || a.a7.NonBool? || a.a8.NonBool? || a.a9.NonBool? || a.a10.NonBool? }

predicate Known(x: Input) { x.profileIsString && (x.profile == "bermuda_psa" || x.profile == "eu_psd2" || x.profile == "uk_psrs") }
predicate Bermuda(x: Input) { x.profileIsString && x.profile == "bermuda_psa" }
predicate Enacted(x: Input) { x.profileIsString && (x.profile == "eu_psd2" || x.profile == "uk_psrs") }
predicate Run(x: Input) { Known(x) && x.actsIsObject }
predicate Flow(f: Facts) { f.holds || f.exec || f.issue || f.acquire || f.remit }

function ClassesBermuda(f: Facts): seq<Cls> {
  (if f.holds || f.exec || f.issue || f.acquire || f.remit then [Cls("payment_handling_provider", (if f.holds then ["holds_customer_funds"] else []) + (if f.exec then ["executes_transfers"] else []) + (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []) + (if f.remit then ["money_remittance"] else []), Text1(), false)] else []) +
  (if f.initiate || f.accounts then [Cls("payment_technology_provider", (if f.initiate then ["initiates_payments_without_holding_funds"] else []) + (if f.accounts then ["provides_account_information"] else []), Text2(), false)] else []) +
  (if f.wallet then [Cls("digital_facility_provider", (if f.wallet then ["operates_stored_value_wallet"] else []), Text3(), false)] else [])
}

function ExclusionsBermuda(f: Facts): seq<Excl> {
  (if f.tech then [Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts || f.wallet), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts || f.wallet then Text4() else Text5())] else []) +
  (if f.agent then [Excl("commercial_agent_for_one_side", false, Text6())] else []) +
  (if f.limited then [Excl("limited_network", false, Text7())] else [])
}

function ClassesEu(f: Facts): seq<Cls> {
  (if f.holds then [Cls("payment_handling", (if f.holds then ["holds_customer_funds"] else []), Text8(), false)] else []) +
  (if f.exec then [Cls("execution_of_payment_transactions", (if f.exec then ["executes_transfers"] else []), "Annex I Part A item 3", false)] else []) +
  (if f.issue || f.acquire then [Cls("issuing_or_acquiring_payment_instruments", (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []), "Annex I Part A item 5", false)] else []) +
  (if f.remit then [Cls("money_remittance", (if f.remit then ["money_remittance"] else []), "Annex I Part A item 6", false)] else []) +
  (if f.initiate then [Cls("payment_initiation_service", (if f.initiate then ["initiates_payments_without_holding_funds"] else []), "Annex I Part A item 7", false)] else []) +
  (if f.accounts then [Cls("account_information_service", (if f.accounts then ["provides_account_information"] else []), "Annex I Part A item 8", false)] else [])
}

function ExclusionsEu(f: Facts): seq<Excl> {
  (if f.tech then [Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts then Text9() else Text10())] else []) +
  (if f.agent then [Excl("commercial_agent_for_one_side", !(f.holds || f.exec || f.issue || f.acquire || f.remit), if f.holds || f.exec || f.issue || f.acquire || f.remit then Text11() else Text12())] else []) +
  (if f.limited then [Excl("limited_network", !(f.holds || f.remit), if f.holds || f.remit then Text13() else Text14())] else [])
}

function ClassesUk(f: Facts): seq<Cls> {
  (if f.holds then [Cls("payment_handling", (if f.holds then ["holds_customer_funds"] else []), Text15(), false)] else []) +
  (if f.exec then [Cls("execution_of_payment_transactions", (if f.exec then ["executes_transfers"] else []), Text16(), false)] else []) +
  (if f.issue || f.acquire then [Cls("issuing_or_acquiring_payment_instruments", (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []), Text17(), false)] else []) +
  (if f.remit then [Cls("money_remittance", (if f.remit then ["money_remittance"] else []), Text18(), false)] else []) +
  (if f.initiate then [Cls("payment_initiation_service", (if f.initiate then ["initiates_payments_without_holding_funds"] else []), Text19(), false)] else []) +
  (if f.accounts then [Cls("account_information_service", (if f.accounts then ["provides_account_information"] else []), Text20(), false)] else [])
}

function ExclusionsUk(f: Facts): seq<Excl> {
  (if f.tech then [Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts then Text21() else Text22())] else []) +
  (if f.agent then [Excl("commercial_agent_for_one_side", !(f.holds || f.exec || f.issue || f.acquire || f.remit), if f.holds || f.exec || f.issue || f.acquire || f.remit then Text11() else Text23())] else []) +
  (if f.limited then [Excl("limited_network", !(f.holds || f.remit), if f.holds || f.remit then Text13() else Text24())] else [])
}


opaque function ClassesFor(profile: string, f: Facts): seq<Cls> {
  if profile == "bermuda_psa" then ClassesBermuda(f) else if profile == "eu_psd2" then ClassesEu(f) else ClassesUk(f)
}

opaque function ExclusionsFor(profile: string, f: Facts): seq<Excl> {
  if profile == "bermuda_psa" then ExclusionsBermuda(f) else if profile == "eu_psd2" then ExclusionsEu(f) else ExclusionsUk(f)
}

lemma Mem3C(b1: bool, c1: Cls, b2: bool, c2: Cls, b3: bool, c3: Cls)
  ensures forall y {:nowarn} :: y in (if b1 then [c1] else []) + (if b2 then [c2] else []) + (if b3 then [c3] else []) <==> (b1 && y == c1) || (b2 && y == c2) || (b3 && y == c3)
{
}

lemma Mem6C(b1: bool, c1: Cls, b2: bool, c2: Cls, b3: bool, c3: Cls, b4: bool, c4: Cls, b5: bool, c5: Cls, b6: bool, c6: Cls)
  ensures forall y {:nowarn} :: y in (if b1 then [c1] else []) + (if b2 then [c2] else []) + (if b3 then [c3] else []) + (if b4 then [c4] else []) + (if b5 then [c5] else []) + (if b6 then [c6] else []) <==> (b1 && y == c1) || (b2 && y == c2) || (b3 && y == c3) || (b4 && y == c4) || (b5 && y == c5) || (b6 && y == c6)
{
}

lemma Mem3E(b1: bool, c1: Excl, b2: bool, c2: Excl, b3: bool, c3: Excl)
  ensures forall y {:nowarn} :: y in (if b1 then [c1] else []) + (if b2 then [c2] else []) + (if b3 then [c3] else []) <==> (b1 && y == c1) || (b2 && y == c2) || (b3 && y == c3)
{
}

predicate AppliedIn(es: seq<Excl>, id: string) { exists e :: e in es && e.id == id && e.applied }
predicate ConsideredIn(es: seq<Excl>, id: string) { exists e :: e in es && e.id == id }
predicate Listed(cs: seq<Cls>, id: string) { exists c :: c in cs && c.id == id }
predicate HasConflict(ks: seq<Conflict>, id: string) { exists k :: k in ks && k.id == id }

predicate SuppressedId(agent: bool, lim: bool, id: string) {
  agent || (lim && (id == "payment_handling" || id == "digital_facility_provider" || id == "issuing_or_acquiring_payment_instruments"))
}

function Suppress(cs: seq<Cls>, agent: bool, lim: bool): seq<Cls> {
  seq(|cs|, i requires 0 <= i < |cs| => cs[i].(suppressed := SuppressedId(agent, lim, cs[i].id)))
}

lemma SuppressKeepsIds(cs: seq<Cls>, agent: bool, lim: bool)
  ensures forall id {:trigger Listed(Suppress(cs, agent, lim), id)} :: Listed(Suppress(cs, agent, lim), id) <==> Listed(cs, id)
{
  var s := Suppress(cs, agent, lim);
  forall id
    ensures Listed(s, id) <==> Listed(cs, id)
  {
    if Listed(cs, id) {
      var c :| c in cs && c.id == id;
      var i :| 0 <= i < |cs| && cs[i] == c;
      assert s[i] in s && s[i].id == id;
    }
    if Listed(s, id) {
      var c :| c in s && c.id == id;
      var i :| 0 <= i < |s| && s[i] == c;
      assert cs[i] in cs && cs[i].id == id;
    }
  }
}

predicate AllSuppressed(cs: seq<Cls>) { |cs| > 0 && forall i :: 0 <= i < |cs| ==> cs[i].suppressed }

opaque function Flags(tech: bool, dfp: bool, proposed: bool, issued: bool, rejected: bool, allSup: bool): seq<string> {
  (if tech then ["PSA_CONFLICT_TECH_CLASS_BUT_HOLDS_FUNDS"] else []) +
  (if dfp then ["PSA_CONFLICT_DFP_CUSTODY_LIMIT_EXCEEDED"] else []) +
  (if proposed then ["PSA_REGIME_PROPOSED_NOT_ENACTED"] else []) +
  (if issued then ["PSA_TRANSITION_NOTE_ISSUED"] else []) +
  (if rejected then ["PSA_INPUTS_REJECTED_RECORDED"] else []) +
  (if allSup then ["PSA_ALL_CLASSES_SUPPRESSED_BY_EXCLUSION"] else [])
}

const TECH_DETAIL: string := Text25()
const DFP_DETAIL: string := Text26()
const MSB_NOTE: string := Text27()
const PROPOSED_NOTE: string := Text28()

lemma RejectedFacts(a: Acts)
  ensures |Rejected(a)| >= 1 <==> AnyNonBool(a)
{
  reveal Rejected();
}

lemma ReadFactsFacts(a: Acts)
  ensures var f := ReadFacts(a); f.holds == IsTrue(a.a0) && f.exec == IsTrue(a.a1) && f.issue == IsTrue(a.a2) && f.acquire == IsTrue(a.a3) && f.remit == IsTrue(a.a4) && f.initiate == IsTrue(a.a5) && f.accounts == IsTrue(a.a6) && f.tech == IsTrue(a.a7) && f.wallet == IsTrue(a.a8) && f.agent == IsTrue(a.a9) && f.limited == IsTrue(a.a10)
{
  reveal ReadFacts();
}

lemma FlagFacts(tech: bool, dfp: bool, proposed: bool, issued: bool, rejected: bool, allSup: bool)
  ensures var w := Flags(tech, dfp, proposed, issued, rejected, allSup);
    ("PSA_CONFLICT_TECH_CLASS_BUT_HOLDS_FUNDS" in w <==> tech) && ("PSA_CONFLICT_DFP_CUSTODY_LIMIT_EXCEEDED" in w <==> dfp) && ("PSA_REGIME_PROPOSED_NOT_ENACTED" in w <==> proposed) &&
    ("PSA_TRANSITION_NOTE_ISSUED" in w <==> issued) && ("PSA_INPUTS_REJECTED_RECORDED" in w <==> rejected) && ("PSA_ALL_CLASSES_SUPPRESSED_BY_EXCLUSION" in w <==> allSup)
{
  reveal Flags();
}

method TwinCompute(x: Input) returns (o: Out)
  ensures o.refused <==> !Run(x)
  ensures !Known(x) ==> o.refusal == "unknown_profile"
  ensures !Known(x) ==> o.warnings == ["PSA_REFUSED_UNKNOWN_PROFILE"]
  ensures Known(x) && !x.actsIsObject ==> o.refusal == "missing_or_invalid_activities"
  ensures Known(x) && !x.actsIsObject ==> o.warnings == ["PSA_REFUSED_MISSING_ACTIVITIES"]
  ensures !Run(x) ==> |o.classes| < 1 && |o.exclusions| < 1 && |o.conflicts| < 1 && o.note == NoNote
  ensures Bermuda(x) ==> o.status == "proposed"
  ensures Enacted(x) ==> o.status == "enacted"
  ensures Run(x) ==> (|o.rejected| >= 1 <==> AnyNonBool(x.acts))
  ensures Run(x) && Bermuda(x) ==> (Listed(o.classes, "payment_handling_provider") <==> Flow(ReadFacts(x.acts)))
  ensures Run(x) && Bermuda(x) ==> (Listed(o.classes, "payment_technology_provider") <==> IsTrue(x.acts.a5) || IsTrue(x.acts.a6))
  ensures Run(x) && Bermuda(x) ==> (Listed(o.classes, "digital_facility_provider") <==> IsTrue(x.acts.a8))
  ensures Run(x) && Enacted(x) ==> (Listed(o.classes, "payment_handling") <==> IsTrue(x.acts.a0))
  ensures Run(x) && Enacted(x) ==> (Listed(o.classes, "execution_of_payment_transactions") <==> IsTrue(x.acts.a1))
  ensures Run(x) && Enacted(x) ==> (Listed(o.classes, "issuing_or_acquiring_payment_instruments") <==> IsTrue(x.acts.a2) || IsTrue(x.acts.a3))
  ensures Run(x) && Enacted(x) ==> (Listed(o.classes, "money_remittance") <==> IsTrue(x.acts.a4))
  ensures Run(x) && Enacted(x) ==> (Listed(o.classes, "payment_initiation_service") <==> IsTrue(x.acts.a5))
  ensures Run(x) && Enacted(x) ==> (Listed(o.classes, "account_information_service") <==> IsTrue(x.acts.a6))
  ensures Run(x) ==> (ConsideredIn(o.exclusions, "technical_service_only") <==> IsTrue(x.acts.a7))
  ensures Run(x) ==> (ConsideredIn(o.exclusions, "commercial_agent_for_one_side") <==> IsTrue(x.acts.a9))
  ensures Run(x) ==> (ConsideredIn(o.exclusions, "limited_network") <==> IsTrue(x.acts.a10))
  ensures Run(x) && Bermuda(x) ==> (AppliedIn(o.exclusions, "technical_service_only") <==> IsTrue(x.acts.a7) && !Flow(ReadFacts(x.acts)) && !IsTrue(x.acts.a5) && !IsTrue(x.acts.a6) && !IsTrue(x.acts.a8))
  ensures Run(x) && Enacted(x) ==> (AppliedIn(o.exclusions, "technical_service_only") <==> IsTrue(x.acts.a7) && !Flow(ReadFacts(x.acts)) && !IsTrue(x.acts.a5) && !IsTrue(x.acts.a6))
  ensures Run(x) && Bermuda(x) ==> !AppliedIn(o.exclusions, "commercial_agent_for_one_side") && !AppliedIn(o.exclusions, "limited_network")
  ensures Run(x) && Enacted(x) ==> (AppliedIn(o.exclusions, "commercial_agent_for_one_side") <==> IsTrue(x.acts.a9) && !Flow(ReadFacts(x.acts)))
  ensures Run(x) && Enacted(x) ==> (AppliedIn(o.exclusions, "limited_network") <==> IsTrue(x.acts.a10) && !IsTrue(x.acts.a0) && !IsTrue(x.acts.a4))
  ensures forall i {:trigger o.classes[i]} :: 0 <= i < |o.classes| ==> (o.classes[i].suppressed <==> SuppressedId(AppliedIn(o.exclusions, "commercial_agent_for_one_side"), AppliedIn(o.exclusions, "limited_network"), o.classes[i].id))
  ensures Run(x) ==> (HasConflict(o.conflicts, "TECH_CLASS_BUT_HOLDS_FUNDS") <==> IsTrue(x.acts.a7) && IsTrue(x.acts.a0))
  ensures Run(x) ==> (HasConflict(o.conflicts, "DFP_CUSTODY_LIMIT_EXCEEDED") <==> Bermuda(x) && IsTrue(x.acts.a8) && IsTrue(x.acts.a0))
  ensures Run(x) && Bermuda(x) && x.licenceIsString && x.licence == "msb_2016" ==> o.note == JustNote(MSB_NOTE) && o.noteIssued
  ensures Run(x) && Bermuda(x) && !(x.licenceIsString && x.licence == "msb_2016") ==> o.note == JustNote(PROPOSED_NOTE) && !o.noteIssued
  ensures Run(x) && Enacted(x) ==> o.note == NoNote && !o.noteIssued
  ensures Run(x) ==> ("PSA_CONFLICT_TECH_CLASS_BUT_HOLDS_FUNDS" in o.warnings <==> IsTrue(x.acts.a7) && IsTrue(x.acts.a0))
  ensures Run(x) ==> ("PSA_CONFLICT_DFP_CUSTODY_LIMIT_EXCEEDED" in o.warnings <==> Bermuda(x) && IsTrue(x.acts.a8) && IsTrue(x.acts.a0))
  ensures Run(x) ==> ("PSA_REGIME_PROPOSED_NOT_ENACTED" in o.warnings <==> Bermuda(x))
  ensures Run(x) ==> ("PSA_TRANSITION_NOTE_ISSUED" in o.warnings <==> o.noteIssued)
  ensures Run(x) ==> ("PSA_INPUTS_REJECTED_RECORDED" in o.warnings <==> AnyNonBool(x.acts))
  ensures Run(x) ==> ("PSA_ALL_CLASSES_SUPPRESSED_BY_EXCLUSION" in o.warnings <==> AllSuppressed(o.classes))
{
  var known := Known(x);
  if !known {
    o := Out(true, "unknown_profile", [], [], [], [], NoNote, false, "", ["PSA_REFUSED_UNKNOWN_PROFILE"]);
    return;
  }
  var status := if Bermuda(x) then "proposed" else "enacted";
  if !x.actsIsObject {
    o := Out(true, "missing_or_invalid_activities", [], [], [], [], NoNote, false, status, ["PSA_REFUSED_MISSING_ACTIVITIES"]);
    return;
  }
  var f := ReadFacts(x.acts);
  ReadFactsFacts(x.acts);
  var rejected := Rejected(x.acts);
  RejectedFacts(x.acts);
  var exclusions := ExclusionsFor(x.profile, f);
  ExclusionFacts(x, f);
  var agent := AppliedIn(exclusions, "commercial_agent_for_one_side");
  var lim := AppliedIn(exclusions, "limited_network");
  var base := ClassesFor(x.profile, f);
  ClassFacts(x, f);
  SuppressKeepsIds(base, agent, lim);
  var classes := Suppress(base, agent, lim);
  var tech := f.tech && f.holds;
  var dfp := Bermuda(x) && Listed(base, "digital_facility_provider") && f.holds;
  var conflicts := (if tech then [Conflict("TECH_CLASS_BUT_HOLDS_FUNDS", TECH_DETAIL)] else []) +
    (if dfp then [Conflict("DFP_CUSTODY_LIMIT_EXCEEDED", DFP_DETAIL)] else []);
  var issued := Bermuda(x) && x.licenceIsString && x.licence == "msb_2016";
  var note := if issued then JustNote(MSB_NOTE) else if Bermuda(x) then JustNote(PROPOSED_NOTE) else NoNote;
  var allSup := AllSuppressed(classes);
  FlagFacts(tech, dfp, Bermuda(x), issued, |rejected| > 0, allSup);
  var warnings := Flags(tech, dfp, Bermuda(x), issued, |rejected| > 0, allSup);
  o := Out(false, "", rejected, classes, exclusions, conflicts, note, issued, status, warnings);
}

lemma ClassesBermudaFacts(f: Facts)
  ensures (Listed(ClassesBermuda(f), "payment_handling_provider") <==> Flow(f))
  ensures (Listed(ClassesBermuda(f), "payment_technology_provider") <==> f.initiate || f.accounts)
  ensures (Listed(ClassesBermuda(f), "digital_facility_provider") <==> f.wallet)
{
  Mem3C(f.holds || f.exec || f.issue || f.acquire || f.remit, Cls("payment_handling_provider", (if f.holds then ["holds_customer_funds"] else []) + (if f.exec then ["executes_transfers"] else []) + (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []) + (if f.remit then ["money_remittance"] else []), Text1(), false), f.initiate || f.accounts, Cls("payment_technology_provider", (if f.initiate then ["initiates_payments_without_holding_funds"] else []) + (if f.accounts then ["provides_account_information"] else []), Text2(), false), f.wallet, Cls("digital_facility_provider", (if f.wallet then ["operates_stored_value_wallet"] else []), Text3(), false));
  if f.holds || f.exec || f.issue || f.acquire || f.remit {
    assert Cls("payment_handling_provider", (if f.holds then ["holds_customer_funds"] else []) + (if f.exec then ["executes_transfers"] else []) + (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []) + (if f.remit then ["money_remittance"] else []), Text1(), false) in ClassesBermuda(f);
  }
  if f.initiate || f.accounts {
    assert Cls("payment_technology_provider", (if f.initiate then ["initiates_payments_without_holding_funds"] else []) + (if f.accounts then ["provides_account_information"] else []), Text2(), false) in ClassesBermuda(f);
  }
  if f.wallet {
    assert Cls("digital_facility_provider", (if f.wallet then ["operates_stored_value_wallet"] else []), Text3(), false) in ClassesBermuda(f);
  }
}

lemma ClassesEuFacts(f: Facts)
  ensures (Listed(ClassesEu(f), "payment_handling") <==> f.holds)
  ensures (Listed(ClassesEu(f), "execution_of_payment_transactions") <==> f.exec)
  ensures (Listed(ClassesEu(f), "issuing_or_acquiring_payment_instruments") <==> f.issue || f.acquire)
  ensures (Listed(ClassesEu(f), "money_remittance") <==> f.remit)
  ensures (Listed(ClassesEu(f), "payment_initiation_service") <==> f.initiate)
  ensures (Listed(ClassesEu(f), "account_information_service") <==> f.accounts)
{
  Mem6C(f.holds, Cls("payment_handling", (if f.holds then ["holds_customer_funds"] else []), Text8(), false), f.exec, Cls("execution_of_payment_transactions", (if f.exec then ["executes_transfers"] else []), "Annex I Part A item 3", false), f.issue || f.acquire, Cls("issuing_or_acquiring_payment_instruments", (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []), "Annex I Part A item 5", false), f.remit, Cls("money_remittance", (if f.remit then ["money_remittance"] else []), "Annex I Part A item 6", false), f.initiate, Cls("payment_initiation_service", (if f.initiate then ["initiates_payments_without_holding_funds"] else []), "Annex I Part A item 7", false), f.accounts, Cls("account_information_service", (if f.accounts then ["provides_account_information"] else []), "Annex I Part A item 8", false));
  if f.holds {
    assert Cls("payment_handling", (if f.holds then ["holds_customer_funds"] else []), Text8(), false) in ClassesEu(f);
  }
  if f.exec {
    assert Cls("execution_of_payment_transactions", (if f.exec then ["executes_transfers"] else []), "Annex I Part A item 3", false) in ClassesEu(f);
  }
  if f.issue || f.acquire {
    assert Cls("issuing_or_acquiring_payment_instruments", (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []), "Annex I Part A item 5", false) in ClassesEu(f);
  }
  if f.remit {
    assert Cls("money_remittance", (if f.remit then ["money_remittance"] else []), "Annex I Part A item 6", false) in ClassesEu(f);
  }
  if f.initiate {
    assert Cls("payment_initiation_service", (if f.initiate then ["initiates_payments_without_holding_funds"] else []), "Annex I Part A item 7", false) in ClassesEu(f);
  }
  if f.accounts {
    assert Cls("account_information_service", (if f.accounts then ["provides_account_information"] else []), "Annex I Part A item 8", false) in ClassesEu(f);
  }
}

lemma ClassesUkFacts(f: Facts)
  ensures (Listed(ClassesUk(f), "payment_handling") <==> f.holds)
  ensures (Listed(ClassesUk(f), "execution_of_payment_transactions") <==> f.exec)
  ensures (Listed(ClassesUk(f), "issuing_or_acquiring_payment_instruments") <==> f.issue || f.acquire)
  ensures (Listed(ClassesUk(f), "money_remittance") <==> f.remit)
  ensures (Listed(ClassesUk(f), "payment_initiation_service") <==> f.initiate)
  ensures (Listed(ClassesUk(f), "account_information_service") <==> f.accounts)
{
  Mem6C(f.holds, Cls("payment_handling", (if f.holds then ["holds_customer_funds"] else []), Text15(), false), f.exec, Cls("execution_of_payment_transactions", (if f.exec then ["executes_transfers"] else []), Text16(), false), f.issue || f.acquire, Cls("issuing_or_acquiring_payment_instruments", (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []), Text17(), false), f.remit, Cls("money_remittance", (if f.remit then ["money_remittance"] else []), Text18(), false), f.initiate, Cls("payment_initiation_service", (if f.initiate then ["initiates_payments_without_holding_funds"] else []), Text19(), false), f.accounts, Cls("account_information_service", (if f.accounts then ["provides_account_information"] else []), Text20(), false));
  if f.holds {
    assert Cls("payment_handling", (if f.holds then ["holds_customer_funds"] else []), Text15(), false) in ClassesUk(f);
  }
  if f.exec {
    assert Cls("execution_of_payment_transactions", (if f.exec then ["executes_transfers"] else []), Text16(), false) in ClassesUk(f);
  }
  if f.issue || f.acquire {
    assert Cls("issuing_or_acquiring_payment_instruments", (if f.issue then ["issues_payment_instruments"] else []) + (if f.acquire then ["acquires_transactions"] else []), Text17(), false) in ClassesUk(f);
  }
  if f.remit {
    assert Cls("money_remittance", (if f.remit then ["money_remittance"] else []), Text18(), false) in ClassesUk(f);
  }
  if f.initiate {
    assert Cls("payment_initiation_service", (if f.initiate then ["initiates_payments_without_holding_funds"] else []), Text19(), false) in ClassesUk(f);
  }
  if f.accounts {
    assert Cls("account_information_service", (if f.accounts then ["provides_account_information"] else []), Text20(), false) in ClassesUk(f);
  }
}

lemma ClassFacts(x: Input, f: Facts)
  requires Known(x)
  ensures Bermuda(x) ==> (Listed(ClassesFor(x.profile, f), "payment_handling_provider") <==> Flow(f))
  ensures Bermuda(x) ==> (Listed(ClassesFor(x.profile, f), "payment_technology_provider") <==> f.initiate || f.accounts)
  ensures Bermuda(x) ==> (Listed(ClassesFor(x.profile, f), "digital_facility_provider") <==> f.wallet)
  ensures Enacted(x) ==> (Listed(ClassesFor(x.profile, f), "payment_handling") <==> f.holds)
  ensures Enacted(x) ==> (Listed(ClassesFor(x.profile, f), "execution_of_payment_transactions") <==> f.exec)
  ensures Enacted(x) ==> (Listed(ClassesFor(x.profile, f), "issuing_or_acquiring_payment_instruments") <==> f.issue || f.acquire)
  ensures Enacted(x) ==> (Listed(ClassesFor(x.profile, f), "money_remittance") <==> f.remit)
  ensures Enacted(x) ==> (Listed(ClassesFor(x.profile, f), "payment_initiation_service") <==> f.initiate)
  ensures Enacted(x) ==> (Listed(ClassesFor(x.profile, f), "account_information_service") <==> f.accounts)
{
  reveal ClassesFor();
  if x.profile == "bermuda_psa" {
    ClassesBermudaFacts(f);
  }
  if x.profile == "eu_psd2" {
    ClassesEuFacts(f);
  }
  if x.profile == "uk_psrs" {
    ClassesUkFacts(f);
  }
}

lemma ExclusionsBermudaFacts(f: Facts)
  ensures ConsideredIn(ExclusionsBermuda(f), "technical_service_only") <==> f.tech
  ensures ConsideredIn(ExclusionsBermuda(f), "commercial_agent_for_one_side") <==> f.agent
  ensures ConsideredIn(ExclusionsBermuda(f), "limited_network") <==> f.limited
  ensures (AppliedIn(ExclusionsBermuda(f), "technical_service_only") <==> f.tech && !Flow(f) && !f.initiate && !f.accounts && !f.wallet)
  ensures !AppliedIn(ExclusionsBermuda(f), "commercial_agent_for_one_side") && !AppliedIn(ExclusionsBermuda(f), "limited_network")
{
  Mem3E(f.tech, Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts || f.wallet), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts || f.wallet then Text4() else Text5()), f.agent, Excl("commercial_agent_for_one_side", false, Text6()), f.limited, Excl("limited_network", false, Text7()));
  if f.tech {
    assert Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts || f.wallet), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts || f.wallet then Text4() else Text5()) in ExclusionsBermuda(f);
  }
  if f.agent {
    assert Excl("commercial_agent_for_one_side", false, Text6()) in ExclusionsBermuda(f);
  }
  if f.limited {
    assert Excl("limited_network", false, Text7()) in ExclusionsBermuda(f);
  }
}

lemma ExclusionsEuFacts(f: Facts)
  ensures ConsideredIn(ExclusionsEu(f), "technical_service_only") <==> f.tech
  ensures ConsideredIn(ExclusionsEu(f), "commercial_agent_for_one_side") <==> f.agent
  ensures ConsideredIn(ExclusionsEu(f), "limited_network") <==> f.limited
  ensures (AppliedIn(ExclusionsEu(f), "technical_service_only") <==> f.tech && !Flow(f) && !f.initiate && !f.accounts)
  ensures (AppliedIn(ExclusionsEu(f), "commercial_agent_for_one_side") <==> f.agent && !Flow(f))
  ensures (AppliedIn(ExclusionsEu(f), "limited_network") <==> f.limited && !f.holds && !f.remit)
{
  Mem3E(f.tech, Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts then Text9() else Text10()), f.agent, Excl("commercial_agent_for_one_side", !(f.holds || f.exec || f.issue || f.acquire || f.remit), if f.holds || f.exec || f.issue || f.acquire || f.remit then Text11() else Text12()), f.limited, Excl("limited_network", !(f.holds || f.remit), if f.holds || f.remit then Text13() else Text14()));
  if f.tech {
    assert Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts then Text9() else Text10()) in ExclusionsEu(f);
  }
  if f.agent {
    assert Excl("commercial_agent_for_one_side", !(f.holds || f.exec || f.issue || f.acquire || f.remit), if f.holds || f.exec || f.issue || f.acquire || f.remit then Text11() else Text12()) in ExclusionsEu(f);
  }
  if f.limited {
    assert Excl("limited_network", !(f.holds || f.remit), if f.holds || f.remit then Text13() else Text14()) in ExclusionsEu(f);
  }
}

lemma ExclusionsUkFacts(f: Facts)
  ensures ConsideredIn(ExclusionsUk(f), "technical_service_only") <==> f.tech
  ensures ConsideredIn(ExclusionsUk(f), "commercial_agent_for_one_side") <==> f.agent
  ensures ConsideredIn(ExclusionsUk(f), "limited_network") <==> f.limited
  ensures (AppliedIn(ExclusionsUk(f), "technical_service_only") <==> f.tech && !Flow(f) && !f.initiate && !f.accounts)
  ensures (AppliedIn(ExclusionsUk(f), "commercial_agent_for_one_side") <==> f.agent && !Flow(f))
  ensures (AppliedIn(ExclusionsUk(f), "limited_network") <==> f.limited && !f.holds && !f.remit)
{
  Mem3E(f.tech, Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts then Text21() else Text22()), f.agent, Excl("commercial_agent_for_one_side", !(f.holds || f.exec || f.issue || f.acquire || f.remit), if f.holds || f.exec || f.issue || f.acquire || f.remit then Text11() else Text23()), f.limited, Excl("limited_network", !(f.holds || f.remit), if f.holds || f.remit then Text13() else Text24()));
  if f.tech {
    assert Excl("technical_service_only", !(f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts), if f.holds || f.exec || f.issue || f.acquire || f.remit || f.initiate || f.accounts then Text21() else Text22()) in ExclusionsUk(f);
  }
  if f.agent {
    assert Excl("commercial_agent_for_one_side", !(f.holds || f.exec || f.issue || f.acquire || f.remit), if f.holds || f.exec || f.issue || f.acquire || f.remit then Text11() else Text23()) in ExclusionsUk(f);
  }
  if f.limited {
    assert Excl("limited_network", !(f.holds || f.remit), if f.holds || f.remit then Text13() else Text24()) in ExclusionsUk(f);
  }
}

lemma ExclusionFacts(x: Input, f: Facts)
  requires Known(x)
  ensures ConsideredIn(ExclusionsFor(x.profile, f), "technical_service_only") <==> f.tech
  ensures ConsideredIn(ExclusionsFor(x.profile, f), "commercial_agent_for_one_side") <==> f.agent
  ensures ConsideredIn(ExclusionsFor(x.profile, f), "limited_network") <==> f.limited
  ensures Bermuda(x) ==> (AppliedIn(ExclusionsFor(x.profile, f), "technical_service_only") <==> f.tech && !Flow(f) && !f.initiate && !f.accounts && !f.wallet)
  ensures Enacted(x) ==> (AppliedIn(ExclusionsFor(x.profile, f), "technical_service_only") <==> f.tech && !Flow(f) && !f.initiate && !f.accounts)
  ensures Bermuda(x) ==> !AppliedIn(ExclusionsFor(x.profile, f), "commercial_agent_for_one_side") && !AppliedIn(ExclusionsFor(x.profile, f), "limited_network")
  ensures Enacted(x) ==> (AppliedIn(ExclusionsFor(x.profile, f), "commercial_agent_for_one_side") <==> f.agent && !Flow(f))
  ensures Enacted(x) ==> (AppliedIn(ExclusionsFor(x.profile, f), "limited_network") <==> f.limited && !f.holds && !f.remit)
{
  reveal ExclusionsFor();
  if x.profile == "bermuda_psa" {
    ExclusionsBermudaFacts(f);
  }
  if x.profile == "eu_psd2" {
    ExclusionsEuFacts(f);
  }
  if x.profile == "uk_psrs" {
    ExclusionsUkFacts(f);
  }
}

method TwinComputeFull(x: Input) returns (o: Out)
{
  o := TwinCompute(x);
}

method AssertSpec(x: Input) returns (o: Out)
{
  o := TwinCompute(x);
  assert o.refused <==> !Run(x);
  assert !Known(x) ==> o.refusal == "unknown_profile";
  assert !Known(x) ==> o.warnings == ["PSA_REFUSED_UNKNOWN_PROFILE"];
  assert Known(x) && !x.actsIsObject ==> o.refusal == "missing_or_invalid_activities";
  assert Known(x) && !x.actsIsObject ==> o.warnings == ["PSA_REFUSED_MISSING_ACTIVITIES"];
  assert !Run(x) ==> |o.classes| < 1 && |o.exclusions| < 1 && |o.conflicts| < 1 && o.note == NoNote;
  assert Bermuda(x) ==> o.status == "proposed";
  assert Enacted(x) ==> o.status == "enacted";
  assert Run(x) ==> (|o.rejected| >= 1 <==> AnyNonBool(x.acts));
  assert Run(x) && Bermuda(x) ==> (Listed(o.classes, "payment_handling_provider") <==> Flow(ReadFacts(x.acts)));
  assert Run(x) && Bermuda(x) ==> (Listed(o.classes, "payment_technology_provider") <==> IsTrue(x.acts.a5) || IsTrue(x.acts.a6));
  assert Run(x) && Bermuda(x) ==> (Listed(o.classes, "digital_facility_provider") <==> IsTrue(x.acts.a8));
  assert Run(x) && Enacted(x) ==> (Listed(o.classes, "payment_handling") <==> IsTrue(x.acts.a0));
  assert Run(x) && Enacted(x) ==> (Listed(o.classes, "execution_of_payment_transactions") <==> IsTrue(x.acts.a1));
  assert Run(x) && Enacted(x) ==> (Listed(o.classes, "issuing_or_acquiring_payment_instruments") <==> IsTrue(x.acts.a2) || IsTrue(x.acts.a3));
  assert Run(x) && Enacted(x) ==> (Listed(o.classes, "money_remittance") <==> IsTrue(x.acts.a4));
  assert Run(x) && Enacted(x) ==> (Listed(o.classes, "payment_initiation_service") <==> IsTrue(x.acts.a5));
  assert Run(x) && Enacted(x) ==> (Listed(o.classes, "account_information_service") <==> IsTrue(x.acts.a6));
  assert Run(x) ==> (ConsideredIn(o.exclusions, "technical_service_only") <==> IsTrue(x.acts.a7));
  assert Run(x) ==> (ConsideredIn(o.exclusions, "commercial_agent_for_one_side") <==> IsTrue(x.acts.a9));
  assert Run(x) ==> (ConsideredIn(o.exclusions, "limited_network") <==> IsTrue(x.acts.a10));
  assert Run(x) && Bermuda(x) ==> (AppliedIn(o.exclusions, "technical_service_only") <==> IsTrue(x.acts.a7) && !Flow(ReadFacts(x.acts)) && !IsTrue(x.acts.a5) && !IsTrue(x.acts.a6) && !IsTrue(x.acts.a8));
  assert Run(x) && Enacted(x) ==> (AppliedIn(o.exclusions, "technical_service_only") <==> IsTrue(x.acts.a7) && !Flow(ReadFacts(x.acts)) && !IsTrue(x.acts.a5) && !IsTrue(x.acts.a6));
  assert Run(x) && Bermuda(x) ==> !AppliedIn(o.exclusions, "commercial_agent_for_one_side") && !AppliedIn(o.exclusions, "limited_network");
  assert Run(x) && Enacted(x) ==> (AppliedIn(o.exclusions, "commercial_agent_for_one_side") <==> IsTrue(x.acts.a9) && !Flow(ReadFacts(x.acts)));
  assert Run(x) && Enacted(x) ==> (AppliedIn(o.exclusions, "limited_network") <==> IsTrue(x.acts.a10) && !IsTrue(x.acts.a0) && !IsTrue(x.acts.a4));
  assert forall i {:trigger o.classes[i]} :: 0 <= i < |o.classes| ==> (o.classes[i].suppressed <==> SuppressedId(AppliedIn(o.exclusions, "commercial_agent_for_one_side"), AppliedIn(o.exclusions, "limited_network"), o.classes[i].id));
  assert Run(x) ==> (HasConflict(o.conflicts, "TECH_CLASS_BUT_HOLDS_FUNDS") <==> IsTrue(x.acts.a7) && IsTrue(x.acts.a0));
  assert Run(x) ==> (HasConflict(o.conflicts, "DFP_CUSTODY_LIMIT_EXCEEDED") <==> Bermuda(x) && IsTrue(x.acts.a8) && IsTrue(x.acts.a0));
  assert Run(x) && Bermuda(x) && x.licenceIsString && x.licence == "msb_2016" ==> o.note == JustNote(MSB_NOTE) && o.noteIssued;
  assert Run(x) && Bermuda(x) && !(x.licenceIsString && x.licence == "msb_2016") ==> o.note == JustNote(PROPOSED_NOTE) && !o.noteIssued;
  assert Run(x) && Enacted(x) ==> o.note == NoNote && !o.noteIssued;
  assert Run(x) ==> ("PSA_CONFLICT_TECH_CLASS_BUT_HOLDS_FUNDS" in o.warnings <==> IsTrue(x.acts.a7) && IsTrue(x.acts.a0));
  assert Run(x) ==> ("PSA_CONFLICT_DFP_CUSTODY_LIMIT_EXCEEDED" in o.warnings <==> Bermuda(x) && IsTrue(x.acts.a8) && IsTrue(x.acts.a0));
  assert Run(x) ==> ("PSA_REGIME_PROPOSED_NOT_ENACTED" in o.warnings <==> Bermuda(x));
  assert Run(x) ==> ("PSA_TRANSITION_NOTE_ISSUED" in o.warnings <==> o.noteIssued);
  assert Run(x) ==> ("PSA_INPUTS_REJECTED_RECORDED" in o.warnings <==> AnyNonBool(x.acts));
  assert Run(x) ==> ("PSA_ALL_CLASSES_SUPPRESSED_BY_EXCLUSION" in o.warnings <==> AllSuppressed(o.classes));
}

// ---- witnesses from fixture vectors ----

function WalletFacts(): Facts { Facts(true, false, false, false, false, false, false, false, true, false, false) }

lemma WitnessWalletCustodyBermuda()
  ensures |ClassesBermuda(WalletFacts())| == 2
  ensures ClassesBermuda(WalletFacts())[1].id == "digital_facility_provider"
{
}

lemma WitnessLimitedNetworkUk()
  ensures AppliedIn(ExclusionsUk(Facts(false, false, false, false, false, false, false, false, true, false, true)), "limited_network")
{
  var es := ExclusionsUk(Facts(false, false, false, false, false, false, false, false, true, false, true));
  assert es[0] in es;
}

// Profile ids named in a refusal.
const ACCEPTED_PROFILES: seq<seq<char>> := ["bermuda_psa", "eu_psd2", "uk_psrs"]
