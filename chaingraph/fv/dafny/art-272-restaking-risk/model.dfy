// Dafny model of compute() for art-272-restaking-risk.
// policy_parameters goes in as one JSON value; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number goes in as the exact value of its shortest decimal form (0.3 is 3/10).
// The kernel works in doubles; the model does the same steps in exact arithmetic and keeps the points where a double becomes
// infinite (a result at or past 2^1024 - 2^970) and where JavaScript gives NaN.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MNum = NoNum | ANum(n: Num)
datatype MBool = NoBool | ABool(b: bool)
datatype Def = Def(vals: seq<Num>, note: MText)

datatype Out =
  | Rejected
  | Ok(protocol: seq<int>, stakedEth: Num, usd: Num, eth: Num, gross: Num, cut: Num, net: Num, grossUsd: Num, feeUsd: Num, netUsd: Num,
       mag: Num, maxSlash: Num, tranche: Num, buffer: Num, del: Num, delEth: Num, risk: Num, expected: Num, adj: Num, adjApy: Num,
       enabled: bool, ins: Num, premium: Num, ratio: MNum, sense: MBool, withUsd: MNum, withApy: MNum, note: MText)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const OVER: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const EIGEN_NOTE: seq<int> := U("EigenLayer: Ethereum restaking. ETH or LST delegated to operators who opt into AVS (Actively Validated Services). Slashing conditions defined per-AVS; operator+delegator both exposed. Three-party model: restaker, operator, AVS.")
const SYM_NOTE: seq<int> := U("Symbiotic: three-way opt-in restaking (network, vault, operator all choose each other). Burner routers + resolver multisigs mediate slashing. Vaults can allocate stake across multiple networks with independent slashing domains.")
const TABLE_VERSION: seq<int> := U("RESTAKING-PROTOCOLS-EIGENLAYER-SYMBIOTIC-2024")
const TABLE_SOURCE: seq<int> := U("EigenLayer restaking documentation 2024 (operator/AVS model, slashing conditions); Symbiotic protocol specification 2024 (three-way opt-in, burner routers); slashing-insurance premium benchmarks ~0.5% of rewards per market survey 2024.")
const REG_BASIS: seq<int> := U("Restaking is an unregulated activity in most jurisdictions. Slashing conditions vary by AVS/network and operator behavior. This model uses protocol-level parameters; actual slashing probability depends on operator diligence and AVS code correctness.")
const PII_NOTE: seq<int> := U("ZERO PII: staking amounts and protocol parameters only. No wallet address, staking key, operator identity, or personal data enters this kernel.")
const NFA: seq<int> := U("Not financial or investment advice. Restaking carries smart contract risk, operator risk, slashing risk, and liquidity risk. Verify current operator and AVS conditions before delegating.")

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
// pp || {}: anything that is not an object has none of the fields.
function Field(pp: Opt, key: seq<int>): Opt {
  if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None
}

// Products and quotients of exact reals, named so that equal arguments give equal results to the prover.
function MulR(a: real, b: real): real {
  a * b
}
function DivR(a: real, b: real): real requires b != 0.0 {
  a / b
}
// A double result: exact value, or an infinity once it reaches the overflow bound.
opaque function Fix(x: real): Num {
  if x >= OVER then PInf else if x <= -OVER then NInf else Fin(x)
}
// Number(v) of a field; undefined is NaN.
opaque function ToNum(x: Opt): Num {
  if x.None? then NaN else match ToNumber(x.v) case Fin(r) => Fix(r) case n => n
}
// safeNum(v, def)
opaque function Param(pp: Opt, key: seq<int>, d: Num): Num {
  var n := ToNum(Field(pp, key)); if n.Fin? then n else d
}
// Math.max(c, n) and Math.min(c, n)
opaque function MaxC(c: real, n: Num): Num {
  match n case Fin(r) => Fin(if r >= c then r else c) case NaN => NaN case PInf => PInf case NInf => Fin(c)
}
opaque function MinC(c: real, n: Num): Num {
  match n case Fin(r) => Fin(if r <= c then r else c) case NaN => NaN case PInf => Fin(c) case NInf => NInf
}
opaque function Mul(a: Num, b: Num): Num {
  match (a, b)
  case (Fin(x), Fin(y)) => Fix(MulR(x, y))
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (Fin(x), _) => if x == 0.0 then NaN else if (x > 0.0) == b.PInf? then PInf else NInf
  case (_, Fin(y)) => if y == 0.0 then NaN else if (y > 0.0) == a.PInf? then PInf else NInf
  case (_, _) => if a == b then PInf else NInf
}
opaque function Div(a: Num, b: Num): Num {
  match (a, b)
  case (Fin(x), Fin(y)) => if y == 0.0 then (if x == 0.0 then NaN else if x > 0.0 then PInf else NInf) else Fix(DivR(x, y))
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (Fin(x), _) => Fin(0.0)
  case (_, Fin(y)) => if (y >= 0.0) == a.PInf? then PInf else NInf
  case (_, _) => NaN
}
opaque function AddN(a: Num, b: Num): Num {
  match (a, b)
  case (Fin(x), Fin(y)) => Fix(x + y)
  case (_, _) => Add(a, b)
}
opaque function Sub(a: Num, b: Num): Num {
  AddN(a, Neg(b))
}
// isFinite(v) ? Math.round(v * s) / s : 0
opaque function Round(n: Num, s: real): Num requires s > 0.0 {
  match n
  case Fin(x) => (var y := Fix(MulR(x, s)); if y.Fin? then Fin(((y.r + 0.5).Floor as real) / s) else y)
  case _ => Fin(0.0)
}
predicate Pos(n: Num) {
  n.PInf? || (n.Fin? && n.r > 0.0)
}
predicate Truthy(v: J) {
  match v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case _ => true
}
// String.prototype.toLowerCase on Basic Latin and Latin-1 text (the driver refuses other protocol text).
function Lower(c: int): int {
  if (65 <= c <= 90) || (192 <= c <= 222 && c != 215) then c + 32 else c
}
function LowerAll(s: seq<int>): seq<int> {
  seq(|s|, i requires 0 <= i < |s| => Lower(s[i]))
}
// PROTOCOL_DEFAULTS[protocol] || PROTOCOL_DEFAULTS.eigenlayer; "constructor" and "__proto__" find an inherited value with no defaults.
function DefOf(p: seq<int>): Def {
  if p == U("symbiotic") then Def([Fin(3.5), Fin(10.0), Fin(3.0), Fin(0.3), Fin(0.5), Fin(30.0)], AText(SYM_NOTE))
  else if p == U("constructor") || p == U("__proto__") then Def([NaN, NaN, NaN, NaN, NaN, NaN], NoText)
  else Def([Fin(3.5), Fin(10.0), Fin(2.5), Fin(0.5), Fin(1.0), Fin(0.0)], AText(EIGEN_NOTE))
}

opaque function Compute(pp: Opt): Out {
  var pr := Field(pp, U("protocol"));
  if pr.Some? && Truthy(pr.v) && !pr.v.JStr? then Rejected
  else
    var proto := if pr.Some? && Truthy(pr.v) then LowerAll(pr.v.s) else U("eigenlayer");
    var d := DefOf(proto).vals;
    var staked := MaxC(0.0, Param(pp, U("staked_eth"), Fin(32.0)));
    var eth := MaxC(0.01, Param(pp, U("eth_price_usd"), Fin(3500.0)));
    var base := MaxC(0.0, Param(pp, U("base_staking_apy_pct"), d[0]));
    var fee := MaxC(0.0, MinC(100.0, Param(pp, U("operator_fee_pct"), d[1])));
    var avs := MaxC(0.0, Param(pp, U("avs_reward_apy_pct"), d[2]));
    var risk := MaxC(0.0, MinC(100.0, Param(pp, U("slashing_risk_pct"), d[3])));
    var mag := MaxC(0.0, MinC(100.0, Param(pp, U("slash_magnitude_pct"), d[4])));
    var tranche := MaxC(0.0, MinC(100.0, Param(pp, U("first_loss_tranche_pct"), d[5])));
    var ins := MaxC(0.0, MinC(50.0, Param(pp, U("insurance_premium_pct_of_rewards"), Fin(0.5))));
    var enabled := Field(pp, U("insurance_enabled")) != Some(JBool(false));
    var H := Fin(100.0);
    var usd := Round(Mul(staked, eth), 100.0);
    var gross := Round(AddN(base, avs), 10000.0);
    var cut := Round(Div(Mul(gross, fee), H), 10000.0);
    var net := Round(Sub(gross, cut), 10000.0);
    var grossUsd := Round(Div(Mul(usd, gross), H), 100.0);
    var feeUsd := Round(Div(Mul(usd, cut), H), 100.0);
    var netUsd := Round(Div(Mul(usd, net), H), 100.0);
    var maxSlash := Round(Div(Mul(usd, mag), H), 100.0);
    var buffer := Round(Div(Mul(maxSlash, tranche), H), 100.0);
    var del := Round(Sub(maxSlash, buffer), 100.0);
    var delEth := Round(Div(del, MaxC(0.01, eth)), 1000000.0);
    var expected := Round(Div(Mul(del, risk), H), 100.0);
    var premium := Round(Div(Mul(netUsd, ins), H), 100.0);
    var rr := Round(Div(expected, premium), 10000.0);
    var ratio := if Pos(premium) then ANum(rr) else NoNum;
    var sense := if Pos(premium) then ABool(rr.PInf? || (rr.Fin? && rr.r > 1.0)) else NoBool;
    var adj := Round(Sub(netUsd, expected), 100.0);
    var adjApy := Round(if Pos(usd) then Mul(Div(adj, usd), H) else Fin(0.0), 10000.0);
    var w := Round(Sub(adj, premium), 100.0);
    var withUsd := if enabled then ANum(w) else NoNum;
    var withApy := if enabled then ANum(Round(if Pos(usd) then Mul(Div(w, usd), H) else Fin(0.0), 10000.0)) else NoNum;
    Ok(proto, Round(staked, 1000000.0), usd, Round(eth, 100.0), gross, cut, net, grossUsd, feeUsd, netUsd,
       Round(mag, 10000.0), maxSlash, Round(tranche, 10000.0), buffer, del, delEth, Round(risk, 10000.0), expected, adj, adjApy,
       enabled, Round(ins, 10000.0), premium, ratio, sense, withUsd, withApy, DefOf(proto).note)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Rejected? <==> (SF(pp, U("protocol")).Some? && STruthy(SF(pp, U("protocol")).v) && !SF(pp, U("protocol")).v.JStr?)
  ensures o.Ok? ==> o.protocol == SProto(pp) && o.note == (if o.protocol == U("symbiotic") then AText(SYM_NOTE) else if o.protocol == U("constructor") || o.protocol == U("__proto__") then NoText else AText(EIGEN_NOTE))
  ensures o.Ok? ==> o.stakedEth == SR(SStk(pp), 1000000.0) && o.eth == SR(SEth(pp), 100.0) && o.mag == SR(SV(pp, o.protocol, 4), 10000.0) && o.tranche == SR(SV(pp, o.protocol, 5), 10000.0) && o.risk == SR(SV(pp, o.protocol, 3), 10000.0) && o.ins == SR(SIns(pp), 10000.0)
  ensures o.Ok? ==> o.usd == SR(SMul(SStk(pp), SEth(pp)), 100.0)
  ensures o.Ok? ==> o.gross == SR(SAdd(SV(pp, o.protocol, 0), SV(pp, o.protocol, 2)), 10000.0)
  ensures o.Ok? ==> o.cut == SR(SDiv(SMul(o.gross, SV(pp, o.protocol, 1)), Fin(100.0)), 10000.0)
  ensures o.Ok? ==> o.net == SR(SSub(o.gross, o.cut), 10000.0)
  ensures o.Ok? ==> o.grossUsd == SR(SDiv(SMul(o.usd, o.gross), Fin(100.0)), 100.0)
  ensures o.Ok? ==> o.feeUsd == SR(SDiv(SMul(o.usd, o.cut), Fin(100.0)), 100.0)
  ensures o.Ok? ==> o.netUsd == SR(SDiv(SMul(o.usd, o.net), Fin(100.0)), 100.0)
  ensures o.Ok? ==> o.maxSlash == SR(SDiv(SMul(o.usd, SV(pp, o.protocol, 4)), Fin(100.0)), 100.0)
  ensures o.Ok? ==> o.buffer == SR(SDiv(SMul(o.maxSlash, SV(pp, o.protocol, 5)), Fin(100.0)), 100.0)
  ensures o.Ok? ==> o.del == SR(SSub(o.maxSlash, o.buffer), 100.0)
  ensures o.Ok? && o.maxSlash.Fin? && o.maxSlash.r * 100.0 < OVER ==> o.buffer.Fin? && o.del.Fin? && 0.0 <= o.buffer.r <= o.maxSlash.r && o.del.r == o.maxSlash.r - o.buffer.r
  ensures o.Ok? ==> o.delEth == SR(SDiv(o.del, SEth(pp)), 1000000.0)
  ensures o.Ok? ==> o.expected == SR(SDiv(SMul(o.del, SV(pp, o.protocol, 3)), Fin(100.0)), 100.0)
  ensures o.Ok? ==> (o.enabled <==> SF(pp, U("insurance_enabled")) != Some(JBool(false)))
  ensures o.Ok? ==> o.premium == SR(SDiv(SMul(o.netUsd, SIns(pp)), Fin(100.0)), 100.0)
  ensures o.Ok? ==> (o.ratio.ANum? <==> (o.premium.PInf? || (o.premium.Fin? && o.premium.r > 0.0)))
  ensures o.Ok? && o.ratio.ANum? ==> o.ratio.n == SR(SDiv(o.expected, o.premium), 10000.0)
  ensures o.Ok? ==> o.sense == (if o.ratio.NoNum? then NoBool else ABool(o.ratio.n.PInf? || (o.ratio.n.Fin? && o.ratio.n.r > 1.0)))
  ensures o.Ok? ==> o.adj == SR(SSub(o.netUsd, o.expected), 100.0)
  ensures o.Ok? ==> o.adjApy == SR(if o.usd.PInf? || (o.usd.Fin? && o.usd.r > 0.0) then SMul(SDiv(o.adj, o.usd), Fin(100.0)) else Fin(0.0), 10000.0)
  ensures o.Ok? ==> (o.withUsd.ANum? <==> o.enabled) && (o.withApy.ANum? <==> o.enabled)
  ensures o.Ok? && o.withUsd.ANum? ==> o.withUsd.n == SR(SSub(o.adj, o.premium), 100.0)
  ensures o.Ok? && o.withUsd.ANum? && o.withApy.ANum? ==> o.withApy.n == SR(if o.usd.PInf? || (o.usd.Fin? && o.usd.r > 0.0) then SMul(SDiv(o.withUsd.n, o.usd), Fin(100.0)) else Fin(0.0), 10000.0)
{
  G0(pp);
  G1(pp);
  G2(pp);
  G3(pp);
  G4(pp);
  GBound(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Rejected? <==> (SF(pp, U("protocol")).Some? && STruthy(SF(pp, U("protocol")).v) && !SF(pp, U("protocol")).v.JStr?);
  assert o.Ok? ==> o.protocol == SProto(pp) && o.note == (if o.protocol == U("symbiotic") then AText(SYM_NOTE) else if o.protocol == U("constructor") || o.protocol == U("__proto__") then NoText else AText(EIGEN_NOTE));
  assert o.Ok? ==> o.stakedEth == SR(SStk(pp), 1000000.0) && o.eth == SR(SEth(pp), 100.0) && o.mag == SR(SV(pp, o.protocol, 4), 10000.0) && o.tranche == SR(SV(pp, o.protocol, 5), 10000.0) && o.risk == SR(SV(pp, o.protocol, 3), 10000.0) && o.ins == SR(SIns(pp), 10000.0);
  assert o.Ok? ==> o.usd == SR(SMul(SStk(pp), SEth(pp)), 100.0);
  assert o.Ok? ==> o.gross == SR(SAdd(SV(pp, o.protocol, 0), SV(pp, o.protocol, 2)), 10000.0);
  assert o.Ok? ==> o.cut == SR(SDiv(SMul(o.gross, SV(pp, o.protocol, 1)), Fin(100.0)), 10000.0);
  assert o.Ok? ==> o.net == SR(SSub(o.gross, o.cut), 10000.0);
  assert o.Ok? ==> o.grossUsd == SR(SDiv(SMul(o.usd, o.gross), Fin(100.0)), 100.0);
  assert o.Ok? ==> o.feeUsd == SR(SDiv(SMul(o.usd, o.cut), Fin(100.0)), 100.0);
  assert o.Ok? ==> o.netUsd == SR(SDiv(SMul(o.usd, o.net), Fin(100.0)), 100.0);
  assert o.Ok? ==> o.maxSlash == SR(SDiv(SMul(o.usd, SV(pp, o.protocol, 4)), Fin(100.0)), 100.0);
  assert o.Ok? ==> o.buffer == SR(SDiv(SMul(o.maxSlash, SV(pp, o.protocol, 5)), Fin(100.0)), 100.0);
  assert o.Ok? ==> o.del == SR(SSub(o.maxSlash, o.buffer), 100.0);
  assert o.Ok? && o.maxSlash.Fin? && o.maxSlash.r * 100.0 < OVER ==> o.buffer.Fin? && o.del.Fin? && 0.0 <= o.buffer.r <= o.maxSlash.r && o.del.r == o.maxSlash.r - o.buffer.r;
  assert o.Ok? ==> o.delEth == SR(SDiv(o.del, SEth(pp)), 1000000.0);
  assert o.Ok? ==> o.expected == SR(SDiv(SMul(o.del, SV(pp, o.protocol, 3)), Fin(100.0)), 100.0);
  assert o.Ok? ==> (o.enabled <==> SF(pp, U("insurance_enabled")) != Some(JBool(false)));
  assert o.Ok? ==> o.premium == SR(SDiv(SMul(o.netUsd, SIns(pp)), Fin(100.0)), 100.0);
  assert o.Ok? ==> (o.ratio.ANum? <==> (o.premium.PInf? || (o.premium.Fin? && o.premium.r > 0.0)));
  assert o.Ok? && o.ratio.ANum? ==> o.ratio.n == SR(SDiv(o.expected, o.premium), 10000.0);
  assert o.Ok? ==> o.sense == (if o.ratio.NoNum? then NoBool else ABool(o.ratio.n.PInf? || (o.ratio.n.Fin? && o.ratio.n.r > 1.0)));
  assert o.Ok? ==> o.adj == SR(SSub(o.netUsd, o.expected), 100.0);
  assert o.Ok? ==> o.adjApy == SR(if o.usd.PInf? || (o.usd.Fin? && o.usd.r > 0.0) then SMul(SDiv(o.adj, o.usd), Fin(100.0)) else Fin(0.0), 10000.0);
  assert o.Ok? ==> (o.withUsd.ANum? <==> o.enabled) && (o.withApy.ANum? <==> o.enabled);
  assert o.Ok? && o.withUsd.ANum? ==> o.withUsd.n == SR(SSub(o.adj, o.premium), 100.0);
  assert o.Ok? && o.withUsd.ANum? && o.withApy.ANum? ==> o.withApy.n == SR(if o.usd.PInf? || (o.usd.Fin? && o.usd.r > 0.0) then SMul(SDiv(o.withUsd.n, o.usd), Fin(100.0)) else Fin(0.0), 10000.0);
}

// ---- Proofs. ----
lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == LookupPairs(ps, key) decreases |ps| {
  if ps != [] { FindSame(ps[1..], key); }
}
lemma FieldSame(pp: Opt, key: seq<int>) ensures SF(pp, key) == Field(pp, key) {
  reveal SF();
  if pp.Some? && pp.v.JObj? { FindSame(pp.v.o, key); }
}
lemma ArgSame(pp: Opt, key: seq<int>, d: Num) ensures SArg(pp, key, d) == Param(pp, key, d) {
  reveal SArg(), Param(), ToNum(), Fix();
  FieldSame(pp, key);
}
lemma Same()
  ensures forall x: real :: SFx(x) == Fix(x)
  ensures forall c: real, n: Num :: SLo(c, n) == MaxC(c, n) && SHi(c, n) == MinC(c, n)
  ensures forall a: Num, b: Num :: SMul(a, b) == Mul(a, b) && SDiv(a, b) == Div(a, b) && SAdd(a, b) == AddN(a, b) && SSub(a, b) == Sub(a, b)
  ensures forall n: Num, s: real :: s > 0.0 ==> SR(n, s) == Round(n, s)
{
  forall x: real ensures SFx(x) == Fix(x) { reveal SFx(), Fix(); }
  forall c: real, n: Num ensures SLo(c, n) == MaxC(c, n) && SHi(c, n) == MinC(c, n) { reveal SLo(), SHi(), MaxC(), MinC(); }
  forall a: Num, b: Num ensures SMul(a, b) == Mul(a, b) { MulSame(a, b); }
  forall a: Num, b: Num ensures SDiv(a, b) == Div(a, b) { reveal SDiv(), Div(); if a.Fin? && b.Fin? && b.r != 0.0 { assert SFx(a.r / b.r) == Fix(a.r / b.r); } }
  forall a: Num, b: Num ensures SAdd(a, b) == AddN(a, b) { reveal SAdd(), AddN(); if a.Fin? && b.Fin? { assert SFx(a.r + b.r) == Fix(a.r + b.r); } }
  forall a: Num, b: Num ensures SSub(a, b) == Sub(a, b) { reveal Sub(); assert SNg(b) == Neg(b); assert SAdd(a, SNg(b)) == AddN(a, Neg(b)); }
  forall n: Num, s: real | s > 0.0 ensures SR(n, s) == Round(n, s) { reveal SR(), Round(), Fix(); }
}
lemma MulSame(a: Num, b: Num) ensures SMul(a, b) == Mul(a, b) {
  reveal SMul(), Mul(), SFx(), Fix();
  if a.NaN? || b.NaN? { } else if a.Fin? && b.Fin? { } else if a.Fin? { if a.r == 0.0 { } else if a.r > 0.0 { } else { } }
  else if b.Fin? { if b.r == 0.0 { } else if b.r > 0.0 { } else { } } else { }
}
lemma MaxIdem(c: real, n: Num) ensures MaxC(c, MaxC(c, n)) == MaxC(c, n) { reveal MaxC(); }
lemma InputsSame(pp: Opt, p: seq<int>)
  ensures SStk(pp) == MaxC(0.0, Param(pp, U("staked_eth"), Fin(32.0)))
  ensures SEth(pp) == MaxC(0.01, Param(pp, U("eth_price_usd"), Fin(3500.0)))
  ensures MaxC(0.01, SEth(pp)) == SEth(pp)
  ensures SF(pp, U("insurance_enabled")) == Field(pp, U("insurance_enabled"))
  ensures SIns(pp) == MaxC(0.0, MinC(50.0, Param(pp, U("insurance_premium_pct_of_rewards"), Fin(0.5))))
  ensures SV(pp, p, 0) == MaxC(0.0, Param(pp, U("base_staking_apy_pct"), DefOf(p).vals[0]))
  ensures SV(pp, p, 1) == MaxC(0.0, MinC(100.0, Param(pp, U("operator_fee_pct"), DefOf(p).vals[1])))
  ensures SV(pp, p, 2) == MaxC(0.0, Param(pp, U("avs_reward_apy_pct"), DefOf(p).vals[2]))
  ensures SV(pp, p, 3) == MaxC(0.0, MinC(100.0, Param(pp, U("slashing_risk_pct"), DefOf(p).vals[3])))
  ensures SV(pp, p, 4) == MaxC(0.0, MinC(100.0, Param(pp, U("slash_magnitude_pct"), DefOf(p).vals[4])))
  ensures SV(pp, p, 5) == MaxC(0.0, MinC(100.0, Param(pp, U("first_loss_tranche_pct"), DefOf(p).vals[5])))
{
  reveal SStk(), SEth(), SIns(), SV(), SDef();
  Same();
  ArgSame(pp, U("staked_eth"), Fin(32.0));
  ArgSame(pp, U("eth_price_usd"), Fin(3500.0));
  ArgSame(pp, U("insurance_premium_pct_of_rewards"), Fin(0.5));
  MaxIdem(0.01, Param(pp, U("eth_price_usd"), Fin(3500.0)));
  FieldSame(pp, U("insurance_enabled"));
  forall k | 0 <= k < 6 ensures SArg(pp, SKEYS[k], SDef(p, k)) == Param(pp, SKEYS[k], DefOf(p).vals[k]) { ArgSame(pp, SKEYS[k], SDef(p, k)); }
  assert SKEYS[0] == U("base_staking_apy_pct") && SKEYS[1] == U("operator_fee_pct") && SKEYS[2] == U("avs_reward_apy_pct");
  assert SKEYS[3] == U("slashing_risk_pct") && SKEYS[4] == U("slash_magnitude_pct") && SKEYS[5] == U("first_loss_tranche_pct");
}
lemma ProtoSame(pp: Opt)
  ensures Compute(pp).Rejected? <==> (SF(pp, U("protocol")).Some? && STruthy(SF(pp, U("protocol")).v) && !SF(pp, U("protocol")).v.JStr?)
  ensures Compute(pp).Ok? ==> Compute(pp).protocol == SProto(pp)
{
  reveal Compute(), SProto(), STruthy();
  FieldSame(pp, U("protocol"));
}
lemma G0(pp: Opt)
  ensures var o := Compute(pp); o.Rejected? <==> (SF(pp, U("protocol")).Some? && STruthy(SF(pp, U("protocol")).v) && !SF(pp, U("protocol")).v.JStr?)
  ensures var o := Compute(pp); o.Ok? ==> o.protocol == SProto(pp) && o.note == (if o.protocol == U("symbiotic") then AText(SYM_NOTE) else if o.protocol == U("constructor") || o.protocol == U("__proto__") then NoText else AText(EIGEN_NOTE))
{
  reveal Compute();
  Same();
  ProtoSame(pp);
  if Compute(pp).Ok? { InputsSame(pp, Compute(pp).protocol); }
}
lemma G1(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.stakedEth == SR(SStk(pp), 1000000.0) && o.eth == SR(SEth(pp), 100.0) && o.mag == SR(SV(pp, o.protocol, 4), 10000.0) && o.tranche == SR(SV(pp, o.protocol, 5), 10000.0) && o.risk == SR(SV(pp, o.protocol, 3), 10000.0) && o.ins == SR(SIns(pp), 10000.0)
  ensures var o := Compute(pp); o.Ok? ==> o.usd == SR(SMul(SStk(pp), SEth(pp)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> o.gross == SR(SAdd(SV(pp, o.protocol, 0), SV(pp, o.protocol, 2)), 10000.0)
  ensures var o := Compute(pp); o.Ok? ==> o.cut == SR(SDiv(SMul(o.gross, SV(pp, o.protocol, 1)), Fin(100.0)), 10000.0)
  ensures var o := Compute(pp); o.Ok? ==> o.net == SR(SSub(o.gross, o.cut), 10000.0)
  ensures var o := Compute(pp); o.Ok? ==> o.grossUsd == SR(SDiv(SMul(o.usd, o.gross), Fin(100.0)), 100.0)
{
  reveal Compute();
  Same();
  ProtoSame(pp);
  if Compute(pp).Ok? { InputsSame(pp, Compute(pp).protocol); }
}
lemma G2(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.feeUsd == SR(SDiv(SMul(o.usd, o.cut), Fin(100.0)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> o.netUsd == SR(SDiv(SMul(o.usd, o.net), Fin(100.0)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> o.maxSlash == SR(SDiv(SMul(o.usd, SV(pp, o.protocol, 4)), Fin(100.0)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> o.buffer == SR(SDiv(SMul(o.maxSlash, SV(pp, o.protocol, 5)), Fin(100.0)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> o.del == SR(SSub(o.maxSlash, o.buffer), 100.0)
{
  reveal Compute();
  Same();
  ProtoSame(pp);
  if Compute(pp).Ok? { InputsSame(pp, Compute(pp).protocol); }
}
lemma G3(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.delEth == SR(SDiv(o.del, SEth(pp)), 1000000.0)
  ensures var o := Compute(pp); o.Ok? ==> o.expected == SR(SDiv(SMul(o.del, SV(pp, o.protocol, 3)), Fin(100.0)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> (o.enabled <==> SF(pp, U("insurance_enabled")) != Some(JBool(false)))
  ensures var o := Compute(pp); o.Ok? ==> o.premium == SR(SDiv(SMul(o.netUsd, SIns(pp)), Fin(100.0)), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> (o.ratio.ANum? <==> (o.premium.PInf? || (o.premium.Fin? && o.premium.r > 0.0)))
  ensures var o := Compute(pp); o.Ok? && o.ratio.ANum? ==> o.ratio.n == SR(SDiv(o.expected, o.premium), 10000.0)
{
  reveal Compute();
  Same();
  ProtoSame(pp);
  if Compute(pp).Ok? { InputsSame(pp, Compute(pp).protocol); }
}
lemma G4(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.sense == (if o.ratio.NoNum? then NoBool else ABool(o.ratio.n.PInf? || (o.ratio.n.Fin? && o.ratio.n.r > 1.0)))
  ensures var o := Compute(pp); o.Ok? ==> o.adj == SR(SSub(o.netUsd, o.expected), 100.0)
  ensures var o := Compute(pp); o.Ok? ==> o.adjApy == SR(if o.usd.PInf? || (o.usd.Fin? && o.usd.r > 0.0) then SMul(SDiv(o.adj, o.usd), Fin(100.0)) else Fin(0.0), 10000.0)
  ensures var o := Compute(pp); o.Ok? ==> (o.withUsd.ANum? <==> o.enabled) && (o.withApy.ANum? <==> o.enabled)
  ensures var o := Compute(pp); o.Ok? && o.withUsd.ANum? ==> o.withUsd.n == SR(SSub(o.adj, o.premium), 100.0)
  ensures var o := Compute(pp); o.Ok? && o.withUsd.ANum? && o.withApy.ANum? ==> o.withApy.n == SR(if o.usd.PInf? || (o.usd.Fin? && o.usd.r > 0.0) then SMul(SDiv(o.withUsd.n, o.usd), Fin(100.0)) else Fin(0.0), 10000.0)
{
  reveal Compute();
  Same();
  ProtoSame(pp);
  if Compute(pp).Ok? { InputsSame(pp, Compute(pp).protocol); }
}
predicate NN(n: Num) { n.PInf? || n.NaN? || (n.Fin? && n.r >= 0.0) }
// A cent figure: a whole number of cents, at least 0.
predicate Cents(n: Num) { n.Fin? && n.r >= 0.0 && (n.r * 100.0).Floor as real == n.r * 100.0 }
lemma FloorInt(k: int, d: real) requires 0.0 <= d < 1.0 ensures ((k as real) + d).Floor == k { }
lemma MulNonneg(a: real, b: real) requires a >= 0.0 && b >= 0.0 ensures a * b >= 0.0 { }
lemma MulMono(F: int, t: real) requires F >= 0 && 0.0 <= t <= 100.0 ensures 0.0 <= MulR(F as real / 100.0, t) <= F as real {
  var m := F as real / 100.0;
  MulNonneg(m, t);
  MulNonneg(m, 100.0 - t);
  assert m * (100.0 - t) == m * 100.0 - m * t;
  assert m * 100.0 == F as real;
}
lemma MulFin(x: real, y: real) requires -OVER < MulR(x, y) < OVER ensures Mul(Fin(x), Fin(y)) == Fin(MulR(x, y)) { reveal Mul(), Fix(); }
lemma DivFin(x: real, y: real) requires y != 0.0 && -OVER < x / y < OVER ensures Div(Fin(x), Fin(y)) == Fin(x / y) { reveal Div(), Fix(); }
lemma RoundFin(x: real, s: real, y: real) requires s > 0.0 && y == x * s && -OVER < y < OVER ensures Round(Fin(x), s) == Fin(((y + 0.5).Floor as real) / s) { reveal Round(), Fix(); }
lemma SubFin(x: real, y: real) requires -OVER < x - y < OVER ensures Sub(Fin(x), Fin(y)) == Fin(x - y) { reveal Sub(), AddN(), Fix(); assert Neg(Fin(y)) == Fin(-y); }
lemma NNMul(a: Num, b: Num) requires NN(a) && NN(b) ensures NN(Mul(a, b)) { reveal Mul(), Fix(); }
lemma NNDiv(a: Num) requires NN(a) ensures NN(Div(a, Fin(100.0))) { reveal Div(), Fix(); }
lemma NNRound(n: Num) requires NN(n) ensures NN(Round(n, 100.0)) && (Round(n, 100.0).Fin? ==> Cents(Round(n, 100.0))) {
  reveal Round(), Fix();
  if n.Fin? {
    var y := Fix(n.r * 100.0);
    if y.Fin? {
      assert y.r >= 0.0;
      var k: int := (y.r + 0.5).Floor;
      assert k >= 0;
      assert Round(n, 100.0) == Fin(k as real / 100.0);
      assert (k as real / 100.0) * 100.0 == k as real;
    } else { assert Round(n, 100.0) == y; }
  } else { assert Round(n, 100.0) == Fin(0.0); }
}
lemma NNMax(c: real, n: Num) requires c >= 0.0 && !n.NInf? ensures NN(MaxC(c, n)) { reveal MaxC(); }
lemma ClampRange(n: Num) ensures var c := MaxC(0.0, MinC(100.0, n)); c.NaN? || (c.Fin? && 0.0 <= c.r <= 100.0) { reveal MaxC(), MinC(); }
lemma ParamNotNInf(pp: Opt, key: seq<int>, d: Num) requires !d.NInf? ensures !Param(pp, key, d).NInf? { reveal Param(); }
lemma BufFin(F: int, t: real) requires F >= 0 && (F as real) < OVER && 0.0 <= t <= 100.0
  ensures var m := F as real / 100.0; Round(Div(Mul(Fin(m), Fin(t)), Fin(100.0)), 100.0) == Fin(((MulR(m, t)) + 0.5).Floor as real / 100.0)
{
  var m := F as real / 100.0;
  MulMono(F, t);
  var mt := MulR(m, t);
  MulFin(m, t);
  DivFin(mt, 100.0);
  assert (mt / 100.0) * 100.0 == mt;
  RoundFin(mt / 100.0, 100.0, mt);
}
lemma DelFin(F: int, B: int) requires 0 <= B <= F && (F as real) < OVER
  ensures Round(Sub(Fin(F as real / 100.0), Fin(B as real / 100.0)), 100.0) == Fin(F as real / 100.0 - B as real / 100.0)
{
  var D := F - B;
  assert F as real / 100.0 - B as real / 100.0 == D as real / 100.0;
  SubFin(F as real / 100.0, B as real / 100.0);
  assert (D as real / 100.0) * 100.0 == D as real;
  RoundFin(D as real / 100.0, 100.0, D as real);
  FloorInt(D, 0.5);
}
lemma BufFacts(F: int, t: Num)
  requires F >= 0 && (F as real) < OVER
  requires t.NaN? || (t.Fin? && 0.0 <= t.r <= 100.0)
  ensures var m := F as real / 100.0; var b := Round(Div(Mul(Fin(m), t), Fin(100.0)), 100.0); b.Fin? && 0.0 <= b.r <= m && Round(Sub(Fin(m), b), 100.0) == Fin(m - b.r)
{
  var m := F as real / 100.0;
  if t.Fin? {
    BufFin(F, t.r);
    MulMono(F, t.r);
    var mt := MulR(m, t.r);
    var B: int := (mt + 0.5).Floor;
    assert 0.0 <= mt <= F as real;
    assert (B as real) <= mt + 0.5 < (F as real) + 1.0;
    assert 0 <= B <= F;
    assert Round(Div(Mul(Fin(m), Fin(t.r)), Fin(100.0)), 100.0) == Fin(B as real / 100.0);
    DelFin(F, B);
  } else {
    reveal Round(), Div(), Mul();
    assert Round(Div(Mul(Fin(m), t), Fin(100.0)), 100.0) == Fin(0 as real / 100.0);
    DelFin(F, 0);
  }
}
lemma GBound(pp: Opt)
  ensures var o := Compute(pp); o.Ok? && o.maxSlash.Fin? && o.maxSlash.r * 100.0 < OVER ==> o.buffer.Fin? && o.del.Fin? && 0.0 <= o.buffer.r <= o.maxSlash.r && o.del.r == o.maxSlash.r - o.buffer.r
{
  var o := Compute(pp);
  if o.Ok? && o.maxSlash.Fin? && o.maxSlash.r * 100.0 < OVER {
    reveal Compute();
    var p := o.protocol;
    var d := DefOf(p).vals;
    var staked := MaxC(0.0, Param(pp, U("staked_eth"), Fin(32.0)));
    var eth := MaxC(0.01, Param(pp, U("eth_price_usd"), Fin(3500.0)));
    var mag := MaxC(0.0, MinC(100.0, Param(pp, U("slash_magnitude_pct"), d[4])));
    var tranche := MaxC(0.0, MinC(100.0, Param(pp, U("first_loss_tranche_pct"), d[5])));
    assert o.usd == Round(Mul(staked, eth), 100.0);
    assert o.maxSlash == Round(Div(Mul(o.usd, mag), Fin(100.0)), 100.0);
    assert o.buffer == Round(Div(Mul(o.maxSlash, tranche), Fin(100.0)), 100.0);
    assert o.del == Round(Sub(o.maxSlash, o.buffer), 100.0);
    ParamNotNInf(pp, U("staked_eth"), Fin(32.0)); ParamNotNInf(pp, U("eth_price_usd"), Fin(3500.0));
    NNMax(0.0, Param(pp, U("staked_eth"), Fin(32.0))); NNMax(0.01, Param(pp, U("eth_price_usd"), Fin(3500.0)));
    NNMul(staked, eth); NNRound(Mul(staked, eth));
    ClampRange(Param(pp, U("slash_magnitude_pct"), d[4])); ClampRange(Param(pp, U("first_loss_tranche_pct"), d[5]));
    NNMul(o.usd, mag); NNDiv(Mul(o.usd, mag)); NNRound(Div(Mul(o.usd, mag), Fin(100.0)));
    var F: int := (o.maxSlash.r * 100.0).Floor;
    assert F as real == o.maxSlash.r * 100.0;
    assert o.maxSlash.r == F as real / 100.0;
    BufFacts(F, tranche);
  }
}
lemma ParamAbsent(pp: Opt, key: seq<int>, d: Num) requires Field(pp, key) == None ensures Param(pp, key, d) == d { reveal Param(), ToNum(); }
lemma MaxFin(c: real, r: real) ensures MaxC(c, Fin(r)) == Fin(if r >= c then r else c) { reveal MaxC(); }
lemma MinFin(c: real, r: real) ensures MinC(c, Fin(r)) == Fin(if r <= c then r else c) { reveal MinC(); }
lemma AddFin(x: real, y: real) requires -OVER < x + y < OVER ensures AddN(Fin(x), Fin(y)) == Fin(x + y) { reveal AddN(), Fix(); }
// Witness: no input at all is the default EigenLayer case: 32 ETH at $3,500 is $112,000, a 6% gross APY of which
// 0.6 points go to the operator, leaving 5.4%.
lemma WitnessDefault()
  ensures var o := Compute(None); o.Ok? && o.protocol == U("eigenlayer") && o.usd == Fin(112000.0) && o.gross == Fin(6.0) && o.cut == Fin(0.6) && o.net == Fin(5.4) && o.note == AText(EIGEN_NOTE)
{
  ParamAbsent(None, U("staked_eth"), Fin(32.0)); ParamAbsent(None, U("eth_price_usd"), Fin(3500.0));
  ParamAbsent(None, U("base_staking_apy_pct"), Fin(3.5)); ParamAbsent(None, U("avs_reward_apy_pct"), Fin(2.5)); ParamAbsent(None, U("operator_fee_pct"), Fin(10.0));
  MaxFin(0.0, 32.0); MaxFin(0.01, 3500.0); MaxFin(0.0, 3.5); MaxFin(0.0, 2.5); MinFin(100.0, 10.0); MaxFin(0.0, 10.0);
  MulFin(32.0, 3500.0); RoundFin(112000.0, 100.0, 11200000.0);
  AddFin(3.5, 2.5); RoundFin(6.0, 10000.0, 60000.0);
  MulFin(6.0, 10.0); DivFin(60.0, 100.0); RoundFin(0.6, 10000.0, 6000.0);
  SubFin(6.0, 0.6); RoundFin(5.4, 10000.0, 54000.0);
  reveal Compute();
}
// Witness: a number as the protocol makes the kernel throw; "SymBiotic" is read as Symbiotic, with its 30% first-loss tranche.
lemma WitnessProtocol()
  ensures Compute(Some(JObj([(U("protocol"), JNum(7.0))]))).Rejected?
  ensures var o := Compute(Some(JObj([(U("protocol"), JStr(U("SymBiotic")))]))); o.Ok? && o.protocol == U("symbiotic") && o.tranche == Fin(30.0) && o.note == AText(SYM_NOTE)
{
  var pp := Some(JObj([(U("protocol"), JStr(U("SymBiotic")))]));
  assert LowerAll(U("SymBiotic")) == U("symbiotic");
  assert Field(pp, U("first_loss_tranche_pct")) == None;
  ParamAbsent(pp, U("first_loss_tranche_pct"), Fin(30.0));
  MinFin(100.0, 30.0); MaxFin(0.0, 30.0); RoundFin(30.0, 10000.0, 300000.0);
  reveal Compute();
}

// ---- Specification helpers, written separately from the model's functions. ----
function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}
opaque function SF(pp: Opt, key: seq<int>): Opt { match pp case Some(JObj(m)) => SFind(m, key) case _ => None }
opaque predicate STruthy(v: J) { v != JNull && v != JBool(false) && v != JNum(0.0) && v != JStr([]) }
function SLow(c: int): int { c + (if ('A' as int <= c <= 'Z' as int) || (0xC0 <= c <= 0xDE && c != 0xD7) then 32 else 0) }
opaque function SProto(pp: Opt): seq<int> {
  var p := SF(pp, U("protocol"));
  if p.Some? && STruthy(p.v) && p.v.JStr? then seq(|p.v.s|, i requires 0 <= i < |p.v.s| => SLow(p.v.s[i])) else U("eigenlayer")
}
// A JavaScript double: exact below the overflow bound, else infinite.
opaque function SFx(x: real): Num { if -OVER < x < OVER then Fin(x) else if x > 0.0 then PInf else NInf }
// safeNum(v, d): the field's Number() if it is a finite double, else d.
opaque function SArg(pp: Opt, key: seq<int>, d: Num): Num {
  var f := SF(pp, key);
  var n := if f.None? then NaN else ToNumber(f.v);
  if n.Fin? && -OVER < n.r < OVER then n else d
}
opaque function SLo(c: real, n: Num): Num { if n.NaN? || n.PInf? || (n.Fin? && n.r > c) then n else Fin(c) }
opaque function SHi(c: real, n: Num): Num { if n.NaN? || n.NInf? || (n.Fin? && n.r < c) then n else Fin(c) }
predicate SNeg(n: Num) { n.NInf? || (n.Fin? && n.r < 0.0) }
opaque function SMul(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? then NaN
  else if a.Fin? && b.Fin? then SFx(a.r * b.r)
  else if a == Fin(0.0) || b == Fin(0.0) then NaN
  else if SNeg(a) == SNeg(b) then PInf else NInf
}
opaque function SDiv(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? || (!a.Fin? && !b.Fin?) then NaN
  else if a.Fin? && b.Fin? then (if b.r != 0.0 then SFx(a.r / b.r) else if a.r == 0.0 then NaN else if a.r > 0.0 then PInf else NInf)
  else if a.Fin? then Fin(0.0)
  else if a.PInf? == (b.r >= 0.0) then PInf else NInf
}
opaque function SAdd(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? || (a.PInf? && b.NInf?) || (a.NInf? && b.PInf?) then NaN
  else if a.Fin? && b.Fin? then SFx(a.r + b.r)
  else if a.PInf? || b.PInf? then PInf else NInf
}
function SNg(n: Num): Num { if n.Fin? then Fin(0.0 - n.r) else if n.PInf? then NInf else if n.NInf? then PInf else NaN }
function SSub(a: Num, b: Num): Num { SAdd(a, SNg(b)) }
// isFinite(v) ? Math.round(v * s) / s : 0, with Math.round(y) = floor(y + 1/2).
opaque function SR(n: Num, s: real): Num requires s > 0.0 {
  if !n.Fin? then Fin(0.0) else var y := n.r * s; if y >= OVER then PInf else if y <= -OVER then NInf else Fin(((y + 1.0 / 2.0).Floor as real) / s)
}
// The protocol table's six defaults: base APY, operator fee, AVS APY, slashing risk, slash magnitude, first-loss tranche.
opaque function SDef(p: seq<int>, k: int): Num requires 0 <= k < 6 {
  if p == U("symbiotic") then Fin([3.5, 10.0, 3.0, 0.3, 0.5, 30.0][k])
  else if p == U("constructor") || p == U("__proto__") then NaN
  else Fin([3.5, 10.0, 2.5, 0.5, 1.0, 0.0][k])
}
const SKEYS: seq<seq<int>> := [U("base_staking_apy_pct"), U("operator_fee_pct"), U("avs_reward_apy_pct"), U("slashing_risk_pct"), U("slash_magnitude_pct"), U("first_loss_tranche_pct")]
// The k-th declared percentage: at least 0, and at most 100 except for the two APYs.
opaque function SV(pp: Opt, p: seq<int>, k: int): Num requires 0 <= k < 6 {
  var a := SArg(pp, SKEYS[k], SDef(p, k));
  if k == 0 || k == 2 then SLo(0.0, a) else SLo(0.0, SHi(100.0, a))
}
opaque function SStk(pp: Opt): Num { SLo(0.0, SArg(pp, U("staked_eth"), Fin(32.0))) }
opaque function SEth(pp: Opt): Num { SLo(1.0 / 100.0, SArg(pp, U("eth_price_usd"), Fin(3500.0))) }
opaque function SIns(pp: Opt): Num { SLo(0.0, SHi(50.0, SArg(pp, U("insurance_premium_pct_of_rewards"), Fin(1.0 / 2.0)))) }
// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}

function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}

function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }

function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}

function Add(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fin(x + y)
}

// Math.round(x * 1e6) / 1e6: floor(x * 10^6 + 1/2) / 10^6.
function RoundMicro(n: Num): Num {
  match n case Fin(x) => Fin(((x * 1000000.0 + 0.5).Floor as real) / 1000000.0) case other => other
}
