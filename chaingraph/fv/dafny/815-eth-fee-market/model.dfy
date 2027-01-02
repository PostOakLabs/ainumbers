// Dafny model of compute() for 815-eth-fee-market.
// policy_parameters is one JSON value; an absent value is None. Text is a sequence of UTF-16 code units.
// Numbers are exact: each input number is a double and the driver passes its exact value; the kernel's own
// arithmetic is on whole numbers (BigInt), and so is the model's.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype OB = NoB | SomeB(b: bool)
datatype OI = NoI | I(n: int)
datatype Params = Params(tb: nat, mb: nat, frac: nat, rp: bool, em: nat, den: nat)
datatype Base = NoBase | Base(target: int, fee: int, change: int, dir: seq<int>, glv: OB)
datatype Blob = NoBlob | Blob(tbg: int, mbg: int, pbf: int, reserve: OB, excess: int, fee: int, feeWei: int)
datatype Out = Refused(code: seq<int>) | Ok(fork: seq<int>, source: seq<int>, over: seq<seq<int>>, p: Params, base: Base, blob: Blob, issues: seq<seq<int>>)
datatype Sec = Absent | Bad | Obj(ps: seq<(seq<int>, J)>)
datatype Stage = Stop(code: seq<int>) | Go(fork: seq<int>, ps: seq<(seq<int>, J)>, p: Params)

// Text written in the model as a string literal, as UTF-16 code units (every literal here is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const U64: int := 18446744073709551615
const U256: int := 115792089237316195423570985008687907853269984665640564039457584007913129639935
const MAX_SAFE: int := 9007199254740991
const GPB: int := 131072
const BLOB_BASE_COST: int := 8192
const MAX_TERMS: int := 1024

const FORKS: seq<seq<int>> := [U("cancun"), U("prague"), U("osaka"), U("bpo1"), U("bpo2")]
const BIG_NAMES: seq<seq<int>> := [U("target_blobs"), U("max_blobs"), U("base_fee_update_fraction"), U("elasticity_multiplier"), U("base_fee_max_change_denominator")]
// The overridden names come out sorted; every name that can appear, in sorted order.
const SORTED: seq<seq<int>> := [U("base_fee_max_change_denominator"), U("base_fee_update_fraction"), U("elasticity_multiplier"), U("max_blobs"), U("reserve_price"), U("target_blobs")]

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// pp || {}: anything other than an object has none of the fields.
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None }
// Neither undefined nor null.
predicate Given(x: Opt) { x.Some? && x.v != JNull }
function Section(x: Opt): Sec { if !Given(x) then Absent else if x.v.JObj? then Obj(x.v.o) else Bad }

predicate IsDig(c: int) { 48 <= c <= 57 }
predicate AllDig(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDig(s[i]) }
function Digits(s: seq<int>): nat requires AllDig(s) decreases |s| { if |s| == 0 then 0 else Digits(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
// toBig: a safe non-negative integer, or a text of base-10 digits.
predicate BigOk(v: J) { (v.JNum? && v.r == v.r.Floor as real && 0.0 <= v.r && v.r <= MAX_SAFE as real) || (v.JStr? && |v.s| > 0 && AllDig(v.s)) }
function BigVal(v: J): nat requires BigOk(v) { if v.JNum? then v.r.Floor else Digits(v.s) }
predicate HasNat(ps: seq<(seq<int>, J)>, k: seq<int>) { var x := Lookup(ps, k); x.Some? && BigOk(x.v) }
function NatOf(ps: seq<(seq<int>, J)>, k: seq<int>): int requires HasNat(ps, k) { BigVal(Lookup(ps, k).v) }
predicate OptOk(ps: seq<(seq<int>, J)>, k: seq<int>) { !Given(Lookup(ps, k)) || BigOk(Lookup(ps, k).v) }
function OptNat(ps: seq<(seq<int>, J)>, k: seq<int>): OI requires OptOk(ps, k) { if Given(Lookup(ps, k)) then I(BigVal(Lookup(ps, k).v)) else NoI }

function Table(n: seq<int>): Params {
  if n == U("cancun") then Params(3, 6, 3338477, false, 2, 8)
  else if n == U("prague") then Params(6, 9, 5007716, false, 2, 8)
  else if n == U("osaka") then Params(6, 9, 5007716, true, 2, 8)
  else if n == U("bpo1") then Params(10, 15, 8346193, true, 2, 8)
  else Params(14, 21, 11684671, true, 2, 8)
}

predicate EntryOk(e: (seq<int>, J)) { if e.0 == U("reserve_price") then e.1.JBool? else e.0 in BIG_NAMES && BigOk(e.1) && BigVal(e.1) <= U64 }
predicate AllOk(ps: seq<(seq<int>, J)>) { forall i :: 0 <= i < |ps| ==> EntryOk(ps[i]) }
function BigParam(ps: seq<(seq<int>, J)>, k: seq<int>, d: nat): nat { var x := Lookup(ps, k); if x.Some? && BigOk(x.v) then BigVal(x.v) else d }
function Apply(t: Params, ps: seq<(seq<int>, J)>): Params {
  var r := Lookup(ps, U("reserve_price"));
  Params(BigParam(ps, U("target_blobs"), t.tb), BigParam(ps, U("max_blobs"), t.mb), BigParam(ps, U("base_fee_update_fraction"), t.frac),
         if r.Some? && r.v.JBool? then r.v.b else t.rp, BigParam(ps, U("elasticity_multiplier"), t.em), BigParam(ps, U("base_fee_max_change_denominator"), t.den))
}
function Filt(ns: seq<seq<int>>, ps: seq<(seq<int>, J)>): seq<seq<int>> decreases |ns| {
  if |ns| == 0 then [] else (if Lookup(ps, ns[0]).Some? then [ns[0]] else []) + Filt(ns[1..], ps)
}
predicate BadParams(p: Params) { p.tb == 0 || p.mb <= p.tb || p.frac == 0 || p.em == 0 || p.den == 0 }

function Stage1(pp: Opt): Stage {
  var f := Field(pp, U("fork"));
  if Given(f) && !(f.v.JStr? && f.v.s in FORKS) then Stop(U("UNKNOWN_FORK"))
  else
    var fork := if Given(f) then f.v.s else U("bpo2");
    var fp := Section(Field(pp, U("fork_parameters")));
    if fp.Bad? || (fp.Obj? && !AllOk(fp.ps)) then Stop(U("FORK_PARAMETERS_INVALID"))
    else
      var ps := if fp.Obj? then fp.ps else [];
      var p := Apply(Table(fork), ps);
      if BadParams(p) then Stop(U("FORK_PARAMETERS_INVALID")) else Go(fork, ps, p)
}

predicate BaseInts(ps: seq<(seq<int>, J)>) { HasNat(ps, U("parent_gas_limit")) && HasNat(ps, U("parent_gas_used")) && HasNat(ps, U("parent_base_fee_per_gas")) }
predicate BlobInts(ps: seq<(seq<int>, J)>) { HasNat(ps, U("parent_excess_blob_gas")) && HasNat(ps, U("parent_blob_gas_used")) }

function Max1(d: int): int { if d > 1 then d else 1 }
opaque function BaseOf(limit: int, used: int, parent: int, blk: OI, em: int, den: int): (b: Base) requires em > 0 && den > 0 && limit / em > 0 ensures b.Base? {
  var target := limit / em;
  var glv := if blk.I? then SomeB(blk.n < limit + limit / 1024 && blk.n > limit - limit / 1024 && blk.n >= 5000) else NoB;
  var fee := if used == target then parent
             else if used > target then parent + Max1(parent * (used - target) / target / den)
             else parent - parent * (target - used) / target / den;
  var change := fee - parent;
  Base(target, fee, change, if change > 0 then U("up") else if change < 0 then U("down") else U("unchanged"), glv)
}

// EIP-4844 fake_exponential: the integer Taylor series, at most MAX_TERMS terms.
function FELoop(i: int, out: int, acc: int, num: int, den: int): int requires den > 0 && i >= 1 decreases MAX_TERMS + 1 - i {
  if i <= MAX_TERMS && acc > 0 then FELoop(i + 1, out + acc, (acc * num) / (den * i), num, den) else out
}
function FakeExp(factor: int, num: int, den: int): int requires den > 0 { FELoop(1, 0, factor * den, num, den) / den }

opaque function BlobOf(pex: int, used: int, bpf: OI, p: Params): (l: Blob) requires p.frac > 0 && p.mb > 0 ensures l.Blob? {
  var tbg := GPB * p.tb;
  var mbg := GPB * p.mb;
  var pbf := FakeExp(1, pex, p.frac);
  var cmp := bpf.I? && BLOB_BASE_COST * bpf.n > GPB * pbf;
  var excess := if pex + used < tbg then 0 else if p.rp && cmp then pex + (used * (p.mb - p.tb)) / p.mb else pex + used - tbg;
  var fee := FakeExp(1, excess, p.frac);
  Blob(tbg, mbg, pbf, if p.rp then SomeB(cmp) else NoB, excess, fee, fee * GPB)
}

function Stage2(pp: Opt, fork: seq<int>, ps: seq<(seq<int>, J)>, p: Params): Out requires !BadParams(p) {
  var bf := Section(Field(pp, U("base_fee")));
  var bl := Section(Field(pp, U("blob_fee")));
  if bf.Bad? || bl.Bad? then Refused(U("NON_NEGATIVE_INTEGER_INPUTS"))
  else if bf.Absent? && bl.Absent? then Refused(U("NO_SECTION_REQUESTED"))
  else if (bf.Obj? && !BaseInts(bf.ps)) || (bl.Obj? && !BlobInts(bl.ps)) then Refused(U("NON_NEGATIVE_INTEGER_INPUTS"))
  else if (bf.Obj? && !OptOk(bf.ps, U("block_gas_limit"))) || (bl.Obj? && !OptOk(bl.ps, U("parent_base_fee_per_gas"))) then Refused(U("NON_NEGATIVE_INTEGER_INPUTS"))
  else
    var blk := if bf.Obj? then OptNat(bf.ps, U("block_gas_limit")) else NoI;
    var bpf := if bl.Obj? then OptNat(bl.ps, U("parent_base_fee_per_gas")) else NoI;
    var limit := if bf.Obj? then NatOf(bf.ps, U("parent_gas_limit")) else 0;
    var used := if bf.Obj? then NatOf(bf.ps, U("parent_gas_used")) else 0;
    var parent := if bf.Obj? then NatOf(bf.ps, U("parent_base_fee_per_gas")) else 0;
    var pex := if bl.Obj? then NatOf(bl.ps, U("parent_excess_blob_gas")) else 0;
    var bused := if bl.Obj? then NatOf(bl.ps, U("parent_blob_gas_used")) else 0;
    if (bf.Obj? && (limit > U64 || used > U64 || (blk.I? && blk.n > U64))) || (bl.Obj? && (pex > U64 || bused > U64)) then Refused(U("UINT64_RANGE"))
    else if (bf.Obj? && parent > U256) || (bpf.I? && bpf.n > U256) then Refused(U("UINT256_RANGE"))
    else if bf.Obj? && used > limit then Refused(U("GAS_USED_EXCEEDS_LIMIT"))
    else if bf.Obj? && limit / p.em == 0 then Refused(U("GAS_TARGET_ZERO"))
    else if bl.Obj? && (bused % GPB != 0 || bused > GPB * p.mb) then Refused(U("BLOB_GAS_USED_INVALID"))
    else if bl.Obj? && p.rp && bpf.NoI? then Refused(U("RESERVE_PRICE_NEEDS_PARENT_BASE_FEE"))
    else if bl.Obj? && pex + bused > 128 * p.frac then Refused(U("EXCESS_BLOB_GAS_OUT_OF_RANGE"))
    else
      var base := if bf.Obj? then BaseOf(limit, used, parent, blk, p.em, p.den) else NoBase;
      var blob := if bl.Obj? then BlobOf(pex, bused, bpf, p) else NoBlob;
      Ok(fork, if |Filt(SORTED, ps)| == 0 then U("fork_default") else U("declared_override"), Filt(SORTED, ps), p, base, blob,
         if base.Base? && base.glv == SomeB(false) then [U("BLOCK_GAS_LIMIT_INVALID")] else [])
}

opaque function Compute(pp: Opt): Out {
  var s := Stage1(pp);
  if s.Stop? then Refused(s.code) else Stage2(pp, s.fork, s.ps, s.p)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures if !SForkOk(pp) then o == Refused(U("UNKNOWN_FORK")) else if !(SFPOk(pp) && SParamsOk(pp)) then o == Refused(U("FORK_PARAMETERS_INVALID")) else if SBad(pp, U("base_fee")) || SBad(pp, U("blob_fee")) || (SObj(pp, U("base_fee")) && !SBaseNats(pp)) || (SObj(pp, U("blob_fee")) && !SBlobNats(pp)) then o == Refused(U("NON_NEGATIVE_INTEGER_INPUTS")) else if !SGiven(SF(pp, U("base_fee"))) && !SGiven(SF(pp, U("blob_fee"))) then o == Refused(U("NO_SECTION_REQUESTED")) else if SN(pp, U("base_fee"), U("parent_gas_limit")) > SU64() || SN(pp, U("base_fee"), U("parent_gas_used")) > SU64() || SN(pp, U("base_fee"), U("block_gas_limit")) > SU64() || SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) > SU64() || SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > SU64() then o == Refused(U("UINT64_RANGE")) else if SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) > SU256() || SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) > SU256() then o == Refused(U("UINT256_RANGE")) else if SN(pp, U("base_fee"), U("parent_gas_used")) > SN(pp, U("base_fee"), U("parent_gas_limit")) then o == Refused(U("GAS_USED_EXCEEDS_LIMIT")) else if SObj(pp, U("base_fee")) && SN(pp, U("base_fee"), U("parent_gas_limit")) < SP(pp, U("elasticity_multiplier")) then o == Refused(U("GAS_TARGET_ZERO")) else if SN(pp, U("blob_fee"), U("parent_blob_gas_used")) % 131072 != 0 || SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > 131072 * SP(pp, U("max_blobs")) then o == Refused(U("BLOB_GAS_USED_INVALID")) else if SObj(pp, U("blob_fee")) && SRP(pp) && !SGiven(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))) then o == Refused(U("RESERVE_PRICE_NEEDS_PARENT_BASE_FEE")) else if SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > 128 * SP(pp, U("base_fee_update_fraction")) then o == Refused(U("EXCESS_BLOB_GAS_OUT_OF_RANGE")) else o.Ok?
  ensures o.Ok? ==> o.fork == SFork(pp)
  ensures o.Ok? ==> o.p.tb == SP(pp, U("target_blobs")) && o.p.mb == SP(pp, U("max_blobs")) && o.p.frac == SP(pp, U("base_fee_update_fraction")) && o.p.rp == SRP(pp) && o.p.em == SP(pp, U("elasticity_multiplier")) && o.p.den == SP(pp, U("base_fee_max_change_denominator"))
  ensures o.Ok? ==> forall n :: n in o.over <==> SFPKey(pp, n)
  ensures o.Ok? ==> forall i, j :: 0 <= i < j < |o.over| ==> SLt(o.over[i], o.over[j])
  ensures o.Ok? ==> o.source == (if o.over == [] then U("fork_default") else U("declared_override"))
  ensures o.Ok? ==> (o.base.Base? <==> SObj(pp, U("base_fee"))) && (o.blob.Blob? <==> SObj(pp, U("blob_fee")))
  ensures o.Ok? ==> o.issues == (if o.base.Base? && o.base.glv == SomeB(false) then [U("BLOCK_GAS_LIMIT_INVALID")] else [])
  ensures o.Ok? && o.base.Base? ==> o.base.target == SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), o.p.em)
  ensures o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) == o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas"))
  ensures o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) > o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) + SMax1(SDiv(SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) * (SN(pp, U("base_fee"), U("parent_gas_used")) - o.base.target), o.base.target), o.p.den))
  ensures o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) < o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) - SDiv(SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) * (o.base.target - SN(pp, U("base_fee"), U("parent_gas_used"))), o.base.target), o.p.den)
  ensures o.Ok? && o.base.Base? ==> o.base.change == o.base.fee - SN(pp, U("base_fee"), U("parent_base_fee_per_gas"))
  ensures o.Ok? && o.base.Base? ==> (o.base.dir == U("up") <==> o.base.change > 0) && (o.base.dir == U("down") <==> o.base.change < 0) && (o.base.dir == U("unchanged") <==> o.base.change == 0)
  ensures o.Ok? && o.base.Base? ==> o.base.fee >= 0 && o.base.change >= -SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")), o.p.den)
  ensures o.Ok? && o.base.Base? ==> o.base.glv == (if SGiven(SG(pp, U("base_fee"), U("block_gas_limit"))) then SomeB(SN(pp, U("base_fee"), U("block_gas_limit")) < SN(pp, U("base_fee"), U("parent_gas_limit")) + SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), 1024) && SN(pp, U("base_fee"), U("block_gas_limit")) > SN(pp, U("base_fee"), U("parent_gas_limit")) - SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), 1024) && SN(pp, U("base_fee"), U("block_gas_limit")) >= 5000) else NoB)
  ensures o.Ok? && o.blob.Blob? ==> o.blob.tbg == 131072 * o.p.tb && o.blob.mbg == 131072 * o.p.mb
  ensures o.Ok? && o.blob.Blob? ==> o.blob.pbf == SFE(SN(pp, U("blob_fee"), U("parent_excess_blob_gas")), o.p.frac)
  ensures o.Ok? && o.blob.Blob? ==> o.blob.fee == SFE(o.blob.excess, o.p.frac)
  ensures o.Ok? && o.blob.Blob? ==> o.blob.feeWei == 131072 * o.blob.fee
  ensures o.Ok? && o.blob.Blob? ==> o.blob.reserve == (if o.p.rp then SomeB(8192 * SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) > 131072 * o.blob.pbf) else NoB)
  ensures o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) < o.blob.tbg ==> o.blob.excess == 0
  ensures o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) >= o.blob.tbg && o.blob.reserve == SomeB(true) ==> o.blob.excess == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SDiv(SN(pp, U("blob_fee"), U("parent_blob_gas_used")) * (o.p.mb - o.p.tb), o.p.mb)
  ensures o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) >= o.blob.tbg && o.blob.reserve != SomeB(true) ==> o.blob.excess == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) - o.blob.tbg
  ensures o.Ok? && o.blob.Blob? ==> 0 <= o.blob.excess <= SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) && o.blob.fee >= 1 && o.blob.pbf >= 1
{
  GA(pp);
  GA2(pp);
  GB(pp);
  GC(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert if !SForkOk(pp) then o == Refused(U("UNKNOWN_FORK")) else if !(SFPOk(pp) && SParamsOk(pp)) then o == Refused(U("FORK_PARAMETERS_INVALID")) else if SBad(pp, U("base_fee")) || SBad(pp, U("blob_fee")) || (SObj(pp, U("base_fee")) && !SBaseNats(pp)) || (SObj(pp, U("blob_fee")) && !SBlobNats(pp)) then o == Refused(U("NON_NEGATIVE_INTEGER_INPUTS")) else if !SGiven(SF(pp, U("base_fee"))) && !SGiven(SF(pp, U("blob_fee"))) then o == Refused(U("NO_SECTION_REQUESTED")) else if SN(pp, U("base_fee"), U("parent_gas_limit")) > SU64() || SN(pp, U("base_fee"), U("parent_gas_used")) > SU64() || SN(pp, U("base_fee"), U("block_gas_limit")) > SU64() || SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) > SU64() || SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > SU64() then o == Refused(U("UINT64_RANGE")) else if SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) > SU256() || SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) > SU256() then o == Refused(U("UINT256_RANGE")) else if SN(pp, U("base_fee"), U("parent_gas_used")) > SN(pp, U("base_fee"), U("parent_gas_limit")) then o == Refused(U("GAS_USED_EXCEEDS_LIMIT")) else if SObj(pp, U("base_fee")) && SN(pp, U("base_fee"), U("parent_gas_limit")) < SP(pp, U("elasticity_multiplier")) then o == Refused(U("GAS_TARGET_ZERO")) else if SN(pp, U("blob_fee"), U("parent_blob_gas_used")) % 131072 != 0 || SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > 131072 * SP(pp, U("max_blobs")) then o == Refused(U("BLOB_GAS_USED_INVALID")) else if SObj(pp, U("blob_fee")) && SRP(pp) && !SGiven(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))) then o == Refused(U("RESERVE_PRICE_NEEDS_PARENT_BASE_FEE")) else if SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > 128 * SP(pp, U("base_fee_update_fraction")) then o == Refused(U("EXCESS_BLOB_GAS_OUT_OF_RANGE")) else o.Ok?;
  assert o.Ok? ==> o.fork == SFork(pp);
  assert o.Ok? ==> o.p.tb == SP(pp, U("target_blobs")) && o.p.mb == SP(pp, U("max_blobs")) && o.p.frac == SP(pp, U("base_fee_update_fraction")) && o.p.rp == SRP(pp) && o.p.em == SP(pp, U("elasticity_multiplier")) && o.p.den == SP(pp, U("base_fee_max_change_denominator"));
  assert o.Ok? ==> forall n :: n in o.over <==> SFPKey(pp, n);
  assert o.Ok? ==> forall i, j :: 0 <= i < j < |o.over| ==> SLt(o.over[i], o.over[j]);
  assert o.Ok? ==> o.source == (if o.over == [] then U("fork_default") else U("declared_override"));
  assert o.Ok? ==> (o.base.Base? <==> SObj(pp, U("base_fee"))) && (o.blob.Blob? <==> SObj(pp, U("blob_fee")));
  assert o.Ok? ==> o.issues == (if o.base.Base? && o.base.glv == SomeB(false) then [U("BLOCK_GAS_LIMIT_INVALID")] else []);
  assert o.Ok? && o.base.Base? ==> o.base.target == SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), o.p.em);
  assert o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) == o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas"));
  assert o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) > o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) + SMax1(SDiv(SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) * (SN(pp, U("base_fee"), U("parent_gas_used")) - o.base.target), o.base.target), o.p.den));
  assert o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) < o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) - SDiv(SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) * (o.base.target - SN(pp, U("base_fee"), U("parent_gas_used"))), o.base.target), o.p.den);
  assert o.Ok? && o.base.Base? ==> o.base.change == o.base.fee - SN(pp, U("base_fee"), U("parent_base_fee_per_gas"));
  assert o.Ok? && o.base.Base? ==> (o.base.dir == U("up") <==> o.base.change > 0) && (o.base.dir == U("down") <==> o.base.change < 0) && (o.base.dir == U("unchanged") <==> o.base.change == 0);
  assert o.Ok? && o.base.Base? ==> o.base.fee >= 0 && o.base.change >= -SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")), o.p.den);
  assert o.Ok? && o.base.Base? ==> o.base.glv == (if SGiven(SG(pp, U("base_fee"), U("block_gas_limit"))) then SomeB(SN(pp, U("base_fee"), U("block_gas_limit")) < SN(pp, U("base_fee"), U("parent_gas_limit")) + SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), 1024) && SN(pp, U("base_fee"), U("block_gas_limit")) > SN(pp, U("base_fee"), U("parent_gas_limit")) - SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), 1024) && SN(pp, U("base_fee"), U("block_gas_limit")) >= 5000) else NoB);
  assert o.Ok? && o.blob.Blob? ==> o.blob.tbg == 131072 * o.p.tb && o.blob.mbg == 131072 * o.p.mb;
  assert o.Ok? && o.blob.Blob? ==> o.blob.pbf == SFE(SN(pp, U("blob_fee"), U("parent_excess_blob_gas")), o.p.frac);
  assert o.Ok? && o.blob.Blob? ==> o.blob.fee == SFE(o.blob.excess, o.p.frac);
  assert o.Ok? && o.blob.Blob? ==> o.blob.feeWei == 131072 * o.blob.fee;
  assert o.Ok? && o.blob.Blob? ==> o.blob.reserve == (if o.p.rp then SomeB(8192 * SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) > 131072 * o.blob.pbf) else NoB);
  assert o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) < o.blob.tbg ==> o.blob.excess == 0;
  assert o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) >= o.blob.tbg && o.blob.reserve == SomeB(true) ==> o.blob.excess == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SDiv(SN(pp, U("blob_fee"), U("parent_blob_gas_used")) * (o.p.mb - o.p.tb), o.p.mb);
  assert o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) >= o.blob.tbg && o.blob.reserve != SomeB(true) ==> o.blob.excess == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) - o.blob.tbg;
  assert o.Ok? && o.blob.Blob? ==> 0 <= o.blob.excess <= SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) && o.blob.fee >= 1 && o.blob.pbf >= 1;
}

// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key) }
// A member of policy_parameters, which counts as {} when it is not an object.
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
// Present and not null.
predicate SGiven(x: Opt) { x.Some? && x.v != JNull }
// A section that is given and is an object, or given and is not.
predicate SObj(pp: Opt, sec: seq<int>) { SGiven(SF(pp, sec)) && SF(pp, sec).v.JObj? }
predicate SBad(pp: Opt, sec: seq<int>) { SGiven(SF(pp, sec)) && !SF(pp, sec).v.JObj? }
// A member of a section.
opaque function SG(pp: Opt, sec: seq<int>, k: seq<int>): Opt { if SObj(pp, sec) then SFind(SF(pp, sec).v.o, k) else None }
// A whole number the kernel accepts: a safe non-negative integer, or a text of decimal digits.
predicate SNat(x: Opt) { x.Some? && ((x.v.JNum? && x.v.r == x.v.r.Floor as real && 0.0 <= x.v.r <= 9007199254740991.0) || (x.v.JStr? && |x.v.s| > 0 && forall i :: 0 <= i < |x.v.s| ==> 48 <= x.v.s[i] <= 57)) }
opaque function SDec(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else 10 * SDec(s[..|s| - 1]) + s[|s| - 1] - 48 }
// Its value (0 when it is not such a number).
opaque function SV(x: Opt): int { if !SNat(x) then 0 else if x.v.JNum? then x.v.r.Floor else SDec(x.v.s) }
opaque function SN(pp: Opt, sec: seq<int>, k: seq<int>): int { SV(SG(pp, sec, k)) }
opaque function SU64(): int { 18446744073709551615 }
opaque function SU256(): int { 115792089237316195423570985008687907853269984665640564039457584007913129639935 }

opaque function SFORKS(): seq<seq<int>> { [U("cancun"), U("prague"), U("osaka"), U("bpo1"), U("bpo2")] }
opaque predicate SForkOk(pp: Opt) { !SGiven(SF(pp, U("fork"))) || (SF(pp, U("fork")).v.JStr? && SF(pp, U("fork")).v.s in SFORKS()) }
opaque function SFork(pp: Opt): seq<int> { if SGiven(SF(pp, U("fork"))) && SF(pp, U("fork")).v.JStr? then SF(pp, U("fork")).v.s else U("bpo2") }
// The published blob schedule per fork, and the two EIP-1559 constants.
opaque function STab(f: seq<int>, k: seq<int>): int {
  var row := if f == U("cancun") then [3, 6, 3338477] else if f == U("prague") || f == U("osaka") then [6, 9, 5007716] else if f == U("bpo1") then [10, 15, 8346193] else [14, 21, 11684671];
  if k == U("target_blobs") then row[0] else if k == U("max_blobs") then row[1] else if k == U("base_fee_update_fraction") then row[2] else if k == U("elasticity_multiplier") then 2 else 8
}
opaque predicate STabRP(f: seq<int>) { f == U("osaka") || f == U("bpo1") || f == U("bpo2") }
// A declared fork parameter, and the parameter used: the declared one, else the fork's.
opaque function SFP(pp: Opt, k: seq<int>): Opt { SG(pp, U("fork_parameters"), k) }
opaque function SP(pp: Opt, k: seq<int>): int { if SFP(pp, k).Some? then SV(SFP(pp, k)) else STab(SFork(pp), k) }
opaque predicate SRP(pp: Opt) { if SFP(pp, U("reserve_price")).Some? && SFP(pp, U("reserve_price")).v.JBool? then SFP(pp, U("reserve_price")).v.b else STabRP(SFork(pp)) }
// fork_parameters is absent, null, or an object whose every member is reserve_price with a boolean, or a named number at most 2^64 - 1.
opaque predicate SFPOk(pp: Opt) {
  !SBad(pp, U("fork_parameters")) && (SObj(pp, U("fork_parameters")) ==> forall i :: 0 <= i < |SF(pp, U("fork_parameters")).v.o| ==>
    (SF(pp, U("fork_parameters")).v.o[i].0 == U("reserve_price") && SF(pp, U("fork_parameters")).v.o[i].1.JBool?) ||
    (SF(pp, U("fork_parameters")).v.o[i].0 in [U("target_blobs"), U("max_blobs"), U("base_fee_update_fraction"), U("elasticity_multiplier"), U("base_fee_max_change_denominator")]
     && SNat(Some(SF(pp, U("fork_parameters")).v.o[i].1)) && SV(Some(SF(pp, U("fork_parameters")).v.o[i].1)) <= SU64()))
}
opaque predicate SParamsOk(pp: Opt) {
  SP(pp, U("target_blobs")) >= 1 && SP(pp, U("max_blobs")) > SP(pp, U("target_blobs")) && SP(pp, U("base_fee_update_fraction")) >= 1 && SP(pp, U("elasticity_multiplier")) >= 1 && SP(pp, U("base_fee_max_change_denominator")) >= 1
}
// n is a member name of fork_parameters.
opaque predicate SFPKey(pp: Opt, n: seq<int>) { SObj(pp, U("fork_parameters")) && exists i :: 0 <= i < |SF(pp, U("fork_parameters")).v.o| && SF(pp, U("fork_parameters")).v.o[i].0 == n }
opaque predicate SBaseNats(pp: Opt) {
  SNat(SG(pp, U("base_fee"), U("parent_gas_limit"))) && SNat(SG(pp, U("base_fee"), U("parent_gas_used"))) && SNat(SG(pp, U("base_fee"), U("parent_base_fee_per_gas")))
  && (SGiven(SG(pp, U("base_fee"), U("block_gas_limit"))) ==> SNat(SG(pp, U("base_fee"), U("block_gas_limit"))))
}
opaque predicate SBlobNats(pp: Opt) {
  SNat(SG(pp, U("blob_fee"), U("parent_excess_blob_gas"))) && SNat(SG(pp, U("blob_fee"), U("parent_blob_gas_used")))
  && (SGiven(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))) ==> SNat(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))))
}
opaque function SCODES(): seq<seq<int>> {
  [U("UNKNOWN_FORK"), U("FORK_PARAMETERS_INVALID"), U("NON_NEGATIVE_INTEGER_INPUTS"), U("NO_SECTION_REQUESTED"), U("UINT64_RANGE"), U("UINT256_RANGE"),
   U("GAS_USED_EXCEEDS_LIMIT"), U("GAS_TARGET_ZERO"), U("BLOB_GAS_USED_INVALID"), U("RESERVE_PRICE_NEEDS_PARENT_BASE_FEE"), U("EXCESS_BLOB_GAS_OUT_OF_RANGE")]
}
opaque function SMax1(d: int): int { if d < 1 then 1 else d }
// Whole-number division as BigInt divides non-negative numbers (0 for a zero divisor, which the clauses never use).
opaque function SDiv(a: int, b: int): int { if b == 0 then 0 else a / b }
// EIP-4844 fake_exponential(1, num, den): the sum of the integer Taylor terms (each term from the one before), at most 1024 of them, over den.
opaque function SFESum(i: int, acc: int, num: int, den: int): int requires den > 0 decreases 1025 - i { if i < 1 || i > 1024 || acc <= 0 then 0 else acc + SFESum(i + 1, acc * num / (den * i), num, den) }
opaque function SFE(num: int, den: int): int { if den <= 0 then 0 else SFESum(1, den, num, den) / den }
// Text order (UTF-16 code units), as Array.prototype.sort orders texts.
opaque predicate SLt(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && SLt(a[1..], b[1..]))) }


lemma GA(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> SForkOk(pp) && SFPOk(pp) && o.fork == SFork(pp)
  ensures var o := Compute(pp); o.Ok? ==> o.p.tb == SP(pp, U("target_blobs")) && o.p.mb == SP(pp, U("max_blobs")) && o.p.frac == SP(pp, U("base_fee_update_fraction")) && o.p.rp == SRP(pp) && o.p.em == SP(pp, U("elasticity_multiplier")) && o.p.den == SP(pp, U("base_fee_max_change_denominator"))
  ensures var o := Compute(pp); o.Ok? ==> forall n :: n in o.over <==> SFPKey(pp, n)
  ensures var o := Compute(pp); o.Ok? ==> forall i, j :: 0 <= i < j < |o.over| ==> SLt(o.over[i], o.over[j])
  ensures var o := Compute(pp); o.Ok? ==> o.source == (if o.over == [] then U("fork_default") else U("declared_override"))
  ensures var o := Compute(pp); o.Ok? ==> (o.base.Base? <==> SObj(pp, U("base_fee"))) && (o.blob.Blob? <==> SObj(pp, U("blob_fee")))
{
  reveal Compute(), SFind(), SF(), SG(), SDec(), SV(), SN(), SFORKS(), SForkOk(), SFork(), STab(), STabRP(), SFP(), SP(), SRP(), SFPOk(), SParamsOk(), SFPKey(), SBaseNats(), SBlobNats(), SCODES(), SU64(), SU256(), SMax1(), SDiv(), SFE(), SFESum(), SLt();
  UInj();
  ForkFacts(pp);
  FieldEq(pp, U("fork")); GivenEq(Field(pp, U("fork")));
  var s := Stage1(pp);
  var o := Compute(pp);
  if SForkOk(pp) {
    ParamFacts(pp);
  }
  if o.Ok? {
    var fp := Section(Field(pp, U("fork_parameters")));
    var ps := if fp.Obj? then fp.ps else [];
    assert s.Go? && s.ps == ps;
    SecEq(pp, U("base_fee")); SecEq(pp, U("blob_fee"));
    forall n ensures n in o.over <==> SFPKey(pp, n) {
      FiltMem(SORTED, ps, n); LookupIn(ps, n);
      if exists i :: 0 <= i < |ps| && ps[i].0 == n { var i :| 0 <= i < |ps| && ps[i].0 == n; assert EntryOk(ps[i]); }
    }
    SortedNames(); FiltSorted(SORTED, ps);
  }
  SecEq(pp, U("base_fee")); SecEq(pp, U("blob_fee"));
  ReadFacts(pp);
}

lemma GA2(pp: Opt)
  ensures var o := Compute(pp); if !SForkOk(pp) then o == Refused(U("UNKNOWN_FORK")) else if !(SFPOk(pp) && SParamsOk(pp)) then o == Refused(U("FORK_PARAMETERS_INVALID")) else if SBad(pp, U("base_fee")) || SBad(pp, U("blob_fee")) || (SObj(pp, U("base_fee")) && !SBaseNats(pp)) || (SObj(pp, U("blob_fee")) && !SBlobNats(pp)) then o == Refused(U("NON_NEGATIVE_INTEGER_INPUTS")) else if !SGiven(SF(pp, U("base_fee"))) && !SGiven(SF(pp, U("blob_fee"))) then o == Refused(U("NO_SECTION_REQUESTED")) else if SN(pp, U("base_fee"), U("parent_gas_limit")) > SU64() || SN(pp, U("base_fee"), U("parent_gas_used")) > SU64() || SN(pp, U("base_fee"), U("block_gas_limit")) > SU64() || SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) > SU64() || SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > SU64() then o == Refused(U("UINT64_RANGE")) else if SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) > SU256() || SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) > SU256() then o == Refused(U("UINT256_RANGE")) else if SN(pp, U("base_fee"), U("parent_gas_used")) > SN(pp, U("base_fee"), U("parent_gas_limit")) then o == Refused(U("GAS_USED_EXCEEDS_LIMIT")) else if SObj(pp, U("base_fee")) && SN(pp, U("base_fee"), U("parent_gas_limit")) < SP(pp, U("elasticity_multiplier")) then o == Refused(U("GAS_TARGET_ZERO")) else if SN(pp, U("blob_fee"), U("parent_blob_gas_used")) % 131072 != 0 || SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > 131072 * SP(pp, U("max_blobs")) then o == Refused(U("BLOB_GAS_USED_INVALID")) else if SObj(pp, U("blob_fee")) && SRP(pp) && !SGiven(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))) then o == Refused(U("RESERVE_PRICE_NEEDS_PARENT_BASE_FEE")) else if SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) > 128 * SP(pp, U("base_fee_update_fraction")) then o == Refused(U("EXCESS_BLOB_GAS_OUT_OF_RANGE")) else o.Ok?
  ensures var o := Compute(pp); o.Ok? ==> o.issues == (if o.base.Base? && o.base.glv == SomeB(false) then [U("BLOCK_GAS_LIMIT_INVALID")] else [])
{
  reveal Compute(), SFind(), SF(), SG(), SDec(), SV(), SN(), SFORKS(), SForkOk(), SFork(), STab(), STabRP(), SFP(), SP(), SRP(), SFPOk(), SParamsOk(), SFPKey(), SBaseNats(), SBlobNats(), SCODES(), SU64(), SU256(), SMax1(), SDiv(), SFE(), SFESum(), SLt();
  UInj();
  ForkFacts(pp);
  FieldEq(pp, U("fork")); GivenEq(Field(pp, U("fork")));
  var s := Stage1(pp);
  var o := Compute(pp);
  if SForkOk(pp) {
    ParamFacts(pp);
    SecEq(pp, U("base_fee")); SecEq(pp, U("blob_fee"));
    ReadFacts(pp);
    if SFPOk(pp) && SParamsOk(pp) {
      assert s.Go?;
      var bf := Section(Field(pp, U("base_fee")));
      if bf.Obj? && BaseInts(bf.ps) && OptOk(bf.ps, U("block_gas_limit")) { DivZero(NatOf(bf.ps, U("parent_gas_limit")), s.p.em); }
    }
  }
  if o.Ok? {
    var fp := Section(Field(pp, U("fork_parameters")));
    var ps := if fp.Obj? then fp.ps else [];
    assert s.Go? && s.ps == ps;
  }
}


lemma GB(pp: Opt)
  ensures var o := Compute(pp); o.Ok? && o.base.Base? ==> SBaseNats(pp) && SN(pp, U("base_fee"), U("parent_gas_used")) <= SN(pp, U("base_fee"), U("parent_gas_limit")) <= SU64() && SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) <= SU256() && SN(pp, U("base_fee"), U("block_gas_limit")) <= SU64() && o.base.target == SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), o.p.em) && o.base.target >= 1
  ensures var o := Compute(pp); o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) == o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas"))
  ensures var o := Compute(pp); o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) > o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) + SMax1(SDiv(SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) * (SN(pp, U("base_fee"), U("parent_gas_used")) - o.base.target), o.base.target), o.p.den))
  ensures var o := Compute(pp); o.Ok? && o.base.Base? && SN(pp, U("base_fee"), U("parent_gas_used")) < o.base.target ==> o.base.fee == SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) - SDiv(SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")) * (o.base.target - SN(pp, U("base_fee"), U("parent_gas_used"))), o.base.target), o.p.den)
  ensures var o := Compute(pp); o.Ok? && o.base.Base? ==> o.base.change == o.base.fee - SN(pp, U("base_fee"), U("parent_base_fee_per_gas"))
  ensures var o := Compute(pp); o.Ok? && o.base.Base? ==> (o.base.dir == U("up") <==> o.base.change > 0) && (o.base.dir == U("down") <==> o.base.change < 0) && (o.base.dir == U("unchanged") <==> o.base.change == 0)
  ensures var o := Compute(pp); o.Ok? && o.base.Base? ==> o.base.fee >= 0 && o.base.change >= -SDiv(SN(pp, U("base_fee"), U("parent_base_fee_per_gas")), o.p.den)
  ensures var o := Compute(pp); o.Ok? && o.base.Base? ==> o.base.glv == (if SGiven(SG(pp, U("base_fee"), U("block_gas_limit"))) then SomeB(SN(pp, U("base_fee"), U("block_gas_limit")) < SN(pp, U("base_fee"), U("parent_gas_limit")) + SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), 1024) && SN(pp, U("base_fee"), U("block_gas_limit")) > SN(pp, U("base_fee"), U("parent_gas_limit")) - SDiv(SN(pp, U("base_fee"), U("parent_gas_limit")), 1024) && SN(pp, U("base_fee"), U("block_gas_limit")) >= 5000) else NoB)
{
  reveal SFind(), SF(), SG(), SDec(), SV(), SN(), SFORKS(), SForkOk(), SFork(), STab(), STabRP(), SFP(), SP(), SRP(), SFPOk(), SParamsOk(), SFPKey(), SBaseNats(), SBlobNats(), SCODES(), SU64(), SU256(), SMax1(), SDiv(), SFE(), SFESum(), SLt();
  var o := Compute(pp);
  if o.Ok? && o.base.Base? {
    OkFacts(pp);
    ForkFacts(pp); ParamFacts(pp); ReadFacts(pp);
    var bf := Section(Field(pp, U("base_fee")));
    var a1, a2, a3, a4 := NatOf(bf.ps, U("parent_gas_limit")), NatOf(bf.ps, U("parent_gas_used")), NatOf(bf.ps, U("parent_base_fee_per_gas")), OptNat(bf.ps, U("block_gas_limit"));
    BaseFacts(a1, a2, a3, a4, o.p.em, o.p.den); BaseBound(a1, a2, a3, a4, o.p.em, o.p.den);
  }
}

lemma GC(pp: Opt)
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> SBlobNats(pp) && o.blob.tbg == 131072 * o.p.tb && o.blob.mbg == 131072 * o.p.mb
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> SN(pp, U("blob_fee"), U("parent_blob_gas_used")) % 131072 == 0 && SN(pp, U("blob_fee"), U("parent_blob_gas_used")) <= o.blob.mbg && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) <= 128 * o.p.frac && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) <= SU64() && SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) <= SU256()
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> o.blob.pbf == SFE(SN(pp, U("blob_fee"), U("parent_excess_blob_gas")), o.p.frac)
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> o.blob.fee == SFE(o.blob.excess, o.p.frac)
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> o.blob.feeWei == 131072 * o.blob.fee
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> o.blob.reserve == (if o.p.rp then SomeB(8192 * SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) > 131072 * o.blob.pbf) else NoB) && (o.p.rp ==> SGiven(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))))
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) < o.blob.tbg ==> o.blob.excess == 0
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) >= o.blob.tbg && o.blob.reserve == SomeB(true) ==> o.blob.excess == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SDiv(SN(pp, U("blob_fee"), U("parent_blob_gas_used")) * (o.p.mb - o.p.tb), o.p.mb)
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? && SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) >= o.blob.tbg && o.blob.reserve != SomeB(true) ==> o.blob.excess == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) - o.blob.tbg
  ensures var o := Compute(pp); o.Ok? && o.blob.Blob? ==> 0 <= o.blob.excess <= SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) + SN(pp, U("blob_fee"), U("parent_blob_gas_used")) && o.blob.fee >= 1 && o.blob.pbf >= 1
{
  reveal SFind(), SF(), SG(), SDec(), SV(), SN(), SFORKS(), SForkOk(), SFork(), STab(), STabRP(), SFP(), SP(), SRP(), SFPOk(), SParamsOk(), SFPKey(), SBaseNats(), SBlobNats(), SCODES(), SU64(), SU256(), SMax1(), SDiv(), SFE(), SFESum(), SLt();
  var o := Compute(pp);
  if o.Ok? && o.blob.Blob? {
    OkFacts(pp);
    ForkFacts(pp); ParamFacts(pp); ReadFacts(pp);
    var bl := Section(Field(pp, U("blob_fee")));
    BlobFacts(NatOf(bl.ps, U("parent_excess_blob_gas")), NatOf(bl.ps, U("parent_blob_gas_used")), OptNat(bl.ps, U("parent_base_fee_per_gas")), o.p);
  }
}

// ---- Lemmas ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == Lookup(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma LookupIn(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures Lookup(ps, key).Some? ==> exists i :: 0 <= i < |ps| && ps[i].0 == key && ps[i].1 == Lookup(ps, key).v
  ensures (exists i :: 0 <= i < |ps| && ps[i].0 == key) ==> Lookup(ps, key).Some?
  decreases |ps|
{
  if |ps| > 0 {
    LookupIn(ps[1..], key);
    if Lookup(ps, key).Some? && ps[0].0 != key { var i :| 0 <= i < |ps[1..]| && ps[1..][i].0 == key && ps[1..][i].1 == Lookup(ps, key).v; assert ps[i + 1] == ps[1..][i]; }
    if (exists i :: 0 <= i < |ps| && ps[i].0 == key) && ps[0].0 != key { var i :| 0 <= i < |ps| && ps[i].0 == key; assert ps[1..][i - 1] == ps[i]; }
  }
}
lemma DecEq(s: seq<int>) requires AllDig(s) ensures SDec(s) == Digits(s) decreases |s| { reveal SDec(); if |s| > 0 { DecEq(s[..|s| - 1]); } }
lemma NatEq(x: Opt) ensures SNat(x) <==> (x.Some? && BigOk(x.v)) ensures SNat(x) ==> SV(x) == BigVal(x.v) {
  reveal SV();
  if x.Some? && x.v.JStr? && |x.v.s| > 0 && AllDig(x.v.s) { DecEq(x.v.s); }
}
lemma GivenEq(x: Opt) ensures SGiven(x) == Given(x) { reveal SGiven(); }
lemma FieldEq(pp: Opt, key: seq<int>) ensures SF(pp, key) == Field(pp, key) { reveal SF(); if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); } }
lemma SecEq(pp: Opt, sec: seq<int>)
  ensures SObj(pp, sec) <==> Section(Field(pp, sec)).Obj?
  ensures SBad(pp, sec) <==> Section(Field(pp, sec)).Bad?
  ensures SGiven(SF(pp, sec)) <==> !Section(Field(pp, sec)).Absent?
  ensures forall k :: SG(pp, sec, k) == (if Section(Field(pp, sec)).Obj? then Lookup(Section(Field(pp, sec)).ps, k) else None)
{
  reveal SObj(), SBad(), SG();
  FieldEq(pp, sec); GivenEq(SF(pp, sec));
  forall k ensures SG(pp, sec, k) == (if Section(Field(pp, sec)).Obj? then Lookup(Section(Field(pp, sec)).ps, k) else None) {
    if SObj(pp, sec) { FindEq(SF(pp, sec).v.o, k); }
  }
}
// The values read from a section by the model are the specification's values.
lemma NatsEq(ps: seq<(seq<int>, J)>, k: seq<int>)
  ensures HasNat(ps, k) <==> SNat(Lookup(ps, k))
  ensures HasNat(ps, k) ==> NatOf(ps, k) == SV(Lookup(ps, k))
  ensures OptOk(ps, k) <==> (SGiven(Lookup(ps, k)) ==> SNat(Lookup(ps, k)))
  ensures OptOk(ps, k) && Given(Lookup(ps, k)) ==> OptNat(ps, k) == I(SV(Lookup(ps, k)))
  ensures OptOk(ps, k) && !Given(Lookup(ps, k)) ==> OptNat(ps, k) == NoI && SV(Lookup(ps, k)) == 0
{
  NatEq(Lookup(ps, k)); GivenEq(Lookup(ps, k));
  reveal SV();
}

lemma ForkFacts(pp: Opt)
  ensures SForkOk(pp) <==> !Stage1(pp).Stop? || Stage1(pp).code != U("UNKNOWN_FORK")
  ensures SForkOk(pp) ==> SFork(pp) in FORKS && SFork(pp) == (if Given(Field(pp, U("fork"))) then Field(pp, U("fork")).v.s else U("bpo2"))
{
  reveal SForkOk(), SFork(), SFORKS();
  UInj();
  FieldEq(pp, U("fork")); GivenEq(Field(pp, U("fork")));
  assert U("UNKNOWN_FORK") != U("FORK_PARAMETERS_INVALID");
}

lemma TabEq(f: seq<int>) requires f in FORKS
  ensures STab(f, U("target_blobs")) == Table(f).tb && STab(f, U("max_blobs")) == Table(f).mb && STab(f, U("base_fee_update_fraction")) == Table(f).frac
  ensures STab(f, U("elasticity_multiplier")) == Table(f).em && STab(f, U("base_fee_max_change_denominator")) == Table(f).den && STabRP(f) == Table(f).rp
{
  reveal STab(), STabRP();
  UInj();
  assert U("target_blobs") != U("max_blobs") && U("target_blobs") != U("base_fee_update_fraction") && U("max_blobs") != U("base_fee_update_fraction");
  assert U("elasticity_multiplier") != U("target_blobs") && U("elasticity_multiplier") != U("max_blobs") && U("elasticity_multiplier") != U("base_fee_update_fraction");
  assert U("base_fee_max_change_denominator") != U("target_blobs") && U("base_fee_max_change_denominator") != U("max_blobs") && U("base_fee_max_change_denominator") != U("base_fee_update_fraction") && U("base_fee_max_change_denominator") != U("elasticity_multiplier");
  assert U("cancun") != U("prague") && U("cancun") != U("osaka") && U("cancun") != U("bpo1") && U("cancun") != U("bpo2");
  assert U("prague") != U("osaka") && U("prague") != U("bpo1") && U("prague") != U("bpo2") && U("osaka") != U("bpo1") && U("osaka") != U("bpo2") && U("bpo1") != U("bpo2");
}

// With the fork accepted: fork_parameters read by the specification and by the model agree.
lemma ParamFacts(pp: Opt) requires SForkOk(pp)
  ensures var fp := Section(Field(pp, U("fork_parameters"))); SFPOk(pp) <==> !(fp.Bad? || (fp.Obj? && !AllOk(fp.ps)))
  ensures var fp := Section(Field(pp, U("fork_parameters"))); var ps := if fp.Obj? then fp.ps else []; forall k :: SFP(pp, k) == Lookup(ps, k)
  ensures var fp := Section(Field(pp, U("fork_parameters"))); var ps := if fp.Obj? then fp.ps else []; SFPOk(pp) ==>
    var p := Apply(Table(SFork(pp)), ps);
    SP(pp, U("target_blobs")) == p.tb && SP(pp, U("max_blobs")) == p.mb && SP(pp, U("base_fee_update_fraction")) == p.frac && SRP(pp) == p.rp
    && SP(pp, U("elasticity_multiplier")) == p.em && SP(pp, U("base_fee_max_change_denominator")) == p.den && (SParamsOk(pp) <==> !BadParams(p))
  ensures var fp := Section(Field(pp, U("fork_parameters"))); var ps := if fp.Obj? then fp.ps else []; forall n :: SFPKey(pp, n) <==> (exists i :: 0 <= i < |ps| && ps[i].0 == n)
{
  var fp := Section(Field(pp, U("fork_parameters")));
  var ps := if fp.Obj? then fp.ps else [];
  SecEq(pp, U("fork_parameters"));
  FieldEq(pp, U("fork_parameters"));
  reveal SFP(), SFPOk(), SObj(), SBad(), SFPKey();
  ForkFacts(pp);
  if fp.Obj? {
    assert SF(pp, U("fork_parameters")).v.o == ps;
    forall i | 0 <= i < |ps| ensures EntryOk(ps[i]) <==> ((ps[i].0 == U("reserve_price") && ps[i].1.JBool?) || (ps[i].0 in BIG_NAMES && SNat(Some(ps[i].1)) && SV(Some(ps[i].1)) <= SU64())) {
      NatEq(Some(ps[i].1)); reveal SU64();
      assert U("reserve_price") !in BIG_NAMES;
    }
  }
  if SFPOk(pp) {
    TabEq(SFork(pp));
    reveal SP(), SRP();
    forall k | k in BIG_NAMES ensures SP(pp, k) == BigParam(ps, k, STab(SFork(pp), k)) {
      LookupIn(ps, k);
      if Lookup(ps, k).Some? {
        var i :| 0 <= i < |ps| && ps[i].0 == k && ps[i].1 == Lookup(ps, k).v;
        assert EntryOk(ps[i]);
        assert U("reserve_price") !in BIG_NAMES;
        NatEq(Lookup(ps, k));
      }
    }
    reveal SParamsOk();
  }
}

lemma FiltMem(ns: seq<seq<int>>, ps: seq<(seq<int>, J)>, n: seq<int>) ensures n in Filt(ns, ps) <==> n in ns && Lookup(ps, n).Some? decreases |ns| {
  if |ns| > 0 { FiltMem(ns[1..], ps, n); }
}
predicate Sorted(ns: seq<seq<int>>) { forall i, j :: 0 <= i < j < |ns| ==> SLt(ns[i], ns[j]) }
lemma FiltSorted(ns: seq<seq<int>>, ps: seq<(seq<int>, J)>) requires Sorted(ns) ensures Sorted(Filt(ns, ps)) decreases |ns| {
  if |ns| > 0 {
    assert Sorted(ns[1..]) by { forall i, j | 0 <= i < j < |ns[1..]| ensures SLt(ns[1..][i], ns[1..][j]) { assert ns[1..][i] == ns[i + 1] && ns[1..][j] == ns[j + 1]; } }
    FiltSorted(ns[1..], ps);
    var r := Filt(ns[1..], ps);
    forall x | x in r ensures SLt(ns[0], x) { FiltMem(ns[1..], ps, x); var j :| 0 <= j < |ns[1..]| && ns[1..][j] == x; assert ns[j + 1] == x; }
    if Lookup(ps, ns[0]).Some? {
      var f := [ns[0]] + r;
      forall i, j | 0 <= i < j < |f| ensures SLt(f[i], f[j]) { if i == 0 { assert f[j] == r[j - 1]; assert f[j] in r; } else { assert f[i] == r[i - 1] && f[j] == r[j - 1]; } }
    }
  }
}
lemma SortedNames() ensures Sorted(SORTED) {
  reveal SLt();
  var a, b, c, d, e, f := SORTED[0], SORTED[1], SORTED[2], SORTED[3], SORTED[4], SORTED[5];
  assert a[..9] == b[..9] by { assert forall i :: 0 <= i < 9 ==> a[i] == b[i]; }
  LtFrom(a, b, 9);
  assert SLt(a, c) && SLt(a, d) && SLt(a, e) && SLt(a, f);
  assert SLt(b, c) && SLt(b, d) && SLt(b, e) && SLt(b, f);
  assert SLt(c, d) && SLt(c, e) && SLt(c, f) && SLt(d, e) && SLt(d, f) && SLt(e, f);
}

lemma FELoopEq(i: int, out: int, acc: int, num: int, den: int) requires den > 0 && i >= 1 ensures FELoop(i, out, acc, num, den) == out + SFESum(i, acc, num, den) decreases MAX_TERMS + 1 - i {
  reveal SFESum();
  if i <= MAX_TERMS && acc > 0 { FELoopEq(i + 1, out + acc, (acc * num) / (den * i), num, den); }
}
lemma SumNonNeg(i: int, acc: int, num: int, den: int) requires den > 0 && num >= 0 && acc >= 0 ensures SFESum(i, acc, num, den) >= 0 decreases 1025 - i {
  reveal SFESum();
  if !(i < 1 || i > 1024 || acc <= 0) { assert den * i > 0; assert acc * num >= 0; SumNonNeg(i + 1, acc * num / (den * i), num, den); }
}
lemma FEFacts(num: int, den: int) requires den > 0 && num >= 0 ensures FakeExp(1, num, den) == SFE(num, den) && SFE(num, den) >= 1 {
  reveal SFE();
  FELoopEq(1, 0, den, num, den);
  reveal SFESum();
  SumNonNeg(2, den * num / den, num, den);
  var t := SFESum(1, den, num, den);
  assert t >= den;
  DivMono(den, t, den);
}
lemma DivMono(a: int, b: int, d: int) requires 0 <= a <= b && d > 0 ensures a / d <= b / d {
  if a / d > b / d { assert (a / d) * d >= (b / d + 1) * d; assert a >= (a / d) * d; assert b < (b / d + 1) * d; }
}
lemma DivZero(a: int, b: int) requires a >= 0 && b > 0 ensures a / b == 0 <==> a < b { if a >= b { assert a / b >= 1; } }
lemma MulNonNeg(a: int, b: int) requires a >= 0 && b >= 0 ensures a * b >= 0 { }
lemma MulDiv(x: int, t: int) requires t > 0 ensures x * t / t == x {
  var q, r := x * t / t, x * t % t;
  assert x * t == q * t + r && 0 <= r < t;
  assert (x - q) * t == r;
  if x - q >= 1 { MulNonNeg(x - q - 1, t); assert (x - q) * t == (x - q - 1) * t + t; }
  if x - q <= -1 { MulNonNeg(q - x - 1, t); assert (x - q) * t == -((q - x - 1) * t) - t; }
}
lemma MulDivLe(x: int, y: int, t: int) requires x >= 0 && 0 <= y <= t && t > 0 ensures 0 <= x * y / t <= x {
  assert 0 <= x * y <= x * t;
  DivMono(x * y, x * t, t);
  DivMono(0, x * y, t);
  MulDiv(x, t);
}
lemma UInj() ensures forall a: string, b: string {:trigger U(a), U(b)} :: U(a) == U(b) ==> a == b {
  forall a: string, b: string | U(a) == U(b) ensures a == b { assert |a| == |U(a)|; forall i | 0 <= i < |a| ensures a[i] == b[i] { assert U(a)[i] == U(b)[i]; } }
}
lemma LtFrom(a: seq<int>, b: seq<int>, k: nat) requires k < |a| && k < |b| && a[..k] == b[..k] && a[k] < b[k] ensures SLt(a, b) decreases k {
  reveal SLt();
  if k > 0 { assert a[0] == a[..k][0] == b[..k][0] == b[0]; assert a[1..][..k - 1] == a[..k][1..] && b[1..][..k - 1] == b[..k][1..]; LtFrom(a[1..], b[1..], k - 1); }
}
lemma ReadFacts(pp: Opt)
  ensures var bf := Section(Field(pp, U("base_fee"))); bf.Obj? ==> (SBaseNats(pp) <==> BaseInts(bf.ps) && OptOk(bf.ps, U("block_gas_limit")))
  ensures var bl := Section(Field(pp, U("blob_fee"))); bl.Obj? ==> (SBlobNats(pp) <==> BlobInts(bl.ps) && OptOk(bl.ps, U("parent_base_fee_per_gas")))
  ensures var bf := Section(Field(pp, U("base_fee"))); bf.Obj? && BaseInts(bf.ps) && OptOk(bf.ps, U("block_gas_limit")) ==>
    NatOf(bf.ps, U("parent_gas_limit")) == SN(pp, U("base_fee"), U("parent_gas_limit")) && NatOf(bf.ps, U("parent_gas_used")) == SN(pp, U("base_fee"), U("parent_gas_used"))
    && NatOf(bf.ps, U("parent_base_fee_per_gas")) == SN(pp, U("base_fee"), U("parent_base_fee_per_gas"))
    && OptNat(bf.ps, U("block_gas_limit")) == (if SGiven(SG(pp, U("base_fee"), U("block_gas_limit"))) then I(SN(pp, U("base_fee"), U("block_gas_limit"))) else NoI)
    && (OptNat(bf.ps, U("block_gas_limit")).NoI? ==> SN(pp, U("base_fee"), U("block_gas_limit")) == 0)
  ensures var bl := Section(Field(pp, U("blob_fee"))); bl.Obj? && BlobInts(bl.ps) && OptOk(bl.ps, U("parent_base_fee_per_gas")) ==>
    NatOf(bl.ps, U("parent_excess_blob_gas")) == SN(pp, U("blob_fee"), U("parent_excess_blob_gas")) && NatOf(bl.ps, U("parent_blob_gas_used")) == SN(pp, U("blob_fee"), U("parent_blob_gas_used"))
    && OptNat(bl.ps, U("parent_base_fee_per_gas")) == (if SGiven(SG(pp, U("blob_fee"), U("parent_base_fee_per_gas"))) then I(SN(pp, U("blob_fee"), U("parent_base_fee_per_gas"))) else NoI)
    && (OptNat(bl.ps, U("parent_base_fee_per_gas")).NoI? ==> SN(pp, U("blob_fee"), U("parent_base_fee_per_gas")) == 0)
  ensures !Section(Field(pp, U("base_fee"))).Obj? ==> forall k :: SN(pp, U("base_fee"), k) == 0 && !SGiven(SG(pp, U("base_fee"), k))
  ensures !Section(Field(pp, U("blob_fee"))).Obj? ==> forall k :: SN(pp, U("blob_fee"), k) == 0 && !SGiven(SG(pp, U("blob_fee"), k))
{
  reveal SN(), SBaseNats(), SBlobNats();
  SecEq(pp, U("base_fee")); SecEq(pp, U("blob_fee"));
  var bf := Section(Field(pp, U("base_fee")));
  var bl := Section(Field(pp, U("blob_fee")));
  if bf.Obj? { NatsEq(bf.ps, U("parent_gas_limit")); NatsEq(bf.ps, U("parent_gas_used")); NatsEq(bf.ps, U("parent_base_fee_per_gas")); NatsEq(bf.ps, U("block_gas_limit")); }
  if bl.Obj? { NatsEq(bl.ps, U("parent_excess_blob_gas")); NatsEq(bl.ps, U("parent_blob_gas_used")); NatsEq(bl.ps, U("parent_base_fee_per_gas")); }
  forall k ensures !bf.Obj? ==> SN(pp, U("base_fee"), k) == 0 && !SGiven(SG(pp, U("base_fee"), k)) { reveal SV(), SNat(), SGiven(); }
  forall k ensures !bl.Obj? ==> SN(pp, U("blob_fee"), k) == 0 && !SGiven(SG(pp, U("blob_fee"), k)) { reveal SV(), SNat(), SGiven(); }
}
lemma StopFacts(pp: Opt) ensures true {
  ReadFacts(pp);
}

// The facts behind a computed result.
lemma OkFacts(pp: Opt) requires Compute(pp).Ok?
  ensures Stage1(pp).Go? && Compute(pp).p == Stage1(pp).p && Compute(pp).fork == Stage1(pp).fork && !BadParams(Stage1(pp).p)
  ensures var bf := Section(Field(pp, U("base_fee"))); var o := Compute(pp); !bf.Bad? && (bf.Obj? <==> o.base.Base?) && (bf.Obj? ==>
    BaseInts(bf.ps) && OptOk(bf.ps, U("block_gas_limit")) && NatOf(bf.ps, U("parent_gas_limit")) <= U64 && NatOf(bf.ps, U("parent_gas_used")) <= NatOf(bf.ps, U("parent_gas_limit"))
    && NatOf(bf.ps, U("parent_base_fee_per_gas")) <= U256 && (OptNat(bf.ps, U("block_gas_limit")).I? ==> OptNat(bf.ps, U("block_gas_limit")).n <= U64)
    && NatOf(bf.ps, U("parent_gas_limit")) / o.p.em > 0
    && o.base == BaseOf(NatOf(bf.ps, U("parent_gas_limit")), NatOf(bf.ps, U("parent_gas_used")), NatOf(bf.ps, U("parent_base_fee_per_gas")), OptNat(bf.ps, U("block_gas_limit")), o.p.em, o.p.den))
  ensures var bl := Section(Field(pp, U("blob_fee"))); var o := Compute(pp); !bl.Bad? && (bl.Obj? <==> o.blob.Blob?) && (bl.Obj? ==>
    BlobInts(bl.ps) && OptOk(bl.ps, U("parent_base_fee_per_gas")) && NatOf(bl.ps, U("parent_excess_blob_gas")) <= U64 && NatOf(bl.ps, U("parent_blob_gas_used")) <= U64
    && (OptNat(bl.ps, U("parent_base_fee_per_gas")).I? ==> OptNat(bl.ps, U("parent_base_fee_per_gas")).n <= U256)
    && NatOf(bl.ps, U("parent_blob_gas_used")) % GPB == 0 && NatOf(bl.ps, U("parent_blob_gas_used")) <= GPB * o.p.mb
    && (o.p.rp ==> OptNat(bl.ps, U("parent_base_fee_per_gas")).I?) && NatOf(bl.ps, U("parent_excess_blob_gas")) + NatOf(bl.ps, U("parent_blob_gas_used")) <= 128 * o.p.frac
    && o.blob == BlobOf(NatOf(bl.ps, U("parent_excess_blob_gas")), NatOf(bl.ps, U("parent_blob_gas_used")), OptNat(bl.ps, U("parent_base_fee_per_gas")), o.p))
{
  reveal Compute();
}

lemma BaseFacts(limit: int, used: int, parent: int, blk: OI, em: int, den: int) requires em > 0 && den > 0 && limit / em > 0 && limit >= 0 && used >= 0 && parent >= 0
  ensures var b := BaseOf(limit, used, parent, blk, em, den); b.target == SDiv(limit, em) && b.target >= 1
  ensures var b := BaseOf(limit, used, parent, blk, em, den); used == b.target ==> b.fee == parent
  ensures var b := BaseOf(limit, used, parent, blk, em, den); used > b.target ==> b.fee == parent + SMax1(SDiv(SDiv(parent * (used - b.target), b.target), den))
  ensures var b := BaseOf(limit, used, parent, blk, em, den); used < b.target ==> b.fee == parent - SDiv(SDiv(parent * (b.target - used), b.target), den)
  ensures var b := BaseOf(limit, used, parent, blk, em, den); b.change == b.fee - parent
  ensures var b := BaseOf(limit, used, parent, blk, em, den); (b.dir == U("up") <==> b.change > 0) && (b.dir == U("down") <==> b.change < 0) && (b.dir == U("unchanged") <==> b.change == 0)
  ensures var b := BaseOf(limit, used, parent, blk, em, den); b.glv == (if blk.I? then SomeB(blk.n < limit + SDiv(limit, 1024) && blk.n > limit - SDiv(limit, 1024) && blk.n >= 5000) else NoB)
{
  reveal BaseOf(), SDiv(), SMax1();
  UInj();
}
lemma DownBound(parent: int, d: int, t: int, den: int) requires parent >= 0 && 0 <= d <= t && t > 0 && den > 0 ensures 0 <= (parent * d / t) / den <= parent / den <= parent {
  var x := parent * d / t;
  MulDivLe(parent, d, t);
  DivMono(x, parent, den);
  DivMono(0, x, den);
  DivMono(parent, parent * den, den);
  MulNonNeg(parent, den - 1);
  assert parent * den == parent * (den - 1) + parent;
  MulDiv(parent, den);
}
lemma UpBound(parent: int, d: int, t: int, den: int) requires parent >= 0 && d >= 0 && t > 0 && den > 0 ensures (parent * d / t) / den >= 0 && parent / den >= 0 {
  MulNonNeg(parent, d); DivMono(0, parent * d, t); DivMono(0, parent * d / t, den); DivMono(0, parent, den);
}
lemma BaseBound(limit: int, used: int, parent: int, blk: OI, em: int, den: int) requires em > 0 && den > 0 && limit / em > 0 && limit >= 0 && used >= 0 && parent >= 0
  ensures var b := BaseOf(limit, used, parent, blk, em, den); b.fee >= 0 && b.fee - parent >= -SDiv(parent, den)
{
  reveal SDiv(), BaseOf();
  var t := limit / em;
  if used < t { DownBound(parent, t - used, t, den); } else { UpBound(parent, if used > t then used - t else 0, t, den); }
}
lemma BlobFacts(pex: int, used: int, bpf: OI, p: Params) requires p.frac > 0 && p.mb > p.tb && pex >= 0 && used >= 0 && (p.rp ==> bpf.I?)
  ensures var l := BlobOf(pex, used, bpf, p); l.Blob? && l.tbg == 131072 * p.tb && l.mbg == 131072 * p.mb && l.pbf == SFE(pex, p.frac) && l.fee == SFE(l.excess, p.frac) && l.feeWei == 131072 * l.fee
  ensures var l := BlobOf(pex, used, bpf, p); l.reserve == (if p.rp then SomeB(8192 * bpf.n > 131072 * l.pbf) else NoB)
  ensures var l := BlobOf(pex, used, bpf, p); pex + used < l.tbg ==> l.excess == 0
  ensures var l := BlobOf(pex, used, bpf, p); pex + used >= l.tbg && l.reserve == SomeB(true) ==> l.excess == pex + SDiv(used * (p.mb - p.tb), p.mb)
  ensures var l := BlobOf(pex, used, bpf, p); pex + used >= l.tbg && l.reserve != SomeB(true) ==> l.excess == pex + used - l.tbg
  ensures var l := BlobOf(pex, used, bpf, p); 0 <= l.excess <= pex + used && l.fee >= 1 && l.pbf >= 1
{
  reveal BlobOf(), SDiv();
  FEFacts(pex, p.frac);
  MulDivLe(used, p.mb - p.tb, p.mb);
  var l := BlobOf(pex, used, bpf, p);
  FEFacts(l.excess, p.frac);
}

// Witness: a parent block one gas over its target at 7 wei raises the base fee by the minimum step of 1 wei.
lemma WitnessMinimumStep()
  ensures var o := Compute(Some(JObj([(U("base_fee"), JObj([(U("parent_gas_limit"), JNum(30000000.0)), (U("parent_gas_used"), JNum(15000001.0)), (U("parent_base_fee_per_gas"), JNum(7.0))]))])));
    o.Ok? && o.fork == U("bpo2") && o.over == [] && o.base.Base? && o.base.target == 15000000 && o.base.fee == 8 && o.base.change == 1 && o.base.dir == U("up") && o.base.glv == NoB && o.blob == NoBlob && o.issues == []
{
  reveal Compute(), BaseOf();
  UInj();
}
// Witness: on osaka an empty parent block with a high execution base fee takes the reserve-price test (true) while the excess stays 0.
lemma WitnessReserveBelowTarget()
  ensures var o := Compute(Some(JObj([(U("fork"), JStr(U("osaka"))), (U("blob_fee"), JObj([(U("parent_excess_blob_gas"), JNum(0.0)), (U("parent_blob_gas_used"), JNum(0.0)), (U("parent_base_fee_per_gas"), JStr(U("1000")))]))])));
    o.Ok? && o.p.rp && o.base == NoBase && o.blob.Blob? && o.blob.pbf == 1 && o.blob.reserve == SomeB(true) && o.blob.excess == 0 && o.blob.fee == 1 && o.blob.feeWei == 131072
{
  reveal Compute(), BlobOf();
  UInj();
  assert FakeExp(1, 0, 5007716) == 1;
  assert Digits(U("1000")) == 1000 by { assert U("1000")[..3] == U("100") && U("100")[..2] == U("10") && U("10")[..1] == U("1") && U("1")[..0] == []; }
}
