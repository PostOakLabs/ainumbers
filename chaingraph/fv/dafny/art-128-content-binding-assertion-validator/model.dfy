// Model of compute(pp).output_payload for the content-binding assertion validator.
// The raw parameter object is tagged by value kind; JUndef marks an absent
// property. binding_type is echoed as supplied (an absent or null value is
// echoed as null). compliance_flags is outside output_payload.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)

function {:fuel 20} Look(o: seq<(seq<char>, J)>, k: seq<char>): J
  decreases |o|
{
  if |o| == 0 then JUndef
  else if o[0].0 == k then o[0].1
  else Look(o[1..], k)
}

function {:fuel 20} Get(v: J, k: seq<char>): J
{
  if v.JObj? then Look(v.entries, k) else JUndef
}

// value ?? null
function Echo(v: J): J
{
  if v.JUndef? || v.JNull? then JNull else v
}

function IsHardString(v: J): bool { v.JStr? && v.s == "hard" }
function IsBothString(v: J): bool { v.JStr? && v.s == "both" }
function IsSoftString(v: J): bool { v.JStr? && v.s == "soft" }

function {:fuel 20} HasHard(pp: J): bool
{
  var b := Get(pp, "binding_type");
  IsHardString(b) || IsBothString(b)
}

function {:fuel 20} HasSoft(pp: J): bool
{
  var b := Get(pp, "binding_type");
  IsSoftString(b) || IsBothString(b)
}

// /^sha256:[0-9a-f]{64}$/
function IsHexLower(c: char): bool
{
  ('0' <= c && c <= '9') || ('a' <= c && c <= 'f')
}
function {:fuel 20} AllHexLower(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsHexLower(s[0]) && AllHexLower(s[1..])
}
function {:fuel 20} IsSha(v: J): bool
{
  v.JStr? && |v.s| == 71 && v.s[..7] == "sha256:" && AllHexLower(v.s[7..])
}

function {:fuel 20} HashesWellFormed(pp: J): bool
{
  IsSha(Get(pp, "asset_bytes_hash")) && IsSha(Get(pp, "claimed_hard_binding_hash"))
}

function {:fuel 20} HardMatch(pp: J): bool
{
  var a := Get(pp, "asset_bytes_hash");
  var c := Get(pp, "claimed_hard_binding_hash");
  HasHard(pp) && HashesWellFormed(pp) && a.JStr? && c.JStr? && a.s == c.s
}

function {:fuel 20} SoftPresent(pp: J): bool
{
  var sp := Get(pp, "soft_binding_identifier_present");
  HasSoft(pp) && sp.JBool? && sp.b
}

function {:fuel 20} VerdictOf(pp: J): seq<char>
{
  if HardMatch(pp) then "TAMPER_EVIDENT"
  else if SoftPresent(pp) then "SOFT_BINDING_ONLY"
  else "UNBOUND"
}

function HardType(pp: J): bool
{
  var b := Get(pp, "binding_type");
  b.JStr? && (b.s == "hard" || b.s == "both")
}

function SoftType(pp: J): bool
{
  var b := Get(pp, "binding_type");
  b.JStr? && (b.s == "soft" || b.s == "both")
}

function ShaText(v: J): bool
{
  v.JStr? && |v.s| == 71 && v.s[..7] == "sha256:" && AllHexLower(v.s[7..])
}

function HardRule(pp: J): bool
{
  HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) &&
    Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")
}

function SoftRule(pp: J): bool
{
  SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true)
}

predicate InDomain(pp: J)
{
  !pp.JNull? && !pp.JUndef?
}

datatype Out = Out(
  binding_type: J,
  hard_binding_matches: bool,
  tamper_evident: bool,
  soft_binding_present: bool,
  verdict: seq<char>
)

method TwinCompute(pp: J) returns (o: Out)
  // binding_type echoes the supplied value, or null when absent or null.
  ensures o.binding_type == (if Get(pp, "binding_type").JUndef? || Get(pp, "binding_type").JNull? then JNull else Get(pp, "binding_type"))
  // A hard match needs binding_type hard or both, two well-formed sha256 hashes, and equal hashes.
  ensures o.hard_binding_matches <==> HardRule(pp)
  // The result is tamper-evident exactly when the hard binding matches.
  ensures o.tamper_evident <==> (HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash"))
  // The soft binding is present only for soft or both with the flag exactly true.
  ensures o.soft_binding_present <==> (SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true))
  // Verdict cases, one property per case; together they cover every input.
  ensures (HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")) ==> o.verdict == "TAMPER_EVIDENT"
  ensures !(HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")) && SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true) ==> o.verdict == "SOFT_BINDING_ONLY"
  ensures !(HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")) && !(SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true)) ==> o.verdict == "UNBOUND"
{
  o := Out(Echo(Get(pp, "binding_type")), HardMatch(pp), HardMatch(pp), SoftPresent(pp), VerdictOf(pp));
}

method TwinComputeFull(pp: J) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.binding_type == (if Get(pp, "binding_type").JUndef? || Get(pp, "binding_type").JNull? then JNull else Get(pp, "binding_type"));
  assert o.hard_binding_matches <==> HardRule(pp);
  assert o.tamper_evident <==> (HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash"));
  assert o.soft_binding_present <==> (SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true));
  assert (HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")) ==> o.verdict == "TAMPER_EVIDENT";
  assert !(HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")) && SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true) ==> o.verdict == "SOFT_BINDING_ONLY";
  assert !(HardType(pp) && ShaText(Get(pp, "asset_bytes_hash")) && ShaText(Get(pp, "claimed_hard_binding_hash")) && Get(pp, "asset_bytes_hash") == Get(pp, "claimed_hard_binding_hash")) && !(SoftType(pp) && Get(pp, "soft_binding_identifier_present") == JBool(true)) ==> o.verdict == "UNBOUND";
}

method AssertHelpers()
{
  assert Echo(JUndef) == JNull;
  assert Echo(JNull) == JNull;
  assert Echo(JNum("5")) == JNum("5");
  assert Echo(JArr([])) == JArr([]);
  assert Get(JObj([("a", JNum("1"))]), "a") == JNum("1");
  assert Get(JNum("1"), "a") == JUndef;
  assert IsHardString(JStr("hard")) && !IsHardString(JStr("hard "));
  assert IsSoftString(JStr("soft")) && !IsSoftString(JStr("Soft"));
  assert IsBothString(JStr("both")) && !IsBothString(JStr("Both"));
  assert !SoftPresent(JObj([("binding_type", JStr("hard")), ("soft_binding_identifier_present", JBool(true))]));
  assert !SoftPresent(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JBool(false))]));
  assert Get(JObj([]), "a") == JUndef;
  assert Get(JObj([("a", JNum("1"))]), "a") == JNum("1");
  assert Get(JArr([]), "a") == JUndef;
  assert Echo(JStr("")) == JStr("");
  assert Echo(JBool(false)) == JBool(false);
  assert HasHard(JObj([("binding_type", JStr("both"))]));
  assert HasSoft(JObj([("binding_type", JStr("both"))]));
  assert !HasHard(JObj([("binding_type", JStr("soft"))]));
  assert !HasSoft(JObj([("binding_type", JStr("hard"))]));
  assert !IsHardString(JNum("1")) && !IsBothString(JNull) && !IsSoftString(JUndef);
  assert IsHexLower('0') && IsHexLower('9') && IsHexLower('a') && IsHexLower('f');
  assert !IsHexLower('A') && !IsHexLower('g') && !IsHexLower(':');
  assert AllHexLower("");
  assert !AllHexLower("0123456789abcdeA");
  assert !IsSha(JStr("sha256:"));
  assert !IsSha(JNum("1"));
  assert !HardMatch(JObj([("binding_type", JStr("hard"))]));
  assert !SoftPresent(JObj([("binding_type", JStr("soft"))]));
  assert SoftPresent(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JBool(true))]));
  assert !SoftPresent(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JStr("true"))]));
  assert VerdictOf(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JBool(true))])) == "SOFT_BINDING_ONLY";
  assert VerdictOf(JObj([("binding_type", JStr("hard"))])) == "UNBOUND";
  assert VerdictOf(JObj([])) == "UNBOUND";
}

lemma WitnessSoft()
  ensures !HardMatch(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JBool(true))]))
  ensures SoftPresent(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JBool(true))]))
  ensures VerdictOf(JObj([("binding_type", JStr("soft")), ("soft_binding_identifier_present", JBool(true))])) == "SOFT_BINDING_ONLY"
{}

lemma WitnessBothSoft()
  ensures !HardMatch(JObj([("binding_type", JStr("both")), ("soft_binding_identifier_present", JBool(true))]))
  ensures SoftPresent(JObj([("binding_type", JStr("both")), ("soft_binding_identifier_present", JBool(true))]))
  ensures VerdictOf(JObj([("binding_type", JStr("both")), ("soft_binding_identifier_present", JBool(true))])) == "SOFT_BINDING_ONLY"
{}

lemma WitnessUnbound()
  ensures !HardMatch(JObj([("binding_type", JStr("hard")), ("soft_binding_identifier_present", JBool(true))]))
  ensures !SoftPresent(JObj([("binding_type", JStr("hard")), ("soft_binding_identifier_present", JBool(true))]))
  ensures VerdictOf(JObj([("binding_type", JStr("hard")), ("soft_binding_identifier_present", JBool(true))])) == "UNBOUND"
{}

lemma WitnessHard(h: seq<char>)
  requires |h| == 71 && h[..7] == "sha256:" && AllHexLower(h[7..])
  ensures HardMatch(JObj([("binding_type", JStr("hard")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(h))]))
  ensures VerdictOf(JObj([("binding_type", JStr("hard")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(h))])) == "TAMPER_EVIDENT"
{}

lemma WitnessHardSoft(h: seq<char>)
  requires |h| == 71 && h[..7] == "sha256:" && AllHexLower(h[7..])
  ensures HardMatch(JObj([("binding_type", JStr("both")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(h)), ("soft_binding_identifier_present", JBool(true))]))
  ensures SoftPresent(JObj([("binding_type", JStr("both")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(h)), ("soft_binding_identifier_present", JBool(true))]))
  ensures VerdictOf(JObj([("binding_type", JStr("both")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(h)), ("soft_binding_identifier_present", JBool(true))])) == "TAMPER_EVIDENT"
{}

lemma WitnessSoftHashes(h: seq<char>)
  requires |h| == 71 && h[..7] == "sha256:" && AllHexLower(h[7..])
  ensures !HardMatch(JObj([("binding_type", JStr("soft")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(h))]))
{}

lemma WitnessMismatch(h: seq<char>, k: seq<char>)
  requires |h| == 71 && h[..7] == "sha256:" && AllHexLower(h[7..])
  requires |k| == 71 && k[..7] == "sha256:" && AllHexLower(k[7..]) && h != k
  ensures HashesWellFormed(JObj([("binding_type", JStr("hard")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(k))]))
  ensures !HardMatch(JObj([("binding_type", JStr("hard")), ("asset_bytes_hash", JStr(h)), ("claimed_hard_binding_hash", JStr(k))]))
  ensures !HashesWellFormed(JObj([("binding_type", JStr("hard")), ("asset_bytes_hash", JStr(h))]))
{}
