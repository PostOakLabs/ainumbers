// Model of the commission hierarchy check: orphaned agents, levels by breadth-first walk from
// the roots, repeated agents, negative splits, parents whose children's splits exceed 100
// percent, override stacking and the per-level totals. Numbers are exact rationals. Agent and
// parent identifiers that are not text, or that are built-in property names, are outside the
// modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA | JO

datatype Node = Node(id: J, parent: J, split: J, splitText: seq<char>)
datatype Violation = Violation(kind: seq<char>, agent_id: seq<char>, message: seq<char>)
datatype Level = Level(level: int, agent_count: int, agents: seq<seq<char>>, total_split_pct: real)
datatype Item = Item(id: seq<char>, level: nat)
datatype Walked = Walked(levels: seq<seq<seq<char>>>, repeats: seq<seq<char>>)
datatype Out = Out(is_valid: bool, total_levels: int, agent_count: int, orphan_count: int,
  override_stacking_detected: bool, violations: seq<Violation>, by_level: seq<Level>)

const TableVersion: seq<char> := "ASC606-COMMISSION-HIERARCHY-V2024"
const TableSource: seq<char> := "ASC 606 (revenue recognition) + ASC 340-40 (incremental costs of obtaining a contract); hierarchy split logic per carrier commission agreement structural norms; ICM Commission Management best practices 2024"
const Basis: seq<char> := "ASC 340-40-05-1: incremental costs of obtaining a contract must be recognized as assets if expected recovery is probable; hierarchy splits determine which agent cost layers are incremental. ZERO PII: synthetic agent-id graphs and split percentages only."
const Pii: seq<char> := "ZERO PII: synthetic agent identifiers and numeric split percentages only. No agent name, SSN, NPN, address, or personal data enters this kernel."
const Advice: seq<char> := "Not legal or accounting advice. Commission hierarchy validation is for structural compliance review only; consult your carrier agreements and accountants for binding interpretation."

const Builtins: seq<seq<char>> := ["constructor", "__proto__", "toString", "toLocaleString", "valueOf", "hasOwnProperty",
  "isPrototypeOf", "propertyIsEnumerable", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"]

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf(_) => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

predicate NodeDomain(n: Node)
{
  n.id.JS? && n.id.s !in Builtins && (Truthy(n.parent) ==> n.parent.JS? && n.parent.s !in Builtins) &&
  !n.split.JNaN? && !n.split.JInf?
}

predicate InDomain(h: seq<Node>) { forall i :: 0 <= i < |h| ==> NodeDomain(h[i]) }

function Id(n: Node): seq<char> { if n.id.JS? then n.id.s else "" }

// The key under which a node is filed as somebody's child.
function ParentKey(n: Node): seq<char>
{
  match n.parent
  case JU => "undefined"
  case JN => "null"
  case JB(_) => "false"
  case JNum(_) => "0"
  case JNaN => "NaN"
  case JS(s) => s
  case _ => ""
}

predicate HasParent(n: Node) { n.parent.JS? && n.parent.s != "" }

function Pct(n: Node): real { if n.split.JNum? then n.split.x else 0.0 }

function Ids(h: seq<Node>): set<seq<char>> { set n | n in h :: Id(n) }

function RootIds(h: seq<Node>): set<seq<char>> { set n | n in h && !HasParent(n) :: Id(n) }

// The split of the last node carrying the identifier.
function SplitOf(h: seq<Node>, x: seq<char>): real
  decreases |h|
{
  if |h| == 0 then 0.0 else if Id(h[|h| - 1]) == x then Pct(h[|h| - 1]) else SplitOf(h[..|h| - 1], x)
}

function Roots(h: seq<Node>): seq<Item>
  decreases |h|
{
  if |h| == 0 then [] else Roots(h[..|h| - 1]) + (if !HasParent(h[|h| - 1]) then [Item(Id(h[|h| - 1]), 0)] else [])
}

function Kids(h: seq<Node>, p: seq<char>, level: nat): seq<Item>
  decreases |h|
{
  if |h| == 0 then [] else Kids(h[..|h| - 1], p, level) + (if ParentKey(h[|h| - 1]) == p then [Item(Id(h[|h| - 1]), level)] else [])
}

lemma RootsKnown(h: seq<Node>)
  ensures forall i :: 0 <= i < |Roots(h)| ==> Roots(h)[i].id in Ids(h)
  decreases |h|
{
  if |h| > 0 {
    RootsKnown(h[..|h| - 1]);
    assert forall x :: x in Ids(h[..|h| - 1]) ==> x in Ids(h);
    assert h[|h| - 1] in h;
  }
}

lemma KidsKnown(h: seq<Node>, p: seq<char>, level: nat)
  ensures forall i :: 0 <= i < |Kids(h, p, level)| ==> Kids(h, p, level)[i].id in Ids(h)
  decreases |h|
{
  if |h| > 0 {
    KidsKnown(h[..|h| - 1], p, level);
    assert forall x :: x in Ids(h[..|h| - 1]) ==> x in Ids(h);
    assert h[|h| - 1] in h;
  }
}

function Place(levels: seq<seq<seq<char>>>, level: nat, id: seq<char>): seq<seq<seq<char>>>
{
  if level < |levels| then levels[level := levels[level] + [id]] else levels + [[id]]
}

predicate Known(h: seq<Node>, q: seq<Item>) { forall i :: 0 <= i < |q| ==> q[i].id in Ids(h) }

function Walk(h: seq<Node>, q: seq<Item>, seen: set<seq<char>>, w: Walked): Walked
  requires Known(h, q)
  decreases Ids(h) - seen, |q|
{
  if |q| == 0 then w
  else if q[0].id in seen then Walk(h, q[1..], seen, Walked(w.levels, w.repeats + [q[0].id]))
  else
    KidsKnown(h, q[0].id, q[0].level + 1);
    Walk(h, q[1..] + Kids(h, q[0].id, q[0].level + 1), seen + {q[0].id}, Walked(Place(w.levels, q[0].level, q[0].id), w.repeats))
}

function Result(h: seq<Node>): Walked
{
  RootsKnown(h);
  Walk(h, Roots(h), {}, Walked([], []))
}

predicate Orphan(h: seq<Node>, n: Node) { Id(n) !in RootIds(h) && HasParent(n) && n.parent.s !in Ids(h) }

function OrphanText(n: Node): Violation
{
  Violation("ORPHAN", Id(n), "agent_id " + Id(n) + " references non-existent parent " + ParentKey(n))
}

function Orphans(h: seq<Node>, n: nat): seq<Violation>
  requires n <= |h|
{
  if n == 0 then [] else Orphans(h, n - 1) + (if Orphan(h, h[n - 1]) then [OrphanText(h[n - 1])] else [])
}

function Circles(r: seq<seq<char>>): seq<Violation>
  decreases |r|
{
  if |r| == 0 then [] else Circles(r[..|r| - 1]) + [Violation("CIRCULAR", r[|r| - 1], "Circular reference detected at agent_id " + r[|r| - 1])]
}

function Negatives(h: seq<Node>, n: nat): seq<Violation>
  requires n <= |h|
{
  if n == 0 then [] else
    var x := h[n - 1];
    Negatives(h, n - 1) + (if HasParent(x) && Pct(x) < 0.0 then [Violation("NEGATIVE_SPLIT", Id(x), "Negative split_pct " + x.splitText + " for agent_id " + Id(x))] else [])
}

// Total of the children's splits under one parent.
function Given(h: seq<Node>, n: nat, p: seq<char>): real
  requires n <= |h|
{
  if n == 0 then 0.0 else Given(h, n - 1, p) + (if HasParent(h[n - 1]) && ParentKey(h[n - 1]) == p then Pct(h[n - 1]) else 0.0)
}

predicate IsDigit(c: char) { '0' <= c <= '9' }

function NatVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else NatVal(s[..|s| - 1]) * 10 + (s[|s| - 1] as int - '0' as int)
}

// Keys that an object lists first, in numeric order.
predicate IsIndex(s: seq<char>)
{
  |s| > 0 && (forall i :: 0 <= i < |s| ==> IsDigit(s[i])) && (|s| == 1 || s[0] != '0') && NatVal(s) < 4294967295
}

function Insert(x: seq<char>, xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 || NatVal(x) < NatVal(xs[0]) then [x] + xs else [xs[0]] + Insert(x, xs[1..])
}

// Parents in first-appearance order.
function Parents(h: seq<Node>, n: nat): seq<seq<char>>
  requires n <= |h|
{
  if n == 0 then [] else
    var before := Parents(h, n - 1);
    before + (if HasParent(h[n - 1]) && h[n - 1].parent.s !in before then [h[n - 1].parent.s] else [])
}

function Numbered(ps: seq<seq<char>>): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then [] else
    var rest := Numbered(ps[..|ps| - 1]);
    if IsIndex(ps[|ps| - 1]) then Insert(ps[|ps| - 1], rest) else rest
}

function Unnumbered(ps: seq<seq<char>>): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then [] else Unnumbered(ps[..|ps| - 1]) + (if IsIndex(ps[|ps| - 1]) then [] else [ps[|ps| - 1]])
}

function Round4(v: real): real { ((v * 10000.0 + 0.5).Floor as real) / 10000.0 }

function Digit(d: int): char
  requires 0 <= d < 10
{
  "0123456789"[d]
}

function NatText(n: nat): seq<char>
  decreases n
{
  if n < 10 then [Digit(n)] else NatText(n / 10) + [Digit(n % 10)]
}

// The printed form of a positive number with at most four decimals.
function Shown(v: real): seq<char>
{
  var k := (v * 10000.0).Floor;
  if k < 0 then "" else
    var whole := k / 10000;
    var frac := k % 10000;
    var a := Digit(frac / 1000);
    var b := Digit(frac / 100 % 10);
    var c := Digit(frac / 10 % 10);
    var d := Digit(frac % 10);
    NatText(whole) + (if frac == 0 then "" else if frac % 1000 == 0 then ['.', a] else if frac % 100 == 0 then ['.', a, b] else if frac % 10 == 0 then ['.', a, b, c] else ['.', a, b, c, d])
}

function Excess(h: seq<Node>, order: seq<seq<char>>): seq<Violation>
  decreases |order|
{
  if |order| == 0 then [] else
    var p := order[|order| - 1];
    var sum := Round4(Given(h, |h|, p));
    Excess(h, order[..|order| - 1]) + (if sum > 100.0 then [Violation("EXCEEDS_100_PCT", p, "Children splits sum to " + Shown(sum) + "% (exceeds 100%) under parent " + p)] else [])
}

function LevelSum(h: seq<Node>, agents: seq<seq<char>>): real
  decreases |agents|
{
  if |agents| == 0 then 0.0 else LevelSum(h, agents[..|agents| - 1]) + SplitOf(h, agents[|agents| - 1])
}

function Order(h: seq<Node>): seq<seq<char>> { Numbered(Parents(h, |h|)) + Unnumbered(Parents(h, |h|)) }

method TwinCompute(h: seq<Node>) returns (o: Out)
  ensures o.agent_count == |h|
  ensures o.total_levels == |o.by_level|
  ensures |o.by_level| == |Result(h).levels|
  ensures forall k :: 0 <= k < |o.by_level| && k < |Result(h).levels| ==> o.by_level[k].agents == Result(h).levels[k]
  ensures forall k :: 0 <= k < |o.by_level| ==> o.by_level[k].level == k
  ensures forall k :: 0 <= k < |o.by_level| ==> o.by_level[k].agent_count == |o.by_level[k].agents|
  ensures forall k :: 0 <= k < |o.by_level| ==> o.by_level[k].total_split_pct == Round4(LevelSum(h, o.by_level[k].agents))
  ensures o.violations == Orphans(h, |h|) + Circles(Result(h).repeats) + Negatives(h, |h|) + Excess(h, Order(h))
  ensures o.orphan_count == |Orphans(h, |h|)|
  ensures o.is_valid == (|o.violations| == 0)
  ensures o.override_stacking_detected == (exists k :: 0 <= k < |Order(h)| && |Kids(h, Order(h)[k], 0)| >= 3 && Round4(Given(h, |h|, Order(h)[k])) > 80.0)
{
  var ids := Ids(h);
  var rootIds := RootIds(h);
  var orphans: seq<Violation> := [];
  var orphanCount := 0;
  var i := 0;
  while i < |h|
    invariant 0 <= i <= |h|
    invariant orphans == Orphans(h, i) && orphanCount == |orphans|
  {
    var n := h[i];
    if Id(n) !in rootIds && HasParent(n) && n.parent.s !in ids {
      orphanCount := orphanCount + 1;
      orphans := orphans + [OrphanText(n)];
    }
    i := i + 1;
  }
  var q := Roots(h);
  RootsKnown(h);
  var seen: set<seq<char>> := {};
  var levels: seq<seq<seq<char>>> := [];
  var repeats: seq<seq<char>> := [];
  while |q| > 0
    invariant Known(h, q)
    invariant Walk(h, q, seen, Walked(levels, repeats)) == Result(h)
    decreases Ids(h) - seen, |q|
  {
    var item := q[0];
    q := q[1..];
    if item.id in seen {
      repeats := repeats + [item.id];
      continue;
    }
    seen := seen + {item.id};
    if item.level < |levels| {
      levels := levels[item.level := levels[item.level] + [item.id]];
    } else {
      levels := levels + [[item.id]];
    }
    KidsKnown(h, item.id, item.level + 1);
    q := q + Kids(h, item.id, item.level + 1);
  }
  var negatives: seq<Violation> := [];
  var j := 0;
  while j < |h|
    invariant 0 <= j <= |h|
    invariant negatives == Negatives(h, j)
  {
    var x := h[j];
    if HasParent(x) && Pct(x) < 0.0 {
      negatives := negatives + [Violation("NEGATIVE_SPLIT", Id(x), "Negative split_pct " + x.splitText + " for agent_id " + Id(x))];
    }
    j := j + 1;
  }
  var order := Order(h);
  var over: seq<Violation> := [];
  var stacked := false;
  var m := 0;
  while m < |order|
    invariant 0 <= m <= |order|
    invariant over == Excess(h, order[..m])
    invariant stacked == (exists k :: 0 <= k < m && |Kids(h, order[k], 0)| >= 3 && Round4(Given(h, |h|, order[k])) > 80.0)
  {
    var p := order[m];
    var sum := Round4(Given(h, |h|, p));
    assert order[..m + 1][..m] == order[..m];
    if sum > 100.0 {
      over := over + [Violation("EXCEEDS_100_PCT", p, "Children splits sum to " + Shown(sum) + "% (exceeds 100%) under parent " + p)];
    }
    if |Kids(h, p, 0)| >= 3 && sum > 80.0 {
      stacked := true;
    }
    m := m + 1;
  }
  assert order[..m] == order;
  var repeatsText := Circles(repeats);
  var summary: seq<Level> := [];
  var k := 0;
  while k < |levels|
    invariant 0 <= k <= |levels| && |summary| == k
    invariant forall a :: 0 <= a < k ==> summary[a].agents == levels[a] && summary[a].level == a && summary[a].agent_count == |levels[a]| && summary[a].total_split_pct == Round4(LevelSum(h, levels[a]))
  {
    var agents := levels[k];
    var total := 0.0;
    var a := 0;
    while a < |agents|
      invariant 0 <= a <= |agents|
      invariant total == LevelSum(h, agents[..a])
    {
      assert agents[..a + 1][..a] == agents[..a];
      total := total + SplitOf(h, agents[a]);
      a := a + 1;
    }
    assert agents[..a] == agents;
    summary := summary + [Level(k, |agents|, agents, Round4(total))];
    k := k + 1;
  }
  var all := orphans + repeatsText + negatives + over;
  o := Out(|all| == 0, |summary|, |h|, orphanCount, stacked, all, summary);
}

method TwinComputeFull(h: seq<Node>) returns (o: Out)
{
  o := TwinCompute(h);
}

method AssertSpec(h: seq<Node>)
{
  var o := TwinCompute(h);
  assert o.agent_count == |h|;
  assert o.total_levels == |o.by_level|;
  assert |o.by_level| == |Result(h).levels|;
  assert forall k :: 0 <= k < |o.by_level| && k < |Result(h).levels| ==> o.by_level[k].agents == Result(h).levels[k];
  assert forall k :: 0 <= k < |o.by_level| ==> o.by_level[k].level == k;
  assert forall k :: 0 <= k < |o.by_level| ==> o.by_level[k].agent_count == |o.by_level[k].agents|;
  assert forall k :: 0 <= k < |o.by_level| ==> o.by_level[k].total_split_pct == Round4(LevelSum(h, o.by_level[k].agents));
  assert o.violations == Orphans(h, |h|) + Circles(Result(h).repeats) + Negatives(h, |h|) + Excess(h, Order(h));
  assert o.orphan_count == |Orphans(h, |h|)|;
  assert o.is_valid == (|o.violations| == 0);
  assert o.override_stacking_detected == (exists k :: 0 <= k < |Order(h)| && |Kids(h, Order(h)[k], 0)| >= 3 && Round4(Given(h, |h|, Order(h)[k])) > 80.0);
}
