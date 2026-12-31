// Dafny model of compute() for art-814-qf-pairwise-recompute.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// All arithmetic is on exact integers, as the kernel's BigInt arithmetic is.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
opaque function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MInt = NoInt | AnInt(n: int)

datatype Proj = Proj(id: seq<int>, count: int, total: int, sub: int, mt: int, closed: MInt, matches: bool)
datatype Out =
  | Refused(error: seq<int>, detail: seq<int>, note: seq<int>)
  | Ok(mode: seq<int>, allocation: seq<int>, pool: int, projects: seq<Proj>, given: int, undistributed: int, allEq: bool, within: bool,
       sqrtText: seq<int>, digits: int, pairText: seq<int>, allocText: seq<int>, leftover: int, tolLabel: seq<int>,
       rows: int, ncon: int, nproj: int, pairs: int, m: MInt, capRows: int, capCons: int, capProjs: int, warnings: seq<seq<int>>, note: seq<int>)

const NOTE: seq<int> := U("Reproduces the published formula on your data. It does not detect sybils. The result is within tolerance of a published round only when the round used the same inputs and the same rounding, never identical by construction.")
const PAIR_TEXT: seq<int> := U("each coefficient-weighted term is floored once per contributor pair and project, then doubled for the ordered pair")
const PLAIN_PAIR_TEXT: seq<int> := U("not applicable in plain mode")
const CAP_TEXT: seq<int> := U("raw subsidy floored to whole minor units; the unspent remainder is reported as undistributed")
const LR_TEXT: seq<int> := U("pool share floored per project, then the leftover minor units go one each to the largest remainders (ties to the project id that sorts first)")
const MAX_SAFE: int := 9007199254740991
const CAP_AMOUNT: int := 1000000000000

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
predicate Nullish(v: Opt) { v.None? || v.v == JNull }

// Number.isSafeInteger(v) && v >= 0
predicate NonNegInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && 0.0 <= v.v.r <= MAX_SAFE as real }
function IntOf(v: Opt): int requires v.Some? && v.v.JNum? { v.v.r.Floor }

predicate IdChar(c: int) { ('A' as int <= c <= 'Z' as int) || ('a' as int <= c <= 'z' as int) || ('0' as int <= c <= '9' as int) || c == '_' as int || c == '-' as int }
predicate IdOk(v: Opt) { v.Some? && v.v.JStr? && 1 <= |v.v.s| <= 32 && forall i :: 0 <= i < |v.v.s| ==> IdChar(v.v.s[i]) }

function Dec(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else Dec(n / 10) + ['0' as int + n % 10] }
function Pow10(n: nat): nat ensures Pow10(n) >= 1 decreases n { if n == 0 then 1 else 10 * Pow10(n - 1) }

// String comparison by UTF-16 code units, as the default Array sort does.
predicate Lt(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then a[0] < b[0]
  else Lt(a[1..], b[1..])
}
// Insert into a sorted list of distinct texts (a Set, sorted at the end).
function InsertNew(s: seq<seq<int>>, x: seq<int>): seq<seq<int>> decreases |s| {
  if |s| == 0 then [x] else if Lt(x, s[0]) then [x] + s else [s[0]] + InsertNew(s[1..], x)
}
function Insert(s: seq<seq<int>>, x: seq<int>): seq<seq<int>> { if x in s then s else InsertNew(s, x) }

datatype Acc = Acc(keys: map<(seq<int>, seq<int>), nat>, projs: seq<seq<int>>, cons: seq<seq<int>>)
datatype Rows = RErr(code: seq<int>, detail: seq<int>) | ROk(acc: Acc)

function Fold(rows: seq<J>, i: nat, acc: Acc): Rows requires i <= |rows| decreases |rows| - i {
  if i == |rows| then ROk(acc)
  else
    var row := Some(rows[i]);
    if !(rows[i].JObj? || rows[i].JArr?) then RErr(U("BAD_CONTRIBUTION"), U("row ") + Dec(i) + U(" is not an object"))
    else if !IdOk(Get(row, U("project"))) then RErr(U("BAD_PROJECT_ID"), U("row ") + Dec(i) + U(" project must match [A-Za-z0-9_-]{1,32}"))
    else if !IdOk(Get(row, U("contributor"))) then RErr(U("BAD_CONTRIBUTOR_ID"), U("row ") + Dec(i) + U(" contributor must be a pseudonymous label matching [A-Za-z0-9_-]{1,32}"))
    else if !(NonNegInt(Get(row, U("amount"))) && IntOf(Get(row, U("amount"))) >= 1 && IntOf(Get(row, U("amount"))) <= CAP_AMOUNT) then RErr(U("BAD_AMOUNT"), U("row ") + Dec(i) + U(" amount must be an integer of minor units from 1 to 1000000000000"))
    else
      var p := Get(row, U("project")).v.s;
      var c := Get(row, U("contributor")).v.s;
      var agg := (if (p, c) in acc.keys then acc.keys[(p, c)] else 0) + IntOf(Get(row, U("amount")));
      if agg > MAX_SAFE then RErr(U("BAD_AMOUNT"), U("aggregate amount overflow"))
      else Fold(rows, i + 1, Acc(acc.keys[(p, c) := agg], Insert(acc.projs, p), Insert(acc.cons, c)))
}

// Exact integer square root, floor(sqrt(n)).
function IsqrtB(n: nat, lo: nat, hi: nat): nat
  requires lo < hi && lo * lo <= n < hi * hi
  ensures IsqrtB(n, lo, hi) * IsqrtB(n, lo, hi) <= n < (IsqrtB(n, lo, hi) + 1) * (IsqrtB(n, lo, hi) + 1)
  decreases hi - lo
{
  if lo + 1 == hi then lo
  else
    var mid := (lo + hi) / 2;
    if mid * mid <= n then IsqrtB(n, mid, hi) else IsqrtB(n, lo, mid)
}
function Isqrt(n: nat): nat ensures Isqrt(n) * Isqrt(n) <= n < (Isqrt(n) + 1) * (Isqrt(n) + 1) { SqGrow(n); IsqrtB(n, 0, n + 1) }

function Sum(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else Sum(s[..|s| - 1]) + s[|s| - 1] }
function SumSq(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else SumSq(s[..|s| - 1]) + s[|s| - 1] * s[|s| - 1] }
function CountPos(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else CountPos(s[..|s| - 1]) + (if s[|s| - 1] > 0 then 1 else 0) }

function Amt(keys: map<(seq<int>, seq<int>), nat>, p: seq<int>, c: seq<int>): nat { if (p, c) in keys then keys[(p, c)] else 0 }

predicate Rect(V: seq<seq<nat>>, m: nat) { forall p :: 0 <= p < |V| ==> |V[p]| == m }

// t for the contributor pair (i, j): the sum over shared projects of v[p][i] * v[p][j], and the number of shared projects.
function T(V: seq<seq<nat>>, m: nat, i: nat, j: nat, k: nat): nat requires Rect(V, m) && i < m && j < m && k <= |V| decreases k {
  if k == 0 then 0 else T(V, m, i, j, k - 1) + (if V[k - 1][i] > 0 && V[k - 1][j] > 0 then V[k - 1][i] * V[k - 1][j] else 0)
}
function Shared(V: seq<seq<nat>>, m: nat, i: nat, j: nat, k: nat): nat requires Rect(V, m) && i < m && j < m && k <= |V| decreases k {
  if k == 0 then 0 else Shared(V, m, i, j, k - 1) + (if V[k - 1][i] > 0 && V[k - 1][j] > 0 then 1 else 0)
}
function Term(V: seq<seq<nat>>, m: nat, p: nat, i: nat, j: nat, ms2: nat): int requires Rect(V, m) && p < |V| && i < m && j < m && ms2 >= 1 {
  if V[p][i] > 0 && V[p][j] > 0 then 2 * ((ms2 * V[p][i] * V[p][j]) / (ms2 + T(V, m, i, j, |V|))) else 0
}
function InnerJ(V: seq<seq<nat>>, m: nat, p: nat, i: nat, j: nat, ms2: nat): int requires Rect(V, m) && p < |V| && i < m && ms2 >= 1 decreases m - j {
  if j >= m then 0 else Term(V, m, p, i, j, ms2) + InnerJ(V, m, p, i, j + 1, ms2)
}
function OuterI(V: seq<seq<nat>>, m: nat, p: nat, i: nat, ms2: nat): int requires Rect(V, m) && p < |V| && ms2 >= 1 decreases m - i {
  if i >= m then 0 else InnerJ(V, m, p, i, i + 1, ms2) + OuterI(V, m, p, i + 1, ms2)
}
function PairsJ(V: seq<seq<nat>>, m: nat, i: nat, j: nat): int requires Rect(V, m) && i < m decreases m - j {
  if j >= m then 0 else (if Shared(V, m, i, j, |V|) > 0 then 1 else 0) + PairsJ(V, m, i, j + 1)
}
function PairsI(V: seq<seq<nat>>, m: nat, i: nat): int requires Rect(V, m) decreases m - i {
  if i >= m then 0 else PairsJ(V, m, i, i + 1) + PairsI(V, m, i + 1)
}

// The unpicked index with the largest remainder; equal remainders go to the lower index.
function BestFrom(rem: seq<int>, picked: seq<bool>, i: nat, b: int): int
  requires |rem| == |picked| && i <= |rem| && -1 <= b < |rem| && (b >= 0 ==> !picked[b]) && (b < 0 ==> false !in picked[..i])
  ensures 0 <= BestFrom(rem, picked, i, b) < |rem| || (b < 0 && false !in picked)
  ensures 0 <= BestFrom(rem, picked, i, b) < |rem| ==> !picked[BestFrom(rem, picked, i, b)]
  decreases |rem| - i
{
  if i == |rem| then (assert picked[..i] == picked; b)
  else
    var nb := if !picked[i] && (b < 0 || rem[i] > rem[b]) then i else b;
    assert picked[..i + 1] == picked[..i] + [picked[i]];
    BestFrom(rem, picked, i + 1, nb)
}
function Best(rem: seq<int>, picked: seq<bool>): nat requires |rem| == |picked| && false in picked ensures Best(rem, picked) < |rem| && !picked[Best(rem, picked)] {
  BestFrom(rem, picked, 0, -1)
}
function Distribute(m: seq<int>, rem: seq<int>, picked: seq<bool>, left: int): seq<int>
  requires |m| == |rem| == |picked|
  ensures |Distribute(m, rem, picked, left)| == |m|
  decreases if left > 0 then left else 0
{
  if left <= 0 || false !in picked then m
  else
    var b := Best(rem, picked);
    Distribute(m[b := m[b] + 1], rem, picked[b := true], left - 1)
}

datatype Alloc = Alloc(matches: seq<int>, leftover: int, scaled: bool)

function Allocate(subs: seq<int>, pool: int, s2: nat, cap: bool): Alloc requires s2 >= 1 {
  var total := Sum(subs);
  var n := |subs|;
  if total == 0 then Alloc(seq(n, p => 0), 0, false)
  else if cap && total <= pool * s2 then Alloc(seq(n, p requires 0 <= p < n => subs[p] / s2), 0, false)
  else
    var base := seq(n, p requires 0 <= p < n => (pool * subs[p]) / total);
    var rem := seq(n, p requires 0 <= p < n => (pool * subs[p]) % total);
    var left := pool - Sum(base);
    Alloc(Distribute(base, rem, seq(n, p => false), left), left, cap)
}

function Singles(ps: seq<Proj>): seq<seq<int>> decreases |ps| {
  if |ps| == 0 then []
  else
    var q := ps[|ps| - 1];
    Singles(ps[..|ps| - 1]) + (if q.count == 1 then [U("SINGLE_CONTRIBUTOR_PROJECT_") + q.id] else [])
}

function MkA(acc: Acc): seq<seq<nat>> {
  seq(|acc.projs|, p requires 0 <= p < |acc.projs| => seq(|acc.cons|, c requires 0 <= c < |acc.cons| => Amt(acc.keys, acc.projs[p], acc.cons[c])))
}
// v[p][c]: floor(sqrt(amount) * 10^digits), or 0 when the contributor gave nothing.
function MkV(A: seq<seq<nat>>, s2: nat): seq<seq<nat>> {
  seq(|A|, p requires 0 <= p < |A| => seq(|A[p]|, c requires 0 <= c < |A[p]| => if A[p][c] == 0 then 0 else Isqrt(A[p][c] * s2)))
}
function MkSubs(V: seq<seq<nat>>, m: nat, plain: bool, ms2: nat): seq<int> requires Rect(V, m) && ms2 >= 1 {
  seq(|V|, p requires 0 <= p < |V| => if plain then Sum(V[p]) * Sum(V[p]) - SumSq(V[p]) else OuterI(V, m, p, 0, ms2))
}
predicate Exact(A: seq<seq<nat>>) { forall p, c :: 0 <= p < |A| && 0 <= c < |A[p]| ==> Isqrt(A[p][c]) * Isqrt(A[p][c]) == A[p][c] }
function Roots(a: seq<nat>): seq<int> { seq(|a|, c requires 0 <= c < |a| => Isqrt(a[c])) }
function MkProj(id: seq<int>, a: seq<nat>, sub: int, mt: int, withClosed: bool, s2: nat): Proj {
  var cl := if withClosed then AnInt((Sum(Roots(a)) * Sum(Roots(a)) - Sum(a)) * s2) else NoInt;
  Proj(id, CountPos(a), Sum(a), sub, mt, cl, cl == AnInt(sub))
}
opaque function MkProjects(projs: seq<seq<int>>, A: seq<seq<nat>>, subs: seq<int>, mts: seq<int>, withClosed: bool, s2: nat): seq<Proj> requires |projs| == |A| == |subs| == |mts| {
  seq(|projs|, p requires 0 <= p < |projs| => MkProj(projs[p], A[p], subs[p], mts[p], withClosed, s2))
}

opaque function Core(rowsN: nat, acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>): Out
  requires plain || mp >= 1
{
  var n := |acc.projs|; var m := |acc.cons|;
  var s2 := Pow10(2 * digits);
  var A := MkA(acc);
  var V := MkV(A, s2);
  assert Rect(V, m);
  var ms2: nat := if plain then 1 else mp * s2;
  var subs := MkSubs(V, m, plain, ms2);
  var pairs := if plain then 0 else PairsI(V, m, 0);
  var total := Sum(subs);
  var al := Allocate(subs, pool, s2, cap);
  var given := Sum(al.matches);
  var withClosed := plain && Exact(A);
  var projects := MkProjects(acc.projs, A, subs, al.matches, withClosed, s2);
  var head := if total == 0 then [U("NO_SUBSIDY_COMPUTED")] else if al.scaled then [U("SUBSIDY_SCALED_DOWN_TO_POOL")] else [];
  var warnings := head + Singles(projects) + (if withClosed then [U("CLOSED_FORM_IDENTITY_CHECKED")] else []);
  Ok(mode, allocation, pool, projects, given, pool - given, given == pool, given <= pool,
     U("each square root is floor(sqrt(amount) * 10^") + Dec(digits) + U(") by exact integer square root; the result is a lower bound with error below 10^-") + Dec(digits) + U(" per root"),
     digits, if plain then PLAIN_PAIR_TEXT else PAIR_TEXT, if cap && !al.scaled && total > 0 then CAP_TEXT else LR_TEXT, al.leftover, U("within tolerance"),
     rowsN, m, n, pairs, if plain then NoInt else AnInt(mp), 200, 40, 20, warnings, NOTE)
}

opaque function Compute(pp: Opt): Out {
  var modeV := Get(pp, U("mode"));
  var mode := if Nullish(modeV) then U("plain") else if modeV.v.JStr? then modeV.v.s else [];
  if Nullish(modeV) == false && !(modeV.v == JStr(U("plain")) || modeV.v == JStr(U("pairwise_bounded"))) then Refused(U("BAD_MODE"), U("mode must be plain or pairwise_bounded"), NOTE)
  else
  var allocV := Get(pp, U("allocation"));
  if !Nullish(allocV) && !(allocV.v == JStr(U("normalize_to_pool")) || allocV.v == JStr(U("cap_at_pool"))) then Refused(U("BAD_ALLOCATION"), U("allocation must be normalize_to_pool or cap_at_pool"), NOTE)
  else
  var allocation := if Nullish(allocV) then U("normalize_to_pool") else allocV.v.s;
  var digV := Get(pp, U("sqrt_scale_digits"));
  if !Nullish(digV) && !(NonNegInt(digV) && IntOf(digV) <= 9) then Refused(U("BAD_SCALE_DIGITS"), U("sqrt_scale_digits must be an integer from 0 to 9"), NOTE)
  else
  var digits: nat := if Nullish(digV) then 6 else IntOf(digV);
  var poolV := Get(pp, U("matching_pool"));
  if !(NonNegInt(poolV) && IntOf(poolV) <= 1000000000000) then Refused(U("BAD_POOL"), U("matching_pool must be a non-negative integer of minor units up to 1000000000000"), NOTE)
  else
  var plain := mode == U("plain");
  var mV := Get(pp, U("pairwise_m"));
  if !plain && !(NonNegInt(mV) && IntOf(mV) >= 1 && IntOf(mV) <= 1000000000000) then Refused(U("BAD_M"), U("pairwise_m must be an integer of minor units from 1 to 1000000000000"), NOTE)
  else
  var mp: nat := if plain then 0 else IntOf(mV);
  var rowsV := Get(pp, U("contributions"));
  if !(rowsV.Some? && rowsV.v.JArr? && |rowsV.v.a| > 0) then Refused(U("BAD_CONTRIBUTIONS"), U("contributions must be a non-empty array"), NOTE)
  else if |rowsV.v.a| > 200 then Refused(U("TOO_MANY_CONTRIBUTIONS"), U("at most 200 contribution rows"), NOTE)
  else
  var r := Fold(rowsV.v.a, 0, Acc(map[], [], []));
  if r.RErr? then Refused(r.code, r.detail, NOTE)
  else if |r.acc.projs| > 20 then Refused(U("TOO_MANY_PROJECTS"), U("at most 20 projects"), NOTE)
  else if |r.acc.cons| > 40 then Refused(U("TOO_MANY_CONTRIBUTORS"), U("at most 40 contributors"), NOTE)
  else Core(|rowsV.v.a|, r.acc, plain, allocation == U("cap_at_pool"), digits, IntOf(poolV), mp, mode, allocation)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.note == NOTE
  ensures !SModeOk(pp) ==> o.Refused? && o.error == ST46 && o.detail == ST14
  ensures SModeOk(pp) && !SAllocOk(pp) ==> o.Refused? && o.error == ST35 && o.detail == ST9
  ensures SModeOk(pp) && SAllocOk(pp) && !SDigOk(pp) ==> o.Refused? && o.error == ST31 && o.detail == ST10
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && !SInt(SMem(pp, ST38), 0, 1000000000000) ==> o.Refused? && o.error == ST45 && o.detail == ST5
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && SPw(pp) && !SInt(SMem(pp, ST41), 1, 1000000000000) ==> o.Refused? && o.error == ST50 && o.detail == ST7
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && !(SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| >= 1) ==> o.Refused? && o.error == ST27 && o.detail == ST13
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| > 200 ==> o.Refused? && o.error == ST21 && o.detail == ST15
  ensures STop(pp) ==> forall r :: 0 <= r < |SRows(pp)| && SRowCode(SRows(pp)[r]) != [] && (forall k :: 0 <= k < r ==> SRowCode(SRows(pp)[k]) == []) ==> o.Refused? && o.error == SRowCode(SRows(pp)[r]) && o.detail == ST52 + SDec(r) + SRowText(SRowCode(SRows(pp)[r]))
  ensures STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| > 20 ==> o.Refused? && o.error == ST30 && o.detail == ST24
  ensures STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| > 40 ==> o.Refused? && o.error == ST22 && o.detail == ST20
  ensures o.Ok? <==> STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| <= 40
  ensures o.Ok? ==> o.mode == (if SPw(pp) then ST34 else ST49) && o.allocation == (if SCap(pp) then ST39 else ST28) && o.digits == SDig(pp) && o.pool == SIntV(SMem(pp, ST38)) && o.m == (if SPw(pp) then AnInt(SIntV(SMem(pp, ST41))) else NoInt) && o.rows == |SRows(pp)| && o.ncon == |SCS(SRows(pp))| && o.nproj == |o.projects| && o.capRows == 200 && o.capCons == 40 && o.capProjs == 20 && o.tolLabel == ST33
  ensures o.Ok? ==> 0 <= o.digits <= 9 && o.sqrtText == SSqrtText(o.digits) && o.pairText == (if o.mode == ST49 then ST17 else ST2)
  ensures o.Ok? ==> SSorted(o.projects) && SIds(o.projects) == SPS(SRows(pp))
  ensures o.Ok? ==> forall q :: q in o.projects ==> q.total == SRowSum(SRows(pp), q.id) && 1 <= q.count <= o.ncon
  ensures o.Ok? ==> forall q :: q in o.projects ==> q.sub >= 0 && q.sub % 2 == 0 && (q.count == 1 ==> q.sub == 0) && (o.mode == ST49 && q.count >= 2 ==> q.sub > 0)
  ensures o.Ok? ==> forall q :: q in o.projects ==> (q.closed.AnInt? <==> o.mode == ST49 && SSquares(SRows(pp))) && (q.closed.AnInt? ==> q.matches)
  ensures o.Ok? ==> o.given == SMtT(o.projects) && o.undistributed == o.pool - o.given && o.allEq == (o.given == o.pool) && o.within == (o.given <= o.pool)
  ensures o.Ok? ==> o.given <= o.pool
  ensures o.Ok? && SSubT(o.projects) == 0 ==> (forall q :: q in o.projects ==> q.mt == 0) && o.leftover == 0 && o.allocText == ST1
  ensures o.Ok? && SSubT(o.projects) > 0 && o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits) ==> (forall q :: q in o.projects ==> q.mt * STen(2 * o.digits) <= q.sub < q.mt * STen(2 * o.digits) + STen(2 * o.digits)) && o.leftover == 0 && o.allocText == ST3
  ensures o.Ok? && SSubT(o.projects) > 0 && !(o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits)) ==> o.given == o.pool && (forall q :: q in o.projects ==> q.mt * SSubT(o.projects) - SSubT(o.projects) <= o.pool * q.sub < q.mt * SSubT(o.projects) + SSubT(o.projects)) && o.leftover == o.pool - SFloorT(o.projects, o.pool, SSubT(o.projects)) && o.allocText == ST1
  ensures o.Ok? && SSubT(o.projects) > 0 && !(o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits)) ==> forall i, j :: 0 <= i < |o.projects| && 0 <= j < |o.projects| && SBump(o, i) && !SBump(o, j) ==> SRem(o, i) > SRem(o, j) || (SRem(o, i) == SRem(o, j) && i < j)
  ensures o.Ok? ==> o.warnings == (if SSubT(o.projects) == 0 then [ST23] else if o.allocation == ST39 && SSubT(o.projects) > o.pool * STen(2 * o.digits) then [ST19] else []) + SSingles(o.projects) + (if o.mode == ST49 && SSquares(SRows(pp)) then [ST16] else [])
  ensures o.Ok? ==> (o.mode == ST49 ==> o.pairs == 0) && 0 <= o.pairs <= o.ncon * (o.ncon - 1) / 2
{
  GTop(pp); GRows(pp); GOk1(pp); GOk2(pp); GOk3(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.note == NOTE;
  assert !SModeOk(pp) ==> o.Refused? && o.error == ST46 && o.detail == ST14;
  assert SModeOk(pp) && !SAllocOk(pp) ==> o.Refused? && o.error == ST35 && o.detail == ST9;
  assert SModeOk(pp) && SAllocOk(pp) && !SDigOk(pp) ==> o.Refused? && o.error == ST31 && o.detail == ST10;
  assert SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && !SInt(SMem(pp, ST38), 0, 1000000000000) ==> o.Refused? && o.error == ST45 && o.detail == ST5;
  assert SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && SPw(pp) && !SInt(SMem(pp, ST41), 1, 1000000000000) ==> o.Refused? && o.error == ST50 && o.detail == ST7;
  assert SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && !(SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| >= 1) ==> o.Refused? && o.error == ST27 && o.detail == ST13;
  assert SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| > 200 ==> o.Refused? && o.error == ST21 && o.detail == ST15;
  assert STop(pp) ==> forall r :: 0 <= r < |SRows(pp)| && SRowCode(SRows(pp)[r]) != [] && (forall k :: 0 <= k < r ==> SRowCode(SRows(pp)[k]) == []) ==> o.Refused? && o.error == SRowCode(SRows(pp)[r]) && o.detail == ST52 + SDec(r) + SRowText(SRowCode(SRows(pp)[r]));
  assert STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| > 20 ==> o.Refused? && o.error == ST30 && o.detail == ST24;
  assert STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| > 40 ==> o.Refused? && o.error == ST22 && o.detail == ST20;
  assert o.Ok? <==> STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| <= 40;
  assert o.Ok? ==> o.mode == (if SPw(pp) then ST34 else ST49) && o.allocation == (if SCap(pp) then ST39 else ST28) && o.digits == SDig(pp) && o.pool == SIntV(SMem(pp, ST38)) && o.m == (if SPw(pp) then AnInt(SIntV(SMem(pp, ST41))) else NoInt) && o.rows == |SRows(pp)| && o.ncon == |SCS(SRows(pp))| && o.nproj == |o.projects| && o.capRows == 200 && o.capCons == 40 && o.capProjs == 20 && o.tolLabel == ST33;
  assert o.Ok? ==> 0 <= o.digits <= 9 && o.sqrtText == SSqrtText(o.digits) && o.pairText == (if o.mode == ST49 then ST17 else ST2);
  assert o.Ok? ==> SSorted(o.projects) && SIds(o.projects) == SPS(SRows(pp));
  assert o.Ok? ==> forall q :: q in o.projects ==> q.total == SRowSum(SRows(pp), q.id) && 1 <= q.count <= o.ncon;
  assert o.Ok? ==> forall q :: q in o.projects ==> q.sub >= 0 && q.sub % 2 == 0 && (q.count == 1 ==> q.sub == 0) && (o.mode == ST49 && q.count >= 2 ==> q.sub > 0);
  assert o.Ok? ==> forall q :: q in o.projects ==> (q.closed.AnInt? <==> o.mode == ST49 && SSquares(SRows(pp))) && (q.closed.AnInt? ==> q.matches);
  assert o.Ok? ==> o.given == SMtT(o.projects) && o.undistributed == o.pool - o.given && o.allEq == (o.given == o.pool) && o.within == (o.given <= o.pool);
  assert o.Ok? ==> o.given <= o.pool;
  assert o.Ok? && SSubT(o.projects) == 0 ==> (forall q :: q in o.projects ==> q.mt == 0) && o.leftover == 0 && o.allocText == ST1;
  assert o.Ok? && SSubT(o.projects) > 0 && o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits) ==> (forall q :: q in o.projects ==> q.mt * STen(2 * o.digits) <= q.sub < q.mt * STen(2 * o.digits) + STen(2 * o.digits)) && o.leftover == 0 && o.allocText == ST3;
  assert o.Ok? && SSubT(o.projects) > 0 && !(o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits)) ==> o.given == o.pool && (forall q :: q in o.projects ==> q.mt * SSubT(o.projects) - SSubT(o.projects) <= o.pool * q.sub < q.mt * SSubT(o.projects) + SSubT(o.projects)) && o.leftover == o.pool - SFloorT(o.projects, o.pool, SSubT(o.projects)) && o.allocText == ST1;
  assert o.Ok? && SSubT(o.projects) > 0 && !(o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits)) ==> forall i, j :: 0 <= i < |o.projects| && 0 <= j < |o.projects| && SBump(o, i) && !SBump(o, j) ==> SRem(o, i) > SRem(o, j) || (SRem(o, i) == SRem(o, j) && i < j);
  assert o.Ok? ==> o.warnings == (if SSubT(o.projects) == 0 then [ST23] else if o.allocation == ST39 && SSubT(o.projects) > o.pool * STen(2 * o.digits) then [ST19] else []) + SSingles(o.projects) + (if o.mode == ST49 && SSquares(SRows(pp)) then [ST16] else []);
  assert o.Ok? ==> (o.mode == ST49 ==> o.pairs == 0) && 0 <= o.pairs <= o.ncon * (o.ncon - 1) / 2;
}

// ---------- The clauses, grouped ----------
lemma GTop(pp: Opt)
  ensures var o := Compute(pp); o.note == NOTE
  ensures var o := Compute(pp); !SModeOk(pp) ==> o.Refused? && o.error == ST46 && o.detail == ST14
  ensures var o := Compute(pp); SModeOk(pp) && !SAllocOk(pp) ==> o.Refused? && o.error == ST35 && o.detail == ST9
  ensures var o := Compute(pp); SModeOk(pp) && SAllocOk(pp) && !SDigOk(pp) ==> o.Refused? && o.error == ST31 && o.detail == ST10
  ensures var o := Compute(pp); SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && !SInt(SMem(pp, ST38), 0, 1000000000000) ==> o.Refused? && o.error == ST45 && o.detail == ST5
  ensures var o := Compute(pp); SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && SPw(pp) && !SInt(SMem(pp, ST41), 1, 1000000000000) ==> o.Refused? && o.error == ST50 && o.detail == ST7
  ensures var o := Compute(pp); SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && !(SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| >= 1) ==> o.Refused? && o.error == ST27 && o.detail == ST13
  ensures var o := Compute(pp); SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| > 200 ==> o.Refused? && o.error == ST21 && o.detail == ST15
{
  NoteFact(pp); ComputeTop(pp);
}

lemma GRows(pp: Opt)
  ensures var o := Compute(pp); STop(pp) ==> forall r :: 0 <= r < |SRows(pp)| && SRowCode(SRows(pp)[r]) != [] && (forall k :: 0 <= k < r ==> SRowCode(SRows(pp)[k]) == []) ==> o.Refused? && o.error == SRowCode(SRows(pp)[r]) && o.detail == ST52 + SDec(r) + SRowText(SRowCode(SRows(pp)[r]))
  ensures var o := Compute(pp); STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| > 20 ==> o.Refused? && o.error == ST30 && o.detail == ST24
  ensures var o := Compute(pp); STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| > 40 ==> o.Refused? && o.error == ST22 && o.detail == ST20
  ensures var o := Compute(pp); o.Ok? <==> STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| <= 40
{
  ComputeRows(pp);
}

lemma GOk1(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.mode == (if SPw(pp) then ST34 else ST49) && o.allocation == (if SCap(pp) then ST39 else ST28) && o.digits == SDig(pp) && o.pool == SIntV(SMem(pp, ST38)) && o.m == (if SPw(pp) then AnInt(SIntV(SMem(pp, ST41))) else NoInt) && o.rows == |SRows(pp)| && o.ncon == |SCS(SRows(pp))| && o.nproj == |o.projects| && o.capRows == 200 && o.capCons == 40 && o.capProjs == 20 && o.tolLabel == ST33
  ensures var o := Compute(pp); o.Ok? ==> 0 <= o.digits <= 9 && o.sqrtText == SSqrtText(o.digits) && o.pairText == (if o.mode == ST49 then ST17 else ST2)
  ensures var o := Compute(pp); o.Ok? ==> SSorted(o.projects) && SIds(o.projects) == SPS(SRows(pp))
  ensures var o := Compute(pp); o.Ok? ==> (o.mode == ST49 ==> o.pairs == 0) && 0 <= o.pairs <= o.ncon * (o.ncon - 1) / 2
{
  if Compute(pp).Ok? {
    var acc, plain, cap, digits, pool, mp, mode, allocation := ComputeOk(pp);
    CoreShape(SRows(pp), acc, plain, cap, digits, pool, mp, mode, allocation);
    TextsDiffer();
    reveal SSqrtText(), SIds(), SSorted();
    var o := Compute(pp);
    forall k | 0 <= k < |o.projects| - 1 ensures SLess(o.projects[k].id, o.projects[k + 1].id) { LtSame(acc.projs[k], acc.projs[k + 1]); }
  }
}

lemma GOk2(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> forall q :: q in o.projects ==> q.total == SRowSum(SRows(pp), q.id) && 1 <= q.count <= o.ncon
  ensures var o := Compute(pp); o.Ok? ==> forall q :: q in o.projects ==> q.sub >= 0 && q.sub % 2 == 0 && (q.count == 1 ==> q.sub == 0) && (o.mode == ST49 && q.count >= 2 ==> q.sub > 0)
  ensures var o := Compute(pp); o.Ok? ==> forall q :: q in o.projects ==> (q.closed.AnInt? <==> o.mode == ST49 && SSquares(SRows(pp))) && (q.closed.AnInt? ==> q.matches)
{
  if Compute(pp).Ok? {
    var acc, plain, cap, digits, pool, mp, mode, allocation := ComputeOk(pp);
    CoreProj(SRows(pp), acc, plain, cap, digits, pool, mp, mode, allocation);
    CoreParts(SRows(pp), acc, plain, cap, digits, pool, mp, mode, allocation);
    TextsDiffer();
  }
}

lemma GOk3(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.given == SMtT(o.projects) && o.undistributed == o.pool - o.given && o.allEq == (o.given == o.pool) && o.within == (o.given <= o.pool)
  ensures var o := Compute(pp); o.Ok? ==> o.given <= o.pool
  ensures var o := Compute(pp); o.Ok? && SSubT(o.projects) == 0 ==> (forall q :: q in o.projects ==> q.mt == 0) && o.leftover == 0 && o.allocText == ST1
  ensures var o := Compute(pp); o.Ok? && SSubT(o.projects) > 0 && o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits) ==> (forall q :: q in o.projects ==> q.mt * STen(2 * o.digits) <= q.sub < q.mt * STen(2 * o.digits) + STen(2 * o.digits)) && o.leftover == 0 && o.allocText == ST3
  ensures var o := Compute(pp); o.Ok? && SSubT(o.projects) > 0 && !(o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits)) ==> o.given == o.pool && (forall q :: q in o.projects ==> q.mt * SSubT(o.projects) - SSubT(o.projects) <= o.pool * q.sub < q.mt * SSubT(o.projects) + SSubT(o.projects)) && o.leftover == o.pool - SFloorT(o.projects, o.pool, SSubT(o.projects)) && o.allocText == ST1
  ensures var o := Compute(pp); o.Ok? && SSubT(o.projects) > 0 && !(o.allocation == ST39 && SSubT(o.projects) <= o.pool * STen(2 * o.digits)) ==> forall i, j :: 0 <= i < |o.projects| && 0 <= j < |o.projects| && SBump(o, i) && !SBump(o, j) ==> SRem(o, i) > SRem(o, j) || (SRem(o, i) == SRem(o, j) && i < j)
  ensures var o := Compute(pp); o.Ok? ==> o.warnings == (if SSubT(o.projects) == 0 then [ST23] else if o.allocation == ST39 && SSubT(o.projects) > o.pool * STen(2 * o.digits) then [ST19] else []) + SSingles(o.projects) + (if o.mode == ST49 && SSquares(SRows(pp)) then [ST16] else [])
{
  if Compute(pp).Ok? {
    var acc, plain, cap, digits, pool, mp, mode, allocation := ComputeOk(pp);
    CoreAlloc(SRows(pp), acc, plain, cap, digits, pool, mp, mode, allocation);
    CoreParts(SRows(pp), acc, plain, cap, digits, pool, mp, mode, allocation);
    TextsDiffer();
  }
}

// ---------- Witnesses ----------
// Equal remainders: a pool of 2 over three equal subsidies gives 1, 1, 0, the leftover units going to the projects that sort first.
lemma WitnessTies()
  ensures Allocate([2, 2, 2], 2, 1, false) == Alloc([1, 1, 0], 2, false)
{
  var base := [0, 0, 0]; var rem := [4, 4, 4];
  assert Sum([2, 2, 2]) == 6 by { assert [2, 2, 2][..2] == [2, 2]; assert [2, 2][..1] == [2]; assert [2][..0] == []; }
  assert seq(3, p requires 0 <= p < 3 => (2 * [2, 2, 2][p]) / 6) == base;
  assert seq(3, p requires 0 <= p < 3 => (2 * [2, 2, 2][p]) % 6) == rem;
  assert Sum(base) == 0 by { assert base[..2] == [0, 0]; assert [0, 0][..1] == [0]; assert [0][..0] == []; }
  var pk := seq(3, p => false);
  assert pk == [false, false, false];
  BestSpec(rem, pk, 0, -1);
  assert Best(rem, pk) == 0;
  BestSpec(rem, [true, false, false], 0, -1);
  assert Best(rem, [true, false, false]) == 1;
  assert false in pk && base[0 := base[0] + 1] == [1, 0, 0] && pk[0 := true] == [true, false, false];
  assert Distribute(base, rem, pk, 2) == Distribute([1, 0, 0], rem, [true, false, false], 1);
  assert false in [true, false, false] && [1, 0, 0][1 := 1] == [1, 1, 0] && [true, false, false][1 := true] == [true, true, false];
  assert Distribute([1, 0, 0], rem, [true, false, false], 1) == Distribute([1, 1, 0], rem, [true, true, false], 0);
}
// Text order is by code unit, so "p10" sorts before "p9", and a prefix sorts first.
lemma WitnessOrder()
  ensures Insert(Insert([], ST55), ST53) == [ST53, ST55] && Lt(ST56, ST54) && !Lt(ST55, ST53)
{
  reveal U();
  assert ST55 == [112, 57] && ST53 == [112, 49, 48] && ST56 == [112] && ST54 == [112, 49];
  assert [112, 49, 48][1..] == [49, 48] && [112, 57][1..] == [57] && [112][1..] == [] && [112, 49][1..] == [49];
  assert Lt([112, 49, 48], [112, 57]);
}
// With digits 6, the root of 9 is exactly 3 * 10^6, so an exact square gives an exact closed form.
lemma WitnessRoot()
  ensures Isqrt(9 * Pow10(2 * 6)) == 3000000
{
  Pow10Sq(6);
  assert Pow10(6) == 1000000;
  SqRootScaled(3, 1000000);
}


// ---------- Specification helpers, separate from the model's functions ----------
// The fixed texts the clauses name.
const ST1: seq<int> := U("pool share floored per project, then the leftover minor units go one each to the largest remainders (ties to the project id that sorts first)")
const ST2: seq<int> := U("each coefficient-weighted term is floored once per contributor pair and project, then doubled for the ordered pair")
const ST3: seq<int> := U("raw subsidy floored to whole minor units; the unspent remainder is reported as undistributed")
const ST4: seq<int> := U(") by exact integer square root; the result is a lower bound with error below 10^-")
const ST5: seq<int> := U("matching_pool must be a non-negative integer of minor units up to 1000000000000")
const ST6: seq<int> := U(" contributor must be a pseudonymous label matching [A-Za-z0-9_-]{1,32}")
const ST7: seq<int> := U("pairwise_m must be an integer of minor units from 1 to 1000000000000")
const ST8: seq<int> := U(" amount must be an integer of minor units from 1 to 1000000000000")
const ST9: seq<int> := U("allocation must be normalize_to_pool or cap_at_pool")
const ST10: seq<int> := U("sqrt_scale_digits must be an integer from 0 to 9")
const ST11: seq<int> := U("each square root is floor(sqrt(amount) * 10^")
const ST12: seq<int> := U(" project must match [A-Za-z0-9_-]{1,32}")
const ST13: seq<int> := U("contributions must be a non-empty array")
const ST14: seq<int> := U("mode must be plain or pairwise_bounded")
const ST15: seq<int> := U("at most 200 contribution rows")
const ST16: seq<int> := U("CLOSED_FORM_IDENTITY_CHECKED")
const ST17: seq<int> := U("not applicable in plain mode")
const ST18: seq<int> := U("SINGLE_CONTRIBUTOR_PROJECT_")
const ST19: seq<int> := U("SUBSIDY_SCALED_DOWN_TO_POOL")
const ST20: seq<int> := U("at most 40 contributors")
const ST21: seq<int> := U("TOO_MANY_CONTRIBUTIONS")
const ST22: seq<int> := U("TOO_MANY_CONTRIBUTORS")
const ST23: seq<int> := U("NO_SUBSIDY_COMPUTED")
const ST24: seq<int> := U("at most 20 projects")
const ST25: seq<int> := U("BAD_CONTRIBUTOR_ID")
const ST26: seq<int> := U(" is not an object")
const ST27: seq<int> := U("BAD_CONTRIBUTIONS")
const ST28: seq<int> := U("normalize_to_pool")
const ST29: seq<int> := U("sqrt_scale_digits")
const ST30: seq<int> := U("TOO_MANY_PROJECTS")
const ST31: seq<int> := U("BAD_SCALE_DIGITS")
const ST32: seq<int> := U("BAD_CONTRIBUTION")
const ST33: seq<int> := U("within tolerance")
const ST34: seq<int> := U("pairwise_bounded")
const ST35: seq<int> := U("BAD_ALLOCATION")
const ST36: seq<int> := U("BAD_PROJECT_ID")
const ST37: seq<int> := U("contributions")
const ST38: seq<int> := U("matching_pool")
const ST39: seq<int> := U("cap_at_pool")
const ST40: seq<int> := U("contributor")
const ST41: seq<int> := U("pairwise_m")
const ST42: seq<int> := U("allocation")
const ST43: seq<int> := U("BAD_AMOUNT")
const ST44: seq<int> := U(" per root")
const ST45: seq<int> := U("BAD_POOL")
const ST46: seq<int> := U("BAD_MODE")
const ST47: seq<int> := U("project")
const ST48: seq<int> := U("amount")
const ST49: seq<int> := U("plain")
const ST50: seq<int> := U("BAD_M")
const ST51: seq<int> := U("mode")
const ST52: seq<int> := U("row ")
const ST53: seq<int> := U("p10")
const ST54: seq<int> := U("p1")
const ST55: seq<int> := U("p9")
const ST56: seq<int> := U("p")
opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1) }
opaque function SMem(x: Opt, key: seq<int>): Opt { match x case Some(JObj(ps)) => SFind(ps, key) case _ => None }
opaque predicate SGiven(v: Opt) { match v case None => false case Some(JNull) => false case _ => true }
opaque predicate SInt(v: Opt, lo: int, hi: int) { match v case Some(JNum(r)) => r.Floor as real == r && lo as real <= r <= hi as real case _ => false }
opaque function SIntV(v: Opt): int { match v case Some(JNum(r)) => r.Floor case _ => 0 }
opaque predicate SIs(v: Opt, t: seq<int>) { v == Some(JStr(t)) }
opaque function SDec(n: int): seq<int> decreases n { if n >= 10 then SDec(n / 10) + [48 + n % 10] else [48 + n] }
opaque function STen(n: int): int decreases n { if n <= 0 then 1 else STen(n - 1) * 10 }
opaque function SSqrtText(d: int): seq<int> { ST11 + SDec(d) + ST4 + SDec(d) + ST44 }
opaque predicate SSorted(ps: seq<Proj>) { forall k :: 0 <= k < |ps| - 1 ==> SLess(ps[k].id, ps[k + 1].id) }
opaque function SIds(ps: seq<Proj>): set<seq<int>> { set q | q in ps :: q.id }
opaque predicate SLess(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && SLess(a[1..], b[1..]))) }

opaque predicate SModeOk(pp: Opt) { !SGiven(SMem(pp, ST51)) || SIs(SMem(pp, ST51), ST49) || SIs(SMem(pp, ST51), ST34) }
opaque predicate SPw(pp: Opt) { SIs(SMem(pp, ST51), ST34) }
opaque predicate SAllocOk(pp: Opt) { !SGiven(SMem(pp, ST42)) || SIs(SMem(pp, ST42), ST28) || SIs(SMem(pp, ST42), ST39) }
opaque predicate SCap(pp: Opt) { SIs(SMem(pp, ST42), ST39) }
opaque predicate SDigOk(pp: Opt) { !SGiven(SMem(pp, ST29)) || SInt(SMem(pp, ST29), 0, 9) }
opaque function SDig(pp: Opt): int { if SGiven(SMem(pp, ST29)) then SIntV(SMem(pp, ST29)) else 6 }
opaque function SRows(pp: Opt): seq<J> { match SMem(pp, ST37) case Some(JArr(a)) => a case _ => [] }
opaque predicate STop(pp: Opt) {
  SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000))
  && SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && 1 <= |SRows(pp)| <= 200
}

opaque predicate SId(v: Opt) { match v case Some(JStr(s)) => 0 < |s| <= 32 && forall k :: 0 <= k < |s| ==> 48 <= s[k] <= 57 || 65 <= s[k] <= 90 || 97 <= s[k] <= 122 || s[k] == 95 || s[k] == 45 case _ => false }
opaque function SRowCode(row: J): seq<int> {
  if !(row.JObj? || row.JArr?) then ST32
  else if !SId(SMem(Some(row), ST47)) then ST36
  else if !SId(SMem(Some(row), ST40)) then ST25
  else if !SInt(SMem(Some(row), ST48), 1, 1000000000000) then ST43
  else []
}
opaque function SRowText(code: seq<int>): seq<int> {
  if code == ST32 then ST26
  else if code == ST36 then ST12
  else if code == ST25 then ST6
  else ST8
}
opaque function SPid(row: J): seq<int> { match SMem(Some(row), ST47) case Some(JStr(s)) => s case _ => [] }
opaque function SCid(row: J): seq<int> { match SMem(Some(row), ST40) case Some(JStr(s)) => s case _ => [] }
opaque function SAmt(row: J): int { SIntV(SMem(Some(row), ST48)) }
opaque predicate SAllOk(rs: seq<J>) { forall k :: 0 <= k < |rs| ==> SRowCode(rs[k]) == [] }
opaque function SPS(rs: seq<J>): set<seq<int>> { set k | 0 <= k < |rs| :: SPid(rs[k]) }
opaque function SCS(rs: seq<J>): set<seq<int>> { set k | 0 <= k < |rs| :: SCid(rs[k]) }
opaque function SPair(rs: seq<J>, p: seq<int>, c: seq<int>): int decreases |rs| {
  if rs == [] then 0 else SPair(rs[..|rs| - 1], p, c) + (if SPid(rs[|rs| - 1]) == p && SCid(rs[|rs| - 1]) == c then SAmt(rs[|rs| - 1]) else 0)
}
opaque function SRowSum(rs: seq<J>, p: seq<int>): int decreases |rs| {
  if rs == [] then 0 else SRowSum(rs[..|rs| - 1], p) + (if SPid(rs[|rs| - 1]) == p then SAmt(rs[|rs| - 1]) else 0)
}
ghost predicate SSqAt(rs: seq<J>, k: int) requires 0 <= k < |rs| { exists q: nat :: q * q == SPair(rs, SPid(rs[k]), SCid(rs[k])) }
ghost opaque predicate SSquares(rs: seq<J>) { forall k :: 0 <= k < |rs| ==> SSqAt(rs, k) }

opaque function SSubT(ps: seq<Proj>): int decreases |ps| { if ps == [] then 0 else SSubT(ps[..|ps| - 1]) + ps[|ps| - 1].sub }
opaque function SMtT(ps: seq<Proj>): int decreases |ps| { if ps == [] then 0 else SMtT(ps[..|ps| - 1]) + ps[|ps| - 1].mt }
opaque function SFloorT(ps: seq<Proj>, pool: int, t: int): int requires t > 0 decreases |ps| { if ps == [] then 0 else SFloorT(ps[..|ps| - 1], pool, t) + (pool * ps[|ps| - 1].sub) / t }
opaque function SSingles(ps: seq<Proj>): seq<seq<int>> decreases |ps| { if ps == [] then [] else SSingles(ps[..|ps| - 1]) + (if ps[|ps| - 1].count == 1 then [ST18 + ps[|ps| - 1].id] else []) }
// Whether project k received one of the leftover units, and its remainder.
opaque predicate SBump(o: Out, k: int) requires o.Ok? && 0 <= k < |o.projects| { o.projects[k].mt * SSubT(o.projects) > o.pool * o.projects[k].sub }
opaque function SRem(o: Out, k: int): int requires o.Ok? && 0 <= k < |o.projects| { o.pool * o.projects[k].sub - (if SBump(o, k) then o.projects[k].mt - 1 else o.projects[k].mt) * SSubT(o.projects) }

// ---------- Proof helpers: sums and the allocation ----------
lemma SqGrow(n: nat) ensures n < (n + 1) * (n + 1) { assert (n + 1) * (n + 1) == n * n + 2 * n + 1; }
lemma SumAppend(s: seq<int>, x: int) ensures Sum(s + [x]) == Sum(s) + x { assert (s + [x])[..|s|] == s; }
lemma SumLin(a: seq<int>, b: seq<int>, c: seq<int>, k: int)
  requires |a| == |b| == |c| && forall p :: 0 <= p < |a| ==> a[p] == b[p] * k + c[p]
  ensures Sum(a) == Sum(b) * k + Sum(c)
  decreases |a|
{
  if |a| > 0 {
    var n := |a| - 1;
    SumLin(a[..n], b[..n], c[..n], k);
    Distr(Sum(b[..n]), b[n], k);
    assert Sum(a) == Sum(a[..n]) + a[n];
    assert Sum(b) == Sum(b[..n]) + b[n];
    assert Sum(c) == Sum(c[..n]) + c[n];
  }
}
lemma Distr(x: int, y: int, k: int) ensures (x + y) * k == x * k + y * k { }
lemma SumZero(a: seq<int>) requires forall p :: 0 <= p < |a| ==> a[p] == 0 ensures Sum(a) == 0 decreases |a| { if |a| > 0 { SumZero(a[..|a| - 1]); } }
lemma SumNonNeg(a: seq<int>) requires forall p :: 0 <= p < |a| ==> a[p] >= 0 ensures Sum(a) >= 0 decreases |a| { if |a| > 0 { SumNonNeg(a[..|a| - 1]); } }
lemma SumBelow(a: seq<int>, t: int) requires forall p :: 0 <= p < |a| ==> 0 <= a[p] < t ensures 0 <= Sum(a) <= |a| * (t - 1) decreases |a| { if |a| > 0 { SumBelow(a[..|a| - 1], t); } }
lemma SumLe(a: seq<int>, b: seq<int>) requires |a| == |b| && forall p :: 0 <= p < |a| ==> a[p] <= b[p] ensures Sum(a) <= Sum(b) decreases |a| { if |a| > 0 { SumLe(a[..|a| - 1], b[..|b| - 1]); } }
lemma SumUpd(a: seq<int>, b: int, x: int) requires 0 <= b < |a| ensures Sum(a[b := x]) == Sum(a) - a[b] + x decreases |a| {
  var n := |a| - 1;
  if b < n { SumUpd(a[..n], b, x); assert a[b := x][..n] == a[..n][b := x]; } else { assert a[b := x][..n] == a[..n]; }
}
lemma MulMono(x: int, y: int, t: int) requires t > 0 && x * t < y * t ensures x < y { if x >= y { assert x * t >= y * t; } }

lemma BestSpec(rem: seq<int>, picked: seq<bool>, i: nat, b: int)
  requires |rem| == |picked| && i <= |rem| && -1 <= b < |rem| && (b >= 0 ==> !picked[b]) && (b < 0 ==> false !in picked[..i])
  requires b >= 0 ==> forall q :: 0 <= q < i && !picked[q] ==> rem[q] < rem[b] || (rem[q] == rem[b] && b <= q)
  requires b >= 0 ==> b < i
  requires false in picked
  ensures var r := BestFrom(rem, picked, i, b); 0 <= r < |rem| && !picked[r] && forall q :: 0 <= q < |rem| && !picked[q] ==> rem[q] < rem[r] || (rem[q] == rem[r] && r <= q)
  decreases |rem| - i
{
  if i == |rem| { assert picked[..i] == picked; }
  else {
    var nb := if !picked[i] && (b < 0 || rem[i] > rem[b]) then i else b;
    assert picked[..i + 1] == picked[..i] + [picked[i]];
    BestSpec(rem, picked, i + 1, nb);
  }
}

predicate LR(rem: seq<int>, bumped: seq<bool>) requires |rem| == |bumped| {
  forall i, j :: 0 <= i < |rem| && 0 <= j < |rem| && bumped[i] && !bumped[j] ==> rem[i] > rem[j] || (rem[i] == rem[j] && i < j)
}
function CountF(s: seq<bool>): nat decreases |s| { if |s| == 0 then 0 else CountF(s[..|s| - 1]) + (if s[|s| - 1] then 0 else 1) }
lemma CountFUpd(s: seq<bool>, b: nat) requires b < |s| && !s[b] ensures CountF(s[b := true]) == CountF(s) - 1 decreases |s| {
  var n := |s| - 1;
  if b < n { CountFUpd(s[..n], b); assert s[b := true][..n] == s[..n][b := true]; } else { assert s[b := true][..n] == s[..n]; }
}
lemma CountFPos(s: seq<bool>) requires CountF(s) > 0 ensures false in s decreases |s| { var n := |s| - 1; if !s[n] { } else { CountFPos(s[..n]); } }
lemma CountFAll(n: nat) ensures CountF(seq(n, p => false)) == n decreases n { if n > 0 { assert seq(n, p => false)[..n - 1] == seq(n - 1, p => false); CountFAll(n - 1); } }

lemma DistFacts(m: seq<int>, rem: seq<int>, picked: seq<bool>, left: int)
  requires |m| == |rem| == |picked| && 0 <= left <= CountF(picked) && LR(rem, picked)
  ensures var r := Distribute(m, rem, picked, left); Sum(r) == Sum(m) + left
  ensures var r := Distribute(m, rem, picked, left); forall p :: 0 <= p < |m| ==> (r[p] == m[p] || (r[p] == m[p] + 1 && !picked[p]))
  ensures var r := Distribute(m, rem, picked, left); LR(rem, seq(|m|, p requires 0 <= p < |m| => picked[p] || r[p] != m[p]))
  decreases left
{
  if left > 0 {
    CountFPos(picked);
    var b := Best(rem, picked);
    BestSpec(rem, picked, 0, -1);
    var m2 := m[b := m[b] + 1]; var p2 := picked[b := true];
    CountFUpd(picked, b);
    assert LR(rem, p2);
    DistFacts(m2, rem, p2, left - 1);
    SumUpd(m, b, m[b] + 1);
    var r := Distribute(m, rem, picked, left);
    assert r == Distribute(m2, rem, p2, left - 1);
    assert seq(|m|, p requires 0 <= p < |m| => p2[p] || r[p] != m2[p]) == seq(|m|, p requires 0 <= p < |m| => picked[p] || r[p] != m[p]);
  } else {
    assert seq(|m|, p requires 0 <= p < |m| => picked[p] || m[p] != m[p]) == picked;
  }
}

lemma AllocCap(subs: seq<int>, pool: int, s2: nat, cap: bool)
  requires s2 >= 1 && pool >= 0 && forall p :: 0 <= p < |subs| ==> subs[p] >= 0
  requires Sum(subs) > 0 && cap && Sum(subs) <= pool * s2
  ensures var a := Allocate(subs, pool, s2, cap); |a.matches| == |subs| && Sum(a.matches) <= pool && (forall p :: 0 <= p < |subs| ==> a.matches[p] * s2 <= subs[p] < a.matches[p] * s2 + s2) && a.leftover == 0 && !a.scaled
{
  var n := |subs|;
  var a := Allocate(subs, pool, s2, cap);
  var q := seq(n, p requires 0 <= p < n => subs[p] % s2);
  SumLin(subs, a.matches, q, s2);
  SumNonNeg(q);
  assert Sum(a.matches) * s2 <= pool * s2;
  if Sum(a.matches) > pool { MulMono(pool, Sum(a.matches), s2); }
}

lemma DivMod(x: int, t: int) requires t > 0 ensures x == (x / t) * t + x % t && 0 <= x % t < t { }
lemma Comm(a: int, b: int) ensures a * b == b * a { }
lemma Elem(x: int, t: int, b: int, r: int)
  requires t > 0 && b == x / t && (r == b || r == b + 1)
  ensures (r * t > x <==> r != b) && r * t - t <= x < r * t + t && x - (if r * t > x then r - 1 else r) * t == x % t
{
  DivMod(x, t);
  Distr(b, 1, t);
}

lemma AllocScaled(subs: seq<int>, pool: int, s2: nat, cap: bool)
  requires s2 >= 1 && pool >= 0 && forall p :: 0 <= p < |subs| ==> subs[p] >= 0
  requires Sum(subs) > 0 && !(cap && Sum(subs) <= pool * s2)
  ensures var a := Allocate(subs, pool, s2, cap); |a.matches| == |subs| && Sum(a.matches) == pool && a.scaled == cap && a.leftover == pool - Sum(seq(|subs|, p requires 0 <= p < |subs| => (pool * subs[p]) / Sum(subs)))
  ensures var a := Allocate(subs, pool, s2, cap); var t := Sum(subs); forall p :: 0 <= p < |subs| ==> a.matches[p] * t - t <= pool * subs[p] < a.matches[p] * t + t
  ensures var a := Allocate(subs, pool, s2, cap); var t := Sum(subs);
    LR(seq(|subs|, p requires 0 <= p < |subs| => pool * subs[p] - (if a.matches[p] * t > pool * subs[p] then a.matches[p] - 1 else a.matches[p]) * t), seq(|subs|, p requires 0 <= p < |subs| => a.matches[p] * t > pool * subs[p]))
{
  var n := |subs|; var t := Sum(subs);
  var a := Allocate(subs, pool, s2, cap);
  var base := seq(n, p requires 0 <= p < n => (pool * subs[p]) / t);
  var rem := seq(n, p requires 0 <= p < n => (pool * subs[p]) % t);
  var left := pool - Sum(base);
  LeftBounds(subs, pool, t, base, rem);
  CountFAll(n);
  var pk := seq(n, p => false);
  assert LR(rem, pk);
  DistFacts(base, rem, pk, left);
  var r := Distribute(base, rem, pk, left);
  assert a.matches == r;
  forall p | 0 <= p < n ensures (r[p] * t > pool * subs[p] <==> r[p] != base[p]) && r[p] * t - t <= pool * subs[p] < r[p] * t + t && pool * subs[p] - (if r[p] * t > pool * subs[p] then r[p] - 1 else r[p]) * t == rem[p] {
    Elem(pool * subs[p], t, base[p], r[p]);
  }
  var bs := seq(n, p requires 0 <= p < n => pk[p] || r[p] != base[p]);
  var bs2 := seq(n, p requires 0 <= p < n => r[p] * t > pool * subs[p]);
  assert bs == bs2;
  var rs := seq(n, p requires 0 <= p < n => pool * subs[p] - (if r[p] * t > pool * subs[p] then r[p] - 1 else r[p]) * t);
  assert rs == rem;
}

lemma MulSub(x: int, y: int, t: int) ensures (x - y) * t == x * t - y * t { }
lemma NegMul(x: int, t: int) requires t > 0 && x < 0 ensures x * t < 0 { }
lemma MulLeR(a: int, b: int, t: int) requires t >= 0 && a <= b ensures a * t <= b * t { }
lemma BigMul(x: int, n: int, t: int) requires t > 0 && n >= 0 && x > n ensures x * t > n * (t - 1) { MulLeR(n + 1, x, t); assert (n + 1) * t == n * t + t; assert n * (t - 1) == n * t - n; }

lemma LeftBounds(subs: seq<int>, pool: int, t: int, base: seq<int>, rem: seq<int>)
  requires t > 0 && t == Sum(subs) && |base| == |rem| == |subs|
  requires forall p :: 0 <= p < |subs| ==> base[p] == (pool * subs[p]) / t && rem[p] == (pool * subs[p]) % t
  ensures 0 <= pool - Sum(base) <= |subs|
{
  var n := |subs|;
  var left := pool - Sum(base);
  var ps := seq(n, p requires 0 <= p < n => pool * subs[p]);
  var zs := seq(n, p requires 0 <= p < n => 0);
  forall p | 0 <= p < n ensures ps[p] == subs[p] * pool + zs[p] && ps[p] == base[p] * t + rem[p] && 0 <= rem[p] < t { Comm(pool, subs[p]); DivMod(pool * subs[p], t); }
  SumLin(ps, subs, zs, pool); SumZero(zs);
  SumLin(ps, base, rem, t);
  SumBelow(rem, t);
  Comm(Sum(subs), pool);
  MulSub(pool, Sum(base), t);
  assert left * t == Sum(rem);
  if left < 0 { NegMul(left, t); }
  if left > n { BigMul(left, n, t); }
}

// ---------- Proof helpers: square roots, subsidies, the closed form ----------
lemma SqMono(a: nat, b: nat) requires a <= b ensures a * a <= b * b { MulLeR(a, b, a); MulLeR(a, b, b); Comm(a, b); }
lemma IsqrtUnique(n: nat, r: nat) requires r * r <= n < (r + 1) * (r + 1) ensures Isqrt(n) == r {
  var q := Isqrt(n);
  if q < r { SqMono(q + 1, r); } else if q > r { SqMono(r + 1, q); }
}
lemma IsqrtPos(n: nat) requires n >= 1 ensures Isqrt(n) >= 1 { }
lemma Pow10Sq(d: nat) ensures Pow10(2 * d) == Pow10(d) * Pow10(d) decreases d {
  if d > 0 { Pow10Sq(d - 1); assert 2 * d == 2 * (d - 1) + 2; PowStep(2 * (d - 1)); }
}
lemma PowStep(e: nat) ensures Pow10(e + 2) == 100 * Pow10(e) { assert Pow10(e + 2) == 10 * Pow10(e + 1); }
lemma SqRootScaled(r: nat, s: nat) ensures Isqrt(r * r * (s * s)) == r * s {
  assert r * r * (s * s) == (r * s) * (r * s);
  SqGrow2(r * s);
  IsqrtUnique(r * r * (s * s), r * s);
}
lemma SqGrow2(x: nat) ensures x * x < (x + 1) * (x + 1) { assert (x + 1) * (x + 1) == x * x + 2 * x + 1; }

lemma CountPosLe(s: seq<int>) ensures 0 <= CountPos(s) <= |s| decreases |s| { if |s| > 0 { CountPosLe(s[..|s| - 1]); } }
lemma CountPosAt(s: seq<int>, k: nat) requires k < |s| && s[k] > 0 ensures CountPos(s) >= 1 decreases |s| {
  CountPosLe(s[..|s| - 1]); if k < |s| - 1 { CountPosAt(s[..|s| - 1], k); }
}
lemma TwoPos(s: seq<int>, i: nat, j: nat) requires i < j < |s| && s[i] > 0 && s[j] > 0 ensures CountPos(s) >= 2 decreases |s| {
  var n := |s| - 1; CountPosLe(s[..n]);
  if j < n { TwoPos(s[..n], i, j); } else { CountPosAt(s[..n], i); }
}
lemma SumPos(s: seq<int>) requires forall k :: 0 <= k < |s| ==> s[k] >= 0 ensures (Sum(s) > 0 <==> CountPos(s) >= 1) && Sum(s) >= 0 decreases |s| {
  if |s| > 0 { SumPos(s[..|s| - 1]); CountPosLe(s[..|s| - 1]); }
}
lemma CrossFacts(v: seq<int>)
  requires forall k :: 0 <= k < |v| ==> v[k] >= 0
  ensures var x := Sum(v) * Sum(v) - SumSq(v); x >= 0 && x % 2 == 0 && (CountPos(v) <= 1 ==> x == 0) && (CountPos(v) >= 2 ==> x > 0)
  decreases |v|
{
  if |v| > 0 {
    var n := |v| - 1; var w := v[..n]; var y := v[n];
    CrossFacts(w); SumPos(w);
    assert Sum(v) * Sum(v) - SumSq(v) == (Sum(w) * Sum(w) - SumSq(w)) + 2 * (y * Sum(w)) by {
      assert Sum(v) == Sum(w) + y; assert SumSq(v) == SumSq(w) + y * y;
    }
    if y > 0 && Sum(w) > 0 { assert y * Sum(w) > 0; }
  }
}
lemma CountSame(a: seq<int>, b: seq<int>) requires |a| == |b| && forall k :: 0 <= k < |a| ==> (a[k] > 0 <==> b[k] > 0) ensures CountPos(a) == CountPos(b) decreases |a| {
  if |a| > 0 { CountSame(a[..|a| - 1], b[..|b| - 1]); }
}
lemma TermFacts(V: seq<seq<nat>>, m: nat, p: nat, i: nat, j: nat, ms2: nat)
  requires Rect(V, m) && p < |V| && i < m && j < m && ms2 >= 1
  ensures Term(V, m, p, i, j, ms2) >= 0 && Term(V, m, p, i, j, ms2) % 2 == 0
{ }
lemma InnerFacts(V: seq<seq<nat>>, m: nat, p: nat, i: nat, j: nat, ms2: nat)
  requires Rect(V, m) && p < |V| && i < m && ms2 >= 1 && i < j
  ensures InnerJ(V, m, p, i, j, ms2) >= 0 && InnerJ(V, m, p, i, j, ms2) % 2 == 0
  ensures CountPos(V[p]) <= 1 ==> InnerJ(V, m, p, i, j, ms2) == 0
  decreases m - j
{
  if j < m {
    InnerFacts(V, m, p, i, j + 1, ms2); TermFacts(V, m, p, i, j, ms2);
    if CountPos(V[p]) <= 1 && V[p][i] > 0 && V[p][j] > 0 { TwoPos(V[p], i, j); }
  }
}
lemma OuterFacts(V: seq<seq<nat>>, m: nat, p: nat, i: nat, ms2: nat)
  requires Rect(V, m) && p < |V| && ms2 >= 1
  ensures OuterI(V, m, p, i, ms2) >= 0 && OuterI(V, m, p, i, ms2) % 2 == 0
  ensures CountPos(V[p]) <= 1 ==> OuterI(V, m, p, i, ms2) == 0
  decreases m - i
{
  if i < m { OuterFacts(V, m, p, i + 1, ms2); InnerFacts(V, m, p, i, i + 1, ms2); }
}
lemma PairsJBound(V: seq<seq<nat>>, m: nat, i: nat, j: nat) requires Rect(V, m) && i < m ensures 0 <= PairsJ(V, m, i, j) <= (if j >= m then 0 else m - j) decreases m - j {
  if j < m { PairsJBound(V, m, i, j + 1); }
}
lemma PairsIBound(V: seq<seq<nat>>, m: nat, i: nat) requires Rect(V, m) && i <= m ensures 0 <= PairsI(V, m, i) <= (m - i) * (m - i - 1) / 2 decreases m - i {
  if i < m {
    PairsIBound(V, m, i + 1); PairsJBound(V, m, i, i + 1);
    var k := m - i;
    assert (k - 1) * (k - 2) / 2 + (k - 1) == k * (k - 1) / 2 by { assert k * (k - 1) == (k - 1) * (k - 2) + 2 * (k - 1); }
  }
}

// Sum and sum of squares of a scaled sequence.
lemma SumScaled(v: seq<int>, r: seq<int>, s: int) requires |v| == |r| && forall k :: 0 <= k < |v| ==> v[k] == r[k] * s ensures Sum(v) == Sum(r) * s && SumSq(v) == SumSq(r) * (s * s) decreases |v| {
  if |v| > 0 {
    var n := |v| - 1; SumScaled(v[..n], r[..n], s);
    Distr(Sum(r[..n]), r[n], s);
    assert v[n] * v[n] == r[n] * r[n] * (s * s);
    Distr(SumSq(r[..n]), r[n] * r[n], s * s);
  }
}
lemma SumIsSq(a: seq<int>, r: seq<int>) requires |a| == |r| && forall k :: 0 <= k < |a| ==> a[k] == r[k] * r[k] ensures Sum(a) == SumSq(r) decreases |a| {
  if |a| > 0 { SumIsSq(a[..|a| - 1], r[..|r| - 1]); }
}
lemma Sq4(x: int, s: int) ensures (x * s) * (x * s) == x * x * (s * s) { }
lemma ClosedEq(a: seq<nat>, r: seq<int>, v: seq<int>, s: nat)
  requires |a| == |r| == |v| && forall k :: 0 <= k < |a| ==> a[k] == r[k] * r[k] && v[k] == r[k] * s
  ensures (Sum(r) * Sum(r) - Sum(a)) * (s * s) == Sum(v) * Sum(v) - SumSq(v)
{
  SumScaled(v, r, s); SumIsSq(a, r);
  ClosedArith(Sum(r), SumSq(r), s, Sum(v), SumSq(v), Sum(a));
}
lemma ClosedArith(x: int, y: int, s: int, sv: int, sq: int, sa: int)
  requires sv == x * s && sq == y * (s * s) && sa == y
  ensures (x * x - sa) * (s * s) == sv * sv - sq
{
  Sq4(x, s); MulSub(x * x, y, s * s);
}

// ---------- Proof helpers: reading the rows ----------
lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>) ensures LookupPairs(ps, key) == SFind(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindSame(ps[1..], key); } }
lemma MemSame(x: Opt, key: seq<int>) ensures Get(x, key) == SMem(x, key) { reveal SMem(); if x.Some? && x.v.JObj? { FindSame(x.v.o, key); } }
lemma DecSame(n: nat) ensures Dec(n) == SDec(n) decreases n { reveal SDec(); if n >= 10 { DecSame(n / 10); } }
lemma TenSame(n: nat) ensures Pow10(n) == STen(n) decreases n { reveal STen(); if n > 0 { TenSame(n - 1); } }
lemma LtSame(a: seq<int>, b: seq<int>) ensures Lt(a, b) == SLess(a, b) decreases |a| { reveal SLess(); if |a| > 0 && |b| > 0 { LtSame(a[1..], b[1..]); } }
lemma LtTotal(a: seq<int>, b: seq<int>) requires a != b ensures Lt(a, b) || Lt(b, a) decreases |a| {
  if |a| > 0 && |b| > 0 && a[0] == b[0] { assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..]; LtTotal(a[1..], b[1..]); }
}

ghost predicate RowOk(row: J) {
  (row.JObj? || row.JArr?) && IdOk(Get(Some(row), ST47)) && IdOk(Get(Some(row), ST40))
  && NonNegInt(Get(Some(row), ST48)) && IntOf(Get(Some(row), ST48)) >= 1 && IntOf(Get(Some(row), ST48)) <= CAP_AMOUNT
}
lemma RowLink(row: J)
  ensures RowOk(row) <==> SRowCode(row) == []
  ensures RowOk(row) ==> Get(Some(row), ST47).v.s == SPid(row) && Get(Some(row), ST40).v.s == SCid(row) && IntOf(Get(Some(row), ST48)) == SAmt(row) && 1 <= SAmt(row) <= CAP_AMOUNT
{
  reveal SRowCode(), SId(), SInt(), SIntV(), SPid(), SCid(), SAmt(), U();
  MemSame(Some(row), ST47); MemSame(Some(row), ST40); MemSame(Some(row), ST48);
}
lemma FoldBadStep(rows: seq<J>, r: nat, acc: Acc)
  requires r < |rows| && SRowCode(rows[r]) != []
  ensures Fold(rows, r, acc) == RErr(SRowCode(rows[r]), ST52 + SDec(r) + SRowText(SRowCode(rows[r])))
{
  reveal SRowCode(), SId(), SInt(), SRowText(), U();
  RowLink(rows[r]); DecSame(r);
  MemSame(Some(rows[r]), ST47); MemSame(Some(rows[r]), ST40); MemSame(Some(rows[r]), ST48);
}

predicate Sorted(s: seq<seq<int>>) { forall k :: 0 <= k < |s| - 1 ==> Lt(s[k], s[k + 1]) }
predicate NoDup<T(==)>(s: seq<T>) { forall i, j :: 0 <= i < j < |s| ==> s[i] != s[j] }
lemma InsertNewFacts(s: seq<seq<int>>, x: seq<int>)
  requires Sorted(s) && NoDup(s) && x !in s
  ensures var t := InsertNew(s, x); Sorted(t) && NoDup(t) && (set y | y in t) == (set y | y in s) + {x} && |t| > 0 && (t[0] == x || (|s| > 0 && t[0] == s[0]))
  decreases |s|
{
  if |s| > 0 && !Lt(x, s[0]) {
    InsertNewFacts(s[1..], x);
    LtTotal(x, s[0]);
    var t := InsertNew(s, x); var u := InsertNew(s[1..], x);
    assert t == [s[0]] + u;
    assert (set y | y in s) == {s[0]} + (set y | y in s[1..]) by { assert s == [s[0]] + s[1..]; }
    assert s[0] !in u;
    forall k | 0 <= k < |t| - 1 ensures Lt(t[k], t[k + 1]) { if k > 0 { assert t[k] == u[k - 1] && t[k + 1] == u[k]; } }
  }
}
lemma InsertFacts(s: seq<seq<int>>, x: seq<int>)
  requires Sorted(s) && NoDup(s)
  ensures var t := Insert(s, x); Sorted(t) && NoDup(t) && (set y | y in t) == (set y | y in s) + {x}
{ if x !in s { InsertNewFacts(s, x); } }
lemma CardNoDup<T>(s: seq<T>) requires NoDup(s) ensures |set y | y in s| == |s| decreases |s| {
  if |s| > 0 {
    var n := |s| - 1; CardNoDup(s[..n]);
    assert (set y | y in s) == (set y | y in s[..n]) + {s[n]} by { assert s == s[..n] + [s[n]]; }
    assert s[n] !in s[..n];
  }
}

ghost predicate FInv(acc: Acc, rs: seq<J>) {
  Sorted(acc.projs) && NoDup(acc.projs) && (set y | y in acc.projs) == SPS(rs)
  && Sorted(acc.cons) && NoDup(acc.cons) && (set y | y in acc.cons) == SCS(rs)
  && forall p, c :: Amt(acc.keys, p, c) == SPair(rs, p, c)
}
lemma AppendFacts(rs: seq<J>, x: J)
  ensures SPS(rs + [x]) == SPS(rs) + {SPid(x)} && SCS(rs + [x]) == SCS(rs) + {SCid(x)}
  ensures forall p, c :: SPair(rs + [x], p, c) == SPair(rs, p, c) + (if SPid(x) == p && SCid(x) == c then SAmt(x) else 0)
  ensures forall p :: SRowSum(rs + [x], p) == SRowSum(rs, p) + (if SPid(x) == p then SAmt(x) else 0)
{
  reveal SPS(), SCS(), SPair(), SRowSum();
  assert (rs + [x])[..|rs|] == rs;
  var t := rs + [x];
  assert SPS(t) == SPS(rs) + {SPid(x)} by {
    forall y | y in SPS(t) ensures y in SPS(rs) + {SPid(x)} { var k :| 0 <= k < |t| && SPid(t[k]) == y; if k < |rs| { assert SPid(rs[k]) == y; } }
    forall y | y in SPS(rs) ensures y in SPS(t) { var k :| 0 <= k < |rs| && SPid(rs[k]) == y; assert t[k] == rs[k]; }
    assert t[|rs|] == x;
  }
  assert SCS(t) == SCS(rs) + {SCid(x)} by {
    forall y | y in SCS(t) ensures y in SCS(rs) + {SCid(x)} { var k :| 0 <= k < |t| && SCid(t[k]) == y; if k < |rs| { assert SCid(rs[k]) == y; } }
    forall y | y in SCS(rs) ensures y in SCS(t) { var k :| 0 <= k < |rs| && SCid(rs[k]) == y; assert t[k] == rs[k]; }
    assert t[|rs|] == x;
  }
}
lemma PairBound(rs: seq<J>, p: seq<int>, c: seq<int>)
  requires forall k :: 0 <= k < |rs| ==> SRowCode(rs[k]) == []
  ensures 0 <= SPair(rs, p, c) <= |rs| * CAP_AMOUNT
  decreases |rs|
{
  reveal SPair();
  if rs != [] { var n := |rs| - 1; PairBound(rs[..n], p, c); RowLink(rs[n]); }
}
lemma FoldOk(rows: seq<J>, i: nat, acc: Acc)
  requires i <= |rows| <= 200 && SAllOk(rows) && FInv(acc, rows[..i])
  ensures Fold(rows, i, acc).ROk? && FInv(Fold(rows, i, acc).acc, rows)
  decreases |rows| - i
{
  reveal SAllOk();
  if i == |rows| { assert rows[..i] == rows; }
  else {
    var row := rows[i];
    RowLink(row);
    var p := SPid(row); var c := SCid(row);
    assert rows[..i + 1] == rows[..i] + [row];
    AppendFacts(rows[..i], row);
    var agg := Amt(acc.keys, p, c) + SAmt(row);
    assert agg == SPair(rows[..i + 1], p, c);
    PairBound(rows[..i + 1], p, c);
    var acc2 := Acc(acc.keys[(p, c) := agg], Insert(acc.projs, p), Insert(acc.cons, c));
    InsertFacts(acc.projs, p); InsertFacts(acc.cons, c);
    assert Fold(rows, i, acc) == Fold(rows, i + 1, acc2);
    FoldOk(rows, i + 1, acc2);
  }
}
lemma FoldBad(rows: seq<J>, i: nat, acc: Acc, r: nat)
  requires i <= r < |rows| <= 200 && (forall k :: 0 <= k < r ==> SRowCode(rows[k]) == []) && SRowCode(rows[r]) != [] && FInv(acc, rows[..i])
  ensures Fold(rows, i, acc) == RErr(SRowCode(rows[r]), ST52 + SDec(r) + SRowText(SRowCode(rows[r])))
  decreases r - i
{
  if i == r { FoldBadStep(rows, r, acc); }
  else {
    var row := rows[i];
    RowLink(row);
    var p := SPid(row); var c := SCid(row);
    assert rows[..i + 1] == rows[..i] + [row];
    AppendFacts(rows[..i], row);
    var agg := Amt(acc.keys, p, c) + SAmt(row);
    assert agg == SPair(rows[..i + 1], p, c);
    PairBound(rows[..i + 1], p, c);
    var acc2 := Acc(acc.keys[(p, c) := agg], Insert(acc.projs, p), Insert(acc.cons, c));
    InsertFacts(acc.projs, p); InsertFacts(acc.cons, c);
    assert Fold(rows, i, acc) == Fold(rows, i + 1, acc2);
    FoldBad(rows, i + 1, acc2, r);
  }
}
lemma FoldRev(rows: seq<J>, i: nat, acc: Acc)
  requires i <= |rows| && Fold(rows, i, acc).ROk?
  ensures forall k :: i <= k < |rows| ==> SRowCode(rows[k]) == []
  decreases |rows| - i
{
  if i < |rows| {
    RowLink(rows[i]);
    var row := Some(rows[i]);
    var p := Get(row, ST47).v.s; var c := Get(row, ST40).v.s;
    var agg := (if (p, c) in acc.keys then acc.keys[(p, c)] else 0) + IntOf(Get(row, ST48));
    FoldRev(rows, i + 1, Acc(acc.keys[(p, c) := agg], Insert(acc.projs, p), Insert(acc.cons, c)));
  }
}
lemma FInvInit(rows: seq<J>) ensures FInv(Acc(map[], [], []), rows[..0]) {
  reveal SPS(), SCS(), SPair();
  assert rows[..0] == [];
}

// ---------- Proof helpers: from the rows to each project ----------
lemma SumOnce(L: seq<seq<int>>, y: seq<int>, v: int, a: seq<int>)
  requires |a| == |L| && NoDup(L) && y in L && forall c :: 0 <= c < |a| ==> a[c] == (if L[c] == y then v else 0)
  ensures Sum(a) == v
  decreases |a|
{
  var n := |a| - 1;
  if L[n] == y { assert y !in L[..n]; SumZero(a[..n]); } else { assert y in L[..n]; SumOnce(L[..n], y, v, a[..n]); }
}
lemma Totals(L: seq<seq<int>>, rs: seq<J>, id: seq<int>, a: seq<int>)
  requires |a| == |L| && NoDup(L) && SCS(rs) <= (set y | y in L) && forall c :: 0 <= c < |a| ==> a[c] == SPair(rs, id, L[c])
  ensures Sum(a) == SRowSum(rs, id)
  decreases |rs|
{
  if rs == [] { reveal SPair(), SRowSum(); SumZero(a); }
  else {
    var n := |rs| - 1; var x := rs[n]; var w := rs[..n];
    assert rs == w + [x];
    AppendFacts(w, x);
    var b := seq(|L|, c requires 0 <= c < |L| => SPair(w, id, L[c]));
    var ind := seq(|L|, c requires 0 <= c < |L| => if L[c] == SCid(x) then (if SPid(x) == id then SAmt(x) else 0) else 0);
    Totals(L, w, id, b);
    SumLin(a, b, ind, 1);
    SumOnce(L, SCid(x), if SPid(x) == id then SAmt(x) else 0, ind);
  }
}
lemma PairPos(rs: seq<J>, r: nat)
  requires r < |rs| && forall k :: 0 <= k < |rs| ==> SRowCode(rs[k]) == []
  ensures SPair(rs, SPid(rs[r]), SCid(rs[r])) >= 1
  decreases |rs|
{
  var n := |rs| - 1; var w := rs[..n]; var P := SPid(rs[r]); var C := SCid(rs[r]);
  assert rs == w + [rs[n]];
  AppendFacts(w, rs[n]);
  RowLink(rs[n]);
  PairBound(w, P, C);
  if r < n { assert w[r] == rs[r]; PairPos(w, r); }
}
lemma PairRow(rs: seq<J>, p: seq<int>, c: seq<int>) requires SPair(rs, p, c) != 0 ensures exists k :: 0 <= k < |rs| && SPid(rs[k]) == p && SCid(rs[k]) == c decreases |rs| {
  reveal SPair();
  var n := |rs| - 1;
  if SPair(rs[..n], p, c) != 0 { PairRow(rs[..n], p, c); var k :| 0 <= k < n && SPid(rs[..n][k]) == p && SCid(rs[..n][k]) == c; assert rs[k] == rs[..n][k]; }
}
lemma QLeSq(q: nat) ensures q <= q * q { if q >= 1 { MulLeR(1, q, q); } }

lemma IndexOf(L: seq<seq<int>>, y: seq<int>) returns (k: nat) requires y in L ensures k < |L| && L[k] == y { k :| 0 <= k < |L| && L[k] == y; }

lemma ACell(acc: Acc, rows: seq<J>, p: nat, c: nat)
  requires FInv(acc, rows) && p < |acc.projs| && c < |acc.cons|
  ensures |MkA(acc)| == |acc.projs| && |MkA(acc)[p]| == |acc.cons| && MkA(acc)[p][c] == SPair(rows, acc.projs[p], acc.cons[c])
{ }

lemma ExactIff(acc: Acc, rows: seq<J>)
  requires FInv(acc, rows) && SAllOk(rows)
  ensures Exact(MkA(acc)) <==> SSquares(rows)
{
  var A := MkA(acc);
  reveal SSquares();
  if Exact(A) {
    forall k | 0 <= k < |rows| ensures SSqAt(rows, k) {
      reveal SPS(), SCS();
      assert SPid(rows[k]) in SPS(rows) && SCid(rows[k]) in SCS(rows);
      var p := IndexOf(acc.projs, SPid(rows[k])); var c := IndexOf(acc.cons, SCid(rows[k]));
      ACell(acc, rows, p, c);
      var q := Isqrt(A[p][c]); QLeSq(q);
      assert q * q == A[p][c];
      assert q * q == SPair(rows, SPid(rows[k]), SCid(rows[k]));
    }
    reveal SSquares();
    assert SSquares(rows);
  }
  if SSquares(rows) {
    forall p, c | 0 <= p < |A| && 0 <= c < |A[p]| ensures Isqrt(A[p][c]) * Isqrt(A[p][c]) == A[p][c] {
      ACell(acc, rows, p, c);
      if A[p][c] == 0 { IsqrtUnique(0, 0); }
      else {
        PairRow(rows, acc.projs[p], acc.cons[c]);
        var k :| 0 <= k < |rows| && SPid(rows[k]) == acc.projs[p] && SCid(rows[k]) == acc.cons[c];
        assert SSqAt(rows, k);
        var q: nat :| q * q == SPair(rows, SPid(rows[k]), SCid(rows[k]));
        SqGrow2(q); IsqrtUnique(A[p][c], q);
      }
    }
    assert Exact(A);
  }
}

lemma VPos(A: seq<seq<nat>>, s2: nat, p: nat, c: nat) requires s2 >= 1 && p < |A| && c < |A[p]| ensures |MkV(A, s2)| == |A| && |MkV(A, s2)[p]| == |A[p]| && (MkV(A, s2)[p][c] > 0 <==> A[p][c] > 0) {
  if A[p][c] > 0 { MulLeR(1, A[p][c], s2); IsqrtPos(A[p][c] * s2); }
}
lemma SubFacts(A: seq<seq<nat>>, m: nat, s2: nat, plain: bool, ms2: nat, p: nat)
  requires s2 >= 1 && ms2 >= 1 && p < |A| && Rect(A, m)
  ensures Rect(MkV(A, s2), m) && |MkSubs(MkV(A, s2), m, plain, ms2)| == |A|
  ensures var x := MkSubs(MkV(A, s2), m, plain, ms2)[p]; x >= 0 && x % 2 == 0 && (CountPos(A[p]) <= 1 ==> x == 0) && (plain && CountPos(A[p]) >= 2 ==> x > 0)
{
  var V := MkV(A, s2);
  forall c | 0 <= c < m ensures V[p][c] > 0 <==> A[p][c] > 0 { VPos(A, s2, p, c); }
  CountSame(V[p], A[p]);
  if plain { CrossFacts(V[p]); } else { OuterFacts(V, m, p, 0, ms2); }
}
lemma ClosedFacts(A: seq<seq<nat>>, m: nat, digits: nat, p: nat)
  requires p < |A| && Rect(A, m) && Exact(A)
  ensures var s2 := Pow10(2 * digits); var V := MkV(A, s2); |V| == |A| && |V[p]| == |A[p]| && (Sum(Roots(A[p])) * Sum(Roots(A[p])) - Sum(A[p])) * s2 == Sum(V[p]) * Sum(V[p]) - SumSq(V[p])
{
  var S := Pow10(digits); var s2 := Pow10(2 * digits);
  Pow10Sq(digits);
  var V := MkV(A, s2); var R := Roots(A[p]);
  forall c | 0 <= c < |A[p]| ensures A[p][c] == R[c] * R[c] && V[p][c] == R[c] * S {
    var r := Isqrt(A[p][c]);
    assert r * r == A[p][c];
    if A[p][c] > 0 { SqRootScaled(r, S); assert A[p][c] * s2 == r * r * (S * S); } else { assert r == 0; }
  }
  ClosedEq(A[p], R, V[p], S);
}
lemma SubTSame(ps: seq<Proj>, s: seq<int>) requires |ps| == |s| && forall k :: 0 <= k < |ps| ==> ps[k].sub == s[k] ensures SSubT(ps) == Sum(s) decreases |ps| { reveal SSubT(); if |ps| > 0 { SubTSame(ps[..|ps| - 1], s[..|s| - 1]); } }
lemma MtTSame(ps: seq<Proj>, s: seq<int>) requires |ps| == |s| && forall k :: 0 <= k < |ps| ==> ps[k].mt == s[k] ensures SMtT(ps) == Sum(s) decreases |ps| { reveal SMtT(); if |ps| > 0 { MtTSame(ps[..|ps| - 1], s[..|s| - 1]); } }
lemma FloorTSame(ps: seq<Proj>, s: seq<int>, pool: int, t: int) requires t > 0 && |ps| == |s| && forall k :: 0 <= k < |ps| ==> (pool * ps[k].sub) / t == s[k] ensures SFloorT(ps, pool, t) == Sum(s) decreases |ps| { reveal SFloorT(); if |ps| > 0 { FloorTSame(ps[..|ps| - 1], s[..|s| - 1], pool, t); } }
lemma SinglesSame(ps: seq<Proj>) ensures Singles(ps) == SSingles(ps) decreases |ps| { reveal SSingles(); if |ps| > 0 { SinglesSame(ps[..|ps| - 1]); } }

// ---------- Proof helpers: the output of Core ----------
ghost predicate CorePre(rows: seq<J>, acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>) {
  FInv(acc, rows) && SAllOk(rows) && (plain || mp >= 1)
  && mode == (if plain then ST49 else ST34) && allocation == (if cap then ST39 else ST28)
}
lemma TextsDiffer() ensures ST49 != ST34 && ST39 != ST28 {
  reveal U();
  assert ST49[1] == 'l' as int && ST34[1] == 'a' as int;
  assert ST39[0] == 'c' as int && ST28[0] == 'n' as int;
}

lemma CoreShape(rows: seq<J>, acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>)
  requires CorePre(rows, acc, plain, cap, digits, pool, mp, mode, allocation)
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.Ok? && |o.projects| == |acc.projs| && (forall k :: 0 <= k < |o.projects| ==> o.projects[k].id == acc.projs[k])
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.ncon == |acc.cons| && o.nproj == |o.projects| && o.rows == |rows| && o.pool == pool && o.digits == digits && o.mode == mode && o.allocation == allocation
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.m == (if plain then NoInt else AnInt(mp)) && o.capRows == 200 && o.capCons == 40 && o.capProjs == 20 && o.tolLabel == ST33 && o.note == NOTE
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.sqrtText == ST11 + SDec(digits) + ST4 + SDec(digits) + ST44
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.pairText == (if plain then ST17 else ST2)
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); (plain ==> o.pairs == 0) && 0 <= o.pairs <= o.ncon * (o.ncon - 1) / 2
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); (set q | q in o.projects :: q.id) == (set y | y in acc.projs)
{
  CoreParts(rows, acc, plain, cap, digits, pool, mp, mode, allocation);
  DecSame(digits);
  var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation);
  RectV(acc, digits);
  var V := MkV(MkA(acc), Pow10(2 * digits));
  if !plain { PairsIBound(V, |acc.cons|, 0); }
  var subs := CSubs(acc, plain, digits, mp);
  var al := Allocate(subs, pool, Pow10(2 * digits), cap);
  AllocLen(subs, pool, Pow10(2 * digits), cap);
  MkProjectsLen(acc.projs, MkA(acc), subs, al.matches, plain && Exact(MkA(acc)), Pow10(2 * digits));
  forall k | 0 <= k < |acc.projs| ensures o.projects[k].id == acc.projs[k] { MkProjectsAt(acc.projs, MkA(acc), subs, al.matches, plain && Exact(MkA(acc)), Pow10(2 * digits), k); }
  assert (set q | q in o.projects :: q.id) == (set y | y in acc.projs) by {
    forall y | y in acc.projs ensures y in (set q | q in o.projects :: q.id) { var k :| 0 <= k < |acc.projs| && acc.projs[k] == y; assert o.projects[k].id == y; }
  }
}
lemma MkProjectsLen(projs: seq<seq<int>>, A: seq<seq<nat>>, subs: seq<int>, mts: seq<int>, wc: bool, s2: nat)
  requires |projs| == |A| == |subs| == |mts|
  ensures |MkProjects(projs, A, subs, mts, wc, s2)| == |projs|
{ reveal MkProjects(); }
lemma MkProjectsAt(projs: seq<seq<int>>, A: seq<seq<nat>>, subs: seq<int>, mts: seq<int>, wc: bool, s2: nat, k: nat)
  requires |projs| == |A| == |subs| == |mts| && k < |projs|
  ensures |MkProjects(projs, A, subs, mts, wc, s2)| == |projs| && MkProjects(projs, A, subs, mts, wc, s2)[k] == MkProj(projs[k], A[k], subs[k], mts[k], wc, s2)
{ reveal MkProjects(); }

function CMs2(plain: bool, mp: nat, digits: nat): nat { if plain then 1 else mp * Pow10(2 * digits) }
lemma RectV(acc: Acc, digits: nat) ensures Rect(MkA(acc), |acc.cons|) && Rect(MkV(MkA(acc), Pow10(2 * digits)), |acc.cons|) && |MkV(MkA(acc), Pow10(2 * digits))| == |acc.projs| { }
function CSubs(acc: Acc, plain: bool, digits: nat, mp: nat): seq<int> requires plain || mp >= 1 {
  RectV(acc, digits);
  MkSubs(MkV(MkA(acc), Pow10(2 * digits)), |acc.cons|, plain, CMs2(plain, mp, digits))
}
lemma CSubsLen(acc: Acc, plain: bool, digits: nat, mp: nat) requires plain || mp >= 1 ensures |CSubs(acc, plain, digits, mp)| == |acc.projs| == |MkA(acc)| { RectV(acc, digits); }
lemma CoreParts(rows: seq<J>, acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>)
  requires plain || mp >= 1
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); var subs := CSubs(acc, plain, digits, mp); var al := Allocate(subs, pool, Pow10(2 * digits), cap);
    o.Ok? && o.projects == MkProjects(acc.projs, MkA(acc), subs, al.matches, plain && Exact(MkA(acc)), Pow10(2 * digits)) && o.given == Sum(al.matches) && o.leftover == al.leftover && o.pool == pool
    && o.allocText == (if cap && !al.scaled && Sum(subs) > 0 then CAP_TEXT else LR_TEXT) && o.undistributed == pool - o.given && o.allEq == (o.given == pool) && o.within == (o.given <= pool)
    && o.warnings == (if Sum(subs) == 0 then [ST23] else if al.scaled then [ST19] else []) + Singles(o.projects) + (if plain && Exact(MkA(acc)) then [ST16] else [])
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation);
    o.ncon == |acc.cons| && o.nproj == |acc.projs| && o.rows == |rows| && o.digits == digits && o.mode == mode && o.allocation == allocation && o.m == (if plain then NoInt else AnInt(mp))
    && o.capRows == 200 && o.capCons == 40 && o.capProjs == 20 && o.tolLabel == ST33 && o.note == NOTE && o.pairText == (if plain then PLAIN_PAIR_TEXT else PAIR_TEXT)
    && o.sqrtText == ST11 + Dec(digits) + ST4 + Dec(digits) + ST44
    && (RectV(acc, digits); o.pairs == if plain then 0 else PairsI(MkV(MkA(acc), Pow10(2 * digits)), |acc.cons|, 0))
{
  reveal Core();
}

lemma ProjTotal(rows: seq<J>, acc: Acc, k: nat)
  requires FInv(acc, rows) && SAllOk(rows) && k < |acc.projs|
  ensures var a := MkA(acc)[k]; Sum(a) == SRowSum(rows, acc.projs[k]) && 1 <= CountPos(a) <= |acc.cons|
{
  var A := MkA(acc); var m := |acc.cons|;
  var id := acc.projs[k];
  forall c | 0 <= c < m ensures A[k][c] == SPair(rows, id, acc.cons[c]) { ACell(acc, rows, k, c); }
  Totals(acc.cons, rows, id, A[k]);
  CountPosLe(A[k]);
  reveal SPS(), SCS(), SAllOk();
  assert id in SPS(rows);
  var r :| 0 <= r < |rows| && SPid(rows[r]) == id;
  assert SCid(rows[r]) in SCS(rows);
  var c := IndexOf(acc.cons, SCid(rows[r]));
  ACell(acc, rows, k, c);
  PairPos(rows, r);
  CountPosAt(A[k], c);
}

lemma ProjK(rows: seq<J>, acc: Acc, plain: bool, digits: nat, mp: nat, k: nat, mt: int)
  requires FInv(acc, rows) && SAllOk(rows) && (plain || mp >= 1) && k < |acc.projs|
  ensures |CSubs(acc, plain, digits, mp)| == |acc.projs| == |MkA(acc)|
  ensures var q := MkProj(acc.projs[k], MkA(acc)[k], CSubs(acc, plain, digits, mp)[k], mt, plain && Exact(MkA(acc)), Pow10(2 * digits));
    q.id == acc.projs[k] && q.total == SRowSum(rows, q.id) && 1 <= q.count <= |acc.cons| && q.sub >= 0 && q.sub % 2 == 0 && (q.count == 1 ==> q.sub == 0) && (plain && q.count >= 2 ==> q.sub > 0)
    && (q.closed.AnInt? <==> plain && SSquares(rows)) && (q.closed.AnInt? ==> q.matches)
{
  var A := MkA(acc); var m := |acc.cons|; var s2 := Pow10(2 * digits);
  RectV(acc, digits);
  ExactIff(acc, rows);
  ProjTotal(rows, acc, k);
  SubFacts(A, m, s2, plain, CMs2(plain, mp, digits), k);
  if plain && Exact(A) { ClosedFacts(A, m, digits, k); }
}

predicate PFacts(q: Proj, rows: seq<J>, ncon: int, plain: bool, sq: bool) {
  q.total == SRowSum(rows, q.id) && 1 <= q.count <= ncon && q.sub >= 0 && q.sub % 2 == 0 && (q.count == 1 ==> q.sub == 0) && (plain && q.count >= 2 ==> q.sub > 0) && (q.closed.AnInt? <==> plain && sq) && (q.closed.AnInt? ==> q.matches)
}
lemma CoreProj(rows: seq<J>, acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>)
  requires CorePre(rows, acc, plain, cap, digits, pool, mp, mode, allocation)
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.Ok? && forall q :: q in o.projects ==> PFacts(q, rows, o.ncon, plain, SSquares(rows))
{
  CoreParts(rows, acc, plain, cap, digits, pool, mp, mode, allocation);
  var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation);
  var subs := CSubs(acc, plain, digits, mp);
  var al := Allocate(subs, pool, Pow10(2 * digits), cap);
  RectV(acc, digits);
  CSubsLen(acc, plain, digits, mp);
  AllocLen(subs, pool, Pow10(2 * digits), cap);
  MkProjectsLen(acc.projs, MkA(acc), subs, al.matches, plain && Exact(MkA(acc)), Pow10(2 * digits));
  forall k | 0 <= k < |o.projects| ensures PFacts(o.projects[k], rows, o.ncon, plain, SSquares(rows)) {
    MkProjectsAt(acc.projs, MkA(acc), subs, al.matches, plain && Exact(MkA(acc)), Pow10(2 * digits), k);
    ProjK(rows, acc, plain, digits, mp, k, al.matches[k]);
  }
}
lemma AllocLen(subs: seq<int>, pool: int, s2: nat, cap: bool) requires s2 >= 1 ensures |Allocate(subs, pool, s2, cap).matches| == |subs| { }

lemma CoreAlloc(rows: seq<J>, acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>)
  requires CorePre(rows, acc, plain, cap, digits, pool, mp, mode, allocation)
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); o.Ok? && o.given == SMtT(o.projects) && o.undistributed == o.pool - o.given && o.allEq == (o.given == o.pool) && o.within == (o.given <= o.pool) && o.given <= o.pool
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); SSubT(o.projects) == 0 ==> (forall q :: q in o.projects ==> q.mt == 0) && o.leftover == 0 && o.allocText == LR_TEXT
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); var t := SSubT(o.projects); var s2 := STen(2 * digits); t > 0 && cap && t <= pool * s2 ==> (forall q :: q in o.projects ==> q.mt * s2 <= q.sub < q.mt * s2 + s2) && o.leftover == 0 && o.allocText == CAP_TEXT
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); var t := SSubT(o.projects); var s2 := STen(2 * digits); t > 0 && !(cap && t <= pool * s2) ==> o.given == pool && (forall q :: q in o.projects ==> q.mt * t - t <= pool * q.sub < q.mt * t + t) && o.leftover == pool - SFloorT(o.projects, pool, t) && o.allocText == LR_TEXT
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); var t := SSubT(o.projects); var s2 := STen(2 * digits); t > 0 && !(cap && t <= pool * s2) ==> forall i, j :: 0 <= i < |o.projects| && 0 <= j < |o.projects| && SBump(o, i) && !SBump(o, j) ==> SRem(o, i) > SRem(o, j) || (SRem(o, i) == SRem(o, j) && i < j)
  ensures var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation); var t := SSubT(o.projects); var s2 := STen(2 * digits); o.warnings == (if t == 0 then [ST23] else if cap && t > pool * s2 then [ST19] else []) + SSingles(o.projects) + (if plain && SSquares(rows) then [ST16] else [])
{
  CoreParts(rows, acc, plain, cap, digits, pool, mp, mode, allocation);
  var o := Core(|rows|, acc, plain, cap, digits, pool, mp, mode, allocation);
  var n := |acc.projs|; var m := |acc.cons|; var s2 := Pow10(2 * digits);
  TenSame(2 * digits);
  var A := MkA(acc);
  RectV(acc, digits);
  var subs := CSubs(acc, plain, digits, mp);
  forall k | 0 <= k < n ensures subs[k] >= 0 { SubFacts(A, m, s2, plain, CMs2(plain, mp, digits), k); }
  var al := Allocate(subs, pool, s2, cap);
  AllocFacts0(subs, pool, s2, cap);
  MkProjectsLen(acc.projs, A, subs, al.matches, plain && Exact(A), s2);
  forall k | 0 <= k < n ensures o.projects[k].sub == subs[k] && o.projects[k].mt == al.matches[k] { MkProjectsAt(acc.projs, A, subs, al.matches, plain && Exact(A), s2, k); }
  SubTSame(o.projects, subs); MtTSame(o.projects, al.matches);
  SinglesSame(o.projects);
  ExactIff(acc, rows);
  var t := Sum(subs);
  if t > 0 && cap && t <= pool * s2 { AllocCap(subs, pool, s2, cap); }
  if t > 0 && !(cap && t <= pool * s2) {
    AllocScaled(subs, pool, s2, cap);
    ScaledOut(o, subs, al.matches, pool, t);
  }
}
lemma ScaledOut(o: Out, subs: seq<int>, mts: seq<int>, pool: int, t: int)
  requires o.Ok? && t > 0 && |subs| == |mts| == |o.projects| && SSubT(o.projects) == t && o.pool == pool
  requires forall k :: 0 <= k < |subs| ==> o.projects[k].sub == subs[k] && o.projects[k].mt == mts[k]
  requires LR(seq(|subs|, p requires 0 <= p < |subs| => pool * subs[p] - (if mts[p] * t > pool * subs[p] then mts[p] - 1 else mts[p]) * t), seq(|subs|, p requires 0 <= p < |subs| => mts[p] * t > pool * subs[p]))
  ensures SFloorT(o.projects, pool, t) == Sum(seq(|subs|, p requires 0 <= p < |subs| => (pool * subs[p]) / t))
  ensures forall i, j :: 0 <= i < |o.projects| && 0 <= j < |o.projects| && SBump(o, i) && !SBump(o, j) ==> SRem(o, i) > SRem(o, j) || (SRem(o, i) == SRem(o, j) && i < j)
{
  var n := |subs|;
  FloorTSame(o.projects, seq(n, p requires 0 <= p < n => (pool * subs[p]) / t), pool, t);
  reveal SBump(), SRem();
  var rem := seq(n, p requires 0 <= p < n => pool * subs[p] - (if mts[p] * t > pool * subs[p] then mts[p] - 1 else mts[p]) * t);
  var bump := seq(n, p requires 0 <= p < n => mts[p] * t > pool * subs[p]);
  forall i | 0 <= i < n ensures (SBump(o, i) <==> bump[i]) && SRem(o, i) == rem[i] { }
}
lemma AllocFacts0(subs: seq<int>, pool: int, s2: nat, cap: bool)
  requires s2 >= 1 && pool >= 0 && forall p :: 0 <= p < |subs| ==> subs[p] >= 0
  ensures var a := Allocate(subs, pool, s2, cap); |a.matches| == |subs| && Sum(a.matches) <= pool && Sum(subs) >= 0
  ensures var a := Allocate(subs, pool, s2, cap); Sum(subs) == 0 ==> (forall p :: 0 <= p < |subs| ==> a.matches[p] == 0) && a.leftover == 0 && !a.scaled
{
  SumNonNeg(subs);
  var t := Sum(subs);
  if t == 0 { SumZero(Allocate(subs, pool, s2, cap).matches); }
  else if cap && t <= pool * s2 { AllocCap(subs, pool, s2, cap); }
  else { AllocScaled(subs, pool, s2, cap); }
}

// ---------- Proof helpers: compute() ----------
lemma Keys(pp: Opt)
  ensures Nullish(Get(pp, ST51)) <==> !SGiven(SMem(pp, ST51))
  ensures Nullish(Get(pp, ST42)) <==> !SGiven(SMem(pp, ST42))
  ensures Nullish(Get(pp, ST29)) <==> !SGiven(SMem(pp, ST29))
  ensures Get(pp, ST51) == SMem(pp, ST51) && Get(pp, ST42) == SMem(pp, ST42) && Get(pp, ST29) == SMem(pp, ST29)
  ensures Get(pp, ST38) == SMem(pp, ST38) && Get(pp, ST41) == SMem(pp, ST41) && Get(pp, ST37) == SMem(pp, ST37)
{
  reveal SGiven();
  MemSame(pp, ST51); MemSame(pp, ST42); MemSame(pp, ST29); MemSame(pp, ST38); MemSame(pp, ST41); MemSame(pp, ST37);
}
lemma IntLink(v: Opt, lo: int, hi: int) requires 0 <= lo <= hi <= MAX_SAFE ensures (NonNegInt(v) && IntOf(v) >= lo && IntOf(v) <= hi) <==> SInt(v, lo, hi) ensures SInt(v, lo, hi) ==> IntOf(v) == SIntV(v) && lo <= SIntV(v) <= hi {
  reveal SInt(), SIntV();
}

lemma ComputeTop(pp: Opt)
  ensures !STop(pp) ==> Compute(pp).note == NOTE
  ensures !SModeOk(pp) ==> Compute(pp).Refused? && Compute(pp).error == ST46 && Compute(pp).detail == ST14
  ensures SModeOk(pp) && !SAllocOk(pp) ==> Compute(pp).Refused? && Compute(pp).error == ST35 && Compute(pp).detail == ST9
  ensures SModeOk(pp) && SAllocOk(pp) && !SDigOk(pp) ==> Compute(pp).Refused? && Compute(pp).error == ST31 && Compute(pp).detail == ST10
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && !SInt(SMem(pp, ST38), 0, 1000000000000) ==> Compute(pp).Refused? && Compute(pp).error == ST45 && Compute(pp).detail == ST5
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && SPw(pp) && !SInt(SMem(pp, ST41), 1, 1000000000000) ==> Compute(pp).Refused? && Compute(pp).error == ST50 && Compute(pp).detail == ST7
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && !(SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| >= 1) ==> Compute(pp).Refused? && Compute(pp).error == ST27 && Compute(pp).detail == ST13
  ensures SModeOk(pp) && SAllocOk(pp) && SDigOk(pp) && SInt(SMem(pp, ST38), 0, 1000000000000) && (SPw(pp) ==> SInt(SMem(pp, ST41), 1, 1000000000000)) && SMem(pp, ST37).Some? && SMem(pp, ST37).v.JArr? && |SRows(pp)| > 200 ==> Compute(pp).Refused? && Compute(pp).error == ST21 && Compute(pp).detail == ST15
  ensures !STop(pp) ==> Compute(pp).Refused?
{
  reveal SModeOk(), SPw(), SAllocOk(), SCap(), SDigOk(), SDig(), STop();
  reveal Compute(), SIs(), SRows();
  Keys(pp); TextsDiffer();
  IntLink(SMem(pp, ST29), 0, 9); IntLink(SMem(pp, ST38), 0, 1000000000000); IntLink(SMem(pp, ST41), 1, 1000000000000);
  reveal SGiven();
}

// After the settings pass, what compute() reads.
lemma ComputeMid(pp: Opt) returns (plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>)
  requires STop(pp)
  ensures plain == !SPw(pp) && cap == SCap(pp) && digits == SDig(pp) && digits <= 9 && pool == SIntV(SMem(pp, ST38)) && mp == (if SPw(pp) then SIntV(SMem(pp, ST41)) else 0) && (plain || mp >= 1)
  ensures mode == (if plain then ST49 else ST34) && allocation == (if cap then ST39 else ST28)
  ensures var r := Fold(SRows(pp), 0, Acc(map[], [], []));
    Compute(pp) == (if r.RErr? then Refused(r.code, r.detail, NOTE) else if |r.acc.projs| > 20 then Refused(ST30, ST24, NOTE)
      else if |r.acc.cons| > 40 then Refused(ST22, ST20, NOTE) else Core(|SRows(pp)|, r.acc, plain, cap, digits, pool, mp, mode, allocation))
{
  reveal SModeOk(), SPw(), SAllocOk(), SCap(), SDigOk(), SDig(), STop();
  reveal Compute(), SIs(), SRows();
  Keys(pp); TextsDiffer();
  IntLink(SMem(pp, ST29), 0, 9); IntLink(SMem(pp, ST38), 0, 1000000000000); IntLink(SMem(pp, ST41), 1, 1000000000000);
  reveal SGiven();
  plain := !SPw(pp); cap := SCap(pp);
  digits := if SGiven(SMem(pp, ST29)) then SIntV(SMem(pp, ST29)) else 6;
  pool := SIntV(SMem(pp, ST38));
  mp := if SPw(pp) then SIntV(SMem(pp, ST41)) else 0;
  mode := if plain then ST49 else ST34;
  allocation := if cap then ST39 else ST28;
}

lemma ComputeRows(pp: Opt)
  ensures STop(pp) ==> forall r :: 0 <= r < |SRows(pp)| && SRowCode(SRows(pp)[r]) != [] && (forall k :: 0 <= k < r ==> SRowCode(SRows(pp)[k]) == []) ==> Compute(pp).Refused? && Compute(pp).error == SRowCode(SRows(pp)[r]) && Compute(pp).detail == ST52 + SDec(r) + SRowText(SRowCode(SRows(pp)[r]))
  ensures STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| > 20 ==> Compute(pp).Refused? && Compute(pp).error == ST30 && Compute(pp).detail == ST24
  ensures STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| > 40 ==> Compute(pp).Refused? && Compute(pp).error == ST22 && Compute(pp).detail == ST20
  ensures Compute(pp).Ok? <==> STop(pp) && SAllOk(SRows(pp)) && |SPS(SRows(pp))| <= 20 && |SCS(SRows(pp))| <= 40
{
  reveal SModeOk(), SPw(), SAllocOk(), SCap(), SDigOk(), SDig(), STop();
  ComputeTop(pp);
  if STop(pp) {
    var plain, cap, digits, pool, mp, mode, allocation := ComputeMid(pp);
    var rows := SRows(pp);
    var init := Acc(map[], [], []);
    FInvInit(rows);
    forall r | 0 <= r < |rows| && SRowCode(rows[r]) != [] && (forall k :: 0 <= k < r ==> SRowCode(rows[k]) == [])
      ensures Compute(pp).Refused? && Compute(pp).error == SRowCode(rows[r]) && Compute(pp).detail == ST52 + SDec(r) + SRowText(SRowCode(rows[r])) {
      FoldBad(rows, 0, init, r);
    }
    var res := Fold(rows, 0, init);
    if res.ROk? { FoldRev(rows, 0, init); reveal SAllOk(); }
    if SAllOk(rows) {
      FoldOk(rows, 0, init);
      CardNoDup(res.acc.projs); CardNoDup(res.acc.cons);
      if |res.acc.projs| <= 20 && |res.acc.cons| <= 40 { CoreShape(rows, res.acc, plain, cap, digits, pool, mp, mode, allocation); }
    }
  }
}

lemma ComputeOk(pp: Opt) returns (acc: Acc, plain: bool, cap: bool, digits: nat, pool: nat, mp: nat, mode: seq<int>, allocation: seq<int>)
  requires Compute(pp).Ok?
  ensures CorePre(SRows(pp), acc, plain, cap, digits, pool, mp, mode, allocation) && Compute(pp) == Core(|SRows(pp)|, acc, plain, cap, digits, pool, mp, mode, allocation)
  ensures plain == !SPw(pp) && cap == SCap(pp) && digits == SDig(pp) && digits <= 9 && pool == SIntV(SMem(pp, ST38)) && mp == (if SPw(pp) then SIntV(SMem(pp, ST41)) else 0)
  ensures Sorted(acc.projs) && |acc.cons| == |SCS(SRows(pp))| && (set y | y in acc.projs) == SPS(SRows(pp))
{
  reveal SModeOk(), SPw(), SAllocOk(), SCap(), SDigOk(), SDig(), STop();
  ComputeTop(pp); ComputeRows(pp);
  plain, cap, digits, pool, mp, mode, allocation := ComputeMid(pp);
  var rows := SRows(pp);
  var init := Acc(map[], [], []);
  FInvInit(rows);
  FoldOk(rows, 0, init);
  acc := Fold(rows, 0, init).acc;
  CardNoDup(acc.cons);
}

lemma NoteFact(pp: Opt) ensures Compute(pp).note == NOTE {
  reveal SModeOk(), SPw(), SAllocOk(), SCap(), SDigOk(), SDig(), STop();
  ComputeTop(pp);
  if STop(pp) {
    var plain, cap, digits, pool, mp, mode, allocation := ComputeMid(pp);
    var r := Fold(SRows(pp), 0, Acc(map[], [], []));
    if r.ROk? && |r.acc.projs| <= 20 && |r.acc.cons| <= 40 { CoreParts(SRows(pp), r.acc, plain, cap, digits, pool, mp, mode, allocation); }
  }
}
