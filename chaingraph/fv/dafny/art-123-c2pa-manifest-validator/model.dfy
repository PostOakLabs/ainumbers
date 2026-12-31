// Model of a C2PA manifest validator over decoded JSON fields.
// Text is a sequence of UTF-16 code units. Numbers carry their exact value and text.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>) | ONaN | OInf | ONegInf

function U(t: string): str decreases |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): Opt decreases |ks| { if |ks| == 0 then None else if ks[0] == k then Some(if |vs| > 0 then vs[0] else JUndef) else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k) }
function PropOpt(v: J, k: str): Opt { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => None }
function Prop(v: J, k: str): J { match PropOpt(v, k) case Some(x) => x case None => JUndef }

// JavaScript truthiness.
function Truthy(v: J): bool {
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| != 0
  case JArr(_) => true
  case JObj(_, _) => true
  case JNaN => false
  case JPosInf => true
  case JNegInf => true
}
// assertions.map(a => a && a.label).filter(Boolean)
function KeepLabels(a: seq<J>, i: int): seq<J> requires 0 <= i decreases |a| - i {
  if i >= |a| then []
  else
    var l := Prop(a[i], U("label"));
    (if Truthy(a[i]) && Truthy(l) then [l] else []) + KeepLabels(a, i + 1)
}
function HasHard(labels: seq<J>): bool {
  exists k | 0 <= k < |labels| :: labels[k].JStr? && (labels[k].s == U("c2pa.hash.data") || labels[k].s == U("c2pa.hash.bmff"))
}
function HasActions(labels: seq<J>): bool {
  exists k | 0 <= k < |labels| :: labels[k].JStr? && (labels[k].s == U("c2pa.actions") || labels[k].s == U("c2pa.actions.v2"))
}

// The claim, after the default {} for an undefined value.
function ClaimOf(pp: J): J {
  match PropOpt(pp, U("claim"))
  case Some(x) => if x.JUndef? then JObj([], []) else x
  case None => JObj([], [])
}
function AssertionsArr(pp: J): seq<J> {
  match PropOpt(pp, U("assertions"))
  case Some(x) => if x.JArr? then x.a else []
  case None => []
}
function LabelsOf(pp: J): seq<J> { KeepLabels(AssertionsArr(pp), 0) }
function ClaimWellFormed(pp: J): bool {
  var gen := Prop(pp, U("claim_generator"));
  var cl := ClaimOf(pp);
  gen.JStr? && |gen.s| > 0 && Prop(cl, U("format")).JStr? && Prop(cl, U("instanceID")).JStr?
}
function SigRefPresent(pp: J): bool {
  var sv := PropOpt(pp, U("signature"));
  var sig := (match sv case Some(x) => if x.JUndef? then JObj([], []) else x case None => JObj([], []));
  Truthy(sig) && ((Prop(sig, U("present")).JBool? && Prop(sig, U("present")).b) || Prop(sig, U("alg")).JStr?)
}
function Throws123(pp: J): bool {
  pp.JNull? || pp.JUndef? || (match PropOpt(pp, U("claim")) case Some(x) => x.JNull? && Prop(pp, U("claim_generator")).JStr? && |Prop(pp, U("claim_generator")).s| > 0 case None => false)
}

datatype Core = Core(threw: bool, valid: bool, hasHard: bool, hasActions: bool, count: int, missing: seq<str>)

function Compute(pp: J): Core {
  if Throws123(pp) then Core(true, false, false, false, 0, [])
  else
    var labels := LabelsOf(pp);
    var hb := HasHard(labels);
    var ha := HasActions(labels);
    var wf := ClaimWellFormed(pp);
    var sig := SigRefPresent(pp);
    var miss := (if !wf then [U("CLAIM_GENERATOR_FORMAT_OR_INSTANCEID")] else [])
      + (if !hb then [U("HARD_BINDING_HASH_ASSERTION")] else [])
      + (if !sig then [U("CLAIM_SIGNATURE_REFERENCE")] else []);
    Core(false, |miss| == 0, hb, ha, |labels|, miss)
}

// ---- specification ----
lemma ThrowsProps(pp: J)
  ensures Compute(pp).threw <==> Throws123(pp)
{
}
lemma LabelProps(pp: J)
  ensures !Compute(pp).threw ==> Compute(pp).hasHard == HasHard(LabelsOf(pp))
  ensures !Compute(pp).threw ==> Compute(pp).hasActions == HasActions(LabelsOf(pp))
  ensures !Compute(pp).threw ==> Compute(pp).count == |LabelsOf(pp)|
{
}
lemma ClaimProps(pp: J)
  ensures !Compute(pp).threw ==> (Compute(pp).valid <==> ClaimWellFormed(pp) && HasHard(LabelsOf(pp)) && SigRefPresent(pp))
  ensures !Compute(pp).threw ==> Compute(pp).missing == (if !ClaimWellFormed(pp) then [U("CLAIM_GENERATOR_FORMAT_OR_INSTANCEID")] else []) + (if !HasHard(LabelsOf(pp)) then [U("HARD_BINDING_HASH_ASSERTION")] else []) + (if !SigRefPresent(pp) then [U("CLAIM_SIGNATURE_REFERENCE")] else [])
{
}

method TwinCompute(pp: J) returns (c: Core)
  ensures c.threw <==> Throws123(pp)
  ensures !c.threw ==> c.hasHard == HasHard(LabelsOf(pp))
  ensures !c.threw ==> c.hasActions == HasActions(LabelsOf(pp))
  ensures !c.threw ==> c.count == |LabelsOf(pp)|
  ensures !c.threw ==> (c.valid <==> ClaimWellFormed(pp) && HasHard(LabelsOf(pp)) && SigRefPresent(pp))
  ensures !c.threw ==> c.missing == (if !ClaimWellFormed(pp) then [U("CLAIM_GENERATOR_FORMAT_OR_INSTANCEID")] else []) + (if !HasHard(LabelsOf(pp)) then [U("HARD_BINDING_HASH_ASSERTION")] else []) + (if !SigRefPresent(pp) then [U("CLAIM_SIGNATURE_REFERENCE")] else [])
{
  c := Compute(pp);
  ThrowsProps(pp);
  LabelProps(pp);
  ClaimProps(pp);
}

function StrArr(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function Render(c: Core): O {
  if c.threw then OStr(U("Outside"))
  else OObj([(U("manifest_valid"), OBool(c.valid)), (U("has_hard_binding"), OBool(c.hasHard)), (U("has_actions"), OBool(c.hasActions)), (U("assertion_count"), OInt(c.count)), (U("missing_elements"), StrArr(c.missing))])
}
method TwinComputeFull(pp: J) returns (o: O) {
  var c := TwinCompute(pp);
  o := Render(c);
}
method AssertSpec(pp: J) {
  hide *;
  var c := TwinCompute(pp);
  assert c.threw <==> Throws123(pp);
  assert !c.threw ==> c.hasHard == HasHard(LabelsOf(pp));
  assert !c.threw ==> c.hasActions == HasActions(LabelsOf(pp));
  assert !c.threw ==> c.count == |LabelsOf(pp)|;
  assert !c.threw ==> (c.valid <==> ClaimWellFormed(pp) && HasHard(LabelsOf(pp)) && SigRefPresent(pp));
  assert !c.threw ==> c.missing == (if !ClaimWellFormed(pp) then [U("CLAIM_GENERATOR_FORMAT_OR_INSTANCEID")] else []) + (if !HasHard(LabelsOf(pp)) then [U("HARD_BINDING_HASH_ASSERTION")] else []) + (if !SigRefPresent(pp) then [U("CLAIM_SIGNATURE_REFERENCE")] else []);
}

// ---- witness lemmas ----
lemma ULen(t: string)
  ensures |U(t)| == |t|
{
}
lemma WitnessLabels()
  ensures HasHard([JStr(U("c2pa.hash.data"))]) && HasHard([JStr(U("c2pa.hash.bmff"))]) && HasHard([JStr(U("c2pa.actions")), JStr(U("c2pa.hash.data"))])
  ensures !HasHard([]) && !HasHard([JNum(1.0, U("1"))]) && !HasActions([]) && !HasActions([JNum(1.0, U("1"))])
  ensures HasActions([JStr(U("c2pa.actions"))]) && HasActions([JStr(U("c2pa.actions.v2"))])
{
  var a := [JStr(U("c2pa.hash.data"))];
  assert a[0].JStr? && a[0].s == U("c2pa.hash.data");
  assert HasHard(a);
  var b := [JStr(U("c2pa.hash.bmff"))];
  assert b[0].JStr? && b[0].s == U("c2pa.hash.bmff");
  assert HasHard(b);
  var c := [JStr(U("c2pa.actions")), JStr(U("c2pa.hash.data"))];
  assert c[1].JStr? && c[1].s == U("c2pa.hash.data");
  assert HasHard(c);
  assert !HasHard([]);
  var d := [JNum(1.0, U("1"))];
  assert !d[0].JStr?;
  assert !HasHard(d) && !HasActions(d) && !HasActions([]);
  var e := [JStr(U("c2pa.actions"))];
  assert e[0].JStr? && e[0].s == U("c2pa.actions");
  assert HasActions(e);
  var f := [JStr(U("c2pa.actions.v2"))];
  assert f[0].JStr? && f[0].s == U("c2pa.actions.v2");
  assert HasActions(f);
}
lemma WitnessValid()
  ensures !Compute(JObj([U("claim_generator"), U("claim"), U("assertions"), U("signature")],
      [JStr(U("gen")), JObj([U("format"), U("instanceID")], [JStr(U("image/jpeg")), JStr(U("xmp:iid:1"))]),
       JArr([JObj([U("label")], [JStr(U("c2pa.hash.data"))])]), JObj([U("present")], [JBool(true)])])).threw
  ensures Compute(JObj([U("claim_generator"), U("claim"), U("assertions"), U("signature")],
      [JStr(U("gen")), JObj([U("format"), U("instanceID")], [JStr(U("image/jpeg")), JStr(U("xmp:iid:1"))]),
       JArr([JObj([U("label")], [JStr(U("c2pa.hash.data"))])]), JObj([U("present")], [JBool(true)])])).valid
{
  ULen("gen"); ULen("image/jpeg"); ULen("xmp:iid:1"); ULen("c2pa.hash.data");
  WitnessLabels();
  var cl := JObj([U("format"), U("instanceID")], [JStr(U("image/jpeg")), JStr(U("xmp:iid:1"))]);
  var ass := JArr([JObj([U("label")], [JStr(U("c2pa.hash.data"))])]);
  var sig := JObj([U("present")], [JBool(true)]);
  var pp := JObj([U("claim_generator"), U("claim"), U("assertions"), U("signature")], [JStr(U("gen")), cl, ass, sig]);
  assert !Throws123(pp);
  assert Prop(pp, U("claim_generator")) == JStr(U("gen"));
  assert ClaimOf(pp) == cl;
  assert Prop(cl, U("format")) == JStr(U("image/jpeg"));
  assert Prop(cl, U("instanceID")) == JStr(U("xmp:iid:1"));
  assert ClaimWellFormed(pp);
  assert AssertionsArr(pp) == [JObj([U("label")], [JStr(U("c2pa.hash.data"))])];
  assert Prop(JObj([U("label")], [JStr(U("c2pa.hash.data"))]), U("label")) == JStr(U("c2pa.hash.data"));
  assert Truthy(JObj([U("label")], [JStr(U("c2pa.hash.data"))]));
  assert Truthy(JStr(U("c2pa.hash.data")));
  assert LabelsOf(pp) == [JStr(U("c2pa.hash.data"))];
  assert HasHard(LabelsOf(pp));
  assert PropOpt(pp, U("signature")) == Some(sig);
  assert Truthy(sig);
  assert Prop(sig, U("present")) == JBool(true);
  assert SigRefPresent(pp);
  assert Compute(pp).valid && !Compute(pp).threw;
}
lemma WitnessThrow()
  ensures Throws123(JNull) && Throws123(JObj([U("claim"), U("claim_generator")], [JNull, JStr(U("g"))]))
  ensures !Throws123(JObj([U("claim")], [JNull])) && !Throws123(JObj([U("claim")], [JUndef])) && !Throws123(JObj([U("claim")], [JStr(U("x"))]))
{
}
