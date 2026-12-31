// Dafny model of compute() for cry-05-agent-action-audit-trail-aggregator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// The hash is a parameter H from bytes to bytes: the model builds the exact bytes that go into it
// (the two child nodes read from hex and joined, left first) and every property holds for any H.
// The driver passes the kernel's own SHA-256 function.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Step = Step(sibling: seq<int>, left: bool)
datatype Receipt = Receipt(tool: J, exec: seq<int>, index: int, ok: bool, proof: seq<Step>)
datatype Ent = Ent(tool: J, leaf: seq<int>, depth: real)
datatype NE = NoEnt | AnEnt(e: Ent) | Bad
datatype Out = Throws | Out(sroot: seq<int>, mroot: seq<int>, n: int, treeDepth: int, maxDepth: real, aggDepth: real, allOk: bool, receipts: seq<Receipt>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Get(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None
  else if ps[0].0 == k then Some(ps[0].1)
  else Get(ps[1..], k)
}

// JavaScript truthiness of a JSON value.
predicate Truthy(j: J) {
  match j
  case JNull => false
  case JBool(b) => b
  case JNum(r) => r != 0.0
  case JStr(s) => |s| > 0
  case _ => true
}

// h.replace(/^(sha256:|0x)/, '')
function Strip(s: seq<int>): seq<int> {
  if |s| >= 7 && s[..7] == U("sha256:") then s[7..]
  else if |s| >= 2 && s[..2] == U("0x") then s[2..]
  else s
}

predicate IsHex(c: int) { 48 <= c <= 57 || 97 <= c <= 102 }
predicate Hex64(s: seq<int>) { |s| == 64 && forall i :: 0 <= i < 64 ==> IsHex(s[i]) }

function NumAt(ps: seq<(seq<int>, J)>, k: seq<int>): Opt {
  var v := Get(ps, k);
  if v.Some? && v.v.JNum? then v else None
}

function Norm(el: J): NE {
  if el.JStr? then
    (var h := Strip(el.s);
    if Hex64(h) then AnEnt(Ent(JStr(U("unknown")), h, 0.0)) else NoEnt)
  else if el.JObj? then
    (var eh := Get(el.o, U("execution_hash"));
    if eh.None? || !Truthy(eh.v) then NoEnt
    else if !eh.v.JStr? then Bad
    else
      (var h := Strip(eh.v.s);
      var t := Get(el.o, U("tool_id"));
      var c := Get(el.o, U("chain"));
      var cd := if c.Some? && c.v.JObj? then NumAt(c.v.o, U("chain_depth")) else None;
      var d := NumAt(el.o, U("chain_depth"));
      var depth := if cd.Some? then cd.v.r else if d.Some? then d.v.r else 0.0;
      if Hex64(h) then AnEnt(Ent(if t.Some? && Truthy(t.v) then t.v else JStr(U("unknown")), h, depth)) else NoEnt))
  else NoEnt
}

predicate HasBad(arts: seq<J>) decreases |arts| {
  |arts| > 0 && (Norm(arts[0]).Bad? || HasBad(arts[1..]))
}

function Ents(arts: seq<J>): seq<Ent> decreases |arts| {
  if |arts| == 0 then []
  else if Norm(arts[0]).AnEnt? then [Norm(arts[0]).e] + Ents(arts[1..])
  else Ents(arts[1..])
}

// ---- hex and the hash of a pair ----
function DV(c: int): int {
  if 48 <= c <= 57 then c - 48
  else if 97 <= c <= 102 then c - 87
  else if 65 <= c <= 70 then c - 55
  else 0
}
function Bytes(t: seq<int>): seq<int> decreases |t| {
  if |t| < 2 then []
  else [16 * DV(t[0]) + DV(t[1])] + Bytes(t[2..])
}
function HD(d: int): int {
  if d < 10 then 48 + d else 87 + d
}
function HexOf(bs: seq<int>): seq<int> decreases |bs| {
  if |bs| == 0 then []
  else [HD(bs[0] % 256 / 16), HD(bs[0] % 16)] + HexOf(bs[1..])
}
function PairHex(a: seq<int>, b: seq<int>, H: seq<int> -> seq<int>): seq<int> {
  HexOf(H(Bytes(Strip(a)) + Bytes(Strip(b))))
}

// ---- the tree ----
function Next(l: seq<seq<int>>, H: seq<int> -> seq<int>): seq<seq<int>> decreases |l| {
  if |l| == 0 then []
  else if |l| == 1 then [PairHex(l[0], l[0], H)]
  else [PairHex(l[0], l[1], H)] + Next(l[2..], H)
}
lemma NextLen(l: seq<seq<int>>, H: seq<int> -> seq<int>) ensures |Next(l, H)| == (|l| + 1) / 2 decreases |l| {
  if |l| >= 2 { NextLen(l[2..], H); }
}
function Levels(l: seq<seq<int>>, H: seq<int> -> seq<int>): seq<seq<seq<int>>>
  ensures |Levels(l, H)| >= 1 && (|l| > 0 ==> |Levels(l, H)[|Levels(l, H)| - 1]| == 1) decreases |l|
{
  if |l| <= 1 then [l]
  else (NextLen(l, H); [l] + Levels(Next(l, H), H))
}
function At(l: seq<seq<int>>, i: int): seq<int> {
  if 0 <= i < |l| then l[i] else []
}
function Proof(lv: seq<seq<seq<int>>>, i: int): seq<Step> decreases |lv| {
  if |lv| <= 1 then []
  else
    (var right := i % 2 == 1;
    var sib := if right then At(lv[0], i - 1) else if 0 <= i + 1 < |lv[0]| then lv[0][i + 1] else At(lv[0], i);
    [Step(sib, right)] + Proof(lv[1..], i / 2))
}
function Fold(cur: seq<int>, p: seq<Step>, H: seq<int> -> seq<int>): seq<int> decreases |p| {
  if |p| == 0 then cur
  else Fold(if p[0].left then PairHex(p[0].sibling, cur, H) else PairHex(cur, p[0].sibling, H), p[1..], H)
}
const ZEROS: seq<int> := seq(64, i => 48)

function MaxD(es: seq<Ent>, m: real): real decreases |es| {
  if |es| == 0 then m
  else MaxD(es[1..], if es[0].depth > m then es[0].depth else m)
}

function Arts(pp: J): seq<J> {
  var a := if pp.JObj? then Get(pp.o, U("artifacts")) else None;
  if a.Some? && a.v.JArr? then a.v.a else []
}

opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out {
  if pp.None? || pp.v.JNull? then Throws
  else if HasBad(Arts(pp.v)) then Throws
  else
    var es := Ents(Arts(pp.v));
    var leaves := seq(|es|, i requires 0 <= i < |es| => es[i].leaf);
    var lv := Levels(leaves, H);
    var root := if |leaves| == 0 then ZEROS else At(lv[|lv| - 1], 0);
    var rs := seq(|es|, i requires 0 <= i < |es| =>
      Receipt(es[i].tool, U("sha256:") + es[i].leaf, i, Fold(Strip(es[i].leaf), Proof(lv, i), H) == root, Proof(lv, i)));
    var ok := |rs| > 0 && forall i :: 0 <= i < |rs| ==> rs[i].ok;
    var m := MaxD(es, 0.0);
    Out(U("sha256:") + root, U("sha256:") + root, |es|, |lv| - 1, m, m + 1.0, ok, rs)
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Throws? <==> pp.None? || pp.v.JNull? || exists k :: 0 <= k < |SArts(pp)| && SBad(SArts(pp)[k])
  ensures !o.Throws? ==> o.n == |SKept(SArts(pp))| && |o.receipts| == o.n
  ensures !o.Throws? ==> o.sroot == o.mroot
  ensures !o.Throws? ==> o.treeDepth == SLog2(o.n)
  ensures !o.Throws? ==> o.mroot == U("sha256:") + (if o.n == 0 then SZeros() else SFirst(SLevel(SLeaves(pp), o.treeDepth, H)))
  ensures !o.Throws? ==> o.maxDepth == SMax(SKept(SArts(pp)))
  ensures !o.Throws? ==> o.aggDepth == o.maxDepth + 1.0
  ensures !o.Throws? ==> o.allOk == (o.n > 0)
  ensures !o.Throws? ==> forall k :: 0 <= k < |o.receipts| ==> o.receipts[k].index == k && o.receipts[k].ok && o.receipts[k].tool == STool(SKept(SArts(pp))[k]) && o.receipts[k].exec == U("sha256:") + SHex(SKept(SArts(pp))[k])
  ensures !o.Throws? ==> forall k :: 0 <= k < |o.receipts| ==> |o.receipts[k].proof| == o.treeDepth
  ensures !o.Throws? ==> forall k, l :: 0 <= k < |o.receipts| && 0 <= l < |o.receipts[k].proof| ==> o.receipts[k].proof[l] == Step(SSib(SLevel(SLeaves(pp), l, H), SHalf(k, l)), SHalf(k, l) % 2 == 1)
{
  Spec(pp, H);
  o := Compute(pp, H);
}

method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.Throws? <==> pp.None? || pp.v.JNull? || exists k :: 0 <= k < |SArts(pp)| && SBad(SArts(pp)[k]);
  assert !o.Throws? ==> o.n == |SKept(SArts(pp))| && |o.receipts| == o.n;
  assert !o.Throws? ==> o.sroot == o.mroot;
  assert !o.Throws? ==> o.treeDepth == SLog2(o.n);
  assert !o.Throws? ==> o.mroot == U("sha256:") + (if o.n == 0 then SZeros() else SFirst(SLevel(SLeaves(pp), o.treeDepth, H)));
  assert !o.Throws? ==> o.maxDepth == SMax(SKept(SArts(pp)));
  assert !o.Throws? ==> o.aggDepth == o.maxDepth + 1.0;
  assert !o.Throws? ==> o.allOk == (o.n > 0);
  assert !o.Throws? ==> forall k :: 0 <= k < |o.receipts| ==> o.receipts[k].index == k && o.receipts[k].ok && o.receipts[k].tool == STool(SKept(SArts(pp))[k]) && o.receipts[k].exec == U("sha256:") + SHex(SKept(SArts(pp))[k]);
  assert !o.Throws? ==> forall k :: 0 <= k < |o.receipts| ==> |o.receipts[k].proof| == o.treeDepth;
  assert !o.Throws? ==> forall k, l :: 0 <= k < |o.receipts| && 0 <= l < |o.receipts[k].proof| ==> o.receipts[k].proof[l] == Step(SSib(SLevel(SLeaves(pp), l, H), SHalf(k, l)), SHalf(k, l) % 2 == 1);
}

// ---- specification helpers, separate from the model's functions ----
function SGet(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[|ps| - 1].0 == k && SGet(ps[..|ps| - 1], k).None? then Some(ps[|ps| - 1].1) else SGet(ps[..|ps| - 1], k)
}
function SArts(pp: Opt): seq<J> {
  if pp.Some? && pp.v.JObj? && SGet(pp.v.o, U("artifacts")).Some? && SGet(pp.v.o, U("artifacts")).v.JArr? then SGet(pp.v.o, U("artifacts")).v.a else []
}
predicate STruthy(j: J) { !(j == JNull || j == JBool(false) || j == JNum(0.0) || j == JStr([])) }
// One leading "sha256:" or "0x" removed.
function SStrip(s: seq<int>): seq<int> {
  if U("sha256:") <= s then s[7..] else if U("0x") <= s then s[2..] else s
}
predicate SLowHex64(s: seq<int>) { |s| == 64 && forall c :: c in s ==> (48 <= c <= 57 || 97 <= c <= 102) }
// The text an artifact's hash is read from: the artifact itself if it is text, else its execution_hash if that is truthy.
predicate SBad(j: J) { j.JObj? && SGet(j.o, U("execution_hash")).Some? && STruthy(SGet(j.o, U("execution_hash")).v) && !SGet(j.o, U("execution_hash")).v.JStr? }
function SHashText(j: J): seq<int> {
  if j.JStr? then j.s else if j.JObj? && SGet(j.o, U("execution_hash")).Some? && SGet(j.o, U("execution_hash")).v.JStr? then SGet(j.o, U("execution_hash")).v.s else []
}
predicate SKeep(j: J) { (j.JStr? || j.JObj?) && SLowHex64(SStrip(SHashText(j))) }
function SHex(j: J): seq<int> { SStrip(SHashText(j)) }
function STool(j: J): J {
  if j.JObj? && SGet(j.o, U("tool_id")).Some? && STruthy(SGet(j.o, U("tool_id")).v) then SGet(j.o, U("tool_id")).v else JStr(U("unknown"))
}
function SNum(o: Opt): Opt { if o.Some? && o.v.JNum? then o else None }
function SDepth(j: J): real {
  var c := if j.JObj? then SGet(j.o, U("chain")) else None;
  if c.Some? && c.v.JObj? && SNum(SGet(c.v.o, U("chain_depth"))).Some? then SGet(c.v.o, U("chain_depth")).v.r
  else if j.JObj? && SNum(SGet(j.o, U("chain_depth"))).Some? then SGet(j.o, U("chain_depth")).v.r
  else 0.0
}
function SKept(a: seq<J>): seq<J> decreases |a| {
  if |a| == 0 then [] else SKept(a[..|a| - 1]) + (if SKeep(a[|a| - 1]) then [a[|a| - 1]] else [])
}
function SLeaves(pp: Opt): seq<seq<int>> { seq(|SKept(SArts(pp))|, k requires 0 <= k < |SKept(SArts(pp))| => SHex(SKept(SArts(pp))[k])) }
// The largest depth, and 0 when every depth is below 0 or there is none.
function SMax(a: seq<J>): real decreases |a| {
  if |a| == 0 then 0.0 else (var m := SMax(a[..|a| - 1]); if SDepth(a[|a| - 1]) > m then SDepth(a[|a| - 1]) else m)
}
function SZeros(): seq<int> { seq(64, i => 48) }
function SNibble(d: int): int { if d < 10 then 48 + d else 97 + d - 10 }
function SDigit(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 97 + 10 else if 65 <= c <= 70 then c - 65 + 10 else 0 }
// The bytes of hex text: one byte per two digits.
function SBytes(t: seq<int>): seq<int> { seq(|t| / 2, i requires 0 <= i < |t| / 2 => SDigit(t[2 * i]) * 16 + SDigit(t[2 * i + 1])) }
// Lower-case hex of bytes, two digits per byte (a byte is taken modulo 256).
function SHexOf(bs: seq<int>): seq<int> { seq(2 * |bs|, i requires 0 <= i < 2 * |bs| => SNibble(if i % 2 == 0 then bs[i / 2] % 256 / 16 else bs[i / 2] % 16)) }
function SNode(a: seq<int>, b: seq<int>, H: seq<int> -> seq<int>): seq<int> { SHexOf(H(SBytes(SStrip(a)) + SBytes(SStrip(b)))) }
// One level up: node i hashes children 2i and 2i + 1, the last child paired with itself when the count is odd.
function SUp(l: seq<seq<int>>, H: seq<int> -> seq<int>): seq<seq<int>> {
  seq((|l| + 1) / 2, i requires 0 <= i < (|l| + 1) / 2 => SNode(l[2 * i], if 2 * i + 1 < |l| then l[2 * i + 1] else l[2 * i], H))
}
function SLevel(l: seq<seq<int>>, d: nat, H: seq<int> -> seq<int>): seq<seq<int>> decreases d { if d == 0 then l else SLevel(SUp(l, H), d - 1, H) }
function SFirst(l: seq<seq<int>>): seq<int> { if |l| > 0 then l[0] else [] }
// k halved d times, each time rounded down (k divided by 2 to the power d, rounded down).
function SHalf(k: int, d: nat): int decreases d { if d == 0 then k else SHalf(k, d - 1) / 2 }
// Number of halvings (rounding up) to reach one node.
function SLog2(n: int): nat decreases n { if n <= 1 then 0 else 1 + SLog2((n + 1) / 2) }
// The sibling of node i: its left neighbour when i is odd, else its right neighbour, or itself when it is last.
function SSib(l: seq<seq<int>>, i: int): seq<int> {
  if i % 2 == 1 then (if 0 <= i - 1 < |l| then l[i - 1] else []) else if 0 <= i + 1 < |l| then l[i + 1] else if 0 <= i < |l| then l[i] else []
}

// ---- lemmas ----
lemma GetSnoc(p: seq<(seq<int>, J)>, x: (seq<int>, J), k: seq<int>) ensures Get(p + [x], k) == (if Get(p, k).None? && x.0 == k then Some(x.1) else Get(p, k)) decreases |p| {
  if |p| > 0 { assert (p + [x])[1..] == p[1..] + [x]; GetSnoc(p[1..], x, k); }
}
lemma GetEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures SGet(ps, k) == Get(ps, k) decreases |ps| {
  if |ps| > 0 { var p := ps[..|ps| - 1]; assert ps == p + [ps[|ps| - 1]]; GetEq(p, k); GetSnoc(p, ps[|ps| - 1], k); }
}
lemma StripEq(s: seq<int>) ensures SStrip(s) == Strip(s) {}
lemma Hex64Eq(s: seq<int>) ensures Hex64(s) <==> SLowHex64(s) {
  if |s| == 64 {
    if Hex64(s) { forall c | c in s ensures 48 <= c <= 57 || 97 <= c <= 102 { var i :| 0 <= i < |s| && s[i] == c; } }
    if SLowHex64(s) { forall i | 0 <= i < 64 ensures IsHex(s[i]) { assert s[i] in s; } }
  }
}
lemma NormEq(j: J)
  ensures Norm(j).Bad? <==> SBad(j)
  ensures Norm(j).AnEnt? <==> SKeep(j)
  ensures Norm(j).AnEnt? ==> Norm(j).e == Ent(STool(j), SHex(j), SDepth(j))
{
  if j.JObj? {
    GetEq(j.o, U("execution_hash")); GetEq(j.o, U("tool_id")); GetEq(j.o, U("chain")); GetEq(j.o, U("chain_depth"));
    var c := Get(j.o, U("chain"));
    if c.Some? && c.v.JObj? { GetEq(c.v.o, U("chain_depth")); }
  }
  StripEq(SHashText(j)); Hex64Eq(SStrip(SHashText(j)));
}
lemma BadEq(a: seq<J>) ensures HasBad(a) <==> exists k :: 0 <= k < |a| && SBad(a[k]) decreases |a| {
  if |a| > 0 {
    BadEq(a[1..]); NormEq(a[0]);
    if exists k :: 0 <= k < |a| && SBad(a[k]) {
      var k :| 0 <= k < |a| && SBad(a[k]);
      if k > 0 { assert SBad(a[1..][k - 1]); }
    }
  }
}
lemma KeptSnoc(a: seq<J>, x: J) ensures Ents(a + [x]) == Ents(a) + (if Norm(x).AnEnt? then [Norm(x).e] else []) decreases |a| {
  if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; KeptSnoc(a[1..], x); }
}
lemma EntsEq(a: seq<J>)
  ensures |Ents(a)| == |SKept(a)|
  ensures forall k :: 0 <= k < |Ents(a)| ==> Ents(a)[k] == Ent(STool(SKept(a)[k]), SHex(SKept(a)[k]), SDepth(SKept(a)[k])) && SKeep(SKept(a)[k])
  ensures MaxD(Ents(a), 0.0) == SMax(SKept(a))
  decreases |a|
{
  if |a| > 0 {
    var b := a[..|a| - 1]; var x := a[|a| - 1];
    assert a == b + [x];
    EntsEq(b); KeptSnoc(b, x); NormEq(x);
    if SKeep(x) {
      assert SKept(a) == SKept(b) + [x];
      assert (SKept(b) + [x])[..|SKept(b)|] == SKept(b);
      MaxSnoc(Ents(b), Norm(x).e, 0.0);
    } else {
      assert SKept(a) == SKept(b);
      assert Ents(a) == Ents(b);
    }
  }
}
lemma MaxSnoc(es: seq<Ent>, e: Ent, m: real) ensures MaxD(es + [e], m) == (var r := MaxD(es, m); if e.depth > r then e.depth else r) decreases |es| {
  if |es| > 0 { assert (es + [e])[1..] == es[1..] + [e]; MaxSnoc(es[1..], e, if es[0].depth > m then es[0].depth else m); }
}
lemma BytesEq(t: seq<int>) ensures Bytes(t) == SBytes(t) decreases |t| {
  if |t| >= 2 { BytesEq(t[2..]); }
}
lemma HexEq(bs: seq<int>) ensures HexOf(bs) == SHexOf(bs) decreases |bs| {
  if |bs| > 0 { HexEq(bs[1..]); }
}
lemma PairEq(a: seq<int>, b: seq<int>, H: seq<int> -> seq<int>) ensures PairHex(a, b, H) == SNode(a, b, H) {
  BytesEq(Strip(a)); BytesEq(Strip(b)); StripEq(a); StripEq(b); HexEq(H(Bytes(Strip(a)) + Bytes(Strip(b))));
}
lemma NextAt(l: seq<seq<int>>, H: seq<int> -> seq<int>, j: nat) requires j < (|l| + 1) / 2
  ensures |Next(l, H)| == (|l| + 1) / 2 && Next(l, H)[j] == PairHex(l[2 * j], if 2 * j + 1 < |l| then l[2 * j + 1] else l[2 * j], H) decreases |l|
{
  NextLen(l, H);
  if j > 0 { NextAt(l[2..], H, j - 1); }
}
lemma NextEq(l: seq<seq<int>>, H: seq<int> -> seq<int>) ensures Next(l, H) == SUp(l, H) {
  NextLen(l, H);
  forall j | 0 <= j < (|l| + 1) / 2 ensures Next(l, H)[j] == SUp(l, H)[j] {
    NextAt(l, H, j); PairEq(l[2 * j], if 2 * j + 1 < |l| then l[2 * j + 1] else l[2 * j], H);
  }
}
lemma LevelsEq(l: seq<seq<int>>, H: seq<int> -> seq<int>)
  ensures |Levels(l, H)| == SLog2(|l|) + 1
  ensures forall d :: 0 <= d < |Levels(l, H)| ==> Levels(l, H)[d] == SLevel(l, d, H)
  ensures |l| > 0 ==> |Levels(l, H)[|Levels(l, H)| - 1]| == 1
  decreases |l|
{
  if |l| > 1 {
    NextLen(l, H); NextEq(l, H); LevelsEq(Next(l, H), H);
    forall d | 0 < d < |Levels(l, H)| ensures Levels(l, H)[d] == SLevel(l, d, H) { assert Levels(l, H)[d] == Levels(Next(l, H), H)[d - 1]; }
  }
}
lemma HalfShift(k: int, d: nat) ensures SHalf(k / 2, d) == SHalf(k, d + 1) decreases d {
  if d > 0 { HalfShift(k, d - 1); }
}
lemma ProofAt(l: seq<seq<int>>, H: seq<int> -> seq<int>, k: nat)
  ensures |Proof(Levels(l, H), k)| == |Levels(l, H)| - 1
  ensures forall d :: 0 <= d < |Levels(l, H)| - 1 ==> Proof(Levels(l, H), k)[d] == Step(SSib(SLevel(l, d, H), SHalf(k, d)), SHalf(k, d) % 2 == 1)
  decreases |l|
{
  if |l| > 1 {
    NextLen(l, H); NextEq(l, H);
    var lv := Levels(l, H);
    assert lv[1..] == Levels(Next(l, H), H);
    ProofAt(Next(l, H), H, k / 2);
    forall d | 0 < d < |lv| - 1 ensures Proof(lv, k)[d] == Step(SSib(SLevel(l, d, H), SHalf(k, d)), SHalf(k, d) % 2 == 1) {
      assert Proof(lv, k)[d] == Proof(Levels(Next(l, H), H), k / 2)[d - 1];
      HalfShift(k, d - 1);
    }
  }
}
lemma PathOk(l: seq<seq<int>>, H: seq<int> -> seq<int>, i: nat) requires i < |l|
  ensures Fold(l[i], Proof(Levels(l, H), i), H) == Levels(l, H)[|Levels(l, H)| - 1][0]
  decreases |l|
{
  if |l| > 1 {
    NextLen(l, H);
    var lv := Levels(l, H); var nx := Next(l, H);
    assert lv[1..] == Levels(nx, H);
    NextAt(l, H, i / 2);
    PathOk(nx, H, i / 2);
  }
}
lemma StripHex(s: seq<int>) requires SLowHex64(s) ensures Strip(s) == s {
  assert s[0] in s; assert s[1] in s;
}
lemma Spec(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H);
    (o.Throws? <==> pp.None? || pp.v.JNull? || exists k :: 0 <= k < |SArts(pp)| && SBad(SArts(pp)[k])) &&
    (!o.Throws? ==> (o.n == |SKept(SArts(pp))| && |o.receipts| == o.n && o.sroot == o.mroot && o.treeDepth == SLog2(o.n) &&
      o.mroot == U("sha256:") + (if o.n == 0 then SZeros() else SFirst(SLevel(SLeaves(pp), o.treeDepth, H))) &&
      o.maxDepth == SMax(SKept(SArts(pp))) && o.aggDepth == o.maxDepth + 1.0 && o.allOk == (o.n > 0) &&
      (forall k :: 0 <= k < |o.receipts| ==> o.receipts[k].index == k && o.receipts[k].ok && o.receipts[k].tool == STool(SKept(SArts(pp))[k]) && o.receipts[k].exec == U("sha256:") + SHex(SKept(SArts(pp))[k])) &&
      (forall k :: 0 <= k < |o.receipts| ==> |o.receipts[k].proof| == o.treeDepth) &&
      (forall k, l :: 0 <= k < |o.receipts| && 0 <= l < |o.receipts[k].proof| ==> o.receipts[k].proof[l] == Step(SSib(SLevel(SLeaves(pp), l, H), SHalf(k, l)), SHalf(k, l) % 2 == 1))))
{
  reveal Compute();
  if pp.Some? && !pp.v.JNull? {
    var a := Arts(pp.v);
    if pp.v.JObj? { GetEq(pp.v.o, U("artifacts")); }
    assert a == SArts(pp);
    BadEq(a);
    if !HasBad(a) {
      var o := Compute(pp, H);
      var es := Ents(a);
      EntsEq(a);
      var leaves := seq(|es|, i requires 0 <= i < |es| => es[i].leaf);
      assert leaves == SLeaves(pp);
      var lv := Levels(leaves, H);
      LevelsEq(leaves, H);
      var root := if |leaves| == 0 then ZEROS else At(lv[|lv| - 1], 0);
      assert |leaves| == 0 ==> ZEROS == SZeros();
      forall k | 0 <= k < |es| ensures Fold(Strip(es[k].leaf), Proof(lv, k), H) == root && |Proof(lv, k)| == o.treeDepth
        && forall d :: 0 <= d < |Proof(lv, k)| ==> Proof(lv, k)[d] == Step(SSib(SLevel(leaves, d, H), SHalf(k, d)), SHalf(k, d) % 2 == 1) {
        StripHex(es[k].leaf); PathOk(leaves, H, k); ProofAt(leaves, H, k);
      }
    }
  }
}

// ---- witnesses ----
function H0(b: seq<int>): seq<int> { if |b| > 0 then b[..1] else [] }
const A1: seq<int> := seq(64, i => if i == 63 then 49 else 48)
const A2: seq<int> := seq(64, i => if i == 63 then 50 else 48)
const A3: seq<int> := seq(64, i => if i == 63 then 51 else 48)

lemma HexA(c: int) requires 1 <= c <= 3 ensures SLowHex64(seq(64, i => if i == 63 then 48 + c else 48)) {
  var s := seq(64, i => if i == 63 then 48 + c else 48);
  forall i | 0 <= i < 64 ensures IsHex(s[i]) {}
  Hex64Eq(s);
}
// No artifacts: the all-zero root, depth 0, no receipts and not verified.
lemma WitnessEmpty(H: seq<int> -> seq<int>)
{
  var pp := Some(JObj([(U("artifacts"), JArr([]))]));
  Spec(pp, H);
  assert SGet(pp.v.o, U("artifacts")) == Some(JArr([]));
  var o := Compute(pp, H);
  assert o == Out(U("sha256:") + SZeros(), U("sha256:") + SZeros(), 0, 0, 0.0, 1.0, false, []);
}
// The hash input is the two children's bytes, left first; with a hash that keeps the first byte,
// the parent of A1 and A2 is "00"; with three leaves the last one is its own sibling.
lemma WitnessTree()
{
  HexA(1); HexA(2); StripHex(A1); StripEq(A1); StripHex(A2); StripEq(A2);
  assert Strip(A1) == A1 && SStrip(A1) == A1 && SStrip(A2) == A2;
  assert SBytes(A1)[0] == 0;
  assert SNode(A1, A2, H0) == U("00");
  assert SUp([A1, A2], H0) == [SNode(A1, A2, H0)];
  assert SSib([A1, A2, A3], 2) == A3 && SSib([A1, A2, A3], 1) == A1 && SLog2(3) == 2;
}
// An object whose execution_hash is a number makes the kernel throw.
lemma WitnessThrow(H: seq<int> -> seq<int>)
{
  var e := JObj([(U("execution_hash"), JNum(5.0))]);
  var bad := Some(JObj([(U("artifacts"), JArr([JStr(A1), e]))]));
  assert SGet(e.o, U("execution_hash")) == Some(JNum(5.0));
  assert SBad(e);
  assert SGet(bad.v.o, U("artifacts")) == Some(JArr([JStr(A1), e]));
  assert SArts(bad)[1] == e;
  Spec(bad, H);
  assert Compute(bad, H).Throws?;
}
