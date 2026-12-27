datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// Product and quotient are opaque so the solver treats them as terms; ExampleCommon checks them.
opaque function Mul(a: real, b: real): real { a * b }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
function Abs(x: real): real { if x < 0.0 then -x else x }
lemma ExampleCommon()
  ensures Mul(6.0, 2.0) == 12.0 && Div(6.0, 2.0) == 3.0 && Abs(-2.0) == 2.0 && Abs(2.0) == 2.0
  ensures Get(JN, "a") == JU
{
  reveal Mul();
  reveal Div();
}
predicate Truth(j: J) {
  j.JO? || j.JA? || (j.JB? && j.b) || (j.JNum? && j.r != 0.0) || (j.JS? && |j.s| != 0)
}
function Components(p: J): J { if Get(p,"covered_components").JU? then JA([]) else Get(p,"covered_components") }
function Tag(p: J, text: J -> string): string {
  var a := Get(p,"expected_tag");
  if a.JU? then "web-bot-auth" else text(a)
}
function AgeLimit(p: J, number: J -> Opt<real>): Opt<real> {
  var a := Get(p,"max_age_s");
  if a.JU? then Some(3600.0) else number(a)
}
function Starts(s: string, t: string): bool { |s| >= |t| && s[..|t|] == t }
function Has(s: string,t: string): bool
  decreases |s|
{
  if Starts(s,t) then true else if |s| == 0 then false else Has(s[1..],t)
}
predicate SearchTag(p: J, text: J -> string) {
  var s := Get(p,"signature_params");
  s.JS? && Has(s.s,"tag=\""+Tag(p,text)+"\"")
}
predicate Alg(p: J) { Get(p,"alg") == JS("ed25519") }
predicate Eligible(p: J) {
  Alg(p) && Truth(Get(p,"public_key_jwk")) && Truth(Get(p,"signature_b64")) && Components(p).JA? && Truth(Get(p,"signature_params"))
}
predicate Clocks(p: J) { Get(p,"created").JNum? && Get(p,"now_unix").JNum? }
function Clock(p: J,k: string): real { var v := Get(p,k); if v.JNum? then v.r else 0.0 }
function Age(p: J,fl: real -> real): real { fl(Clock(p,"now_unix")-Clock(p,"created")) }
function Applies(p: J,number: J -> Opt<real>,fl: real -> real): bool {
  var limit := AgeLimit(p,number); var age := Age(p,fl);
  limit.Some? && age <= limit.x && age >= -300.0
}
function ClockResult(p: J,number: J -> Opt<real>,fl: real -> real): Opt<bool> {
  if Clocks(p) then Some(Applies(p,number,fl)) else Nil
}
predicate OutOfScope(p: J) {
  !p.JO? || Abs(Clock(p,"created")) > 9007199254740991.0 || Abs(Clock(p,"now_unix")) > 9007199254740991.0
}
datatype Out = Out(signature_cryptographically_valid: bool, alg_ok: bool, tag_ok: bool, fresh_: Opt<bool>, verdict: string)
datatype Result = Outside | Done(d: Out)
method TwinCompute(p: J, verification: bool, number: J -> Opt<real>, text: J -> string, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> !p.JO? || Abs(Clock(p,"created")) > 9007199254740991.0 || Abs(Clock(p,"now_unix")) > 9007199254740991.0
  ensures o.Done? && Get(p,"alg") == JS("ed25519") ==> o.d.alg_ok
  ensures o.Done? && Get(p,"alg") != JS("ed25519") ==> !o.d.alg_ok
  ensures o.Done? ==> (o.d.tag_ok <==> Get(p,"signature_params").JS? && Has(Get(p,"signature_params").s,"tag=\""+Tag(p,text)+"\""))
  ensures o.Done? && !Clocks(p) ==> o.d.fresh_ == Nil
  ensures o.Done? && Clocks(p) ==> o.d.fresh_ == Some(AgeLimit(p,number).Some? && Age(p,fl) <= AgeLimit(p,number).x && Age(p,fl) >= -300.0)
  ensures o.Done? && !Eligible(p) ==> !o.d.signature_cryptographically_valid
  ensures o.Done? && Eligible(p) && verification ==> o.d.signature_cryptographically_valid
  ensures o.Done? ==> (o.d.signature_cryptographically_valid <==> verification && Get(p,"alg") == JS("ed25519") && Truth(Get(p,"public_key_jwk")) && Truth(Get(p,"signature_b64")) && Components(p).JA? && Truth(Get(p,"signature_params")))
  ensures o.Done? && o.d.signature_cryptographically_valid && o.d.alg_ok && o.d.tag_ok && o.d.fresh_ != Some(false) ==> o.d.verdict == "ACCEPT"
  ensures o.Done? && !(o.d.signature_cryptographically_valid && o.d.alg_ok && o.d.tag_ok && o.d.fresh_ != Some(false)) ==> o.d.verdict == "REFUSE"
{
  if OutOfScope(p) { return Outside; }
  var a := Alg(p);
  var t := SearchTag(p,text);
  var f := ClockResult(p,number,fl);
  var v := if Eligible(p) then verification else false;
  var verdict := if v && a && t && f != Some(false) then "ACCEPT" else "REFUSE";
  o := Done(Out(v,a,t,f,verdict));
}
lemma ExampleBounds()
  ensures ClockResult(JO([],map["created":=JNum(1000.0),"now_unix":=JNum(700.0)]),j=>Nil,x=>x) == Some(true)
  ensures ClockResult(JO([],map["created":=JNum(1000.0),"now_unix":=JNum(699.0)]),j=>Nil,x=>x) == Some(false)
  ensures ClockResult(JO([],map["created":=JNum(1000.0),"now_unix":=JNum(4600.0)]),j=>Nil,x=>x) == Some(true)
  ensures ClockResult(JO([],map["created":=JNum(1000.0),"now_unix":=JNum(4601.0)]),j=>Nil,x=>x) == Some(false)
  ensures ClockResult(JO([],map["created":=JNum(1000.0)]),j=>Nil,x=>x) == Nil
{
}
lemma ExampleText()
  ensures Has("ab","b") && !Has("ab","c") && Has("abc","ab") && Has("a","a")
  ensures Tag(JO([],map[]),j=>"x") == "web-bot-auth"
  ensures !Truth(JNum(0.0)) && Truth(JNum(1.0)) && !Truth(JS("")) && Truth(JS("abc"))
{
  assert Has("b","b");
  assert !Has("","c");
  assert !Has("b","c");
}
lemma ExampleGate()
  ensures Eligible(JO([],map["alg":=JS("ed25519"),"signature_params":=JS("params"),"signature_b64":=JS("example"),"public_key_jwk":=JO([],map[])]))
  ensures !Eligible(JO([],map["alg":=JS("ed25519"),"signature_params":=JS("params"),"signature_b64":=JS("example"),"public_key_jwk":=JO([],map[]),"covered_components":=JN]))
  ensures !Eligible(JO([],map["alg":=JS("ed25519"),"signature_params":=JS("params"),"signature_b64":=JS("example")]))
{
}

lemma ExampleClockRange()
  ensures OutOfScope(JO([],map["created":=JNum(9007199254740992.0)])) && !OutOfScope(JO([],map["created":=JNum(9007199254740991.0)]))
{
}

method AssertSpec(p: J, verification: bool, number: J -> Opt<real>, text: J -> string, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, verification, number, text, fl);
  assert o.Outside? <==> !p.JO? || Abs(Clock(p,"created")) > 9007199254740991.0 || Abs(Clock(p,"now_unix")) > 9007199254740991.0;
  assert o.Done? && Get(p,"alg") == JS("ed25519") ==> o.d.alg_ok;
  assert o.Done? && Get(p,"alg") != JS("ed25519") ==> !o.d.alg_ok;
  assert o.Done? ==> (o.d.tag_ok <==> Get(p,"signature_params").JS? && Has(Get(p,"signature_params").s,"tag=\""+Tag(p,text)+"\""));
  assert o.Done? && !Clocks(p) ==> o.d.fresh_ == Nil;
  assert o.Done? && Clocks(p) ==> o.d.fresh_ == Some(AgeLimit(p,number).Some? && Age(p,fl) <= AgeLimit(p,number).x && Age(p,fl) >= -300.0);
  assert o.Done? && !Eligible(p) ==> !o.d.signature_cryptographically_valid;
  assert o.Done? && Eligible(p) && verification ==> o.d.signature_cryptographically_valid;
  assert o.Done? ==> (o.d.signature_cryptographically_valid <==> verification && Get(p,"alg") == JS("ed25519") && Truth(Get(p,"public_key_jwk")) && Truth(Get(p,"signature_b64")) && Components(p).JA? && Truth(Get(p,"signature_params")));
  assert o.Done? && o.d.signature_cryptographically_valid && o.d.alg_ok && o.d.tag_ok && o.d.fresh_ != Some(false) ==> o.d.verdict == "ACCEPT";
  assert o.Done? && !(o.d.signature_cryptographically_valid && o.d.alg_ok && o.d.tag_ok && o.d.fresh_ != Some(false)) ==> o.d.verdict == "REFUSE";
}
