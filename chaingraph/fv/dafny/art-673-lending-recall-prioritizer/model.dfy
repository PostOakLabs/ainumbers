// Target: art-673-lending-recall-prioritizer
// Dafny text-only model. Model of compute(pp)'s success-path
// output_payload over exact int and seq<char>. NO float types anywhere.
// The driver performs strict YYYY-MM-DD parsing, calendar validity, civil-day
// differencing and fail-closed input validation. It passes offs = days - asOfDays,
// the declared qty and the declared index. Ranking and urgency are decided here.
// The fail-closed early return (queue/urgent null, overall INPUT_REFUSED,
// domain_errors) is assembled in the driver and is NOT modelled: both public
// fixture vectors take the success path. The trace string is assembled in the
// driver from o.urgent and o.urgent_offs.
// Spec ids: S1-S5 are AGREED; CANDIDATE S6 is a derived sublist bound.

datatype Rec = Rec(id: seq<char>, off: int, qty: int, ord: int)

predicate isUrgent(r: Rec)
{
  r.off >= 0 && r.off <= 1
}

predicate less(a: Rec, b: Rec)
{
  a.off < b.off ||
  (a.off == b.off && a.qty < b.qty) ||
  (a.off == b.off && a.qty == b.qty && a.id < b.id) ||
  (a.off == b.off && a.qty == b.qty && a.id == b.id && a.ord < b.ord)
}

function insertOne(r: Rec, xs: seq<Rec>): seq<Rec>
  decreases |xs|
{
  if |xs| == 0 then [r]
  else if less(r, xs[0]) then [r] + xs
  else [xs[0]] + insertOne(r, xs[1..])
}

function sortRecs(xs: seq<Rec>): seq<Rec>
  decreases |xs|
{
  if |xs| == 0 then [] else insertOne(xs[0], sortRecs(xs[1..]))
}

function idsOf(xs: seq<Rec>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else [xs[0].id] + idsOf(xs[1..])
}

function urgentIds(xs: seq<Rec>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if isUrgent(xs[0]) then [xs[0].id] else []) + urgentIds(xs[1..])
}

function urgentOffs(xs: seq<Rec>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if isUrgent(xs[0]) then [xs[0].off] else []) + urgentOffs(xs[1..])
}

function mkRecs(ids: seq<seq<char>>, offs: seq<int>, qtys: seq<int>, ords: seq<int>): seq<Rec>
  requires |ids| == |offs| && |offs| == |qtys| && |qtys| == |ords|
  decreases |ids|
{
  if |ids| == 0 then []
  else [Rec(ids[0], offs[0], qtys[0], ords[0])] + mkRecs(ids[1..], offs[1..], qtys[1..], ords[1..])
}

lemma InsertLength(r: Rec, xs: seq<Rec>)
  decreases |xs|
  ensures |insertOne(r, xs)| == |xs| + 1
{
  if |xs| > 0 {
    InsertLength(r, xs[1..]);
  }
}

lemma SortLength(xs: seq<Rec>)
  decreases |xs|
  ensures |sortRecs(xs)| == |xs|
{
  if |xs| > 0 {
    SortLength(xs[1..]);
    InsertLength(xs[0], sortRecs(xs[1..]));
  }
}

lemma IdsOfLength(xs: seq<Rec>)
  decreases |xs|
  ensures |idsOf(xs)| == |xs|
{
  if |xs| > 0 {
    IdsOfLength(xs[1..]);
  }
}

lemma UrgentIdsLen(xs: seq<Rec>)
  decreases |xs|
  ensures |urgentIds(xs)| <= |xs|
{
  if |xs| > 0 {
    UrgentIdsLen(xs[1..]);
  }
}

lemma MkRecsLength(ids: seq<seq<char>>, offs: seq<int>, qtys: seq<int>, ords: seq<int>)
  requires |ids| == |offs| && |offs| == |qtys| && |qtys| == |ords|
  decreases |ids|
  ensures |mkRecs(ids, offs, qtys, ords)| == |ids|
{
  if |ids| > 0 {
    MkRecsLength(ids[1..], offs[1..], qtys[1..], ords[1..]);
  }
}

datatype Out = Out(
  queue: seq<seq<char>>,
  urgent: seq<seq<char>>,
  urgent_offs: seq<int>,
  overall: seq<char>
)

lemma FixtureAUrgent()
  ensures urgentIds(sortRecs(mkRecs(["R-A", "R-B"], [1, 5], [10000, 2000], [0, 1]))) == ["R-A"]
  ensures urgentOffs(sortRecs(mkRecs(["R-A", "R-B"], [1, 5], [10000, 2000], [0, 1]))) == [1]
{
  assert isUrgent(Rec("R-A", 1, 10000, 0));
  assert !isUrgent(Rec("R-B", 5, 2000, 1));
}

lemma FixtureAQueue()
  ensures idsOf(sortRecs(mkRecs(["R-A", "R-B"], [1, 5], [10000, 2000], [0, 1]))) == ["R-A", "R-B"]
{
  assert less(Rec("R-A", 1, 10000, 0), Rec("R-B", 5, 2000, 1));
  assert insertOne(Rec("R-A", 1, 10000, 0), [Rec("R-B", 5, 2000, 1)]) == [Rec("R-A", 1, 10000, 0), Rec("R-B", 5, 2000, 1)];
}

lemma FixtureBAll()
  ensures idsOf(sortRecs(mkRecs(["R-X", "R-Y", "R-Z"], [7, 6, 6], [500, 9000, 1000], [0, 1, 2]))) == ["R-Z", "R-Y", "R-X"]
  ensures urgentIds(sortRecs(mkRecs(["R-X", "R-Y", "R-Z"], [7, 6, 6], [500, 9000, 1000], [0, 1, 2]))) == []
  ensures urgentOffs(sortRecs(mkRecs(["R-X", "R-Y", "R-Z"], [7, 6, 6], [500, 9000, 1000], [0, 1, 2]))) == []
{
  assert less(Rec("R-X", 7, 500, 0), Rec("R-Z", 6, 1000, 2)) == false;
  assert less(Rec("R-X", 7, 500, 0), Rec("R-Y", 6, 9000, 1)) == false;
  assert less(Rec("R-Y", 6, 9000, 1), Rec("R-Z", 6, 1000, 2)) == false;
  assert less(Rec("R-Z", 6, 1000, 2), Rec("R-Y", 6, 9000, 1));
  assert !isUrgent(Rec("R-Z", 6, 1000, 2));
  assert !isUrgent(Rec("R-Y", 6, 9000, 1));
  assert !isUrgent(Rec("R-X", 7, 500, 0));
}

method TwinCompute(ids: seq<seq<char>>, offs: seq<int>, qtys: seq<int>, ords: seq<int>) returns (o: Out)
  requires |ids| == |offs| && |offs| == |qtys| && |qtys| == |ords|
  // SPEC S1
  ensures o.queue == idsOf(sortRecs(mkRecs(ids, offs, qtys, ords)))
  // SPEC S2
  ensures o.urgent == urgentIds(sortRecs(mkRecs(ids, offs, qtys, ords)))
  // SPEC S3
  ensures o.urgent_offs == urgentOffs(sortRecs(mkRecs(ids, offs, qtys, ords)))
  // SPEC S4
  ensures o.overall == "QUEUE_RANKED"
  // SPEC S5
  ensures |o.queue| == |ids|
  // CANDIDATE S6
  ensures |o.urgent| <= |o.queue|
{
  var rs := sortRecs(mkRecs(ids, offs, qtys, ords));
  MkRecsLength(ids, offs, qtys, ords);
  SortLength(mkRecs(ids, offs, qtys, ords));
  IdsOfLength(rs);
  UrgentIdsLen(rs);
  o := Out(idsOf(rs), urgentIds(rs), urgentOffs(rs), "QUEUE_RANKED");
}

method AssertSpec(ids: seq<seq<char>>, offs: seq<int>, qtys: seq<int>, ords: seq<int>)
  requires |ids| == |offs| && |offs| == |qtys| && |qtys| == |ords|
{
  var o := TwinCompute(ids, offs, qtys, ords);
  assert o.queue == idsOf(sortRecs(mkRecs(ids, offs, qtys, ords)));
  assert o.urgent == urgentIds(sortRecs(mkRecs(ids, offs, qtys, ords)));
  assert o.urgent_offs == urgentOffs(sortRecs(mkRecs(ids, offs, qtys, ords)));
  assert o.overall == "QUEUE_RANKED";
  assert |o.queue| == |ids|;
  assert |o.urgent| <= |o.queue|;
  FixtureAQueue();
  FixtureAUrgent();
  var a := TwinCompute(["R-A", "R-B"], [1, 5], [10000, 2000], [0, 1]);
  assert a.queue == ["R-A", "R-B"];
  assert a.urgent == ["R-A"];
  assert a.urgent_offs == [1];
  assert a.overall == "QUEUE_RANKED";
  FixtureBAll();
  var b := TwinCompute(["R-X", "R-Y", "R-Z"], [7, 6, 6], [500, 9000, 1000], [0, 1, 2]);
  assert b.queue == ["R-Z", "R-Y", "R-X"];
  assert b.urgent == [];
  assert b.urgent_offs == [];
}
