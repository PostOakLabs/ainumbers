// Target: art-196-cant-be-evil-license-selector. Model of compute(pp).output_payload.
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

datatype Lic = Lic(current_enum: string, launch_alias: string, ord: string, commercial: bool, exclusivity: J, derivatives: bool, sublicense: J, objectionable: bool, creator_retains: bool, caveats: seq<string>)
datatype Out = Out(refused: bool, cbe_id: string, lic: Lic, ord_num: J, arweave_uri: string, arweave_uri_legacy: string, reference_url: string, matrix_verified: string, disclaimer: string)
const CUR: string := "ar://zmc1WTspIhFyVY82bwfAIcIExLFH5lUcHHUN0wXg4W8/"
const OLD: string := "ar://_D9kN1WrNWbCq55BSAGRbTB4bS3v8QAPTYmBThSbX3A/"
const REF: string := "https://github.com/a16z/cant-be-evil/"
const VERIFIED: string := "2026-07-02"
const DISC: string := "Selection only. Not legal advice. The canonical Arweave license texts govern; verify before relying on any output for commercial or legal decisions."
const EXCL: string := "Exclusive (qualified: no trademark rights §1.3; creator retains copyright ownership and all unlicensed rights §1.1)"
const SUB: string := "Yes (conditions in §1.4)"
const SUBLIM: string := "Limited (display-enablement only, §1.1 and §1.4)"
function Or(v: J, d: J): J { if Nullish(v) then d else v }
predicate Yes(v: J) { v == JB(true) || v == JS("yes") }
predicate Waive(pp: J) { Yes(Or(Get(pp, "waive_all"), JB(false))) }
predicate Com(pp: J) { Yes(Or(Get(pp, "commercial"), JB(true))) }
predicate Excl(pp: J) { Yes(Or(Get(pp, "exclusive"), JB(false))) }
predicate Hate(pp: J) { Yes(Or(Get(pp, "hate_speech_termination"), JB(false))) }
function Resolve(w: bool, c: bool, e: bool, h: bool): string
{
  if w then "CBE_CC0" else if !c then (if h then "CBE_PR_HS" else "CBE_PR") else if e then "CBE_ECR" else if h then "CBE_NECR_HS" else "CBE_NECR"
}
function Id(pp: J): string { Resolve(Waive(pp), Com(pp), Excl(pp), Hate(pp)) }
function Licence(id: string): Lic
{
  if id == "CBE_CC0" then Lic("PUBLIC", "CBE_CC0", "0", true, JN, true, JN, false, false, [
    "CC0 waives all rights. No copyright, no conditions. The general public receives the grant, not only the NFT holder.",
    "No §2/§3 apparatus applies. There are no sublicensing conditions, exclusivity terms, or breach-termination provisions."])
  else if id == "CBE_ECR" then Lic("EXCLUSIVE", "CBE_ECR", "1", true, JS(EXCL), true, JS(SUB), false, true, [
    "\"No Creator Retention\" in this license means the creator gives up retained commercial exploitation only, via a pre-grant covenant (§1.2(a)). The creator still OWNS the copyright; this is a license, not an assignment.",
    "Exclusivity is qualified: no trademark rights transfer (§1.3), and the creator may continue pre-grant uses; other media owners may create derivatives of their own media (§1.2).",
    "Auto-transfer on NFT sale (§1.4); sublicenses from prior holder terminate on transfer. OFAC check applies."])
  else if id == "CBE_NECR" then Lic("COMMERCIAL", "CBE_NECR", "2", true, JS("Non-exclusive"), true, JS(SUB), false, true, [
    "Creator retains copyright and the right to exploit and create future derivatives (§1.2(a)).",
    "Auto-transfer on NFT sale (§1.4); sublicenses from prior holder terminate on transfer. OFAC check applies.",
    "No revenue cap in this license. Revenue caps belong to other license families; do not import them here."])
  else if id == "CBE_NECR_HS" then Lic("COMMERCIAL_NO_HATE", "CBE_NECR_HS", "3", true, JS("Non-exclusive"), true, JS(SUB), true, true, [
    "§1.6 is a broad objectionable-use restriction (11 categories, wider than hate speech), enforced at Creator sole discretion (DAO-delegable) via ordinary §3.2 material-breach termination. It is NOT automatic termination.",
    "Creator retains copyright and the right to exploit and create future derivatives (§1.2(a)).",
    "No revenue cap in this license."])
  else if id == "CBE_PR" then Lic("PERSONAL", "CBE_PR", "4", false, JN, false, JS(SUBLIM), false, true, [
    "Use and display permitted; modification is NOT permitted (§1.1).",
    "Sublicensing is limited to display-enablement only (§1.1 and §1.4); not a general sublicense.",
    "Auto-transfer on NFT sale (§1.4). OFAC check applies."])
  else Lic("PERSONAL_NO_HATE", "CBE_PR_HS", "5", false, JN, false, JS(SUBLIM), true, true, [
    "§1.6 is a broad objectionable-use restriction (11 categories), enforced via ordinary §3.2 material-breach termination. It is NOT automatic termination.",
    "Use and display permitted; modification is NOT permitted (§1.1).",
    "Sublicensing is limited to display-enablement only (§1.1 and §1.4)."])
}
predicate NeverRefused(o: Out) { !o.refused }
predicate LicRule(pp: J, o: Out) { o.lic == Licence(Id(pp)) }
predicate OrdRule(o: Out) { o.ord_num == JNum(o.lic.ord) }
predicate Cc0Rule(pp: J, o: Out) { o.cbe_id == "CBE_CC0" <==> Waive(pp) }
predicate CommercialRule(pp: J, o: Out) { o.lic.commercial <==> (Waive(pp) || Com(pp)) }
predicate ExclusiveRule(pp: J, o: Out) { o.cbe_id == "CBE_ECR" <==> (!Waive(pp) && Com(pp) && Excl(pp)) }
predicate HateRule(pp: J, o: Out) { o.lic.objectionable <==> (!Waive(pp) && Hate(pp) && !(Com(pp) && Excl(pp))) }
predicate CommercialIffDerivatives(o: Out) { o.lic.commercial <==> o.lic.derivatives }
predicate ExclusiveOnlyIfCommercial(o: Out) { o.lic.exclusivity != JN ==> o.lic.commercial }

lemma WitnessResolve()
  ensures Resolve(true, false, true, true) == "CBE_CC0" && Resolve(false, false, true, true) == "CBE_PR_HS" && Resolve(false, true, true, true) == "CBE_ECR"
{ }
lemma WitnessOrd()
  ensures Licence("CBE_CC0").ord == "0" && Licence("CBE_NECR").ord == "2"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.cbe_id == Id(pp)
  ensures o.lic == Licence(Id(pp))
  ensures o.ord_num == JNum(o.lic.ord)
  ensures o.arweave_uri == CUR + o.lic.ord
  ensures o.arweave_uri_legacy == OLD + o.lic.ord
  ensures o.reference_url == REF
  ensures o.matrix_verified == VERIFIED
  ensures o.disclaimer == DISC
  ensures o.cbe_id == "CBE_CC0" <==> Waive(pp)
  ensures o.lic.commercial <==> (Waive(pp) || Com(pp))
  ensures o.cbe_id == "CBE_ECR" <==> (!Waive(pp) && Com(pp) && Excl(pp))
  ensures o.lic.objectionable <==> (!Waive(pp) && Hate(pp) && !(Com(pp) && Excl(pp)))
  ensures o.lic.commercial <==> o.lic.derivatives
  ensures o.lic.exclusivity != JN ==> o.lic.commercial
{
  var id := Id(pp);
  var l := Licence(id);
  o := Out(false, id, l, JNum(l.ord), CUR + l.ord, OLD + l.ord, REF, VERIFIED, DISC);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert o.cbe_id == Id(pp);
  assert LicRule(pp, o);
  assert OrdRule(o);
  assert o.arweave_uri == CUR + o.lic.ord;
  assert o.arweave_uri_legacy == OLD + o.lic.ord;
  assert o.reference_url == REF;
  assert o.matrix_verified == VERIFIED;
  assert o.disclaimer == DISC;
  assert Cc0Rule(pp, o);
  assert CommercialRule(pp, o);
  assert ExclusiveRule(pp, o);
  assert HateRule(pp, o);
  assert CommercialIffDerivatives(o);
  assert ExclusiveOnlyIfCommercial(o);
}
