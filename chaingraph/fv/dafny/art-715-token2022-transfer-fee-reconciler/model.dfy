// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
const U64Max: int := 18446744073709551615
const U16Max: int := 65535
const Denom: int := 10000
const U128Max: int := 340282366920938463463374607431768211455
datatype N = No | Yes(v: int)
datatype Conf = Conf(epoch: int, maxFee: int, bps: int)
datatype ConfR = Good(conf: Conf) | BadConf(detail: str)
datatype Consumer = NoView | View(required: str, gross: bool, balance: bool, diverges: bool)
datatype Opt_ = Null | Str(s: str)
datatype Out = Refused(code: string, detail: str)
             | Done(newer: bool, fee: str, net: str, mismatch: bool, declared: Opt_, minPre: Opt_, recon: string, credited: str, diff: str,
                    race: bool, exec: str, verifier: Opt_, view: Consumer, flags: seq<string>)

function NatStr(n: int): str requires 0 <= n decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function Dec(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
// JSON.stringify of a parsed JSON value.
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function Escape(c: int): str {
  if c == 34 then [92, 34] else if c == 92 then [92, 92] else if c == 8 then [92, 98] else if c == 9 then [92, 116] else if c == 10 then [92, 110]
  else if c == 12 then [92, 102] else if c == 13 then [92, 114]
  else if c < 32 then [92, 117, 48, 48, HexDigit(c / 16), HexDigit(c % 16)]
  else [c]
}
function LoneEscape(c: int): str { [92, 117, HexDigit(c / 4096 % 16), HexDigit(c / 256 % 16), HexDigit(c / 16 % 16), HexDigit(c % 16)] }
function Body(s: str): str decreases |s| {
  if |s| == 0 then []
  else if 55296 <= s[0] <= 56319 && |s| > 1 && 56320 <= s[1] <= 57343 then [s[0], s[1]] + Body(s[2..])
  else if 55296 <= s[0] <= 57343 then LoneEscape(s[0]) + Body(s[1..])
  else Escape(s[0]) + Body(s[1..])
}
function Quote(s: str): str { [34] + Body(s) + [34] }
function Json(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => Quote(s)
  case JArr(a) => U("[") + Items(a) + U("]")
  case JObj(o) => U("{") + Members(o) + U("}")
}
function Items(a: seq<J>): str decreases a {
  if |a| == 0 then [] else if |a| == 1 then Json(a[0]) else Json(a[0]) + U(",") + Items(a[1..])
}
function Members(o: seq<(str, J)>): str decreases o {
  if |o| == 0 then []
  else
    var p := o[0];
    assert o[0] in o && p.1 < p;
    if |o| == 1 then Quote(p.0) + U(":") + Json(p.1) else Quote(p.0) + U(":") + Json(p.1) + U(",") + Members(o[1..])
}
function Got(v: Opt): str { if v.Some? then Json(v.v) else U("null") }

predicate AllDigits(s: str) { forall i | 0 <= i < |s| :: 48 <= s[i] <= 57 }
function Loop(s: str, i: nat, acc: int): N requires i <= |s| decreases |s| - i {
  if i == |s| then Yes(acc)
  else
    var next := acc * 10 + (s[i] - 48);
    if next > U64Max then No else Loop(s, i + 1, next)
}
function ParseU64(v: Opt): N {
  if !(v.Some? && v.v.JStr? && |v.v.s| > 0 && AllDigits(v.v.s)) then No else Loop(v.v.s, 0, 0)
}
function ParseU16(v: Opt): N { var n := ParseU64(v); if n.No? || n.v > U16Max then No else n }
// Top-level null fields count as absent.
function Field(pp: J, k: string): Opt { var v := Get(pp, k); if v == Some(JNull) then None else v }

function ParseConf(raw: Opt, name: string): ConfR {
  if !(raw.Some? && raw.v.JObj?) then BadConf(U(name) + U(" must be an object { epoch, maximum_fee, transfer_fee_basis_points } with decimal-string values."))
  else
    var e := Get(raw.v, "epoch");
    var x := Get(raw.v, "maximum_fee");
    var b := Get(raw.v, "transfer_fee_basis_points");
    var tail := " is required (decimal string, u64 range; transfer_fee_basis_points is u16).";
    if e.None? then BadConf(U(name) + U(".epoch") + U(tail))
    else if x.None? then BadConf(U(name) + U(".maximum_fee") + U(tail))
    else if b.None? then BadConf(U(name) + U(".transfer_fee_basis_points") + U(tail))
    else if ParseU64(e).No? then BadConf(U(name) + U(".epoch must be a decimal string in u64 range; got ") + Got(e) + U("."))
    else if ParseU64(x).No? then BadConf(U(name) + U(".maximum_fee must be a decimal string in u64 range; got ") + Got(x) + U("."))
    else if ParseU16(b).No? then BadConf(U(name) + U(".transfer_fee_basis_points must be a decimal string in u16 range; got ") + Got(b) + U("."))
    else Good(Conf(ParseU64(e).v, ParseU64(x).v, ParseU16(b).v))
}
function Pick(epoch: int, older: Conf, newer: Conf): Conf { if epoch >= newer.epoch then newer else older }
function CeilDiv(n: int, d: int): int requires d > 0 { (n + d - 1) / d }
function Fee(amount: int, c: Conf): N {
  if c.bps == 0 || amount == 0 then Yes(0)
  else
    var raw := amount * c.bps;
    if raw > U128Max then No
    else var up := CeilDiv(raw, Denom); Yes(if up > c.maxFee then c.maxFee else up)
}
function Keep(net: int, c: Conf, pre: int, best: N): N {
  if pre > U64Max || pre < 0 then best
  else if Fee(pre, c).Yes? && pre - Fee(pre, c).v == net && (best.No? || pre < best.v) then Yes(pre) else best
}
function MinPre(net: int, c: Conf): N {
  if net < 0 then No
  else if c.bps == 0 then (if net <= U64Max then Yes(net) else No)
  else
    var first := if c.bps < Denom then Keep(net, c, CeilDiv(net * Denom, Denom - c.bps), No) else No;
    Keep(net, c, net + c.maxFee, first)
}
function Refuse(code: string, pre: string, got: str): Out { Refused(code, U(pre) + got + U(".")) }
function Model(pp: J): Out {
  var older := ParseConf(Field(pp, "older_transfer_fee"), "older_transfer_fee");
  var newer := ParseConf(Field(pp, "newer_transfer_fee"), "newer_transfer_fee");
  var exec := ParseU64(Field(pp, "execution_epoch"));
  var amount := ParseU64(Field(pp, "amount"));
  var ins := Field(pp, "instruction");
  var withFee := ins == Some(JStr(U("TransferCheckedWithFee")));
  var declared := ParseU64(Field(pp, "declared_fee"));
  var credited := ParseU64(Field(pp, "credited_amount"));
  var vf := Field(pp, "verifier_epoch");
  var verifier := ParseU64(vf);
  var rf := Field(pp, "required_amount");
  var required := ParseU64(rf);
  if older.BadConf? then Refused("FEE_SCHEDULE_MALFORMED", older.detail)
  else if newer.BadConf? then Refused("FEE_SCHEDULE_MALFORMED", newer.detail)
  else if exec.No? then Refuse("EXECUTION_EPOCH_INVALID", "execution_epoch must be a decimal string in u64 range; got ", Got(Field(pp, "execution_epoch")))
  else if amount.No? then Refuse("AMOUNT_INVALID", "amount must be a decimal string in u64 range; got ", Got(Field(pp, "amount")))
  else if ins != Some(JStr(U("TransferChecked"))) && !withFee then Refused("MINT_REQUIRED_FOR_TRANSFER",
    U("instruction must be 'TransferChecked' or 'TransferCheckedWithFee': a plain ") + Got(ins) + U(" from an account carrying the transfer-fee extension fails with MintRequiredForTransfer because the fee extension requires the mint to compute the fee."))
  else if withFee && declared.No? then Refuse("DECLARED_FEE_INVALID", "declared_fee must be a decimal string in u64 range for TransferCheckedWithFee; got ", Got(Field(pp, "declared_fee")))
  else if credited.No? then Refuse("CREDITED_AMOUNT_INVALID", "credited_amount must be a decimal string in u64 range; got ", Got(Field(pp, "credited_amount")))
  else if vf.Some? && verifier.No? then Refuse("VERIFIER_EPOCH_INVALID", "verifier_epoch must be a decimal string in u64 range when supplied; got ", Got(vf))
  else if rf.Some? && required.No? then Refuse("REQUIRED_AMOUNT_INVALID", "required_amount must be a decimal string in u64 range when supplied; got ", Got(rf))
  else
    var active := Pick(exec.v, older.conf, newer.conf);
    var newerNow := exec.v >= newer.conf.epoch;
    var race := verifier.Yes? && vf.Some? && (verifier.v >= newer.conf.epoch) != newerNow;
    var fee := Fee(amount.v, active);
    if fee.No? then Refused("FEE_OVERFLOW", U("computing the transfer fee overflowed the 128-bit intermediate; the operation is refused, not wrapped."))
    else if fee.v > amount.v then Refused("NET_UNDERFLOW", U("the computed fee (") + Dec(fee.v) + U(") exceeds the transfer amount (") + Dec(amount.v) + U("); the subtraction would underflow, so the operation is refused."))
    else
      var net := amount.v - fee.v;
      var mismatch := withFee && declared.Yes? && declared.v != fee.v;
      var minPre := MinPre(net, active);
      var recon := if credited.v == net then "MATCH" else if credited.v > net then "OVER_CREDITED" else "UNDER_CREDITED";
      var diff := if credited.v == net then U("0") else if credited.v > net then Dec(credited.v - net) else U("-") + Dec(net - credited.v);
      var view := if rf.Some? && required.Yes? then View(Dec(required.v), amount.v == required.v, net >= required.v, (amount.v == required.v) != (net >= required.v)) else NoView;
      Done(newerNow, Dec(fee.v), Dec(net), mismatch, if withFee && declared.Yes? then Str(Dec(declared.v)) else Null,
        if minPre.Yes? then Str(Dec(minPre.v)) else Null, recon, Dec(credited.v), diff, race, Dec(exec.v),
        if vf.Some? && verifier.Yes? then Str(Dec(verifier.v)) else Null, view,
        (if race then ["EPOCH_SCHEDULE_DIVERGENCE"] else []) + (if mismatch then ["FEE_MISMATCH"] else []) + (if view.View? && view.diverges then ["CONSUMER_PATH_DIVERGENCE"] else []))
}

const Note: string := "Fee arithmetic ports the Token-2022 transfer-fee extension: ceiling(amount * bps / 10,000) capped at maximum_fee, computed in 128-bit intermediates, with the newer schedule applying from its epoch on. The Kora GHSA-725g defect class is a verifier crediting the pre-fee amount; OVER_CREDITED with credited_minus_net = fee reproduces it."
const ViewNote: string := "The x402 SVM exact scheme compares the gross TransferChecked amount, while a balance-delta verification sees the post-fee net; the spec text tolerates overpayment (net >= required) and never mentions transfer fees."
const RaceName: string := "EPOCH_SCHEDULE_DIVERGENCE"
const MismatchName: string := "FeeMismatch"
function ScheduleName(newer: bool): string { if newer then "newer" else "older" }
function Lower(code: string): str { seq(|code|, i requires 0 <= i < |code| => if 'A' <= code[i] <= 'Z' then code[i] as int + 32 else code[i] as int) }

// SPEC
// Decimal value of a digit string, read from the last digit backwards.
function Val(s: str): int { if |s| == 0 then 0 else Val(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
predicate Numeral(v: Opt, limit: int) {
  v.Some? && v.v.JStr? && |v.v.s| >= 1 && (forall i | 0 <= i < |v.v.s| :: '0' as int <= v.v.s[i] <= '9' as int) && Val(v.v.s) <= limit
}
function Num(v: Opt): int { if v.Some? && v.v.JStr? then Val(v.v.s) else 0 }
function In(pp: J, k: string): Opt { if Get(pp, k).Some? && !Get(pp, k).v.JNull? then Get(pp, k) else None }
predicate IsObj(v: Opt) { v.Some? && v.v.JObj? }
function Sub(v: Opt, k: string): Opt { if IsObj(v) then Get(v.v, k) else None }
predicate Authority(v: Opt) {
  IsObj(v) && Numeral(Sub(v, "epoch"), 18446744073709551615) && Numeral(Sub(v, "maximum_fee"), 18446744073709551615) && Numeral(Sub(v, "transfer_fee_basis_points"), 65535)
}
predicate IsText(v: Opt, t: string) { v.Some? && v.v.JStr? && v.v.s == U(t) }
predicate Checked(pp: J) { IsText(In(pp, "instruction"), "TransferChecked") }
predicate WithFee(pp: J) { IsText(In(pp, "instruction"), "TransferCheckedWithFee") }
predicate Optional(pp: J, k: string) { In(pp, k).None? || Numeral(In(pp, k), 18446744073709551615) }
// Every input rule, and the refusal code of the first one broken.
function InputCode(pp: J): string {
  if !Authority(In(pp, "older_transfer_fee")) || !Authority(In(pp, "newer_transfer_fee")) then "FEE_SCHEDULE_MALFORMED"
  else if !Numeral(In(pp, "execution_epoch"), 18446744073709551615) then "EXECUTION_EPOCH_INVALID"
  else if !Numeral(In(pp, "amount"), 18446744073709551615) then "AMOUNT_INVALID"
  else if !Checked(pp) && !WithFee(pp) then "MINT_REQUIRED_FOR_TRANSFER"
  else if WithFee(pp) && !Numeral(In(pp, "declared_fee"), 18446744073709551615) then "DECLARED_FEE_INVALID"
  else if !Numeral(In(pp, "credited_amount"), 18446744073709551615) then "CREDITED_AMOUNT_INVALID"
  else if !Optional(pp, "verifier_epoch") then "VERIFIER_EPOCH_INVALID"
  else if !Optional(pp, "required_amount") then "REQUIRED_AMOUNT_INVALID"
  else ""
}
function NewerFrom(pp: J): int { Num(Sub(In(pp, "newer_transfer_fee"), "epoch")) }
predicate NewerAt(pp: J, epoch: int) { epoch >= NewerFrom(pp) }
function Schedule(pp: J, epoch: int): J requires InputCode(pp) == "" {
  if NewerAt(pp, epoch) then In(pp, "newer_transfer_fee").v else In(pp, "older_transfer_fee").v
}
function Bps(pp: J): int requires InputCode(pp) == "" { Num(Get(Schedule(pp, Num(In(pp, "execution_epoch"))), "transfer_fee_basis_points")) }
function Cap(pp: J): int requires InputCode(pp) == "" { Num(Get(Schedule(pp, Num(In(pp, "execution_epoch"))), "maximum_fee")) }
function Amount(pp: J): int { Num(In(pp, "amount")) }
// min(ceil(amount * bps / 10000), maximum_fee), zero when either factor is zero.
function Due(amount: int, bps: int, cap: int): int {
  if bps == 0 || amount == 0 then 0
  else
    var up := amount * bps / 10000 + (if (amount * bps) % 10000 == 0 then 0 else 1);
    if up <= cap then up else cap
}
function TheFee(pp: J): int requires InputCode(pp) == "" { Due(Amount(pp), Bps(pp), Cap(pp)) }
function Code(pp: J): string {
  if InputCode(pp) != "" then InputCode(pp) else if TheFee(pp) > Amount(pp) then "NET_UNDERFLOW" else ""
}
function TheNet(pp: J): int requires InputCode(pp) == "" { Amount(pp) - TheFee(pp) }
// The inverse: the two candidate pre-fee amounts and which of them really give back the net.
function Uncapped(net: int, bps: int): int requires bps != 10000 { (net * 10000 + (10000 - bps) - 1) / (10000 - bps) }
predicate Gives(pre: int, net: int, bps: int, cap: int) { 0 <= pre <= 18446744073709551615 && pre - Due(pre, bps, cap) == net }
predicate FirstGives(net: int, bps: int, cap: int) { bps < 10000 && Gives(Uncapped(net, bps), net, bps, cap) }
predicate SecondGives(net: int, bps: int, cap: int) { Gives(net + cap, net, bps, cap) }
predicate Inverse(o: Opt_, net: int, bps: int, cap: int) {
  if bps == 0 then o == (if net <= 18446744073709551615 then Str(NatStr(if net < 0 then 0 else net)) else Null)
  else if FirstGives(net, bps, cap) && SecondGives(net, bps, cap) then o == Str(Dec(if Uncapped(net, bps) <= net + cap then Uncapped(net, bps) else net + cap))
  else if FirstGives(net, bps, cap) then o == Str(Dec(Uncapped(net, bps)))
  else if SecondGives(net, bps, cap) then o == Str(Dec(net + cap))
  else o == Null
}
lemma Prefix(s: str, i: nat)
  requires i <= |s| && AllDigits(s)
  ensures 0 <= Val(s[..i]) <= Val(s)
  decreases |s| - i
{
  if i < |s| {
    Prefix(s, i + 1);
    assert s[..i + 1][..i] == s[..i];
    Positive(s[..i]);
  } else { assert s[..i] == s; Positive(s); }
}
lemma Positive(s: str)
  requires AllDigits(s)
  ensures Val(s) >= 0
  decreases |s|
{ if |s| > 0 { Positive(s[..|s| - 1]); } }
lemma LoopIs(s: str, i: nat)
  requires i <= |s| && AllDigits(s) && Val(s[..i]) <= U64Max
  ensures Loop(s, i, Val(s[..i])) == if Val(s) <= U64Max then Yes(Val(s)) else No
  decreases |s| - i
{
  if i < |s| {
    assert s[..i + 1][..i] == s[..i];
    Prefix(s, i + 1);
    if Val(s[..i + 1]) <= U64Max { LoopIs(s, i + 1); }
  } else { assert s[..i] == s; }
}
lemma Parses(v: Opt)
  ensures ParseU64(v).Yes? <==> Numeral(v, 18446744073709551615)
  ensures ParseU16(v).Yes? <==> Numeral(v, 65535)
  ensures ParseU64(v).Yes? ==> ParseU64(v).v == Num(v) && 0 <= Num(v) <= 18446744073709551615
  ensures ParseU16(v).Yes? ==> ParseU16(v).v == Num(v)
{
  if v.Some? && v.v.JStr? && |v.v.s| > 0 && AllDigits(v.v.s) {
    assert v.v.s[..0] == [];
    LoopIs(v.v.s, 0);
    Positive(v.v.s);
  }
}
lemma ConfIs(raw: Opt, name: string)
  ensures ParseConf(raw, name).Good? <==> Authority(raw)
  ensures Authority(raw) ==> ParseConf(raw, name).conf == Conf(Num(Sub(raw, "epoch")), Num(Sub(raw, "maximum_fee")), Num(Sub(raw, "transfer_fee_basis_points")))
  ensures Authority(raw) ==> 0 <= ParseConf(raw, name).conf.epoch && 0 <= ParseConf(raw, name).conf.maxFee <= U64Max && 0 <= ParseConf(raw, name).conf.bps <= 65535
{
  Parses(Sub(raw, "epoch")); Parses(Sub(raw, "maximum_fee")); Parses(Sub(raw, "transfer_fee_basis_points"));
}
lemma Mono(a: int, b: int, c: int)
  requires 0 <= a <= c && 0 <= b
  ensures 0 <= a * b <= c * b
{ assert c * b - a * b == (c - a) * b; }
lemma Bounded(a: int, b: int)
  requires 0 <= a <= 18446744073709551615 && 0 <= b <= 65535
  ensures 0 <= a * b <= U128Max
{
  Mono(a, b, 18446744073709551615);
  Mono(b, 18446744073709551615, 65535);
  assert b * 18446744073709551615 == 18446744073709551615 * b;
}
lemma Ceil(n: int)
  requires n >= 0
  ensures CeilDiv(n, 10000) == n / 10000 + (if n % 10000 == 0 then 0 else 1)
{}
lemma FeeIs(a: int, c: Conf)
  requires 0 <= a <= U64Max && 0 <= c.bps <= 65535 && 0 <= c.maxFee
  ensures Fee(a, c) == Yes(Due(a, c.bps, c.maxFee))
  ensures 0 <= Due(a, c.bps, c.maxFee) <= c.maxFee
{
  if c.bps != 0 && a != 0 { Bounded(a, c.bps); Ceil(a * c.bps); }
}
lemma InverseIs(net: int, c: Conf)
  requires 0 <= net <= U64Max && 0 <= c.bps <= 65535 && 0 <= c.maxFee <= U64Max
  ensures var p := MinPre(net, c); Inverse(if p.Yes? then Str(Dec(p.v)) else Null, net, c.bps, c.maxFee)
  ensures var p := MinPre(net, c); p.Yes? ==> 0 <= p.v
{
  if c.bps != 0 {
    var first := if c.bps < Denom then Keep(net, c, CeilDiv(net * Denom, Denom - c.bps), No) else No;
    if c.bps < Denom {
      var u := CeilDiv(net * Denom, Denom - c.bps);
      assert u == Uncapped(net, c.bps);
      if 0 <= u <= U64Max { FeeIs(u, c); }
      assert first == (if FirstGives(net, c.bps, c.maxFee) then Yes(u) else No);
    }
    var q := net + c.maxFee;
    if q <= U64Max { FeeIs(q, c); }
  }
}
// What a result must say once the inputs are accepted.
predicate Accepted(pp: J) { Code(pp) == "" }
lemma Unfold(pp: J)
  requires InputCode(pp) == ""
  ensures var older := ParseConf(Field(pp, "older_transfer_fee"), "older_transfer_fee"); var newer := ParseConf(Field(pp, "newer_transfer_fee"), "newer_transfer_fee");
    older.Good? && newer.Good? && newer.conf.epoch == NewerFrom(pp) && var active := Pick(Num(In(pp, "execution_epoch")), older.conf, newer.conf);
    active.bps == Bps(pp) && active.maxFee == Cap(pp) && 0 <= active.bps <= 65535 && 0 <= active.maxFee <= U64Max
  ensures 0 <= Amount(pp) <= U64Max && Fee(Amount(pp), Pick(Num(In(pp, "execution_epoch")), ParseConf(Field(pp, "older_transfer_fee"), "older_transfer_fee").conf, ParseConf(Field(pp, "newer_transfer_fee"), "newer_transfer_fee").conf)) == Yes(TheFee(pp))
  ensures 0 <= TheFee(pp)
{
  assert forall k :: Field(pp, k) == In(pp, k);
  ConfIs(In(pp, "older_transfer_fee"), "older_transfer_fee"); ConfIs(In(pp, "newer_transfer_fee"), "newer_transfer_fee");
  Parses(In(pp, "amount"));
  var older := ParseConf(Field(pp, "older_transfer_fee"), "older_transfer_fee"); var newer := ParseConf(Field(pp, "newer_transfer_fee"), "newer_transfer_fee");
  FeeIs(Amount(pp), Pick(Num(In(pp, "execution_epoch")), older.conf, newer.conf));
}
lemma Refusals(pp: J)
  ensures Model(pp).Refused? <==> Code(pp) != ""
  ensures Model(pp).Refused? ==> Model(pp).code == Code(pp)
{
  assert forall k :: Field(pp, k) == In(pp, k);
  ConfIs(In(pp, "older_transfer_fee"), "older_transfer_fee"); ConfIs(In(pp, "newer_transfer_fee"), "newer_transfer_fee");
  Parses(In(pp, "execution_epoch")); Parses(In(pp, "amount")); Parses(In(pp, "declared_fee")); Parses(In(pp, "credited_amount")); Parses(In(pp, "verifier_epoch")); Parses(In(pp, "required_amount"));
  if InputCode(pp) == "" { Unfold(pp); }
  hide ParseConf, ParseU64, Fee, MinPre, Json;
}
lemma Success(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == "" && TheFee(pp) <= Amount(pp) && 0 <= TheFee(pp) <= Cap(pp) && (Amount(pp) == 0 || Bps(pp) == 0 ==> TheFee(pp) == 0)
  ensures var o := Model(pp); o.fee == Dec(TheFee(pp)) && o.net == Dec(TheNet(pp)) && o.exec == Dec(Num(In(pp, "execution_epoch"))) && o.credited == Dec(Num(In(pp, "credited_amount")))
{
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  ConfIs(In(pp, "older_transfer_fee"), "older_transfer_fee"); ConfIs(In(pp, "newer_transfer_fee"), "newer_transfer_fee");
  Parses(In(pp, "execution_epoch")); Parses(In(pp, "amount")); Parses(In(pp, "credited_amount"));
}
lemma RaceIs(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == ""
  ensures var o := Model(pp); (o.race <==> In(pp, "verifier_epoch").Some? && NewerAt(pp, Num(In(pp, "verifier_epoch"))) != NewerAt(pp, Num(In(pp, "execution_epoch"))))
{
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  Parses(In(pp, "execution_epoch")); Parses(In(pp, "verifier_epoch"));
  ConfIs(In(pp, "newer_transfer_fee"), "newer_transfer_fee");
  hide ParseConf, ParseU64, Fee, MinPre, Json, NatStr, Dec, Inverse;
}
lemma MisIs(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == ""
  ensures var o := Model(pp); (o.mismatch <==> WithFee(pp) && Num(In(pp, "declared_fee")) != TheFee(pp))
{
  hide ParseConf, ParseU64, Fee, MinPre, Json, NatStr, Dec, Inverse, Pick;
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  Parses(In(pp, "declared_fee"));
  Parses(In(pp, "execution_epoch")); Parses(In(pp, "amount"));
  assert WithFee(pp) <==> Field(pp, "instruction") == Some(JStr(U("TransferCheckedWithFee")));
  assert WithFee(pp) ==> ParseU64(Field(pp, "declared_fee")).Yes? && ParseU64(Field(pp, "declared_fee")).v == Num(In(pp, "declared_fee"));
}
lemma DeclIs(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == ""
  ensures var o := Model(pp); o.declared == (if WithFee(pp) then Str(Dec(Num(In(pp, "declared_fee")))) else Null)
{
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  Parses(In(pp, "declared_fee"));
  hide ParseConf, ParseU64, Fee, MinPre, Json, NatStr, Dec, Inverse;
}
lemma VerIs(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == ""
  ensures var o := Model(pp); o.verifier == (if In(pp, "verifier_epoch").Some? then Str(Dec(Num(In(pp, "verifier_epoch")))) else Null)
{
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  Parses(In(pp, "verifier_epoch"));
  hide ParseConf, ParseU64, Fee, MinPre, Json, NatStr, Dec, Inverse;
}
lemma Success3(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == ""
  ensures Inverse(Model(pp).minPre, TheNet(pp), Bps(pp), Cap(pp))
{
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  ConfIs(In(pp, "older_transfer_fee"), "older_transfer_fee"); ConfIs(In(pp, "newer_transfer_fee"), "newer_transfer_fee");
  var older := ParseConf(Field(pp, "older_transfer_fee"), "older_transfer_fee"); var newer := ParseConf(Field(pp, "newer_transfer_fee"), "newer_transfer_fee");
  Parses(In(pp, "execution_epoch")); Parses(In(pp, "amount"));
  InverseIs(TheNet(pp), Pick(Num(In(pp, "execution_epoch")), older.conf, newer.conf));
}
method TwinCompute(pp: J) returns (o: Out)
  ensures o.Refused? <==> Code(pp) != ""
  ensures o.Refused? ==> o.code == Code(pp)
  ensures o.Done? ==> InputCode(pp) == "" && o.fee == Dec(TheFee(pp)) && TheFee(pp) <= Amount(pp)
  ensures o.Done? ==> InputCode(pp) == "" && o.net == Dec(TheNet(pp))
  ensures o.Done? ==> InputCode(pp) == "" && (Amount(pp) == 0 || Bps(pp) == 0 ==> o.fee == Dec(0))
  ensures o.Done? ==> InputCode(pp) == "" && TheFee(pp) <= Cap(pp) && 0 <= TheFee(pp)
  ensures o.Done? ==> (o.newer <==> Num(In(pp, "execution_epoch")) >= Num(Sub(In(pp, "newer_transfer_fee"), "epoch")))
  ensures o.Done? ==> (o.race <==> In(pp, "verifier_epoch").Some? && NewerAt(pp, Num(In(pp, "verifier_epoch"))) != NewerAt(pp, Num(In(pp, "execution_epoch"))))
  ensures o.Done? ==> (o.mismatch <==> WithFee(pp) && Num(In(pp, "declared_fee")) != TheFee(pp))
  ensures o.Done? ==> o.declared == (if WithFee(pp) then Str(Dec(Num(In(pp, "declared_fee")))) else Null)
  ensures o.Done? ==> InputCode(pp) == "" && Inverse(o.minPre, TheNet(pp), Bps(pp), Cap(pp))
  ensures o.Done? ==> InputCode(pp) == "" && (o.recon == "MATCH" <==> Num(In(pp, "credited_amount")) == TheNet(pp))
  ensures o.Done? ==> InputCode(pp) == "" && (o.recon == "OVER_CREDITED" <==> Num(In(pp, "credited_amount")) > TheNet(pp))
  ensures o.Done? ==> InputCode(pp) == "" && (o.recon == "UNDER_CREDITED" <==> Num(In(pp, "credited_amount")) < TheNet(pp))
  ensures o.Done? ==> InputCode(pp) == "" && o.diff == (if Num(In(pp, "credited_amount")) >= TheNet(pp) then Dec(Num(In(pp, "credited_amount")) - TheNet(pp)) else ['-' as int] + Dec(TheNet(pp) - Num(In(pp, "credited_amount"))))
  ensures o.Done? ==> o.exec == Dec(Num(In(pp, "execution_epoch"))) && o.credited == Dec(Num(In(pp, "credited_amount")))
  ensures o.Done? ==> o.verifier == (if In(pp, "verifier_epoch").Some? then Str(Dec(Num(In(pp, "verifier_epoch")))) else Null)
  ensures o.Done? ==> (o.view.View? <==> In(pp, "required_amount").Some?)
  ensures o.Done? && o.view.View? ==> InputCode(pp) == "" && o.view.required == Dec(Num(In(pp, "required_amount"))) && (o.view.gross <==> Amount(pp) == Num(In(pp, "required_amount"))) && (o.view.balance <==> TheNet(pp) >= Num(In(pp, "required_amount")))
  ensures o.Done? && o.view.View? ==> (o.view.diverges <==> o.view.gross != o.view.balance)
  ensures o.Done? ==> ("EPOCH_SCHEDULE_DIVERGENCE" in o.flags <==> o.race) && ("FEE_MISMATCH" in o.flags <==> o.mismatch)
  ensures o.Done? ==> ("CONSUMER_PATH_DIVERGENCE" in o.flags <==> o.view.View? && o.view.diverges)
{
  o := Model(pp);
  hide *;
  Refusals(pp);
  if o.Done? { Success(pp); RaceIs(pp); MisIs(pp); DeclIs(pp); VerIs(pp); Success3(pp); Rest(pp); Flags(pp); }
}
lemma Rest(pp: J)
  requires Model(pp).Done?
  ensures InputCode(pp) == ""
  ensures var o := Model(pp); var c := Num(In(pp, "credited_amount")); (o.recon == "MATCH" <==> c == TheNet(pp)) && (o.recon == "OVER_CREDITED" <==> c > TheNet(pp)) && (o.recon == "UNDER_CREDITED" <==> c < TheNet(pp))
  ensures var o := Model(pp); var c := Num(In(pp, "credited_amount")); o.diff == (if c >= TheNet(pp) then Dec(c - TheNet(pp)) else ['-' as int] + Dec(TheNet(pp) - c))
  ensures var o := Model(pp); (o.newer <==> Num(In(pp, "execution_epoch")) >= Num(Sub(In(pp, "newer_transfer_fee"), "epoch")))
  ensures var o := Model(pp); (o.view.View? <==> In(pp, "required_amount").Some?)
  ensures var o := Model(pp); o.view.View? ==> o.view.required == Dec(Num(In(pp, "required_amount"))) && (o.view.gross <==> Amount(pp) == Num(In(pp, "required_amount"))) && (o.view.balance <==> TheNet(pp) >= Num(In(pp, "required_amount"))) && (o.view.diverges <==> o.view.gross != o.view.balance)
{
  Refusals(pp);
  Unfold(pp);
  assert forall k :: Field(pp, k) == In(pp, k);
  ConfIs(In(pp, "older_transfer_fee"), "older_transfer_fee"); ConfIs(In(pp, "newer_transfer_fee"), "newer_transfer_fee");
  Parses(In(pp, "execution_epoch")); Parses(In(pp, "amount")); Parses(In(pp, "credited_amount")); Parses(In(pp, "required_amount"));
  assert U("0") == Dec(0);
  assert U("-") == ['-' as int];
  hide ParseConf, ParseU64, Fee, MinPre, Json, NatStr, Inverse;
}
lemma Flags(pp: J)
  requires Model(pp).Done?
  ensures var o := Model(pp); ("EPOCH_SCHEDULE_DIVERGENCE" in o.flags <==> o.race) && ("FEE_MISMATCH" in o.flags <==> o.mismatch) && ("CONSUMER_PATH_DIVERGENCE" in o.flags <==> o.view.View? && o.view.diverges)
{
  hide ParseConf, ParseU64, Fee, MinPre, Json, NatStr;
}
method AssertSpec(pp: J) {
  hide *;
  var o := TwinCompute(pp);
  assert o.Refused? <==> Code(pp) != "";
  assert o.Refused? ==> o.code == Code(pp);
  assert o.Done? ==> InputCode(pp) == "" && o.fee == Dec(TheFee(pp)) && TheFee(pp) <= Amount(pp);
  assert o.Done? ==> InputCode(pp) == "" && o.net == Dec(TheNet(pp));
  assert o.Done? ==> InputCode(pp) == "" && (Amount(pp) == 0 || Bps(pp) == 0 ==> o.fee == Dec(0));
  assert o.Done? ==> InputCode(pp) == "" && TheFee(pp) <= Cap(pp) && 0 <= TheFee(pp);
  assert o.Done? ==> (o.newer <==> Num(In(pp, "execution_epoch")) >= Num(Sub(In(pp, "newer_transfer_fee"), "epoch")));
  assert o.Done? ==> (o.race <==> In(pp, "verifier_epoch").Some? && NewerAt(pp, Num(In(pp, "verifier_epoch"))) != NewerAt(pp, Num(In(pp, "execution_epoch"))));
  assert o.Done? ==> (o.mismatch <==> WithFee(pp) && Num(In(pp, "declared_fee")) != TheFee(pp));
  assert o.Done? ==> o.declared == (if WithFee(pp) then Str(Dec(Num(In(pp, "declared_fee")))) else Null);
  assert o.Done? ==> InputCode(pp) == "" && Inverse(o.minPre, TheNet(pp), Bps(pp), Cap(pp));
  assert o.Done? ==> InputCode(pp) == "" && (o.recon == "MATCH" <==> Num(In(pp, "credited_amount")) == TheNet(pp));
  assert o.Done? ==> InputCode(pp) == "" && (o.recon == "OVER_CREDITED" <==> Num(In(pp, "credited_amount")) > TheNet(pp));
  assert o.Done? ==> InputCode(pp) == "" && (o.recon == "UNDER_CREDITED" <==> Num(In(pp, "credited_amount")) < TheNet(pp));
  assert o.Done? ==> InputCode(pp) == "" && o.diff == (if Num(In(pp, "credited_amount")) >= TheNet(pp) then Dec(Num(In(pp, "credited_amount")) - TheNet(pp)) else ['-' as int] + Dec(TheNet(pp) - Num(In(pp, "credited_amount"))));
  assert o.Done? ==> o.exec == Dec(Num(In(pp, "execution_epoch"))) && o.credited == Dec(Num(In(pp, "credited_amount")));
  assert o.Done? ==> o.verifier == (if In(pp, "verifier_epoch").Some? then Str(Dec(Num(In(pp, "verifier_epoch")))) else Null);
  assert o.Done? ==> (o.view.View? <==> In(pp, "required_amount").Some?);
  assert o.Done? && o.view.View? ==> InputCode(pp) == "" && o.view.required == Dec(Num(In(pp, "required_amount"))) && (o.view.gross <==> Amount(pp) == Num(In(pp, "required_amount"))) && (o.view.balance <==> TheNet(pp) >= Num(In(pp, "required_amount")));
  assert o.Done? && o.view.View? ==> (o.view.diverges <==> o.view.gross != o.view.balance);
  assert o.Done? ==> ("EPOCH_SCHEDULE_DIVERGENCE" in o.flags <==> o.race) && ("FEE_MISMATCH" in o.flags <==> o.mismatch);
  assert o.Done? ==> ("CONSUMER_PATH_DIVERGENCE" in o.flags <==> o.view.View? && o.view.diverges);
}
lemma ExampleText()
{
  assert NatStr(0) == [48] && NatStr(9) == [57] && NatStr(10) == [49, 48] && NatStr(10000) == [49, 48, 48, 48, 48];
  assert Dec(-7) == [45, 55];
  assert Escape(34) == [92, 34] && Escape(92) == [92, 92] && Escape(10) == [92, 110] && Escape(31) == [92, 117, 48, 48, 49, 102] && Escape(32) == [32];
  assert Escape(8) == [92, 98] && Escape(9) == [92, 116] && Escape(12) == [92, 102] && Escape(13) == [92, 114];
  assert LoneEscape(55296) == [92, 117, 100, 56, 48, 48];
}
lemma ExampleFee()
{
  assert Fee(1, Conf(0, 5000, 1)) == Yes(1) && Fee(10000, Conf(0, 5000, 1)) == Yes(1) && Fee(10001, Conf(0, 5000, 1)) == Yes(2);
  assert Fee(100, Conf(0, 0, 100)) == Yes(0) && Fee(0, Conf(0, 5, 100)) == Yes(0);
  assert Pick(100, Conf(0, 0, 0), Conf(100, 1, 1)) == Conf(100, 1, 1) && Pick(99, Conf(0, 0, 0), Conf(100, 1, 1)) == Conf(0, 0, 0);
}
lemma ExampleJson()
{
  assert Items([]) == [] && Items([JNull]) == U("null");
  assert Items([JNull, JBool(true)]) == U("null") + U(",") + U("true");
  assert Members([]) == [];
  assert Members([([97], JNull)]) == Quote([97]) + U(":") + U("null");
  assert Members([([97], JNull), ([98], JBool(false))]) == Quote([97]) + U(":") + U("null") + U(",") + Members([([98], JBool(false))]);
  assert Members([([98], JBool(false))]) == Quote([98]) + U(":") + U("false");
  assert Body([55296, 56320]) == [55296, 56320] && Body([56320]) == LoneEscape(56320);
}
