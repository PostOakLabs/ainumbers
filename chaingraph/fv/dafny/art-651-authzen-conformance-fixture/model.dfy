
// Target: art-651-authzen-conformance-fixture
// Dafny model. Model of compute(pp) over exact values.
// Strings are seq<char>, nullable strings are OptStr, nullable booleans are
// OptBool, indices and counts are int. NO float types anywhere.
// The driver resolves the default request list and builds the Req values, so
// TwinCompute receives the resolved seq<Req> directly.
// Presentation strings (issue/detail text) are not modeled.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptBool = NoB | YesB(v: bool)

datatype Req = Req(
  name: seq<char>,
  subject_id: seq<char>,
  subject_role: OptStr,
  action_name: seq<char>,
  action_soft: OptBool,
  resource_owner: OptStr,
  resource_status: OptStr,
  expected: OptBool
)

datatype Decision = Decision(
  index: int,
  name: seq<char>,
  decision: bool,
  context_invariant: bool,
  expected: OptBool,
  matches_expected: OptBool
)

datatype Out = Out(
  spec: seq<char>,
  decision_count: int,
  decisions: seq<Decision>,
  all_match_expected: OptBool,
  all_context_invariant: bool
)

const SPEC_TEXT: seq<char> := "AuthZEN Authorization API 1.0 (OpenID Foundation Final Specification)"

function isAdmin(r: Req): bool
{
  r.subject_role == Str("admin")
}

function isOwner(r: Req): bool
{
  r.resource_owner == Str(r.subject_id)
}

function isArchived(r: Req): bool
{
  r.resource_status == Str("archived")
}

function isSoft(r: Req): bool
{
  r.action_soft == YesB(true)
}

function decisionFor(r: Req): bool
{
  if r.action_name == "read" then true
  else if r.action_name == "write" then (isOwner(r) || isAdmin(r)) && (!isArchived(r) || isAdmin(r))
  else if r.action_name == "delete" then (isOwner(r) || isAdmin(r)) && isSoft(r)
  else false
}

// The kernel calls evaluateDecision a second time with the same three
// arguments. The optional context object is never threaded into the rule.
function decisionWithContext(r: Req, ctx: seq<char>): bool
{
  decisionFor(r)
}

function matchesFor(r: Req): OptBool
{
  match r.expected {
    case NoB => NoB
    case YesB(v) => YesB(decisionFor(r) == v)
  }
}

function expectedValue(r: Req): bool
{
  match r.expected {
    case NoB => false
    case YesB(v) => v
  }
}

function checkedCount(reqs: seq<Req>): int
  decreases |reqs|
{
  if |reqs| == 0 then 0
  else (if reqs[0].expected == NoB then 0 else 1) + checkedCount(reqs[1..])
}

function allMatchesExpected(reqs: seq<Req>): OptBool
{
  if checkedCount(reqs) == 0 then NoB
  else YesB(forall k | 0 <= k < |reqs| && reqs[k].expected != NoB :: decisionFor(reqs[k]) == expectedValue(reqs[k]))
}

function buildDecisions(reqs: seq<Req>, i: int): seq<Decision>
  decreases |reqs| - i
{
  if i < 0 || i >= |reqs| then []
  else [Decision(i, reqs[i].name, decisionFor(reqs[i]),
                 decisionFor(reqs[i]) == decisionWithContext(reqs[i], []),
                 reqs[i].expected, matchesFor(reqs[i]))] + buildDecisions(reqs, i + 1)
}

lemma ContextOptional(r: Req, ctx: seq<char>)
  ensures decisionWithContext(r, ctx) == decisionFor(r)
{
}

lemma ReadRule(r: Req)
  requires r.action_name == "read"
  ensures decisionFor(r) == true
{
}

lemma WriteRule(r: Req)
  requires r.action_name == "write"
  ensures decisionFor(r) == ((isOwner(r) || isAdmin(r)) && (!isArchived(r) || isAdmin(r)))
{
}

lemma DeleteRule(r: Req)
  requires r.action_name == "delete"
  ensures decisionFor(r) == ((isOwner(r) || isAdmin(r)) && isSoft(r))
{
}

lemma CheckedCountZero(reqs: seq<Req>)
  requires forall k | 0 <= k < |reqs| :: reqs[k].expected == NoB
  ensures checkedCount(reqs) == 0
  decreases |reqs|
{
  if |reqs| > 0 {
    CheckedCountZero(reqs[1..]);
  }
}

lemma AllMatchesNoExpected(reqs: seq<Req>)
  requires forall k | 0 <= k < |reqs| :: reqs[k].expected == NoB
  ensures allMatchesExpected(reqs) == NoB
{
  CheckedCountZero(reqs);
}

lemma BuildDecisionsLength(reqs: seq<Req>, i: int)
  decreases |reqs| - i
  ensures |buildDecisions(reqs, i)| == (if i < 0 || i >= |reqs| then 0 else |reqs| - i)
{
  if i < |reqs| {
    BuildDecisionsLength(reqs, i + 1);
  }
}

lemma BuildDecisionsEntry(reqs: seq<Req>, i: int, k: int)
  requires 0 <= i <= k < |reqs|
  requires k - i < |buildDecisions(reqs, i)|
  decreases |reqs| - i
  ensures buildDecisions(reqs, i)[k - i] == Decision(k, reqs[k].name, decisionFor(reqs[k]), true, reqs[k].expected, matchesFor(reqs[k]))
{
  BuildDecisionsLength(reqs, i);
  BuildDecisionsLength(reqs, i + 1);
  if i < k {
    BuildDecisionsEntry(reqs, i + 1, k);
  }
}

lemma BuildDecisionsContext(reqs: seq<Req>, i: int)
  decreases |reqs| - i
  ensures forall d | d in buildDecisions(reqs, i) :: d.context_invariant == true
{
  if i < |reqs| {
    BuildDecisionsContext(reqs, i + 1);
  }
}

lemma BuildDecisionsExpectedShape(reqs: seq<Req>, i: int)
  decreases |reqs| - i
  ensures forall d | d in buildDecisions(reqs, i) :: (d.expected == NoB) == (d.matches_expected == NoB)
{
  if i < |reqs| {
    BuildDecisionsExpectedShape(reqs, i + 1);
  }
}

method TwinCompute(reqs: seq<Req>) returns (o: Out)
  // SPEC S1
  ensures o.spec == SPEC_TEXT
  // SPEC S2
  ensures o.decision_count == |reqs|
  // SPEC S3
  ensures o.decisions == buildDecisions(reqs, 0)
  // SPEC S4
  ensures |o.decisions| == o.decision_count
  // SPEC S5
  ensures forall d | d in o.decisions :: d.context_invariant == true
  // SPEC S6
  ensures forall d | d in o.decisions :: (d.expected == NoB) == (d.matches_expected == NoB)
  // SPEC S7
  ensures o.all_match_expected == allMatchesExpected(reqs)
  // SPEC S8
  ensures o.all_context_invariant == true
  // SPEC S9
  ensures o.decision_count >= 0
{
  BuildDecisionsLength(reqs, 0);
  BuildDecisionsContext(reqs, 0);
  BuildDecisionsExpectedShape(reqs, 0);
  o := Out(SPEC_TEXT, |reqs|, buildDecisions(reqs, 0), allMatchesExpected(reqs), true);
}

method AssertSpec(reqs: seq<Req>)
{
  var o := TwinCompute(reqs);
  assert o.decision_count == |reqs|;
  assert o.decisions == buildDecisions(reqs, 0);
  assert |o.decisions| == o.decision_count;
  assert forall d | d in o.decisions :: d.context_invariant == true;
  assert forall d | d in o.decisions :: (d.expected == NoB) == (d.matches_expected == NoB);
  BuildDecisionsLength(reqs, 0);
  assert o.spec == SPEC_TEXT;
  assert o.decision_count == |reqs|;
  assert o.decisions == buildDecisions(reqs, 0);
  assert |o.decisions| == o.decision_count;
  assert o.all_match_expected == allMatchesExpected(reqs);
  assert o.all_context_invariant == true;
  var r := Req("r", "bob", NoStr, "write", NoB, Str("alice"), Str("active"), NoB);
  var one := [r];
  var o1 := TwinCompute(one);
  BuildDecisionsLength(one, 0);
  assert o1.decision_count == 1;
  assert |o1.decisions| == 1;
  assert o1.decisions[0].index == 0;
  assert o1.decisions[0].decision == decisionFor(r);
  assert o1.decisions[0].context_invariant == true;
  assert o1.decisions[0].expected == NoB;
  assert o1.decisions[0].matches_expected == NoB;
  AllMatchesNoExpected(one);
  assert o1.all_match_expected == NoB;
  WriteRule(r);
  assert decisionFor(r) == false;
  var a := Req("a", "alice", NoStr, "read", NoB, Str("alice"), Str("active"), NoB);
  ReadRule(a);
  assert decisionFor(a) == true;
  var d := Req("d", "alice", NoStr, "delete", YesB(true), Str("alice"), Str("active"), NoB);
  DeleteRule(d);
  assert decisionFor(d) == true;
}
