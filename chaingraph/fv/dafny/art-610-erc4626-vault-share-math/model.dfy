// Dafny model of compute() for art-610-erc4626-vault-share-math.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// All arithmetic is on exact integers, as the kernel's BigInt arithmetic is.

datatype J = JNull | JBool(b: bool) | JNum(num: int, den: nat) | JNaN | JInf | JNegInf | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)

datatype Conv = Conv(op: seq<int>, toShares: bool, input: int, output: MInt, up: bool, rule: seq<int>, other: MInt, changes: bool)
datatype Fee = Fee(bps: int, total: bool, base: int, amount: int, net: int)
datatype MFee = NoFee | AFee(f: Fee)
datatype RT = RTUndef(ain: int) | RTDef(ain: int, minted: int, aout: int, loss: int, lossBps: int, ta2: int, ts2: int, zero: bool)
datatype MRT = NoRT | ART(r: RT)
datatype Drift = DUndef | DDef(rateA: int, rateB: int, dir: seq<int>, bps: MInt)
datatype MDrift = NoDrift | ADrift(d: Drift)
datatype Row = Row(op: seq<int>, up: bool, rule: seq<int>)

datatype Out = Out(refused: bool, reasons: seq<seq<int>>, chain: MText, network: MText, ta: int, ts: int, virt: bool, offset: int, vshares: int, vassets: int,
  convs: seq<Conv>, fee: MFee, rt: MRT, drift: MDrift, table: seq<Row>, note: seq<int>, fee_note: seq<int>, rt_note: seq<int>, rt_undef_note: seq<int>,
  drift_note: seq<int>, drift_undef_note: seq<int>)

const SCOPE_NOTE: seq<int> := U("Recomputes ERC-4626 share/asset conversions from caller-declared vault state, applying the per-function rounding directions ERC-4626 mandates (convertToShares/convertToAssets/previewDeposit/previewRedeem round down; previewMint/previewWithdraw round up) and reporting the direction used for each. This kernel does NOT read any chain: it cannot know whether the declared total_assets/total_supply match any deployed vault, whether that vault's own implementation actually applies these directions, whether a rate change between two declared snapshots came from yield, loss, donation or an attack, or whether the declared fee basis points are the fee a vault really charges. Round-trip loss and zero-share-mint findings are properties of the declared numbers under the standard's arithmetic, not an audit of any deployment.")
const FEE_NOTE: seq<int> := U("ERC-4626 mandates no fee formula. This applies the OpenZeppelin ERC4626Fees shapes (_feeOnRaw / _feeOnTotal), both rounding up, over the declared fee_bps.")
const RT_NOTE: seq<int> := U("Deposit uses previewDeposit (round down), redeem uses previewRedeem (round down) against the post-deposit state. loss_bps rounds up, so a non-zero loss never reports as 0 bps. A zero_share_mint means the deposit bought no shares at all -- the first-depositor/inflation-attack outcome.")
const RT_UNDEF_NOTE: seq<int> := U("Round trip undefined: with virtual_amounts off, either the deposit ratio or the post-deposit redeem ratio has a zero denominator, so no share price exists to round trip through.")
const DRIFT_NOTE: seq<int> := U("Rate is assets per 1e18 shares, floored. drift_bps is signed and floored toward zero in magnitude. This kernel cannot know whether a drift came from yield, loss, a donation, or an attack.")
const DRIFT_UNDEF_NOTE: seq<int> := U("Rate undefined: a snapshot has zero shares and virtual_amounts is false.")
const RULE_CONVERT: seq<int> := U("MUST round down towards 0")
const RULE_DEPOSIT: seq<int> := U("MUST return as close to and no more than the exact amount of Vault shares that would be minted in a deposit call")
const RULE_MINT: seq<int> := U("MUST return as close to and no fewer than the exact amount of assets that would be deposited in a mint call")
const RULE_WITHDRAW: seq<int> := U("MUST return as close to and no fewer than the exact amount of Vault shares that would be burned in a withdraw call")
const RULE_REDEEM: seq<int> := U("MUST return as close to and no more than the exact amount of assets that would be withdrawn in a redeem call")
const TABLE: seq<Row> := [Row(U("convertToAssets"), false, RULE_CONVERT), Row(U("convertToShares"), false, RULE_CONVERT), Row(U("previewDeposit"), false, RULE_DEPOSIT), Row(U("previewMint"), true, RULE_MINT), Row(U("previewRedeem"), false, RULE_REDEEM), Row(U("previewWithdraw"), true, RULE_WITHDRAW)]

const MAX_UINT256: int := 115792089237316195423570985008687907853269984665640564039457584007913129639935
const BPS: int := 10000
const RATE_SCALE: int := 1000000000000000000

function Pow(b: nat, e: nat): nat ensures b >= 1 ==> Pow(b, e) >= 1 decreases e { if e == 0 then 1 else b * Pow(b, e - 1) }

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}

function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }

predicate Nullish(v: Opt) { v.None? || v.v == JNull }

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

predicate IsDec(c: int) { '0' as int <= c <= '9' as int }
predicate IsHex(c: int) { IsDec(c) || ('a' as int <= c <= 'f' as int) || ('A' as int <= c <= 'F' as int) }
function HexVal(c: int): int { if IsDec(c) then c - '0' as int else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10 else c - 'A' as int + 10 }

function DecOf(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDec(s[i]) ensures DecOf(s) >= 0 decreases |s| { if |s| == 0 then 0 else assert IsDec(s[|s| - 1]); DecOf(s[..|s| - 1]) * 10 + (s[|s| - 1] - '0' as int) }
function HexOf(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsHex(s[i]) ensures HexOf(s) >= 0 decreases |s| { if |s| == 0 then 0 else assert IsHex(s[|s| - 1]); HexOf(s[..|s| - 1]) * 16 + HexVal(s[|s| - 1]) }

// parseUint: an integral non-negative JSON number as it is; text trimmed, then 0x-hex or decimal digits up to 2^256 - 1.
function ParseUint(v: Opt): MInt
  ensures ParseUint(v).AnInt? ==> ParseUint(v).n >= 0
{
  if v.Some? && v.v.JNum? then (if v.v.den > 0 && v.v.num >= 0 && v.v.num % v.v.den == 0 then AnInt(v.v.num / v.v.den) else NoInt)
  else if v.Some? && v.v.JStr? then
    var t := Trim(v.v.s);
    if |t| > 2 && t[0] == '0' as int && t[1] == 'x' as int && (forall i :: 2 <= i < |t| ==> IsHex(t[i])) then (if HexOf(t[2..]) <= MAX_UINT256 then AnInt(HexOf(t[2..])) else NoInt)
    else if |t| > 0 && (forall i :: 0 <= i < |t| ==> IsDec(t[i])) then (if DecOf(t) <= MAX_UINT256 then AnInt(DecOf(t)) else NoInt)
    else NoInt
  else NoInt
}

// str(v, fallback): trimmed non-empty text, or nothing.
function Str(v: Opt): MText { if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then AText(Trim(v.v.s)) else NoText }

function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }

function Div(p: int, d: int, up: bool): int requires d > 0 ensures p >= 0 ==> Div(p, d, up) >= 0 { if up && (p / d) * d != p then p / d + 1 else p / d }

const OPS: seq<seq<int>> := [U("convertToShares"), U("convertToAssets"), U("previewDeposit"), U("previewMint"), U("previewWithdraw"), U("previewRedeem")]

predicate OpUp(op: seq<int>) { op == U("previewMint") || op == U("previewWithdraw") }
predicate OpToShares(op: seq<int>) { op == U("convertToShares") || op == U("previewDeposit") || op == U("previewWithdraw") }
function OpRule(op: seq<int>): seq<int> {
  if op == U("convertToShares") || op == U("convertToAssets") then RULE_CONVERT else if op == U("previewDeposit") then RULE_DEPOSIT
  else if op == U("previewMint") then RULE_MINT else if op == U("previewWithdraw") then RULE_WITHDRAW else RULE_REDEEM
}

datatype POp = POp(op: seq<int>, amount: nat)
datatype Parsed = Parsed(ops: seq<POp>, reasons: seq<seq<int>>)

function ParseOps(a: seq<J>, i: nat): Parsed decreases |a| - i {
  if i >= |a| then Parsed([], []) else
  var e := Some(a[i]);
  var name := if e.v.JObj? then Str(Get(e, U("op"))) else NoText;
  var rest := ParseOps(a, i + 1);
  if name.NoText? || name.t !in OPS then Parsed(rest.ops, [U("operations[") + IntStr(i) + U("].op must be one of convertToShares, convertToAssets, previewDeposit, previewMint, previewWithdraw, previewRedeem")] + rest.reasons)
  else if ParseUint(Get(e, U("amount"))).NoInt? then Parsed(rest.ops, [U("operations[") + IntStr(i) + U("].amount must be a non-negative uint256, as a decimal or 0x-hex string")] + rest.reasons)
  else Parsed([POp(name.t, ParseUint(Get(e, U("amount"))).n)] + rest.ops, rest.reasons)
}

datatype Inp = Inp(ta: MInt, ts: MInt, virt: bool, offset: int, ops: Parsed, opsArr: bool, feeBps: MInt, feeTotal: bool, rta: MInt, snap: MSnap, reasons: seq<seq<int>>)
datatype MSnap = NoSnap | ASnap(ta: int, ts: int)

function Reasons(pp: Opt): seq<seq<int>> {
  var ta := ParseUint(Get(pp, U("total_assets"))); var ts := ParseUint(Get(pp, U("total_supply")));
  var dov := Get(pp, U("decimals_offset")); var d := ParseUint(dov);
  var ov := Get(pp, U("operations"));
  var fv := Get(pp, U("fee_bps")); var f := ParseUint(fv); var bv := Str(Get(pp, U("fee_basis")));
  var rv := Get(pp, U("round_trip_assets"));
  var sv := Get(pp, U("snapshot_b"));
  (if ta.NoInt? then [U("total_assets is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else [])
  + (if ts.NoInt? then [U("total_supply is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else [])
  + (if !Nullish(dov) && (d.NoInt? || d.n > 36) then [U("decimals_offset, if supplied, must be an integer 0..36")] else [])
  + (if !Nullish(ov) && !ov.v.JArr? then [U("operations, if supplied, must be an array of {op, amount} entries")] else [])
  + (if !Nullish(ov) && ov.v.JArr? then ParseOps(ov.v.a, 0).reasons else [])
  + (if !Nullish(fv) && (f.NoInt? || f.n > BPS) then [U("fee_bps, if supplied, must be an integer 0..10000")] else [])
  + (if !Nullish(fv) && bv.AText? && bv.t != U("raw") && bv.t != U("total") then [U("fee_basis, if supplied, must be \"raw\" (fee charged on top of the amount) or \"total\" (fee carved out of the amount)")] else [])
  + (if !Nullish(rv) && ParseUint(rv).NoInt? then [U("round_trip_assets, if supplied, must be a non-negative uint256, as a decimal or 0x-hex string")] else [])
  + (if !Nullish(sv) && !sv.v.JObj? then [U("snapshot_b, if supplied, must be an object with total_assets and total_supply")]
     else if !Nullish(sv) && (ParseUint(Get(sv, U("total_assets"))).NoInt? || ParseUint(Get(sv, U("total_supply"))).NoInt?) then [U("snapshot_b.total_assets and snapshot_b.total_supply must each be a non-negative uint256")] else [])
}

// toShares and toAssets with the virtual terms; NoInt where the denominator is 0.
function ToShares(a: int, up: bool, ta: int, ts: int, vo: int, va: int): MInt requires a >= 0 && ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 ensures ToShares(a, up, ta, ts, vo, va).AnInt? ==> ToShares(a, up, ta, ts, vo, va).n >= 0 { if ta + va > 0 then AnInt(Div(a * (ts + vo), ta + va, up)) else NoInt }
function ToAssets(s: int, up: bool, ta: int, ts: int, vo: int, va: int): MInt requires s >= 0 && ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 ensures ToAssets(s, up, ta, ts, vo, va).AnInt? ==> ToAssets(s, up, ta, ts, vo, va).n >= 0 { if ts + vo > 0 then AnInt(Div(s * (ta + va), ts + vo, up)) else NoInt }

function Conversion(o: POp, ta: int, ts: int, vo: int, va: int): Conv requires ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 {
  var up := OpUp(o.op);
  var out := if OpToShares(o.op) then ToShares(o.amount, up, ta, ts, vo, va) else ToAssets(o.amount, up, ta, ts, vo, va);
  var other := if OpToShares(o.op) then ToShares(o.amount, !up, ta, ts, vo, va) else ToAssets(o.amount, !up, ta, ts, vo, va);
  Conv(o.op, OpToShares(o.op), o.amount, out, up, OpRule(o.op), other, out.AnInt? && other.AnInt? && out.n != other.n)
}

function Conversions(ops: seq<POp>, ta: int, ts: int, vo: int, va: int): seq<Conv> requires ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 decreases |ops| {
  if |ops| == 0 then [] else [Conversion(ops[0], ta, ts, vo, va)] + Conversions(ops[1..], ta, ts, vo, va)
}

function RoundTrip(a: int, ta: int, ts: int, vo: int, va: int): RT requires a >= 0 && ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 {
  var sm := ToShares(a, false, ta, ts, vo, va);
  if sm.NoInt? || ts + sm.n + vo == 0 then RTUndef(a)
  else
    var ta2 := ta + a; var ts2 := ts + sm.n;
    var aout := Div(sm.n * (ta2 + va), ts2 + vo, false);
    var loss := if a >= aout then a - aout else 0;
    RTDef(a, sm.n, aout, loss, if a == 0 then 0 else Div(loss * BPS, a, true), ta2, ts2, a > 0 && sm.n == 0)
}

function RateDrift(ta: int, ts: int, tb: int, sb: int, vo: int, va: int): Drift requires ta >= 0 && ts >= 0 && tb >= 0 && sb >= 0 && vo >= 0 && va >= 0 {
  if ts + vo <= 0 || sb + vo <= 0 then DUndef
  else
    var ra := Div((ta + va) * RATE_SCALE, ts + vo, false);
    var rb := Div((tb + va) * RATE_SCALE, sb + vo, false);
    var bps := if ra != 0 then (var diff := if rb >= ra then rb - ra else ra - rb; var mag := Div(diff * BPS, ra, false); AnInt(if rb >= ra then mag else -mag)) else NoInt;
    DDef(ra, rb, if rb > ra then U("up") else if rb < ra then U("down") else U("flat"), bps)
}

// pp is replaced by {} unless it is an object (an array is an object to JavaScript, with none of the named members).
function Norm(pp0: Opt): Opt { if pp0.Some? && (pp0.v.JObj? || pp0.v.JArr?) then pp0 else Some(JObj([])) }

opaque function Compute(pp0: Opt): Out {
  var pp := Norm(pp0);
  var reasons := Reasons(pp);
  if |reasons| > 0 then
    Out(true, reasons, NoText, NoText, 0, 0, false, 0, 0, 0, [], NoFee, NoRT, NoDrift, [], SCOPE_NOTE, FEE_NOTE, RT_NOTE, RT_UNDEF_NOTE, DRIFT_NOTE, DRIFT_UNDEF_NOTE)
  else
    var ta := ParseUint(Get(pp, U("total_assets"))).n; var ts := ParseUint(Get(pp, U("total_supply"))).n;
    var virt := Get(pp, U("virtual_amounts")) != Some(JBool(false));
    var dov := Get(pp, U("decimals_offset"));
    var offset := if Nullish(dov) then 0 else ParseUint(dov).n;
    var ov := Get(pp, U("operations"));
    var ops := if !Nullish(ov) then ParseOps(ov.v.a, 0).ops else [];
    var vo := if virt then Pow(10, offset) else 0;
    var va := if virt then 1 else 0;
    var fv := Get(pp, U("fee_bps"));
    var rv := Get(pp, U("round_trip_assets"));
    var rta := if Nullish(rv) then NoInt else ParseUint(rv);
    var fee := if Nullish(fv) then NoFee else
      var bps := ParseUint(fv).n;
      var total := Str(Get(pp, U("fee_basis"))) == AText(U("total"));
      var base := if rta.AnInt? then rta.n else if |ops| > 0 then ops[0].amount else 0;
      var amt := if total then Div(base * bps, bps + BPS, true) else Div(base * bps, BPS, true);
      AFee(Fee(bps, total, base, amt, if base >= amt then base - amt else 0));
    var sv := Get(pp, U("snapshot_b"));
    var drift := if Nullish(sv) then NoDrift else ADrift(RateDrift(ta, ts, ParseUint(Get(sv, U("total_assets"))).n, ParseUint(Get(sv, U("total_supply"))).n, vo, va));
    Out(false, [], Str(Get(pp, U("chain_id"))), Str(Get(pp, U("network_label"))), ta, ts, virt, offset, vo, va,
      Conversions(ops, ta, ts, vo, va), fee, if rta.AnInt? then ART(RoundTrip(rta.n, ta, ts, vo, va)) else NoRT, drift, TABLE,
      SCOPE_NOTE, FEE_NOTE, RT_NOTE, RT_UNDEF_NOTE, DRIFT_NOTE, DRIFT_UNDEF_NOTE)
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); o.refused <==> |o.reasons| > 0
  ensures var o := Compute(pp); o.reasons == (if SReadUint(SMem(pp, U("total_assets"))).NoInt? then [U("total_assets is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SReadUint(SMem(pp, U("total_supply"))).NoInt? then [U("total_supply is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("decimals_offset"))) && (SReadUint(SMem(pp, U("decimals_offset"))).NoInt? || SReadUint(SMem(pp, U("decimals_offset"))).n > 36) then [U("decimals_offset, if supplied, must be an integer 0..36")] else []) + (if SGiven(SMem(pp, U("operations"))) && !SIsArr(SMem(pp, U("operations"))) then [U("operations, if supplied, must be an array of {op, amount} entries")] else []) + (if SGiven(SMem(pp, U("operations"))) && SIsArr(SMem(pp, U("operations"))) then SOpReasons(SArr(SMem(pp, U("operations"))), 0) else []) + (if SGiven(SMem(pp, U("fee_bps"))) && (SReadUint(SMem(pp, U("fee_bps"))).NoInt? || SReadUint(SMem(pp, U("fee_bps"))).n > 10000) then [U("fee_bps, if supplied, must be an integer 0..10000")] else []) + (if SGiven(SMem(pp, U("fee_bps"))) && SReadStr(SMem(pp, U("fee_basis"))).AText? && SReadStr(SMem(pp, U("fee_basis"))).t != U("raw") && SReadStr(SMem(pp, U("fee_basis"))).t != U("total") then [U("fee_basis, if supplied, must be \"raw\" (fee charged on top of the amount) or \"total\" (fee carved out of the amount)")] else []) + (if SGiven(SMem(pp, U("round_trip_assets"))) && SReadUint(SMem(pp, U("round_trip_assets"))).NoInt? then [U("round_trip_assets, if supplied, must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("snapshot_b"))) && !SObj(SMem(pp, U("snapshot_b"))) then [U("snapshot_b, if supplied, must be an object with total_assets and total_supply")] else if SGiven(SMem(pp, U("snapshot_b"))) && (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).NoInt? || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).NoInt?) then [U("snapshot_b.total_assets and snapshot_b.total_supply must each be a non-negative uint256")] else [])
  ensures var o := Compute(pp); o.refused ==> o.convs == [] && o.fee == NoFee && o.rt == NoRT && o.drift == NoDrift && o.table == [] && o.chain == NoText && o.network == NoText
  ensures var o := Compute(pp); o.note == SCOPE_NOTE && o.fee_note == FEE_NOTE && o.rt_note == RT_NOTE && o.rt_undef_note == RT_UNDEF_NOTE && o.drift_note == DRIFT_NOTE && o.drift_undef_note == DRIFT_UNDEF_NOTE
  ensures var o := Compute(pp); !o.refused ==> o.chain == SReadStr(SMem(pp, U("chain_id"))) && o.network == SReadStr(SMem(pp, U("network_label")))
  ensures var o := Compute(pp); !o.refused ==> SReadUint(SMem(pp, U("total_assets"))).AnInt? && o.ta == SReadUint(SMem(pp, U("total_assets"))).n && SReadUint(SMem(pp, U("total_supply"))).AnInt? && o.ts == SReadUint(SMem(pp, U("total_supply"))).n && (if SGiven(SMem(pp, U("decimals_offset"))) then SReadUint(SMem(pp, U("decimals_offset"))).AnInt? && o.offset == SReadUint(SMem(pp, U("decimals_offset"))).n else o.offset == 0) && 0 <= o.offset <= 36
  ensures var o := Compute(pp); !o.refused ==> (o.virt <==> SMem(pp, U("virtual_amounts")) != Some(JBool(false))) && o.vassets == (if o.virt then 1 else 0) && o.vshares == (if o.virt && 0 <= o.offset then STen(o.offset) else 0)
  ensures var o := Compute(pp); !o.refused ==> o.table == [Row(U("convertToAssets"), false, RULE_CONVERT), Row(U("convertToShares"), false, RULE_CONVERT), Row(U("previewDeposit"), false, RULE_DEPOSIT), Row(U("previewMint"), true, RULE_MINT), Row(U("previewRedeem"), false, RULE_REDEEM), Row(U("previewWithdraw"), true, RULE_WITHDRAW)]
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SObj(), SIsArr(), SReadUint(), SReadStr(), SOpReasons(), SOpRule();
  reveal Compute();
  MemSame(pp, U("total_assets")); MemSame(pp, U("total_supply")); MemSame(pp, U("virtual_amounts")); MemSame(pp, U("decimals_offset"));
  MemSame(pp, U("operations")); MemSame(pp, U("fee_bps")); MemSame(pp, U("fee_basis")); MemSame(pp, U("round_trip_assets"));
  MemSame(pp, U("snapshot_b")); MemSame(pp, U("chain_id")); MemSame(pp, U("network_label"));
  var q := Norm(pp);
  var sv := Get(q, U("snapshot_b"));
  if !Nullish(sv) && sv.v.JObj? {
    MemSame(sv, U("total_assets"));
    MemSame(sv, U("total_supply"));
  }
  var ov := Get(q, U("operations"));
  if !Nullish(ov) && ov.v.JArr? {
    OpReasonsSame(ov.v.a, 0);
  }
  var dov := Get(q, U("decimals_offset"));
  if |Reasons(q)| == 0 && !Nullish(dov) { TenSame(ParseUint(dov).n); } else { TenSame(0); }
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.convs| == |SArr(SMem(pp, U("operations")))| && forall i :: 0 <= i < |o.convs| ==> SObj(Some(SArr(SMem(pp, U("operations")))[i])) && SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).AText? && SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).AnInt? && o.convs[i].op == SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).t && o.convs[i].input == SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).n && o.convs[i].rule == SOpRule(o.convs[i].op)
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SObj(), SIsArr(), SReadUint(), SReadStr(), SOpReasons(), SOpRule();
  reveal Compute();
  MemSame(pp, U("operations"));
  var q := Norm(pp);
  var ov := Get(q, U("operations"));
  if |Reasons(q)| == 0 && !Nullish(ov) {
    ParseOpsFacts(ov.v.a, 0);
    ParseOpsLen(ov.v.a, 0);
    var ta := ParseUint(Get(q, U("total_assets"))).n; var ts := ParseUint(Get(q, U("total_supply"))).n;
    var virt := Get(q, U("virtual_amounts")) != Some(JBool(false));
    var offset := if Nullish(Get(q, U("decimals_offset"))) then 0 else ParseUint(Get(q, U("decimals_offset"))).n;
    var vo := if virt then Pow(10, offset) else 0;
    var va := if virt then 1 else 0;
    ConvsShape(ParseOps(ov.v.a, 0).ops, ta, ts, vo, va);
    forall i | 0 <= i < |ov.v.a|
      ensures SObj(Some(ov.v.a[i])) && SReadStr(SMem(Some(ov.v.a[i]), U("op"))).AText? && SReadUint(SMem(Some(ov.v.a[i]), U("amount"))).AnInt?
      ensures Conversions(ParseOps(ov.v.a, 0).ops, ta, ts, vo, va)[i].op == SReadStr(SMem(Some(ov.v.a[i]), U("op"))).t
      ensures Conversions(ParseOps(ov.v.a, 0).ops, ta, ts, vo, va)[i].input == SReadUint(SMem(Some(ov.v.a[i]), U("amount"))).n
      ensures Conversions(ParseOps(ov.v.a, 0).ops, ta, ts, vo, va)[i].rule == SOpRule(Conversions(ParseOps(ov.v.a, 0).ops, ta, ts, vo, va)[i].op)
    {
      ParseOpsAt(ov.v.a, 0, i);
      MemSame(Some(ov.v.a[i]), U("op"));
      MemSame(Some(ov.v.a[i]), U("amount"));
    }
  }
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs ==> c.op in SALLOPS && (c.up <==> c.op in SUPOPS) && (c.toShares <==> c.op in SSHAREOPS) && c.input >= 0
  ensures var o := Compute(pp); forall c :: c in o.convs ==> (c.output.AnInt? <==> SDen(o, c) > 0) && (c.other.AnInt? <==> SDen(o, c) > 0)
  ensures var o := Compute(pp); forall c :: c in o.convs ==> (c.changes <==> c.output.AnInt? && c.output != c.other) && (c.output.AnInt? && c.other.AnInt? ==> 0 <= (if c.up then c.output.n - c.other.n else c.other.n - c.output.n) <= 1)
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj();
  reveal Compute();
  var q := Norm(pp);
  var o := Compute(pp);
  if |Reasons(q)| == 0 {
    var ov := Get(q, U("operations"));
    var ops := if !Nullish(ov) then ParseOps(ov.v.a, 0).ops else [];
    if !Nullish(ov) { ParseOpsFacts(ov.v.a, 0); }
    ConvsAll(ops, o.ta, o.ts, o.vshares, o.vassets);
    assert o.convs == Conversions(ops, o.ta, o.ts, o.vshares, o.vassets);
    forall c | c in o.convs ensures ConvOk(c, SNum(o, c), SDen(o, c)) { }
  }
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.minted, o.rt.r.ain * (o.ts + o.vshares), o.ta + o.vassets) && o.rt.r.ta2 == o.ta + o.rt.r.ain && o.rt.r.ts2 == o.ts + o.rt.r.minted
  ensures var o := Compute(pp); o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.aout, o.rt.r.minted * (o.rt.r.ta2 + o.vassets), o.rt.r.ts2 + o.vshares) && 0 <= o.rt.r.aout <= o.rt.r.ain && o.rt.r.loss == o.rt.r.ain - o.rt.r.aout
  ensures var o := Compute(pp); o.rt.ART? && o.rt.r.RTDef? ==> (o.rt.r.zero <==> o.rt.r.ain > 0 && o.rt.r.minted == 0) && 0 <= o.rt.r.lossBps <= 10000 && (o.rt.r.ain > 0 ==> SCeil(o.rt.r.lossBps, o.rt.r.loss * 10000, o.rt.r.ain)) && (o.rt.r.ain == 0 ==> o.rt.r.lossBps == 0)
  ensures var o := Compute(pp); !o.refused ==> (o.rt.ART? <==> SGiven(SMem(pp, U("round_trip_assets")))) && (o.rt.ART? ==> SReadUint(SMem(pp, U("round_trip_assets"))).AnInt? && o.rt.r.ain == SReadUint(SMem(pp, U("round_trip_assets"))).n && (o.rt.r.RTUndef? <==> !o.virt && (o.ta == 0 || o.ts == 0)))
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SObj(), SIsArr(), SReadUint(), SReadStr(), SOpReasons(), SOpRule();
  reveal Compute();
  MemSame(pp, U("round_trip_assets"));
  var q := Norm(pp);
  var o := Compute(pp);
  var rv := Get(q, U("round_trip_assets"));
  if |Reasons(q)| == 0 && !Nullish(rv) { RTFacts(ParseUint(rv).n, o.ta, o.ts, o.vshares, o.vassets); }
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); o.fee.AFee? ==> SReadUint(SMem(pp, U("fee_bps"))).AnInt? && o.fee.f.bps == SReadUint(SMem(pp, U("fee_bps"))).n && 0 <= o.fee.f.bps <= 10000 && (o.fee.f.total <==> SReadStr(SMem(pp, U("fee_basis"))) == AText(U("total"))) && SCeil(o.fee.f.amount, o.fee.f.base * o.fee.f.bps, if o.fee.f.total then o.fee.f.bps + 10000 else 10000) && 0 <= o.fee.f.amount <= o.fee.f.base && o.fee.f.net == o.fee.f.base - o.fee.f.amount
  ensures var o := Compute(pp); o.fee.AFee? ==> o.fee.f.base == (if o.rt.ART? then o.rt.r.ain else if |o.convs| > 0 then o.convs[0].input else 0)
  ensures var o := Compute(pp); !o.refused ==> (o.fee.AFee? <==> SGiven(SMem(pp, U("fee_bps")))) && (o.drift.ADrift? <==> SGiven(SMem(pp, U("snapshot_b"))))
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SObj(), SIsArr(), SReadUint(), SReadStr(), SOpReasons(), SOpRule();
  reveal Compute();
  MemSame(pp, U("fee_bps")); MemSame(pp, U("fee_basis")); MemSame(pp, U("snapshot_b")); MemSame(pp, U("round_trip_assets"));
  var q := Norm(pp);
  var o := Compute(pp);
  var fv := Get(q, U("fee_bps"));
  if |Reasons(q)| == 0 {
    var ov := Get(q, U("operations"));
    var ops := if !Nullish(ov) then ParseOps(ov.v.a, 0).ops else [];
    ConvsShape(ops, o.ta, o.ts, o.vshares, o.vassets);
    if !Nullish(fv) {
      var rv := Get(q, U("round_trip_assets"));
      var rta := if Nullish(rv) then NoInt else ParseUint(rv);
      var base := if rta.AnInt? then rta.n else if |ops| > 0 then ops[0].amount else 0;
      FeeFacts(base, ParseUint(fv).n, Str(Get(q, U("fee_basis"))) == AText(U("total")));
    }
  }
}

lemma HF(pp: Opt)
  ensures var o := Compute(pp); o.drift.ADrift? && o.drift.d.DDef? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).AnInt? && SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && SFloor(o.drift.d.rateA, (o.ta + o.vassets) * 1000000000000000000, o.ts + o.vshares) && SFloor(o.drift.d.rateB, (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).n + o.vassets) * 1000000000000000000, SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares) && o.drift.d.dir == (if o.drift.d.rateB > o.drift.d.rateA then U("up") else if o.drift.d.rateB < o.drift.d.rateA then U("down") else U("flat"))
  ensures var o := Compute(pp); o.drift.ADrift? && o.drift.d.DDef? ==> (o.drift.d.bps.AnInt? <==> o.drift.d.rateA != 0) && (o.drift.d.bps.AnInt? ==> (o.drift.d.bps.n >= 0 <==> o.drift.d.rateB >= o.drift.d.rateA || o.drift.d.bps.n == 0) && SFloor(if o.drift.d.bps.n >= 0 then o.drift.d.bps.n else -o.drift.d.bps.n, (if o.drift.d.rateB >= o.drift.d.rateA then o.drift.d.rateB - o.drift.d.rateA else o.drift.d.rateA - o.drift.d.rateB) * 10000, o.drift.d.rateA))
  ensures var o := Compute(pp); o.drift.ADrift? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && (o.drift.d.DUndef? <==> o.ts + o.vshares == 0 || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares == 0)
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SObj(), SIsArr(), SReadUint(), SReadStr(), SOpReasons(), SOpRule();
  reveal Compute();
  MemSame(pp, U("snapshot_b"));
  var q := Norm(pp);
  var o := Compute(pp);
  var sv := Get(q, U("snapshot_b"));
  if |Reasons(q)| == 0 && !Nullish(sv) {
    MemSame(sv, U("total_assets"));
    MemSame(sv, U("total_supply"));
    DriftFacts(o.ta, o.ts, ParseUint(Get(sv, U("total_assets"))).n, ParseUint(Get(sv, U("total_supply"))).n, o.vshares, o.vassets);
  }
}

lemma HG(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs && c.output.AnInt? && !c.up ==> SFloor(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SCeil(c.other.n, c.input * SNum(o, c), SDen(o, c))
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj();
  reveal Compute();
  var q := Norm(pp);
  var o := Compute(pp);
  if |Reasons(q)| == 0 {
    var ov := Get(q, U("operations"));
    var ops := if !Nullish(ov) then ParseOps(ov.v.a, 0).ops else [];
    if !Nullish(ov) { ParseOpsFacts(ov.v.a, 0); }
    ConvsAll(ops, o.ta, o.ts, o.vshares, o.vassets);
    assert o.convs == Conversions(ops, o.ta, o.ts, o.vshares, o.vassets);
    forall c | c in o.convs ensures ConvOk(c, SNum(o, c), SDen(o, c)) { }
  }
}

lemma HH(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs && c.output.AnInt? && c.up ==> SCeil(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SFloor(c.other.n, c.input * SNum(o, c), SDen(o, c))
{
  reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj();
  reveal Compute();
  var q := Norm(pp);
  var o := Compute(pp);
  if |Reasons(q)| == 0 {
    var ov := Get(q, U("operations"));
    var ops := if !Nullish(ov) then ParseOps(ov.v.a, 0).ops else [];
    if !Nullish(ov) { ParseOpsFacts(ov.v.a, 0); }
    ConvsAll(ops, o.ta, o.ts, o.vshares, o.vassets);
    assert o.convs == Conversions(ops, o.ta, o.ts, o.vshares, o.vassets);
    forall c | c in o.convs ensures ConvOk(c, SNum(o, c), SDen(o, c)) { }
  }
}

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.refused <==> |o.reasons| > 0
{
  HA(pp);
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); o.refused ==> o.convs == [] && o.fee == NoFee && o.rt == NoRT && o.drift == NoDrift && o.table == [] && o.chain == NoText && o.network == NoText
{
  HA(pp);
}

lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.note == SCOPE_NOTE && o.fee_note == FEE_NOTE && o.rt_note == RT_NOTE && o.rt_undef_note == RT_UNDEF_NOTE && o.drift_note == DRIFT_NOTE && o.drift_undef_note == DRIFT_UNDEF_NOTE
{
  HA(pp);
}

lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.convs| == |SArr(SMem(pp, U("operations")))| && forall i :: 0 <= i < |o.convs| ==> SObj(Some(SArr(SMem(pp, U("operations")))[i])) && SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).AText? && SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).AnInt? && o.convs[i].op == SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).t && o.convs[i].input == SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).n && o.convs[i].rule == SOpRule(o.convs[i].op)
{
  HB(pp);
}

lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> SReadUint(SMem(pp, U("total_assets"))).AnInt? && o.ta == SReadUint(SMem(pp, U("total_assets"))).n && SReadUint(SMem(pp, U("total_supply"))).AnInt? && o.ts == SReadUint(SMem(pp, U("total_supply"))).n && (if SGiven(SMem(pp, U("decimals_offset"))) then SReadUint(SMem(pp, U("decimals_offset"))).AnInt? && o.offset == SReadUint(SMem(pp, U("decimals_offset"))).n else o.offset == 0) && 0 <= o.offset <= 36
{
  HA(pp);
}

lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> (o.virt <==> SMem(pp, U("virtual_amounts")) != Some(JBool(false))) && o.vassets == (if o.virt then 1 else 0) && o.vshares == (if o.virt && 0 <= o.offset then STen(o.offset) else 0)
{
  HA(pp);
}

lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs ==> c.op in SALLOPS && (c.up <==> c.op in SUPOPS) && (c.toShares <==> c.op in SSHAREOPS) && c.input >= 0
{
  HC(pp);
}

lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs ==> (c.output.AnInt? <==> SDen(o, c) > 0) && (c.other.AnInt? <==> SDen(o, c) > 0)
{
  HC(pp);
}

lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs && c.output.AnInt? && !c.up ==> SFloor(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SCeil(c.other.n, c.input * SNum(o, c), SDen(o, c))
{
  HG(pp);
}

lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs && c.output.AnInt? && c.up ==> SCeil(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SFloor(c.other.n, c.input * SNum(o, c), SDen(o, c))
{
  HH(pp);
}

lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.convs ==> (c.changes <==> c.output.AnInt? && c.output != c.other) && (c.output.AnInt? && c.other.AnInt? ==> 0 <= (if c.up then c.output.n - c.other.n else c.other.n - c.output.n) <= 1)
{
  HC(pp);
}

lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.minted, o.rt.r.ain * (o.ts + o.vshares), o.ta + o.vassets) && o.rt.r.ta2 == o.ta + o.rt.r.ain && o.rt.r.ts2 == o.ts + o.rt.r.minted
{
  HD(pp);
}

lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.aout, o.rt.r.minted * (o.rt.r.ta2 + o.vassets), o.rt.r.ts2 + o.vshares) && 0 <= o.rt.r.aout <= o.rt.r.ain && o.rt.r.loss == o.rt.r.ain - o.rt.r.aout
{
  HD(pp);
}

lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); o.rt.ART? && o.rt.r.RTDef? ==> (o.rt.r.zero <==> o.rt.r.ain > 0 && o.rt.r.minted == 0) && 0 <= o.rt.r.lossBps <= 10000 && (o.rt.r.ain > 0 ==> SCeil(o.rt.r.lossBps, o.rt.r.loss * 10000, o.rt.r.ain)) && (o.rt.r.ain == 0 ==> o.rt.r.lossBps == 0)
{
  HD(pp);
}

lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> (o.rt.ART? <==> SGiven(SMem(pp, U("round_trip_assets")))) && (o.rt.ART? ==> SReadUint(SMem(pp, U("round_trip_assets"))).AnInt? && o.rt.r.ain == SReadUint(SMem(pp, U("round_trip_assets"))).n && (o.rt.r.RTUndef? <==> !o.virt && (o.ta == 0 || o.ts == 0)))
{
  HD(pp);
}

lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); o.fee.AFee? ==> SReadUint(SMem(pp, U("fee_bps"))).AnInt? && o.fee.f.bps == SReadUint(SMem(pp, U("fee_bps"))).n && 0 <= o.fee.f.bps <= 10000 && (o.fee.f.total <==> SReadStr(SMem(pp, U("fee_basis"))) == AText(U("total"))) && SCeil(o.fee.f.amount, o.fee.f.base * o.fee.f.bps, if o.fee.f.total then o.fee.f.bps + 10000 else 10000) && 0 <= o.fee.f.amount <= o.fee.f.base && o.fee.f.net == o.fee.f.base - o.fee.f.amount
{
  HE(pp);
}

lemma Fact16(pp: Opt)
  ensures var o := Compute(pp); o.fee.AFee? ==> o.fee.f.base == (if o.rt.ART? then o.rt.r.ain else if |o.convs| > 0 then o.convs[0].input else 0)
{
  HE(pp);
}

lemma Fact17(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> (o.fee.AFee? <==> SGiven(SMem(pp, U("fee_bps")))) && (o.drift.ADrift? <==> SGiven(SMem(pp, U("snapshot_b"))))
{
  HE(pp);
}

lemma Fact18(pp: Opt)
  ensures var o := Compute(pp); o.drift.ADrift? && o.drift.d.DDef? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).AnInt? && SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && SFloor(o.drift.d.rateA, (o.ta + o.vassets) * 1000000000000000000, o.ts + o.vshares) && SFloor(o.drift.d.rateB, (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).n + o.vassets) * 1000000000000000000, SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares) && o.drift.d.dir == (if o.drift.d.rateB > o.drift.d.rateA then U("up") else if o.drift.d.rateB < o.drift.d.rateA then U("down") else U("flat"))
{
  HF(pp);
}

lemma Fact19(pp: Opt)
  ensures var o := Compute(pp); o.drift.ADrift? && o.drift.d.DDef? ==> (o.drift.d.bps.AnInt? <==> o.drift.d.rateA != 0) && (o.drift.d.bps.AnInt? ==> (o.drift.d.bps.n >= 0 <==> o.drift.d.rateB >= o.drift.d.rateA || o.drift.d.bps.n == 0) && SFloor(if o.drift.d.bps.n >= 0 then o.drift.d.bps.n else -o.drift.d.bps.n, (if o.drift.d.rateB >= o.drift.d.rateA then o.drift.d.rateB - o.drift.d.rateA else o.drift.d.rateA - o.drift.d.rateB) * 10000, o.drift.d.rateA))
{
  HF(pp);
}

lemma Fact20(pp: Opt)
  ensures var o := Compute(pp); o.drift.ADrift? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && (o.drift.d.DUndef? <==> o.ts + o.vshares == 0 || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares == 0)
{
  HF(pp);
}

lemma Fact21(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.table == [Row(U("convertToAssets"), false, RULE_CONVERT), Row(U("convertToShares"), false, RULE_CONVERT), Row(U("previewDeposit"), false, RULE_DEPOSIT), Row(U("previewMint"), true, RULE_MINT), Row(U("previewRedeem"), false, RULE_REDEEM), Row(U("previewWithdraw"), true, RULE_WITHDRAW)]
{
  HA(pp);
}

lemma Fact22(pp: Opt)
  ensures var o := Compute(pp); o.reasons == (if SReadUint(SMem(pp, U("total_assets"))).NoInt? then [U("total_assets is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SReadUint(SMem(pp, U("total_supply"))).NoInt? then [U("total_supply is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("decimals_offset"))) && (SReadUint(SMem(pp, U("decimals_offset"))).NoInt? || SReadUint(SMem(pp, U("decimals_offset"))).n > 36) then [U("decimals_offset, if supplied, must be an integer 0..36")] else []) + (if SGiven(SMem(pp, U("operations"))) && !SIsArr(SMem(pp, U("operations"))) then [U("operations, if supplied, must be an array of {op, amount} entries")] else []) + (if SGiven(SMem(pp, U("operations"))) && SIsArr(SMem(pp, U("operations"))) then SOpReasons(SArr(SMem(pp, U("operations"))), 0) else []) + (if SGiven(SMem(pp, U("fee_bps"))) && (SReadUint(SMem(pp, U("fee_bps"))).NoInt? || SReadUint(SMem(pp, U("fee_bps"))).n > 10000) then [U("fee_bps, if supplied, must be an integer 0..10000")] else []) + (if SGiven(SMem(pp, U("fee_bps"))) && SReadStr(SMem(pp, U("fee_basis"))).AText? && SReadStr(SMem(pp, U("fee_basis"))).t != U("raw") && SReadStr(SMem(pp, U("fee_basis"))).t != U("total") then [U("fee_basis, if supplied, must be \"raw\" (fee charged on top of the amount) or \"total\" (fee carved out of the amount)")] else []) + (if SGiven(SMem(pp, U("round_trip_assets"))) && SReadUint(SMem(pp, U("round_trip_assets"))).NoInt? then [U("round_trip_assets, if supplied, must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("snapshot_b"))) && !SObj(SMem(pp, U("snapshot_b"))) then [U("snapshot_b, if supplied, must be an object with total_assets and total_supply")] else if SGiven(SMem(pp, U("snapshot_b"))) && (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).NoInt? || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).NoInt?) then [U("snapshot_b.total_assets and snapshot_b.total_supply must each be a non-negative uint256")] else [])
{
  HA(pp);
}

lemma Fact23(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.chain == SReadStr(SMem(pp, U("chain_id"))) && o.network == SReadStr(SMem(pp, U("network_label")))
{
  HA(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.refused <==> |o.reasons| > 0
  ensures o.reasons == (if SReadUint(SMem(pp, U("total_assets"))).NoInt? then [U("total_assets is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SReadUint(SMem(pp, U("total_supply"))).NoInt? then [U("total_supply is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("decimals_offset"))) && (SReadUint(SMem(pp, U("decimals_offset"))).NoInt? || SReadUint(SMem(pp, U("decimals_offset"))).n > 36) then [U("decimals_offset, if supplied, must be an integer 0..36")] else []) + (if SGiven(SMem(pp, U("operations"))) && !SIsArr(SMem(pp, U("operations"))) then [U("operations, if supplied, must be an array of {op, amount} entries")] else []) + (if SGiven(SMem(pp, U("operations"))) && SIsArr(SMem(pp, U("operations"))) then SOpReasons(SArr(SMem(pp, U("operations"))), 0) else []) + (if SGiven(SMem(pp, U("fee_bps"))) && (SReadUint(SMem(pp, U("fee_bps"))).NoInt? || SReadUint(SMem(pp, U("fee_bps"))).n > 10000) then [U("fee_bps, if supplied, must be an integer 0..10000")] else []) + (if SGiven(SMem(pp, U("fee_bps"))) && SReadStr(SMem(pp, U("fee_basis"))).AText? && SReadStr(SMem(pp, U("fee_basis"))).t != U("raw") && SReadStr(SMem(pp, U("fee_basis"))).t != U("total") then [U("fee_basis, if supplied, must be \"raw\" (fee charged on top of the amount) or \"total\" (fee carved out of the amount)")] else []) + (if SGiven(SMem(pp, U("round_trip_assets"))) && SReadUint(SMem(pp, U("round_trip_assets"))).NoInt? then [U("round_trip_assets, if supplied, must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("snapshot_b"))) && !SObj(SMem(pp, U("snapshot_b"))) then [U("snapshot_b, if supplied, must be an object with total_assets and total_supply")] else if SGiven(SMem(pp, U("snapshot_b"))) && (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).NoInt? || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).NoInt?) then [U("snapshot_b.total_assets and snapshot_b.total_supply must each be a non-negative uint256")] else [])
  ensures o.refused ==> o.convs == [] && o.fee == NoFee && o.rt == NoRT && o.drift == NoDrift && o.table == [] && o.chain == NoText && o.network == NoText
  ensures o.note == SCOPE_NOTE && o.fee_note == FEE_NOTE && o.rt_note == RT_NOTE && o.rt_undef_note == RT_UNDEF_NOTE && o.drift_note == DRIFT_NOTE && o.drift_undef_note == DRIFT_UNDEF_NOTE
  ensures !o.refused ==> o.chain == SReadStr(SMem(pp, U("chain_id"))) && o.network == SReadStr(SMem(pp, U("network_label")))
  ensures !o.refused ==> |o.convs| == |SArr(SMem(pp, U("operations")))| && forall i :: 0 <= i < |o.convs| ==> SObj(Some(SArr(SMem(pp, U("operations")))[i])) && SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).AText? && SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).AnInt? && o.convs[i].op == SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).t && o.convs[i].input == SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).n && o.convs[i].rule == SOpRule(o.convs[i].op)
  ensures !o.refused ==> SReadUint(SMem(pp, U("total_assets"))).AnInt? && o.ta == SReadUint(SMem(pp, U("total_assets"))).n && SReadUint(SMem(pp, U("total_supply"))).AnInt? && o.ts == SReadUint(SMem(pp, U("total_supply"))).n && (if SGiven(SMem(pp, U("decimals_offset"))) then SReadUint(SMem(pp, U("decimals_offset"))).AnInt? && o.offset == SReadUint(SMem(pp, U("decimals_offset"))).n else o.offset == 0) && 0 <= o.offset <= 36
  ensures !o.refused ==> (o.virt <==> SMem(pp, U("virtual_amounts")) != Some(JBool(false))) && o.vassets == (if o.virt then 1 else 0) && o.vshares == (if o.virt && 0 <= o.offset then STen(o.offset) else 0)
  ensures forall c :: c in o.convs ==> c.op in SALLOPS && (c.up <==> c.op in SUPOPS) && (c.toShares <==> c.op in SSHAREOPS) && c.input >= 0
  ensures forall c :: c in o.convs ==> (c.output.AnInt? <==> SDen(o, c) > 0) && (c.other.AnInt? <==> SDen(o, c) > 0)
  ensures forall c :: c in o.convs && c.output.AnInt? && !c.up ==> SFloor(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SCeil(c.other.n, c.input * SNum(o, c), SDen(o, c))
  ensures forall c :: c in o.convs && c.output.AnInt? && c.up ==> SCeil(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SFloor(c.other.n, c.input * SNum(o, c), SDen(o, c))
  ensures forall c :: c in o.convs ==> (c.changes <==> c.output.AnInt? && c.output != c.other) && (c.output.AnInt? && c.other.AnInt? ==> 0 <= (if c.up then c.output.n - c.other.n else c.other.n - c.output.n) <= 1)
  ensures o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.minted, o.rt.r.ain * (o.ts + o.vshares), o.ta + o.vassets) && o.rt.r.ta2 == o.ta + o.rt.r.ain && o.rt.r.ts2 == o.ts + o.rt.r.minted
  ensures o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.aout, o.rt.r.minted * (o.rt.r.ta2 + o.vassets), o.rt.r.ts2 + o.vshares) && 0 <= o.rt.r.aout <= o.rt.r.ain && o.rt.r.loss == o.rt.r.ain - o.rt.r.aout
  ensures o.rt.ART? && o.rt.r.RTDef? ==> (o.rt.r.zero <==> o.rt.r.ain > 0 && o.rt.r.minted == 0) && 0 <= o.rt.r.lossBps <= 10000 && (o.rt.r.ain > 0 ==> SCeil(o.rt.r.lossBps, o.rt.r.loss * 10000, o.rt.r.ain)) && (o.rt.r.ain == 0 ==> o.rt.r.lossBps == 0)
  ensures !o.refused ==> (o.rt.ART? <==> SGiven(SMem(pp, U("round_trip_assets")))) && (o.rt.ART? ==> SReadUint(SMem(pp, U("round_trip_assets"))).AnInt? && o.rt.r.ain == SReadUint(SMem(pp, U("round_trip_assets"))).n && (o.rt.r.RTUndef? <==> !o.virt && (o.ta == 0 || o.ts == 0)))
  ensures o.fee.AFee? ==> SReadUint(SMem(pp, U("fee_bps"))).AnInt? && o.fee.f.bps == SReadUint(SMem(pp, U("fee_bps"))).n && 0 <= o.fee.f.bps <= 10000 && (o.fee.f.total <==> SReadStr(SMem(pp, U("fee_basis"))) == AText(U("total"))) && SCeil(o.fee.f.amount, o.fee.f.base * o.fee.f.bps, if o.fee.f.total then o.fee.f.bps + 10000 else 10000) && 0 <= o.fee.f.amount <= o.fee.f.base && o.fee.f.net == o.fee.f.base - o.fee.f.amount
  ensures o.fee.AFee? ==> o.fee.f.base == (if o.rt.ART? then o.rt.r.ain else if |o.convs| > 0 then o.convs[0].input else 0)
  ensures !o.refused ==> (o.fee.AFee? <==> SGiven(SMem(pp, U("fee_bps")))) && (o.drift.ADrift? <==> SGiven(SMem(pp, U("snapshot_b"))))
  ensures o.drift.ADrift? && o.drift.d.DDef? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).AnInt? && SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && SFloor(o.drift.d.rateA, (o.ta + o.vassets) * 1000000000000000000, o.ts + o.vshares) && SFloor(o.drift.d.rateB, (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).n + o.vassets) * 1000000000000000000, SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares) && o.drift.d.dir == (if o.drift.d.rateB > o.drift.d.rateA then U("up") else if o.drift.d.rateB < o.drift.d.rateA then U("down") else U("flat"))
  ensures o.drift.ADrift? && o.drift.d.DDef? ==> (o.drift.d.bps.AnInt? <==> o.drift.d.rateA != 0) && (o.drift.d.bps.AnInt? ==> (o.drift.d.bps.n >= 0 <==> o.drift.d.rateB >= o.drift.d.rateA || o.drift.d.bps.n == 0) && SFloor(if o.drift.d.bps.n >= 0 then o.drift.d.bps.n else -o.drift.d.bps.n, (if o.drift.d.rateB >= o.drift.d.rateA then o.drift.d.rateB - o.drift.d.rateA else o.drift.d.rateA - o.drift.d.rateB) * 10000, o.drift.d.rateA))
  ensures o.drift.ADrift? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && (o.drift.d.DUndef? <==> o.ts + o.vshares == 0 || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares == 0)
  ensures !o.refused ==> o.table == [Row(U("convertToAssets"), false, RULE_CONVERT), Row(U("convertToShares"), false, RULE_CONVERT), Row(U("previewDeposit"), false, RULE_DEPOSIT), Row(U("previewMint"), true, RULE_MINT), Row(U("previewRedeem"), false, RULE_REDEEM), Row(U("previewWithdraw"), true, RULE_WITHDRAW)]
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  Fact11(pp);
  Fact12(pp);
  Fact13(pp);
  Fact14(pp);
  Fact15(pp);
  Fact16(pp);
  Fact17(pp);
  Fact18(pp);
  Fact19(pp);
  Fact20(pp);
  Fact21(pp);
  Fact22(pp);
  Fact23(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.refused <==> |o.reasons| > 0;
  assert o.reasons == (if SReadUint(SMem(pp, U("total_assets"))).NoInt? then [U("total_assets is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SReadUint(SMem(pp, U("total_supply"))).NoInt? then [U("total_supply is required and must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("decimals_offset"))) && (SReadUint(SMem(pp, U("decimals_offset"))).NoInt? || SReadUint(SMem(pp, U("decimals_offset"))).n > 36) then [U("decimals_offset, if supplied, must be an integer 0..36")] else []) + (if SGiven(SMem(pp, U("operations"))) && !SIsArr(SMem(pp, U("operations"))) then [U("operations, if supplied, must be an array of {op, amount} entries")] else []) + (if SGiven(SMem(pp, U("operations"))) && SIsArr(SMem(pp, U("operations"))) then SOpReasons(SArr(SMem(pp, U("operations"))), 0) else []) + (if SGiven(SMem(pp, U("fee_bps"))) && (SReadUint(SMem(pp, U("fee_bps"))).NoInt? || SReadUint(SMem(pp, U("fee_bps"))).n > 10000) then [U("fee_bps, if supplied, must be an integer 0..10000")] else []) + (if SGiven(SMem(pp, U("fee_bps"))) && SReadStr(SMem(pp, U("fee_basis"))).AText? && SReadStr(SMem(pp, U("fee_basis"))).t != U("raw") && SReadStr(SMem(pp, U("fee_basis"))).t != U("total") then [U("fee_basis, if supplied, must be \"raw\" (fee charged on top of the amount) or \"total\" (fee carved out of the amount)")] else []) + (if SGiven(SMem(pp, U("round_trip_assets"))) && SReadUint(SMem(pp, U("round_trip_assets"))).NoInt? then [U("round_trip_assets, if supplied, must be a non-negative uint256, as a decimal or 0x-hex string")] else []) + (if SGiven(SMem(pp, U("snapshot_b"))) && !SObj(SMem(pp, U("snapshot_b"))) then [U("snapshot_b, if supplied, must be an object with total_assets and total_supply")] else if SGiven(SMem(pp, U("snapshot_b"))) && (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).NoInt? || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).NoInt?) then [U("snapshot_b.total_assets and snapshot_b.total_supply must each be a non-negative uint256")] else []);
  assert o.refused ==> o.convs == [] && o.fee == NoFee && o.rt == NoRT && o.drift == NoDrift && o.table == [] && o.chain == NoText && o.network == NoText;
  assert o.note == SCOPE_NOTE && o.fee_note == FEE_NOTE && o.rt_note == RT_NOTE && o.rt_undef_note == RT_UNDEF_NOTE && o.drift_note == DRIFT_NOTE && o.drift_undef_note == DRIFT_UNDEF_NOTE;
  assert !o.refused ==> o.chain == SReadStr(SMem(pp, U("chain_id"))) && o.network == SReadStr(SMem(pp, U("network_label")));
  assert !o.refused ==> |o.convs| == |SArr(SMem(pp, U("operations")))| && forall i :: 0 <= i < |o.convs| ==> SObj(Some(SArr(SMem(pp, U("operations")))[i])) && SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).AText? && SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).AnInt? && o.convs[i].op == SReadStr(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("op"))).t && o.convs[i].input == SReadUint(SMem(Some(SArr(SMem(pp, U("operations")))[i]), U("amount"))).n && o.convs[i].rule == SOpRule(o.convs[i].op);
  assert !o.refused ==> SReadUint(SMem(pp, U("total_assets"))).AnInt? && o.ta == SReadUint(SMem(pp, U("total_assets"))).n && SReadUint(SMem(pp, U("total_supply"))).AnInt? && o.ts == SReadUint(SMem(pp, U("total_supply"))).n && (if SGiven(SMem(pp, U("decimals_offset"))) then SReadUint(SMem(pp, U("decimals_offset"))).AnInt? && o.offset == SReadUint(SMem(pp, U("decimals_offset"))).n else o.offset == 0) && 0 <= o.offset <= 36;
  assert !o.refused ==> (o.virt <==> SMem(pp, U("virtual_amounts")) != Some(JBool(false))) && o.vassets == (if o.virt then 1 else 0) && o.vshares == (if o.virt && 0 <= o.offset then STen(o.offset) else 0);
  assert forall c :: c in o.convs ==> c.op in SALLOPS && (c.up <==> c.op in SUPOPS) && (c.toShares <==> c.op in SSHAREOPS) && c.input >= 0;
  assert forall c :: c in o.convs ==> (c.output.AnInt? <==> SDen(o, c) > 0) && (c.other.AnInt? <==> SDen(o, c) > 0);
  assert forall c :: c in o.convs && c.output.AnInt? && !c.up ==> SFloor(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SCeil(c.other.n, c.input * SNum(o, c), SDen(o, c));
  assert forall c :: c in o.convs && c.output.AnInt? && c.up ==> SCeil(c.output.n, c.input * SNum(o, c), SDen(o, c)) && c.other.AnInt? && SFloor(c.other.n, c.input * SNum(o, c), SDen(o, c));
  assert forall c :: c in o.convs ==> (c.changes <==> c.output.AnInt? && c.output != c.other) && (c.output.AnInt? && c.other.AnInt? ==> 0 <= (if c.up then c.output.n - c.other.n else c.other.n - c.output.n) <= 1);
  assert o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.minted, o.rt.r.ain * (o.ts + o.vshares), o.ta + o.vassets) && o.rt.r.ta2 == o.ta + o.rt.r.ain && o.rt.r.ts2 == o.ts + o.rt.r.minted;
  assert o.rt.ART? && o.rt.r.RTDef? ==> SFloor(o.rt.r.aout, o.rt.r.minted * (o.rt.r.ta2 + o.vassets), o.rt.r.ts2 + o.vshares) && 0 <= o.rt.r.aout <= o.rt.r.ain && o.rt.r.loss == o.rt.r.ain - o.rt.r.aout;
  assert o.rt.ART? && o.rt.r.RTDef? ==> (o.rt.r.zero <==> o.rt.r.ain > 0 && o.rt.r.minted == 0) && 0 <= o.rt.r.lossBps <= 10000 && (o.rt.r.ain > 0 ==> SCeil(o.rt.r.lossBps, o.rt.r.loss * 10000, o.rt.r.ain)) && (o.rt.r.ain == 0 ==> o.rt.r.lossBps == 0);
  assert !o.refused ==> (o.rt.ART? <==> SGiven(SMem(pp, U("round_trip_assets")))) && (o.rt.ART? ==> SReadUint(SMem(pp, U("round_trip_assets"))).AnInt? && o.rt.r.ain == SReadUint(SMem(pp, U("round_trip_assets"))).n && (o.rt.r.RTUndef? <==> !o.virt && (o.ta == 0 || o.ts == 0)));
  assert o.fee.AFee? ==> SReadUint(SMem(pp, U("fee_bps"))).AnInt? && o.fee.f.bps == SReadUint(SMem(pp, U("fee_bps"))).n && 0 <= o.fee.f.bps <= 10000 && (o.fee.f.total <==> SReadStr(SMem(pp, U("fee_basis"))) == AText(U("total"))) && SCeil(o.fee.f.amount, o.fee.f.base * o.fee.f.bps, if o.fee.f.total then o.fee.f.bps + 10000 else 10000) && 0 <= o.fee.f.amount <= o.fee.f.base && o.fee.f.net == o.fee.f.base - o.fee.f.amount;
  assert o.fee.AFee? ==> o.fee.f.base == (if o.rt.ART? then o.rt.r.ain else if |o.convs| > 0 then o.convs[0].input else 0);
  assert !o.refused ==> (o.fee.AFee? <==> SGiven(SMem(pp, U("fee_bps")))) && (o.drift.ADrift? <==> SGiven(SMem(pp, U("snapshot_b"))));
  assert o.drift.ADrift? && o.drift.d.DDef? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).AnInt? && SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && SFloor(o.drift.d.rateA, (o.ta + o.vassets) * 1000000000000000000, o.ts + o.vshares) && SFloor(o.drift.d.rateB, (SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_assets"))).n + o.vassets) * 1000000000000000000, SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares) && o.drift.d.dir == (if o.drift.d.rateB > o.drift.d.rateA then U("up") else if o.drift.d.rateB < o.drift.d.rateA then U("down") else U("flat"));
  assert o.drift.ADrift? && o.drift.d.DDef? ==> (o.drift.d.bps.AnInt? <==> o.drift.d.rateA != 0) && (o.drift.d.bps.AnInt? ==> (o.drift.d.bps.n >= 0 <==> o.drift.d.rateB >= o.drift.d.rateA || o.drift.d.bps.n == 0) && SFloor(if o.drift.d.bps.n >= 0 then o.drift.d.bps.n else -o.drift.d.bps.n, (if o.drift.d.rateB >= o.drift.d.rateA then o.drift.d.rateB - o.drift.d.rateA else o.drift.d.rateA - o.drift.d.rateB) * 10000, o.drift.d.rateA));
  assert o.drift.ADrift? ==> SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).AnInt? && (o.drift.d.DUndef? <==> o.ts + o.vshares == 0 || SReadUint(SMem(SMem(pp, U("snapshot_b")), U("total_supply"))).n + o.vshares == 0);
  assert !o.refused ==> o.table == [Row(U("convertToAssets"), false, RULE_CONVERT), Row(U("convertToShares"), false, RULE_CONVERT), Row(U("previewDeposit"), false, RULE_DEPOSIT), Row(U("previewMint"), true, RULE_MINT), Row(U("previewRedeem"), false, RULE_REDEEM), Row(U("previewWithdraw"), true, RULE_WITHDRAW)];
}
// ---- Specification helpers, written independently of the functions above ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1) }

opaque function SMem(pp: Opt, key: seq<int>): Opt { match pp case Some(JObj(ps)) => SFind(ps, key) case _ => None }

opaque function SArr(v: Opt): seq<J> { match v case Some(JArr(a)) => a case _ => [] }

opaque function STen(n: nat): int decreases n { if n == 0 then 1 else 10 * STen(n - 1) }

// q is p / d rounded down, or rounded up.
opaque predicate SFloor(q: int, p: int, d: int) { q * d <= p && p < q * d + d }
opaque predicate SCeil(q: int, p: int, d: int) { q * d - d < p && p <= q * d }

// The numerator and denominator a conversion multiplies and divides by.
opaque function SNum(o: Out, c: Conv): int { if c.toShares then o.ts + o.vshares else o.ta + o.vassets }
opaque function SDen(o: Out, c: Conv): int { if c.toShares then o.ta + o.vassets else o.ts + o.vshares }

const SUPOPS: set<seq<int>> := {U("previewMint"), U("previewWithdraw")}
const SSHAREOPS: set<seq<int>> := {U("convertToShares"), U("previewDeposit"), U("previewWithdraw")}
const SALLOPS: set<seq<int>> := {U("convertToShares"), U("convertToAssets"), U("previewDeposit"), U("previewMint"), U("previewWithdraw"), U("previewRedeem")}

opaque predicate SGiven(v: Opt) { match v case None => false case Some(JNull) => false case _ => true }

opaque function SRTIn(o: Out): int { match o.rt case ART(r) => r.ain case NoRT => -1 }

opaque predicate SIsArr(v: Opt) { match v case Some(JArr(_)) => true case _ => false }

opaque function SReadUint(v: Opt): MInt { ParseUint(v) }

opaque function SReadStr(v: Opt): MText { Str(v) }

opaque function SOpRule(op: seq<int>): seq<int> {
  if op == U("convertToShares") || op == U("convertToAssets") then RULE_CONVERT
  else if op == U("previewDeposit") then RULE_DEPOSIT
  else if op == U("previewMint") then RULE_MINT
  else if op == U("previewWithdraw") then RULE_WITHDRAW
  else RULE_REDEEM
}

opaque function SOpReasons(a: seq<J>, i: nat): seq<seq<int>> decreases |a| - i {
  if i >= |a| then [] else
  var e := Some(a[i]);
  var name := if SObj(e) then SReadStr(SMem(e, U("op"))) else NoText;
  var rest := SOpReasons(a, i + 1);
  if name.NoText? || name.t !in SALLOPS then
    [U("operations[") + IntStr(i) + U("].op must be one of convertToShares, convertToAssets, previewDeposit, previewMint, previewWithdraw, previewRedeem")] + rest
  else if SReadUint(SMem(e, U("amount"))).NoInt? then
    [U("operations[") + IntStr(i) + U("].amount must be a non-negative uint256, as a decimal or 0x-hex string")] + rest
  else rest
}

opaque predicate SObj(x: Opt) { match x case Some(JObj(_)) => true case _ => false }
// ---- Lemmas tying the model's functions to the specification helpers ----

lemma OpReasonsSame(a: seq<J>, i: nat)
  ensures SOpReasons(a, i) == ParseOps(a, i).reasons
  decreases if i < |a| then |a| - i else 0
{
  reveal SFind(), SMem(), SObj(), SReadUint(), SReadStr(), SOpReasons();
  if i < |a| {
    MemSame(Some(a[i]), U("op"));
    MemSame(Some(a[i]), U("amount"));
    var name := if a[i].JObj? then Str(Get(Some(a[i]), U("op"))) else NoText;
    if name.AText? { assert name.t in OPS <==> name.t in SALLOPS; }
    OpReasonsSame(a, i + 1);
  }
}

lemma ParseOpsLen(a: seq<J>, i: nat)
  requires i <= |a| && |ParseOps(a, i).reasons| == 0
  ensures |ParseOps(a, i).ops| == |a| - i
  decreases |a| - i
{
  if i < |a| { ParseOpsLen(a, i + 1); }
}

lemma ParseOpsAt(a: seq<J>, i: nat, k: nat)
  requires i <= |a| && |ParseOps(a, i).reasons| == 0 && k < |a| - i
  ensures |ParseOps(a, i).ops| == |a| - i
  ensures Some(a[i + k]).v.JObj?
  ensures Str(Get(Some(a[i + k]), U("op"))).AText?
  ensures ParseUint(Get(Some(a[i + k]), U("amount"))).AnInt?
  ensures ParseOps(a, i).ops[k].op == Str(Get(Some(a[i + k]), U("op"))).t
  ensures ParseOps(a, i).ops[k].amount == ParseUint(Get(Some(a[i + k]), U("amount"))).n
  decreases k
{
  ParseOpsLen(a, i);
  if k > 0 {
    ParseOpsAt(a, i + 1, k - 1);
  }
}

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  if ps != [] { FindSame(ps[1..], key); }
}

lemma MemSame(pp: Opt, key: seq<int>)
  ensures SMem(pp, key) == Get(Norm(pp), key)
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  if pp.Some? && pp.v.JObj? { FindSame(pp.v.o, key); }
}

lemma TenSame(n: nat)
  ensures Pow(10, n) == STen(n)
  decreases n
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  if n > 0 { TenSame(n - 1); }
}

lemma MulAdd(q: int, d: int) ensures (q + 1) * d == q * d + d { reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); }

lemma DivFacts(p: int, d: int, up: bool)
  requires d > 0 && p >= 0
  ensures !up ==> SFloor(Div(p, d, up), p, d)
  ensures up ==> SCeil(Div(p, d, up), p, d)
  ensures 0 <= Div(p, d, true) - Div(p, d, false) <= 1
  ensures Div(p, d, up) >= 0
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  var q := p / d; var r := p % d;
  assert p == q * d + r && 0 <= r < d;
  MulAdd(q, d);
}

lemma OpsDistinct()
  ensures U("convertToAssets") != U("convertToShares") && U("convertToAssets") != U("previewWithdraw") && U("convertToShares") != U("previewWithdraw")
  ensures |U("convertToAssets")| == 15 && |U("convertToShares")| == 15 && |U("previewDeposit")| == 14 && |U("previewMint")| == 11 && |U("previewRedeem")| == 13 && |U("previewWithdraw")| == 15
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  assert U("convertToAssets")[9] == 'A' as int && U("convertToShares")[9] == 'S' as int && U("previewWithdraw")[0] == 'p' as int && U("convertToShares")[0] == 'c' as int;
}

lemma ParseOpsFacts(a: seq<J>, i: nat)
  requires i <= |a|
  ensures |ParseOps(a, i).ops| + |ParseOps(a, i).reasons| == |a| - i
  ensures forall o :: o in ParseOps(a, i).ops ==> o.op in OPS
  decreases |a| - i
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  if i < |a| { ParseOpsFacts(a, i + 1); }
}

lemma ConvsShape(ops: seq<POp>, ta: int, ts: int, vo: int, va: int)
  requires ta >= 0 && ts >= 0 && vo >= 0 && va >= 0
  ensures |Conversions(ops, ta, ts, vo, va)| == |ops|
  ensures forall k :: 0 <= k < |ops| ==> Conversions(ops, ta, ts, vo, va)[k] == Conversion(ops[k], ta, ts, vo, va)
  decreases |ops|
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  if ops != [] { ConvsShape(ops[1..], ta, ts, vo, va); }
}

predicate ConvOk(c: Conv, num: int, den: int) {
  c.op in SALLOPS && (c.up <==> c.op in SUPOPS) && (c.toShares <==> c.op in SSHAREOPS) && c.input >= 0
  && (c.output.AnInt? <==> den > 0) && (c.other.AnInt? <==> den > 0)
  && (c.output.AnInt? && !c.up ==> SFloor(c.output.n, c.input * num, den) && c.other.AnInt? && SCeil(c.other.n, c.input * num, den))
  && (c.output.AnInt? && c.up ==> SCeil(c.output.n, c.input * num, den) && c.other.AnInt? && SFloor(c.other.n, c.input * num, den))
  && (c.changes <==> c.output.AnInt? && c.output != c.other) && (c.output.AnInt? && c.other.AnInt? ==> 0 <= (if c.up then c.output.n - c.other.n else c.other.n - c.output.n) <= 1)
}

lemma ConvFacts(o: POp, ta: int, ts: int, vo: int, va: int)
  requires ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 && o.op in OPS
  ensures var c := Conversion(o, ta, ts, vo, va); ConvOk(c, if c.toShares then ts + vo else ta + va, if c.toShares then ta + va else ts + vo)
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  OpsDistinct();
  var c := Conversion(o, ta, ts, vo, va);
  if OpToShares(o.op) {
    if ta + va > 0 { DivFacts(o.amount * (ts + vo), ta + va, true); DivFacts(o.amount * (ts + vo), ta + va, false); }
  } else {
    if ts + vo > 0 { DivFacts(o.amount * (ta + va), ts + vo, true); DivFacts(o.amount * (ta + va), ts + vo, false); }
  }
}

lemma ConvsAll(ops: seq<POp>, ta: int, ts: int, vo: int, va: int)
  requires ta >= 0 && ts >= 0 && vo >= 0 && va >= 0 && forall o :: o in ops ==> o.op in OPS
  ensures forall c :: c in Conversions(ops, ta, ts, vo, va) ==> ConvOk(c, if c.toShares then ts + vo else ta + va, if c.toShares then ta + va else ts + vo)
  decreases |ops|
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  if ops != [] {
    ConvFacts(ops[0], ta, ts, vo, va);
    ConvsAll(ops[1..], ta, ts, vo, va);
    assert Conversions(ops, ta, ts, vo, va) == [Conversion(ops[0], ta, ts, vo, va)] + Conversions(ops[1..], ta, ts, vo, va);
  }
}

lemma MulLe(x: int, y: int, z: int) requires x <= y && z >= 0 ensures x * z <= y * z { reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); }
lemma Dist(a: int, b: int, c: int) ensures a * (b + c) == a * b + a * c { reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); }
lemma Comm(a: int, b: int) ensures a * b == b * a { reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); }

lemma RTFacts(a: int, ta: int, ts: int, vo: int, va: int)
  requires a >= 0 && ta >= 0 && ts >= 0 && vo >= 0 && va >= 0
  ensures var r := RoundTrip(a, ta, ts, vo, va); r.RTDef? ==> SFloor(r.minted, r.ain * (ts + vo), ta + va) && r.ta2 == ta + r.ain && r.ts2 == ts + r.minted && r.ain == a
  ensures var r := RoundTrip(a, ta, ts, vo, va); r.RTDef? ==> SFloor(r.aout, r.minted * (r.ta2 + va), r.ts2 + vo) && 0 <= r.aout <= r.ain && r.loss == r.ain - r.aout
  ensures var r := RoundTrip(a, ta, ts, vo, va); r.RTDef? ==> (r.zero <==> r.ain > 0 && r.minted == 0) && 0 <= r.lossBps <= 10000 && (r.ain > 0 ==> SCeil(r.lossBps, r.loss * 10000, r.ain)) && (r.ain == 0 ==> r.lossBps == 0)
  ensures var r := RoundTrip(a, ta, ts, vo, va); r.RTUndef? ==> r.ain == a && (va == 0 || vo == 0)
  ensures var r := RoundTrip(a, ta, ts, vo, va); r.RTUndef? <==> ta + va == 0 || (ts == 0 && vo == 0)
  ensures vo >= 1 && va >= 1 ==> RoundTrip(a, ta, ts, vo, va).RTDef?
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  var r := RoundTrip(a, ta, ts, vo, va);
  if ta + va > 0 && ts == 0 && vo == 0 {
    assert a * (ts + vo) == 0;
    assert Div(0, ta + va, false) == 0;
  }
  if r.RTDef? {
    var s := r.minted; var d := ta + va; var n := ts + vo;
    DivFacts(a * n, d, false);
    assert s * d <= a * n;
    var D2 := ts + s + vo;
    DivFacts(s * (ta + a + va), D2, false);
    var out := r.aout;
    assert out * D2 <= s * (ta + a + va);
    Dist(s, ta + va, a); Dist(a, ts + vo, s); Comm(s, a);
    assert s * (ta + a + va) == s * d + s * a;
    assert a * D2 == a * n + a * s;
    assert out * D2 <= a * D2;
    if out > a { MulLe(a + 1, out, D2); MulAdd(a, D2); assert false; }
    if a > 0 {
      DivFacts(r.loss * 10000, a, true);
      assert r.loss <= a;
      MulLe(r.loss, a, 10000);
      if r.lossBps > 10000 { MulLe(10001, r.lossBps, a); MulAdd(10000, a); Comm(a, 10000); assert false; }
    }
  }
}

lemma FeeFacts(base: int, bps: int, total: bool)
  requires base >= 0 && 0 <= bps <= 10000
  ensures var amt := if total then Div(base * bps, bps + 10000, true) else Div(base * bps, 10000, true); SCeil(amt, base * bps, if total then bps + 10000 else 10000) && 0 <= amt <= base
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  var den := if total then bps + 10000 else 10000;
  DivFacts(base * bps, den, true);
  var amt := Div(base * bps, den, true);
  MulLe(bps, den, base); Comm(bps, base); Comm(den, base);
  assert base * bps <= base * den;
  if amt > base { MulLe(base + 1, amt, den); MulAdd(base, den); assert false; }
}

lemma DriftFacts(ta: int, ts: int, tb: int, sb: int, vo: int, va: int)
  requires ta >= 0 && ts >= 0 && tb >= 0 && sb >= 0 && vo >= 0 && va >= 0
  ensures var d := RateDrift(ta, ts, tb, sb, vo, va); d.DDef? ==> SFloor(d.rateA, (ta + va) * 1000000000000000000, ts + vo) && SFloor(d.rateB, (tb + va) * 1000000000000000000, sb + vo) && d.dir == (if d.rateB > d.rateA then U("up") else if d.rateB < d.rateA then U("down") else U("flat"))
  ensures var d := RateDrift(ta, ts, tb, sb, vo, va); d.DDef? ==> (d.bps.AnInt? <==> d.rateA != 0) && (d.bps.AnInt? ==> (d.bps.n >= 0 <==> d.rateB >= d.rateA || d.bps.n == 0) && SFloor(if d.bps.n >= 0 then d.bps.n else -d.bps.n, (if d.rateB >= d.rateA then d.rateB - d.rateA else d.rateA - d.rateB) * 10000, d.rateA))
  ensures var d := RateDrift(ta, ts, tb, sb, vo, va); d.DUndef? <==> ts + vo == 0 || sb + vo == 0
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  var d := RateDrift(ta, ts, tb, sb, vo, va);
  if d.DDef? {
    DivFacts((ta + va) * RATE_SCALE, ts + vo, false);
    DivFacts((tb + va) * RATE_SCALE, sb + vo, false);
    if d.rateA != 0 {
      var diff := if d.rateB >= d.rateA then d.rateB - d.rateA else d.rateA - d.rateB;
      DivFacts(diff * 10000, d.rateA, false);
    }
  }
}

// ---- Witnesses ----

// 7 / 2 rounds down to 3 and up to 4, and a first deposit of 9999 into a vault holding 10^22 assets for 1 share, with no virtual amounts, mints no share and loses all 9999.
lemma WitnessRound()
  ensures Div(7, 2, false) == 3 && Div(7, 2, true) == 4 && Div(8, 2, true) == 4
  ensures var r := RoundTrip(9999, 10000000000000000000000, 1, 0, 0); r.RTDef? && r.minted == 0 && r.aout == 0 && r.loss == 9999 && r.lossBps == 10000 && r.zero
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); }

// A hex amount is read in base 16, and 2^256 written in hex is over the limit.
lemma WitnessHex()
  ensures HexOf(U("1F")) == 31 && HexOf(U("ff")) == 255
  ensures DecOf(U("42")) == 42
{ reveal SFind(), SMem(), SArr(), STen(), SFloor(), SCeil(), SNum(), SDen(), SGiven(), SRTIn(), SObj(); 
  assert U("1F")[..1] == U("1") && U("ff")[..1] == U("f") && U("42")[..1] == U("4");
  assert U("1")[..0] == [] && U("f")[..0] == [] && U("4")[..0] == [];
}
