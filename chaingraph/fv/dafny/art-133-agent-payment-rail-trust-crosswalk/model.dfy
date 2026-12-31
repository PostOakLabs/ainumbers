// Model of compute(pp) for the agent payment rail trust crosswalk: three rails,
// each with an acceptance flag and ordered gaps, plus any_accepted. The model
// receives each policy input tagged as string or boolean (or neither) and makes
// every match and decision itself. There are no numeric inputs.

datatype RawIn = RawIn(
  algIsStr: bool,
  alg: seq<char>,
  dirIsBool: bool,
  dirVal: bool,
  cardIsBool: bool,
  cardVal: bool,
  sigIsBool: bool,
  sigVal: bool
)

datatype Rail = Rail(accepted: bool, gaps: seq<seq<char>>)

datatype Out = Out(
  web_bot_auth: Rail,
  visa_tap: Rail,
  mastercard_agent_pay: Rail,
  any_accepted: bool
)

const ED25519: seq<char> := "ed25519"
const G_ED: seq<char> := "ed25519"
const G_DIR: seq<char> := "directory_published"
const G_SIG: seq<char> := "signature_verified"
const G_CARD: seq<char> := "agent_card_present"

// ---- raw-slot conversions (decided inside the model, not in the driver) ----

function DecEd(r: RawIn): bool
{
  r.algIsStr && r.alg == ED25519
}

function DecDir(r: RawIn): bool
{
  r.dirIsBool && r.dirVal
}

function DecCard(r: RawIn): bool
{
  r.cardIsBool && r.cardVal
}

function DecSig(r: RawIn): bool
{
  r.sigIsBool && r.sigVal
}

// ---- ordered gap assembly and rail acceptance ----

function WebGaps(ed: bool, dir: bool, sig: bool): seq<seq<char>>
{
  (if !ed then [G_ED] else []) +
  (if !dir then [G_DIR] else []) +
  (if !sig then [G_SIG] else [])
}

function McGaps(sig: bool, card: bool): seq<seq<char>>
{
  (if !sig then [G_SIG] else []) +
  (if !card then [G_CARD] else [])
}

function RailOf(gaps: seq<seq<char>>): Rail
{
  Rail(|gaps| == 0, gaps)
}

function AnyOf(w: Rail, v: Rail, m: Rail): bool
{
  w.accepted || v.accepted || m.accepted
}

function Contains(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == x || Contains(xs[1..], x)
}

// ---- lemmas ----

lemma ContainsConcat(xs: seq<seq<char>>, ys: seq<seq<char>>, x: seq<char>)
  ensures Contains(xs + ys, x) == (Contains(xs, x) || Contains(ys, x))
  decreases |xs|
{
  if |xs| == 0 {
    assert xs == [];
    assert xs + ys == ys;
  } else {
    assert (xs + ys)[0] == xs[0];
    assert (xs + ys)[1..] == xs[1..] + ys;
    assert Contains(xs + ys, x) == (xs[0] == x || Contains(xs[1..] + ys, x));
    assert Contains(xs, x) == (xs[0] == x || Contains(xs[1..], x));
    ContainsConcat(xs[1..], ys, x);
  }
}

lemma RailOfAccepts(gaps: seq<seq<char>>)
  ensures RailOf(gaps).accepted <==> |gaps| == 0
  ensures RailOf(gaps).gaps == gaps
{
}

lemma WebGapsEmpty(ed: bool, dir: bool, sig: bool)
  ensures (|WebGaps(ed, dir, sig)| == 0) <==> (ed && dir && sig)
{
  if !ed {
    assert WebGaps(ed, dir, sig) == [G_ED] +
      (if !dir then [G_DIR] else []) + (if !sig then [G_SIG] else []);
  } else if !dir {
    assert WebGaps(ed, dir, sig) == [G_DIR] + (if !sig then [G_SIG] else []);
  } else if !sig {
    assert WebGaps(ed, dir, sig) == [G_SIG];
  } else {
    assert WebGaps(ed, dir, sig) == [];
  }
}

lemma McGapsEmpty(sig: bool, card: bool)
  ensures (|McGaps(sig, card)| == 0) <==> (sig && card)
{
  if !sig {
    assert McGaps(sig, card) == [G_SIG] + (if !card then [G_CARD] else []);
  } else if !card {
    assert McGaps(sig, card) == [G_CARD];
  } else {
    assert McGaps(sig, card) == [];
  }
}

lemma WebGapsHasEd(ed: bool, dir: bool, sig: bool)
  ensures Contains(WebGaps(ed, dir, sig), G_ED) <==> !ed
{
  assert G_DIR != G_ED && G_SIG != G_ED;
  ContainsConcat(if !ed then [G_ED] else [],
                (if !dir then [G_DIR] else []) + (if !sig then [G_SIG] else []), G_ED);
  ContainsConcat(if !dir then [G_DIR] else [], if !sig then [G_SIG] else [], G_ED);
}

lemma WebGapsHasDir(ed: bool, dir: bool, sig: bool)
  ensures Contains(WebGaps(ed, dir, sig), G_DIR) <==> !dir
{
  assert G_ED != G_DIR && G_SIG != G_DIR;
  ContainsConcat(if !ed then [G_ED] else [],
                (if !dir then [G_DIR] else []) + (if !sig then [G_SIG] else []), G_DIR);
  ContainsConcat(if !dir then [G_DIR] else [], if !sig then [G_SIG] else [], G_DIR);
}

lemma WebGapsHasSig(ed: bool, dir: bool, sig: bool)
  ensures Contains(WebGaps(ed, dir, sig), G_SIG) <==> !sig
{
  assert G_ED != G_SIG && G_DIR != G_SIG;
  ContainsConcat(if !ed then [G_ED] else [],
                (if !dir then [G_DIR] else []) + (if !sig then [G_SIG] else []), G_SIG);
  ContainsConcat(if !dir then [G_DIR] else [], if !sig then [G_SIG] else [], G_SIG);
}

lemma McGapsHasSig(sig: bool, card: bool)
  ensures Contains(McGaps(sig, card), G_SIG) <==> !sig
{
  assert G_CARD != G_SIG;
  ContainsConcat(if !sig then [G_SIG] else [], if !card then [G_CARD] else [], G_SIG);
}

lemma McGapsHasCard(sig: bool, card: bool)
  ensures Contains(McGaps(sig, card), G_CARD) <==> !card
{
  assert G_SIG != G_CARD;
  ContainsConcat(if !sig then [G_SIG] else [], if !card then [G_CARD] else [], G_CARD);
}

lemma AnyOfEq(ed: bool, dir: bool, sig: bool, card: bool)
  ensures AnyOf(RailOf(WebGaps(ed, dir, sig)),
                RailOf(WebGaps(ed, dir, sig)),
                RailOf(McGaps(sig, card))) == (((ed && dir && sig) || (sig && card)))
{
  WebGapsEmpty(ed, dir, sig);
  McGapsEmpty(sig, card);
}

// ---- raw-slot decoding ----

lemma RawSlots(r: RawIn)
  ensures !r.algIsStr ==> !DecEd(r)
  ensures r.algIsStr ==> (DecEd(r) <==> r.alg == ED25519)
  ensures !r.dirIsBool ==> !DecDir(r)
  ensures r.dirIsBool ==> (DecDir(r) <==> r.dirVal)
  ensures !r.cardIsBool ==> !DecCard(r)
  ensures r.cardIsBool ==> (DecCard(r) <==> r.cardVal)
  ensures !r.sigIsBool ==> !DecSig(r)
  ensures r.sigIsBool ==> (DecSig(r) <==> r.sigVal)
{
}

// ---- the published contract ----

method TwinCompute(r: RawIn) returns (o: Out)
  ensures o.web_bot_auth == RailOf(WebGaps(DecEd(r), DecDir(r), DecSig(r)))
  ensures o.visa_tap == o.web_bot_auth
  ensures o.mastercard_agent_pay == RailOf(McGaps(DecSig(r), DecCard(r)))
  ensures o.any_accepted == AnyOf(o.web_bot_auth, o.visa_tap, o.mastercard_agent_pay)
  ensures o.any_accepted <==> ((DecEd(r) && DecDir(r) && DecSig(r)) || (DecSig(r) && DecCard(r)))
  ensures o.web_bot_auth.accepted <==> (DecEd(r) && DecDir(r) && DecSig(r))
  ensures o.visa_tap.accepted <==> (DecEd(r) && DecDir(r) && DecSig(r))
  ensures o.mastercard_agent_pay.accepted <==> (DecSig(r) && DecCard(r))
  ensures Contains(o.web_bot_auth.gaps, G_ED) <==> !DecEd(r)
  ensures Contains(o.web_bot_auth.gaps, G_DIR) <==> !DecDir(r)
  ensures Contains(o.web_bot_auth.gaps, G_SIG) <==> !DecSig(r)
  ensures Contains(o.mastercard_agent_pay.gaps, G_SIG) <==> !DecSig(r)
  ensures Contains(o.mastercard_agent_pay.gaps, G_CARD) <==> !DecCard(r)
  ensures o.web_bot_auth.accepted ==> o.any_accepted
  ensures o.mastercard_agent_pay.accepted ==> o.any_accepted
{
  var ed := DecEd(r);
  var dir := DecDir(r);
  var card := DecCard(r);
  var sig := DecSig(r);
  var wg := WebGaps(ed, dir, sig);
  var mg := McGaps(sig, card);
  var w := RailOf(wg);
  var m := RailOf(mg);
  o := Out(w, w, m, AnyOf(w, w, m));
  WebGapsEmpty(ed, dir, sig);
  McGapsEmpty(sig, card);
  WebGapsHasEd(ed, dir, sig);
  WebGapsHasDir(ed, dir, sig);
  WebGapsHasSig(ed, dir, sig);
  McGapsHasSig(sig, card);
  McGapsHasCard(sig, card);
  AnyOfEq(ed, dir, sig, card);
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.web_bot_auth == RailOf(WebGaps(DecEd(r), DecDir(r), DecSig(r)));
  assert o.visa_tap == o.web_bot_auth;
  assert o.mastercard_agent_pay == RailOf(McGaps(DecSig(r), DecCard(r)));
  assert o.any_accepted == AnyOf(o.web_bot_auth, o.visa_tap, o.mastercard_agent_pay);
  assert o.any_accepted <==> ((DecEd(r) && DecDir(r) && DecSig(r)) || (DecSig(r) && DecCard(r)));
  assert o.web_bot_auth.accepted <==> (DecEd(r) && DecDir(r) && DecSig(r));
  assert o.visa_tap.accepted <==> (DecEd(r) && DecDir(r) && DecSig(r));
  assert o.mastercard_agent_pay.accepted <==> (DecSig(r) && DecCard(r));
  assert Contains(o.web_bot_auth.gaps, G_ED) <==> !DecEd(r);
  assert Contains(o.web_bot_auth.gaps, G_DIR) <==> !DecDir(r);
  assert Contains(o.web_bot_auth.gaps, G_SIG) <==> !DecSig(r);
  assert Contains(o.mastercard_agent_pay.gaps, G_SIG) <==> !DecSig(r);
  assert Contains(o.mastercard_agent_pay.gaps, G_CARD) <==> !DecCard(r);
  assert o.web_bot_auth.accepted ==> o.any_accepted;
  assert o.mastercard_agent_pay.accepted ==> o.any_accepted;
}

// ---- witnesses: worked cases and the edges ----

method WitnessAllRailsAccepted()
{
  var r := RawIn(true, "ed25519", true, true, true, true, true, true);
  var o := TwinCompute(r);
  assert o.web_bot_auth == Rail(true, []);
  assert o.visa_tap == Rail(true, []);
  assert o.mastercard_agent_pay == Rail(true, []);
  assert o.any_accepted;
}

method WitnessMastercardOnlyNoDirectory()
{
  var r := RawIn(true, "ed25519", true, false, true, true, true, true);
  var o := TwinCompute(r);
  assert o.web_bot_auth == Rail(false, [G_DIR]);
  assert o.visa_tap == Rail(false, [G_DIR]);
  assert o.mastercard_agent_pay == Rail(true, []);
  assert o.any_accepted;
}

method WitnessNoRailsAccepted()
{
  var r := RawIn(true, "rsa-pss", true, false, true, false, true, false);
  var o := TwinCompute(r);
  assert o.web_bot_auth == Rail(false, [G_ED, G_DIR, G_SIG]);
  assert o.visa_tap == Rail(false, [G_ED, G_DIR, G_SIG]);
  assert o.mastercard_agent_pay == Rail(false, [G_SIG, G_CARD]);
  assert !o.any_accepted;
}

method WitnessNonStringAlg()
{
  var r := RawIn(false, "", true, true, true, true, true, true);
  var o := TwinCompute(r);
  assert !DecEd(r);
  assert o.web_bot_auth == Rail(false, [G_ED]);
  assert o.mastercard_agent_pay == Rail(true, []);
  assert o.any_accepted;
}

method WitnessNonBoolFlags()
{
  // isBool slots false: 1 / "true" / {} must never count as literal true.
  var r := RawIn(true, "ed25519", false, true, false, true, false, true);
  var o := TwinCompute(r);
  assert !DecDir(r) && !DecCard(r) && !DecSig(r);
  assert o.web_bot_auth == Rail(false, [G_DIR, G_SIG]);
  assert o.mastercard_agent_pay == Rail(false, [G_SIG, G_CARD]);
  assert !o.any_accepted;
}

method WitnessSigOnly()
{
  var r := RawIn(true, "ed25519", true, false, true, false, true, true);
  var o := TwinCompute(r);
  assert o.web_bot_auth == Rail(false, [G_DIR]);
  assert o.mastercard_agent_pay == Rail(false, [G_CARD]);
  assert !o.any_accepted;
}

method WitnessSigAndCardBadAlg()
{
  var r := RawIn(true, "rsa-pss", true, false, true, true, true, true);
  var o := TwinCompute(r);
  assert o.web_bot_auth == Rail(false, [G_ED, G_DIR]);
  assert o.mastercard_agent_pay == Rail(true, []);
  assert o.any_accepted;
}
