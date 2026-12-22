// Target: art-198-cross-license-rights-comparator. Model of compute(pp).output_payload.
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

// String(v): arrays join their elements (null becomes empty), objects give [object Object],
// and an object with its own toString key (not callable after JSON.parse) throws.
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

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

datatype Vec = Vec(copy_: bool, display: bool, commercial: bool, exclusive: bool, modify_: bool, sublicense: bool, share_alike: bool, attribution: bool, revocable: bool)
datatype Ref = Ref(known: bool, key: string)
datatype Delta = Delta(key: string, ref_a: bool, ref_b: bool)
datatype Chk = Chk(check: string, pass: bool, detail: string)
datatype Out = Out(refused: bool, ref_a: J, ref_b: J, vector_a: Vec, vector_b: Vec, diff: seq<Delta>, more_permissive_than: string, dimensions: seq<string>, src_cc: string, src_cbe: string, src_pil: string, matrix_note: string, disclaimer: string, checks: seq<Chk>)
const DIMS: seq<string> := ["copy", "display", "commercial", "exclusive", "modify", "sublicense", "share_alike", "attribution", "revocable"]
const NOTE: string := "Canonical rights vectors encode the stated terms of published license texts. This comparison is informational only, not legal advice."
const DISC: string := "Selection only. Not legal advice. Consult the canonical license texts and a licensed attorney before relying on any comparison for commercial or legal decisions."
const SRC_CC: string := "https://creativecommons.org/choose/"
const SRC_CBE: string := "https://github.com/a16z/cant-be-evil/"
const SRC_PIL: string := "https://docs.story.foundation/concepts/programmable-ip-license/pil-flavors"
const NONE: Vec := Vec(false, false, false, false, false, false, false, false, false)
function Known(k: string): bool
{
  k == "cc:CC0-1.0" || k == "cc:CC-BY-4.0" || k == "cc:CC-BY-SA-4.0" || k == "cc:CC-BY-ND-4.0" || k == "cc:CC-BY-NC-4.0" || k == "cc:CC-BY-NC-SA-4.0" || k == "cc:CC-BY-NC-ND-4.0"
  || k == "cbe:CBE_CC0" || k == "cbe:CBE_ECR" || k == "cbe:CBE_NECR" || k == "cbe:CBE_NECR_HS" || k == "cbe:CBE_PR" || k == "cbe:CBE_PR_HS"
  || k == "pil:non_commercial_social_remixing" || k == "pil:commercial_use" || k == "pil:commercial_remix"
}
function Vector(k: string): Vec
{
  if k == "cc:CC0-1.0" then Vec(true, true, true, false, true, true, false, false, false)
  else if k == "cc:CC-BY-4.0" then Vec(true, true, true, false, true, true, false, true, false)
  else if k == "cc:CC-BY-SA-4.0" then Vec(true, true, true, false, true, true, true, true, false)
  else if k == "cc:CC-BY-ND-4.0" then Vec(true, true, true, false, false, false, false, true, false)
  else if k == "cc:CC-BY-NC-4.0" then Vec(true, true, false, false, true, false, false, true, false)
  else if k == "cc:CC-BY-NC-SA-4.0" then Vec(true, true, false, false, true, false, true, true, false)
  else if k == "cc:CC-BY-NC-ND-4.0" then Vec(true, true, false, false, false, false, false, true, false)
  else if k == "cbe:CBE_CC0" then Vec(true, true, true, false, true, true, false, false, false)
  else if k == "cbe:CBE_ECR" then Vec(true, true, true, true, true, true, false, false, true)
  else if k == "cbe:CBE_NECR" || k == "cbe:CBE_NECR_HS" then Vec(true, true, true, false, true, true, false, false, true)
  else if k == "cbe:CBE_PR" || k == "cbe:CBE_PR_HS" then Vec(true, true, false, false, false, false, false, false, true)
  else if k == "pil:non_commercial_social_remixing" then Vec(true, true, false, false, true, true, true, true, false)
  else if k == "pil:commercial_use" then Vec(true, true, true, false, false, false, false, true, false)
  else if k == "pil:commercial_remix" then Vec(true, true, true, false, true, true, true, true, false)
  else NONE
}
// lower case for comparison with cc, cbe and pil; no character outside A-Z lower cases into those names
function Low(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else [if 'A' <= s[0] <= 'Z' then (s[0] as int + 32) as char else s[0]] + Low(s[1..])
}
function Part(v: J): string { if Truthy(v) then Str(v) else "" }
function Fam(r: J): string { Trim(Low(Part(Get(r, "family")))) }
function RawId(r: J): string { Trim(Part(Get(r, "id"))) }
function Alias(id: string): string
{
  if id == "PUBLIC" then "CBE_CC0" else if id == "EXCLUSIVE" then "CBE_ECR" else if id == "COMMERCIAL" then "CBE_NECR"
  else if id == "COMMERCIAL_NO_HATE" then "CBE_NECR_HS" else if id == "PERSONAL" then "CBE_PR" else if id == "PERSONAL_NO_HATE" then "CBE_PR_HS" else id
}
function Normal(r: J): Ref
{
  var f := Fam(r);
  var id := if f == "cbe" then Alias(RawId(r)) else RawId(r);
  var key := f + ":" + id;
  Ref(Known(key), key)
}
function Pick(pp: J, name: string, id: string): J
{
  var v := Get(pp, name);
  if Truthy(v) && (v.JO? || v.JA?) then v else JO([KV("family", JS("cc")), KV("id", JS(id))])
}
function RawA(pp: J): J { Pick(pp, "license_ref_a", "CC0-1.0") }
function RawB(pp: J): J { Pick(pp, "license_ref_b", "CC-BY-4.0") }
predicate BadRef(r: J) { (Truthy(Get(r, "family")) && BadString(Get(r, "family"))) || (Truthy(Get(r, "id")) && BadString(Get(r, "id"))) }
predicate Throws(pp: J) { BadRef(RawA(pp)) || BadRef(RawB(pp)) }
function A(pp: J): Ref { Normal(RawA(pp)) }
function B(pp: J): Ref { Normal(RawB(pp)) }
predicate Both(pp: J) { A(pp).known && B(pp).known }
function VecA(pp: J): Vec { if A(pp).known then Vector(A(pp).key) else NONE }
function VecB(pp: J): Vec { if B(pp).known then Vector(B(pp).key) else NONE }
function One(name: string, x: bool, y: bool): seq<Delta> { if x != y then [Delta(name, x, y)] else [] }
function Diff(a: Vec, b: Vec): seq<Delta>
{
  One("copy", a.copy_, b.copy_) + One("display", a.display, b.display) + One("commercial", a.commercial, b.commercial) + One("exclusive", a.exclusive, b.exclusive)
  + One("modify", a.modify_, b.modify_) + One("sublicense", a.sublicense, b.sublicense) + One("share_alike", a.share_alike, b.share_alike) + One("attribution", a.attribution, b.attribution) + One("revocable", a.revocable, b.revocable)
}
// x grants something y does not, or y restricts something x does not
predicate Beats(x: Vec, y: Vec)
{
  (x.copy_ && !y.copy_) || (x.display && !y.display) || (x.commercial && !y.commercial) || (x.modify_ && !y.modify_) || (x.sublicense && !y.sublicense) || (x.exclusive && !y.exclusive)
  || (!x.share_alike && y.share_alike) || (!x.attribution && y.attribution) || (!x.revocable && y.revocable)
}
function Compare(a: Vec, b: Vec): string
{
  var x := Beats(a, b);
  var y := Beats(b, a);
  if !x && !y then "equal" else if x && !y then "a_more_permissive" else if y && !x then "b_more_permissive" else "incomparable"
}
function CheckA(pp: J): Chk
{
  Chk("ref_a_recognized", A(pp).known, if !A(pp).known then "license_ref_a family/id not in the encoded matrix (cc, cbe, pil families supported)" else "resolved to " + A(pp).key)
}
function CheckB(pp: J): Chk
{
  Chk("ref_b_recognized", B(pp).known, if !B(pp).known then "license_ref_b family/id not in the encoded matrix" else "resolved to " + B(pp).key)
}
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate EchoRule(pp: J, o: Out) { o.ref_a == RawA(pp) && o.ref_b == RawB(pp) }
predicate VectorRule(pp: J, o: Out) { o.vector_a == VecA(pp) && o.vector_b == VecB(pp) }
predicate ChecksRule(pp: J, o: Out) { o.checks == [CheckA(pp), CheckB(pp)] }
predicate UnknownRule(pp: J, o: Out) { !Both(pp) ==> o.more_permissive_than == "unknown" && |o.diff| == 0 }
predicate SourcesRule(o: Out) { o.src_cc == SRC_CC && o.src_cbe == SRC_CBE && o.src_pil == SRC_PIL }
predicate EqualIffNoDiff(o: Out) { o.more_permissive_than != "unknown" ==> (o.more_permissive_than == "equal" <==> |o.diff| == 0) }

lemma WitnessOrder()
  ensures Compare(Vector("cc:CC0-1.0"), Vector("cc:CC-BY-4.0")) == "a_more_permissive"
  ensures Compare(NONE, NONE) == "equal"
{ }
lemma WitnessAlias()
  ensures Alias("PUBLIC") == "CBE_CC0" && Alias("x") == "x"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.ref_a == RawA(pp) && o.ref_b == RawB(pp)
  ensures o.vector_a == VecA(pp) && o.vector_b == VecB(pp)
  ensures o.diff == (if Both(pp) then Diff(VecA(pp), VecB(pp)) else [])
  ensures o.more_permissive_than == (if Both(pp) then Compare(VecA(pp), VecB(pp)) else "unknown")
  ensures o.checks == [CheckA(pp), CheckB(pp)]
  ensures !Both(pp) ==> o.more_permissive_than == "unknown" && |o.diff| == 0
  ensures o.dimensions == DIMS
  ensures o.src_cc == SRC_CC && o.src_cbe == SRC_CBE && o.src_pil == SRC_PIL
  ensures o.matrix_note == NOTE
  ensures o.disclaimer == DISC
  ensures o.more_permissive_than != "unknown" ==> (o.more_permissive_than == "equal" <==> |o.diff| == 0)
{
  var both := Both(pp);
  var va := VecA(pp);
  var vb := VecB(pp);
  var diff := [];
  var verdict := "unknown";
  if both {
    diff := Diff(va, vb);
    verdict := Compare(va, vb);
  }
  o := Out(Throws(pp), RawA(pp), RawB(pp), va, vb, diff, verdict, DIMS, SRC_CC, SRC_CBE, SRC_PIL, NOTE, DISC, [CheckA(pp), CheckB(pp)]);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert EchoRule(pp, o);
  assert VectorRule(pp, o);
  assert o.diff == (if Both(pp) then Diff(VecA(pp), VecB(pp)) else []);
  assert o.more_permissive_than == (if Both(pp) then Compare(VecA(pp), VecB(pp)) else "unknown");
  assert ChecksRule(pp, o);
  assert UnknownRule(pp, o);
  assert o.dimensions == DIMS;
  assert SourcesRule(o);
  assert o.matrix_note == NOTE;
  assert o.disclaimer == DISC;
  assert EqualIffNoDiff(o);
}
