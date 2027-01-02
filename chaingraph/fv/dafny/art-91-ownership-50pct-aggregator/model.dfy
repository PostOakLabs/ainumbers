// Ownership 50%-rule aggregator model over exact rationals.
// Models compute(pp) graph indexing, bounded Jacobi relaxation for aggregate
// beneficial ownership, BFS shortest controlling path recovery, OFAC/EU/BIS
// threshold verdicts, rounding to 2 decimals, and all output_payload fields.

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull
  | NWrongType

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(r: real, t: seq<char>)
  | JStr(s: seq<char>)
  | JArr(a: seq<J>)
  | JObj(ks: seq<seq<char>>, vs: seq<J>)
  | JNaN
  | JPosInf
  | JNegInf

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype Node = Node(
  id: seq<char>,
  listed: bool,
  list_source: seq<char>,
  unreadable: bool
)

datatype Edge = Edge(
  from: seq<char>,
  to: seq<char>,
  pct: NumInput,
  unreadable: bool
)

datatype ClampedEdge = ClampedEdge(
  from: seq<char>,
  to: seq<char>,
  frac: real,
  not_a_number: bool
)

datatype Thresholds = Thresholds(
  ofac_50: real,
  eu_50: real,
  bis_50: real
)

datatype KeyDates = KeyDates(
  bis_affiliates_rule: seq<char>,
  ofac_50_rule: seq<char>,
  eu_50_rule: seq<char>
)

datatype EntityVerdict = EntityVerdict(
  id: seq<char>,
  aggregate_pct: real,
  ofac_pct: real,
  eu_pct: real,
  bis_pct: real,
  blocked_under: seq<seq<char>>,
  constructively_blocked: bool,
  controlling_path: seq<seq<char>>
)

datatype Out = Out(
  is_empty: bool,
  entity_verdicts: seq<EntityVerdict>,
  blocked_count: int,
  listed_entity_count: int,
  summary: OptStr,
  thresholds_applied: J,
  key_dates: KeyDates,
  reference_version: seq<char>,
  note: seq<char>,
  outside: bool
)

const MAX_RELAXATION_ROUNDS_SLACK: nat := 1024
const SUMMARY_EMPTY: seq<char> := "Empty graph — no entities to evaluate."
const REF_VERSION: seq<char> := "2026-06"
const NOTE_EMPTY: seq<char> := "SYNTHETIC DATA ONLY. No real entities assessed. Verify OFAC/EU/BIS thresholds against current official guidance."
const NOTE_NONEMPTY: seq<char> := "SYNTHETIC DATA ONLY. Graph traversal applies OFAC/EU/BIS 50%-rule thresholds to aggregate ownership paths. No real entities processed. Verify thresholds against current OFAC guidance, 15 CFR §744 (BIS), and EU council regulations."

function MinReal(a: real, b: real): real
{
  if a <= b then a else b
}

function MaxReal(a: real, b: real): real
{
  if a >= b then a else b
}

function Max3(a: real, b: real, c: real): real
{
  MaxReal(MaxReal(a, b), c)
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

// Names that every plain JavaScript object already has.
const BUILT_IN_NAMES: seq<seq<char>> := ["constructor", "toString", "valueOf", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable", "toLocaleString", "__proto__", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"]

function IsBuiltInName(s: seq<char>): bool
{
  s in BUILT_IN_NAMES
}

function AnyUnreadableNode(nodes: seq<Node>): bool
  decreases |nodes|
{
  if |nodes| == 0 then false else nodes[0].unreadable || IsBuiltInName(nodes[0].id) || AnyUnreadableNode(nodes[1..])
}

function AnyUnreadableEdge(edges: seq<Edge>): bool
  decreases |edges|
{
  if |edges| == 0 then false else edges[0].unreadable || IsBuiltInName(edges[0].from) || IsBuiltInName(edges[0].to) || AnyUnreadableEdge(edges[1..])
}

function BadTh(x: NumInput): bool
{
  match x
    case NFinite(v) => v < -9007199254740991.0 || v > 9007199254740991.0
    case NPosInf => true
    case NNegInf => true
    case NNaN => true
    case _ => false
}

function IsOutside(nodes: seq<Node>, edges: seq<Edge>, thOfac: NumInput, thEu: NumInput, thBis: NumInput, badShape: bool): bool
{
  badShape || AnyUnreadableNode(nodes) || AnyUnreadableEdge(edges) || BadTh(thOfac) || BadTh(thEu) || BadTh(thBis)
}

function ThRawOut(v: J): J
{
  if v.JUndef? then JNum(0.5, []) else v
}

function ThresholdVal(x: NumInput): real
{
  match x {
    case NFinite(v) => v
    case NNull => 0.0
    case NMissing => 0.5
    case _ => 0.5
  }
}

function ClampEdgeFrac(x: NumInput): real
{
  match x {
    case NFinite(v) => MinReal(MaxReal(v, 0.0), 100.0) / 100.0
    case NPosInf => 1.0
    case _ => 0.0
  }
}

// A missing percentage, or one that cannot be read as a number.
function PctNotANumber(x: NumInput): bool
{
  x.NMissing? || x.NNaN? || x.NWrongType?
}

function ClampEdges(edges: seq<Edge>): seq<ClampedEdge>
  decreases |edges|
{
  if |edges| == 0 then []
  else [ClampedEdge(edges[0].from, edges[0].to, ClampEdgeFrac(edges[0].pct), PctNotANumber(edges[0].pct))] + ClampEdges(edges[1..])
}

function SeqLeq(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if b[0] < a[0] then false
  else SeqLeq(a[1..], b[1..])
}

function InsertUniqueSorted(x: seq<char>, xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if x == xs[0] then xs
  else if SeqLeq(x, xs[0]) then [x] + xs
  else [xs[0]] + InsertUniqueSorted(x, xs[1..])
}

function CollectEdgeNodeIds(edges: seq<ClampedEdge>): seq<seq<char>>
  decreases |edges|
{
  if |edges| == 0 then []
  else InsertUniqueSorted(edges[0].from, InsertUniqueSorted(edges[0].to, CollectEdgeNodeIds(edges[1..])))
}

function InEdgeSum(id: seq<char>, edges: seq<ClampedEdge>, contrib: map<seq<char>, real>): real
  decreases |edges|
{
  if |edges| == 0 then 0.0
  else
    var e := edges[0];
    var add := if e.to == id && e.from in contrib then contrib[e.from] * e.frac else 0.0;
    add + InEdgeSum(id, edges[1..], contrib)
}

// One incoming edge without a usable percentage keeps the node's contribution at its starting value.
function HasUnusableInEdge(id: seq<char>, edges: seq<ClampedEdge>): bool
  decreases |edges|
{
  if |edges| == 0 then false
  else (edges[0].to == id && edges[0].not_a_number) || HasUnusableInEdge(id, edges[1..])
}

function RelaxNodes(source: seq<char>, nodeIds: seq<seq<char>>, edges: seq<ClampedEdge>, contrib: map<seq<char>, real>, next: map<seq<char>, real>, rose: bool): (map<seq<char>, real>, bool)
  decreases |nodeIds|
{
  if |nodeIds| == 0 then (next, rose)
  else
    var id := nodeIds[0];
    if id == source || HasUnusableInEdge(id, edges) then
      RelaxNodes(source, nodeIds[1..], edges, contrib, next, rose)
    else
      var s := MinReal(InEdgeSum(id, edges, contrib), 1.0);
      var prevVal := if id in contrib then contrib[id] else 0.0;
      if s > prevVal then
        RelaxNodes(source, nodeIds[1..], edges, contrib, next[id := s], true)
      else
        RelaxNodes(source, nodeIds[1..], edges, contrib, next, rose)
}

function RelaxLoop(source: seq<char>, nodeIds: seq<seq<char>>, edges: seq<ClampedEdge>, contrib: map<seq<char>, real>, roundsLeft: nat): map<seq<char>, real>
  decreases roundsLeft
{
  if roundsLeft == 0 then contrib
  else
    var step := RelaxNodes(source, nodeIds, edges, contrib, contrib, false);
    if !step.1 then contrib
    else RelaxLoop(source, nodeIds, edges, step.0, roundsLeft - 1)
}

function InitContrib(nodeIds: seq<seq<char>>, source: seq<char>): map<seq<char>, real>
  decreases |nodeIds|
{
  if |nodeIds| == 0 then map[source := 1.0]
  else InitContrib(nodeIds[1..], source)[nodeIds[0] := if nodeIds[0] == source then 1.0 else 0.0]
}

function {:opaque} AggregateOwnership(source: seq<char>, target: seq<char>, edges: seq<ClampedEdge>): real
{
  if source == target then 1.0
  else
    var nodeIds := CollectEdgeNodeIds(edges);
    var init := InitContrib(nodeIds, source);
    var solved := RelaxLoop(source, nodeIds, edges, init, |nodeIds| + MAX_RELAXATION_ROUNDS_SLACK);
    if target in solved then MinReal(solved[target], 1.0) else 0.0
}

function OutNeighbors(cur: seq<char>, edges: seq<ClampedEdge>): seq<seq<char>>
  decreases |edges|
{
  if |edges| == 0 then []
  else if edges[0].from == cur then InsertUniqueSorted(edges[0].to, OutNeighbors(cur, edges[1..]))
  else OutNeighbors(cur, edges[1..])
}

function EnqueueNeighbors(cur: seq<char>, nbrs: seq<seq<char>>, queue: seq<seq<char>>, visited: set<seq<char>>, prev: map<seq<char>, seq<char>>): (seq<seq<char>>, set<seq<char>>, map<seq<char>, seq<char>>)
  decreases |nbrs|
{
  if |nbrs| == 0 then (queue, visited, prev)
  else
    var nb := nbrs[0];
    if nb in visited then
      EnqueueNeighbors(cur, nbrs[1..], queue, visited, prev)
    else
      EnqueueNeighbors(cur, nbrs[1..], queue + [nb], visited + {nb}, prev[nb := cur])
}

function BfsSearch(target: seq<char>, edges: seq<ClampedEdge>, queue: seq<seq<char>>, visited: set<seq<char>>, prev: map<seq<char>, seq<char>>, fuel: nat): map<seq<char>, seq<char>>
  decreases fuel
{
  if fuel == 0 || |queue| == 0 then prev
  else
    var cur := queue[0];
    if cur == target then prev
    else
      var nbrs := OutNeighbors(cur, edges);
      var res := EnqueueNeighbors(cur, nbrs, queue[1..], visited, prev);
      BfsSearch(target, edges, res.0, res.1, res.2, fuel - 1)
}

function ReconstructPath(source: seq<char>, cur: seq<char>, prev: map<seq<char>, seq<char>>, fuel: nat): seq<seq<char>>
  decreases fuel
{
  if cur == source then [source]
  else if fuel == 0 || cur !in prev then []
  else ReconstructPath(source, prev[cur], prev, fuel - 1) + [cur]
}

function {:opaque} FindPath(source: seq<char>, target: seq<char>, edges: seq<ClampedEdge>): seq<seq<char>>
{
  if source == target then [source]
  else
    var nodeIds := CollectEdgeNodeIds(edges);
    var prev := BfsSearch(target, edges, [source], {source}, map[], |nodeIds| + 2);
    if target !in prev then []
    else ReconstructPath(source, target, prev, |nodeIds| + 2)
}

function ListedNodes(nodes: seq<Node>): seq<Node>
  decreases |nodes|
{
  if |nodes| == 0 then []
  else (if nodes[0].listed then [nodes[0]] else []) + ListedNodes(nodes[1..])
}

function InRegime(src: Node, regime: seq<char>): bool
{
  src.list_source == regime || src.list_source == "both"
}

function SumRegimeFrom(listed: seq<Node>, target: seq<char>, edges: seq<ClampedEdge>, regime: seq<char>, acc: real): real
  decreases |listed|
{
  if |listed| == 0 then acc
  else
    var src := listed[0];
    var frac := AggregateOwnership(src.id, target, edges);
    var nextAcc := if frac <= 0.0 then acc else MinReal(acc + (if InRegime(src, regime) then frac else 0.0), 1.0);
    SumRegimeFrom(listed[1..], target, edges, regime, nextAcc)
}

function SelfListedInRegime(listed: seq<Node>, target: seq<char>, regime: seq<char>): bool
  decreases |listed|
{
  if |listed| == 0 then false
  else if listed[0].id == target then InRegime(listed[0], regime)
  else SelfListedInRegime(listed[1..], target, regime)
}

function {:opaque} EffTotal(nodes: seq<Node>, edges: seq<Edge>, target: seq<char>, regime: seq<char>): real
{
  var cedges := ClampEdges(edges);
  var listed := ListedNodes(nodes);
  var tot := SumRegimeFrom(listed, target, cedges, regime, 0.0);
  if SelfListedInRegime(listed, target, regime) then 1.0 else tot
}

function BestPathFrom(listed: seq<Node>, target: seq<char>, edges: seq<ClampedEdge>, bestPct: real, hasBest: bool, bestPath: seq<seq<char>>): seq<seq<char>>
  decreases |listed|
{
  if |listed| == 0 then bestPath
  else
    var src := listed[0];
    var frac := AggregateOwnership(src.id, target, edges);
    if frac <= 0.0 then
      BestPathFrom(listed[1..], target, edges, bestPct, hasBest, bestPath)
    else
      var p := FindPath(src.id, target, edges);
      var pct := Round2(frac * 100.0);
      if |p| > 0 && (!hasBest || pct > bestPct) then
        BestPathFrom(listed[1..], target, edges, pct, true, p)
      else
        BestPathFrom(listed[1..], target, edges, bestPct, hasBest, bestPath)
}

function {:opaque} BestControllingPath(nodes: seq<Node>, edges: seq<Edge>, target: seq<char>): seq<seq<char>>
{
  BestPathFrom(ListedNodes(nodes), target, ClampEdges(edges), 0.0, false, [])
}

function {:opaque} CountListed(nodes: seq<Node>): int
  decreases |nodes|
{
  if |nodes| == 0 then 0
  else (if nodes[0].listed then 1 else 0) + CountListed(nodes[1..])
}

function {:opaque} CountBlocked(vs: seq<EntityVerdict>): int
  decreases |vs|
{
  if |vs| == 0 then 0
  else CountBlocked(vs[..|vs| - 1]) + (if vs[|vs| - 1].constructively_blocked then 1 else 0)
}

function BlockedUnderList(tOfac: real, tEu: real, tBis: real, th: Thresholds): seq<seq<char>>
{
  (if tOfac >= th.ofac_50 then ["OFAC"] else [])
  + (if tEu >= th.eu_50 then ["EU"] else [])
  + (if tBis >= th.bis_50 then ["BIS"] else [])
}

function ExpectedVerdictAt(nodes: seq<Node>, edges: seq<Edge>, target: seq<char>, th: Thresholds): EntityVerdict
{
  var tOfac := EffTotal(nodes, edges, target, "ofac");
  var tEu := EffTotal(nodes, edges, target, "eu");
  var tBis := EffTotal(nodes, edges, target, "bis");
  var bu := BlockedUnderList(tOfac, tEu, tBis, th);
  EntityVerdict(
    target,
    Round2(Max3(tOfac, tEu, tBis) * 100.0),
    Round2(tOfac * 100.0),
    Round2(tEu * 100.0),
    Round2(tBis * 100.0),
    bu,
    |bu| > 0,
    BestControllingPath(nodes, edges, target)
  )
}

function {:opaque} ExpectedVerdicts(nodes: seq<Node>, edges: seq<Edge>, th: Thresholds): seq<EntityVerdict>
{
  seq(|nodes|, i requires 0 <= i < |nodes| => ExpectedVerdictAt(nodes, edges, nodes[i].id, th))
}

method TwinCompute(
  nodes: seq<Node>,
  edges: seq<Edge>,
  th_ofac_in: NumInput,
  th_eu_in: NumInput,
  th_bis_in: NumInput,
  bad_shape: bool,
  th_ofac_out: J,
  th_eu_out: J,
  th_bis_out: J
) returns (o: Out)
  ensures o.outside <==> IsOutside(nodes, edges, th_ofac_in, th_eu_in, th_bis_in, bad_shape)
  ensures !o.outside ==> o.is_empty == (|nodes| == 0)
  ensures !o.outside ==> o.thresholds_applied == JObj(["ofac_50", "eu_50", "bis_50"], [ThRawOut(th_ofac_out), ThRawOut(th_eu_out), ThRawOut(th_bis_out)])
  ensures !o.outside ==> o.entity_verdicts == (if |nodes| == 0 then [] else ExpectedVerdicts(nodes, edges, Thresholds(ThresholdVal(th_ofac_in), ThresholdVal(th_eu_in), ThresholdVal(th_bis_in))))
  ensures !o.outside ==> o.blocked_count == CountBlocked(o.entity_verdicts)
  ensures !o.outside ==> o.listed_entity_count == (if |nodes| == 0 then 0 else CountListed(nodes))
  ensures !o.outside ==> o.summary == (if |nodes| == 0 then SomeStr(SUMMARY_EMPTY) else NoStr)
  ensures !o.outside ==> o.key_dates == KeyDates("2025-09-29", "ongoing", "ongoing")
  ensures !o.outside ==> o.reference_version == REF_VERSION
  ensures !o.outside ==> o.note == (if |nodes| == 0 then NOTE_EMPTY else NOTE_NONEMPTY)
{
  var th := Thresholds(ThresholdVal(th_ofac_in), ThresholdVal(th_eu_in), ThresholdVal(th_bis_in));
  var kd := KeyDates("2025-09-29", "ongoing", "ongoing");
  var thOut := JObj(["ofac_50", "eu_50", "bis_50"], [ThRawOut(th_ofac_out), ThRawOut(th_eu_out), ThRawOut(th_bis_out)]);
  if IsOutside(nodes, edges, th_ofac_in, th_eu_in, th_bis_in, bad_shape) {
    o := Out(true, [], 0, 0, NoStr, thOut, kd, REF_VERSION, [], true);
    return;
  }
  reveal CountListed, CountBlocked, ExpectedVerdicts;

  if |nodes| == 0 {
    o := Out(true, [], 0, 0, SomeStr(SUMMARY_EMPTY), thOut, kd, REF_VERSION, NOTE_EMPTY, false);
    return;
  }

  var verdicts: seq<EntityVerdict> := [];
  var blockedCount := 0;
  var i := 0;
  while i < |nodes|
    invariant 0 <= i <= |nodes|
    invariant |verdicts| == i
    invariant forall k :: 0 <= k < i ==> verdicts[k] == ExpectedVerdictAt(nodes, edges, nodes[k].id, th)
    invariant blockedCount == CountBlocked(verdicts)
  {
    var target := nodes[i].id;
    var tOfac := EffTotal(nodes, edges, target, "ofac");
    var tEu := EffTotal(nodes, edges, target, "eu");
    var tBis := EffTotal(nodes, edges, target, "bis");
    var bu: seq<seq<char>> := [];
    if tOfac >= th.ofac_50 { bu := bu + ["OFAC"]; }
    if tEu >= th.eu_50 { bu := bu + ["EU"]; }
    if tBis >= th.bis_50 { bu := bu + ["BIS"]; }
    var cb := |bu| > 0;
    var v := EntityVerdict(
      target,
      Round2(Max3(tOfac, tEu, tBis) * 100.0),
      Round2(tOfac * 100.0),
      Round2(tEu * 100.0),
      Round2(tBis * 100.0),
      bu,
      cb,
      BestControllingPath(nodes, edges, target)
    );
    var nextVerdicts := verdicts + [v];
    assert nextVerdicts[..|nextVerdicts| - 1] == verdicts;
    assert nextVerdicts[|nextVerdicts| - 1] == v;
    verdicts := nextVerdicts;
    if cb {
      blockedCount := blockedCount + 1;
    }
    i := i + 1;
  }

  var listedCount := CountListed(nodes);
  o := Out(false, verdicts, blockedCount, listedCount, NoStr, thOut, kd, REF_VERSION, NOTE_NONEMPTY, false);
}

method TwinComputeFull(
  nodes: seq<Node>,
  edges: seq<Edge>,
  th_ofac_in: NumInput,
  th_eu_in: NumInput,
  th_bis_in: NumInput,
  bad_shape: bool,
  th_ofac_out: J,
  th_eu_out: J,
  th_bis_out: J
) returns (o: Out)
{
  o := TwinCompute(nodes, edges, th_ofac_in, th_eu_in, th_bis_in, bad_shape, th_ofac_out, th_eu_out, th_bis_out);
}

method AssertSpec(
  nodes: seq<Node>,
  edges: seq<Edge>,
  th_ofac_in: NumInput,
  th_eu_in: NumInput,
  th_bis_in: NumInput,
  bad_shape: bool,
  th_ofac_out: J,
  th_eu_out: J,
  th_bis_out: J
) {
  hide *;
  var o := TwinCompute(nodes, edges, th_ofac_in, th_eu_in, th_bis_in, bad_shape, th_ofac_out, th_eu_out, th_bis_out);
  assert o.outside <==> IsOutside(nodes, edges, th_ofac_in, th_eu_in, th_bis_in, bad_shape);
  assert !o.outside ==> o.is_empty == (|nodes| == 0);
  assert !o.outside ==> o.thresholds_applied == JObj(["ofac_50", "eu_50", "bis_50"], [ThRawOut(th_ofac_out), ThRawOut(th_eu_out), ThRawOut(th_bis_out)]);
  assert !o.outside ==> o.entity_verdicts == (if |nodes| == 0 then [] else ExpectedVerdicts(nodes, edges, Thresholds(ThresholdVal(th_ofac_in), ThresholdVal(th_eu_in), ThresholdVal(th_bis_in))));
  assert !o.outside ==> o.blocked_count == CountBlocked(o.entity_verdicts);
  assert !o.outside ==> o.listed_entity_count == (if |nodes| == 0 then 0 else CountListed(nodes));
  assert !o.outside ==> o.summary == (if |nodes| == 0 then SomeStr(SUMMARY_EMPTY) else NoStr);
  assert !o.outside ==> o.key_dates == KeyDates("2025-09-29", "ongoing", "ongoing");
  assert !o.outside ==> o.reference_version == REF_VERSION;
  assert !o.outside ==> o.note == (if |nodes| == 0 then NOTE_EMPTY else NOTE_NONEMPTY);
}

lemma WitnessEmptyGraph()
  ensures CountListed([]) == 0
  ensures CountBlocked([]) == 0
  ensures ThresholdVal(NMissing) == 0.5
{
  reveal CountListed, CountBlocked;
}

lemma WitnessBlockingThresholdAndRound()
  ensures Round2(0.52 * 100.0) == 52.0
  ensures BlockedUnderList(0.52, 0.0, 0.0, Thresholds(0.5, 0.5, 0.5)) == ["OFAC"]
  ensures BlockedUnderList(0.49, 0.50, 0.51, Thresholds(0.5, 0.5, 0.5)) == ["EU", "BIS"]
{
  assert (52.0 * 100.0 + 0.5).Floor == 5200;
}

lemma WitnessUnreadableEntry()
  ensures AnyUnreadableNode([Node("A", true, "ofac", true)])
  ensures !AnyUnreadableNode([Node("A", true, "ofac", false)])
  ensures AnyUnreadableEdge([Edge("A", "B", NFinite(50.0), true)])
  ensures !AnyUnreadableEdge([Edge("A", "B", NFinite(50.0), false)])
{
}

lemma WitnessUnusablePercentage()
  ensures HasUnusableInEdge("B", ClampEdges([Edge("A", "B", NFinite(60.0), false), Edge("C", "B", NMissing, false)]))
  ensures !HasUnusableInEdge("B", ClampEdges([Edge("A", "B", NFinite(60.0), false)]))
{
}
