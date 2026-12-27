datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
datatype Num = NaN | PosInf | NegInf | Fin(v: real)
datatype Out = Out(format_ok: bool, spread_ok: Opt<bool>, fresh_: Opt<bool>, already_used: bool, nonce_valid: bool, verdict: string)
datatype Result = TypeFault | Ok(d: Out)

predicate UrlChar(c: char) { 'A' <= c <= 'Z' || 'a' <= c <= 'z' || '0' <= c <= '9' || c == '_' || c == '-' }
predicate FormatOk(nonce: J) {
  nonce.JS? && |nonce.s| != 0 && (forall i :: 0 <= i < |nonce.s| ==> UrlChar(nonce.s[i])) && (|nonce.s| * 3) / 4 >= 16
}
// The default applies only when the key is missing; `<=` converts anything else with Number().
function MaxAge(pp: J, num: J -> Num): Num { if Get(pp, "max_age_s").JU? then Fin(3600.0) else num(Get(pp, "max_age_s")) }
predicate AtMost(x: real, limit: Num) { limit.PosInf? || (limit.Fin? && x <= limit.v) }
// `fl` rounds a real to the nearest double.
function Spread(created: J, expires: J, fl: real -> real): Opt<bool> {
  if created.JNum? && expires.JNum? then Some(fl(expires.r - created.r) > 0.0 && fl(expires.r - created.r) <= 480.0) else Nil
}
function Fresh(created: J, now: J, limit: Num, spread: Opt<bool>, fl: real -> real): Opt<bool> {
  if created.JNum? && now.JNum? then Some(AtMost(fl(now.r - created.r), limit) && fl(now.r - created.r) >= -300.0 && spread == Some(true)) else Nil
}
predicate AlreadyUsed(flag: J, seen: J, nonce: J) { flag == JB(true) || (seen.JA? && nonce.JS? && nonce in seen.a) }
predicate Evaluated(seen: J, flag: J) { seen.JA? || flag.JB? }
predicate ChecksPass(format: bool, isFresh: Opt<bool>, used: bool) { format && isFresh == Some(true) && !used }
function Verdict(valid: bool, pass: bool): string { if valid then "ACCEPT" else if pass then "REPLAY_CHECK_NOT_EVALUATED" else "REFUSE" }

method TwinCompute(pp: J, num: J -> Num, fl: real -> real) returns (o: Result)
  ensures o.TypeFault? <==> pp.JU? || pp.JN?
  ensures o.Ok? ==> (o.d.format_ok <==> Get(pp, "nonce").JS? && |Get(pp, "nonce").s| >= 22 && (forall i :: 0 <= i < |Get(pp, "nonce").s| ==> UrlChar(Get(pp, "nonce").s[i])))
  ensures o.Ok? ==> (o.d.spread_ok.Nil? <==> !Get(pp, "created").JNum? || !Get(pp, "expires").JNum?)
  ensures o.Ok? && Get(pp, "created").JNum? && Get(pp, "expires").JNum? ==> o.d.spread_ok == Some(0.0 < fl(Get(pp, "expires").r - Get(pp, "created").r) <= 480.0)
  ensures o.Ok? ==> (o.d.fresh_.Nil? <==> !Get(pp, "created").JNum? || !Get(pp, "now_unix").JNum?)
  ensures o.Ok? && Get(pp, "created").JNum? && Get(pp, "now_unix").JNum? ==> o.d.fresh_.Some? && (o.d.fresh_.x <==> AtMost(fl(Get(pp, "now_unix").r - Get(pp, "created").r), MaxAge(pp, num)) && fl(Get(pp, "now_unix").r - Get(pp, "created").r) >= -300.0 && o.d.spread_ok == Some(true))
  ensures o.Ok? ==> (o.d.already_used <==> Get(pp, "nonce_already_used") == JB(true) || (Get(pp, "seen_nonces").JA? && Get(pp, "nonce").JS? && Get(pp, "nonce") in Get(pp, "seen_nonces").a))
  ensures o.Ok? ==> (o.d.nonce_valid <==> o.d.format_ok && o.d.fresh_ == Some(true) && !o.d.already_used && (Get(pp, "seen_nonces").JA? || Get(pp, "nonce_already_used").JB?))
  ensures o.Ok? ==> (o.d.verdict == "ACCEPT" <==> o.d.nonce_valid)
  ensures o.Ok? ==> (o.d.verdict == "REPLAY_CHECK_NOT_EVALUATED" <==> o.d.format_ok && o.d.fresh_ == Some(true) && !o.d.already_used && !Get(pp, "seen_nonces").JA? && !Get(pp, "nonce_already_used").JB?)
  ensures o.Ok? ==> (o.d.verdict == "REFUSE" <==> !o.d.format_ok || o.d.fresh_ != Some(true) || o.d.already_used)
{
  if pp.JU? || pp.JN? { return TypeFault; }
  var nonce := Get(pp, "nonce");
  var created := Get(pp, "created");
  var seen := Get(pp, "seen_nonces");
  var flag := Get(pp, "nonce_already_used");
  var format := FormatOk(nonce);
  var spread := Spread(created, Get(pp, "expires"), fl);
  var isFresh := Fresh(created, Get(pp, "now_unix"), MaxAge(pp, num), spread, fl);
  var used := AlreadyUsed(flag, seen, nonce);
  var pass := ChecksPass(format, isFresh, used);
  var valid := pass && Evaluated(seen, flag);
  Words();
  o := Ok(Out(format, spread, isFresh, used, valid, Verdict(valid, pass)));
}
lemma Words()
  ensures "ACCEPT" != "REFUSE" && "ACCEPT" != "REPLAY_CHECK_NOT_EVALUATED" && "REFUSE" != "REPLAY_CHECK_NOT_EVALUATED"
{ assert "ACCEPT"[0] != "REFUSE"[0]; assert "ACCEPT"[0] != "REPLAY_CHECK_NOT_EVALUATED"[0]; assert "REFUSE"[2] != "REPLAY_CHECK_NOT_EVALUATED"[2]; }

// ---------- examples: each one can be false ----------
function Same(x: real): real { x }
lemma ExampleSpreadEdges()
  ensures Spread(JNum(0.0), JNum(480.0), Same) == Some(true) && Spread(JNum(0.0), JNum(481.0), Same) == Some(false) && Spread(JNum(0.0), JNum(0.0), Same) == Some(false)
{ }
lemma ExampleAgeEdges()
  ensures Fresh(JNum(0.0), JNum(3600.0), Fin(3600.0), Some(true), Same) == Some(true)
  ensures Fresh(JNum(0.0), JNum(3601.0), Fin(3600.0), Some(true), Same) == Some(false)
  ensures Fresh(JNum(300.0), JNum(0.0), Fin(3600.0), Some(true), Same) == Some(true)
  ensures Fresh(JNum(301.0), JNum(0.0), Fin(3600.0), Some(true), Same) == Some(false)
  ensures Fresh(JNum(0.0), JNum(0.0), NaN, Some(true), Same) == Some(false)
{ }
lemma ExampleChars()
  ensures UrlChar('A') && UrlChar('Z') && UrlChar('a') && UrlChar('z') && UrlChar('0') && UrlChar('9') && UrlChar('_') && UrlChar('-') && !UrlChar('=') && !UrlChar('+') && !UrlChar('/')
  ensures MaxAge(JO([], map[]), (v: J) => NaN) == Fin(3600.0)
{ }
lemma ExampleStore()
  ensures AlreadyUsed(JB(true), JU, JU) && !AlreadyUsed(JB(false), JU, JS("n")) && AlreadyUsed(JU, JA([JS("n")]), JS("n")) && !AlreadyUsed(JU, JA([JS("m")]), JS("n"))
  ensures Evaluated(JA([]), JU) && Evaluated(JU, JB(false)) && !Evaluated(JU, JS("true"))
  ensures Verdict(false, true) == "REPLAY_CHECK_NOT_EVALUATED" && Verdict(false, false) == "REFUSE"
{ assert "m"[0] != "n"[0]; assert JA([JS("n")]).a[0] == JS("n"); }

method AssertSpec(pp: J, num: J -> Num, fl: real -> real)
{
  hide *;
  var o := TwinCompute(pp, num, fl);
  assert o.TypeFault? <==> pp.JU? || pp.JN?;
  assert o.Ok? ==> (o.d.format_ok <==> Get(pp, "nonce").JS? && |Get(pp, "nonce").s| >= 22 && (forall i :: 0 <= i < |Get(pp, "nonce").s| ==> UrlChar(Get(pp, "nonce").s[i])));
  assert o.Ok? ==> (o.d.spread_ok.Nil? <==> !Get(pp, "created").JNum? || !Get(pp, "expires").JNum?);
  assert o.Ok? && Get(pp, "created").JNum? && Get(pp, "expires").JNum? ==> o.d.spread_ok == Some(0.0 < fl(Get(pp, "expires").r - Get(pp, "created").r) <= 480.0);
  assert o.Ok? ==> (o.d.fresh_.Nil? <==> !Get(pp, "created").JNum? || !Get(pp, "now_unix").JNum?);
  assert o.Ok? && Get(pp, "created").JNum? && Get(pp, "now_unix").JNum? ==> o.d.fresh_.Some? && (o.d.fresh_.x <==> AtMost(fl(Get(pp, "now_unix").r - Get(pp, "created").r), MaxAge(pp, num)) && fl(Get(pp, "now_unix").r - Get(pp, "created").r) >= -300.0 && o.d.spread_ok == Some(true));
  assert o.Ok? ==> (o.d.already_used <==> Get(pp, "nonce_already_used") == JB(true) || (Get(pp, "seen_nonces").JA? && Get(pp, "nonce").JS? && Get(pp, "nonce") in Get(pp, "seen_nonces").a));
  assert o.Ok? ==> (o.d.nonce_valid <==> o.d.format_ok && o.d.fresh_ == Some(true) && !o.d.already_used && (Get(pp, "seen_nonces").JA? || Get(pp, "nonce_already_used").JB?));
  assert o.Ok? ==> (o.d.verdict == "ACCEPT" <==> o.d.nonce_valid);
  assert o.Ok? ==> (o.d.verdict == "REPLAY_CHECK_NOT_EVALUATED" <==> o.d.format_ok && o.d.fresh_ == Some(true) && !o.d.already_used && !Get(pp, "seen_nonces").JA? && !Get(pp, "nonce_already_used").JB?);
  assert o.Ok? ==> (o.d.verdict == "REFUSE" <==> !o.d.format_ok || o.d.fresh_ != Some(true) || o.d.already_used);
}
