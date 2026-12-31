// Target: art-480-rdarr-aggregation-recompute
//
// Fixed-point money arithmetic: every amount and every FX rate is an int scaled
// by 10^8 (SCALE_EXP = 8). The arithmetic is exact integer arithmetic matching
// the kernel's BigInt operators; truncation is toward zero.
//
// Hierarchy: generic list of nodes. Each node has an integer id token and a
// parent token where -1 means a null/undefined parent (a root), -2 means a
// falsy non-null parent that is not a node, and a positive token means a parent
// reference. A repeated node id resolves to its last entry for parent lookup.
// A line whose node token is not a declared node id falls into UNMAPPED (0).
//
// tokens for node ids, the netting-set key string, label and parent rendering,
// and the constant text fields.

const SCALE_EXP: int := 8
const SCALE: int := 100000000

datatype OptInt = NoInt | HasInt(v: int)
datatype ProvenItem = ProvenItem(item: seq<char>, detail: seq<char>)
datatype HNode = HNode(id: int, parent: int)
datatype BRow = BRow(node_tok: int, meta_idx: int, value: int, contrib: OptInt)

const FENCE: seq<char> := "FX rates and extract lines are SUPPLIED, asserted, and digested into this receipt. This kernel recomputes the ARITHMETIC over those declared inputs under the declared aggregation policy and attests THAT — never an opinion on extract or reported-figure correctness, never a data-quality assessment (see art-481), never a materiality judgement (zero-egress by contract)."

function NotProvenList(): seq<ProvenItem>
{
  [
    ProvenItem("Extract accuracy", "Every extract line and FX rate is caller-supplied and asserted. This kernel performs no market-data or source-system lookups (zero-egress) and does not verify these values against any external source."),
    ProvenItem("Reported-figure correctness", "The reported figure is a caller-supplied comparison point, not validated independently. A signed delta is reported exactly as computed, with no correctness or materiality judgement attached."),
    ProvenItem("Data quality", "This kernel performs arithmetic recomputation only. Completeness, referential integrity, timeliness, reconciliation coverage, and manual-adjustment ratio are scored separately by art-481-rdarr-quality-scorecard."),
    ProvenItem("Materiality", "Whether a computed delta is material is a policy/governance judgement outside this kernel's scope — it is never emitted as a kernel output.")
  ]
}

function absInt(x: int): int
{
  if x < 0 then -x else x
}

// Truncation toward zero, matching BigInt division.
function truncDiv(a: int, b: int): int
  requires b != 0
{
  if a >= 0 then
    (if b > 0 then a / b else -(a / (-b)))
  else
    (if b > 0 then -((-a) / b) else ((-a) / (-b)))
}

function mulFixed(a: int, b: int): int
{
  truncDiv(a * b, SCALE)
}

function divFixed(a: int, b: int): int
  requires b != 0
{
  truncDiv(a * SCALE, b)
}

predicate validPlaces(p: int)
{
  p <= SCALE_EXP
}

function {:opaque} Pow10(n: nat): int
  decreases n
  ensures Pow10(n) >= 1
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

// Rounds value to `places` decimals and returns the signed count in units of
// 10^-places. mode_code: 0 half_up, 1 half_even, 2 truncate. Negative zero
// collapses to zero.
function roundFixedD(value: int, d: int, mode_code: int): int
  requires d > 0
{
  var neg := value < 0;
  var a := absInt(value);
  var q := a / d;
  var r := a % d;
  var twice := r * 2;
  var q2 :=
    if mode_code == 2 then q
    else if mode_code == 1 then
      (if twice > d || (twice == d && q % 2 == 1) then q + 1 else q)
    else
      (if twice >= d then q + 1 else q);
  if neg && q2 != 0 then -q2 else q2
}

function roundFixed(value: int, places: int, mode_code: int): int
{
  if validPlaces(places) then roundFixedD(value, Pow10((SCALE_EXP - places) as nat), mode_code) else value
}

// Contribution percent: value * 100 / recomputed, rounded; NoInt when
// recomputed is zero.
function contribPct(value: int, recomputed: int, places: int, mode_code: int): OptInt
{
  if recomputed == 0 then NoInt
  else HasInt(roundFixed(divFixed(mulFixed(value, 100 * SCALE), recomputed), places, mode_code))
}

// Heading of the per-line sums. amt, fx, flag and node are padded reads so the
// helper functions stay total.
datatype Ctx = Ctx(h: seq<HNode>, amt: seq<int>, fx: seq<int>, flag: seq<bool>, node: seq<int>, ef: bool)

function AtI(s: seq<int>, i: int): int { if 0 <= i < |s| then s[i] else 0 }
function AtB(s: seq<bool>, i: int): bool { if 0 <= i < |s| then s[i] else false }

predicate kept(flag: bool, exclude_flagged: bool)
{
  !(exclude_flagged && flag)
}

function keptCountFrom(flag: seq<bool>, ef: bool, i: int): int
  requires 0 <= i <= |flag|
  decreases |flag| - i
{
  if i == |flag| then 0
  else (if kept(flag[i], ef) then 1 else 0) + keptCountFrom(flag, ef, i + 1)
}

function keptCount(flag: seq<bool>, ef: bool): int
{
  if 0 <= |flag| then keptCountFrom(flag, ef, 0) else 0
}

// Hierarchy lookups.
function LastIdx(h: seq<HNode>, id: int, i: int): int
  requires 0 <= i <= |h|
  decreases i
{
  if i <= 0 then -1
  else if h[i - 1].id == id then i - 1
  else LastIdx(h, id, i - 1)
}

function HasNode(h: seq<HNode>, id: int): bool
{
  LastIdx(h, id, |h|) >= 0
}

function ParentOf(h: seq<HNode>, id: int): int
{
  var i := LastIdx(h, id, |h|);
  if i < 0 || i >= |h| then -1 else h[i].parent
}

function ExistsBefore(h: seq<HNode>, i: int, id: int): bool
{
  exists j | 0 <= j < i && j < |h| :: h[j].id == id
}

// Distinct declared node ids in first-occurrence order.
function DistinctIds(h: seq<HNode>, i: int, fuel: nat): seq<int>
  decreases fuel
{
  if fuel == 0 || i < 0 || i >= |h| then []
  else if ExistsBefore(h, i, h[i].id) then DistinctIds(h, i + 1, fuel - 1)
  else [h[i].id] + DistinctIds(h, i + 1, fuel - 1)
}

// Ancestors reached from parent token p, stopping at a null/absent parent, a
// parent that is not a node, or a token already seen.
function Ancestors(h: seq<HNode>, p: int, seen: seq<int>, fuel: nat): seq<int>
  decreases fuel
{
  if fuel == 0 || p <= 0 || !HasNode(h, p) || p in seen then []
  else [p] + Ancestors(h, ParentOf(h, p), [p] + seen, fuel - 1)
}

// Sum of converted kept lines whose node token equals t.
function LeafSum(c: Ctx, t: int, i: int, fuel: nat): int
  decreases fuel
{
  if fuel == 0 then 0
  else
    (if i < |c.amt| && kept(AtB(c.flag, i), c.ef) && AtI(c.node, i) == t
     then mulFixed(AtI(c.amt, i), AtI(c.fx, i)) else 0)
    + LeafSum(c, t, i + 1, fuel - 1)
}

// Sum of converted kept lines whose node token is not a declared node id.
function UnmappedSum(c: Ctx, i: int, fuel: nat): int
  decreases fuel
{
  if fuel == 0 then 0
  else
    (if i < |c.amt| && kept(AtB(c.flag, i), c.ef) && !HasNode(c.h, AtI(c.node, i))
     then mulFixed(AtI(c.amt, i), AtI(c.fx, i)) else 0)
    + UnmappedSum(c, i + 1, fuel - 1)
}

function Own(c: Ctx, t: int): int
{
  if t == 0 then UnmappedSum(c, 0, |c.amt|)
  else LeafSum(c, t, 0, |c.amt|)
}

// Contributions of other nodes' own totals to the ancestors of t.
function RollAdd(c: Ctx, ids: seq<int>, t: int, j: int, fuel: nat): int
  decreases fuel
{
  if fuel == 0 then 0
  else if 0 <= j < |ids| then
    (if t in Ancestors(c.h, ParentOf(c.h, ids[j]), [ids[j]], |c.h| + 1) then Own(c, ids[j]) else 0)
    + RollAdd(c, ids, t, j + 1, fuel - 1)
  else 0
}

function Rollup(c: Ctx, ids: seq<int>, t: int): int
{
  Own(c, t) + RollAdd(c, ids, t, 0, |ids|)
}

function RootSum(c: Ctx, ids: seq<int>, i: int, fuel: nat): int
  decreases fuel
{
  if fuel == 0 || i < 0 || i >= |c.h| then 0
  else
    (if c.h[i].parent == -1 then Rollup(c, ids, c.h[i].id) else 0)
    + RootSum(c, ids, i + 1, fuel - 1)
}

// Recomputed total: every entry whose parent is null is a root, wherever it
// stands in the list, plus the UNMAPPED leaf total.
function Recomputed(c: Ctx): int
{
  var ids := DistinctIds(c.h, 0, |c.h|);
  RootSum(c, ids, 0, |c.h|) + Own(c, 0)
}

function RowsFrom(c: Ctx, ids: seq<int>, k: int, fuel: nat, places: int, mode_code: int): seq<BRow>
  decreases fuel
{
  if fuel == 0 || k < 0 || k >= |ids| then []
  else
    var t := ids[k];
    var v := Rollup(c, ids, t);
    [BRow(t, LastIdx(c.h, t, |c.h|), v, contribPct(v, Recomputed(c), places, mode_code))]
    + RowsFrom(c, ids, k + 1, fuel - 1, places, mode_code)
}

// Stable insertion sort by |value| descending.
function InsertRow(r: BRow, s: seq<BRow>): seq<BRow>
  decreases |s|
{
  if |s| == 0 then [r]
  else if absInt(r.value) >= absInt(s[0].value) then [r] + s
  else [s[0]] + InsertRow(r, s[1..])
}

function SortRows(s: seq<BRow>): seq<BRow>
  decreases |s|
{
  if |s| == 0 then [] else InsertRow(s[0], SortRows(s[1..]))
}

// Contribution breakdown: one row per declared node id (first-occurrence
// order) plus UNMAPPED when its leaf total is nonzero, stably sorted by
// |value| descending. meta_idx is the last hierarchy entry with that id.
function AllRows(c: Ctx, places: int, mode_code: int): seq<BRow>
{
  var ids := DistinctIds(c.h, 0, |c.h|);
  SortRows(RowsFrom(c, ids, 0, |ids|, places, mode_code)
    + (if Own(c, 0) != 0 then [BRow(0, -1, Own(c, 0), contribPct(Own(c, 0), Recomputed(c), places, mode_code))] else []))
}

// Netting set sums. netset[i] is the group index of line i.
function setTotalFrom(amt: seq<int>, fx: seq<int>, flag: seq<bool>, ef: bool, netset: seq<int>, k: int, i: int, fuel: nat): int
  decreases fuel
{
  if fuel == 0 then 0
  else
    (if i < |amt| && kept(AtB(flag, i), ef) && AtI(netset, i) == k then mulFixed(AtI(amt, i), AtI(fx, i)) else 0)
    + setTotalFrom(amt, fx, flag, ef, netset, k, i + 1, fuel - 1)
}

function grossSetFrom(amt: seq<int>, fx: seq<int>, flag: seq<bool>, ef: bool, netset: seq<int>, k: int, i: int, fuel: nat): int
  decreases fuel
{
  if fuel == 0 then 0
  else
    (if i < |amt| && kept(AtB(flag, i), ef) && AtI(netset, i) == k then absInt(mulFixed(AtI(amt, i), AtI(fx, i))) else 0)
    + grossSetFrom(amt, fx, flag, ef, netset, k, i + 1, fuel - 1)
}

function netSetsFrom(amt: seq<int>, fx: seq<int>, flag: seq<bool>, ef: bool, netset: seq<int>, num_sets: int, k: int, fuel: nat): seq<int>
  decreases fuel
{
  if fuel == 0 || k >= num_sets then []
  else [setTotalFrom(amt, fx, flag, ef, netset, k, 0, |amt|)]
       + netSetsFrom(amt, fx, flag, ef, netset, num_sets, k + 1, fuel - 1)
}

function grossSetsFrom(amt: seq<int>, fx: seq<int>, flag: seq<bool>, ef: bool, netset: seq<int>, num_sets: int, k: int, fuel: nat): seq<int>
  decreases fuel
{
  if fuel == 0 || k >= num_sets then []
  else [grossSetFrom(amt, fx, flag, ef, netset, k, 0, |amt|)]
       + grossSetsFrom(amt, fx, flag, ef, netset, num_sets, k + 1, fuel - 1)
}

function MkH(ids: seq<int>, pars: seq<int>, i: int, fuel: nat): seq<HNode>
  decreases fuel
{
  if fuel == 0 || i < 0 || i >= |ids| || i >= |pars| then []
  else [HNode(ids[i], pars[i])] + MkH(ids, pars, i + 1, fuel - 1)
}

predicate InputsOk(ids: seq<int>, pars: seq<int>, amt: seq<int>, fx: seq<int>, flag: seq<bool>, node: seq<int>, netset: seq<int>, num_sets: int, places: int)
{
  |ids| == |pars| && |amt| == |fx| && |fx| == |flag| && |flag| == |node| && |node| == |netset| &&
  validPlaces(places) && num_sets >= 0 &&
  (forall i :: 0 <= i < |ids| ==> ids[i] >= 1 && pars[i] != 0) &&
  (forall i :: 0 <= i < |amt| ==> node[i] >= 0)
}

datatype Out = Out(
  lines_included: int,
  lines_excluded: int,
  recomputed: int,
  delta: int,
  delta_pct: OptInt,
  rows: seq<BRow>,
  net_sets: seq<int>,
  gross_sets: seq<int>,
  netting_applied: bool,
  reported: int,
  not_proven: seq<ProvenItem>,
  fence: seq<char>
)

method TwinCompute(
  ids: seq<int>,
  pars: seq<int>,
  amt: seq<int>,
  fx: seq<int>,
  flag: seq<bool>,
  node: seq<int>,
  netset: seq<int>,
  num_sets: int,
  exclude_flagged: bool,
  netting_enabled: bool,
  reported: int,
  places: int,
  mode_code: int
) returns (o: Out)
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.lines_included == keptCount(flag, exclude_flagged) else o.lines_included == 0
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.lines_excluded == |flag| - keptCount(flag, exclude_flagged) else o.lines_excluded == 0
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.recomputed == Recomputed(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged)) else o.recomputed == 0
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.delta == Recomputed(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged)) - reported else o.delta == 0
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.delta_pct == (if reported == 0 then NoInt else HasInt(roundFixed(divFixed(mulFixed(Recomputed(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged)) - reported, 100 * SCALE), reported), places, mode_code))) else o.delta_pct == NoInt
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.rows == AllRows(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged), places, mode_code) else o.rows == []
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.net_sets == netSetsFrom(amt, fx, flag, exclude_flagged, netset, num_sets, 0, num_sets) else o.net_sets == []
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.gross_sets == grossSetsFrom(amt, fx, flag, exclude_flagged, netset, num_sets, 0, num_sets) else o.gross_sets == []
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.netting_applied == netting_enabled else o.netting_applied == false
  ensures if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) then o.reported == reported else o.reported == 0
  ensures o.not_proven == NotProvenList()
  ensures o.fence == FENCE
{
  if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places) {
    var h := MkH(ids, pars, 0, |ids|);
    var c := Ctx(h, amt, fx, flag, node, exclude_flagged);
    var incl := keptCount(flag, exclude_flagged);
    var rec := Recomputed(c);
    var dlt := rec - reported;
    var pct: OptInt :=
      if reported == 0 then NoInt
      else HasInt(roundFixed(divFixed(mulFixed(dlt, 100 * SCALE), reported), places, mode_code));
    var rs := AllRows(c, places, mode_code);
    var ns := netSetsFrom(amt, fx, flag, exclude_flagged, netset, num_sets, 0, num_sets);
    var gs := grossSetsFrom(amt, fx, flag, exclude_flagged, netset, num_sets, 0, num_sets);
    o := Out(incl, |flag| - incl, rec, dlt, pct, rs, ns, gs, netting_enabled, reported, NotProvenList(), FENCE);
  } else {
    o := Out(0, 0, 0, 0, NoInt, [], [], [], false, 0, NotProvenList(), FENCE);
  }
}

method TwinComputeFull(
  ids: seq<int>,
  pars: seq<int>,
  amt: seq<int>,
  fx: seq<int>,
  flag: seq<bool>,
  node: seq<int>,
  netset: seq<int>,
  num_sets: int,
  exclude_flagged: bool,
  netting_enabled: bool,
  reported: int,
  places: int,
  mode_code: int
) returns (o: Out)
{
  o := TwinCompute(ids, pars, amt, fx, flag, node, netset, num_sets, exclude_flagged, netting_enabled, reported, places, mode_code);
}

method AssertSpec(
  ids: seq<int>,
  pars: seq<int>,
  amt: seq<int>,
  fx: seq<int>,
  flag: seq<bool>,
  node: seq<int>,
  netset: seq<int>,
  num_sets: int,
  exclude_flagged: bool,
  netting_enabled: bool,
  reported: int,
  places: int,
  mode_code: int
)
{
  hide *;
  reveal InputsOk;
  var o := TwinCompute(ids, pars, amt, fx, flag, node, netset, num_sets, exclude_flagged, netting_enabled, reported, places, mode_code);
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.lines_included == keptCount(flag, exclude_flagged)
    else o.lines_included == 0;
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.lines_excluded == |flag| - keptCount(flag, exclude_flagged)
    else o.lines_excluded == 0;
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.recomputed == Recomputed(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged))
    else o.recomputed == 0;
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.delta == Recomputed(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged)) - reported
    else o.delta == 0;
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.delta_pct == (if reported == 0 then NoInt
      else HasInt(roundFixed(divFixed(mulFixed(Recomputed(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged)) - reported, 100 * SCALE), reported), places, mode_code)))
    else o.delta_pct == NoInt;
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.rows == AllRows(Ctx(MkH(ids, pars, 0, |ids|), amt, fx, flag, node, exclude_flagged), places, mode_code)
    else o.rows == [];
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.net_sets == netSetsFrom(amt, fx, flag, exclude_flagged, netset, num_sets, 0, num_sets)
    else o.net_sets == [];
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.gross_sets == grossSetsFrom(amt, fx, flag, exclude_flagged, netset, num_sets, 0, num_sets)
    else o.gross_sets == [];
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.netting_applied == netting_enabled
    else o.netting_applied == false;
  assert if InputsOk(ids, pars, amt, fx, flag, node, netset, num_sets, places)
    then o.reported == reported
    else o.reported == 0;
  assert o.not_proven == NotProvenList();
  assert o.fence == FENCE;
}

// Concrete witness: one root with one child and one UNMAPPED line; the root
// rolls up its own leaf total plus the child's.
lemma ExampleRollup()
{
  var c := Ctx([HNode(1, -1), HNode(2, 1)], [500000000, 300000000], [100000000, 100000000], [false, false], [2, 9], true);
  assert Own(c, 2) == 500000000;
  assert Own(c, 1) == 0;
  assert Own(c, 0) == 300000000;
  assert DistinctIds(c.h, 0, |c.h|) == [1, 2];
  assert Rollup(c, [1, 2], 1) == 500000000;
  assert Recomputed(c) == 800000000;
}

// Concrete witness: every entry with a null parent is a root, and keeps its
// own leaf total only.
lemma ExampleTwoRoots()
{
  var h := [HNode(1, -1), HNode(2, -1)];
  var c := Ctx(h, [100000000, 400000000], [100000000, 100000000], [false, false], [1, 2], true);
  assert DistinctIds(h, 0, 2) == [1, 2];
  assert Rollup(c, [1, 2], 1) == 100000000;
  assert Rollup(c, [1, 2], 2) == 400000000;
  assert Recomputed(c) == 500000000;
}

// Concrete witness: excluded line and half-up rounding at two places.
lemma ExampleFilterAndRound()
{
  reveal Pow10;
  assert keptCount([false, true], true) == 1;
  assert roundFixed(123500000, 2, 0) == 124;
  assert roundFixed(123550000, 2, 1) == 124;
}
