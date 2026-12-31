// Target: art-203-embedded-license-selector. Model of compute(pp).output_payload.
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

datatype Tier = Tier(id: string, label_: string, description: string, public_display: bool, allow_sharing: bool, commercial_use: bool, url: string, step: string)
datatype Out = Out(refused: bool, tier_id: string, label_: string, description: string, in_commercial: bool, in_public: bool, in_sharing: bool, decision_path: seq<string>, public_display: bool, allow_sharing: bool, commercial_use: bool, source_url: string, source_family: string, disclaimer: string)
const FAMILY: string := "SolSea/ALL.ART embedded-license"
const DISC: string := "Not legal advice. Selection only. The published SolSea/ALL.ART license terms govern. Consult a licensed attorney for your jurisdiction."
function Choose(c: bool, p: bool, s: bool): Tier
{
  if c then Tier("REPRODUCTION_COMMERCIAL", "Reproduction + Commercial Use", "Reproduction and commercial use permitted.", true, true, true, "https://solsea.io/license", "commercial_use=true → REPRODUCTION_COMMERCIAL")
  else if p && s then Tier("PUBLIC_DISPLAY_NC", "Public Display + Non-Commercial Sharing / No Commercial", "Public display and non-commercial sharing permitted. Commercial use not permitted.", true, true, false, "https://solsea.io/license", "commercial_use=false, public_display=true, allow_sharing=true → PUBLIC_DISPLAY_NC")
  else if p then Tier("PERSONAL_PUBLIC_NC", "Personal + Public Display / No Commercial", "Personal use and public display permitted. Sharing and commercial use not permitted.", true, false, false, "https://solsea.io/license", "commercial_use=false, public_display=true, allow_sharing=false → PERSONAL_PUBLIC_NC")
  else Tier("PRIVATE_NC", "Private / No Commercial", "Private use only. No public display, no sharing, no commercial use.", false, false, false, "https://solsea.io/license", "commercial_use=false, public_display=false → PRIVATE_NC")
}

predicate Yes(v: J) { v == JB(true) || v == JNum("1") || v == JS("1") || v == JS("true") || v == JS("yes") }
predicate Com(pp: J) { Yes(Get(pp, "commercial_use")) }
predicate Pub(pp: J) { Yes(Get(pp, "public_display")) }
predicate Shr(pp: J) { Yes(Get(pp, "allow_sharing")) }
function Want(pp: J): Tier { Choose(Com(pp), Pub(pp), Shr(pp)) }
predicate NeverRefused(o: Out) { !o.refused }
predicate IdRuleT(pp: J, o: Out) { o.tier_id == Want(pp).id }
predicate LabelRule(pp: J, o: Out) { o.label_ == Want(pp).label_ }
predicate DescRule(pp: J, o: Out) { o.description == Want(pp).description }
predicate InCommercial(pp: J, o: Out) { o.in_commercial <==> Com(pp) }
predicate InPublic(pp: J, o: Out) { o.in_public <==> Pub(pp) }
predicate InSharing(pp: J, o: Out) { o.in_sharing <==> Shr(pp) }
predicate PathRule(pp: J, o: Out) { o.decision_path == [Want(pp).step] }
predicate DisplayRight(pp: J, o: Out) { o.public_display <==> Want(pp).public_display }
predicate SharingRight(pp: J, o: Out) { o.allow_sharing <==> Want(pp).allow_sharing }
predicate CommercialRight(pp: J, o: Out) { o.commercial_use <==> Want(pp).commercial_use }
predicate UrlRuleT(pp: J, o: Out) { o.source_url == Want(pp).url }
predicate CommercialRightsEchoInput(o: Out) { o.commercial_use <==> o.in_commercial }
predicate CommercialGrantsAll(o: Out) { o.commercial_use ==> (o.public_display && o.allow_sharing) }
predicate SharingNeedsDisplay(o: Out) { o.allow_sharing ==> o.public_display }
predicate OneStep(o: Out) { |o.decision_path| == 1 }

lemma WitnessCommercial()
  ensures Choose(true, false, false).commercial_use && Choose(true, false, false).allow_sharing
{ }
lemma WitnessPrivate()
  ensures !Choose(false, false, true).allow_sharing && !Choose(false, false, true).public_display
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.tier_id == Want(pp).id
  ensures o.label_ == Want(pp).label_
  ensures o.description == Want(pp).description
  ensures o.in_commercial <==> Com(pp)
  ensures o.in_public <==> Pub(pp)
  ensures o.in_sharing <==> Shr(pp)
  ensures o.decision_path == [Want(pp).step]
  ensures o.public_display <==> Want(pp).public_display
  ensures o.allow_sharing <==> Want(pp).allow_sharing
  ensures o.commercial_use <==> Want(pp).commercial_use
  ensures o.source_url == Want(pp).url
  ensures o.source_family == FAMILY
  ensures o.disclaimer == DISC
  ensures o.commercial_use <==> o.in_commercial
  ensures o.commercial_use ==> (o.public_display && o.allow_sharing)
  ensures o.allow_sharing ==> o.public_display
  ensures |o.decision_path| == 1
{
  var c := Com(pp);
  var p := Pub(pp);
  var s := Shr(pp);
  var w := Choose(c, p, s);
  o := Out(false, w.id, w.label_, w.description, c, p, s, [w.step], w.public_display, w.allow_sharing, w.commercial_use, w.url, FAMILY, DISC);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert IdRuleT(pp, o);
  assert LabelRule(pp, o);
  assert DescRule(pp, o);
  assert InCommercial(pp, o);
  assert InPublic(pp, o);
  assert InSharing(pp, o);
  assert PathRule(pp, o);
  assert DisplayRight(pp, o);
  assert SharingRight(pp, o);
  assert CommercialRight(pp, o);
  assert UrlRuleT(pp, o);
  assert o.source_family == FAMILY;
  assert o.disclaimer == DISC;
  assert CommercialRightsEchoInput(o);
  assert CommercialGrantsAll(o);
  assert SharingNeedsDisplay(o);
  assert OneStep(o);
}
