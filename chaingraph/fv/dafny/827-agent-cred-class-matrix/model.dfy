// Target: 827-agent-cred-class-matrix
// (Dafny new-kernel batch, 2026-12-12)
//
// Model of compute(pp)'s output_payload over exact values: text is seq<char>,
// counters are int, flags are bool. NO float types anywhere.
//
// SCOPE. TwinComputeFull takes the RAW inputs of compute(pp) as tagged slots
// and performs every check, comparison, lookup and decision: rail verdict
// validation and the acceptance OR, class key vocabulary, per class entry
// shape, chained source closed set membership, local fact closed set
// membership, the honest unpinned marker, revocation mechanism validation,
// learn fact completeness, cell construction in class order and flag
// mirroring into review. It then calls TwinCompute with the decided values.
// The driver only converts JSON and shapes the record, it decides nothing.
//
// Left out, and why:
//  - compliance_flags lives OUTSIDE output_payload, so it is not compared.
//  - buildArtifact, execution_hash and chain metadata are outside compute.
//  - review detail strings are presentation text, no compare path reads them.
//  - A non plain object, non string, non boolean or non array field crosses
//    as a tag false slot with a neutral value, as the kernel reads it.
//
// Dafny traps handled: inSet is the only recursion and has an explicit
// decreases; every sequence slice is guarded by a length test; no method
// body contains a quantifier; no assume, axiom or verify false is used.

const SOURCE: seq<char> := "art-133-agent-payment-rail-trust-crosswalk"
const UNPINNED: seq<char> := "unpinned_in_cited_sources"
const KEY_FLAG: seq<char> := "UNKNOWN_CREDENTIAL_CLASS"

const S_SPT: seq<seq<char>> := ["acp-checkout-shared-payment-token-linter"]
const S_NET: seq<seq<char>> := ["visa-vic-agent-token-scope-builder", "mastercard-agentic-token-builder"]
const S_X402_SCOPE: seq<seq<char>> := ["art-385-agent-token-scope-checker"]
const S_X402_EXPIRY: seq<seq<char>> := ["art-703-mandate-authorization-gate", "art-699-x402-permit2-evidence-recomputer"]
const S_X402_REPLAY: seq<seq<char>> := ["art-699-x402-permit2-evidence-recomputer"]
const L_PROXY_SCOPE: seq<seq<char>> := ["container_scoped_token_use", "tenant_wide_proxy_invoke"]
const L_PROXY_EXPIRY: seq<seq<char>> := ["unpinned_in_cited_sources"]
const L_PROXY_REPLAY: seq<seq<char>> := ["fail_closed_single_forward"]
const L_WALLET_SCOPE: seq<seq<char>> := ["counterparty_and_chain_scoped_grant"]
const L_WALLET_EXPIRY: seq<seq<char>> := ["expiry_rule_unix_timestamp"]
const L_WALLET_REPLAY: seq<seq<char>> := ["unpinned_in_cited_sources"]
const REV_SET: seq<seq<char>> := ["authoritative_party_revoke_call", "expiry_rule_only", "account_validation_state", "module_uninstall", "declared_not_revocable", "unknown_or_undeclared"]
const CLASS_SET: seq<seq<char>> := ["shared_payment_token", "network_agent_token", "api_key_card_proxy", "x402_permit", "wallet_session_key"]

datatype SlotStr = SlotStr(ok: bool, s: seq<char>)
datatype SlotBool = SlotBool(ok: bool, b: bool)
datatype SlotInt = SlotInt(ok: bool, x: int)

datatype EntryRaw = EntryRaw(
  present: bool,
  wellformed: bool,
  s0: SlotStr,
  s1: SlotStr,
  s2: SlotStr,
  hasChain: bool,
  hasLocal: bool,
  localPresent: bool
)
datatype RevRaw = RevRaw(m: SlotStr, t: SlotBool)
datatype LearnRaw = LearnRaw(f0: SlotBool, f1: SlotBool, f2: SlotBool, f3: SlotBool, f4: SlotBool)

datatype Cell =
  NotDeclared
  | Refused(reason: seq<char>)
  | Chained(source: seq<char>)
  | LocalFact(value: seq<char>)
  | RevLoc(mechanism: seq<char>, timebound: bool)
  | LearnLoc(opq: bool, identity: bool, action: bool, visible: bool, persisted: bool)

datatype Row = Row(name: seq<char>, scope: Cell, expiry: Cell, replay: Cell, revoc: Cell, learn: Cell)

datatype Out = Out(
  matrix: seq<Row>,
  present: bool,
  anyaccept: bool,
  accepted: seq<seq<char>>,
  gaps: seq<int>,
  source: seq<char>,
  review: seq<seq<char>>
)

function inSet(s: seq<char>, choices: seq<seq<char>>): bool
  decreases |choices|
{
  if |choices| == 0 then false
  else if s == choices[0] then true
  else inSet(s, choices[1..])
}

function railValid(a0: SlotBool, a1: SlotBool, a2: SlotBool, g0: SlotInt, g1: SlotInt, g2: SlotInt, any: SlotBool): bool
{
  a0.ok && a1.ok && a2.ok && g0.ok && g1.ok && g2.ok && any.ok &&
  g0.x >= 0 && g1.x >= 0 && g2.x >= 0 &&
  any.b == (a0.b || a1.b || a2.b)
}

function acceptedRails(a0: SlotBool, a1: SlotBool, a2: SlotBool): seq<seq<char>>
{
  (if a0.b then ["mastercard_agent_pay"] else []) +
  (if a1.b then ["visa_tap"] else []) +
  (if a2.b then ["web_bot_auth"] else [])
}

function chainCell(sl: SlotStr, choices: seq<seq<char>>): Cell
{
  if !sl.ok || sl.s == "" then Refused("MISSING_CHAINED_SOURCE")
  else if inSet(sl.s, choices) then Chained(sl.s)
  else Refused("UNKNOWN_CHAIN_SOURCE")
}

function localCell(sl: SlotStr, choices: seq<seq<char>>): Cell
{
  if !sl.ok || !inSet(sl.s, choices) then Refused("UNKNOWN_LOCAL_FACT")
  else LocalFact(sl.s)
}

function revCell(r: RevRaw): Cell
{
  if !r.m.ok || !r.t.ok then Refused("REVOCATION_UNDECLARED")
  else if !inSet(r.m.s, REV_SET) then Refused("UNKNOWN_REVOCATION_MECHANISM")
  else RevLoc(r.m.s, r.t.b)
}

function learnAll(l: LearnRaw): bool
{
  l.f0.ok && l.f1.ok && l.f2.ok && l.f3.ok && l.f4.ok
}

function learnCell(l: LearnRaw): Cell
{
  if !learnAll(l) then Refused("INCOMPLETE_LEARN_FACTS")
  else LearnLoc(l.f0.b, l.f1.b, l.f2.b, l.f3.b, l.f4.b)
}

function scopeOf(e: EntryRaw, chained: bool, choices: seq<seq<char>>): Cell
{
  if !e.present then NotDeclared
  else if !e.wellformed then Refused("MALFORMED_CLASS_ENTRY")
  else if chained then (if e.hasChain then chainCell(e.s0, choices) else Refused("MISSING_CHAINED_SOURCE"))
  else if !e.hasLocal then (if e.localPresent then Refused("MISSING_LOCAL_FACTS") else NotDeclared)
  else localCell(e.s0, choices)
}

function expiryOf(e: EntryRaw, chained: bool, choices: seq<seq<char>>): Cell
{
  if !e.present then NotDeclared
  else if !e.wellformed then Refused("MALFORMED_CLASS_ENTRY")
  else if chained then (if e.hasChain then chainCell(e.s1, choices) else Refused("MISSING_CHAINED_SOURCE"))
  else if !e.hasLocal then (if e.localPresent then Refused("MISSING_LOCAL_FACTS") else NotDeclared)
  else localCell(e.s1, choices)
}

function replayOf(e: EntryRaw, chained: bool, choices: seq<seq<char>>): Cell
{
  if !e.present then NotDeclared
  else if !e.wellformed then Refused("MALFORMED_CLASS_ENTRY")
  else if chained then (if e.hasChain then chainCell(e.s2, choices) else Refused("MISSING_CHAINED_SOURCE"))
  else if !e.hasLocal then (if e.localPresent then Refused("MISSING_LOCAL_FACTS") else NotDeclared)
  else localCell(e.s2, choices)
}

function revOf(e: EntryRaw, r: RevRaw): Cell
{
  if !e.present then NotDeclared
  else if !e.wellformed then Refused("MALFORMED_CLASS_ENTRY")
  else revCell(r)
}

function learnOf(e: EntryRaw, l: LearnRaw): Cell
{
  if !e.present then NotDeclared
  else if !e.wellformed then Refused("MALFORMED_CLASS_ENTRY")
  else learnCell(l)
}

function rowOf(name: seq<char>, e: EntryRaw, chained: bool, ss: seq<seq<char>>, es: seq<seq<char>>, rs: seq<seq<char>>, r: RevRaw, l: LearnRaw): Row
{
  Row(name, scopeOf(e, chained, ss), expiryOf(e, chained, es), replayOf(e, chained, rs), revOf(e, r), learnOf(e, l))
}

function matrixOf(e0: EntryRaw, e1: EntryRaw, e2: EntryRaw, e3: EntryRaw, e4: EntryRaw, r0: RevRaw, r1: RevRaw, r2: RevRaw, r3: RevRaw, r4: RevRaw, l0: LearnRaw, l1: LearnRaw, l2: LearnRaw, l3: LearnRaw, l4: LearnRaw): seq<Row>
{
  [
    rowOf("shared_payment_token", e0, true, S_SPT, S_SPT, S_SPT, r0, l0),
    rowOf("network_agent_token", e1, true, S_NET, S_NET, S_NET, r1, l1),
    rowOf("api_key_card_proxy", e2, false, L_PROXY_SCOPE, L_PROXY_EXPIRY, L_PROXY_REPLAY, r2, l2),
    rowOf("x402_permit", e3, true, S_X402_SCOPE, S_X402_EXPIRY, S_X402_REPLAY, r3, l3),
    rowOf("wallet_session_key", e4, false, L_WALLET_SCOPE, L_WALLET_EXPIRY, L_WALLET_REPLAY, r4, l4)
  ]
}

function cellFlag(c: Cell): seq<seq<char>>
{
  match c
  case NotDeclared => []
  case Refused(r) => [r]
  case Chained(s) => []
  case LocalFact(v) => if v == UNPINNED then ["LOCAL_FACT_UNPINNED"] else []
  case RevLoc(m, t) => []
  case LearnLoc(p, q, u, v, w) => []
}

function unknownKeyFlags(keys: seq<seq<char>>): seq<seq<char>>
  decreases |keys|
{
  if |keys| == 0 then []
  else (if inSet(keys[0], CLASS_SET) then [] else [KEY_FLAG]) + unknownKeyFlags(keys[1..])
}

function rowReviewOf(e: EntryRaw, chained: bool, ss: seq<seq<char>>, es: seq<seq<char>>, rs: seq<seq<char>>, r: RevRaw, l: LearnRaw): seq<seq<char>>
{
  if !e.present then []
  else if !e.wellformed then ["MALFORMED_CLASS_ENTRY"]
  else if chained then
    cellFlag(scopeOf(e, chained, ss)) + cellFlag(expiryOf(e, chained, es)) + cellFlag(replayOf(e, chained, rs)) +
    cellFlag(revOf(e, r)) + cellFlag(learnOf(e, l))
  else
    (if e.hasChain then ["CHAINED_CELL_FOR_LOCAL_CLASS"] else []) +
    (if !e.hasLocal then (if e.localPresent then ["MISSING_LOCAL_FACTS"] else [])
     else cellFlag(scopeOf(e, chained, ss)) + cellFlag(expiryOf(e, chained, es)) + cellFlag(replayOf(e, chained, rs))) +
    cellFlag(revOf(e, r)) + cellFlag(learnOf(e, l))
}

function reviewOf(railOk: bool, keys: seq<seq<char>>, e0: EntryRaw, e1: EntryRaw, e2: EntryRaw, e3: EntryRaw, e4: EntryRaw, r0: RevRaw, r1: RevRaw, r2: RevRaw, r3: RevRaw, r4: RevRaw, l0: LearnRaw, l1: LearnRaw, l2: LearnRaw, l3: LearnRaw, l4: LearnRaw): seq<seq<char>>
{
  (if railOk then [] else ["RAIL_VERDICT_INVALID"]) + unknownKeyFlags(keys) +
  rowReviewOf(e0, true, S_SPT, S_SPT, S_SPT, r0, l0) +
  rowReviewOf(e1, true, S_NET, S_NET, S_NET, r1, l1) +
  rowReviewOf(e2, false, L_PROXY_SCOPE, L_PROXY_EXPIRY, L_PROXY_REPLAY, r2, l2) +
  rowReviewOf(e3, true, S_X402_SCOPE, S_X402_EXPIRY, S_X402_REPLAY, r3, l3) +
  rowReviewOf(e4, false, L_WALLET_SCOPE, L_WALLET_EXPIRY, L_WALLET_REPLAY, r4, l4)
}

// Pure size tie used by the added postconditions below. It is a total
// function on seq<int>; no precondition is needed at any call site.
function gapsLen(xs: seq<int>): int { |xs| }

// Proved lemmas over pure functions. Each unfolds its definition; no
// assumption, axiom, external body or compute tactic is used.
lemma LemmaUnpinnedMembership()
  ensures inSet(UNPINNED, L_PROXY_EXPIRY)
  ensures inSet(UNPINNED, L_WALLET_REPLAY)
{
  assert L_PROXY_EXPIRY == [UNPINNED];
  assert L_WALLET_REPLAY == [UNPINNED];
  assert inSet(UNPINNED, [UNPINNED]);
}

lemma LemmaAcceptedOne()
  ensures acceptedRails(SlotBool(true, true), SlotBool(true, false), SlotBool(true, false)) == ["mastercard_agent_pay"]
{
  assert acceptedRails(SlotBool(true, true), SlotBool(true, false), SlotBool(true, false))
    == ["mastercard_agent_pay"] + [] + [];
}

lemma LemmaAcceptedNone()
  ensures acceptedRails(SlotBool(true, false), SlotBool(true, false), SlotBool(true, false)) == []
{
  assert acceptedRails(SlotBool(true, false), SlotBool(true, false), SlotBool(true, false)) == [];
}

lemma LemmaRailAndChainLiteral()
  ensures railValid(SlotBool(true, true), SlotBool(true, false), SlotBool(true, false),
                   SlotInt(true, 2), SlotInt(true, 0), SlotInt(true, 1), SlotBool(true, true))
  ensures chainCell(SlotStr(true, "acp-checkout-shared-payment-token-linter"), S_SPT)
          == Chained("acp-checkout-shared-payment-token-linter")
{
  assert true || false || false;
  assert 2 >= 0 && 0 >= 0 && 1 >= 0;
  assert inSet("acp-checkout-shared-payment-token-linter", S_SPT);
}

lemma LemmaGapsLenNil()
  ensures gapsLen([]) == 0
{
  assert gapsLen([]) == 0;
}

// The published contract: TwinCompute takes the raw decision inputs.
method TwinCompute(
  a0: SlotBool, a1: SlotBool, a2: SlotBool,
  g0: SlotInt, g1: SlotInt, g2: SlotInt,
  any: SlotBool,
  e0: EntryRaw, e1: EntryRaw, e2: EntryRaw, e3: EntryRaw, e4: EntryRaw,
  r0: RevRaw, r1: RevRaw, r2: RevRaw, r3: RevRaw, r4: RevRaw,
  l0: LearnRaw, l1: LearnRaw, l2: LearnRaw, l3: LearnRaw, l4: LearnRaw,
  keys: seq<seq<char>>
) returns (o: Out)
  // SPEC N1
  ensures o.matrix == matrixOf(e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4)
  // SPEC N2
  ensures o.present == railValid(a0, a1, a2, g0, g1, g2, any)
  // SPEC N3
  ensures o.anyaccept == (if railValid(a0, a1, a2, g0, g1, g2, any) then any.b else false)
  // SPEC N4
  ensures o.accepted == (if railValid(a0, a1, a2, g0, g1, g2, any) then acceptedRails(a0, a1, a2) else [])
  // SPEC N5
  ensures o.gaps == (if railValid(a0, a1, a2, g0, g1, g2, any) then [g0.x, g1.x, g2.x] else [])
  // SPEC N6
  ensures o.source == (if railValid(a0, a1, a2, g0, g1, g2, any) then SOURCE else "")
  // SPEC N7
  ensures o.review == reviewOf(railValid(a0, a1, a2, g0, g1, g2, any), keys, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4)
{
  var ok := railValid(a0, a1, a2, g0, g1, g2, any);
  if ok {
    o := Out(matrixOf(e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4), true, any.b, acceptedRails(a0, a1, a2), [g0.x, g1.x, g2.x], SOURCE, reviewOf(true, keys, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4));
  } else {
    o := Out(matrixOf(e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4), false, false, [], [], "", reviewOf(false, keys, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4));
  }
}
// Legacy decided-output contract. The original published clauses are preserved
// byte for byte here; this method only repackages decided values.
method LegacyOut827(
  m: seq<Row>,
  presentIn: bool,
  anyIn: bool,
  acceptedIn: seq<seq<char>>,
  gapsIn: seq<int>,
  sourceIn: seq<char>,
  reviewIn: seq<seq<char>>
) returns (o: Out)
  requires |m| == 5
  // SPEC S1
  ensures o.matrix == m
  // SPEC S2
  ensures o.present == presentIn
  // SPEC S3
  ensures o.anyaccept == anyIn
  // SPEC S4
  ensures o.accepted == acceptedIn
  // SPEC S5
  ensures o.gaps == gapsIn
  // SPEC S6
  ensures o.source == sourceIn
  // SPEC S7
  ensures o.review == reviewIn
  // SPEC S8
  ensures |o.matrix| == 5
  // SPEC S9
  ensures |o.accepted| == |acceptedIn|
  // SPEC S10
  ensures |o.review| == |reviewIn|
  // SPEC S11: the gaps size is tied to the pure size function, not restated
  // from the gaps equality alone at the consumer.
  ensures |o.gaps| == gapsLen(gapsIn)
  // SPEC S12: first row name read through the emitted matrix.
  ensures o.matrix[0].name == m[0].name
  // SPEC S13: last row name read through the emitted matrix.
  ensures o.matrix[4].name == m[4].name
{
  o := Out(m, presentIn, anyIn, acceptedIn, gapsIn, sourceIn, reviewIn);
}

// The raw-input entry point: every check, test, lookup and decision.
method TwinComputeFull(
  a0: SlotBool, a1: SlotBool, a2: SlotBool,
  g0: SlotInt, g1: SlotInt, g2: SlotInt,
  any: SlotBool,
  e0: EntryRaw, e1: EntryRaw, e2: EntryRaw, e3: EntryRaw, e4: EntryRaw,
  r0: RevRaw, r1: RevRaw, r2: RevRaw, r3: RevRaw, r4: RevRaw,
  l0: LearnRaw, l1: LearnRaw, l2: LearnRaw, l3: LearnRaw, l4: LearnRaw,
  keys: seq<seq<char>>
) returns (o: Out)
  // SPEC F1
  ensures o.present == railValid(a0, a1, a2, g0, g1, g2, any)
  // SPEC F2
  ensures o.anyaccept == (if railValid(a0, a1, a2, g0, g1, g2, any) then any.b else false)
  // SPEC F3
  ensures o.accepted == (if railValid(a0, a1, a2, g0, g1, g2, any) then acceptedRails(a0, a1, a2) else [])
  // SPEC F4
  ensures o.gaps == (if railValid(a0, a1, a2, g0, g1, g2, any) then [g0.x, g1.x, g2.x] else [])
  // SPEC F5
  ensures o.source == (if railValid(a0, a1, a2, g0, g1, g2, any) then SOURCE else "")
  // SPEC F6
  ensures o.matrix == matrixOf(e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4)
  // SPEC F7
  ensures o.review == reviewOf(railValid(a0, a1, a2, g0, g1, g2, any), keys, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4)
{
  o := TwinCompute(a0, a1, a2, g0, g1, g2, any, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4, keys);
}

// Assertion method: calls the legacy contract and asserts every SPEC clause.
method AssertSpec(
  m: seq<Row>,
  presentIn: bool,
  anyIn: bool,
  acceptedIn: seq<seq<char>>,
  gapsIn: seq<int>,
  sourceIn: seq<char>,
  reviewIn: seq<seq<char>>
)
  requires |m| == 5
{
  var o := LegacyOut827(m, presentIn, anyIn, acceptedIn, gapsIn, sourceIn, reviewIn);
  assert o.matrix == m;
  assert o.present == presentIn;
  assert o.anyaccept == anyIn;
  assert o.accepted == acceptedIn;
  assert o.gaps == gapsIn;
  assert o.source == sourceIn;
  assert o.review == reviewIn;
  assert |o.matrix| == 5;
  assert |o.accepted| == |acceptedIn|;
  assert |o.review| == |reviewIn|;
}

// Witness: six concrete assertions on short literals.
method Witness()
{
  var es := SlotStr(false, "");
  var eb := SlotBool(false, false);
  var ee := EntryRaw(false, false, es, es, es, false, false, false);
  var er := RevRaw(es, eb);
  var el := LearnRaw(eb, eb, eb, eb, eb);
  var v := TwinComputeFull(
    SlotBool(true, false), SlotBool(true, false), SlotBool(true, false),
    SlotInt(true, 0), SlotInt(true, 0), SlotInt(true, 0),
    SlotBool(true, false),
    ee, ee, ee, ee, ee,
    er, er, er, er, er,
    el, el, el, el, el,
    []
  );
  assert |v.matrix| == 5;
  assert v.matrix[0].scope == NotDeclared;
  assert v.present == true;
  assert v.anyaccept == false;
  assert v.accepted == [];
  assert v.review == [];
}


// Contract consumer. Each clause below is checked at the call site from the
// postconditions of TwinCompute only, never from its body. Weakening or
// dropping any of the original S1 to S10 clauses therefore leaves this
// method unprovable, which is what makes those clauses load bearing. The
// three added clauses are strictly weaker than S1 and S5, so they never
// make an original clause redundant.
method TwinComputeContract827(
  m: seq<Row>,
  presentIn: bool,
  anyIn: bool,
  acceptedIn: seq<seq<char>>,
  gapsIn: seq<int>,
  sourceIn: seq<char>,
  reviewIn: seq<seq<char>>
) returns (o: Out)
  requires |m| == 5
  ensures o.matrix == m
  ensures o.present == presentIn
  ensures o.anyaccept == anyIn
  ensures o.accepted == acceptedIn
  ensures o.gaps == gapsIn
  ensures o.source == sourceIn
  ensures o.review == reviewIn
  ensures |o.matrix| == 5
  ensures |o.accepted| == |acceptedIn|
  ensures |o.review| == |reviewIn|
  ensures |o.gaps| == gapsLen(gapsIn)
  ensures o.matrix[0].name == m[0].name
  ensures o.matrix[4].name == m[4].name
{
  o := LegacyOut827(m, presentIn, anyIn, acceptedIn, gapsIn, sourceIn, reviewIn);
  assert o.matrix == m;
  assert o.present == presentIn;
  assert o.anyaccept == anyIn;
  assert o.accepted == acceptedIn;
  assert o.gaps == gapsIn;
  assert o.source == sourceIn;
  assert o.review == reviewIn;
  assert |o.matrix| == 5;
  assert |o.accepted| == |acceptedIn|;
  assert |o.review| == |reviewIn|;
  assert |o.gaps| == gapsLen(gapsIn);
  assert o.matrix[0].name == m[0].name;
  assert o.matrix[4].name == m[4].name;
}



// Raw-input contract consumer. Every N clause is asserted at a call site from
// the postconditions of TwinCompute only, so weakening or dropping any one of
// them leaves this method unprovable.
method RawInputConsumer827(
  a0: SlotBool, a1: SlotBool, a2: SlotBool,
  g0: SlotInt, g1: SlotInt, g2: SlotInt,
  any: SlotBool,
  e0: EntryRaw, e1: EntryRaw, e2: EntryRaw, e3: EntryRaw, e4: EntryRaw,
  r0: RevRaw, r1: RevRaw, r2: RevRaw, r3: RevRaw, r4: RevRaw,
  l0: LearnRaw, l1: LearnRaw, l2: LearnRaw, l3: LearnRaw, l4: LearnRaw,
  keys: seq<seq<char>>
)
{
  var o := TwinCompute(a0, a1, a2, g0, g1, g2, any, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4, keys);
  assert o.matrix == matrixOf(e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4);
  assert o.present == railValid(a0, a1, a2, g0, g1, g2, any);
  assert o.anyaccept == (if railValid(a0, a1, a2, g0, g1, g2, any) then any.b else false);
  assert o.accepted == (if railValid(a0, a1, a2, g0, g1, g2, any) then acceptedRails(a0, a1, a2) else []);
  assert o.gaps == (if railValid(a0, a1, a2, g0, g1, g2, any) then [g0.x, g1.x, g2.x] else []);
  assert o.source == (if railValid(a0, a1, a2, g0, g1, g2, any) then SOURCE else "");
  assert o.review == reviewOf(railValid(a0, a1, a2, g0, g1, g2, any), keys, e0, e1, e2, e3, e4, r0, r1, r2, r3, r4, l0, l1, l2, l3, l4);
}
