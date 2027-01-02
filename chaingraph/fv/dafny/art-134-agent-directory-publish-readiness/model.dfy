// Model of compute(pp) for the agent directory publish-readiness check: one
// boolean `ready` and an ordered list of gap names from five policy inputs.
// Only the literal boolean true clears a check. A null or absent policy object
// makes the tool throw and is outside the model.

datatype RawIn = RawIn(
  wIsBool: bool,
  wVal: bool,
  jIsBool: bool,
  jVal: bool,
  cIsBool: bool,
  cVal: bool,
  rIsBool: bool,
  rVal: bool,
  aIsBool: bool,
  aVal: bool
)

datatype Out = Out(ready: bool, gaps: seq<seq<char>>)

const G_W: seq<char> := "well_known_path_ok"
const G_J: seq<char> := "jwks_reachable"
const G_C: seq<char> := "card_complete"
const G_R: seq<char> := "rotation_posture_ok"
const G_A: seq<char> := "alg_ed25519"

// ---- raw-slot conversions (decided inside the model, not in the driver) ----

function DecW(r: RawIn): bool
{
  r.wIsBool && r.wVal
}

function DecJ(r: RawIn): bool
{
  r.jIsBool && r.jVal
}

function DecC(r: RawIn): bool
{
  r.cIsBool && r.cVal
}

function DecR(r: RawIn): bool
{
  r.rIsBool && r.rVal
}

function DecA(r: RawIn): bool
{
  r.aIsBool && r.aVal
}

// ---- ordered gap assembly and readiness ----

function Gaps(w: bool, j: bool, c: bool, r: bool, a: bool): seq<seq<char>>
{
  (if !w then [G_W] else []) +
  ((if !j then [G_J] else []) +
  ((if !c then [G_C] else []) +
  ((if !r then [G_R] else []) +
   (if !a then [G_A] else []))))
}

function Contains(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == x || Contains(xs[1..], x)
}

// ---- lemmas ----

lemma ContainsConcat(xs: seq<seq<char>>, ys: seq<seq<char>>, x: seq<char>)
  ensures Contains(xs + ys, x) == (Contains(xs, x) || Contains(ys, x))
  decreases |xs|
{
  if |xs| == 0 {
    assert xs == [];
    assert xs + ys == ys;
  } else {
    assert (xs + ys)[0] == xs[0];
    assert (xs + ys)[1..] == xs[1..] + ys;
    assert Contains(xs + ys, x) == (xs[0] == x || Contains(xs[1..] + ys, x));
    assert Contains(xs, x) == (xs[0] == x || Contains(xs[1..], x));
    ContainsConcat(xs[1..], ys, x);
  }
}

lemma GapsEmpty(w: bool, j: bool, c: bool, r: bool, a: bool)
  ensures (|Gaps(w, j, c, r, a)| == 0) <==> (w && j && c && r && a)
{
  if !w {
    assert Gaps(w, j, c, r, a) == [G_W] +
      ((if !j then [G_J] else []) +
      ((if !c then [G_C] else []) +
      ((if !r then [G_R] else []) +
       (if !a then [G_A] else []))));
  } else if !j {
    assert Gaps(w, j, c, r, a) == [G_J] +
      ((if !c then [G_C] else []) +
      ((if !r then [G_R] else []) +
       (if !a then [G_A] else [])));
  } else if !c {
    assert Gaps(w, j, c, r, a) == [G_C] +
      ((if !r then [G_R] else []) +
       (if !a then [G_A] else []));
  } else if !r {
    assert Gaps(w, j, c, r, a) == [G_R] + (if !a then [G_A] else []);
  } else if !a {
    assert Gaps(w, j, c, r, a) == [G_A];
  } else {
    assert Gaps(w, j, c, r, a) == [];
  }
}

lemma GapsHasW(w: bool, j: bool, c: bool, r: bool, a: bool)
  ensures Contains(Gaps(w, j, c, r, a), G_W) <==> !w
{
  assert G_J != G_W && G_C != G_W && G_R != G_W && G_A != G_W;
  ContainsConcat(if !w then [G_W] else [],
    (if !j then [G_J] else []) +
    ((if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else []))), G_W);
  ContainsConcat(if !j then [G_J] else [],
    (if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else [])), G_W);
  ContainsConcat(if !c then [G_C] else [],
    (if !r then [G_R] else []) + (if !a then [G_A] else []), G_W);
  ContainsConcat(if !r then [G_R] else [],
    (if !a then [G_A] else []), G_W);
}

lemma GapsHasJ(w: bool, j: bool, c: bool, r: bool, a: bool)
  ensures Contains(Gaps(w, j, c, r, a), G_J) <==> !j
{
  assert G_W != G_J && G_C != G_J && G_R != G_J && G_A != G_J;
  ContainsConcat(if !w then [G_W] else [],
    (if !j then [G_J] else []) +
    ((if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else []))), G_J);
  ContainsConcat(if !j then [G_J] else [],
    (if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else [])), G_J);
  ContainsConcat(if !c then [G_C] else [],
    (if !r then [G_R] else []) + (if !a then [G_A] else []), G_J);
  ContainsConcat(if !r then [G_R] else [],
    (if !a then [G_A] else []), G_J);
}

lemma GapsHasC(w: bool, j: bool, c: bool, r: bool, a: bool)
  ensures Contains(Gaps(w, j, c, r, a), G_C) <==> !c
{
  assert G_W != G_C && G_J != G_C && G_R != G_C && G_A != G_C;
  ContainsConcat(if !w then [G_W] else [],
    (if !j then [G_J] else []) +
    ((if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else []))), G_C);
  ContainsConcat(if !j then [G_J] else [],
    (if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else [])), G_C);
  ContainsConcat(if !c then [G_C] else [],
    (if !r then [G_R] else []) + (if !a then [G_A] else []), G_C);
  ContainsConcat(if !r then [G_R] else [],
    (if !a then [G_A] else []), G_C);
}

lemma GapsHasR(w: bool, j: bool, c: bool, r: bool, a: bool)
  ensures Contains(Gaps(w, j, c, r, a), G_R) <==> !r
{
  assert G_W != G_R && G_J != G_R && G_C != G_R && G_A != G_R;
  ContainsConcat(if !w then [G_W] else [],
    (if !j then [G_J] else []) +
    ((if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else []))), G_R);
  ContainsConcat(if !j then [G_J] else [],
    (if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else [])), G_R);
  ContainsConcat(if !c then [G_C] else [],
    (if !r then [G_R] else []) + (if !a then [G_A] else []), G_R);
  ContainsConcat(if !r then [G_R] else [],
    (if !a then [G_A] else []), G_R);
}

lemma GapsHasA(w: bool, j: bool, c: bool, r: bool, a: bool)
  ensures Contains(Gaps(w, j, c, r, a), G_A) <==> !a
{
  assert G_W != G_A && G_J != G_A && G_C != G_A && G_R != G_A;
  ContainsConcat(if !w then [G_W] else [],
    (if !j then [G_J] else []) +
    ((if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else []))), G_A);
  ContainsConcat(if !j then [G_J] else [],
    (if !c then [G_C] else []) +
    ((if !r then [G_R] else []) +
     (if !a then [G_A] else [])), G_A);
  ContainsConcat(if !c then [G_C] else [],
    (if !r then [G_R] else []) + (if !a then [G_A] else []), G_A);
  ContainsConcat(if !r then [G_R] else [],
    (if !a then [G_A] else []), G_A);
}

lemma AllTrueIfNoGaps(w: bool, j: bool, c: bool, r: bool, a: bool)
  requires |Gaps(w, j, c, r, a)| == 0
  ensures w && j && c && r && a
{
  GapsEmpty(w, j, c, r, a);
}

method TwinCompute(r: RawIn) returns (o: Out)
  ensures o.gaps == Gaps(DecW(r), DecJ(r), DecC(r), DecR(r), DecA(r))
  ensures o.ready == (DecW(r) && DecJ(r) && DecC(r) && DecR(r) && DecA(r))
  ensures o.ready <==> (o.gaps == [])
  ensures Contains(o.gaps, G_W) <==> !DecW(r)
  ensures Contains(o.gaps, G_J) <==> !DecJ(r)
  ensures Contains(o.gaps, G_C) <==> !DecC(r)
  ensures Contains(o.gaps, G_R) <==> !DecR(r)
  ensures Contains(o.gaps, G_A) <==> !DecA(r)
{
  var w, j, c, rr, a := DecW(r), DecJ(r), DecC(r), DecR(r), DecA(r);
  o := Out(w && j && c && rr && a, Gaps(w, j, c, rr, a));
  GapsEmpty(w, j, c, rr, a);
  GapsHasW(w, j, c, rr, a);
  GapsHasJ(w, j, c, rr, a);
  GapsHasC(w, j, c, rr, a);
  GapsHasR(w, j, c, rr, a);
  GapsHasA(w, j, c, rr, a);
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.gaps == Gaps(DecW(r), DecJ(r), DecC(r), DecR(r), DecA(r));
  assert o.ready == (DecW(r) && DecJ(r) && DecC(r) && DecR(r) && DecA(r));
  assert o.ready <==> (o.gaps == []);
  assert Contains(o.gaps, G_W) <==> !DecW(r);
  assert Contains(o.gaps, G_J) <==> !DecJ(r);
  assert Contains(o.gaps, G_C) <==> !DecC(r);
  assert Contains(o.gaps, G_R) <==> !DecR(r);
  assert Contains(o.gaps, G_A) <==> !DecA(r);
}

// ---- witnesses: the three fixtures and the edges ----

method WitnessFullyReady()
{
  var r := RawIn(true, true, true, true, true, true, true, true, true, true);
  var o := TwinCompute(r);
  assert o.ready;
  assert o.gaps == [];
}

method WitnessTwoGaps()
{
  var r := RawIn(true, true, true, false, true, false, true, true, true, true);
  var o := TwinCompute(r);
  assert !o.ready;
  assert o.gaps == [G_J, G_C];
}

method WitnessWrongAlg()
{
  var r := RawIn(true, true, true, true, true, true, true, false, true, false);
  var o := TwinCompute(r);
  assert !o.ready;
  assert o.gaps == [G_R, G_A];
}

method WitnessNonBoolFlags()
{
  // isBool slots false with value true: 1 / "true" / {} must never clear a check.
  var r := RawIn(false, true, false, true, false, true, false, true, false, true);
  var o := TwinCompute(r);
  assert !DecW(r) && !DecJ(r) && !DecC(r) && !DecR(r) && !DecA(r);
  assert !o.ready;
  assert o.gaps == [G_W, G_J, G_C, G_R, G_A];
}

method WitnessEmptyRecord()
{
  // Destructuring an empty object yields undefined in every slot.
  var r := RawIn(false, false, false, false, false, false, false, false, false, false);
  var o := TwinCompute(r);
  assert !o.ready;
  assert o.gaps == [G_W, G_J, G_C, G_R, G_A];
}

method WitnessMixedNonBool()
{
  // w clear, j clear, c false, r clear, a non-boolean true-valued slot.
  var r := RawIn(true, true, true, true, true, false, true, true, false, true);
  var o := TwinCompute(r);
  assert !o.ready;
  assert o.gaps == [G_C, G_A];
}
