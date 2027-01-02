// Target: 512-tokenized-security-lifecycle-validator
//
// Model of compute(pp)'s output_payload over exact values: event names and gap
// lists are seq<seq<char>>, booleans are bool, and verdicts and badges are fixed
// seq<char> constants. NO float types, no assume, no axiom, no verify false.
// Inputs are RAW: every field arrives as a tagged JavaScript value (JVal) and all
// coercion (property key, truthiness, includes, spread) is decided here.
// Clause ids: SPEC S1-S13.
// Known difference: a nested array such as [["issuance"]] in covered_events overwrites that required event_matrix entry with "na" while the gap lists still report it missing.
// Known difference: a string covered_events is accepted and matched by substring, so "pre-issuance" counts as issuance, and each of its characters appears in event_matrix as "na".

const E0: seq<char> := "issuance"
const E1: seq<char> := "coupon_payment"
const E2: seq<char> := "maturity_redemption"
const E3: seq<char> := "default_handling"
const E4: seq<char> := "corporate_action"
const E5: seq<char> := "transfer"

datatype Entry = Entry(name: seq<char>, state: seq<char>)

datatype Out = Out(
  verdict: seq<char>,
  verdict_badge: seq<char>,
  all_gaps: seq<seq<char>>,
  critical_gaps: seq<seq<char>>,
  matrix: seq<Entry>,
  full: seq<Entry>,
  rejected: bool,
  outside: bool
)

predicate isCovered(ev: seq<char>, ces: seq<seq<char>>)
  decreases |ces|
{
  if |ces| == 0 then false else ev == ces[0] || isCovered(ev, ces[1..])
}

predicate isRequired(st: seq<char>, i: int)
{
  ((st == "ust" || st == "govt_bond") && (i == 0 || i == 1 || i == 2)) ||
  ((st == "corporate_bond" || st == "structured_note") && (i == 0 || i == 1 || i == 2 || i == 3)) ||
  (st == "equity" && (i == 0 || i == 4 || i == 5)) ||
  (st == "fund_unit" && (i == 0 || i == 2 || i == 5))
}

predicate isCritical(st: seq<char>, i: int)
{
  ((st == "ust" || st == "govt_bond" || st == "corporate_bond" ||
    st == "fund_unit" || st == "structured_note") && (i == 0 || i == 2)) ||
  (st == "equity" && (i == 0 || i == 5))
}

function sel(st: seq<char>, i: int, crit: bool): bool
{
  if crit then isCritical(st, i) else isRequired(st, i)
}

function gapsOf(st: seq<char>, ces: seq<seq<char>>, crit: bool): seq<seq<char>>
{
  (if sel(st, 0, crit) && !isCovered(E0, ces) then [E0] else []) +
  (if sel(st, 1, crit) && !isCovered(E1, ces) then [E1] else []) +
  // REQUIRED_EVENTS.fund_unit lists transfer before maturity_redemption.
  (if st == "fund_unit" && sel(st, 5, crit) && !isCovered(E5, ces) then [E5] else []) +
  (if sel(st, 2, crit) && !isCovered(E2, ces) then [E2] else []) +
  (if sel(st, 3, crit) && !isCovered(E3, ces) then [E3] else []) +
  (if sel(st, 4, crit) && !isCovered(E4, ces) then [E4] else []) +
  (if st != "fund_unit" && sel(st, 5, crit) && !isCovered(E5, ces) then [E5] else [])
}

function stateOf(r: bool, c: bool): seq<char>
{
  if r && c then "ok" else (if r then "gap" else "na")
}

function matrixOf(st: seq<char>, ces: seq<seq<char>>): seq<Entry>
{
  (if isRequired(st, 0) || isCovered(E0, ces) then [Entry(E0, stateOf(isRequired(st, 0), isCovered(E0, ces)))] else []) +
  (if isRequired(st, 1) || isCovered(E1, ces) then [Entry(E1, stateOf(isRequired(st, 1), isCovered(E1, ces)))] else []) +
  (if isRequired(st, 2) || isCovered(E2, ces) then [Entry(E2, stateOf(isRequired(st, 2), isCovered(E2, ces)))] else []) +
  (if isRequired(st, 3) || isCovered(E3, ces) then [Entry(E3, stateOf(isRequired(st, 3), isCovered(E3, ces)))] else []) +
  (if isRequired(st, 4) || isCovered(E4, ces) then [Entry(E4, stateOf(isRequired(st, 4), isCovered(E4, ces)))] else []) +
  (if isRequired(st, 5) || isCovered(E5, ces) then [Entry(E5, stateOf(isRequired(st, 5), isCovered(E5, ces)))] else [])
}

function verdictOf(daml: bool, st: seq<char>, ces: seq<seq<char>>): seq<char>
{
  var cg := gapsOf(st, ces, true);
  var ag := gapsOf(st, ces, false);
  if !daml then "critical"
  else if |cg| > 0 then "critical"
  else if |ag| > 0 then "gaps"
  else "compliant"
}

function badgeOf(v: seq<char>): seq<char>
{
  if v == "critical" then "LIFECYCLE_CRITICAL_GAP"
  else if v == "gaps" then "LIFECYCLE_GAPS_PRESENT"
  else "LIFECYCLE_COMPLIANT"
}

function allGapsOf(daml: bool, st: seq<char>, ces: seq<seq<char>>): seq<seq<char>>
{
  var cg := gapsOf(st, ces, true);
  if !daml then gapsOf(st, ces, false)
  else if |cg| > 0 then []
  else gapsOf(st, ces, false)
}

lemma CriticalSubsetRequired(st: seq<char>, i: int)
  ensures isCritical(st, i) ==> isRequired(st, i)
{
}

lemma VerdictDomain(daml: bool, st: seq<char>, ces: seq<seq<char>>)
  ensures verdictOf(daml, st, ces) == "critical" ||
          verdictOf(daml, st, ces) == "gaps" ||
          verdictOf(daml, st, ces) == "compliant"
  ensures |gapsOf(st, ces, true)| > 0 ==> verdictOf(daml, st, ces) == "critical"
{
}

lemma BadgeDomain(v: seq<char>)
  requires v == "critical" || v == "gaps" || v == "compliant"
  ensures (badgeOf(v) == "LIFECYCLE_CRITICAL_GAP") == (v == "critical")
  ensures (badgeOf(v) == "LIFECYCLE_GAPS_PRESENT") == (v == "gaps")
  ensures (badgeOf(v) == "LIFECYCLE_COMPLIANT") == (v == "compliant")
{
}

datatype JVal =
  JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>)
  | JArr(items: seq<JVal>) | JObj(ownToString: bool) | JOther

datatype Input = Input(st: JVal, daml: JVal, ces: JVal, jur: JVal, amt: JVal)

// JavaScript ToString / property key of a JSON value (number text is String(x)).
function toStr(v: JVal): seq<char>
  decreases v
{
  match v
  case JUndef => "undefined"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(t) => t
  case JArr(items) => joinOf(items)
  case JObj(_) => "[object Object]"
  case JOther => ""
}

function joinOf(items: seq<JVal>): seq<char>
  decreases items
{
  if |items| == 0 then "" else
    (if items[0].JUndef? || items[0].JNull? then "" else toStr(items[0])) +
    (if |items| == 1 then "" else "," + joinOf(items[1..]))
}

// Converting v to a primitive throws: an own non-callable toString, possibly nested in arrays.
predicate throwsOf(v: JVal)
  decreases v
{
  match v
  case JObj(t) => t
  case JArr(items) => anyThrows(items)
  case _ => false
}

predicate anyThrows(items: seq<JVal>)
  decreases items
{
  |items| > 0 && (throwsOf(items[0]) || anyThrows(items[1..]))
}

predicate otherOf(v: JVal)
  decreases v
{
  match v
  case JOther => true
  case JArr(items) => anyOther(items)
  case _ => false
}

predicate anyOther(items: seq<JVal>)
  decreases items
{
  |items| > 0 && (otherOf(items[0]) || anyOther(items[1..]))
}

predicate truthy(v: JVal)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(t) => t != ""
  case _ => true
}

predicate contains(s: seq<char>, t: seq<char>)
{
  exists i | 0 <= i <= |s| :: t <= s[i..]
}

// includes() compares strictly, so only string elements can name an event.
function stringsOf(items: seq<JVal>): seq<seq<char>>
  decreases |items|
{
  if |items| == 0 then []
  else (if items[0].JStr? then [items[0].s] else []) + stringsOf(items[1..])
}

function subsOf(st: seq<char>, s: seq<char>): seq<seq<char>>
{
  (if isRequired(st, 0) && contains(s, E0) then [E0] else []) +
  (if isRequired(st, 1) && contains(s, E1) then [E1] else []) +
  (if isRequired(st, 2) && contains(s, E2) then [E2] else []) +
  (if isRequired(st, 3) && contains(s, E3) then [E3] else []) +
  (if isRequired(st, 4) && contains(s, E4) then [E4] else []) +
  (if isRequired(st, 5) && contains(s, E5) then [E5] else [])
}

function namesOf(st: seq<char>, v: JVal): seq<seq<char>>
{
  match v
  case JArr(items) => stringsOf(items)
  case JStr(s) => subsOf(st, s)
  case _ => []
}

// REQUIRED_EVENTS[st] in the kernel's own order.
function requiredList(st: seq<char>): seq<seq<char>>
{
  if st == "ust" || st == "govt_bond" then [E0, E1, E2]
  else if st == "corporate_bond" || st == "structured_note" then [E0, E1, E2, E3]
  else if st == "equity" then [E0, E4, E5]
  else if st == "fund_unit" then [E0, E5, E2]
  else []
}

// Property keys of the spread covered_events (a string spreads into characters).
function covKeys(v: JVal): seq<seq<char>>
{
  match v
  case JArr(items) => seq(|items|, i requires 0 <= i < |items| => toStr(items[i]))
  case JStr(s) => seq(|s|, i requires 0 <= i < |s| => [s[i]])
  case _ => []
}

// First occurrence order; assigning "__proto__" adds no own property.
function dedup(ks: seq<seq<char>>): seq<seq<char>>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var init := dedup(ks[..|ks| - 1]);
    var k := ks[|ks| - 1];
    if k == "__proto__" || k in init then init else init + [k]
}

predicate shadowedIn(k: seq<char>, items: seq<JVal>)
  decreases |items|
{
  |items| > 0 && ((items[0].JArr? && toStr(items[0]) == k) || shadowedIn(k, items[1..]))
}

predicate shadowed(k: seq<char>, v: JVal)
{
  v.JArr? && shadowedIn(k, v.items)
}

function finalState(k: seq<char>, st: seq<char>, v: JVal, state: seq<char>): seq<char>
{
  if shadowed(k, v) then "na" else state
}

function entryFor(k: seq<char>, st: seq<char>, v: JVal): Entry
{
  Entry(k, if k in requiredList(st)
           then finalState(k, st, v, stateOf(true, isCovered(k, namesOf(st, v))))
           else "na")
}

function fullOf(raw: Input): seq<Entry>
{
  var st := toStr(raw.st);
  var ks := dedup(requiredList(st) + covKeys(raw.ces));
  seq(|ks|, i requires 0 <= i < |ks| => entryFor(ks[i], st, raw.ces))
}

predicate protoName(k: seq<char>)
{
  k in ["constructor", "__defineGetter__", "__defineSetter__", "hasOwnProperty",
        "__lookupGetter__", "__lookupSetter__", "isPrototypeOf", "propertyIsEnumerable",
        "toString", "valueOf", "__proto__", "toLocaleString"]
}

// compute() throws for these inputs.
predicate rejectedOf(raw: Input)
{
  !(raw.ces.JArr? || raw.ces.JStr? || raw.ces.JUndef?) ||
  throwsOf(raw.st) || protoName(toStr(raw.st)) || throwsOf(raw.ces) ||
  ((raw.jur == JStr("eu") || raw.jur == JStr("uk")) && throwsOf(raw.amt))
}

// Values JSON cannot carry (function, bigint, symbol) are not modelled.
predicate outsideOf(raw: Input)
{
  otherOf(raw.st) || otherOf(raw.daml) || otherOf(raw.ces) || otherOf(raw.jur) || otherOf(raw.amt)
}

lemma RequiredListMatches(st: seq<char>)
  ensures forall i | 0 <= i < 6 :: isRequired(st, i) <==> [E0, E1, E2, E3, E4, E5][i] in requiredList(st)
  ensures forall k | k in requiredList(st) :: k != "__proto__"
{
}

lemma DedupMembers(ks: seq<seq<char>>)
  ensures forall k :: k in dedup(ks) <==> (k in ks && k != "__proto__")
  decreases |ks|
{
  if |ks| > 0 {
    var p := ks[..|ks| - 1];
    DedupMembers(p);
    assert ks == p + [ks[|ks| - 1]];
  }
}

lemma StringsMembers(items: seq<JVal>)
  ensures forall k | k in stringsOf(items) :: JStr(k) in items
  decreases |items|
{
  if |items| > 0 {
    StringsMembers(items[1..]);
  }
}

lemma FullMember(raw: Input, k: seq<char>)
  requires k != "__proto__"
  requires k in requiredList(toStr(raw.st)) || k in covKeys(raw.ces)
  ensures entryFor(k, toStr(raw.st), raw.ces) in fullOf(raw)
{
  var ks := requiredList(toStr(raw.st)) + covKeys(raw.ces);
  DedupMembers(ks);
  var d := dedup(ks);
  assert k in d;
  var i :| 0 <= i < |d| && d[i] == k;
  assert fullOf(raw)[i] == entryFor(k, toStr(raw.st), raw.ces);
}

lemma NameInFull(raw: Input, i: int)
  requires 0 <= i < 6
  requires var st := toStr(raw.st);
    isRequired(st, i) || isCovered([E0, E1, E2, E3, E4, E5][i], namesOf(st, raw.ces))
  ensures var st := toStr(raw.st); var k := [E0, E1, E2, E3, E4, E5][i];
    Entry(k, finalState(k, st, raw.ces, stateOf(isRequired(st, i), isCovered(k, namesOf(st, raw.ces))))) in fullOf(raw)
{
  var st := toStr(raw.st);
  var k := [E0, E1, E2, E3, E4, E5][i];
  RequiredListMatches(st);
  assert k != "__proto__";
  if !isRequired(st, i) {
    CoveredIsMember(k, namesOf(st, raw.ces));
    if raw.ces.JArr? {
      var items := raw.ces.items;
      StringsMembers(items);
      var j :| 0 <= j < |items| && items[j] == JStr(k);
      assert covKeys(raw.ces)[j] == k;
    } else {
      assert false;
    }
  }
  FullMember(raw, k);
}

lemma CoveredIsMember(ev: seq<char>, ces: seq<seq<char>>)
  ensures isCovered(ev, ces) <==> ev in ces
  decreases |ces|
{
  if |ces| > 0 {
    CoveredIsMember(ev, ces[1..]);
    assert ces == [ces[0]] + ces[1..];
  }
}

lemma MatrixCarried(raw: Input)
  ensures forall e | e in matrixOf(toStr(raw.st), namesOf(toStr(raw.st), raw.ces)) ::
    Entry(e.name, finalState(e.name, toStr(raw.st), raw.ces, e.state)) in fullOf(raw)
{
  var st := toStr(raw.st);
  var n := namesOf(st, raw.ces);
  forall e | e in matrixOf(st, n)
    ensures Entry(e.name, finalState(e.name, st, raw.ces, e.state)) in fullOf(raw)
  {
    var i :| 0 <= i < 6 && (isRequired(st, i) || isCovered([E0, E1, E2, E3, E4, E5][i], n)) &&
      e == Entry([E0, E1, E2, E3, E4, E5][i], stateOf(isRequired(st, i), isCovered([E0, E1, E2, E3, E4, E5][i], n)));
    NameInFull(raw, i);
  }
}

lemma FullShape(raw: Input)
  ensures forall e | e in fullOf(raw) :: e.name != "__proto__" && (e.state == "ok" || e.state == "gap" || e.state == "na")
  ensures forall e | e in fullOf(raw) && e.name !in requiredList(toStr(raw.st)) :: e.state == "na"
{
  var st := toStr(raw.st);
  var ks := requiredList(st) + covKeys(raw.ces);
  DedupMembers(ks);
  var d := dedup(ks);
  forall e | e in fullOf(raw)
    ensures e.name != "__proto__" && (e.state == "ok" || e.state == "gap" || e.state == "na")
    ensures e.name !in requiredList(st) ==> e.state == "na"
  {
    var i :| 0 <= i < |fullOf(raw)| && fullOf(raw)[i] == e;
    assert e == entryFor(d[i], st, raw.ces);
    assert d[i] in d;
  }
}

method TwinCompute(raw: Input) returns (o: Out)
  // SPEC S1
  ensures o.verdict == verdictOf(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces))
  // SPEC S2
  ensures o.verdict_badge == badgeOf(verdictOf(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces)))
  // SPEC S3
  ensures o.all_gaps == allGapsOf(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces))
  // SPEC S4
  ensures o.critical_gaps == gapsOf(toStr(raw.st), namesOf(toStr(raw.st), raw.ces), true)
  // SPEC S5
  ensures o.matrix == matrixOf(toStr(raw.st), namesOf(toStr(raw.st), raw.ces))
  // SPEC S6
  ensures |o.critical_gaps| > 0 ==> o.verdict == "critical"
  // SPEC S7
  ensures o.verdict == "critical" || o.verdict == "gaps" || o.verdict == "compliant"
  // SPEC S8
  ensures (o.verdict_badge == "LIFECYCLE_COMPLIANT") == (o.verdict == "compliant")
  // SPEC S9
  ensures o.full == fullOf(raw)
  // SPEC S10
  ensures forall e | e in o.matrix :: Entry(e.name, finalState(e.name, toStr(raw.st), raw.ces, e.state)) in o.full
  // SPEC S11
  ensures forall e | e in o.full :: e.name != "__proto__" && (e.state == "ok" || e.state == "gap" || e.state == "na") && (e.name !in requiredList(toStr(raw.st)) ==> e.state == "na")
  // SPEC S12
  ensures o.rejected == rejectedOf(raw)
  // SPEC S13
  ensures o.outside == outsideOf(raw)
{
  var st := toStr(raw.st);
  var daml := truthy(raw.daml);
  var ces := namesOf(st, raw.ces);
  var v := verdictOf(daml, st, ces);
  VerdictDomain(daml, st, ces);
  BadgeDomain(v);
  MatrixCarried(raw);
  FullShape(raw);
  o := Out(v, badgeOf(v), allGapsOf(daml, st, ces), gapsOf(st, ces, true), matrixOf(st, ces), fullOf(raw), rejectedOf(raw), outsideOf(raw));
}

method TwinComputeFull(raw: Input) returns (o: Out)
{
  o := TwinCompute(raw);
}

method AssertSpec(raw: Input)
{
  var o := TwinCompute(raw);
  assert o.verdict == verdictOf(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces));
  assert o.verdict_badge == badgeOf(verdictOf(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces)));
  assert o.all_gaps == allGapsOf(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces));
  assert o.critical_gaps == gapsOf(toStr(raw.st), namesOf(toStr(raw.st), raw.ces), true);
  assert o.matrix == matrixOf(toStr(raw.st), namesOf(toStr(raw.st), raw.ces));
  assert |o.critical_gaps| > 0 ==> o.verdict == "critical";
  assert o.verdict == "critical" || o.verdict == "gaps" || o.verdict == "compliant";
  assert (o.verdict_badge == "LIFECYCLE_COMPLIANT") == (o.verdict == "compliant");
  assert o.full == fullOf(raw);
  assert forall e | e in o.matrix :: Entry(e.name, finalState(e.name, toStr(raw.st), raw.ces, e.state)) in o.full;
  assert forall e | e in o.full :: e.name != "__proto__" && (e.state == "ok" || e.state == "gap" || e.state == "na") && (e.name !in requiredList(toStr(raw.st)) ==> e.state == "na");
  assert o.rejected == rejectedOf(raw);
  assert o.outside == outsideOf(raw);
  CriticalSubsetRequired(toStr(raw.st), 0);
  CriticalSubsetRequired(toStr(raw.st), 2);
  VerdictDomain(truthy(raw.daml), toStr(raw.st), namesOf(toStr(raw.st), raw.ces));
  BadgeDomain(o.verdict);
}
