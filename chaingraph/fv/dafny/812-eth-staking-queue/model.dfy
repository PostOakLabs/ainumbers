// Dafny model of compute() for 812-eth-staking-queue.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// All arithmetic is on exact integers, as the kernel's BigInt arithmetic is.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MI = NoI | I(n: int)
datatype MQ = NoQ | AQ(epoch: int, rem: int)
datatype MA = NoA | AA(applied: int, activation: int, wait: int, lb: bool)
datatype MS = NoSw | ASw(slots: int, lb: bool, cred: bool)
datatype Out =
  | Refused(code: seq<int>, issues: seq<seq<int>>)
  | Valid(bal: int, act: int, cons: int, atCap: bool, exit: MQ, wd: MI, consQ: MQ, actv: MA, sweep: MS,
          sExit: MI, sWd: MI, sCons: MI, sAct: MI, sSweep: MI, issues: seq<seq<int>>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const UINT64_MAX: int := 18446744073709551615
const INC: int := 1000000000
const MIN_CHURN: int := 128000000000
const MAX_ACT_EXIT_CHURN: int := 256000000000
const MAX_SAFE: int := 9007199254740991

const CODES: seq<seq<int>> := [U("NON_NEGATIVE_INTEGER_INPUTS"), U("UINT64_RANGE"), U("TOTAL_ACTIVE_BALANCE_ZERO"), U("UNKNOWN_WITHDRAWAL_PREFIX"),
  U("EFFECTIVE_BALANCE_EXCEEDS_MAXEB"), U("EFFECTIVE_BALANCE_NOT_INCREMENT_MULTIPLE"), U("PRIOR_WITHDRAWALS_OUT_OF_RANGE"), U("TARGET_INDEX_OUT_OF_RANGE"),
  U("DEPOSIT_COUNT_BALANCE_MISMATCH"), U("CONSOLIDATION_CHURN_ZERO"), U("WITHDRAWABLE_AHEAD_EXCEEDS_DISTANCE")]

function Find(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Find(ps[1..], key)
}
// obj[key] for an object; any other value has none of the named fields (pp || {} included).
function Get(o: Opt, key: seq<int>): Opt { if o.Some? && o.v.JObj? then Find(o.v.o, key) else None }
predicate Absent(v: Opt) { v.None? || v.v.JNull? }

predicate IsDigitText(s: seq<int>) { |s| > 0 && forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 }
function DVal(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
// toBig: a non-negative safe integer number, or a base-10 digit text; anything else is none.
function ToBig(v: Opt): MI {
  if v.Some? && v.v.JNum? then (if v.v.r == v.v.r.Floor as real && v.v.r >= 0.0 && v.v.r <= MAX_SAFE as real then I(v.v.r.Floor) else NoI)
  else if v.Some? && v.v.JStr? && IsDigitText(v.v.s) then I(DVal(v.v.s))
  else NoI
}
function NV(m: MI): int { if m.I? then m.n else 0 }

// The read inputs; wf says every named integer is well formed.
datatype In = In(wf: bool, T: int, cur: int, prefix: int, spsGiven: bool, sps: int,
                 exH: bool, se: int, tc: int, eb: int, coH: bool, cse: int, ctc: int, cb: int,
                 acH: bool, carry: int, ahead: int, cnt: int, amt: int, lag: int,
                 swH: bool, n: int, nx: int, tg: int, wa: int, prior: int)

function Read(pp: Opt): In {
  var t := ToBig(Get(pp, U("total_active_balance_gwei")));
  var c := ToBig(Get(pp, U("current_epoch")));
  var p := ToBig(Get(pp, U("withdrawal_credential_prefix")));
  var spsv := Get(pp, U("seconds_per_slot"));
  var sps := ToBig(spsv);
  var ex := Get(pp, U("exit"));
  var co := Get(pp, U("consolidation"));
  var ac := Get(pp, U("activation"));
  var sw := Get(pp, U("sweep"));
  var se := ToBig(Get(ex, U("state_earliest_exit_epoch")));
  var tc := ToBig(Get(ex, U("state_exit_balance_to_consume_gwei")));
  var eb := ToBig(Get(ex, U("exit_balance_gwei")));
  var cse := ToBig(Get(co, U("state_earliest_consolidation_epoch")));
  var ctc := ToBig(Get(co, U("state_consolidation_balance_to_consume_gwei")));
  var cb := ToBig(Get(co, U("consolidation_balance_gwei")));
  var carry := ToBig(Get(ac, U("deposit_balance_to_consume_gwei")));
  var ahead := ToBig(Get(ac, U("pending_deposit_balance_ahead_gwei")));
  var cnt := ToBig(Get(ac, U("pending_deposit_count_ahead")));
  var amt := ToBig(Get(ac, U("deposit_amount_gwei")));
  var lag := ToBig(Get(ac, U("finality_lag_epochs")));
  var n := ToBig(Get(sw, U("validator_count")));
  var nx := ToBig(Get(sw, U("next_withdrawal_validator_index")));
  var tg := ToBig(Get(sw, U("target_validator_index")));
  var wa := ToBig(Get(sw, U("withdrawable_count_ahead")));
  var pr := ToBig(Get(sw, U("prior_withdrawals_per_slot")));
  var wf := t.I? && c.I? && p.I? && (Absent(spsv) || sps.I?)
    && (!Absent(ex) ==> se.I? && tc.I? && eb.I?) && (!Absent(co) ==> cse.I? && ctc.I? && cb.I?)
    && (!Absent(ac) ==> carry.I? && ahead.I? && cnt.I? && amt.I? && lag.I?) && (!Absent(sw) ==> n.I? && nx.I? && tg.I? && wa.I? && pr.I?);
  In(wf, NV(t), NV(c), NV(p), !Absent(spsv), NV(sps), !Absent(ex), NV(se), NV(tc), NV(eb), !Absent(co), NV(cse), NV(ctc), NV(cb),
     !Absent(ac), NV(carry), NV(ahead), NV(cnt), NV(amt), NV(lag), !Absent(sw), NV(n), NV(nx), NV(tg), NV(wa), NV(pr))
}

predicate Over(x: In) {
  x.T > UINT64_MAX || x.cur > UINT64_MAX || (x.spsGiven && x.sps > UINT64_MAX)
  || (x.exH && (x.se > UINT64_MAX || x.tc > UINT64_MAX || x.eb > UINT64_MAX))
  || (x.coH && (x.cse > UINT64_MAX || x.ctc > UINT64_MAX || x.cb > UINT64_MAX))
  || (x.acH && (x.carry > UINT64_MAX || x.ahead > UINT64_MAX || x.cnt > UINT64_MAX || x.amt > UINT64_MAX || x.lag > UINT64_MAX))
  || (x.swH && (x.n > UINT64_MAX || x.nx > UINT64_MAX || x.tg > UINT64_MAX || x.wa > UINT64_MAX || x.prior > UINT64_MAX))
}
function MaxEb(prefix: int): int { if prefix == 2 then 2048000000000 else 32000000000 }
function Bal(x: In): int { var b := if x.T / 65536 < MIN_CHURN then MIN_CHURN else x.T / 65536; b - b % INC }
function ActExit(x: In): int { if Bal(x) < MAX_ACT_EXIT_CHURN then Bal(x) else MAX_ACT_EXIT_CHURN }
function ConsChurn(x: In): int { Bal(x) - ActExit(x) }

// The index of the first check that fails, in the kernel's order, or -1.
function FirstFail(x: In): int {
  if !x.wf then 0
  else if Over(x) then 1
  else if x.T == 0 then 2
  else if x.prefix != 0 && x.prefix != 1 && x.prefix != 2 then 3
  else if (x.exH && x.eb > MaxEb(x.prefix)) || (x.coH && x.cb > MaxEb(x.prefix)) then 4
  else if (x.exH && x.eb % INC != 0) || (x.coH && x.cb % INC != 0) then 5
  else if x.swH && x.prior >= 16 then 6
  else if x.swH && (x.n == 0 || x.tg >= x.n || x.nx >= x.n) then 7
  else if x.acH && x.cnt == 0 && x.ahead > 0 then 8
  else if x.coH && ConsChurn(x) == 0 then 9
  else if x.swH && x.wa > (x.tg - x.nx + x.n) % x.n then 10
  else -1
}

function CeilDiv(a: int, b: int): int requires b > 0 { (a + b - 1) / b }

// queueEpoch: a fresh epoch's allowance when the declared earliest epoch is behind the lookahead, then whole epochs of churn.
function Queue(se: int, tc: int, bal: int, cur: int, churn: int): MQ requires churn > 0 {
  var floor := cur + 1 + 4;
  var earliest := if se > floor then se else floor;
  var toConsume := if se < earliest then churn else tc;
  if bal > toConsume then (var add := (bal - toConsume - 1) / churn + 1; AQ(earliest + add, toConsume + add * churn - bal))
  else AQ(earliest, toConsume - bal)
}

function Activation(x: In, act: int): MA requires act > 0 {
  var need := x.ahead + x.amt;
  var k1 := if need > x.carry then CeilDiv(need - x.carry, act) else 1;
  var kc := CeilDiv(x.cnt + 1, 16);
  var k := if kc > k1 then kc else k1;
  var applied := x.cur + k - 1;
  var activation := applied + 7 + x.lag;
  AA(applied, activation, activation - x.cur, x.ahead * 16 < act * x.cnt)
}

function Sweep(x: In): MS requires x.n != 0 && x.prior < 16 {
  var dist := (x.tg - x.nx + x.n) % x.n;
  var byScan := dist / 16384 + 1;
  var byPayload := CeilDiv(x.wa + 1, 16 - x.prior);
  ASw(if byScan > byPayload then byScan else byPayload, !(x.wa == 0 && x.prior == 0), x.prefix != 0)
}

function Secs(x: In, slots: MI): MI { if !x.spsGiven || slots.NoI? then NoI else I(slots.n * x.sps) }
function EpochSecs(x: In, e: MI): MI { if e.NoI? then NoI else Secs(x, I((e.n - x.cur) * 32)) }
function QE(q: MQ): MI { if q.AQ? then I(q.epoch) else NoI }

opaque function ValidOut(x: In): Out requires FirstFail(x) == -1 {
  var bal := Bal(x);
  var act := ActExit(x);
  var cons := ConsChurn(x);
  var exit := if x.exH then Queue(x.se, x.tc, x.eb, x.cur, act) else NoQ;
  var wd := if exit.AQ? then I(exit.epoch + 256) else NoI;
  var consQ := if x.coH then Queue(x.cse, x.ctc, x.cb, x.cur, cons) else NoQ;
  var actv := if x.acH then Activation(x, act) else NoA;
  var sweep := if x.swH then Sweep(x) else NoSw;
  Valid(bal, act, cons, act == MAX_ACT_EXIT_CHURN, exit, wd, consQ, actv, sweep,
        EpochSecs(x, QE(exit)), EpochSecs(x, wd), EpochSecs(x, QE(consQ)), EpochSecs(x, if actv.AA? then I(actv.activation) else NoI),
        Secs(x, if sweep.ASw? then I(sweep.slots) else NoI), [])
}

opaque function Compute(pp: Opt): Out {
  var x := Read(pp);
  var f := FirstFail(x);
  if f >= 0 then Refused(CODES[f], [CODES[f]]) else ValidOut(x)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.issues == (if o.Refused? then [o.code] else [])
  ensures o.Refused? ==> o.code in SCODES
  ensures (o.Refused? && o.code == SCODES[0]) <==> !SWF(pp)
  ensures (o.Refused? && o.code == SCODES[1]) <==> (SOver(pp)) && !(o.Refused? && o.code in SCODES[..1])
  ensures (o.Refused? && o.code == SCODES[2]) <==> (ST(pp, U("total_active_balance_gwei")) == 0) && !(o.Refused? && o.code in SCODES[..2])
  ensures (o.Refused? && o.code == SCODES[3]) <==> (!(ST(pp, U("withdrawal_credential_prefix")) in {0, 1, 2})) && !(o.Refused? && o.code in SCODES[..3])
  ensures (o.Refused? && o.code == SCODES[4]) <==> ((SHas(pp, U("exit")) && SX(pp, U("exit"), U("exit_balance_gwei")) > SMaxEb(ST(pp, U("withdrawal_credential_prefix")))) || (SHas(pp, U("consolidation")) && SX(pp, U("consolidation"), U("consolidation_balance_gwei")) > SMaxEb(ST(pp, U("withdrawal_credential_prefix"))))) && !(o.Refused? && o.code in SCODES[..4])
  ensures (o.Refused? && o.code == SCODES[5]) <==> ((SHas(pp, U("exit")) && SX(pp, U("exit"), U("exit_balance_gwei")) % 1000000000 != 0) || (SHas(pp, U("consolidation")) && SX(pp, U("consolidation"), U("consolidation_balance_gwei")) % 1000000000 != 0)) && !(o.Refused? && o.code in SCODES[..5])
  ensures (o.Refused? && o.code == SCODES[6]) <==> (SHas(pp, U("sweep")) && SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) >= 16) && !(o.Refused? && o.code in SCODES[..6])
  ensures (o.Refused? && o.code == SCODES[7]) <==> (SHas(pp, U("sweep")) && (SX(pp, U("sweep"), U("validator_count")) == 0 || SX(pp, U("sweep"), U("target_validator_index")) >= SX(pp, U("sweep"), U("validator_count")) || SX(pp, U("sweep"), U("next_withdrawal_validator_index")) >= SX(pp, U("sweep"), U("validator_count")))) && !(o.Refused? && o.code in SCODES[..7])
  ensures (o.Refused? && o.code == SCODES[8]) <==> (SHas(pp, U("activation")) && SX(pp, U("activation"), U("pending_deposit_count_ahead")) == 0 && SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) > 0) && !(o.Refused? && o.code in SCODES[..8])
  ensures (o.Refused? && o.code == SCODES[9]) <==> (SHas(pp, U("consolidation")) && ST(pp, U("total_active_balance_gwei")) / 65536 < 257000000000) && !(o.Refused? && o.code in SCODES[..9])
  ensures (o.Refused? && o.code == SCODES[10]) <==> (SHas(pp, U("sweep")) && SX(pp, U("sweep"), U("withdrawable_count_ahead")) > SDist(SX(pp, U("sweep"), U("target_validator_index")), SX(pp, U("sweep"), U("next_withdrawal_validator_index")), SX(pp, U("sweep"), U("validator_count")))) && !(o.Refused? && o.code in SCODES[..10])
  ensures o.Valid? ==> o.bal % 1000000000 == 0 && o.bal <= SMax(ST(pp, U("total_active_balance_gwei")) / 65536, 128000000000) < o.bal + 1000000000
  ensures o.Valid? ==> o.act == (if o.bal < 256000000000 then o.bal else 256000000000) && o.act + o.cons == o.bal && (o.atCap <==> o.act == 256000000000)
  ensures o.Valid? ==> (o.exit.AQ? <==> SHas(pp, U("exit"))) && (o.consQ.AQ? <==> SHas(pp, U("consolidation"))) && (o.actv.AA? <==> SHas(pp, U("activation"))) && (o.sweep.ASw? <==> SHas(pp, U("sweep")))
  ensures o.Valid? && o.exit.AQ? ==> var st := SMax(SX(pp, U("exit"), U("state_earliest_exit_epoch")), ST(pp, U("current_epoch")) + 5); var c0 := if SX(pp, U("exit"), U("state_earliest_exit_epoch")) < st then o.act else SX(pp, U("exit"), U("state_exit_balance_to_consume_gwei")); o.exit.epoch >= st && o.exit.rem == c0 + (o.exit.epoch - st) * o.act - SX(pp, U("exit"), U("exit_balance_gwei")) && o.exit.rem >= 0 && (o.exit.epoch == st || o.exit.rem < o.act)
  ensures o.Valid? ==> o.wd == (if o.exit.AQ? then I(o.exit.epoch + 256) else NoI)
  ensures o.Valid? && o.consQ.AQ? ==> var st := SMax(SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")), ST(pp, U("current_epoch")) + 5); var c0 := if SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")) < st then o.cons else SX(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")); o.consQ.epoch >= st && o.consQ.rem == c0 + (o.consQ.epoch - st) * o.cons - SX(pp, U("consolidation"), U("consolidation_balance_gwei")) && o.consQ.rem >= 0 && (o.consQ.epoch == st || o.consQ.rem < o.cons)
  ensures o.Valid? && o.actv.AA? ==> var k := o.actv.applied - ST(pp, U("current_epoch")) + 1; var need := SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) + SX(pp, U("activation"), U("deposit_amount_gwei")) - SX(pp, U("activation"), U("deposit_balance_to_consume_gwei")); var c := SX(pp, U("activation"), U("pending_deposit_count_ahead")); k >= 1 && k * o.act >= need && k * 16 >= c + 1 && ((k - 1) * o.act < need || (k - 1) * 16 < c + 1)
  ensures o.Valid? && o.actv.AA? ==> o.actv.activation == o.actv.applied + 7 + SX(pp, U("activation"), U("finality_lag_epochs")) && o.actv.wait == o.actv.activation - ST(pp, U("current_epoch")) && (o.actv.lb <==> SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) * 16 < o.act * SX(pp, U("activation"), U("pending_deposit_count_ahead")))
  ensures o.Valid? && o.sweep.ASw? ==> var d := SDist(SX(pp, U("sweep"), U("target_validator_index")), SX(pp, U("sweep"), U("next_withdrawal_validator_index")), SX(pp, U("sweep"), U("validator_count"))); var p := 16 - SX(pp, U("sweep"), U("prior_withdrawals_per_slot")); var w := SX(pp, U("sweep"), U("withdrawable_count_ahead")); o.sweep.slots * 16384 > d && o.sweep.slots * p >= w + 1 && ((o.sweep.slots - 1) * 16384 <= d || (o.sweep.slots - 1) * p < w + 1)
  ensures o.Valid? && o.sweep.ASw? ==> (o.sweep.lb <==> SX(pp, U("sweep"), U("withdrawable_count_ahead")) != 0 || SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) != 0) && (o.sweep.cred <==> ST(pp, U("withdrawal_credential_prefix")) != 0)
  ensures o.Valid? ==> var g := SHas(pp, U("seconds_per_slot")); var s := ST(pp, U("seconds_per_slot")); var c := ST(pp, U("current_epoch")); o.sExit == (if g && o.exit.AQ? then I((o.exit.epoch - c) * 32 * s) else NoI) && o.sWd == (if g && o.wd.I? then I((o.wd.n - c) * 32 * s) else NoI) && o.sCons == (if g && o.consQ.AQ? then I((o.consQ.epoch - c) * 32 * s) else NoI)
  ensures o.Valid? ==> var g := SHas(pp, U("seconds_per_slot")); var s := ST(pp, U("seconds_per_slot")); var c := ST(pp, U("current_epoch")); o.sAct == (if g && o.actv.AA? then I((o.actv.activation - c) * 32 * s) else NoI) && o.sSweep == (if g && o.sweep.ASw? then I(o.sweep.slots * s) else NoI)
{
  o := Compute(pp);
  HCodesA(pp); HCodesB(pp); HChurn(pp); HQueue(pp); HAct(pp); HSweep(pp); HSecs(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.issues == (if o.Refused? then [o.code] else []);
  assert o.Refused? ==> o.code in SCODES;
  assert (o.Refused? && o.code == SCODES[0]) <==> !SWF(pp);
  assert (o.Refused? && o.code == SCODES[1]) <==> (SOver(pp)) && !(o.Refused? && o.code in SCODES[..1]);
  assert (o.Refused? && o.code == SCODES[2]) <==> (ST(pp, U("total_active_balance_gwei")) == 0) && !(o.Refused? && o.code in SCODES[..2]);
  assert (o.Refused? && o.code == SCODES[3]) <==> (!(ST(pp, U("withdrawal_credential_prefix")) in {0, 1, 2})) && !(o.Refused? && o.code in SCODES[..3]);
  assert (o.Refused? && o.code == SCODES[4]) <==> ((SHas(pp, U("exit")) && SX(pp, U("exit"), U("exit_balance_gwei")) > SMaxEb(ST(pp, U("withdrawal_credential_prefix")))) || (SHas(pp, U("consolidation")) && SX(pp, U("consolidation"), U("consolidation_balance_gwei")) > SMaxEb(ST(pp, U("withdrawal_credential_prefix"))))) && !(o.Refused? && o.code in SCODES[..4]);
  assert (o.Refused? && o.code == SCODES[5]) <==> ((SHas(pp, U("exit")) && SX(pp, U("exit"), U("exit_balance_gwei")) % 1000000000 != 0) || (SHas(pp, U("consolidation")) && SX(pp, U("consolidation"), U("consolidation_balance_gwei")) % 1000000000 != 0)) && !(o.Refused? && o.code in SCODES[..5]);
  assert (o.Refused? && o.code == SCODES[6]) <==> (SHas(pp, U("sweep")) && SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) >= 16) && !(o.Refused? && o.code in SCODES[..6]);
  assert (o.Refused? && o.code == SCODES[7]) <==> (SHas(pp, U("sweep")) && (SX(pp, U("sweep"), U("validator_count")) == 0 || SX(pp, U("sweep"), U("target_validator_index")) >= SX(pp, U("sweep"), U("validator_count")) || SX(pp, U("sweep"), U("next_withdrawal_validator_index")) >= SX(pp, U("sweep"), U("validator_count")))) && !(o.Refused? && o.code in SCODES[..7]);
  assert (o.Refused? && o.code == SCODES[8]) <==> (SHas(pp, U("activation")) && SX(pp, U("activation"), U("pending_deposit_count_ahead")) == 0 && SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) > 0) && !(o.Refused? && o.code in SCODES[..8]);
  assert (o.Refused? && o.code == SCODES[9]) <==> (SHas(pp, U("consolidation")) && ST(pp, U("total_active_balance_gwei")) / 65536 < 257000000000) && !(o.Refused? && o.code in SCODES[..9]);
  assert (o.Refused? && o.code == SCODES[10]) <==> (SHas(pp, U("sweep")) && SX(pp, U("sweep"), U("withdrawable_count_ahead")) > SDist(SX(pp, U("sweep"), U("target_validator_index")), SX(pp, U("sweep"), U("next_withdrawal_validator_index")), SX(pp, U("sweep"), U("validator_count")))) && !(o.Refused? && o.code in SCODES[..10]);
  assert o.Valid? ==> o.bal % 1000000000 == 0 && o.bal <= SMax(ST(pp, U("total_active_balance_gwei")) / 65536, 128000000000) < o.bal + 1000000000;
  assert o.Valid? ==> o.act == (if o.bal < 256000000000 then o.bal else 256000000000) && o.act + o.cons == o.bal && (o.atCap <==> o.act == 256000000000);
  assert o.Valid? ==> (o.exit.AQ? <==> SHas(pp, U("exit"))) && (o.consQ.AQ? <==> SHas(pp, U("consolidation"))) && (o.actv.AA? <==> SHas(pp, U("activation"))) && (o.sweep.ASw? <==> SHas(pp, U("sweep")));
  assert o.Valid? && o.exit.AQ? ==> var st := SMax(SX(pp, U("exit"), U("state_earliest_exit_epoch")), ST(pp, U("current_epoch")) + 5); var c0 := if SX(pp, U("exit"), U("state_earliest_exit_epoch")) < st then o.act else SX(pp, U("exit"), U("state_exit_balance_to_consume_gwei")); o.exit.epoch >= st && o.exit.rem == c0 + (o.exit.epoch - st) * o.act - SX(pp, U("exit"), U("exit_balance_gwei")) && o.exit.rem >= 0 && (o.exit.epoch == st || o.exit.rem < o.act);
  assert o.Valid? ==> o.wd == (if o.exit.AQ? then I(o.exit.epoch + 256) else NoI);
  assert o.Valid? && o.consQ.AQ? ==> var st := SMax(SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")), ST(pp, U("current_epoch")) + 5); var c0 := if SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")) < st then o.cons else SX(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")); o.consQ.epoch >= st && o.consQ.rem == c0 + (o.consQ.epoch - st) * o.cons - SX(pp, U("consolidation"), U("consolidation_balance_gwei")) && o.consQ.rem >= 0 && (o.consQ.epoch == st || o.consQ.rem < o.cons);
  assert o.Valid? && o.actv.AA? ==> var k := o.actv.applied - ST(pp, U("current_epoch")) + 1; var need := SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) + SX(pp, U("activation"), U("deposit_amount_gwei")) - SX(pp, U("activation"), U("deposit_balance_to_consume_gwei")); var c := SX(pp, U("activation"), U("pending_deposit_count_ahead")); k >= 1 && k * o.act >= need && k * 16 >= c + 1 && ((k - 1) * o.act < need || (k - 1) * 16 < c + 1);
  assert o.Valid? && o.actv.AA? ==> o.actv.activation == o.actv.applied + 7 + SX(pp, U("activation"), U("finality_lag_epochs")) && o.actv.wait == o.actv.activation - ST(pp, U("current_epoch")) && (o.actv.lb <==> SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) * 16 < o.act * SX(pp, U("activation"), U("pending_deposit_count_ahead")));
  assert o.Valid? && o.sweep.ASw? ==> var d := SDist(SX(pp, U("sweep"), U("target_validator_index")), SX(pp, U("sweep"), U("next_withdrawal_validator_index")), SX(pp, U("sweep"), U("validator_count"))); var p := 16 - SX(pp, U("sweep"), U("prior_withdrawals_per_slot")); var w := SX(pp, U("sweep"), U("withdrawable_count_ahead")); o.sweep.slots * 16384 > d && o.sweep.slots * p >= w + 1 && ((o.sweep.slots - 1) * 16384 <= d || (o.sweep.slots - 1) * p < w + 1);
  assert o.Valid? && o.sweep.ASw? ==> (o.sweep.lb <==> SX(pp, U("sweep"), U("withdrawable_count_ahead")) != 0 || SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) != 0) && (o.sweep.cred <==> ST(pp, U("withdrawal_credential_prefix")) != 0);
  assert o.Valid? ==> var g := SHas(pp, U("seconds_per_slot")); var s := ST(pp, U("seconds_per_slot")); var c := ST(pp, U("current_epoch")); o.sExit == (if g && o.exit.AQ? then I((o.exit.epoch - c) * 32 * s) else NoI) && o.sWd == (if g && o.wd.I? then I((o.wd.n - c) * 32 * s) else NoI) && o.sCons == (if g && o.consQ.AQ? then I((o.consQ.epoch - c) * 32 * s) else NoI);
  assert o.Valid? ==> var g := SHas(pp, U("seconds_per_slot")); var s := ST(pp, U("seconds_per_slot")); var c := ST(pp, U("current_epoch")); o.sAct == (if g && o.actv.AA? then I((o.actv.activation - c) * 32 * s) else NoI) && o.sSweep == (if g && o.sweep.ASw? then I(o.sweep.slots * s) else NoI);
}

// ---- Specification helpers, written apart from the model's functions ----

const SCODES: seq<seq<int>> := [U("NON_NEGATIVE_INTEGER_INPUTS"), U("UINT64_RANGE"), U("TOTAL_ACTIVE_BALANCE_ZERO"), U("UNKNOWN_WITHDRAWAL_PREFIX"),
  U("EFFECTIVE_BALANCE_EXCEEDS_MAXEB"), U("EFFECTIVE_BALANCE_NOT_INCREMENT_MULTIPLE"), U("PRIOR_WITHDRAWALS_OUT_OF_RANGE"), U("TARGET_INDEX_OUT_OF_RANGE"),
  U("DEPOSIT_COUNT_BALANCE_MISMATCH"), U("CONSOLIDATION_CHURN_ZERO"), U("WITHDRAWABLE_AHEAD_EXCEEDS_DISTANCE")]
const SU64: int := 0x1_0000_0000_0000_0000 - 1
const SEXK: seq<seq<int>> := [U("state_earliest_exit_epoch"), U("state_exit_balance_to_consume_gwei"), U("exit_balance_gwei")]
const SCOK: seq<seq<int>> := [U("state_earliest_consolidation_epoch"), U("state_consolidation_balance_to_consume_gwei"), U("consolidation_balance_gwei")]
const SACK: seq<seq<int>> := [U("deposit_balance_to_consume_gwei"), U("pending_deposit_balance_ahead_gwei"), U("pending_deposit_count_ahead"), U("deposit_amount_gwei"), U("finality_lag_epochs")]
const SSWK: seq<seq<int>> := [U("validator_count"), U("next_withdrawal_validator_index"), U("target_validator_index"), U("withdrawable_count_ahead"), U("prior_withdrawals_per_slot")]

// The member named key of an object value (the first one), else none.
opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if ps == [] then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
opaque function SF(o: Opt, key: seq<int>): Opt { if o.Some? && o.v.JObj? then SFind(o.v.o, key) else None }
// Missing or null.
opaque predicate SGone(v: Opt) { v == None || v == Some(JNull) }
// A non-negative safe integer number, or a non-empty text of the digits 0 to 9.
opaque predicate SNat(v: Opt) {
  v.Some? && ((v.v.JNum? && v.v.r == v.v.r.Floor as real && 0 <= v.v.r.Floor <= 0x1F_FFFF_FFFF_FFFF)
           || (v.v.JStr? && |v.v.s| > 0 && forall c :: c in v.v.s ==> 48 <= c <= 57))
}
opaque function SPow10(k: nat): int { if k == 0 then 1 else 10 * SPow10(k - 1) }
// Base-10 value of a digit text, read from the left.
opaque function SDigits(s: seq<int>): int decreases |s| { if s == [] then 0 else (s[0] - 48) * SPow10(|s| - 1) + SDigits(s[1..]) }
opaque function SVal(v: Opt): int { if v.Some? && v.v.JNum? then v.v.r.Floor else if v.Some? && v.v.JStr? then SDigits(v.v.s) else 0 }
function ST(pp: Opt, k: seq<int>): int { SVal(SF(pp, k)) }
function SX(pp: Opt, s: seq<int>, k: seq<int>): int { SVal(SF(SF(pp, s), k)) }
predicate SHas(pp: Opt, s: seq<int>) { !SGone(SF(pp, s)) }
// A section is missing or null, or every one of its named fields is an integer.
opaque predicate SSecOk(pp: Opt, s: seq<int>, ks: seq<seq<int>>) { SGone(SF(pp, s)) || forall k :: k in ks ==> SNat(SF(SF(pp, s), k)) }
opaque predicate SWF(pp: Opt) {
  SNat(SF(pp, U("total_active_balance_gwei"))) && SNat(SF(pp, U("current_epoch"))) && SNat(SF(pp, U("withdrawal_credential_prefix")))
  && (SGone(SF(pp, U("seconds_per_slot"))) || SNat(SF(pp, U("seconds_per_slot"))))
  && SSecOk(pp, U("exit"), SEXK) && SSecOk(pp, U("consolidation"), SCOK) && SSecOk(pp, U("activation"), SACK) && SSecOk(pp, U("sweep"), SSWK)
}
opaque predicate SSecOver(pp: Opt, s: seq<int>, ks: seq<seq<int>>) { SHas(pp, s) && exists k :: k in ks && SX(pp, s, k) > SU64 }
// Some value checked against the uint64 range is above it (the withdrawal prefix is not one of them).
opaque predicate SOver(pp: Opt) {
  ST(pp, U("total_active_balance_gwei")) > SU64 || ST(pp, U("current_epoch")) > SU64 || (SHas(pp, U("seconds_per_slot")) && ST(pp, U("seconds_per_slot")) > SU64)
  || SSecOver(pp, U("exit"), SEXK) || SSecOver(pp, U("consolidation"), SCOK) || SSecOver(pp, U("activation"), SACK) || SSecOver(pp, U("sweep"), SSWK)
}
opaque function SMaxEb(p: int): int { (if p == 2 then 2048 else 32) * 1000000000 }
opaque function SMax(a: int, b: int): int { if a < b then b else a }
// Validators from next to target going round the ring of n.
opaque function SDist(t: int, nx: int, n: int): int { if n == 0 then 0 else (t - nx) % n }

// ---- The clauses, proved about the opaque Compute in groups ----

lemma HCodesA(pp: Opt)
  ensures var o := Compute(pp); o.issues == (if o.Refused? then [o.code] else [])
  ensures var o := Compute(pp); o.Refused? ==> o.code in SCODES
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[0]) <==> !SWF(pp)
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[1]) <==> (SOver(pp)) && !(o.Refused? && o.code in SCODES[..1])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[2]) <==> (ST(pp, U("total_active_balance_gwei")) == 0) && !(o.Refused? && o.code in SCODES[..2])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[3]) <==> (!(ST(pp, U("withdrawal_credential_prefix")) in {0, 1, 2})) && !(o.Refused? && o.code in SCODES[..3])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[4]) <==> ((SHas(pp, U("exit")) && SX(pp, U("exit"), U("exit_balance_gwei")) > SMaxEb(ST(pp, U("withdrawal_credential_prefix")))) || (SHas(pp, U("consolidation")) && SX(pp, U("consolidation"), U("consolidation_balance_gwei")) > SMaxEb(ST(pp, U("withdrawal_credential_prefix"))))) && !(o.Refused? && o.code in SCODES[..4])
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp); Distinct();
  assert CODES == SCODES;
  if FirstFail(x) == -1 { ValidIsValid(x); }
  if x.wf { OverEq(pp); BalProps(x); reveal SMaxEb(), SDist(); if x.swH && x.n > 0 { ModShift(x.tg - x.nx, x.n); } }
}

lemma HCodesB(pp: Opt)
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[5]) <==> ((SHas(pp, U("exit")) && SX(pp, U("exit"), U("exit_balance_gwei")) % 1000000000 != 0) || (SHas(pp, U("consolidation")) && SX(pp, U("consolidation"), U("consolidation_balance_gwei")) % 1000000000 != 0)) && !(o.Refused? && o.code in SCODES[..5])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[6]) <==> (SHas(pp, U("sweep")) && SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) >= 16) && !(o.Refused? && o.code in SCODES[..6])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[7]) <==> (SHas(pp, U("sweep")) && (SX(pp, U("sweep"), U("validator_count")) == 0 || SX(pp, U("sweep"), U("target_validator_index")) >= SX(pp, U("sweep"), U("validator_count")) || SX(pp, U("sweep"), U("next_withdrawal_validator_index")) >= SX(pp, U("sweep"), U("validator_count")))) && !(o.Refused? && o.code in SCODES[..7])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[8]) <==> (SHas(pp, U("activation")) && SX(pp, U("activation"), U("pending_deposit_count_ahead")) == 0 && SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) > 0) && !(o.Refused? && o.code in SCODES[..8])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[9]) <==> (SHas(pp, U("consolidation")) && ST(pp, U("total_active_balance_gwei")) / 65536 < 257000000000) && !(o.Refused? && o.code in SCODES[..9])
  ensures var o := Compute(pp); (o.Refused? && o.code == SCODES[10]) <==> (SHas(pp, U("sweep")) && SX(pp, U("sweep"), U("withdrawable_count_ahead")) > SDist(SX(pp, U("sweep"), U("target_validator_index")), SX(pp, U("sweep"), U("next_withdrawal_validator_index")), SX(pp, U("sweep"), U("validator_count")))) && !(o.Refused? && o.code in SCODES[..10])
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp); Distinct();
  assert CODES == SCODES;
  if FirstFail(x) == -1 { ValidIsValid(x); }
  if x.wf { OverEq(pp); BalProps(x); reveal SMaxEb(), SDist(); if x.swH && x.n > 0 { ModShift(x.tg - x.nx, x.n); } }
}

lemma HChurn(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> o.bal % 1000000000 == 0 && o.bal <= SMax(ST(pp, U("total_active_balance_gwei")) / 65536, 128000000000) < o.bal + 1000000000
  ensures var o := Compute(pp); o.Valid? ==> o.act == (if o.bal < 256000000000 then o.bal else 256000000000) && o.act + o.cons == o.bal && (o.atCap <==> o.act == 256000000000)
  ensures var o := Compute(pp); o.Valid? ==> (o.exit.AQ? <==> SHas(pp, U("exit"))) && (o.consQ.AQ? <==> SHas(pp, U("consolidation"))) && (o.actv.AA? <==> SHas(pp, U("activation"))) && (o.sweep.ASw? <==> SHas(pp, U("sweep")))
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp);
  if FirstFail(x) == -1 { reveal ValidOut(); BalProps(x); }
}

lemma HQueue(pp: Opt)
  ensures var o := Compute(pp); o.Valid? && o.exit.AQ? ==> var st := SMax(SX(pp, U("exit"), U("state_earliest_exit_epoch")), ST(pp, U("current_epoch")) + 5); var c0 := if SX(pp, U("exit"), U("state_earliest_exit_epoch")) < st then o.act else SX(pp, U("exit"), U("state_exit_balance_to_consume_gwei")); o.exit.epoch >= st && o.exit.rem == c0 + (o.exit.epoch - st) * o.act - SX(pp, U("exit"), U("exit_balance_gwei")) && o.exit.rem >= 0 && (o.exit.epoch == st || o.exit.rem < o.act)
  ensures var o := Compute(pp); o.Valid? ==> o.wd == (if o.exit.AQ? then I(o.exit.epoch + 256) else NoI)
  ensures var o := Compute(pp); o.Valid? && o.consQ.AQ? ==> var st := SMax(SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")), ST(pp, U("current_epoch")) + 5); var c0 := if SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")) < st then o.cons else SX(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")); o.consQ.epoch >= st && o.consQ.rem == c0 + (o.consQ.epoch - st) * o.cons - SX(pp, U("consolidation"), U("consolidation_balance_gwei")) && o.consQ.rem >= 0 && (o.consQ.epoch == st || o.consQ.rem < o.cons)
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp);
  if FirstFail(x) == -1 {
    reveal ValidOut(); BalProps(x);
    if x.exH { QueueProps(x.se, x.tc, x.eb, x.cur, ActExit(x)); }
    if x.coH { QueueProps(x.cse, x.ctc, x.cb, x.cur, ConsChurn(x)); }
  }
}

lemma HAct(pp: Opt)
  ensures var o := Compute(pp); o.Valid? && o.actv.AA? ==> var k := o.actv.applied - ST(pp, U("current_epoch")) + 1; var need := SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) + SX(pp, U("activation"), U("deposit_amount_gwei")) - SX(pp, U("activation"), U("deposit_balance_to_consume_gwei")); var c := SX(pp, U("activation"), U("pending_deposit_count_ahead")); k >= 1 && k * o.act >= need && k * 16 >= c + 1 && ((k - 1) * o.act < need || (k - 1) * 16 < c + 1)
  ensures var o := Compute(pp); o.Valid? && o.actv.AA? ==> o.actv.activation == o.actv.applied + 7 + SX(pp, U("activation"), U("finality_lag_epochs")) && o.actv.wait == o.actv.activation - ST(pp, U("current_epoch")) && (o.actv.lb <==> SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) * 16 < o.act * SX(pp, U("activation"), U("pending_deposit_count_ahead")))
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp);
  if FirstFail(x) == -1 { reveal ValidOut(); BalProps(x); if x.acH { ActProps(x, ActExit(x)); } }
}

lemma HSweep(pp: Opt)
  ensures var o := Compute(pp); o.Valid? && o.sweep.ASw? ==> var d := SDist(SX(pp, U("sweep"), U("target_validator_index")), SX(pp, U("sweep"), U("next_withdrawal_validator_index")), SX(pp, U("sweep"), U("validator_count"))); var p := 16 - SX(pp, U("sweep"), U("prior_withdrawals_per_slot")); var w := SX(pp, U("sweep"), U("withdrawable_count_ahead")); o.sweep.slots * 16384 > d && o.sweep.slots * p >= w + 1 && ((o.sweep.slots - 1) * 16384 <= d || (o.sweep.slots - 1) * p < w + 1)
  ensures var o := Compute(pp); o.Valid? && o.sweep.ASw? ==> (o.sweep.lb <==> SX(pp, U("sweep"), U("withdrawable_count_ahead")) != 0 || SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) != 0) && (o.sweep.cred <==> ST(pp, U("withdrawal_credential_prefix")) != 0)
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp);
  if FirstFail(x) == -1 { reveal ValidOut(); if x.swH { SweepProps(x); } }
}

lemma HSecs(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> var g := SHas(pp, U("seconds_per_slot")); var s := ST(pp, U("seconds_per_slot")); var c := ST(pp, U("current_epoch")); o.sExit == (if g && o.exit.AQ? then I((o.exit.epoch - c) * 32 * s) else NoI) && o.sWd == (if g && o.wd.I? then I((o.wd.n - c) * 32 * s) else NoI) && o.sCons == (if g && o.consQ.AQ? then I((o.consQ.epoch - c) * 32 * s) else NoI)
  ensures var o := Compute(pp); o.Valid? ==> var g := SHas(pp, U("seconds_per_slot")); var s := ST(pp, U("seconds_per_slot")); var c := ST(pp, U("current_epoch")); o.sAct == (if g && o.actv.AA? then I((o.actv.activation - c) * 32 * s) else NoI) && o.sSweep == (if g && o.sweep.ASw? then I(o.sweep.slots * s) else NoI)
{
  reveal Compute();
  var x := Read(pp);
  WfEq(pp); ReadAll(pp);
  if FirstFail(x) == -1 { reveal ValidOut(); BalProps(x); }
}


// ---- Proofs ----

lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures Find(ps, key) == SFind(ps, key) decreases |ps| {
  reveal SFind();
  if |ps| > 0 { FindEq(ps[1..], key); }
}
lemma GetEq(o: Opt, key: seq<int>) ensures Get(o, key) == SF(o, key) {
  reveal SF();
  if o.Some? && o.v.JObj? { FindEq(o.v.o, key); }
}
lemma DigitsSnoc(s: seq<int>, c: int) ensures SDigits(s + [c]) == SDigits(s) * 10 + (c - 48) decreases |s| {
  reveal SDigits(), SPow10();
  if s == [] {
    assert [c][1..] == [];
    assert SDigits([c]) == (c - 48) * SPow10(0) + SDigits([]);
  } else {
    assert (s + [c])[0] == s[0];
    assert (s + [c])[1..] == s[1..] + [c];
    DigitsSnoc(s[1..], c);
    var a := s[0] - 48;
    var p := SPow10(|s| - 1);
    assert SPow10(|s|) == 10 * p;
    assert SDigits(s + [c]) == a * SPow10(|s|) + SDigits(s[1..] + [c]);
    assert a * (10 * p) == (a * p) * 10;
    assert SDigits(s) == a * p + SDigits(s[1..]);
  }
}
lemma DigitsEq(s: seq<int>) ensures DVal(s) == SDigits(s) decreases |s| {
  if s == [] { reveal SDigits(); }
  else {
    var t := s[..|s| - 1];
    DigitsEq(t);
    DigitsSnoc(t, s[|s| - 1]);
    assert t + [s[|s| - 1]] == s;
  }
}
lemma DValNonneg(s: seq<int>) requires forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 ensures DVal(s) >= 0 decreases |s| {
  if s != [] { DValNonneg(s[..|s| - 1]); }
}
lemma ToBigEq(v: Opt) ensures (ToBig(v).I? <==> SNat(v)) && (ToBig(v).I? ==> ToBig(v).n == SVal(v) && ToBig(v).n >= 0) {
  reveal SNat(), SVal();
  if v.Some? && v.v.JStr? {
    DigitsEq(v.v.s);
    if IsDigitText(v.v.s) { DValNonneg(v.v.s); }
    var t := v.v.s;
    if IsDigitText(t) { forall c | c in t ensures 48 <= c <= 57 { var i :| 0 <= i < |t| && t[i] == c; } }
    else if |t| > 0 { var i :| 0 <= i < |t| && !(48 <= t[i] <= 57); assert t[i] in t; }
  }
}
lemma GoneEq(v: Opt) ensures Absent(v) <==> SGone(v) { reveal SGone(); }
// Reading one field, and one field of a section.
lemma TopEq(pp: Opt, k: seq<int>) ensures var m := ToBig(Get(pp, k)); (m.I? <==> SNat(SF(pp, k))) && (m.I? ==> NV(m) == ST(pp, k) && NV(m) >= 0) {
  GetEq(pp, k); ToBigEq(Get(pp, k));
}
lemma SubEq(pp: Opt, s: seq<int>, k: seq<int>) ensures var m := ToBig(Get(Get(pp, s), k)); (m.I? <==> SNat(SF(SF(pp, s), k))) && (m.I? ==> NV(m) == SX(pp, s, k) && NV(m) >= 0) {
  GetEq(pp, s); GetEq(Get(pp, s), k); ToBigEq(Get(Get(pp, s), k));
}
lemma Has(pp: Opt, s: seq<int>) ensures !Absent(Get(pp, s)) <==> SHas(pp, s) { GetEq(pp, s); GoneEq(Get(pp, s)); }

lemma ReadTop(pp: Opt)
  ensures var x := Read(pp); x.spsGiven == SHas(pp, U("seconds_per_slot")) && x.exH == SHas(pp, U("exit")) && x.coH == SHas(pp, U("consolidation")) && x.acH == SHas(pp, U("activation")) && x.swH == SHas(pp, U("sweep"))
  ensures var x := Read(pp); x.wf ==> x.T == ST(pp, U("total_active_balance_gwei")) && x.cur == ST(pp, U("current_epoch")) && x.prefix == ST(pp, U("withdrawal_credential_prefix")) && x.T >= 0 && x.cur >= 0 && x.prefix >= 0
  ensures var x := Read(pp); x.wf && x.spsGiven ==> x.sps == ST(pp, U("seconds_per_slot")) && x.sps >= 0
{
  Has(pp, U("seconds_per_slot")); Has(pp, U("exit")); Has(pp, U("consolidation")); Has(pp, U("activation")); Has(pp, U("sweep"));
  TopEq(pp, U("total_active_balance_gwei")); TopEq(pp, U("current_epoch")); TopEq(pp, U("withdrawal_credential_prefix")); TopEq(pp, U("seconds_per_slot"));
}
lemma ReadEx(pp: Opt) ensures var x := Read(pp); x.wf && x.exH ==> x.se == SX(pp, U("exit"), U("state_earliest_exit_epoch")) && x.tc == SX(pp, U("exit"), U("state_exit_balance_to_consume_gwei")) && x.eb == SX(pp, U("exit"), U("exit_balance_gwei")) && x.se >= 0 && x.tc >= 0 && x.eb >= 0
{
  SubEq(pp, U("exit"), U("state_earliest_exit_epoch")); SubEq(pp, U("exit"), U("state_exit_balance_to_consume_gwei")); SubEq(pp, U("exit"), U("exit_balance_gwei")); Has(pp, U("exit"));
}
lemma ReadCo(pp: Opt) ensures var x := Read(pp); x.wf && x.coH ==> x.cse == SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")) && x.ctc == SX(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")) && x.cb == SX(pp, U("consolidation"), U("consolidation_balance_gwei")) && x.cse >= 0 && x.ctc >= 0 && x.cb >= 0
{
  SubEq(pp, U("consolidation"), U("state_earliest_consolidation_epoch")); SubEq(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")); SubEq(pp, U("consolidation"), U("consolidation_balance_gwei")); Has(pp, U("consolidation"));
}
lemma ReadAc(pp: Opt) ensures var x := Read(pp); x.wf && x.acH ==> x.carry == SX(pp, U("activation"), U("deposit_balance_to_consume_gwei")) && x.ahead == SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) && x.cnt == SX(pp, U("activation"), U("pending_deposit_count_ahead")) && x.amt == SX(pp, U("activation"), U("deposit_amount_gwei")) && x.lag == SX(pp, U("activation"), U("finality_lag_epochs")) && x.carry >= 0 && x.ahead >= 0 && x.cnt >= 0 && x.amt >= 0 && x.lag >= 0
{
  SubEq(pp, U("activation"), U("deposit_balance_to_consume_gwei")); SubEq(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")); SubEq(pp, U("activation"), U("pending_deposit_count_ahead"));
  SubEq(pp, U("activation"), U("deposit_amount_gwei")); SubEq(pp, U("activation"), U("finality_lag_epochs")); Has(pp, U("activation"));
}
lemma ReadSw(pp: Opt) ensures var x := Read(pp); x.wf && x.swH ==> x.n == SX(pp, U("sweep"), U("validator_count")) && x.nx == SX(pp, U("sweep"), U("next_withdrawal_validator_index")) && x.tg == SX(pp, U("sweep"), U("target_validator_index")) && x.wa == SX(pp, U("sweep"), U("withdrawable_count_ahead")) && x.prior == SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) && x.n >= 0 && x.nx >= 0 && x.tg >= 0 && x.wa >= 0 && x.prior >= 0
{
  SubEq(pp, U("sweep"), U("validator_count")); SubEq(pp, U("sweep"), U("next_withdrawal_validator_index")); SubEq(pp, U("sweep"), U("target_validator_index"));
  SubEq(pp, U("sweep"), U("withdrawable_count_ahead")); SubEq(pp, U("sweep"), U("prior_withdrawals_per_slot")); Has(pp, U("sweep"));
}
lemma ReadAll(pp: Opt)
  ensures var x := Read(pp); x.spsGiven == SHas(pp, U("seconds_per_slot")) && x.exH == SHas(pp, U("exit")) && x.coH == SHas(pp, U("consolidation")) && x.acH == SHas(pp, U("activation")) && x.swH == SHas(pp, U("sweep"))
  ensures var x := Read(pp); x.wf ==> x.T == ST(pp, U("total_active_balance_gwei")) && x.cur == ST(pp, U("current_epoch")) && x.prefix == ST(pp, U("withdrawal_credential_prefix")) && x.T >= 0 && x.cur >= 0 && x.prefix >= 0
  ensures var x := Read(pp); x.wf && x.spsGiven ==> x.sps == ST(pp, U("seconds_per_slot")) && x.sps >= 0
  ensures var x := Read(pp); x.wf && x.exH ==> x.se == SX(pp, U("exit"), U("state_earliest_exit_epoch")) && x.tc == SX(pp, U("exit"), U("state_exit_balance_to_consume_gwei")) && x.eb == SX(pp, U("exit"), U("exit_balance_gwei")) && x.se >= 0 && x.tc >= 0 && x.eb >= 0
  ensures var x := Read(pp); x.wf && x.coH ==> x.cse == SX(pp, U("consolidation"), U("state_earliest_consolidation_epoch")) && x.ctc == SX(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")) && x.cb == SX(pp, U("consolidation"), U("consolidation_balance_gwei")) && x.cse >= 0 && x.ctc >= 0 && x.cb >= 0
  ensures var x := Read(pp); x.wf && x.acH ==> x.carry == SX(pp, U("activation"), U("deposit_balance_to_consume_gwei")) && x.ahead == SX(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")) && x.cnt == SX(pp, U("activation"), U("pending_deposit_count_ahead")) && x.amt == SX(pp, U("activation"), U("deposit_amount_gwei")) && x.lag == SX(pp, U("activation"), U("finality_lag_epochs")) && x.carry >= 0 && x.ahead >= 0 && x.cnt >= 0 && x.amt >= 0 && x.lag >= 0
  ensures var x := Read(pp); x.wf && x.swH ==> x.n == SX(pp, U("sweep"), U("validator_count")) && x.nx == SX(pp, U("sweep"), U("next_withdrawal_validator_index")) && x.tg == SX(pp, U("sweep"), U("target_validator_index")) && x.wa == SX(pp, U("sweep"), U("withdrawable_count_ahead")) && x.prior == SX(pp, U("sweep"), U("prior_withdrawals_per_slot")) && x.n >= 0 && x.nx >= 0 && x.tg >= 0 && x.wa >= 0 && x.prior >= 0
{ ReadTop(pp); ReadEx(pp); ReadCo(pp); ReadAc(pp); ReadSw(pp); }

// Well-formedness and the range check, said in the specification's terms.
lemma WfEq(pp: Opt) ensures Read(pp).wf == SWF(pp) {
  reveal SWF(), SSecOk();
  Has(pp, U("seconds_per_slot")); Has(pp, U("exit")); Has(pp, U("consolidation")); Has(pp, U("activation")); Has(pp, U("sweep")); reveal SGone();
  TopEq(pp, U("total_active_balance_gwei")); TopEq(pp, U("current_epoch")); TopEq(pp, U("withdrawal_credential_prefix")); TopEq(pp, U("seconds_per_slot"));
  GoneEq(Get(pp, U("seconds_per_slot"))); GetEq(pp, U("seconds_per_slot"));
  SubEq(pp, U("exit"), U("state_earliest_exit_epoch")); SubEq(pp, U("exit"), U("state_exit_balance_to_consume_gwei")); SubEq(pp, U("exit"), U("exit_balance_gwei"));
  SubEq(pp, U("consolidation"), U("state_earliest_consolidation_epoch")); SubEq(pp, U("consolidation"), U("state_consolidation_balance_to_consume_gwei")); SubEq(pp, U("consolidation"), U("consolidation_balance_gwei"));
  SubEq(pp, U("activation"), U("deposit_balance_to_consume_gwei")); SubEq(pp, U("activation"), U("pending_deposit_balance_ahead_gwei")); SubEq(pp, U("activation"), U("pending_deposit_count_ahead"));
  SubEq(pp, U("activation"), U("deposit_amount_gwei")); SubEq(pp, U("activation"), U("finality_lag_epochs"));
  SubEq(pp, U("sweep"), U("validator_count")); SubEq(pp, U("sweep"), U("next_withdrawal_validator_index")); SubEq(pp, U("sweep"), U("target_validator_index"));
  SubEq(pp, U("sweep"), U("withdrawable_count_ahead")); SubEq(pp, U("sweep"), U("prior_withdrawals_per_slot"));
}
lemma OverEq(pp: Opt) requires Read(pp).wf ensures Over(Read(pp)) == SOver(pp) {
  reveal SOver(), SSecOver();
  ReadAll(pp);
}

lemma Distinct() ensures forall i, j :: 0 <= i < j < |SCODES| ==> SCODES[i] != SCODES[j] {
  assert |SCODES[0]| == 27 && SCODES[0][0] == 78 && SCODES[0][1] == 79;
  assert |SCODES[1]| == 12 && SCODES[1][0] == 85 && SCODES[1][1] == 73;
  assert |SCODES[2]| == 25 && SCODES[2][0] == 84 && SCODES[2][1] == 79;
  assert |SCODES[3]| == 25 && SCODES[3][0] == 85 && SCODES[3][1] == 78;
  assert |SCODES[4]| == 31 && SCODES[4][0] == 69 && SCODES[4][1] == 70;
  assert |SCODES[5]| == 40 && SCODES[5][0] == 69 && SCODES[5][1] == 70;
  assert |SCODES[6]| == 30 && SCODES[6][0] == 80 && SCODES[6][1] == 82;
  assert |SCODES[7]| == 25 && SCODES[7][0] == 84 && SCODES[7][1] == 65;
  assert |SCODES[8]| == 30 && SCODES[8][0] == 68 && SCODES[8][1] == 69;
  assert |SCODES[9]| == 24 && SCODES[9][0] == 67 && SCODES[9][1] == 79;
  assert |SCODES[10]| == 35 && SCODES[10][0] == 87 && SCODES[10][1] == 73;
}

lemma BalProps(x: In) requires x.T >= 0
  ensures Bal(x) % 1000000000 == 0 && Bal(x) <= SMax(x.T / 65536, 128000000000) < Bal(x) + 1000000000 && Bal(x) >= 128000000000
  ensures ConsChurn(x) == 0 <==> x.T / 65536 < 257000000000
{
  reveal SMax();
  var b := if x.T / 65536 < MIN_CHURN then MIN_CHURN else x.T / 65536;
  var q := b / INC;
  assert b == q * INC + b % INC;
  assert Bal(x) == q * INC;
  assert q >= 128;
}

lemma CeilProps(a: int, b: int) requires a >= 1 && b > 0 ensures var c := CeilDiv(a, b); c >= 1 && c * b >= a && (c - 1) * b < a {
  var m := a + b - 1;
  var c := m / b;
  assert m == c * b + m % b && 0 <= m % b < b;
  assert c * b > m - b;
  assert (c - 1) * b == c * b - b;
  if c < 1 { assert c * b <= 0 by { MulMono(c, 0, b); } }
}
lemma MulMono(a: int, b: int, c: int) requires a <= b && c >= 0 ensures a * c <= b * c {
  assert b * c - a * c == (b - a) * c;
}

lemma QueueProps(se: int, tc: int, bal: int, cur: int, churn: int) requires churn > 0 && bal >= 0
  ensures var q := Queue(se, tc, bal, cur, churn); var st := SMax(se, cur + 5); var c0 := if se < st then churn else tc;
    q.AQ? && q.epoch >= st && q.rem == c0 + (q.epoch - st) * churn - bal && q.rem >= 0 && (q.epoch == st || q.rem < churn)
{
  reveal SMax();
  var st := SMax(se, cur + 5);
  var c0 := if se < st then churn else tc;
  if bal > c0 {
    var a := bal - c0 - 1;
    var qq := a / churn;
    assert a == qq * churn + a % churn && 0 <= a % churn < churn;
    assert (qq + 1) * churn == qq * churn + churn;
    assert qq >= 0 by { if qq < 0 { MulMono(qq, -1, churn); } }
  }
}

lemma ActProps(x: In, act: int) requires act > 0 && x.cnt >= 0
  ensures var r := Activation(x, act); var k := r.applied - x.cur + 1; var need := x.ahead + x.amt - x.carry;
    r.AA? && k >= 1 && k * act >= need && k * 16 >= x.cnt + 1 && ((k - 1) * act < need || (k - 1) * 16 < x.cnt + 1)
    && r.activation == r.applied + 7 + x.lag && r.wait == r.activation - x.cur && (r.lb <==> x.ahead * 16 < act * x.cnt)
{
  var need := x.ahead + x.amt;
  var k1 := if need > x.carry then CeilDiv(need - x.carry, act) else 1;
  var kc := CeilDiv(x.cnt + 1, 16);
  CeilProps(x.cnt + 1, 16);
  if need > x.carry { CeilProps(need - x.carry, act); }
  var k := if kc > k1 then kc else k1;
  MulMono(k1, k, act);
  assert k1 * act >= need - x.carry;
}

lemma SweepProps(x: In) requires x.n > 0 && 0 <= x.prior < 16 && x.wa >= 0
  ensures var r := Sweep(x); var d := SDist(x.tg, x.nx, x.n); var p := 16 - x.prior;
    r.ASw? && r.slots * 16384 > d && r.slots * p >= x.wa + 1 && ((r.slots - 1) * 16384 <= d || (r.slots - 1) * p < x.wa + 1)
    && (r.lb <==> x.wa != 0 || x.prior != 0) && (r.cred <==> x.prefix != 0)
{
  reveal SDist();
  var dist := (x.tg - x.nx + x.n) % x.n;
  ModShift(x.tg - x.nx, x.n);
  var byScan := dist / 16384 + 1;
  var p := 16 - x.prior;
  var byPayload := CeilDiv(x.wa + 1, p);
  CeilProps(x.wa + 1, p);
  var s := if byScan > byPayload then byScan else byPayload;
  MulMono(byPayload, s, p);
}
lemma ModShift(a: int, n: int) requires n > 0 ensures (a + n) % n == a % n {
  var q, r := a / n, a % n;
  var q2, r2 := (a + n) / n, (a + n) % n;
  assert a == q * n + r && 0 <= r < n;
  assert a + n == q2 * n + r2 && 0 <= r2 < n;
  var d := q2 - q - 1;
  assert d * n == r - r2 by { assert d * n == q2 * n - q * n - n; }
  if d >= 1 { MulMono(1, d, n); }
  if d <= -1 { MulMono(d, -1, n); }
  assert d == 0;
}
lemma ValidIsValid(x: In) requires FirstFail(x) == -1 ensures ValidOut(x).Valid? && ValidOut(x).issues == [] { reveal ValidOut(); }

// ---- Witnesses ----

// A 2,048 ETH exit at the cap churn of 256 ETH, from a queue behind the lookahead: a fresh epoch's allowance
// at current + 5, then 7 more epochs, consuming the balance exactly.
lemma WitnessQueue() ensures Queue(400000, 0, 2048000000000, 400000, 256000000000) == AQ(400012, 0) {
  assert (2048000000000 - 256000000000 - 1) / 256000000000 == 6;
}

// The consolidation churn is zero exactly below 257 ETH of balance churn: one gwei of total balance decides it.
lemma WitnessConsolidationChurn(x: In, y: In) requires x.T == 257000000000 * 65536 - 1 && y.T == 257000000000 * 65536
  ensures ConsChurn(x) == 0 && ConsChurn(y) == 1000000000
{
  assert x.T / 65536 == 256999999999;
  assert y.T / 65536 == 257000000000;
}

// A digit text with leading zeros reads as its value; the number 2^53 is not a safe integer and is refused.
lemma WitnessRead() ensures ToBig(Some(JStr(U("007")))) == I(7) && ToBig(Some(JNum(9007199254740992.0))) == NoI && ToBig(Some(JStr(U("")))) == NoI {
  assert U("007") == [48, 48, 55];
  assert DVal([48, 48, 55]) == 7 by { assert [48, 48, 55][..2] == [48, 48]; assert [48, 48][..1] == [48]; assert [48][..0] == []; }
}
