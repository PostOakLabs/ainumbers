// Model of the task lifecycle validator: each transition must be a legal move from its
// state; illegal rows are listed in order with the values as supplied. No reals.
// Input values are tagged by JavaScript type; a fractional number carries its text form.

// ---- state table ----------------------------------------------------------

const WORKING: seq<char> := "working"
const INPUT_REQUIRED: seq<char> := "input_required"
const COMPLETED: seq<char> := "completed"
const FAILED: seq<char> := "failed"
const CANCELLED: seq<char> := "cancelled"

function IsState(s: seq<char>): bool
{
  s == WORKING || s == INPUT_REQUIRED || s == COMPLETED || s == FAILED || s == CANCELLED
}

function Targets(s: seq<char>): seq<seq<char>>
{
  if s == WORKING then [WORKING, INPUT_REQUIRED, COMPLETED, FAILED, CANCELLED]
  else if s == INPUT_REQUIRED then [WORKING, CANCELLED, FAILED]
  else []
}

// ---- tagged JSON values ---------------------------------------------------

datatype Field = Field(key: seq<char>, value: J)

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JInt(n: int)
  | JFrac(text: seq<char>)
  | JStr(s: seq<char>)
  | JObj(fields: seq<Field>)
  | JArr(items: seq<J>)

datatype OptStr = NoStr | Str(s: seq<char>)

function Truthy(j: J): bool
{
  match j
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JInt(n) => n != 0
  case JFrac(_) => true
  case JStr(s) => |s| > 0
  case JObj(_) => true
  case JArr(_) => true
}

function GetField(fields: seq<Field>, key: seq<char>): J
  decreases |fields|
{
  if |fields| == 0 then JUndef
  else if fields[0].key == key then fields[0].value
  else GetField(fields[1..], key)
}

// JS property read: only a plain object has a `.from` / `.to` property here.
function Get(j: J, key: seq<char>): J
{
  match j
  case JObj(fields) => GetField(fields, key)
  case _ => JUndef
}

// `t && t.from` and `t && t.to`: a falsy t is echoed unchanged.
function FromJ(t: J): J { if Truthy(t) then Get(t, "from") else t }
function ToJ(t: J): J { if Truthy(t) then Get(t, "to") else t }

// LEGAL[fromKey] is defined only when the property key is a state name.
// JS turns a one-element array into the text of its element, at any depth.
function KeyState(j: J): OptStr
  decreases j
{
  match j
  case JStr(s) => if IsState(s) then Str(s) else NoStr
  case JArr(items) => if |items| == 1 then KeyState(items[0]) else NoStr
  case _ => NoStr
}

// `!allowed || !allowed.includes(t && t.to)`: the includes test is a strict
// string equality, so only an exact JStr from the row's target list passes.
function LegalPair(t: J): bool
{
  if !Truthy(t) then false
  else
    match KeyState(Get(t, "from")) {
      case NoStr => false
      case Str(s) => match Get(t, "to") {
        case JStr(u) => u in Targets(s)
        case _ => false
      }
    }
}

// ---- ordered illegal-row scan ---------------------------------------------

datatype Illegal = Illegal(index: int, from: J, to: J)

function IllegalFrom(trs: seq<J>, i: int): seq<Illegal>
  requires 0 <= i <= |trs|
  decreases |trs| - i
{
  if i == |trs| then []
  else if LegalPair(trs[i]) then IllegalFrom(trs, i + 1)
  else [Illegal(i, FromJ(trs[i]), ToJ(trs[i]))] + IllegalFrom(trs, i + 1)
}

lemma IllegalFromSound(trs: seq<J>, i: int)
  requires 0 <= i <= |trs|
  decreases |trs| - i
  ensures forall k :: 0 <= k < |IllegalFrom(trs, i)| ==>
    IllegalFrom(trs, i)[k].index >= i &&
    IllegalFrom(trs, i)[k].index < |trs| &&
    !LegalPair(trs[IllegalFrom(trs, i)[k].index]) &&
    IllegalFrom(trs, i)[k].from == FromJ(trs[IllegalFrom(trs, i)[k].index]) &&
    IllegalFrom(trs, i)[k].to == ToJ(trs[IllegalFrom(trs, i)[k].index])
{
  if i < |trs| {
    IllegalFromSound(trs, i + 1);
  }
}

lemma IllegalFromComplete(trs: seq<J>, i: int)
  requires 0 <= i <= |trs|
  decreases |trs| - i
  ensures forall k :: i <= k < |trs| && !LegalPair(trs[k]) ==>
    exists m :: 0 <= m < |IllegalFrom(trs, i)| && IllegalFrom(trs, i)[m].index == k
{
  if i < |trs| {
    IllegalFromComplete(trs, i + 1);
    if LegalPair(trs[i]) {
      assert IllegalFrom(trs, i) == IllegalFrom(trs, i + 1);
    } else {
      assert IllegalFrom(trs, i) == [Illegal(i, FromJ(trs[i]), ToJ(trs[i]))] + IllegalFrom(trs, i + 1);
      assert 0 < |IllegalFrom(trs, i)|;
      assert IllegalFrom(trs, i)[0].index == i;
      assert forall m' {:trigger IllegalFrom(trs, i + 1)[m']} ::
        0 <= m' < |IllegalFrom(trs, i + 1)| ==>
        IllegalFrom(trs, i)[m' + 1] == IllegalFrom(trs, i + 1)[m'];
    }
  }
}

// ---- output record --------------------------------------------------------

datatype Out = Out(
  lifecycle_valid: bool,
  transition_count: int,
  illegal_transitions: seq<Illegal>
)

// ---- full-input layer -----------------------------------------------------

datatype RawInput = RawInput(transitionsIsArray: bool, transitions: seq<J>)

function Effective(ri: RawInput): seq<J>
{
  if ri.transitionsIsArray then ri.transitions else []
}

method TwinCompute(ri: RawInput) returns (o: Out)
  ensures o.transition_count == |Effective(ri)|
  ensures o.illegal_transitions == IllegalFrom(Effective(ri), 0)
  ensures o.lifecycle_valid == (|Effective(ri)| > 0 && |o.illegal_transitions| == 0)
  ensures forall k :: 0 <= k < |o.illegal_transitions| ==> 0 <= o.illegal_transitions[k].index < |Effective(ri)| && !LegalPair(Effective(ri)[o.illegal_transitions[k].index])
  ensures forall k :: 0 <= k < |Effective(ri)| && !LegalPair(Effective(ri)[k]) ==> exists m :: 0 <= m < |o.illegal_transitions| && o.illegal_transitions[m].index == k
{
  var trs := Effective(ri);
  IllegalFromSound(trs, 0);
  IllegalFromComplete(trs, 0);
  var illegal := IllegalFrom(trs, 0);
  o := Out(|trs| > 0 && |illegal| == 0, |trs|, illegal);
}

method TwinComputeFull(ri: RawInput) returns (o: Out)
{
  o := TwinCompute(ri);
}

method AssertSpec(ri: RawInput)
{
  var o := TwinCompute(ri);
  assert o.transition_count == |Effective(ri)|;
  assert o.illegal_transitions == IllegalFrom(Effective(ri), 0);
  assert o.lifecycle_valid == (|Effective(ri)| > 0 && |o.illegal_transitions| == 0);
  assert forall k :: 0 <= k < |o.illegal_transitions| ==> 0 <= o.illegal_transitions[k].index < |Effective(ri)| && !LegalPair(Effective(ri)[o.illegal_transitions[k].index]);
  assert forall k :: 0 <= k < |Effective(ri)| && !LegalPair(Effective(ri)[k]) ==> exists m :: 0 <= m < |o.illegal_transitions| && o.illegal_transitions[m].index == k;
}

// ---- witnesses

method WitnessFull() {
  var legal := JObj([Field("from", JStr(WORKING)), Field("to", JStr(COMPLETED))]);
  var bad := JObj([Field("from", JStr(COMPLETED)), Field("to", JStr(WORKING))]);
  assert legal == JObj([Field("from", JStr(WORKING)), Field("to", JStr(COMPLETED))]);
  assert bad == JObj([Field("from", JStr(COMPLETED)), Field("to", JStr(WORKING))]);
  assert COMPLETED in Targets(WORKING);
  assert WORKING in Targets(INPUT_REQUIRED);
  assert "from" != "to";
  assert GetField([Field("from", JStr(WORKING)), Field("to", JStr(COMPLETED))], "to") == JStr(COMPLETED);
  assert GetField([Field("from", JStr(COMPLETED)), Field("to", JStr(WORKING))], "to") == JStr(WORKING);
  assert Get(legal, "from") == JStr(WORKING);
  assert Get(legal, "to") == JStr(COMPLETED);
  assert Get(bad, "from") == JStr(COMPLETED);
  assert Get(bad, "to") == JStr(WORKING);
  assert KeyState(Get(legal, "from")) == Str(WORKING);
  assert LegalPair(legal);
  assert !LegalPair(bad);
  assert FromJ(bad) == JStr(COMPLETED);
  assert ToJ(bad) == JStr(WORKING);
  assert Effective(RawInput(true, [legal, bad])) == [legal, bad];
  assert [legal, bad][0] == legal;
  assert [legal, bad][1] == bad;
  assert IllegalFrom([legal, bad], 1) == [Illegal(1, JStr(COMPLETED), JStr(WORKING))];
  assert IllegalFrom([legal, bad], 0) == [Illegal(1, JStr(COMPLETED), JStr(WORKING))];
  var r1 := TwinCompute(RawInput(true, [legal, bad]));
  assert r1.transition_count == 2 && !r1.lifecycle_valid &&
    r1.illegal_transitions == [Illegal(1, JStr(COMPLETED), JStr(WORKING))];
  var r2 := TwinCompute(RawInput(true, [legal]));
  assert r2.transition_count == 1 && r2.lifecycle_valid && r2.illegal_transitions == [];
  var r3 := TwinCompute(RawInput(false, [bad]));
  assert r3.transition_count == 0 && !r3.lifecycle_valid && r3.illegal_transitions == [];
  var r4 := TwinCompute(RawInput(true, [JNull, JStr(""), JInt(0), JBool(false)]));
  assert r4.illegal_transitions == [
    Illegal(0, JNull, JNull), Illegal(1, JStr(""), JStr("")),
    Illegal(2, JInt(0), JInt(0)), Illegal(3, JBool(false), JBool(false))
  ];
  var r5 := TwinCompute(RawInput(true, [
    JObj([Field("from", JArr([JStr(WORKING)])), Field("to", JStr(COMPLETED))])
  ]));
  assert r5.lifecycle_valid && r5.illegal_transitions == [];
}
