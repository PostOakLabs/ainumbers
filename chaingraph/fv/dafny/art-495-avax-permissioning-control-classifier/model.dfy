// Model of the subnet-EVM permissioning control classifier: five precompile
// controls and validator-set membership are each classified as protocol enforced,
// application enforced, absent or needing judgment, and the gap register,
// judgment list and counts are built from those.
//
// The raw parameter object is tagged by value kind. A validator manager mode with
// its own conversion members is outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c == '\U{B}' || c == '\U{C}' || c == '\r' || c == ' ' || c == '\U{A0}' || c == '\U{1680}' ||
  '\U{2000}' <= c <= '\U{200A}' || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimEnd(TrimStart(s))
}

const AC_UNSET: int := 0
const AC_YES: int := 1
const AC_NO: int := 2

const ST_P: seq<char> := "protocol_enforced"
const ST_A: seq<char> := "application_enforced"
const ST_Z: seq<char> := "absent"
const ST_J: seq<char> := "judgment_required"

predicate {:opaque} IsStatus(s: seq<char>) {
  s == ST_P || s == ST_A || s == ST_Z || s == ST_J
}

function {:opaque} classifyPrecompile(pa: int, ac: int): seq<char> {
  if pa == AC_UNSET then ST_J
  else if pa == AC_YES then ST_P
  else if ac == AC_YES then ST_A
  else if ac == AC_NO then ST_Z
  else ST_J
}

function {:opaque} classifyValidator(mode: seq<char>, ac: int): seq<char> {
  if mode == "poa" || mode == "pos" || mode == "managed" then ST_A
  else if mode == "none" then (if ac == AC_YES then ST_A else ST_Z)
  else ST_J
}

function {:opaque} CountStatus(ss: seq<seq<char>>, t: seq<char>, i: int): int
  decreases |ss| - i
{
  if i < 0 || i >= |ss| then 0
  else (if ss[i] == t then 1 else 0) + CountStatus(ss, t, i + 1)
}

function FilterIds(ss: seq<seq<char>>, t: seq<char>, i: int): seq<int>
  decreases |ss| - i
{
  if i < 0 || i >= |ss| then []
  else (if ss[i] == t then [i] else []) + FilterIds(ss, t, i + 1)
}

lemma ClassPreStatus(pa: int, ac: int)
  ensures IsStatus(classifyPrecompile(pa, ac))
{
  reveal classifyPrecompile();
  reveal IsStatus();
}

lemma ClassValStatus(mode: seq<char>, ac: int)
  ensures IsStatus(classifyValidator(mode, ac))
{
  reveal classifyValidator();
  reveal IsStatus();
}

lemma CountNonneg(ss: seq<seq<char>>, t: seq<char>, i: int)
  requires 0 <= i <= |ss|
  ensures 0 <= CountStatus(ss, t, i)
  decreases |ss| - i
{
  reveal CountStatus();
  if i < |ss| {
    CountNonneg(ss, t, i + 1);
  }
}

lemma CountLeLen(ss: seq<seq<char>>, t: seq<char>, i: int)
  requires 0 <= i <= |ss|
  ensures CountStatus(ss, t, i) <= |ss| - i
  decreases |ss| - i
{
  reveal CountStatus();
  if i < |ss| {
    CountLeLen(ss, t, i + 1);
  }
}

lemma FilterLen(ss: seq<seq<char>>, t: seq<char>, i: int)
  requires 0 <= i <= |ss|
  ensures |FilterIds(ss, t, i)| == CountStatus(ss, t, i)
  decreases |ss| - i
{
  reveal CountStatus();
  if i < |ss| {
    FilterLen(ss, t, i + 1);
  }
}

lemma CountPartitionAux(ss: seq<seq<char>>, i: int)
  requires 0 <= i <= |ss|
  requires forall j | 0 <= j < |ss| :: IsStatus(ss[j])
  ensures CountStatus(ss, ST_P, i) + CountStatus(ss, ST_A, i) + CountStatus(ss, ST_Z, i) + CountStatus(ss, ST_J, i) == |ss| - i
  decreases |ss| - i
{
  reveal CountStatus();
  reveal IsStatus();
  if i < |ss| {
    CountPartitionAux(ss, i + 1);
    assert IsStatus(ss[i]);
  }
}

lemma CountPartition(ss: seq<seq<char>>)
  requires forall j | 0 <= j < |ss| :: IsStatus(ss[j])
  ensures CountStatus(ss, ST_P, 0) + CountStatus(ss, ST_A, 0) + CountStatus(ss, ST_Z, 0) + CountStatus(ss, ST_J, 0) == |ss|
{
  CountPartitionAux(ss, 0);
}

datatype Entry5 = E(id: seq<char>, key: seq<char>, name: seq<char>)

const E0: Entry5 := E("transaction_permissioning", "txallowlist", "Transaction submission (TX AllowList)")
const E1: Entry5 := E("contract_deployment_permissioning", "deployerallowlist", "Contract deployment (Contract Deployer AllowList)")
const E2: Entry5 := E("native_asset_issuance_control", "nativeminter", "Native asset issuance (Native Minter)")
const E3: Entry5 := E("fee_policy_control", "feemanager", "Fee policy (Fee Manager)")
const E4: Entry5 := E("reward_distribution_control", "rewardmanager", "Reward distribution (Reward Manager)")

function {:opaque} PreState(pp: J, key: seq<char>): int
{
  var a := Get(Get(Get(pp, "precompiles"), key), "activated");
  if a == JBool(true) then AC_YES else if a == JBool(false) then AC_NO else AC_UNSET
}

function {:opaque} AppState(pp: J, id: seq<char>): int
{
  var a := Get(Get(pp, "application_controls"), id);
  if a == JBool(true) then AC_YES else if a == JBool(false) then AC_NO else AC_UNSET
}

function Pa0(pp: J): int { PreState(pp, E0.key) }
function Ac0(pp: J): int { AppState(pp, E0.id) }
function Pa1(pp: J): int { PreState(pp, E1.key) }
function Ac1(pp: J): int { AppState(pp, E1.id) }
function Pa2(pp: J): int { PreState(pp, E2.key) }
function Ac2(pp: J): int { AppState(pp, E2.id) }
function Pa3(pp: J): int { PreState(pp, E3.key) }
function Ac3(pp: J): int { AppState(pp, E3.id) }
function Pa4(pp: J): int { PreState(pp, E4.key) }
function Ac4(pp: J): int { AppState(pp, E4.id) }
function Ac5(pp: J): int { AppState(pp, "validator_set_membership_control") }

function {:opaque} Mode(pp: J): seq<char> { Lower(Trim(Elem(Get(pp, "validator_manager_mode")))) }

predicate InDomain(pp: J) { Converts(Get(pp, "validator_manager_mode")) }

datatype Key = NoKey | SomeKey(name: seq<char>)

datatype Control =
  | Decided(id: seq<char>, name: seq<char>, key: Key, status: seq<char>, basis: seq<char>)
  | Judged(id: seq<char>, name: seq<char>, key: Key, status: seq<char>, undetermined: seq<char>, resolvingInput: seq<char>, decidedBy: seq<char>)

function {:opaque} Render(e: Entry5, status: seq<char>): Control
{
  if status == ST_P then Decided(e.id, e.name, SomeKey(e.key), status, "precompile_active_in_genesis")
  else if status == ST_A then Decided(e.id, e.name, SomeKey(e.key), status, "app_level_control_declared")
  else if status == ST_Z then Decided(e.id, e.name, SomeKey(e.key), status, "precompile_inactive_no_app_control")
  else Judged(e.id, e.name, SomeKey(e.key), status, "", "", "")
}

function {:opaque} Judgment(e: Entry5, pa: int): Control
{
  if pa == AC_UNSET then
    Judged(e.id, e.name, SomeKey(e.key), ST_J,
      "activation state of precompile '" + e.key + "' for control '" + e.id + "'",
      "precompiles." + e.key + ".activated (boolean, transcribed from genesis)",
      "the L1 operator supplying the genesis configuration")
  else
    Judged(e.id, e.name, SomeKey(e.key), ST_J,
      "whether an application-level control substitutes for the inactive '" + e.key + "' precompile",
      "application_controls." + e.id + " (boolean)",
      "the L1 operator or its ITGC reviewer")
}

function {:opaque} Precompile(e: Entry5, pa: int, ac: int): Control
{
  var st := classifyPrecompile(pa, ac);
  if st == ST_J then Judgment(e, pa) else Render(e, st)
}

function {:opaque} Validator(mode: seq<char>, ac: int): Control
{
  var id := "validator_set_membership_control";
  var name := "Validator set membership (validator-manager contract, ACP-77)";
  var st := classifyValidator(mode, ac);
  if st == ST_J then
    Judged(id, name, NoKey, st, "which validator-manager mode (poa / pos / managed / none) governs this L1",
      "validator_manager_mode (string: \"poa\" | \"pos\" | \"managed\" | \"none\")",
      "the L1 operator supplying the genesis and validator-manager deployment record")
  else Decided(id, name, NoKey, st,
    if mode != "none" then "validator_manager_mode_" + mode
    else if st == ST_A then "app_level_control_declared"
    else "no_validator_manager_no_app_control")
}

datatype GapRow = GapRow(id: seq<char>, name: seq<char>, reason: seq<char>)

datatype JudgRow = JudgRow(id: seq<char>, name: seq<char>, undetermined: seq<char>, resolvingInput: seq<char>, decidedBy: seq<char>)

function {:opaque} GapRows(cs: seq<Control>): seq<GapRow>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if cs[0].Decided? && cs[0].status == ST_Z then [GapRow(cs[0].id, cs[0].name, cs[0].basis)] else []) + GapRows(cs[1..])
}

function {:opaque} JudgRows(cs: seq<Control>): seq<JudgRow>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if cs[0].Judged? then [JudgRow(cs[0].id, cs[0].name, cs[0].undetermined, cs[0].resolvingInput, cs[0].decidedBy)] else []) + JudgRows(cs[1..])
}

datatype Out = Out(
  c0: Control, c1: Control, c2: Control, c3: Control, c4: Control, c5: Control,
  ceval: int, pcount: int, acount: int, scount: int, jcount: int,
  gaps: seq<GapRow>, judgs: seq<JudgRow>
)

function Controls(o: Out): seq<Control> { [o.c0, o.c1, o.c2, o.c3, o.c4, o.c5] }

function Statuses(o: Out): seq<seq<char>> { [o.c0.status, o.c1.status, o.c2.status, o.c3.status, o.c4.status, o.c5.status] }

lemma PrecompileShape(e: Entry5, pa: int, ac: int)
  ensures Precompile(e, pa, ac).status == classifyPrecompile(pa, ac)
  ensures pa == AC_UNSET ==> Precompile(e, pa, ac).status == ST_J
  ensures pa == AC_YES ==> Precompile(e, pa, ac).status == ST_P
  ensures pa == AC_NO && ac == AC_YES ==> Precompile(e, pa, ac).status == ST_A
  ensures pa == AC_NO && ac == AC_NO ==> Precompile(e, pa, ac).status == ST_Z
  ensures pa == AC_NO && ac == AC_UNSET ==> Precompile(e, pa, ac).status == ST_J
  ensures Precompile(e, pa, ac).Judged? <==> Precompile(e, pa, ac).status == ST_J
  ensures Precompile(e, pa, ac) == (if Precompile(e, pa, ac).status == ST_J then Judgment(e, pa) else Render(e, Precompile(e, pa, ac).status))
{
  reveal Precompile();
  reveal classifyPrecompile();
  reveal Render();
  reveal Judgment();
}

lemma ValidatorShape(mode: seq<char>, ac: int)
  ensures Validator(mode, ac).status == classifyValidator(mode, ac)
  ensures (mode == "poa" || mode == "pos" || mode == "managed") ==> Validator(mode, ac).status == ST_A
  ensures mode == "none" && ac == AC_YES ==> Validator(mode, ac).status == ST_A
  ensures mode == "none" && ac != AC_YES ==> Validator(mode, ac).status == ST_Z
  ensures mode != "poa" && mode != "pos" && mode != "managed" && mode != "none" ==> Validator(mode, ac).status == ST_J
  ensures Validator(mode, ac).Judged? <==> Validator(mode, ac).status == ST_J
{
  reveal Validator();
  reveal classifyValidator();
}

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures (Pa0(pp) == AC_UNSET ==> o.c0.status == ST_J) && (Pa1(pp) == AC_UNSET ==> o.c1.status == ST_J) && (Pa2(pp) == AC_UNSET ==> o.c2.status == ST_J) && (Pa3(pp) == AC_UNSET ==> o.c3.status == ST_J) && (Pa4(pp) == AC_UNSET ==> o.c4.status == ST_J)
  // SPEC S2
  ensures (Pa0(pp) == AC_YES ==> o.c0.status == ST_P) && (Pa1(pp) == AC_YES ==> o.c1.status == ST_P) && (Pa2(pp) == AC_YES ==> o.c2.status == ST_P) && (Pa3(pp) == AC_YES ==> o.c3.status == ST_P) && (Pa4(pp) == AC_YES ==> o.c4.status == ST_P)
  // SPEC S3
  ensures (Pa0(pp) == AC_NO && Ac0(pp) == AC_YES ==> o.c0.status == ST_A) && (Pa1(pp) == AC_NO && Ac1(pp) == AC_YES ==> o.c1.status == ST_A) && (Pa2(pp) == AC_NO && Ac2(pp) == AC_YES ==> o.c2.status == ST_A) && (Pa3(pp) == AC_NO && Ac3(pp) == AC_YES ==> o.c3.status == ST_A) && (Pa4(pp) == AC_NO && Ac4(pp) == AC_YES ==> o.c4.status == ST_A)
  // SPEC S4
  ensures (Pa0(pp) == AC_NO && Ac0(pp) == AC_NO ==> o.c0.status == ST_Z) && (Pa1(pp) == AC_NO && Ac1(pp) == AC_NO ==> o.c1.status == ST_Z) && (Pa2(pp) == AC_NO && Ac2(pp) == AC_NO ==> o.c2.status == ST_Z) && (Pa3(pp) == AC_NO && Ac3(pp) == AC_NO ==> o.c3.status == ST_Z) && (Pa4(pp) == AC_NO && Ac4(pp) == AC_NO ==> o.c4.status == ST_Z)
  // SPEC S5
  ensures (Pa0(pp) == AC_NO && Ac0(pp) == AC_UNSET ==> o.c0.status == ST_J) && (Pa1(pp) == AC_NO && Ac1(pp) == AC_UNSET ==> o.c1.status == ST_J) && (Pa2(pp) == AC_NO && Ac2(pp) == AC_UNSET ==> o.c2.status == ST_J) && (Pa3(pp) == AC_NO && Ac3(pp) == AC_UNSET ==> o.c3.status == ST_J) && (Pa4(pp) == AC_NO && Ac4(pp) == AC_UNSET ==> o.c4.status == ST_J)
  // SPEC S6
  ensures (Mode(pp) == "poa" || Mode(pp) == "pos" || Mode(pp) == "managed") ==> o.c5.status == ST_A
  // SPEC S7
  ensures Mode(pp) == "none" && Ac5(pp) == AC_YES ==> o.c5.status == ST_A
  // SPEC S8
  ensures Mode(pp) == "none" && Ac5(pp) != AC_YES ==> o.c5.status == ST_Z
  // SPEC S9
  ensures Mode(pp) != "poa" && Mode(pp) != "pos" && Mode(pp) != "managed" && Mode(pp) != "none" ==> o.c5.status == ST_J
  // SPEC S10
  ensures o.ceval == 6
  // SPEC S11
  ensures 0 <= o.pcount && o.pcount <= 6
  // SPEC S12
  ensures 0 <= o.acount && o.acount <= 6
  // SPEC S13
  ensures 0 <= o.scount && o.scount <= 6
  // SPEC S14
  ensures 0 <= o.jcount && o.jcount <= 6
  // SPEC S15
  ensures o.pcount + o.acount + o.scount + o.jcount == 6
  // SPEC S16
  ensures |o.gaps| == o.scount
  // SPEC S17
  ensures |o.judgs| == o.jcount
  // SPEC S18
  ensures (o.c0.status == ST_P || o.c0.status == ST_A || o.c0.status == ST_Z || o.c0.status == ST_J) && (o.c1.status == ST_P || o.c1.status == ST_A || o.c1.status == ST_Z || o.c1.status == ST_J) && (o.c2.status == ST_P || o.c2.status == ST_A || o.c2.status == ST_Z || o.c2.status == ST_J) && (o.c3.status == ST_P || o.c3.status == ST_A || o.c3.status == ST_Z || o.c3.status == ST_J) && (o.c4.status == ST_P || o.c4.status == ST_A || o.c4.status == ST_Z || o.c4.status == ST_J) && (o.c5.status == ST_P || o.c5.status == ST_A || o.c5.status == ST_Z || o.c5.status == ST_J)
  ensures o.c0 == (if o.c0.status == ST_J then Judgment(E0, Pa0(pp)) else Render(E0, o.c0.status))
  ensures o.c1 == (if o.c1.status == ST_J then Judgment(E1, Pa1(pp)) else Render(E1, o.c1.status))
  ensures o.c2 == (if o.c2.status == ST_J then Judgment(E2, Pa2(pp)) else Render(E2, o.c2.status))
  ensures o.c3 == (if o.c3.status == ST_J then Judgment(E3, Pa3(pp)) else Render(E3, o.c3.status))
  ensures o.c4 == (if o.c4.status == ST_J then Judgment(E4, Pa4(pp)) else Render(E4, o.c4.status))
  ensures o.c5 == Validator(Mode(pp), Ac5(pp))
  ensures o.pcount == CountStatus(Statuses(o), ST_P, 0)
  ensures o.acount == CountStatus(Statuses(o), ST_A, 0)
  ensures o.gaps == GapRows(Controls(o))
  ensures o.judgs == JudgRows(Controls(o))
{
  reveal IsStatus();
  var c0 := Precompile(E0, Pa0(pp), Ac0(pp));
  ClassPreStatus(Pa0(pp), Ac0(pp));
  PrecompileShape(E0, Pa0(pp), Ac0(pp));
  var c1 := Precompile(E1, Pa1(pp), Ac1(pp));
  ClassPreStatus(Pa1(pp), Ac1(pp));
  PrecompileShape(E1, Pa1(pp), Ac1(pp));
  var c2 := Precompile(E2, Pa2(pp), Ac2(pp));
  ClassPreStatus(Pa2(pp), Ac2(pp));
  PrecompileShape(E2, Pa2(pp), Ac2(pp));
  var c3 := Precompile(E3, Pa3(pp), Ac3(pp));
  ClassPreStatus(Pa3(pp), Ac3(pp));
  PrecompileShape(E3, Pa3(pp), Ac3(pp));
  var c4 := Precompile(E4, Pa4(pp), Ac4(pp));
  ClassPreStatus(Pa4(pp), Ac4(pp));
  PrecompileShape(E4, Pa4(pp), Ac4(pp));
  var c5 := Validator(Mode(pp), Ac5(pp));
  ClassValStatus(Mode(pp), Ac5(pp));
  ValidatorShape(Mode(pp), Ac5(pp));
  var cs := [c0, c1, c2, c3, c4, c5];
  assert forall k :: 0 <= k < 6 ==> (cs[k].Judged? <==> cs[k].status == ST_J);
  var ss: seq<seq<char>> := [c0.status, c1.status, c2.status, c3.status, c4.status, c5.status];
  CountNonneg(ss, ST_P, 0);
  CountNonneg(ss, ST_A, 0);
  CountNonneg(ss, ST_Z, 0);
  CountNonneg(ss, ST_J, 0);
  CountLeLen(ss, ST_P, 0);
  CountLeLen(ss, ST_A, 0);
  CountLeLen(ss, ST_Z, 0);
  CountLeLen(ss, ST_J, 0);
  CountPartition(ss);
  GapLen(cs, ss, 0);
  JudgLen(cs, ss, 0);
  o := Out(c0, c1, c2, c3, c4, c5, 6,
           CountStatus(ss, ST_P, 0), CountStatus(ss, ST_A, 0),
           CountStatus(ss, ST_Z, 0), CountStatus(ss, ST_J, 0),
           GapRows(cs), JudgRows(cs));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

lemma GapLen(cs: seq<Control>, ss: seq<seq<char>>, i: int)
  requires 0 <= i <= |cs| && |ss| == |cs|
  requires forall k :: 0 <= k < |cs| ==> ss[k] == cs[k].status && (cs[k].Judged? <==> cs[k].status == ST_J)
  ensures |GapRows(cs[i..])| == CountStatus(ss, ST_Z, i)
  decreases |cs| - i
{
  reveal CountStatus();
  reveal GapRows();
  if i < |cs| {
    assert cs[i..][1..] == cs[i + 1..];
    assert cs[i..][0] == cs[i];
    GapLen(cs, ss, i + 1);
  }
  assert cs[0..] == cs;
}

lemma JudgLen(cs: seq<Control>, ss: seq<seq<char>>, i: int)
  requires 0 <= i <= |cs| && |ss| == |cs|
  requires forall k :: 0 <= k < |cs| ==> ss[k] == cs[k].status && (cs[k].Judged? <==> cs[k].status == ST_J)
  ensures |JudgRows(cs[i..])| == CountStatus(ss, ST_J, i)
  decreases |cs| - i
{
  reveal CountStatus();
  reveal JudgRows();
  if i < |cs| {
    assert cs[i..][1..] == cs[i + 1..];
    assert cs[i..][0] == cs[i];
    JudgLen(cs, ss, i + 1);
  }
  assert cs[0..] == cs;
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert (Pa0(pp) == AC_UNSET ==> o.c0.status == ST_J) && (Pa1(pp) == AC_UNSET ==> o.c1.status == ST_J) && (Pa2(pp) == AC_UNSET ==> o.c2.status == ST_J) && (Pa3(pp) == AC_UNSET ==> o.c3.status == ST_J) && (Pa4(pp) == AC_UNSET ==> o.c4.status == ST_J);
  assert (Pa0(pp) == AC_YES ==> o.c0.status == ST_P) && (Pa1(pp) == AC_YES ==> o.c1.status == ST_P) && (Pa2(pp) == AC_YES ==> o.c2.status == ST_P) && (Pa3(pp) == AC_YES ==> o.c3.status == ST_P) && (Pa4(pp) == AC_YES ==> o.c4.status == ST_P);
  assert (Pa0(pp) == AC_NO && Ac0(pp) == AC_YES ==> o.c0.status == ST_A) && (Pa1(pp) == AC_NO && Ac1(pp) == AC_YES ==> o.c1.status == ST_A) && (Pa2(pp) == AC_NO && Ac2(pp) == AC_YES ==> o.c2.status == ST_A) && (Pa3(pp) == AC_NO && Ac3(pp) == AC_YES ==> o.c3.status == ST_A) && (Pa4(pp) == AC_NO && Ac4(pp) == AC_YES ==> o.c4.status == ST_A);
  assert (Pa0(pp) == AC_NO && Ac0(pp) == AC_NO ==> o.c0.status == ST_Z) && (Pa1(pp) == AC_NO && Ac1(pp) == AC_NO ==> o.c1.status == ST_Z) && (Pa2(pp) == AC_NO && Ac2(pp) == AC_NO ==> o.c2.status == ST_Z) && (Pa3(pp) == AC_NO && Ac3(pp) == AC_NO ==> o.c3.status == ST_Z) && (Pa4(pp) == AC_NO && Ac4(pp) == AC_NO ==> o.c4.status == ST_Z);
  assert (Pa0(pp) == AC_NO && Ac0(pp) == AC_UNSET ==> o.c0.status == ST_J) && (Pa1(pp) == AC_NO && Ac1(pp) == AC_UNSET ==> o.c1.status == ST_J) && (Pa2(pp) == AC_NO && Ac2(pp) == AC_UNSET ==> o.c2.status == ST_J) && (Pa3(pp) == AC_NO && Ac3(pp) == AC_UNSET ==> o.c3.status == ST_J) && (Pa4(pp) == AC_NO && Ac4(pp) == AC_UNSET ==> o.c4.status == ST_J);
  assert (Mode(pp) == "poa" || Mode(pp) == "pos" || Mode(pp) == "managed") ==> o.c5.status == ST_A;
  assert Mode(pp) == "none" && Ac5(pp) == AC_YES ==> o.c5.status == ST_A;
  assert Mode(pp) == "none" && Ac5(pp) != AC_YES ==> o.c5.status == ST_Z;
  assert Mode(pp) != "poa" && Mode(pp) != "pos" && Mode(pp) != "managed" && Mode(pp) != "none" ==> o.c5.status == ST_J;
  assert o.ceval == 6;
  assert 0 <= o.pcount && o.pcount <= 6;
  assert 0 <= o.acount && o.acount <= 6;
  assert 0 <= o.scount && o.scount <= 6;
  assert 0 <= o.jcount && o.jcount <= 6;
  assert o.pcount + o.acount + o.scount + o.jcount == 6;
  assert |o.gaps| == o.scount;
  assert |o.judgs| == o.jcount;
  assert (o.c0.status == ST_P || o.c0.status == ST_A || o.c0.status == ST_Z || o.c0.status == ST_J) && (o.c1.status == ST_P || o.c1.status == ST_A || o.c1.status == ST_Z || o.c1.status == ST_J) && (o.c2.status == ST_P || o.c2.status == ST_A || o.c2.status == ST_Z || o.c2.status == ST_J) && (o.c3.status == ST_P || o.c3.status == ST_A || o.c3.status == ST_Z || o.c3.status == ST_J) && (o.c4.status == ST_P || o.c4.status == ST_A || o.c4.status == ST_Z || o.c4.status == ST_J) && (o.c5.status == ST_P || o.c5.status == ST_A || o.c5.status == ST_Z || o.c5.status == ST_J);
  assert o.c0 == (if o.c0.status == ST_J then Judgment(E0, Pa0(pp)) else Render(E0, o.c0.status));
  assert o.c1 == (if o.c1.status == ST_J then Judgment(E1, Pa1(pp)) else Render(E1, o.c1.status));
  assert o.c2 == (if o.c2.status == ST_J then Judgment(E2, Pa2(pp)) else Render(E2, o.c2.status));
  assert o.c3 == (if o.c3.status == ST_J then Judgment(E3, Pa3(pp)) else Render(E3, o.c3.status));
  assert o.c4 == (if o.c4.status == ST_J then Judgment(E4, Pa4(pp)) else Render(E4, o.c4.status));
  assert o.c5 == Validator(Mode(pp), Ac5(pp));
  assert o.pcount == CountStatus(Statuses(o), ST_P, 0);
  assert o.acount == CountStatus(Statuses(o), ST_A, 0);
  assert o.gaps == GapRows(Controls(o));
  assert o.judgs == JudgRows(Controls(o));
}
