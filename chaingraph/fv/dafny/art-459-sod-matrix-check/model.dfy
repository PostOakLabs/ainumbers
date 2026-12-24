// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}


// Segregation-of-duties conflict matrix.

predicate IsWs(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function TrimLeft(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 || !IsWs(s[0]) then s else TrimLeft(s[1..])
}

function TrimRight(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 || !IsWs(s[|s| - 1]) then s else TrimRight(s[..|s| - 1])
}

predicate Unmodelled(v: J) { v.JArr? || v.JObj? }

function Str(v: J): seq<int>
{
  match v
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t, _) => t
  case JStr(s) => TrimRight(TrimLeft(s))
  case _ => []
}

function LexLess(a: seq<int>, b: seq<int>): bool
  decreases |a|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] == b[0] then LexLess(a[1..], b[1..])
  else a[0] < b[0]
}

function Key(a: seq<int>, b: seq<int>): seq<int>
{
  if LexLess(a, b) then a + U("|") + b else b + U("|") + a
}

datatype Rule = Rule(roleA: J, roleB: J, reason: J)
datatype Assignment = Assignment(userId: J, roles: seq<J>)
datatype Conflict = Conflict(userId: seq<int>, roleA: seq<int>, roleB: seq<int>, reason: seq<int>)
datatype Out = Out(
  outOfDomain: bool,
  rulesetVersion: seq<int>,
  usersEvaluated: int,
  conflictRulesEvaluated: int,
  conflicts: seq<Conflict>,
  conflictCount: int,
  usersWithConflicts: int,
  clean: bool
)

predicate ValidRule(r: Rule)
{
  |Str(r.roleA)| > 0 && |Str(r.roleB)| > 0 && Str(r.roleA) != Str(r.roleB)
}

function KeysUpTo(rules: seq<Rule>, i: int): seq<seq<int>>
  requires 0 <= i <= |rules|
  decreases i
{
  if i == 0 then []
  else
    var r := rules[i - 1];
    var prev := KeysUpTo(rules, i - 1);
    if ValidRule(r) && Key(Str(r.roleA), Str(r.roleB)) !in prev then prev + [Key(Str(r.roleA), Str(r.roleB))] else prev
}

function DistinctKeys(rules: seq<Rule>): seq<seq<int>>
{
  KeysUpTo(rules, |rules|)
}

// The last rule with a given key supplies its reason code.
function ReasonAt(rules: seq<Rule>, i: int, key: seq<int>): seq<int>
  requires 0 <= i <= |rules|
  decreases i
{
  if i == 0 then []
  else
    var r := rules[i - 1];
    if ValidRule(r) && Key(Str(r.roleA), Str(r.roleB)) == key then (if |Str(r.reason)| > 0 then Str(r.reason) else U("SOD_CONFLICT"))
    else ReasonAt(rules, i - 1, key)
}

function Insert(x: seq<int>, s: seq<seq<int>>): seq<seq<int>>
  decreases |s|
{
  if |s| == 0 then [x]
  else if x == s[0] then s
  else if LexLess(x, s[0]) then [x] + s
  else [s[0]] + Insert(x, s[1..])
}

// The non-empty role names of one user, without repeats, in string order.
function RoleSet(roles: seq<J>): seq<seq<int>>
  decreases |roles|
{
  if |roles| == 0 then []
  else
    var rest := RoleSet(roles[1..]);
    if |Str(roles[0])| > 0 then Insert(Str(roles[0]), rest) else rest
}

function Pairs(userId: seq<int>, a: seq<int>, others: seq<seq<int>>, rules: seq<Rule>): seq<Conflict>
  decreases |others|
{
  if |others| == 0 then []
  else
    var reason := ReasonAt(rules, |rules|, Key(a, others[0]));
    var rest := Pairs(userId, a, others[1..], rules);
    if |reason| > 0 then [Conflict(userId, a, others[0], reason)] + rest else rest
}

function ConflictsForRoles(userId: seq<int>, roles: seq<seq<int>>, rules: seq<Rule>): seq<Conflict>
  decreases |roles|
{
  if |roles| == 0 then []
  else Pairs(userId, roles[0], roles[1..], rules) + ConflictsForRoles(userId, roles[1..], rules)
}

function ConflictsForAssignment(a: Assignment, rules: seq<Rule>): seq<Conflict>
{
  if |Str(a.userId)| == 0 then [] else ConflictsForRoles(Str(a.userId), RoleSet(a.roles), rules)
}

function AllConflicts(assignments: seq<Assignment>, rules: seq<Rule>): seq<Conflict>
  decreases |assignments|
{
  if |assignments| == 0 then []
  else ConflictsForAssignment(assignments[0], rules) + AllConflicts(assignments[1..], rules)
}

function UsersUpTo(conflicts: seq<Conflict>, i: int): seq<seq<int>>
  requires 0 <= i <= |conflicts|
  decreases i
{
  if i == 0 then []
  else
    var prev := UsersUpTo(conflicts, i - 1);
    var u := conflicts[i - 1].userId;
    if u in prev then prev else prev + [u]
}

function DistinctUserCount(conflicts: seq<Conflict>): int
{
  |UsersUpTo(conflicts, |conflicts|)|
}

lemma UsersUpToLe(conflicts: seq<Conflict>, i: int)
  requires 0 <= i <= |conflicts|
  ensures |UsersUpTo(conflicts, i)| <= i
  decreases i
{
  if i > 0 {
    UsersUpToLe(conflicts, i - 1);
  }
}

lemma DistinctUserCountLe(conflicts: seq<Conflict>)
  ensures DistinctUserCount(conflicts) <= |conflicts|
{
  UsersUpToLe(conflicts, |conflicts|);
}

predicate Outside(version: J, rules: seq<Rule>, assignments: seq<Assignment>)
{
  Unmodelled(version)
  || (exists i :: 0 <= i < |rules| && (Unmodelled(rules[i].roleA) || Unmodelled(rules[i].roleB) || Unmodelled(rules[i].reason)))
  || (exists i :: 0 <= i < |assignments| && (Unmodelled(assignments[i].userId) || exists k :: 0 <= k < |assignments[i].roles| && Unmodelled(assignments[i].roles[k])))
}

method TwinCompute(version: J, rules: seq<Rule>, assignments: seq<Assignment>) returns (o: Out)
  ensures o.outOfDomain == Outside(version, rules, assignments)
  ensures o.rulesetVersion == (if |Str(version)| > 0 then Str(version) else U("unversioned"))
  ensures o.usersEvaluated == |assignments|
  ensures o.conflictRulesEvaluated == |DistinctKeys(rules)|
  ensures o.conflicts == AllConflicts(assignments, rules)
  ensures o.conflictCount == |o.conflicts|
  ensures o.usersWithConflicts == DistinctUserCount(o.conflicts)
  ensures o.clean == (o.conflictCount == 0)
{
  var v := if |Str(version)| > 0 then Str(version) else U("unversioned");
  var cs := AllConflicts(assignments, rules);
  o := Out(Outside(version, rules, assignments), v, |assignments|, |DistinctKeys(rules)|, cs, |cs|, DistinctUserCount(cs), |cs| == 0);
}

method TwinComputeFull(version: J, rules: seq<Rule>, assignments: seq<Assignment>) returns (o: Out)
{
  o := TwinCompute(version, rules, assignments);
}

method AssertSpec(version: J, rules: seq<Rule>, assignments: seq<Assignment>)
{
  var o := TwinCompute(version, rules, assignments);
  assert o.outOfDomain == Outside(version, rules, assignments);
  assert o.rulesetVersion == (if |Str(version)| > 0 then Str(version) else U("unversioned"));
  assert o.usersEvaluated == |assignments|;
  assert o.conflictRulesEvaluated == |DistinctKeys(rules)|;
  assert o.conflicts == AllConflicts(assignments, rules);
  assert o.conflictCount == |o.conflicts|;
  assert o.usersWithConflicts == DistinctUserCount(o.conflicts);
  assert o.clean == (o.conflictCount == 0);
}
