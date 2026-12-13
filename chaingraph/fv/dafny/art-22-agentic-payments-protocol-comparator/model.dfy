// Target: art-22-agentic-payments-protocol-comparator
// Dafny model. Model of compute(pp)'s selection and recommendation
// decisions over exact strings and bools. NO float types anywhere.
// The driver supplies the public static table text and resolves the
// recommendation payload; Dafny filters the requested ids, projects names
// and decides whether a scenario recommendation exists.

const DASH: char := 8212 as char
const NOTE: seq<char> := "Orientation snapshot only " + [DASH] + " verify every field against the cited primary source. Specs version monthly."

predicate knownId(s: seq<char>)
{
  s == "ap2" || s == "acp" || s == "x402" || s == "tap" || s == "mc" || s == "mpp"
}

function nameFor(s: seq<char>): seq<char>
{
  if s == "ap2" then "AP2"
  else if s == "acp" then "ACP"
  else if s == "x402" then "x402"
  else if s == "tap" then "Visa TAP"
  else if s == "mc" then "MC Agent Pay"
  else if s == "mpp" then "MPP"
  else ""
}

function filterValid(ids: seq<seq<char>>): seq<seq<char>>
  decreases |ids|
{
  if |ids| == 0 then [] else (if knownId(ids[0]) then [ids[0]] else []) + filterValid(ids[1..])
}

function namesFor(ids: seq<seq<char>>): seq<seq<char>>
  decreases |ids|
{
  if |ids| == 0 then [] else [nameFor(ids[0])] + namesFor(ids[1..])
}

lemma NamesForLength(ids: seq<seq<char>>)
  decreases |ids|
  ensures |namesFor(ids)| == |ids|
{
  if |ids| == 0 {
  } else {
    NamesForLength(ids[1..]);
  }
}

predicate knownScenario(s: seq<char>)
{
  s == "agent_micro" || s == "agent_subscription" || s == "chatgpt_checkout" ||
  s == "cross_merchant" || s == "merchant_verify" || s == "card_network"
}

datatype Out = Out(
  compared: seq<seq<char>>,
  names: seq<seq<char>>,
  scenario: seq<char>,
  has_rec: bool,
  note: seq<char>,
  pick: seq<seq<char>>,
  pick_names: seq<seq<char>>,
  also: seq<seq<char>>,
  also_names: seq<seq<char>>
)

lemma ComparatorHelpers()
  ensures knownId("ap2") && knownId("mpp") && !knownId("bogus")
  ensures nameFor("ap2") == "AP2"
  ensures nameFor("mpp") == "MPP"
  ensures nameFor("bogus") == ""
  ensures filterValid(["ap2", "bogus", "mpp"]) == ["ap2", "mpp"]
  ensures namesFor(["ap2", "mpp"]) == ["AP2", "MPP"]
  ensures knownScenario("cross_merchant") && !knownScenario("bogus")
{
}

method TwinCompute(
  requested_ids: seq<seq<char>>, scenario_in: seq<char>,
  rec_pick: seq<seq<char>>, rec_names: seq<seq<char>>,
  rec_also: seq<seq<char>>, rec_also_names: seq<seq<char>>
) returns (o: Out)
  requires !knownScenario(scenario_in) ==> rec_pick == []
  // SPEC S1
  ensures o.compared == filterValid(requested_ids)
  // SPEC S2
  ensures o.names == namesFor(o.compared)
  // SPEC S3
  ensures o.scenario == scenario_in
  // SPEC S4
  ensures o.has_rec == knownScenario(scenario_in)
  // SPEC S5
  ensures o.note == NOTE
  // SPEC S6
  ensures o.pick == rec_pick
  // SPEC S7
  ensures o.pick_names == rec_names
  // SPEC S8
  ensures o.also == rec_also
  // SPEC S9
  ensures o.also_names == rec_also_names
  // CANDIDATE S10
  ensures |o.compared| == |o.names|
  // CANDIDATE S11
  ensures !o.has_rec ==> o.pick == []
{
  var ids := filterValid(requested_ids);
  var nms := namesFor(ids);
  var rec := knownScenario(scenario_in);
  NamesForLength(ids);
  ComparatorHelpers();
  o := Out(ids, nms, scenario_in, rec, NOTE, rec_pick, rec_names, rec_also, rec_also_names);
}

method AssertSpec(
  requested_ids: seq<seq<char>>, scenario_in: seq<char>,
  rec_pick: seq<seq<char>>, rec_names: seq<seq<char>>,
  rec_also: seq<seq<char>>, rec_also_names: seq<seq<char>>
)
  requires !knownScenario(scenario_in) ==> rec_pick == []
{
  var o := TwinCompute(requested_ids, scenario_in, rec_pick, rec_names, rec_also, rec_also_names);
  assert o.compared == filterValid(requested_ids);
  assert o.names == namesFor(o.compared);
  assert o.scenario == scenario_in;
  assert o.has_rec == knownScenario(scenario_in);
  assert o.note == NOTE;
  assert o.pick == rec_pick;
  assert o.pick_names == rec_names;
  assert o.also == rec_also;
  assert o.also_names == rec_also_names;
  assert |o.compared| == |o.names|;
  assert !o.has_rec ==> o.pick == [];
}
