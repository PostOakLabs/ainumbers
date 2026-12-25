// Evidence-completeness scorer for agent insurability, modelled over exact reals.
// The raw input arrives as a tagged JSON value; all type tests, defaults, hash
// matching, counts, ratios, weights, score blending and the no-evidence override
// are in this model. Receipt hashes are compared as text and are not verified.

datatype Profile = Aiuc | Aisure | Armilla | Generic
datatype MaybeStr = MNull | MStr(s: seq<int>)
datatype MaybeReal = MNone | MSome(v: real)
datatype Claim = Claim(hash: MaybeStr, oversight: bool)
datatype Receipt = Receipt(hash: MaybeStr)
datatype Incident = Incident(closed: bool)
datatype Dims = Dims(determinism: real, replayability: real,
                     oversight_density: real, dispute_history: real)
datatype Flag = Scored | Insufficient
datatype Out = Out(underwriter_profile: Profile, rubric_version: seq<char>,
  dims: Dims, composite: real, incident_history_provided: bool,
  reputation_self_asserted: bool, insufficient_evidence: bool, flags: seq<Flag>)

const RUBRIC_VERSION: seq<char> := "rubric-2026-q1"

function receiptHashes(rs: seq<Receipt>, i: int): seq<seq<int>>
  requires 0 <= i <= |rs|
  decreases |rs| - i
{
  if i >= |rs| then []
  else match rs[i].hash
       case MNull => receiptHashes(rs, i + 1)
       case MStr(h) => [h] + receiptHashes(rs, i + 1)
}

function hasHash(hs: seq<seq<int>>, h: seq<int>, i: int): bool
  requires 0 <= i <= |hs|
  decreases |hs| - i
{
  if i >= |hs| then false else hs[i] == h || hasHash(hs, h, i + 1)
}

function matchedClaims(cs: seq<Claim>, hs: seq<seq<int>>, i: int): int
  requires 0 <= i <= |cs|
  decreases |cs| - i
{
  if i >= |cs| then 0
  else match cs[i].hash
       case MNull => matchedClaims(cs, hs, i + 1)
       case MStr(h) => (if hasHash(hs, h, 0) then 1 else 0) + matchedClaims(cs, hs, i + 1)
}

function validReceipts(rs: seq<Receipt>, i: int): int
  requires 0 <= i <= |rs|
  decreases |rs| - i
{
  if i >= |rs| then 0
  else match rs[i].hash
       case MNull => validReceipts(rs, i + 1)
       case MStr(h) => (if |h| > 0 then 1 else 0) + validReceipts(rs, i + 1)
}

function oversightClaims(cs: seq<Claim>, i: int): int
  requires 0 <= i <= |cs|
  decreases |cs| - i
{
  if i >= |cs| then 0 else (if cs[i].oversight then 1 else 0) + oversightClaims(cs, i + 1)
}

function closedIncidents(inc: seq<Incident>, i: int): int
  requires 0 <= i <= |inc|
  decreases |inc| - i
{
  if i >= |inc| then 0 else (if inc[i].closed then 1 else 0) + closedIncidents(inc, i + 1)
}

function clamp01(v: real): real
{
  if v < 0.0 then 0.0 else if v > 1.0 then 1.0 else v
}

function disputeOf(inc: seq<Incident>, score: MaybeReal, receiptDerived: bool): real
{
  var base := if |inc| == 0 then 0.5 else (closedIncidents(inc, 0) as real) / (|inc| as real);
  match score
  case MNone => base
  case MSome(v) => if receiptDerived then (base + clamp01(v)) / 2.0 else base
}

function dimsOf(cs: seq<Claim>, rs: seq<Receipt>, inc: seq<Incident>,
               score: MaybeReal, receiptDerived: bool): Dims
{
  var hs := receiptHashes(rs, 0);
  Dims(if |cs| == 0 then 0.0 else (matchedClaims(cs, hs, 0) as real) / (|cs| as real),
       if |rs| == 0 then 0.0 else (validReceipts(rs, 0) as real) / (|rs| as real),
       if |cs| == 0 then 0.0 else (oversightClaims(cs, 0) as real) / (|cs| as real),
       disputeOf(inc, score, receiptDerived))
}

function weights(p: Profile): Dims
{
  match p
  case Aiuc => Dims(0.3, 0.3, 0.25, 0.15)
  case Aisure => Dims(0.25, 0.25, 0.2, 0.3)
  case Armilla => Dims(0.2, 0.2, 0.3, 0.3)
  case Generic => Dims(0.25, 0.25, 0.25, 0.25)
}

function compositeOf(d: Dims, w: Dims): real
{
  d.determinism * w.determinism + d.replayability * w.replayability
  + d.oversight_density * w.oversight_density + d.dispute_history * w.dispute_history
}

function effectiveDims(cs: seq<Claim>, rs: seq<Receipt>, inc: seq<Incident>,
                       score: MaybeReal, derived: bool): Dims
{
  if |cs| == 0 && |rs| == 0 then Dims(0.0, 0.0, 0.0, 0.0)
  else dimsOf(cs, rs, inc, score, derived)
}

function flagsFor(insufficient: bool): seq<Flag>
{
  [Scored] + (if insufficient then [Insufficient] else [])
}

method TwinCompute(p: Profile, cs: seq<Claim>, rs: seq<Receipt>, inc: seq<Incident>,
                   score: MaybeReal, receiptDerived: bool, selfAsserted: bool) returns (o: Out)
  ensures o.underwriter_profile == p
  ensures o.rubric_version == "rubric-2026-q1"
  ensures o.dims.determinism == (if |cs| == 0 then 0.0 else (matchedClaims(cs, receiptHashes(rs, 0), 0) as real) / (|cs| as real))
  ensures o.dims.replayability == (if |rs| == 0 then 0.0 else (validReceipts(rs, 0) as real) / (|rs| as real))
  ensures o.dims.oversight_density == (if |cs| == 0 then 0.0 else (oversightClaims(cs, 0) as real) / (|cs| as real))
  ensures o.dims.dispute_history == (if |cs| == 0 && |rs| == 0 then 0.0 else if score.MSome? && receiptDerived then ((if |inc| == 0 then 0.5 else (closedIncidents(inc, 0) as real) / (|inc| as real)) + (if score.v < 0.0 then 0.0 else if score.v > 1.0 then 1.0 else score.v)) / 2.0 else if |inc| == 0 then 0.5 else (closedIncidents(inc, 0) as real) / (|inc| as real))
  ensures o.composite == o.dims.determinism * (if p.Aiuc? then 0.3 else if p.Armilla? then 0.2 else 0.25) + o.dims.replayability * (if p.Aiuc? then 0.3 else if p.Armilla? then 0.2 else 0.25) + o.dims.oversight_density * (if p.Aiuc? then 0.25 else if p.Aisure? then 0.2 else if p.Armilla? then 0.3 else 0.25) + o.dims.dispute_history * (if p.Aiuc? then 0.15 else if p.Generic? then 0.25 else 0.3)
  ensures o.incident_history_provided == (|inc| > 0)
  ensures o.reputation_self_asserted == selfAsserted
  ensures o.insufficient_evidence == (|cs| == 0 && |rs| == 0)
  ensures o.flags == (if o.insufficient_evidence then [Scored, Insufficient] else [Scored])
{
  if |cs| == 0 && |rs| == 0 {
    o := Out(p, RUBRIC_VERSION, Dims(0.0, 0.0, 0.0, 0.0), 0.0, |inc| > 0,
             selfAsserted, true, flagsFor(true));
  } else {
    var d := dimsOf(cs, rs, inc, score, receiptDerived);
    o := Out(p, RUBRIC_VERSION, d, compositeOf(d, weights(p)), |inc| > 0,
             selfAsserted, false, flagsFor(false));
  }
}

method TwinComputeFull(p: Profile, cs: seq<Claim>, rs: seq<Receipt>, inc: seq<Incident>,
                       score: MaybeReal, receiptDerived: bool, selfAsserted: bool) returns (o: Out)
{
  o := TwinCompute(p, cs, rs, inc, score, receiptDerived, selfAsserted);
}

method AssertSpec(p: Profile, cs: seq<Claim>, rs: seq<Receipt>, inc: seq<Incident>,
                  score: MaybeReal, receiptDerived: bool, selfAsserted: bool) returns (o: Out)
{
  o := TwinCompute(p, cs, rs, inc, score, receiptDerived, selfAsserted);
  assert o.underwriter_profile == p;
  assert o.rubric_version == "rubric-2026-q1";
  assert o.dims.determinism == (if |cs| == 0 then 0.0 else (matchedClaims(cs, receiptHashes(rs, 0), 0) as real) / (|cs| as real));
  assert o.dims.replayability == (if |rs| == 0 then 0.0 else (validReceipts(rs, 0) as real) / (|rs| as real));
  assert o.dims.oversight_density == (if |cs| == 0 then 0.0 else (oversightClaims(cs, 0) as real) / (|cs| as real));
  assert o.dims.dispute_history == (if |cs| == 0 && |rs| == 0 then 0.0 else if score.MSome? && receiptDerived then ((if |inc| == 0 then 0.5 else (closedIncidents(inc, 0) as real) / (|inc| as real)) + (if score.v < 0.0 then 0.0 else if score.v > 1.0 then 1.0 else score.v)) / 2.0 else if |inc| == 0 then 0.5 else (closedIncidents(inc, 0) as real) / (|inc| as real));
  assert o.composite == o.dims.determinism * (if p.Aiuc? then 0.3 else if p.Armilla? then 0.2 else 0.25) + o.dims.replayability * (if p.Aiuc? then 0.3 else if p.Armilla? then 0.2 else 0.25) + o.dims.oversight_density * (if p.Aiuc? then 0.25 else if p.Aisure? then 0.2 else if p.Armilla? then 0.3 else 0.25) + o.dims.dispute_history * (if p.Aiuc? then 0.15 else if p.Generic? then 0.25 else 0.3);
  assert o.incident_history_provided == (|inc| > 0);
  assert o.reputation_self_asserted == selfAsserted;
  assert o.insufficient_evidence == (|cs| == 0 && |rs| == 0);
  assert o.flags == (if o.insufficient_evidence then [Scored, Insufficient] else [Scored]);
}

lemma WitnessAiucScored()
  ensures effectiveDims(
             [Claim(MStr([1]), true), Claim(MStr([2]), false)],
             [Receipt(MStr([1])), Receipt(MStr([2]))],
             [], MNone, false) == Dims(1.0, 1.0, 0.5, 0.5)
  ensures compositeOf(Dims(1.0, 1.0, 0.5, 0.5), weights(Aiuc)) == 0.8
  ensures flagsFor(false) == [Scored]
  ensures flagsFor(true) == [Scored, Insufficient]
{
}

lemma WitnessReceiptDerivedAndEmpty()
  ensures disputeOf([], MSome(5.0), true) == 0.75
  ensures disputeOf([], MSome(0.5), true) == 0.5
  ensures disputeOf([], MSome(0.9), false) == 0.5
  ensures disputeOf([Incident(true), Incident(false)], MNone, false) == 0.5
  ensures effectiveDims([], [], [Incident(true)], MSome(5.0), true) == Dims(0.0, 0.0, 0.0, 0.0)
  ensures flagsFor(true) == [Scored, Insufficient]
{
}

lemma WitnessCounts()
  ensures receiptHashes([Receipt(MStr([1])), Receipt(MNull), Receipt(MStr([]))], 0) == [[1], []]
  ensures hasHash([[1], [2]], [2], 0)
  ensures !hasHash([[1], [2]], [3], 0)
  ensures matchedClaims([Claim(MStr([1]), true), Claim(MNull, false), Claim(MStr([9]), false)],
                        receiptHashes([Receipt(MStr([1]))], 0), 0) == 1
  ensures validReceipts([Receipt(MStr([1])), Receipt(MStr([])), Receipt(MNull)], 0) == 1
  ensures oversightClaims([Claim(MNull, true), Claim(MStr([2]), false), Claim(MNull, true)], 0) == 2
  ensures closedIncidents([Incident(true), Incident(false), Incident(true)], 0) == 2
{
}

// ---- raw tagged input ----

datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real) | JInf(neg: bool) | JNaN
           | JStr(s: seq<int>) | JArr(items: seq<J>) | JObj(keys: seq<string>, vals: seq<J>)

function Codes(s: string): seq<int>
{
  seq(|s|, i requires 0 <= i < |s| => s[i] as int)
}

function Find(keys: seq<string>, vals: seq<J>, key: string, i: nat): J
  requires i <= |keys|
  decreases |keys| - i
{
  if i >= |keys| || i >= |vals| then JUndef
  else if keys[i] == key then vals[i]
  else Find(keys, vals, key, i + 1)
}

function Get(v: J, key: string): J
{
  if v.JObj? then Find(v.keys, v.vals, key, 0) else JUndef
}

function Items(v: J): seq<J>
{
  if v.JArr? then v.items else []
}

function ProfileOf(v: J): Profile
{
  if v == JStr(Codes("aiuc")) then Aiuc
  else if v == JStr(Codes("aisure")) then Aisure
  else if v == JStr(Codes("armilla")) then Armilla
  else Generic
}

function HashOf(v: J): MaybeStr
{
  if v.JStr? then MStr(v.s) else MNull
}

function ClaimsOf(pp: J): seq<Claim>
{
  var l := Items(Get(pp, "execution_claims"));
  seq(|l|, i requires 0 <= i < |l| => Claim(HashOf(Get(l[i], "execution_hash")), Get(l[i], "human_oversight") == JBool(true)))
}

function ReceiptsOf(pp: J): seq<Receipt>
{
  var l := Items(Get(pp, "receipts"));
  seq(|l|, i requires 0 <= i < |l| => Receipt(if l[i] == JStr([]) then MStr([]) else HashOf(Get(l[i], "receipt_hash"))))
}

function IncidentsOf(pp: J): seq<Incident>
{
  var l := Items(Get(pp, "incident_history"));
  seq(|l|, i requires 0 <= i < |l| => Incident(Get(Get(l[i], "closure"), "closed_at").JStr?))
}

function ScoreOf(pp: J): MaybeReal
{
  var s := Get(Get(pp, "reputation"), "score");
  if s.JNum? then MSome(s.r)
  else if s.JInf? then MSome(if s.neg then 0.0 else 1.0)
  else MNone
}

predicate HasScore(pp: J)
{
  var s := Get(Get(pp, "reputation"), "score");
  s.JNum? || s.JInf? || s.JNaN?
}

predicate Outside(pp: J)
{
  Get(Get(pp, "reputation"), "score").JNaN?
}

method TwinComputeRaw(pp: J) returns (o: Out)
{
  var derived := HasScore(pp) && Get(Get(pp, "reputation"), "provenance") == JStr(Codes("receipt-derived"));
  o := TwinComputeFull(ProfileOf(Get(pp, "underwriter_profile")), ClaimsOf(pp), ReceiptsOf(pp), IncidentsOf(pp),
                       ScoreOf(pp), derived, HasScore(pp) && !derived);
}
