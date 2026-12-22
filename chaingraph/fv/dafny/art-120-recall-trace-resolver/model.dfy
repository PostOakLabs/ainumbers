// Target: art-120-recall-trace-resolver. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

datatype Node = Node(tlc: J, gln: J, date: J)
datatype Out = Out(refused: bool, contaminated_tlc: J, sources: seq<Node>, recipients: seq<Node>, traced_count: int)
function Edges(pp: J): J { Def(Get(pp, "edges"), JA([])) }
function Direction(pp: J): J { Def(Get(pp, "direction"), JS("both")) }
predicate Back(pp: J) { Direction(pp) == JS("back") || Direction(pp) == JS("both") }
predicate Forward(pp: J) { Direction(pp) == JS("forward") || Direction(pp) == JS("both") }
// an element is read only when the direction asks for it
predicate Throws(pp: J) { Nullish(pp) || !Edges(pp).JA? || ((Back(pp) || Forward(pp)) && exists i :: 0 <= i < |Edges(pp).xs| && Nullish(Edges(pp).xs[i])) }
function Es(pp: J): seq<J> { if Throws(pp) then [] else Edges(pp).xs }
function Src(e: J): Node { Node(Get(e, "from_tlc"), Get(e, "from_gln"), Get(e, "date")) }
function Rec(e: J): Node { Node(Get(e, "to_tlc"), Get(e, "to_gln"), Get(e, "date")) }
predicate IsSrc(on: bool, c: J, e: J) { on && SEq(Get(e, "to_tlc"), c) }
predicate IsRec(on: bool, c: J, e: J) { on && SEq(Get(e, "from_tlc"), c) }
function Sources(on: bool, c: J, es: seq<J>): seq<Node>
  decreases |es|
{
  if |es| == 0 then [] else Sources(on, c, es[..|es| - 1]) + (if IsSrc(on, c, es[|es| - 1]) then [Src(es[|es| - 1])] else [])
}
function Recipients(on: bool, c: J, es: seq<J>): seq<Node>
  decreases |es|
{
  if |es| == 0 then [] else Recipients(on, c, es[..|es| - 1]) + (if IsRec(on, c, es[|es| - 1]) then [Rec(es[|es| - 1])] else [])
}
lemma SourcesMembers(on: bool, c: J, es: seq<J>)
  ensures forall x :: x in Sources(on, c, es) <==> (exists i :: 0 <= i < |es| && IsSrc(on, c, es[i]) && x == Src(es[i]))
  ensures |Sources(on, c, es)| <= |es|
  decreases |es|
{
  if |es| > 0 {
    var p := es[..|es| - 1];
    SourcesMembers(on, c, p);
    assert forall i :: 0 <= i < |p| ==> p[i] == es[i];
  }
}
lemma RecipientsMembers(on: bool, c: J, es: seq<J>)
  ensures forall x :: x in Recipients(on, c, es) <==> (exists i :: 0 <= i < |es| && IsRec(on, c, es[i]) && x == Rec(es[i]))
  ensures |Recipients(on, c, es)| <= |es|
  decreases |es|
{
  if |es| > 0 {
    var p := es[..|es| - 1];
    RecipientsMembers(on, c, p);
    assert forall i :: 0 <= i < |p| ==> p[i] == es[i];
  }
}
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
ghost predicate SourceRule(pp: J, o: Out) { forall x :: x in o.sources <==> (exists i :: 0 <= i < |Es(pp)| && IsSrc(Back(pp), Get(pp, "contaminated_tlc"), Es(pp)[i]) && x == Src(Es(pp)[i])) }
ghost predicate RecipientRule(pp: J, o: Out) { forall x :: x in o.recipients <==> (exists i :: 0 <= i < |Es(pp)| && IsRec(Forward(pp), Get(pp, "contaminated_tlc"), Es(pp)[i]) && x == Rec(Es(pp)[i])) }
predicate TlcEcho(pp: J, o: Out) { o.contaminated_tlc == Get(pp, "contaminated_tlc") }
predicate Bounded(pp: J, o: Out) { |o.sources| <= |Es(pp)| && |o.recipients| <= |Es(pp)| }

lemma WitnessSource()
  ensures IsSrc(true, JS("L1"), JO([KV("to_tlc", JS("L1"))]))
{ }
lemma WitnessOff()
  ensures !IsSrc(false, JS("L1"), JN) && !IsRec(false, JS("L1"), JN)
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.contaminated_tlc == Get(pp, "contaminated_tlc")
  ensures o.sources == Sources(Back(pp), Get(pp, "contaminated_tlc"), Es(pp))
  ensures o.recipients == Recipients(Forward(pp), Get(pp, "contaminated_tlc"), Es(pp))
  ensures o.traced_count == |o.sources| + |o.recipients|
  ensures forall x :: x in o.sources <==> (exists i :: 0 <= i < |Es(pp)| && IsSrc(Back(pp), Get(pp, "contaminated_tlc"), Es(pp)[i]) && x == Src(Es(pp)[i]))
  ensures forall x :: x in o.recipients <==> (exists i :: 0 <= i < |Es(pp)| && IsRec(Forward(pp), Get(pp, "contaminated_tlc"), Es(pp)[i]) && x == Rec(Es(pp)[i]))
  ensures |o.sources| <= |Es(pp)| && |o.recipients| <= |Es(pp)|
{
  var c := Get(pp, "contaminated_tlc");
  var es := Es(pp);
  var src := Sources(Back(pp), c, es);
  var rec := Recipients(Forward(pp), c, es);
  SourcesMembers(Back(pp), c, es);
  RecipientsMembers(Forward(pp), c, es);
  var traced := |src| + |rec|;
  o := Out(Throws(pp), c, src, rec, traced);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert TlcEcho(pp, o);
  assert o.sources == Sources(Back(pp), Get(pp, "contaminated_tlc"), Es(pp));
  assert o.recipients == Recipients(Forward(pp), Get(pp, "contaminated_tlc"), Es(pp));
  assert o.traced_count == |o.sources| + |o.recipients|;
  assert SourceRule(pp, o);
  assert RecipientRule(pp, o);
  assert Bounded(pp, o);
}
