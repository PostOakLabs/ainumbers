datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
opaque function Mul(a: real, b: real): real { a * b }
// Number(x) || d
function Or(p: J, k: string, d: real, number: J -> Opt<real>): real { var n := number(Get(p,k)); if n.Some? && n.x != 0.0 then n.x else d }
predicate Whole(x: real) { x == x.Floor as real }
function Count(a: real): nat { if a <= 0.0 then 0 else if Whole(a) then a.Floor else a.Floor + 1 }
function Transactions(p: J, number: J -> Opt<real>): real { var n := Or(p,"n_transactions",1000.0,number); if n > 5000.0 then 5000.0 else n }
function Trees(p: J, number: J -> Opt<real>): real { var n := Or(p,"n_trees",10.0,number); if n < 1.0 then 1.0 else n }
function Subsample(p: J, number: J -> Opt<real>): real { Or(p,"subsample_size",128.0,number) }
datatype Lib = Lib(u: (nat, nat, nat) -> real, log: real -> real, log2: real -> real, pow2: real -> real, fl: real -> real)
// The tool's default texts are doubles, not exact decimals.
function Rate(p: J, number: J -> Opt<real>, L: Lib): real { var n := number(Get(p,"contamination_rate")); if n.Some? && n.x != 0.0 then n.x else L.fl(0.05) }
function Cut(p: J, number: J -> Opt<real>, L: Lib): real { var n := number(Get(p,"threshold")); if n.Some? && n.x != 0.0 then n.x else L.fl(0.6) }
// Math.round: nearest whole number, halves upward.
function Anomalies(p: J, number: J -> Opt<real>, L: Lib): int { (L.fl(Mul(Transactions(p,number), Rate(p,number,L))) + 0.5).Floor }
predicate Degenerate(p: J, number: J -> Opt<real>) { !(Subsample(p,number) >= 2.0) || Subsample(p,number) > Transactions(p,number) }
predicate BadShape(p: J, number: J -> Opt<real>, L: Lib) {
  !Degenerate(p,number) && (!Whole(Transactions(p,number)) || !Whole(Subsample(p,number)) || Trees(p,number) > 1000.0 ||
  Anomalies(p,number,L) < 0 || Anomalies(p,number,L) as real > Transactions(p,number) ||
  !(0 <= L.fl(Mul(Transactions(p,number), L.fl(0.95))).Floor < Transactions(p,number).Floor))
}
// amount, hour, counterparty frequency, recency of an ordinary transaction, from its four draws.
function Normal(a: real, b: real, c: real, d: real, L: Lib): seq<real> {
  var fl := L.fl;
  [fl(fl(0.05) + fl(Mul(a, fl(0.45)))), fl(Div(fl(6.0 + fl(Mul(b, 14.0))), 24.0)), fl(fl(0.1) + fl(Mul(c, fl(0.7)))), fl(fl(0.2) + fl(Mul(d, fl(0.6))))]
}
function Anomaly(kind: int, a: real, b: real, c: real, d: real, L: Lib): seq<real> {
  var fl := L.fl;
  if kind == 0 then [fl(fl(0.85) + fl(Mul(a, fl(0.15)))), fl(fl(0.3) + fl(Mul(b, fl(0.4)))), fl(fl(0.2) + fl(Mul(c, fl(0.4)))), fl(fl(0.3) + fl(Mul(d, fl(0.5))))]
  else if kind == 1 then [fl(fl(0.1) + fl(Mul(a, fl(0.3)))), fl(Mul(b, fl(0.15))), fl(Mul(c, fl(0.15))), fl(Mul(d, fl(0.2)))]
  else [fl(fl(0.7) + fl(Mul(a, fl(0.3)))), fl(Mul(b, fl(0.1))), fl(Mul(c, fl(0.1))), fl(Mul(d, fl(0.15)))]
}
// Transaction i of those drawn: ordinary ones first, then the anomalies, four draws each.
function Txn(i: nat, ordinary: nat, L: Lib): seq<real> {
  var a := L.u(0,0,4*i); var b := L.u(0,0,4*i+1); var c := L.u(0,0,4*i+2); var d := L.u(0,0,4*i+3);
  if i < ordinary then Normal(a,b,c,d,L) else Anomaly((i - ordinary) % 3, a, b, c, d, L)
}
function Drawn(ordinary: nat, anomalies: nat, L: Lib): seq<seq<real>> {
  seq(ordinary + anomalies, i requires 0 <= i => Txn(i, ordinary, L))
}
// A position below m from a draw. The tool's generator returns [0,1), so the clamp is never used by it.
opaque function Pick(u: real, m: nat, L: Lib): nat
  requires m > 0
  ensures Pick(u,m,L) < m
{
  var j := L.fl(Mul(u, m as real)).Floor;
  if 0 <= j < m then j else 0
}
function Swap<T>(s: seq<T>, i: nat, j: nat): seq<T>
  requires i < |s| && j < |s|
{
  s[i := s[j]][j := s[i]]
}
// Fisher-Yates from position i down to 1; k counts the draws used.
function Shuffle(s: seq<seq<real>>, i: int, k: nat, L: Lib): seq<seq<real>>
  requires i < |s|
  ensures |Shuffle(s,i,k,L)| == |s| && multiset(Shuffle(s,i,k,L)) == multiset(s)
  decreases i
{
  if i <= 0 then s else
    var j := Pick(L.u(1,0,k), i+1, L);
    Shuffle(Swap(s,i,j), i-1, k+1, L)
}
// The list after the entry at `last` is copied into position j.
function Moved(avail: seq<nat>, j: nat, last: nat): seq<nat>
  requires j < |avail| && last < |avail|
  ensures |Moved(avail,j,last)| == |avail| && forall x :: x in Moved(avail,j,last) ==> x in avail
{
  avail[j := avail[last]]
}
// The row that position j of the list points at.
function Taken(data: seq<seq<real>>, avail: seq<nat>, j: nat): seq<real>
  requires j < |avail| && avail[j] < |data| && |avail| == |data|
{ data[avail[j]] }
// Rows drawn without replacement: step i takes avail[j] and moves the last live entry into j.
function Sample(data: seq<seq<real>>, avail: seq<nat>, i: nat, count: nat, t: nat, L: Lib): seq<seq<real>>
  requires count <= |avail| == |data| && i <= count && forall x :: x in avail ==> x < |data|
  decreases count - i
{
  if i == count then [] else
    var j := Pick(L.u(3,t,i), |avail| - i, L);
    assert avail[j] in avail && avail[|avail|-1-i] in avail;
    var moved := Moved(avail, j, |avail|-1-i);
    [Taken(data, avail, j)] + Sample(data, moved, i+1, count, t, L)
}
predicate Rows(data: seq<seq<real>>) { forall r :: r in data ==> |r| == 4 }
opaque function Low(data: seq<seq<real>>, f: nat): real
  requires |data| > 0 && f < 4 && Rows(data)
  decreases |data|
{
  assert data[0] in data;
  if |data| == 1 then data[0][f] else
    assert forall r :: r in data[1..] ==> r in data;
    assert data == [data[0]] + data[1..];
    var m := Low(data[1..], f);
    if data[0][f] < m then data[0][f] else m
}
opaque function High(data: seq<seq<real>>, f: nat): real
  requires |data| > 0 && f < 4 && Rows(data)
  decreases |data|
{
  assert data[0] in data;
  if |data| == 1 then data[0][f] else
    assert forall r :: r in data[1..] ==> r in data;
    assert data == [data[0]] + data[1..];
    var m := High(data[1..], f);
    if data[0][f] > m then data[0][f] else m
}
// data.filter: the rows below the split (side true) or at or above it (side false), in order.
opaque function Side(data: seq<seq<real>>, f: nat, split: real, below: bool): seq<seq<real>>
  requires f < 4 && Rows(data)
  ensures Rows(Side(data,f,split,below))
  decreases |data|
{
  if |data| == 0 then [] else
    assert data == [data[0]] + data[1..];
    assert data[0] in data;
    assert forall r :: r in data[1..] ==> r in data;
    var rest := Side(data[1..], f, split, below);
    if (if below then data[0][f] < split else data[0][f] >= split) then [data[0]] + rest else rest
}
datatype Tree = Leaf(size: nat) | Node(feat: nat, split: real, left: Tree, right: Tree)
datatype Grown = Grown(tree: Tree, next: nat)
// Draws are used in order: feature, split, then the whole left branch, then the right.
function Build(data: seq<seq<real>>, depth: nat, k: nat, t: nat, L: Lib): Grown
  requires Rows(data)
  ensures depth > 0 && |data| > 1 ==> var f := Pick(L.u(2,t,k), 4, L); var mn := Low(data,f); var mx := High(data,f);
    (mn == mx ==> Build(data,depth,k,t,L) == Grown(Leaf(|data|), k+1))
  ensures depth > 0 && |data| > 1 ==> var f := Pick(L.u(2,t,k), 4, L); var mn := Low(data,f); var mx := High(data,f);
    var s := L.fl(mn + L.fl(Mul(L.u(2,t,k+1), L.fl(mx - mn))));
    (mn != mx ==> var a := Build(Side(data,f,s,true), depth-1, k+2, t, L); var b := Build(Side(data,f,s,false), depth-1, a.next, t, L);
      Build(data,depth,k,t,L) == Grown(Node(f, s, a.tree, b.tree), b.next))
  decreases depth
{
  if |data| <= 1 || depth == 0 then Grown(Leaf(|data|), k) else
    var f := Pick(L.u(2,t,k), 4, L);
    var mn := Low(data,f); var mx := High(data,f);
    if mn == mx then Grown(Leaf(|data|), k+1) else
      var s := L.fl(mn + L.fl(Mul(L.u(2,t,k+1), L.fl(mx - mn))));
      var a := Build(Side(data,f,s,true), depth-1, k+2, t, L);
      var b := Build(Side(data,f,s,false), depth-1, a.next, t, L);
      Grown(Node(f, s, a.tree, b.tree), b.next)
}
// c(n), the average path length of an unfinished branch with n rows.
function CN(n: nat, L: Lib): real {
  var fl := L.fl;
  if n <= 1 then 0.0 else if n == 2 then 1.0
  else fl(fl(Mul(2.0, fl(fl(L.log((n-1) as real)) + fl(0.5772156649)))) - fl(Div(Mul(2.0, (n-1) as real), n as real)))
}
predicate Fits(tree: Tree) { tree.Node? ==> tree.feat < 4 && Fits(tree.left) && Fits(tree.right) }
function PathLen(tree: Tree, x: seq<real>, depth: nat, L: Lib): real
  requires Fits(tree) && |x| == 4
  decreases tree
{
  if tree.Leaf? then L.fl(depth as real + CN(tree.size,L))
  else if x[tree.feat] < tree.split then PathLen(tree.left,x,depth+1,L) else PathLen(tree.right,x,depth+1,L)
}
lemma BuildFits(data: seq<seq<real>>, depth: nat, k: nat, t: nat, L: Lib)
  requires Rows(data)
  ensures Fits(Build(data,depth,k,t,L).tree)
  decreases depth
{
  if !(|data| <= 1 || depth == 0) {
    var f := Pick(L.u(2,t,k), 4, L);
    var mn := Low(data,f); var mx := High(data,f);
    if mn != mx {
      var s := L.fl(mn + L.fl(Mul(L.u(2,t,k+1), L.fl(mx - mn))));
      var a := Build(Side(data,f,s,true), depth-1, k+2, t, L);
      BuildFits(Side(data,f,s,true), depth-1, k+2, t, L);
      BuildFits(Side(data,f,s,false), depth-1, a.next, t, L);
    }
  }
}
// Sum of the path lengths over the trees, added first to last.
function PathSum(trees: seq<Tree>, x: seq<real>, L: Lib): real
  requires |x| == 4 && forall tr :: tr in trees ==> Fits(tr)
  decreases |trees|
{
  if |trees| == 0 then 0.0 else
    assert trees[|trees|-1] in trees;
    assert forall tr :: tr in trees[..|trees|-1] ==> tr in trees;
    L.fl(PathSum(trees[..|trees|-1],x,L) + PathLen(trees[|trees|-1],x,0,L))
}
// 2 to the power of minus (mean path length over c(sample size)).
function ScoreFrom(total: real, trees: nat, size: nat, L: Lib): real
  requires trees > 0
{
  var avg := L.fl(Div(total, trees as real));
  var c := CN(size,L);
  L.pow2(if c != 0.0 then L.fl(Div(-avg, c)) else 0.0)
}
function Depth(size: nat, L: Lib): nat
  requires size > 0
{ Count(L.log2(size as real)) }
function Grove(data: seq<seq<real>>, t: nat, size: nat, L: Lib): Tree
  requires Rows(data) && 0 < size <= |data|
{
  var avail: seq<nat> := seq(|data|, i => if i >= 0 then i else 0);
  var rows := Sample(data, avail, 0, size, t, L);
  SampleRows(data, avail, 0, size, t, L);
  Build(rows, Depth(size,L), 0, t, L).tree
}
lemma SampleRows(data: seq<seq<real>>, avail: seq<nat>, i: nat, count: nat, t: nat, L: Lib)
  requires count <= |avail| == |data| && i <= count && forall x :: x in avail ==> x < |data|
  requires Rows(data)
  ensures Rows(Sample(data,avail,i,count,t,L))
  decreases count - i
{
  reveal Pick;
  if i < count {
    var j := Pick(L.u(3,t,i), |avail| - i, L);
    assert avail[j] in avail && avail[|avail|-1-i] in avail;
    var moved := Moved(avail, j, |avail|-1-i);
    SampleRows(data, moved, i+1, count, t, L);
    assert data[avail[j]] in data;
  }
}
function Forest(data: seq<seq<real>>, n: nat, size: nat, L: Lib): seq<Tree>
  requires Rows(data) && 0 < size <= |data|
{
  seq(n, t requires 0 <= t => Grove(data,t,size,L))
}
lemma ForestFits(data: seq<seq<real>>, n: nat, size: nat, L: Lib)
  requires Rows(data) && 0 < size <= |data|
  ensures forall tr :: tr in Forest(data,n,size,L) ==> Fits(tr)
{
  forall t | 0 <= t < n
    ensures Fits(Grove(data,t,size,L))
  {
    var avail: seq<nat> := seq(|data|, i => if i >= 0 then i else 0);
    SampleRows(data, avail, 0, size, t, L);
    BuildFits(Sample(data, avail, 0, size, t, L), Depth(size,L), 0, t, L);
  }
}
opaque function Data(p: J, number: J -> Opt<real>, L: Lib): seq<seq<real>>
  requires !Degenerate(p,number) && !BadShape(p,number,L)
  ensures |Data(p,number,L)| == Transactions(p,number).Floor && Rows(Data(p,number,L))
{
  var anomalies: nat := Anomalies(p,number,L);
  var ordinary: nat := Transactions(p,number).Floor - anomalies;
  var drawn := Drawn(ordinary, anomalies, L);
  DrawnRows(ordinary, anomalies, L);
  var mixed := Shuffle(drawn, |drawn|-1, 0, L);
  MultisetRows(drawn, mixed);
  mixed
}
lemma DrawnRows(ordinary: nat, anomalies: nat, L: Lib)
  ensures Rows(Drawn(ordinary,anomalies,L)) && |Drawn(ordinary,anomalies,L)| == ordinary + anomalies
{
  forall r | r in Drawn(ordinary,anomalies,L)
    ensures |r| == 4
  {
    var i :| 0 <= i < ordinary + anomalies && Drawn(ordinary,anomalies,L)[i] == r;
    assert r == Txn(i, ordinary, L);
  }
}
lemma MultisetRows(a: seq<seq<real>>, b: seq<seq<real>>)
  requires Rows(a) && multiset(a) == multiset(b)
  ensures Rows(b)
{
  forall r | r in b
    ensures |r| == 4
  {
    assert r in multiset(a);
  }
}
function Scores(p: J, number: J -> Opt<real>, L: Lib): seq<real>
  requires !Degenerate(p,number) && !BadShape(p,number,L)
{
  var data := Data(p,number,L);
  var size: nat := Subsample(p,number).Floor;
  var trees: nat := Count(Trees(p,number));
  var forest := Forest(data, trees, size, L);
  ForestFits(data, trees, size, L);
  seq(|data|, i requires 0 <= i < |data| => assert data[i] in data; ScoreFrom(PathSum(forest, data[i], L), trees, size, L))
}
// How many scores reach the threshold.
function Reaching(s: seq<real>, thr: real): nat
  decreases |s|
{
  if |s| == 0 then 0 else Reaching(s[..|s|-1],thr) + (if s[|s|-1] >= thr then 1 else 0)
}
function Total(s: seq<real>, L: Lib): real
  decreases |s|
{
  if |s| == 0 then 0.0 else L.fl(Total(s[..|s|-1],L) + s[|s|-1])
}
// toFixed(4) read back as a number.
function Fix4(x: real, L: Lib): real
{
  if x >= 1000000000000000000000.0 || x <= -1000000000000000000000.0 then x else
  if x < 0.0 then -L.fl((Mul(-x, 10000.0) + 0.5).Floor as real / 10000.0) else L.fl((Mul(x, 10000.0) + 0.5).Floor as real / 10000.0)
}
predicate Sorted(s: seq<real>) { forall i, k :: 0 <= i < k < |s| ==> s[i] <= s[k] }
lemma Lowest(s: seq<real>, i: nat)
  requires Sorted(s) && i < |s|
  ensures forall y :: y in s[i..] ==> s[i] <= y
  ensures forall y :: y in s[i+1..] ==> y in s[i..]
{
  forall y | y in s[i..]
    ensures s[i] <= y
  {
    var t :| 0 <= t < |s[i..]| && s[i..][t] == y;
    assert y == s[i+t];
  }
  assert s[i..] == [s[i]] + s[i+1..];
}
lemma Push(s: seq<real>, v: real)
  requires Sorted(s) && forall x :: x in s ==> x <= v
  ensures Sorted(s + [v])
{
  forall i, k | 0 <= i < k < |s + [v]|
    ensures (s + [v])[i] <= (s + [v])[k]
  {
    assert s[i] in s;
  }
}
method Merge(a: seq<real>, b: seq<real>) returns (r: seq<real>)
  requires Sorted(a) && Sorted(b)
  ensures Sorted(r) && multiset(r) == multiset(a) + multiset(b) && |r| == |a| + |b|
{
  var i, k := 0, 0;
  r := [];
  while i < |a| || k < |b|
    invariant 0 <= i <= |a| && 0 <= k <= |b|
    invariant |r| == i + k
    invariant multiset(r) == multiset(a[..i]) + multiset(b[..k])
    invariant Sorted(r)
    invariant forall x, y :: x in r && y in a[i..] ==> x <= y
    invariant forall x, y :: x in r && y in b[k..] ==> x <= y
    decreases |a| - i + |b| - k
  {
    if k >= |b| || (i < |a| && a[i] <= b[k]) {
      assert a[..i+1] == a[..i] + [a[i]];
      assert a[i..][0] == a[i];
      Lowest(a, i);
      if k < |b| { Lowest(b, k); }
      assert a[i] in a[i..];
      Push(r, a[i]);
      r := r + [a[i]];
      i := i + 1;
    } else {
      assert b[..k+1] == b[..k] + [b[k]];
      assert b[k..][0] == b[k];
      Lowest(b, k);
      if i < |a| { Lowest(a, i); }
      assert b[k] in b[k..];
      Push(r, b[k]);
      r := r + [b[k]];
      k := k + 1;
    }
  }
  assert a[..|a|] == a && b[..|b|] == b;
}
method Sort(s: seq<real>) returns (r: seq<real>)
  ensures Sorted(r) && multiset(r) == multiset(s) && |r| == |s|
  decreases |s|
{
  if |s| <= 1 { return s; }
  var m := |s| / 2;
  var a := Sort(s[..m]);
  var b := Sort(s[m..]);
  assert s == s[..m] + s[m..];
  r := Merge(a, b);
}
datatype Out = Refused(execution_state: string, decision: J, reason: string, errors: seq<string>, subsample_size_declared: real, scored_population: real)
  | Ran(verdict: string, flagged_count: nat, flag_rate: real, mean_anomaly_score: real, p95_anomaly_score: real, max_anomaly_score: real,
      threshold: real, n_transactions_scored: real, warnings: seq<string>)
datatype Result = Outside | Done(d: Out, scores: seq<real>, sorted: seq<real>)
lemma Rules(p: J, number: J -> Opt<real>, L: Lib)
  ensures Transactions(p,number) == (var v := number(Get(p,"n_transactions")); var r := if v.Some? && v.x != 0.0 then v.x else 1000.0; if r > 5000.0 then 5000.0 else r)
  ensures Rate(p,number,L) == (var v := number(Get(p,"contamination_rate")); if v.Some? && v.x != 0.0 then v.x else L.fl(0.05))
  ensures Trees(p,number) == (var v := number(Get(p,"n_trees")); var r := if v.Some? && v.x != 0.0 then v.x else 10.0; if r < 1.0 then 1.0 else r)
  ensures Subsample(p,number) == (var v := number(Get(p,"subsample_size")); if v.Some? && v.x != 0.0 then v.x else 128.0)
  ensures Cut(p,number,L) == (var v := number(Get(p,"threshold")); if v.Some? && v.x != 0.0 then v.x else L.fl(0.6))
  ensures Anomalies(p,number,L) == (L.fl(Mul(Transactions(p,number), Rate(p,number,L))) + 0.5).Floor
  ensures Degenerate(p,number) <==> !(Subsample(p,number) >= 2.0) || Subsample(p,number) > Transactions(p,number)
  ensures forall d: seq<seq<real>>, a: seq<nat>, j: nat {:trigger Taken(d,a,j)} :: j < |a| && |a| == |d| && a[j] < |d| ==> Taken(d,a,j) == d[a[j]]
  ensures forall a: real, b: real, c: real, d: real {:trigger Normal(a,b,c,d,L)} :: Normal(a,b,c,d,L) == [L.fl(L.fl(0.05) + L.fl(Mul(a, L.fl(0.45)))), L.fl(Div(L.fl(6.0 + L.fl(Mul(b, 14.0))), 24.0)), L.fl(L.fl(0.1) + L.fl(Mul(c, L.fl(0.7)))), L.fl(L.fl(0.2) + L.fl(Mul(d, L.fl(0.6))))]
  ensures forall a: real, b: real, c: real, d: real {:trigger Anomaly(0,a,b,c,d,L)} :: Anomaly(0,a,b,c,d,L) == [L.fl(L.fl(0.85) + L.fl(Mul(a, L.fl(0.15)))), L.fl(L.fl(0.3) + L.fl(Mul(b, L.fl(0.4)))), L.fl(L.fl(0.2) + L.fl(Mul(c, L.fl(0.4)))), L.fl(L.fl(0.3) + L.fl(Mul(d, L.fl(0.5))))]
  ensures forall a: real, b: real, c: real, d: real {:trigger Anomaly(1,a,b,c,d,L)} :: Anomaly(1,a,b,c,d,L) == [L.fl(L.fl(0.1) + L.fl(Mul(a, L.fl(0.3)))), L.fl(Mul(b, L.fl(0.15))), L.fl(Mul(c, L.fl(0.15))), L.fl(Mul(d, L.fl(0.2)))]
  ensures forall a: real, b: real, c: real, d: real {:trigger Anomaly(2,a,b,c,d,L)} :: Anomaly(2,a,b,c,d,L) == [L.fl(L.fl(0.7) + L.fl(Mul(a, L.fl(0.3)))), L.fl(Mul(b, L.fl(0.1))), L.fl(Mul(c, L.fl(0.1))), L.fl(Mul(d, L.fl(0.15)))]
  ensures forall i: nat, m: nat {:trigger Txn(i,m,L)} :: Txn(i,m,L) == (var a := L.u(0,0,4*i); var b := L.u(0,0,4*i+1); var c := L.u(0,0,4*i+2); var d := L.u(0,0,4*i+3); if i < m then Normal(a,b,c,d,L) else Anomaly((i - m) % 3, a, b, c, d, L))
  ensures forall n: nat {:trigger CN(n,L)} :: CN(n,L) == (if n <= 1 then 0.0 else if n == 2 then 1.0 else L.fl(L.fl(Mul(2.0, L.fl(L.fl(L.log((n-1) as real)) + L.fl(0.5772156649)))) - L.fl(Div(Mul(2.0, (n-1) as real), n as real))))
  ensures forall s: real, n: nat, m: nat {:trigger ScoreFrom(s,n,m,L)} :: n > 0 ==> ScoreFrom(s,n,m,L) == (var c := CN(m,L); L.pow2(if c != 0.0 then L.fl(Div(-L.fl(Div(s, n as real)), c)) else 0.0))
  ensures forall n: nat {:trigger Depth(n,L)} :: n > 0 ==> Depth(n,L) == Count(L.log2(n as real))
{
}
lemma Size(p: J, number: J -> Opt<real>, L: Lib)
  requires !Degenerate(p,number) && !BadShape(p,number,L)
  ensures |Scores(p,number,L)| == Transactions(p,number).Floor >= 2
  ensures 0 <= L.fl(Mul(Transactions(p,number), L.fl(0.95))).Floor < Transactions(p,number).Floor
{}
method TwinCompute(p: J, number: J -> Opt<real>, L: Lib) returns (o: Result)
  ensures o.Outside? <==> !Degenerate(p,number) && BadShape(p,number,L)
  ensures Transactions(p,number) == (var v := number(Get(p,"n_transactions")); var r := if v.Some? && v.x != 0.0 then v.x else 1000.0; if r > 5000.0 then 5000.0 else r)
  ensures Rate(p,number,L) == (var v := number(Get(p,"contamination_rate")); if v.Some? && v.x != 0.0 then v.x else L.fl(0.05))
  ensures Trees(p,number) == (var v := number(Get(p,"n_trees")); var r := if v.Some? && v.x != 0.0 then v.x else 10.0; if r < 1.0 then 1.0 else r)
  ensures Subsample(p,number) == (var v := number(Get(p,"subsample_size")); if v.Some? && v.x != 0.0 then v.x else 128.0)
  ensures Cut(p,number,L) == (var v := number(Get(p,"threshold")); if v.Some? && v.x != 0.0 then v.x else L.fl(0.6))
  ensures Anomalies(p,number,L) == (L.fl(Mul(Transactions(p,number), Rate(p,number,L))) + 0.5).Floor
  ensures Degenerate(p,number) <==> !(Subsample(p,number) >= 2.0) || Subsample(p,number) > Transactions(p,number)
  ensures o.Done? ==> (o.d.Refused? <==> Degenerate(p,number))
  ensures o.Done? && Degenerate(p,number) ==> o.d == Refused("did_not_run", JN, "degenerate_subsample_size", ["degenerate_subsample_size"], Subsample(p,number), Transactions(p,number))
  ensures o.Done? && !Degenerate(p,number) ==> !BadShape(p,number,L) && o.scores == Scores(p,number,L)
  ensures o.Done? && !Degenerate(p,number) ==> Sorted(o.sorted) && multiset(o.sorted) == multiset(o.scores) && |o.sorted| == |o.scores| == Transactions(p,number).Floor >= 2
  ensures o.Done? && !Degenerate(p,number) ==> o.d.flagged_count == Reaching(o.scores, Cut(p,number,L))
  ensures o.Done? && !Degenerate(p,number) ==> o.d.flag_rate == Fix4(L.fl(Div(o.d.flagged_count as real, Transactions(p,number))), L)
  ensures o.Done? && !Degenerate(p,number) && |o.scores| > 0 ==> o.d.mean_anomaly_score == Fix4(L.fl(Div(Total(o.scores,L), |o.scores| as real)), L)
  ensures o.Done? && !Degenerate(p,number) ==> var i := L.fl(Mul(Transactions(p,number), L.fl(0.95))).Floor; 0 <= i < |o.sorted| && o.d.p95_anomaly_score == Fix4(o.sorted[i], L)
  ensures o.Done? && !Degenerate(p,number) && |o.sorted| > 0 ==> o.d.max_anomaly_score == Fix4(o.sorted[|o.sorted|-1], L)
  ensures o.Done? && !Degenerate(p,number) ==> var r := L.fl(Div(o.d.flagged_count as real, Transactions(p,number))); (o.d.verdict == "CRITICAL — High Anomaly Rate Detected" <==> r > L.fl(0.10))
  ensures o.Done? && !Degenerate(p,number) ==> var r := L.fl(Div(o.d.flagged_count as real, Transactions(p,number))); (o.d.verdict == "ELEVATED — Anomaly Rate Above Baseline" <==> !(r > L.fl(0.10)) && r > L.fl(0.05))
  ensures o.Done? && !Degenerate(p,number) ==> var r := L.fl(Div(o.d.flagged_count as real, Transactions(p,number))); (o.d.verdict == "NORMAL — Anomaly Rate Within Baseline" <==> !(r > L.fl(0.10)) && !(r > L.fl(0.05)))
  ensures o.Done? && !Degenerate(p,number) ==> o.d.warnings == (if L.fl(Div(o.d.flagged_count as real, Transactions(p,number))) > L.fl(0.10) then ["SAR_REVIEW_RECOMMENDED"] else [])
  ensures o.Done? && !Degenerate(p,number) ==> o.d.threshold == Cut(p,number,L) && o.d.n_transactions_scored == Transactions(p,number)
  ensures forall d: seq<seq<real>>, a: seq<nat>, j: nat {:trigger Taken(d,a,j)} :: j < |a| && |a| == |d| && a[j] < |d| ==> Taken(d,a,j) == d[a[j]]
  ensures forall a: real, b: real, c: real, d: real {:trigger Normal(a,b,c,d,L)} :: Normal(a,b,c,d,L) == [L.fl(L.fl(0.05) + L.fl(Mul(a, L.fl(0.45)))), L.fl(Div(L.fl(6.0 + L.fl(Mul(b, 14.0))), 24.0)), L.fl(L.fl(0.1) + L.fl(Mul(c, L.fl(0.7)))), L.fl(L.fl(0.2) + L.fl(Mul(d, L.fl(0.6))))]
  ensures forall a: real, b: real, c: real, d: real {:trigger Anomaly(0,a,b,c,d,L)} :: Anomaly(0,a,b,c,d,L) == [L.fl(L.fl(0.85) + L.fl(Mul(a, L.fl(0.15)))), L.fl(L.fl(0.3) + L.fl(Mul(b, L.fl(0.4)))), L.fl(L.fl(0.2) + L.fl(Mul(c, L.fl(0.4)))), L.fl(L.fl(0.3) + L.fl(Mul(d, L.fl(0.5))))]
  ensures forall a: real, b: real, c: real, d: real {:trigger Anomaly(1,a,b,c,d,L)} :: Anomaly(1,a,b,c,d,L) == [L.fl(L.fl(0.1) + L.fl(Mul(a, L.fl(0.3)))), L.fl(Mul(b, L.fl(0.15))), L.fl(Mul(c, L.fl(0.15))), L.fl(Mul(d, L.fl(0.2)))]
  ensures forall a: real, b: real, c: real, d: real {:trigger Anomaly(2,a,b,c,d,L)} :: Anomaly(2,a,b,c,d,L) == [L.fl(L.fl(0.7) + L.fl(Mul(a, L.fl(0.3)))), L.fl(Mul(b, L.fl(0.1))), L.fl(Mul(c, L.fl(0.1))), L.fl(Mul(d, L.fl(0.15)))]
  ensures forall i: nat, m: nat {:trigger Txn(i,m,L)} :: Txn(i,m,L) == (var a := L.u(0,0,4*i); var b := L.u(0,0,4*i+1); var c := L.u(0,0,4*i+2); var d := L.u(0,0,4*i+3); if i < m then Normal(a,b,c,d,L) else Anomaly((i - m) % 3, a, b, c, d, L))
  ensures forall n: nat {:trigger CN(n,L)} :: CN(n,L) == (if n <= 1 then 0.0 else if n == 2 then 1.0 else L.fl(L.fl(Mul(2.0, L.fl(L.fl(L.log((n-1) as real)) + L.fl(0.5772156649)))) - L.fl(Div(Mul(2.0, (n-1) as real), n as real))))
  ensures forall s: real, n: nat, m: nat {:trigger ScoreFrom(s,n,m,L)} :: n > 0 ==> ScoreFrom(s,n,m,L) == (var c := CN(m,L); L.pow2(if c != 0.0 then L.fl(Div(-L.fl(Div(s, n as real)), c)) else 0.0))
  ensures forall n: nat {:trigger Depth(n,L)} :: n > 0 ==> Depth(n,L) == Count(L.log2(n as real))
{
  hide *;
  Rules(p,number,L);
  var n := Transactions(p,number);
  var thr := Cut(p,number,L);
  if Degenerate(p,number) {
    o := Done(Refused("did_not_run", JN, "degenerate_subsample_size", ["degenerate_subsample_size"], Subsample(p,number), n), [], []);
    return;
  }
  if BadShape(p,number,L) { o := Outside; return; }
  var scores := Scores(p,number,L);
  Size(p,number,L);
  var sorted := Sort(scores);
  var flagged := Reaching(scores, thr);
  var rate := L.fl(Div(flagged as real, n));
  var verdict := if rate > L.fl(0.10) then "CRITICAL — High Anomaly Rate Detected"
    else if rate > L.fl(0.05) then "ELEVATED — Anomaly Rate Above Baseline" else "NORMAL — Anomaly Rate Within Baseline";
  var at95 := L.fl(Mul(n, L.fl(0.95))).Floor;
  o := Done(Ran(verdict, flagged, Fix4(rate,L), Fix4(L.fl(Div(Total(scores,L), |scores| as real)),L), Fix4(sorted[at95],L), Fix4(sorted[|sorted|-1],L), thr, n,
    if rate > L.fl(0.10) then ["SAR_REVIEW_RECOMMENDED"] else []), scores, sorted);
}

method AssertSpec(p: J, number: J -> Opt<real>, L: Lib)
{
  hide *;
  var o := TwinCompute(p, number, L);
  assert o.Outside? <==> !Degenerate(p,number) && BadShape(p,number,L);
  assert Transactions(p,number) == (var v := number(Get(p,"n_transactions")); var r := if v.Some? && v.x != 0.0 then v.x else 1000.0; if r > 5000.0 then 5000.0 else r);
  assert Rate(p,number,L) == (var v := number(Get(p,"contamination_rate")); if v.Some? && v.x != 0.0 then v.x else L.fl(0.05));
  assert Trees(p,number) == (var v := number(Get(p,"n_trees")); var r := if v.Some? && v.x != 0.0 then v.x else 10.0; if r < 1.0 then 1.0 else r);
  assert Subsample(p,number) == (var v := number(Get(p,"subsample_size")); if v.Some? && v.x != 0.0 then v.x else 128.0);
  assert Cut(p,number,L) == (var v := number(Get(p,"threshold")); if v.Some? && v.x != 0.0 then v.x else L.fl(0.6));
  assert Anomalies(p,number,L) == (L.fl(Mul(Transactions(p,number), Rate(p,number,L))) + 0.5).Floor;
  assert Degenerate(p,number) <==> !(Subsample(p,number) >= 2.0) || Subsample(p,number) > Transactions(p,number);
  assert o.Done? ==> (o.d.Refused? <==> Degenerate(p,number));
  assert o.Done? && Degenerate(p,number) ==> o.d == Refused("did_not_run", JN, "degenerate_subsample_size", ["degenerate_subsample_size"], Subsample(p,number), Transactions(p,number));
  assert o.Done? && !Degenerate(p,number) ==> !BadShape(p,number,L) && o.scores == Scores(p,number,L);
  assert o.Done? && !Degenerate(p,number) ==> Sorted(o.sorted) && multiset(o.sorted) == multiset(o.scores) && |o.sorted| == |o.scores| == Transactions(p,number).Floor >= 2;
  assert o.Done? && !Degenerate(p,number) ==> o.d.flagged_count == Reaching(o.scores, Cut(p,number,L));
  assert o.Done? && !Degenerate(p,number) ==> o.d.flag_rate == Fix4(L.fl(Div(o.d.flagged_count as real, Transactions(p,number))), L);
  assert o.Done? && !Degenerate(p,number) && |o.scores| > 0 ==> o.d.mean_anomaly_score == Fix4(L.fl(Div(Total(o.scores,L), |o.scores| as real)), L);
  assert o.Done? && !Degenerate(p,number) ==> var i := L.fl(Mul(Transactions(p,number), L.fl(0.95))).Floor; 0 <= i < |o.sorted| && o.d.p95_anomaly_score == Fix4(o.sorted[i], L);
  assert o.Done? && !Degenerate(p,number) && |o.sorted| > 0 ==> o.d.max_anomaly_score == Fix4(o.sorted[|o.sorted|-1], L);
  assert o.Done? && !Degenerate(p,number) ==> var r := L.fl(Div(o.d.flagged_count as real, Transactions(p,number))); (o.d.verdict == "CRITICAL — High Anomaly Rate Detected" <==> r > L.fl(0.10));
  assert o.Done? && !Degenerate(p,number) ==> var r := L.fl(Div(o.d.flagged_count as real, Transactions(p,number))); (o.d.verdict == "ELEVATED — Anomaly Rate Above Baseline" <==> !(r > L.fl(0.10)) && r > L.fl(0.05));
  assert o.Done? && !Degenerate(p,number) ==> var r := L.fl(Div(o.d.flagged_count as real, Transactions(p,number))); (o.d.verdict == "NORMAL — Anomaly Rate Within Baseline" <==> !(r > L.fl(0.10)) && !(r > L.fl(0.05)));
  assert o.Done? && !Degenerate(p,number) ==> o.d.warnings == (if L.fl(Div(o.d.flagged_count as real, Transactions(p,number))) > L.fl(0.10) then ["SAR_REVIEW_RECOMMENDED"] else []);
  assert o.Done? && !Degenerate(p,number) ==> o.d.threshold == Cut(p,number,L) && o.d.n_transactions_scored == Transactions(p,number);
  assert forall d: seq<seq<real>>, a: seq<nat>, j: nat {:trigger Taken(d,a,j)} :: j < |a| && |a| == |d| && a[j] < |d| ==> Taken(d,a,j) == d[a[j]];
  assert forall a: real, b: real, c: real, d: real {:trigger Normal(a,b,c,d,L)} :: Normal(a,b,c,d,L) == [L.fl(L.fl(0.05) + L.fl(Mul(a, L.fl(0.45)))), L.fl(Div(L.fl(6.0 + L.fl(Mul(b, 14.0))), 24.0)), L.fl(L.fl(0.1) + L.fl(Mul(c, L.fl(0.7)))), L.fl(L.fl(0.2) + L.fl(Mul(d, L.fl(0.6))))];
  assert forall a: real, b: real, c: real, d: real {:trigger Anomaly(0,a,b,c,d,L)} :: Anomaly(0,a,b,c,d,L) == [L.fl(L.fl(0.85) + L.fl(Mul(a, L.fl(0.15)))), L.fl(L.fl(0.3) + L.fl(Mul(b, L.fl(0.4)))), L.fl(L.fl(0.2) + L.fl(Mul(c, L.fl(0.4)))), L.fl(L.fl(0.3) + L.fl(Mul(d, L.fl(0.5))))];
  assert forall a: real, b: real, c: real, d: real {:trigger Anomaly(1,a,b,c,d,L)} :: Anomaly(1,a,b,c,d,L) == [L.fl(L.fl(0.1) + L.fl(Mul(a, L.fl(0.3)))), L.fl(Mul(b, L.fl(0.15))), L.fl(Mul(c, L.fl(0.15))), L.fl(Mul(d, L.fl(0.2)))];
  assert forall a: real, b: real, c: real, d: real {:trigger Anomaly(2,a,b,c,d,L)} :: Anomaly(2,a,b,c,d,L) == [L.fl(L.fl(0.7) + L.fl(Mul(a, L.fl(0.3)))), L.fl(Mul(b, L.fl(0.1))), L.fl(Mul(c, L.fl(0.1))), L.fl(Mul(d, L.fl(0.15)))];
  assert forall i: nat, m: nat {:trigger Txn(i,m,L)} :: Txn(i,m,L) == (var a := L.u(0,0,4*i); var b := L.u(0,0,4*i+1); var c := L.u(0,0,4*i+2); var d := L.u(0,0,4*i+3); if i < m then Normal(a,b,c,d,L) else Anomaly((i - m) % 3, a, b, c, d, L));
  assert forall n: nat {:trigger CN(n,L)} :: CN(n,L) == (if n <= 1 then 0.0 else if n == 2 then 1.0 else L.fl(L.fl(Mul(2.0, L.fl(L.fl(L.log((n-1) as real)) + L.fl(0.5772156649)))) - L.fl(Div(Mul(2.0, (n-1) as real), n as real))));
  assert forall s: real, n: nat, m: nat {:trigger ScoreFrom(s,n,m,L)} :: n > 0 ==> ScoreFrom(s,n,m,L) == (var c := CN(m,L); L.pow2(if c != 0.0 then L.fl(Div(-L.fl(Div(s, n as real)), c)) else 0.0));
  assert forall n: nat {:trigger Depth(n,L)} :: n > 0 ==> Depth(n,L) == Count(L.log2(n as real));
}
