// Target: art-597-c2pa-aiml-assertion-decoder. Model of compute(pp).output_payload.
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

predicate Ws(c: char)
{
  c == '\t' || c == '\n' || c == '\U{000B}' || c == '\U{000C}' || c == '\r' || c == ' ' || c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}
function TrimStart(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[0]) then TrimStart(s[1..]) else s
}
function TrimEnd(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}
function Trim(s: string): string { TrimEnd(TrimStart(s)) }

datatype Act = Act(action: J, source: J, when_: J, agent: J)
datatype Out = Out(refused: bool, actions: seq<Act>, summary: seq<string>, opt_out: J, unrecognized: seq<string>, note: string)
const NOTE: string := "Reports assertions as declared by the manifest generator only -- never adjudicated. Absence of an AI/ML assertion means nothing: it is never evidence of human authorship, and its presence is never proof of AI generation. Assertions only, not a trust-chain or signature claim."
const Known: seq<string> := ["http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture", "http://cv.iptc.org/newscodes/digitalsourcetype/negativeFilm", "http://cv.iptc.org/newscodes/digitalsourcetype/positiveFilm", "http://cv.iptc.org/newscodes/digitalsourcetype/print", "http://cv.iptc.org/newscodes/digitalsourcetype/humanEdits", "http://cv.iptc.org/newscodes/digitalsourcetype/minorHumanEdits", "http://cv.iptc.org/newscodes/digitalsourcetype/compositeCapture", "http://cv.iptc.org/newscodes/digitalsourcetype/compositeSynthetic", "http://cv.iptc.org/newscodes/digitalsourcetype/algorithmicMedia", "http://cv.iptc.org/newscodes/digitalsourcetype/dataDrivenMedia", "http://cv.iptc.org/newscodes/digitalsourcetype/digitalArt", "http://cv.iptc.org/newscodes/digitalsourcetype/virtualRecording", "http://cv.iptc.org/newscodes/digitalsourcetype/softwareImage", "http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia", "http://cv.iptc.org/newscodes/digitalsourcetype/compositeWithTrainedAlgorithmicMedia"]
function Assertions(pp: J): seq<J> { var v := Get(pp, "assertions"); if v.JA? then v.xs else [] }
function Clean(v: J): string { if v.JS? then Trim(v.s) else "" }
function OrNone(s: string): J { if s == "" then JN else JS(s) }
predicate HasActions(a: J) { Truthy(a) && (Get(a, "label") == JS("c2pa.actions") || Get(a, "label") == JS("c2pa.actions.v2")) }
function List(a: J): seq<J> { var v := Get(a, "actions"); if HasActions(a) && v.JA? then v.xs else [] }
function Entries(es: seq<J>): seq<J>
  decreases |es|
{
  if |es| == 0 then [] else (if Truthy(es[0]) then [es[0]] else []) + Entries(es[1..])
}
function All(xs: seq<J>): seq<J>
  decreases |xs|
{
  if |xs| == 0 then [] else All(xs[..|xs| - 1]) + Entries(List(xs[|xs| - 1]))
}
function ToAct(e: J): Act { Act(OrNone(Clean(Get(e, "action"))), OrNone(Clean(Get(e, "digitalSourceType"))), OrNone(Clean(Get(e, "when"))), OrNone(Clean(Get(e, "softwareAgent")))) }
function Acts(es: seq<J>): seq<Act> { seq(|es|, i requires 0 <= i < |es| => ToAct(es[i])) }
predicate NoDup(s: seq<string>) { forall i, j :: 0 <= i < j < |s| ==> s[i] != s[j] }
// source types in order of first appearance
function Seen(es: seq<J>): seq<string>
  decreases |es|
  ensures NoDup(Seen(es))
  ensures |Seen(es)| <= |es|
{
  if |es| == 0 then [] else
  var prev := Seen(es[..|es| - 1]);
  var t := Clean(Get(es[|es| - 1], "digitalSourceType"));
  if t != "" && t !in prev then prev + [t] else prev
}
function Unknown(s: seq<string>): seq<string>
  decreases |s|
  ensures |Unknown(s)| <= |s|
  ensures forall x :: x in Unknown(s) ==> x in s && x !in Known
{
  if |s| == 0 then [] else (if s[0] in Known then [] else [s[0]]) + Unknown(s[1..])
}
predicate Training(a: J) { Truthy(a) && (Get(a, "label") == JS("c2pa.ai_training") || Get(a, "label") == JS("c2pa.ai_generative_training")) }
function OptOut(xs: seq<J>): J
  decreases |xs|
{
  if |xs| == 0 then JS("not_asserted")
  else if Training(xs[0]) then (var v := Get(xs[0], "training_mining_opt_out"); if v.JB? then v else JS("not_asserted"))
  else OptOut(xs[1..])
}
predicate ActionRule(pp: J, o: Out) { o.actions == Acts(All(Assertions(pp))) }
predicate SummaryRule(pp: J, o: Out) { o.summary == Seen(All(Assertions(pp))) }
predicate UnknownRule(o: Out) { o.unrecognized == Unknown(o.summary) }
predicate OptRule(pp: J, o: Out) { o.opt_out == OptOut(Assertions(pp)) }
predicate NoRepeats(o: Out) { NoDup(o.summary) }
predicate UnknownsListed(o: Out) { forall x :: x in o.unrecognized ==> x in o.summary && x !in Known }
predicate NoMoreTypesThanActions(o: Out) { |o.summary| <= |o.actions| }
predicate OptOutShape(o: Out) { o.opt_out.JB? || o.opt_out == JS("not_asserted") }
predicate NoMoreUnknownThanSeen(o: Out) { |o.unrecognized| <= |o.summary| }
lemma OptKind(xs: seq<J>)
  ensures OptOut(xs).JB? || OptOut(xs) == JS("not_asserted")
  decreases |xs|
{
  if |xs| > 0 { OptKind(xs[1..]); }
}

lemma WitnessKnown()
  ensures |Known| == 15 && |Unknown([])| == 0
{ }
lemma WitnessOpt()
  ensures OptOut([]) == JS("not_asserted") && Clean(JN) == ""
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.actions == Acts(All(Assertions(pp)))
  ensures o.summary == Seen(All(Assertions(pp)))
  ensures o.unrecognized == Unknown(o.summary)
  ensures o.opt_out == OptOut(Assertions(pp))
  ensures o.note == NOTE
  ensures forall i, j :: 0 <= i < j < |o.summary| ==> o.summary[i] != o.summary[j]
  ensures forall x :: x in o.unrecognized ==> x in o.summary && x !in Known
  ensures |o.summary| <= |o.actions|
  ensures o.opt_out.JB? || o.opt_out == JS("not_asserted")
  ensures |o.unrecognized| <= |o.summary|
{
  var entries := All(Assertions(pp));
  var acts := Acts(entries);
  var seen := Seen(entries);
  OptKind(Assertions(pp));
  o := Out(false, acts, seen, OptOut(Assertions(pp)), Unknown(seen), NOTE);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !o.refused;
  assert ActionRule(pp, o);
  assert SummaryRule(pp, o);
  assert UnknownRule(o);
  assert OptRule(pp, o);
  assert o.note == NOTE;
  assert NoRepeats(o);
  assert UnknownsListed(o);
  assert NoMoreTypesThanActions(o);
  assert OptOutShape(o);
  assert NoMoreUnknownThanSeen(o);
}
