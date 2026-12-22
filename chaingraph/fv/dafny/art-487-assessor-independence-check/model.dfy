// Target: art-487-assessor-independence-check. Model of compute(pp).output_payload.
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

function Push<T>(a: seq<T>, x: T): seq<T> { a + [x] }
predicate InRange(i: int, n: int) { 0 <= i <= n }

function U16(s: string): seq<int>
  decreases |s|
{
  if |s| == 0 then [] else
  var c := s[0] as int;
  (if c < 65536 then [c] else [55296 + (c - 65536) / 1024, 56320 + (c - 65536) % 1024]) + U16(s[1..])
}
predicate LeqInts(a: seq<int>, b: seq<int>)
  decreases |a|
{
  |a| == 0 || (|b| > 0 && (a[0] < b[0] || (a[0] == b[0] && LeqInts(a[1..], b[1..]))))
}
predicate Leq(a: string, b: string) { LeqInts(U16(a), U16(b)) }
function Insert(x: string, s: seq<string>): seq<string>
  decreases |s|
{
  if |s| == 0 then [x] else if Leq(x, s[0]) then [x] + s else [s[0]] + Insert(x, s[1..])
}
function Sort(s: seq<string>): seq<string>
  decreases |s|
{
  if |s| == 0 then [] else Insert(s[0], Sort(s[1..]))
}
lemma InsertContents(x: string, s: seq<string>)
  ensures multiset(Insert(x, s)) == multiset(s) + multiset{x}
  decreases |s|
{
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    if !Leq(x, s[0]) { InsertContents(x, s[1..]); }
  }
}
lemma SortContents(s: seq<string>)
  ensures multiset(Sort(s)) == multiset(s)
  decreases |s|
{
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    SortContents(s[1..]);
    InsertContents(s[0], Sort(s[1..]));
  }
}

datatype Out = Out(refused: bool, architecture_type: J, assessment_route: J, route_eligible: bool, cert_eligible: bool, independence_eligible: bool, date_eligible: bool, overlapping_identities: seq<string>, assessment_date: J, attestation_deadline: J, eligible: bool, failing_predicate: J)
const Routes: seq<string> := ["internal_2nd_line", "internal_3rd_line", "external"]
predicate NonEmptyStr(v: J) { v.JS? && |v.s| > 0 }
function Arr(v: J): seq<J> { if v.JA? then v.xs else [] }
function Strings(xs: seq<J>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else (if xs[0].JS? then [xs[0].s] else []) + Strings(xs[1..])
}
function Ids(xs: seq<J>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else (var p := Get(xs[0], "person_id"); if Truthy(xs[0]) && NonEmptyStr(p) then [p.s] else []) + Ids(xs[1..])
}
function Arch(pp: J): J { Get(pp, "architecture_type") }
function Route(pp: J): J { Get(pp, "assessment_route") }
function Permitted(pp: J): J { Get(pp, "permitted_routes") }
function Date(pp: J): J { Get(pp, "assessment_date") }
function Deadline(pp: J): J { Get(pp, "attestation_deadline") }
function Identity(pp: J): J { Get(pp, "identity_set") }
function Impl(pp: J): seq<string> { Strings(Arr(Get(pp, "implementer_person_ids"))) }
function Assessors(pp: J): seq<string> { Strings(Arr(Get(pp, "assessor_person_ids"))) }
function Required(pp: J): seq<string> { Strings(Arr(Get(pp, "required_certifications"))) }
function Claimed(pp: J): seq<string> { Strings(Arr(Get(pp, "claimed_assessor_certifications"))) }
predicate Unknown(pp: J) { exists i :: 0 <= i < |Impl(pp) + Assessors(pp)| && (Impl(pp) + Assessors(pp))[i] !in Ids(Arr(Identity(pp))) }
predicate Throws(pp: J)
{
  !NonEmptyStr(Arch(pp)) || !NonEmptyStr(Route(pp)) || Route(pp).s !in Routes || !Permitted(pp).JA? || |Permitted(pp).xs| == 0 || !NonEmptyStr(Date(pp)) || !NonEmptyStr(Deadline(pp)) || !Identity(pp).JA? || |Identity(pp).xs| == 0 || Unknown(pp)
}
predicate RouteOk(pp: J) { Route(pp) in Arr(Permitted(pp)) }
predicate CertOk(pp: J) { |Required(pp)| == 0 || exists i :: 0 <= i < |Required(pp)| && Required(pp)[i] in Claimed(pp) }
function Filter(xs: seq<string>, keep: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else (if xs[0] in keep then [xs[0]] else []) + Filter(xs[1..], keep)
}
function Overlap(pp: J): seq<string> { Sort(Filter(Assessors(pp), Impl(pp))) }
predicate IndepOk(pp: J) { |Overlap(pp)| == 0 }
predicate D(c: char) { '0' <= c <= '9' }
predicate IsoDate(s: string) { |s| == 10 && D(s[0]) && D(s[1]) && D(s[2]) && D(s[3]) && s[4] == '-' && D(s[5]) && D(s[6]) && s[7] == '-' && D(s[8]) && D(s[9]) }
// both strings are pure ASCII once IsoDate holds, so code point order is the JavaScript order
predicate DateOk(pp: J) { Date(pp).JS? && Deadline(pp).JS? && IsoDate(Date(pp).s) && IsoDate(Deadline(pp).s) && Leq(Date(pp).s, Deadline(pp).s) }
function Commas(xs: seq<string>): string
  decreases |xs|
{
  if |xs| == 0 then "" else if |xs| == 1 then xs[0] else xs[0] + "," + Commas(xs[1..])
}
function Failing(pp: J): J
{
  if !RouteOk(pp) then JS("assessment_route_not_permitted_for_architecture_type")
  else if !CertOk(pp) then JS("assessor_certification_requirement_not_met")
  else if !IndepOk(pp) then JS("identity_overlap:" + Commas(Overlap(pp)))
  else if !DateOk(pp) then JS("assessment_date_after_deadline_or_invalid_format")
  else JN
}
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate RouteRule(pp: J, o: Out) { o.route_eligible <==> RouteOk(pp) }
predicate CertRule(pp: J, o: Out) { o.cert_eligible <==> CertOk(pp) }
predicate IndepRule(pp: J, o: Out) { o.independence_eligible <==> IndepOk(pp) }
predicate DateRule(pp: J, o: Out) { o.date_eligible <==> DateOk(pp) }
predicate EligibleRule(pp: J, o: Out) { o.eligible <==> (RouteOk(pp) && CertOk(pp) && IndepOk(pp) && DateOk(pp)) }
predicate Echo(pp: J, o: Out) { o.architecture_type == Arch(pp) && o.assessment_route == Route(pp) && o.assessment_date == Date(pp) && o.attestation_deadline == Deadline(pp) }
predicate FailingRule(pp: J, o: Out) { o.failing_predicate == Failing(pp) }
predicate SameIds(pp: J, o: Out) { multiset(o.overlapping_identities) == multiset(Filter(Assessors(pp), Impl(pp))) }
predicate NoContradiction(o: Out) { o.eligible <==> o.failing_predicate == JN }

lemma WitnessOrder()
  ensures Leq("a", "b") && !Leq("b", "a")
{ }
lemma WitnessEmpty()
  ensures Sort([]) == [] && Commas([]) == ""
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.architecture_type == Arch(pp) && o.assessment_route == Route(pp) && o.assessment_date == Date(pp) && o.attestation_deadline == Deadline(pp)
  ensures o.route_eligible <==> RouteOk(pp)
  ensures o.cert_eligible <==> CertOk(pp)
  ensures o.independence_eligible <==> IndepOk(pp)
  ensures o.date_eligible <==> DateOk(pp)
  ensures o.eligible <==> (RouteOk(pp) && CertOk(pp) && IndepOk(pp) && DateOk(pp))
  ensures o.overlapping_identities == Overlap(pp)
  ensures multiset(o.overlapping_identities) == multiset(Filter(Assessors(pp), Impl(pp)))
  ensures o.failing_predicate == Failing(pp)
  ensures o.eligible <==> o.failing_predicate == JN
{
  var t := Throws(pp);
  var route := RouteOk(pp);
  var cert := CertOk(pp);
  var overlap := Overlap(pp);
  var indep := |overlap| == 0;
  var date := DateOk(pp);
  var eligible := ((route && cert) && indep) && date;
  SortContents(Filter(Assessors(pp), Impl(pp)));
  o := Out(t, Arch(pp), Route(pp), route, cert, indep, date, overlap, Date(pp), Deadline(pp), eligible, Failing(pp));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert Echo(pp, o);
  assert RouteRule(pp, o);
  assert CertRule(pp, o);
  assert IndepRule(pp, o);
  assert DateRule(pp, o);
  assert EligibleRule(pp, o);
  assert o.overlapping_identities == Overlap(pp);
  assert SameIds(pp, o);
  assert FailingRule(pp, o);
  assert NoContradiction(o);
}
