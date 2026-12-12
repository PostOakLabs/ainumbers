// Target: art-04-agent-identity-attestation-checker
// Dafny model. Model of compute(pp)'s output_payload over exact ints,
// bools and seq<char>. NO float types anywhere.
// Both fixtures are AgentCredential with no delegates; D01-D04 are out of scope.
// credential fields are POST-NORMALISATION by the driver, and total_days_in is
// the driver-resolved Math.round((expires_at - issued_at)/86400).

datatype Status = Pass | Fail | Warn

datatype OptStr = NoStr | Str(s: seq<char>)

function statusCount(sts: seq<Status>, t: Status): int
  decreases |sts|
{
  if |sts| == 0 then 0 else (if sts[0] == t then 1 else 0) + statusCount(sts[1..], t)
}

predicate knownScope(s: seq<char>)
{
  s == "read:account" || s == "read:transactions" || s == "read:portfolio" ||
  s == "write:payment" || s == "write:order" || s == "write:transfer" ||
  s == "execute:trade" || s == "execute:checkout" || s == "execute:transfer" ||
  s == "delegate:sub_agent" || s == "admin:audit" || s == "admin:revoke" ||
  s == "compliance:report" || s == "compliance:kyc" || s == "compliance:aml"
}

predicate highRiskScope(s: seq<char>)
{
  s == "execute:trade" || s == "execute:transfer" || s == "admin:audit" || s == "admin:revoke"
}

function allKnown(s: seq<seq<char>>): bool
  decreases |s|
{
  if |s| == 0 then true else knownScope(s[0]) && allKnown(s[1..])
}

function anyHighRisk(s: seq<seq<char>>): bool
  decreases |s|
{
  if |s| == 0 then false else highRiskScope(s[0]) || anyHighRisk(s[1..])
}

function containsSeq(s: seq<seq<char>>, x: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then false else s[0] == x || containsSeq(s[1..], x)
}

function dedupAcc(s: seq<seq<char>>, acc: seq<seq<char>>): seq<seq<char>>
  decreases |s|
{
  if |s| == 0 then acc
  else if containsSeq(acc, s[0]) then dedupAcc(s[1..], acc)
  else dedupAcc(s[1..], acc + [s[0]])
}

function dedup(s: seq<seq<char>>): seq<seq<char>>
{
  dedupAcc(s, [])
}

lemma StatusCountNonneg(sts: seq<Status>, t: Status)
  ensures statusCount(sts, t) >= 0
{
  if |sts| == 0 {
  } else {
    StatusCountNonneg(sts[1..], t);
  }
}

function startsWith(s: seq<char>, p: seq<char>): bool
  decreases |p|
{
  if |p| == 0 then true
  else if |s| == 0 then false
  else s[0] == p[0] && startsWith(s[1..], p[1..])
}

function sigOk(s: seq<char>): bool
{
  startsWith(s, "ed25519:") || startsWith(s, "es256:") || startsWith(s, "rs256:")
}

predicate validEuClass(s: seq<char>)
{
  s == "unacceptable" || s == "high" || s == "limited" || s == "minimal"
}

function t01Status(cred_type: seq<char>): Status
{
  if cred_type == "AgentCredential" || cred_type == "DelegationChain" then Pass else Fail
}

function r01Status(agent_id: seq<char>): Status
{
  if |agent_id| > 0 then Pass else Fail
}

function r02Status(issuer: seq<char>): Status
{
  if startsWith(issuer, "did:") then Pass else Fail
}

function r03Status(issued_at: int, expires_at: int, now: int): Status
{
  if expires_at <= now then Fail else (if issued_at > now then Fail else Pass)
}

function r04Status(total_days: int): Status
{
  if total_days > 90 then Warn else Pass
}

function r05Status(scopes: seq<seq<char>>): Status
{
  if |scopes| == 0 then Fail else (if allKnown(scopes) then Pass else Warn)
}

function r06Status(signature: seq<char>): Status
{
  if sigOk(signature) then Pass else Warn
}

function eu1Status(eu_class: seq<char>): Status
{
  if eu_class == "" then Warn
  else if !validEuClass(eu_class) then Warn
  else if eu_class == "high" then Warn
  else Pass
}

function statusList(
  cred_type: seq<char>, agent_id: seq<char>, issuer: seq<char>,
  issued_at: int, expires_at: int, now: int, total_days: int,
  scopes: seq<seq<char>>, signature: seq<char>, eu_class: seq<char>
): seq<Status>
{
  var base := [t01Status(cred_type), r01Status(agent_id), r02Status(issuer),
               r03Status(issued_at, expires_at, now), r04Status(total_days),
               r05Status(scopes), r06Status(signature), eu1Status(eu_class)];
  if eu_class == "high" && anyHighRisk(scopes) then base + [Warn] else base
}

function d01Status(max_depth: int): Status
{
  if max_depth > 4 then Fail else Pass
}

function d02Status(escalation: bool): Status
{
  if escalation then Fail else Pass
}

function d03Status(expired: bool): Status
{
  if expired then Fail else Pass
}

function d04Status(unsigned: bool): Status
{
  if unsigned then Warn else Pass
}

function delegationStatuses(
  max_depth: int, escalation: bool, expired: bool, unsigned: bool, present: bool
): seq<Status>
{
  if !present then []
  else [d01Status(max_depth), d02Status(escalation), d03Status(expired), d04Status(unsigned)]
}

datatype Out = Out(
  statuses: seq<Status>,
  pass_count: int,
  fail_count: int,
  warn_count: int,
  overall: seq<char>,
  root_agent_id: OptStr,
  scopes: seq<seq<char>>,
  delegation_statuses: seq<Status>,
  all_statuses: seq<Status>,
  all_pass_count: int,
  all_fail_count: int,
  all_warn_count: int,
  all_overall: seq<char>,
  all_scopes: seq<seq<char>>
)

lemma StatusHelpers()
  ensures t01Status("AgentCredential") == Pass
  ensures r01Status("agent:acme:bot") == Pass
  ensures r01Status("") == Fail
  ensures r02Status("did:web:auth.acme.com") == Pass
  ensures r02Status("agent:acme:bot") == Fail
  ensures r03Status(100, 200, 150) == Pass
  ensures r03Status(100, 200, 200) == Fail
  ensures r03Status(200, 300, 150) == Fail
  ensures r04Status(31) == Pass
  ensures r04Status(91) == Warn
  ensures knownScope("read:account") && !knownScope("read:everything")
  ensures allKnown(["read:account", "execute:checkout"])
  ensures !allKnown(["read:account", "read:everything"])
  ensures sigOk("ed25519:abcdef")
  ensures !sigOk("hmac:abcdef")
  ensures eu1Status("limited") == Pass
  ensures eu1Status("high") == Warn
  ensures eu1Status("") == Warn
  ensures dedup(["a", "b", "a"]) == ["a", "b"]
  ensures statusCount([Pass, Pass, Fail, Warn], Pass) == 2
  ensures statusCount([Pass, Pass, Fail, Warn], Warn) == 1
{
}

method TwinCompute(
  cred_type: seq<char>, agent_id: seq<char>, issuer: seq<char>,
  issued_at: int, expires_at: int, now: int, total_days: int,
  scopes: seq<seq<char>>, signature: seq<char>, eu_class: seq<char>,
  max_depth: int, has_escalation: bool, has_expired_delegate: bool,
  has_unsigned_delegate: bool, has_delegates: bool, all_scopes: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.statuses == statusList(cred_type, agent_id, issuer, issued_at, expires_at, now, total_days, scopes, signature, eu_class)
  // SPEC S2
  ensures o.pass_count == statusCount(o.statuses, Pass)
  // SPEC S3
  ensures o.fail_count == statusCount(o.statuses, Fail)
  // SPEC S4
  ensures o.warn_count == statusCount(o.statuses, Warn)
  // SPEC S5
  ensures o.overall == (if o.fail_count > 0 then "fail" else (if o.warn_count > 0 then "warn" else "pass"))
  // SPEC S6
  ensures o.root_agent_id == (if |agent_id| > 0 then Str(agent_id) else NoStr)
  // SPEC S7
  ensures o.scopes == dedup(scopes)
  // CANDIDATE S8
  ensures o.fail_count == 0 ==> o.overall != "fail"
  // CANDIDATE S9
  ensures o.overall == "pass" ==> (o.warn_count == 0 && o.fail_count == 0)
  // SPEC S10
  ensures o.delegation_statuses == delegationStatuses(max_depth, has_escalation, has_expired_delegate, has_unsigned_delegate, has_delegates)
  // SPEC S11
  ensures o.all_statuses == o.statuses + o.delegation_statuses
  // SPEC S12
  ensures o.all_pass_count == statusCount(o.all_statuses, Pass)
  // SPEC S13
  ensures o.all_fail_count == statusCount(o.all_statuses, Fail)
  // SPEC S14
  ensures o.all_warn_count == statusCount(o.all_statuses, Warn)
  // SPEC S15
  ensures o.all_overall == (if o.all_fail_count > 0 then "fail" else (if o.all_warn_count > 0 then "warn" else "pass"))
  // SPEC S16
  ensures o.all_scopes == dedup(all_scopes)
{
  /*
  assert ("pass": seq<char>) != ("fail": seq<char>);
  assert ("warn": seq<char>) != ("fail": seq<char>);
  assert ("pass": seq<char>) != ("warn": seq<char>);
  */
  assert "pass" != "fail";
  assert "warn" != "fail";
  assert "pass" != "warn";
  var sts := statusList(cred_type, agent_id, issuer, issued_at, expires_at, now, total_days, scopes, signature, eu_class);
  StatusCountNonneg(sts, Pass);
  StatusCountNonneg(sts, Fail);
  StatusCountNonneg(sts, Warn);
  var pc := statusCount(sts, Pass);
  var fc := statusCount(sts, Fail);
  var wc := statusCount(sts, Warn);
  var overall: seq<char> := if fc > 0 then "fail" else (if wc > 0 then "warn" else "pass");
  var root: OptStr := if |agent_id| > 0 then Str(agent_id) else NoStr;
  var ds := delegationStatuses(max_depth, has_escalation, has_expired_delegate, has_unsigned_delegate, has_delegates);
  var afs := sts + ds;
  StatusCountNonneg(afs, Pass);
  StatusCountNonneg(afs, Fail);
  StatusCountNonneg(afs, Warn);
  var apc := statusCount(afs, Pass);
  var afc := statusCount(afs, Fail);
  var awc := statusCount(afs, Warn);
  var aoverall: seq<char> := if afc > 0 then "fail" else (if awc > 0 then "warn" else "pass");
  o := Out(sts, pc, fc, wc, overall, root, dedup(scopes), ds, afs, apc, afc, awc, aoverall, dedup(all_scopes));
}

method AssertSpec(
  cred_type: seq<char>, agent_id: seq<char>, issuer: seq<char>,
  issued_at: int, expires_at: int, now: int, total_days: int,
  scopes: seq<seq<char>>, signature: seq<char>, eu_class: seq<char>
)
{
  var o := TwinCompute(cred_type, agent_id, issuer, issued_at, expires_at, now,
                       total_days, scopes, signature, eu_class,
                       0, false, false, false, false, scopes);
  assert o.statuses == statusList(cred_type, agent_id, issuer, issued_at, expires_at, now, total_days, scopes, signature, eu_class);
  assert o.pass_count == statusCount(o.statuses, Pass);
  assert o.fail_count == statusCount(o.statuses, Fail);
  assert o.warn_count == statusCount(o.statuses, Warn);
  assert o.overall == (if o.fail_count > 0 then "fail" else (if o.warn_count > 0 then "warn" else "pass"));
  assert o.root_agent_id == (if |agent_id| > 0 then Str(agent_id) else NoStr);
  assert o.scopes == dedup(scopes);
  assert o.fail_count == 0 ==> o.overall != "fail";
  assert o.overall == "pass" ==> (o.warn_count == 0 && o.fail_count == 0);
  assert o.delegation_statuses == [];
  assert o.all_statuses == o.statuses;
  StatusHelpers();
}

// Contract consumer: re-derives the attestation and delegation facts from
// TwinCompute's postconditions with general symbolic inputs. Each new ensures
// depends on at least two target lines, so weakening one of them is caught.
method TwinComputeContract04(
  cred_type: seq<char>, agent_id: seq<char>, issuer: seq<char>,
  issued_at: int, expires_at: int, now: int, total_days: int,
  scopes: seq<seq<char>>, signature: seq<char>, eu_class: seq<char>,
  max_depth: int, has_escalation: bool, has_expired_delegate: bool,
  has_unsigned_delegate: bool, has_delegates: bool, all_scopes: seq<seq<char>>
) returns (o: Out)
  // SPEC S17
  ensures (o.fail_count == 0) == (o.overall != "fail")
  // SPEC S18
  ensures (o.overall == "pass") == (o.warn_count == 0 && o.fail_count == 0)
  // SPEC S19
  ensures o.delegation_statuses == delegationStatuses(max_depth, has_escalation, has_expired_delegate, has_unsigned_delegate, has_delegates) && o.all_statuses == o.statuses + o.delegation_statuses
  // SPEC S20
  ensures o.all_pass_count == statusCount(o.all_statuses, Pass) && o.all_statuses == o.statuses + o.delegation_statuses
  // SPEC S21
  ensures o.all_fail_count == statusCount(o.all_statuses, Fail) && o.all_warn_count == statusCount(o.all_statuses, Warn)
  // SPEC S22
  ensures o.all_overall == (if o.all_fail_count > 0 then "fail" else (if o.all_warn_count > 0 then "warn" else "pass")) && o.all_fail_count == statusCount(o.all_statuses, Fail)
  // SPEC S23
  ensures o.all_scopes == dedup(all_scopes) && o.scopes == dedup(scopes)
{
  o := TwinCompute(cred_type, agent_id, issuer, issued_at, expires_at, now, total_days,
                   scopes, signature, eu_class, max_depth, has_escalation,
                   has_expired_delegate, has_unsigned_delegate, has_delegates, all_scopes);
  StatusCountNonneg(o.statuses, Fail);
  assert o.fail_count == statusCount(o.statuses, Fail);
  assert o.fail_count >= 0;
}
