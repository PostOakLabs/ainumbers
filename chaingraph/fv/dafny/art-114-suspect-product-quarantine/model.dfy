// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
// Number(v) for text, lists and objects is JavaScript's; the model takes it as a parameter.
datatype Cv = Pos | NotPos | Throws
datatype Len = Has | Empty | Fails
// Does counterfeit_indicators.length > 0 hold, as JavaScript reads it?
function Length(v: Opt, pos: J -> Cv): Len {
  if v.None? then Empty else
    match v.v
    case JNull => Fails
    case JBool(b) => Empty
    case JNum(r, t) => Empty
    case JStr(s) => if |s| > 0 then Has else Empty
    case JArr(a) => if |a| > 0 then Has else Empty
    case JObj(o) =>
      var n := Get(v.v, "length");
      if n.None? then Empty else
        match n.v
        case JNull => Empty
        case JBool(b) => if b then Has else Empty
        case JNum(r, t) => if r > 0.0 then Has else Empty
        case JStr(s) => FromCv(pos(n.v))
        case JArr(a) => FromCv(pos(n.v))
        case JObj(q) => FromCv(pos(n.v))
}
function FromCv(c: Cv): Len { if c.Pos? then Has else if c.NotPos? then Empty else Fails }
datatype Out = Fault_ | Done(status: string, actions: seq<string>)
function Model(pp: J, pos: J -> Cv): Out {
  if pp.JNull? then Fault_ else
    var len := Length(Get(pp, "counterfeit_indicators"), pos);
    var vf := Get(pp, "verification_failed") == Some(JBool(true));
    var iu := Get(pp, "identifier_unmatched") == Some(JBool(true));
    // The length is read in every case: by the first test, or by the second when a flag already made it suspect.
    if len.Fails? then Fault_ else
      var suspect := vf || iu || len.Has?;
      var illegitimate := suspect && len.Has?;
      var actions := (if suspect then ["QUARANTINE", "INVESTIGATE"] else []) + (if illegitimate then ["FDA_FORM_3911_72H", "NOTIFY_TRADING_PARTNERS"] else []);
      Done(if illegitimate then "ILLEGITIMATE" else if suspect then "SUSPECT" else "CLEARED", actions)
}
// SPEC
predicate Converted(v: J) { v.JStr? || v.JArr? || v.JObj? }
// The indicator value has a length above zero.
predicate Listed(pp: J, pos: J -> Cv) {
  var v := Get(pp, "counterfeit_indicators");
  v.Some? &&
  ((v.v.JStr? && v.v.s != []) || (v.v.JArr? && v.v.a != []) ||
   (v.v.JObj? && var n := Get(v.v, "length"); n.Some? && (n.v == JBool(true) || (n.v.JNum? && n.v.r > 0.0) || (Converted(n.v) && pos(n.v) == Cv.Pos))))
}
predicate Broken(pp: J, pos: J -> Cv) {
  var v := Get(pp, "counterfeit_indicators");
  pp == JNull || (v.Some? && (v.v == JNull || (v.v.JObj? && var n := Get(v.v, "length"); n.Some? && Converted(n.v) && pos(n.v) == Cv.Throws)))
}
predicate Flagged(pp: J) { Get(pp, "verification_failed") == Some(JBool(true)) || Get(pp, "identifier_unmatched") == Some(JBool(true)) }
method TwinCompute(pp: J, pos: J -> Cv) returns (o: Out)
  ensures o.Fault_? <==> Broken(pp, pos)
  ensures o.Done? ==> (o.status == "ILLEGITIMATE" <==> Listed(pp, pos))
  ensures o.Done? ==> (o.status == "SUSPECT" <==> Flagged(pp) && !Listed(pp, pos))
  ensures o.Done? ==> (o.status == "CLEARED" <==> !Flagged(pp) && !Listed(pp, pos))
  ensures o.Done? && Listed(pp, pos) ==> |o.actions| == 4
  ensures o.Done? && Listed(pp, pos) && |o.actions| > 0 ==> o.actions[0] == "QUARANTINE"
  ensures o.Done? && Listed(pp, pos) && |o.actions| > 1 ==> o.actions[1] == "INVESTIGATE"
  ensures o.Done? && Listed(pp, pos) && |o.actions| > 2 ==> o.actions[2] == "FDA_FORM_3911_72H"
  ensures o.Done? && Listed(pp, pos) && |o.actions| > 3 ==> o.actions[3] == "NOTIFY_TRADING_PARTNERS"
  ensures o.Done? && Flagged(pp) && !Listed(pp, pos) ==> |o.actions| == 2
  ensures o.Done? && Flagged(pp) && !Listed(pp, pos) && |o.actions| > 0 ==> o.actions[0] == "QUARANTINE"
  ensures o.Done? && Flagged(pp) && !Listed(pp, pos) && |o.actions| > 1 ==> o.actions[1] == "INVESTIGATE"
  ensures o.Done? && !Flagged(pp) && !Listed(pp, pos) ==> |o.actions| == 0
{
  o := Model(pp, pos);
}
method AssertSpec(pp: J, pos: J -> Cv) {
  hide *;
  var o := TwinCompute(pp, pos);
  assert o.Fault_? <==> Broken(pp, pos);
  assert o.Done? ==> (o.status == "ILLEGITIMATE" <==> Listed(pp, pos));
  assert o.Done? ==> (o.status == "SUSPECT" <==> Flagged(pp) && !Listed(pp, pos));
  assert o.Done? ==> (o.status == "CLEARED" <==> !Flagged(pp) && !Listed(pp, pos));
  assert o.Done? && Listed(pp, pos) ==> |o.actions| == 4;
  assert o.Done? && Listed(pp, pos) && |o.actions| > 0 ==> o.actions[0] == "QUARANTINE";
  assert o.Done? && Listed(pp, pos) && |o.actions| > 1 ==> o.actions[1] == "INVESTIGATE";
  assert o.Done? && Listed(pp, pos) && |o.actions| > 2 ==> o.actions[2] == "FDA_FORM_3911_72H";
  assert o.Done? && Listed(pp, pos) && |o.actions| > 3 ==> o.actions[3] == "NOTIFY_TRADING_PARTNERS";
  assert o.Done? && Flagged(pp) && !Listed(pp, pos) ==> |o.actions| == 2;
  assert o.Done? && Flagged(pp) && !Listed(pp, pos) && |o.actions| > 0 ==> o.actions[0] == "QUARANTINE";
  assert o.Done? && Flagged(pp) && !Listed(pp, pos) && |o.actions| > 1 ==> o.actions[1] == "INVESTIGATE";
  assert o.Done? && !Flagged(pp) && !Listed(pp, pos) ==> |o.actions| == 0;
}
lemma ExampleCleared(pos: J -> Cv)
  ensures Model(JObj([]), pos) == Done("CLEARED", [])
{}
lemma ExampleConversion()
{
  assert FromCv(Cv.Pos) == Has && FromCv(Cv.NotPos) == Empty && FromCv(Cv.Throws) == Fails;
}
