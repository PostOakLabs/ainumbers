// Target: art-23-visa-trusted-agent-protocol-inspector
//
// Exact-integer model of compute(pp) over the tagged raw input: Dafny `int` is
// unbounded and exact; NO float types anywhere. Strings are seq<char>. All
// trimming, header-prefix removal, parsing, defaulting and every finding decision
// is made here; the driver only tags and converts.
// Finding levels: 0 = pass, 1 = warn, 2 = error, 3 = info.

// Finding message text. Only the names are exported, so no verification
// condition outside this module carries the literals.
module Msg {
  export provides Parsed, TagOk, TagMissing, CreatedMissing, Created, Expires, ExpiresMissing, NonceMissing, Nonce, KeyidMissing, Keyid, AlgMissing, AlgOther, AlgOk, BindingMissing, BindingOk, NoSig, SigBad, SigMismatch, SigOk, NoInput, InputBad
  function Parsed(lbl: seq<char>, count: seq<char>): seq<char> { "Parsed signature \"" + lbl + "\" with " + count + " covered component(s)." }
  function TagOk(v: seq<char>): seq<char> { "Agent-recognition tag present (tag=\"" + v + "\")." }
  function TagMissing(): seq<char> { "No agent-recognition tag \U{2014} TAP signatures carry a tag identifying the agent-recognition purpose." }
  function CreatedMissing(): seq<char> { "No \"created\" timestamp \U{2014} required for freshness/replay protection." }
  function Created(v: seq<char>): seq<char> { "created = " + v + "." }
  function Expires(v: seq<char>): seq<char> { "expires " + v + " declared \U{2014} bounded validity window." }
  function ExpiresMissing(): seq<char> { "No \"expires\" \U{2014} set a short window to limit replay." }
  function NonceMissing(): seq<char> { "No \"nonce\" / session id \U{2014} TAP uses a unique session id to prevent replay." }
  function Nonce(v: seq<char>): seq<char> { "nonce/session id present (\"" + v + "\")." }
  function KeyidMissing(): seq<char> { "No \"keyid\" \U{2014} the verifier needs it to select the agent's public key." }
  function Keyid(v: seq<char>): seq<char> { "keyid = \"" + v + "\"." }
  function AlgMissing(): seq<char> { "No explicit \"alg\" \U{2014} TAP/Web Bot Auth use ed25519." }
  function AlgOther(v: seq<char>): seq<char> { "alg \"" + v + "\" \U{2014} Web Bot Auth-aligned TAP expects ed25519." }
  function AlgOk(): seq<char> { "alg = ed25519." }
  function BindingMissing(): seq<char> { "Covered components should bind @method and the target (@authority/@path or @target-uri)." }
  function BindingOk(): seq<char> { "Request binding present (method + target)." }
  function NoSig(): seq<char> { "No Signature header provided." }
  function SigBad(): seq<char> { "Could not parse Signature (expected label=:base64:)." }
  function SigMismatch(got: seq<char>, want: seq<char>): seq<char> { "Signature label \"" + got + "\" \U{2260} Signature-Input label \"" + want + "\"." }
  function SigOk(): seq<char> { "Signature label matches (crypto verification out of scope)." }
  function NoInput(): seq<char> { "No Signature-Input provided." }
  function InputBad(): seq<char> { "Could not parse Signature-Input." }
}

// Nullish: undefined or null. Text: the value's toString() result.
// NonString: toString() returned a non-string (out of domain).
datatype Raw = Nullish | Text(s: seq<char>) | NonString
datatype Option<T> = None | Some(value: T)
datatype Param = Param(name: seq<char>, value: seq<char>)
datatype Finding = Finding(level: seq<char>, msg: seq<char>)
datatype Si = Si(lbl: seq<char>, comps: seq<seq<char>>, params: seq<Param>)

function Levels(sigLabel: seq<char>, compCount: int, tagAgent: bool, hasCreated: bool, hasExpires: bool, hasNonce: bool, hasKeyid: bool, algState: int, reqBinding: bool, sigState: int): seq<int>
{
  if sigLabel == [] then [2]
  else
    [0,
     if tagAgent then 0 else 1,
     if hasCreated then 0 else 2,
     if hasExpires then 0 else 1,
     if hasNonce then 0 else 1,
     if hasKeyid then 0 else 2,
     if algState == 0 then 3 else if algState == 1 then 0 else 1,
     if reqBinding then 0 else 1,
     if sigState == 0 then 1 else if sigState == 1 then 0 else 2]
}

function CountLevel(xs: seq<int>, level: int): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if xs[0] == level then 1 else 0) + CountLevel(xs[1..], level)
}

opaque function ClampScore(v: int): int
{
  if v < 0 then 0 else if v > 100 then 100 else v
}

opaque function VerdictString(s: int): seq<char>
{
  if s >= 85 then "TAP_READY" else if s >= 60 then "PARTIAL" else "NOT_READY"
}

lemma CountLevelNonneg(xs: seq<int>, level: int)
  ensures 0 <= CountLevel(xs, level)
  decreases |xs|
{
  if |xs| == 0 {
  } else {
    CountLevelNonneg(xs[1..], level);
  }
}

lemma ScoreBounds(e: int, w: int)
  requires e >= 0 && w >= 0
  ensures 0 <= ClampScore(100 - 15 * e - 4 * w) <= 100
{
  reveal ClampScore();
}

lemma ScoreHundred(e: int, w: int)
  requires e >= 0 && w >= 0
  ensures ClampScore(100 - 15 * e - 4 * w) == 100 ==> e == 0 && w == 0
{
  reveal ClampScore();
}

lemma VerdictReady(s: int)
  ensures VerdictString(s) == "TAP_READY" ==> s >= 85
{
  reveal VerdictString();
}

// JavaScript string rules

predicate IsWs(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 0xA0 || n == 0x1680 || (0x2000 <= n <= 0x200A) || n == 0x2028 || n == 0x2029 || n == 0x202F || n == 0x205F || n == 0x3000 || n == 0xFEFF
}

predicate IsLineEnd(c: char)
{
  var n := c as int;
  n == 10 || n == 13 || n == 0x2028 || n == 0x2029
}

predicate IsName(c: char)
{
  ('A' <= c <= 'Z') || ('a' <= c <= 'z') || ('0' <= c <= '9') || c == '_' || c == '-'
}

// ASCII only: no non-ASCII character lowercases into any literal compared here,
// and a regex /i without the u flag never folds non-ASCII onto ASCII.
function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => if 'A' <= s[i] <= 'Z' then (s[i] as int + 32) as char else s[i])
}

function SkipWs(s: seq<char>, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && IsWs(s[i]) then SkipWs(s, i + 1) else i
}

function BackWs(s: seq<char>, lo: nat, i: nat): (r: nat)
  requires lo <= i <= |s|
  ensures lo <= r <= i
  decreases i
{
  if i > lo && IsWs(s[i - 1]) then BackWs(s, lo, i - 1) else i
}

function SkipName(s: seq<char>, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && IsName(s[i]) then SkipName(s, i + 1) else i
}

function SkipValue(s: seq<char>, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && s[i] != ';' && s[i] != '"' then SkipValue(s, i + 1) else i
}

function Find(s: seq<char>, c: char, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && s[i] != c then Find(s, c, i + 1) else i
}

function FindLineEnd(s: seq<char>, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && !IsLineEnd(s[i]) then FindLineEnd(s, i + 1) else i
}

function Trim(s: seq<char>): seq<char>
{
  var a := SkipWs(s, 0);
  s[a..BackWs(s, a, |s|)]
}

// replace(/^<prefix>\s*/i, '').trim()
opaque function Header(s: seq<char>, prefix: seq<char>): seq<char>
{
  Trim(if |prefix| <= |s| && Lower(s[..|prefix|]) == prefix then s[SkipWs(s, |prefix|)..] else s)
}

function Comps(s: seq<char>, i: nat, acc: seq<seq<char>>): seq<seq<char>>
  requires i <= |s|
  decreases |s| - i
{
  var a := Find(s, '"', i);
  if a == |s| then acc
  else
    var b := Find(s, '"', a + 1);
    if b == |s| then acc else Comps(s, b + 1, acc + [s[a + 1..b]])
}

function IndexOfName(ps: seq<Param>, name: seq<char>, i: nat): (r: nat)
  requires i <= |ps|
  ensures i <= r <= |ps|
  decreases |ps| - i
{
  if i < |ps| && ps[i].name != name then IndexOfName(ps, name, i + 1) else i
}

// params[name] = value on a plain object: "__proto__" with a string is ignored.
function Put(ps: seq<Param>, name: seq<char>, value: seq<char>): seq<Param>
{
  if name == "__proto__" then ps
  else
    var k := IndexOfName(ps, name, 0);
    if k < |ps| then ps[k := Param(name, value)] else ps + [Param(name, value)]
}

// Every match starts at a ';' and contains no other ';', so each ';' is tried.
function Params(s: seq<char>, i: nat, acc: seq<Param>): seq<Param>
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then acc
  else if s[i] != ';' then Params(s, i + 1, acc)
  else
    var a := SkipWs(s, i + 1);
    var b := SkipName(s, a);
    if b == a || b == |s| || s[b] != '=' then Params(s, i + 1, acc)
    else
      var v := b + 1;
      var quoted := v < |s| && s[v] == '"';
      var value := if quoted then (var e := SkipValue(s, v + 1); if e < |s| && s[e] == '"' then s[v + 1..e] else []) else s[v..SkipValue(s, v)];
      Params(s, i + 1, Put(acc, s[a..b], value))
}

function ParseSi(line: seq<char>): (r: Option<Si>)
  ensures r.Some? ==> r.value.lbl != []
{
  var s := Header(line, "signature-input:");
  var a := SkipName(s, 0);
  var b := SkipWs(s, a);
  if a == 0 || b == |s| || s[b] != '=' then None
  else
    var c := SkipWs(s, b + 1);
    if c == |s| || s[c] != '(' then None
    else
      var d := Find(s, ')', c + 1);
      if d == |s| then None
      else Some(Si(s[..a], Comps(s[c + 1..d], 0, []), Params(s[d + 1..FindLineEnd(s, d + 1)], 0, [])))
}

// 0 = no Signature header, 1 = label matches, 2 = unparseable, 3 = label differs
opaque function SigState(sig: seq<char>, sigLabel: seq<char>): (r: int)
  ensures 0 <= r <= 3
{
  if Trim(sig) == [] then 0
  else
    var s := Header(sig, "signature:");
    var a := SkipName(s, 0);
    var b := SkipWs(s, a);
    if a == 0 || b == |s| || s[b] != '=' then 2
    else
      var c := SkipWs(s, b + 1);
      if c == |s| || s[c] != ':' || Find(s, ':', c + 1) == |s| then 2
      else if s[..a] != sigLabel then 3 else 1
}

// The label captured by the Signature regex (used when SigState is 3).
function SigLabelOf(sig: seq<char>): seq<char>
{
  var s := Header(sig, "signature:");
  s[..SkipName(s, 0)]
}

predicate Has(ps: seq<Param>, name: seq<char>)
{
  exists p :: p in ps && p.name == name
}

opaque function Get(ps: seq<Param>, name: seq<char>): seq<char>
{
  var k := IndexOfName(ps, name, 0);
  if k < |ps| then ps[k].value else []
}

// /trusted-agent|agent/i: the first alternative contains the second.
predicate HasAgent(t: seq<char>, i: nat)
  decreases |t| - i
{
  if i + 5 > |t| then false else if Lower(t[i..i + 5]) == "agent" then true else HasAgent(t, i + 1)
}

opaque predicate TagAgent(ps: seq<Param>)
{
  HasAgent(Get(ps, "tag"), 0)
}

opaque function AlgState(ps: seq<Param>): (r: int)
  ensures 0 <= r <= 2
{
  if !Has(ps, "alg") then 0 else if Lower(Get(ps, "alg")) == "ed25519" then 1 else 2
}

opaque predicate ReqBinding(comps: seq<seq<char>>)
{
  (exists c :: c in comps && Lower(c) == "@method") && (exists c :: c in comps && (Lower(c) == "@authority" || Lower(c) == "@target-uri"))
}

function NatStr(n: nat): seq<char>
{
  if n < 10 then [(48 + n) as char] else NatStr(n / 10) + [(48 + n % 10) as char]
}

// (pp.x ?? '').toString()
function TextOf(r: Raw): seq<char>
{
  if r.Text? then r.s else []
}

opaque function ParsedSi(si: Raw): (r: Option<Si>)
  ensures r.Some? ==> r.value.lbl != []
{
  if Trim(TextOf(si)) == [] then None else ParseSi(TextOf(si))
}

opaque function LabelOf(si: Raw): Option<seq<char>>
{
  var p := ParsedSi(si);
  if p.Some? then Some(p.value.lbl) else None
}

opaque function ParamsOf(si: Raw): Option<seq<Param>>
{
  var p := ParsedSi(si);
  if p.Some? then Some(p.value.params) else None
}

opaque function InputLevels(si: Raw, sig: Raw): seq<int>
{
  var p := ParsedSi(si);
  if p.None? then Levels([], 0, false, false, false, false, false, 0, false, 0)
  else
    var x := p.value;
    var ps := x.params;
    Levels(x.lbl, |x.comps|, TagAgent(ps), Has(ps, "created"), Has(ps, "expires"), Has(ps, "nonce"), Has(ps, "keyid"), AlgState(ps), ReqBinding(x.comps), SigState(TextOf(sig), x.lbl))
}

opaque function ParsedFinding(x: Si): (f: Finding)
  ensures f.level == "pass"
{
  Finding("pass", Msg.Parsed(x.lbl, NatStr(|x.comps|)))
}

opaque function TagFinding(x: Si): (f: Finding)
  ensures f.level == (if TagAgent(x.params) then "pass" else "warn")
{
  var ps := x.params;
  if TagAgent(ps) then Finding("pass", Msg.TagOk(Get(ps, "tag")))
  else Finding("warn", Msg.TagMissing())
}

opaque function CreatedFinding(ps: seq<Param>): (f: Finding)
  ensures f.level == (if Has(ps, "created") then "pass" else "error")
{
  if !Has(ps, "created") then Finding("error", Msg.CreatedMissing())
  else Finding("pass", Msg.Created(Get(ps, "created")))
}

opaque function ExpiresFinding(ps: seq<Param>): (f: Finding)
  ensures f.level == (if Has(ps, "expires") then "pass" else "warn")
{
  if Has(ps, "expires") then Finding("pass", Msg.Expires(Get(ps, "expires")))
  else Finding("warn", Msg.ExpiresMissing())
}

opaque function NonceFinding(ps: seq<Param>): (f: Finding)
  ensures f.level == (if Has(ps, "nonce") then "pass" else "warn")
{
  if !Has(ps, "nonce") then Finding("warn", Msg.NonceMissing())
  else Finding("pass", Msg.Nonce(Get(ps, "nonce")))
}

opaque function KeyidFinding(ps: seq<Param>): (f: Finding)
  ensures f.level == (if Has(ps, "keyid") then "pass" else "error")
{
  if !Has(ps, "keyid") then Finding("error", Msg.KeyidMissing())
  else Finding("pass", Msg.Keyid(Get(ps, "keyid")))
}

opaque function AlgFinding(x: Si): (f: Finding)
  ensures f.level == (if AlgState(x.params) == 0 then "info" else if AlgState(x.params) == 2 then "warn" else "pass")
{
  var ps := x.params;
  if AlgState(ps) == 0 then Finding("info", Msg.AlgMissing())
  else if AlgState(ps) == 2 then Finding("warn", Msg.AlgOther(Get(ps, "alg")))
  else Finding("pass", Msg.AlgOk())
}

opaque function BindingFinding(x: Si): (f: Finding)
  ensures f.level == (if ReqBinding(x.comps) then "pass" else "warn")
{
  if !ReqBinding(x.comps) then Finding("warn", Msg.BindingMissing())
  else Finding("pass", Msg.BindingOk())
}

opaque function SignatureFinding(x: Si, sig: seq<char>): (f: Finding)
  ensures f.level == (var st := SigState(sig, x.lbl); if st == 0 then "warn" else if st == 2 || st == 3 then "error" else "pass")
{
  var st := SigState(sig, x.lbl);
  if st == 0 then Finding("warn", Msg.NoSig())
  else if st == 2 then Finding("error", Msg.SigBad())
  else if st == 3 then Finding("error", Msg.SigMismatch(SigLabelOf(sig), x.lbl))
  else Finding("pass", Msg.SigOk())
}

opaque function Findings(si: Raw, sig: Raw): seq<Finding>
{
  if Trim(TextOf(si)) == [] then [Finding("error", Msg.NoInput())]
  else
    var p := ParsedSi(si);
    if p.None? then [Finding("error", Msg.InputBad())]
    else
      var x := p.value;
      var ps := x.params;
      [ParsedFinding(x), TagFinding(x), CreatedFinding(ps), ExpiresFinding(ps), NonceFinding(ps), KeyidFinding(ps), AlgFinding(x), BindingFinding(x), SignatureFinding(x, TextOf(sig))]
}

function LevelName(n: int): seq<char>
{
  if n == 0 then "pass" else if n == 1 then "warn" else if n == 2 then "error" else "info"
}

lemma FindingsShape(si: Raw, sig: Raw)
  ensures LabelOf(si).None? <==> ParamsOf(si).None?
  ensures |Findings(si, sig)| == (if ParamsOf(si).None? then 1 else 9)
  ensures |Findings(si, sig)| == |InputLevels(si, sig)|
  ensures forall i :: 0 <= i < |Findings(si, sig)| ==> Findings(si, sig)[i].level == LevelName(InputLevels(si, sig)[i])
  ensures ParamsOf(si).Some? ==> |Findings(si, sig)| == 9 && (Findings(si, sig)[2].level == "error" <==> !Has(ParamsOf(si).value, "created"))
  ensures ParamsOf(si).Some? ==> |Findings(si, sig)| == 9 && (Findings(si, sig)[5].level == "error" <==> !Has(ParamsOf(si).value, "keyid"))
{
  reveal LabelOf(), ParamsOf(), Findings(), InputLevels(), ParsedSi();
}

method TwinCompute(si: Raw, sig: Raw)
  returns (inDomain: bool, errors: int, warnings: int, passes: int, score: int, verdict: seq<char>, parsedLabel: Option<seq<char>>, parsedParams: Option<seq<Param>>, findings: seq<Finding>)
  ensures inDomain <==> !si.NonString? && !sig.NonString?
  ensures errors == CountLevel(InputLevels(si, sig), 2)   // SPEC S1
  ensures warnings == CountLevel(InputLevels(si, sig), 1) // SPEC S2
  ensures passes == CountLevel(InputLevels(si, sig), 0)   // SPEC S3
  ensures score == ClampScore(100 - 15 * errors - 4 * warnings) // SPEC S4
  ensures 0 <= score <= 100 // SPEC S5
  ensures verdict == VerdictString(score) // SPEC S6
  ensures parsedLabel == LabelOf(si) // SPEC S7
  ensures score == 100 ==> errors == 0 && warnings == 0 // CANDIDATE S8
  ensures verdict == "TAP_READY" ==> score >= 85 // CANDIDATE S9
  ensures parsedParams == ParamsOf(si)
  ensures findings == Findings(si, sig)
  ensures parsedLabel.None? <==> parsedParams.None?
  ensures |findings| == (if parsedParams.None? then 1 else 9)
  ensures |findings| == |InputLevels(si, sig)| && forall i :: 0 <= i < |findings| ==> findings[i].level == LevelName(InputLevels(si, sig)[i])
  ensures parsedParams.Some? && |findings| == 9 ==> (findings[2].level == "error" <==> !exists p :: p in parsedParams.value && p.name == "created")
  ensures parsedParams.Some? && |findings| == 9 ==> (findings[5].level == "error" <==> !exists p :: p in parsedParams.value && p.name == "keyid")
  ensures verdict == "TAP_READY" <==> 15 * errors + 4 * warnings <= 15
{
  inDomain := !si.NonString? && !sig.NonString?;
  var levels := InputLevels(si, sig);
  errors := CountLevel(levels, 2);
  warnings := CountLevel(levels, 1);
  passes := CountLevel(levels, 0);
  CountLevelNonneg(levels, 2);
  CountLevelNonneg(levels, 1);
  score := ClampScore(100 - 15 * errors - 4 * warnings);
  verdict := VerdictString(score);
  parsedLabel := LabelOf(si);
  parsedParams := ParamsOf(si);
  findings := Findings(si, sig);
  ScoreBounds(errors, warnings);
  ScoreHundred(errors, warnings);
  VerdictReady(score);
  FindingsShape(si, sig);
  assert verdict == "TAP_READY" <==> 15 * errors + 4 * warnings <= 15 by {
    reveal ClampScore(), VerdictString();
  }
}

method TwinComputeFull(si: Raw, sig: Raw)
  returns (inDomain: bool, errors: int, warnings: int, passes: int, score: int, verdict: seq<char>, parsedLabel: Option<seq<char>>, parsedParams: Option<seq<Param>>, findings: seq<Finding>)
{
  inDomain, errors, warnings, passes, score, verdict, parsedLabel, parsedParams, findings := TwinCompute(si, sig);
}

method AssertSpec(si: Raw, sig: Raw)
{
  var inDomain, errors, warnings, passes, score, verdict, parsedLabel, parsedParams, findings := TwinCompute(si, sig);
  assert inDomain <==> !si.NonString? && !sig.NonString?;
  assert errors == CountLevel(InputLevels(si, sig), 2);
  assert warnings == CountLevel(InputLevels(si, sig), 1);
  assert passes == CountLevel(InputLevels(si, sig), 0);
  assert score == ClampScore(100 - 15 * errors - 4 * warnings);
  assert 0 <= score <= 100;
  assert verdict == VerdictString(score);
  assert parsedLabel == LabelOf(si);
  assert score == 100 ==> errors == 0 && warnings == 0;
  assert verdict == "TAP_READY" ==> score >= 85;
  assert parsedParams == ParamsOf(si);
  assert findings == Findings(si, sig);
  assert parsedLabel.None? <==> parsedParams.None?;
  assert |findings| == (if parsedParams.None? then 1 else 9);
  assert |findings| == |InputLevels(si, sig)| && forall i :: 0 <= i < |findings| ==> findings[i].level == LevelName(InputLevels(si, sig)[i]);
  assert parsedParams.Some? && |findings| == 9 ==> (findings[2].level == "error" <==> !exists p :: p in parsedParams.value && p.name == "created");
  assert parsedParams.Some? && |findings| == 9 ==> (findings[5].level == "error" <==> !exists p :: p in parsedParams.value && p.name == "keyid");
  assert verdict == "TAP_READY" <==> 15 * errors + 4 * warnings <= 15;
}

method AssertCandidates(si: Raw, sig: Raw)
{
  var inDomain, errors, warnings, passes, score, verdict, parsedLabel, parsedParams, findings := TwinCompute(si, sig);
  assert score == 100 ==> errors == 0 && warnings == 0;
  assert verdict == "TAP_READY" ==> score >= 85;
}
