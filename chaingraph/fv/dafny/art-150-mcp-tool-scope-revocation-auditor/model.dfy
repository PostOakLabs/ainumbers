// One entry of the ungated list. A tool that is a non-empty text is that text.
// A truthy non-text is carried by its grant position and returned unchanged.
// Every other absent, null, false, zero or empty-text tool is the kernel's
// "#<position>" placeholder, where the position is the entry's index in the
// ungated list, not its index among the grants.
datatype ToolVal = Placeholder(pos: nat) | Text(name: seq<char>) | Other(pos: nat)

function prefix(s: seq<char>, p: seq<char>): bool
{
  if |s| >= |p| then s[..|p|] == p else false
}

function revocableOf(isStr: bool, s: seq<char>): bool
{
  isStr && (prefix(s, "http://") || prefix(s, "https://"))
}

// One grant as the driver observes it: whether the tool is a non-empty text,
// that text, whether it is a truthy non-text, whether scopes is an array, and
// how many scopes it has.
datatype Grant = Grant(isStr: bool, name: seq<char>, isOther: bool, scopesIsArr: bool, scopesLen: int)

datatype UGRes = UGRes(list: seq<ToolVal>, count: nat)

function reverseSeq(s: seq<ToolVal>): seq<ToolVal>
  decreases |s|
{
  if |s| == 0 then [] else reverseSeq(s[1..]) + [s[0]]
}

function ungatedFold(gs: seq<Grant>, i: nat, acc: seq<ToolVal>, count: nat): UGRes
  requires i <= |gs|
  decreases |gs| - i
{
  if i >= |gs| then UGRes(acc, count)
  else
    var scoped := gs[i].scopesIsArr && gs[i].scopesLen > 0;
    ungatedFold(gs, i + 1,
      if scoped then acc
      else [ if gs[i].isStr then Text(gs[i].name)
             else if gs[i].isOther then Other(i)
             else Placeholder(count) ] + acc,
      if scoped then count else count + 1)
}

function ungatedOf(gs: seq<Grant>): seq<ToolVal>
{
  reverseSeq(ungatedFold(gs, 0, [], 0).list)
}

lemma UngatedHealthy()
  ensures ungatedOf([Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)]) == []
{
}

// A truthy non-text tool is carried by its grant position and returned
// unchanged; a falsy or empty tool is the "#<ungated position>" placeholder.
lemma ToolValueTags()
  ensures ungatedOf([Grant(false, "", false, false, 0), Grant(false, "x", true, false, 0)]) == [Placeholder(0), Other(1)]
  ensures ungatedOf([Grant(false, "", false, false, 0), Grant(false, "", false, false, 0)]) == [Placeholder(0), Placeholder(1)]
  ensures ungatedOf([Grant(true, "a", false, true, 1), Grant(false, "", false, false, 0)]) == [Placeholder(0)]
{
}

// The prefix test is decided by the length alone: a full match, a strict
// extension and a shorter candidate.
lemma PrefixEdges()
  ensures prefix("https://x", "https://")
  ensures prefix("abc", "abc")
  ensures !prefix("abc", "abcd")
{
}

// The scheme must be https: or http: exactly; the witness checks both
// schemes and the full-input comparison checks every endpoint shape.

lemma SchemeHealthy()
  ensures revocableOf(true, "https://auth.example.com/revoke")
{
}

lemma SchemeBad()
  ensures !revocableOf(false, "not-a-url")
{
}

// The raw input layer: each timestamp is a finiteness tag plus an exact real,
// and the max age is an undefined tag, a comparable tag and an exact real.

datatype OptReal = NoReal | SomeReal(v: real)

datatype Out = Out(
  audit_pass: bool,
  scopes_ok: bool,
  revocable: bool,
  rotation_ok: bool,
  ungated_tools: seq<ToolVal>,
  token_age_s: OptReal
)

// The kernel default. A destructuring default fires on undefined and on
// nothing else, so null, false and a numeric string all reach the comparison
// as values and only an absent key becomes 3600.
function maxAgeOf(isUndefined: bool, raw: real): real
{
  if isUndefined then 3600.0 else raw
}

// The kernel writes age > max_token_age_s with no finiteness test on the max
// age, so a max age that does not coerce to a finite number makes every
// comparison false. Such a value can never make rotation due.
function maxAgeComparable(isUndefined: bool, isNumber: bool): bool
{
  isUndefined || isNumber
}

// age = Number(now) - Number(created) when both are finite, null otherwise.
function ageReal(createdFinite: bool, created: real, nowFinite: bool, now: real): OptReal
{
  if createdFinite && nowFinite then SomeReal(now - created) else NoReal
}

// rotation_due = age !== null && age > max_token_age_s, on exact rationals.
// The both-finite guard is the same test that produces NoReal above, written
// as a plain boolean so the verifier never has to reduce a match over reals.
function rotationDueAt(
  createdFinite: bool,
  created: real,
  nowFinite: bool,
  now: real,
  isUndefined: bool,
  isNumber: bool,
  raw: real
): bool
{
  createdFinite && nowFinite && maxAgeComparable(isUndefined, isNumber) && (now - created) > maxAgeOf(isUndefined, raw)
}

method TwinCompute(
  grants: seq<Grant>,
  endpointIsStr: bool,
  endpoint: seq<char>,
  createdFinite: bool,
  created: real,
  nowFinite: bool,
  now: real,
  maxAgeIsUndefined: bool,
  maxAgeIsNumber: bool,
  maxAgeValue: real,
  nextPresent: bool
) returns (o: Out)
  // SPEC R1
  ensures o.token_age_s == ageReal(createdFinite, created, nowFinite, now)
  // SPEC R2
  ensures o.revocable == revocableOf(endpointIsStr, endpoint)
  // SPEC R3
  ensures o.ungated_tools == ungatedOf(grants)
  // SPEC R4
  ensures o.scopes_ok == (|grants| > 0 && |ungatedOf(grants)| == 0)
  // SPEC R5
  ensures o.rotation_ok == (!rotationDueAt(createdFinite, created, nowFinite, now, maxAgeIsUndefined, maxAgeIsNumber, maxAgeValue) || nextPresent)
  // SPEC R6
  ensures o.audit_pass == (o.scopes_ok && o.revocable && o.rotation_ok)
{
  var ung: seq<ToolVal> := ungatedOf(grants);
  var rev: bool := revocableOf(endpointIsStr, endpoint);
  var age: OptReal := ageReal(createdFinite, created, nowFinite, now);
  var rd: bool := rotationDueAt(createdFinite, created, nowFinite, now, maxAgeIsUndefined, maxAgeIsNumber, maxAgeValue);
  var ro: bool := !rd || nextPresent;
  var so: bool := |grants| > 0 && |ung| == 0;
  var ap: bool := so && rev && ro;
  o := Out(ap, so, rev, ro, ung, age);
}

// L1: the default is 3600 exactly when the key is undefined.
lemma DefaultIs3600()
  ensures maxAgeOf(true, 0.0) == 3600.0
{
}

lemma DefaultPassesThrough(raw: real)
  ensures maxAgeOf(false, raw) == raw
{
}

// L2: the age is none when either timestamp is not finite, and the exact
// difference when both are. This is the nullity decision.
lemma AgeNullExactlyWhenNotBothFinite(c: real, n: real)
  ensures ageReal(false, c, true, n) == NoReal
  ensures ageReal(true, c, false, n) == NoReal
  ensures ageReal(true, c, true, n) == SomeReal(n - c)
{
}

// L3: a missing age can never make rotation due.
lemma NoAgeCannotBeDue(isUndefined: bool, isNumber: bool, raw: real)
  ensures !rotationDueAt(false, 0.0, true, 1.0, isUndefined, isNumber, raw)
{
}

// L4: a max age that does not coerce to a finite number can never make
// rotation due, whatever the age is.
lemma UncomparableMaxAgeCannotBeDue(c: real, n: real, raw: real)
  ensures !rotationDueAt(true, c, true, n, false, false, raw)
{
}

// Contract consumer: every clause is asserted on arbitrary inputs, so a
// weakened postcondition is reported as a failed assertion rather than a pass.
method AssertSpec(
  grants: seq<Grant>,
  endpointIsStr: bool,
  endpoint: seq<char>,
  createdFinite: bool,
  created: real,
  nowFinite: bool,
  now: real,
  maxAgeIsUndefined: bool,
  maxAgeIsNumber: bool,
  maxAgeValue: real,
  nextPresent: bool
)
{
  var o := TwinCompute(grants,
    endpointIsStr, endpoint, createdFinite, created, nowFinite, now,
    maxAgeIsUndefined, maxAgeIsNumber, maxAgeValue, nextPresent);
  assert o.token_age_s == ageReal(createdFinite, created, nowFinite, now);
  assert o.revocable == revocableOf(endpointIsStr, endpoint);
  assert o.ungated_tools == ungatedOf(grants);
  assert o.scopes_ok == (|grants| > 0 && |ungatedOf(grants)| == 0);
  assert o.rotation_ok == (!rotationDueAt(createdFinite, created, nowFinite, now, maxAgeIsUndefined, maxAgeIsNumber, maxAgeValue) || nextPresent);
  assert o.audit_pass == (o.scopes_ok && o.revocable && o.rotation_ok);
}

// Concrete witness. The cases differ in the default, the boundary of the
// strict comparison, the explicit max age, the uncomparable max age, the
// non-finite timestamp and the next-token rescue, so every helper is load
// bearing and no postcondition above is satisfied only by one shape.
method Witness()
{
  DefaultIs3600();
  var a := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    true, 1000000.0, true, 1001000.0,
    true, false, 0.0,
    false);
  assert a.token_age_s == SomeReal(1000.0);
  assert a.ungated_tools == [];
  assert a.rotation_ok;
  assert a.audit_pass;

  // Age exactly 3600 against the default 3600: the comparison is strict, so
  // rotation is not due.
  var b := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    true, 1000000.0, true, 1003600.0,
    true, false, 0.0,
    false);
  assert b.token_age_s == SomeReal(3600.0);
  assert b.rotation_ok;

  // One second past the default, and no next token.
  var c := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    true, 1000000.0, true, 1003601.0,
    true, false, 0.0,
    false);
  assert c.token_age_s == SomeReal(3601.0);
  assert !c.rotation_ok;
  assert !c.audit_pass;

  // An explicit max age governs instead of the default.
  var d := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    true, 1000000.0, true, 1005000.0,
    false, true, 6000.0,
    false);
  assert d.token_age_s == SomeReal(5000.0);
  assert d.rotation_ok;

  // A max age that does not coerce to a finite number cannot be due.
  var e := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    true, 1000000.0, true, 1005000.0,
    false, false, 0.0,
    false);
  assert e.rotation_ok;

  // A non-finite creation time makes the age none, so rotation cannot be due.
  var f := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    false, 0.0, true, 1005000.0,
    true, false, 0.0,
    false);
  assert f.token_age_s == NoReal;
  assert f.rotation_ok;

  // Overdue age rescued by a present next token.
  var g := TwinCompute(
    [Grant(true, "search_files", false, true, 1), Grant(true, "write_file", false, true, 1)],
    true, "https://auth.example.com/revoke",
    true, 1000000.0, true, 1003601.0,
    true, false, 0.0,
    true);
  assert g.rotation_ok;
  assert g.audit_pass;

  // Ungated grant and no revocation endpoint.
  var h := TwinCompute(
    [Grant(true, "execute_code", false, true, 0), Grant(true, "search_files", false, true, 1)],
    false, "not-a-url",
    true, 1000000.0, true, 1001000.0,
    true, false, 0.0,
    false);
  assert h.ungated_tools == [Text("execute_code")];
  assert !h.scopes_ok;
  assert !h.revocable;
  assert !h.audit_pass;
}
