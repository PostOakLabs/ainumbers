// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

datatype Rule = Rule(op: str, value: Opt, next: str)
datatype Gate = NoGate | Gate(input: J, rules: seq<Rule>)
datatype Step = Step(id: str, gate: Gate)
// TypeErr: compute() throws a TypeError. Rejected: multi_pointer_gate. Chain: chain_config.steps.
datatype Out = TypeErr | Rejected(found: seq<J>) | Chain(steps: seq<Step>)

predicate IsObject(v: Opt) { v.Some? && (v.v.JObj? || v.v.JArr?) }
function Mandate(pp: J): Opt { var m := Prop(Some(pp), U("mandate")); if IsObject(m) then m else None }
function Scope(pp: J): Opt { var s := Prop(Mandate(pp), U("scope")); if IsObject(s) then s else None }
function AsArr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
function Conditions(pp: J): seq<J> { AsArr(Prop(Mandate(pp), U("conditions"))) }
function Triggers(pp: J): seq<J> { AsArr(Prop(Mandate(pp), U("escalation_triggers"))) }
function Entries(pp: J): seq<J> { Conditions(pp) + Triggers(pp) }
function ToolIds(pp: J): seq<J> { AsArr(Prop(Scope(pp), U("tool_ids"))) }
function Chains(pp: J): seq<J> { AsArr(Prop(Scope(pp), U("chains"))) }
predicate BadChain(pp: J) { |ToolIds(pp)| == 0 && |Chains(pp)| > 0 && Throws(Chains(pp)[0]) }
// The values that become steps; a chain reference is already a string here.
function Ids(pp: J): seq<J> {
  if |ToolIds(pp)| > 0 then ToolIds(pp) else if |Chains(pp)| > 0 then [JStr(ToStr(Chains(pp)[0]))] else []
}
predicate NullEntry(pp: J) { exists i | 0 <= i < |Entries(pp)| :: Entries(pp)[i].JNull? }
function Pointer(e: J): Opt {
  var p := Prop(Some(e), U("pointer")); if p.Some? && p.v.JNull? then None else p
}
// Strict equality: numbers, strings and booleans by value; two objects or arrays are never the same one.
predicate Same(a: J, b: J) {
  match a
  case JNum(r, _) => b.JNum? && b.r == r
  case JStr(s) => b.JStr? && b.s == s
  case JBool(x) => b.JBool? && b.b == x
  case JNull => b.JNull?
  case _ => false
}
predicate Has(seen: seq<J>, p: J) { exists i | 0 <= i < |seen| :: Same(seen[i], p) }
function Add(seen: seq<J>, e: J): seq<J> {
  var p := Pointer(e); if p.Some? && !Has(seen, p.v) then seen + [p.v] else seen
}
function Seen(es: seq<J>): seq<J> { if |es| == 0 then [] else Add(Seen(es[..|es| - 1]), es[|es| - 1]) }
function Field(e: J, k: string): Opt { Prop(Some(e), U(k)) }
function Op(e: J): str { var v := Field(e, "op"); if v.Some? then ToStr(v.v) else U("undefined") }
predicate BadOp(e: J) { var v := Field(e, "op"); v.Some? && Throws(v.v) }
predicate Unary(e: J) {
  var v := Field(e, "op"); v.Some? && v.v.JStr? && (v.v.s == U("present") || v.v.s == U("absent"))
}
function Value(e: J): Opt { if Unary(e) then None else Field(e, "value") }
function RuleOf(e: J, next: str): Rule { Rule(Op(e), Value(e), next) }
function Rules(es: seq<J>, next: str): seq<Rule> { seq(|es|, i requires 0 <= i < |es| => RuleOf(es[i], next)) }
function Check(n: nat): nat { if n >= 2 then n - 2 else 0 }
predicate BadIds(pp: J) { exists i | 0 <= i < |Ids(pp)| :: Throws(Ids(pp)[i]) }
predicate Gated(pp: J) { |Seen(Entries(pp))| > 0 && |Ids(pp)| > 0 }
predicate BadOps(pp: J) { exists i | 0 <= i < |Entries(pp)| :: BadOp(Entries(pp)[i]) }

predicate From(es: seq<J>, p: J) { exists i | 0 <= i < |es| :: Pointer(es[i]) == Some(p) }

lemma SeenFacts(es: seq<J>)
  ensures forall k | 0 <= k < |Seen(es)| :: From(es, Seen(es)[k])
  ensures forall i | 0 <= i < |es| && Pointer(es[i]).Some? && (Pointer(es[i]).v.JNum? || Pointer(es[i]).v.JStr? || Pointer(es[i]).v.JBool?) :: Has(Seen(es), Pointer(es[i]).v)
  ensures forall j, k | 0 <= j < k < |Seen(es)| :: !Same(Seen(es)[j], Seen(es)[k])
  ensures |Seen(es)| == 0 <==> forall i | 0 <= i < |es| :: Pointer(es[i]).None?
{
  if |es| > 0 {
    var init := es[..|es| - 1];
    var last := es[|es| - 1];
    SeenFacts(init);
    var a := Seen(init);
    var b := Seen(es);
    assert b == Add(a, last);
    assert |a| <= |b| && b[..|a|] == a;
    forall k | 0 <= k < |b| ensures From(es, b[k]) {
      if k < |a| {
        assert From(init, a[k]);
        var i :| 0 <= i < |init| && Pointer(init[i]) == Some(a[k]);
        assert es[i] == init[i] && b[k] == a[k];
        assert Pointer(es[i]) == Some(b[k]);
      } else {
        assert Pointer(last).Some? && b == a + [Pointer(last).v];
        assert Pointer(es[|es| - 1]) == Some(b[k]);
      }
    }
    forall i | 0 <= i < |es| && Pointer(es[i]).Some? && (Pointer(es[i]).v.JNum? || Pointer(es[i]).v.JStr? || Pointer(es[i]).v.JBool?)
      ensures Has(b, Pointer(es[i]).v)
    {
      var p := Pointer(es[i]).v;
      if i < |init| {
        assert es[i] == init[i];
        var m :| 0 <= m < |a| && Same(a[m], p);
        assert b[m] == a[m];
      } else if Has(a, p) {
        var m :| 0 <= m < |a| && Same(a[m], p);
        assert b[m] == a[m];
      } else {
        assert b[|a|] == p;
        assert Same(b[|a|], p);
      }
    }
    if Pointer(last).None? && |a| == 0 {
      forall i | 0 <= i < |es| ensures Pointer(es[i]).None? { if i < |init| { assert es[i] == init[i]; } }
    }
    if |b| == 0 { assert |a| == 0; assert Pointer(last).None?; }
    if |a| > 0 {
      assert From(init, a[0]);
      var i :| 0 <= i < |init| && Pointer(init[i]) == Some(a[0]);
      assert es[i] == init[i];
    }
  }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.TypeErr? <==> BadChain(pp) || NullEntry(pp) || (|Seen(Entries(pp))| <= 1 && (BadIds(pp) || (Gated(pp) && BadOps(pp))))
  ensures o.Rejected? <==> !BadChain(pp) && !NullEntry(pp) && |Seen(Entries(pp))| > 1
  ensures o.Rejected? ==> forall k | 0 <= k < |o.found| :: From(Entries(pp), o.found[k])
  ensures o.Rejected? ==> forall j, k | 0 <= j < k < |o.found| :: !Same(o.found[j], o.found[k])
  ensures o.Chain? ==> |o.steps| == |Ids(pp)|
  ensures o.Chain? ==> forall i | 0 <= i < |o.steps| && i < |Ids(pp)| :: o.steps[i].id == ToStr(Ids(pp)[i])
  ensures o.Chain? ==> ((forall i | 0 <= i < |Entries(pp)| :: Pointer(Entries(pp)[i]).None?) ==> forall k | 0 <= k < |o.steps| :: o.steps[k].gate.NoGate?)
  ensures o.Chain? ==> forall k | 0 <= k < |o.steps| && k != Check(|o.steps|) :: o.steps[k].gate.NoGate?
  ensures o.Chain? && Gated(pp) ==> Check(|o.steps|) < |o.steps| && o.steps[Check(|o.steps|)].gate.Gate?
  ensures o.Chain? && Gated(pp) && Check(|o.steps|) < |o.steps| && o.steps[Check(|o.steps|)].gate.Gate? ==> |Seen(Entries(pp))| == 1 && o.steps[Check(|o.steps|)].gate.input == Seen(Entries(pp))[0] && |o.steps[Check(|o.steps|)].gate.rules| == |Triggers(pp)| + |Conditions(pp)|
  ensures o.Chain? ==> forall k, j | 0 <= k < |o.steps| && o.steps[k].gate.Gate? && 0 <= j < |Triggers(pp)| && j < |o.steps[k].gate.rules| :: o.steps[k].gate.rules[j] == Rule(Op(Triggers(pp)[j]), Value(Triggers(pp)[j]), U("escalate"))
  ensures o.Chain? ==> forall k, j | 0 <= k < |o.steps| && o.steps[k].gate.Gate? && 0 <= j < |Conditions(pp)| && |Triggers(pp)| + j < |o.steps[k].gate.rules| :: o.steps[k].gate.rules[|Triggers(pp)| + j].op == Op(Conditions(pp)[j]) && o.steps[k].gate.rules[|Triggers(pp)| + j].value == Value(Conditions(pp)[j])
  ensures o.Chain? ==> forall k, j | 0 <= k < |o.steps| && o.steps[k].gate.Gate? && |Triggers(pp)| <= j < |o.steps[k].gate.rules| :: o.steps[k].gate.rules[j].next == (if k + 1 < |o.steps| then o.steps[k + 1].id else U("end"))
{
  hide Throws, ToStr, Same, Pointer, Op, Value, BadOp, Mandate, Scope, Ids, Entries, Triggers, Conditions, Seen, BadChain;
  if BadChain(pp) || NullEntry(pp) { return TypeErr; }
  var es := Entries(pp);
  var seen := Seen(es);
  SeenFacts(es);
  if |seen| > 1 { return Rejected(seen); }
  if BadIds(pp) { return TypeErr; }
  var ids := Ids(pp);
  var steps := seq(|ids|, i requires 0 <= i < |ids| => Step(ToStr(ids[i]), NoGate));
  if |seen| == 1 && |steps| > 0 {
    if BadOps(pp) { return TypeErr; }
    var c := Check(|steps|);
    var next := if c + 1 < |steps| then steps[c + 1].id else U("end");
    var rules := Rules(Triggers(pp), U("escalate")) + Rules(Conditions(pp), next);
    assert forall j | 0 <= j < |Triggers(pp)| :: rules[j] == RuleOf(Triggers(pp)[j], U("escalate"));
    assert forall j | 0 <= j < |Conditions(pp)| :: rules[|Triggers(pp)| + j] == RuleOf(Conditions(pp)[j], next);
    steps := steps[c := Step(steps[c].id, Gate(seen[0], rules))];
    assert next == (if c + 1 < |steps| then steps[c + 1].id else U("end"));
    assert forall k | 0 <= k < |steps| :: steps[k].gate.Gate? ==> k == c && steps[k].gate.rules == rules;
    forall j | 0 <= j < |Conditions(pp)|
      ensures rules[|Triggers(pp)| + j] == Rule(Op(Conditions(pp)[j]), Value(Conditions(pp)[j]), next)
    { assert rules[|Triggers(pp)| + j] == RuleOf(Conditions(pp)[j], next); }
    forall j | |Triggers(pp)| <= j < |rules|
      ensures rules[j].next == next
    { assert rules[j] == RuleOf(Conditions(pp)[j - |Triggers(pp)|], next); }
  }
  o := Chain(steps);
}

method AssertSpec(pp: J) {
  hide *;
  var o := TwinCompute(pp);
  assert o.TypeErr? <==> BadChain(pp) || NullEntry(pp) || (|Seen(Entries(pp))| <= 1 && (BadIds(pp) || (Gated(pp) && BadOps(pp))));
  assert o.Rejected? <==> !BadChain(pp) && !NullEntry(pp) && |Seen(Entries(pp))| > 1;
  assert o.Rejected? ==> forall k | 0 <= k < |o.found| :: From(Entries(pp), o.found[k]);
  assert o.Rejected? ==> forall j, k | 0 <= j < k < |o.found| :: !Same(o.found[j], o.found[k]);
  assert o.Chain? ==> |o.steps| == |Ids(pp)|;
  assert o.Chain? ==> forall i | 0 <= i < |o.steps| && i < |Ids(pp)| :: o.steps[i].id == ToStr(Ids(pp)[i]);
  assert o.Chain? ==> ((forall i | 0 <= i < |Entries(pp)| :: Pointer(Entries(pp)[i]).None?) ==> forall k | 0 <= k < |o.steps| :: o.steps[k].gate.NoGate?);
  assert o.Chain? ==> forall k | 0 <= k < |o.steps| && k != Check(|o.steps|) :: o.steps[k].gate.NoGate?;
  assert o.Chain? && Gated(pp) ==> Check(|o.steps|) < |o.steps| && o.steps[Check(|o.steps|)].gate.Gate?;
  assert o.Chain? && Gated(pp) && Check(|o.steps|) < |o.steps| && o.steps[Check(|o.steps|)].gate.Gate? ==> |Seen(Entries(pp))| == 1 && o.steps[Check(|o.steps|)].gate.input == Seen(Entries(pp))[0] && |o.steps[Check(|o.steps|)].gate.rules| == |Triggers(pp)| + |Conditions(pp)|;
  assert o.Chain? ==> forall k, j | 0 <= k < |o.steps| && o.steps[k].gate.Gate? && 0 <= j < |Triggers(pp)| && j < |o.steps[k].gate.rules| :: o.steps[k].gate.rules[j] == Rule(Op(Triggers(pp)[j]), Value(Triggers(pp)[j]), U("escalate"));
  assert o.Chain? ==> forall k, j | 0 <= k < |o.steps| && o.steps[k].gate.Gate? && 0 <= j < |Conditions(pp)| && |Triggers(pp)| + j < |o.steps[k].gate.rules| :: o.steps[k].gate.rules[|Triggers(pp)| + j].op == Op(Conditions(pp)[j]) && o.steps[k].gate.rules[|Triggers(pp)| + j].value == Value(Conditions(pp)[j]);
  assert o.Chain? ==> forall k, j | 0 <= k < |o.steps| && o.steps[k].gate.Gate? && |Triggers(pp)| <= j < |o.steps[k].gate.rules| :: o.steps[k].gate.rules[j].next == (if k + 1 < |o.steps| then o.steps[k + 1].id else U("end"));
}

lemma ThreeStepsGateTheSecond() ensures Check(3) == 1 && Check(1) == 0 {}

lemma RepeatedPointerCountsOnce()
  ensures Has([JStr([47, 97])], JStr([47, 97]))
{
  assert Same([JStr([47, 97])][0], JStr([47, 97]));
}
