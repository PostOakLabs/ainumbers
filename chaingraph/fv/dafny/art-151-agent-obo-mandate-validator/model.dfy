// Target: art-151-agent-obo-mandate-validator
// Exact-rational twin of compute(). See SPEC.md for input classification.

datatype Out = Out(
  verdict: seq<char>,
  has_subject: bool,
  has_intent: bool,
  has_scope: bool,
  not_expired: bool,
  gaps: seq<seq<char>>,
  flags: seq<seq<char>>
)

method TwinCompute(has_subject: bool, has_intent: bool, has_scope: bool, exp_null: bool, exp_finite: bool, now_finite: bool, valid_until_unix: real, now_unix: real) returns (o: Out)
  // R1
  ensures o.has_subject == has_subject
  // R2
  ensures o.has_intent == has_intent
  // R3
  ensures o.has_scope == has_scope
  // R4
  ensures o.not_expired == (if exp_finite && now_finite then now_unix <= valid_until_unix else !exp_null)
  // R5
  ensures o.verdict == (if has_subject && has_intent && has_scope && o.not_expired then "ACCEPT" else "REFUSE")
  // R6
  ensures o.gaps == (if has_subject then [] else ["SUBJECT"]) + (if has_intent then [] else ["INTENT"]) + (if has_scope then [] else ["SCOPE"]) + (if o.not_expired then [] else ["EXPIRED_OR_NO_VALIDITY"])
  // R7
  ensures o.flags == ["AGENT_OBO_MANDATE_ASSESSED"] + (if o.verdict == "ACCEPT" then ["OBO_MANDATE_VALID"] else ["OBO_MANDATE_REFUSED"])
  // R8
  ensures (o.verdict == "ACCEPT") == (o.gaps == [])
{
  var ne: bool := if exp_finite && now_finite then now_unix <= valid_until_unix else !exp_null;
  var acc: bool := has_subject && has_intent && has_scope && ne;
  var gaps: seq<seq<char>> := [];
  if !has_subject { gaps := gaps + ["SUBJECT"]; }
  if !has_intent { gaps := gaps + ["INTENT"]; }
  if !has_scope { gaps := gaps + ["SCOPE"]; }
  if !ne { gaps := gaps + ["EXPIRED_OR_NO_VALIDITY"]; }
  var flags: seq<seq<char>> := ["AGENT_OBO_MANDATE_ASSESSED"];
  if acc { flags := flags + ["OBO_MANDATE_VALID"]; } else { flags := flags + ["OBO_MANDATE_REFUSED"]; }
  o := Out(if acc then "ACCEPT" else "REFUSE", has_subject, has_intent, has_scope, ne, gaps, flags);
}

// Make each postcondition load-bearing for the mutation gate.
method TwinPostconditionConsumer(has_subject: bool, has_intent: bool, has_scope: bool, exp_null: bool, exp_finite: bool, now_finite: bool, valid_until_unix: real, now_unix: real)
{
  var o := TwinCompute(has_subject, has_intent, has_scope, exp_null, exp_finite, now_finite, valid_until_unix, now_unix);
  assert o.has_subject == has_subject;
  assert o.has_intent == has_intent;
  assert o.has_scope == has_scope;
  assert o.not_expired == (if exp_finite && now_finite then now_unix <= valid_until_unix else !exp_null);
  assert o.verdict == (if has_subject && has_intent && has_scope && o.not_expired then "ACCEPT" else "REFUSE");
  assert o.gaps == (if has_subject then [] else ["SUBJECT"]) + (if has_intent then [] else ["INTENT"]) + (if has_scope then [] else ["SCOPE"]) + (if o.not_expired then [] else ["EXPIRED_OR_NO_VALIDITY"]);
  assert o.flags == ["AGENT_OBO_MANDATE_ASSESSED"] + (if o.verdict == "ACCEPT" then ["OBO_MANDATE_VALID"] else ["OBO_MANDATE_REFUSED"]);
  assert (o.verdict == "ACCEPT") == (o.gaps == []);
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, true, true, false, true, true, 2000.0, 1000.0);
  assert a.verdict == "ACCEPT";
  assert a.not_expired;
  assert a.gaps == [];
  assert a.flags == ["AGENT_OBO_MANDATE_ASSESSED", "OBO_MANDATE_VALID"];

  var b := TwinCompute(true, true, true, false, true, true, 1000.0, 1000.0);
  assert b.not_expired;
  assert b.verdict == "ACCEPT";

  var c := TwinCompute(true, true, true, false, true, true, 999.0, 1000.0);
  assert !c.not_expired;
  assert c.gaps == ["EXPIRED_OR_NO_VALIDITY"];
  assert c.verdict == "REFUSE";

  var d := TwinCompute(false, false, false, true, false, false, 0.0, 0.0);
  assert d.verdict == "REFUSE";
  assert d.gaps == ["SUBJECT", "INTENT", "SCOPE", "EXPIRED_OR_NO_VALIDITY"];
}

// Raw JSON shapes. The driver selects a constructor from the JSON type only.
// All six classifications are computed by the functions below, inside Dafny.
datatype RawStr = NoStr | SomeStr(s: seq<char>)
datatype RawList = NoList | SomeList(xs: seq<seq<char>>)
datatype RawTime = RawTime(tag: seq<char>, text: seq<char>)

function rawHasText(r: RawStr): bool
{
  if r.SomeStr? then |r.s| > 0 else false
}

function rawHasList(r: RawList): bool
{
  if r.SomeList? then |r.xs| > 0 else false
}

function isWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char)
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}

function allDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isDigit(t[i]) && allDigits(t, i + 1)
}

function digitsToReal(t: seq<char>, i: int, end: int, acc: real): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToReal(t, i + 1, end, acc * 10.0 + (t[i] as int - 48) as real)
}

function digitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToInt(t, i + 1, end, acc * 10 + (t[i] as int - 48))
}

function findMarker(t: seq<char>, marker: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= findMarker(t, marker, i) < |t| || findMarker(t, marker, i) == -1
{
  if i == |t| then -1
  else if t[i] == marker then i
  else findMarker(t, marker, i + 1)
}

function mantDigits(m: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |m|
  decreases |m| - i
{
  if i == |m| then seenDigit
  else if isDigit(m[i]) then mantDigits(m, i + 1, seenDot, true)
  else if m[i] == '.' && !seenDot then mantDigits(m, i + 1, true, seenDigit)
  else false
}

function validMantissa(m: seq<char>): bool
{
  if |m| == 0 then false
  else if m[0] == '+' || m[0] == '-' then mantDigits(m, 1, false, false)
  else mantDigits(m, 0, false, false)
}

function validExponent(e: seq<char>): bool
{
  if |e| == 0 then false
  else if e[0] == '+' || e[0] == '-' then |e| > 1 && allDigits(e, 1)
  else allDigits(e, 0)
}

function expValue(e: seq<char>): int
{
  var start := if |e| > 0 && (e[0] == '+' || e[0] == '-') then 1 else 0;
  var mag := digitsToInt(e, start, |e|, 0);
  if |e| > 0 && e[0] == '-' then -mag else mag
}

function pow10(n: nat): real
  decreases n
  ensures 1.0 <= pow10(n)
{
  if n == 0 then 1.0 else pow10(n - 1) * 10.0
}

function scale10(k: int): real
{
  if k >= 0 then pow10(k as nat) else 1.0 / pow10((-k) as nat)
}

function mantissaValue(m: seq<char>): real
{
  var neg := |m| > 0 && m[0] == '-';
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := findMarker(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp := if dot < 0 then [] else body[dot + 1..];
  var v := digitsToReal(ip, 0, |ip|, 0.0) + digitsToReal(fp, 0, |fp|, 0.0) / pow10(|fp|);
  if neg then -v else v
}

function finiteDecimal(t: seq<char>): bool
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then validMantissa(t)
  else validMantissa(t[..mark]) && mark + 1 < |t| && validExponent(t[mark + 1..]) && -308 <= expValue(t[mark + 1..]) <= 308
}

function decimalValue(t: seq<char>): real
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then mantissaValue(t)
  else mantissaValue(t[..mark]) * scale10(expValue(t[mark + 1..]))
}

function numericFinite(t: seq<char>): bool
{
  var s := trimWs(t);
  s == "" || s == "true" || s == "false" || finiteDecimal(s)
}

function numericValue(t: seq<char>): real
{
  var s := trimWs(t);
  if s == "" then 0.0
  else if s == "true" then 1.0
  else if s == "false" then 0.0
  else decimalValue(s)
}

function rawNull(r: RawTime): bool
{
  r.tag == "null" || r.tag == "undefined"
}

function rawFinite(r: RawTime): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" then true
  else if r.tag == "boolean" then true
  else numericFinite(r.text)
}

function rawValue(r: RawTime): real
{
  if r.tag == "null" then 0.0
  else if r.tag == "boolean" then (if r.text == "true" then 1.0 else 0.0)
  else numericValue(r.text)
}

lemma RawTrimIdempotent(s: seq<char>)
  ensures trimWs(trimWs(s)) == trimWs(s) && |trimWs(s)| <= |s|
  decreases |s|
{
  if |s| == 0 { }
  else if isWs(s[0]) { RawTrimIdempotent(s[1..]); }
  else if isWs(s[|s| - 1]) { RawTrimIdempotent(s[..|s| - 1]); }
  else { }
}

method RawTrimConsumer(s: seq<char>)
{
  RawTrimIdempotent(s);
  assert trimWs(trimWs(s)) == trimWs(s);
  assert |trimWs(s)| <= |s|;
}

method TwinComputeRaw(rawSubject: RawStr, rawIntent: RawStr, rawScope: RawList, rawExp: RawTime, rawNow: RawTime) returns (o: Out)
  // SPEC R1
  ensures o.has_subject <==> rawHasText(rawSubject)
  // SPEC R2
  ensures o.has_intent <==> rawHasText(rawIntent)
  // SPEC R3
  ensures o.has_scope <==> rawHasList(rawScope)
  // SPEC R4
  ensures o.not_expired == (if rawFinite(rawExp) && rawFinite(rawNow) then rawValue(rawNow) <= rawValue(rawExp) else !rawNull(rawExp))
  // SPEC R5
  ensures o.verdict == (if rawHasText(rawSubject) && rawHasText(rawIntent) && rawHasList(rawScope) && o.not_expired then "ACCEPT" else "REFUSE") && |o.verdict| <= 6
  // SPEC R6
  ensures o.gaps == (if rawHasText(rawSubject) then [] else ["SUBJECT"]) + (if rawHasText(rawIntent) then [] else ["INTENT"]) + (if rawHasList(rawScope) then [] else ["SCOPE"]) + (if o.not_expired then [] else ["EXPIRED_OR_NO_VALIDITY"]) && |o.gaps| <= 4
  // SPEC R7
  ensures o.flags == ["AGENT_OBO_MANDATE_ASSESSED"] + (if o.verdict == "ACCEPT" then ["OBO_MANDATE_VALID"] else ["OBO_MANDATE_REFUSED"]) && |o.flags| <= 2
  // SPEC R8
  ensures (o.verdict == "ACCEPT") <==> (o.gaps == [])
{
  var hs := rawHasText(rawSubject);
  var hi := rawHasText(rawIntent);
  var hsc := rawHasList(rawScope);
  var en := rawNull(rawExp);
  var ef := rawFinite(rawExp);
  var nf := rawFinite(rawNow);
  var ev := rawValue(rawExp);
  var nv := rawValue(rawNow);
  o := TwinCompute(hs, hi, hsc, en, ef, nf, ev, nv);
}

// Pin every new postcondition so the mutation gate kills changes to them.
method RawPostconditionConsumer(rawSubject: RawStr, rawIntent: RawStr, rawScope: RawList, rawExp: RawTime, rawNow: RawTime)
{
  var o := TwinComputeRaw(rawSubject, rawIntent, rawScope, rawExp, rawNow);
  assert o.has_subject == rawHasText(rawSubject);
  assert o.has_intent == rawHasText(rawIntent);
  assert o.has_scope == rawHasList(rawScope);
  assert o.not_expired == (if rawFinite(rawExp) && rawFinite(rawNow) then rawValue(rawNow) <= rawValue(rawExp) else !rawNull(rawExp));
  assert o.verdict == (if rawHasText(rawSubject) && rawHasText(rawIntent) && rawHasList(rawScope) && o.not_expired then "ACCEPT" else "REFUSE");
  assert o.gaps == (if rawHasText(rawSubject) then [] else ["SUBJECT"]) + (if rawHasText(rawIntent) then [] else ["INTENT"]) + (if rawHasList(rawScope) then [] else ["SCOPE"]) + (if o.not_expired then [] else ["EXPIRED_OR_NO_VALIDITY"]);
  assert o.flags == ["AGENT_OBO_MANDATE_ASSESSED"] + (if o.verdict == "ACCEPT" then ["OBO_MANDATE_VALID"] else ["OBO_MANDATE_REFUSED"]);
  assert (o.verdict == "ACCEPT") == (o.gaps == []);
}
