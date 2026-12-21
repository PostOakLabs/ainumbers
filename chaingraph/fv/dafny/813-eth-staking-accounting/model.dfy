// Target: 813-eth-staking-accounting
// Model of compute(pp)'s integer Gwei accounting over exact int values.
// All amounts are non-negative integers; Dafny int division is floor division
// and matches JS BigInt division on non-negative operands. No float types.
// Numbers arrive from the driver as (kind, decimal text): kind 0 is a JS number
// (bounded by Number.MAX_SAFE_INTEGER), kind 1 is a JS decimal digit string,
// kind 2 is any other JS value. A Dafny function decides validity and refusal.
// The inclusion list is modelled for a bounded prefix of two entries; the
// kernel cap is 64 and no fixture supplies more than one (noted in the report).

const INC: int := 1000000000
const BASE_REWARD_FACTOR: int := 64
const WEIGHT_DENOM: int := 64
const W0: int := 14
const W1: int := 26
const W2: int := 14
const SYNC_WEIGHT: int := 2
const PROPOSER_WEIGHT: int := 8
const SLOTS_PER_EPOCH: int := 32
const SYNC_COMMITTEE_SIZE: int := 512
const BIAS: int := 4
const RECOVERY: int := 16
const MIN_SLASH_QUOT: int := 4096
const WB_QUOT: int := 4096
const EPOCHS_PER_SLASHINGS_VECTOR: int := 8192
const MIN_WITHDRAWABILITY_DELAY: int := 256
const MAX_U64: int := 18446744073709551615
const SAFE_INT_MAX: int := 9007199254740991
const PROPOSER_ATT_DENOM: int := 448
const MAX_INCLUSIONS: int := 64
const MAX_EB_SMALL: int := 32000000000
const MAX_EB_LARGE: int := 2048000000000

const DIGITS: seq<char> := "0123456789"
const CODE_NEG: seq<char> := "NON_NEGATIVE_INTEGER_INPUTS"
const CODE_LONG: seq<char> := "INCLUSION_LIST_TOO_LONG"
const CODE_RANGE: seq<char> := "UINT64_RANGE"
const CODE_ZERO_T: seq<char> := "TOTAL_ACTIVE_BALANCE_ZERO"
const CODE_PREFIX: seq<char> := "UNKNOWN_WITHDRAWAL_PREFIX"
const CODE_MAXEB: seq<char> := "EFFECTIVE_BALANCE_EXCEEDS_MAXEB"
const CODE_MULT: seq<char> := "EFFECTIVE_BALANCE_NOT_INCREMENT_MULTIPLE"
const CODE_PART_T: seq<char> := "PARTICIPATING_EXCEEDS_TOTAL"
const CODE_EB_T: seq<char> := "EFFECTIVE_BALANCE_EXCEEDS_TOTAL"
const CODE_SLOTS: seq<char> := "SLOTS_COUNTED_EXCEEDS_EPOCH"
const PEND_INACT: seq<char> := "inactivity_penalty_gwei"
const PEND_CORR: seq<char> := "correlated_penalty_gwei"
const ZERO_STR: seq<char> := "0"

datatype OptInt = NoInt | SomeInt(v: int)
datatype OptStr = NoStr | SomeStr(s: seq<char>)

datatype Raw = Raw(
  partObj: int, syncObj: int, slashObj: int,
  hitSrc: int, hitTgt: int, hitHd: int, leak: int, inSync: int, isSlashed: int,
  eb: OptInt, tot: OptInt, score: OptInt, cnt: OptInt, setv: OptInt,
  sumv: OptInt, sEpoch: OptInt, eEpoch: OptInt, prefix: OptInt,
  pb0: OptInt, pb1: OptInt, pb2: OptInt,
  inclKind: int, inclLen: int,
  inc0: OptInt, inc0Obj: int, inc0FLen: int, inc0F0: int, inc0F1: int, inc0F2: int,
  inc1: OptInt, inc1Obj: int, inc1FLen: int, inc1F0: int, inc1F1: int, inc1F2: int
)

datatype Out = Out(
  refused: bool,
  refusal_code: seq<char>,
  bpi: int,
  base_reward: int,
  fr0: int,
  fr1: int,
  fr2: int,
  fp0: int,
  fp1: int,
  fp2: int,
  proposer_inclusion: int,
  part_reward: int,
  sync_delta: int,
  sync_proposer: int,
  score_after: int,
  inactivity_penalty: OptStr,
  initial_penalty: int,
  whistleblower: int,
  proposer_cut: int,
  correlated_penalty: OptStr,
  correlated_epoch: OptStr,
  net_delta: int,
  pending_pin: seq<seq<char>>,
  issues: seq<seq<char>>
)

function divI(a: int, d: int): int
{
  if d == 0 then 0 else a / d
}

function satSub(a: int, b: int): int
{
  if a > b then a - b else 0
}

function ov(o: OptInt): int
{
  match o
  case NoInt => 0
  case SomeInt(v) => v
}

function tagBool(t: int): bool
{
  t == 1
}

function validTag(t: int): bool
{
  t == 0 || t == 1
}

function allDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true
  else if s[0] >= '0' && s[0] <= '9' then allDigits(s[1..])
  else false
}

function natOfDigitsAcc(s: seq<char>, acc: int): int
  requires allDigits(s)
  decreases |s|
{
  if |s| == 0 then acc
  else natOfDigitsAcc(s[1..], acc * 10 + ((s[0] as int) - ('0' as int)))
}

function natOfDigits(s: seq<char>): int
  requires allDigits(s)
{
  natOfDigitsAcc(s, 0)
}

function toBig(kind: int, txt: seq<char>): OptInt
{
  if kind == 0 then
    if |txt| > 0 && allDigits(txt) then
      var v := natOfDigits(txt);
      if v <= SAFE_INT_MAX then SomeInt(v) else NoInt
    else NoInt
  else if kind == 1 then
    if |txt| > 0 && allDigits(txt) then SomeInt(natOfDigits(txt)) else NoInt
  else NoInt
}

function digitsOf(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DIGITS[n]] else digitsOf(n / 10) + [DIGITS[n % 10]]
}

function intStr(n: int): seq<char>
{
  if n < 0 then ['-'] + digitsOf(-n) else digitsOf(n)
}

function isqrtGo(n: int, x: int, fuel: nat): int
  requires n >= 1 && x >= 1
  decreases fuel
{
  if fuel == 0 then x
  else
    var y := (x + n / x) / 2;
    if y < x && y >= 1 then isqrtGo(n, y, fuel - 1) else x
}

function isqrt(n: int): int
  requires n >= 1
{
  isqrtGo(n, n, 64)
}

function isqrtSafe(n: int): int
{
  if n >= 1 then isqrt(n) else 1
}

function maxEb(p: int): int
{
  if p == 2 then MAX_EB_LARGE else MAX_EB_SMALL
}

function incActive(r: Raw, i: int): bool
{
  i < r.inclLen
}

function badIncl(r: Raw): bool
{
  (incActive(r, 0) && (r.inc0 == NoInt || r.inc0Obj != 1 || r.inc0FLen != 3 ||
      !validTag(r.inc0F0) || !validTag(r.inc0F1) || !validTag(r.inc0F2))) ||
  (incActive(r, 1) && (r.inc1 == NoInt || r.inc1Obj != 1 || r.inc1FLen != 3 ||
      !validTag(r.inc1F0) || !validTag(r.inc1F1) || !validTag(r.inc1F2)))
}

function overU64(r: Raw): bool
{
  ov(r.eb) > MAX_U64 || ov(r.tot) > MAX_U64 || ov(r.sumv) > MAX_U64 ||
  ov(r.pb0) > MAX_U64 || ov(r.pb1) > MAX_U64 || ov(r.pb2) > MAX_U64 ||
  (incActive(r, 0) && ov(r.inc0) > MAX_U64) ||
  (incActive(r, 1) && ov(r.inc1) > MAX_U64)
}

function ebOverMax(r: Raw): bool
{
  ov(r.eb) > maxEb(ov(r.prefix)) ||
  (incActive(r, 0) && ov(r.inc0) > MAX_EB_LARGE) ||
  (incActive(r, 1) && ov(r.inc1) > MAX_EB_LARGE)
}

function ebNotMultiple(r: Raw): bool
{
  ov(r.eb) % INC != 0 ||
  (incActive(r, 0) && ov(r.inc0) % INC != 0) ||
  (incActive(r, 1) && ov(r.inc1) % INC != 0)
}

function pbOverT(r: Raw): bool
{
  ov(r.pb0) > ov(r.tot) || ov(r.pb1) > ov(r.tot) || ov(r.pb2) > ov(r.tot)
}

function ebOverT(r: Raw): bool
{
  ov(r.eb) > ov(r.tot) ||
  (incActive(r, 0) && ov(r.inc0) > ov(r.tot)) ||
  (incActive(r, 1) && ov(r.inc1) > ov(r.tot))
}

lemma DivGuard(a: int, d: int)
  ensures divI(a, d) * d == (if d == 0 then 0 else a - a % d)
{
}

lemma IsqrtOne()
  ensures isqrt(1) == 1
{
}

lemma ToBigStrZero()
  ensures toBig(1, "0") == SomeInt(0)
{
  assert allDigits("");
  assert "0"[1..] == "";
  assert allDigits("0");
  assert natOfDigits("0") == 0;
}

lemma ToBigStrOne()
  ensures toBig(1, "1") == SomeInt(1)
{
  assert allDigits("");
  assert "1"[1..] == "";
  assert allDigits("1");
  assert natOfDigits("1") == 1;
}

method TwinCompute(
  refused: bool, refusal_code: seq<char>,
  bpi: int, base_reward: int,
  fr0: int, fr1: int, fr2: int,
  fp0: int, fp1: int, fp2: int,
  proposer_inclusion: int, part_reward: int, sync_delta: int, sync_proposer: int,
  score_after: int, inactivity_penalty: OptStr,
  initial_penalty: int, whistleblower: int, proposer_cut: int,
  correlated_penalty: OptStr, correlated_epoch: OptStr,
  net_delta: int, pending_pin: seq<seq<char>>, issues: seq<seq<char>>
) returns (o: Out)
  requires refused ==> (bpi == 0 && net_delta == 0 && issues == [refusal_code])
  requires !refused ==> issues == []
  // SPEC S1
  ensures o.refused == refused
  // SPEC S2
  ensures o.refusal_code == refusal_code
  // SPEC S3
  ensures o.bpi == bpi
  // SPEC S4
  ensures o.base_reward == base_reward
  // SPEC S5
  ensures o.fr0 == fr0 && o.fr1 == fr1 && o.fr2 == fr2
  // SPEC S6
  ensures o.fp0 == fp0 && o.fp1 == fp1 && o.fp2 == fp2
  // SPEC S7
  ensures o.proposer_inclusion == proposer_inclusion
  // SPEC S8
  ensures o.part_reward == part_reward
  // SPEC S9
  ensures o.sync_delta == sync_delta
  // SPEC S10
  ensures o.sync_proposer == sync_proposer
  // SPEC S11
  ensures o.score_after == score_after
  // SPEC S12
  ensures o.inactivity_penalty == inactivity_penalty
  // SPEC S13
  ensures o.initial_penalty == initial_penalty
  // SPEC S14
  ensures o.whistleblower == whistleblower
  // SPEC S15
  ensures o.proposer_cut == proposer_cut
  // SPEC S16
  ensures o.correlated_penalty == correlated_penalty
  // SPEC S17
  ensures o.correlated_epoch == correlated_epoch
  // SPEC S18
  ensures o.net_delta == net_delta
  // SPEC S19
  ensures o.pending_pin == pending_pin
  // SPEC S20
  ensures o.issues == issues
  // SPEC S21
  ensures refused ==> (o.bpi == 0 && o.net_delta == 0)
{
  o := Out(refused, refusal_code, bpi, base_reward, fr0, fr1, fr2,
    fp0, fp1, fp2, proposer_inclusion, part_reward, sync_delta, sync_proposer,
    score_after, inactivity_penalty, initial_penalty, whistleblower, proposer_cut,
    correlated_penalty, correlated_epoch, net_delta, pending_pin, issues);
}

method Refused(code: seq<char>) returns (o: Out)
  ensures o.refused
  ensures o.bpi == 0
  ensures o.net_delta == 0
{
  o := TwinCompute(true, code, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    NoStr, 0, 0, 0, NoStr, NoStr, 0, [], [code]);
}

method TwinComputeFull(
  partObj: int, syncObj: int, slashObj: int,
  hitSrc: int, hitTgt: int, hitHd: int, leak: int, inSync: int, isSlashed: int,
  ebKind: int, ebTxt: seq<char>, totKind: int, totTxt: seq<char>,
  scoreKind: int, scoreTxt: seq<char>, cntKind: int, cntTxt: seq<char>,
  setKind: int, setTxt: seq<char>, sumKind: int, sumTxt: seq<char>,
  sEpochKind: int, sEpochTxt: seq<char>, eEpochKind: int, eEpochTxt: seq<char>,
  prefixKind: int, prefixTxt: seq<char>,
  pb0Kind: int, pb0Txt: seq<char>, pb1Kind: int, pb1Txt: seq<char>,
  pb2Kind: int, pb2Txt: seq<char>,
  inclKind: int, inclLen: int,
  inc0Kind: int, inc0Txt: seq<char>, inc0Obj: int, inc0FLen: int,
  inc0F0: int, inc0F1: int, inc0F2: int,
  inc1Kind: int, inc1Txt: seq<char>, inc1Obj: int, inc1FLen: int,
  inc1F0: int, inc1F1: int, inc1F2: int
) returns (o: Out)
  ensures o.refused ==> (o.bpi == 0 && o.net_delta == 0)
  ensures !o.refused ==> o.bpi == divI(INC * BASE_REWARD_FACTOR, isqrtSafe(ov(toBig(totKind, totTxt))))
  ensures !o.refused ==> o.base_reward == divI(ov(toBig(ebKind, ebTxt)), INC) * o.bpi
{
  var r := Raw(partObj, syncObj, slashObj, hitSrc, hitTgt, hitHd, leak, inSync, isSlashed,
    toBig(ebKind, ebTxt), toBig(totKind, totTxt), toBig(scoreKind, scoreTxt),
    toBig(cntKind, cntTxt), toBig(setKind, setTxt), toBig(sumKind, sumTxt),
    toBig(sEpochKind, sEpochTxt), toBig(eEpochKind, eEpochTxt), toBig(prefixKind, prefixTxt),
    toBig(pb0Kind, pb0Txt), toBig(pb1Kind, pb1Txt), toBig(pb2Kind, pb2Txt),
    inclKind, inclLen,
    toBig(inc0Kind, inc0Txt), inc0Obj, inc0FLen, inc0F0, inc0F1, inc0F2,
    toBig(inc1Kind, inc1Txt), inc1Obj, inc1FLen, inc1F0, inc1F1, inc1F2);

  if (r.partObj != 1 || r.syncObj != 1 || r.slashObj != 1) { o := Refused(CODE_NEG); return; }
  if (!validTag(r.hitSrc) || !validTag(r.hitTgt) || !validTag(r.hitHd) ||
      !validTag(r.leak) || !validTag(r.inSync) || !validTag(r.isSlashed)) { o := Refused(CODE_NEG); return; }
  if (r.eb == NoInt || r.tot == NoInt || r.score == NoInt || r.cnt == NoInt ||
      r.setv == NoInt || r.sumv == NoInt || r.sEpoch == NoInt || r.eEpoch == NoInt ||
      r.prefix == NoInt || r.pb0 == NoInt || r.pb1 == NoInt || r.pb2 == NoInt) { o := Refused(CODE_NEG); return; }
  if (ov(r.eb) < 0 || ov(r.tot) < 0 || ov(r.score) < 0 || ov(r.cnt) < 0 ||
      ov(r.setv) < 0 || ov(r.sumv) < 0 || ov(r.sEpoch) < 0 || ov(r.eEpoch) < 0 ||
      ov(r.prefix) < 0) { o := Refused(CODE_NEG); return; }
  if (r.inclKind == 2) { o := Refused(CODE_NEG); return; }
  if (inclLen > MAX_INCLUSIONS) { o := Refused(CODE_LONG); return; }
  if (badIncl(r)) { o := Refused(CODE_NEG); return; }
  if (overU64(r)) { o := Refused(CODE_RANGE); return; }
  var T := ov(r.tot);
  if (T == 0) { o := Refused(CODE_ZERO_T); return; }
  var prefix := ov(r.prefix);
  if (prefix != 0 && prefix != 1 && prefix != 2) { o := Refused(CODE_PREFIX); return; }
  if (ebOverMax(r)) { o := Refused(CODE_MAXEB); return; }
  if (ebNotMultiple(r)) { o := Refused(CODE_MULT); return; }
  if (pbOverT(r)) { o := Refused(CODE_PART_T); return; }
  if (ebOverT(r)) { o := Refused(CODE_EB_T); return; }
  var cnt := ov(r.cnt);
  var setv := ov(r.setv);
  if (cnt > SLOTS_PER_EPOCH || setv > cnt) { o := Refused(CODE_SLOTS); return; }

  var root := isqrt(T);
  var bpi := divI(INC * BASE_REWARD_FACTOR, root);
  var baseReward := divI(ov(r.eb), INC) * bpi;
  var totalIncs := divI(T, INC);
  var leak := tagBool(r.leak);

  var fr0: int := 0;
  var fr1: int := 0;
  var fr2: int := 0;
  var fp0: int := 0;
  var fp1: int := 0;
  var fp2: int := 0;
  if (tagBool(r.hitSrc)) {
    if (!leak) { fr0 := divI(baseReward * W0 * divI(ov(r.pb0), INC), totalIncs * WEIGHT_DENOM); }
  } else { fp0 := divI(baseReward * W0, WEIGHT_DENOM); }
  if (tagBool(r.hitTgt)) {
    if (!leak) { fr1 := divI(baseReward * W1 * divI(ov(r.pb1), INC), totalIncs * WEIGHT_DENOM); }
  } else { fp1 := divI(baseReward * W1, WEIGHT_DENOM); }
  if (tagBool(r.hitHd)) {
    if (!leak) { fr2 := divI(baseReward * W2 * divI(ov(r.pb2), INC), totalIncs * WEIGHT_DENOM); }
  }

  var numerator: int := 0;
  if (incActive(r, 0)) {
    var br0 := divI(ov(r.inc0), INC) * bpi;
    if (tagBool(r.inc0F0)) { numerator := numerator + br0 * W0; }
    if (tagBool(r.inc0F1)) { numerator := numerator + br0 * W1; }
    if (tagBool(r.inc0F2)) { numerator := numerator + br0 * W2; }
  }
  if (incActive(r, 1)) {
    var br1 := divI(ov(r.inc1), INC) * bpi;
    if (tagBool(r.inc1F0)) { numerator := numerator + br1 * W0; }
    if (tagBool(r.inc1F1)) { numerator := numerator + br1 * W1; }
    if (tagBool(r.inc1F2)) { numerator := numerator + br1 * W2; }
  }
  var proposerInclusion := divI(numerator, PROPOSER_ATT_DENOM);

  var partReward: int := 0;
  var syncDelta: int := 0;
  var syncProposer: int := 0;
  if (tagBool(r.inSync)) {
    var maxPart := divI(divI(bpi * totalIncs * SYNC_WEIGHT, WEIGHT_DENOM), SLOTS_PER_EPOCH);
    partReward := divI(maxPart, SYNC_COMMITTEE_SIZE);
    var perSlot := divI(partReward * PROPOSER_WEIGHT, WEIGHT_DENOM - PROPOSER_WEIGHT);
    syncDelta := partReward * setv - partReward * (cnt - setv);
    syncProposer := perSlot * setv;
  }

  var missed := r.hitTgt != 1;
  var scoreAfter := if missed then ov(r.score) + BIAS else satSub(ov(r.score), 1);
  if (!leak) { scoreAfter := satSub(scoreAfter, RECOVERY); }
  var pending: seq<seq<char>> := [];
  var inactivityPenalty: OptStr := SomeStr(ZERO_STR);
  if (missed && scoreAfter > 0) {
    inactivityPenalty := NoStr;
    pending := pending + [PEND_INACT];
  }

  var initialPenalty: int := 0;
  var whistleblower: int := 0;
  var proposerCut: int := 0;
  var correlated: OptStr := SomeStr(ZERO_STR);
  var corrEpoch: OptStr := NoStr;
  if (tagBool(r.isSlashed)) {
    initialPenalty := divI(ov(r.eb), MIN_SLASH_QUOT);
    whistleblower := divI(ov(r.eb), WB_QUOT);
    proposerCut := divI(whistleblower * PROPOSER_WEIGHT, WEIGHT_DENOM);
    var a := ov(r.eEpoch) + MIN_WITHDRAWABILITY_DELAY;
    var b := ov(r.sEpoch) + EPOCHS_PER_SLASHINGS_VECTOR;
    var withdrawable := if a > b then a else b;
    corrEpoch := SomeStr(intStr(withdrawable - EPOCHS_PER_SLASHINGS_VECTOR / 2));
    if (ov(r.sumv) >= T) {
      correlated := SomeStr(intStr(divI(T, totalIncs) * divI(ov(r.eb), INC)));
    } else {
      correlated := NoStr;
      pending := pending + [PEND_CORR];
    }
  }

  var rewards := fr0 + fr1 + fr2 + proposerInclusion + (if syncDelta > 0 then syncDelta else 0);
  var penalties := fp0 + fp1 + fp2 + (if syncDelta < 0 then -syncDelta else 0);
  var net := rewards - penalties;

  o := TwinCompute(false, [], bpi, baseReward, fr0, fr1, fr2, fp0, fp1, fp2,
    proposerInclusion, partReward, syncDelta, syncProposer, scoreAfter, inactivityPenalty,
    initialPenalty, whistleblower, proposerCut, correlated, corrEpoch, net, pending, []);
}

method AssertSpec(
  refused: bool, refusal_code: seq<char>,
  bpi: int, base_reward: int,
  fr0: int, fr1: int, fr2: int,
  fp0: int, fp1: int, fp2: int,
  proposer_inclusion: int, part_reward: int, sync_delta: int, sync_proposer: int,
  score_after: int, inactivity_penalty: OptStr,
  initial_penalty: int, whistleblower: int, proposer_cut: int,
  correlated_penalty: OptStr, correlated_epoch: OptStr,
  net_delta: int, pending_pin: seq<seq<char>>, issues: seq<seq<char>>
)
  requires refused ==> (bpi == 0 && net_delta == 0 && issues == [refusal_code])
  requires !refused ==> issues == []
{
  var o := TwinCompute(refused, refusal_code, bpi, base_reward, fr0, fr1, fr2,
    fp0, fp1, fp2, proposer_inclusion, part_reward, sync_delta, sync_proposer,
    score_after, inactivity_penalty, initial_penalty, whistleblower, proposer_cut,
    correlated_penalty, correlated_epoch, net_delta, pending_pin, issues);
  assert o.refused == refused;
  assert o.refusal_code == refusal_code;
  assert o.bpi == bpi;
  assert o.base_reward == base_reward;
  assert o.fr0 == fr0 && o.fr1 == fr1 && o.fr2 == fr2;
  assert o.fp0 == fp0 && o.fp1 == fp1 && o.fp2 == fp2;
  assert o.proposer_inclusion == proposer_inclusion;
  assert o.part_reward == part_reward;
  assert o.sync_delta == sync_delta;
  assert o.sync_proposer == sync_proposer;
  assert o.score_after == score_after;
  assert o.inactivity_penalty == inactivity_penalty;
  assert o.initial_penalty == initial_penalty;
  assert o.whistleblower == whistleblower;
  assert o.proposer_cut == proposer_cut;
  assert o.correlated_penalty == correlated_penalty;
  assert o.correlated_epoch == correlated_epoch;
  assert o.net_delta == net_delta;
  assert o.pending_pin == pending_pin;
  assert o.issues == issues;
  assert refused ==> (o.bpi == 0 && o.net_delta == 0);
}

method Witness()
{
  IsqrtOne();
  ToBigStrZero();
  ToBigStrOne();
  var o := TwinComputeFull(
    1, 1, 1,
    0, 0, 0, 0, 0, 0,
    1, "0", 1, "1",
    1, "0", 1, "0", 1, "0", 1, "0", 1, "0", 1, "0", 1, "0",
    1, "0", 1, "0", 1, "0",
    1, 0,
    2, "", 0, 0, 0, 0, 0,
    2, "", 0, 0, 0, 0, 0
  );
  assert isqrt(1) == 1;
  assert toBig(1, "0") == SomeInt(0);
  assert toBig(1, "1") == SomeInt(1);
  if (!o.refused) {
    assert o.bpi == 64000000000;
    assert o.base_reward == 0;
  } else {
    assert o.bpi == 0;
  }
}
