// Model of the CFPB Section 1071 coverage check: two yearly origination counts are
// truncated and clamped at zero and compared with the 1,000 threshold, and each
// record is checked for presence of every field in the caller's required list.
//
// Counts arrive as the numeric conversion of the raw value, tagged finite or not.
// Required names that are inherited members of a plain record, field records that
// are lists while names are required, and objects with their own conversion
// members are outside the modelled domain.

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

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => if 'A' <= s[i] <= 'Z' then (s[i] as int + 32) as char else s[i])
}

predicate Ascii(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> s[i] < '\U{80}'
}

datatype Count = NotFinite | Finite(value: real)

datatype FV = FNull | FStr(s: seq<char>) | FOther

datatype Field = Field(key: seq<char>, value: FV)

datatype Fields = Plain(entries: seq<Field>) | ListRecord

datatype RawRec = RawRec(record_id: FV, fields: Fields)

datatype Names = NotList | ListOf(items: seq<FV>)

datatype Recs = NoRecs | RecList(recs: seq<RawRec>)

function CountValue(c: Count): real
{
  match c
  case NotFinite => 0.0
  case Finite(v) => v
}

function Str(v: FV): seq<char>
{
  match v
  case FStr(s) => s
  case _ => ""
}

predicate Present(v: FV)
{
  !v.FNull? && !(v.FStr? && Trim(v.s) == "")
}

function PresentNames(es: seq<Field>): seq<seq<char>>
  decreases |es|
{
  if |es| == 0 then []
  else (if Present(es[0].value) then [es[0].key] else []) + PresentNames(es[1..])
}

function RequiredRaw(n: Names): seq<seq<char>>
{
  match n
  case NotList => []
  case ListOf(xs) => seq(|xs|, i requires 0 <= i < |xs| => Str(xs[i]))
}

function RecsOf(r: Recs): seq<RawRec>
{
  match r
  case NoRecs => []
  case RecList(x) => x
}

predicate Inherited(k: seq<char>)
{
  k in ["constructor", "toString", "toLocaleString", "valueOf", "hasOwnProperty", "isPrototypeOf",
        "propertyIsEnumerable", "__proto__", "__defineGetter__", "__defineSetter__",
        "__lookupGetter__", "__lookupSetter__"]
}

predicate InDomain(required: Names, records: Recs)
{
  (forall n :: n in RequiredRaw(required) ==> !Inherited(n)) &&
  ((forall n :: n in RequiredRaw(required) ==> n == "") || (forall r :: r in RecsOf(records) ==> r.fields.Plain?))
}

function ToRec(r: RawRec): Rec
{
  Rec(Str(r.record_id), PresentNames(if r.fields.Plain? then r.fields.entries else []))
}

function ToRecs(rs: seq<RawRec>): seq<Rec>
{
  seq(|rs|, i requires 0 <= i < |rs| => ToRec(rs[i]))
}

datatype Rec = Rec(record_id: seq<char>, present_names: seq<seq<char>>)
datatype RecOut = RecOut(
  record_id: seq<char>,
  required_fields_count: int,
  present_fields_count: int,
  missing_fields: seq<seq<char>>,
  valid: bool
)
datatype Dates = Dates(data_collection_start: seq<char>, first_sblar_due: seq<char>)
datatype Summary = Summary(total_records: int, valid_records: int, invalid_records: int)
datatype Out = Out(
  threshold: int,
  originations_year1_count: int,
  originations_year2_count: int,
  covered: bool,
  compliance_dates: Dates,
  required_sblar_fields: seq<seq<char>>,
  sblar_records: seq<RecOut>,
  sblar_summary: Summary,
  regulatory_basis: seq<char>,
  note: seq<char>
)

function clampCount(v: real): int
{
  if v.Floor > 0 then v.Floor else 0
}

function filterNonEmpty(req: seq<seq<char>>): seq<seq<char>>
  decreases |req|
{
  if |req| == 0 then [] else
    if |req[0]| > 0 then [req[0]] + filterNonEmpty(req[1..])
    else filterNonEmpty(req[1..])
}

function missingFields(req: seq<seq<char>>, pn: seq<seq<char>>): seq<seq<char>>
  decreases |req|
{
  if |req| == 0 then [] else
    if req[0] in pn then missingFields(req[1..], pn)
    else [req[0]] + missingFields(req[1..], pn)
}

function countValid(rs: seq<RecOut>, i: int): int
  decreases |rs| - i
{
  if i < 0 || i >= |rs| then 0
  else (if rs[i].valid then 1 else 0) + countValid(rs, i + 1)
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma ClampCountMono(a: real, b: real)
  requires a <= b
  ensures clampCount(a) <= clampCount(b)
{
  FloorMono(a, b);
  if b.Floor > 0 {
    assert clampCount(b) == b.Floor;
  } else {
    assert clampCount(b) == 0;
  }
  if a.Floor > 0 {
    assert clampCount(a) == a.Floor;
  } else {
    assert clampCount(a) == 0;
  }
}

lemma ClampCountOfInt(n: int)
  requires n >= 0
  ensures clampCount(n as real) == n
{
  assert (n as real).Floor == n;
}

lemma CoveredMonoYear1(y1a: int, y1b: int, y2: int)
  requires y1a <= y1b
  requires y1a >= 1000
  ensures y1b >= 1000
{
}

lemma CountValidBounds(rs: seq<RecOut>, i: int)
  requires 0 <= i <= |rs|
  ensures 0 <= countValid(rs, i) <= |rs| - i
  decreases |rs| - i
{
  if i < |rs| {
    CountValidBounds(rs, i + 1);
    if rs[i].valid {
      assert countValid(rs, i) == 1 + countValid(rs, i + 1);
    } else {
      assert countValid(rs, i) == countValid(rs, i + 1);
    }
  }
}

lemma SummaryBounds(rs: seq<RecOut>)
  ensures 0 <= countValid(rs, 0) <= |rs|
{
  CountValidBounds(rs, 0);
}

lemma FilterNonEmptyLen(req: seq<seq<char>>)
  ensures |filterNonEmpty(req)| <= |req|
  decreases |req|
{
  if |req| > 0 {
    FilterNonEmptyLen(req[1..]);
    if |req[0]| > 0 {
      assert filterNonEmpty(req) == [req[0]] + filterNonEmpty(req[1..]);
      assert |filterNonEmpty(req)| == 1 + |filterNonEmpty(req[1..])|;
    } else {
      assert filterNonEmpty(req) == filterNonEmpty(req[1..]);
    }
  }
}

lemma MissingFieldsAll(req: seq<seq<char>>, pn: seq<seq<char>>)
  ensures (|missingFields(req, pn)| == 0) <==> (forall j :: 0 <= j < |req| ==> req[j] in pn)
  decreases |req|
{
  if |req| > 0 {
    MissingFieldsAll(req[1..], pn);
    if req[0] in pn {
      assert missingFields(req, pn) == missingFields(req[1..], pn);
    } else {
      assert missingFields(req, pn) == [req[0]] + missingFields(req[1..], pn);
      assert |missingFields(req, pn)| > 0;
      assert !(forall j :: 0 <= j < |req| ==> req[j] in pn);
    }
  }
}

lemma MissingFieldsLen(req: seq<seq<char>>, pn: seq<seq<char>>)
  ensures |missingFields(req, pn)| <= |req|
  decreases |req|
{
  if |req| > 0 {
    MissingFieldsLen(req[1..], pn);
    if req[0] in pn {
      assert missingFields(req, pn) == missingFields(req[1..], pn);
    } else {
      assert missingFields(req, pn) == [req[0]] + missingFields(req[1..], pn);
      assert |missingFields(req, pn)| == 1 + |missingFields(req[1..], pn)|;
    }
  }
}

method TwinCompute(y1: real, y2: real, reqIn: seq<seq<char>>, recs: seq<Rec>) returns (o: Out)
  ensures o.originations_year1_count == clampCount(y1)
  ensures o.originations_year2_count == clampCount(y2)
  ensures o.covered == (o.originations_year1_count >= 1000 && o.originations_year2_count >= 1000)
  ensures o.threshold == 1000
  ensures o.required_sblar_fields == filterNonEmpty(reqIn)
  ensures forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].record_id == recs[i].record_id
  ensures forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].required_fields_count == |filterNonEmpty(reqIn)|
  ensures forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].missing_fields == missingFields(filterNonEmpty(reqIn), recs[i].present_names)
  ensures forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].present_fields_count == |filterNonEmpty(reqIn)| - |o.sblar_records[i].missing_fields|
  ensures forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].valid == (|o.sblar_records[i].missing_fields| == 0)
  ensures o.sblar_summary.total_records == |recs|
  ensures |o.sblar_records| == |recs|
  ensures o.sblar_summary.valid_records == countValid(o.sblar_records, 0)
  ensures o.sblar_summary.invalid_records == o.sblar_summary.total_records - o.sblar_summary.valid_records
  ensures o.compliance_dates.data_collection_start == "2028-01-01"
  ensures o.compliance_dates.first_sblar_due == "2029-06-01"
  ensures o.regulatory_basis == "CFPB Section 1071 small business lending rule, Regulation B subpart B, revised final rule published 2026-05-01: covered-institution threshold of 1,000 small-business-lending originations in each of the two preceding calendar years."
  ensures o.note == "Coverage determination compares caller-supplied origination counts to the fixed 1,000-per-year threshold. SBLAR field validation checks presence only, against a caller-supplied required-field schema -- this kernel makes no claim about which fields the current rule requires. Not a filing or submission."
{
  var req := filterNonEmpty(reqIn);
  var recOuts: seq<RecOut> := [];
  var i := 0;
  while i < |recs|
    invariant 0 <= i <= |recs|
    invariant |recOuts| == i
    invariant forall k :: 0 <= k < i ==> recOuts[k].record_id == recs[k].record_id
    invariant forall k :: 0 <= k < i ==> recOuts[k].required_fields_count == |req|
    invariant forall k :: 0 <= k < i ==> recOuts[k].missing_fields == missingFields(req, recs[k].present_names)
    invariant forall k :: 0 <= k < i ==> recOuts[k].present_fields_count == |req| - |recOuts[k].missing_fields|
    invariant forall k :: 0 <= k < i ==> recOuts[k].valid == (|recOuts[k].missing_fields| == 0)
  {
    var mf := missingFields(req, recs[i].present_names);
    var ro := RecOut(recs[i].record_id, |req|, |req| - |mf|, mf, |mf| == 0);
    recOuts := recOuts + [ro];
    i := i + 1;
  }
  var vc := countValid(recOuts, 0);
  o := Out(
    1000,
    clampCount(y1),
    clampCount(y2),
    (clampCount(y1) >= 1000 && clampCount(y2) >= 1000),
    Dates("2028-01-01", "2029-06-01"),
    req,
    recOuts,
    Summary(|recs|, vc, |recs| - vc),
    "CFPB Section 1071 small business lending rule, Regulation B subpart B, revised final rule published 2026-05-01: covered-institution threshold of 1,000 small-business-lending originations in each of the two preceding calendar years.",
    "Coverage determination compares caller-supplied origination counts to the fixed 1,000-per-year threshold. SBLAR field validation checks presence only, against a caller-supplied required-field schema -- this kernel makes no claim about which fields the current rule requires. Not a filing or submission."
  );
}

method TwinComputeFull(y1: Count, y2: Count, required: Names, records: Recs) returns (o: Out)
{
  o := TwinCompute(CountValue(y1), CountValue(y2), RequiredRaw(required), ToRecs(RecsOf(records)));
}

method AssertSpec(y1: real, y2: real, reqIn: seq<seq<char>>, recs: seq<Rec>)
{
  var o := TwinCompute(y1, y2, reqIn, recs);
  assert o.originations_year1_count == clampCount(y1);
  assert o.originations_year2_count == clampCount(y2);
  assert o.covered == (o.originations_year1_count >= 1000 && o.originations_year2_count >= 1000);
  assert o.threshold == 1000;
  assert o.required_sblar_fields == filterNonEmpty(reqIn);
  assert forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].record_id == recs[i].record_id;
  assert forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].required_fields_count == |filterNonEmpty(reqIn)|;
  assert forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].missing_fields == missingFields(filterNonEmpty(reqIn), recs[i].present_names);
  assert forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].present_fields_count == |filterNonEmpty(reqIn)| - |o.sblar_records[i].missing_fields|;
  assert forall i :: 0 <= i < |recs| && i < |o.sblar_records| ==> o.sblar_records[i].valid == (|o.sblar_records[i].missing_fields| == 0);
  assert o.sblar_summary.total_records == |recs|;
  assert |o.sblar_records| == |recs|;
  assert o.sblar_summary.valid_records == countValid(o.sblar_records, 0);
  assert o.sblar_summary.invalid_records == o.sblar_summary.total_records - o.sblar_summary.valid_records;
  assert o.compliance_dates.data_collection_start == "2028-01-01";
  assert o.compliance_dates.first_sblar_due == "2029-06-01";
  assert o.regulatory_basis == "CFPB Section 1071 small business lending rule, Regulation B subpart B, revised final rule published 2026-05-01: covered-institution threshold of 1,000 small-business-lending originations in each of the two preceding calendar years.";
  assert o.note == "Coverage determination compares caller-supplied origination counts to the fixed 1,000-per-year threshold. SBLAR field validation checks presence only, against a caller-supplied required-field schema -- this kernel makes no claim about which fields the current rule requires. Not a filing or submission.";
}
