// Model of compute(pp) for the Canton party allowlist screen: a decision table
// with no arithmetic. Each raw field arrives tagged by JSON kind; truthiness and
// string equality are decided here. party_name is carried by source position.
// A parties value that is not a list, or a null entry, is out of domain (the
// original code raises an error on it).

datatype JV = VUndef | VNull | VBool(b: bool) | VNum(falsy: bool) | VStr(s: seq<char>) | VObj

datatype RawParty = RNull | RParty(fatf_status: JV, pep: JV, adverse_media: JV, lei: JV, daml_party_id_known: JV, canton_access: JV)

datatype RawParties = PAbsent | PList(items: seq<RawParty>) | PBad

predicate Truthy(v: JV)
{
  match v
  case VUndef => false
  case VNull => false
  case VBool(b) => b
  case VNum(z) => !z
  case VStr(s) => s != ""
  case VObj => true
}

function Classify(r: RawParty): Party
{
  if r.RNull? then Party(2, false, false, false, false, false)
  else Party(
    if r.fatf_status == VStr("black_list") then 0 else if r.fatf_status == VStr("grey_list") then 1 else 2,
    Truthy(r.pep), Truthy(r.adverse_media), !Truthy(r.lei), !Truthy(r.daml_party_id_known),
    r.canton_access == VStr("unknown"))
}

function DecisionText(d: int): seq<char>
{
  if d == 0 then "APPROVED" else if d == 1 then "APPROVED_WITH_CONDITIONS" else "REJECTED"
}

function VerdictText(v: int): seq<char>
{
  if v == 0 then "ALL_APPROVED" else if v == 1 then "CONDITIONAL" else "ONE_OR_MORE_REJECTED"
}

function {:opaque} FlagsOf(p: Party): seq<seq<char>>
{
  (if p.fatf == 0 then ["FATF_BLACK_LIST_MATCH"]
   else if p.fatf == 1 then ["FATF_GREY_LIST_MATCH", "ENHANCED_DUE_DILIGENCE_REQUIRED"] else []) +
  (if p.pep && p.fatf != 0
   then ["PEP_IDENTIFIED"] + (if p.fatf != 1 then ["ENHANCED_DUE_DILIGENCE_REQUIRED"] else []) else []) +
  (if p.adverse && p.fatf != 0 then ["ADVERSE_MEDIA_FLAG"] else []) +
  (if p.leiMissing then ["TRAVEL_RULE_LEI_MISSING"] else []) +
  (if p.damlMissing then ["CANTON_PARTY_ID_MISSING"] else []) +
  (if p.cantonUnknown then ["CANTON_ACCESS_UNVERIFIED"] else [])
}

const FATF_BLACK: int := 0
const FATF_GREY: int := 1
const FATF_OTHER: int := 2

const DEC_APPROVED: int := 0
const DEC_CONDITIONAL: int := 1
const DEC_REJECTED: int := 2

const PV_ALL_APPROVED: int := 0
const PV_CONDITIONAL: int := 1
const PV_REJECTED: int := 2

datatype Party = Party(
  fatf: int,
  pep: bool,
  adverse: bool,
  leiMissing: bool,
  damlMissing: bool,
  cantonUnknown: bool
)

datatype PartyOut = PartyOut(
  decision: int,
  black: bool,
  grey: bool,
  pepIdentified: bool,
  adverse: bool,
  edd: bool,
  leiMissing: bool,
  damlMissing: bool,
  cantonUnknown: bool,
  src: int,
  decisionText: seq<char>,
  flags: seq<seq<char>>
)

datatype Out = Out(
  verdictText: seq<char>,
  portfolioVerdict: int,
  partyCount: int,
  parties: seq<PartyOut>
)

function {:opaque} partyDecision(fatf: int, pep: bool, adverse: bool): int
{
  if fatf == FATF_BLACK then DEC_REJECTED
  else if fatf == FATF_GREY || pep || adverse then DEC_CONDITIONAL
  else DEC_APPROVED
}

function {:opaque} fBlack(fatf: int): bool { fatf == FATF_BLACK }
function {:opaque} fGrey(fatf: int): bool { fatf == FATF_GREY }
function {:opaque} fPep(fatf: int, pep: bool): bool { pep && fatf != FATF_BLACK }
function {:opaque} fAdverse(fatf: int, adverse: bool): bool { adverse && fatf != FATF_BLACK }
function {:opaque} fEdd(fatf: int, pep: bool): bool { fGrey(fatf) || fPep(fatf, pep) }
function {:opaque} fLei(leiMissing: bool): bool { leiMissing }
function {:opaque} fDaml(damlMissing: bool): bool { damlMissing }
function {:opaque} fCanton(cantonUnknown: bool): bool { cantonUnknown }

function {:opaque} anyDecision(parties: seq<Party>, d: int, i: int): bool
  decreases |parties| - i
{
  if i < 0 || i >= |parties| then false
  else (partyDecision(parties[i].fatf, parties[i].pep, parties[i].adverse) == d) || anyDecision(parties, d, i + 1)
}

function anyRejected(parties: seq<Party>): bool { anyDecision(parties, DEC_REJECTED, 0) }
function anyConditional(parties: seq<Party>): bool { anyDecision(parties, DEC_CONDITIONAL, 0) }

function {:opaque} portfolioVerdict(parties: seq<Party>): int
{
  if anyRejected(parties) then PV_REJECTED
  else if anyConditional(parties) then PV_CONDITIONAL
  else PV_ALL_APPROVED
}

lemma PartyDecisionSpectrum(fatf: int, pep: bool, adverse: bool)
  ensures (partyDecision(fatf, pep, adverse) == DEC_REJECTED) == (fatf == FATF_BLACK)
  ensures (partyDecision(fatf, pep, adverse) == DEC_CONDITIONAL) == ((fatf != FATF_BLACK) && ((fatf == FATF_GREY) || pep || adverse))
  ensures (partyDecision(fatf, pep, adverse) == DEC_APPROVED) == ((fatf != FATF_BLACK) && (fatf != FATF_GREY) && (!pep) && (!adverse))
  ensures partyDecision(fatf, pep, adverse) == DEC_APPROVED || partyDecision(fatf, pep, adverse) == DEC_CONDITIONAL || partyDecision(fatf, pep, adverse) == DEC_REJECTED
{
  reveal partyDecision();
  if fatf == FATF_BLACK {
  } else if fatf == FATF_GREY || pep || adverse {
  } else {
  }
}

lemma PartyFlagSpectrum(fatf: int, pep: bool, adverse: bool, leiMissing: bool, damlMissing: bool, cantonUnknown: bool)
  ensures fBlack(fatf) == (fatf == FATF_BLACK)
  ensures fGrey(fatf) == (fatf == FATF_GREY)
  ensures fPep(fatf, pep) == (pep && fatf != FATF_BLACK)
  ensures fAdverse(fatf, adverse) == (adverse && fatf != FATF_BLACK)
  ensures fEdd(fatf, pep) == ((fatf == FATF_GREY) || (pep && fatf != FATF_BLACK))
  ensures fLei(leiMissing) == leiMissing
  ensures fDaml(damlMissing) == damlMissing
  ensures fCanton(cantonUnknown) == cantonUnknown
{
  reveal fBlack();
  reveal fGrey();
  reveal fPep();
  reveal fAdverse();
  reveal fEdd();
  reveal fLei();
  reveal fDaml();
  reveal fCanton();
}

lemma AnyDecisionSpec(parties: seq<Party>, d: int, i: int)
  requires 0 <= i <= |parties|
  ensures anyDecision(parties, d, i) == (exists k :: i <= k < |parties| && partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse) == d)
  decreases |parties| - i
{
  reveal anyDecision();
  if i < |parties| {
    AnyDecisionSpec(parties, d, i + 1);
  }
}

lemma PortfolioVerdictSpectrum(parties: seq<Party>)
  ensures portfolioVerdict(parties) == PV_REJECTED || portfolioVerdict(parties) == PV_CONDITIONAL || portfolioVerdict(parties) == PV_ALL_APPROVED
  ensures (portfolioVerdict(parties) == PV_REJECTED) == anyRejected(parties)
  ensures (portfolioVerdict(parties) == PV_CONDITIONAL) == ((!anyRejected(parties)) && anyConditional(parties))
  ensures (portfolioVerdict(parties) == PV_ALL_APPROVED) == ((!anyRejected(parties)) && (!anyConditional(parties)))
{
  reveal portfolioVerdict();
}

lemma AllPartyDecisionSpectra(parties: seq<Party>, i: int)
  requires 0 <= i <= |parties|
  ensures forall k :: 0 <= k < i ==>
    ((partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse) == DEC_REJECTED) == (parties[k].fatf == FATF_BLACK)) &&
    ((partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse) == DEC_CONDITIONAL) == ((parties[k].fatf != FATF_BLACK) && ((parties[k].fatf == FATF_GREY) || parties[k].pep || parties[k].adverse))) &&
    ((partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse) == DEC_APPROVED) == ((parties[k].fatf != FATF_BLACK) && (parties[k].fatf != FATF_GREY) && (!parties[k].pep) && (!parties[k].adverse)))
  decreases i
{
  if i > 0 {
    AllPartyDecisionSpectra(parties, i - 1);
    PartyDecisionSpectrum(parties[i - 1].fatf, parties[i - 1].pep, parties[i - 1].adverse);
  }
}

lemma AllPartyFlagSpectra(parties: seq<Party>, i: int)
  requires 0 <= i <= |parties|
  ensures forall k :: 0 <= k < i ==>
    (fBlack(parties[k].fatf) == (parties[k].fatf == FATF_BLACK)) &&
    (fGrey(parties[k].fatf) == (parties[k].fatf == FATF_GREY)) &&
    (fPep(parties[k].fatf, parties[k].pep) == (parties[k].pep && parties[k].fatf != FATF_BLACK)) &&
    (fAdverse(parties[k].fatf, parties[k].adverse) == (parties[k].adverse && parties[k].fatf != FATF_BLACK)) &&
    (fEdd(parties[k].fatf, parties[k].pep) == ((parties[k].fatf == FATF_GREY) || (parties[k].pep && parties[k].fatf != FATF_BLACK))) &&
    (fLei(parties[k].leiMissing) == parties[k].leiMissing) &&
    (fDaml(parties[k].damlMissing) == parties[k].damlMissing) &&
    (fCanton(parties[k].cantonUnknown) == parties[k].cantonUnknown)
  decreases i
{
  if i > 0 {
    AllPartyFlagSpectra(parties, i - 1);
    PartyFlagSpectrum(parties[i - 1].fatf, parties[i - 1].pep, parties[i - 1].adverse, parties[i - 1].leiMissing, parties[i - 1].damlMissing, parties[i - 1].cantonUnknown);
  }
}

lemma LeiFlag(p: Party)
  ensures ("TRAVEL_RULE_LEI_MISSING" in FlagsOf(p)) == p.leiMissing
{
  reveal FlagsOf();
}

function {:opaque} Mk(p: Party, k: int): PartyOut
{
  PartyOut(
    partyDecision(p.fatf, p.pep, p.adverse), fBlack(p.fatf), fGrey(p.fatf), fPep(p.fatf, p.pep),
    fAdverse(p.fatf, p.adverse), fEdd(p.fatf, p.pep), fLei(p.leiMissing), fDaml(p.damlMissing),
    fCanton(p.cantonUnknown), k, DecisionText(partyDecision(p.fatf, p.pep, p.adverse)), FlagsOf(p))
}

lemma MkSpec(p: Party, k: int)
  ensures (Mk(p, k).decision == partyDecision(p.fatf, p.pep, p.adverse)) &&
    (((Mk(p, k).decision == DEC_REJECTED) == (p.fatf == FATF_BLACK))) &&
    (((Mk(p, k).decision == DEC_CONDITIONAL) == ((p.fatf != FATF_BLACK) && ((p.fatf == FATF_GREY) || p.pep || p.adverse)))) &&
    (((Mk(p, k).decision == DEC_APPROVED) == ((p.fatf != FATF_BLACK) && (p.fatf != FATF_GREY) && (!p.pep) && (!p.adverse)))) &&
    ((Mk(p, k).decision == DEC_APPROVED || Mk(p, k).decision == DEC_CONDITIONAL || Mk(p, k).decision == DEC_REJECTED)) &&
    ((Mk(p, k).black == (p.fatf == FATF_BLACK))) &&
    ((Mk(p, k).grey == (p.fatf == FATF_GREY))) &&
    ((Mk(p, k).pepIdentified == (p.pep && (p.fatf != FATF_BLACK)))) &&
    ((Mk(p, k).adverse == (p.adverse && (p.fatf != FATF_BLACK)))) &&
    ((Mk(p, k).edd == ((p.fatf == FATF_GREY) || (p.pep && (p.fatf != FATF_BLACK))))) &&
    ((Mk(p, k).leiMissing == p.leiMissing)) &&
    ((Mk(p, k).damlMissing == p.damlMissing)) &&
    ((Mk(p, k).cantonUnknown == p.cantonUnknown)) &&
    (Mk(p, k).src == k) &&
    (Mk(p, k).decisionText == DecisionText(Mk(p, k).decision)) &&
    (Mk(p, k).flags == FlagsOf(p)) &&
    ((("TRAVEL_RULE_LEI_MISSING" in Mk(p, k).flags) == p.leiMissing))
{
  reveal Mk();
  PartyDecisionSpectrum(p.fatf, p.pep, p.adverse);
  PartyFlagSpectrum(p.fatf, p.pep, p.adverse, p.leiMissing, p.damlMissing, p.cantonUnknown);
  LeiFlag(p);
}

method TwinCompute(parties: seq<Party>) returns (o: Out)
  ensures o.partyCount == |parties|
  ensures |o.parties| == |parties|
  ensures o.verdictText == VerdictText(portfolioVerdict(parties))
  ensures (o.verdictText == "ONE_OR_MORE_REJECTED") == anyRejected(parties)
  ensures (o.verdictText == "CONDITIONAL") == ((!anyRejected(parties)) && anyConditional(parties))
  ensures (o.verdictText == "ALL_APPROVED") == ((!anyRejected(parties)) && (!anyConditional(parties)))
  ensures forall k :: 0 <= k < |parties| ==> o.parties[k].decisionText == DecisionText(partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse))
  ensures forall k :: 0 <= k < |parties| ==> ((o.parties[k].decisionText == "REJECTED") == (parties[k].fatf == FATF_BLACK))
  ensures forall k :: 0 <= k < |parties| ==> ((o.parties[k].decisionText == "APPROVED_WITH_CONDITIONS") == ((parties[k].fatf != FATF_BLACK) && ((parties[k].fatf == FATF_GREY) || parties[k].pep || parties[k].adverse)))
  ensures forall k :: 0 <= k < |parties| ==> ((o.parties[k].decisionText == "APPROVED") == ((parties[k].fatf != FATF_BLACK) && (parties[k].fatf != FATF_GREY) && (!parties[k].pep) && (!parties[k].adverse)))
  ensures forall k :: 0 <= k < |parties| ==> o.parties[k].flags == FlagsOf(parties[k])
  ensures forall k :: 0 <= k < |parties| ==> (("TRAVEL_RULE_LEI_MISSING" in o.parties[k].flags) == parties[k].leiMissing)
  ensures forall k :: 0 <= k < |parties| ==> o.parties[k].src == k
{
  var d := seq(|parties|, k requires 0 <= k < |parties| => Mk(parties[k], k));
  forall k | 0 <= k < |parties| {
    MkSpec(parties[k], k);
  }
  o := Out(VerdictText(portfolioVerdict(parties)), portfolioVerdict(parties), |parties|, d);
  PortfolioVerdictSpectrum(parties);
  if forall k :: 0 <= k < |parties| ==> o.parties[k].decision == DEC_APPROVED {
    forall k | 0 <= k < |parties| ensures partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse) == DEC_APPROVED {
      MkSpec(parties[k], k);
      assert o.parties[k] == Mk(parties[k], k);
    }
    AnyDecisionSpec(parties, DEC_REJECTED, 0);
    AnyDecisionSpec(parties, DEC_CONDITIONAL, 0);
  }
}

method TwinComputeFull(raw: RawParties) returns (o: Out, out_of_domain: bool)
{
  var items := if raw.PList? then raw.items else [];
  out_of_domain := raw.PBad? || RNull in items;
  o := TwinCompute(seq(|items|, k requires 0 <= k < |items| => Classify(items[k])));
}

method AssertSpec(parties: seq<Party>)
{
  var o := TwinCompute(parties);
  assert o.partyCount == |parties|;
  assert |o.parties| == |parties|;
  assert o.verdictText == VerdictText(portfolioVerdict(parties));
  assert (o.verdictText == "ONE_OR_MORE_REJECTED") == anyRejected(parties);
  assert (o.verdictText == "CONDITIONAL") == ((!anyRejected(parties)) && anyConditional(parties));
  assert (o.verdictText == "ALL_APPROVED") == ((!anyRejected(parties)) && (!anyConditional(parties)));
  assert forall k :: 0 <= k < |parties| ==> o.parties[k].decisionText == DecisionText(partyDecision(parties[k].fatf, parties[k].pep, parties[k].adverse));
  assert forall k :: 0 <= k < |parties| ==> ((o.parties[k].decisionText == "REJECTED") == (parties[k].fatf == FATF_BLACK));
  assert forall k :: 0 <= k < |parties| ==> ((o.parties[k].decisionText == "APPROVED_WITH_CONDITIONS") == ((parties[k].fatf != FATF_BLACK) && ((parties[k].fatf == FATF_GREY) || parties[k].pep || parties[k].adverse)));
  assert forall k :: 0 <= k < |parties| ==> ((o.parties[k].decisionText == "APPROVED") == ((parties[k].fatf != FATF_BLACK) && (parties[k].fatf != FATF_GREY) && (!parties[k].pep) && (!parties[k].adverse)));
  assert forall k :: 0 <= k < |parties| ==> o.parties[k].flags == FlagsOf(parties[k]);
  assert forall k :: 0 <= k < |parties| ==> (("TRAVEL_RULE_LEI_MISSING" in o.parties[k].flags) == parties[k].leiMissing);
  assert forall k :: 0 <= k < |parties| ==> o.parties[k].src == k;
}
