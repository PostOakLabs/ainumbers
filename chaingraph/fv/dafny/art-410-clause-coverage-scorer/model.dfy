// Model of the clause coverage scorer: clause records are filtered to those with a
// non-empty string id, each status is mapped to present, modified, extra or missing,
// and coverage and modification percentages and a maturity tier are computed over
// the declared (non-extra) clauses.
//
// A taxonomy name that is an inherited member of the label table is outside the
// modelled domain.

datatype J = JStr(s: seq<char>) | JNotString

datatype RawClause = Record(id: J, status: J) | NotRecord

datatype RawList = ListOf(items: seq<RawClause>) | NotList

predicate Kept(c: RawClause)
{
  c.Record? && c.id.JStr? && |c.id.s| > 0
}

function StatusCode(v: J): int
{
  if v == J.JStr("present") then 1
  else if v == J.JStr("modified") then 2
  else if v == J.JStr("extra") then 3
  else 0
}

function Keep(cs: seq<RawClause>): seq<Clause>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if Kept(cs[0]) then [Clause(cs[0].id.s, StatusCode(cs[0].status))] else []) + Keep(cs[1..])
}

function Clauses(l: RawList): seq<Clause>
{
  match l
  case ListOf(xs) => Keep(xs)
  case NotList => []
}

function TaxonomyOf(v: J): seq<char>
{
  if v.JStr? && |v.s| > 0 then v.s else "custom"
}

predicate InDomain(t: J)
{
  TaxonomyOf(t) !in ["constructor", "toString", "toLocaleString", "valueOf", "hasOwnProperty", "isPrototypeOf",
                     "propertyIsEnumerable", "__proto__", "__defineGetter__", "__defineSetter__",
                     "__lookupGetter__", "__lookupSetter__"]
}

function TierName(code: int): seq<char>
{
  if code == 0 then "unrated"
  else if code == 1 then "minimal"
  else if code == 2 then "partial"
  else if code == 3 then "substantial"
  else "full"
}

function norm(s: int): int
{
  if s == 1 then 1 else if s == 2 then 2 else if s == 3 then 3 else 0
}

function round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function pctOf(p: int, d: int): real
{
  if d > 0 then round2((p as real) * 100.0 / (d as real)) else 0.0
}

function tierCodeOf(d: int, cov: real): int
{
  if d == 0 then 0
  else if cov == 100.0 then 4
  else if cov >= 80.0 then 3
  else if cov >= 50.0 then 2
  else 1
}

function labelOf(t: seq<char>): seq<char>
{
  if t == "onesaas_52" then "oneSaaS 52-clause canonical set"
  else if t == "common_paper_language_library" then "Common Paper Language Library"
  else if t == "art28_set" then "GDPR Article 28(3) processor-clause set"
  else "Custom clause set"
}

function disclosureText(): seq<char>
{
  "This is a compliance reading over the text the caller supplied, not legal advice and not a determination that any agreement is compliant."
}

datatype Clause = Clause(id: seq<char>, status: int)

datatype Out = Out(
  taxonomy: seq<char>,
  taxonomy_label: seq<char>,
  coverage_pct: real,
  modification_pct: real,
  maturity_tier: seq<char>,
  declared_count: int,
  present_count: int,
  modified_count: int,
  extra_count: int,
  missing_count: int,
  missing_clause_ids: seq<seq<char>>,
  modified_clause_ids: seq<seq<char>>,
  extra_clause_ids: seq<seq<char>>,
  not_legal_advice: bool,
  disclosure: seq<char>
)

function countCode(cs: seq<Clause>, code: int, i: int): int
  requires 0 <= i
  decreases |cs| - i
{
  if i >= |cs| then 0
  else (if norm(cs[i].status) == code then 1 else 0) + countCode(cs, code, i + 1)
}

function collectIds(cs: seq<Clause>, code: int, i: int): seq<seq<char>>
  requires 0 <= i
  decreases |cs| - i
{
  if i >= |cs| then []
  else (if norm(cs[i].status) == code then [cs[i].id] else []) + collectIds(cs, code, i + 1)
}

// The ids of the clauses that carry the given status, in the order supplied.
function IdsWithStatus(cs: seq<Clause>, code: int): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else (if norm(cs[0].status) == code then [cs[0].id] else []) + IdsWithStatus(cs[1..], code)
}

lemma CollectIdsSpec(cs: seq<Clause>, code: int, i: int)
  requires 0 <= i <= |cs|
  ensures collectIds(cs, code, i) == IdsWithStatus(cs[i..], code)
  decreases |cs| - i
{
  if i < |cs| {
    CollectIdsSpec(cs, code, i + 1);
    assert cs[i..][0] == cs[i] && cs[i..][1..] == cs[i + 1..];
  }
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
  assert (a * 100.0 + 0.5).Floor <= (b * 100.0 + 0.5).Floor;
  assert round2(a) <= round2(b);
}

lemma NormRange(s: int)
  ensures norm(s) == 0 || norm(s) == 1 || norm(s) == 2 || norm(s) == 3
{
}

lemma CountPartition(cs: seq<Clause>, i: int)
  requires 0 <= i <= |cs|
  ensures countCode(cs, 0, i) + countCode(cs, 1, i) + countCode(cs, 2, i) + countCode(cs, 3, i) == |cs| - i
  decreases |cs| - i
{
  if i < |cs| {
    NormRange(cs[i].status);
    CountPartition(cs, i + 1);
  }
}

lemma CountCodeRange(cs: seq<Clause>, code: int, i: int)
  requires 0 <= i <= |cs|
  ensures 0 <= countCode(cs, code, i) && countCode(cs, code, i) <= |cs| - i
  decreases |cs| - i
{
  if i < |cs| {
    CountCodeRange(cs, code, i + 1);
    if norm(cs[i].status) == code {
      assert countCode(cs, code, i) == 1 + countCode(cs, code, i + 1);
    } else {
      assert countCode(cs, code, i) == countCode(cs, code, i + 1);
    }
  }
}

lemma CollectIdsLen(cs: seq<Clause>, code: int, i: int)
  requires 0 <= i <= |cs|
  ensures |collectIds(cs, code, i)| == countCode(cs, code, i)
  decreases |cs| - i
{
  if i < |cs| {
    CollectIdsLen(cs, code, i + 1);
    if norm(cs[i].status) == code {
      assert collectIds(cs, code, i) == [cs[i].id] + collectIds(cs, code, i + 1);
    } else {
      assert collectIds(cs, code, i) == collectIds(cs, code, i + 1);
    }
  }
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma DivMonoPos(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert (1.0 / c) * a == a / c;
  assert (1.0 / c) * b == b / c;
  MulLeMonoLeft(1.0 / c, a, b);
}

lemma DivLeOne(a: real, b: real)
  requires 0.0 <= a <= b
  requires b > 0.0
  ensures a / b <= 1.0
{
  DivMonoPos(a, b, b);
  assert b / b == 1.0;
}

lemma Round2Range(v: real)
  requires 0.0 <= v <= 100.0
  ensures 0.0 <= round2(v) && round2(v) <= 100.0
  ensures round2(v) >= v - 1.0 / 200.0
  ensures round2(v) <= v + 1.0 / 200.0
{
  var y: real := v * 100.0 + 0.5;
  assert 0.0 <= y && y <= 10000.5;
  FloorMono(0.0, y);
  FloorMono(y, 10000.5);
  assert (0.0).Floor <= y.Floor && y.Floor <= (10000.5).Floor;
  assert (0.0).Floor == 0 && (10000.5).Floor == 10000;
  assert 0 <= y.Floor <= 10000;
  assert (y.Floor as real) <= y && y < (y.Floor as real) + 1.0;
  assert round2(v) == (y.Floor as real) / 100.0;
}

lemma PctRange(p: int, d: int)
  requires 0 <= p <= d
  requires d > 0
  ensures 0.0 <= pctOf(p, d) && pctOf(p, d) <= 100.0
  ensures pctOf(p, d) >= (p as real) * 100.0 / (d as real) - 1.0 / 200.0
  ensures pctOf(p, d) <= (p as real) * 100.0 / (d as real) + 1.0 / 200.0
{
  var v: real := (p as real) * 100.0 / (d as real);
  assert (p as real) <= (d as real) && 0.0 <= (p as real);
  DivLeOne((p as real), (d as real));
  assert (p as real) / (d as real) <= 1.0;
  assert 0.0 <= v && v <= 100.0;
  Round2Range(v);
  assert pctOf(p, d) == round2(v);
}

lemma PctMonoP(pa: int, pb: int, d: int)
  requires 0 <= pa <= pb
  requires d > 0
  ensures pctOf(pa, d) <= pctOf(pb, d)
{
  assert (pa as real) <= (pb as real);
  DivMonoPos((pa as real) * 100.0, (pb as real) * 100.0, (d as real));
  Round2Mono((pa as real) * 100.0 / (d as real), (pb as real) * 100.0 / (d as real));
}

lemma TierSpec(d: int, cov: real)
  requires 0 <= d
  ensures tierCodeOf(d, cov) >= 0 && tierCodeOf(d, cov) <= 4
  ensures d <= 0 ==> tierCodeOf(d, cov) >= 0 && tierCodeOf(d, cov) <= 0
  ensures d > 0 && cov >= 100.0 && cov <= 100.0 ==> tierCodeOf(d, cov) >= 4 && tierCodeOf(d, cov) <= 4
  ensures d > 0 && cov >= 80.0 && cov < 100.0 ==> tierCodeOf(d, cov) >= 3 && tierCodeOf(d, cov) <= 3
  ensures d > 0 && cov >= 50.0 && cov < 80.0 ==> tierCodeOf(d, cov) >= 2 && tierCodeOf(d, cov) <= 2
  ensures d > 0 && cov < 50.0 ==> tierCodeOf(d, cov) >= 1 && tierCodeOf(d, cov) <= 1
{
}

method TwinCompute(taxonomy: seq<char>, clauses: seq<Clause>) returns (o: Out)
  ensures o.taxonomy == taxonomy
  ensures o.taxonomy_label == labelOf(taxonomy)
  ensures o.present_count == countCode(clauses, 1, 0) && o.modified_count == countCode(clauses, 2, 0) && o.extra_count == countCode(clauses, 3, 0) && o.missing_count == countCode(clauses, 0, 0)
  ensures o.declared_count == countCode(clauses, 1, 0) + countCode(clauses, 2, 0) + countCode(clauses, 0, 0)
  ensures o.declared_count + o.extra_count == |clauses| && o.present_count + o.modified_count + o.missing_count == o.declared_count
  ensures o.coverage_pct == pctOf(o.present_count, o.declared_count)
  ensures o.modification_pct == pctOf(o.modified_count, o.declared_count)
  ensures 0.0 <= o.coverage_pct <= 100.0 && 0.0 <= o.modification_pct <= 100.0
  ensures o.declared_count <= 0 || (o.coverage_pct >= (o.present_count as real) * 100.0 / (o.declared_count as real) - 1.0 / 200.0 && o.coverage_pct <= (o.present_count as real) * 100.0 / (o.declared_count as real) + 1.0 / 200.0)
  ensures (o.declared_count >= 1 || o.maturity_tier == "unrated") && (o.declared_count >= 1 && o.coverage_pct == 100.0 ==> o.maturity_tier == "full") && (o.declared_count >= 1 && 80.0 <= o.coverage_pct < 100.0 ==> o.maturity_tier == "substantial") && (o.declared_count >= 1 && 50.0 <= o.coverage_pct < 80.0 ==> o.maturity_tier == "partial") && (o.declared_count >= 1 && o.coverage_pct < 50.0 ==> o.maturity_tier == "minimal")
  ensures |o.missing_clause_ids| == countCode(clauses, 0, 0) && |o.missing_clause_ids| == o.missing_count
  ensures |o.modified_clause_ids| == countCode(clauses, 2, 0) && |o.modified_clause_ids| == o.modified_count
  ensures |o.extra_clause_ids| == countCode(clauses, 3, 0)
  ensures o.missing_clause_ids == IdsWithStatus(clauses, 0)
  ensures o.modified_clause_ids == IdsWithStatus(clauses, 2)
  ensures o.extra_clause_ids == IdsWithStatus(clauses, 3)
  ensures o.not_legal_advice
  ensures o.disclosure == disclosureText()
{
  var pc: int := countCode(clauses, 1, 0);
  var mc: int := countCode(clauses, 2, 0);
  var ec: int := countCode(clauses, 3, 0);
  var zc: int := countCode(clauses, 0, 0);
  var dc: int := pc + mc + zc;
  var cov: real := pctOf(pc, dc);
  var modp: real := pctOf(mc, dc);
  var tier: seq<char> := TierName(tierCodeOf(dc, cov));
  var missIds: seq<seq<char>> := collectIds(clauses, 0, 0);
  var modIds: seq<seq<char>> := collectIds(clauses, 2, 0);
  var extraIds: seq<seq<char>> := collectIds(clauses, 3, 0);

  CountPartition(clauses, 0);
  CountCodeRange(clauses, 1, 0);
  CountCodeRange(clauses, 2, 0);
  CountCodeRange(clauses, 3, 0);
  CountCodeRange(clauses, 0, 0);
  CollectIdsLen(clauses, 0, 0);
  CollectIdsLen(clauses, 2, 0);
  CollectIdsLen(clauses, 3, 0);
  CollectIdsSpec(clauses, 0, 0);
  CollectIdsSpec(clauses, 2, 0);
  CollectIdsSpec(clauses, 3, 0);
  assert clauses[0..] == clauses;
  TierSpec(dc, cov);
  if dc > 0 {
    PctRange(pc, dc);
    PctRange(mc, dc);
  }


  o := Out(taxonomy, labelOf(taxonomy), cov, modp, tier, dc, pc, mc, ec, zc, missIds, modIds, extraIds, true, disclosureText());
}

method TwinComputeFull(taxonomy: J, clauses: RawList) returns (o: Out)
{
  o := TwinCompute(TaxonomyOf(taxonomy), Clauses(clauses));
}

method AssertSpec(taxonomy: seq<char>, clauses: seq<Clause>)
{
  var o := TwinCompute(taxonomy, clauses);
  assert o.taxonomy == taxonomy;
  assert o.taxonomy_label == labelOf(taxonomy);
  assert o.present_count == countCode(clauses, 1, 0) && o.modified_count == countCode(clauses, 2, 0) && o.extra_count == countCode(clauses, 3, 0) && o.missing_count == countCode(clauses, 0, 0);
  assert o.declared_count == countCode(clauses, 1, 0) + countCode(clauses, 2, 0) + countCode(clauses, 0, 0);
  assert o.declared_count + o.extra_count == |clauses| && o.present_count + o.modified_count + o.missing_count == o.declared_count;
  assert o.coverage_pct == pctOf(o.present_count, o.declared_count);
  assert o.modification_pct == pctOf(o.modified_count, o.declared_count);
  assert 0.0 <= o.coverage_pct <= 100.0 && 0.0 <= o.modification_pct <= 100.0;
  assert o.declared_count <= 0 || (o.coverage_pct >= (o.present_count as real) * 100.0 / (o.declared_count as real) - 1.0 / 200.0 && o.coverage_pct <= (o.present_count as real) * 100.0 / (o.declared_count as real) + 1.0 / 200.0);
  assert (o.declared_count >= 1 || o.maturity_tier == "unrated") && (o.declared_count >= 1 && o.coverage_pct == 100.0 ==> o.maturity_tier == "full") && (o.declared_count >= 1 && 80.0 <= o.coverage_pct < 100.0 ==> o.maturity_tier == "substantial") && (o.declared_count >= 1 && 50.0 <= o.coverage_pct < 80.0 ==> o.maturity_tier == "partial") && (o.declared_count >= 1 && o.coverage_pct < 50.0 ==> o.maturity_tier == "minimal");
  assert |o.missing_clause_ids| == countCode(clauses, 0, 0) && |o.missing_clause_ids| == o.missing_count;
  assert |o.modified_clause_ids| == countCode(clauses, 2, 0) && |o.modified_clause_ids| == o.modified_count;
  assert |o.extra_clause_ids| == countCode(clauses, 3, 0);
  assert o.missing_clause_ids == IdsWithStatus(clauses, 0);
  assert o.modified_clause_ids == IdsWithStatus(clauses, 2);
  assert o.extra_clause_ids == IdsWithStatus(clauses, 3);
  assert o.not_legal_advice;
  assert o.disclosure == disclosureText();
}
