// Target: art-525-nway-balance-closure-check
//
// Model of compute(pp) over exact reals: Dafny `real` IS the rationals. Balances,
// hop differences, residuals and tolerance are integer minor units carried as
// exact reals (no float types anywhere). as_of is modeled as int minutes since
// Unix epoch; a missing/undeclared as_of is sentinel -1. Clause ids: SPEC
// S1-S19 are AGREED; R/AGREED R1-R5. The twin driver converts JS decimals to
// exact rationals and compiles this model to BigRational.

function AbsZ(x: real): real
{
  if x < 0.0 then -x else x
}

function MaxZ(a: real, b: real): real
{
  if a >= b then a else b
}

datatype Sys = Sys(id: seq<char>, bal: real, asof: int)
datatype Decl = Decl(frm: seq<char>, to: seq<char>, dv: real)
datatype Pair = Pair(a: seq<char>, b: seq<char>, diff: real, decl: real, has: bool, within: bool, agrees: bool, against: bool)
datatype Trip = Trip(ab: real, bc: real, ac: real, res: real, within: bool, basis: int)
datatype O = O(
  systemCount: int,
  tripleCount: int,
  maxAbs: real,
  closure: bool,
  pairs: seq<Pair>,
  triples: seq<Trip>,
  asOfConsistent: bool,
  asOfCount: int,
  gate: seq<char>,
  execState: seq<char>,
  breakCount: int,
  disCount: int,
  suspectCount: int
)

function FindSys(ss: seq<Sys>, id: seq<char>, i: int): int
  decreases |ss| - i
{
  if i < 0 || i >= |ss| then -1
  else if ss[i].id == id then i
  else FindSys(ss, id, i + 1)
}

function Bal(ss: seq<Sys>, id: seq<char>): real
{
  var i := FindSys(ss, id, 0);
  if i < 0 || i >= |ss| then 0.0 else ss[i].bal
}

function FindDecl(ds: seq<Decl>, a: seq<char>, b: seq<char>, i: int): int
  decreases |ds| - i
{
  if i < 0 || i >= |ds| then -1
  else if (ds[i].frm == a && ds[i].to == b) || (ds[i].frm == b && ds[i].to == a) then i
  else FindDecl(ds, a, b, i + 1)
}

function HasDecl(ds: seq<Decl>, a: seq<char>, b: seq<char>): bool
{
  FindDecl(ds, a, b, 0) >= 0
}

function DeclDiff(ds: seq<Decl>, a: seq<char>, b: seq<char>): real
{
  var i := FindDecl(ds, a, b, 0);
  if i < 0 || i >= |ds| then 0.0 else if ds[i].frm == a then ds[i].dv else -ds[i].dv
}

function Diff(ss: seq<Sys>, ds: seq<Decl>, a: seq<char>, b: seq<char>): real
{
  if HasDecl(ds, a, b) then DeclDiff(ds, a, b) else Bal(ss, a) - Bal(ss, b)
}

function Residual(ss: seq<Sys>, ds: seq<Decl>, i: int, j: int, k: int): real
{
  if 0 <= i < j < k < |ss| then
    (Diff(ss, ds, ss[i].id, ss[j].id) + Diff(ss, ds, ss[j].id, ss[k].id)) - Diff(ss, ds, ss[i].id, ss[k].id)
  else 0.0
}

lemma FindDeclSym(ds: seq<Decl>, a: seq<char>, b: seq<char>, i: int)
  decreases |ds| - i
  ensures FindDecl(ds, a, b, i) == FindDecl(ds, b, a, i)
{
  if 0 <= i < |ds| {
    var m1 := (ds[i].frm == a && ds[i].to == b) || (ds[i].frm == b && ds[i].to == a);
    var m2 := (ds[i].frm == b && ds[i].to == a) || (ds[i].frm == a && ds[i].to == b);
    assert m1 == m2;
    if !m1 {
      FindDeclSym(ds, a, b, i + 1);
    }
  }
}

lemma FindDeclCorrect(ds: seq<Decl>, a: seq<char>, b: seq<char>, i: int)
  decreases |ds| - i
  requires FindDecl(ds, a, b, i) >= 0
  ensures FindDecl(ds, a, b, i) >= i && FindDecl(ds, a, b, i) < |ds| &&
    ((ds[FindDecl(ds, a, b, i)].frm == a && ds[FindDecl(ds, a, b, i)].to == b) ||
     (ds[FindDecl(ds, a, b, i)].frm == b && ds[FindDecl(ds, a, b, i)].to == a))
{
  if i < 0 || i >= |ds| {
  } else {
    var m := (ds[i].frm == a && ds[i].to == b) || (ds[i].frm == b && ds[i].to == a);
    if m {
    } else {
      FindDeclCorrect(ds, a, b, i + 1);
    }
  }
}

lemma DeclSymmetric(ds: seq<Decl>, a: seq<char>, b: seq<char>)
  requires a != b
  requires HasDecl(ds, a, b)
  ensures DeclDiff(ds, a, b) == -DeclDiff(ds, b, a)
{
  FindDeclSym(ds, a, b, 0);
  FindDeclCorrect(ds, a, b, 0);
  var i := FindDecl(ds, a, b, 0);
  var j := FindDecl(ds, b, a, 0);
  assert i == j;
  assert i >= 0 && i < |ds|;
  assert (ds[i].frm == a && ds[i].to == b) || (ds[i].frm == b && ds[i].to == a);
  if ds[i].frm == a {
    assert ds[i].frm != b;
  } else {
    assert ds[i].frm == b;
  }
}

lemma BalancesResidualZero(ss: seq<Sys>, ds: seq<Decl>, i: int, j: int, k: int)
  requires 0 <= i < j < k < |ss|
  requires !HasDecl(ds, ss[i].id, ss[j].id)
  requires !HasDecl(ds, ss[j].id, ss[k].id)
  requires !HasDecl(ds, ss[i].id, ss[k].id)
  ensures Residual(ss, ds, i, j, k) == 0.0
{
  assert Diff(ss, ds, ss[i].id, ss[j].id) == Bal(ss, ss[i].id) - Bal(ss, ss[j].id);
  assert Diff(ss, ds, ss[j].id, ss[k].id) == Bal(ss, ss[j].id) - Bal(ss, ss[k].id);
  assert Diff(ss, ds, ss[i].id, ss[k].id) == Bal(ss, ss[i].id) - Bal(ss, ss[k].id);
}

function MaxResFrom(ss: seq<Sys>, ds: seq<Decl>, i: int, j: int, k: int, acc: real): real
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i < 0 || i >= |ss| then acc
  else if j < 0 || j >= |ss| then MaxResFrom(ss, ds, i + 1, i + 2, i + 3, acc)
  else if k < 0 || k >= |ss| then MaxResFrom(ss, ds, i, j + 1, j + 2, acc)
  else MaxResFrom(ss, ds, i, j, k + 1, MaxZ(acc, AbsZ(Residual(ss, ds, i, j, k))))
}

function MaxResidual(ss: seq<Sys>, ds: seq<Decl>): real
{
  MaxResFrom(ss, ds, 0, 1, 2, 0.0)
}

lemma MaxResNonneg(ss: seq<Sys>, ds: seq<Decl>, i: int, j: int, k: int, acc: real)
  requires acc >= 0.0
  ensures MaxResFrom(ss, ds, i, j, k, acc) >= 0.0
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i < 0 || i >= |ss| {
  } else if j < 0 || j >= |ss| {
    MaxResNonneg(ss, ds, i + 1, i + 2, i + 3, acc);
  } else if k < 0 || k >= |ss| {
    MaxResNonneg(ss, ds, i, j + 1, j + 2, acc);
  } else {
    assert MaxZ(acc, AbsZ(Residual(ss, ds, i, j, k))) >= 0.0;
    MaxResNonneg(ss, ds, i, j, k + 1, MaxZ(acc, AbsZ(Residual(ss, ds, i, j, k))));
  }
}

function AllWithinFrom(ss: seq<Sys>, ds: seq<Decl>, tol: real, i: int, j: int, k: int): bool
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i < 0 || i >= |ss| then true
  else if j < 0 || j >= |ss| then AllWithinFrom(ss, ds, tol, i + 1, i + 2, i + 3)
  else if k < 0 || k >= |ss| then AllWithinFrom(ss, ds, tol, i, j + 1, j + 2)
  else AbsZ(Residual(ss, ds, i, j, k)) <= tol && AllWithinFrom(ss, ds, tol, i, j, k + 1)
}

function AllWithin(ss: seq<Sys>, ds: seq<Decl>, tol: real): bool
{
  AllWithinFrom(ss, ds, tol, 0, 1, 2)
}

lemma MaxResLeOfAllWithin(ss: seq<Sys>, ds: seq<Decl>, tol: real, i: int, j: int, k: int, acc: real)
  requires tol >= 0.0
  requires acc <= tol
  requires AllWithinFrom(ss, ds, tol, i, j, k)
  ensures MaxResFrom(ss, ds, i, j, k, acc) <= tol
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i < 0 || i >= |ss| {
  } else if j < 0 || j >= |ss| {
    assert AllWithinFrom(ss, ds, tol, i, j, k) == AllWithinFrom(ss, ds, tol, i + 1, i + 2, i + 3);
    MaxResLeOfAllWithin(ss, ds, tol, i + 1, i + 2, i + 3, acc);
  } else if k < 0 || k >= |ss| {
    assert AllWithinFrom(ss, ds, tol, i, j, k) == AllWithinFrom(ss, ds, tol, i, j + 1, j + 2);
    MaxResLeOfAllWithin(ss, ds, tol, i, j + 1, j + 2, acc);
  } else {
    assert AbsZ(Residual(ss, ds, i, j, k)) <= tol;
    assert MaxZ(acc, AbsZ(Residual(ss, ds, i, j, k))) <= tol;
    MaxResLeOfAllWithin(ss, ds, tol, i, j, k + 1, MaxZ(acc, AbsZ(Residual(ss, ds, i, j, k))));
  }
}

lemma MaxResidualWithin(ss: seq<Sys>, ds: seq<Decl>, tol: real)
  requires tol >= 0.0
  requires AllWithin(ss, ds, tol)
  ensures MaxResidual(ss, ds) <= tol
{
  MaxResLeOfAllWithin(ss, ds, tol, 0, 1, 2, 0.0);
}

function TripBasis(ds: seq<Decl>, a: seq<char>, b: seq<char>, c: seq<char>): int
{
  var h1 := HasDecl(ds, a, b);
  var h2 := HasDecl(ds, b, c);
  var h3 := HasDecl(ds, a, c);
  if h1 && h2 && h3 then 1 else if !h1 && !h2 && !h3 then 0 else 2
}

function PairsFrom(ss: seq<Sys>, ds: seq<Decl>, tol: real, auth: seq<char>, i: int, j: int): seq<Pair>
  decreases |ss| - i, |ss| - j
{
  if i < 0 || i >= |ss| then []
  else if j < 0 || j >= |ss| then PairsFrom(ss, ds, tol, auth, i + 1, i + 2)
  else
    var a := ss[i].id;
    var b := ss[j].id;
    var d := Diff(ss, ds, a, b);
    var hd := HasDecl(ds, a, b);
    var dd := DeclDiff(ds, a, b);
    var ag := AbsZ(dd - (Bal(ss, a) - Bal(ss, b))) <= tol;
    [Pair(a, b, d, dd, hd, AbsZ(d) <= tol, ag, a == auth || b == auth)]
    + PairsFrom(ss, ds, tol, auth, i, j + 1)
}

function Pairs(ss: seq<Sys>, ds: seq<Decl>, tol: real, auth: seq<char>): seq<Pair>
{
  PairsFrom(ss, ds, tol, auth, 0, 1)
}

lemma PairsFields(ss: seq<Sys>, ds: seq<Decl>, tol: real, auth: seq<char>, i: int, j: int)
  ensures forall p <- PairsFrom(ss, ds, tol, auth, i, j) ::
    p.within == (AbsZ(p.diff) <= tol) &&
    p.agrees == (AbsZ(p.decl - (Bal(ss, p.a) - Bal(ss, p.b))) <= tol) &&
    p.against == (p.a == auth || p.b == auth)
  decreases |ss| - i, |ss| - j
{
  if i < 0 || i >= |ss| {
  } else if j < 0 || j >= |ss| {
    PairsFields(ss, ds, tol, auth, i + 1, i + 2);
  } else {
    PairsFields(ss, ds, tol, auth, i, j + 1);
  }
}

function DeclSymmetricOK(ds: seq<Decl>, a: seq<char>, b: seq<char>): bool
{
  !HasDecl(ds, a, b) || DeclDiff(ds, a, b) == -DeclDiff(ds, b, a)
}

lemma DeclSymmetricOKProof(ds: seq<Decl>, a: seq<char>, b: seq<char>)
  requires a != b
  ensures DeclSymmetricOK(ds, a, b)
{
  if HasDecl(ds, a, b) {
    DeclSymmetric(ds, a, b);
  }
}

lemma PairsSymmetricOK(ss: seq<Sys>, ds: seq<Decl>, tol: real, auth: seq<char>, i: int, j: int)
  requires SysValid(ss)
  requires 0 <= i < j
  ensures forall p <- PairsFrom(ss, ds, tol, auth, i, j) :: p.has ==> DeclSymmetricOK(ds, p.a, p.b)
  decreases |ss| - i, |ss| - j
{
  if i >= |ss| {
  } else if j >= |ss| {
    PairsSymmetricOK(ss, ds, tol, auth, i + 1, i + 2);
  } else {
    var a := ss[i].id;
    var b := ss[j].id;
    assert a != b;
    if HasDecl(ds, a, b) {
      DeclSymmetricOKProof(ds, a, b);
    }
    PairsSymmetricOK(ss, ds, tol, auth, i, j + 1);
  }
}

function TripsFrom(ss: seq<Sys>, ds: seq<Decl>, tol: real, i: int, j: int, k: int): seq<Trip>
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i < 0 || i >= |ss| then []
  else if j < 0 || j >= |ss| then TripsFrom(ss, ds, tol, i + 1, i + 2, i + 3)
  else if k < 0 || k >= |ss| then TripsFrom(ss, ds, tol, i, j + 1, j + 2)
  else
    var r := Residual(ss, ds, i, j, k);
    [Trip(Diff(ss, ds, ss[i].id, ss[j].id),
          Diff(ss, ds, ss[j].id, ss[k].id),
          Diff(ss, ds, ss[i].id, ss[k].id),
          r, AbsZ(r) <= tol, TripBasis(ds, ss[i].id, ss[j].id, ss[k].id))]
    + TripsFrom(ss, ds, tol, i, j, k + 1)
}

function Trips(ss: seq<Sys>, ds: seq<Decl>, tol: real): seq<Trip>
{
  TripsFrom(ss, ds, tol, 0, 1, 2)
}

lemma TripsWithin(ss: seq<Sys>, ds: seq<Decl>, tol: real, i: int, j: int, k: int)
  ensures forall t <- TripsFrom(ss, ds, tol, i, j, k) :: t.within == (AbsZ(t.res) <= tol)
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i < 0 || i >= |ss| {
  } else if j < 0 || j >= |ss| {
    TripsWithin(ss, ds, tol, i + 1, i + 2, i + 3);
  } else if k < 0 || k >= |ss| {
    TripsWithin(ss, ds, tol, i, j + 1, j + 2);
  } else {
    TripsWithin(ss, ds, tol, i, j, k + 1);
  }
}

lemma TripsBalancesZero(ss: seq<Sys>, ds: seq<Decl>, tol: real, i: int, j: int, k: int)
  requires 0 <= i < j < k
  ensures forall t <- TripsFrom(ss, ds, tol, i, j, k) :: t.basis == 0 ==> t.res == 0.0
  decreases |ss| - i, |ss| - j, |ss| - k
{
  if i >= |ss| {
  } else if j >= |ss| {
    TripsBalancesZero(ss, ds, tol, i + 1, i + 2, i + 3);
  } else if k >= |ss| {
    TripsBalancesZero(ss, ds, tol, i, j + 1, j + 2);
  } else {
    var bs := TripBasis(ds, ss[i].id, ss[j].id, ss[k].id);
    if bs == 0 {
      assert !HasDecl(ds, ss[i].id, ss[j].id);
      assert !HasDecl(ds, ss[j].id, ss[k].id);
      assert !HasDecl(ds, ss[i].id, ss[k].id);
      BalancesResidualZero(ss, ds, i, j, k);
      assert Residual(ss, ds, i, j, k) == 0.0;
    }
    TripsBalancesZero(ss, ds, tol, i, j, k + 1);
  }
}

function CountWithin(ps: seq<Pair>, i: int): int
  decreases |ps| - i
{
  if i < 0 || i >= |ps| then 0 else (if ps[i].within then 1 else 0) + CountWithin(ps, i + 1)
}

function CountDis(ps: seq<Pair>, i: int): int
  decreases |ps| - i
{
  if i < 0 || i >= |ps| then 0 else (if ps[i].has && !ps[i].agrees then 1 else 0) + CountDis(ps, i + 1)
}

function BreakCount(ps: seq<Pair>): int
{
  |ps| - CountWithin(ps, 0)
}

function AnyBreak(ps: seq<Pair>, i: int): bool
  decreases |ps| - i
{
  if i < 0 || i >= |ps| then false else !ps[i].within || AnyBreak(ps, i + 1)
}

function AllBreaksContain(ps: seq<Pair>, id: seq<char>, i: int): bool
  decreases |ps| - i
{
  if i < 0 || i >= |ps| then true
  else if !ps[i].within && ps[i].a != id && ps[i].b != id then false
  else AllBreaksContain(ps, id, i + 1)
}

function SuspectCountFrom(ss: seq<Sys>, ps: seq<Pair>, i: int): int
  decreases |ss| - i
{
  if i < 0 || i >= |ss| then 0
  else (if AnyBreak(ps, 0) && AllBreaksContain(ps, ss[i].id, 0) then 1 else 0)
       + SuspectCountFrom(ss, ps, i + 1)
}

function SuspectCount(ss: seq<Sys>, ps: seq<Pair>): int
{
  SuspectCountFrom(ss, ps, 0)
}

function AsOfCountFrom(ss: seq<Sys>, i: int, seen: seq<int>): int
  decreases |ss| - i
{
  if i < 0 || i >= |ss| then |seen|
  else if ss[i].asof in seen then AsOfCountFrom(ss, i + 1, seen)
  else AsOfCountFrom(ss, i + 1, seen + [ss[i].asof])
}

function AsOfCount(ss: seq<Sys>): int
{
  AsOfCountFrom(ss, 0, [])
}

function AnyMissing(ss: seq<Sys>, i: int): bool
  decreases |ss| - i
{
  if i < 0 || i >= |ss| then false else ss[i].asof == -1 || AnyMissing(ss, i + 1)
}

function AsOfConsistent(ss: seq<Sys>): bool
{
  !AnyMissing(ss, 0) && AsOfCount(ss) == 1
}

function TriCount(n: int): int
{
  n * (n - 1) * (n - 2) / 6
}

function GatePolicy(ss: seq<Sys>, ds: seq<Decl>, tol: real, auth: seq<char>): seq<char>
{
  var ps := Pairs(ss, ds, tol, auth);
  if AsOfConsistent(ss) && AllWithin(ss, ds, tol) && CountWithin(ps, 0) == |ps| && CountDis(ps, 0) == 0
  then "auto_pass" else "review_required"
}

function ExecState(ss: seq<Sys>): seq<char>
{
  if AsOfConsistent(ss) then "ran" else "ran_stale"
}

predicate SysValid(ss: seq<Sys>)
{
  (forall i :: 0 <= i < |ss| ==> ss[i].id != "")
  &&
  (forall i, j :: 0 <= i < j < |ss| ==> ss[i].id != ss[j].id)
}

predicate DeclValid(ss: seq<Sys>, ds: seq<Decl>)
{
  (forall i :: 0 <= i < |ds| ==>
    ds[i].frm != ds[i].to &&
    (exists k :: 0 <= k < |ss| && ss[k].id == ds[i].frm) &&
    (exists k :: 0 <= k < |ss| && ss[k].id == ds[i].to))
  &&
  (forall i, j :: 0 <= i < j < |ds| ==>
    !((ds[i].frm == ds[j].frm && ds[i].to == ds[j].to) ||
      (ds[i].frm == ds[j].to && ds[i].to == ds[j].frm)))
}

method TwinCompute(
  tolerance: real,
  systems: seq<Sys>,
  declared: seq<Decl>,
  authoritative: seq<char>
) returns (o: O)
  requires tolerance >= 0.0
  requires 3 <= |systems| <= 12
  requires SysValid(systems)
  requires authoritative != ""
  requires exists i :: 0 <= i < |systems| && systems[i].id == authoritative
  requires DeclValid(systems, declared)
  // SPEC S1
  ensures o.systemCount == |systems|
  // SPEC S2
  ensures o.tripleCount == TriCount(|systems|)
  // SPEC S3
  ensures o.pairs == Pairs(systems, declared, tolerance, authoritative)
  // SPEC S5
  ensures o.triples == Trips(systems, declared, tolerance)
  // SPEC S4
  ensures forall p <- o.pairs :: p.has ==> DeclSymmetricOK(declared, p.a, p.b)
  // SPEC S6
  ensures forall t <- o.triples :: t.basis == 0 ==> t.res == 0.0
  // SPEC S7
  ensures o.maxAbs == MaxResidual(systems, declared)
  // SPEC S8
  ensures forall p <- o.pairs :: p.within == (AbsZ(p.diff) <= tolerance)
  // SPEC S9
  ensures forall t <- o.triples :: t.within == (AbsZ(t.res) <= tolerance)
  // SPEC S10
  ensures o.closure == AllWithin(systems, declared, tolerance)
  // SPEC S11
  ensures o.closure ==> o.maxAbs <= tolerance
  // SPEC S12
  ensures o.breakCount == BreakCount(o.pairs)
  // SPEC S13
  ensures o.disCount == CountDis(o.pairs, 0)
  // SPEC S14
  ensures o.suspectCount == SuspectCount(systems, o.pairs)
  // SPEC S15
  ensures o.asOfConsistent == AsOfConsistent(systems)
  // SPEC S16
  ensures o.gate == GatePolicy(systems, declared, tolerance, authoritative)
  // SPEC S17
  ensures o.execState == ExecState(systems)
  // SPEC S18
  ensures forall p <- o.pairs :: p.against == (p.a == authoritative || p.b == authoritative)
  // SPEC S19
  ensures o.asOfCount == AsOfCount(systems)
{
  var ps := Pairs(systems, declared, tolerance, authoritative);
  var ts := Trips(systems, declared, tolerance);
  var mr := MaxResidual(systems, declared);
  var cw := AllWithin(systems, declared, tolerance);
  var bc := BreakCount(ps);
  var dc := CountDis(ps, 0);
  var sc := SuspectCount(systems, ps);
  var ao := AsOfConsistent(systems);
  var aoc := AsOfCount(systems);
  var gp := GatePolicy(systems, declared, tolerance, authoritative);
  var es := ExecState(systems);

  MaxResNonneg(systems, declared, 0, 1, 2, 0.0);
  if cw {
    MaxResidualWithin(systems, declared, tolerance);
  }
  PairsFields(systems, declared, tolerance, authoritative, 0, 1);
  PairsSymmetricOK(systems, declared, tolerance, authoritative, 0, 1);
  TripsWithin(systems, declared, tolerance, 0, 1, 2);
  TripsBalancesZero(systems, declared, tolerance, 0, 1, 2);

  o := O(|systems|, TriCount(|systems|), mr, cw, ps, ts, ao, aoc, gp, es, bc, dc, sc);
}

method AssertTwinComputeClauses(
  tolerance: real,
  systems: seq<Sys>,
  declared: seq<Decl>,
  authoritative: seq<char>
)
  requires tolerance >= 0.0
  requires 3 <= |systems| <= 12
  requires SysValid(systems)
  requires authoritative != ""
  requires exists i :: 0 <= i < |systems| && systems[i].id == authoritative
  requires DeclValid(systems, declared)
{
  var o := TwinCompute(tolerance, systems, declared, authoritative);
  assert o.systemCount == |systems|;
  assert o.tripleCount == TriCount(|systems|);
  assert o.pairs == Pairs(systems, declared, tolerance, authoritative);
  assert o.triples == Trips(systems, declared, tolerance);
  assert forall p <- o.pairs :: p.has ==> DeclSymmetricOK(declared, p.a, p.b);
  assert forall t <- o.triples :: t.basis == 0 ==> t.res == 0.0;
  assert o.maxAbs == MaxResidual(systems, declared);
  assert forall p <- o.pairs :: p.within == (AbsZ(p.diff) <= tolerance);
  assert forall t <- o.triples :: t.within == (AbsZ(t.res) <= tolerance);
  assert o.closure == AllWithin(systems, declared, tolerance);
  assert o.closure ==> o.maxAbs <= tolerance;
  assert o.breakCount == BreakCount(o.pairs);
  assert o.disCount == CountDis(o.pairs, 0);
  assert o.suspectCount == SuspectCount(systems, o.pairs);
  assert o.asOfConsistent == AsOfConsistent(systems);
  assert o.gate == GatePolicy(systems, declared, tolerance, authoritative);
  assert o.execState == ExecState(systems);
  assert forall p <- o.pairs :: p.against == (p.a == authoritative || p.b == authoritative);
  assert o.asOfCount == AsOfCount(systems);
}
