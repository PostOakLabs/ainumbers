// Target: art-288-map-iso20022-to-evm-calldata. Model of compute(pp).output_payload.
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

datatype Binding = Binding(abi_input: string, iso_field: J, typ: string, resolved: bool)
datatype Coercion = Coercion(abi_input: string, typ: string, iso_field: J, coercion: string)
datatype Step = Step(binds: seq<Binding>, unmapped: seq<string>, coercions: seq<Coercion>, warnings: seq<string>, args: seq<J>)
datatype Out = Out(refused: bool, fn: J, args: seq<J>, field_bindings: seq<Binding>, unmapped_required_fields: seq<string>, abi_type_coercions: seq<Coercion>, warnings: seq<string>, mapping_ok: bool, mapping_profile: J, mapping_profile_version: J, iso_message_type: J, draft_pinned: bool)
const DEF: string := "draft-generic-evm"
const VERSION: string := "SLI-DRAFT-GENERIC-EVM-2026-07-13"
// names a plain object inherits: looking them up gives a truthy value without the own fields
const Proto: seq<string> := ["constructor", "toString", "valueOf", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable", "toLocaleString", "__proto__", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"]
function OrJ(v: J, d: J): J { if Truthy(v) then v else d }
function Obj(v: J, d: J): J { if Truthy(v) && (v.JO? || v.JA?) then v else d }
function MsgType(pp: J): J { OrJ(Get(pp, "iso_message_type"), JS("pacs.008")) }
function Fields(pp: J): J { Obj(Get(pp, "iso_fields"), JO([])) }
function Frag(pp: J): J { Obj(Get(pp, "contract_abi_fragment"), JO([KV("function", JS("settlePayment")), KV("inputs", JA([]))])) }
function Inputs(pp: J): seq<J> { var i := Get(Frag(pp), "inputs"); if i.JA? then i.xs else [] }
function Prof(pp: J): J { Get(pp, "mapping_profile") }
predicate Own(pp: J) { !BadString(Prof(pp)) && Str(Prof(pp)) == DEF }
predicate Inherited(pp: J) { !BadString(Prof(pp)) && Str(Prof(pp)) in Proto }
function ProfileKey(pp: J): J { if Own(pp) || Inherited(pp) then Prof(pp) else JS(DEF) }
function Version(pp: J): J { if Inherited(pp) then JU else JS(VERSION) }
predicate KnownName(n: string) { n == "amount" || n == "currency" || n == "debtor" || n == "creditor" || n == "endToEndId" || n == "uetr" || n == "purposeCode" }
predicate Bound(n: string) { KnownName(n) || n in Proto }
function IsoField(n: string): J
{
  if n == "amount" then JS("instructedAmount") else if n == "currency" then JS("currency") else if n == "debtor" then JS("debtorAccount")
  else if n == "creditor" then JS("creditorAccount") else if n == "endToEndId" then JS("endToEndId") else if n == "uetr" then JS("uetr")
  else if n == "purposeCode" then JS("purposeCode") else JU
}
function Name(i: J): string { var n := Get(i, "name"); if Truthy(i) && Truthy(n) then Str(n) else "" }
function Type(i: J): string { var t := Get(i, "type"); if Truthy(i) && Truthy(t) then Str(t) else "bytes32" }
predicate BadInput(i: J) { (Truthy(i) && Truthy(Get(i, "name")) && BadString(Get(i, "name"))) || (Truthy(i) && Truthy(Get(i, "type")) && BadString(Get(i, "type"))) }
function Field(pp: J, f: J): J { Get(Fields(pp), Str(f)) }
function HexDigit(d: int): char requires 0 <= d < 16 { "0123456789abcdef"[d] }
function Hex(n: nat): string
  decreases n
{
  if n < 16 then [HexDigit(n)] else Hex(n / 16) + [HexDigit(n % 16)]
}
// UTF-16 code units of a string
function Units(s: string): seq<nat>
  decreases |s|
{
  if |s| == 0 then [] else
  var c := s[0] as int;
  (if c < 65536 then [c as nat] else [(55296 + (c - 65536) / 1024) as nat, (56320 + (c - 65536) % 1024) as nat]) + Units(s[1..])
}
function HexAll(us: seq<nat>): string
  decreases |us|
{
  if |us| == 0 then "" else (var h := Hex(us[0]); if |h| < 2 then "0" + h else h) + HexAll(us[1..])
}
function PadEnd(s: string, w: nat): (r: string)
  ensures |r| >= w
  decreases w - |s|
{
  if |s| >= w then s else PadEnd(s + "0", w)
}
function Bytes32(s: string): string { var u := Units(s); "0x" + PadEnd(HexAll(if |u| > 32 then u[..32] else u), 64) }
predicate HexChar(c: char) { ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F') }
predicate Address(s: string) { |s| == 42 && s[0] == '0' && s[1] == 'x' && forall i :: 2 <= i < |s| ==> HexChar(s[i]) }
predicate Digits(s: string) { |s| > 0 && forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9' }
function Dot(s: string): (d: int)
  ensures 0 <= d <= |s|
  decreases |s|
{
  if |s| == 0 || s[0] == '.' then 0 else 1 + Dot(s[1..])
}
function StripZeros(s: string): string
  decreases |s|
{
  if |s| > 1 && s[0] == '0' && '0' <= s[1] <= '9' then StripZeros(s[1..]) else s
}
function Currency(pp: J): J { var c := Get(Fields(pp), "currency"); if c.JS? then c else JN }
function Decimals(c: J): nat { if c == JS("JPY") then 0 else 2 }
function Raw(a: J): string { if Nullish(a) then "" else Trim(Str(a)) }
function Minor(a: J, c: J): J
{
  var raw := Raw(a);
  var d := Dot(raw);
  var whole := raw[..d];
  var frac := if d < |raw| then raw[d + 1..] else "";
  if !Digits(whole) || (d < |raw| && !Digits(frac)) then JN else
  var p := PadEnd(frac, Decimals(c));
  var m := StripZeros(whole + p[..Decimals(c)]);
  JS(if |m| > 0 then m else "0")
}
predicate AmountCase(n: string, t: string) { t == "uint256" && IsoField(n) == JS("instructedAmount") }
function Resolve(pp: J, n: string, t: string): J
{
  if AmountCase(n, t) then Minor(Get(Fields(pp), "instructedAmount"), Currency(pp)) else
  var v := Field(pp, IsoField(n));
  if Nullish(v) || v == JS("") then JN
  else if t == "uint256" then JN
  else if t == "bytes32" then JS(Bytes32(Str(v)))
  else if t == "address" then (if Address(Str(v)) then JS(Str(v)) else JN)
  else JS(Str(v))
}
predicate BadResolve(pp: J, n: string, t: string)
{
  if AmountCase(n, t) then var a := Get(Fields(pp), "instructedAmount"); !Nullish(a) && BadString(a)
  else var v := Field(pp, IsoField(n)); !(Nullish(v) || v == JS("")) && t != "uint256" && BadString(v)
}
predicate BadAt(pp: J, i: J) { BadInput(i) || (Bound(Name(i)) && BadResolve(pp, Name(i), Type(i))) }
predicate Throws(pp: J)
{
  Nullish(pp) || (Inherited(pp) && |Inputs(pp)| > 0) || exists i :: 0 <= i < |Inputs(pp)| && BadAt(pp, Inputs(pp)[i])
}
function CoercionName(n: string, t: string): string { if AmountCase(n, t) then "decimal-to-minor-units-uint256" else if t == "bytes32" then "utf8-to-bytes32-padded" else "passthrough" }
function NoBinding(pp: J, n: string): string { "No binding for ABI input \"" + n + "\" in mapping_profile \"" + Str(ProfileKey(pp)) + "\"." }
function Uncoercible(n: string, t: string): string { "ISO field \"" + Str(IsoField(n)) + "\" missing or uncoercible for ABI input \"" + n + "\" (type " + t + ")." }
function One(pp: J, i: J): Step
{
  var n := Name(i);
  var t := Type(i);
  if !Bound(n) then Step([], [if |n| > 0 then n else "(unnamed)"], [], [NoBinding(pp, n)], [JN])
  else
  var r := Resolve(pp, n, t);
  Step([Binding(n, IsoField(n), t, r != JN)],
       if r == JN then [n] else [],
       [Coercion(n, t, IsoField(n), CoercionName(n, t))],
       if r == JN then [Uncoercible(n, t)] else [],
       [r])
}
function Add(a: Step, b: Step): Step { Step(a.binds + b.binds, a.unmapped + b.unmapped, a.coercions + b.coercions, a.warnings + b.warnings, a.args + b.args) }
function Run(pp: J, xs: seq<J>): Step
  decreases |xs|
{
  if |xs| == 0 then Step([], [], [], [], []) else Add(Run(pp, xs[..|xs| - 1]), One(pp, xs[|xs| - 1]))
}
lemma RunArgs(pp: J, xs: seq<J>)
  ensures |Run(pp, xs).args| == |xs|
  ensures |Run(pp, xs).binds| <= |xs|
  ensures |Run(pp, xs).unmapped| == |Run(pp, xs).warnings|
  decreases |xs|
{
  if |xs| > 0 { RunArgs(pp, xs[..|xs| - 1]); }
}
function Fn(pp: J): J { OrJ(Get(Frag(pp), "function"), JS("settlePayment")) }
function AllWarnings(pp: J): seq<string> { (if |Inputs(pp)| == 0 then ["contract_abi_fragment.inputs is empty; no calldata args resolved."] else []) + Run(pp, Inputs(pp)).warnings }
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate FnRule(pp: J, o: Out) { o.fn == Fn(pp) }
predicate ProfileRule(pp: J, o: Out) { o.mapping_profile == ProfileKey(pp) && o.mapping_profile_version == Version(pp) }
predicate MsgRule(pp: J, o: Out) { o.iso_message_type == MsgType(pp) }
predicate OkRule(pp: J, o: Out) { o.mapping_ok <==> (|Run(pp, Inputs(pp)).unmapped| == 0 && |Inputs(pp)| > 0) }
predicate Pinned(o: Out) { o.draft_pinned }
predicate NoContradiction(o: Out) { o.mapping_ok ==> |o.warnings| == 0 && |o.unmapped_required_fields| == 0 }

lemma WitnessHex()
  ensures Hex(65) == "41" && Hex(0) == "0"
{ }
lemma WitnessZeros()
  ensures StripZeros("0012") == "12" && StripZeros("0") == "0"
{
  assert "0012"[1..] == "012";
  assert "012"[1..] == "12";
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.fn == Fn(pp)
  ensures o.args == Run(pp, Inputs(pp)).args
  ensures o.field_bindings == Run(pp, Inputs(pp)).binds
  ensures o.unmapped_required_fields == Run(pp, Inputs(pp)).unmapped
  ensures o.abi_type_coercions == Run(pp, Inputs(pp)).coercions
  ensures o.warnings == AllWarnings(pp)
  ensures o.mapping_ok <==> (|Run(pp, Inputs(pp)).unmapped| == 0 && |Inputs(pp)| > 0)
  ensures o.mapping_profile == ProfileKey(pp) && o.mapping_profile_version == Version(pp)
  ensures o.iso_message_type == MsgType(pp)
  ensures o.draft_pinned
  ensures |o.args| == |Inputs(pp)|
  ensures o.mapping_ok ==> |o.warnings| == 0 && |o.unmapped_required_fields| == 0
{
  var inputs := Inputs(pp);
  var res := Run(pp, inputs);
  RunArgs(pp, inputs);
  var ok := |res.unmapped| == 0 && |inputs| > 0;
  o := Out(Throws(pp), Fn(pp), res.args, res.binds, res.unmapped, res.coercions, AllWarnings(pp), ok, ProfileKey(pp), Version(pp), MsgType(pp), true);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert FnRule(pp, o);
  assert o.args == Run(pp, Inputs(pp)).args;
  assert o.field_bindings == Run(pp, Inputs(pp)).binds;
  assert o.unmapped_required_fields == Run(pp, Inputs(pp)).unmapped;
  assert o.abi_type_coercions == Run(pp, Inputs(pp)).coercions;
  assert o.warnings == AllWarnings(pp);
  assert OkRule(pp, o);
  assert ProfileRule(pp, o);
  assert MsgRule(pp, o);
  assert Pinned(o);
  assert |o.args| == |Inputs(pp)|;
  assert NoContradiction(o);
}
