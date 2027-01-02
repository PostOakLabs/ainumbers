// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}

// Saleable returns verification: identifiers, lot, transaction anchor,
// seller authorisation and resale window.
datatype Out = Out(
  matched: bool,
  verdict: seq<char>,
  reason: seq<char>,
  id_match: bool,
  lot_match: bool,
  txn_anchored: bool
)

function StartsWith(s: seq<int>, prefix: seq<int>): bool
  decreases |s|, |prefix|
{
  if |prefix| > |s| then false
  else if prefix == [] then true
  else s[0] == prefix[0] && StartsWith(s[1..], prefix[1..])
}

predicate TxnAnchored(h: J)
{
  h.JStr? && StartsWith(h.s, U("sha256:"))
}

function Verdict(authorized: bool, matched: bool, windowBlocked: bool): seq<char> {
  if !authorized then "REFUSE"
  else if !matched then "REFUSE"
  else if windowBlocked then "REFUSE"
  else "ACCEPT"
}

function Reason(authorized: bool, matched: bool, windowBlocked: bool): seq<char> {
  if !authorized then "UNAUTHORIZED_TRADING_PARTNER"
  else if !matched then "NO_MATCH_TO_ORIGINAL_TRANSACTION"
  else if windowBlocked then "OUTSIDE_RESALE_WINDOW"
  else "VERIFIED"
}

predicate Matched(rs: J, os: J, rl: J, ol: J, h: J)
{
  StrictEq(rs, os) && StrictEq(rl, ol) && TxnAnchored(h)
}

method TwinCompute(rs: J, os: J, rl: J, ol: J, h: J, auth: J, window: J) returns (o: Out)
  ensures o.matched == Matched(rs, os, rl, ol, h)
  ensures o.verdict == Verdict(Truthy(auth), Matched(rs, os, rl, ol, h), window == JBool(false))
  ensures o.reason == Reason(Truthy(auth), Matched(rs, os, rl, ol, h), window == JBool(false))
  ensures o.id_match == StrictEq(rs, os)
  ensures o.lot_match == StrictEq(rl, ol)
  ensures o.txn_anchored == TxnAnchored(h)
{
  var idMatch := StrictEq(rs, os);
  var lotMatch := StrictEq(rl, ol);
  var anchored := TxnAnchored(h);
  var m := idMatch && lotMatch && anchored;
  var authorized := Truthy(auth);
  var blocked := window == JBool(false);
  o := Out(m, Verdict(authorized, m, blocked), Reason(authorized, m, blocked), idMatch, lotMatch, anchored);
}

method TwinComputeFull(rs: J, os: J, rl: J, ol: J, h: J, auth: J, window: J) returns (o: Out)
{
  o := TwinCompute(rs, os, rl, ol, h, auth, window);
}

function ComputeOut(rs: J, os: J, rl: J, ol: J, h: J, authorized: bool, windowBlocked: bool): Out
{
  var idMatch := StrictEq(rs, os);
  var lotMatch := StrictEq(rl, ol);
  var anchored := TxnAnchored(h);
  Out(idMatch && lotMatch && anchored,
      Verdict(authorized, idMatch && lotMatch && anchored, windowBlocked),
      Reason(authorized, idMatch && lotMatch && anchored, windowBlocked),
      idMatch, lotMatch, anchored)
}

const X: J := JStr([88])
const Y: J := JStr([89])
const L: J := JStr([76])
const HOk: J := JStr([115, 104, 97, 50, 53, 54, 58, 97, 98, 99])
const HOther: J := JNull

lemma Constants()
  ensures TxnAnchored(HOk)
  ensures !TxnAnchored(HOther)
{
  assert U("sha256:") == [115, 104, 97, 50, 53, 54, 58];
  assert HOk.s[1..][1..][1..][1..][1..][1..][1..] == [97, 98, 99];
}

lemma WitnessTwinComputeFullBranches()
  ensures ComputeOut(X, X, L, L, HOk, true, false).matched
  ensures ComputeOut(X, X, L, L, HOk, true, false).verdict == "ACCEPT"
  ensures ComputeOut(X, X, L, L, HOk, true, false).reason == "VERIFIED"
  ensures !(ComputeOut(X, Y, L, L, HOk, true, false).matched)
  ensures ComputeOut(X, Y, L, L, HOk, true, false).verdict == "REFUSE"
  ensures ComputeOut(X, Y, L, L, HOk, true, false).reason == "NO_MATCH_TO_ORIGINAL_TRANSACTION"
  ensures ComputeOut(X, X, L, L, HOk, false, false).matched
  ensures ComputeOut(X, X, L, L, HOk, false, false).verdict == "REFUSE"
  ensures ComputeOut(X, X, L, L, HOk, false, false).reason == "UNAUTHORIZED_TRADING_PARTNER"
  ensures ComputeOut(X, X, L, L, HOk, true, true).matched
  ensures ComputeOut(X, X, L, L, HOk, true, true).verdict == "REFUSE"
  ensures ComputeOut(X, X, L, L, HOk, true, true).reason == "OUTSIDE_RESALE_WINDOW"
  ensures ComputeOut(X, X, L, L, HOther, true, false).txn_anchored == false
  ensures !ComputeOut(X, X, L, L, HOther, true, false).matched
  ensures ComputeOut(X, X, L, L, HOther, true, false).verdict == "REFUSE"
  ensures ComputeOut(X, X, L, L, HOther, true, false).reason == "NO_MATCH_TO_ORIGINAL_TRANSACTION"
  ensures ComputeOut(X, X, L, L, HOk, false, true).reason == "UNAUTHORIZED_TRADING_PARTNER"
  ensures ComputeOut(X, Y, L, L, HOk, false, false).reason == "UNAUTHORIZED_TRADING_PARTNER"
{
  Constants();
}

method WitnessTwinComputeFullAgreement()
{
  var accept := TwinCompute(X, X, L, L, HOk, JBool(true), JUndef);
  Constants();
  assert accept == ComputeOut(X, X, L, L, HOk, true, false);
  var noMatch := TwinCompute(X, Y, L, L, HOk, JBool(true), JUndef);
  assert noMatch == ComputeOut(X, Y, L, L, HOk, true, false);
  var unauth := TwinCompute(X, X, L, L, HOk, JBool(false), JUndef);
  assert unauth == ComputeOut(X, X, L, L, HOk, false, false);
  var outside := TwinCompute(X, X, L, L, HOk, JBool(true), JBool(false));
  assert outside == ComputeOut(X, X, L, L, HOk, true, true);
}

method Witness()
{
  Constants();
  var y := JBool(true);
  var n := JBool(false);
  var base := TwinCompute(X, X, L, L, HOk, y, JUndef);
  assert base.matched;
  assert base.id_match;
  assert base.lot_match;
  assert base.txn_anchored;
  assert base.verdict == "ACCEPT";
  assert base.reason == "VERIFIED";

  var unauth := TwinCompute(X, Y, L, L, HOther, n, n);
  assert !unauth.matched;
  assert unauth.verdict == "REFUSE";
  assert unauth.reason == "UNAUTHORIZED_TRADING_PARTNER";

  var nomatch := TwinCompute(X, Y, L, L, HOk, y, JUndef);
  assert !nomatch.matched;
  assert nomatch.verdict == "REFUSE";
  assert nomatch.reason == "NO_MATCH_TO_ORIGINAL_TRANSACTION";

  var outside := TwinCompute(X, X, L, L, HOk, y, n);
  assert outside.matched;
  assert outside.verdict == "REFUSE";
  assert outside.reason == "OUTSIDE_RESALE_WINDOW";

  var undefBoth := TwinCompute(JUndef, JUndef, L, L, HOther, y, JUndef);
  assert undefBoth.id_match;
  assert !undefBoth.matched;
  assert undefBoth.reason == "NO_MATCH_TO_ORIGINAL_TRANSACTION";

  var nullVsUndef := TwinCompute(JNull, JUndef, L, L, HOk, y, JUndef);
  assert !nullVsUndef.id_match;
  assert nullVsUndef.reason == "NO_MATCH_TO_ORIGINAL_TRANSACTION";

  var nullBoth := TwinCompute(JNull, JNull, L, L, HOk, y, JUndef);
  assert nullBoth.id_match;
  assert nullBoth.matched;
  assert nullBoth.verdict == "ACCEPT";

  var hashNonString := TwinCompute(X, X, L, L, HOther, y, JUndef);
  assert !hashNonString.txn_anchored;
  assert !hashNonString.matched;
}

method AssertSpec(rs: J, os: J, rl: J, ol: J, h: J, auth: J, window: J)
{
  var o := TwinCompute(rs, os, rl, ol, h, auth, window);
  assert o.matched == Matched(rs, os, rl, ol, h);
  assert o.verdict == Verdict(Truthy(auth), Matched(rs, os, rl, ol, h), window == JBool(false));
  assert o.reason == Reason(Truthy(auth), Matched(rs, os, rl, ol, h), window == JBool(false));
  assert o.id_match == StrictEq(rs, os);
  assert o.lot_match == StrictEq(rl, ol);
  assert o.txn_anchored == TxnAnchored(h);
}
