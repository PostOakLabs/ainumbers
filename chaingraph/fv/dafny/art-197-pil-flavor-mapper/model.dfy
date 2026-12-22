// Target: art-197-pil-flavor-mapper. Model of compute(pp).output_payload.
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

// NoId (undefined): the kernel leaves licenseTermsId out of pil_terms for the two commercial flavours
datatype Terms = Terms(licenseTermsId: J, transferable: bool, commercialUse: bool, commercialAttribution: bool, commercialRevShare: J, derivativesAllowed: bool, derivativesAttribution: bool, derivativesReciprocal: bool, defaultMintingFee: J)
datatype Out = Out(refused: bool, unmodelled: bool, flavor: string, flavor_label: string, pil_terms: Terms, license_terms_id: J, docs: string, disclaimer: string)
const DOCS: string := "https://docs.story.foundation/concepts/programmable-ip-license/pil-flavors"
const DISC: string := "Selection only. Not legal advice. Story PIL documentation and license text govern; consult a licensed attorney before relying on any output."
const NC: string := "non_commercial_social_remixing"
const CU: string := "commercial_use"
const CR: string := "commercial_remix"
function Or(v: J, d: J): J { if Nullish(v) then d else v }
function Commercial(pp: J): J { Or(Get(pp, "commercial_use"), JB(false)) }
function Derivs(pp: J): J { Or(Get(pp, "derivatives_allowed"), JB(true)) }
function Fee(pp: J): J { Or(Get(pp, "minting_fee"), JNum("0")) }
function Rev(pp: J): J { Or(Get(pp, "rev_share_pct"), JNum("0")) }
predicate Yes(v: J) { v == JB(true) || v == JS("yes") }
function Flavor(pp: J): string { if !Yes(Commercial(pp)) then NC else if !Yes(Derivs(pp)) then CU else CR }
// Number(v) as a number string. Strings, arrays and objects are not modelled.
predicate Unparsed(v: J) { v.JS? || v.JA? || v.JO? }
predicate Unmodelled(pp: J) { Nullish(pp) || Unparsed(Fee(pp)) || Unparsed(Rev(pp)) }
function Num(v: J): string { if v.JNum? then v.s else if v == JB(true) then "1" else "0" }
function IntPart(s: string): string
  decreases |s|
{
  if |s| == 0 || s[0] == '.' then "" else [s[0]] + IntPart(s[1..])
}
predicate HasExp(s: string) { 'e' in s }
predicate NegExp(s: string) { exists i :: 0 <= i < |s| - 1 && s[i] == 'e' && s[i + 1] == '-' }
// floor of a JavaScript number from its String() form, then at least 0.
// A positive exponent only appears from 1e21 up, where every double is an integer.
function Floor(s: string): string
{
  if |s| == 0 || s[0] == '-' then "0" else if HasExp(s) then (if NegExp(s) then "0" else s) else IntPart(s)
}
predicate OverHundred(s: string)
{
  HasExp(s) || |s| > 3 || (|s| == 3 && s != "100")
}
function Capped(s: string): string { if OverHundred(s) then "100" else s }
function FeeOut(pp: J): J { JNum(Floor(Num(Fee(pp)))) }
function RevOut(pp: J): J { JNum(Capped(Floor(Num(Rev(pp))))) }
function TermsOf(f: string, fee: J, rev: J): Terms
{
  if f == NC then Terms(JNum("1"), true, false, false, JNum("0"), true, true, true, JNum("0"))
  else if f == CU then Terms(JU, true, true, true, JNum("0"), false, false, false, fee)
  else Terms(JU, true, true, true, rev, true, true, true, fee)
}
function Label(f: string): string { if f == NC then "Non-Commercial Social Remixing" else if f == CU then "Commercial Use" else "Commercial Remix" }
predicate NeverRefused(o: Out) { !o.refused }
predicate DomainRule(pp: J, o: Out) { o.unmodelled <==> Unmodelled(pp) }
predicate NcRule(pp: J, o: Out) { o.flavor == NC <==> !Yes(Commercial(pp)) }
predicate CuRule(pp: J, o: Out) { o.flavor == CU <==> (Yes(Commercial(pp)) && !Yes(Derivs(pp))) }
predicate CrRule(pp: J, o: Out) { o.flavor == CR <==> (Yes(Commercial(pp)) && Yes(Derivs(pp))) }
predicate TermsRule(pp: J, o: Out) { o.pil_terms == TermsOf(Flavor(pp), FeeOut(pp), RevOut(pp)) }
predicate IdRule(pp: J, o: Out) { o.license_terms_id == (if Flavor(pp) == NC then JNum("1") else JN) }
predicate CommercialIffNotNc(o: Out) { o.pil_terms.commercialUse <==> o.flavor != NC }
predicate ShareOnlyForRemix(o: Out) { o.pil_terms.commercialRevShare != JNum("0") ==> o.flavor == CR }

lemma Distinct()
  ensures NC != CU && NC != CR && CU != CR
{ }
lemma WitnessNegative()
  ensures Floor("-3.5") == "0" && !OverHundred("100")
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.unmodelled <==> Unmodelled(pp)
  ensures o.flavor == Flavor(pp)
  ensures o.flavor == NC <==> !Yes(Commercial(pp))
  ensures o.flavor == CU <==> (Yes(Commercial(pp)) && !Yes(Derivs(pp)))
  ensures o.flavor == CR <==> (Yes(Commercial(pp)) && Yes(Derivs(pp)))
  ensures o.flavor_label == Label(o.flavor)
  ensures o.pil_terms == TermsOf(Flavor(pp), FeeOut(pp), RevOut(pp))
  ensures o.license_terms_id == (if Flavor(pp) == NC then JNum("1") else JN)
  ensures o.docs == DOCS
  ensures o.disclaimer == DISC
  ensures o.pil_terms.commercialUse <==> o.flavor != NC
  ensures o.pil_terms.commercialRevShare != JNum("0") ==> o.flavor == CR
{
  var com := Yes(Commercial(pp));
  var der := Yes(Derivs(pp));
  var f := if !com then NC else if !der then CU else CR;
  var terms := TermsOf(f, FeeOut(pp), RevOut(pp));
  var id := if f == NC then JNum("1") else JN;
  Distinct();
  o := Out(false, Unmodelled(pp), f, Label(f), terms, id, DOCS, DISC);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert DomainRule(pp, o);
  assert o.flavor == Flavor(pp);
  assert NcRule(pp, o);
  assert CuRule(pp, o);
  assert CrRule(pp, o);
  assert o.flavor_label == Label(o.flavor);
  assert TermsRule(pp, o);
  assert IdRule(pp, o);
  assert o.docs == DOCS;
  assert o.disclaimer == DISC;
  assert CommercialIffNotNc(o);
  assert ShareOnlyForRemix(o);
}
