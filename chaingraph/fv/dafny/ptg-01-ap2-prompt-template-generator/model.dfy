// Target: ptg-01-ap2-prompt-template-generator
//
// Model of compute(pp): a pure template composition. Strings are UTF-16 code
// units (seq<int>), so surrogates are representable. The model receives the raw
// input tagged by shape; every default, coercion and choice is made here.
// Number text is the host's String(n) ("-0" kept for negative zero). parsed is
// the host's JSON.parse of artifact_json, JUndef when it throws.

datatype Js =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(text: seq<int>)
  | JStr(s: seq<int>)
  | JArr(items: seq<Js>)
  | JObj(fields: seq<Field>)
  | JOther

datatype Field = Field(key: seq<int>, val: Js)

function Code(lit: string): seq<int>
{
  seq(|lit|, i requires 0 <= i < |lit| => lit[i] as int)
}

// Balanced concatenation (keeps the compiled recursion shallow).
function Cat(parts: seq<seq<int>>): seq<int>
  decreases |parts|
{
  if |parts| == 0 then []
  else if |parts| == 1 then parts[0]
  else Cat(parts[..|parts| / 2]) + Cat(parts[|parts| / 2..])
}

predicate Truthy(v: Js)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != Code("0") && t != Code("-0") && t != Code("NaN")
  case JStr(s) => |s| != 0
  case _ => true
}

function Or(v: Js, d: Js): Js
{
  if Truthy(v) then v else d
}

function Find(fields: seq<Field>, k: seq<int>): Js
  decreases |fields|
{
  if |fields| == 0 then JUndef
  else if fields[0].key == k then fields[0].val
  else Find(fields[1..], k)
}

function Get(v: Js, k: seq<int>): Js
{
  if v.JObj? then Find(v.fields, k) else JUndef
}

predicate InDomain(v: Js)
  decreases v
{
  match v
  case JOther => false
  case JArr(items) => forall i | 0 <= i < |items| :: InDomain(items[i])
  case JObj(fields) => forall i | 0 <= i < |fields| :: InDomain(fields[i].val)
  case _ => true
}

// JavaScript ToString as used by template literals and property keys. An object
// with its own "toString" key makes the kernel throw, so it is not an input.
function ToStr(v: Js): seq<int>
  decreases v
{
  match v
  case JUndef => Code("undefined")
  case JNull => Code("null")
  case JBool(b) => if b then Code("true") else Code("false")
  case JNum(t) => if t == Code("-0") then Code("0") else t
  case JStr(s) => s
  case JArr(items) =>
    var all := Cat(seq(|items|, i requires 0 <= i < |items| =>
      Code(",") + (if items[i].JUndef? || items[i].JNull? then [] else ToStr(items[i]))));
    if |all| == 0 then [] else all[1..]
  case JObj(_) => Code("[object Object]")
  case JOther => []
}

predicate HighSur(c: int) { 0xD800 <= c < 0xDC00 }
predicate LowSur(c: int) { 0xDC00 <= c < 0xE000 }
predicate PairedHigh(s: seq<int>, i: int)
  requires 0 <= i < |s|
{
  HighSur(s[i]) && i + 1 < |s| && LowSur(s[i + 1])
}
predicate PairedLow(s: seq<int>, i: int)
  requires 0 <= i < |s|
{
  LowSur(s[i]) && 0 < i && HighSur(s[i - 1])
}

function HexDigit(n: int, base: int): int
{
  if n % 16 < 10 then 48 + n % 16 else base + n % 16
}

// JSON.stringify string quoting, one code unit at a time.
function EscUnit(s: seq<int>, i: int): seq<int>
  requires 0 <= i < |s|
{
  var c := s[i];
  if c == 34 then Code("\\\"")
  else if c == 92 then Code("\\\\")
  else if c == 8 then Code("\\b")
  else if c == 9 then Code("\\t")
  else if c == 10 then Code("\\n")
  else if c == 12 then Code("\\f")
  else if c == 13 then Code("\\r")
  else if c < 32 || ((HighSur(c) || LowSur(c)) && !PairedHigh(s, i) && !PairedLow(s, i)) then
    Code("\\u") + [HexDigit(c / 4096, 87), HexDigit(c / 256, 87), HexDigit(c / 16, 87), HexDigit(c, 87)]
  else [c]
}

function Quote(s: seq<int>): seq<int>
{
  Code("\"") + Cat(seq(|s|, i requires 0 <= i < |s| => EscUnit(s, i))) + Code("\"")
}

// JSON.stringify(v, null, 2) with ind the indentation already in force.
function Stringify(v: Js, ind: seq<int>): seq<int>
  decreases v
{
  var deeper := ind + Code("  ");
  match v
  case JUndef => Code("null")
  case JNull => Code("null")
  case JBool(b) => if b then Code("true") else Code("false")
  case JNum(t) =>
    if t == Code("NaN") || t == Code("Infinity") || t == Code("-Infinity") then Code("null")
    else if t == Code("-0") then Code("0")
    else t
  case JStr(s) => Quote(s)
  case JArr(items) =>
    var body := Cat(seq(|items|, i requires 0 <= i < |items| =>
      Code(",\n") + deeper + Stringify(items[i], deeper)));
    if |body| == 0 then Code("[]") else Code("[") + body[1..] + Code("\n") + ind + Code("]")
  case JObj(fields) =>
    var body := Cat(seq(|fields|, i requires 0 <= i < |fields| =>
      if fields[i].val.JUndef? then []
      else Code(",\n") + deeper + Quote(fields[i].key) + Code(": ") + Stringify(fields[i].val, deeper)));
    if |body| == 0 then Code("{}") else Code("{") + body[1..] + Code("\n") + ind + Code("}")
  case JOther => []
}

predicate Unreserved(c: int)
{
  (65 <= c <= 90) || (97 <= c <= 122) || (48 <= c <= 57) ||
  c == 45 || c == 95 || c == 46 || c == 33 || c == 126 || c == 42 || c == 39 || c == 40 || c == 41
}

function Pct(b: int): seq<int>
{
  [37, HexDigit(b / 16, 55), HexDigit(b, 55)]
}

// encodeURIComponent, one code unit at a time. A surrogate pair gives the first
// two UTF-8 bytes at the high unit and the last two at the low unit. A lone
// surrogate makes the kernel throw URIError; "?" is a filler for that case.
function EncUnit(s: seq<int>, i: int): seq<int>
  requires 0 <= i < |s|
{
  var c := s[i];
  if Unreserved(c) then [c]
  else if 0 <= c < 128 then Pct(c)
  else if c < 2048 then Pct(192 + c / 64) + Pct(128 + c % 64)
  else if PairedHigh(s, i) then
    var top := 64 + (c - 0xD800);
    Pct(240 + top / 256) + Pct(128 + (top / 4) % 64)
  else if PairedLow(s, i) then
    var h := s[i - 1] - 0xD800;
    var l := c - 0xDC00;
    Pct(128 + (h % 4) * 16 + l / 64) + Pct(128 + l % 64)
  else if HighSur(c) || LowSur(c) then [63]
  else Pct(224 + c / 4096) + Pct(128 + (c / 64) % 64) + Pct(128 + c % 64)
}

function EncParts(s: seq<int>): seq<seq<int>>
{
  seq(|s|, i requires 0 <= i < |s| => EncUnit(s, i))
}

function UriEncode(s: seq<int>): seq<int>
{
  Cat(EncParts(s))
}

// toneModifiers[tone] || toneModifiers.formal, including inherited properties.
function ToneModifier(t: seq<int>): seq<int>
{
  if t == Code("formal") then Code("Formal professional language")
  else if t == Code("technical") then Code("Technical terminology with precision")
  else if t == Code("plain") then Code("Plain language accessible to non-experts")
  else if t == Code("__proto__") then Code("[object Object]")
  else if t == Code("constructor") then Code("function Object() { [native code] }")
  else if t == Code("toString") || t == Code("toLocaleString") || t == Code("valueOf")
    || t == Code("hasOwnProperty") || t == Code("isPrototypeOf") || t == Code("propertyIsEnumerable")
    || t == Code("__defineGetter__") || t == Code("__defineSetter__")
    || t == Code("__lookupGetter__") || t == Code("__lookupSetter__")
    then Code("function ") + t + Code("() { [native code] }")
  else Code("Formal professional language")
}

function Digit(n: nat): char
{
  "0123456789"[n % 10]
}

function NatToStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [Digit(n)]
  else NatToStr(n / 10) + [Digit(n % 10)]
}

function Head(): seq<int> { [89, 111, 117, 32] + Code("are a financial compliance analyst. Prepare a ") }
function Tail(): seq<int> { Code(" with: Executive Summary, Key Findings, Risk Assessment, Recommended Actions.") }

function BuildPrompt(
  task: seq<int>,
  audience: seq<int>,
  tone_mod: seq<int>,
  mandate_type: seq<int>,
  tool_id: seq<int>,
  execution_hash: seq<int>,
  chain_depth: seq<int>,
  output_payload_json: seq<int>,
  include_citations: bool
): seq<int>
{
  Head() + task + Code(" for the ") + audience + Code(" audience.\n\n") +
  Code("Tone: ") + tone_mod + Code("\n") +
  Code("Mandate type: ") + mandate_type + Code("\n") +
  Code("Tool: ") + tool_id + Code("\n") +
  Code("Execution hash: ") + execution_hash + Code("\n") +
  Code("Chain depth: ") + chain_depth + Code("\n\n") +
  Code("Key findings from the tool output:\n") + output_payload_json + Code("\n\n") +
  (if include_citations then Code("Include regulatory citations relevant to mandate type ") + mandate_type + Code(".\n\n") else []) +
  Code("Structure the ") + task + Tail()
}

// ---- the kernel's defaulted values, over the tagged input ----

function Artifact(artifact_json: Js, parsed: Js): Js
{
  if !Truthy(artifact_json) then JUndef else if artifact_json.JStr? then parsed else artifact_json
}

function Named(a: Js, k: string): Js
{
  Or(Get(a, Code(k)), JStr(Code("unknown")))
}

function ChainDepth(a: Js): Js
{
  var c := Get(a, Code("chain"));
  Or(if Truthy(c) then Get(c, Code("chain_depth")) else c, JNum(Code("0")))
}

function Payload(a: Js): Js
{
  Or(Get(a, Code("output_payload")), JObj([]))
}

function PayloadJson(a: Js): seq<int>
{
  Stringify(Payload(a), [])
}

function TaskOf(v: Js): Js { Or(v, JStr(Code("plain_english_summary"))) }
function AudienceOf(v: Js): Js { Or(v, JStr(Code("board"))) }
function ToneOf(v: Js): Js { Or(v, JStr(Code("formal"))) }
predicate Citations(v: Js) { v != JBool(false) && v != JStr(Code("false")) }

datatype Out = Out(
  generated_prompt: seq<int>,
  claude_deeplink: seq<int>,
  generated_prompt_length: int,
  mandate_type_matched: Js,
  source_tool_id: Js,
  source_execution_hash: Js,
  task: Js,
  audience: Js,
  tone: Js,
  include_citations: bool
)

lemma ConcatLen<T>(a: seq<T>, b: seq<T>)
  ensures |a + b| == |a| + |b|
{
}

lemma NatToStrLen(n: nat)
  decreases n
  ensures 1 <= |NatToStr(n)|
{
  if n >= 10 {
    NatToStrLen(n / 10);
  }
}

lemma CatLen(parts: seq<seq<int>>)
  requires forall i | 0 <= i < |parts| :: 1 <= |parts[i]|
  ensures |parts| <= |Cat(parts)|
  decreases |parts|
{
  if |parts| > 1 {
    CatLen(parts[..|parts| / 2]);
    CatLen(parts[|parts| / 2..]);
  }
}

lemma UriEncodeLen(s: seq<int>)
  ensures |s| <= |UriEncode(s)|
{
  CatLen(EncParts(s));
}

predicate Visible(t: seq<int>)
{
  forall k | 0 <= k < |t| :: 33 <= t[k] < 127
}

lemma CatVisible(parts: seq<seq<int>>)
  requires forall i | 0 <= i < |parts| :: Visible(parts[i])
  ensures Visible(Cat(parts))
  decreases |parts|
{
  if |parts| > 1 {
    CatVisible(parts[..|parts| / 2]);
    CatVisible(parts[|parts| / 2..]);
  }
}

lemma EncUnitVisible(s: seq<int>, i: int)
  requires 0 <= i < |s|
  ensures Visible(EncUnit(s, i))
{
}

lemma UriEncodeVisible(s: seq<int>)
  ensures Visible(UriEncode(s))
{
  forall i | 0 <= i < |s| ensures Visible(EncParts(s)[i]) {
    EncUnitVisible(s, i);
  }
  CatVisible(EncParts(s));
}

lemma PromptLengthLower(
  task: seq<int>, audience: seq<int>, tone_mod: seq<int>,
  mandate_type: seq<int>, tool_id: seq<int>, execution_hash: seq<int>,
  chain_depth: seq<int>, output_payload_json: seq<int>, include_citations: bool
)
  ensures |BuildPrompt(task, audience, tone_mod, mandate_type, tool_id, execution_hash, chain_depth, output_payload_json, include_citations)|
    >= |task| + |audience| + |mandate_type| + |tool_id| + |execution_hash| + |output_payload_json|
{
}

lemma PromptEnds(
  task: seq<int>, audience: seq<int>, tone_mod: seq<int>,
  mandate_type: seq<int>, tool_id: seq<int>, execution_hash: seq<int>,
  chain_depth: seq<int>, output_payload_json: seq<int>, include_citations: bool
)
  ensures var p := BuildPrompt(task, audience, tone_mod, mandate_type, tool_id, execution_hash, chain_depth, output_payload_json, include_citations);
    |p| >= 4 && p[..4] == [89, 111, 117, 32] && p[|p| - 1] == 46
{
  var p := BuildPrompt(task, audience, tone_mod, mandate_type, tool_id, execution_hash, chain_depth, output_payload_json, include_citations);
  assert Head() <= p;
  assert p[|p| - |Tail()|..] == Tail();
}

method TwinCompute(
  artifact_json: Js,
  parsed: Js,
  task_in: Js,
  audience_in: Js,
  tone_in: Js,
  include_citations_in: Js
) returns (o: Out, inDomain: bool)
  // SPEC S1
  ensures o.generated_prompt == BuildPrompt(ToStr(TaskOf(task_in)), ToStr(AudienceOf(audience_in)), ToneModifier(ToStr(ToneOf(tone_in))), ToStr(Named(Artifact(artifact_json, parsed), "mandate_type")), ToStr(Named(Artifact(artifact_json, parsed), "tool_id")), ToStr(Named(Artifact(artifact_json, parsed), "execution_hash")), ToStr(ChainDepth(Artifact(artifact_json, parsed))), PayloadJson(Artifact(artifact_json, parsed)), Citations(include_citations_in))
  // SPEC S2
  ensures o.generated_prompt_length == |o.generated_prompt|
  // SPEC S3
  ensures o.claude_deeplink == Code("https://claude.ai/new?q=") + UriEncode(o.generated_prompt)
  // SPEC S4
  ensures o.mandate_type_matched == Named(Artifact(artifact_json, parsed), "mandate_type")
  // SPEC S5
  ensures o.source_tool_id == Named(Artifact(artifact_json, parsed), "tool_id")
  // SPEC S6
  ensures o.source_execution_hash == Named(Artifact(artifact_json, parsed), "execution_hash")
  // SPEC S7
  ensures o.task == TaskOf(task_in)
  // SPEC S8
  ensures o.audience == AudienceOf(audience_in)
  // SPEC S9
  ensures o.tone == ToneOf(tone_in)
  // SPEC S10
  ensures o.include_citations == Citations(include_citations_in)
  // CANDIDATE S11A
  ensures o.generated_prompt_length >= |ToStr(o.task)| + |ToStr(o.audience)| + |ToStr(o.mandate_type_matched)| + |ToStr(o.source_tool_id)| + |ToStr(o.source_execution_hash)| + |PayloadJson(Artifact(artifact_json, parsed))|
  // independent: the link is longer than the prompt and holds only visible ASCII
  ensures |o.claude_deeplink| >= |o.generated_prompt| + 24
  ensures forall k | 0 <= k < |o.claude_deeplink| :: 33 <= o.claude_deeplink[k] < 127
  // independent: fixed opening "You " and closing "."
  ensures |o.generated_prompt| >= 4 && o.generated_prompt[..4] == [89, 111, 117, 32] && o.generated_prompt[|o.generated_prompt| - 1] == 46
  // independent: a defaulted field is never empty-handed
  ensures forall v | v in [o.mandate_type_matched, o.source_tool_id, o.source_execution_hash, o.task, o.audience, o.tone] :: v != JUndef && v != JNull && v != JBool(false) && v != JStr([])
  // independent: without an artifact the three source fields read "unknown"
  ensures artifact_json == JUndef || artifact_json == JNull ==> o.mandate_type_matched == o.source_tool_id == o.source_execution_hash == JStr([117, 110, 107, 110, 111, 119, 110])
  // independent: the three defaults for absent choices
  ensures task_in == JUndef && audience_in == JUndef && tone_in == JUndef ==> o.task == JStr(Code("plain_english_summary")) && o.audience == JStr(Code("board")) && o.tone == JStr(Code("formal"))
  // shapes the model does not cover
  ensures inDomain == (InDomain(Artifact(artifact_json, parsed)) && InDomain(task_in) && InDomain(audience_in) && InDomain(tone_in) && InDomain(include_citations_in))
{
  var a := Artifact(artifact_json, parsed);
  var mandate := Named(a, "mandate_type");
  var tool := Named(a, "tool_id");
  var hash := Named(a, "execution_hash");
  var task := TaskOf(task_in);
  var audience := AudienceOf(audience_in);
  var tone := ToneOf(tone_in);
  var cite := Citations(include_citations_in);
  var ts, au, tm := ToStr(task), ToStr(audience), ToneModifier(ToStr(tone));
  var ms, is_, hs := ToStr(mandate), ToStr(tool), ToStr(hash);
  var ds, js := ToStr(ChainDepth(a)), PayloadJson(a);
  var prompt := BuildPrompt(ts, au, tm, ms, is_, hs, ds, js, cite);
  var encoded := UriEncode(prompt);
  o := Out(prompt, Code("https://claude.ai/new?q=") + encoded, |prompt|, mandate, tool, hash, task, audience, tone, cite);
  inDomain := InDomain(a) && InDomain(task_in) && InDomain(audience_in) && InDomain(tone_in) && InDomain(include_citations_in);
  PromptLengthLower(ts, au, tm, ms, is_, hs, ds, js, cite);
  PromptEnds(ts, au, tm, ms, is_, hs, ds, js, cite);
  UriEncodeLen(prompt);
  UriEncodeVisible(prompt);
  assert Visible(Code("https://claude.ai/new?q="));
  assert Visible(o.claude_deeplink);
}

method TwinComputeFull(
  artifact_json: Js,
  parsed: Js,
  task_in: Js,
  audience_in: Js,
  tone_in: Js,
  include_citations_in: Js
) returns (o: Out, inDomain: bool)
{
  o, inDomain := TwinCompute(artifact_json, parsed, task_in, audience_in, tone_in, include_citations_in);
}

method AssertSpec(
  artifact_json: Js,
  parsed: Js,
  task_in: Js,
  audience_in: Js,
  tone_in: Js,
  include_citations_in: Js
)
{
  var o, inDomain := TwinCompute(artifact_json, parsed, task_in, audience_in, tone_in, include_citations_in);
  assert o.generated_prompt == BuildPrompt(ToStr(TaskOf(task_in)), ToStr(AudienceOf(audience_in)), ToneModifier(ToStr(ToneOf(tone_in))), ToStr(Named(Artifact(artifact_json, parsed), "mandate_type")), ToStr(Named(Artifact(artifact_json, parsed), "tool_id")), ToStr(Named(Artifact(artifact_json, parsed), "execution_hash")), ToStr(ChainDepth(Artifact(artifact_json, parsed))), PayloadJson(Artifact(artifact_json, parsed)), Citations(include_citations_in));
  assert o.generated_prompt_length == |o.generated_prompt|;
  assert o.claude_deeplink == Code("https://claude.ai/new?q=") + UriEncode(o.generated_prompt);
  assert o.mandate_type_matched == Named(Artifact(artifact_json, parsed), "mandate_type");
  assert o.source_tool_id == Named(Artifact(artifact_json, parsed), "tool_id");
  assert o.source_execution_hash == Named(Artifact(artifact_json, parsed), "execution_hash");
  assert o.task == TaskOf(task_in);
  assert o.audience == AudienceOf(audience_in);
  assert o.tone == ToneOf(tone_in);
  assert o.include_citations == Citations(include_citations_in);
  assert o.generated_prompt_length >= |ToStr(o.task)| + |ToStr(o.audience)| + |ToStr(o.mandate_type_matched)| + |ToStr(o.source_tool_id)| + |ToStr(o.source_execution_hash)| + |PayloadJson(Artifact(artifact_json, parsed))|;
  assert |o.claude_deeplink| >= |o.generated_prompt| + 24;
  assert forall k | 0 <= k < |o.claude_deeplink| :: 33 <= o.claude_deeplink[k] < 127;
  assert |o.generated_prompt| >= 4 && o.generated_prompt[..4] == [89, 111, 117, 32] && o.generated_prompt[|o.generated_prompt| - 1] == 46;
  assert forall v | v in [o.mandate_type_matched, o.source_tool_id, o.source_execution_hash, o.task, o.audience, o.tone] :: v != JUndef && v != JNull && v != JBool(false) && v != JStr([]);
  assert artifact_json == JUndef || artifact_json == JNull ==> o.mandate_type_matched == o.source_tool_id == o.source_execution_hash == JStr([117, 110, 107, 110, 111, 119, 110]);
  assert task_in == JUndef && audience_in == JUndef && tone_in == JUndef ==> o.task == JStr(Code("plain_english_summary")) && o.audience == JStr(Code("board")) && o.tone == JStr(Code("formal"));
  assert inDomain == (InDomain(Artifact(artifact_json, parsed)) && InDomain(task_in) && InDomain(audience_in) && InDomain(tone_in) && InDomain(include_citations_in));
}
