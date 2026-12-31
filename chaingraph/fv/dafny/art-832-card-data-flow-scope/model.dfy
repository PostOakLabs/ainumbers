// Model of the card data flow scope worksheet: a declared-input worksheet
// that places each declared system node into one of four sets, lists the
// capture leaks it was given, and refuses malformed declarations.
// All values are exact: strings, booleans and sequences. No numeric types.

datatype RawCap = RawCap(isStr: bool, text: seq<char>, isObj: bool, isArr: bool)

datatype RawComp = RawComp(
  idxText: seq<char>,
  notObj: bool,
  idIsStr: bool,
  id: seq<char>,
  kind: seq<char>,
  flags: seq<int>,
  capKind: int,
  caps: seq<RawCap>,
  keys: seq<seq<char>>
)

datatype RawInput = RawInput(compsIsArr: bool, comps: seq<RawComp>)

datatype OptRefusal = NoRefusal | Refusal(reason: seq<char>, detail: seq<char>)

datatype Component = Component(
  id: seq<char>,
  kind: seq<char>,
  raw: bool,
  tok: bool,
  stores: bool,
  logs: bool,
  rec: bool,
  conn: bool,
  impact: bool,
  caps: seq<seq<char>>
)

datatype Leak = Leak(component: seq<char>, channel: seq<char>, via: seq<char>)

datatype Placement = Placement(
  connected: seq<seq<char>>,
  security: seq<seq<char>>,
  unplaced: seq<seq<char>>,
  tokenPath: seq<seq<char>>
)

datatype Out = Out(
  refused: bool,
  status: seq<char>,
  reason: seq<char>,
  detail: seq<char>,
  cde: seq<seq<char>>,
  connected: seq<seq<char>>,
  security: seq<seq<char>>,
  unplaced: seq<seq<char>>,
  leaks: seq<Leak>,
  pan: seq<seq<char>>,
  conflicts: seq<seq<char>>,
  tokenPath: seq<seq<char>>,
  seg: bool,
  warnings: seq<seq<char>>
)

// ---- membership and order helpers ----

predicate contains(xs: seq<seq<char>>, v: seq<char>)
  decreases |xs|
{
  |xs| > 0 && (xs[0] == v || contains(xs[1..], v))
}

// Keep the first occurrence of each element, in input order.
function dedupAcc(xs: seq<seq<char>>, seen: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else if contains(seen, xs[0]) then dedupAcc(xs[1..], seen)
  else [xs[0]] + dedupAcc(xs[1..], seen + [xs[0]])
}

function dedup(xs: seq<seq<char>>): seq<seq<char>>
{
  dedupAcc(xs, [])
}

// ---- declaration validation, in the order the checks run ----

function flagAt(fl: seq<int>, i: int): bool
{
  0 <= i < |fl| && fl[i] == 1
}

function kindInList(k: seq<char>): bool
{
  k == "frontend" || k == "backend" || k == "logs" || k == "analytics" ||
  k == "browser_automation_provider" || k == "psp" || k == "other"
}

function flagName(k: int): seq<char>
{
  if k == 0 then "sees_raw_pan"
  else if k == 1 then "sees_token_only"
  else if k == 2 then "stores"
  else if k == 3 then "logs"
  else if k == 4 then "records_sessions"
  else if k == 5 then "unrestricted_connectivity_to_pan_component"
  else "could_impact_pan_security"
}

function badFlag(fl: seq<int>): int
  decreases |fl|
{
  if |fl| == 0 then -1
  else if fl[0] == 3 then 0
  else
    var r := badFlag(fl[1..]);
    if r == -1 then -1 else r + 1
}

function capRender(cap: RawCap): seq<char>
{
  if cap.isObj then (if cap.isArr then "[array]" else "[object]") else cap.text
}

function capOk(cap: RawCap, ids: seq<seq<char>>): bool
{
  cap.isStr && contains(ids, cap.text)
}

function checkCaps(cid: seq<char>, caps: seq<RawCap>, ids: seq<seq<char>>): OptRefusal
  decreases |caps|
{
  if |caps| == 0 then NoRefusal
  else if capOk(caps[0], ids) then checkCaps(cid, caps[1..], ids)
  else Refusal("captures_from_unknown_id", cid + " -> " + capRender(caps[0]))
}

function knownKey(k: seq<char>): bool
{
  k == "id" || k == "kind" || k == "captures_from" ||
  k == "sees_raw_pan" || k == "sees_token_only" || k == "stores" ||
  k == "logs" || k == "records_sessions" ||
  k == "unrestricted_connectivity_to_pan_component" || k == "could_impact_pan_security"
}

function checkKeys(cid: seq<char>, keys: seq<seq<char>>): OptRefusal
  decreases |keys|
{
  if |keys| == 0 then NoRefusal
  else if knownKey(keys[0]) then checkKeys(cid, keys[1..])
  else Refusal("component_field_unknown", cid + "." + keys[0])
}

function checkComp(c: RawComp, seen: seq<seq<char>>): OptRefusal
{
  if c.notObj then Refusal("component_invalid", "component " + c.idxText + " is not an object")
  else if !c.idIsStr || |c.id| == 0 then Refusal("component_id_invalid", "component " + c.idxText + " has no id")
  else if contains(seen, c.id) then Refusal("component_id_duplicate", c.id)
  else if !kindInList(c.kind) then Refusal("component_kind_invalid", c.id)
  else if badFlag(c.flags) != -1 then Refusal("component_flag_invalid", c.id + "." + flagName(badFlag(c.flags)))
  else if c.capKind != 0 && c.capKind != 1 then Refusal("captures_from_invalid", c.id)
  else checkKeys(c.id, c.keys)
}

function checkComps(cs: seq<RawComp>, seen: seq<seq<char>>): OptRefusal
  decreases |cs|
{
  if |cs| == 0 then NoRefusal
  else
    var r := checkComp(cs[0], seen);
    if !r.NoRefusal? then r
    else checkComps(cs[1..], seen + [cs[0].id])
}

function idsOf(cs: seq<RawComp>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then [] else [cs[0].id] + idsOf(cs[1..])
}

function checkTargets(cs: seq<RawComp>, ids: seq<seq<char>>): OptRefusal
  decreases |cs|
{
  if |cs| == 0 then NoRefusal
  else
    var r := checkCaps(cs[0].id, cs[0].caps, ids);
    if !r.NoRefusal? then r
    else checkTargets(cs[1..], ids)
}

function RefusalOf(input: RawInput): OptRefusal
{
  if !input.compsIsArr || |input.comps| == 0 then Refusal("components_missing", "components must be a non-empty array")
  else
    var r := checkComps(input.comps, []);
    if !r.NoRefusal? then r
    else checkTargets(input.comps, idsOf(input.comps))
}

function malformedOf(input: RawInput): bool
{
  RefusalOf(input) != NoRefusal
}

// ---- converted components ----

function capTexts(caps: seq<RawCap>): seq<seq<char>>
  decreases |caps|
{
  if |caps| == 0 then [] else [caps[0].text] + capTexts(caps[1..])
}

function compOf(c: RawComp): Component
{
  Component(c.id, c.kind,
    flagAt(c.flags, 0), flagAt(c.flags, 1), flagAt(c.flags, 2), flagAt(c.flags, 3),
    flagAt(c.flags, 4), flagAt(c.flags, 5), flagAt(c.flags, 6),
    capTexts(c.caps))
}

function compsOf(cs: seq<RawComp>): seq<Component>
  decreases |cs|
{
  if |cs| == 0 then [] else [compOf(cs[0])] + compsOf(cs[1..])
}

function CompsOf(input: RawInput): seq<Component>
{
  compsOf(input.comps)
}

// ---- capture leaks ----

function compById(cs: seq<Component>, id: seq<char>): Component
  decreases |cs|
{
  if |cs| == 0 then Component("", "", false, false, false, false, false, false, false, [])
  else if cs[0].id == id then cs[0]
  else compById(cs[1..], id)
}

function srcRaw(cs: seq<Component>, id: seq<char>): bool
{
  compById(cs, id).raw
}

function leaksFrom(cs: seq<Component>, c: Component, srcs: seq<seq<char>>): seq<Leak>
  decreases |srcs|
{
  if |srcs| == 0 then []
  else
    var sid := srcs[0];
    var here :=
      (if srcRaw(cs, sid) then
         (if c.stores then [Leak(c.id, "storage", "captures_from:" + sid)] else [])
       + (if c.logs then [Leak(c.id, "logs", "captures_from:" + sid)] else [])
       + (if c.rec then [Leak(c.id, "session_recording", "captures_from:" + sid)] else [])
       + (if !c.logs && !c.rec && c.kind == "analytics" then [Leak(c.id, "analytics_capture", "captures_from:" + sid)] else [])
       else []);
    here + leaksFrom(cs, c, srcs[1..])
}

function leaksOf(cs: seq<Component>, c: Component): seq<Leak>
{
  (if c.raw && c.logs then [Leak(c.id, "logs", "declared_raw_pan_view")] else [])
  + (if c.raw && c.rec then [Leak(c.id, "session_recording", "declared_raw_pan_view")] else [])
  + leaksFrom(cs, c, dedup(c.caps))
}

function allLeaksAcc(full: seq<Component>, rest: seq<Component>): seq<Leak>
  decreases |rest|
{
  if |rest| == 0 then []
  else leaksOf(full, rest[0]) + allLeaksAcc(full, rest[1..])
}

function AllLeaks(cs: seq<Component>): seq<Leak>
{
  allLeaksAcc(cs, cs)
}

// ---- pan storage ----

function panFrom(cs: seq<Component>, c: Component, srcs: seq<seq<char>>, acc: seq<seq<char>>): seq<seq<char>>
  decreases |srcs|
{
  if |srcs| == 0 then acc
  else
    var a1 := if c.stores && srcRaw(cs, srcs[0]) && !contains(acc, c.id) then acc + [c.id] else acc;
    panFrom(cs, c, srcs[1..], a1)
}

function panOne(cs: seq<Component>, c: Component, acc: seq<seq<char>>): seq<seq<char>>
{
  var a0 := if c.raw && c.stores then acc + [c.id] else acc;
  panFrom(cs, c, dedup(c.caps), a0)
}

function panAcc(full: seq<Component>, rest: seq<Component>, acc: seq<seq<char>>): seq<seq<char>>
  decreases |rest|
{
  if |rest| == 0 then acc
  else panAcc(full, rest[1..], panOne(full, rest[0], acc))
}

function PanStorage(cs: seq<Component>): seq<seq<char>>
{
  panAcc(cs, cs, [])
}

// ---- raw PAN views, conflicts and placement ----

function InitCde(cs: seq<Component>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if cs[0].raw then [cs[0].id] else []) + InitCde(cs[1..])
}

function ConflictsOf(cs: seq<Component>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if cs[0].raw && cs[0].tok then [cs[0].id] else []) + ConflictsOf(cs[1..])
}

function addLeakComponents(ls: seq<Leak>, acc: seq<seq<char>>): seq<seq<char>>
  decreases |ls|
{
  if |ls| == 0 then acc
  else addLeakComponents(ls[1..], if contains(acc, ls[0].component) then acc else acc + [ls[0].component])
}

function CdeOf(cs: seq<Component>): seq<seq<char>>
{
  addLeakComponents(AllLeaks(cs), InitCde(cs))
}

function ConnectedOf(cs: seq<Component>, cde: seq<seq<char>>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if !contains(cde, cs[0].id) && cs[0].conn then [cs[0].id] else []) + ConnectedOf(cs[1..], cde)
}

function SecurityOf(cs: seq<Component>, cde: seq<seq<char>>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if !contains(cde, cs[0].id) && !cs[0].conn && cs[0].impact then [cs[0].id] else []) + SecurityOf(cs[1..], cde)
}

function UnplacedOf(cs: seq<Component>, cde: seq<seq<char>>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if !contains(cde, cs[0].id) && !cs[0].conn && !cs[0].impact then [cs[0].id] else []) + UnplacedOf(cs[1..], cde)
}

function TokenOf(cs: seq<Component>, cde: seq<seq<char>>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if !contains(cde, cs[0].id) && cs[0].tok && !cs[0].raw && (cs[0].conn || cs[0].impact) then [cs[0].id] else []) + TokenOf(cs[1..], cde)
}

// ---- warnings ----

function hasChannel(ls: seq<Leak>, ch: seq<char>): bool
  decreases |ls|
{
  |ls| > 0 && (ls[0].channel == ch || hasChannel(ls[1..], ch))
}

function WarningsOf(ls: seq<Leak>, pan: seq<seq<char>>, con: seq<seq<char>>, tok: seq<seq<char>>): seq<seq<char>>
{
  (if hasChannel(ls, "logs") then ["CAPTURE_LEAK_LOGS"] else [])
  + (if hasChannel(ls, "session_recording") then ["CAPTURE_LEAK_SESSION_RECORDING"] else [])
  + (if hasChannel(ls, "analytics_capture") then ["CAPTURE_LEAK_ANALYTICS"] else [])
  + (if |pan| > 0 then ["PAN_STORAGE_DECLARED"] else [])
  + (if |con| > 0 then ["INPUT_CONFLICT_RAW_AND_TOKEN_ONLY"] else [])
  + (if |tok| > 0 then ["TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH"] else [])
}

// ---- output records ----

function RefusalResult(reason: seq<char>, detail: seq<char>): Out
{
  Out(true, "refused", reason, detail, [], [], [], [], [], [], [], [], false, ["INPUT_REFUSED"])
}

function WorksheetResult(input: RawInput): Out
{
  var cs := CompsOf(input);
  var leaks := AllLeaks(cs);
  var cde := CdeOf(cs);
  var pan := PanStorage(cs);
  var con := ConflictsOf(cs);
  var tok := TokenOf(cs, cde);
  Out(false, "worksheet", "", "", cde,
    ConnectedOf(cs, cde), SecurityOf(cs, cde), UnplacedOf(cs, cde),
    leaks, pan, con, tok, false, WarningsOf(leaks, pan, con, tok))
}

// ---- membership lemmas ----

lemma ContainsConcat(xs: seq<seq<char>>, ys: seq<seq<char>>, x: seq<char>)
  ensures contains(xs + ys, x) == (contains(xs, x) || contains(ys, x))
  decreases |xs|
{
  if |xs| == 0 {
    assert xs + ys == ys;
    assert contains(xs, x) == false;
  } else {
    var tail := xs[1..];
    assert xs == [xs[0]] + tail;
    assert xs + ys == [xs[0]] + (tail + ys);
    assert (xs + ys)[0] == xs[0];
    assert (xs + ys)[1..] == tail + ys;
    assert contains(xs, x) == (xs[0] == x || contains(tail, x));
    ContainsConcat(tail, ys, x);
  }
}

lemma AddLeakComponentsKeeps(ls: seq<Leak>, acc: seq<seq<char>>, v: seq<char>)
  requires contains(acc, v)
  decreases |ls|
  ensures contains(addLeakComponents(ls, acc), v)
{
  if |ls| == 0 {
  } else {
    var acc2 := if contains(acc, ls[0].component) then acc else acc + [ls[0].component];
    if contains(acc, ls[0].component) {
      assert acc2 == acc;
    } else {
      assert acc2 == acc + [ls[0].component];
      ContainsConcat(acc, [ls[0].component], v);
    }
    assert contains(acc2, v);
    AddLeakComponentsKeeps(ls[1..], acc2, v);
    assert addLeakComponents(ls, acc) == addLeakComponents(ls[1..], acc2);
  }
}

lemma AddLeakComponentsHas(ls: seq<Leak>, acc: seq<seq<char>>)
  decreases |ls|
  ensures forall l :: l in ls ==> contains(addLeakComponents(ls, acc), l.component)
{
  if |ls| == 0 {
  } else {
    var acc2 := if contains(acc, ls[0].component) then acc else acc + [ls[0].component];
    AddLeakComponentsHas(ls[1..], acc2);
    assert addLeakComponents(ls, acc) == addLeakComponents(ls[1..], acc2);
    if contains(acc, ls[0].component) {
      assert acc2 == acc;
    } else {
      assert acc2 == acc + [ls[0].component];
      ContainsConcat(acc, [ls[0].component], ls[0].component);
    }
    assert contains(acc2, ls[0].component);
    AddLeakComponentsKeeps(ls[1..], acc2, ls[0].component);
    forall l | l in ls
      ensures contains(addLeakComponents(ls, acc), l.component)
    {
      if l == ls[0] {
      } else {
        assert l in ls[1..];
      }
    }
  }
}

lemma TokenPathPlaced(cs: seq<Component>, cde: seq<seq<char>>)
  decreases |cs|
  ensures forall x :: !contains(TokenOf(cs, cde), x) || contains(ConnectedOf(cs, cde), x) || contains(SecurityOf(cs, cde), x)
{
  if |cs| == 0 {
  } else {
    var c := cs[0];
    var rest := cs[1..];
    TokenPathPlaced(rest, cde);
    var guard := !contains(cde, c.id) && c.tok && !c.raw && (c.conn || c.impact);
    var head := if guard then [c.id] else [];
    assert TokenOf(cs, cde) == head + TokenOf(rest, cde);
    assert ConnectedOf(cs, cde) == (if !contains(cde, c.id) && c.conn then [c.id] else []) + ConnectedOf(rest, cde);
    assert SecurityOf(cs, cde) == (if !contains(cde, c.id) && !c.conn && c.impact then [c.id] else []) + SecurityOf(rest, cde);
    forall x
      ensures !contains(TokenOf(cs, cde), x) || contains(ConnectedOf(cs, cde), x) || contains(SecurityOf(cs, cde), x)
    {
      if contains(TokenOf(cs, cde), x) {
        ContainsConcat(head, TokenOf(rest, cde), x);
        if contains(TokenOf(rest, cde), x) {
          if contains(ConnectedOf(rest, cde), x) {
            ContainsConcat(if !contains(cde, c.id) && c.conn then [c.id] else [], ConnectedOf(rest, cde), x);
          } else {
            assert contains(SecurityOf(rest, cde), x);
            ContainsConcat(if !contains(cde, c.id) && !c.conn && c.impact then [c.id] else [], SecurityOf(rest, cde), x);
          }
        } else {
          assert contains(head, x);
          assert guard;
          assert x == c.id;
          if c.conn {
            assert ConnectedOf(cs, cde) == [c.id] + ConnectedOf(rest, cde);
            ContainsConcat([c.id], ConnectedOf(rest, cde), x);
          } else {
            assert c.impact;
            assert SecurityOf(cs, cde) == [c.id] + SecurityOf(rest, cde);
            ContainsConcat([c.id], SecurityOf(rest, cde), x);
          }
        }
      }
    }
  }
}

lemma ConflictsInInit(cs: seq<Component>)
  decreases |cs|
  ensures forall x :: !contains(ConflictsOf(cs), x) || contains(InitCde(cs), x)
{
  if |cs| == 0 {
  } else {
    var c := cs[0];
    var rest := cs[1..];
    ConflictsInInit(rest);
    var head := if c.raw && c.tok then [c.id] else [];
    assert ConflictsOf(cs) == head + ConflictsOf(rest);
    assert InitCde(cs) == (if c.raw then [c.id] else []) + InitCde(rest);
    forall x
      ensures !contains(ConflictsOf(cs), x) || contains(InitCde(cs), x)
    {
      if contains(ConflictsOf(cs), x) {
        ContainsConcat(head, ConflictsOf(rest), x);
        if contains(ConflictsOf(rest), x) {
          ContainsConcat(if c.raw then [c.id] else [], InitCde(rest), x);
        } else {
          assert contains(head, x);
          assert x == c.id;
          assert c.raw;
          assert InitCde(cs) == [c.id] + InitCde(rest);
          ContainsConcat([c.id], InitCde(rest), x);
        }
      }
    }
  }
}

lemma ConflictsInCde(cs: seq<Component>)
  ensures forall x :: !contains(ConflictsOf(cs), x) || contains(CdeOf(cs), x)
{
  ConflictsInInit(cs);
  forall x
    ensures !contains(ConflictsOf(cs), x) || contains(CdeOf(cs), x)
  {
    if contains(ConflictsOf(cs), x) {
      assert contains(InitCde(cs), x);
      AddLeakComponentsKeeps(AllLeaks(cs), InitCde(cs), x);
    }
  }
}

lemma WarningsMatch(ls: seq<Leak>, pan: seq<seq<char>>, con: seq<seq<char>>, tok: seq<seq<char>>)
  ensures contains(WarningsOf(ls, pan, con, tok), "CAPTURE_LEAK_LOGS") == hasChannel(ls, "logs")
  ensures contains(WarningsOf(ls, pan, con, tok), "CAPTURE_LEAK_SESSION_RECORDING") == hasChannel(ls, "session_recording")
  ensures contains(WarningsOf(ls, pan, con, tok), "CAPTURE_LEAK_ANALYTICS") == hasChannel(ls, "analytics_capture")
  ensures contains(WarningsOf(ls, pan, con, tok), "PAN_STORAGE_DECLARED") == (|pan| > 0)
  ensures contains(WarningsOf(ls, pan, con, tok), "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY") == (|con| > 0)
  ensures contains(WarningsOf(ls, pan, con, tok), "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH") == (|tok| > 0)
{
  var a := if hasChannel(ls, "logs") then ["CAPTURE_LEAK_LOGS"] else [];
  var b := if hasChannel(ls, "session_recording") then ["CAPTURE_LEAK_SESSION_RECORDING"] else [];
  var c := if hasChannel(ls, "analytics_capture") then ["CAPTURE_LEAK_ANALYTICS"] else [];
  var d := if |pan| > 0 then ["PAN_STORAGE_DECLARED"] else [];
  var e := if |con| > 0 then ["INPUT_CONFLICT_RAW_AND_TOKEN_ONLY"] else [];
  var f := if |tok| > 0 then ["TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH"] else [];
  var w := ((((a + b) + c) + d) + e) + f;
  assert WarningsOf(ls, pan, con, tok) == w;
  ContainsConcat(((((a + b) + c) + d) + e), f, "CAPTURE_LEAK_LOGS");
  ContainsConcat((((a + b) + c) + d), e, "CAPTURE_LEAK_LOGS");
  ContainsConcat(((a + b) + c), d, "CAPTURE_LEAK_LOGS");
  ContainsConcat((a + b), c, "CAPTURE_LEAK_LOGS");
  ContainsConcat(a, b, "CAPTURE_LEAK_LOGS");
  ContainsConcat(((((a + b) + c) + d) + e), f, "CAPTURE_LEAK_SESSION_RECORDING");
  ContainsConcat((((a + b) + c) + d), e, "CAPTURE_LEAK_SESSION_RECORDING");
  ContainsConcat(((a + b) + c), d, "CAPTURE_LEAK_SESSION_RECORDING");
  ContainsConcat((a + b), c, "CAPTURE_LEAK_SESSION_RECORDING");
  ContainsConcat(a, b, "CAPTURE_LEAK_SESSION_RECORDING");
  ContainsConcat(((((a + b) + c) + d) + e), f, "CAPTURE_LEAK_ANALYTICS");
  ContainsConcat((((a + b) + c) + d), e, "CAPTURE_LEAK_ANALYTICS");
  ContainsConcat(((a + b) + c), d, "CAPTURE_LEAK_ANALYTICS");
  ContainsConcat((a + b), c, "CAPTURE_LEAK_ANALYTICS");
  ContainsConcat(a, b, "CAPTURE_LEAK_ANALYTICS");
  ContainsConcat(((((a + b) + c) + d) + e), f, "PAN_STORAGE_DECLARED");
  ContainsConcat((((a + b) + c) + d), e, "PAN_STORAGE_DECLARED");
  ContainsConcat(((a + b) + c), d, "PAN_STORAGE_DECLARED");
  ContainsConcat((a + b), c, "PAN_STORAGE_DECLARED");
  ContainsConcat(a, b, "PAN_STORAGE_DECLARED");
  ContainsConcat(((((a + b) + c) + d) + e), f, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY");
  ContainsConcat((((a + b) + c) + d), e, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY");
  ContainsConcat(((a + b) + c), d, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY");
  ContainsConcat((a + b), c, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY");
  ContainsConcat(a, b, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY");
  ContainsConcat(((((a + b) + c) + d) + e), f, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH");
  ContainsConcat((((a + b) + c) + d), e, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH");
  ContainsConcat(((a + b) + c), d, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH");
  ContainsConcat((a + b), c, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH");
  ContainsConcat(a, b, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH");
}

lemma ProveWorksheet(input: RawInput)
  ensures forall l :: !(l in AllLeaks(CompsOf(input))) || contains(CdeOf(CompsOf(input)), l.component)
  ensures forall x :: !contains(TokenOf(CompsOf(input), CdeOf(CompsOf(input))), x) || contains(ConnectedOf(CompsOf(input), CdeOf(CompsOf(input))), x) || contains(SecurityOf(CompsOf(input), CdeOf(CompsOf(input))), x)
  ensures forall x :: !contains(ConflictsOf(CompsOf(input)), x) || contains(CdeOf(CompsOf(input)), x)
  ensures contains(WarningsOf(AllLeaks(CompsOf(input)), PanStorage(CompsOf(input)), ConflictsOf(CompsOf(input)), TokenOf(CompsOf(input), CdeOf(CompsOf(input)))), "CAPTURE_LEAK_LOGS") == hasChannel(AllLeaks(CompsOf(input)), "logs")
  ensures contains(WarningsOf(AllLeaks(CompsOf(input)), PanStorage(CompsOf(input)), ConflictsOf(CompsOf(input)), TokenOf(CompsOf(input), CdeOf(CompsOf(input)))), "CAPTURE_LEAK_SESSION_RECORDING") == hasChannel(AllLeaks(CompsOf(input)), "session_recording")
  ensures contains(WarningsOf(AllLeaks(CompsOf(input)), PanStorage(CompsOf(input)), ConflictsOf(CompsOf(input)), TokenOf(CompsOf(input), CdeOf(CompsOf(input)))), "CAPTURE_LEAK_ANALYTICS") == hasChannel(AllLeaks(CompsOf(input)), "analytics_capture")
  ensures contains(WarningsOf(AllLeaks(CompsOf(input)), PanStorage(CompsOf(input)), ConflictsOf(CompsOf(input)), TokenOf(CompsOf(input), CdeOf(CompsOf(input)))), "PAN_STORAGE_DECLARED") == (|PanStorage(CompsOf(input))| > 0)
  ensures contains(WarningsOf(AllLeaks(CompsOf(input)), PanStorage(CompsOf(input)), ConflictsOf(CompsOf(input)), TokenOf(CompsOf(input), CdeOf(CompsOf(input)))), "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY") == (|ConflictsOf(CompsOf(input))| > 0)
  ensures contains(WarningsOf(AllLeaks(CompsOf(input)), PanStorage(CompsOf(input)), ConflictsOf(CompsOf(input)), TokenOf(CompsOf(input), CdeOf(CompsOf(input)))), "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH") == (|TokenOf(CompsOf(input), CdeOf(CompsOf(input)))| > 0)
{
  var cs := CompsOf(input);
  var ls := AllLeaks(cs);
  var cde := CdeOf(cs);
  var pan := PanStorage(cs);
  var con := ConflictsOf(cs);
  var tok := TokenOf(cs, cde);
  AddLeakComponentsHas(ls, InitCde(cs));
  TokenPathPlaced(cs, cde);
  ConflictsInCde(cs);
  WarningsMatch(ls, pan, con, tok);
}

// ---- the worksheet decision ----

method TwinCompute(input: RawInput) returns (o: Out)
  ensures o.status == "refused" || !malformedOf(input)
  ensures o.status == "worksheet" || malformedOf(input)
  ensures o.warnings == ["INPUT_REFUSED"] || o.status == "worksheet"
  ensures o.status == "worksheet" || |o.cde| == 0
  ensures o.status == "worksheet" || |o.connected| == 0
  ensures o.status == "worksheet" || |o.security| == 0
  ensures o.status == "worksheet" || |o.unplaced| == 0
  ensures !o.seg
  ensures forall l :: !(l in o.leaks) || contains(o.cde, l.component)
  ensures forall x :: !contains(o.tokenPath, x) || contains(o.connected, x) || contains(o.security, x)
  ensures forall x :: !contains(o.conflicts, x) || contains(o.cde, x)
  ensures contains(o.warnings, "CAPTURE_LEAK_LOGS") == hasChannel(o.leaks, "logs")
  ensures contains(o.warnings, "CAPTURE_LEAK_SESSION_RECORDING") == hasChannel(o.leaks, "session_recording")
  ensures contains(o.warnings, "CAPTURE_LEAK_ANALYTICS") == hasChannel(o.leaks, "analytics_capture")
  ensures contains(o.warnings, "PAN_STORAGE_DECLARED") == (|o.pan| > 0)
  ensures contains(o.warnings, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY") == (|o.conflicts| > 0)
  ensures contains(o.warnings, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH") == (|o.tokenPath| > 0)
{
  var r := RefusalOf(input);
  if r.NoRefusal? {
    o := WorksheetResult(input);
    ProveWorksheet(input);
  } else {
    o := RefusalResult(r.reason, r.detail);
  }
}

method TwinComputeFull(input: RawInput) returns (o: Out)
{
  o := TwinCompute(input);
}

method AssertSpec(input: RawInput)
{
  var o := TwinCompute(input);
  assert o.status == "refused" || !malformedOf(input);
  assert o.status == "worksheet" || malformedOf(input);
  assert o.warnings == ["INPUT_REFUSED"] || o.status == "worksheet";
  assert o.status == "worksheet" || |o.cde| == 0;
  assert o.status == "worksheet" || |o.connected| == 0;
  assert o.status == "worksheet" || |o.security| == 0;
  assert o.status == "worksheet" || |o.unplaced| == 0;
  assert !o.seg;
  assert forall l :: !(l in o.leaks) || contains(o.cde, l.component);
  assert forall x :: !contains(o.tokenPath, x) || contains(o.connected, x) || contains(o.security, x);
  assert forall x :: !contains(o.conflicts, x) || contains(o.cde, x);
  assert contains(o.warnings, "CAPTURE_LEAK_LOGS") == hasChannel(o.leaks, "logs");
  assert contains(o.warnings, "CAPTURE_LEAK_SESSION_RECORDING") == hasChannel(o.leaks, "session_recording");
  assert contains(o.warnings, "CAPTURE_LEAK_ANALYTICS") == hasChannel(o.leaks, "analytics_capture");
  assert contains(o.warnings, "PAN_STORAGE_DECLARED") == (|o.pan| > 0);
  assert contains(o.warnings, "INPUT_CONFLICT_RAW_AND_TOKEN_ONLY") == (|o.conflicts| > 0);
  assert contains(o.warnings, "TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH") == (|o.tokenPath| > 0);
}

// ---- witnesses ----

lemma WitnessRawPanLog()
  ensures AllLeaks([Component("web", "frontend", true, false, false, true, false, false, false, [])])
        == [Leak("web", "logs", "declared_raw_pan_view")]
{
}

lemma WitnessAnalyticsCapture()
  ensures AllLeaks([Component("web", "frontend", true, false, false, false, false, false, false, []),
                    Component("tag", "analytics", false, false, false, false, false, false, false, ["web"])])
        == [Leak("tag", "analytics_capture", "captures_from:web")]
{
  var cs := [Component("web", "frontend", true, false, false, false, false, false, false, []),
             Component("tag", "analytics", false, false, false, false, false, false, false, ["web"])];
  assert compById(cs, "web") == cs[0];
  assert srcRaw(cs, "web");
  assert cs[1].caps == ["web"];
  assert ["web"][0] == "web";
  assert "captures_from:" + "web" == "captures_from:web";
  assert dedup(cs[1].caps) == ["web"];
  assert leaksOf(cs, cs[0]) == [];
  assert leaksFrom(cs, cs[1], []) == [];
  assert leaksFrom(cs, cs[1], ["web"]) == [Leak("tag", "analytics_capture", "captures_from:web")];
  assert leaksOf(cs, cs[1]) == [Leak("tag", "analytics_capture", "captures_from:web")];
  assert allLeaksAcc(cs, []) == [];
  assert allLeaksAcc(cs, cs[1..]) == leaksOf(cs, cs[1]) + allLeaksAcc(cs, []);
  assert allLeaksAcc(cs, cs) == leaksOf(cs, cs[0]) + allLeaksAcc(cs, cs[1..]);
  assert AllLeaks(cs) == leaksOf(cs, cs[0]) + leaksOf(cs, cs[1]);
}

lemma WitnessCaptureStore()
  ensures AllLeaks([Component("web", "frontend", true, false, false, false, false, false, false, []),
                    Component("vault", "backend", false, false, true, false, false, false, false, ["web"])])
        == [Leak("vault", "storage", "captures_from:web")]
  ensures PanStorage([Component("web", "frontend", true, false, false, false, false, false, false, []),
                      Component("vault", "backend", false, false, true, false, false, false, false, ["web"])]) == ["vault"]
  ensures CdeOf([Component("web", "frontend", true, false, false, false, false, false, false, []),
                 Component("vault", "backend", false, false, true, false, false, false, false, ["web"])]) == ["web", "vault"]
{
  var cs := [Component("web", "frontend", true, false, false, false, false, false, false, []),
             Component("vault", "backend", false, false, true, false, false, false, false, ["web"])];
  assert compById(cs, "web") == cs[0];
  assert srcRaw(cs, "web");
  assert ["web"][0] == "web";
  assert "captures_from:" + "web" == "captures_from:web";
  assert dedup(cs[1].caps) == ["web"];
  assert leaksOf(cs, cs[0]) == [];
  assert leaksFrom(cs, cs[1], []) == [];
  assert leaksFrom(cs, cs[1], ["web"]) == [Leak("vault", "storage", "captures_from:web")];
  assert leaksOf(cs, cs[1]) == [Leak("vault", "storage", "captures_from:web")];
  assert allLeaksAcc(cs, []) == [];
  assert allLeaksAcc(cs, cs[1..]) == leaksOf(cs, cs[1]) + allLeaksAcc(cs, []);
  assert allLeaksAcc(cs, cs) == leaksOf(cs, cs[0]) + allLeaksAcc(cs, cs[1..]);
  assert AllLeaks(cs) == [Leak("vault", "storage", "captures_from:web")];
  assert InitCde(cs) == ["web"];
  assert addLeakComponents(AllLeaks(cs), InitCde(cs)) == ["web", "vault"];
  assert panOne(cs, cs[0], []) == [];
  assert panOne(cs, cs[1], []) == ["vault"];
  assert PanStorage(cs) == ["vault"];
}

lemma WitnessConflictAndToken()
  ensures ConflictsOf([Component("web", "frontend", true, true, false, false, false, false, false, [])]) == ["web"]
  ensures TokenOf([Component("api", "backend", false, true, false, false, false, true, false, [])], ["psp"]) == ["api"]
  ensures WarningsOf([], [], [], ["api"]) == ["TOKEN_ONLY_COMPONENT_WITH_DECLARED_PATH"]
{
}

lemma WitnessRefusalEmpty()
  ensures RefusalOf(RawInput(true, [])) == Refusal("components_missing", "components must be a non-empty array")
{
}

lemma WitnessValidInput()
  ensures !malformedOf(RawInput(true, [RawComp("0", false, true, "web", "frontend", [0, 0, 0, 0, 0, 0, 0], 0, [], [])]))
{
}
