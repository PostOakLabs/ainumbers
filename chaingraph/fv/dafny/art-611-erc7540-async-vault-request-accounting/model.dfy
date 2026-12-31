// Dafny model of compute() for art-611-erc7540-async-vault-request-accounting.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// uint256 amounts are exact integers, as the kernel's BigInt values are.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype MInt = NoInt | AnInt(n: int)

datatype LegOut = LegOut(pending: int, cin: int, cout: int, claimed_in: int, claimed_out: int)

datatype ClaimRow = ClaimRow(index: int, leg: seq<int>, unit: seq<int>, amount: int, consumed: MInt, received: MInt, other: MInt, rejected: bool, reason: seq<int>,
  rounding_changes: bool, settled: MInt, opening_rate: int, rem_in: int, rem_out: int)

datatype Inv = Inv(name: seq<int>, source: seq<int>, holds: bool, applicable: MBool, detail: seq<int>)

datatype MBool = NoBool | ABool(b: bool)

datatype Out = Out(ok: bool, chain_id: J, network_label: J, request_id: seq<int>, aggregate: bool, rounding: J, deposit_open: LegOut, redeem_open: LegOut,
  claims: seq<ClaimRow>, deposit_close: LegOut, redeem_close: LegOut, invariants: seq<Inv>, reasons: seq<seq<int>>, dust: Dust, note: seq<int>, dust_note: seq<int>, rate_scale: int)

datatype Dust = Dust(deposit_shares: int, deposit_assets: int, redeem_assets: int, redeem_shares: int)

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else LookupPairs(ps[1..], key)
}

// x[key]: only an object has the fields read here (arrays and other values have none of them).
function Get(x: Opt, key: seq<int>): Opt {
  if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None
}

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

// str(v, fallback); None stands for the fallback null
function Str(v: Opt): Opt {
  if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then Some(JStr(Trim(v.v.s))) else None
}

predicate IsDec(c: int) { '0' as int <= c <= '9' as int }
predicate IsHex(c: int) { IsDec(c) || ('a' as int <= c <= 'f' as int) || ('A' as int <= c <= 'F' as int) }
function HexVal(c: int): int { if IsDec(c) then c - '0' as int else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10 else c - 'A' as int + 10 }

function Digits(s: seq<int>, base: int): int decreases |s| { if |s| == 0 then 0 else Digits(s[..|s| - 1], base) * base + HexVal(s[|s| - 1]) }

predicate AllDec(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDec(s[i]) }
predicate AllHex(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsHex(s[i]) }

const MAX_UINT256: int := 18446744073709551616 * 18446744073709551616 * 18446744073709551616 * 18446744073709551616 - 1

const RATE_SCALE: int := 1000000000000000000

const SCOPE_NOTE: seq<int> := U("Recomputes ERC-7540 asynchronous-vault request accounting from caller-declared request state: applies a sequence of claims against the claimable buckets at the implied pro-rata rate, tracks the pending/claimable/claimed split, and checks the standard's stated invariants (pending and claimable are disjoint views; a claim never skips the Claim state; a non-zero requestId stays at one pro-rata rate). ERC-7540 mandates NO rounding direction for a partial claim, so the direction here is a declared parameter and the result of the opposite direction is reported alongside it. This kernel does NOT read any chain: it cannot know whether the declared amounts match any deployed vault, when or whether a pending request will be fulfilled (the standard leaves that timing unspecified), whether the controller is authorised, or whether a claim transaction would succeed.")

const DUST_NOTE: seq<int> := U("A stranded amount is one side of a claimable bucket left non-zero after the other side reached zero, so no further claim against it can be computed at the bucket's rate.")

// parseUint(v)
function ParseUint(v: Opt): MInt {
  if v.None? || v.v == JNull then AnInt(0)
  else if v.v.JNum? then (if v.v.r.Floor as real == v.v.r && v.v.r >= 0.0 then AnInt(v.v.r.Floor) else NoInt)
  else if !v.v.JStr? then NoInt
  else
    var t := Trim(v.v.s);
    if |t| == 0 then NoInt
    else if |t| > 2 && t[0] == '0' as int && t[1] == 'x' as int && AllHex(t[2..]) then (var n := Digits(t[2..], 16); if n <= MAX_UINT256 then AnInt(n) else NoInt)
    else if AllDec(t) then (var n := Digits(t, 10); if n <= MAX_UINT256 then AnInt(n) else NoInt)
    else NoInt
}

function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }

// Decimal text of an integer, as BigInt toString writes it.
function NatStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

function MulDiv(a: int, b: int, d: int, up: bool): int requires d > 0 {
  var p := a * b;
  var q := p / d;
  if up && q * d != p then q + 1 else q
}

datatype LegIn = LegIn(pending: int, cin: int, cout: int)

datatype LegParse = LegParse(leg: Option<LegIn>, reasons: seq<seq<int>>)

datatype Option<T> = NoneO | SomeO(x: T)

function MustUint(lbl: seq<int>, name: seq<int>): seq<int> { lbl + U(".") + name + U(" must be a non-negative uint256") }

function ParseLeg(raw: Opt, pn: seq<int>, inn: seq<int>, outn: seq<int>, lbl: seq<int>): LegParse {
  if raw.None? || raw.v == JNull then LegParse(SomeO(LegIn(0, 0, 0)), [])
  else if !raw.v.JObj? then LegParse(NoneO, [lbl + U(" must be an object with ") + pn + U(", ") + inn + U(" and ") + outn])
  else
    var p := ParseUint(Get(raw, pn)); var ci := ParseUint(Get(raw, inn)); var co := ParseUint(Get(raw, outn));
    var rs := (if p.NoInt? then [MustUint(lbl, pn)] else []) + (if ci.NoInt? then [MustUint(lbl, inn)] else []) + (if co.NoInt? then [MustUint(lbl, outn)] else []);
    if p.NoInt? || ci.NoInt? || co.NoInt? then LegParse(NoneO, rs)
    else if (ci.n == 0) != (co.n == 0) then LegParse(NoneO, [lbl + U(": ") + inn + U(" and ") + outn + U(" must be both zero or both non-zero -- a claimable bucket with only one side declared has no pro-rata rate")])
    else LegParse(SomeO(LegIn(p.n, ci.n, co.n)), [])
}

datatype PClaim = PClaim(dep: bool, requested: bool, amount: int)

datatype ClaimsParse = ClaimsParse(claims: seq<PClaim>, reasons: seq<seq<int>>)

function ParseClaims(cs: seq<J>, i: nat, acc: ClaimsParse): ClaimsParse
  decreases |cs| - i
{
  if i >= |cs| then acc
  else
    var c := cs[i];
    var w := U("claims[") + IntStr(i) + U("]");
    if !c.JObj? then ParseClaims(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(" must be an object {leg, unit, amount}")]))
    else
      var leg := Str(Get(Some(c), U("leg")));
      if leg != Some(JStr(U("deposit"))) && leg != Some(JStr(U("redeem"))) then ParseClaims(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".leg must be \"deposit\" or \"redeem\"")]))
      else
        var u := Str(Get(Some(c), U("unit")));
        var unit := if u.None? then U("requested") else u.v.s;
        if unit != U("requested") && unit != U("received") then ParseClaims(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".unit, if supplied, must be \"requested\" (deposit: assets, redeem: shares) or \"received\" (deposit: shares, redeem: assets)")]))
        else
          var a := ParseUint(Get(Some(c), U("amount")));
          if a.NoInt? then ParseClaims(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".amount must be a non-negative uint256")]))
          else ParseClaims(cs, i + 1, ClaimsParse(acc.claims + [PClaim(leg == Some(JStr(U("deposit"))), unit == U("requested"), a.n)], acc.reasons))
}

predicate RequestIdOk(t: seq<int>) {
  t == U("0") || (|t| > 0 && '1' as int <= t[0] <= '9' as int && AllDec(t)) || (|t| > 2 && t[0] == '0' as int && t[1] == 'x' as int && AllHex(t[2..]))
}

datatype State = State(din: int, dout: int, dcin: int, dcout: int, rin: int, rout: int, rcin: int, rcout: int, rows: seq<ClaimRow>, over: bool, without: bool, drift: bool)

const NOTHING_CLAIMABLE: seq<int> := U("Nothing is in the Claimable state for this leg. ERC-7540: \"Requests MUST NOT skip or otherwise short-circuit the Claim state\" -- a pending amount cannot be claimed until the vault has made it claimable.")

function Claim(c: PClaim, i: int, up: bool, aggregate: bool, rateIn: int, rateOut: int, st: State): State {
  var legName := if c.dep then U("deposit") else U("redeem");
  var unit := if c.requested then U("requested") else U("received");
  var remIn := if c.dep then st.din else st.rin;
  var remOut := if c.dep then st.dout else st.rout;
  if rateIn <= 0 || rateOut <= 0 then
    st.(rows := st.rows + [ClaimRow(i, legName, unit, c.amount, NoInt, NoInt, NoInt, true, NOTHING_CLAIMABLE, false, NoInt, 0, remIn, remOut)], without := true)
  else
    var consumed := if c.requested then c.amount else MulDiv(c.amount, rateIn, rateOut, up);
    var received := if c.requested then MulDiv(c.amount, rateOut, rateIn, up) else c.amount;
    var other := if c.requested then MulDiv(c.amount, rateOut, rateIn, !up) else c.amount;
    if consumed > remIn || received > remOut then
      st.(rows := st.rows + [ClaimRow(i, legName, unit, c.amount, AnInt(consumed), AnInt(received), AnInt(other), true,
        U("Claim exceeds what remains claimable on the ") + legName + U(" leg (would consume ") + NatStr(consumed) + U(" of ") + NatStr(remIn) + U(" and pay out ") + NatStr(received) + U(" of ") + NatStr(remOut) + U(")."),
        false, NoInt, 0, remIn, remOut)], over := true)
    else
      var settled := if consumed <= 0 then NoInt else AnInt(MulDiv(received, RATE_SCALE, consumed, false));
      var openRate := MulDiv(rateOut, RATE_SCALE, rateIn, false);
      var drifted := settled.AnInt? && consumed > 0 && (var tol := MulDiv(RATE_SCALE, 1, consumed, true); var diff := if settled.n >= openRate then settled.n - openRate else openRate - settled.n; diff > tol);
      var row := ClaimRow(i, legName, unit, c.amount, AnInt(consumed), AnInt(received), AnInt(other), false, [], c.requested && received != other, settled, openRate, remIn, remOut);
      var st2 := if c.dep then st.(din := remIn - consumed, dout := remOut - received, dcin := st.dcin + consumed, dcout := st.dcout + received)
                 else st.(rin := remIn - consumed, rout := remOut - received, rcin := st.rcin + consumed, rcout := st.rcout + received);
      st2.(rows := st.rows + [row], drift := st.drift || (drifted && !aggregate))
}

function Claims(cs: seq<PClaim>, i: nat, up: bool, aggregate: bool, dep: LegIn, red: LegIn, st: State): State
  decreases |cs| - i
{
  if i >= |cs| then st
  else
    var c := cs[i];
    Claims(cs, i + 1, up, aggregate, dep, red, Claim(c, i, up, aggregate, if c.dep then dep.cin else red.cin, if c.dep then dep.cout else red.cout, st))
}

const INV0_NAME: seq<int> := U("pending_and_claimable_disjoint")

const INV0_SOURCE: seq<int> := U("ERC-7540: pendingDepositRequest/claimableDepositRequest (and the redeem pair) each exclude the other state's amount.")

const INV0_DETAIL: seq<int> := U("Structural: this kernel models pending and claimable as separate buckets and never moves an amount between them, so the two views can never double-count. A claim only ever draws from the claimable bucket.")

const INV1_NAME: seq<int> := U("claim_never_skips_claimable_state")

const INV1_SOURCE: seq<int> := U("ERC-7540: \"Requests MUST NOT skip or otherwise short-circuit the Claim state.\"")

const INV1_BAD: seq<int> := U("At least one claim was attempted against a leg with nothing in the Claimable state; it was rejected rather than drawn from pending.")

const INV1_OK: seq<int> := U("Every claim drew only from an amount already in the Claimable state.")

const INV2_NAME: seq<int> := U("claim_within_claimable_bounds")

const INV2_SOURCE: seq<int> := U("ERC-7540 max* views track the claimable amount (the standard notes maxDeposit moves in sync with claimableDepositRequest).")

const INV2_BAD: seq<int> := U("At least one claim exceeded the remaining claimable amount on its leg and was rejected.")

const INV2_OK: seq<int> := U("No claim exceeded its leg's remaining claimable amount.")

const INV3_NAME: seq<int> := U("single_prorata_rate_for_nonzero_request_id")

const INV3_SOURCE: seq<int> := U("ERC-7540: \"If a Request with requestId != 0 becomes partially claimable, all requests of the same requestId MUST become claimable at the same pro-rata rate.\"")

const INV3_NA: seq<int> := U("Not applicable: request_id is 0, the aggregate-by-controller convention, where amounts from separate requests are fungible and no single per-request rate is asserted.")

const INV3_BAD: seq<int> := U("A claim settled at a rate differing from its bucket's opening rate by more than one unit of the requested side, which rounding alone cannot explain.")

const INV3_OK: seq<int> := U("Every claim settled at its bucket's opening pro-rata rate, within one unit of the requested side.")

const INV4_NAME: seq<int> := U("partial_claim_rounding_direction_is_declared_not_mandated")

const INV4_SOURCE: seq<int> := U("ERC-7540 states no rounding direction for a partial claim. ERC-4626 fixes a direction per function; ERC-7540 does not extend that to claims.")


function ReqIdOf(pp: Opt): seq<int> { var rid := Str(Get(pp, U("request_id"))); if rid.None? then U("0") else rid.v.s }

function AggOf(pp: Opt): bool { ReqIdOf(pp) == U("0") || ReqIdOf(pp) == U("0x0") }

function RoundOf(pp: Opt): J { var cr := Get(pp, U("claim_rounding")); if cr.None? || cr.v == JNull then JStr(U("down")) else cr.v }

function DepLeg(pp: Opt): LegParse { ParseLeg(Get(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit")) }

function RedLeg(pp: Opt): LegParse { ParseLeg(Get(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem")) }

function RawClaims(pp: Opt): J { var rc := Get(pp, U("claims")); if rc.None? || rc.v == JNull then JArr([]) else rc.v }

function PClaims(pp: Opt): ClaimsParse { if RawClaims(pp).JArr? then ParseClaims(RawClaims(pp).a, 0, ClaimsParse([], [])) else ClaimsParse([], []) }

opaque function Compute(pp0: Opt): Out {
  // pp = (pp !== null && typeof pp === 'object') ? pp : {}: reads on anything else find nothing
  var pp := pp0;
  var request_id := ReqIdOf(pp);
  var r1 := if RequestIdOk(request_id) then [] else [U("request_id, if supplied, must be a non-negative integer as a decimal or 0x-hex string (\"0\" means the aggregate-by-controller convention)")];
  var aggregate := AggOf(pp);
  var rounding := RoundOf(pp);
  var r2 := if rounding != JStr(U("down")) && rounding != JStr(U("up")) then [U("claim_rounding, if supplied, must be \"down\" or \"up\" -- ERC-7540 mandates no direction for a partial claim, so one must be declared")] else [];
  var dl := DepLeg(pp);
  var rl := RedLeg(pp);
  var r3 := if RawClaims(pp).JArr? then [] else [U("claims, if supplied, must be an array of {leg, unit, amount} entries")];
  var pc := PClaims(pp);
  var reasons := r1 + r2 + dl.reasons + rl.reasons + r3 + pc.reasons;
  var chain_id := Str(Get(pp, U("chain_id")));
  var network := Str(Get(pp, U("network_label")));
  var zero := LegOut(0, 0, 0, 0, 0);
  if |reasons| > 0 || dl.leg.NoneO? || rl.leg.NoneO? then
    Out(false, JNull, JNull, [], false, JNull, zero, zero, [], zero, zero, [], if |reasons| > 0 then reasons else [U("one or more request legs were malformed")], Dust(0, 0, 0, 0), SCOPE_NOTE, DUST_NOTE, RATE_SCALE)
  else
    var d := dl.leg.x; var r := rl.leg.x;
    var up := rounding == JStr(U("up"));
    var st := Claims(pc.claims, 0, up, aggregate, d, r, State(d.cin, d.cout, 0, 0, r.cin, r.cout, 0, 0, [], false, false, false));
    var invs := [
      Inv(INV0_NAME, INV0_SOURCE, true, NoBool, INV0_DETAIL),
      Inv(INV1_NAME, INV1_SOURCE, !st.without, NoBool, if st.without then INV1_BAD else INV1_OK),
      Inv(INV2_NAME, INV2_SOURCE, !st.over, NoBool, if st.over then INV2_BAD else INV2_OK),
      Inv(INV3_NAME, INV3_SOURCE, !st.drift, ABool(!aggregate), if aggregate then INV3_NA else if st.drift then INV3_BAD else INV3_OK),
      Inv(INV4_NAME, INV4_SOURCE, true, NoBool, U("Direction \"") + rounding.s + U("\" was supplied by the caller, not derived from the standard. Each claim reports what the opposite direction would have produced."))];
    Out(true, if chain_id.None? then JNull else chain_id.v, if network.None? then JNull else network.v, request_id, aggregate, rounding,
      LegOut(d.pending, d.cin, d.cout, 0, 0), LegOut(r.pending, r.cin, r.cout, 0, 0), st.rows,
      LegOut(d.pending, st.din, st.dout, st.dcin, st.dcout), LegOut(r.pending, st.rin, st.rout, st.rcin, st.rcout), invs, [],
      Dust(if st.din == 0 then st.dout else 0, if st.dout == 0 then st.din else 0, if st.rin == 0 then st.rout else 0, if st.rout == 0 then st.rin else 0), SCOPE_NOTE, DUST_NOTE, RATE_SCALE)
}

lemma Group0(pp: Opt)
  ensures var o := Compute(pp); o.ok ==> o.reasons == []
  ensures var o := Compute(pp); !o.ok ==> |o.reasons| > 0 && o.claims == [] && o.invariants == []
  ensures var o := Compute(pp); o.ok ==> o.request_id == SReqId(pp) && SReqOk(o.request_id)
  ensures var o := Compute(pp); o.ok ==> o.aggregate == (o.request_id == U("0") || o.request_id == U("0x0"))
  ensures var o := Compute(pp); o.ok ==> o.rounding == SRounding(pp) && (o.rounding == JStr(U("down")) || o.rounding == JStr(U("up")))
  ensures var o := Compute(pp); o.ok ==> o.deposit_open.pending >= 0 && o.deposit_open.cin >= 0 && o.deposit_open.cout >= 0 && o.redeem_open.pending >= 0 && o.redeem_open.cin >= 0 && o.redeem_open.cout >= 0
  ensures var o := Compute(pp); o.ok ==> (o.deposit_open.cin == 0 <==> o.deposit_open.cout == 0) && (o.redeem_open.cin == 0 <==> o.redeem_open.cout == 0)
{
  reveal TScopeNote(), TDustNote(), TNothingClaimable(), TInv0Name(), TInv1Name(), TInv3Name(), TInv4Name(), TInv0Source(), TInv1Source(), TInv2Source(), TInv3Source(), TInv4Source(), TInv0Detail(), TInv1Holds(), TInv1Fails(), TInv2Holds(), TInv2Fails(), TInv3NotApplicable(), TInv3Holds(), TInv3Fails(), TInv4DetailTail();
  reveal Compute();
  reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();
  Facts(pp);
  Facts2(pp);
  RawRows(pp);
  RemFacts(pp);
}

lemma Group1(pp: Opt)
  ensures var o := Compute(pp); o.ok ==> o.deposit_close.pending == o.deposit_open.pending && o.redeem_close.pending == o.redeem_open.pending
  ensures var o := Compute(pp); o.ok ==> o.deposit_close.cin + o.deposit_close.claimed_in == o.deposit_open.cin && o.deposit_close.cout + o.deposit_close.claimed_out == o.deposit_open.cout
  ensures var o := Compute(pp); o.ok ==> o.redeem_close.cin + o.redeem_close.claimed_in == o.redeem_open.cin && o.redeem_close.cout + o.redeem_close.claimed_out == o.redeem_open.cout
  ensures var o := Compute(pp); o.ok ==> o.deposit_close.cin >= 0 && o.deposit_close.cout >= 0 && o.redeem_close.cin >= 0 && o.redeem_close.cout >= 0
  ensures var o := Compute(pp); o.ok ==> o.deposit_close.claimed_in == SSumIn(o.claims, true) && o.deposit_close.claimed_out == SSumOut(o.claims, true)
  ensures var o := Compute(pp); o.ok ==> o.redeem_close.claimed_in == SSumIn(o.claims, false) && o.redeem_close.claimed_out == SSumOut(o.claims, false)
  ensures var o := Compute(pp); o.ok ==> o.deposit_open.claimed_in == 0 && o.deposit_open.claimed_out == 0 && o.redeem_open.claimed_in == 0 && o.redeem_open.claimed_out == 0
{
  reveal TScopeNote(), TDustNote(), TNothingClaimable(), TInv0Name(), TInv1Name(), TInv3Name(), TInv4Name(), TInv0Source(), TInv1Source(), TInv2Source(), TInv3Source(), TInv4Source(), TInv0Detail(), TInv1Holds(), TInv1Fails(), TInv2Holds(), TInv2Fails(), TInv3NotApplicable(), TInv3Holds(), TInv3Fails(), TInv4DetailTail();
  reveal Compute();
  reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();
  Facts(pp);
  Facts2(pp);
  RawRows(pp);
  RemFacts(pp);
}

lemma Group2(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> o.claims[i].index == i && (o.claims[i].leg == U("deposit") || o.claims[i].leg == U("redeem")) && (o.claims[i].unit == U("requested") || o.claims[i].unit == U("received"))
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> (o.claims[i].consumed == NoInt <==> SOpenIn(o, o.claims[i]) == 0)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> o.claims[i].consumed == NoInt ==> o.claims[i].rejected && o.claims[i].received == NoInt && o.claims[i].other == NoInt
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> (SOpenIn(o, o.claims[i]) > 0 && SOpenOut(o, o.claims[i]) > 0 && o.claims[i].consumed != NoInt && o.claims[i].unit == U("requested")) ==> o.claims[i].consumed == AnInt(o.claims[i].amount) && o.claims[i].received == AnInt(SMulDiv(o.claims[i].amount, SOpenOut(o, o.claims[i]), SOpenIn(o, o.claims[i]), o.rounding == JStr(U("up")))) && o.claims[i].other == AnInt(SMulDiv(o.claims[i].amount, SOpenOut(o, o.claims[i]), SOpenIn(o, o.claims[i]), !(o.rounding == JStr(U("up")))))
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> (SOpenIn(o, o.claims[i]) > 0 && SOpenOut(o, o.claims[i]) > 0 && o.claims[i].consumed != NoInt && o.claims[i].unit == U("received")) ==> o.claims[i].received == AnInt(o.claims[i].amount) && o.claims[i].other == AnInt(o.claims[i].amount) && o.claims[i].consumed == AnInt(SMulDiv(o.claims[i].amount, SOpenIn(o, o.claims[i]), SOpenOut(o, o.claims[i]), o.rounding == JStr(U("up"))))
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> o.claims[i].reason == [] && o.claims[i].rounding_changes == (o.claims[i].unit == U("requested") && o.claims[i].received != o.claims[i].other)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> SOpenIn(o, o.claims[i]) > 0 && o.claims[i].opening_rate == SOpenOut(o, o.claims[i]) * 1000000000000000000 / SOpenIn(o, o.claims[i])
{
  reveal TScopeNote(), TDustNote(), TNothingClaimable(), TInv0Name(), TInv1Name(), TInv3Name(), TInv4Name(), TInv0Source(), TInv1Source(), TInv2Source(), TInv3Source(), TInv4Source(), TInv0Detail(), TInv1Holds(), TInv1Fails(), TInv2Holds(), TInv2Fails(), TInv3NotApplicable(), TInv3Holds(), TInv3Fails(), TInv4DetailTail();
  reveal Compute();
  reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();
  Facts(pp);
  Facts2(pp);
  RawRows(pp);
  RemFacts(pp);
}

lemma Group3(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> (o.claims[i].settled == NoInt <==> o.claims[i].consumed == AnInt(0))
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && o.invariants[0].holds && o.invariants[4].holds
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && (o.invariants[1].holds <==> forall i :: 0 <= i < |o.claims| ==> o.claims[i].consumed != NoInt)
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && (o.invariants[2].holds <==> forall i :: 0 <= i < |o.claims| ==> !(o.claims[i].rejected && o.claims[i].consumed != NoInt))
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && o.invariants[3].applicable == ABool(!o.aggregate) && (o.aggregate ==> o.invariants[3].holds)
  ensures var o := Compute(pp); o.ok ==> o.dust == Dust(if o.deposit_close.cin == 0 then o.deposit_close.cout else 0, if o.deposit_close.cout == 0 then o.deposit_close.cin else 0, if o.redeem_close.cin == 0 then o.redeem_close.cout else 0, if o.redeem_close.cout == 0 then o.redeem_close.cin else 0)
  ensures var o := Compute(pp); o.note == TScopeNote() && o.dust_note == TDustNote() && o.rate_scale == 1000000000000000000
{
  reveal TScopeNote(), TDustNote(), TNothingClaimable(), TInv0Name(), TInv1Name(), TInv3Name(), TInv4Name(), TInv0Source(), TInv1Source(), TInv2Source(), TInv3Source(), TInv4Source(), TInv0Detail(), TInv1Holds(), TInv1Fails(), TInv2Holds(), TInv2Fails(), TInv3NotApplicable(), TInv3Holds(), TInv3Fails(), TInv4DetailTail();
  reveal Compute();
  reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();
  Facts(pp);
  Facts2(pp);
  RawRows(pp);
  RemFacts(pp);
}

lemma Group4(pp: Opt)
  ensures var o := Compute(pp); o.ok <==> (SReqOk(SReqId(pp)) && (SRounding(pp) == JStr(U("down")) || SRounding(pp) == JStr(U("up"))) && SLegOk(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares")) && SLegOk(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets")) && SRaw(pp).JArr? && SCountBad(SRaw(pp).a) == 0)
  ensures var o := Compute(pp); o.ok ==> o.deposit_open == LegOut(SUint(SIn(SIn(pp, U("deposit")), U("pending_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_shares"))), 0, 0)
  ensures var o := Compute(pp); o.ok ==> o.redeem_open == LegOut(SUint(SIn(SIn(pp, U("redeem")), U("pending_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_assets"))), 0, 0)
  ensures var o := Compute(pp); o.ok && SRaw(pp).JArr? ==> |o.claims| == |SRaw(pp).a| && forall i :: 0 <= i < |o.claims| ==> o.claims[i].amount == SUint(SIn(Some(SRaw(pp).a[i]), U("amount"))) && o.claims[i].leg == SLegText(SRaw(pp).a[i]) && o.claims[i].unit == SUnitText(SRaw(pp).a[i])
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> (o.claims[i].consumed == NoInt ==> o.claims[i].reason == TNothingClaimable())
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> (o.claims[i].rejected && o.claims[i].consumed != NoInt) ==> SAmt(o.claims[i].consumed) >= 0 && SAmt(o.claims[i].received) >= 0 && o.claims[i].rem_in >= 0 && o.claims[i].rem_out >= 0 && (SAmt(o.claims[i].consumed) > o.claims[i].rem_in || SAmt(o.claims[i].received) > o.claims[i].rem_out) && o.claims[i].reason == SOverText(o.claims[i])
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> SAmt(o.claims[i].consumed) <= o.claims[i].rem_in && SAmt(o.claims[i].received) <= o.claims[i].rem_out
{
  reveal TScopeNote(), TDustNote(), TNothingClaimable(), TInv0Name(), TInv1Name(), TInv3Name(), TInv4Name(), TInv0Source(), TInv1Source(), TInv2Source(), TInv3Source(), TInv4Source(), TInv0Detail(), TInv1Holds(), TInv1Fails(), TInv2Holds(), TInv2Fails(), TInv3NotApplicable(), TInv3Holds(), TInv3Fails(), TInv4DetailTail();
  reveal Compute();
  reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();
  Facts(pp);
  Facts2(pp);
  RawRows(pp);
  RemFacts(pp);
}

lemma Group5(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> o.claims[i].rem_in == SRemIn(o, i) && o.claims[i].rem_out == SRemOut(o, i)
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && (o.invariants[3].holds <==> (o.aggregate || forall i :: 0 <= i < |o.claims| ==> !SDrift(o.claims[i])))
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && o.invariants[0].name == TInv0Name() && o.invariants[1].name == TInv1Name() && o.invariants[2].name == U("claim_within_claimable_bounds") && o.invariants[3].name == TInv3Name() && o.invariants[4].name == TInv4Name()
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && o.invariants[0].source == TInv0Source() && o.invariants[1].source == TInv1Source() && o.invariants[2].source == TInv2Source() && o.invariants[3].source == TInv3Source() && o.invariants[4].source == TInv4Source()
  ensures var o := Compute(pp); o.ok ==> |o.invariants| == 5 && o.invariants[0].detail == TInv0Detail() && o.invariants[1].detail == (if o.invariants[1].holds then TInv1Holds() else TInv1Fails()) && o.invariants[2].detail == (if o.invariants[2].holds then TInv2Holds() else TInv2Fails()) && o.invariants[3].detail == (if o.aggregate then TInv3NotApplicable() else if o.invariants[3].holds then TInv3Holds() else TInv3Fails()) && o.rounding.JStr? && o.invariants[4].detail == U("Direction \"") + o.rounding.s + TInv4DetailTail()
{
  reveal TScopeNote(), TDustNote(), TNothingClaimable(), TInv0Name(), TInv1Name(), TInv3Name(), TInv4Name(), TInv0Source(), TInv1Source(), TInv2Source(), TInv3Source(), TInv4Source(), TInv0Detail(), TInv1Holds(), TInv1Fails(), TInv2Holds(), TInv2Fails(), TInv3NotApplicable(), TInv3Holds(), TInv3Fails(), TInv4DetailTail();
  reveal Compute();
  reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();
  Facts(pp);
  Facts2(pp);
  RawRows(pp);
  RemFacts(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.ok ==> o.reasons == []
  ensures !o.ok ==> |o.reasons| > 0 && o.claims == [] && o.invariants == []
  ensures o.ok ==> o.request_id == SReqId(pp) && SReqOk(o.request_id)
  ensures o.ok ==> o.aggregate == (o.request_id == U("0") || o.request_id == U("0x0"))
  ensures o.ok ==> o.rounding == SRounding(pp) && (o.rounding == JStr(U("down")) || o.rounding == JStr(U("up")))
  ensures o.ok ==> o.deposit_open.pending >= 0 && o.deposit_open.cin >= 0 && o.deposit_open.cout >= 0 && o.redeem_open.pending >= 0 && o.redeem_open.cin >= 0 && o.redeem_open.cout >= 0
  ensures o.ok ==> (o.deposit_open.cin == 0 <==> o.deposit_open.cout == 0) && (o.redeem_open.cin == 0 <==> o.redeem_open.cout == 0)
  ensures o.ok ==> o.deposit_close.pending == o.deposit_open.pending && o.redeem_close.pending == o.redeem_open.pending
  ensures o.ok ==> o.deposit_close.cin + o.deposit_close.claimed_in == o.deposit_open.cin && o.deposit_close.cout + o.deposit_close.claimed_out == o.deposit_open.cout
  ensures o.ok ==> o.redeem_close.cin + o.redeem_close.claimed_in == o.redeem_open.cin && o.redeem_close.cout + o.redeem_close.claimed_out == o.redeem_open.cout
  ensures o.ok ==> o.deposit_close.cin >= 0 && o.deposit_close.cout >= 0 && o.redeem_close.cin >= 0 && o.redeem_close.cout >= 0
  ensures o.ok ==> o.deposit_close.claimed_in == SSumIn(o.claims, true) && o.deposit_close.claimed_out == SSumOut(o.claims, true)
  ensures o.ok ==> o.redeem_close.claimed_in == SSumIn(o.claims, false) && o.redeem_close.claimed_out == SSumOut(o.claims, false)
  ensures o.ok ==> o.deposit_open.claimed_in == 0 && o.deposit_open.claimed_out == 0 && o.redeem_open.claimed_in == 0 && o.redeem_open.claimed_out == 0
  ensures forall i :: 0 <= i < |o.claims| ==> o.claims[i].index == i && (o.claims[i].leg == U("deposit") || o.claims[i].leg == U("redeem")) && (o.claims[i].unit == U("requested") || o.claims[i].unit == U("received"))
  ensures forall i :: 0 <= i < |o.claims| ==> (o.claims[i].consumed == NoInt <==> SOpenIn(o, o.claims[i]) == 0)
  ensures forall i :: 0 <= i < |o.claims| ==> o.claims[i].consumed == NoInt ==> o.claims[i].rejected && o.claims[i].received == NoInt && o.claims[i].other == NoInt
  ensures forall i :: 0 <= i < |o.claims| ==> (SOpenIn(o, o.claims[i]) > 0 && SOpenOut(o, o.claims[i]) > 0 && o.claims[i].consumed != NoInt && o.claims[i].unit == U("requested")) ==> o.claims[i].consumed == AnInt(o.claims[i].amount) && o.claims[i].received == AnInt(SMulDiv(o.claims[i].amount, SOpenOut(o, o.claims[i]), SOpenIn(o, o.claims[i]), o.rounding == JStr(U("up")))) && o.claims[i].other == AnInt(SMulDiv(o.claims[i].amount, SOpenOut(o, o.claims[i]), SOpenIn(o, o.claims[i]), !(o.rounding == JStr(U("up")))))
  ensures forall i :: 0 <= i < |o.claims| ==> (SOpenIn(o, o.claims[i]) > 0 && SOpenOut(o, o.claims[i]) > 0 && o.claims[i].consumed != NoInt && o.claims[i].unit == U("received")) ==> o.claims[i].received == AnInt(o.claims[i].amount) && o.claims[i].other == AnInt(o.claims[i].amount) && o.claims[i].consumed == AnInt(SMulDiv(o.claims[i].amount, SOpenIn(o, o.claims[i]), SOpenOut(o, o.claims[i]), o.rounding == JStr(U("up"))))
  ensures forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> o.claims[i].reason == [] && o.claims[i].rounding_changes == (o.claims[i].unit == U("requested") && o.claims[i].received != o.claims[i].other)
  ensures forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> SOpenIn(o, o.claims[i]) > 0 && o.claims[i].opening_rate == SOpenOut(o, o.claims[i]) * 1000000000000000000 / SOpenIn(o, o.claims[i])
  ensures forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> (o.claims[i].settled == NoInt <==> o.claims[i].consumed == AnInt(0))
  ensures o.ok ==> |o.invariants| == 5 && o.invariants[0].holds && o.invariants[4].holds
  ensures o.ok ==> |o.invariants| == 5 && (o.invariants[1].holds <==> forall i :: 0 <= i < |o.claims| ==> o.claims[i].consumed != NoInt)
  ensures o.ok ==> |o.invariants| == 5 && (o.invariants[2].holds <==> forall i :: 0 <= i < |o.claims| ==> !(o.claims[i].rejected && o.claims[i].consumed != NoInt))
  ensures o.ok ==> |o.invariants| == 5 && o.invariants[3].applicable == ABool(!o.aggregate) && (o.aggregate ==> o.invariants[3].holds)
  ensures o.ok ==> o.dust == Dust(if o.deposit_close.cin == 0 then o.deposit_close.cout else 0, if o.deposit_close.cout == 0 then o.deposit_close.cin else 0, if o.redeem_close.cin == 0 then o.redeem_close.cout else 0, if o.redeem_close.cout == 0 then o.redeem_close.cin else 0)
  ensures o.note == TScopeNote() && o.dust_note == TDustNote() && o.rate_scale == 1000000000000000000
  ensures o.ok <==> (SReqOk(SReqId(pp)) && (SRounding(pp) == JStr(U("down")) || SRounding(pp) == JStr(U("up"))) && SLegOk(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares")) && SLegOk(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets")) && SRaw(pp).JArr? && SCountBad(SRaw(pp).a) == 0)
  ensures o.ok ==> o.deposit_open == LegOut(SUint(SIn(SIn(pp, U("deposit")), U("pending_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_shares"))), 0, 0)
  ensures o.ok ==> o.redeem_open == LegOut(SUint(SIn(SIn(pp, U("redeem")), U("pending_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_assets"))), 0, 0)
  ensures o.ok && SRaw(pp).JArr? ==> |o.claims| == |SRaw(pp).a| && forall i :: 0 <= i < |o.claims| ==> o.claims[i].amount == SUint(SIn(Some(SRaw(pp).a[i]), U("amount"))) && o.claims[i].leg == SLegText(SRaw(pp).a[i]) && o.claims[i].unit == SUnitText(SRaw(pp).a[i])
  ensures o.reasons == (if SReqOk(SReqId(pp)) then [] else [SR_REQ]) + (if SRounding(pp) == JStr(U("down")) || SRounding(pp) == JStr(U("up")) then [] else [SR_ROUND]) + SLegR(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit")) + SLegR(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem")) + (if SRaw(pp).JArr? then SClaimR(SRaw(pp).a, 0) else [SR_CLAIMS])
  ensures forall i :: 0 <= i < |o.claims| ==> (o.claims[i].consumed == NoInt ==> o.claims[i].reason == TNothingClaimable())
  ensures forall i :: 0 <= i < |o.claims| ==> (o.claims[i].rejected && o.claims[i].consumed != NoInt) ==> SAmt(o.claims[i].consumed) >= 0 && SAmt(o.claims[i].received) >= 0 && o.claims[i].rem_in >= 0 && o.claims[i].rem_out >= 0 && (SAmt(o.claims[i].consumed) > o.claims[i].rem_in || SAmt(o.claims[i].received) > o.claims[i].rem_out) && o.claims[i].reason == SOverText(o.claims[i])
  ensures forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> SAmt(o.claims[i].consumed) <= o.claims[i].rem_in && SAmt(o.claims[i].received) <= o.claims[i].rem_out
  ensures forall i :: 0 <= i < |o.claims| ==> o.claims[i].rem_in == SRemIn(o, i) && o.claims[i].rem_out == SRemOut(o, i)
  ensures o.ok ==> |o.invariants| == 5 && (o.invariants[3].holds <==> (o.aggregate || forall i :: 0 <= i < |o.claims| ==> !SDrift(o.claims[i])))
  ensures o.ok ==> |o.invariants| == 5 && o.invariants[0].name == TInv0Name() && o.invariants[1].name == TInv1Name() && o.invariants[2].name == U("claim_within_claimable_bounds") && o.invariants[3].name == TInv3Name() && o.invariants[4].name == TInv4Name()
  ensures o.ok ==> |o.invariants| == 5 && o.invariants[0].source == TInv0Source() && o.invariants[1].source == TInv1Source() && o.invariants[2].source == TInv2Source() && o.invariants[3].source == TInv3Source() && o.invariants[4].source == TInv4Source()
  ensures o.ok ==> |o.invariants| == 5 && o.invariants[0].detail == TInv0Detail() && o.invariants[1].detail == (if o.invariants[1].holds then TInv1Holds() else TInv1Fails()) && o.invariants[2].detail == (if o.invariants[2].holds then TInv2Holds() else TInv2Fails()) && o.invariants[3].detail == (if o.aggregate then TInv3NotApplicable() else if o.invariants[3].holds then TInv3Holds() else TInv3Fails()) && o.rounding.JStr? && o.invariants[4].detail == U("Direction \"") + o.rounding.s + TInv4DetailTail()
{
  Group0(pp);
  Group1(pp);
  Group2(pp);
  Group3(pp);
  Group4(pp);
  Group5(pp);
  HR(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.ok ==> o.reasons == [];
  assert !o.ok ==> |o.reasons| > 0 && o.claims == [] && o.invariants == [];
  assert o.ok ==> o.request_id == SReqId(pp) && SReqOk(o.request_id);
  assert o.ok ==> o.aggregate == (o.request_id == U("0") || o.request_id == U("0x0"));
  assert o.ok ==> o.rounding == SRounding(pp) && (o.rounding == JStr(U("down")) || o.rounding == JStr(U("up")));
  assert o.ok ==> o.deposit_open.pending >= 0 && o.deposit_open.cin >= 0 && o.deposit_open.cout >= 0 && o.redeem_open.pending >= 0 && o.redeem_open.cin >= 0 && o.redeem_open.cout >= 0;
  assert o.ok ==> (o.deposit_open.cin == 0 <==> o.deposit_open.cout == 0) && (o.redeem_open.cin == 0 <==> o.redeem_open.cout == 0);
  assert o.ok ==> o.deposit_close.pending == o.deposit_open.pending && o.redeem_close.pending == o.redeem_open.pending;
  assert o.ok ==> o.deposit_close.cin + o.deposit_close.claimed_in == o.deposit_open.cin && o.deposit_close.cout + o.deposit_close.claimed_out == o.deposit_open.cout;
  assert o.ok ==> o.redeem_close.cin + o.redeem_close.claimed_in == o.redeem_open.cin && o.redeem_close.cout + o.redeem_close.claimed_out == o.redeem_open.cout;
  assert o.ok ==> o.deposit_close.cin >= 0 && o.deposit_close.cout >= 0 && o.redeem_close.cin >= 0 && o.redeem_close.cout >= 0;
  assert o.ok ==> o.deposit_close.claimed_in == SSumIn(o.claims, true) && o.deposit_close.claimed_out == SSumOut(o.claims, true);
  assert o.ok ==> o.redeem_close.claimed_in == SSumIn(o.claims, false) && o.redeem_close.claimed_out == SSumOut(o.claims, false);
  assert o.ok ==> o.deposit_open.claimed_in == 0 && o.deposit_open.claimed_out == 0 && o.redeem_open.claimed_in == 0 && o.redeem_open.claimed_out == 0;
  assert forall i :: 0 <= i < |o.claims| ==> o.claims[i].index == i && (o.claims[i].leg == U("deposit") || o.claims[i].leg == U("redeem")) && (o.claims[i].unit == U("requested") || o.claims[i].unit == U("received"));
  assert forall i :: 0 <= i < |o.claims| ==> (o.claims[i].consumed == NoInt <==> SOpenIn(o, o.claims[i]) == 0);
  assert forall i :: 0 <= i < |o.claims| ==> o.claims[i].consumed == NoInt ==> o.claims[i].rejected && o.claims[i].received == NoInt && o.claims[i].other == NoInt;
  assert forall i :: 0 <= i < |o.claims| ==> (SOpenIn(o, o.claims[i]) > 0 && SOpenOut(o, o.claims[i]) > 0 && o.claims[i].consumed != NoInt && o.claims[i].unit == U("requested")) ==> o.claims[i].consumed == AnInt(o.claims[i].amount) && o.claims[i].received == AnInt(SMulDiv(o.claims[i].amount, SOpenOut(o, o.claims[i]), SOpenIn(o, o.claims[i]), o.rounding == JStr(U("up")))) && o.claims[i].other == AnInt(SMulDiv(o.claims[i].amount, SOpenOut(o, o.claims[i]), SOpenIn(o, o.claims[i]), !(o.rounding == JStr(U("up")))));
  assert forall i :: 0 <= i < |o.claims| ==> (SOpenIn(o, o.claims[i]) > 0 && SOpenOut(o, o.claims[i]) > 0 && o.claims[i].consumed != NoInt && o.claims[i].unit == U("received")) ==> o.claims[i].received == AnInt(o.claims[i].amount) && o.claims[i].other == AnInt(o.claims[i].amount) && o.claims[i].consumed == AnInt(SMulDiv(o.claims[i].amount, SOpenIn(o, o.claims[i]), SOpenOut(o, o.claims[i]), o.rounding == JStr(U("up"))));
  assert forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> o.claims[i].reason == [] && o.claims[i].rounding_changes == (o.claims[i].unit == U("requested") && o.claims[i].received != o.claims[i].other);
  assert forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> SOpenIn(o, o.claims[i]) > 0 && o.claims[i].opening_rate == SOpenOut(o, o.claims[i]) * 1000000000000000000 / SOpenIn(o, o.claims[i]);
  assert forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> (o.claims[i].settled == NoInt <==> o.claims[i].consumed == AnInt(0));
  assert o.ok ==> |o.invariants| == 5 && o.invariants[0].holds && o.invariants[4].holds;
  assert o.ok ==> |o.invariants| == 5 && (o.invariants[1].holds <==> forall i :: 0 <= i < |o.claims| ==> o.claims[i].consumed != NoInt);
  assert o.ok ==> |o.invariants| == 5 && (o.invariants[2].holds <==> forall i :: 0 <= i < |o.claims| ==> !(o.claims[i].rejected && o.claims[i].consumed != NoInt));
  assert o.ok ==> |o.invariants| == 5 && o.invariants[3].applicable == ABool(!o.aggregate) && (o.aggregate ==> o.invariants[3].holds);
  assert o.ok ==> o.dust == Dust(if o.deposit_close.cin == 0 then o.deposit_close.cout else 0, if o.deposit_close.cout == 0 then o.deposit_close.cin else 0, if o.redeem_close.cin == 0 then o.redeem_close.cout else 0, if o.redeem_close.cout == 0 then o.redeem_close.cin else 0);
  assert o.note == TScopeNote() && o.dust_note == TDustNote() && o.rate_scale == 1000000000000000000;
  assert o.ok <==> (SReqOk(SReqId(pp)) && (SRounding(pp) == JStr(U("down")) || SRounding(pp) == JStr(U("up"))) && SLegOk(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares")) && SLegOk(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets")) && SRaw(pp).JArr? && SCountBad(SRaw(pp).a) == 0);
  assert o.ok ==> o.deposit_open == LegOut(SUint(SIn(SIn(pp, U("deposit")), U("pending_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_shares"))), 0, 0);
  assert o.ok ==> o.redeem_open == LegOut(SUint(SIn(SIn(pp, U("redeem")), U("pending_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_assets"))), 0, 0);
  assert o.ok && SRaw(pp).JArr? ==> |o.claims| == |SRaw(pp).a| && forall i :: 0 <= i < |o.claims| ==> o.claims[i].amount == SUint(SIn(Some(SRaw(pp).a[i]), U("amount"))) && o.claims[i].leg == SLegText(SRaw(pp).a[i]) && o.claims[i].unit == SUnitText(SRaw(pp).a[i]);
  assert o.reasons == (if SReqOk(SReqId(pp)) then [] else [SR_REQ]) + (if SRounding(pp) == JStr(U("down")) || SRounding(pp) == JStr(U("up")) then [] else [SR_ROUND]) + SLegR(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit")) + SLegR(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem")) + (if SRaw(pp).JArr? then SClaimR(SRaw(pp).a, 0) else [SR_CLAIMS]);
  assert forall i :: 0 <= i < |o.claims| ==> (o.claims[i].consumed == NoInt ==> o.claims[i].reason == TNothingClaimable());
  assert forall i :: 0 <= i < |o.claims| ==> (o.claims[i].rejected && o.claims[i].consumed != NoInt) ==> SAmt(o.claims[i].consumed) >= 0 && SAmt(o.claims[i].received) >= 0 && o.claims[i].rem_in >= 0 && o.claims[i].rem_out >= 0 && (SAmt(o.claims[i].consumed) > o.claims[i].rem_in || SAmt(o.claims[i].received) > o.claims[i].rem_out) && o.claims[i].reason == SOverText(o.claims[i]);
  assert forall i :: 0 <= i < |o.claims| ==> !o.claims[i].rejected ==> SAmt(o.claims[i].consumed) <= o.claims[i].rem_in && SAmt(o.claims[i].received) <= o.claims[i].rem_out;
  assert forall i :: 0 <= i < |o.claims| ==> o.claims[i].rem_in == SRemIn(o, i) && o.claims[i].rem_out == SRemOut(o, i);
  assert o.ok ==> |o.invariants| == 5 && (o.invariants[3].holds <==> (o.aggregate || forall i :: 0 <= i < |o.claims| ==> !SDrift(o.claims[i])));
  assert o.ok ==> |o.invariants| == 5 && o.invariants[0].name == TInv0Name() && o.invariants[1].name == TInv1Name() && o.invariants[2].name == U("claim_within_claimable_bounds") && o.invariants[3].name == TInv3Name() && o.invariants[4].name == TInv4Name();
  assert o.ok ==> |o.invariants| == 5 && o.invariants[0].source == TInv0Source() && o.invariants[1].source == TInv1Source() && o.invariants[2].source == TInv2Source() && o.invariants[3].source == TInv3Source() && o.invariants[4].source == TInv4Source();
  assert o.ok ==> |o.invariants| == 5 && o.invariants[0].detail == TInv0Detail() && o.invariants[1].detail == (if o.invariants[1].holds then TInv1Holds() else TInv1Fails()) && o.invariants[2].detail == (if o.invariants[2].holds then TInv2Holds() else TInv2Fails()) && o.invariants[3].detail == (if o.aggregate then TInv3NotApplicable() else if o.invariants[3].holds then TInv3Holds() else TInv3Fails()) && o.rounding.JStr? && o.invariants[4].detail == U("Direction \"") + o.rounding.s + TInv4DetailTail();
}

// ---- Specification helpers, written independently of the functions above ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}

opaque function SIn(x: Opt, key: seq<int>): Opt {
  match x
  case Some(JObj(ps)) => SFind(ps, key)
  case _ => None
}

opaque predicate SWs(c: int) {
  c in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || 8192 <= c <= 8202
}

opaque function SDropL(s: seq<int>): seq<int> decreases |s| { if s != [] && SWs(s[0]) then SDropL(s[1..]) else s }
opaque function SDropR(s: seq<int>): seq<int> decreases |s| { if s != [] && SWs(s[|s| - 1]) then SDropR(s[..|s| - 1]) else s }

// str(v, fallback) with an empty result standing for the fallback
opaque function SText(v: Opt): seq<int> {
  match v
  case Some(JStr(s)) => SDropR(SDropL(s))
  case _ => []
}

opaque function SReqId(pp: Opt): seq<int> { if SText(SIn(pp, U("request_id"))) == [] then [48] else SText(SIn(pp, U("request_id"))) }

opaque function SRounding(pp: Opt): J {
  match SIn(pp, U("claim_rounding"))
  case None => JStr([100, 111, 119, 110])
  case Some(JNull) => JStr([100, 111, 119, 110])
  case Some(v) => v
}

opaque predicate SDec(c: int) { 48 <= c <= 57 }
opaque predicate SHexC(c: int) { 48 <= c <= 57 || 65 <= c <= 70 || 97 <= c <= 102 }

opaque predicate SReqOk(t: seq<int>) {
  t == [48] || (t != [] && 49 <= t[0] <= 57 && (forall c :: c in t ==> SDec(c))) || (|t| >= 3 && t[..2] == [48, 120] && (forall c :: c in t[2..] ==> SHexC(c)))
}

// The amount at x[key] when it is a non-negative integer number (the common case for the proofs below).
opaque function SNumAt(x: Opt, key: seq<int>): int {
  match SIn(x, key)
  case Some(JNum(r)) => r.Floor
  case _ => 0
}

opaque function SMulDiv(a: int, b: int, d: int, up: bool): int requires d > 0 {
  if up then (a * b + d - 1) / d else a * b / d
}

opaque predicate SDep(r: ClaimRow) { r.leg == [100, 101, 112, 111, 115, 105, 116] }

opaque function SOpenIn(o: Out, r: ClaimRow): int { if SDep(r) then o.deposit_open.cin else o.redeem_open.cin }
opaque function SOpenOut(o: Out, r: ClaimRow): int { if SDep(r) then o.deposit_open.cout else o.redeem_open.cout }

opaque function SAmt(m: MInt): int { if m.AnInt? then m.n else 0 }

// What the accepted claims on one leg consumed and paid out, in total.
opaque function SSumIn(rows: seq<ClaimRow>, dep: bool): int decreases |rows| {
  if rows == [] then 0 else SSumIn(rows[..|rows| - 1], dep) + (if !rows[|rows| - 1].rejected && SDep(rows[|rows| - 1]) == dep then SAmt(rows[|rows| - 1].consumed) else 0)
}

opaque function SSumOut(rows: seq<ClaimRow>, dep: bool): int decreases |rows| {
  if rows == [] then 0 else SSumOut(rows[..|rows| - 1], dep) + (if !rows[|rows| - 1].rejected && SDep(rows[|rows| - 1]) == dep then SAmt(rows[|rows| - 1].received) else 0)
}

// Digit value, from the left-hand end, in the given base.
opaque function SDig(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else c - 55 }

opaque function SVal(s: seq<int>, base: int): int decreases |s| { if s == [] then 0 else SVal(s[..|s| - 1], base) * base + SDig(s[|s| - 1]) }

const SMAX: int := 115792089237316195423570985008687907853269984665640564039457584007913129639935

// A uint256 read the kernel's way, or -1 when it is refused.
opaque function SUint(v: Opt): int {
  match v
  case None => 0
  case Some(JNull) => 0
  case Some(JNum(r)) => if r >= 0.0 && r == r.Floor as real then r.Floor else -1
  case Some(JStr(s)) =>
    var t := SDropR(SDropL(s));
    if |t| >= 3 && t[..2] == [48, 120] && (forall c :: c in t[2..] ==> SHexC(c)) then (if SVal(t[2..], 16) <= SMAX then SVal(t[2..], 16) else -1)
    else if t != [] && (forall c :: c in t ==> SDec(c)) then (if SVal(t, 10) <= SMAX then SVal(t, 10) else -1)
    else -1
  case _ => -1
}

opaque predicate SLegOk(x: Opt, pn: seq<int>, inn: seq<int>, outn: seq<int>) {
  match x
  case None => true
  case Some(JNull) => true
  case Some(JObj(_)) => SUint(SIn(x, pn)) >= 0 && SUint(SIn(x, inn)) >= 0 && SUint(SIn(x, outn)) >= 0 && (SUint(SIn(x, inn)) == 0 <==> SUint(SIn(x, outn)) == 0)
  case _ => false
}

opaque function SRaw(pp: Opt): J {
  match SIn(pp, [99, 108, 97, 105, 109, 115])
  case None => JArr([])
  case Some(JNull) => JArr([])
  case Some(v) => v
}

opaque function SLegText(c: J): seq<int> { SText(SIn(Some(c), [108, 101, 103])) }
opaque function SUnitText(c: J): seq<int> { if SText(SIn(Some(c), [117, 110, 105, 116])) == [] then U("requested") else SText(SIn(Some(c), [117, 110, 105, 116])) }

opaque predicate SClaimOk(c: J) {
  c.JObj? && (SLegText(c) == U("deposit") || SLegText(c) == U("redeem")) && (SUnitText(c) == U("requested") || SUnitText(c) == U("received")) && SUint(SIn(Some(c), [97, 109, 111, 117, 110, 116])) >= 0
}

opaque function SCountBad(cs: seq<J>): int decreases |cs| { if cs == [] then 0 else (if SClaimOk(cs[0]) then 0 else 1) + SCountBad(cs[1..]) }

opaque function SNum(n: nat): seq<int> decreases n { if n <= 9 then [48 + n] else SNum(n / 10) + [48 + n % 10] }

opaque function SAbs(x: int): int { if x < 0 then -x else x }

opaque predicate SDrift(r: ClaimRow) {
  !r.rejected && SAmt(r.consumed) > 0 && SAbs(SAmt(r.settled) - r.opening_rate) > SMulDiv(1000000000000000000, 1, SAmt(r.consumed), true)
}

opaque function SRemIn(o: Out, i: int): int requires 0 <= i < |o.claims| { SOpenIn(o, o.claims[i]) - SSumIn(o.claims[..i], SDep(o.claims[i])) }
opaque function SRemOut(o: Out, i: int): int requires 0 <= i < |o.claims| { SOpenOut(o, o.claims[i]) - SSumOut(o.claims[..i], SDep(o.claims[i])) }

opaque function SOverText(r: ClaimRow): seq<int>
  requires SAmt(r.consumed) >= 0 && SAmt(r.received) >= 0 && r.rem_in >= 0 && r.rem_out >= 0
{
  U("Claim exceeds what remains claimable on the ") + r.leg + U(" leg (would consume ") + SNum(SAmt(r.consumed)) + U(" of ") + SNum(r.rem_in) + U(" and pay out ") + SNum(SAmt(r.received)) + U(" of ") + SNum(r.rem_out) + U(").")
}

// Fixed texts the output carries, as the kernel writes them.
opaque function TScopeNote(): seq<int> { U("Recomputes ERC-7540 asynchronous-vault request accounting from caller-declared request state: applies a sequence of claims against the claimable buckets at the implied pro-rata rate, tracks the pending/claimable/claimed split, and checks the standard's stated invariants (pending and claimable are disjoint views; a claim never skips the Claim state; a non-zero requestId stays at one pro-rata rate). ERC-7540 mandates NO rounding direction for a partial claim, so the direction here is a declared parameter and the result of the opposite direction is reported alongside it. This kernel does NOT read any chain: it cannot know whether the declared amounts match any deployed vault, when or whether a pending request will be fulfilled (the standard leaves that timing unspecified), whether the controller is authorised, or whether a claim transaction would succeed.") }
opaque function TDustNote(): seq<int> { U("A stranded amount is one side of a claimable bucket left non-zero after the other side reached zero, so no further claim against it can be computed at the bucket's rate.") }
opaque function TNothingClaimable(): seq<int> { U("Nothing is in the Claimable state for this leg. ERC-7540: \"Requests MUST NOT skip or otherwise short-circuit the Claim state\" -- a pending amount cannot be claimed until the vault has made it claimable.") }
opaque function TInv0Name(): seq<int> { U("pending_and_claimable_disjoint") }
opaque function TInv1Name(): seq<int> { U("claim_never_skips_claimable_state") }
opaque function TInv3Name(): seq<int> { U("single_prorata_rate_for_nonzero_request_id") }
opaque function TInv4Name(): seq<int> { U("partial_claim_rounding_direction_is_declared_not_mandated") }
opaque function TInv0Source(): seq<int> { U("ERC-7540: pendingDepositRequest/claimableDepositRequest (and the redeem pair) each exclude the other state's amount.") }
opaque function TInv1Source(): seq<int> { U("ERC-7540: \"Requests MUST NOT skip or otherwise short-circuit the Claim state.\"") }
opaque function TInv2Source(): seq<int> { U("ERC-7540 max* views track the claimable amount (the standard notes maxDeposit moves in sync with claimableDepositRequest).") }
opaque function TInv3Source(): seq<int> { U("ERC-7540: \"If a Request with requestId != 0 becomes partially claimable, all requests of the same requestId MUST become claimable at the same pro-rata rate.\"") }
opaque function TInv4Source(): seq<int> { U("ERC-7540 states no rounding direction for a partial claim. ERC-4626 fixes a direction per function; ERC-7540 does not extend that to claims.") }
opaque function TInv0Detail(): seq<int> { U("Structural: this kernel models pending and claimable as separate buckets and never moves an amount between them, so the two views can never double-count. A claim only ever draws from the claimable bucket.") }
opaque function TInv1Holds(): seq<int> { U("Every claim drew only from an amount already in the Claimable state.") }
opaque function TInv1Fails(): seq<int> { U("At least one claim was attempted against a leg with nothing in the Claimable state; it was rejected rather than drawn from pending.") }
opaque function TInv2Holds(): seq<int> { U("No claim exceeded its leg's remaining claimable amount.") }
opaque function TInv2Fails(): seq<int> { U("At least one claim exceeded the remaining claimable amount on its leg and was rejected.") }
opaque function TInv3NotApplicable(): seq<int> { U("Not applicable: request_id is 0, the aggregate-by-controller convention, where amounts from separate requests are fungible and no single per-request rate is asserted.") }
opaque function TInv3Holds(): seq<int> { U("Every claim settled at its bucket's opening pro-rata rate, within one unit of the requested side.") }
opaque function TInv3Fails(): seq<int> { U("A claim settled at a rate differing from its bucket's opening rate by more than one unit of the requested side, which rounding alone cannot explain.") }
opaque function TInv4DetailTail(): seq<int> { U("\" was supplied by the caller, not derived from the standard. Each claim reports what the opposite direction would have produced.") }

// ---- Specification of the reasons list ----

const SR_REQ: seq<int> := U("request_id, if supplied, must be a non-negative integer as a decimal or 0x-hex string (\"0\" means the aggregate-by-controller convention)")
const SR_ROUND: seq<int> := U("claim_rounding, if supplied, must be \"down\" or \"up\" -- ERC-7540 mandates no direction for a partial claim, so one must be declared")
const SR_CLAIMS: seq<int> := U("claims, if supplied, must be an array of {leg, unit, amount} entries")

// The reasons for one leg: not an object; else one per amount that is not a uint256; else a one-sided bucket; else none.
opaque function SLegR(x: Opt, pn: seq<int>, inn: seq<int>, outn: seq<int>, lbl: seq<int>): seq<seq<int>> {
  match x
  case None => []
  case Some(JNull) => []
  case Some(JObj(_)) =>
    var bad := (if SUint(SIn(x, pn)) < 0 then [lbl + U(".") + pn + U(" must be a non-negative uint256")] else []) + (if SUint(SIn(x, inn)) < 0 then [lbl + U(".") + inn + U(" must be a non-negative uint256")] else []) + (if SUint(SIn(x, outn)) < 0 then [lbl + U(".") + outn + U(" must be a non-negative uint256")] else []);
    if bad != [] then bad
    else if (SUint(SIn(x, inn)) == 0) != (SUint(SIn(x, outn)) == 0) then [lbl + U(": ") + inn + U(" and ") + outn + U(" must be both zero or both non-zero -- a claimable bucket with only one side declared has no pro-rata rate")]
    else []
  case _ => [lbl + U(" must be an object with ") + pn + U(", ") + inn + U(" and ") + outn]
}

// The reasons for the claim entries from index i on, one at most per entry: not an object, else a bad leg, else a bad unit, else a bad amount.
opaque function SClaimR(cs: seq<J>, i: nat): seq<seq<int>> decreases |cs| - i {
  if i >= |cs| then [] else
  (if !cs[i].JObj? then [U("claims[") + SNum(i) + U("]") + U(" must be an object {leg, unit, amount}")]
   else if SLegText(cs[i]) != U("deposit") && SLegText(cs[i]) != U("redeem") then [U("claims[") + SNum(i) + U("]") + U(".leg must be \"deposit\" or \"redeem\"")]
   else if SUnitText(cs[i]) != U("requested") && SUnitText(cs[i]) != U("received") then [U("claims[") + SNum(i) + U("]") + U(".unit, if supplied, must be \"requested\" (deposit: assets, redeem: shares) or \"received\" (deposit: shares, redeem: assets)")]
   else if SUint(SIn(Some(cs[i]), U("amount"))) < 0 then [U("claims[") + SNum(i) + U("]") + U(".amount must be a non-negative uint256")]
   else []) + SClaimR(cs, i + 1)
}

// ---- Lemmas tying the model's functions to the specification helpers ----

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{ reveal SFind();
  if |ps| > 0 && ps[0].0 != key { FindSame(ps[1..], key); }
}

lemma TrimLSame(s: seq<int>) ensures SDropL(s) == TrimL(s) decreases |s| { reveal SDropL(), SWs(); if s != [] && IsWs(s[0]) { TrimLSame(s[1..]); } }
lemma TrimRSame(s: seq<int>) ensures SDropR(s) == TrimR(s) decreases |s| { reveal SDropR(), SWs(); if s != [] && IsWs(s[|s| - 1]) { TrimRSame(s[..|s| - 1]); } }

lemma TextSame(x: Opt, key: seq<int>)
  ensures SIn(x, key) == Get(x, key)
  ensures Str(Get(x, key)).None? <==> SText(SIn(x, key)) == []
  ensures Str(Get(x, key)).Some? ==> Str(Get(x, key)) == Some(JStr(SText(SIn(x, key))))
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if x.Some? && x.v.JObj? { FindSame(x.v.o, key); }
  var v := Get(x, key);
  if v.Some? && v.v.JStr? { TrimLSame(v.v.s); TrimRSame(TrimL(v.v.s)); }
}

lemma ReqSame(t: seq<int>)
  ensures SReqOk(t) <==> RequestIdOk(t)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if |t| >= 3 && t[0] == 48 && t[1] == 120 {
    assert t[..2] == [48, 120];
    if AllHex(t[2..]) { forall c | c in t[2..] ensures SHexC(c) { var i :| 0 <= i < |t[2..]| && t[2..][i] == c; } }
    if forall c :: c in t[2..] ==> SHexC(c) { forall i | 0 <= i < |t[2..]| ensures IsHex(t[2..][i]) { assert t[2..][i] in t[2..]; } }
  }
  if |t| >= 2 && t[..2] == [48, 120] { assert t[0] == 48 && t[1] == 120; }
  if t != [] {
    if AllDec(t) { forall c | c in t ensures SDec(c) { var i :| 0 <= i < |t| && t[i] == c; } }
    if forall c :: c in t ==> SDec(c) { forall i | 0 <= i < |t| ensures IsDec(t[i]) { assert t[i] in t; } }
  }
  assert U("0") == [48];
}

lemma DigitsNonneg(s: seq<int>, b: int)
  requires b >= 1 && AllHex(s)
  ensures Digits(s, b) >= 0
  decreases |s|
{  
  if |s| > 0 { assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; DigitsNonneg(s[..|s| - 1], b); }
}

lemma UintNonneg(v: Opt)
  ensures ParseUint(v).AnInt? ==> ParseUint(v).n >= 0
{  
  if v.Some? && v.v.JStr? {
    var t := Trim(v.v.s);
    if |t| > 2 && t[0] == '0' as int && t[1] == 'x' as int && AllHex(t[2..]) { DigitsNonneg(t[2..], 16); }
    else if |t| > 0 && AllDec(t) { assert AllHex(t); DigitsNonneg(t, 10); }
  }
}

lemma LegNonneg(raw: Opt, pn: seq<int>, inn: seq<int>, outn: seq<int>, lbl: seq<int>)
  ensures var l := ParseLeg(raw, pn, inn, outn, lbl); l.leg.SomeO? ==> l.leg.x.pending >= 0 && l.leg.x.cin >= 0 && l.leg.x.cout >= 0 && (l.leg.x.cin == 0 <==> l.leg.x.cout == 0)
{  
  UintNonneg(Get(raw, pn)); UintNonneg(Get(raw, inn)); UintNonneg(Get(raw, outn));
}

lemma ClaimsParseNonneg(cs: seq<J>, i: nat, acc: ClaimsParse)
  requires forall k :: 0 <= k < |acc.claims| ==> acc.claims[k].amount >= 0
  ensures forall k :: 0 <= k < |ParseClaims(cs, i, acc).claims| ==> ParseClaims(cs, i, acc).claims[k].amount >= 0
  decreases |cs| - i
{  
  if i < |cs| {
    var c := cs[i];
    if c.JObj? { UintNonneg(Get(Some(c), U("amount"))); }
    var nx := if !c.JObj? then ClaimsParse(acc.claims, acc.reasons + [U("claims[") + IntStr(i) + U("]") + U(" must be an object {leg, unit, amount}")]) else acc;
    if !c.JObj? { ClaimsParseNonneg(cs, i + 1, nx); }
    else {
      var leg := Str(Get(Some(c), U("leg")));
      var u := Str(Get(Some(c), U("unit")));
      var unit := if u.None? then U("requested") else u.v.s;
      var a := ParseUint(Get(Some(c), U("amount")));
      var w := U("claims[") + IntStr(i) + U("]");
      if leg != Some(JStr(U("deposit"))) && leg != Some(JStr(U("redeem"))) { ClaimsParseNonneg(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".leg must be \"deposit\" or \"redeem\"")])); }
      else if unit != U("requested") && unit != U("received") { ClaimsParseNonneg(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".unit, if supplied, must be \"requested\" (deposit: assets, redeem: shares) or \"received\" (deposit: shares, redeem: assets)")])); }
      else if a.NoInt? { ClaimsParseNonneg(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".amount must be a non-negative uint256")])); }
      else { ClaimsParseNonneg(cs, i + 1, ClaimsParse(acc.claims + [PClaim(leg == Some(JStr(U("deposit"))), unit == U("requested"), a.n)], acc.reasons)); }
    }
  }
}

lemma MulDivSame(a: int, b: int, d: int, up: bool)
  requires a >= 0 && b >= 0 && d > 0
  ensures MulDiv(a, b, d, up) == SMulDiv(a, b, d, up) && MulDiv(a, b, d, up) >= 0
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  var p := a * b;
  assert p >= 0;
  var q := p / d; var r := p % d;
  assert p == q * d + r && 0 <= r < d;
  if up {
    if r == 0 { DivUnique(p + d - 1, q, d - 1, d); }
    else { assert p + d - 1 == (q + 1) * d + (r - 1); DivUnique(p + d - 1, q + 1, r - 1, d); }
  }
}

lemma MulNonneg(x: int, y: int) requires x >= 0 && y >= 0 ensures x * y >= 0 {  }

lemma DivUnique(x: int, a: int, b: int, d: int)
  requires d > 0 && x == a * d + b && 0 <= b < d
  ensures x / d == a
{  
  var q := x / d; var r := x % d;
  assert x == q * d + r && 0 <= r < d;
  if q > a {
    MulNonneg(q - a - 1, d);
    assert q * d == (a + 1) * d + (q - a - 1) * d;
    assert false;
  } else if q < a {
    MulNonneg(a - q - 1, d);
    assert a * d == (q + 1) * d + (a - q - 1) * d;
    assert false;
  }
}

// What every row of the claims loop satisfies, in terms of the opening rates.
predicate RowOk(r: ClaimRow, k: int, up: bool, aggregate: bool, d: LegIn, red: LegIn) {
  var ri := if SDep(r) then d.cin else red.cin;
  var ro := if SDep(r) then d.cout else red.cout;
  r.index == k && (r.leg == U("deposit") || r.leg == U("redeem"))
  && (r.consumed == NoInt <==> (ri == 0 || ro == 0))
  && (r.consumed == NoInt ==> r.rejected && r.received == NoInt && r.other == NoInt)
  && (ri > 0 && ro > 0 && r.consumed != NoInt && r.unit == U("requested") ==> r.consumed == AnInt(r.amount) && r.received == AnInt(SMulDiv(r.amount, ro, ri, up)) && r.other == AnInt(SMulDiv(r.amount, ro, ri, !up)))
  && (ri > 0 && ro > 0 && r.consumed != NoInt && r.unit == U("received") ==> r.received == AnInt(r.amount) && r.other == AnInt(r.amount) && r.consumed == AnInt(SMulDiv(r.amount, ri, ro, up)))
  && (r.unit == U("requested") || r.unit == U("received"))
  && (!r.rejected ==> r.reason == [] && r.rounding_changes == (r.unit == U("requested") && r.received != r.other))
  && (!r.rejected && ri > 0 ==> r.opening_rate == ro * 1000000000000000000 / ri)
  && (!r.rejected ==> (r.settled == NoInt <==> r.consumed == AnInt(0)))
  && (!r.rejected ==> r.consumed.AnInt? && r.received.AnInt?)
  && (r.consumed != NoInt ==> SAmt(r.consumed) >= 0 && SAmt(r.received) >= 0)
  && r.rem_in >= 0 && r.rem_out >= 0
  && (r.consumed == NoInt ==> r.reason == NOTHING_CLAIMABLE)
  && (r.rejected && r.consumed != NoInt ==> ((SAmt(r.consumed) > r.rem_in || SAmt(r.received) > r.rem_out) && r.reason == U("Claim exceeds what remains claimable on the ") + r.leg + U(" leg (would consume ") + SNum(SAmt(r.consumed)) + U(" of ") + SNum(r.rem_in) + U(" and pay out ") + SNum(SAmt(r.received)) + U(" of ") + SNum(r.rem_out) + U(").")))
  && (!r.rejected ==> SAmt(r.consumed) <= r.rem_in && SAmt(r.received) <= r.rem_out)
}

predicate RemOk(rows: seq<ClaimRow>, k: int, d: LegIn, red: LegIn)
  requires 0 <= k < |rows|
{
  rows[k].rem_in == (if SDep(rows[k]) then d.cin else red.cin) - SSumIn(rows[..k], SDep(rows[k]))
  && rows[k].rem_out == (if SDep(rows[k]) then d.cout else red.cout) - SSumOut(rows[..k], SDep(rows[k]))
}

predicate RowsMatch(rows: seq<ClaimRow>, cs: seq<PClaim>) {
  |rows| <= |cs| && forall k :: 0 <= k < |rows| ==> rows[k].amount == cs[k].amount && SDep(rows[k]) == cs[k].dep && (rows[k].unit == U("requested")) == cs[k].requested
}

predicate StOk(st: State, n: int, up: bool, aggregate: bool, d: LegIn, red: LegIn) {
  |st.rows| == n
  && (forall k :: 0 <= k < n ==> RowOk(st.rows[k], k, up, aggregate, d, red))
  && st.din + st.dcin == d.cin && st.dout + st.dcout == d.cout && st.rin + st.rcin == red.cin && st.rout + st.rcout == red.cout
  && st.dcin == SSumIn(st.rows, true) && st.dcout == SSumOut(st.rows, true) && st.rcin == SSumIn(st.rows, false) && st.rcout == SSumOut(st.rows, false)
  && (st.without <==> exists k :: 0 <= k < n && st.rows[k].consumed == NoInt)
  && (st.over <==> exists k :: 0 <= k < n && st.rows[k].rejected && st.rows[k].consumed != NoInt)
  && (st.drift <==> (!aggregate && exists k :: 0 <= k < n && SDrift(st.rows[k])))
  && (forall k :: 0 <= k < n ==> RemOk(st.rows, k, d, red))
  && st.din >= 0 && st.dout >= 0 && st.rin >= 0 && st.rout >= 0
}

lemma SumAppend(rows: seq<ClaimRow>, r: ClaimRow, dep: bool)
  ensures SSumIn(rows + [r], dep) == SSumIn(rows, dep) + (if !r.rejected && SDep(r) == dep then SAmt(r.consumed) else 0)
  ensures SSumOut(rows + [r], dep) == SSumOut(rows, dep) + (if !r.rejected && SDep(r) == dep then SAmt(r.received) else 0)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  assert (rows + [r])[..|rows|] == rows;
}

lemma StepAppend(st: State, row: ClaimRow, st2: State, i: int, up: bool, aggregate: bool, d: LegIn, red: LegIn)
  requires StOk(st, i, up, aggregate, d, red) && RowOk(row, i, up, aggregate, d, red)
  requires st2.rows == st.rows + [row]
  requires st2.without == (st.without || row.consumed == NoInt)
  requires st2.over == (st.over || (row.rejected && row.consumed != NoInt))
  requires st2.drift == (st.drift || (!aggregate && SDrift(row)))
  requires row.rem_in == (if SDep(row) then d.cin else red.cin) - SSumIn(st.rows, SDep(row))
  requires row.rem_out == (if SDep(row) then d.cout else red.cout) - SSumOut(st.rows, SDep(row))
  requires st2.din >= 0 && st2.dout >= 0 && st2.rin >= 0 && st2.rout >= 0
  requires st2.din + st2.dcin == d.cin && st2.dout + st2.dcout == d.cout && st2.rin + st2.rcin == red.cin && st2.rout + st2.rcout == red.cout
  requires st2.dcin == st.dcin + (if !row.rejected && SDep(row) then SAmt(row.consumed) else 0)
  requires st2.dcout == st.dcout + (if !row.rejected && SDep(row) then SAmt(row.received) else 0)
  requires st2.rcin == st.rcin + (if !row.rejected && !SDep(row) then SAmt(row.consumed) else 0)
  requires st2.rcout == st.rcout + (if !row.rejected && !SDep(row) then SAmt(row.received) else 0)
  ensures StOk(st2, i + 1, up, aggregate, d, red)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  SumAppend(st.rows, row, true); SumAppend(st.rows, row, false);
  assert forall k :: 0 <= k < i ==> st2.rows[k] == st.rows[k];
  assert st2.rows[i] == row;
  assert forall k :: 0 <= k <= i ==> st2.rows[..k] == st.rows[..k];
  forall k | 0 <= k < i + 1 ensures RemOk(st2.rows, k, d, red) {
    if k < i { assert RemOk(st.rows, k, d, red); assert st2.rows[..k] == st.rows[..k]; } else { assert st2.rows[..i] == st.rows; }
  }
  if st2.drift && !st.drift { assert SDrift(st2.rows[i]); }
  if !st2.drift { forall k | 0 <= k < i + 1 ensures !(!aggregate && SDrift(st2.rows[k])) { if k < i { assert st2.rows[k] == st.rows[k]; } } }
  if st2.without { if !st.without { assert st2.rows[i].consumed == NoInt; } }
  if st2.over { if !st.over { assert st2.rows[i].rejected && st2.rows[i].consumed != NoInt; } }
}

lemma ClaimStep(c: PClaim, i: int, up: bool, aggregate: bool, d: LegIn, red: LegIn, st: State)
  requires StOk(st, i, up, aggregate, d, red) && c.amount >= 0 && d.cin >= 0 && d.cout >= 0 && red.cin >= 0 && red.cout >= 0
  requires (d.cin == 0 <==> d.cout == 0) && (red.cin == 0 <==> red.cout == 0)
  ensures StOk(Claim(c, i, up, aggregate, if c.dep then d.cin else red.cin, if c.dep then d.cout else red.cout, st), i + 1, up, aggregate, d, red)
  ensures var st2 := Claim(c, i, up, aggregate, if c.dep then d.cin else red.cin, if c.dep then d.cout else red.cout, st);
    |st2.rows| == i + 1 && st2.rows[..i] == st.rows && st2.rows[i].amount == c.amount && SDep(st2.rows[i]) == c.dep && (st2.rows[i].unit == U("requested")) == c.requested
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  var ri := if c.dep then d.cin else red.cin;
  var ro := if c.dep then d.cout else red.cout;
  var st2 := Claim(c, i, up, aggregate, ri, ro, st);
  var legName := if c.dep then U("deposit") else U("redeem");
  var unit := if c.requested then U("requested") else U("received");
  assert U("deposit") == [100, 101, 112, 111, 115, 105, 116];
  assert U("redeem") != [100, 101, 112, 111, 115, 105, 116] by { assert |U("redeem")| == 6; }
  assert U("requested") != U("received") by { assert U("requested")[2] != U("received")[2]; }
  assert SDep(ClaimRow(i, legName, unit, 0, NoInt, NoInt, NoInt, false, [], false, NoInt, 0, 0, 0)) == c.dep;
  var remIn := if c.dep then st.din else st.rin;
  var remOut := if c.dep then st.dout else st.rout;
  assert remIn == (if c.dep then d.cin else red.cin) - SSumIn(st.rows, c.dep) && remOut == (if c.dep then d.cout else red.cout) - SSumOut(st.rows, c.dep);
  if ri <= 0 || ro <= 0 {
    var row := ClaimRow(i, legName, unit, c.amount, NoInt, NoInt, NoInt, true, NOTHING_CLAIMABLE, false, NoInt, 0, remIn, remOut);
    assert st2 == st.(rows := st.rows + [row], without := true);
    assert RowOk(row, i, up, aggregate, d, red);
    StepAppend(st, row, st2, i, up, aggregate, d, red);
  } else {
    MulDivSame(c.amount, ro, ri, up); MulDivSame(c.amount, ro, ri, !up); MulDivSame(c.amount, ri, ro, up);
    MulDivSame(ro, RATE_SCALE, ri, false);
    var consumed := if c.requested then c.amount else MulDiv(c.amount, ri, ro, up);
    var received := if c.requested then MulDiv(c.amount, ro, ri, up) else c.amount;
    var other := if c.requested then MulDiv(c.amount, ro, ri, !up) else c.amount;
    if consumed > remIn || received > remOut {
      var row := st2.rows[i];
      assert st2.rows == st.rows + [row] && st2.over && st2.without == st.without && st2.drift == st.drift;
      assert row.consumed == AnInt(consumed) && row.received == AnInt(received) && row.other == AnInt(other) && row.rejected && row.leg == legName && row.unit == unit && row.index == i && row.amount == c.amount && row.rem_in == remIn && row.rem_out == remOut;
      NatSame(consumed); NatSame(received); NatSame(remIn); NatSame(remOut);
      assert RowOk(row, i, up, aggregate, d, red);
      StepAppend(st, row, st2, i, up, aggregate, d, red);
    } else {
      var settled := if consumed <= 0 then NoInt else AnInt(MulDiv(received, RATE_SCALE, consumed, false));
      var openRate := MulDiv(ro, RATE_SCALE, ri, false);
      var row := ClaimRow(i, legName, unit, c.amount, AnInt(consumed), AnInt(received), AnInt(other), false, [], c.requested && received != other, settled, openRate, remIn, remOut);
      if consumed > 0 { MulDivSame(received, RATE_SCALE, consumed, false); MulDivSame(RATE_SCALE, 1, consumed, true); }
      assert st2.rows == st.rows + [row];
      assert st2.without == st.without && st2.over == st.over;
      assert openRate == ro * 1000000000000000000 / ri;
      assert RowOk(row, i, up, aggregate, d, red);
      StepAppend(st, row, st2, i, up, aggregate, d, red);
    }
  }
}

lemma ClaimsOk(cs: seq<PClaim>, i: nat, up: bool, aggregate: bool, d: LegIn, red: LegIn, st: State)
  requires i <= |cs| && StOk(st, i, up, aggregate, d, red)
  requires forall k :: 0 <= k < |cs| ==> cs[k].amount >= 0
  requires d.cin >= 0 && d.cout >= 0 && red.cin >= 0 && red.cout >= 0
  requires (d.cin == 0 <==> d.cout == 0) && (red.cin == 0 <==> red.cout == 0)
  requires RowsMatch(st.rows, cs)
  ensures StOk(Claims(cs, i, up, aggregate, d, red, st), |cs|, up, aggregate, d, red)
  ensures RowsMatch(Claims(cs, i, up, aggregate, d, red, st).rows, cs)
  decreases |cs| - i
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if i < |cs| {
    var c := cs[i];
    ClaimStep(c, i, up, aggregate, d, red, st);
    var st2 := Claim(c, i, up, aggregate, if c.dep then d.cin else red.cin, if c.dep then d.cout else red.cout, st);
    assert forall k :: 0 <= k < i ==> st2.rows[k] == st.rows[k];
    assert RowsMatch(st2.rows, cs);
    ClaimsOk(cs, i + 1, up, aggregate, d, red, Claim(c, i, up, aggregate, if c.dep then d.cin else red.cin, if c.dep then d.cout else red.cout, st));
  }
}

lemma ReqFacts(pp: Opt)
  ensures SReqId(pp) == ReqIdOf(pp)
  ensures SReqOk(SReqId(pp)) <==> RequestIdOk(SReqId(pp))
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  TextSame(pp, U("request_id"));
  ReqSame(SReqId(pp));
  assert U("0") == [48];
}

lemma RoundFacts(pp: Opt)
  ensures SRounding(pp) == RoundOf(pp)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if pp.Some? && pp.v.JObj? { FindSame(pp.v.o, U("claim_rounding")); }
}

lemma LegFacts(pp: Opt)
  ensures DepLeg(pp).leg.SomeO? ==> DepLeg(pp).leg.x.pending >= 0 && DepLeg(pp).leg.x.cin >= 0 && DepLeg(pp).leg.x.cout >= 0 && (DepLeg(pp).leg.x.cin == 0 <==> DepLeg(pp).leg.x.cout == 0)
  ensures RedLeg(pp).leg.SomeO? ==> RedLeg(pp).leg.x.pending >= 0 && RedLeg(pp).leg.x.cin >= 0 && RedLeg(pp).leg.x.cout >= 0 && (RedLeg(pp).leg.x.cin == 0 <==> RedLeg(pp).leg.x.cout == 0)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  LegNonneg(Get(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit"));
  LegNonneg(Get(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem"));
}

lemma PClaimsFacts(pp: Opt)
  ensures forall k :: 0 <= k < |PClaims(pp).claims| ==> PClaims(pp).claims[k].amount >= 0
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if RawClaims(pp).JArr? { ClaimsParseNonneg(RawClaims(pp).a, 0, ClaimsParse([], [])); }
}

function Start(d: LegIn, r: LegIn): State { State(d.cin, d.cout, 0, 0, r.cin, r.cout, 0, 0, [], false, false, false) }

lemma Facts(pp: Opt)
  ensures SReqId(pp) == ReqIdOf(pp)
  ensures SReqOk(SReqId(pp)) <==> RequestIdOk(SReqId(pp))
  ensures SRounding(pp) == RoundOf(pp)
  ensures DepLeg(pp).leg.SomeO? ==> DepLeg(pp).leg.x.pending >= 0 && DepLeg(pp).leg.x.cin >= 0 && DepLeg(pp).leg.x.cout >= 0 && (DepLeg(pp).leg.x.cin == 0 <==> DepLeg(pp).leg.x.cout == 0)
  ensures RedLeg(pp).leg.SomeO? ==> RedLeg(pp).leg.x.pending >= 0 && RedLeg(pp).leg.x.cin >= 0 && RedLeg(pp).leg.x.cout >= 0 && (RedLeg(pp).leg.x.cin == 0 <==> RedLeg(pp).leg.x.cout == 0)
  ensures (DepLeg(pp).leg.SomeO? && RedLeg(pp).leg.SomeO?) ==> StOk(Claims(PClaims(pp).claims, 0, RoundOf(pp) == JStr(U("up")), AggOf(pp), DepLeg(pp).leg.x, RedLeg(pp).leg.x, Start(DepLeg(pp).leg.x, RedLeg(pp).leg.x)), |PClaims(pp).claims|, RoundOf(pp) == JStr(U("up")), AggOf(pp), DepLeg(pp).leg.x, RedLeg(pp).leg.x)
  ensures (DepLeg(pp).leg.SomeO? && RedLeg(pp).leg.SomeO?) ==> RowsMatch(Claims(PClaims(pp).claims, 0, RoundOf(pp) == JStr(U("up")), AggOf(pp), DepLeg(pp).leg.x, RedLeg(pp).leg.x, Start(DepLeg(pp).leg.x, RedLeg(pp).leg.x)).rows, PClaims(pp).claims)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  ReqFacts(pp); RoundFacts(pp); LegFacts(pp); PClaimsFacts(pp);
  if DepLeg(pp).leg.SomeO? && RedLeg(pp).leg.SomeO? {
    var d := DepLeg(pp).leg.x; var r := RedLeg(pp).leg.x;
    assert StOk(Start(d, r), 0, RoundOf(pp) == JStr(U("up")), AggOf(pp), d, r);
    ClaimsOk(PClaims(pp).claims, 0, RoundOf(pp) == JStr(U("up")), AggOf(pp), d, r, Start(d, r));
  }
}

lemma NatSame(n: int)
  requires n >= 0
  ensures NatStr(n) == SNum(n)
  decreases n
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if n >= 10 { NatSame(n / 10); }
}

lemma ValSame(s: seq<int>, b: int)
  requires AllHex(s)
  ensures SVal(s, b) == Digits(s, b)
  decreases |s|
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if s != [] { assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; ValSame(s[..|s| - 1], b); }
}

lemma DecHex(t: seq<int>)
  ensures (|t| > 2 && t[0] == '0' as int && t[1] == 'x' as int && AllHex(t[2..])) <==> (|t| >= 3 && t[..2] == [48, 120] && (forall c :: c in t[2..] ==> SHexC(c)))
  ensures (|t| > 0 && AllDec(t)) <==> (t != [] && (forall c :: c in t ==> SDec(c)))
  ensures AllDec(t) ==> AllHex(t)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if |t| >= 3 && t[0] == 48 && t[1] == 120 {
    assert t[..2] == [48, 120];
    if AllHex(t[2..]) { forall c | c in t[2..] ensures SHexC(c) { var i :| 0 <= i < |t[2..]| && t[2..][i] == c; } }
    if forall c :: c in t[2..] ==> SHexC(c) { forall i | 0 <= i < |t[2..]| ensures IsHex(t[2..][i]) { assert t[2..][i] in t[2..]; } }
  }
  if |t| >= 2 && t[..2] == [48, 120] { assert t[0] == 48 && t[1] == 120; }
  if t != [] {
    if AllDec(t) { forall c | c in t ensures SDec(c) { var i :| 0 <= i < |t| && t[i] == c; } }
    if forall c :: c in t ==> SDec(c) { forall i | 0 <= i < |t| ensures IsDec(t[i]) { assert t[i] in t; } }
  }
}

lemma UintSame(v: Opt)
  ensures SUint(v) == (if ParseUint(v).AnInt? then ParseUint(v).n else -1)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  UintNonneg(v);
  assert MAX_UINT256 == SMAX;
  if v.Some? && v.v.JStr? {
    var t := Trim(v.v.s);
    TrimLSame(v.v.s); TrimRSame(TrimL(v.v.s));
    DecHex(t);
    if |t| > 2 && t[0] == '0' as int && t[1] == 'x' as int && AllHex(t[2..]) { ValSame(t[2..], 16); }
    else if |t| > 0 && AllDec(t) { ValSame(t, 10); }
  }
}

lemma LegShape(raw: Opt, pn: seq<int>, inn: seq<int>, outn: seq<int>, lbl: seq<int>)
  ensures var l := ParseLeg(raw, pn, inn, outn, lbl); (l.leg.SomeO? <==> l.reasons == []) && (l.leg.SomeO? <==> SLegOk(raw, pn, inn, outn))
  ensures var l := ParseLeg(raw, pn, inn, outn, lbl); l.leg.SomeO? ==> l.leg.x == LegIn(SUint(SIn(raw, pn)), SUint(SIn(raw, inn)), SUint(SIn(raw, outn)))
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if raw.Some? && raw.v.JObj? { FindSame(raw.v.o, pn); FindSame(raw.v.o, inn); FindSame(raw.v.o, outn); }
  UintSame(Get(raw, pn)); UintSame(Get(raw, inn)); UintSame(Get(raw, outn));
  UintNonneg(Get(raw, pn)); UintNonneg(Get(raw, inn)); UintNonneg(Get(raw, outn));
  assert SIn(raw, pn) == Get(raw, pn) && SIn(raw, inn) == Get(raw, inn) && SIn(raw, outn) == Get(raw, outn);
  var l := ParseLeg(raw, pn, inn, outn, lbl);
  if raw.None? || raw.v == JNull {
    assert SIn(raw, pn) == None && SIn(raw, inn) == None && SIn(raw, outn) == None;
    assert l.leg.x == LegIn(0, 0, 0);
  } else if raw.v.JObj? {
    var p := ParseUint(Get(raw, pn)); var ci := ParseUint(Get(raw, inn)); var co := ParseUint(Get(raw, outn));
    assert SLegOk(raw, pn, inn, outn) == (SUint(SIn(raw, pn)) >= 0 && SUint(SIn(raw, inn)) >= 0 && SUint(SIn(raw, outn)) >= 0 && (SUint(SIn(raw, inn)) == 0 <==> SUint(SIn(raw, outn)) == 0));
    assert SUint(SIn(raw, pn)) == (if p.AnInt? then p.n else -1);
    assert SUint(SIn(raw, inn)) == (if ci.AnInt? then ci.n else -1);
    assert SUint(SIn(raw, outn)) == (if co.AnInt? then co.n else -1);
    if l.leg.SomeO? { assert p.AnInt? && ci.AnInt? && co.AnInt?; assert l.leg.x == LegIn(p.n, ci.n, co.n); assert SUint(Get(raw, pn)) == p.n; assert SUint(SIn(raw, pn)) == p.n; assert SUint(SIn(raw, inn)) == ci.n; assert SUint(SIn(raw, outn)) == co.n; }
  }
}

function PClaimOf(c: J): PClaim { PClaim(SLegText(c) == U("deposit"), SUnitText(c) == U("requested"), SUint(SIn(Some(c), U("amount")))) }

lemma ElemSame(c: J)
  ensures c.JObj? ==> ((Str(Get(Some(c), U("leg"))) == Some(JStr(U("deposit")))) <==> SLegText(c) == U("deposit"))
  ensures c.JObj? ==> ((Str(Get(Some(c), U("leg"))) == Some(JStr(U("redeem")))) <==> SLegText(c) == U("redeem"))
  ensures c.JObj? ==> (if Str(Get(Some(c), U("unit"))).None? then U("requested") else Str(Get(Some(c), U("unit"))).v.s) == SUnitText(c)
  ensures c.JObj? ==> SUint(SIn(Some(c), U("amount"))) == (if ParseUint(Get(Some(c), U("amount"))).AnInt? then ParseUint(Get(Some(c), U("amount"))).n else -1)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  assert U("leg") == [108, 101, 103]; assert U("unit") == [117, 110, 105, 116]; assert U("amount") == [97, 109, 111, 117, 110, 116];
  TextSame(Some(c), U("leg")); TextSame(Some(c), U("unit"));
  if c.JObj? { FindSame(c.o, U("amount")); }
  UintSame(Get(Some(c), U("amount")));
}

lemma ParseAll(cs: seq<J>, i: nat, acc: ClaimsParse)
  requires i <= |cs|
  ensures |ParseClaims(cs, i, acc).reasons| == |acc.reasons| + SCountBad(cs[i..])
  ensures SCountBad(cs[i..]) == 0 ==> |ParseClaims(cs, i, acc).claims| == |acc.claims| + |cs| - i && ParseClaims(cs, i, acc).claims[..|acc.claims|] == acc.claims
  ensures SCountBad(cs[i..]) == 0 ==> forall k :: i <= k < |cs| ==> ParseClaims(cs, i, acc).claims[|acc.claims| + k - i] == PClaimOf(cs[k]) && SClaimOk(cs[k])
  decreases |cs| - i
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  if i < |cs| {
    var c := cs[i];
    assert cs[i..][1..] == cs[i + 1..];
    assert cs[i..][0] == c;
    ElemSame(c);
    assert U("leg") == [108, 101, 103]; assert U("unit") == [117, 110, 105, 116]; assert U("amount") == [97, 109, 111, 117, 110, 116];
    assert SCountBad(cs[i + 1..]) >= 0 by { CountNonneg(cs[i + 1..]); }
    var w := U("claims[") + IntStr(i) + U("]");
    var leg := Str(Get(Some(c), U("leg")));
    var u := Str(Get(Some(c), U("unit")));
    var unit := if u.None? then U("requested") else u.v.s;
    var a := ParseUint(Get(Some(c), U("amount")));
    UintNonneg(Get(Some(c), U("amount")));
    if !c.JObj? { ParseAll(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(" must be an object {leg, unit, amount}")])); }
    else if leg != Some(JStr(U("deposit"))) && leg != Some(JStr(U("redeem"))) { ParseAll(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".leg must be \"deposit\" or \"redeem\"")])); }
    else if unit != U("requested") && unit != U("received") { ParseAll(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".unit, if supplied, must be \"requested\" (deposit: assets, redeem: shares) or \"received\" (deposit: shares, redeem: assets)")])); }
    else if a.NoInt? { ParseAll(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".amount must be a non-negative uint256")])); }
    else {
      var acc2 := ClaimsParse(acc.claims + [PClaim(leg == Some(JStr(U("deposit"))), unit == U("requested"), a.n)], acc.reasons);
      assert SClaimOk(c);
      assert acc2.claims[|acc.claims|] == PClaimOf(c);
      ParseAll(cs, i + 1, acc2);
      var r := ParseClaims(cs, i, acc);
      if SCountBad(cs[i..]) == 0 {
        assert r.claims[..|acc2.claims|] == acc2.claims;
        assert r.claims[..|acc.claims|] == acc2.claims[..|acc.claims|];
        assert r.claims[|acc.claims|] == acc2.claims[|acc.claims|];
      }
    }
  }
}

lemma CountNonneg(cs: seq<J>) ensures SCountBad(cs) >= 0 decreases |cs| { reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText();  if cs != [] { CountNonneg(cs[1..]); } }

lemma Facts2(pp: Opt)
  ensures RawClaims(pp) == SRaw(pp)
  ensures RawClaims(pp).JArr? ==> |PClaims(pp).reasons| == SCountBad(RawClaims(pp).a)
  ensures RawClaims(pp).JArr? && SCountBad(RawClaims(pp).a) == 0 ==> |PClaims(pp).claims| == |RawClaims(pp).a| && forall k :: 0 <= k < |RawClaims(pp).a| ==> PClaims(pp).claims[k] == PClaimOf(RawClaims(pp).a[k]) && SClaimOk(RawClaims(pp).a[k])
  ensures !RawClaims(pp).JArr? ==> PClaims(pp) == ClaimsParse([], [])
  ensures var l := DepLeg(pp); (l.leg.SomeO? <==> l.reasons == []) && (l.leg.SomeO? <==> SLegOk(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares")))
  ensures var l := DepLeg(pp); l.leg.SomeO? ==> l.leg.x == LegIn(SUint(SIn(SIn(pp, U("deposit")), U("pending_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_assets"))), SUint(SIn(SIn(pp, U("deposit")), U("claimable_shares"))))
  ensures var l := RedLeg(pp); (l.leg.SomeO? <==> l.reasons == []) && (l.leg.SomeO? <==> SLegOk(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets")))
  ensures var l := RedLeg(pp); l.leg.SomeO? ==> l.leg.x == LegIn(SUint(SIn(SIn(pp, U("redeem")), U("pending_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_shares"))), SUint(SIn(SIn(pp, U("redeem")), U("claimable_assets"))))
  ensures RequestIdOk(ReqIdOf(pp)) <==> SReqOk(SReqId(pp))
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  assert U("claims") == [99, 108, 97, 105, 109, 115];
  if pp.Some? && pp.v.JObj? { FindSame(pp.v.o, U("claims")); FindSame(pp.v.o, U("deposit")); FindSame(pp.v.o, U("redeem")); }
  if RawClaims(pp).JArr? { ParseAll(RawClaims(pp).a, 0, ClaimsParse([], [])); assert RawClaims(pp).a[0..] == RawClaims(pp).a; }
  LegShape(Get(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit"));
  LegShape(Get(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem"));
  ReqFacts(pp);
}

lemma RemFacts(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.claims| ==> o.claims[i].rem_in == SRemIn(o, i) && o.claims[i].rem_out == SRemOut(o, i)
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  reveal Compute();
  Facts(pp);
  var o := Compute(pp);
  if o.ok {
    var d := DepLeg(pp).leg.x; var r := RedLeg(pp).leg.x;
    var st := Claims(PClaims(pp).claims, 0, RoundOf(pp) == JStr(U("up")), AggOf(pp), d, r, Start(d, r));
    assert o.claims == st.rows;
    forall i | 0 <= i < |o.claims| ensures o.claims[i].rem_in == SRemIn(o, i) && o.claims[i].rem_out == SRemOut(o, i) {
      assert RemOk(st.rows, i, d, r);
    }
  }
}

// The claim rows follow the input's claims one for one when the input is accepted.
lemma RawRows(pp: Opt)
  ensures var o := Compute(pp); o.ok && SRaw(pp).JArr? ==> |o.claims| == |SRaw(pp).a| && forall i :: 0 <= i < |o.claims| ==> o.claims[i].amount == SUint(SIn(Some(SRaw(pp).a[i]), U("amount"))) && o.claims[i].leg == SLegText(SRaw(pp).a[i]) && o.claims[i].unit == SUnitText(SRaw(pp).a[i])
{ reveal SFind(), SIn(), SWs(), SDropL(), SDropR(), SText(), SReqId(), SRounding(), SDec(), SHexC(), SReqOk(), SNumAt(), SMulDiv(), SDep(), SOpenIn(), SOpenOut(), SAmt(), SSumIn(), SSumOut(), SDig(), SVal(), SUint(), SLegOk(), SRaw(), SLegText(), SUnitText(), SClaimOk(), SCountBad(), SNum(), SAbs(), SDrift(), SRemIn(), SRemOut(), SOverText(); 
  reveal Compute();
  Facts(pp); Facts2(pp);
  var o := Compute(pp);
  if o.ok && SRaw(pp).JArr? {
    var cs := PClaims(pp).claims; var a := SRaw(pp).a;
    assert SCountBad(a) == 0;
    assert U("deposit") == [100, 101, 112, 111, 115, 105, 116];
    assert U("redeem") != U("deposit") by { assert |U("redeem")| != |U("deposit")|; }
    assert U("requested") != U("received") by { assert U("requested")[2] != U("received")[2]; }
    forall i | 0 <= i < |o.claims| ensures o.claims[i].leg == SLegText(a[i]) && o.claims[i].unit == SUnitText(a[i]) {
      assert SClaimOk(a[i]);
      assert cs[i] == PClaimOf(a[i]);
    }
  }
}

// Witness: two assets claimed from a 10-assets-for-5-shares bucket pay one share.
lemma LegRSame(raw: Opt, pn: seq<int>, inn: seq<int>, outn: seq<int>, lbl: seq<int>)
  ensures SLegR(raw, pn, inn, outn, lbl) == ParseLeg(raw, pn, inn, outn, lbl).reasons
{
  reveal SLegR();
  if raw.Some? && raw.v.JObj? { FindSame(raw.v.o, pn); FindSame(raw.v.o, inn); FindSame(raw.v.o, outn); reveal SIn(); }
  UintSame(Get(raw, pn)); UintSame(Get(raw, inn)); UintSame(Get(raw, outn));
  UintNonneg(Get(raw, pn)); UintNonneg(Get(raw, inn)); UintNonneg(Get(raw, outn));
}

lemma ClaimRSame(cs: seq<J>, i: nat, acc: ClaimsParse)
  ensures ParseClaims(cs, i, acc).reasons == acc.reasons + SClaimR(cs, i)
  decreases |cs| - i
{
  reveal SClaimR();
  if i < |cs| {
    assert forall x: seq<seq<int>>, y: seq<seq<int>>, z: seq<seq<int>> :: x + y + z == x + (y + z);
    var c := cs[i];
    ElemSame(c);
    NatSame(i); assert NatStr(i) == IntStr(i);
    UintNonneg(Get(Some(c), U("amount")));
    var w := U("claims[") + IntStr(i) + U("]");
    var leg := Str(Get(Some(c), U("leg")));
    var u := Str(Get(Some(c), U("unit")));
    var unit := if u.None? then U("requested") else u.v.s;
    var a := ParseUint(Get(Some(c), U("amount")));
    if !c.JObj? { ClaimRSame(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(" must be an object {leg, unit, amount}")])); }
    else if leg != Some(JStr(U("deposit"))) && leg != Some(JStr(U("redeem"))) { ClaimRSame(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".leg must be \"deposit\" or \"redeem\"")])); }
    else if unit != U("requested") && unit != U("received") { ClaimRSame(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".unit, if supplied, must be \"requested\" (deposit: assets, redeem: shares) or \"received\" (deposit: shares, redeem: assets)")])); }
    else if a.NoInt? { ClaimRSame(cs, i + 1, ClaimsParse(acc.claims, acc.reasons + [w + U(".amount must be a non-negative uint256")])); }
    else { ClaimRSame(cs, i + 1, ClaimsParse(acc.claims + [PClaim(leg == Some(JStr(U("deposit"))), unit == U("requested"), a.n)], acc.reasons)); }
  }
}

lemma ReasonsOut(pp: Opt)
  ensures Compute(pp).reasons == (if RequestIdOk(ReqIdOf(pp)) then [] else [SR_REQ]) + (if RoundOf(pp) != JStr(U("down")) && RoundOf(pp) != JStr(U("up")) then [SR_ROUND] else []) + DepLeg(pp).reasons + RedLeg(pp).reasons + (if RawClaims(pp).JArr? then [] else [SR_CLAIMS]) + PClaims(pp).reasons
{
  reveal Compute();
  LegShape(Get(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit"));
  LegShape(Get(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem"));
}

lemma HR(pp: Opt)
  ensures var o := Compute(pp); o.reasons == (if SReqOk(SReqId(pp)) then [] else [SR_REQ]) + (if SRounding(pp) == JStr(U("down")) || SRounding(pp) == JStr(U("up")) then [] else [SR_ROUND]) + SLegR(SIn(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit")) + SLegR(SIn(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem")) + (if SRaw(pp).JArr? then SClaimR(SRaw(pp).a, 0) else [SR_CLAIMS])
{
  ReasonsOut(pp);
  Facts2(pp); RoundFacts(pp); ReqFacts(pp);
  TextSame(pp, U("deposit")); TextSame(pp, U("redeem"));
  LegRSame(Get(pp, U("deposit")), U("pending_assets"), U("claimable_assets"), U("claimable_shares"), U("deposit"));
  LegRSame(Get(pp, U("redeem")), U("pending_shares"), U("claimable_shares"), U("claimable_assets"), U("redeem"));
  if RawClaims(pp).JArr? { ClaimRSame(RawClaims(pp).a, 0, ClaimsParse([], [])); }
}

lemma WitnessClaim()
  ensures var st := Claim(PClaim(true, true, 2), 0, false, true, 10, 5, State(10, 5, 0, 0, 0, 0, 0, 0, [], false, false, false));
    !st.rows[0].rejected && st.rows[0].received == AnInt(1) && st.din == 8 && st.dout == 4 && st.dcout == 1
{  
}

// Witness: rounding a 3-for-7 claim of one asset up pays 3 shares, and down pays 2.
lemma WitnessRounding()
  ensures MulDiv(1, 7, 3, true) == 3 && MulDiv(1, 7, 3, false) == 2
{  
}

// Witness: claiming 100 from a bucket of 10 is rejected as an over-claim.
lemma WitnessOverclaim()
  ensures var st := Claim(PClaim(true, true, 100), 0, false, true, 10, 5, State(10, 5, 0, 0, 0, 0, 0, 0, [], false, false, false));
    st.rows[0].rejected && st.over && st.din == 10
{  
}
