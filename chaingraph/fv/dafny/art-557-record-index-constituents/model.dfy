// Model of the index constituent record: the declared identifiers, date,
// criteria reference and constituents are echoed, the first missing required
// input is reported, and fixed statements of what is not proven are attached.
//
// The raw parameter object is tagged by value kind. A finite universe size also
// arrives as its exact value. Every input is in the domain.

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

datatype Num = NotFinite | Finite(value: real)

datatype Constituent = Constituent(securityId: J, name: J, sector: J, country: J)

datatype NotProven = NotProven(item: seq<char>, detail: seq<char>)

function CountMissing(sids: seq<J>, i: int): int
  requires 0 <= i <= |sids|
  decreases |sids| - i
{
  if i == |sids| then 0
  else (if !Truthy(sids[i]) then 1 else 0) + CountMissing(sids, i + 1)
}

lemma CountMissingNonneg(sids: seq<J>, i: int)
  requires 0 <= i <= |sids|
  ensures 0 <= CountMissing(sids, i)
  decreases |sids| - i
{
  if i < |sids| {
    CountMissingNonneg(sids, i + 1);
  }
}

lemma CountMissingLeLength(sids: seq<J>, i: int)
  requires 0 <= i <= |sids|
  ensures CountMissing(sids, i) <= |sids| - i
  decreases |sids| - i
{
  if i < |sids| {
    CountMissingLeLength(sids, i + 1);
  }
}

function Raw(pp: J): seq<J>
{
  if Get(pp, "constituents").JArr? then Get(pp, "constituents").items else []
}

function Normalize(c: J): Constituent
{
  Constituent(Get(c, "security_id"), Get(c, "name"), Get(c, "sector"), Get(c, "country"))
}

function Constituents(pp: J): seq<Constituent>
{
  seq(|Raw(pp)|, i requires 0 <= i < |Raw(pp)| => Normalize(Raw(pp)[i]))
}

function Ids(pp: J): seq<J>
{
  seq(|Raw(pp)|, i requires 0 <= i < |Raw(pp)| => Get(Raw(pp)[i], "security_id"))
}

function IndexId(pp: J): J { Get(pp, "index_id") }

function AsOf(pp: J): J { Get(pp, "as_of_date") }

function Criteria(pp: J): J { Get(pp, "eligibility_criteria_ref") }

predicate UniverseGiven(pp: J, size: Num)
{
  Get(pp, "selection_universe_size").JNum? && size.Finite?
}

function NotProvenList(): seq<NotProven>
{
  [NotProven("Eligibility-criteria application", "This kernel attests that a declared constituent set exists exactly as stated, selected under the stated criteria. It does not itself verify the criteria was applied correctly against underlying market data."),
   NotProven("Constituent-data accuracy", "Every security_id, name, sector and country is caller-supplied and asserted. This kernel performs no index-provider or market-data lookups (zero-egress) and does not verify these values against any external source."),
   NotProven("Live index-data feed", "All inputs are point-in-time as supplied by the caller for the stated as_of_date; this kernel makes no claim about a live or real-time index-provider feed and makes none of its own calls."),
   NotProven("Regulatory benchmark-administrator compliance", "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) and SEBI benchmark-administrator framework references, where used downstream, are informative context only; this kernel makes no claim of compliance with either.")]
}

datatype Out = Out(
  indexId: J,
  asOfDate: J,
  eligibilityRef: J,
  structuralError: seq<char>,
  constituentCount: int,
  constituents: seq<Constituent>,
  missingIds: int,
  universeSize: J,
  recorded: bool,
  missingIdFlag: bool,
  universeInconsistent: bool,
  notProven: seq<NotProven>,
  fence: seq<char>,
  framework: seq<char>
)

method TwinCompute(pp: J, size: Num) returns (o: Out)
  ensures o.structuralError == (if !Truthy(IndexId(pp)) then "index_id is required." else if !Truthy(AsOf(pp)) then "as_of_date is required." else if |Raw(pp)| == 0 then "constituents must be a non-empty array." else if !Truthy(Criteria(pp)) then "eligibility_criteria_ref is required." else "")
  ensures o.constituentCount == |Raw(pp)|
  ensures o.constituents == Constituents(pp)
  ensures o.recorded == (|o.structuralError| == 0)
  ensures o.indexId == IndexId(pp) && o.asOfDate == AsOf(pp) && o.eligibilityRef == Criteria(pp)
  ensures o.recorded ==> o.constituentCount > 0
  ensures o.universeSize == (if UniverseGiven(pp, size) then Get(pp, "selection_universe_size") else JNull)
  ensures o.missingIds == CountMissing(Ids(pp), 0)
  ensures o.missingIdFlag == (o.recorded && o.missingIds > 0)
  ensures o.universeInconsistent == (o.recorded && UniverseGiven(pp, size) && size.value < o.constituentCount as real)
  ensures o.missingIds >= 0 && o.missingIds <= o.constituentCount
  ensures o.notProven == NotProvenList()
  ensures o.fence == "The constituent list, eligibility-criteria description, and selection universe size are SUPPLIED, asserted, and digested into this receipt. This kernel attests THAT a declared constituent set exists exactly as stated, selected under the stated criteria -- never a verification of the criteria against market data, never a live index-data feed (zero-egress by contract)."
  ensures o.framework == "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) and SEBI benchmark-administrator framework references are informative context only; this kernel makes no compliance claim under either."
{
  var err: seq<char> := "";
  if !Truthy(IndexId(pp)) {
    err := "index_id is required.";
  } else if !Truthy(AsOf(pp)) {
    err := "as_of_date is required.";
  } else if |Raw(pp)| == 0 {
    err := "constituents must be a non-empty array.";
  } else if !Truthy(Criteria(pp)) {
    err := "eligibility_criteria_ref is required.";
  }
  var cnt: int := |Raw(pp)|;
  var miss: int := CountMissing(Ids(pp), 0);
  CountMissingNonneg(Ids(pp), 0);
  CountMissingLeLength(Ids(pp), 0);
  var rec: bool := |err| == 0;
  var mf: bool := rec && miss > 0;
  var ui: bool := rec && UniverseGiven(pp, size) && size.value < cnt as real;
  var uni: J := if UniverseGiven(pp, size) then Get(pp, "selection_universe_size") else JNull;
  o := Out(IndexId(pp), AsOf(pp), Criteria(pp), err, cnt, Constituents(pp), miss, uni, rec, mf, ui,
           NotProvenList(), "The constituent list, eligibility-criteria description, and selection universe size are SUPPLIED, asserted, and digested into this receipt. This kernel attests THAT a declared constituent set exists exactly as stated, selected under the stated criteria -- never a verification of the criteria against market data, never a live index-data feed (zero-egress by contract).",
           "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) and SEBI benchmark-administrator framework references are informative context only; this kernel makes no compliance claim under either.");
}

method TwinComputeFull(pp: J, size: Num) returns (o: Out)
{
  o := TwinCompute(pp, size);
}

method AssertSpec(pp: J, size: Num)
{
  var o := TwinCompute(pp, size);
  assert o.structuralError == (if !Truthy(IndexId(pp)) then "index_id is required." else if !Truthy(AsOf(pp)) then "as_of_date is required." else if |Raw(pp)| == 0 then "constituents must be a non-empty array." else if !Truthy(Criteria(pp)) then "eligibility_criteria_ref is required." else "");
  assert o.constituentCount == |Raw(pp)|;
  assert o.constituents == Constituents(pp);
  assert o.recorded == (|o.structuralError| == 0);
  assert o.indexId == IndexId(pp) && o.asOfDate == AsOf(pp) && o.eligibilityRef == Criteria(pp);
  assert o.recorded ==> o.constituentCount > 0;
  assert o.universeSize == (if UniverseGiven(pp, size) then Get(pp, "selection_universe_size") else JNull);
  assert o.missingIds == CountMissing(Ids(pp), 0);
  assert o.missingIdFlag == (o.recorded && o.missingIds > 0);
  assert o.universeInconsistent == (o.recorded && UniverseGiven(pp, size) && size.value < o.constituentCount as real);
  assert o.missingIds >= 0 && o.missingIds <= o.constituentCount;
  assert o.notProven == NotProvenList();
  assert o.fence == "The constituent list, eligibility-criteria description, and selection universe size are SUPPLIED, asserted, and digested into this receipt. This kernel attests THAT a declared constituent set exists exactly as stated, selected under the stated criteria -- never a verification of the criteria against market data, never a live index-data feed (zero-egress by contract).";
  assert o.framework == "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) and SEBI benchmark-administrator framework references are informative context only; this kernel makes no compliance claim under either.";
}
