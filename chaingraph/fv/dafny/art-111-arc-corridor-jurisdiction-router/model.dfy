// Model of the corridor jurisdiction router: each leg is mapped to the home
// regime of its partner stablecoin, mapped legs are checked for the two required
// disclosures, and the two hand-off records and the routing verdict are built.
//
// The raw parameter object is tagged by value kind. Notional values arrive as
// the text of their numeric conversion. A pair label supplied by the caller is
// echoed as given. Legs that make the tool throw (no object, a currency that is
// not a string, a disclosure that is not a string and is reached), non-ASCII
// currency codes and notional objects with their own conversion members are
// outside the modelled domain.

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

datatype Regime = Regime(name: seq<char>, regulator: seq<char>, disclosures: seq<seq<char>>)

function RegimeOf(ccy: seq<char>): Regime
{
  if ccy == "EURC" then Regime("MiCA-EMT", "EBA/NCAs", ["EMT_whitepaper", "reserve_attestation_monthly", "MiCA_Art21"]) else
  if ccy == "JPYC" then Regime("JP-PSA-FSA", "Japan FSA", ["PSA_registration", "fund_segregation", "JP_crypto_reporting"]) else
  if ccy == "BRLA" then Regime("BR-CMN-BCB", "Banco Central BR", ["BCB_registration", "reserve_report_monthly", "AML_COAF"]) else
  if ccy == "MXNB" then Regime("MX-CNBV-FINTEC", "CNBV", ["Fintech_Law_ITF", "CNBV_registration", "SAT_reporting"]) else
  if ccy == "AUDF" then Regime("AU-ASIC", "ASIC", ["ASIC_digital_asset", "ePayments_Code"]) else
  if ccy == "PHPC" then Regime("PH-BSP", "Bangko Sentral ng Pilipinas", ["BSP_VirtualAsset", "AMLC_registration"]) else
  if ccy == "QCAD" then Regime("CA-FINTRAC", "FINTRAC", ["MSB_registration", "PCMLTFA_compliance"]) else
  if ccy == "ZARU" then Regime("ZA-SARB-FSCA", "SARB/FSCA", ["SARB_registration", "FSCA_CASP", "FICA_AML"]) else
  if ccy == "USDC" then Regime("US-NY-DFS", "NY DFS / OCC", ["GENIUS_Act", "monthly_attestation", "FedWire_eligibility"]) else
  if ccy == "USDT" then Regime("US-USVI-registered", "USVI", ["monthly_attestation"]) else
  Regime("UNKNOWN", "unknown", [])
}

function UpperChar(c: char): char
{
  if 'a' <= c <= 'z' then (c as int - 32) as char else c
}

function Upper(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => UpperChar(s[i]))
}

function LegsOf(pp: J): seq<J>
{
  if Get(pp, "corridor_legs").JArr? then Get(pp, "corridor_legs").items else []
}

function CcyRaw(leg: J): J
{
  if !Get(leg, "partner_stablecoin").JNull? then Get(leg, "partner_stablecoin") else Get(leg, "ccy")
}

function CcyOf(leg: J): seq<char>
{
  if CcyRaw(leg).JStr? then Upper(CcyRaw(leg).s) else ""
}

predicate Mapped(leg: J)
{
  RegimeOf(CcyOf(leg)).name != "UNKNOWN"
}

function Provided(leg: J): seq<J>
{
  if Get(leg, "disclosures_provided").JArr? then Get(leg, "disclosures_provided").items else []
}

predicate At(hay: seq<char>, needle: seq<char>, i: int)
{
  0 <= i <= |hay| - |needle| && hay[i..i + |needle|] == needle
}

predicate Contains(hay: seq<char>, needle: seq<char>)
{
  exists i | 0 <= i <= |hay| - |needle| :: At(hay, needle, i)
}

predicate Matches(d: J, req: seq<char>)
{
  d.JStr? && Contains(Lower(d.s), req)
}

predicate HasReq(ds: seq<J>, req: seq<char>)
{
  exists i | 0 <= i < |ds| :: Matches(ds[i], req)
}

predicate ScanThrows(ds: seq<J>, req: seq<char>)
{
  exists i | 0 <= i < |ds| :: !ds[i].JStr? && forall k | 0 <= k < i :: !Matches(ds[k], req)
}

datatype Pair = PairRaw | PairText(text: seq<char>)

function PairOf(leg: J): Pair
{
  if Get(leg, "ccy_pair").JNull? then PairText(CcyOf(leg)) else PairRaw
}

function NotionalOf(converted: seq<char>): seq<char>
{
  if converted == "NaN" || converted == "0" then "0" else converted
}

datatype LegRec =
  | UnknownLeg(pair: Pair, ccy: seq<char>, regime: seq<char>, regulator: seq<char>, required: seq<seq<char>>, note: seq<char>)
  | KnownLeg(pair: Pair, ccy: seq<char>, regime: seq<char>, regulator: seq<char>, required: seq<seq<char>>, notional: seq<char>)

function RecOf(leg: J, converted: seq<char>): LegRec
{
  var ccy := CcyOf(leg);
  var e := RegimeOf(ccy);
  if !Mapped(leg) then UnknownLeg(PairOf(leg), ccy, "UNKNOWN", "unknown", [], "No home regime registered for " + ccy)
  else KnownLeg(PairOf(leg), ccy, e.name, e.regulator, e.disclosures, NotionalOf(converted))
}

datatype Gap = Gap(ccy: seq<char>, gap: seq<char>, severity: seq<char>)

function GapsOfLeg(leg: J): seq<Gap>
{
  var ccy := CcyOf(leg);
  if !Mapped(leg) then [Gap(ccy, "NO_REGIME_MAPPED", "HIGH")]
  else (if HasReq(Provided(leg), "reserve_attestation") then [] else [Gap(ccy, "MISSING_RESERVE_ATTESTATION", "MEDIUM")]) +
       (if HasReq(Provided(leg), "aml_program") then [] else [Gap(ccy, "MISSING_AML_PROGRAM", "MEDIUM")])
}

function AllGaps(legs: seq<J>): seq<Gap>
  decreases |legs|
{
  if |legs| == 0 then [] else GapsOfLeg(legs[0]) + AllGaps(legs[1..])
}

function Recs(legs: seq<J>, converted: seq<seq<char>>): seq<LegRec>
  requires |converted| == |legs|
{
  seq(|legs|, i requires 0 <= i < |legs| => RecOf(legs[i], converted[i]))
}

function Regimes(legs: seq<J>): seq<seq<char>>
{
  seq(|legs|, i requires 0 <= i < |legs| => RegimeOf(CcyOf(legs[i])).name)
}

function Currencies(legs: seq<J>): seq<seq<char>>
{
  seq(|legs|, i requires 0 <= i < |legs| => CcyOf(legs[i]))
}

predicate AllMapped(legs: seq<J>)
{
  forall i :: 0 <= i < |legs| ==> Mapped(legs[i])
}

predicate LegInDomain(leg: J)
{
  !leg.JNull? &&
  (CcyRaw(leg).JNull? || (CcyRaw(leg).JStr? && forall i :: 0 <= i < |CcyRaw(leg).s| ==> CcyRaw(leg).s[i] < '\U{80}')) &&
  Converts(Get(leg, "notional")) &&
  (Mapped(leg) ==> !ScanThrows(Provided(leg), "reserve_attestation") && !ScanThrows(Provided(leg), "aml_program"))
}

predicate InDomain(pp: J)
{
  !pp.JNull? && forall i :: 0 <= i < |LegsOf(pp)| ==> LegInDomain(LegsOf(pp)[i])
}

datatype Handoff = Handoff(tool: seq<char>, legCount: int, values: seq<seq<char>>)

datatype Out = Out(legRegimes: seq<LegRec>, disclosureGaps: seq<Gap>, pvp: Handoff, travel: Handoff, verdict: seq<char>)

method TwinCompute(pp: J, converted: seq<seq<char>>) returns (o: Out)
  requires |converted| == |LegsOf(pp)|
  ensures o.legRegimes == Recs(LegsOf(pp), converted)
  ensures o.disclosureGaps == AllGaps(LegsOf(pp))
  ensures o.pvp.tool == "511-multi-currency-pvp-validator"
  ensures o.pvp.legCount == |LegsOf(pp)|
  ensures o.pvp.values == Regimes(LegsOf(pp))
  ensures o.travel.tool == "art-104-tfr-travel-rule-batch-validator"
  ensures o.travel.legCount == |LegsOf(pp)|
  ensures o.travel.values == Currencies(LegsOf(pp))
  ensures o.verdict == (if AllMapped(LegsOf(pp)) then "ROUTING_COMPLETE" else "ROUTING_GAPS")
{
  var legs := LegsOf(pp);
  var recs := Recs(legs, converted);
  var verdict := if AllMapped(legs) then "ROUTING_COMPLETE" else "ROUTING_GAPS";
  o := Out(recs, AllGaps(legs),
           Handoff("511-multi-currency-pvp-validator", |legs|, Regimes(legs)),
           Handoff("art-104-tfr-travel-rule-batch-validator", |legs|, Currencies(legs)),
           verdict);
}

method TwinComputeFull(pp: J, converted: seq<seq<char>>) returns (o: Out)
  requires |converted| == |LegsOf(pp)|
{
  o := TwinCompute(pp, converted);
}

lemma ContainsSelf(s: seq<char>)
  ensures Contains(s, s)
{
  assert s[0..|s|] == s;
  assert At(s, s, 0);
}

lemma WitnessUnknownLegHighGap()
  ensures AllGaps([JObj([Entry("ccy", JStr("XXX"))])]) == [Gap("XXX", "NO_REGIME_MAPPED", "HIGH")]
  ensures !AllMapped([JObj([Entry("ccy", JStr("XXX"))])])
{
  var leg := JObj([Entry("ccy", JStr("XXX"))]);
  assert Get(leg, "partner_stablecoin") == JNull;
  assert Get(leg, "ccy") == JStr("XXX");
  assert CcyOf(leg) == "XXX";
  assert [leg][1..] == [];
}

lemma WitnessKnownLegMediumOnly()
  ensures AllGaps([JObj([Entry("ccy", JStr("EURC"))])]) == [Gap("EURC", "MISSING_RESERVE_ATTESTATION", "MEDIUM"), Gap("EURC", "MISSING_AML_PROGRAM", "MEDIUM")]
  ensures AllMapped([JObj([Entry("ccy", JStr("EURC"))])])
{
  var leg := JObj([Entry("ccy", JStr("EURC"))]);
  assert Get(leg, "partner_stablecoin") == JNull;
  assert Get(leg, "ccy") == JStr("EURC");
  assert CcyOf(leg) == "EURC";
  assert Get(leg, "disclosures_provided") == JNull;
  assert [leg][1..] == [];
}

lemma WitnessKnownLegComplete()
  ensures HasReq([JStr("reserve_attestation"), JStr("aml_program")], "reserve_attestation")
  ensures HasReq([JStr("reserve_attestation"), JStr("aml_program")], "aml_program")
{
  var ds := [JStr("reserve_attestation"), JStr("aml_program")];
  ContainsSelf("reserve_attestation");
  ContainsSelf("aml_program");
  assert Lower("reserve_attestation") == "reserve_attestation";
  assert Lower("aml_program") == "aml_program";
  assert Matches(ds[0], "reserve_attestation");
  assert Matches(ds[1], "aml_program");
}

method AssertSpec(pp: J, converted: seq<seq<char>>)
  requires |converted| == |LegsOf(pp)|
{
  var o := TwinCompute(pp, converted);
  assert o.legRegimes == Recs(LegsOf(pp), converted);
  assert o.disclosureGaps == AllGaps(LegsOf(pp));
  assert o.pvp.tool == "511-multi-currency-pvp-validator";
  assert o.pvp.legCount == |LegsOf(pp)|;
  assert o.pvp.values == Regimes(LegsOf(pp));
  assert o.travel.tool == "art-104-tfr-travel-rule-batch-validator";
  assert o.travel.legCount == |LegsOf(pp)|;
  assert o.travel.values == Currencies(LegsOf(pp));
  assert o.verdict == (if AllMapped(LegsOf(pp)) then "ROUTING_COMPLETE" else "ROUTING_GAPS");
}
