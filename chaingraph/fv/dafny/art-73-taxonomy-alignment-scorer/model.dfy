// art-73-taxonomy-alignment-scorer: exact model of compute() for the EU Taxonomy alignment check.
// Input values are tagged; echoed values are returned as a reference to the value supplied.

datatype JV = Absent | Null | Str(s: seq<char>) | Other
datatype Entry = Entry(objective: JV, status: JV)
// refsLen is the length of the supplied criterion_refs value (0 when it has none)
datatype Inp = Inp(sc: JV, sg: JV, objective: JV, nace: JV, naceText: seq<char>, refsAbsent: bool, refsLen: nat, dnsh: seq<Entry>)
datatype Echo = Dflt(text: seq<char>) | Given
datatype Status = Missing | From(entry: nat)
datatype Row = Row(objective: seq<char>, status: Status)
datatype Refs = RefsGiven | RefsText(text: seq<char>)
datatype Result = Result(
  verdict: seq<char>,
  aligned: bool,
  statuses: seq<Row>,
  gaps: seq<Row>,
  scEcho: Echo,
  sgEcho: Echo,
  primEcho: Echo,
  naceOut: Echo,
  refsOut: Refs,
  regulation: seq<char>,
  delegated_acts: seq<char>,
  note: seq<char>
)

const ALIGNED_PREFIX := ['A', 'L', 'I', 'G', 'N', 'E', 'D']
const V_ALIGNED    := ALIGNED_PREFIX + " — Substantial contribution met, DNSH passed for all other objectives, minimum safeguards in place."
const V_SG_PARTIAL := ['E'] + "LIGIBLE_NOT_ALIGNED — Minimum safeguards partially in place. Complete OECD Guidelines + UN Guiding Principles implementation."
const V_SG_NONE    := ['E'] + "LIGIBLE_NOT_ALIGNED — Minimum safeguards not in place (OECD Guidelines, UN Guiding Principles, ILO core conventions, Pillar II rights charter). Required for alignment."
const V_SC_PARTIAL := ['E'] + "LIGIBLE_NOT_ALIGNED — Substantial contribution partially met. Activity may be Taxonomy-eligible but not aligned. Strengthen SC evidence."
const V_SC_NOT_MET := ['N'] + "OT_ELIGIBLE — Substantial contribution not met. Activity does not qualify for Taxonomy alignment."
const DNSH_PREFIX  := ['E'] + "LIGIBLE_NOT_ALIGNED — DNSH failure on "
const DNSH_SUFFIX  := ". All DNSH criteria must pass."
const DEFAULT_REF_PREFIX := "Verify against applicable Climate/Environmental Delegated Act TSC for NACE code: "
const SEP := ", "
const REGULATION := "EU Taxonomy Reg. (EU) 2020/852"
const DELEGATED_ACTS := "Climate Delegated Act + Environmental Delegated Act (consolidated, Omnibus I revisions in force 28 Jan 2026). Verify current edition at eur-lex.europa.eu."
const NOTE := "DECISION-SUPPORT DRAFT — not an official Taxonomy disclosure. Technical Screening Criteria (SC + DNSH) are activity-specific and defined in the applicable Delegated Act annex for the NACE code. Minimum safeguards: Art 18 Taxonomy Reg. — OECD Guidelines, UN Guiding Principles, ILO core conventions, EU Charter fundamental rights. Verify all criteria against current Delegated Act edition."
const ALL := ["climate_mitigation", "climate_adaptation", "water", "circular_economy", "pollution_prevention", "biodiversity"]

function StartsAligned(v: seq<char>): bool
{
  |v| >= 7 && v[..7] == ALIGNED_PREFIX
}

// the primary objective: the default applies only when the field is absent
predicate IsPrimary(objective: JV, name: seq<char>)
{
  if objective.Absent? then name == "climate_mitigation" else objective == Str(name)
}

function Others(objective: JV, names: seq<seq<char>>): seq<seq<char>>
  decreases |names|
{
  if |names| == 0 then []
  else if IsPrimary(objective, names[0]) then Others(objective, names[1..])
  else [names[0]] + Others(objective, names[1..])
}

// first entry naming the objective; a missing entry or a null or absent status reads as not met
function FirstMatch(dnsh: seq<Entry>, name: seq<char>, i: nat): Status
  decreases |dnsh| - i
{
  if i >= |dnsh| then Missing
  else if dnsh[i].objective == Str(name) then
    (if dnsh[i].status.Absent? || dnsh[i].status.Null? then Missing else From(i))
  else FirstMatch(dnsh, name, i + 1)
}

predicate Met(dnsh: seq<Entry>, st: Status)
{
  st.From? && st.entry < |dnsh| && dnsh[st.entry].status == Str("met")
}

function Rows(dnsh: seq<Entry>, names: seq<seq<char>>): seq<Row>
{
  seq(|names|, i requires 0 <= i < |names| => Row(names[i], FirstMatch(dnsh, names[i], 0)))
}

function Gaps(dnsh: seq<Entry>, rows: seq<Row>): seq<Row>
  decreases |rows|
{
  if |rows| == 0 then []
  else if Met(dnsh, rows[0].status) then Gaps(dnsh, rows[1..])
  else [rows[0]] + Gaps(dnsh, rows[1..])
}

function GapNames(gaps: seq<Row>): seq<seq<char>>
{
  seq(|gaps|, i requires 0 <= i < |gaps| => gaps[i].objective)
}

function JoinSep(names: seq<seq<char>>, sep: seq<char>): seq<char>
  decreases |names|
{
  if |names| == 0 then []
  else if |names| == 1 then names[0]
  else names[0] + sep + JoinSep(names[1..], sep)
}

function DnshVerdict(gaps: seq<Row>): seq<char>
{
  DNSH_PREFIX + JoinSep(GapNames(gaps), SEP) + DNSH_SUFFIX
}

predicate ScMet(i: Inp) { i.sc == Str("met") }
predicate ScPartial(i: Inp) { i.sc == Str("partial") }

lemma GapsMirror(dnsh: seq<Entry>, rows: seq<Row>)
  ensures forall k :: 0 <= k < |Gaps(dnsh, rows)| ==> Gaps(dnsh, rows)[k] in rows && !Met(dnsh, Gaps(dnsh, rows)[k].status)
  ensures forall j :: 0 <= j < |rows| && !Met(dnsh, rows[j].status) ==> rows[j] in Gaps(dnsh, rows)
  decreases |rows|
{
  if |rows| > 0 {
    GapsMirror(dnsh, rows[1..]);
    var g := Gaps(dnsh, rows);
    var rest := Gaps(dnsh, rows[1..]);
    assert g == (if Met(dnsh, rows[0].status) then rest else [rows[0]] + rest);
    forall j | 0 <= j < |rows| && !Met(dnsh, rows[j].status)
      ensures rows[j] in g
    {
      if j > 0 {
        assert rows[j] == rows[1..][j - 1];
        assert rows[j] in rest;
      }
    }
  }
}

lemma OthersKnown(objective: JV, names: seq<seq<char>>)
  ensures forall k :: 0 <= k < |Others(objective, names)| ==> Others(objective, names)[k] in names && !IsPrimary(objective, Others(objective, names)[k])
  decreases |names|
{
  if |names| > 0 {
    OthersKnown(objective, names[1..]);
  }
}

lemma AlignedOnlyLastBranch(i: Inp, gaps: seq<Row>, v: seq<char>)
  requires v == Verdict(i, gaps)
  ensures StartsAligned(v) <==> (ScMet(i) && |gaps| == 0 && i.sg == Str("in-place"))
{
  if !ScMet(i) {
    if ScPartial(i) { assert v[0] == 'E'; } else { assert v[0] == 'N'; }
  } else if |gaps| > 0 {
    assert v[0] == 'E';
  } else if i.sg != Str("in-place") {
    assert v[0] == 'E';
  } else {
    assert v[..7] == ALIGNED_PREFIX;
  }
}

lemma SixOthers(objective: JV)
  ensures (forall n :: n in ALL ==> !IsPrimary(objective, n)) || |Others(objective, ALL)| == 5
{
  if n :| n in ALL && IsPrimary(objective, n) {
    var t := ALL;
    var k :| 0 <= k < |ALL| && ALL[k] == n;
    assert forall j :: 0 <= j < 6 && j != k ==> !IsPrimary(objective, ALL[j]);
    assert t[1..] == ["climate_adaptation", "water", "circular_economy", "pollution_prevention", "biodiversity"];
    assert t[2..] == ["water", "circular_economy", "pollution_prevention", "biodiversity"];
    assert t[3..] == ["circular_economy", "pollution_prevention", "biodiversity"];
    assert t[4..] == ["pollution_prevention", "biodiversity"];
    assert t[5..] == ["biodiversity"];
    assert t[1..][1..] == t[2..] && t[2..][1..] == t[3..] && t[3..][1..] == t[4..] && t[4..][1..] == t[5..] && t[5..][1..] == [];
  }
}

function Verdict(i: Inp, gaps: seq<Row>): seq<char>
{
  if !ScMet(i) then (if ScPartial(i) then V_SC_PARTIAL else V_SC_NOT_MET)
  else if |gaps| > 0 then DnshVerdict(gaps)
  else if i.sg != Str("in-place") then (if i.sg == Str("partial") then V_SG_PARTIAL else V_SG_NONE)
  else V_ALIGNED
}

function EchoOf(v: JV, d: seq<char>): Echo
{
  if v.Absent? then Dflt(d) else Given
}

function Listed(objective: JV, name: seq<char>): seq<seq<char>>
{
  if IsPrimary(objective, name) then [] else [name]
}

lemma OthersList(objective: JV, names: seq<seq<char>>)
  requires |names| == 6
  ensures Others(objective, names) == Listed(objective, names[0]) + Listed(objective, names[1]) + Listed(objective, names[2]) + Listed(objective, names[3]) + Listed(objective, names[4]) + Listed(objective, names[5])
{
  assert names[5..][0] == names[5] && names[5..][1..] == [];
  assert Others(objective, names[5..]) == Listed(objective, names[5]);
  assert names[4..][0] == names[4] && names[4..][1..] == names[5..];
  assert Others(objective, names[4..]) == Listed(objective, names[4]) + Others(objective, names[5..]);
  assert names[3..][0] == names[3] && names[3..][1..] == names[4..];
  assert Others(objective, names[3..]) == Listed(objective, names[3]) + Others(objective, names[4..]);
  assert names[2..][0] == names[2] && names[2..][1..] == names[3..];
  assert Others(objective, names[2..]) == Listed(objective, names[2]) + Others(objective, names[3..]);
  assert names[1..][0] == names[1] && names[1..][1..] == names[2..];
  assert Others(objective, names[1..]) == Listed(objective, names[1]) + Others(objective, names[2..]);
  assert Others(objective, names) == Listed(objective, names[0]) + Others(objective, names[1..]);
}

lemma GapsAppend(dnsh: seq<Entry>, a: seq<Row>, b: seq<Row>)
  ensures Gaps(dnsh, a + b) == Gaps(dnsh, a) + Gaps(dnsh, b)
  decreases |a|
{
  if |a| == 0 {
    assert a + b == b;
  } else {
    assert (a + b)[1..] == a[1..] + b;
    GapsAppend(dnsh, a[1..], b);
  }
}

function RowsFor(objective: JV, dnsh: seq<Entry>, name: seq<char>): seq<Row>
{
  Rows(dnsh, Listed(objective, name))
}

lemma RowsAppend(dnsh: seq<Entry>, a: seq<seq<char>>, b: seq<seq<char>>)
  ensures Rows(dnsh, a + b) == Rows(dnsh, a) + Rows(dnsh, b)
{
}

lemma GapsOne(objective: JV, dnsh: seq<Entry>, name: seq<char>)
  ensures Gaps(dnsh, RowsFor(objective, dnsh, name)) == if IsPrimary(objective, name) || Met(dnsh, FirstMatch(dnsh, name, 0)) then [] else [Row(name, FirstMatch(dnsh, name, 0))]
{
  var a := RowsFor(objective, dnsh, name);
  if !IsPrimary(objective, name) {
    assert a == [Row(name, FirstMatch(dnsh, name, 0))];
    assert a[1..] == [];
    assert Gaps(dnsh, a[1..]) == [];
  } else {
    assert a == [];
  }
}

lemma GapsList(objective: JV, dnsh: seq<Entry>, names: seq<seq<char>>)
  requires |names| == 6
  ensures Gaps(dnsh, Rows(dnsh, Others(objective, names))) == Gaps(dnsh, RowsFor(objective, dnsh, names[0])) + Gaps(dnsh, RowsFor(objective, dnsh, names[1])) + Gaps(dnsh, RowsFor(objective, dnsh, names[2])) + Gaps(dnsh, RowsFor(objective, dnsh, names[3])) + Gaps(dnsh, RowsFor(objective, dnsh, names[4])) + Gaps(dnsh, RowsFor(objective, dnsh, names[5]))
{
  OthersList(objective, names);
  var l0, l1, l2 := Listed(objective, names[0]), Listed(objective, names[1]), Listed(objective, names[2]);
  var l3, l4, l5 := Listed(objective, names[3]), Listed(objective, names[4]), Listed(objective, names[5]);
  RowsAppend(dnsh, l0, l1);
  RowsAppend(dnsh, l0 + l1, l2);
  RowsAppend(dnsh, l0 + l1 + l2, l3);
  RowsAppend(dnsh, l0 + l1 + l2 + l3, l4);
  RowsAppend(dnsh, l0 + l1 + l2 + l3 + l4, l5);
  var a0, a1, a2 := Rows(dnsh, l0), Rows(dnsh, l1), Rows(dnsh, l2);
  var a3, a4, a5 := Rows(dnsh, l3), Rows(dnsh, l4), Rows(dnsh, l5);
  GapsAppend(dnsh, a0, a1);
  GapsAppend(dnsh, a0 + a1, a2);
  GapsAppend(dnsh, a0 + a1 + a2, a3);
  GapsAppend(dnsh, a0 + a1 + a2 + a3, a4);
  GapsAppend(dnsh, a0 + a1 + a2 + a3 + a4, a5);
}

method TwinCompute(i: Inp) returns (r: Result)
  ensures r.aligned == StartsAligned(r.verdict)
  ensures !ScMet(i) && !ScPartial(i) ==> r.verdict == V_SC_NOT_MET
  ensures ScPartial(i) ==> r.verdict == V_SC_PARTIAL
  ensures (forall n :: n in ALL ==> !IsPrimary(i.objective, n)) || |r.statuses| == 5
  ensures forall k :: 0 <= k < |r.gaps| ==> r.gaps[k].objective in ALL && !IsPrimary(i.objective, r.gaps[k].objective)
  ensures ScMet(i) && |r.gaps| > 0 ==> r.verdict == DnshVerdict(r.gaps)
  ensures ScMet(i) && |r.gaps| == 0 && i.sg != Str("partial") && i.sg != Str("in-place") ==> r.verdict == V_SG_NONE
  ensures ScMet(i) && |r.gaps| == 0 && i.sg == Str("partial") ==> r.verdict == V_SG_PARTIAL
  ensures ScMet(i) && |r.gaps| == 0 && i.sg == Str("in-place") ==> r.verdict == V_ALIGNED
  ensures forall k :: 0 <= k < |r.statuses| ==> r.statuses[k].status == FirstMatch(i.dnsh, r.statuses[k].objective, 0)
  ensures forall k :: 0 <= k < |r.gaps| ==> !Met(i.dnsh, r.gaps[k].status)
  ensures forall k :: 0 <= k < |r.gaps| ==> r.gaps[k] in r.statuses
  ensures forall j :: 0 <= j < |r.statuses| && !Met(i.dnsh, r.statuses[j].status) ==> r.statuses[j] in r.gaps
  ensures r.scEcho == EchoOf(i.sc, "not-met")
  ensures r.primEcho == EchoOf(i.objective, "climate_mitigation")
  ensures r.sgEcho == EchoOf(i.sg, "none")
  ensures r.naceOut == EchoOf(i.nace, "")
  ensures !i.refsAbsent && i.refsLen > 0 ==> r.refsOut == RefsGiven
  ensures i.refsAbsent || i.refsLen == 0 ==> r.refsOut == RefsText(DEFAULT_REF_PREFIX + (if i.nace.Absent? then "" else i.naceText))
  ensures r.regulation == REGULATION && r.delegated_acts == DELEGATED_ACTS
  ensures r.note == NOTE
  ensures seq(|r.statuses|, k requires 0 <= k < |r.statuses| => r.statuses[k].objective) == (if IsPrimary(i.objective, "climate_mitigation") then [] else ["climate_mitigation"]) + (if IsPrimary(i.objective, "climate_adaptation") then [] else ["climate_adaptation"]) + (if IsPrimary(i.objective, "water") then [] else ["water"]) + (if IsPrimary(i.objective, "circular_economy") then [] else ["circular_economy"]) + (if IsPrimary(i.objective, "pollution_prevention") then [] else ["pollution_prevention"]) + (if IsPrimary(i.objective, "biodiversity") then [] else ["biodiversity"])
  ensures r.gaps == (if IsPrimary(i.objective, "climate_mitigation") || Met(i.dnsh, FirstMatch(i.dnsh, "climate_mitigation", 0)) then [] else [Row("climate_mitigation", FirstMatch(i.dnsh, "climate_mitigation", 0))]) + (if IsPrimary(i.objective, "climate_adaptation") || Met(i.dnsh, FirstMatch(i.dnsh, "climate_adaptation", 0)) then [] else [Row("climate_adaptation", FirstMatch(i.dnsh, "climate_adaptation", 0))]) + (if IsPrimary(i.objective, "water") || Met(i.dnsh, FirstMatch(i.dnsh, "water", 0)) then [] else [Row("water", FirstMatch(i.dnsh, "water", 0))]) + (if IsPrimary(i.objective, "circular_economy") || Met(i.dnsh, FirstMatch(i.dnsh, "circular_economy", 0)) then [] else [Row("circular_economy", FirstMatch(i.dnsh, "circular_economy", 0))]) + (if IsPrimary(i.objective, "pollution_prevention") || Met(i.dnsh, FirstMatch(i.dnsh, "pollution_prevention", 0)) then [] else [Row("pollution_prevention", FirstMatch(i.dnsh, "pollution_prevention", 0))]) + (if IsPrimary(i.objective, "biodiversity") || Met(i.dnsh, FirstMatch(i.dnsh, "biodiversity", 0)) then [] else [Row("biodiversity", FirstMatch(i.dnsh, "biodiversity", 0))])
{
  var statuses := Rows(i.dnsh, Others(i.objective, ALL));
  OthersList(i.objective, ALL);
  GapsList(i.objective, i.dnsh, ALL);
  GapsOne(i.objective, i.dnsh, ALL[0]);
  GapsOne(i.objective, i.dnsh, ALL[1]);
  GapsOne(i.objective, i.dnsh, ALL[2]);
  GapsOne(i.objective, i.dnsh, ALL[3]);
  GapsOne(i.objective, i.dnsh, ALL[4]);
  GapsOne(i.objective, i.dnsh, ALL[5]);
  var gaps := Gaps(i.dnsh, statuses);
  GapsMirror(i.dnsh, statuses);
  OthersKnown(i.objective, ALL);
  SixOthers(i.objective);
  forall k | 0 <= k < |gaps|
    ensures gaps[k].objective in ALL && !IsPrimary(i.objective, gaps[k].objective)
  {
    assert gaps[k] in statuses;
    var j :| 0 <= j < |statuses| && statuses[j] == gaps[k];
  }
  var verdict := Verdict(i, gaps);
  AlignedOnlyLastBranch(i, gaps, verdict);
  var refsOut := if !i.refsAbsent && i.refsLen > 0 then RefsGiven
                 else RefsText(DEFAULT_REF_PREFIX + (if i.nace.Absent? then "" else i.naceText));
  r := Result(verdict, StartsAligned(verdict), statuses, gaps, EchoOf(i.sc, "not-met"), EchoOf(i.sg, "none"),
              EchoOf(i.objective, "climate_mitigation"), EchoOf(i.nace, ""), refsOut, REGULATION, DELEGATED_ACTS, NOTE);
}

method TwinComputeFull(i: Inp) returns (o: Result)
{
  o := TwinCompute(i);
}

method AssertSpec(i: Inp)
{
  var r := TwinCompute(i);
  assert r.aligned == StartsAligned(r.verdict);
  assert !ScMet(i) && !ScPartial(i) ==> r.verdict == V_SC_NOT_MET;
  assert ScPartial(i) ==> r.verdict == V_SC_PARTIAL;
  assert (forall n :: n in ALL ==> !IsPrimary(i.objective, n)) || |r.statuses| == 5;
  assert forall k :: 0 <= k < |r.gaps| ==> r.gaps[k].objective in ALL && !IsPrimary(i.objective, r.gaps[k].objective);
  assert ScMet(i) && |r.gaps| > 0 ==> r.verdict == DnshVerdict(r.gaps);
  assert ScMet(i) && |r.gaps| == 0 && i.sg != Str("partial") && i.sg != Str("in-place") ==> r.verdict == V_SG_NONE;
  assert ScMet(i) && |r.gaps| == 0 && i.sg == Str("partial") ==> r.verdict == V_SG_PARTIAL;
  assert ScMet(i) && |r.gaps| == 0 && i.sg == Str("in-place") ==> r.verdict == V_ALIGNED;
  assert forall k :: 0 <= k < |r.statuses| ==> r.statuses[k].status == FirstMatch(i.dnsh, r.statuses[k].objective, 0);
  assert forall k :: 0 <= k < |r.gaps| ==> !Met(i.dnsh, r.gaps[k].status);
  assert forall k :: 0 <= k < |r.gaps| ==> r.gaps[k] in r.statuses;
  assert forall j :: 0 <= j < |r.statuses| && !Met(i.dnsh, r.statuses[j].status) ==> r.statuses[j] in r.gaps;
  assert r.scEcho == EchoOf(i.sc, "not-met");
  assert r.primEcho == EchoOf(i.objective, "climate_mitigation");
  assert r.sgEcho == EchoOf(i.sg, "none");
  assert r.naceOut == EchoOf(i.nace, "");
  assert !i.refsAbsent && i.refsLen > 0 ==> r.refsOut == RefsGiven;
  assert i.refsAbsent || i.refsLen == 0 ==> r.refsOut == RefsText(DEFAULT_REF_PREFIX + (if i.nace.Absent? then "" else i.naceText));
  assert r.regulation == REGULATION && r.delegated_acts == DELEGATED_ACTS;
  assert r.note == NOTE;
  assert seq(|r.statuses|, k requires 0 <= k < |r.statuses| => r.statuses[k].objective) == (if IsPrimary(i.objective, "climate_mitigation") then [] else ["climate_mitigation"]) + (if IsPrimary(i.objective, "climate_adaptation") then [] else ["climate_adaptation"]) + (if IsPrimary(i.objective, "water") then [] else ["water"]) + (if IsPrimary(i.objective, "circular_economy") then [] else ["circular_economy"]) + (if IsPrimary(i.objective, "pollution_prevention") then [] else ["pollution_prevention"]) + (if IsPrimary(i.objective, "biodiversity") then [] else ["biodiversity"]);
  assert r.gaps == (if IsPrimary(i.objective, "climate_mitigation") || Met(i.dnsh, FirstMatch(i.dnsh, "climate_mitigation", 0)) then [] else [Row("climate_mitigation", FirstMatch(i.dnsh, "climate_mitigation", 0))]) + (if IsPrimary(i.objective, "climate_adaptation") || Met(i.dnsh, FirstMatch(i.dnsh, "climate_adaptation", 0)) then [] else [Row("climate_adaptation", FirstMatch(i.dnsh, "climate_adaptation", 0))]) + (if IsPrimary(i.objective, "water") || Met(i.dnsh, FirstMatch(i.dnsh, "water", 0)) then [] else [Row("water", FirstMatch(i.dnsh, "water", 0))]) + (if IsPrimary(i.objective, "circular_economy") || Met(i.dnsh, FirstMatch(i.dnsh, "circular_economy", 0)) then [] else [Row("circular_economy", FirstMatch(i.dnsh, "circular_economy", 0))]) + (if IsPrimary(i.objective, "pollution_prevention") || Met(i.dnsh, FirstMatch(i.dnsh, "pollution_prevention", 0)) then [] else [Row("pollution_prevention", FirstMatch(i.dnsh, "pollution_prevention", 0))]) + (if IsPrimary(i.objective, "biodiversity") || Met(i.dnsh, FirstMatch(i.dnsh, "biodiversity", 0)) then [] else [Row("biodiversity", FirstMatch(i.dnsh, "biodiversity", 0))]);
}
