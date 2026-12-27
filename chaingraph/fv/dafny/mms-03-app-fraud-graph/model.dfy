// Dafny model of compute() for mms-03-app-fraud-graph.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// A JSON number comes with its exact value and the text JavaScript writes for it (String(x)).
// The simulation (the kernel's LCG draws and its breadth-first spread) is modelled exactly in integers;
// the averages, the 95th percentile and the rounding to shown decimals are modelled in exact reals.

datatype J = JNull | JBool(b: bool) | JNum(r: real, t: seq<int>) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
// kind: 0 victim, 1 mule, 2 beneficiary, 3 clean. conns are indices into the node list.
datatype Node = Node(id: seq<int>, kind: int, balance: int, conns: seq<int>, seed: bool)
// One path's search state: the generator state, the nodes reached, the queue, the hop count and the detection.
datatype PS = PS(s: int, reached: seq<bool>, queue: seq<int>, hop: int, det: bool, detHop: int)
datatype Path = Path(reached: seq<bool>, loss: int, detHop: int)
datatype Out = Throws
  | Err(verdict: seq<int>, error: seq<int>, flags: seq<seq<int>>, guards: seq<seq<int>>)
  | Ok(verdict: seq<int>, meanLoss: real, p95: real, psr: real, hop: real, reach: seq<(seq<int>, real)>, n: real, flags: seq<seq<int>>, guards: seq<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
// pp.field: only an object has the fields; any other value reads every field as absent.
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None }

// String(v): arrays join their elements with "," (null elements become ""), objects are "[object Object]".
function JsText(v: J): seq<int> decreases v, 1 {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => JoinText(a, v)
}
function JoinText(a: seq<J>, ghost parent: J): seq<int> requires parent.JArr? && forall x :: x in a ==> x in parent.a decreases parent, 0, |a| {
  if |a| == 0 then [] else (if |a| == 1 then [] else JoinText(a[..|a| - 1], parent) + [44]) + (assert a[|a| - 1] in parent.a; if a[|a| - 1].JNull? then [] else JsText(a[|a| - 1]))
}
function TypeOf(v: J): seq<int> { if v.JStr? then U("string") else if v.JBool? then U("boolean") else U("object") }

// guardNum: an absent or null value takes the default silently, a number is kept, anything else is named and defaulted.
function NumOr(raw: Opt, d: real): real { if raw.Some? && raw.v.JNum? then raw.v.r else d }
function GuardNote(field: seq<int>, raw: Opt, d: seq<int>): seq<seq<int>> { if raw.None? || raw.v.JNull? || raw.v.JNum? then [] else [field + U("=") + JsText(raw.v) + U(" (") + TypeOf(raw.v) + U(") is not a finite number; defaulted to ") + d] }
opaque function Guards(pp: Opt): seq<seq<int>> { GuardNote(U("n_paths"), Field(pp, U("n_paths")), U("300")) + GuardNote(U("detection_rate"), Field(pp, U("detection_rate")), U("0.2")) + GuardNote(U("psr_threshold"), Field(pp, U("psr_threshold")), U("85000")) + GuardNote(U("seed"), Field(pp, U("seed")), U("42")) }

// TOPOLOGIES[pp.topology ?? 'retail_network'] looks the key up as String(value).
opaque function TopoKey(pp: Opt): seq<int> { var t := Field(pp, U("topology")); if t.None? || t.v.JNull? then U("retail_network") else JsText(t.v) }
const TOPO_NAMES: seq<seq<int>> := [U("retail_network"), U("corporate_sweep"), U("mule_dense")]
// Names that Object.prototype gives every object: the lookup finds a non-topology value and the kernel throws on .nodes.filter.
const PROTO_KEYS: seq<seq<int>> := [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]
const FLAGS4: seq<seq<int>> := [U("UK_PSR_REIMBURSEMENT_ASSESSED"), U("EBA_FRAUD_MONITORING_GUIDELINES"), U("SEPA_INSTANT_SCT_FRAUD_REVIEW"), U("PSD2_TRANSACTION_MONITORING")]
const TWO32: int := 4294967296

opaque function T_RETAIL_NETWORK(): seq<Node> { [
  Node(U("victim_001"), 0, 12500, [4, 8, 9], false),
  Node(U("victim_002"), 0, 8200, [4, 10], false),
  Node(U("victim_003"), 0, 22000, [5, 11, 3], false),
  Node(U("victim_004"), 0, 4500, [2, 12], false),
  Node(U("mule_A"), 1, 500, [6, 13], true),
  Node(U("mule_B"), 1, 300, [7, 14], true),
  Node(U("beneficiary_001"), 2, 0, [], false),
  Node(U("beneficiary_002"), 2, 0, [], false),
  Node(U("clean_001"), 3, 3000, [15], false),
  Node(U("clean_002"), 3, 5500, [], false),
  Node(U("clean_003"), 3, 1200, [16], false),
  Node(U("clean_004"), 3, 9000, [], false),
  Node(U("clean_005"), 3, 2100, [], false),
  Node(U("clean_006"), 3, 4400, [17], false),
  Node(U("clean_007"), 3, 6700, [], false),
  Node(U("clean_008"), 3, 800, [], false),
  Node(U("clean_009"), 3, 1600, [], false),
  Node(U("victim_005"), 0, 15000, [4], false),
  Node(U("victim_006"), 0, 6800, [5, 10], false),
  Node(U("aggregator"), 3, 0, [6, 7], false)] }
opaque function T_CORPORATE_SWEEP(): seq<Node> { [
  Node(U("corp_victim_A"), 0, 180000, [2, 5, 6], false),
  Node(U("corp_victim_B"), 0, 95000, [5, 7], false),
  Node(U("mule_corp"), 1, 1000, [3, 4], true),
  Node(U("beneficiary_corp_1"), 2, 0, [], false),
  Node(U("beneficiary_corp_2"), 2, 0, [], false),
  Node(U("clean_corp_1"), 3, 50000, [8], false),
  Node(U("clean_corp_2"), 3, 30000, [], false),
  Node(U("clean_corp_3"), 3, 120000, [9], false),
  Node(U("clean_corp_4"), 3, 15000, [], false),
  Node(U("clean_corp_5"), 3, 200000, [], false),
  Node(U("treasury"), 0, 500000, [2, 5], false),
  Node(U("correspondent"), 3, 0, [3, 4], false)] }
opaque function T_MULE_DENSE(): seq<Node> { [
  Node(U("victim_D1"), 0, 9000, [5, 6, 14], false),
  Node(U("victim_D2"), 0, 14000, [7, 15], false),
  Node(U("victim_D3"), 0, 6500, [8, 9, 16], false),
  Node(U("victim_D4"), 0, 21000, [5, 17], false),
  Node(U("victim_D5"), 0, 3800, [10, 14], false),
  Node(U("mule_1"), 1, 200, [6, 11], true),
  Node(U("mule_2"), 1, 150, [7, 12], true),
  Node(U("mule_3"), 1, 300, [8, 11], true),
  Node(U("mule_4"), 1, 100, [9, 13], true),
  Node(U("mule_5"), 1, 250, [12, 13], true),
  Node(U("mule_6"), 1, 180, [5, 11], true),
  Node(U("beneficiary_D1"), 2, 0, [], false),
  Node(U("beneficiary_D2"), 2, 0, [], false),
  Node(U("beneficiary_D3"), 2, 0, [], false),
  Node(U("clean_D1"), 3, 4500, [18], false),
  Node(U("clean_D2"), 3, 7200, [], false),
  Node(U("clean_D3"), 3, 2100, [], false),
  Node(U("clean_D4"), 3, 8800, [], false),
  Node(U("clean_D5"), 3, 3300, [3], false),
  Node(U("victim_D6"), 0, 17500, [6, 10], false),
  Node(U("victim_D7"), 0, 5100, [7, 8], false),
  Node(U("victim_D8"), 0, 11200, [9], false),
  Node(U("victim_D9"), 0, 3600, [5, 15], false),
  Node(U("victim_D10"), 0, 8900, [10, 16], false),
  Node(U("aggregator_D"), 3, 0, [11, 12, 13], false)] }

opaque function TopoOf(pp: Opt): (t: seq<Node>) ensures t == T_RETAIL_NETWORK() || t == T_CORPORATE_SWEEP() || t == T_MULE_DENSE() { var k := TopoKey(pp); if k == U("corporate_sweep") then T_CORPORATE_SWEEP() else if k == U("mule_dense") then T_MULE_DENSE() else T_RETAIL_NETWORK() }
predicate WF(t: seq<Node>) { forall i, j :: 0 <= i < |t| && 0 <= j < |t[i].conns| ==> 0 <= t[i].conns[j] < |t| }
// nodes.filter(n => n.is_seed), as node indices in node order.
function SeedsOf(t: seq<Node>): seq<int> decreases |t| { if |t| == 0 then [] else SeedsOf(t[..|t| - 1]) + (if t[|t| - 1].seed then [|t| - 1] else []) }
lemma SeedsOfRange(t: seq<Node>) ensures forall k :: 0 <= k < |SeedsOf(t)| ==> 0 <= SeedsOf(t)[k] < |t| decreases |t| { if |t| > 0 { SeedsOfRange(t[..|t| - 1]); } }

// ---- Specification of one path, in exact integers ----
// makeLCG: s = (imul(1664525, s) + 1013904223) >>> 0, and each draw is s / 2^32.
function SNext(s: int): int { (1664525 * s + 1013904223) % TWO32 }
// x >>> 0 for a finite number: truncate toward zero, then take it modulo 2^32.
function SUint32(x: real): int { (if x >= 0.0 then x.Floor else -((-x).Floor)) % TWO32 }
predicate Valid(t: seq<Node>, st: PS) { |st.reached| == |t| && forall k :: 0 <= k < |st.queue| ==> 0 <= st.queue[k] < |t| }
// The for-loop over one node's connections: skip reached nodes; otherwise draw, stop on detection, else reach and enqueue.
function SConn(t: seq<Node>, rate: real, cs: seq<int>, st: PS): (r: PS) requires Valid(t, st) && forall k :: 0 <= k < |cs| ==> 0 <= cs[k] < |t| ensures Valid(t, r) decreases |cs| {
  if |cs| == 0 then st
  else if st.reached[cs[0]] then SConn(t, rate, cs[1..], st)
  else if (SNext(st.s) as real) / (TWO32 as real) < rate then st.(s := SNext(st.s), det := true, detHop := st.hop)
  else SConn(t, rate, cs[1..], st.(s := SNext(st.s), reached := st.reached[cs[0] := true], queue := st.queue + [cs[0]]))
}
// The while-loop: take the next queued node, count the hop, scan its connections; at most |t| + 1 rounds
// (each node enters the queue at most once).
function SBfs(t: seq<Node>, rate: real, st: PS, fuel: nat): (r: PS) requires WF(t) && Valid(t, st) ensures Valid(t, r) decreases fuel {
  if fuel == 0 || |st.queue| == 0 || st.det then st
  else SBfs(t, rate, SConn(t, rate, t[st.queue[0]].conns, st.(queue := st.queue[1..], hop := st.hop + 1)), fuel - 1)
}
function SLossUpTo(t: seq<Node>, reached: seq<bool>, k: nat): int requires k <= |t| && |reached| == |t| decreases k {
  if k == 0 then 0 else SLossUpTo(t, reached, k - 1) + (if reached[k - 1] && (t[k - 1].kind == 0 || t[k - 1].kind == 3) && t[k - 1].balance > 0 then t[k - 1].balance else 0)
}
function SeedOf(t: seq<Node>, s1: int): int requires |SeedsOf(t)| > 0 && 0 <= s1 < TWO32 { IdxRange(s1, |SeedsOf(t)|); SeedsOf(t)[((s1 as real) / (TWO32 as real) * (|SeedsOf(t)| as real)).Floor] }
function SStart(t: seq<Node>, s0: int): PS requires |SeedsOf(t)| > 0 { PS(SNext(s0), seq(|t|, i requires 0 <= i < |t| => i == SeedOf(t, SNext(s0))), [SeedOf(t, SNext(s0))], 0, false, 0) }
lemma IdxRange(s1: int, k: int) requires 0 <= s1 < TWO32 && 0 < k ensures 0 <= ((s1 as real) / (TWO32 as real) * (k as real)).Floor < k {
  var x := (s1 as real) / (TWO32 as real); assert 0.0 <= x < 1.0; assert 0.0 <= x * (k as real) < k as real;
}
function SPath(t: seq<Node>, rate: real, s0: int): Path requires WF(t) && |SeedsOf(t)| > 0 && 0 <= s0 < TWO32 {
  SeedStartOK(t, s0); var st := SBfs(t, rate, SStart(t, s0), |t| + 1); Path(st.reached, SLossUpTo(t, st.reached, |t|), st.detHop)
}
lemma SeedStartOK(t: seq<Node>, s0: int) requires |SeedsOf(t)| > 0 ensures Valid(t, SStart(t, s0)) {
  SeedsOfRange(t); IdxRange(SNext(s0), |SeedsOf(t)|);
  var idx := ((SNext(s0) as real) / (TWO32 as real) * (|SeedsOf(t)| as real)).Floor;
  assert SeedOf(t, SNext(s0)) == SeedsOf(t)[idx];
  assert 0 <= SeedsOf(t)[idx] < |t|;
}

// ---- Specification of the paths: path p starts from (p * 7919 + seed) >>> 0 ----
datatype Args = Args(t: seq<Node>, rate: real, seed: real, thr: real, P: nat)
predicate AOK(a: Args) { WF(a.t) && |SeedsOf(a.t)| > 0 }
opaque function PathAt(a: Args, p: nat): Path requires AOK(a) { SPath(a.t, a.rate, SUint32(p as real * 7919.0 + a.seed)) }
opaque function SReach(a: Args, i: int, P: nat): int requires AOK(a) decreases P { if P == 0 then 0 else SReach(a, i, P - 1) + (if 0 <= i < |PathAt(a, P - 1).reached| && PathAt(a, P - 1).reached[i] then 1 else 0) }
opaque function SLossSum(a: Args, P: nat): int requires AOK(a) decreases P { if P == 0 then 0 else SLossSum(a, P - 1) + PathAt(a, P - 1).loss }
opaque function SPsr(a: Args, P: nat): int requires AOK(a) decreases P { if P == 0 then 0 else SPsr(a, P - 1) + (if PathAt(a, P - 1).loss as real > a.thr then 1 else 0) }
opaque function SDetC(a: Args, P: nat): int requires AOK(a) decreases P { if P == 0 then 0 else SDetC(a, P - 1) + (if PathAt(a, P - 1).detHop > 0 then 1 else 0) }
opaque function SDetS(a: Args, P: nat): int requires AOK(a) decreases P { if P == 0 then 0 else SDetS(a, P - 1) + (if PathAt(a, P - 1).detHop > 0 then PathAt(a, P - 1).detHop else 0) }
opaque function SLosses(a: Args): seq<int> requires AOK(a) { seq(a.P, p requires 0 <= p < a.P => PathAt(a, p).loss) }

// ---- Specification of the summary ----
predicate Sorted(s: seq<int>) { forall i, j :: 0 <= i < j < |s| ==> s[i] <= s[j] }
function SInsert(x: int, s: seq<int>): seq<int> decreases |s| { if |s| == 0 || x <= s[0] then [x] + s else [s[0]] + SInsert(x, s[1..]) }
opaque function SSort(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else SInsert(s[|s| - 1], SSort(s[..|s| - 1])) }
function Ceil(x: real): int { -((-x).Floor) }
// quantile(sorted, 0.95): linear interpolation between ranks floor and ceil of (n - 1) * 0.95.
opaque function SQuantile(s: seq<int>): real { if |s| == 0 then 0.0 else var pos := ((|s| - 1) as real) * (95.0 / 100.0); if 0 <= pos.Floor <= Ceil(pos) < |s| then (s[pos.Floor] as real) + ((s[Ceil(pos)] - s[pos.Floor]) as real) * (pos - (pos.Floor as real)) else 0.0 }
// +x.toFixed(d) for x >= 0: the nearest multiple of 10^-d, a tie going up.
opaque function R(x: real, scale: real): real requires scale > 0.0 { ((x * scale + 1.0 / 2.0).Floor as real) / scale }
function Min(a: real, b: real): real { if a <= b then a else b }
function Max(a: real, b: real): real { if a >= b then a else b }
opaque function NOf(pp: Opt): (n: real) ensures 10.0 <= n <= 2000.0 { Min(Max(NumOr(Field(pp, U("n_paths")), 300.0), 10.0), 2000.0) }
opaque function ArgsOf(pp: Opt): (a: Args) ensures AOK(a) { TopoWF(); Args(TopoOf(pp), NumOr(Field(pp, U("detection_rate")), 2.0 / 10.0), NumOr(Field(pp, U("seed")), 42.0), NumOr(Field(pp, U("psr_threshold")), 85000.0), if Ceil(NOf(pp)) >= 0 then Ceil(NOf(pp)) else 0) }
lemma TopoWF() ensures WF(T_RETAIL_NETWORK()) && WF(T_CORPORATE_SWEEP()) && WF(T_MULE_DENSE()) ensures |SeedsOf(T_RETAIL_NETWORK())| > 0 && |SeedsOf(T_CORPORATE_SWEEP())| > 0 && |SeedsOf(T_MULE_DENSE())| > 0 {
  reveal T_RETAIL_NETWORK(), T_CORPORATE_SWEEP(), T_MULE_DENSE();
  SeedIn(T_RETAIL_NETWORK(), 4); SeedIn(T_CORPORATE_SWEEP(), 2); SeedIn(T_MULE_DENSE(), 5);
}
lemma SeedIn(t: seq<Node>, i: int) requires 0 <= i < |t| && t[i].seed ensures |SeedsOf(t)| > 0 decreases |t| {
  if i < |t| - 1 { assert t[..|t| - 1][i] == t[i]; SeedIn(t[..|t| - 1], i); }
}

// ---- The model's computation ----
// x < rate exactly when x < ceil(rate) for an integer x; the draw s / 2^32 is below rate exactly when s < ceil(rate * 2^32).
lemma DrawBelow(s: int, rate: real, thr: int) requires thr == Ceil(rate * (TWO32 as real)) ensures ((s as real) / (TWO32 as real) < rate) == (s < thr) {
  var x := rate * (TWO32 as real); assert (s as real) / (TWO32 as real) < rate <==> (s as real) < x;
  assert ((-x).Floor as real) <= -x < ((-x).Floor as real) + 1.0;
}
lemma SeedIndex(s: int, k: int) requires 0 <= s && 0 < k ensures ((s as real) / (TWO32 as real) * (k as real)).Floor == (s * k) / TWO32 {
  var q := (s * k) / TWO32; var r := (s * k) % TWO32; assert s * k == q * TWO32 + r && 0 <= r < TWO32;
  assert (s as real) / (TWO32 as real) * (k as real) == (q as real) + (r as real) / (TWO32 as real);
}

method PathImpl(t: seq<Node>, rate: real, thr: int, seeds: seq<int>, s0: int) returns (r: Path)
  requires WF(t) && |SeedsOf(t)| > 0 && seeds == SeedsOf(t) && 0 <= s0 < TWO32 && thr == Ceil(rate * (TWO32 as real))
  ensures r == SPath(t, rate, s0)
{
  SeedStartOK(t, s0); SeedsOfRange(t);
  var s := (1664525 * s0 + 1013904223) % 4294967296;
  SeedIndex(s, |seeds|); IdxRange(s, |seeds|);
  var seed := seeds[(s * |seeds|) / 4294967296];
  var reached := seq(|t|, i requires 0 <= i < |t| => i == seed);
  var queue := [seed];
  var hop, det, detHop := 0, false, 0;
  var fuel: nat := |t| + 1;
  assert PS(s, reached, queue, hop, det, detHop) == SStart(t, s0);
  while fuel > 0 && |queue| > 0 && !det
    invariant Valid(t, PS(s, reached, queue, hop, det, detHop))
    invariant SBfs(t, rate, PS(s, reached, queue, hop, det, detHop), fuel) == SBfs(t, rate, SStart(t, s0), |t| + 1)
    decreases fuel
  {
    var cur := queue[0];
    queue := queue[1..];
    hop := hop + 1;
    var cs := t[cur].conns;
    ghost var st0 := PS(s, reached, queue, hop, det, detHop);
    var j := 0;
    while j < |cs| && !det
      invariant 0 <= j <= |cs| && Valid(t, PS(s, reached, queue, hop, det, detHop))
      invariant det ==> PS(s, reached, queue, hop, det, detHop) == SConn(t, rate, cs, st0)
      invariant !det ==> SConn(t, rate, cs[j..], PS(s, reached, queue, hop, det, detHop)) == SConn(t, rate, cs, st0)
    {
      var c := cs[j];
      assert cs[j..] == [c] + cs[j + 1..];
      if !reached[c] {
        DrawBelow((1664525 * s + 1013904223) % 4294967296, rate, thr);
        s := (1664525 * s + 1013904223) % 4294967296;
        if s < thr { det := true; detHop := hop; }
        else { reached := reached[c := true]; queue := queue + [c]; }
      }
      j := j + 1;
    }
    fuel := fuel - 1;
  }
  var loss := 0;
  var i := 0;
  while i < |t| invariant 0 <= i <= |t| && loss == SLossUpTo(t, reached, i) {
    if reached[i] && (t[i].kind == 0 || t[i].kind == 3) && t[i].balance > 0 { loss := loss + t[i].balance; }
    i := i + 1;
  }
  r := Path(reached, loss, detHop);
}

method Simulate(a: Args, thr: int) returns (counts: seq<int>, losses: seq<int>, lossSum: int, psrC: int, detC: int, detS: int)
  requires AOK(a) && thr == Ceil(a.rate * (TWO32 as real))
  ensures |counts| == |a.t| && forall i :: 0 <= i < |a.t| ==> counts[i] == SReach(a, i, a.P)
  ensures losses == SLosses(a) && lossSum == SLossSum(a, a.P) && psrC == SPsr(a, a.P) && detC == SDetC(a, a.P) && detS == SDetS(a, a.P)
{
  reveal PathAt(), SReach(), SLossSum(), SPsr(), SDetC(), SDetS(), SLosses();
  var seeds := SeedsOf(a.t);
  counts := seq(|a.t|, i => 0);
  losses := [];
  lossSum, psrC, detC, detS := 0, 0, 0, 0;
  var p := 0;
  while p < a.P
    invariant 0 <= p <= a.P && |counts| == |a.t| && forall i :: 0 <= i < |a.t| ==> counts[i] == SReach(a, i, p)
    invariant losses == seq(p, k requires 0 <= k < p => PathAt(a, k).loss)
    invariant lossSum == SLossSum(a, p) && psrC == SPsr(a, p) && detC == SDetC(a, p) && detS == SDetS(a, p)
  {
    var x := p as real * 7919.0 + a.seed;
    var tr := if x >= 0.0 then x.Floor else -((-x).Floor);
    var r := PathImpl(a.t, a.rate, thr, seeds, tr % 4294967296);
    assert r == PathAt(a, p);
    counts := seq(|a.t|, i requires 0 <= i < |a.t| => counts[i] + (if r.reached[i] then 1 else 0));
    losses := losses + [r.loss];
    lossSum := lossSum + r.loss;
    if r.loss as real > a.thr { psrC := psrC + 1; }
    if r.detHop > 0 { detC := detC + 1; detS := detS + r.detHop; }
    p := p + 1;
  }
}

// Merge sort.
function Merge(x: seq<int>, y: seq<int>): seq<int> decreases |x| + |y| {
  if |x| == 0 then y else if |y| == 0 then x else if x[0] <= y[0] then [x[0]] + Merge(x[1..], y) else [y[0]] + Merge(x, y[1..])
}
function MSort(s: seq<int>): seq<int> decreases |s| {
  if |s| <= 1 then s else Merge(MSort(s[..|s| / 2]), MSort(s[|s| / 2..]))
}
method {:isolate_assertions} Summary(pp: Opt, n: real, t: seq<Node>, guards: seq<seq<int>>) returns (o: Out)
  requires n == NOf(pp) && t == TopoOf(pp) && guards == Guards(pp)
  ensures o.Ok?
  ensures o.guards == Guards(pp)
  ensures o.n == NOf(pp)
  ensures o.verdict == (if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 2.0 then U("CRITICAL") else if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 5.0 then U("HIGH") else U("CONTAINED"))
  ensures o.flags == FLAGS4 + [if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 2.0 then U("PSR_BREACH_LIKELY") else U("PSR_BREACH_UNLIKELY")]
  ensures o.meanLoss == R((SLossSum(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp), 100.0)
  ensures o.p95 == R(SQuantile(SSort(SLosses(ArgsOf(pp)))), 100.0)
  ensures o.psr == R((SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp), 10000.0)
  ensures o.hop == R(if SDetC(ArgsOf(pp), ArgsOf(pp).P) > 0 then (SDetS(ArgsOf(pp), ArgsOf(pp).P) as real) / (SDetC(ArgsOf(pp), ArgsOf(pp).P) as real) else 0.0, 100.0)
  ensures |o.reach| == |TopoOf(pp)| && forall i :: 0 <= i < |o.reach| ==> o.reach[i] == (TopoOf(pp)[i].id, R((SReach(ArgsOf(pp), i, ArgsOf(pp).P) as real) / NOf(pp), 10000.0))
{
  var rate := NumOr(Field(pp, U("detection_rate")), 0.2);
  var seed := NumOr(Field(pp, U("seed")), 42.0);
  var thrP := NumOr(Field(pp, U("psr_threshold")), 85000.0);
  var P := -((-n).Floor);
  var a := Args(t, rate, seed, thrP, P);
  reveal ArgsOf();
  assert a == ArgsOf(pp);
  var counts, losses, lossSum, psrC, detC, detS := Simulate(a, -((-(rate * 4294967296.0)).Floor));
  var sorted := MSort(losses);
  SortEq(losses);
  var q := SQuantile(sorted);
  assert sorted == SSort(SLosses(ArgsOf(pp)));
  var psr := (psrC as real) / n;
  o := Ok(if psr >= 0.5 then U("CRITICAL") else if psr >= 0.2 then U("HIGH") else U("CONTAINED"), R((lossSum as real) / n, 100.0), R(q, 100.0), R(psr, 10000.0),
    R(if detC > 0 then (detS as real) / (detC as real) else 0.0, 100.0), seq(|t|, i requires 0 <= i < |t| => (t[i].id, R((counts[i] as real) / n, 10000.0))), n,
    FLAGS4 + [if psr >= 0.5 then U("PSR_BREACH_LIKELY") else U("PSR_BREACH_UNLIKELY")], guards);
}


method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Throws? <==> pp.None? || pp.v.JNull? || TopoKey(pp) in PROTO_KEYS
  ensures o.Err? <==> !o.Throws? && TopoKey(pp) !in TOPO_NAMES
  ensures o.Err? ==> o == Err(U("ERROR"), U("Unknown topology: ") + TopoKey(pp), [U("INVALID_TOPOLOGY")], Guards(pp))
  ensures o.Ok? ==> o.guards == Guards(pp)
  ensures o.Ok? ==> o.n == NOf(pp)
  ensures o.Ok? ==> o.verdict == (if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 2.0 then U("CRITICAL") else if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 5.0 then U("HIGH") else U("CONTAINED"))
  ensures o.Ok? ==> o.flags == FLAGS4 + [if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 2.0 then U("PSR_BREACH_LIKELY") else U("PSR_BREACH_UNLIKELY")]
  ensures o.Ok? ==> o.meanLoss == R((SLossSum(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp), 100.0)
  ensures o.Ok? ==> o.p95 == R(SQuantile(SSort(SLosses(ArgsOf(pp)))), 100.0)
  ensures o.Ok? ==> o.psr == R((SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp), 10000.0)
  ensures o.Ok? ==> o.hop == R(if SDetC(ArgsOf(pp), ArgsOf(pp).P) > 0 then (SDetS(ArgsOf(pp), ArgsOf(pp).P) as real) / (SDetC(ArgsOf(pp), ArgsOf(pp).P) as real) else 0.0, 100.0)
  ensures o.Ok? ==> |o.reach| == |TopoOf(pp)| && forall i :: 0 <= i < |o.reach| ==> o.reach[i] == (TopoOf(pp)[i].id, R((SReach(ArgsOf(pp), i, ArgsOf(pp).P) as real) / NOf(pp), 10000.0))
{
  reveal NOf(), TopoOf();
  if pp.None? || pp.v.JNull? { return Throws; }
  var guards := Guards(pp);
  var nRaw := NumOr(Field(pp, U("n_paths")), 300.0);
  var n := if nRaw < 10.0 then 10.0 else nRaw;
  n := if n > 2000.0 then 2000.0 else n;
  var key := TopoKey(pp);
  if key in PROTO_KEYS { return Throws; }
  if key !in TOPO_NAMES { return Err(U("ERROR"), U("Unknown topology: ") + key, [U("INVALID_TOPOLOGY")], guards); }
  var t := if key == U("corporate_sweep") then T_CORPORATE_SWEEP() else if key == U("mule_dense") then T_MULE_DENSE() else T_RETAIL_NETWORK();
  o := Summary(pp, n, t, guards);
}

method TwinComputeFull(pp: Opt) returns (o: Out) { o := TwinCompute(pp); }

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.Throws? <==> pp.None? || pp.v.JNull? || TopoKey(pp) in PROTO_KEYS;
  assert o.Err? <==> !o.Throws? && TopoKey(pp) !in TOPO_NAMES;
  assert o.Err? ==> o == Err(U("ERROR"), U("Unknown topology: ") + TopoKey(pp), [U("INVALID_TOPOLOGY")], Guards(pp));
  assert o.Ok? ==> o.guards == Guards(pp);
  assert o.Ok? ==> o.n == NOf(pp);
  assert o.Ok? ==> o.verdict == (if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 2.0 then U("CRITICAL") else if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 5.0 then U("HIGH") else U("CONTAINED"));
  assert o.Ok? ==> o.flags == FLAGS4 + [if (SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp) >= 1.0 / 2.0 then U("PSR_BREACH_LIKELY") else U("PSR_BREACH_UNLIKELY")];
  assert o.Ok? ==> o.meanLoss == R((SLossSum(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp), 100.0);
  assert o.Ok? ==> o.p95 == R(SQuantile(SSort(SLosses(ArgsOf(pp)))), 100.0);
  assert o.Ok? ==> o.psr == R((SPsr(ArgsOf(pp), ArgsOf(pp).P) as real) / NOf(pp), 10000.0);
  assert o.Ok? ==> o.hop == R(if SDetC(ArgsOf(pp), ArgsOf(pp).P) > 0 then (SDetS(ArgsOf(pp), ArgsOf(pp).P) as real) / (SDetC(ArgsOf(pp), ArgsOf(pp).P) as real) else 0.0, 100.0);
  assert o.Ok? ==> |o.reach| == |TopoOf(pp)| && forall i :: 0 <= i < |o.reach| ==> o.reach[i] == (TopoOf(pp)[i].id, R((SReach(ArgsOf(pp), i, ArgsOf(pp).P) as real) / NOf(pp), 10000.0));
}

// ---- Sorting lemmas: the merge sort and the specification's insertion sort give the same sequence ----
lemma MergeOK(x: seq<int>, y: seq<int>) requires Sorted(x) && Sorted(y)
  ensures Sorted(Merge(x, y)) && multiset(Merge(x, y)) == multiset(x) + multiset(y)
  ensures |Merge(x, y)| > 0 ==> Merge(x, y)[0] == (if |x| == 0 then y[0] else if |y| == 0 then x[0] else if x[0] <= y[0] then x[0] else y[0])
  decreases |x| + |y|
{
  if |x| > 0 && |y| > 0 {
    if x[0] <= y[0] { MergeOK(x[1..], y); assert x == [x[0]] + x[1..]; }
    else { MergeOK(x, y[1..]); assert y == [y[0]] + y[1..]; }
  }
}
lemma MSortOK(s: seq<int>) ensures Sorted(MSort(s)) && multiset(MSort(s)) == multiset(s) decreases |s| {
  if |s| > 1 { MSortOK(s[..|s| / 2]); MSortOK(s[|s| / 2..]); MergeOK(MSort(s[..|s| / 2]), MSort(s[|s| / 2..])); assert s == s[..|s| / 2] + s[|s| / 2..]; }
}
lemma InsertOK(x: int, s: seq<int>) requires Sorted(s) ensures Sorted(SInsert(x, s)) && multiset(SInsert(x, s)) == multiset(s) + multiset{x}
  ensures SInsert(x, s)[0] == (if |s| == 0 || x <= s[0] then x else s[0]) decreases |s|
{
  if |s| > 0 && x > s[0] { InsertOK(x, s[1..]); assert s == [s[0]] + s[1..]; }
}
lemma SSortOK(s: seq<int>) ensures Sorted(SSort(s)) && multiset(SSort(s)) == multiset(s) decreases |s| {
  reveal SSort();
  if |s| > 0 { SSortOK(s[..|s| - 1]); InsertOK(s[|s| - 1], SSort(s[..|s| - 1])); assert s == s[..|s| - 1] + [s[|s| - 1]]; }
}
lemma SortedUnique(x: seq<int>, y: seq<int>) requires Sorted(x) && Sorted(y) && multiset(x) == multiset(y) ensures x == y decreases |x| {
  assert |x| == |multiset(x)| == |multiset(y)| == |y|;
  if |x| > 0 {
    assert x[0] in multiset(y); assert y[0] in multiset(x);
    assert x[0] in y; assert y[0] in x;
    assert x[0] == y[0];
    assert x == [x[0]] + x[1..]; assert y == [y[0]] + y[1..];
    assert multiset(x[1..]) == multiset(x) - multiset{x[0]};
    assert multiset(y[1..]) == multiset(y) - multiset{y[0]};
    SortedUnique(x[1..], y[1..]);
  }
}
lemma SortEq(s: seq<int>) ensures MSort(s) == SSort(s) { MSortOK(s); SSortOK(s); SortedUnique(MSort(s), SSort(s)); }

// ---- Witness lemmas ----
// String() of an array: null elements are empty, nested arrays join flat, objects are "[object Object]".
lemma TextWitness() ensures JsText(JArr([JNull, JNum(1.5, U("1.5")), JArr([JStr(U("a")), JBool(true)]), JObj([])])) == U(",1.5,a,true,[object Object]") {
  var w := JArr([JStr(U("a")), JBool(true)]);
  assert JoinText([JStr(U("a"))], w) == U("a");
  assert JsText(w) == JoinText([JStr(U("a")), JBool(true)], w) == U("a,true");
  var v := JArr([JNull, JNum(1.5, U("1.5")), w, JObj([])]);
  assert JoinText([JNull], v) == [];
  assert JoinText([JNull, JNum(1.5, U("1.5"))], v) == U(",1.5");
  assert [JNull, JNum(1.5, U("1.5")), w][..2] == [JNull, JNum(1.5, U("1.5"))];
  assert JoinText([JNull, JNum(1.5, U("1.5")), w], v) == U(",1.5,a,true");
  assert [JNull, JNum(1.5, U("1.5")), w, JObj([])][..3] == [JNull, JNum(1.5, U("1.5")), w];
}
lemma UConcat(x: string, y: string) ensures U(x) + U(y) == U(x + y) { }
// A text n_paths and an array seed are each named and defaulted; a null detection_rate is defaulted silently.
lemma GuardWitness() ensures |Guards(Some(JObj([(U("n_paths"), JStr(U("5"))), (U("detection_rate"), JNull), (U("seed"), JArr([JNum(1.0, U("1")), JNull]))])))| == 2 {
  reveal Guards();
  var w := JArr([JNum(1.0, U("1")), JNull]);
  var ps := [(U("n_paths"), JStr(U("5"))), (U("detection_rate"), JNull), (U("seed"), w)];
  assert U("n_paths") != U("detection_rate") && U("n_paths") != U("psr_threshold") && U("n_paths") != U("seed");
  assert U("detection_rate") != U("psr_threshold") && U("detection_rate") != U("seed") && U("seed") != U("psr_threshold");
  assert ps[1..] == [(U("detection_rate"), JNull), (U("seed"), w)] && ps[1..][1..] == [(U("seed"), w)] && ps[1..][1..][1..] == [];
  assert LookupPairs(ps[1..][1..][1..], U("psr_threshold")) == None;
  assert LookupPairs(ps[1..][1..], U("psr_threshold")) == None;
  assert LookupPairs(ps[1..], U("psr_threshold")) == None;
  assert LookupPairs(ps, U("psr_threshold")) == None;
  assert LookupPairs(ps[1..][1..], U("seed")) == Some(w);
  assert LookupPairs(ps[1..], U("seed")) == Some(w);
  assert LookupPairs(ps, U("seed")) == Some(w);
  assert LookupPairs(ps[1..], U("detection_rate")) == Some(JNull);
  assert LookupPairs(ps, U("detection_rate")) == Some(JNull);
  assert LookupPairs(ps, U("n_paths")) == Some(JStr(U("5")));
}
// A topology given as a one-element array is looked up by its text, so ["mule_dense"] selects mule_dense.
lemma TopoWitness() ensures TopoKey(Some(JObj([(U("topology"), JArr([JStr(U("mule_dense"))]))]))) == U("mule_dense") {
  reveal TopoKey();
  var v := JArr([JStr(U("mule_dense"))]);
  assert JoinText([JStr(U("mule_dense"))], v) == U("mule_dense");
}
// The generator's first state from seed 42, and >>> 0 of -1.5.
lemma LcgWitness() ensures SNext(42) == 1083814273 && SUint32(-1.5) == 4294967295 && SUint32(4294967296.0 + 7.0) == 7 { }
