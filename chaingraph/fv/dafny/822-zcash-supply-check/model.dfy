// Dafny model of compute() for 822-zcash-supply-check.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// An object's members come in the order JavaScript's Object.keys gives them.
// Numbers are the exact values of the input doubles; every figure the kernel adds up is a whole
// number of at most 2^52 in size, which doubles hold exactly, so the model works on exact integers.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MT = NoT | T(t: seq<int>)
datatype MF = NoF | F(fs: seq<seq<int>>)
datatype MB = NoB | B(maxPool: int, maxClaimed: int)
datatype Issue =
  | Mismatch(code: seq<int>, total: int, claimed: int, delta: int, detail: seq<int>)
  | NegPool(code: seq<int>, pool: seq<int>, bal: int, detail: seq<int>)
datatype Ev = Ev(recordType: seq<int>, toolId: seq<int>, toolVersion: seq<int>, refused: bool, poolsChecked: int,
                 computedFrom: seq<int>, chainVerified: bool, pii: bool, refusalFree: bool)
datatype Out =
  | Refused(verdict: seq<int>, because: seq<int>, field: MT, fields: MF, maxes: MB, issues: seq<Issue>, review: bool, ev: Ev)
  | Ok(verdict: seq<int>, meth: seq<int>, pools: seq<int>, total: int, claimed: int, delta: int, negs: seq<seq<int>>,
       issues: seq<Issue>, review: bool, ev: Ev)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const NAMES: seq<seq<int>> := [U("transparent"), U("sprout"), U("sapling"), U("orchard")]
const UPPER: seq<seq<int>> := [U("TRANSPARENT"), U("SPROUT"), U("SAPLING"), U("ORCHARD")]
const FIELDS: seq<seq<int>> := [U("pools.transparent"), U("pools.sprout"), U("pools.sapling"), U("pools.orchard"), U("claimed_supply_zat")]
const MAX_POOL: int := 1125899906842624
const MAX_CLAIMED: int := 4503599627370496

function Find(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Find(ps[1..], key)
}
// obj[key] for an object; any other value has none of the named fields (pp || {} included).
function Get(o: Opt, key: seq<int>): Opt { if o.Some? && o.v.JObj? then Find(o.v.o, key) else None }
function Field(pp: Opt, i: int): Opt { if 0 <= i < 4 then Get(Get(pp, U("pools")), NAMES[i]) else Get(pp, U("claimed_supply_zat")) }
// Object.keys(poolsIn): the member names when pools is an object, else none.
function PoolKeys(pp: Opt): seq<seq<int>> {
  var p := Get(pp, U("pools"));
  if p.Some? && p.v.JObj? then seq(|p.v.o|, i requires 0 <= i < |p.v.o| => p.v.o[i].0) else []
}
predicate NonNumeric(v: Opt) { v.Some? && !v.v.JNum? }
function Num(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else 0.0 }

// The first i in [from, 4) whose pool is present and not a number, or 4.
function FirstBadPool(pp: Opt, from: int): (r: int) requires 0 <= from <= 4 ensures from <= r <= 4 decreases 4 - from {
  if from == 4 then 4 else if NonNumeric(Field(pp, from)) then from else FirstBadPool(pp, from + 1)
}
function FirstUnknown(ks: seq<seq<int>>, from: int): (r: int) requires 0 <= from <= |ks| ensures from <= r <= |ks| decreases |ks| - from {
  if from == |ks| then from else if !(ks[from] in NAMES) then from else FirstUnknown(ks, from + 1)
}
function Keep(s: seq<seq<int>>, k: seq<bool>): seq<seq<int>> requires |s| == |k| decreases |s| {
  if |s| == 0 then [] else Keep(s[..|s| - 1], k[..|s| - 1]) + (if k[|s| - 1] then [s[|s| - 1]] else [])
}
predicate Frac(r: real) { r != r.Floor as real }

function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
// String(n) for a whole number below 10^21 in size.
function Dec(n: int): seq<int> { if n < 0 then [45] + Digits(-n) else Digits(n) }

function EvOf(refused: bool): Ev {
  Ev(U("zcash_supply_check"), U("822-zcash-supply-check"), U("1.0.0"), refused, if refused then 0 else 4,
     if refused then [] else U("caller_pasted_values_only"), false, false, !refused)
}
function Ref(because: seq<int>, field: MT, fields: MF, maxes: MB): Out {
  Refused(U("refused"), because, field, fields, maxes, [], true, EvOf(true))
}
function NegIssue(i: int, bal: int): seq<Issue> requires 0 <= i < 4 {
  if bal < 0 then [NegPool(U("NEGATIVE_POOL_") + UPPER[i], NAMES[i], bal,
    U("negative ") + NAMES[i] + U(" pool balance is an invalid chain state per the pinned negative-balance consensus rule"))] else []
}

opaque function Compute(pp: Opt): Out {
  var bad := FirstBadPool(pp, 0);
  var cl := Field(pp, 4);
  var ks := PoolKeys(pp);
  var unk := FirstUnknown(ks, 0);
  if bad < 4 then Ref(U("non_numeric_value_in_declared_field"), T(FIELDS[bad]), NoF, NoB)
  else if cl.Some? && cl.v != JNull && !cl.v.JNum? then Ref(U("non_numeric_value_in_declared_field"), T(FIELDS[4]), NoF, NoB)
  else if unk < |ks| then Ref(U("pool_name_outside_pinned_four"), T(U("pools.") + ks[unk]), NoF, NoB)
  else if cl.None? || cl.v == JNull then Ref(U("claimed_supply_zat_absent"), T(FIELDS[4]), NoF, NoB)
  else
    var miss := Keep(NAMES, [Field(pp, 0).None?, Field(pp, 1).None?, Field(pp, 2).None?, Field(pp, 3).None?]);
    if miss != [] then Ref(U("pinned_pool_absent"), NoT, F(miss), NoB)
    else
      var v0, v1, v2, v3, v4 := Num(Field(pp, 0)), Num(Field(pp, 1)), Num(Field(pp, 2)), Num(Field(pp, 3)), Num(Field(pp, 4));
      var frac := Keep(FIELDS, [Frac(v0), Frac(v1), Frac(v2), Frac(v3), Frac(v4)]);
      if frac != [] then Ref(U("fractional_zatoshi_value"), NoT, F(frac), NoB)
      else
        var mp := MAX_POOL as real;
        var mc := MAX_CLAIMED as real;
        var big := Keep(FIELDS, [v0 > mp || v0 < -mp, v1 > mp || v1 < -mp, v2 > mp || v2 < -mp, v3 > mp || v3 < -mp, v4 > mc || v4 < -mc]);
        if big != [] then Ref(U("value_above_declared_safe_arithmetic_bound"), NoT, F(big), B(MAX_POOL, MAX_CLAIMED))
        else
          var p0, p1, p2, p3, c := v0.Floor, v1.Floor, v2.Floor, v3.Floor, v4.Floor;
          var total := p0 + p1 + p2 + p3;
          var delta := total - c;
          var negs := Keep(NAMES, [p0 < 0, p1 < 0, p2 < 0, p3 < 0]);
          var mis := if delta != 0 then [Mismatch(U("SUPPLY_MISMATCH"), total, c, delta,
            U("pools sum to ") + Dec(total) + U(" zatoshi; claimed supply is ") + Dec(c) + U(" zatoshi; signed difference ") + Dec(delta) + U(" zatoshi"))] else [];
          var issues := mis + NegIssue(0, p0) + NegIssue(1, p1) + NegIssue(2, p2) + NegIssue(3, p3);
          var verdict := if negs != [] then U("negative_pool_balance") else if delta != 0 then U("supply_mismatch") else U("conserved");
          Ok(verdict, U("turnstile_balance_identity_check"), [p0, p1, p2, p3], total, c, delta, negs, issues, delta != 0 || negs != [], EvOf(false))
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Refused? ==> o.verdict == U("refused") && o.because in SB && o.issues == [] && o.review && (o.field.T? <==> o.because in SB[..3]) && (o.fields.F? <==> o.because !in SB[..3]) && (o.maxes.B? <==> o.because == SB[5])
  ensures (o.Refused? && o.because == SB[1]) <==> SC2(pp) && !SC1(pp)
  ensures (o.Refused? && o.because == SB[2]) <==> SGone(SV(pp, 4)) && !SC1(pp) && !SC2(pp)
  ensures (o.Refused? && o.because == SB[3]) <==> SC4(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4))
  ensures (o.Refused? && o.because == SB[4]) <==> SC5(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4)) && !SC4(pp)
  ensures (o.Refused? && o.because == SB[5]) <==> SC6(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4)) && !SC4(pp) && !SC5(pp)
  ensures o.Refused? && o.because == SB[0] ==> exists i :: 0 <= i <= 4 && o.field == T(SFIELDS[i]) && SBadF(pp, i) && forall j :: 0 <= j < i ==> !SBadF(pp, j)
  ensures o.Refused? && o.because == SB[1] ==> exists i :: 0 <= i < |SKeys(pp)| && o.field == T(U("pools.") + SKeys(pp)[i]) && SKeys(pp)[i] !in SNAMES && forall j :: 0 <= j < i ==> SKeys(pp)[j] in SNAMES
  ensures o.Refused? && o.because == SB[2] ==> o.field == T(SFIELDS[4])
  ensures o.Refused? && o.because == SB[3] ==> o.fields == F(SPick(SNAMES, seq(4, i => SV(pp, i) == None)))
  ensures o.Refused? && o.because == SB[4] ==> o.fields == F(SPick(SFIELDS, seq(5, i => !SWhole(SR(SV(pp, i))))))
  ensures o.Refused? && o.because == SB[5] ==> o.fields == F(SPick(SFIELDS, seq(5, i => SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real))) && o.maxes == B(SP50, SP52)
  ensures o.Ok? ==> |o.pools| == 4 && (forall i :: 0 <= i < 4 ==> SV(pp, i) == Some(JNum(o.pools[i] as real))) && SV(pp, 4) == Some(JNum(o.claimed as real))
  ensures o.Ok? ==> o.total == o.pools[0] + o.pools[1] + o.pools[2] + o.pools[3] && o.delta == o.total - o.claimed
  ensures o.Ok? ==> o.negs == SPick(SNAMES, seq(4, i => SR(SV(pp, i)) < 0.0))
  ensures o.Ok? ==> o.verdict == (if o.negs != [] then U("negative_pool_balance") else if o.delta != 0 then U("supply_mismatch") else U("conserved"))
  ensures o.Ok? ==> o.issues == (if o.delta != 0 then [SMis(o.total, o.claimed, o.delta)] else []) + seq(|o.negs|, i requires 0 <= i < |o.negs| => SNeg(o.negs[i], SR(SF(SF(pp, U("pools")), o.negs[i])).Floor))
  ensures o.Ok? ==> o.review == (o.delta != 0 || o.negs != []) && o.meth == U("turnstile_balance_identity_check") && o.ev.poolsChecked == 4 && o.ev.computedFrom == U("caller_pasted_values_only")
  ensures o.ev.recordType == U("zcash_supply_check") && o.ev.toolId == U("822-zcash-supply-check") && o.ev.toolVersion == U("1.0.0") && o.ev.refused == o.Refused? && o.ev.refusalFree == o.Ok? && !o.ev.chainVerified && !o.ev.pii
{
  o := Compute(pp);
  HCodes(pp); HFields(pp); HNumbers(pp); HResult(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Refused? ==> o.verdict == U("refused") && o.because in SB && o.issues == [] && o.review && (o.field.T? <==> o.because in SB[..3]) && (o.fields.F? <==> o.because !in SB[..3]) && (o.maxes.B? <==> o.because == SB[5]);
  assert (o.Refused? && o.because == SB[1]) <==> SC2(pp) && !SC1(pp);
  assert (o.Refused? && o.because == SB[2]) <==> SGone(SV(pp, 4)) && !SC1(pp) && !SC2(pp);
  assert (o.Refused? && o.because == SB[3]) <==> SC4(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4));
  assert (o.Refused? && o.because == SB[4]) <==> SC5(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4)) && !SC4(pp);
  assert (o.Refused? && o.because == SB[5]) <==> SC6(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4)) && !SC4(pp) && !SC5(pp);
  assert o.Refused? && o.because == SB[0] ==> exists i :: 0 <= i <= 4 && o.field == T(SFIELDS[i]) && SBadF(pp, i) && forall j :: 0 <= j < i ==> !SBadF(pp, j);
  assert o.Refused? && o.because == SB[1] ==> exists i :: 0 <= i < |SKeys(pp)| && o.field == T(U("pools.") + SKeys(pp)[i]) && SKeys(pp)[i] !in SNAMES && forall j :: 0 <= j < i ==> SKeys(pp)[j] in SNAMES;
  assert o.Refused? && o.because == SB[2] ==> o.field == T(SFIELDS[4]);
  assert o.Refused? && o.because == SB[3] ==> o.fields == F(SPick(SNAMES, seq(4, i => SV(pp, i) == None)));
  assert o.Refused? && o.because == SB[4] ==> o.fields == F(SPick(SFIELDS, seq(5, i => !SWhole(SR(SV(pp, i))))));
  assert o.Refused? && o.because == SB[5] ==> o.fields == F(SPick(SFIELDS, seq(5, i => SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real))) && o.maxes == B(SP50, SP52);
  assert o.Ok? ==> |o.pools| == 4 && (forall i :: 0 <= i < 4 ==> SV(pp, i) == Some(JNum(o.pools[i] as real))) && SV(pp, 4) == Some(JNum(o.claimed as real));
  assert o.Ok? ==> o.total == o.pools[0] + o.pools[1] + o.pools[2] + o.pools[3] && o.delta == o.total - o.claimed;
  assert o.Ok? ==> o.negs == SPick(SNAMES, seq(4, i => SR(SV(pp, i)) < 0.0));
  assert o.Ok? ==> o.verdict == (if o.negs != [] then U("negative_pool_balance") else if o.delta != 0 then U("supply_mismatch") else U("conserved"));
  assert o.Ok? ==> o.issues == (if o.delta != 0 then [SMis(o.total, o.claimed, o.delta)] else []) + seq(|o.negs|, i requires 0 <= i < |o.negs| => SNeg(o.negs[i], SR(SF(SF(pp, U("pools")), o.negs[i])).Floor));
  assert o.Ok? ==> o.review == (o.delta != 0 || o.negs != []) && o.meth == U("turnstile_balance_identity_check") && o.ev.poolsChecked == 4 && o.ev.computedFrom == U("caller_pasted_values_only");
  assert o.ev.recordType == U("zcash_supply_check") && o.ev.toolId == U("822-zcash-supply-check") && o.ev.toolVersion == U("1.0.0") && o.ev.refused == o.Refused? && o.ev.refusalFree == o.Ok? && !o.ev.chainVerified && !o.ev.pii;
}

// ---- Specification helpers, written apart from the model's functions ----

const SNAMES: seq<seq<int>> := [U("transparent"), U("sprout"), U("sapling"), U("orchard")]
const SFIELDS: seq<seq<int>> := [U("pools.transparent"), U("pools.sprout"), U("pools.sapling"), U("pools.orchard"), U("claimed_supply_zat")]
const SB: seq<seq<int>> := [U("non_numeric_value_in_declared_field"), U("pool_name_outside_pinned_four"), U("claimed_supply_zat_absent"),
  U("pinned_pool_absent"), U("fractional_zatoshi_value"), U("value_above_declared_safe_arithmetic_bound")]
const SP50: int := 0x4_0000_0000_0000
const SP52: int := 0x10_0000_0000_0000

// The member named key of an object value (the first one), else none.
function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if ps == [] then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
function SF(o: Opt, key: seq<int>): Opt { match o case Some(JObj(ps)) => SFind(ps, key) case _ => None }
// The value of declared field i: the four pools in their pinned order, then the claimed supply.
function SV(pp: Opt, i: int): Opt { if i == 4 then SF(pp, U("claimed_supply_zat")) else if 0 <= i < 4 then SF(SF(pp, U("pools")), SNAMES[i]) else None }
// Present (even null) and not a number.
ghost predicate SNotNum(v: Opt) { v != None && !(exists r :: v == Some(JNum(r))) }
predicate SGone(v: Opt) { v == None || v == Some(JNull) }
function SR(v: Opt): real { match v case Some(JNum(r)) => r case _ => 0.0 }
function SKeys(pp: Opt): seq<seq<int>> { match SF(pp, U("pools")) case Some(JObj(ps)) => seq(|ps|, i requires 0 <= i < |ps| => ps[i].0) case _ => [] }
predicate SWhole(r: real) { r - r.Floor as real == 0.0 }
function SBound(i: int): int { if i == 4 then SP52 else SP50 }
// The entries of s whose flag in keep is set, in order.
function SPick(s: seq<seq<int>>, keep: seq<bool>): seq<seq<int>> requires |keep| == |s| decreases |s| {
  if s == [] then [] else SPick(s[..|s| - 1], keep[..|s| - 1]) + (if keep[|s| - 1] then [s[|s| - 1]] else [])
}
function SNat(n: nat): seq<int> decreases n { (if n >= 10 then SNat(n / 10) else []) + [48 + n % 10] }
function SText(n: int): seq<int> { if n >= 0 then SNat(n) else U("-") + SNat(-n) }
function SUpper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
function SMis(total: int, claimed: int, delta: int): Issue {
  Mismatch(U("SUPPLY_MISMATCH"), total, claimed, delta, U("pools sum to ") + SText(total) + U(" zatoshi; claimed supply is ") + SText(claimed) + U(" zatoshi; signed difference ") + SText(delta) + U(" zatoshi"))
}
function SNeg(name: seq<int>, bal: int): Issue {
  NegPool(U("NEGATIVE_POOL_") + SUpper(name), name, bal, U("negative ") + name + U(" pool balance is an invalid chain state per the pinned negative-balance consensus rule"))
}
// The stage conditions, in the kernel's order.
// Field i holds a value that is not a number (a null claimed supply counts as absent).
ghost predicate SBadF(pp: Opt, i: int) { SNotNum(SV(pp, i)) && (i < 4 || !SGone(SV(pp, i))) }
ghost predicate SC1(pp: Opt) { exists i :: 0 <= i <= 4 && SBadF(pp, i) }
ghost predicate SC2(pp: Opt) { exists k :: k in SKeys(pp) && k !in SNAMES }
ghost predicate SC4(pp: Opt) { exists i :: 0 <= i < 4 && SV(pp, i) == None }
ghost predicate SC5(pp: Opt) { exists i :: 0 <= i <= 4 && !SWhole(SR(SV(pp, i))) }
ghost predicate SC6(pp: Opt) { exists i :: 0 <= i <= 4 && (SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real) }

// ---- The clauses, proved about the opaque Compute in groups ----

lemma HCodes(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> o.verdict == U("refused") && o.because in SB && o.issues == [] && o.review && (o.field.T? <==> o.because in SB[..3]) && (o.fields.F? <==> o.because !in SB[..3]) && (o.maxes.B? <==> o.because == SB[5])
  ensures var o := Compute(pp); (o.Refused? && o.because == SB[1]) <==> SC2(pp) && !SC1(pp)
  ensures var o := Compute(pp); (o.Refused? && o.because == SB[2]) <==> SGone(SV(pp, 4)) && !SC1(pp) && !SC2(pp)
  ensures var o := Compute(pp); (o.Refused? && o.because == SB[3]) <==> SC4(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4))
  ensures var o := Compute(pp); (o.Refused? && o.because == SB[4]) <==> SC5(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4)) && !SC4(pp)
  ensures var o := Compute(pp); (o.Refused? && o.because == SB[5]) <==> SC6(pp) && !SC1(pp) && !SC2(pp) && !SGone(SV(pp, 4)) && !SC4(pp) && !SC5(pp)
{
  reveal Compute();
  Base(pp); Facts(pp);
  var b := FirstBadPool(pp, 0);
  if b < 4 { assert SBadF(pp, b); }
  var cl := Field(pp, 4);
  if cl.Some? && cl.v != JNull && !cl.v.JNum? { assert SBadF(pp, 4); }
  if SC1(pp) { var i :| 0 <= i <= 4 && SBadF(pp, i); if i < 4 { assert NonNumeric(Field(pp, i)); } }
  var ks := PoolKeys(pp);
  var r := FirstUnknown(ks, 0);
  if r < |ks| { assert ks[r] in SKeys(pp) && ks[r] !in SNAMES; }
  if SC2(pp) { var k :| k in SKeys(pp) && k !in SNAMES; }
}

lemma HFields(pp: Opt)
  ensures var o := Compute(pp); o.Refused? && o.because == SB[0] ==> exists i :: 0 <= i <= 4 && o.field == T(SFIELDS[i]) && SBadF(pp, i) && forall j :: 0 <= j < i ==> !SBadF(pp, j)
  ensures var o := Compute(pp); o.Refused? && o.because == SB[1] ==> exists i :: 0 <= i < |SKeys(pp)| && o.field == T(U("pools.") + SKeys(pp)[i]) && SKeys(pp)[i] !in SNAMES && forall j :: 0 <= j < i ==> SKeys(pp)[j] in SNAMES
  ensures var o := Compute(pp); o.Refused? && o.because == SB[2] ==> o.field == T(SFIELDS[4])
  ensures var o := Compute(pp); o.Refused? && o.because == SB[3] ==> o.fields == F(SPick(SNAMES, seq(4, i => SV(pp, i) == None)))
  ensures var o := Compute(pp); o.Refused? && o.because == SB[4] ==> o.fields == F(SPick(SFIELDS, seq(5, i => !SWhole(SR(SV(pp, i))))))
  ensures var o := Compute(pp); o.Refused? && o.because == SB[5] ==> o.fields == F(SPick(SFIELDS, seq(5, i => SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real))) && o.maxes == B(SP50, SP52)
{
  reveal Compute();
  Base(pp); Facts(pp);
  var o := Compute(pp);
  var b := FirstBadPool(pp, 0);
  if o.Refused? && o.because == SB[0] && b < 4 { assert o.field == T(SFIELDS[b]) && SBadF(pp, b); }
  if o.Refused? && o.because == SB[0] && b == 4 { assert o.field == T(SFIELDS[4]) && SBadF(pp, 4); }
  var r := FirstUnknown(SKeys(pp), 0);
  if o.Refused? && o.because == SB[1] { assert o.field == T(U("pools.") + SKeys(pp)[r]); }
}

lemma HNumbers(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> |o.pools| == 4 && (forall i :: 0 <= i < 4 ==> SV(pp, i) == Some(JNum(o.pools[i] as real))) && SV(pp, 4) == Some(JNum(o.claimed as real))
  ensures var o := Compute(pp); o.Ok? ==> o.total == o.pools[0] + o.pools[1] + o.pools[2] + o.pools[3] && o.delta == o.total - o.claimed
{
  reveal Compute();
  Base(pp); Facts(pp);
  var o := Compute(pp);
  if o.Ok? {
    var p0, p1, p2, p3, c := Num(Field(pp, 0)).Floor, Num(Field(pp, 1)).Floor, Num(Field(pp, 2)).Floor, Num(Field(pp, 3)).Floor, Num(Field(pp, 4)).Floor;
    var total := p0 + p1 + p2 + p3;
    DecEq(total); DecEq(c); DecEq(total - c);
    var bal := (k: seq<int>) => SR(SF(SF(pp, U("pools")), k)).Floor;
    IssuesL([p0, p1, p2, p3], bal);
    assert [p0 < 0, p1 < 0, p2 < 0, p3 < 0] == seq(4, i => SR(SV(pp, i)) < 0.0);
    KeepPick(NAMES, [p0 < 0, p1 < 0, p2 < 0, p3 < 0]);
    var negs := Keep(NAMES, [p0 < 0, p1 < 0, p2 < 0, p3 < 0]);
    assert MN(negs, bal) == seq(|negs|, i requires 0 <= i < |negs| => SNeg(negs[i], SR(SF(SF(pp, U("pools")), negs[i])).Floor));
  }
}

lemma HResult(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.negs == SPick(SNAMES, seq(4, i => SR(SV(pp, i)) < 0.0))
  ensures var o := Compute(pp); o.Ok? ==> o.verdict == (if o.negs != [] then U("negative_pool_balance") else if o.delta != 0 then U("supply_mismatch") else U("conserved"))
  ensures var o := Compute(pp); o.Ok? ==> o.issues == (if o.delta != 0 then [SMis(o.total, o.claimed, o.delta)] else []) + seq(|o.negs|, i requires 0 <= i < |o.negs| => SNeg(o.negs[i], SR(SF(SF(pp, U("pools")), o.negs[i])).Floor))
  ensures var o := Compute(pp); o.Ok? ==> o.review == (o.delta != 0 || o.negs != []) && o.meth == U("turnstile_balance_identity_check") && o.ev.poolsChecked == 4 && o.ev.computedFrom == U("caller_pasted_values_only")
  ensures var o := Compute(pp); o.ev.recordType == U("zcash_supply_check") && o.ev.toolId == U("822-zcash-supply-check") && o.ev.toolVersion == U("1.0.0") && o.ev.refused == o.Refused? && o.ev.refusalFree == o.Ok? && !o.ev.chainVerified && !o.ev.pii
{
  reveal Compute();
  Base(pp); Facts(pp);
  var o := Compute(pp);
  if o.Ok? {
    var p0, p1, p2, p3, c := Num(Field(pp, 0)).Floor, Num(Field(pp, 1)).Floor, Num(Field(pp, 2)).Floor, Num(Field(pp, 3)).Floor, Num(Field(pp, 4)).Floor;
    var total := p0 + p1 + p2 + p3;
    DecEq(total); DecEq(c); DecEq(total - c);
    var bal := (k: seq<int>) => SR(SF(SF(pp, U("pools")), k)).Floor;
    IssuesL([p0, p1, p2, p3], bal);
    assert [p0 < 0, p1 < 0, p2 < 0, p3 < 0] == seq(4, i => SR(SV(pp, i)) < 0.0);
    KeepPick(NAMES, [p0 < 0, p1 < 0, p2 < 0, p3 < 0]);
    var negs := Keep(NAMES, [p0 < 0, p1 < 0, p2 < 0, p3 < 0]);
    assert MN(negs, bal) == seq(|negs|, i requires 0 <= i < |negs| => SNeg(negs[i], SR(SF(SF(pp, U("pools")), negs[i])).Floor));
  }
}


// ---- Lemmas linking the model's functions to the specification helpers ----

lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures Find(ps, key) == SFind(ps, key) decreases |ps| {
  if |ps| > 0 { FindEq(ps[1..], key); }
}
lemma GetEq(o: Opt, key: seq<int>) ensures Get(o, key) == SF(o, key) {
  if o.Some? && o.v.JObj? { FindEq(o.v.o, key); }
}
lemma FieldEq(pp: Opt, i: int) requires 0 <= i <= 4 ensures Field(pp, i) == SV(pp, i) && Num(Field(pp, i)) == SR(SV(pp, i)) && (NonNumeric(Field(pp, i)) <==> SNotNum(SV(pp, i))) {
  GetEq(pp, U("pools")); GetEq(pp, U("claimed_supply_zat"));
  if i < 4 { GetEq(Get(pp, U("pools")), NAMES[i]); }
  var v := Field(pp, i);
  if v.Some? && v.v.JNum? { assert v == Some(JNum(v.v.r)); }
}
lemma BadPoolL(pp: Opt, from: int) requires 0 <= from <= 4
  ensures var r := FirstBadPool(pp, from); from <= r <= 4 && (r < 4 ==> NonNumeric(Field(pp, r))) && forall j :: from <= j < r ==> !NonNumeric(Field(pp, j))
  decreases 4 - from
{
  if from < 4 { BadPoolL(pp, from + 1); }
}
lemma UnknownL(ks: seq<seq<int>>, from: int) requires 0 <= from <= |ks|
  ensures var r := FirstUnknown(ks, from); from <= r <= |ks| && (r < |ks| ==> ks[r] !in NAMES) && forall j :: from <= j < r ==> ks[j] in NAMES
  decreases |ks| - from
{
  if from < |ks| { UnknownL(ks, from + 1); }
}
lemma KeepPick(s: seq<seq<int>>, k: seq<bool>) requires |s| == |k|
  ensures Keep(s, k) == SPick(s, k) && (Keep(s, k) == [] <==> forall i :: 0 <= i < |s| ==> !k[i]) decreases |s|
{
  if |s| > 0 { KeepPick(s[..|s| - 1], k[..|s| - 1]); }
}
lemma WholeL(r: real) ensures Frac(r) <==> !SWhole(r) {
}
lemma DigitsEq(n: nat) ensures Digits(n) == SNat(n) decreases n { if n >= 10 { DigitsEq(n / 10); } }
lemma DecEq(n: int) ensures Dec(n) == SText(n) { DigitsEq(if n < 0 then -n else n); assert U("-") == [45]; }

ghost function MN(s: seq<seq<int>>, bal: seq<int> -> int): seq<Issue> { seq(|s|, i requires 0 <= i < |s| => SNeg(s[i], bal(s[i]))) }
lemma MNCat(a: seq<seq<int>>, b: seq<seq<int>>, bal: seq<int> -> int) ensures MN(a + b, bal) == MN(a, bal) + MN(b, bal) {
  assert |MN(a + b, bal)| == |MN(a, bal) + MN(b, bal)|;
  forall i | 0 <= i < |a| + |b| ensures MN(a + b, bal)[i] == (MN(a, bal) + MN(b, bal))[i] { if i >= |a| { assert (a + b)[i] == b[i - |a|]; } }
}
lemma NegOne(i: int, p: int, bal: seq<int> -> int) requires 0 <= i < 4 && bal(NAMES[i]) == p
  ensures NegIssue(i, p) == MN(if p < 0 then [NAMES[i]] else [], bal)
{
  assert UPPER[i] == SUpper(NAMES[i]);
}
lemma IssuesL(p: seq<int>, bal: seq<int> -> int) requires |p| == 4 && forall i :: 0 <= i < 4 ==> bal(NAMES[i]) == p[i]
  ensures NegIssue(0, p[0]) + NegIssue(1, p[1]) + NegIssue(2, p[2]) + NegIssue(3, p[3]) == MN(Keep(NAMES, [p[0] < 0, p[1] < 0, p[2] < 0, p[3] < 0]), bal)
{
  var k := [p[0] < 0, p[1] < 0, p[2] < 0, p[3] < 0];
  var e := (j: int) requires 0 <= j < 4 => if p[j] < 0 then [NAMES[j]] else [];
  assert Keep(NAMES, k) == e(0) + e(1) + e(2) + e(3) by { Unfold4(NAMES, k); }
  NegOne(0, p[0], bal); NegOne(1, p[1], bal); NegOne(2, p[2], bal); NegOne(3, p[3], bal);
  MNCat(e(0), e(1), bal); MNCat(e(0) + e(1), e(2), bal); MNCat(e(0) + e(1) + e(2), e(3), bal);
}

lemma Unfold4(s: seq<seq<int>>, k: seq<bool>) requires |s| == |k| == 4
  ensures Keep(s, k) == (if k[0] then [s[0]] else []) + (if k[1] then [s[1]] else []) + (if k[2] then [s[2]] else []) + (if k[3] then [s[3]] else [])
{
  assert s[..3][..2] == s[..2] && k[..3][..2] == k[..2] && s[..2][..1] == s[..1] && k[..2][..1] == k[..1] && s[..1][..0] == [] && k[..1][..0] == [];
  assert Keep(s[..1], k[..1]) == Keep([], []) + (if k[0] then [s[0]] else []);
  assert Keep(s[..2], k[..2]) == Keep(s[..1], k[..1]) + (if k[1] then [s[1]] else []);
  assert Keep(s[..3], k[..3]) == Keep(s[..2], k[..2]) + (if k[2] then [s[2]] else []);
  assert Keep(s, k) == Keep(s[..3], k[..3]) + (if k[3] then [s[3]] else []);
}
lemma Unfold5(s: seq<seq<int>>, k: seq<bool>) requires |s| == |k| == 5
  ensures Keep(s, k) == Keep(s[..4], k[..4]) + (if k[4] then [s[4]] else [])
{
}

// The facts every group of clauses starts from.
lemma Base(pp: Opt)
  ensures forall i :: 0 <= i <= 4 ==> Field(pp, i) == SV(pp, i) && Num(Field(pp, i)) == SR(SV(pp, i)) && (NonNumeric(Field(pp, i)) <==> SNotNum(SV(pp, i)))
  ensures PoolKeys(pp) == SKeys(pp)
  ensures var b := FirstBadPool(pp, 0); 0 <= b <= 4 && (b < 4 ==> NonNumeric(Field(pp, b))) && forall j :: 0 <= j < b ==> !NonNumeric(Field(pp, j))
  ensures var ks := PoolKeys(pp); var r := FirstUnknown(ks, 0); 0 <= r <= |ks| && (r < |ks| ==> ks[r] !in NAMES) && forall j :: 0 <= j < r ==> ks[j] in NAMES
  ensures NAMES == SNAMES && FIELDS == SFIELDS && |SB[0]| == 35 && |SB[1]| == 29 && |SB[2]| == 25 && |SB[3]| == 18 && |SB[4]| == 24 && |SB[5]| == 42
{
  forall i | 0 <= i <= 4 ensures Field(pp, i) == SV(pp, i) && Num(Field(pp, i)) == SR(SV(pp, i)) && (NonNumeric(Field(pp, i)) <==> SNotNum(SV(pp, i))) { FieldEq(pp, i); }
  GetEq(pp, U("pools"));
  BadPoolL(pp, 0);
  UnknownL(PoolKeys(pp), 0);
}
lemma FactsMiss(pp: Opt)
  ensures var k := [Field(pp, 0).None?, Field(pp, 1).None?, Field(pp, 2).None?, Field(pp, 3).None?]; Keep(NAMES, k) == SPick(SNAMES, seq(4, i => SV(pp, i) == None)) && (Keep(NAMES, k) == [] <==> !SC4(pp))
{
  Base(pp);
  var k1 := [Field(pp, 0).None?, Field(pp, 1).None?, Field(pp, 2).None?, Field(pp, 3).None?];
  assert k1 == seq(4, i => SV(pp, i) == None);
  KeepPick(NAMES, k1);
  assert (forall i :: 0 <= i < 4 ==> !k1[i]) <==> !SC4(pp) by { if SC4(pp) { var i :| 0 <= i < 4 && SV(pp, i) == None; assert k1[i]; } }
}
lemma FactsFrac(pp: Opt)
  ensures var v0, v1, v2, v3, v4 := Num(Field(pp, 0)), Num(Field(pp, 1)), Num(Field(pp, 2)), Num(Field(pp, 3)), Num(Field(pp, 4)); var k := [Frac(v0), Frac(v1), Frac(v2), Frac(v3), Frac(v4)]; Keep(FIELDS, k) == SPick(SFIELDS, seq(5, i => !SWhole(SR(SV(pp, i))))) && (Keep(FIELDS, k) == [] <==> !SC5(pp))
{
  Base(pp);
  var v := seq(5, i requires 0 <= i < 5 => Num(Field(pp, i)));
  var k2 := [Frac(v[0]), Frac(v[1]), Frac(v[2]), Frac(v[3]), Frac(v[4])];
  assert k2 == seq(5, i => !SWhole(SR(SV(pp, i))));
  KeepPick(FIELDS, k2);
  assert (forall i :: 0 <= i < 5 ==> !k2[i]) <==> !SC5(pp) by { if SC5(pp) { var i :| 0 <= i <= 4 && !SWhole(SR(SV(pp, i))); assert k2[i]; } }
}
lemma FactsBig(pp: Opt)
  ensures var v0, v1, v2, v3, v4 := Num(Field(pp, 0)), Num(Field(pp, 1)), Num(Field(pp, 2)), Num(Field(pp, 3)), Num(Field(pp, 4)); var mp, mc := MAX_POOL as real, MAX_CLAIMED as real; var k := [v0 > mp || v0 < -mp, v1 > mp || v1 < -mp, v2 > mp || v2 < -mp, v3 > mp || v3 < -mp, v4 > mc || v4 < -mc]; Keep(FIELDS, k) == SPick(SFIELDS, seq(5, i => SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real)) && (Keep(FIELDS, k) == [] <==> !SC6(pp))
{
  Base(pp);
  var v := seq(5, i requires 0 <= i < 5 => Num(Field(pp, i)));
  var mp, mc := MAX_POOL as real, MAX_CLAIMED as real;
  var k3 := [v[0] > mp || v[0] < -mp, v[1] > mp || v[1] < -mp, v[2] > mp || v[2] < -mp, v[3] > mp || v[3] < -mp, v[4] > mc || v[4] < -mc];
  assert k3 == seq(5, i => SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real);
  KeepPick(FIELDS, k3);
  assert (forall i :: 0 <= i < 5 ==> !k3[i]) <==> !SC6(pp) by { if SC6(pp) { var i :| 0 <= i <= 4 && (SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real); assert k3[i]; } }
}
lemma Facts(pp: Opt)
  ensures var k := [Field(pp, 0).None?, Field(pp, 1).None?, Field(pp, 2).None?, Field(pp, 3).None?]; Keep(NAMES, k) == SPick(SNAMES, seq(4, i => SV(pp, i) == None)) && (Keep(NAMES, k) == [] <==> !SC4(pp))
  ensures var v0, v1, v2, v3, v4 := Num(Field(pp, 0)), Num(Field(pp, 1)), Num(Field(pp, 2)), Num(Field(pp, 3)), Num(Field(pp, 4)); var k := [Frac(v0), Frac(v1), Frac(v2), Frac(v3), Frac(v4)]; Keep(FIELDS, k) == SPick(SFIELDS, seq(5, i => !SWhole(SR(SV(pp, i))))) && (Keep(FIELDS, k) == [] <==> !SC5(pp))
  ensures var v0, v1, v2, v3, v4 := Num(Field(pp, 0)), Num(Field(pp, 1)), Num(Field(pp, 2)), Num(Field(pp, 3)), Num(Field(pp, 4)); var mp, mc := MAX_POOL as real, MAX_CLAIMED as real; var k := [v0 > mp || v0 < -mp, v1 > mp || v1 < -mp, v2 > mp || v2 < -mp, v3 > mp || v3 < -mp, v4 > mc || v4 < -mc]; Keep(FIELDS, k) == SPick(SFIELDS, seq(5, i => SR(SV(pp, i)) > SBound(i) as real || SR(SV(pp, i)) < -SBound(i) as real)) && (Keep(FIELDS, k) == [] <==> !SC6(pp))
{
  FactsMiss(pp); FactsFrac(pp); FactsBig(pp);
}

// ---- Witnesses ----

// A negative balance is written with its minus sign, and a fraction is not a whole number of zatoshi
// (0.1 + 0.2 as a double, which is slightly above 0.3).
lemma WitnessText() ensures Dec(-120) == [45, 49, 50, 48] && Dec(0) == [48] && Frac(0.3000000000000000444089209850062616169452667236328125) && !Frac(-5000000000.0) {
  assert Digits(120) == Digits(12) + [48];
  assert Digits(12) == Digits(1) + [50];
}

// The refused fields keep the declared order, the claimed supply last.
lemma WitnessKeep() ensures Keep(FIELDS, [false, true, false, false, true]) == [U("pools.sprout"), U("claimed_supply_zat")] && Keep(NAMES, [false, false, false, false]) == [] {
  var k := [false, true, false, false, true];
  Unfold5(FIELDS, k); Unfold4(FIELDS[..4], k[..4]); Unfold4(NAMES, [false, false, false, false]);
}

// Pools of 1, 2, 3 and 4 zatoshi against a claimed supply of 11: a mismatch of -1 and no negative pool.
lemma WitnessMismatch(pp: Opt, ps: seq<(seq<int>, J)>)
  requires ps == [(U("transparent"), JNum(1.0)), (U("sprout"), JNum(2.0)), (U("sapling"), JNum(3.0)), (U("orchard"), JNum(4.0))]
  requires pp == Some(JObj([(U("pools"), JObj(ps)), (U("claimed_supply_zat"), JNum(11.0))]))
  ensures var o := Compute(pp); o.Ok? && o.total == 10 && o.delta == -1 && o.negs == [] && o.verdict == U("supply_mismatch")
{
  HCodes(pp); HFields(pp); HNumbers(pp); HResult(pp);
  var o := Compute(pp);
  assert SF(pp, U("pools")) == Some(JObj(ps));
  var top := [(U("pools"), JObj(ps)), (U("claimed_supply_zat"), JNum(11.0))];
  assert SFind(top, U("claimed_supply_zat")) == SFind(top[1..], U("claimed_supply_zat")) == Some(JNum(11.0)) by { assert |U("pools")| != |U("claimed_supply_zat")|; }
  assert SFind(ps, U("sprout")) == SFind(ps[1..], U("sprout"));
  assert SFind(ps, U("sapling")) == SFind(ps[1..], U("sapling")) == SFind(ps[2..], U("sapling"));
  assert U("sapling")[0] != U("orchard")[0];
  assert SFind(ps, U("orchard")) == SFind(ps[1..], U("orchard")) == SFind(ps[2..], U("orchard")) == SFind(ps[3..], U("orchard"));
  assert SV(pp, 0) == Some(JNum(1.0)) && SV(pp, 1) == Some(JNum(2.0)) && SV(pp, 2) == Some(JNum(3.0)) && SV(pp, 3) == Some(JNum(4.0)) && SV(pp, 4) == Some(JNum(11.0));
  assert SKeys(pp) == SNAMES;
  assert !SC1(pp) && !SC2(pp) && !SC4(pp);
  assert 1 as real == 1.0 && 2 as real == 2.0 && 3 as real == 3.0 && 4 as real == 4.0 && 11 as real == 11.0;
  assert !SC5(pp) && !SC6(pp);
  assert o.Ok?;
  assert seq(4, i => SR(SV(pp, i)) < 0.0) == [false, false, false, false];
  Unfold4(NAMES, [false, false, false, false]); KeepPick(NAMES, [false, false, false, false]);
}
