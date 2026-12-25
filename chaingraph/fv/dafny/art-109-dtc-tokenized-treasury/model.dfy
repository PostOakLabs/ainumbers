// Model of the tokenized U.S. Treasury issuance check: custody linkage, Fed
// eligibility of the CUSIP class, ComposerX DAML lifecycle coverage, delivery
// versus payment readiness, collateral reuse and the overall verdict.
//
// The raw parameter object is tagged by value kind. Upper- and lower-casing cover
// every character that can reach one of the compared literals. Non-string CUSIP
// classes or lifecycle events (the tool throws on them), some custody reference
// shapes, and templates that carry their own conversion
// members are outside the modelled domain.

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

datatype Out = Out(
  custodyLinkOk: bool,
  fedEligible: bool,
  damlLifecycleGaps: seq<seq<char>>,
  damlTemplateOk: bool,
  dvpReady: bool,
  collateralReuseOk: bool,
  verdict: seq<char>
)

function Cfg(pp: J, k: seq<char>): J
{
  Get(Get(pp, "tokenized_ust_config"), k)
}

predicate CustodyLinkOk(ref: J)
{
  match ref
  case JStr(s) => |s| > 0 && s != "none"
  case JArr(xs) => |xs| > 0
  case _ => false
}

function UpperChar(c: char): seq<char>
{
  if 'a' <= c <= 'z' then [(c as int - 32) as char]
  else if c == '\U{DF}' then "SS"
  else if c == '\U{131}' then "I"
  else if c == '\U{17F}' then "S"
  else if c == '\U{FB05}' || c == '\U{FB06}' then "ST"
  else if c == '\U{1E97}' then "T\U{308}"
  else if c == '\U{1E99}' then "Y\U{30A}"
  else [c]
}

function Upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else UpperChar(s[0]) + Upper(s[1..])
}

predicate Subseq(hay: seq<char>, needle: seq<char>)
  decreases |hay|
{
  if |hay| < |needle| then false
  else if hay[0..|needle|] == needle then true
  else if |hay| == 0 then false
  else Subseq(hay[1..], needle)
}

predicate CusipEligible(upper: seq<char>)
{
  Subseq(upper, "US-TREASURY") || Subseq(upper, "UST") ||
  Subseq(upper, "T-BILL") || Subseq(upper, "T-NOTE") || Subseq(upper, "T-BOND")
}

function Text(v: J): seq<char>
{
  if v.JStr? then v.s else ""
}

predicate FedEligibleOk(fed: J, cusipClass: J)
{
  fed == JBool(true) && CusipEligible(Upper(Text(cusipClass)))
}

function NormChar(c: char): char
{
  if c == '-' || c == ' ' then '_' else LowerChar(c)
}

function Norm(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => NormChar(s[i]))
}

function Events(v: J): seq<J>
{
  if v.JArr? then v.items else []
}

predicate ContainsReq(events: seq<J>, req: seq<char>)
{
  exists i :: 0 <= i < |events| && Norm(Text(events[i])) == req
}

function LifecycleGaps(events: seq<J>): seq<seq<char>>
{
  (if ContainsReq(events, "issuance") then [] else ["issuance"]) +
  (if ContainsReq(events, "corporate_actions") then [] else ["corporate_actions"]) +
  (if ContainsReq(events, "redemption") then [] else ["redemption"])
}

predicate DamlTemplateOk(template: J)
{
  var t := Lower(Elem(template));
  |t| >= 10 && t[0..10] == "composerx:"
}

predicate CollateralReuseOk(policy: J)
{
  policy == JStr("allowed") || policy == JStr("conditional")
}

predicate InDomain(pp: J)
{
  (Cfg(pp, "cusip_class").JNull? || Cfg(pp, "cusip_class").JStr?) &&
  !Has(Cfg(pp, "dtc_custody_ref"), "length") &&
  Converts(Cfg(pp, "composerx_daml_template")) &&
  (forall i :: 0 <= i < |Events(Cfg(pp, "lifecycle_events"))| ==> Events(Cfg(pp, "lifecycle_events"))[i].JStr?)
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.custodyLinkOk == CustodyLinkOk(Cfg(pp, "dtc_custody_ref"))
  ensures o.fedEligible == FedEligibleOk(Cfg(pp, "fed_eligible"), Cfg(pp, "cusip_class"))
  ensures o.damlLifecycleGaps == LifecycleGaps(Events(Cfg(pp, "lifecycle_events")))
  ensures o.damlTemplateOk == DamlTemplateOk(Cfg(pp, "composerx_daml_template"))
  ensures o.collateralReuseOk == CollateralReuseOk(Cfg(pp, "collateral_reuse_policy"))
  ensures o.dvpReady == (o.custodyLinkOk && o.fedEligible)
  ensures o.verdict == (if o.custodyLinkOk && o.fedEligible && |o.damlLifecycleGaps| == 0 && o.damlTemplateOk then "ISSUANCE_READY" else "GAPS_FOUND")
{
  var custody := CustodyLinkOk(Cfg(pp, "dtc_custody_ref"));
  var fed := FedEligibleOk(Cfg(pp, "fed_eligible"), Cfg(pp, "cusip_class"));
  var gaps := LifecycleGaps(Events(Cfg(pp, "lifecycle_events")));
  var template := DamlTemplateOk(Cfg(pp, "composerx_daml_template"));
  var dvp := custody && fed;
  var allOk := custody && fed && |gaps| == 0 && template && dvp;
  var verdict := if allOk then "ISSUANCE_READY" else "GAPS_FOUND";
  o := Out(custody, fed, gaps, template, dvp, CollateralReuseOk(Cfg(pp, "collateral_reuse_policy")), verdict);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

lemma GapsBound(events: seq<J>)
  ensures |LifecycleGaps(events)| <= 3
{
}

lemma GapsSubset(events: seq<J>)
  ensures forall g: seq<char> :: g in LifecycleGaps(events) ==> g == "issuance" || g == "corporate_actions" || g == "redemption"
{
}

lemma TemplateLit()
  ensures DamlTemplateOk(JStr("composerx:ust-lifecycle-v1"))
{
}

lemma TemplateUpperLit()
  ensures DamlTemplateOk(JStr("COMPOSERX:UPPER"))
{
}

lemma TemplatePartialLit()
  ensures DamlTemplateOk(JStr("composerx:ust-partial-v1"))
{
}

lemma FedLit()
  ensures FedEligibleOk(JBool(true), JStr("US-TREASURY"))
{
  assert Upper("US-TREASURY") == "US-TREASURY";
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.custodyLinkOk == CustodyLinkOk(Cfg(pp, "dtc_custody_ref"));
  assert o.fedEligible == FedEligibleOk(Cfg(pp, "fed_eligible"), Cfg(pp, "cusip_class"));
  assert o.damlLifecycleGaps == LifecycleGaps(Events(Cfg(pp, "lifecycle_events")));
  assert o.damlTemplateOk == DamlTemplateOk(Cfg(pp, "composerx_daml_template"));
  assert o.collateralReuseOk == CollateralReuseOk(Cfg(pp, "collateral_reuse_policy"));
  assert o.dvpReady == (o.custodyLinkOk && o.fedEligible);
  assert o.verdict == (if o.custodyLinkOk && o.fedEligible && |o.damlLifecycleGaps| == 0 && o.damlTemplateOk then "ISSUANCE_READY" else "GAPS_FOUND");
}
