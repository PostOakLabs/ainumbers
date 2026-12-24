// Model of the camera provenance check: a manifest digest that is not digest
// shaped is rejected; otherwise the claim, the hard-binding assertion and the
// signature reference decide structural validity, and the digital source type of
// the first actions assertion decides the provenance label.
//
// The raw parameter object is tagged by value kind; every value is in the domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c == '\U{B}' || c == '\U{C}' || c == '\r' || c == ' ' || c == '\U{A0}' || c == '\U{1680}' ||
  '\U{2000}' <= c <= '\U{200A}' || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimEnd(TrimStart(s))
}

const TRAINED_1: seq<char> := "http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia"
const TRAINED_2: seq<char> := "http://cv.iptc.org/newscodes/digitalsourcetype/compositeWithTrainedAlgorithmicMedia"
const DIGITAL_CAPTURE: seq<char> := "http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture"

function IsHexChar(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F')
}

function IsB64Char(c: char): bool
{
  ('a' <= c <= 'z') || ('A' <= c <= 'Z') || ('0' <= c <= '9') || c == '-' || c == '_'
}

function AllHex(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsHexChar(s[i]) && AllHex(s, i + 1)
}

function AllB64(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsB64Char(s[i]) && AllB64(s, i + 1)
}

function DigestShape(s: seq<char>): bool
{
  |s| <= 128 &&
  ((|s| >= 7 && s[..7] == "sha256:" && 16 <= |s[7..]| && AllHex(s[7..], 0)) ||
   (16 <= |s| && AllHex(s, 0)) ||
   (16 <= |s| && AllB64(s, 0)))
}

function IsHardLabel(l: seq<char>): bool
{
  l == "c2pa.hash.data" || l == "c2pa.hash.bmff"
}

function IsActionsLabel(l: seq<char>): bool
{
  l == "c2pa.actions" || l == "c2pa.actions.v2"
}

datatype Opt = None | Some(value: seq<char>)

function HardBinding(ass: seq<J>): bool
{
  exists i | 0 <= i < |ass| :: Get(ass[i], "label").JStr? && IsHardLabel(Get(ass[i], "label").s)
}

predicate IsActions(a: J)
{
  Get(a, "label").JStr? && IsActionsLabel(Get(a, "label").s)
}

function HasActions(ass: seq<J>): bool
{
  exists i | 0 <= i < |ass| :: IsActions(ass[i])
}

function SourceOf(a: J): Opt
{
  var acts := Get(a, "actions");
  if acts.JArr? && |acts.items| > 0 && Get(acts.items[0], "digitalSourceType").JStr? && Trim(Get(acts.items[0], "digitalSourceType").s) != ""
  then Some(Trim(Get(acts.items[0], "digitalSourceType").s)) else None
}

function DigitalSourceType(ass: seq<J>): Opt
  decreases |ass|
{
  if |ass| == 0 then None
  else if IsActions(ass[0]) then SourceOf(ass[0])
  else DigitalSourceType(ass[1..])
}

function ClaimWellFormed(gen_present: bool, gen: seq<char>, fmt_present: bool, iid_present: bool): bool
{
  gen_present && |gen| > 0 && fmt_present && iid_present
}

function SigRef(sig_true: bool, alg_present: bool): bool
{
  sig_true || alg_present
}

function MissingElements(cwf: bool, hb: bool, sr: bool): seq<seq<char>>
{
  (if cwf then [] else ["CLAIM_GENERATOR_FORMAT_OR_INSTANCEID"]) +
  (if hb then [] else ["HARD_BINDING_HASH_ASSERTION"]) +
  (if sr then [] else ["CLAIM_SIGNATURE_REFERENCE"])
}

lemma MissingElementsEmptyIff(cwf: bool, hb: bool, sr: bool)
  ensures (|MissingElements(cwf, hb, sr)| == 0) == (cwf && hb && sr)
{
  if cwf {
    if hb {
      if sr {
      } else {
        assert MissingElements(cwf, hb, sr) == ["CLAIM_SIGNATURE_REFERENCE"];
      }
    } else {
      if sr {
        assert MissingElements(cwf, hb, sr) == ["HARD_BINDING_HASH_ASSERTION"];
      } else {
        assert MissingElements(cwf, hb, sr) == ["HARD_BINDING_HASH_ASSERTION", "CLAIM_SIGNATURE_REFERENCE"];
      }
    }
  } else {
    if hb {
      if sr {
        assert MissingElements(cwf, hb, sr) == ["CLAIM_GENERATOR_FORMAT_OR_INSTANCEID"];
      } else {
        assert MissingElements(cwf, hb, sr) == ["CLAIM_GENERATOR_FORMAT_OR_INSTANCEID", "CLAIM_SIGNATURE_REFERENCE"];
      }
    } else {
      if sr {
        assert MissingElements(cwf, hb, sr) == ["CLAIM_GENERATOR_FORMAT_OR_INSTANCEID", "HARD_BINDING_HASH_ASSERTION"];
      } else {
        assert MissingElements(cwf, hb, sr) == ["CLAIM_GENERATOR_FORMAT_OR_INSTANCEID", "HARD_BINDING_HASH_ASSERTION", "CLAIM_SIGNATURE_REFERENCE"];
      }
    }
  }
}

lemma MissingElementsEmpty(cwf: bool, hb: bool, sr: bool)
  requires cwf && hb && sr
  ensures MissingElements(cwf, hb, sr) == []
{
}

predicate DigestGiven(pp: J) { !Get(pp, "manifest_digest").JNull? }

predicate BadDigest(pp: J)
{
  DigestGiven(pp) && !(Get(pp, "manifest_digest").JStr? && DigestShape(Trim(Get(pp, "manifest_digest").s)))
}

function DigestText(pp: J): Opt
{
  if Get(pp, "manifest_digest").JStr? then Some(Trim(Get(pp, "manifest_digest").s)) else None
}

function Assertions(pp: J): seq<J>
{
  if Get(pp, "assertions").JArr? then Get(pp, "assertions").items else []
}

function Claim(pp: J): bool
{
  var g := Get(pp, "claim_generator");
  var c := Get(pp, "claim");
  ClaimWellFormed(g.JStr?, if g.JStr? then g.s else "", Get(c, "format").JStr?, Get(c, "instanceID").JStr?)
}

function Signed(pp: J): bool
{
  var s := Get(pp, "signature");
  SigRef(Get(s, "present") == JBool(true), Get(s, "alg").JStr?)
}

datatype Chain = NoChain | SomeChain(manifest_present: bool, manifest_digest: Opt, chain_label: seq<char>)

datatype Out = OutC(
  rejected: bool,
  rejection_reason: seq<char>,
  manifest_valid: bool,
  manifest_present: bool,
  has_hard_binding: bool,
  has_actions: bool,
  digital_source_type: Opt,
  trained_algorithmic_media_flagged: bool,
  provenance_label: seq<char>,
  missing_elements: seq<seq<char>>,
  capture_chain_field: Chain,
  note: seq<char>
)

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.rejected == BadDigest(pp)
  // CANDIDATE S2
  ensures o.rejected ==> (o.rejection_reason == "manifest_digest is raw-data-shaped, not a digest" && o.capture_chain_field == NoChain)
  // SPEC S3
  ensures !o.rejected ==> o.manifest_valid == (Claim(pp) && HardBinding(Assertions(pp)) && Signed(pp))
  // SPEC S4
  ensures !o.rejected ==> o.manifest_present == (DigestGiven(pp) || |Assertions(pp)| > 0 || Claim(pp))
  // SPEC S5
  ensures !o.rejected ==> o.has_hard_binding == HardBinding(Assertions(pp))
  // SPEC S6
  ensures !o.rejected ==> o.has_actions == HasActions(Assertions(pp))
  // SPEC S7
  ensures !o.rejected ==> o.digital_source_type == DigitalSourceType(Assertions(pp))
  // SPEC S8
  ensures !o.rejected ==> o.trained_algorithmic_media_flagged == (o.digital_source_type == Some(TRAINED_1) || o.digital_source_type == Some(TRAINED_2))
  // SPEC S9
  ensures !o.rejected ==> o.provenance_label == (if o.trained_algorithmic_media_flagged then "ai_generated_flagged" else if (o.digital_source_type == Some(DIGITAL_CAPTURE) && o.manifest_valid) then "genuine_capture_asserted" else "indeterminate")
  // CANDIDATE S10
  ensures !o.rejected ==> o.missing_elements == MissingElements(Claim(pp), HardBinding(Assertions(pp)), Signed(pp))
  // SPEC S11
  ensures o.capture_chain_field == (if o.rejected then NoChain else SomeChain(o.manifest_present, DigestText(pp), "asserted"))
  // SPEC S12
  ensures !o.rejected ==> (o.manifest_valid == (|o.missing_elements| == 0))
  ensures !o.rejected ==> o.note == "Structural check only -- no trust-list / chain-of-trust claim. digitalSourceType is read verbatim off the c2pa.actions assertion as declared by the manifest generator."
{
  var assertions := Assertions(pp);
  var cwf := Claim(pp);
  var hb := HardBinding(assertions);
  var hasAct := HasActions(assertions);
  var sr := Signed(pp);
  var miss := MissingElements(cwf, hb, sr);
  var valid := |miss| == 0;
  var present := DigestGiven(pp) || |assertions| > 0 || cwf;
  var dst := DigitalSourceType(assertions);
  var trained := dst == Some(TRAINED_1) || dst == Some(TRAINED_2);
  var capture := dst == Some(DIGITAL_CAPTURE);
  var prov := if trained then "ai_generated_flagged" else if (capture && valid) then "genuine_capture_asserted" else "indeterminate";
  var reject := BadDigest(pp);
  var reason := if reject then "manifest_digest is raw-data-shaped, not a digest" else "";
  var chain := if reject then NoChain else SomeChain(present, DigestText(pp), "asserted");

  MissingElementsEmptyIff(cwf, hb, sr);
  o := OutC(reject, reason, valid, present, hb, hasAct, dst, trained, prov, miss, chain,
            "Structural check only -- no trust-list / chain-of-trust claim. digitalSourceType is read verbatim off the c2pa.actions assertion as declared by the manifest generator.");
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.rejected == BadDigest(pp);
  assert o.rejected ==> (o.rejection_reason == "manifest_digest is raw-data-shaped, not a digest" && o.capture_chain_field == NoChain);
  assert !o.rejected ==> o.manifest_valid == (Claim(pp) && HardBinding(Assertions(pp)) && Signed(pp));
  assert !o.rejected ==> o.manifest_present == (DigestGiven(pp) || |Assertions(pp)| > 0 || Claim(pp));
  assert !o.rejected ==> o.has_hard_binding == HardBinding(Assertions(pp));
  assert !o.rejected ==> o.has_actions == HasActions(Assertions(pp));
  assert !o.rejected ==> o.digital_source_type == DigitalSourceType(Assertions(pp));
  assert !o.rejected ==> o.trained_algorithmic_media_flagged == (o.digital_source_type == Some(TRAINED_1) || o.digital_source_type == Some(TRAINED_2));
  assert !o.rejected ==> o.provenance_label == (if o.trained_algorithmic_media_flagged then "ai_generated_flagged" else if (o.digital_source_type == Some(DIGITAL_CAPTURE) && o.manifest_valid) then "genuine_capture_asserted" else "indeterminate");
  assert !o.rejected ==> o.missing_elements == MissingElements(Claim(pp), HardBinding(Assertions(pp)), Signed(pp));
  assert o.capture_chain_field == (if o.rejected then NoChain else SomeChain(o.manifest_present, DigestText(pp), "asserted"));
  assert !o.rejected ==> (o.manifest_valid == (|o.missing_elements| == 0));
  assert !o.rejected ==> o.note == "Structural check only -- no trust-list / chain-of-trust claim. digitalSourceType is read verbatim off the c2pa.actions assertion as declared by the manifest generator.";
}
